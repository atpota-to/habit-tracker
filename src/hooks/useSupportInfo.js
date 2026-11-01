import { useCallback, useEffect, useState, useSyncExternalStore } from 'react'
import { useAuth } from './useAuth.js'
import { pushToast } from '../state/toastStore.js'
import {
  PATREON_URL,
  stripeEnabled,
  startCheckout,
  openBillingPortal,
  fetchSupportInfo,
} from '../services/supporterService.js'

/**
 * Your supporter status and the two ways to change it. Salvaged from
 * `SupporterSection` (data-map §7.2, §3.11).
 *
 * - Reads the status from the backend when you are signed in, and again 3 s
 *   later (the Stripe webhook can lag a moment behind checkout). Every
 *   component that uses the hook shares one reading (module state), so the
 *   You head's badge and the Settings rows never ask twice.
 * - `stripeConfigured` is null while unknown: the Stripe path stays offered
 *   (`showStripe`) unless the backend says it is not set up.
 * - A read that fails (supporterService#fetchSupportInfo `ok: false`) changes
 *   nothing this account already knew: a known supporter stays one until the
 *   backend answers otherwise.
 * - `known` is true once the backend has answered for this account. Until
 *   then `supporter: null` means unknown, not "not a supporter" (a cold load
 *   whose first read failed), and the offer waits: `support(plan)` asks
 *   again first, and opens checkout only once an answered read says this
 *   account isn't paying (checkoutGate, beginCheckout). `retry()` asks again.
 * - `support(plan)` ('monthly' | 'yearly') starts checkout, a full-page
 *   redirect; signed out it toasts instead, and so does an account that
 *   already pays or whose status still can't be read. `manage()` opens the
 *   billing portal. Both toast an error rather than throw. Coming back to the
 *   page from the browser's cache (Back from Stripe) clears `starting`.
 * - `recheckSupportAfterCheckout()` (exported, for hooks/useSupportReturn)
 *   reads the status again a few times after a successful checkout, until it
 *   says active, since the webhook may land after the first read.
 *
 * Returns `{ supporter, isSupporter, known, stripeConfigured, showStripe,
 * patreonUrl, starting, support, manage, retry }`. `supporter` is `{ active,
 * tier, source }` or null.
 */

// The words for checkout refused to an account that already pays, here and
// on the way back from the backend (hooks/useSupportReturn).
export const ALREADY_SUPPORTER = 'You’re already a supporter, so nothing was charged.'

let shared = { did: null, supporter: null, stripeConfigured: null, known: false }
let inflight = null
let lastRead = 0
let client = null
const listeners = new Set()
const RECENT_MS = 1500

function emit(next) {
  shared = next
  listeners.forEach((l) => l())
}
const subscribe = (l) => {
  listeners.add(l)
  return () => listeners.delete(l)
}
const snapshot = () => shared

/**
 * One read at a time; a read in the last moment is reused unless `force`.
 * Exported as `readSupportStatus` (and the shared reading as
 * `getSupportSnapshot`) for scripts/check-referrals.mjs.
 */
function readStatus(oauthClient, { force = false } = {}) {
  if (oauthClient) client = oauthClient
  const c = oauthClient || client
  if (!c) return Promise.resolve(shared)
  if (inflight) return inflight
  if (!force && Date.now() - lastRead < RECENT_MS) return Promise.resolve(shared)
  const did = c.session?.did || null
  inflight = fetchSupportInfo(c)
    .then((info) => {
      const same = shared.did === did
      // A failed read (offline, a 503, a thrown fetch: `ok` false) is unknown,
      // not "not a supporter": it keeps what was known for this account, so a
      // supporter is never offered checkout again on a flaky connection. Only
      // a status the backend answered may set `supporter` to null, and only
      // such a status makes it `known`.
      emit({
        did,
        supporter: info.ok ? info.supporter : same ? shared.supporter : null,
        stripeConfigured: info.stripeConfigured != null ? info.stripeConfigured : same ? shared.stripeConfigured : null,
        known: info.ok ? true : same ? shared.known : false,
      })
      return shared
    })
    .finally(() => {
      inflight = null
      lastRead = Date.now()
    })
  return inflight
}

export const readSupportStatus = readStatus
export const getSupportSnapshot = snapshot

/**
 * Pure: may checkout open for `did`, from a reading? 'open' (an answered read
 * for this account says it isn't paying), 'already' (it says it is), or
 * 'unknown' (nothing answered for this account yet).
 */
export function checkoutGate(state, did) {
  if (!did || !state || !state.known || state.did !== did) return 'unknown'
  return state.supporter?.active ? 'already' : 'open'
}

/**
 * Start checkout for `plan` once this account's status is known: a status
 * not yet answered is asked for first, and checkout opens only when the
 * answer says this account isn't paying, so a supporter whose first read
 * failed is never sold a second subscription (the backend refuses one too).
 * Toasts rather than throws. Returns 'started', 'already', 'unknown' or
 * 'error'. Exported for hooks/useSupportReturn's Try again.
 */
export async function beginCheckout(oauthClient, plan) {
  const did = oauthClient?.session?.did || null
  let gate = checkoutGate(shared, did)
  if (gate === 'unknown' && oauthClient) gate = checkoutGate(await readStatus(oauthClient, { force: true }), did)
  if (gate === 'unknown') {
    pushToast('Couldn’t check whether you already support the app, so checkout didn’t open.', 'error', 6000, {
      label: 'Try again',
      onAction: () => beginCheckout(oauthClient, plan),
    })
    return 'unknown'
  }
  if (gate === 'already') {
    pushToast(ALREADY_SUPPORTER, 'info', 5000)
    return 'already'
  }
  try {
    startCheckout(oauthClient, plan)
    return 'started'
  } catch (e) {
    pushToast(e?.message || 'Couldn’t start checkout. Try again.', 'error')
    return 'error'
  }
}

/** After a successful checkout: read again at 3, 8 and 15 s, stopping once active. */
export function recheckSupportAfterCheckout(delays = [3000, 8000, 15000]) {
  const timers = []
  let stopped = false
  for (const ms of delays) {
    timers.push(
      setTimeout(() => {
        if (stopped || shared.supporter?.active) return
        readStatus(null, { force: true }).then((s) => {
          if (s.supporter?.active) stopped = true
        })
      }, ms),
    )
  }
  return () => {
    stopped = true
    timers.forEach(clearTimeout)
  }
}

export function useSupportInfo() {
  const { oauthClient, isAuthenticated, session } = useAuth()
  const state = useSyncExternalStore(subscribe, snapshot, snapshot)
  const [starting, setStarting] = useState(false)
  const did = session?.did || null

  useEffect(() => {
    if (!isAuthenticated) {
      if (shared.supporter || shared.known) emit({ did: null, supporter: null, stripeConfigured: shared.stripeConfigured, known: false })
      return undefined
    }
    readStatus(oauthClient)
    const t = setTimeout(() => readStatus(oauthClient), 3000)
    return () => clearTimeout(t)
  }, [isAuthenticated, oauthClient])

  // Back from Stripe restores the page from the browser's cache with the
  // button still busy; a restored page can start again.
  useEffect(() => {
    const onShow = (e) => {
      if (e.persisted) setStarting(false)
    }
    window.addEventListener('pageshow', onShow)
    return () => window.removeEventListener('pageshow', onShow)
  }, [])

  const support = useCallback(
    async (plan = 'monthly') => {
      if (!isAuthenticated) {
        pushToast('Sign in first to become a supporter.', 'info', 3000)
        return
      }
      setStarting(true)
      // Started, the page is leaving for Stripe and stays busy until it does.
      if ((await beginCheckout(oauthClient, plan)) !== 'started') setStarting(false)
    },
    [isAuthenticated, oauthClient],
  )

  const retry = useCallback(() => readStatus(oauthClient, { force: true }), [oauthClient])

  const manage = useCallback(() => {
    try {
      openBillingPortal(oauthClient)
    } catch (e) {
      pushToast(e?.message || 'Couldn’t open billing. Try again.', 'error')
    }
  }, [oauthClient])

  // Another account's reading never shows for this one.
  const mine = isAuthenticated && (!state.did || state.did === did)
  const supporter = mine ? state.supporter : null
  const stripeConfigured = state.stripeConfigured
  return {
    supporter,
    isSupporter: !!supporter?.active,
    known: mine && !!state.known && state.did === did,
    stripeConfigured,
    showStripe: stripeEnabled && stripeConfigured !== false,
    patreonUrl: PATREON_URL,
    starting,
    support,
    manage,
    retry,
  }
}

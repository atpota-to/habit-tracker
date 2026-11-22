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
 * - `support(plan)` ('monthly' | 'yearly') starts checkout, a full-page
 *   redirect; signed out it toasts instead. `manage()` opens the billing
 *   portal. Both toast an error rather than throw. Coming back to the page
 *   from the browser's cache (Back from Stripe) clears `starting`.
 * - `recheckSupportAfterCheckout()` (exported, for hooks/useSupportReturn)
 *   reads the status again a few times after a successful checkout, until it
 *   says active, since the webhook may land after the first read.
 *
 * Returns `{ supporter, isSupporter, stripeConfigured, showStripe,
 * patreonUrl, starting, support, manage }`. `supporter` is `{ active, tier,
 * source, sources }` or null, as the backend sends it: `source` is where the
 * latest active support came from ('stripe', 'apple' for the iOS app's App
 * Store subscription, 'patreon') and `sources` every provider active now.
 */

let shared = { did: null, supporter: null, stripeConfigured: null }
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
      // a status the backend answered may set `supporter` to null.
      emit({
        did,
        supporter: info.ok ? info.supporter : same ? shared.supporter : null,
        stripeConfigured: info.stripeConfigured != null ? info.stripeConfigured : same ? shared.stripeConfigured : null,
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
      if (shared.supporter) emit({ did: null, supporter: null, stripeConfigured: shared.stripeConfigured })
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
    (plan = 'monthly') => {
      if (!isAuthenticated) {
        pushToast('Sign in first to become a supporter.', 'info', 3000)
        return
      }
      try {
        setStarting(true)
        startCheckout(oauthClient, plan)
      } catch (e) {
        setStarting(false)
        pushToast(e?.message || 'Couldn’t start checkout. Try again.', 'error')
      }
    },
    [isAuthenticated, oauthClient],
  )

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
    stripeConfigured,
    showStripe: stripeEnabled && stripeConfigured !== false,
    patreonUrl: PATREON_URL,
    starting,
    support,
    manage,
  }
}

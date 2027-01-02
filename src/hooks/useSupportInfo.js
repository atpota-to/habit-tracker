import { useCallback, useEffect, useState, useSyncExternalStore } from 'react'
import { useAuth } from './useAuth.js'
import { keepSupportReading } from '../state/limitsStore.js'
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
 * - Every answer is also kept on this device (state/limitsStore.js), which is
 *   what the free limits go by (D-43); app/effects/LimitsWatcher.jsx asks at
 *   sign-in and as the app comes back, whatever page is open.
 * - `support(plan)` ('monthly' | 'yearly') starts checkout, a full-page
 *   redirect; signed out it toasts instead. `manage()` opens the billing
 *   portal. Both ask first when the trip would lose a change (useAuth.js#
 *   mayLeave) and toast an error rather than throw. Coming back to the page
 *   from the browser's cache (Back from Stripe) clears `starting`.
 * - `useSupportReading()` is the same reading with no read of its own and no
 *   actions, for the shell.
 * - `recheckSupportAfterCheckout()` (exported, for hooks/useSupportReturn)
 *   reads the status again a few times after a successful checkout, until it
 *   says active, since the webhook may land after the first read.
 *
 * Returns `{ supporter, isSupporter, stripeConfigured, showStripe, billing,
 * prices, groups, admin, patreonUrl, starting, support, manage }`. `groups` is how many
 * groups one may have on the app's own host without and with support (D-73).
 * `prices` is what the plans
 * cost at Stripe (utils/supportPitch.js#cleanPrices), null until a read says,
 * held in memory only, so a price shown was read this launch. `billing` is every support that
 * isn't over (what Delete account names), null when it couldn't be read, and
 * undefined until a read has come back. `supporter` is `{ active, tier,
 * source, sources }` or null: `source` the provider of the newest support
 * counted ('stripe', 'apple' or 'patreon', else 'anisota' or 'grant', full
 * access without paying, D-55, or 'invites', earned by bringing friends, D-77),
 * `sources` every provider whose support counts
 * now (docs/SUPPORTERS.md). `admin`: this account keeps the list of people
 * with full access. `invites`: the friends this account invited and what they
 * earn (utils/invites.js, D-77), null while unknown or not offered.
 */

let shared = { did: null, supporter: null, stripeConfigured: null, billing: undefined, prices: null, groups: null, admin: false, invites: null }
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
      if (info.ok) keepSupportReading(did, { limits: info.limits, active: !!info.supporter?.active, endedAt: info.supporter?.endedAt, via: info.supporter?.source, invites: info.invites })
      // A failed read (offline, a 503, a thrown fetch: `ok` false) is unknown,
      // not "not a supporter": it keeps what was known for this account, so a
      // supporter is never offered checkout again on a flaky connection. Only
      // a status the backend answered may set `supporter` to null.
      emit({
        did,
        supporter: info.ok ? info.supporter : same ? shared.supporter : null,
        stripeConfigured: info.stripeConfigured != null ? info.stripeConfigured : same ? shared.stripeConfigured : null,
        billing: info.billing || (same && shared.billing) || null,
        // The plans cost everyone the same, so a read that failed keeps the
        // last prices heard; an answer without any (Stripe switched off) clears them.
        prices: info.ok ? info.prices : shared.prices,
        groups: info.ok ? info.groups : shared.groups, // everyone's too
        admin: info.ok ? info.admin : same && shared.admin,
        invites: info.ok ? info.invites : same ? shared.invites : null,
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
/** How long ago the last read came back (ms). */
export const supportReadAge = () => Date.now() - lastRead
export const getSupportSnapshot = snapshot

/**
 * What the Support sheet offers a reading of this hook (pure, asserted by
 * scripts/check-referrals.mjs). The sheet checks them in this order:
 *   manageOnPatreon  support came through Patreon last, a Patreon link is
 *                    set, and no Stripe plan counts that Settings must still
 *                    let you cancel while Stripe is offered (the Terms
 *                    promise it): Manage on Patreon
 *   appStoreOnly     support through the App Store and none through Stripe:
 *                    it's changed in the Apple Account's settings, so no
 *                    button, a line saying so
 *   manageStripe     a Stripe plan counts and Stripe is offered: Manage your
 *                    support (Stripe's portal, which has nothing to open for
 *                    support through Patreon or the App Store alone)
 *   actions          whether the sheet has anything to press (otherwise a
 *                    supporter has only Done)
 * An older backend sends no `sources`: then `source` alone says what counts.
 */
export function supportSheetChoice({ isSupporter, supporter, showStripe, patreonUrl }) {
  const sources = Array.isArray(supporter?.sources) ? supporter.sources : supporter?.source ? [supporter.source] : []
  const manageStripe = isSupporter && showStripe && sources.includes('stripe')
  const manageOnPatreon = isSupporter && supporter?.source === 'patreon' && !!patreonUrl && !manageStripe
  const appStoreOnly = isSupporter && sources.includes('apple') && !sources.includes('stripe')
  const actions = isSupporter ? manageOnPatreon || manageStripe : showStripe || !!patreonUrl
  return { manageOnPatreon, appStoreOnly, manageStripe, actions }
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

/**
 * The shared reading as this account may see it, with no read of its own: for
 * what is drawn on every page (the shell's Support link), which must not add a
 * request to each launch. app/effects/LimitsWatcher.jsx asks at sign-in, so
 * the reading arrives all the same. Returns `{ supporter, isSupporter,
 * stripeConfigured, showStripe, billing, prices, groups, admin, invites,
 * heard, patreonUrl }`.
 */
export function useSupportReading() {
  const { isAuthenticated, session } = useAuth()
  const state = useSyncExternalStore(subscribe, snapshot, snapshot)
  const did = session?.did || null
  // Another account's reading never shows for this one.
  const mine = isAuthenticated && (!state.did || state.did === did)
  const supporter = mine ? state.supporter : null
  const stripeConfigured = state.stripeConfigured
  return {
    supporter,
    isSupporter: !!supporter?.active,
    stripeConfigured,
    showStripe: stripeEnabled && stripeConfigured !== false,
    billing: mine && state.did === did ? state.billing : undefined,
    prices: state.prices,
    groups: state.groups,
    admin: mine && state.did === did && state.admin === true,
    invites: mine && state.did === did ? state.invites : null,
    // An answer, or a read that failed, has come back for this account this launch.
    heard: mine && state.did === did,
    patreonUrl: PATREON_URL,
  }
}

export function useSupportInfo() {
  const { oauthClient, isAuthenticated, mayLeave } = useAuth()
  const reading = useSupportReading()
  const [starting, setStarting] = useState(false)

  useEffect(() => {
    if (!isAuthenticated) {
      if (shared.supporter || shared.admin) emit({ did: null, supporter: null, stripeConfigured: shared.stripeConfigured, billing: undefined, prices: shared.prices, groups: shared.groups, admin: false, invites: null })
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
      try {
        setStarting(true)
        if (await mayLeave()) await startCheckout(oauthClient, plan)
        else setStarting(false)
      } catch (e) {
        setStarting(false)
        pushToast(e?.message || 'Couldn’t start checkout. Try again.', 'error')
      }
    },
    [isAuthenticated, oauthClient, mayLeave],
  )

  const manage = useCallback(async () => {
    try {
      if (await mayLeave()) await openBillingPortal(oauthClient)
    } catch (e) {
      pushToast(e?.message || 'Couldn’t open billing. Try again.', 'error')
    }
  }, [oauthClient, mayLeave])

  return { ...reading, starting, support, manage }
}

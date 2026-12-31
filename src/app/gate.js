// The gate's decision, pure (app/AppRoot.jsx draws it; data-map §5.2):
//   booting      the session is resolving; or signed in with the first load
//                (no snapshot) still in flight; or signed in, online, with a
//                snapshot that looks like first run (an empty account, or a
//                first run left unfinished) and no load back yet this session
//   deleted      an account's data was deleted here and its done page hasn't
//                been read (state/deletionStore.js's note), whoever is in
//   signed-out   nobody is signed in
//   deleting     the account in use has a deletion begun and unfinished (its
//                flag), or this device still has to let go of one's copies:
//                before the store loads, before first run, at every address
//                (docs/design/account-deletion.md §4.2)
//   terms        the account has yet to accept this version of the terms
//                (utils/terms.js#termsDue over `auth.termsAccepted`, what
//                this launch's own session check said, D-39): before the
//                store's load is waited for and before first run. Unknown
//                (offline, a backend that keeps no acceptances) is never due
//   onboarding   first run: utils/onboarding.js#needsOnboarding (an empty
//                account a complete online load just confirmed), or a replay
//                (state/onboardingStore.js) is open
//   ready        the app
// `auth` is useAuth(), `store` the tracker store's state, `sync` syncStore's,
// `deletion` { note, clearing, flag }.
//
// Holding an empty snapshot is what stops Home painting and then being pulled
// into first run when the load lands (a tap in that window would lose its
// screen). The hold ends when any load comes back (`store.settledAt`, partial
// and failed included), or at once offline or with the backend unreachable
// (`auth.offline`), where first run never opens.
//
// Signed out, `signedOutView(pathname)` says what the address draws.
//
// After the launch update gate held the boot screen, the phase drawn stays
// 'booting' a moment past the gate's (`drawnPhase`) while the boot screen
// waits to dissolve into the app (app/useBootReveal.js).
import { looksFirstRun, needsOnboarding } from '../utils/onboarding.js'
import { termsDue } from '../utils/terms.js'
import { publicPageOf } from './nav.js'

export const GATE_PHASES = ['booting', 'deleted', 'signed-out', 'deleting', 'terms', 'onboarding', 'ready']

/** Is the account held still: no store, no watcher, no shortcut, no app update? */
export const phaseHolds = (phase) => phase === 'deleting' || phase === 'deleted'

/** An empty snapshot painted, online, with no load back yet this session. */
export function awaitingFirstLoad({ auth, store, sync }) {
  if (!store || store.status !== 'ready') return false
  if (store.loadedAt || store.settledAt) return false
  if (sync?.online === false || auth?.offline) return false
  return looksFirstRun(store)
}

export function gatePhase({ auth, store, sync, onboardingOpen, deletion }) {
  if (!auth.isReady) return 'booting'
  if (deletion?.note) return 'deleted'
  if (deletion?.clearing) return 'deleting'
  if (!auth.isAuthenticated) return 'signed-out'
  if (deletion?.flag) return 'deleting'
  if (termsDue(auth.termsAccepted)) return 'terms'
  if (store.status === 'idle' || store.status === 'loading') return 'booting'
  if (onboardingOpen || needsOnboarding(store, sync)) return 'onboarding'
  if (awaitingFirstLoad({ auth, store, sync })) return 'booting'
  return 'ready'
}

/**
 * What a signed-out address draws (the phase stays 'signed-out' for all four):
 *   'landing'         /, the landing (P6.1)
 *   'create-account'  /create-account
 *   'public'          a public page (nav.js#publicPageOf: a profile, a
 *                     tracker, a challenge, a check-in, the legal pages),
 *                     read-only, through
 *                     the routes in PublicLayout (P6.19)
 *   'sign-in'         any other address (a deep link, /sign-in), the sign-in,
 *                     which returns there after OAuth
 * A trailing slash, the query and the hash don't change the answer; an
 * empty segment inside the path or a malformed escape is the sign-in.
 */
export function signedOutView(pathname) {
  const path = String(pathname || '').split(/[?#]/)[0]
  const p = `/${path.replace(/^\/+|\/+$/g, '')}`
  if (p === '/') return 'landing'
  if (p === '/create-account') return 'create-account'
  // The address as it is: publicPageOf refuses `//profile/x`, which the
  // router doesn't match either.
  if (publicPageOf(path)) return 'public'
  return 'sign-in'
}

/**
 * How a flow's address (nav.js#flowOf: a check-in from its reminder, New
 * tracker) boots: 'flow', as the flow in FocusLayout, once someone may be
 * signed in (the session resolved, or this device had one); 'neutral', a
 * plain page, while nobody is known, since the sign-in may well be next;
 * null for any other address, or offline (BootScreen says why).
 */
export function flowBootShape({ auth, isFlow, offline, hadSession }) {
  if (!isFlow || offline) return null
  return auth.isReady || hadSession ? 'flow' : 'neutral'
}

/**
 * Whether any other address boots inside the app's chrome (the tab bar, the
 * sidebar): 'shell', or 'bare' when first run may be what comes next, so no
 * tabs show before it replaces them.
 *   the session resolving   'shell' for a device that had one (its snapshot
 *                           paints the app next), else 'bare'
 *   signed in, booting      'shell' once the store holds a preferences record
 *                           with `onboardedAt` (the load publishes it the
 *                           moment its read lands, before the rest), since
 *                           first run then never opens; 'bare' until then,
 *                           offline, and for an account that looks new
 * `store` is the tracker store's state.
 */
export function bootChrome({ auth, store, offline, hadSession }) {
  if (!auth?.isReady) return hadSession ? 'shell' : 'bare'
  if (offline) return 'bare'
  return store?.preferences?.value?.onboardedAt ? 'shell' : 'bare'
}

/**
 * The phase drawn: the gate's, or 'booting' while `reveal` holds the boot
 * screen to dissolve it into the app (app/useBootReveal.js: the launch update
 * gate held it, and the browser can draw the transition). A phase that is
 * still booting is drawn as it is.
 */
export function drawnPhase(phase, reveal) {
  return reveal && phase !== 'booting' ? 'booting' : phase
}

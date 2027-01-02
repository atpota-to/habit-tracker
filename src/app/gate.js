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
//                this launch's own session check said, D-40, or the last
//                one's where the app opened ahead of it): before the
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

// The ways in, the landing and the legal pages: a link away from every page a
// visitor sees.
const FOR_A_VISITOR = ['SignIn', 'CreateAccount', 'Landing', 'Privacy', 'Terms', 'Contact']
// What a shared page leads to besides.
const FROM_A_PUBLIC_PAGE = ['Profile', 'Tracker', 'Challenge', 'Activity']
const FROM_THE_UPDATES = ['News', 'NewsItem']
// The places and the sheet behind the plus between them (D-72), then what is
// opened from them most.
const FOR_AN_ACCOUNT = ['Home', 'Board', 'Friends', 'You', 'AddSheet', 'Tracker', 'Checkin', 'Trackers', 'Insights', 'CheckinDone', 'NewTracker', 'Notifications', 'Settings', 'TrackerSettings', 'Groups', 'Profile']

/**
 * The screens to load ahead once the one drawn has its own code (names in
 * screens.jsx, nearest first), so a move to one draws it and not its loading
 * frame: `{ names, rest }`, `rest` for every other screen of the app after
 * them. A visitor gets only what can be pressed to from the address they are
 * at; the app's own screens are behind the sign-in, which loads the page
 * again. First run comes right after the terms for a new account.
 */
export function screensAhead(phase, pathname) {
  if (phase !== 'signed-out') return { names: phase === 'terms' ? ['FirstRun', ...FOR_AN_ACCOUNT] : FOR_AN_ACCOUNT, rest: true }
  const page = publicPageOf(pathname)
  const from = page === 'updates' || page === 'update' ? FROM_THE_UPDATES : page && page !== 'legal' ? FROM_A_PUBLIC_PAGE : []
  return { names: [...FOR_A_VISITOR, ...from], rest: false }
}

/**
 * The screen (a name in screens.jsx) the gate itself draws at a signed-out
 * address, or null for a public page, which the route table draws.
 */
export function signedOutScreen(pathname) {
  return { landing: 'Landing', 'create-account': 'CreateAccount', 'sign-in': 'SignIn' }[signedOutView(pathname)] || null
}

/**
 * How a flow's address (nav.js#flowOf: a check-in from its reminder, New
 * tracker) boots: 'flow', as the flow in FocusLayout, once someone may be
 * signed in (the session resolved, or this device had one, or a sign-in has
 * just come back: `hadSession` is true for either); 'neutral', the splash,
 * while nobody is known, since the sign-in may well be next; null for any
 * other address, or offline (BootScreen says why).
 */
export function flowBootShape({ auth, isFlow, offline, hadSession }) {
  if (!isFlow || offline) return null
  return auth.isReady || hadSession ? 'flow' : 'neutral'
}

/**
 * The app's chrome around the boot screen at any other address:
 *   'shell'  all of it: the tab bar under 1000px, the sidebar from there
 *   'side'   the sidebar from 1000px and no tab bar under it: someone is
 *            signed in, or about to be, and first run may be what comes
 *            next. The tabs wait, so none show before first run replaces
 *            them; the sidebar is drawn all the same, since the page's
 *            shapes are the app's already and would jump 232px when it
 *            landed (owner, 2026-12-31: it was bare at both sizes)
 *   'bare'   none: nobody is known to be signed in (AppRoot's Gate draws
 *            the splash), or the device is offline with nothing to show
 *            (BootScreen says why)
 * By what is known:
 *   the session resolving   'shell' for a device that had one (its snapshot
 *                           paints the app next); 'side' when a sign-in has
 *                           just come back (`signingIn`); else 'bare'
 *   signed in, the store    the same two, by what the session's wait drew,
 *   not started yet         until this device's copy of the account has been
 *                           read (trackerStore#initTrackers): 'shell' with a
 *                           session before, else 'side'
 *   signed in, booting      'shell' once the store holds a preferences record
 *                           with `onboardedAt` (the load publishes it the
 *                           moment its read lands, before the rest), since
 *                           first run then never opens; 'side' until then
 *                           and for an account that looks new; 'bare' offline
 * `store` is the tracker store's state; `hadSession` what this device knew
 * as the page loaded (hooks/useAuth.js#hadSession).
 */
export function bootChrome({ auth, store, offline, hadSession, signingIn }) {
  if (!auth?.isReady) return hadSession ? 'shell' : signingIn ? 'side' : 'bare'
  if (store?.status === 'idle') return hadSession ? 'shell' : 'side'
  if (offline) return 'bare'
  return store?.preferences?.value?.onboardedAt ? 'shell' : 'side'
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

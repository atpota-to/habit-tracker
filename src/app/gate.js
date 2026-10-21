// The gate's decision, pure (app/AppRoot.jsx draws it; data-map §5.2):
//   booting      the session is resolving; or signed in with the first load
//                (no snapshot) still in flight; or signed in, online, with a
//                snapshot that looks like first run (an empty account, or a
//                first run left unfinished) and no load back yet this session
//   signed-out   nobody is signed in
//   onboarding   first run: utils/onboarding.js#needsOnboarding (an empty
//                account a complete online load just confirmed), or a replay
//                (state/onboardingStore.js) is open
//   ready        the app
// `auth` is useAuth(), `store` the tracker store's state, `sync` syncStore's.
//
// Holding an empty snapshot is what stops Home painting and then being pulled
// into first run when the load lands (a tap in that window would lose its
// screen). The hold ends when any load comes back (`store.settledAt`, partial
// and failed included), or at once offline or with the backend unreachable
// (`auth.offline`), where first run never opens.
//
// Signed out, `signedOutView(pathname)` says what the address draws.
import { looksFirstRun, needsOnboarding } from '../utils/onboarding.js'
import { publicPageOf } from './nav.js'

export const GATE_PHASES = ['booting', 'signed-out', 'onboarding', 'ready']

/** An empty snapshot painted, online, with no load back yet this session. */
export function awaitingFirstLoad({ auth, store, sync }) {
  if (!store || store.status !== 'ready') return false
  if (store.loadedAt || store.settledAt) return false
  if (sync?.online === false || auth?.offline) return false
  return looksFirstRun(store)
}

export function gatePhase({ auth, store, sync, onboardingOpen }) {
  if (!auth.isReady) return 'booting'
  if (!auth.isAuthenticated) return 'signed-out'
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
 *                     tracker, a challenge, a check-in), read-only, through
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

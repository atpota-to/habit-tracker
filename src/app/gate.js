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
import { looksFirstRun, needsOnboarding } from '../utils/onboarding.js'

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

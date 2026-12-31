// The screens, each its own lazily loaded chunk (React.lazy), so one broken
// screen cannot break the rest: a failed import or a render error stays
// inside that route (the route table's errorElement), and the shell around
// it keeps working. `Lazy` wraps one in a Suspense boundary whose fallback is
// the loading screen (data-screen="loading"); `preloadScreen(name)` fetches
// a flow's next screen ahead of time, and `preloadScreens()` all of them
// once the browser is idle after boot. A screen whose code is here draws at
// once, with no loading frame, so a page transition (app/viewTransitions.js)
// draws the screen itself; `screenReady` says whether it is.
import { Suspense, lazy } from 'react'
import BootScreen from './BootScreen.jsx'

const LOADERS = {
  Home: () => import('../screens/home/Home.jsx'),
  Checkin: () => import('../screens/checkin/Checkin.jsx'),
  CheckinDone: () => import('../screens/checkin/CheckinDone.jsx'),
  Checkins: () => import('../screens/checkins/Checkins.jsx'),
  CheckinSetup: () => import('../screens/checkins/CheckinSetup.jsx'),
  Trackers: () => import('../screens/trackers/Trackers.jsx'),
  Board: () => import('../screens/trackers/Board.jsx'),
  Area: () => import('../screens/area/Area.jsx'),
  Tracker: () => import('../screens/tracker/Tracker.jsx'),
  TrackerSettings: () => import('../screens/tracker/TrackerSettings.jsx'),
  NewTracker: () => import('../screens/create/NewTracker.jsx'),
  Friends: () => import('../screens/friends/Friends.jsx'),
  Activity: () => import('../screens/friends/Activity.jsx'),
  Groups: () => import('../screens/groups/Groups.jsx'),
  NewChallenge: () => import('../screens/groups/NewChallenge.jsx'),
  NewGroup: () => import('../screens/groups/NewGroup.jsx'),
  Challenge: () => import('../screens/challenge/Challenge.jsx'),
  Profile: () => import('../screens/profile/Profile.jsx'),
  You: () => import('../screens/you/You.jsx'),
  EditProfile: () => import('../screens/you/EditProfile.jsx'),
  Settings: () => import('../screens/settings/Settings.jsx'),
  Blocked: () => import('../screens/settings/Blocked.jsx'),
  Spaces: () => import('../screens/settings/Spaces.jsx'),
  Invites: () => import('../screens/settings/Invites.jsx'),
  DeleteAccount: () => import('../screens/settings/DeleteAccount.jsx'),
  DeletingAccount: () => import('../screens/settings/DeletingAccount.jsx'),
  Notifications: () => import('../screens/notifications/Notifications.jsx'),
  Achievements: () => import('../screens/achievements/Achievements.jsx'),
  Leaderboard: () => import('../screens/leaderboard/Leaderboard.jsx'),
  FirstRun: () => import('../screens/onboarding/FirstRun.jsx'),
  AcceptTerms: () => import('../screens/terms/AcceptTerms.jsx'),
  SignIn: () => import('../screens/auth/SignIn.jsx'),
  CreateAccount: () => import('../screens/auth/CreateAccount.jsx'),
  Privacy: () => import('../screens/legal/Privacy.jsx'),
  Terms: () => import('../screens/legal/Terms.jsx'),
  Contact: () => import('../screens/legal/Contact.jsx'),
  NotFound: () => import('../screens/notfound/NotFound.jsx'),
}

// Each screen's module once it has loaded. Its lazy() then gets a thenable
// that answers at once, so React draws it in the same render instead of
// suspending for a microtask on the loading screen.
const modules = {}

function loadScreen(name) {
  return LOADERS[name]().then((m) => (modules[name] = m))
}

export const S = Object.fromEntries(
  Object.keys(LOADERS).map((k) => [k, lazy(() => (modules[k] ? { then: (done) => done(modules[k]) } : loadScreen(k)))]),
)

const NAMES = new Map(Object.entries(S).map(([k, screen]) => [screen, k]))

/** Will this screen (one of S) draw at once, its code already here? */
export function screenReady(screen) {
  const name = NAMES.get(screen)
  return !!name && !!modules[name]
}

/**
 * Resolves once a screen's code is here, so it draws at once (the boot
 * screen's reveal waits on it: app/useBootReveal.js); at once for anything
 * that isn't one of S. Never rejects: the screen meets its own error when it
 * draws.
 */
export function whenScreenReady(screen) {
  const name = NAMES.get(screen)
  if (!name || modules[name]) return Promise.resolve()
  return loadScreen(name).then(
    () => {},
    () => {},
  )
}

/**
 * Start fetching a screen's chunk now, so a flow's next step is on hand when
 * it is needed (Checkin warms CheckinDone): after a deploy the old chunk
 * would be gone from the precache by the time the step opens. The module
 * loader caches it, so the screen's lazy() reuses it. Errors are left for the
 * screen to meet.
 */
export function preloadScreen(name) {
  if (LOADERS[name]) loadScreen(name).catch(() => {})
}

let preloading = false

/**
 * Every screen's chunk, together, at the first moment the browser is idle
 * after boot, once per visit (an installed app reads them from the service
 * worker's precache). Not while offline: a chunk that fails to load now could
 * fail again later.
 */
export function preloadScreens() {
  if (preloading || typeof window === 'undefined' || navigator.onLine === false) return
  preloading = true
  const idle = window.requestIdleCallback ? (cb) => window.requestIdleCallback(cb, { timeout: 1500 }) : (cb) => setTimeout(cb, 300)
  idle(() => {
    for (const name of Object.keys(LOADERS)) if (!modules[name]) loadScreen(name).catch(() => {})
  })
}

/** `shape`: BootScreen's, when the address doesn't say (first run's own). */
export function ScreenFallback({ shape }) {
  return <BootScreen name="loading" label="Loading" shape={shape} />
}

/**
 * One lazy screen inside its own Suspense boundary; extra props go to the
 * screen. `bootShape` sets the fallback's shape (BootScreen's `shape`).
 */
export function Lazy({ screen: Screen, bootShape, ...props }) {
  return (
    <Suspense fallback={<ScreenFallback shape={bootShape} />}>
      <Screen {...props} />
    </Suspense>
  )
}

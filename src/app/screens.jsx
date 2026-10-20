// The screens, each its own lazily loaded chunk (React.lazy), so one broken
// screen cannot break the rest: a failed import or a render error stays
// inside that route (the route table's errorElement), and the shell around
// it keeps working. `Lazy` wraps one in a Suspense boundary whose fallback is
// the loading screen (data-screen="loading"); `preloadScreen(name)` fetches
// a flow's next screen ahead of time.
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
  Notifications: () => import('../screens/notifications/Notifications.jsx'),
  Achievements: () => import('../screens/achievements/Achievements.jsx'),
  Leaderboard: () => import('../screens/leaderboard/Leaderboard.jsx'),
  FirstRun: () => import('../screens/onboarding/FirstRun.jsx'),
  SignIn: () => import('../screens/auth/SignIn.jsx'),
  CreateAccount: () => import('../screens/auth/CreateAccount.jsx'),
  NotFound: () => import('../screens/notfound/NotFound.jsx'),
}

export const S = Object.fromEntries(Object.entries(LOADERS).map(([k, load]) => [k, lazy(load)]))

/**
 * Start fetching a screen's chunk now, so a flow's next step is on hand when
 * it is needed (Checkin warms CheckinDone): after a deploy the old chunk
 * would be gone from the precache by the time the step opens. The module
 * loader caches it, so the screen's lazy() reuses it. Errors are left for the
 * screen to meet.
 */
export function preloadScreen(name) {
  LOADERS[name]?.().catch(() => {})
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

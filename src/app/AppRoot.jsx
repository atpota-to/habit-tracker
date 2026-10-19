// AppRoot: the root route's element. Two halves (data-map §5.2, §5.3):
//
// 1. The app-wide effects, mounted ABOVE the gate so they run on every page,
//    signed out and during first run included (fix 1): the router bridge,
//    scroll restoration, preferences sync (theme, haptics), the toast host,
//    the overlay host (which takes the store's Bluesky composer requests),
//    the level, goal and double-stop watchers, the celebration, the sign-in
//    prompt, the PWA updater, the foreground resync and the keyboard layer;
//    and the init calls (useBoot).
//
// 2. The gate, written on <html data-app> for the preview harness:
//      booting      the session is resolving (the shell around a loading
//                   screen for a returning user, else a bare one); or
//                   signed in with nothing to show yet: the first load (no
//                   snapshot, or an empty one) is in flight, a bare loading
//                   screen, which says so when the device is offline
//      signed-out   the sign-in (P2.10) at any address, or Create an account
//      onboarding   first run, in FocusLayout, while needsOnboarding holds
//                   (utils/onboarding.js: only after a complete online load)
//                   or a replay is open
//      ready        the routes: <Outlet/>, inside Shell or FocusLayout
import { useEffect } from 'react'
import { Outlet, ScrollRestoration, useLocation } from 'react-router-dom'
import { hadSession, useAuth } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { useForegroundResync, useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { useOnboarding } from '../state/onboardingStore.js'
import useIsoLayoutEffect from '../ui/useIsoLayoutEffect.js'
import { installKeyboard } from './keyboard.js'
import { overlaysBusy, useOverlays } from './overlays.js'
import RouterBridge from './effects/RouterBridge.jsx'
import PreferencesSync from './effects/PreferencesSync.jsx'
import Toaster from './effects/Toaster.jsx'
import LevelWatcher from './effects/LevelWatcher.jsx'
import GoalWatcher from './effects/GoalWatcher.jsx'
import ReconcileTimerWatcher from './effects/ReconcileTimerWatcher.jsx'
import Celebration from './effects/Celebration.jsx'
import SignInPrompt from './effects/SignInPrompt.jsx'
import LoadErrorPrompt from './effects/LoadErrorPrompt.jsx'
import { useBoot } from './effects/useBoot.js'
import OverlayHost from './OverlayHost.jsx'
import Shell from './Shell.jsx'
import FocusLayout from './FocusLayout.jsx'
import BootScreen from './BootScreen.jsx'
import { Lazy, S } from './screens.jsx'
import { gatePhase } from './gate.js'

function Gate({ phase, auth, sync }) {
  const { pathname } = useLocation()
  if (phase === 'booting') {
    // The shell's chrome only while a returning user's session resolves.
    // Signed in with no data to show (no snapshot, or an empty one waiting
    // for its first load) it may be first run, so the screen is bare rather
    // than flashing the tabs before first run replaces them; offline it
    // says why nothing loads.
    if (!auth.isReady) return hadSession() ? <Shell booting /> : <BootScreen />
    return <BootScreen offline={sync.online === false} />
  }
  if (phase === 'signed-out') return <Lazy screen={pathname === '/create-account' ? S.CreateAccount : S.SignIn} />
  if (phase === 'onboarding') {
    return (
      <FocusLayout>
        <Lazy screen={S.FirstRun} />
      </FocusLayout>
    )
  }
  return <Outlet />
}

export default function AppRoot() {
  const auth = useAuth()
  const store = useTrackers()
  const sync = useSync()
  const { open: onboardingOpen } = useOnboarding()
  const overlays = useOverlays()
  const phase = gatePhase({ auth, store, sync, onboardingOpen })

  useBoot()
  useForegroundResync()
  useEffect(() => installKeyboard(), [])
  useAppUpdater({ firstRun: phase === 'onboarding', busy: overlaysBusy(overlays) })

  useIsoLayoutEffect(() => {
    document.documentElement.setAttribute('data-app', phase)
  }, [phase])

  return (
    <>
      <RouterBridge />
      <ScrollRestoration />
      <PreferencesSync />
      <Toaster />
      <OverlayHost />
      <LevelWatcher />
      <GoalWatcher />
      <ReconcileTimerWatcher />
      <Celebration />
      <SignInPrompt />
      <LoadErrorPrompt />
      <Gate phase={phase} auth={auth} sync={sync} />
    </>
  )
}

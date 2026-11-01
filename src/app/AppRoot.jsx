// AppRoot: the root route's element. Two halves (data-map §5.2, §5.3):
//
// 1. The app-wide effects, mounted ABOVE the gate so they run on every page,
//    signed out and during first run included (fix 1): the router bridge,
//    the page transitions' bookkeeping, scroll restoration, preferences
//    sync (theme, haptics), the toast host, the overlay host (which takes
//    the store's Bluesky composer requests),
//    the level, goal and double-stop watchers, the celebration, the sign-in
//    prompt, the PWA updater, the foreground resync and the keyboard layer;
//    and the init calls (useBoot).
//
// 2. The gate, written on <html data-app> for the preview harness:
//      booting      the session is resolving (the shell around a loading
//                   screen for a returning user, else a bare one); or
//                   signed in with nothing to show yet: the first load (no
//                   snapshot, or an empty one) is in flight, the loading
//                   screen inside the shell once the account's preferences
//                   say it is set up, else bare (first run may be next),
//                   and it says so when the device is offline. A
//                   flow's address (a check-in opened from its reminder, New
//                   tracker) boots in FocusLayout, never inside the tabs,
//                   once someone may be signed in (a plain page before)
//      signed-out   the landing at / (P6.1), Create an account at
//                   /create-account, a public page (a profile, a tracker, a
//                   challenge, a check-in: P6.19) through the routes, which
//                   Shell draws in PublicLayout, and the sign-in at any other
//                   address (gate.js#signedOutView)
//      onboarding   first run, in FocusLayout, while needsOnboarding holds
//                   (utils/onboarding.js: only after a complete online load)
//                   or a replay is open
//      ready        the routes: <Outlet/>, inside Shell or FocusLayout
//
// AppRoot itself reads no store (only the session, through useBoot, which
// changes when you sign in or out or the backend drops or comes back), so a
// write (a log, a tap) doesn't redraw it and every effect under it. The gate's reader (GateRoot) is the one part
// that follows the tracker store, and it hands Gate only the phase and the
// boot chrome, so Gate redraws when those change, not on each write.
// Reminders (which read the store too) sit in their own leaf.
import { lazy, memo, useEffect } from 'react'
import { Outlet, ScrollRestoration, useLocation } from 'react-router-dom'
import { hadSession, useAuth } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { useAppReminders } from '../hooks/useReminders.js'
import { useForegroundResync, useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { useOnboarding } from '../state/onboardingStore.js'
import useIsoLayoutEffect from '../ui/useIsoLayoutEffect.js'
import { installKeyboard } from './keyboard.js'
import { overlaysBusy, useOverlays } from './overlays.js'
import RouterBridge from './effects/RouterBridge.jsx'
import PageTransitions from './effects/PageTransitions.jsx'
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
import { Lazy, S, preloadScreens } from './screens.jsx'
import { bootChrome, flowBootShape, gatePhase, signedOutView } from './gate.js'
import { flowOf } from './nav.js'

// The signed-out landing at / (P6.1): drawn by the gate, not a route.
const Landing = lazy(() => import('../screens/landing/Landing.jsx'))

// `chrome` is gate.js#bootChrome's answer, worked out by GateRoot while
// booting (null otherwise); `authReady` and `offline` are the session's and
// the device's state, as flowBootShape reads them.
const Gate = memo(function Gate({ phase, chrome, authReady, offline }) {
  const { pathname } = useLocation()
  if (phase === 'booting') {
    // The shell's chrome while a returning user's session resolves, and
    // signed in once the account is known to be set up (its preferences
    // say so, which the load publishes first: gate.js#bootChrome). Before
    // that, with no data to show (no snapshot, or an empty one waiting for
    // its first load), it may be first run, so the screen is bare rather
    // than flashing the tabs before first run replaces them; offline it
    // says why nothing loads. A flow is drawn as the flow (BootScreen), but
    // only for someone who may be signed in: with no session known on this
    // device the sign-in may well be next, so the page stays plain until
    // the session says.
    const flow = flowBootShape({ auth: { isReady: authReady }, isFlow: !!flowOf(pathname), offline, hadSession: hadSession() })
    if (flow === 'neutral') return <BootScreen shape="neutral" />
    if (flow === 'flow') {
      return (
        <FocusLayout>
          <BootScreen />
        </FocusLayout>
      )
    }
    if (chrome === 'shell') return <Shell booting />
    return <BootScreen offline={offline} />
  }
  if (phase === 'signed-out') {
    // / is the landing (P6.1); /create-account its own page; a public page
    // (P6.19) the route itself, so its params, RecordRoute and the screen's
    // error boundary work as signed in (Shell draws PublicLayout around
    // it); any other address (a deep link, /sign-in) the sign-in, which
    // returns there. While one of the three loads the page is plain: the
    // address's own shape would be the app's, signed in.
    const view = signedOutView(pathname)
    if (view === 'public') return <Outlet />
    const screen = view === 'landing' ? Landing : view === 'create-account' ? S.CreateAccount : S.SignIn
    return <Lazy screen={screen} bootShape="neutral" />
  }
  if (phase === 'onboarding') {
    return (
      <FocusLayout>
        <Lazy screen={S.FirstRun} bootShape="first-run" />
      </FocusLayout>
    )
  }
  return <Outlet />
})

// The gate's reader: the phase from the session, the tracker store, the
// connection, first run and the overlays, written on <html data-app>, and
// what follows from it (the background preload, the updater's hold). It
// follows the whole tracker store (gate.js reads its status, its load marks,
// whether it holds trackers or folders, and the preferences' onboardedAt),
// and draws nothing of its own beyond Gate.
function GateRoot() {
  const auth = useAuth()
  const store = useTrackers()
  const sync = useSync()
  const { open: onboardingOpen } = useOnboarding()
  const overlays = useOverlays()
  const phase = gatePhase({ auth, store, sync, onboardingOpen })
  const offline = !!auth.isReady && sync.online === false
  const chrome = phase === 'booting' ? bootChrome({ auth, store, offline, hadSession: hadSession() }) : null

  // Once the first screen is up the others load in the background, so a page
  // transition draws the next screen, not its loading frame.
  const booted = phase !== 'booting'
  useEffect(() => {
    if (booted) preloadScreens()
  }, [booted])
  useAppUpdater({ firstRun: phase === 'onboarding', busy: overlaysBusy(overlays) })

  useIsoLayoutEffect(() => {
    document.documentElement.setAttribute('data-app', phase)
  }, [phase])

  return <Gate phase={phase} chrome={chrome} authReady={!!auth.isReady} offline={offline} />
}

// Check-in reminders (P6.3): kept in step on every page, and a pressed one
// routed in the app. useAppReminders reads the store, so it is a leaf of its own.
function AppReminders() {
  useAppReminders()
  return null
}

export default function AppRoot() {
  useBoot()
  useForegroundResync()
  useEffect(() => installKeyboard(), [])

  return (
    <>
      <RouterBridge />
      <PageTransitions />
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
      <AppReminders />
      <GateRoot />
    </>
  )
}

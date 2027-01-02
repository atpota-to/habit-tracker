// AppRoot: the root route's element. Two halves (data-map §5.2, §5.3):
//
// 1. The app-wide effects, mounted ABOVE the gate so they run on every page,
//    signed out and during first run included (fix 1): the router bridge,
//    the page transitions' bookkeeping, scroll restoration, preferences
//    sync (theme, haptics), the toast host, the overlay host (which takes
//    the store's Bluesky composer requests),
//    the level, goal and double-stop watchers, the celebration, the sign-in
//    prompt, the free limits' reading, who invited a new account (D-73), the PWA updater, the foreground resync and the keyboard layer;
//    and the init calls (useBoot).
//
// 2. The gate, written on <html data-app> for the preview harness:
//      booting      the session is resolving (the shell around a loading
//                   screen for a returning user; for a sign-in that has
//                   just come back the sidebar from 1000px and no tab bar;
//                   else the splash: app/splash.js); or signed in with nothing to show
//                   yet: the first load (no snapshot, or an empty one) is
//                   in flight, the loading screen inside the shell once
//                   the account's preferences say it is set up, and until
//                   then with the sidebar but no tabs (first run may be
//                   next: gate.js#bootChrome), and it says so when the
//                   device is offline. A
//                   flow's address (a check-in opened from its reminder, New
//                   tracker) boots in FocusLayout, never inside the tabs,
//                   once someone may be signed in (a plain page before);
//                   or the launch update gate holds it (utils/updateGate.js:
//                   asking for a new build, or one installing, which then
//                   reloads behind this screen)
//      deleted      the done page of a deletion (its note is on this device)
//      deleting     an account's deletion, begun and unfinished: both in
//                   FocusLayout at every address but the legal pages, which
//                   open in PublicLayout. Nothing above that reads or
//                   writes the account runs meanwhile, and an app update
//                   waits (docs/design/account-deletion.md §4.2)
//      terms        Terms and privacy (D-40), in FocusLayout at every
//                   address but the legal pages, which open in PublicLayout
//                   so they can be read: the account has yet to accept this
//                   version of the terms. Before first run and the app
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
//    When the launch update gate held the boot screen, or the splash is on
//    the page as the gate moves on, it stays a moment past the gate's phase
//    and dissolves into the app (app/useBootReveal.js); the phase drawn, and
//    on <html data-app>, is booting until then.
import { useEffect, useSyncExternalStore } from 'react'
import { Outlet, ScrollRestoration, useLocation } from 'react-router-dom'
import { hadSession, signingIn, useAuth } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { useAppReminders } from '../hooks/useReminders.js'
import { useForegroundResync, useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { useOnboarding } from '../state/onboardingStore.js'
import { flaggedDids, takeSaid, useClearingDid, useDeletedNote, useDeletionFlag } from '../state/deletionStore.js'
import { pushToast } from '../state/toastStore.js'
import useIsoLayoutEffect from '../ui/useIsoLayoutEffect.js'
import { installKeyboard } from './keyboard.js'
import { overlaysBusy, useOverlays } from './overlays.js'
import { isUpdateHeld, sealUpdateGate, subscribeUpdateGate } from '../utils/updateGate.js'
import RouterBridge from './effects/RouterBridge.jsx'
import PageTransitions from './effects/PageTransitions.jsx'
import NewsSync from './effects/NewsSync.jsx'
import PreferencesSync from './effects/PreferencesSync.jsx'
import Toaster from './effects/Toaster.jsx'
import LevelWatcher from './effects/LevelWatcher.jsx'
import GoalWatcher from './effects/GoalWatcher.jsx'
import ReconcileTimerWatcher from './effects/ReconcileTimerWatcher.jsx'
import Celebration from './effects/Celebration.jsx'
import SignInPrompt from './effects/SignInPrompt.jsx'
import LoadErrorPrompt from './effects/LoadErrorPrompt.jsx'
import LimitsWatcher from './effects/LimitsWatcher.jsx'
import InviterPrompt from './effects/InviterPrompt.jsx'
import { useBoot } from './effects/useBoot.js'
import OverlayHost from './OverlayHost.jsx'
import Shell, { HELD } from './Shell.jsx'
import FocusLayout from './FocusLayout.jsx'
import BootScreen from './BootScreen.jsx'
import { Lazy, S, preloadScreens, whenScreenReady } from './screens.jsx'
import { bootChrome, flowBootShape, gatePhase, phaseHolds, screensAhead, signedOutScreen, signedOutView } from './gate.js'
import { flowOf, publicPageOf } from './nav.js'
import { screenAtPath } from './viewTransitions.js'
import { useBootReveal } from './useBootReveal.js'
import { endPrepaint } from './splash.js'
import { signInErrorWords } from '../screens/auth/authWords.js'

// The code of the screen a phase draws first at this address: for the boot
// screen's reveal to wait on (so it dissolves into the screen, not its
// loading frame), and for the other screens' code, which comes after it.
// Never rejects.
function screenCode(phase, pathname) {
  if (phase === 'onboarding') return whenScreenReady(S.FirstRun)
  if (phase === 'terms' && publicPageOf(pathname) !== 'legal') return whenScreenReady(S.AcceptTerms)
  if (phaseHolds(phase) && publicPageOf(pathname) !== 'legal') return whenScreenReady(S.DeletingAccount)
  const gates = phase === 'signed-out' && signedOutScreen(pathname)
  return whenScreenReady(gates ? S[gates] : screenAtPath(pathname))
}

function Gate({ phase, auth, store, online, deletion }) {
  const { pathname } = useLocation()
  if (phase === 'booting') {
    // Signed out and still booting: only the launch update gate holds that
    // (gatePhase reads signed-out at once), and the address's own shape
    // would be the signed-in app's, so the page is plain, as the signed-out
    // screens' own loading is.
    if (auth.isReady && !auth.isAuthenticated) return <BootScreen shape="neutral" />
    // An account being deleted, or just deleted: no tabs before its page.
    if (deletion.note || (!auth.isReady && flaggedDids().length) || deletion.flag) return <BootScreen shape="neutral" />
    // The shell's chrome while a returning user's session resolves, and
    // signed in once the account is known to be set up (its preferences
    // say so, which the load publishes first: gate.js#bootChrome). Before
    // that, with no data to show (no snapshot, or an empty one waiting for
    // its first load), it may be first run, so the tab bar waits rather
    // than flashing before first run replaces it; from 1000px the sidebar
    // is there all the same ('side'), so the page's shapes sit where the
    // app will draw them and nothing jumps when it lands. A sign-in that
    // has just come back gets the same while its session is checked.
    // Nobody known, it is the splash (no page shape to promise: the landing
    // or the sign-in may well be next); offline it says why nothing loads.
    // A flow is drawn as the flow (BootScreen), but only for someone who
    // may be signed in: with no session known on this device and none on
    // its way back the sign-in may well be next, so the page stays plain
    // until the session says.
    const offline = auth.isReady && online === false
    const known = hadSession()
    const flow = flowBootShape({ auth, isFlow: !!flowOf(pathname), offline, hadSession: known || signingIn() })
    if (flow === 'neutral') return <BootScreen shape="neutral" />
    if (flow === 'flow') {
      return (
        <FocusLayout>
          <BootScreen />
        </FocusLayout>
      )
    }
    const chrome = bootChrome({ auth, store, offline, hadSession: known, signingIn: signingIn() })
    if (chrome !== 'bare') return <Shell booting tabs={chrome === 'shell'} />
    return offline ? <BootScreen offline /> : <BootScreen shape="neutral" />
  }
  if (phaseHolds(phase)) {
    if (publicPageOf(pathname) === 'legal') return <Outlet context={HELD} />
    return (
      <FocusLayout>
        <Lazy screen={S.DeletingAccount} bootShape="neutral" done={phase === 'deleted'} did={deletion.clearing || auth.session?.did} />
      </FocusLayout>
    )
  }
  if (phase === 'signed-out') {
    // / is the landing (P6.1); /create-account its own page; a public page
    // (P6.19) the route itself, so its params, RecordRoute and the screen's
    // error boundary work as signed in (Shell draws PublicLayout around
    // it); any other address (a deep link, /sign-in) the sign-in, which
    // returns there. While one of the three loads the page is plain: the
    // address's own shape would be the app's, signed in.
    const screen = signedOutScreen(pathname)
    return screen ? <Lazy screen={S[screen]} bootShape="neutral" /> : <Outlet />
  }
  if (phase === 'terms') {
    // The pages it asks about open, so they can be read, and lead back here.
    if (publicPageOf(pathname) === 'legal') return <Outlet context={HELD} />
    return (
      <FocusLayout>
        <Lazy screen={S.AcceptTerms} bootShape="neutral" />
      </FocusLayout>
    )
  }
  if (phase === 'onboarding') {
    return (
      <FocusLayout>
        <Lazy screen={S.FirstRun} bootShape="first-run" />
      </FocusLayout>
    )
  }
  return <Outlet />
}

export default function AppRoot() {
  const auth = useAuth()
  const store = useTrackers()
  const online = useOnline()
  const { open: onboardingOpen } = useOnboarding()
  const overlays = useOverlays()
  const { pathname } = useLocation()
  const updateHeld = useSyncExternalStore(subscribeUpdateGate, isUpdateHeld, isUpdateHeld)
  const deletion = {
    note: useDeletedNote(),
    clearing: useClearingDid(),
    flag: useDeletionFlag(auth.isAuthenticated ? auth.session?.did : null),
  }
  const gate = updateHeld ? 'booting' : gatePhase({ auth, store, sync: { online }, onboardingOpen, deletion })
  // Whatever is drawn, from the first render that knows: nothing starts on an
  // account that is on its way out.
  const held = !!(deletion.note || deletion.clearing || deletion.flag)
  const phase = useBootReveal(gate, (next) => screenCode(next, pathname))

  // Words a deletion's own reload carried here (deletionStore#sayAfterReload).
  useEffect(() => {
    const said = takeSaid()
    if (said) pushToast(said, 'info', 8000)
  }, [])

  // A sign-in begun from a shared page comes back to it when it fails. The
  // page draws no sign-in, so a toast says what happened; the landing and the
  // sign-in say it themselves.
  const failed = phase === 'signed-out' ? auth.signInFailed : null
  useEffect(() => {
    if (failed && signedOutView(window.location.pathname) === 'public') pushToast(signInErrorWords(failed), 'error')
  }, [failed])

  useBoot({ held })
  useForegroundResync({ held })
  // Check-in reminders (P6.3): kept in step on every page, and a pressed one routed in the app.
  useAppReminders({ held })
  useEffect(() => (held ? undefined : installKeyboard()), [held])
  // Once the screen drawn has its own code, the ones that may be opened next
  // load in the background, so a page transition draws the next screen, not
  // its loading frame. Not before: they would share the line with it.
  const booted = phase !== 'booting'
  useEffect(() => {
    if (!booted) return undefined
    let here = true
    screenCode(phase, pathname).then(() => {
      const { names, rest } = screensAhead(phase, pathname)
      if (here) preloadScreens(names, { rest })
    })
    return () => {
      here = false
    }
  }, [booted, phase, pathname])
  // Once the app is drawn a late update waits for versionService, which
  // never reloads over a flow, first run or a draft. Before the paint, so
  // words a reload carried (updateGate.js) never show in the app (a reveal
  // has sealed it already).
  useIsoLayoutEffect(() => {
    if (booted) sealUpdateGate()
  }, [booted])
  useAppUpdater({ firstRun: phase === 'onboarding', busy: held || overlaysBusy(overlays) })

  useIsoLayoutEffect(() => {
    document.documentElement.setAttribute('data-app', phase)
  }, [phase])

  // The first frame is drawn: the splash index.html may have shown before
  // the app's code came stays only if that frame holds it (a child's layout
  // effect, which ran before this one).
  useIsoLayoutEffect(() => endPrepaint(), [])

  return (
    <>
      <RouterBridge />
      <PageTransitions />
      <ScrollRestoration />
      <Toaster />
      <OverlayHost />
      {!held && (
        <>
          <PreferencesSync />
          <NewsSync />
          <LevelWatcher />
          <GoalWatcher />
          <ReconcileTimerWatcher />
          <Celebration />
          <SignInPrompt />
          <LoadErrorPrompt />
          <LimitsWatcher />
          <InviterPrompt />
        </>
      )}
      <Gate phase={phase} auth={auth} store={store} online={online} deletion={deletion} />
    </>
  )
}

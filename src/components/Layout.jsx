import { useEffect, useMemo, useRef, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { useAuth, hadSession } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { useKeyboardInset } from '../hooks/useKeyboardInset.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { getHand } from '../utils/hand.js'
import { TABS, displayOrder } from '../utils/navConfig.js'
import { cx } from './mt/cx.js'
import TopBar from './mt/TopBar.jsx'
import Dock from './mt/Dock.jsx'
import Tabs from './mt/Tabs.jsx'
import Status from './mt/Status.jsx'
import RouterBridge from './RouterBridge.jsx'
import { initTrackers, useTrackers } from '../state/trackerStore.js'
import { initSpaces } from '../state/spaceStore.js'
import { initNotifications, useNotifications, unreadCount } from '../state/notificationStore.js'
import { useSync } from '../state/syncStore.js'
import { useClock } from '../state/clockStore.js'
import { useChrome } from '../state/chromeStore.js'
import { useOnboarding } from '../state/onboardingStore.js'
import Onboarding from './onboarding/Onboarding.jsx'
import Login from './Login.jsx'
import Toaster from './Toaster.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import RunningClockChip from './RunningClockChip.jsx'
import SettingsSync from './SettingsSync.jsx'
import LevelWatcher from './LevelWatcher.jsx'
import GoalWatcher from './GoalWatcher.jsx'
import ReconcileTimerWatcher from './ReconcileTimerWatcher.jsx'
import CelebrationOverlay from './CelebrationOverlay.jsx'
import AppRoutes from './AppRoutes.jsx'

export default function Layout() {
  const { isReady, isAuthenticated, session, oauthClient } = useAuth()
  // Read the store here (not just in child views) so we can decide whether to
  // show the first-run onboarding wizard. Hooks run unconditionally, above the
  // early returns below.
  const { status, trackers, folders, preferences } = useTrackers()
  const { open: onboardingOpen } = useOnboarding()

  // Auto-refresh when a new version is deployed (deferred while a flow page
  // with possible unsaved input is open).
  useAppUpdater()

  useEffect(() => {
    if (isAuthenticated && oauthClient?.agent && session?.did) {
      initTrackers(oauthClient.agent, session.did, session.handle)
      initNotifications(session.did)
      // atproto Spaces: probe in the background. Nothing waits on it — the app
      // is fully usable on the public network, and the Spaces surfaces appear
      // only if this comes back supported.
      initSpaces(oauthClient, session.did)
    }
  }, [isAuthenticated, oauthClient, session])

  // While the session resolves, returning users boot straight into the real
  // chrome with a skeleton page — no chrome-less flash on PWA launch. First-time
  // / logged-out visitors get a minimal splash before the landing page.
  if (!isReady) {
    return hadSession() ? <Shell override={<PageSkeleton />} /> : <BootSplash />
  }
  if (!isAuthenticated) return <Login />

  // First-run onboarding: auto-launch ONLY for a genuinely new, empty account
  // that hasn't seen it — gated on the store being loaded (so onboardedAt is
  // known). This deliberately excludes existing users whose preferences predate
  // the onboardedAt flag, and avoids a warm-cache flash. Once shown, the wizard
  // latches itself open via onboardingStore, so it stays mounted through its
  // outro even after seeding adds trackers (which would otherwise clear this).
  // Replay from Settings / the empty Trackers state also rides onboardingStore.
  const needsOnboarding =
    status === 'ready' &&
    !preferences?.value?.onboardedAt &&
    trackers.length === 0 &&
    folders.length === 0
  if (onboardingOpen || needsOnboarding) return <Onboarding />

  return <Shell />
}

// Page-to-page motion (docs/multitrack.md §A.5). A page you OPEN slides in
// from the right over the one you came from and slides out again on Back:
// that is a view transition the router starts for navigations that asked for
// one (`viewTransition: true` — every open in state/uiStore.js, every Row and
// Btn link, every BackLink) and the CSS in 00-base.css animates, keyed on the
// direction RouterBridge writes on the document root. A tab switch is
// lateral, not a push: it keeps the plain opacity fade that is `.mt-page`'s
// own (02-layout.css). Keying <main> on the pathname makes a route change
// re-run it, and 00-base.css's reduced-motion block zeroes both. No animation
// library is in the tree.
//
// It renders the <main> element itself, so the page classes the chrome spec
// asks for (`mt-page--flush`, `mt-page--insp`) sit on the element whose
// children ARE the screen — an insp screen returns its column and its
// inspector as a fragment and the grid finds both.
function RoutedPages({ location, className }) {
  const ref = useRef(null)
  // A new page takes focus (so a screen reader and the keyboard land on it
  // after a push or a pop) unless the page already put it somewhere itself —
  // a composer's autoFocus field, the wizard's first control.
  useEffect(() => {
    const el = ref.current
    if (!el) return
    const active = document.activeElement
    if (active && active !== document.body && el.contains(active)) return
    el.focus({ preventScroll: true })
  }, [location.pathname])
  return (
    <main key={location.pathname} ref={ref} tabIndex={-1} className={className}>
      <AppRoutes location={location} />
    </main>
  )
}

// Is `to` the active tab given the current page path? Tabs are exact routes;
// '/' must match exactly (not every path).
function tabActive(to, activePath, alsoActive) {
  // A tab is active on its own path or on any of its `alsoActive` paths (the
  // Log keeps Tracks lit) — one line, everything else unchanged.
  if (Array.isArray(alsoActive) && alsoActive.includes(activePath)) return true
  return to === '/' ? activePath === '/' : activePath === to
}

// The default top-bar title: the route's own word, in caps (.mt-caps--l
// uppercases it). A screen that declares a title through the chrome store
// replaces this — "WEEK 38", "SOLO · TIME" — but an unconverted screen still
// gets a named bar instead of an empty one.
const EXTRA_TITLES = { '/settings': 'Settings', '/leaderboard': 'Leaderboard' }

function routeTitle(path) {
  if (EXTRA_TITLES[path]) return EXTRA_TITLES[path]
  const tab = Object.values(TABS).find((t) => tabActive(t.to, path, t.alsoActive))
  return tab ? tab.short || tab.label : 'Multitrack'
}

// The app shell — MULTITRACK §C.1 / §C.2.
//
// It renders the chrome exactly ONCE, outside the page motion: a TopBar at
// the top, the running-clock strip under it, the page, and at the bottom the
// Dock (phone) or a .mt-desk-foot (desktop: the screen's action row at the
// left, the five nav words at the right — Desktop-Timeline.dc.html). What goes
// IN the bars comes from `state/chromeStore.js`, which each screen fills
// through `hooks/useChrome.js` — a page that used to be a sheet through
// `components/PageFrame.jsx`. There are no overlays: everything you open is
// a page with an address (§C.3).
//
// STICKY, not fixed — the document is the scroll region and `--scroll-buffer`
// keeps iOS from reflowing the dock (see 00-base.css).
function Shell({ override }) {
  const location = useLocation()
  const isMobile = useIsMobile()
  const desktop = !isMobile
  const path = location.pathname

  const chrome = useChrome()
  // The keyboard lifts the dock (`--kb`), so a page's primary stays reachable
  // while its field is being typed in.
  useKeyboardInset()
  const { preferences } = useTrackers()
  const prefs = preferences?.value
  const hand = prefs?.hand || getHand()
  const order = displayOrder(prefs?.navOrder, hand)
  const { items, lastSeen } = useNotifications()
  const unread = unreadCount(items, lastSeen)
  const { online, pending, syncing } = useSync()

  // The document is the scroll region and the page container persists across
  // route changes, so a page change would otherwise inherit the previous
  // page's scroll offset. Reset to the top whenever the page changes.
  useEffect(() => {
    window.scrollTo(0, 0)
  }, [path])

  // --dock-h. `Dock` derives it from the rows it was given (a calc() of the row
  // tokens — see Dock.jsx) and hands it back here; the shell owns where it is
  // written. §C.1 says .mt-app, and it also goes on the document root, because
  // the toaster and the other fixed overlays live OUTSIDE .mt-app and have to
  // resolve the same band.
  const [dockH, setDockH] = useState('var(--tabs-h)')
  const band = desktop ? '0px' : dockH
  // The running-clock strip: on desktop it is in flow under the top bar,
  // and anything else that sticks (the Log's column heads, the inspector)
  // has to clear it; on a phone it is the dock's first row, at the thumb
  // with the Stop word (§C.1), and the dock measures it into --dock-h. A
  // screen whose own transport already carries Stop declares
  // `clockStrip: false` and the strip is not drawn there at all — Week.dc.html
  // and Log.dc.html have none, and on desktop it would duplicate the
  // inspector's selected-clip block.
  const { running: clockRunning } = useClock()
  const showClock = chrome.clockStrip !== false
  const running = clockRunning && showClock
  // The strip is `min-height: var(--tap)` with a 1px bottom border and
  // `box-sizing: border-box`, so --tap IS its rendered height. Adding the
  // border again pushed everything that sticks under it 1px too low, and a
  // sliver of the scrolled row showed through the gap (the Log's column
  // heads, most visibly). On a phone nothing sits under the bar.
  const clockH = running && desktop ? 'var(--tap)' : '0px'
  useEffect(() => {
    const root = document.documentElement
    root.style.setProperty('--dock-h', band)
    return () => root.style.removeProperty('--dock-h')
  }, [band])

  useEffect(() => {
    const root = document.documentElement
    root.style.setProperty('--clock-h', clockH)
    return () => root.style.removeProperty('--clock-h')
  }, [clockH])

  // §C.1: a screen declares which page shape it wants — `flush` (a timeline
  // or a ledger places its own columns and bleeds to both edges) and `insp`
  // (the desktop 1fr | --insp-w grid). The shell owns the class, so no screen
  // cancels the gutter with a negative margin.
  const pageSpec = String(chrome.page || '')
  const pageCls = cx(
    'mt-page',
    pageSpec.includes('flush') && 'mt-page--flush',
    pageSpec.includes('insp') && 'mt-page--insp',
    pageSpec.includes('narrow') && 'mt-page--narrow',
    pageSpec.includes('bottom') && 'mt-page--bottom'
  )

  const tabItems = useMemo(
    () =>
      order
        .map((key) => TABS[key])
        .filter(Boolean)
        .map((t) => ({
          key: t.key,
          to: t.to,
          label: t.short || t.label,
          active: tabActive(t.to, path, t.alsoActive),
          count: t.key === 'profile' ? unread : 0,
        })),
    [order, path, unread]
  )

  const deskNav = desktop ? (
    <>
      {tabItems.map((t) => (
        <Link key={t.key} to={t.to} aria-current={t.active ? 'page' : undefined}>
          {t.label}
          {t.count > 0 ? <span className="mt-tab-count"> · {t.count > 9 ? '9+' : t.count}</span> : null}
        </Link>
      ))}
    </>
  ) : null

  // A flow you are inside (the wizard, a composer) hides the tab row: its
  // way out is in the bar and its action is in the dock (§C.1 `tabs`).
  const showTabs = chrome.tabs !== false

  return (
    <>
      <RouterBridge />
      <div className="mt-app" style={{ '--dock-h': band, '--clock-h': clockH }}>
        <TopBar
          desktop={desktop}
          title={chrome.title || (chrome.left ? undefined : routeTitle(path))}
          left={chrome.left}
          centre={chrome.centre}
          right={chrome.right}
          status={<Status online={online} pending={pending} syncing={syncing} />}
        />

        {/* One-clock-per-account telltale. Desktop: in flow directly under
            the bar. Phone: the dock's first row, below. Renders nothing when
            idle either way. */}
        {showClock && desktop ? <RunningClockChip /> : null}

        {/* The boot skeleton IS a multitrack, and a multitrack is flush: it
            places its own columns and bleeds to both edges (§C.1). */}
        {override ? (
          <main className="mt-page mt-page--flush">{override}</main>
        ) : (
          <RoutedPages location={location} className={pageCls} />
        )}

        {desktop ? (
          <div className="mt-desk-foot">
            {chrome.act}
            <nav className="mt-desk-nav" aria-label="Sections">
              {deskNav}
            </nav>
          </div>
        ) : (
          <Dock
            clock={showClock && clockRunning ? <RunningClockChip /> : null}
            act={chrome.act}
            zoom={chrome.zoom}
            tabs={showTabs ? <Tabs items={tabItems} /> : null}
            onHeight={setDockH}
          />
        )}
      </div>

      {/* Fixed overlays live OUTSIDE .mt-app so nothing can clip them. */}
      <SettingsSync />
      <LevelWatcher />
      <GoalWatcher />
      <ReconcileTimerWatcher />
      <CelebrationOverlay />
      <Toaster />
    </>
  )
}

// Page-area loading state — bones at the real heights, so the swap doesn't
// shift. Mirrors the home screen: the ruler line, then six track lanes.
function PageSkeleton() {
  return <TrackersSkeleton />
}

// Minimal splash for first-time / logged-out visitors — the landing page follows
// within a moment, so this just holds the paper without flashing chrome.
function BootSplash() {
  return <div className="mt-app" aria-hidden="true" />
}

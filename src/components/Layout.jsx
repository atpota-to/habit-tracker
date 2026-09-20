import { useCallback, useEffect, useMemo, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { useAuth, hadSession } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { getHand } from '../utils/hand.js'
import { TABS, displayOrder } from '../utils/navConfig.js'
import { classifyLocation } from '../utils/sheetRoutes.js'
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
import { useUI, closeSheet } from '../state/uiStore.js'
import { useOnboarding } from '../state/onboardingStore.js'
import Onboarding from './onboarding/Onboarding.jsx'
import Login from './Login.jsx'
import Toaster from './Toaster.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import CreateTrackerSheet from './CreateTrackerSheet.jsx'
import TrackerDetailSheet from './TrackerDetailSheet.jsx'
import HistorySheet from './HistorySheet.jsx'
import QuickLogSheet from './QuickLogSheet.jsx'
import QuickLogEditor from './QuickLogEditor.jsx'
import FolderSheet from './FolderSheet.jsx'
import CreateChallengeSheet from './CreateChallengeSheet.jsx'
import ChallengeDetailSheet from './ChallengeDetailSheet.jsx'
import ActivityDetailSheet from './ActivityDetailSheet.jsx'
import UserProfileSheet from './UserProfileSheet.jsx'
import LogComposerSheet from './LogComposerSheet.jsx'
import FormComposerSheet from './FormComposerSheet.jsx'
import TimeEntrySheet from './TimeEntrySheet.jsx'
import GameScorecardSheet from './GameScorecardSheet.jsx'
import ReconcileTimerSheet from './ReconcileTimerSheet.jsx'
import RunningClockChip from './RunningClockChip.jsx'
import LogDetailSheet from './LogDetailSheet.jsx'
import NotificationsSheet from './NotificationsSheet.jsx'
import ModerationSheet from './ModerationSheet.jsx'
import ReportSheet from './ReportSheet.jsx'
import BlockedAccountsSheet from './BlockedAccountsSheet.jsx'
import CreateGroupSheet from './CreateGroupSheet.jsx'
import SpaceMembersSheet from './SpaceMembersSheet.jsx'
import AchievementsSheet from './AchievementsSheet.jsx'
import EditProfileSheet from './EditProfileSheet.jsx'
import BskyComposeSheet from './BskyComposeSheet.jsx'
import DashboardSheet from './DashboardSheet.jsx'
import WidgetSheet from './WidgetSheet.jsx'
import SettingsSync from './SettingsSync.jsx'
import LevelWatcher from './LevelWatcher.jsx'
import LevelUpSheet from './LevelUpSheet.jsx'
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

  // Auto-refresh when a new version is deployed (deferred while a sheet is open).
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

// Page-to-page motion: a plain opacity fade, one --dur-2 long. No pan, no
// parallax, no blur — a value settles, it does not perform. The animation is
// `.mt-page`'s own (02-layout.css, §A.5); keying <main> on the pathname makes
// a route change re-run it, and 00-base.css's reduced-motion block zeroes it.
// No animation library is in the tree.
//
// `baseLoc` is the location the page tree should resolve to: in sheet-overlay
// mode the retained background page (so the page underneath a sheet is
// preserved), otherwise the real location.
//
// It renders the <main> element itself, so the page classes the chrome spec
// asks for (`mt-page--flush`, `mt-page--insp`) sit on the element whose
// children ARE the screen — an insp screen returns its column and its
// inspector as a fragment and the grid finds both.
function RoutedPages({ baseLoc, className }) {
  return (
    <main key={baseLoc.pathname} className={className}>
      <AppRoutes location={baseLoc} />
    </main>
  )
}

// Is `to` the active tab given the current underlying page path? Tabs are exact
// routes; '/' must match exactly (not every path).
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
// It renders the chrome exactly ONCE, outside the page crossfade: a TopBar at
// the top, the running-clock strip under it, the page, and at the bottom the
// Dock (phone) or a .mt-desk-foot (desktop: the screen's action row at the
// left, the five nav words at the right — Desktop-Timeline.dc.html). What goes
// IN the bars comes from `state/chromeStore.js`, which each screen fills
// through `hooks/useChrome.js`.
//
// STICKY, not fixed — the document is the scroll region and `--scroll-buffer`
// keeps iOS from reflowing the dock (see 00-base.css).
function Shell({ override }) {
  const location = useLocation()
  const isMobile = useIsMobile()
  const desktop = !isMobile
  // Which location the page tree resolves to: in sheet-overlay mode the retained
  // background page, otherwise the real location. Everything chrome-related (scroll
  // reset, active tab, the Settings word) keys off THIS, not the raw location —
  // so opening a sheet doesn't drop the active tab or scroll the page.
  const { mode } = classifyLocation(location, isMobile)
  const baseLoc = mode === 'overlay' ? location.state?.background || { pathname: '/' } : location
  const basePath = baseLoc.pathname

  const chrome = useChrome()
  const { preferences } = useTrackers()
  const prefs = preferences?.value
  const hand = prefs?.hand || getHand()
  const order = displayOrder(prefs?.navOrder, hand)
  const { items, lastSeen } = useNotifications()
  const unread = unreadCount(items, lastSeen)
  const { online, pending, syncing } = useSync()

  // The document is the scroll region and the page container persists across
  // route changes, so a tab switch would otherwise inherit the previous page's
  // scroll offset. Reset to the top whenever the underlying page changes.
  useEffect(() => {
    window.scrollTo(0, 0)
  }, [basePath])

  // --dock-h. `Dock` derives it from the rows it was given (a calc() of the row
  // tokens — see Dock.jsx) and hands it back here; the shell owns where it is
  // written. §C.1 says .mt-app, and it also goes on the document root, because
  // the toaster and the other fixed overlays live OUTSIDE .mt-app and have to
  // resolve the same band.
  const [dockH, setDockH] = useState('var(--tabs-h)')
  const band = desktop ? '0px' : dockH
  // The running-clock strip is in flow under the top bar; anything else that
  // sticks (the Log's column heads, the desktop inspector) has to clear it.
  // A screen whose own transport already carries Stop declares
  // `clockStrip: false` and the strip is not drawn there at all (§C.1) —
  // Week.dc.html and Log.dc.html have none, and on desktop it would duplicate
  // the inspector's selected-clip block.
  const { running: clockRunning } = useClock()
  const showClock = chrome.clockStrip !== false
  const running = clockRunning && showClock
  // The strip is `min-height: var(--tap)` with a 1px bottom border and
  // `box-sizing: border-box`, so --tap IS its rendered height. Adding the
  // border again pushed everything that sticks under it 1px too low, and a
  // sliver of the scrolled row showed through the gap (the Log's column
  // heads, most visibly).
  const clockH = running ? 'var(--tap)' : '0px'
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
    pageSpec.includes('insp') && 'mt-page--insp'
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
          active: tabActive(t.to, basePath, t.alsoActive),
          count: t.key === 'profile' ? unread : 0,
        })),
    [order, basePath, unread]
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

  return (
    <>
      <RouterBridge />
      <div className="mt-app" style={{ '--dock-h': band, '--clock-h': clockH }}>
        <TopBar
          desktop={desktop}
          title={chrome.title || (chrome.left ? undefined : routeTitle(basePath))}
          left={chrome.left}
          centre={chrome.centre}
          right={chrome.right}
          status={<Status online={online} pending={pending} syncing={syncing} />}
        />

        {/* One-clock-per-account telltale, in flow directly under the bar:
            shows while a Time session runs anywhere in the app, renders
            nothing when idle. */}
        {showClock ? <RunningClockChip /> : null}

        {/* The boot skeleton IS a multitrack, and a multitrack is flush: it
            places its own columns and bleeds to both edges (§C.1). */}
        {override ? (
          <main className="mt-page mt-page--flush">{override}</main>
        ) : (
          <RoutedPages baseLoc={baseLoc} className={pageCls} />
        )}

        {desktop ? (
          <div className="mt-desk-foot">
            {chrome.act}
            <nav className="mt-desk-nav" aria-label="Sections">
              {deskNav}
            </nav>
          </div>
        ) : (
          <Dock act={chrome.act} zoom={chrome.zoom} tabs={<Tabs items={tabItems} />} onHeight={setDockH} />
        )}
      </div>

      {/* Fixed overlays live OUTSIDE .mt-app so nothing can clip them. */}
      <Sheets />
      <LevelUpSheet />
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

// One shared flat scrim behind whichever sheet is open. It persists across
// sheet-to-sheet swaps (only fading out when the last sheet closes), so an
// outgoing sheet's slide animates over it instead of being occluded by the
// incoming sheet's own backdrop. It also owns the body-scroll lock + Escape.
//
// It is always mounted and toggles `--open`: the fade out is the class's own
// opacity transition, so the dim is still there while the panel slides away.
function SheetBackdrop({ show, onClose }) {
  useEffect(() => {
    if (!show) return
    const onKey = (e) => {
      if (e.key === 'Escape') onClose()
    }
    document.addEventListener('keydown', onKey)
    const prev = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.removeEventListener('keydown', onKey)
      document.body.style.overflow = prev
    }
  }, [show, onClose])

  return <div className={cx('mt-sheet-scrim', show && 'mt-sheet-scrim--open')} onClick={onClose} aria-hidden="true" />
}

function Sheets() {
  const { sheet } = useUI()
  const close = useCallback(() => closeSheet(), [])
  return (
    <>
      <SheetBackdrop show={!!sheet} onClose={close} />
      <QuickLogSheet open={sheet?.type === 'quicklog'} onClose={closeSheet} />
      <QuickLogEditor open={sheet?.type === 'quicklogEdit'} onClose={closeSheet} />
      <FolderSheet open={sheet?.type === 'folder'} uri={sheet?.type === 'folder' ? sheet.uri : null} onClose={closeSheet} />
      <CreateChallengeSheet
        open={sheet?.type === 'challengeCreate'}
        uri={sheet?.type === 'challengeCreate' ? sheet.uri : null}
        invite={sheet?.type === 'challengeCreate' ? sheet.invite : null}
        onClose={closeSheet}
      />
      <ChallengeDetailSheet open={sheet?.type === 'challengeDetail'} uri={sheet?.type === 'challengeDetail' ? sheet.uri : null} onClose={closeSheet} />
      <ActivityDetailSheet
        open={sheet?.type === 'activity'}
        uri={sheet?.type === 'activity' ? sheet.uri : null}
        item={sheet?.type === 'activity' ? sheet.item : null}
        onClose={closeSheet}
      />
      <UserProfileSheet
        open={sheet?.type === 'userProfile'}
        did={sheet?.type === 'userProfile' ? sheet.did : null}
        actor={sheet?.type === 'userProfile' ? sheet.actor : null}
        tab={sheet?.type === 'userProfile' ? sheet.tab : null}
        onClose={closeSheet}
      />
      <LogDetailSheet open={sheet?.type === 'log'} item={sheet?.type === 'log' ? sheet.item : null} onClose={closeSheet} />
      <LogComposerSheet
        open={sheet?.type === 'logComposer'}
        uri={sheet?.type === 'logComposer' ? sheet.uri : null}
        rkey={sheet?.type === 'logComposer' ? sheet.rkey : null}
        onClose={closeSheet}
      />
      <FormComposerSheet
        open={sheet?.type === 'formComposer'}
        uri={sheet?.type === 'formComposer' ? sheet.uri : null}
        rkey={sheet?.type === 'formComposer' ? sheet.rkey : null}
        from={sheet?.type === 'formComposer' ? sheet.from : null}
        onClose={closeSheet}
      />
      <GameScorecardSheet
        open={sheet?.type === 'scorecard'}
        uri={sheet?.type === 'scorecard' ? sheet.uri : null}
        rkey={sheet?.type === 'scorecard' ? sheet.rkey : null}
        onClose={closeSheet}
      />
      <TimeEntrySheet
        open={sheet?.type === 'timeEntry'}
        uri={sheet?.type === 'timeEntry' ? sheet.uri : null}
        rkey={sheet?.type === 'timeEntry' ? sheet.rkey : null}
        onClose={closeSheet}
      />
      <ReconcileTimerSheet open={sheet?.type === 'reconcileTimer'} onClose={closeSheet} />
      <NotificationsSheet open={sheet?.type === 'notifications'} onClose={closeSheet} />
      <ModerationSheet open={sheet?.type === 'moderation'} target={sheet?.type === 'moderation' ? sheet.target : null} onClose={closeSheet} />
      <ReportSheet open={sheet?.type === 'report'} target={sheet?.type === 'report' ? sheet.target : null} onClose={closeSheet} />
      <BlockedAccountsSheet open={sheet?.type === 'blockedAccounts'} onClose={closeSheet} />
      <CreateGroupSheet open={sheet?.type === 'createGroup'} onClose={closeSheet} />
      <SpaceMembersSheet open={sheet?.type === 'spaceMembers'} space={sheet?.space} onClose={closeSheet} />
      <AchievementsSheet open={sheet?.type === 'achievements'} onClose={closeSheet} />
      <EditProfileSheet open={sheet?.type === 'editProfile'} onClose={closeSheet} />
      <BskyComposeSheet open={sheet?.type === 'bskyCompose'} payload={sheet?.type === 'bskyCompose' ? sheet.payload : null} onClose={closeSheet} />
      <DashboardSheet open={sheet?.type === 'dashboardEdit'} uri={sheet?.type === 'dashboardEdit' ? sheet.uri : null} onClose={closeSheet} />
      <WidgetSheet
        open={sheet?.type === 'widgetEdit'}
        dashboardUri={sheet?.type === 'widgetEdit' ? sheet.dashboardUri : null}
        uri={sheet?.type === 'widgetEdit' ? sheet.uri : null}
        onClose={closeSheet}
      />
      <CreateTrackerSheet open={sheet?.type === 'create'} onClose={closeSheet} />
      <TrackerDetailSheet open={sheet?.type === 'detail'} uri={sheet?.type === 'detail' ? sheet.uri : null} onClose={closeSheet} />
      <HistorySheet open={sheet?.type === 'history'} uri={sheet?.type === 'history' ? sheet.uri : null} onClose={closeSheet} />
    </>
  )
}

// Minimal splash for first-time / logged-out visitors — the landing page follows
// within a moment, so this just holds the paper without flashing chrome.
function BootSplash() {
  return <div className="mt-app" aria-hidden="true" />
}

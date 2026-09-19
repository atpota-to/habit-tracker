import { useEffect, useState } from 'react'
import { motion, AnimatePresence, useReducedMotion } from 'motion/react'
import { Link, useLocation } from 'react-router-dom'
import { Plus, Bell, Sun, Moon, Settings, CloudOff, RefreshCw, Award } from 'lucide-react'
import { useAuth, hadSession } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { getMode, setThemeChoice } from '../utils/theme.js'
import { getHand } from '../utils/hand.js'
import { TABS, displayOrder, canonicalOrder } from '../utils/navConfig.js'
import { classifyLocation } from '../utils/sheetRoutes.js'
import { haptic } from '../utils/haptics.js'
import { cx } from '../utils/grain.js'
import RouterBridge from './RouterBridge.jsx'
import Dock, { Tab, DockAction } from './grain/Dock.jsx'
import Btn from './grain/Btn.jsx'
import Skeleton from './grain/Skeleton.jsx'
import { EASE_OUT, DUR_SHEET } from './grain/constants.js'
import { initTrackers, savePreferences, useTrackers } from '../state/trackerStore.js'
import { initSpaces } from '../state/spaceStore.js'
import { initNotifications, useNotifications, unreadCount } from '../state/notificationStore.js'
import { useSync } from '../state/syncStore.js'
import { openQuickLog, openNotifications, useUI, closeSheet } from '../state/uiStore.js'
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

// Page-to-page motion, GRAIN edition: a plain opacity crossfade, one --dur-2
// long. No pan, no parallax, no blur — a value settles, it does not perform.
//
// Renders <AppRoutes location=…> so the RETAINED exiting element keeps its own
// (previous) location and renders the OLD page while the new one fades in — the
// reason this lives above the route boundary (in a stable Shell). mode="wait"
// keeps the two pages from overlapping in the document scroll flow.
//
// `baseLoc` is the location the page tree should resolve to: in sheet-overlay
// mode the retained background page (so the page underneath a sheet is
// preserved), otherwise the real location.
function RoutedPages({ baseLoc }) {
  const reduce = useReducedMotion()
  if (reduce) return <AppRoutes location={baseLoc} />
  return (
    <AnimatePresence mode="wait" initial={false}>
      <motion.div
        key={baseLoc.pathname}
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        exit={{ opacity: 0 }}
        transition={{ duration: 0.12, ease: EASE_OUT }}
      >
        <AppRoutes location={baseLoc} />
      </motion.div>
    </AnimatePresence>
  )
}

// App shell: one scrolling paper page with the sticky dock beneath it. Shared by
// the live app and the boot skeleton so the chrome is identical the instant the
// app opens. STICKY, not fixed — the document is the scroll region and
// `--scroll-buffer` keeps iOS from reflowing the dock.
function Shell({ override }) {
  const location = useLocation()
  const isMobile = useIsMobile()
  // Which location the page tree resolves to: in sheet-overlay mode the retained
  // background page, otherwise the real location. Everything chrome-related (scroll
  // reset, active tab, the Settings toggle, the quick-log action) keys off THIS,
  // not the raw location — so opening a sheet doesn't drop the active tab or
  // scroll the page.
  const { mode } = classifyLocation(location, isMobile)
  const baseLoc = mode === 'overlay' ? location.state?.background || { pathname: '/' } : location
  const basePath = baseLoc.pathname
  const onSettings = basePath === '/settings'

  // The document is the scroll region and the page container persists across
  // route changes, so a tab switch would otherwise inherit the previous page's
  // scroll offset. Reset to the top whenever the underlying page changes.
  useEffect(() => {
    window.scrollTo(0, 0)
  }, [basePath])

  return (
    <>
      <RouterBridge />
      <div className="g-app">
        {/* No top chrome. Every control — tabs, quick log, telemetry, bell,
            theme, settings — lives in the bottom dock (thumb-first). */}
        <main className="g-page">{override || <RoutedPages baseLoc={baseLoc} />}</main>

        <BottomDock activePath={basePath} onSettings={onSettings} />
      </div>

      {/* Fixed overlays live OUTSIDE .g-app so nothing can clip them. The
          desktop side rail is fixed too (hidden < 1000px) and carries its own
          quick-log button — there is no FAB in Grain. */}
      <SideRail activePath={basePath} showQuickLog={!onSettings} />

      {/* One-clock-per-account telltale: shows while a Time session runs
          anywhere in the app. Renders nothing when idle. */}
      <RunningClockChip />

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

// Is `to` the active tab given the current underlying page path? Tabs are exact
// routes; '/' must match exactly (not every path).
function tabActive(to, activePath) {
  return to === '/' ? activePath === '/' : activePath === to
}

// Compact dock labels. Grain's dock speaks in words, not icons, and five tabs
// have to fit a phone's width — so each tab shows its short code and carries the
// full name on aria-label. ('Sky' in utils/navConfig.js belongs to the retired
// sky metaphor; the home tab reads HOME here. navConfig is shared, so the
// override lives at the render site rather than in the constants.)
const DOCK_LABEL = { trackers: 'Home' }

// The DOCK: a bordered strip on paper, one hairline on top. A --tap-high tool
// shelf (bell · theme · settings · status) over a 2u main row (tab words + the
// ink-filled action rectangle). Order is user-customizable (Settings) and
// adapts to handedness — the saved order is a right-hand frame, mirrored for
// left — and `[data-hand]` flips the action cell to the reachable side. Active
// state keys off `activePath` (the underlying page) rather than the raw router
// location, so an open sheet keeps its originating tab lit.
function BottomDock({ activePath, onSettings }) {
  const { preferences } = useTrackers()
  const prefs = preferences?.value
  const hand = prefs?.hand || getHand()
  const order = displayOrder(prefs?.navOrder, hand)

  return (
    <Dock
      util={
        <>
          <NotifBell />
          <ThemeToggle />
          <Btn
            iconOnly
            variant="quiet"
            to={onSettings ? '/' : '/settings'}
            ariaLabel="Settings"
            title="Settings"
            icon={<Settings size={15} />}
          />
          <StatusStrip />
        </>
      }
    >
      <div className="g-dock-tabs">
        {order.map((key) => {
          const t = TABS[key]
          if (!t) return null
          const isActive = tabActive(t.to, activePath)
          return (
            <Tab
              key={key}
              to={t.to}
              label={DOCK_LABEL[key] || t.short || t.label}
              active={isActive}
              aria-label={t.label}
            />
          )
        })}
      </div>
      <DockAction onClick={openQuickLog} ariaLabel="Quick log" icon={<Plus size={20} />} />
    </Dock>
  )
}

// Desktop-only left rail (fixed; hidden < 1000px). Reuses the tab set in
// canonical order, then Leaderboard + Settings, with the quick-log action as a
// full-width primary button at the top (desktop has no dock, and Grain has no
// FAB). Same manual active logic as the dock so an open sheet keeps its tab lit.
function SideRail({ activePath, showQuickLog }) {
  const { preferences } = useTrackers()
  const order = canonicalOrder(preferences?.value?.navOrder)
  const links = [
    ...order.map((k) => TABS[k]).filter(Boolean),
    { key: 'leaderboard', to: '/leaderboard', label: 'Leaderboard', Icon: Award },
    { key: 'settings', to: '/settings', label: 'Settings', Icon: Settings },
  ]
  return (
    <nav className="g-rail" aria-label="Primary">
      {showQuickLog && (
        <Btn variant="primary" block icon={<Plus size={18} />} onClick={openQuickLog}>
          Quick log
        </Btn>
      )}
      {links.map((t) => {
        const Icon = t.Icon
        const isActive = tabActive(t.to, activePath)
        return (
          <Link
            key={t.key || t.to}
            to={t.to}
            className={cx('g-rail-link', isActive && 'g-rail-link--on')}
            aria-current={isActive ? 'page' : undefined}
            onClick={() => haptic('select')}
          >
            <Icon size={18} />
            <span>{t.label}</span>
          </Link>
        )
      })}
    </nav>
  )
}

// Page-area loading state — hairline rows at the real unit heights, breathing on
// opacity. Mirrors the home screen's head + rows so the swap doesn't shift.
function PageSkeleton() {
  return (
    <div className="g-skel--soft" aria-hidden="true">
      <div className="g-page-head">
        <Skeleton w={168} h={22} />
      </div>
      <div className="g-mt-3 g-mb-4">
        <Skeleton w="58%" h={11} />
      </div>
      <TrackersSkeleton />
    </div>
  )
}

// Theme toggle: two papers, one tap — day ↔ night. The icon shows the paper
// you're ON; tapping pins the other one and syncs it to the PDS (mirrors the
// Settings control). There is no auto/system state any more — a legacy
// unpinned account shows the clock-derived paper here and gets pinned on the
// first tap. Listens for 'tracker:themechoice' (dispatched by setThemeChoice
// and the unpinned clock tick) so it stays in sync with Settings.
function ThemeToggle() {
  const [mode, setModeState] = useState(getMode)

  useEffect(() => {
    const onChange = () => setModeState(getMode())
    window.addEventListener('tracker:themechoice', onChange)
    return () => window.removeEventListener('tracker:themechoice', onChange)
  }, [])

  const night = mode === 'dark'
  const onToggleTheme = () => {
    const next = night ? 'light' : 'dark'
    setThemeChoice(next)
    savePreferences({ theme: next })
  }

  const Icon = night ? Moon : Sun
  const label = night ? 'Night paper · switch to day' : 'Day paper · switch to night'
  return <Btn iconOnly variant="quiet" onClick={onToggleTheme} title={label} ariaLabel={label} icon={<Icon size={15} />} />
}

function NotifBell() {
  const { items, lastSeen } = useNotifications()
  const count = unreadCount(items, lastSeen)
  return (
    <span className="g-inline">
      <Btn
        iconOnly
        variant="quiet"
        onClick={openNotifications}
        title="Notifications"
        ariaLabel={count > 0 ? `Notifications, ${count} unread` : 'Notifications'}
        icon={<Bell size={15} />}
      />
      {count > 0 && <span className="g-count">{count > 9 ? '9+' : count}</span>}
    </span>
  )
}

// The telemetry strip: honest about state. A small ink square + SYNCED and the
// local clock when all is well; the negative tone with the queued-op count when
// offline. Chrome, so it never touches the accent.
function StatusStrip() {
  const { online, pending, syncing } = useSync()
  const [clock, setClock] = useState(() => new Date())
  useEffect(() => {
    const id = setInterval(() => setClock(new Date()), 30_000)
    return () => clearInterval(id)
  }, [])

  const offline = !online
  const busy = online && (syncing || pending > 0)
  const hhmm = clock.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit', hour12: false })
  return (
    <span
      className={cx('g-status', offline && 'g-status--warn')}
      // Packs to the far end of the util row (and stays packed under the
      // row-reverse left-hand mirror, where the free space is already there).
      style={{ marginInlineStart: 'auto' }}
      title={
        offline
          ? 'Offline. Your changes are saved and sync when you reconnect'
          : busy
            ? 'Syncing changes to your PDS'
            : 'All changes synced to your PDS'
      }
    >
      {offline ? <CloudOff size={12} /> : busy ? <RefreshCw size={12} className="g-spin" /> : <span className="g-status-dot" />}
      <span>
        {offline ? `offline${pending ? ` · ${pending}` : ''}` : busy ? `syncing${pending ? ` · ${pending}` : ''}` : `synced ${hhmm}`}
      </span>
    </span>
  )
}

// One shared flat scrim behind whichever sheet is open. It persists across
// sheet-to-sheet swaps (only fading out when the last sheet closes), so an
// outgoing sheet's slide animates over it instead of being occluded by the
// incoming sheet's own backdrop. It also owns the body-scroll lock + Escape.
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

  return (
    <AnimatePresence>
      {show && (
        <motion.div
          className="g-sheet-scrim"
          onClick={onClose}
          // The entry fade belongs to `.g-sheet-scrim` itself (a `g-fade`
          // animation in 40-sheet.css), so nothing is animated in on mount here.
          // The exit only has to hold the layer mounted for the length of the
          // sheet's slide, so the dim is still there when the panel lands.
          exit={{ opacity: 0 }}
          transition={{ duration: DUR_SHEET, ease: EASE_OUT }}
        />
      )}
    </AnimatePresence>
  )
}

function Sheets() {
  const { sheet } = useUI()
  return (
    <>
      <SheetBackdrop show={!!sheet} onClose={closeSheet} />
      <QuickLogSheet open={sheet?.type === 'quicklog'} onClose={closeSheet} />
      <QuickLogEditor open={sheet?.type === 'quicklogEdit'} onClose={closeSheet} />
      <FolderSheet open={sheet?.type === 'folder'} uri={sheet?.type === 'folder' ? sheet.uri : null} onClose={closeSheet} />
      <CreateChallengeSheet open={sheet?.type === 'challengeCreate'} uri={sheet?.type === 'challengeCreate' ? sheet.uri : null} onClose={closeSheet} />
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
      <LogComposerSheet open={sheet?.type === 'logComposer'} uri={sheet?.type === 'logComposer' ? sheet.uri : null} onClose={closeSheet} />
      <FormComposerSheet open={sheet?.type === 'formComposer'} uri={sheet?.type === 'formComposer' ? sheet.uri : null} onClose={closeSheet} />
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
  return <div className="g-app" aria-hidden="true" />
}

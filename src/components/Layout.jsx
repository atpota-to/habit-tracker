import { useEffect, useState, useRef } from 'react'
import { motion, AnimatePresence, useReducedMotion } from 'motion/react'
import { Link, useLocation } from 'react-router-dom'
import { Plus, Bell, Sun, Moon, SunMoon, Settings, CloudOff, RefreshCw, Award } from 'lucide-react'
import { useAuth, hadSession } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { getThemeChoice, setThemeChoice } from '../utils/theme.js'
import { getHand } from '../utils/hand.js'
import { TABS, displayOrder, canonicalOrder } from '../utils/navConfig.js'
import { classifyLocation } from '../utils/sheetRoutes.js'
import RouterBridge from './RouterBridge.jsx'
import { haptic } from '../utils/haptics.js'
import { EASE_GLIDE, EASE_EXIT, PAN_DISTANCE, PAN_EXIT_DISTANCE, SKY_PARALLAX_STEP, SKY_PARALLAX_MAX } from '../utils/motion.js'
import { initTrackers, savePreferences, useTrackers } from '../state/trackerStore.js'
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

// Directional page transition between tabs: the incoming view slides in from the
// side it sits on relative to the outgoing one (using the live bottom-tab order),
// so switching tabs reads like a native pager instead of an instant swap. Settings
// / leaderboard aren't tabs — they sit "to the right" of all tabs.
//
// Renders <AppRoutes location=…> so the RETAINED exiting element keeps its own
// (previous) location and renders the OLD page while the new one animates in —
// the reason this lives above the route boundary (in a stable Shell) instead of
// wrapping already-resolved children, which had no exit to animate. mode="wait"
// keeps the two pages from overlapping in the document scroll flow.
// Renders the routed page content against `baseLoc` — the location the page tree
// should resolve to. In sheet-overlay mode that's the retained background page (so
// the page underneath a sheet is preserved and doesn't slide/scroll); otherwise
// it's the real location (a tab, or a record/profile standalone page).
function RoutedPages({ baseLoc }) {
  const { preferences } = useTrackers()
  const reduce = useReducedMotion()
  const hand = preferences?.value?.hand || getHand()
  const order = displayOrder(preferences?.value?.navOrder, hand)
  const key = Object.keys(TABS).find((k) => TABS[k].to === baseLoc.pathname)
  const idx = key ? (order.indexOf(key) === -1 ? order.length : order.indexOf(key)) : order.length + 1
  const prev = useRef(idx)
  const skyPan = useRef(0)
  const dir = idx >= prev.current ? 1 : -1
  useEffect(() => {
    // The sky drifts a step OPPOSITE the content travel on every switch — the
    // parallax that sells "the camera swung, the sky is farther away". The
    // offset accumulates (a real pan doesn't snap back) but clamps so the
    // widened star/glow layers in 05-sky.css never expose an edge.
    if (idx !== prev.current && !reduce) {
      const d = idx >= prev.current ? 1 : -1
      skyPan.current = Math.max(-SKY_PARALLAX_MAX, Math.min(SKY_PARALLAX_MAX, skyPan.current - SKY_PARALLAX_STEP * d))
      document.documentElement.style.setProperty('--sky-pan', `${skyPan.current}px`)
    }
    prev.current = idx
  }, [idx, reduce])

  if (reduce) return <AppRoutes location={baseLoc} />
  // The camera pan (docs/observatory.md — Motion): the outgoing view slips away
  // and softens; the incoming one glides in from the side it lives on and
  // resolves into focus. Blur is brief and only during the swing.
  return (
    <AnimatePresence mode="wait" initial={false}>
      <motion.div
        key={baseLoc.pathname}
        initial={{ opacity: 0, x: PAN_DISTANCE * dir, filter: 'blur(7px)' }}
        animate={{ opacity: 1, x: 0, filter: 'blur(0px)' }}
        exit={{
          opacity: 0,
          x: -PAN_EXIT_DISTANCE * dir,
          filter: 'blur(5px)',
          transition: { duration: 0.16, ease: EASE_EXIT },
        }}
        transition={{ duration: 0.38, ease: EASE_GLIDE }}
      >
        <AppRoutes location={baseLoc} />
      </motion.div>
    </AnimatePresence>
  )
}

// App shell: fixed header + tab-bar chrome with a single scrolling page between
// them. Shared by the live app and the boot skeleton so the chrome is identical
// the instant the app opens.
function Shell({ override }) {
  const location = useLocation()
  const isMobile = useIsMobile()
  // Which location the page tree resolves to: in sheet-overlay mode the retained
  // background page, otherwise the real location. Everything chrome-related (scroll
  // reset, active tab, the Settings toggle, the FAB) keys off THIS, not the raw
  // location — so opening a sheet doesn't drop the active tab or scroll the page.
  const { mode } = classifyLocation(location, isMobile)
  const baseLoc = mode === 'overlay' ? location.state?.background || { pathname: '/' } : location
  const basePath = baseLoc.pathname
  const onSettings = basePath === '/settings'

  // The document is the scroll region and the .page container persists across
  // route changes, so a tab switch would otherwise inherit the previous page's
  // scroll offset. Reset to the top whenever the underlying page changes.
  useEffect(() => {
    window.scrollTo(0, 0)
  }, [basePath])

  return (
    <>
      <RouterBridge />
      <div className="app">
        {/* No top chrome: the sky owns the top of the screen. Every control —
            tabs, quick log, telemetry strip, bell/theme/settings — lives in
            the bottom dock (thumb-first, all reachable one-handed). */}
        <main className="page">{override || <RoutedPages baseLoc={baseLoc} />}</main>

        <BottomNav activePath={basePath} />
      </div>

      {/* Fixed overlays live OUTSIDE .app so the shell's overflow:hidden can
          never clip them. The desktop side rail is fixed too (hidden < 1000px).
          The floating FAB survives ONLY on desktop (no bottom dock there); on
          mobile the quick-log square lives in the dock row. */}
      <SideNav activePath={basePath} />
      {!onSettings && (
        <button className="fab" onClick={openQuickLog} aria-label="Quick log">
          <Plus size={26} />
        </button>
      )}

      {/* One-clock-per-account telltale: floats above the dock while a Time
          session runs anywhere in the app. Renders nothing when idle. */}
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

// Bottom tab bar. Order is user-customizable (Settings) and adapts to
// handedness: the saved order is a right-hand frame, mirrored for left hand.
// Reads from the synced preferences (reactive), falling back to the local hand
// cache before the record loads. Active state keys off `activePath` (the
// underlying page) rather than the raw router location, so an open sheet keeps
// its originating tab lit. Hidden on desktop (the side rail takes over).
function BottomNav({ activePath }) {
  const { preferences } = useTrackers()
  const prefs = preferences?.value
  const hand = prefs?.hand || getHand()
  const order = displayOrder(prefs?.navOrder, hand)
  // The DOCK (docs/observatory.md): ALL the app's chrome, at the thumb. Row 1
  // is the floating glass tab dock plus the separated quick-log square (a gap
  // apart, accent-filled — in line with the nav but unmistakably the action).
  // Row 2 is the former top chrome: the bell/theme/settings cluster then the
  // telemetry status strip, packed to the reachable-side margin, naked on the
  // sky beneath the dock.
  // The sticky <nav> wrapper still owns the iOS positioning mechanics
  // (sticky + safe-area, see 10-shell.css).
  const onSettings = activePath === '/settings'
  return (
    <nav className="bottom-nav">
      <div className="bottom-nav-inner">
        <div className="dock-row-main">
          <div className="dock">
            {order.map((key) => {
              const t = TABS[key]
              if (!t) return null
              const isActive = tabActive(t.to, activePath)
              return (
                <Link
                  key={key}
                  to={t.to}
                  className={`tab${isActive ? ' active' : ''}`}
                  aria-current={isActive ? 'page' : undefined}
                  aria-label={t.label}
                  onClick={() => haptic('select')}
                >
                  {isActive && (
                    <motion.span
                      className="tab-indicator"
                      layoutId="tab-indicator"
                      transition={{ type: 'spring', stiffness: 480, damping: 40 }}
                    />
                  )}
                  <span className="tab-body">
                    {t.Icon ? <t.Icon size={20} /> : t.short || t.label}
                  </span>
                </Link>
              )
            })}
          </div>
          <button
            className="dock-add"
            onClick={() => {
              haptic('select')
              openQuickLog()
            }}
            aria-label="Quick log"
          >
            <Plus size={22} />
          </button>
        </div>
        <div className="dock-sub">
          <div className="dock-sub-tools">
            <NotifBell />
            <ThemeToggle />
            <Link
              className={`btn btn-icon btn-ghost${onSettings ? ' active-icon' : ''}`}
              to={onSettings ? '/' : '/settings'}
              title="Settings"
              aria-label="Settings"
            >
              <Settings size={17} />
            </Link>
          </div>
          <StatusStrip />
        </div>
      </div>
    </nav>
  )
}

// Desktop-only left rail (fixed; hidden < 1000px via 11-desktop.css). Reuses the
// tab set in canonical order, then Leaderboard + Settings. Same manual active
// logic as the bottom bar so an open sheet keeps its tab lit.
function SideNav({ activePath }) {
  const { preferences } = useTrackers()
  const order = canonicalOrder(preferences?.value?.navOrder)
  const links = [
    ...order.map((k) => TABS[k]).filter(Boolean),
    { key: 'leaderboard', to: '/leaderboard', label: 'Leaderboard', Icon: Award },
    { key: 'settings', to: '/settings', label: 'Settings', Icon: Settings },
  ]
  return (
    <nav className="side-nav" aria-label="Primary">
      <div className="side-nav-brand">
        <span className="wordmark">
          <span className="wordmark-dot" /> tracker
        </span>
      </div>
      <div className="side-nav-links">
        {links.map((t) => {
          const Icon = t.Icon
          const isActive = tabActive(t.to, activePath)
          return (
            <Link
              key={t.key || t.to}
              to={t.to}
              className={`side-tab${isActive ? ' active' : ''}`}
              aria-current={isActive ? 'page' : undefined}
              onClick={() => haptic('select')}
            >
              <Icon size={20} />
              <span>{t.label}</span>
            </Link>
          )
        })}
      </div>
    </nav>
  )
}

// Page-area loading state — mirrors TrackersView's own loading view so the boot
// skeleton matches the real home screen.
function PageSkeleton() {
  return (
    <>
      {/* Greeting bones (kicker + score line) — plain skels, so the boot shell
          needs no live store/sky reads before auth resolves. */}
      <div className="page-greeting sk-soft" aria-hidden="true">
        <div className="skel" style={{ height: 10, width: 150, marginBottom: 8 }} />
        <div className="skel" style={{ height: 26, width: '70%' }} />
      </div>
      <TrackersSkeleton />
    </>
  )
}

// Sky toggle: cycles the theme CHOICE — live sky (auto, follows the local
// clock) → always day → always night. The glyph reflects the choice (sun-moon
// for the live sky) and cross-fades when tapped. Listens for the
// 'tracker:themechoice' event so it stays in sync with the Settings segmented
// control (both go through setThemeChoice, which dispatches it).
const THEME_CYCLE = ['system', 'light', 'dark']
const THEME_META = {
  system: { Icon: SunMoon, label: 'Live sky · follows your local time' },
  light: { Icon: Sun, label: 'Always day' },
  dark: { Icon: Moon, label: 'Always night' },
}
function ThemeToggle() {
  const [choice, setChoiceState] = useState(getThemeChoice)

  useEffect(() => {
    const onChange = () => setChoiceState(getThemeChoice())
    window.addEventListener('tracker:themechoice', onChange)
    return () => window.removeEventListener('tracker:themechoice', onChange)
  }, [])

  // Advance the cycle, then sync the choice to the PDS so it follows the user
  // across devices (mirrors the Settings segmented control).
  const onToggleTheme = () => {
    const next = THEME_CYCLE[(THEME_CYCLE.indexOf(choice) + 1) % THEME_CYCLE.length]
    setThemeChoice(next)
    savePreferences({ theme: next })
  }

  const { Icon, label } = THEME_META[choice] || THEME_META.system
  return (
    <button className="btn btn-icon btn-ghost" onClick={onToggleTheme} title={label} aria-label={label}>
      <AnimatePresence mode="wait" initial={false}>
        <motion.span
          key={choice}
          initial={{ opacity: 0, filter: 'blur(4px)' }}
          animate={{ opacity: 1, filter: 'blur(0px)' }}
          exit={{ opacity: 0, filter: 'blur(3px)' }}
          transition={{ duration: 0.2, ease: EASE_GLIDE }}
          style={{ display: 'inline-flex' }}
        >
          <Icon size={18} />
        </motion.span>
      </AnimatePresence>
    </button>
  )
}

function NotifBell() {
  const { items, lastSeen } = useNotifications()
  const count = unreadCount(items, lastSeen)
  return (
    <button className="btn btn-icon btn-ghost notif-bell" onClick={openNotifications} title="Notifications" aria-label="Notifications">
      <Bell size={18} />
      {count > 0 && <span className="notif-badge">{count > 9 ? '9+' : count}</span>}
    </button>
  )
}

// The observatory STATUS STRIP — the header's left side is pure telemetry
// sitting on the sky (it replaced the wordmark; the app's identity lives in
// the greeting now). Always on, honest about state: a gold dot + SYNCED and
// the live clock when all is well; warning-toned OFFLINE/SYNCING with the
// queued-op count when it isn't.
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
      className={`status-strip${offline ? ' offline' : ''}`}
      title={
        offline
          ? 'Offline. Your changes are saved and sync when you reconnect'
          : busy
            ? 'Syncing changes to your PDS'
            : 'All changes synced to your PDS'
      }
    >
      {offline ? <CloudOff size={12} /> : busy ? <RefreshCw size={12} className="spin" /> : <span className="status-dot" />}
      <span className="status-strip-label">
        {offline ? `offline${pending ? ` · ${pending}` : ''}` : busy ? `syncing${pending ? ` · ${pending}` : ''}` : `synced ${hhmm}`}
      </span>
    </span>
  )
}

// One shared dim backdrop behind whichever sheet is open. It persists across
// sheet-to-sheet swaps (only fading out when the last sheet closes), so an
// outgoing sheet's slide-out animates over it instead of being occluded by the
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
          className="sheet-backdrop"
          onClick={onClose}
          // Entry is NOT animated here: Safari won't composite the scrim's
          // backdrop-filter inside an opacity-animated ancestor until the
          // animation ends, so the blur popped in after the sheet landed. The
          // scrim fades ITSELF in via the sheet-scrim-in CSS keyframes.
          initial={{ opacity: 1 }}
          animate={{ opacity: 1 }}
          // Exit matches the sheet's 0.3s slide so the dim holds until the
          // panel lands — fading the scrim out faster made the close tail abrupt.
          exit={{ opacity: 0, transition: { duration: 0.3, ease: 'easeIn' } }}
        >
          <div className="sheet-scrim" aria-hidden="true" />
        </motion.div>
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
// within a moment, so this just holds the background without flashing chrome.
function BootSplash() {
  return <div className="boot-splash" aria-hidden="true" />
}

import { useEffect, useRef } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { NavLink, Link, useLocation } from 'react-router-dom'
import { Plus, Bell, SunMoon, Settings, CloudOff, RefreshCw } from 'lucide-react'
import { useAuth, hadSession } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { toggleMode, getMode } from '../utils/theme.js'
import { getHand } from '../utils/hand.js'
import { TABS, displayOrder } from '../utils/navConfig.js'
import { initTrackers, savePreferences, useTrackers } from '../state/trackerStore.js'
import { initNotifications, useNotifications, unreadCount } from '../state/notificationStore.js'
import { useSync } from '../state/syncStore.js'
import { openQuickLog, openNotifications, useUI, closeSheet } from '../state/uiStore.js'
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
import LogDetailSheet from './LogDetailSheet.jsx'
import NotificationsSheet from './NotificationsSheet.jsx'
import SettingsSync from './SettingsSync.jsx'

export default function Layout({ children }) {
  const { isReady, isAuthenticated, session, oauthClient } = useAuth()

  // Auto-refresh when a new version is deployed (deferred while a sheet is open).
  useAppUpdater()

  useEffect(() => {
    if (isAuthenticated && oauthClient?.agent && session?.did) {
      initTrackers(oauthClient.agent, session.did)
      initNotifications(session.did)
    }
  }, [isAuthenticated, oauthClient, session])

  // While the session resolves, returning users boot straight into the real
  // chrome with a skeleton page — no chrome-less flash on PWA launch. First-time
  // / logged-out visitors get a minimal splash before the landing page.
  if (!isReady) {
    return hadSession() ? (
      <Shell>
        <PageSkeleton />
      </Shell>
    ) : (
      <BootSplash />
    )
  }
  if (!isAuthenticated) return <Login />

  return <Shell>{children}</Shell>
}

// App shell: fixed header + tab-bar chrome with a single scrolling page between
// them. Shared by the live app and the boot skeleton so the chrome is identical
// the instant the app opens.
function Shell({ children }) {
  const onSettings = useLocation().pathname === '/settings'
  // Quick theme toggle: flip the mode, then sync the pinned choice to the PDS so
  // it follows the user across devices (mirrors the Settings segmented control).
  const onToggleTheme = () => {
    toggleMode()
    savePreferences({ theme: getMode() })
  }

  // Re-anchor the sticky bottom bar whenever the scrolling content changes
  // height (most visibly the skeleton→content swap on load). In the document-
  // scroll model the tab bar is `position: sticky; bottom: 0`; WebKit/iOS lags a
  // paint re-resolving that bottom offset when the page grows past the viewport
  // under it, leaving the bar sitting ~10–20px low until the next scroll. #10's
  // compositor layer (translateZ) softened but didn't kill it. A ResizeObserver
  // on the page nudges the bar's layer transform for one frame so WebKit
  // re-clamps immediately. The nudge is sub-pixel and reverts next frame — it
  // never moves content, and is a no-op on engines that already re-clamp cleanly
  // (verified in headless Blink, which keeps the bar pinned throughout the swap).
  const mainRef = useRef(null)
  const navRef = useRef(null)
  useEffect(() => {
    const main = mainRef.current
    const nav = navRef.current
    if (!main || !nav || typeof ResizeObserver === 'undefined') return
    let raf1 = 0
    let raf2 = 0
    const reanchor = () => {
      cancelAnimationFrame(raf1)
      cancelAnimationFrame(raf2)
      raf1 = requestAnimationFrame(() => {
        nav.style.transform = 'translateZ(0) translateY(-0.5px)'
        raf2 = requestAnimationFrame(() => {
          // Restore the CSS-declared transform (translateZ(0) compositor layer).
          nav.style.transform = ''
        })
      })
    }
    const ro = new ResizeObserver(reanchor)
    ro.observe(main)
    return () => {
      cancelAnimationFrame(raf1)
      cancelAnimationFrame(raf2)
      ro.disconnect()
    }
  }, [])

  return (
    <>
      <div className="app">
        <header className="app-header">
          <div className="app-header-inner">
            <span className="wordmark">
              <span className="wordmark-dot" /> tracker
            </span>
            <div className="row" style={{ gap: 2 }}>
              <SyncChip />
              <NotifBell />
              <button className="btn btn-icon btn-ghost" onClick={onToggleTheme} title="Toggle theme" aria-label="Toggle theme">
                <SunMoon size={18} />
              </button>
              <Link
                className={`btn btn-icon btn-ghost${onSettings ? ' active-icon' : ''}`}
                to={onSettings ? '/' : '/settings'}
                title="Settings"
                aria-label="Settings"
              >
                <Settings size={18} />
              </Link>
            </div>
          </div>
        </header>

        <main className="page" ref={mainRef}>{children}</main>

        <BottomNav navRef={navRef} />
      </div>

      {/* Fixed overlays live OUTSIDE .app so the shell's overflow:hidden can
          never clip them. */}
      {!onSettings && (
        <button className="fab" onClick={openQuickLog} aria-label="Quick log">
          <Plus size={26} />
        </button>
      )}

      <Sheets />
      <SettingsSync />
      <Toaster />
    </>
  )
}

// Bottom tab bar. Order is user-customizable (Settings) and adapts to
// handedness: the saved order is a right-hand frame, mirrored for left hand.
// Reads from the synced preferences (reactive), falling back to the local hand
// cache before the record loads.
function BottomNav({ navRef }) {
  const { preferences } = useTrackers()
  const prefs = preferences?.value
  const hand = prefs?.hand || getHand()
  const order = displayOrder(prefs?.navOrder, hand)
  return (
    <nav className="bottom-nav" ref={navRef}>
      <div className="bottom-nav-inner">
        {order.map((key) => {
          const t = TABS[key]
          if (!t) return null
          const Icon = t.Icon
          return (
            <NavLink key={key} to={t.to} end={t.end} className={({ isActive }) => `tab${isActive ? ' active' : ''}`}>
              <Icon size={20} />
              <span>{t.label}</span>
            </NavLink>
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
      <div className="page-title">
        <h1>Trackers</h1>
      </div>
      <TrackersSkeleton />
    </>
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

function SyncChip() {
  const { online, pending, syncing } = useSync()
  if (online && !pending && !syncing) return null
  const offline = !online
  return (
    <span
      className={`sync-chip${offline ? ' offline' : ''}`}
      title={offline ? 'Offline. Your changes are saved and sync when you reconnect' : 'Syncing changes'}
    >
      {offline ? <CloudOff size={13} /> : <RefreshCw size={13} className="spin" />}
      <span className="sync-chip-label">
        {offline ? (pending ? `Offline · ${pending}` : 'Offline') : `Syncing${pending ? ` · ${pending}` : ''}`}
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
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.2 }}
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
      <LogDetailSheet open={sheet?.type === 'log'} item={sheet?.type === 'log' ? sheet.item : null} onClose={closeSheet} />
      <NotificationsSheet open={sheet?.type === 'notifications'} onClose={closeSheet} />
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

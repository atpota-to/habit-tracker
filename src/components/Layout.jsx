import { useEffect } from 'react'
import { NavLink, Link, useLocation } from 'react-router-dom'
import { LayoutGrid, Radio, Trophy, CircleUser, Plus, Bell, SunMoon, Settings, CloudOff, RefreshCw } from 'lucide-react'
import { useAuth, hadSession } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { toggleMode, getMode } from '../utils/theme.js'
import { initTrackers, savePreferences } from '../state/trackerStore.js'
import { initNotifications, useNotifications, unreadCount } from '../state/notificationStore.js'
import { useSync } from '../state/syncStore.js'
import { openQuickLog, openNotifications, useUI, closeSheet } from '../state/uiStore.js'
import Login from './Login.jsx'
import Toaster from './Toaster.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import CreateTrackerSheet from './CreateTrackerSheet.jsx'
import TrackerDetailSheet from './TrackerDetailSheet.jsx'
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

        <main className="page">{children}</main>

        <nav className="bottom-nav">
          <div className="bottom-nav-inner">
            <NavLink to="/" end className={({ isActive }) => `tab${isActive ? ' active' : ''}`}>
              <LayoutGrid size={20} />
              <span>Trackers</span>
            </NavLink>
            <NavLink to="/feed" className={({ isActive }) => `tab${isActive ? ' active' : ''}`}>
              <Radio size={20} />
              <span>Feed</span>
            </NavLink>
            <NavLink to="/challenges" className={({ isActive }) => `tab${isActive ? ' active' : ''}`}>
              <Trophy size={20} />
              <span>Challenges</span>
            </NavLink>
            <NavLink to="/profile" className={({ isActive }) => `tab${isActive ? ' active' : ''}`}>
              <CircleUser size={20} />
              <span>Profile</span>
            </NavLink>
          </div>
        </nav>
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

function Sheets() {
  const { sheet } = useUI()
  return (
    <>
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
    </>
  )
}

// Minimal splash for first-time / logged-out visitors — the landing page follows
// within a moment, so this just holds the background without flashing chrome.
function BootSplash() {
  return <div className="boot-splash" aria-hidden="true" />
}

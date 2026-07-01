import { useEffect } from 'react'
import { NavLink, Link, useLocation } from 'react-router-dom'
import { LayoutGrid, Trophy, CircleUser, Plus, Bell, SunMoon, Settings, CloudOff, RefreshCw } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { useAppUpdater } from '../hooks/useAppUpdater.js'
import { toggleMode } from '../utils/theme.js'
import { initTrackers } from '../state/trackerStore.js'
import { initNotifications, useNotifications, unreadCount } from '../state/notificationStore.js'
import { useSync } from '../state/syncStore.js'
import { openQuickLog, openNotifications, useUI, closeSheet } from '../state/uiStore.js'
import Login from './Login.jsx'
import Toaster from './Toaster.jsx'
import CreateTrackerSheet from './CreateTrackerSheet.jsx'
import TrackerDetailSheet from './TrackerDetailSheet.jsx'
import QuickLogSheet from './QuickLogSheet.jsx'
import FolderSheet from './FolderSheet.jsx'
import CreateChallengeSheet from './CreateChallengeSheet.jsx'
import ChallengeDetailSheet from './ChallengeDetailSheet.jsx'
import NotificationsSheet from './NotificationsSheet.jsx'

export default function Layout({ children }) {
  const { isReady, isAuthenticated, session, oauthClient } = useAuth()
  const location = useLocation()
  const onSettings = location.pathname === '/settings'

  // Auto-refresh when a new version is deployed (deferred while a sheet is open).
  useAppUpdater()

  useEffect(() => {
    if (isAuthenticated && oauthClient?.agent && session?.did) {
      initTrackers(oauthClient.agent, session.did)
      initNotifications(session.did)
    }
  }, [isAuthenticated, oauthClient, session])

  if (!isReady) return <BootSplash />
  if (!isAuthenticated) return <Login />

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
              <button className="btn btn-icon btn-ghost" onClick={toggleMode} title="Toggle theme" aria-label="Toggle theme">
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
      <Toaster />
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
      <FolderSheet open={sheet?.type === 'folder'} uri={sheet?.type === 'folder' ? sheet.uri : null} onClose={closeSheet} />
      <CreateChallengeSheet open={sheet?.type === 'challengeCreate'} uri={sheet?.type === 'challengeCreate' ? sheet.uri : null} onClose={closeSheet} />
      <ChallengeDetailSheet open={sheet?.type === 'challengeDetail'} uri={sheet?.type === 'challengeDetail' ? sheet.uri : null} onClose={closeSheet} />
      <NotificationsSheet open={sheet?.type === 'notifications'} onClose={closeSheet} />
      <CreateTrackerSheet open={sheet?.type === 'create'} onClose={closeSheet} />
      <TrackerDetailSheet open={sheet?.type === 'detail'} uri={sheet?.type === 'detail' ? sheet.uri : null} onClose={closeSheet} />
    </>
  )
}

function BootSplash() {
  return (
    <div className="app">
      <main className="page">
        <div className="skel" style={{ height: 36, width: 150, marginBottom: 18 }} />
        <div className="tracker-grid">
          {[0, 1].map((i) => (
            <div className="sk-card" key={i}>
              <div className="sk-row">
                <div className="skel sk-circle" />
                <div className="grow">
                  <div className="skel" style={{ height: 14, width: '55%' }} />
                </div>
              </div>
              <div className="skel" style={{ height: 44 }} />
            </div>
          ))}
        </div>
      </main>
    </div>
  )
}

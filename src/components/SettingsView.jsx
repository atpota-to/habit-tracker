import { useState } from 'react'
import { LogOut, Hand, RefreshCw } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { getThemeChoice, setThemeChoice } from '../utils/theme.js'
import { getHand, setHand } from '../utils/hand.js'
import { getVersionInfo, checkForUpdates } from '../utils/versionService.js'
import { relativeTime } from '../utils/format.js'
import { pushToast } from '../state/toastStore.js'
import Segmented from './Segmented.jsx'

const { version, commit, buildTime } = getVersionInfo()

export default function SettingsView() {
  const { session, logout } = useAuth()
  const [theme, setTheme] = useState(getThemeChoice())
  const [hand, setHandState] = useState(getHand())
  const [checking, setChecking] = useState(false)

  async function onCheckUpdates() {
    if (checking) return
    setChecking(true)
    const found = await checkForUpdates()
    // A found update reloads the app momentarily; otherwise reassure the user.
    if (!found) {
      pushToast('You’re up to date', 'success', 2500)
      setChecking(false)
    }
  }

  return (
    <div>
      <div className="page-title">
        <h1>Settings</h1>
      </div>

      <div className="stack gap-16">
        {/* Account */}
        <div className="card stack">
          <div className="small strong secondary">Account</div>
          <div className="row" style={{ gap: 11 }}>
            {session?.avatar ? (
              <img className="avatar" style={{ width: 40, height: 40 }} src={session.avatar} alt="" />
            ) : (
              <div
                className="avatar center"
                style={{ width: 40, height: 40, display: 'flex', color: 'var(--color-text-secondary)', fontWeight: 700 }}
              >
                {(session?.handle || '?')[0]?.toUpperCase()}
              </div>
            )}
            <div className="grow">
              <div className="strong">{session?.displayName || session?.handle || 'Signed in'}</div>
              {session?.handle && <div className="small muted">@{session.handle}</div>}
            </div>
          </div>
          <button className="btn" onClick={logout}>
            <LogOut size={16} /> Sign out
          </button>
        </div>

        {/* Handedness */}
        <div className="card stack">
          <div className="row" style={{ gap: 8 }}>
            <Hand size={16} className="muted" />
            <div className="small strong secondary">Handedness</div>
          </div>
          <div className="field">
            <Segmented
              value={hand}
              onChange={(v) => {
                setHandState(v)
                setHand(v)
              }}
              options={[
                { value: 'right', label: 'Right hand' },
                { value: 'left', label: 'Left hand' },
              ]}
            />
            <p className="tiny muted">
              Puts the main logging buttons, quick-add, and the + button under your {hand} thumb. Changes apply instantly.
            </p>
          </div>
        </div>

        {/* Appearance */}
        <div className="card stack">
          <div className="small strong secondary">Appearance</div>
          <div className="field">
            <label>Theme</label>
            <Segmented
              value={theme}
              onChange={(v) => {
                setTheme(v)
                setThemeChoice(v)
              }}
              options={[
                { value: 'system', label: 'System' },
                { value: 'light', label: 'Light' },
                { value: 'dark', label: 'Dark' },
              ]}
            />
          </div>
        </div>

        {/* About */}
        <div className="card stack">
          <div className="small strong secondary">About</div>
          <div className="small">
            tracker · v{version}
            {commit && commit !== 'dev' ? ` · ${commit}` : ''}
          </div>
          {buildTime && <div className="tiny muted">Updated {relativeTime(buildTime.toISOString())}</div>}
          <button className="btn" onClick={onCheckUpdates} disabled={checking}>
            <RefreshCw size={16} className={checking ? 'spin' : ''} /> {checking ? 'Checking…' : 'Check for updates'}
          </button>
          <p className="tiny muted">
            Your data lives in your own AT Protocol repo and is world-readable; “unlisted” keeps trackers out of social
            features but isn’t encryption. Works offline — changes sync when you reconnect. The app refreshes itself when
            a new version ships.
          </p>
        </div>
      </div>
    </div>
  )
}

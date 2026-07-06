import { useState } from 'react'
import { LogOut, Hand, RefreshCw, LayoutList, Rocket, Download, Vibrate } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { openOnboarding } from '../state/onboardingStore.js'
import { getThemeChoice, setThemeChoice, getScheme, setScheme, getUiStyle, setUiStyle } from '../utils/theme.js'
import { getHand, setHand } from '../utils/hand.js'
import { COLOR_SCHEMES, isSchemeUnlocked } from '../constants/schemes.js'
import { UI_STYLES } from '../constants/uiStyles.js'
import { useLeveling } from '../hooks/useLeveling.js'
import { getVersionInfo, checkForUpdates } from '../utils/versionService.js'
import { relativeTime } from '../utils/format.js'
import { pushToast } from '../state/toastStore.js'
import { useTrackers, savePreferences, setHaptics } from '../state/trackerStore.js'
import { isHapticsSupported, haptic } from '../utils/haptics.js'
import { exportAllJson } from '../utils/exportData.js'
import Segmented from './Segmented.jsx'
import NavOrderEditor from './NavOrderEditor.jsx'
import AgentAccess from './AgentAccess.jsx'
import SupporterSection from './SupporterSection.jsx'
import ReferralSection from './ReferralSection.jsx'
import SharingSection from './SharingSection.jsx'
import ModerationSection from './ModerationSection.jsx'
import { PREMIUM_SCHEMES_AT } from '../services/referralService.js'

const { version, commit, buildTime } = getVersionInfo()

export default function SettingsView() {
  const { session, logout } = useAuth()
  const store = useTrackers()
  const { preferences } = store
  const { level, referralPerks } = useLeveling()
  const [checking, setChecking] = useState(false)

  const downloadData = () => {
    exportAllJson(store)
    pushToast('Export downloaded', 'success', 2500)
  }

  // The synced record is the source of truth once loaded; fall back to the
  // local pre-paint cache before it arrives (or when no record exists yet).
  const prefs = preferences?.value
  const theme = prefs?.theme || getThemeChoice()
  const hand = prefs?.hand || getHand()
  const scheme = prefs?.scheme || getScheme()
  const uiStyle = prefs?.uiStyle || getUiStyle()
  const hapticsOn = prefs?.haptics !== false
  const changeHaptics = (v) => {
    const on = v === 'on'
    setHaptics(on)
    if (on) haptic('medium') // a little confirmation buzz you can feel
  }

  // Apply instantly to the DOM/local cache, then persist to the PDS so the
  // choice follows the user to their other devices.
  const changeHand = (v) => {
    setHand(v)
    savePreferences({ hand: v })
  }
  const changeTheme = (v) => {
    setThemeChoice(v)
    savePreferences({ theme: v })
  }
  const changeScheme = (v) => {
    setScheme(v)
    savePreferences({ scheme: v })
  }
  const changeStyle = (v) => {
    setUiStyle(v)
    savePreferences({ uiStyle: v })
  }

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
        {/* Support the app — optional financial support (top of settings) */}
        <SupporterSection />

        {/* Invite friends — referral program */}
        <ReferralSection />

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
              onChange={changeHand}
              options={[
                { value: 'right', label: 'Right hand' },
                { value: 'left', label: 'Left hand' },
              ]}
            />
            <p className="tiny muted">
              Puts the log buttons, quick-add, and the + button under your {hand} thumb.
            </p>
          </div>
        </div>

        {/* Haptics — only meaningful where the Vibration API exists (Android/Chrome;
            iOS Safari/PWA has no web vibration, so we hide the control there). */}
        {isHapticsSupported() && (
          <div className="card stack">
            <div className="row" style={{ gap: 8 }}>
              <Vibrate size={16} className="muted" />
              <div className="small strong secondary">Haptics</div>
            </div>
            <div className="field">
              <Segmented
                value={hapticsOn ? 'on' : 'off'}
                onChange={changeHaptics}
                options={[
                  { value: 'on', label: 'On' },
                  { value: 'off', label: 'Off' },
                ]}
              />
              <p className="tiny muted">Subtle vibration when you complete, drag, and hit goals.</p>
            </div>
          </div>
        )}

        {/* Bottom-tab order */}
        <div className="card stack">
          <div className="row" style={{ gap: 8 }}>
            <LayoutList size={16} className="muted" />
            <div className="small strong secondary">Tab bar</div>
          </div>
          <div className="field">
            <NavOrderEditor />
            <p className="tiny muted">
              Drag to reorder the bottom tabs. The order mirrors to match your handedness — the last tab sits under your{' '}
              {hand} thumb.
            </p>
          </div>
        </div>

        {/* Appearance */}
        <div className="card stack">
          <div className="small strong secondary">Appearance</div>
          <div className="field">
            <label>Sky</label>
            <Segmented
              value={theme}
              onChange={changeTheme}
              options={[
                { value: 'system', label: 'Live' },
                { value: 'light', label: 'Day' },
                { value: 'dark', label: 'Night' },
              ]}
            />
            <p className="tiny muted">
              The background is a living sky. “Live” follows your local time — dawn, daylight, golden hour, dusk, and
              night as they actually happen. “Day” and “Night” pin one sky. Syncs across your devices.
            </p>
          </div>
          <div className="field">
            <label>Style</label>
            <Segmented
              value={uiStyle}
              onChange={changeStyle}
              options={UI_STYLES.map((s) => ({ value: s.id, label: s.label }))}
            />
            <p className="tiny muted">Changes the app’s aesthetic — corner shape and typeface — not its colors. “Anisota” squares every edge and switches to a serif face. Syncs across your devices.</p>
          </div>
          <div className="field">
            <label>Color scheme</label>
            <div className="scheme-grid" role="radiogroup" aria-label="Color scheme">
              {COLOR_SCHEMES.map((s) => {
                const active = scheme === s.id
                const unlocked = isSchemeUnlocked(s.id, level, referralPerks?.premiumSchemes)
                return (
                  <button
                    key={s.id}
                    type="button"
                    role="radio"
                    aria-checked={active}
                    className={`scheme-swatch${active ? ' active' : ''}${unlocked ? '' : ' locked'}`}
                    onClick={() => (unlocked ? changeScheme(s.id) : pushToast(`Reach Level ${s.unlockLevel} (or refer ${PREMIUM_SCHEMES_AT} friends) to unlock ${s.label}`))}
                    title={unlocked ? s.label : `Unlocks at Level ${s.unlockLevel}`}
                  >
                    <span className="scheme-dot" style={{ background: s.swatch }} />
                    <span className="scheme-label">{unlocked ? s.label : <span className="scheme-lock">Lv {s.unlockLevel}</span>}</span>
                  </button>
                )
              })}
            </div>
            <p className="tiny muted">Sets the app’s color palette. Works with either theme and syncs across your devices. Some schemes unlock as you level up.</p>
          </div>
        </div>

        {/* Auto-share to Bluesky — global master switch */}
        <SharingSection />

        {/* Safety & moderation — default engagement gate + blocked accounts */}
        <ModerationSection />

        {/* Agent access */}
        <AgentAccess />

        {/* Get started / replay onboarding */}
        <div className="card stack">
          <div className="row" style={{ gap: 8 }}>
            <Rocket size={16} className="muted" />
            <div className="small strong secondary">Get started</div>
          </div>
          <p className="tiny muted">
            Add a starter set of trackers for what you do, and revisit how your data works.
          </p>
          <button className="btn" onClick={openOnboarding}>
            <Rocket size={16} /> Set up your trackers
          </button>
        </div>

        {/* About */}
        <div className="card stack">
          <div className="small strong secondary">About</div>
          <div className="small">
            tracker · v{version}
            {commit && commit !== 'dev' ? ` · ${commit}` : ''}
          </div>
          {buildTime && <div className="tiny muted">Updated {relativeTime(buildTime.toISOString())}</div>}
          <div className="row wrap" style={{ gap: 8 }}>
            <button className="btn" onClick={onCheckUpdates} disabled={checking}>
              <RefreshCw size={16} className={checking ? 'spin' : ''} /> {checking ? 'Checking…' : 'Check for updates'}
            </button>
            <button className="btn" onClick={downloadData}>
              <Download size={16} /> Download my data
            </button>
          </div>
          <p className="tiny muted">
            Your data lives in your own AT Protocol repo and is world-readable. “Unlisted” keeps trackers out of social
            features, but is not encryption. The app works offline; changes sync when you reconnect. It updates itself
            when a new version ships. “Download my data” saves everything as a local JSON file — the PDS remains the
            source of truth.
          </p>
        </div>
      </div>
    </div>
  )
}

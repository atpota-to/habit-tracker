import { useState } from 'react'
import { LogOut, RefreshCw, Download } from 'lucide-react'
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
import { openAchievements } from '../state/uiStore.js'
import { PREMIUM_SCHEMES_AT } from '../services/referralService.js'
import NavOrderEditor from './NavOrderEditor.jsx'
import AgentAccess from './AgentAccess.jsx'
import SupporterSection from './SupporterSection.jsx'
import ReferralSection from './ReferralSection.jsx'
import SharingSection from './SharingSection.jsx'
import ModerationSection from './ModerationSection.jsx'
import PageHead from './grain/PageHead.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Segmented from './grain/Segmented.jsx'
import Toggle from './grain/Toggle.jsx'
import OptionList from './grain/OptionList.jsx'
import Btn from './grain/Btn.jsx'
import { Ident } from './grain/Avatar.jsx'

const { version, commit, buildTime } = getVersionInfo()

// The accent seed per scheme (docs/grain.md §A.2). A scheme changes ONLY the
// accent hue — paper, ink, dim and both hairlines are constant — so the picker
// previews INK on constant paper, not an atmosphere. `constants/schemes.js`
// carries these as `accent`; this map is the fallback so the picker is never
// blank if a scheme entry predates that field.
const ACCENT_SEED = {
  sky: { h: 212, s: 41, lDay: 30, lNight: 67 },
  indigo: { h: 245, s: 34, lDay: 34, lNight: 70 },
  violet: { h: 278, s: 30, lDay: 36, lNight: 72 },
  ocean: { h: 192, s: 38, lDay: 28, lNight: 64 },
  emerald: { h: 152, s: 32, lDay: 26, lNight: 62 },
  rose: { h: 342, s: 34, lDay: 34, lNight: 72 },
  amber: { h: 28, s: 44, lDay: 32, lNight: 62 },
  slate: { h: 215, s: 12, lDay: 32, lNight: 68 },
  sunset: { h: 12, s: 46, lDay: 34, lNight: 68 },
  nebula: { h: 300, s: 32, lDay: 34, lNight: 72 },
  aurora: { h: 168, s: 36, lDay: 26, lNight: 62 },
  gold: { h: 42, s: 48, lDay: 30, lNight: 60 },
}

const THEME_OPTIONS = [
  { value: 'system', label: 'Auto', short: 'Auto' },
  { value: 'light', label: 'Day', short: 'Day' },
  { value: 'dark', label: 'Night', short: 'Night' },
]

const HAND_OPTIONS = [
  { value: 'right', label: 'Right hand', short: 'Right' },
  { value: 'left', label: 'Left hand', short: 'Left' },
]

const STYLE_OPTIONS = UI_STYLES.map((s) => ({ value: s.id, label: s.label, sub: s.description }))

// Settings is the flat list Grain is best at: labelled runs of rows, the value
// on the right, and nothing hidden behind an accordion or an "Advanced" gate.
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

  // Which lightness the swatch previews: the paper you're actually on.
  const night =
    typeof document !== 'undefined' && document.documentElement.getAttribute('data-theme-mode') === 'dark'

  const changeHaptics = (on) => {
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
    <>
      <PageHead title="Settings" note="Everything here syncs across your devices through your own repo." />

      {/* Support the app — optional financial support (top of settings) */}
      <SupporterSection />

      {/* Invite friends — referral program */}
      <ReferralSection />

      <Section label="Account">
        <Group>
          <Row units={2} rowClassName="g-row--pe">
            <Ident
              className="g-grow"
              src={session?.avatar}
              name={session?.displayName || session?.handle || 'Signed in'}
              handle={session?.handle ? `@${session.handle}` : undefined}
              size={32}
            />
            <Btn size="sm" icon={<LogOut size={14} />} onClick={logout}>
              Sign out
            </Btn>
          </Row>
          <Row label="Achievements" sub="Level, badges and XP" chevron onPress={openAchievements} />
        </Group>
      </Section>

      <Section label="Appearance">
        <div className="g-mt-3">
          <Segmented value={theme} onChange={changeTheme} options={THEME_OPTIONS} ariaLabel="Paper" block />
        </div>
        <p className="g-lede g-mt-3">
          Auto follows your local clock — day paper from 08:00, night paper after 18:30. Day and Night pin one.
        </p>

        <div className="g-mt-4">
          <span className="g-label">Accent</span>
          <div className="g-scheme-grid g-mt-2" role="radiogroup" aria-label="Colour scheme">
            {COLOR_SCHEMES.map((s) => {
              const active = scheme === s.id
              const unlocked = isSchemeUnlocked(s.id, level, referralPerks?.premiumSchemes)
              const a = s.accent || ACCENT_SEED[s.id] || ACCENT_SEED.sky
              return (
                <button
                  key={s.id}
                  type="button"
                  role="radio"
                  aria-checked={active}
                  aria-disabled={unlocked ? undefined : 'true'}
                  className={`g-scheme-swatch${active ? ' g-scheme-swatch--on' : ''}`}
                  onClick={() =>
                    unlocked
                      ? changeScheme(s.id)
                      : pushToast(
                          `Reach Level ${s.unlockLevel} (or refer ${PREMIUM_SCHEMES_AT} friends) to unlock ${s.label}`,
                        )
                  }
                  title={unlocked ? s.label : `Unlocks at Level ${s.unlockLevel}`}
                >
                  <span
                    className="g-scheme-dot"
                    aria-hidden="true"
                    style={{
                      '--sw-h': String(a.h),
                      '--sw-s': `${a.s}%`,
                      '--sw-l': `${night ? a.lNight : a.lDay}%`,
                    }}
                  />
                  <span className="g-trunc">{unlocked ? s.label : `Lv ${s.unlockLevel}`}</span>
                </button>
              )
            })}
          </div>
          <p className="g-lede g-mt-2">
            One accent, on the same paper either way. It marks a derived value, a live value or a target — nothing else.
            A few schemes unlock as you level up.
          </p>
        </div>

        <div className="g-mt-4">
          <span className="g-label">Style</span>
          <div className="g-mt-2">
            <OptionList value={uiStyle} onChange={changeStyle} options={STYLE_OPTIONS} ariaLabel="UI style" />
          </div>
          <p className="g-lede g-mt-2">A stored preference that rides your account. Syncs across your devices.</p>
        </div>
      </Section>

      <Section label="Reach">
        <div className="g-mt-3">
          <Segmented value={hand} onChange={changeHand} options={HAND_OPTIONS} ariaLabel="Handedness" block />
        </div>
        <p className="g-lede g-mt-3">
          The dock’s log button, the clock chip and the jot gutter sit under your {hand} thumb.
        </p>

        {/* Haptics — only meaningful where the Vibration API exists (Android/Chrome;
            iOS Safari/PWA has no web vibration, so we hide the control there). */}
        {isHapticsSupported() && (
          <Group className="g-mt-4">
            <Toggle
              label="Haptics"
              sub="A buzz on every step, drag and goal"
              checked={hapticsOn}
              onChange={changeHaptics}
            />
          </Group>
        )}
      </Section>

      <Section label="Tab bar">
        <div className="g-mt-2">
          <NavOrderEditor />
        </div>
        <p className="g-lede g-mt-3">Drag to reorder. The last tab sits under your {hand} thumb.</p>
      </Section>

      {/* Auto-share to Bluesky — global master switch */}
      <SharingSection />

      {/* Safety & moderation — default engagement gate + blocked accounts */}
      <ModerationSection />

      {/* Agent access */}
      <AgentAccess />

      <Section label="Get started">
        <Group>
          <Row
            label="Set up your trackers"
            sub="Starter trackers, and how your data works"
            chevron
            onPress={openOnboarding}
          />
        </Group>
      </Section>

      <Section label="About">
        <Group>
          <Row label="Version" value={`v${version}${commit && commit !== 'dev' ? ` · ${commit}` : ''}`} tone="quiet" />
          {buildTime && <Row label="Updated" value={relativeTime(buildTime.toISOString())} tone="quiet" />}
        </Group>
        <div className="g-inline g-mt-3">
          <Btn onClick={onCheckUpdates} disabled={checking} icon={<RefreshCw size={16} className={checking ? 'g-spin' : ''} />}>
            {checking ? 'Checking…' : 'Check for updates'}
          </Btn>
          <Btn onClick={downloadData} icon={<Download size={16} />}>
            Download my data
          </Btn>
        </div>
        <p className="g-lede g-mt-3">
          Your data lives in your own AT Protocol repo and is world-readable. Unlisted keeps a tracker out of this app’s
          social surfaces; it is not encryption. Everything works offline and syncs on reconnect. Download my data saves
          it all as local JSON — your repo stays the source of truth.
        </p>
      </Section>
    </>
  )
}

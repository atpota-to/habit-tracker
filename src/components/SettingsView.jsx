import { useState } from 'react'
import { LogOut, RefreshCw, Download } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { openOnboarding } from '../state/onboardingStore.js'
import { getThemeChoice, setThemeChoice, getScheme, setScheme } from '../utils/theme.js'
import { getHand, setHand } from '../utils/hand.js'
import { COLOR_SCHEMES, isSchemeUnlocked } from '../constants/schemes.js'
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
import SpacesSection from './SpacesSection.jsx'
import PageHead from './grain/PageHead.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Segmented from './grain/Segmented.jsx'
import Toggle from './grain/Toggle.jsx'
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

// Two papers, no auto — 'system' survives only as a legacy stored value
// (treated as unpinned; the clock decides until a real choice pins one).
const THEME_OPTIONS = [
  { value: 'light', label: 'Day', short: 'Day' },
  { value: 'dark', label: 'Night', short: 'Night' },
]

const HAND_OPTIONS = [
  { value: 'right', label: 'Right hand', short: 'Right' },
  { value: 'left', label: 'Left hand', short: 'Left' },
]

// `preferences.uiStyle` is still written and still rides the account (the lexicon
// enum is preserved), but it has NO picker: docs/grain.md §A.7 makes `data-ui-style`
// inert — no CSS keys off it — so the old two-row radio group changed nothing while
// advertising glass, a living sky, round dials and serif type, four things Grain
// bans. Grain is the only style; a control that does nothing is worse than none.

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
  // A legacy 'system' in the record means unpinned — resolve it so the two-cell
  // picker always shows the paper you're actually on.
  const prefs = preferences?.value
  const theme = prefs?.theme === 'light' || prefs?.theme === 'dark' ? prefs.theme : getThemeChoice()
  const hand = prefs?.hand || getHand()
  const scheme = prefs?.scheme || getScheme()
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
        {/* Both controls in the section share one label-then-control rhythm; the
            visible name and the ariaLabel agree. */}
        <div className="g-mt-3">
          <span className="g-label">Paper</span>
          <div className="g-mt-2">
            <Segmented value={theme} onChange={changeTheme} options={THEME_OPTIONS} ariaLabel="Paper" block />
          </div>
        </div>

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
                  {/* A picker cell always says what it is picking. The gate goes in
                      the sub line — replacing the NAME with "Lv 10" left two cells
                      unreadable, and the app knew the name all along (the toast said
                      it). Dim + the disabled treatment carry the locked signal. */}
                  <span className="g-k g-k--stack">
                    <b>{s.label}</b>
                    {!unlocked && <span className="g-sub">Level {s.unlockLevel}</span>}
                  </span>
                </button>
              )
            })}
          </div>
          <p className="g-lede g-mt-2">A few schemes unlock as you level up.</p>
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
        {/* No wrapper div: the editor's group must sit right under the head so
            the head's rule alone opens the run — a hairline OR 1u, never both. */}
        <NavOrderEditor />
        <p className="g-lede g-mt-3">Drag to reorder. The last tab sits under your {hand} thumb.</p>
      </Section>

      {/* Auto-share to Bluesky — global master switch */}
      <SharingSection />

      {/* Safety & moderation — default engagement gate + blocked accounts */}
      <ModerationSection />

      <SpacesSection />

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

      {/* The asks — support and referrals — sit below every actual setting:
          the page's one job is settings, and promotion never out-shouts them.
          A pending referral invite also shows in onboarding, so it isn't buried. */}
      <SupporterSection />
      <ReferralSection />

      <Section label="About">
        {/* Every control on a settings screen is a row (§F.4) — the two rare
            actions ride the same hairline run as Version · Updated. */}
        <Group>
          <Row label="Version" value={`v${version}${commit && commit !== 'dev' ? ` · ${commit}` : ''}`} tone="quiet" />
          {buildTime && <Row label="Updated" value={relativeTime(buildTime.toISOString())} tone="quiet" />}
          <Row
            label="Check for updates"
            sub={checking ? 'Checking…' : null}
            icon={<RefreshCw size={18} className={checking ? 'g-spin' : ''} />}
            onPress={onCheckUpdates}
            disabled={checking}
          />
          <Row label="Download my data" sub="Everything as local JSON" icon={<Download size={18} />} onPress={downloadData} />
        </Group>
        <p className="g-lede g-mt-3">
          Your data lives in your own AT Protocol repo and is world-readable. Unlisted keeps a tracker out of this app’s
          social surfaces; it is not encryption.
        </p>
      </Section>
    </>
  )
}

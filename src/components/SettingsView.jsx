import { useMemo, useState } from 'react'
import { useAuth } from '../hooks/useAuth.js'
import { useChrome } from '../hooks/useChrome.js'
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
import NavOrderEditor from './NavOrderEditor.jsx'
import AgentAccess from './AgentAccess.jsx'
import SupporterSection from './SupporterSection.jsx'
import ReferralSection from './ReferralSection.jsx'
import SharingSection from './SharingSection.jsx'
import ModerationSection from './ModerationSection.jsx'
import SpacesSection from './SpacesSection.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import BackLink from './mt/BackLink.jsx'
import { PageRow } from './PageFrame.jsx'
import Inspector, { InspectorSection } from './mt/Inspector.jsx'
import { useIsMobile } from '../hooks/useIsMobile.js'

const { version, commit, buildTime } = getVersionInfo()

// Two papers, no auto — 'system' survives only as a legacy stored value
// (treated as unpinned; the clock decides until a real choice pins one).
const PAPER_WORDS = [
  { id: 'light', label: 'Day' },
  { id: 'dark', label: 'Night' },
]

const HAND_WORDS = [
  { id: 'right', label: 'Right' },
  { id: 'left', label: 'Left' },
]

const ONOFF = [
  { id: 'on', label: 'On' },
  { id: 'off', label: 'Off' },
]

// APP SETTINGS — MULTITRACK §G "App settings", row grammar per Settings.dc.html.
//
// Sections of rows and nothing else. Every setting is reachable from the first
// second (rule 5); nothing is behind an accordion, a menu or an "Advanced"
// gate, and every toggle that used to be a switch is an on/off pair of WORDS
// (rule 4 — there is no switch in this app).
export default function SettingsView() {
  const { session, logout } = useAuth()
  const store = useTrackers()
  const { preferences } = store
  const { level, referralPerks } = useLeveling()
  const [checking, setChecking] = useState(false)

  const isMobile = useIsMobile()

  const chrome = useMemo(
    () => ({
      // The way out: the bar's on desktop, the dock's page row on a phone (§C.3).
      left: isMobile ? null : <BackLink to="/profile">You</BackLink>,
      zoom: isMobile ? <PageRow left={<BackLink to="/profile">You</BackLink>} /> : null,
      title: 'Settings',
      // §C.2: at desktop widths the rows keep their column and the account
      // they belong to is read beside them, rather than half the paper
      // standing empty.
      page: isMobile ? undefined : 'insp',
    }),
    [isMobile]
  )
  useChrome(chrome)

  // The synced record is the source of truth once loaded; fall back to the
  // local pre-paint cache before it arrives (or when no record exists yet).
  // A legacy 'system' in the record means unpinned — resolve it so the two
  // words always underline the paper you are actually on.
  const prefs = preferences?.value
  const theme = prefs?.theme === 'light' || prefs?.theme === 'dark' ? prefs.theme : getThemeChoice()
  const hand = prefs?.hand || getHand()
  const scheme = prefs?.scheme || getScheme()
  const hapticsOn = prefs?.haptics !== false

  const downloadData = () => {
    exportAllJson(store)
    pushToast('Export downloaded', 'success', 2500)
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
  const changeHaptics = (v) => {
    const on = v === 'on'
    setHaptics(on)
    if (on) haptic('medium') // a little confirmation buzz you can feel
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

  // The twelve ids stay in the lexicon and stay choosable; a locked one says
  // what unlocks it and cannot be picked. None of them changes the look any
  // more — colour names a track now, not the app — and the row above says so.
  const schemeWords = COLOR_SCHEMES.map((s) => {
    const unlocked = isSchemeUnlocked(s.id, level, referralPerks?.premiumSchemes)
    return {
      id: s.id,
      label: unlocked ? s.label : `${s.label} · unlocks at level ${s.unlockLevel}`,
      disabled: !unlocked,
    }
  })
  const schemeLabel = COLOR_SCHEMES.find((s) => s.id === scheme)?.label || 'Sky'

  const account = [
    { k: 'Signed in', v: session?.handle ? `@${session.handle}` : 'You' },
    { k: 'Level', v: level ? `Level ${level}` : '—' },
    { k: 'Paper', v: theme === 'dark' ? 'Night' : 'Day' },
    { k: 'Hand', v: hand === 'left' ? 'Left' : 'Right' },
    ...(isHapticsSupported() ? [{ k: 'Haptics', v: hapticsOn ? 'On' : 'Off' }] : []),
    { k: 'Version', v: `v${version}${commit && commit !== 'dev' ? ` · ${commit}` : ''}` },
  ]

  return (
    <>
    <div className="mt-set">
      <SupporterSection />
      <SharingSection />
      <ReferralSection />
      <ModerationSection />
      <SpacesSection />

      <Section label="Handedness">
        <Group>
          <Row>
            <span className="mt-row-k">Hand</span>
            <Words value={hand} onChange={changeHand} options={HAND_WORDS} ariaLabel="Handedness" />
            <span className="mt-row-t" aria-hidden="true" />
          </Row>
          {/* Haptics only exist where the Vibration API does (Android/Chrome;
              iOS Safari and its PWA have none), so the row is absent there
              rather than dead. */}
          {isHapticsSupported() ? (
            <Row>
              <span className="mt-row-k">Haptics</span>
              <Words
                value={hapticsOn ? 'on' : 'off'}
                onChange={changeHaptics}
                options={ONOFF}
                ariaLabel="Haptics"
              />
              <span className="mt-row-t" aria-hidden="true" />
            </Row>
          ) : null}
        </Group>
      </Section>

      <Section label="Paper">
        <Group>
          <Row>
            <span className="mt-row-k">Paper</span>
            <Words value={theme} onChange={changeTheme} options={PAPER_WORDS} ariaLabel="Paper" />
            <span className="mt-row-t" aria-hidden="true" />
          </Row>
        </Group>
      </Section>

      <Section label="Colour scheme">
        <Group>
          <Row
            k="Scheme"
            v={schemeLabel}
            note="Changes nothing on screen now; it only rides along in your preferences record."
          />
        </Group>
        <div className="mt-mt-3">
          <Words value={scheme} onChange={changeScheme} options={schemeWords} ariaLabel="Colour scheme" />
        </div>
      </Section>

      <Section label="Tab order">
        <NavOrderEditor />
      </Section>

      <Section label="Achievements">
        <Group>
          <Row k="Achievements" v="Level, badges and XP" t="›" onClick={openAchievements} />
        </Group>
      </Section>

      <Section label="Data">
        <Group>
          <Row
            k="Download"
            v="All your records, as JSON"
            t="›"
            onClick={downloadData}
            ariaLabel="Download my data as JSON"
          />
        </Group>
      </Section>

      <AgentAccess />

      <Section label="About">
        <Group>
          <Row k="Version" v={`v${version}${commit && commit !== 'dev' ? ` · ${commit}` : ''}`} />
          {buildTime ? <Row k="Updated" v={relativeTime(buildTime.toISOString())} /> : null}
          <Row
            k="Updates"
            v={checking ? 'Checking…' : 'Check for a new version'}
            t="›"
            onClick={onCheckUpdates}
            disabled={checking}
          />
          <Row k="Onboarding" v="Walk through setting up again" t="›" onClick={openOnboarding} />
          <Row k="Signed in" v={session?.handle ? `@${session.handle}` : 'You'} />
          <Row
            k="Sign out"
            v="Ends this session on this device"
            t="›"
            onClick={logout}
            ariaLabel="Sign out"
          />
        </Group>
      </Section>
    </div>

    {isMobile ? (
      <span />
    ) : (
      <Inspector>
        <InspectorSection label="Account">
          <div className="mt-h mt-mt-1">{session?.displayName || session?.handle || 'You'}</div>
        </InspectorSection>
        <InspectorSection label="As it stands">
          {account.map((f) => (
            <div key={f.k} className="mt-between mt-meta">
              <span className="mt-dim">{f.k}</span>
              <span className="mt-ink">{f.v}</span>
            </div>
          ))}
        </InspectorSection>
        <InspectorSection label="Your records">
          <p className="mt-meta mt-dim">
            Your records live in your own AT Protocol repository and are world-readable. Unlisted
            keeps a track off this app’s feed and profiles; it is not encryption.
          </p>
        </InspectorSection>
      </Inspector>
    )}
    </>
  )
}

// The settings rows (D16 "Settings"; plan P5.5), shared by You (/profile)
// and the fuller Settings page (/settings), so both read and write the same
// way. Each row is a D16 row: its title, its value in --dim, a chevron; a
// press opens the choices in a sheet (a dialog on desktop), which apply at
// once. Every write goes through the store's offline-first actions.
//
//   Check-ins · 3                 the list of check-ins (spec §10.9)
//   Pause check-ins · Off         until when (D-1 pausedUntil)
//   New trackers start as · Public                  (D-6, D-20, D-35)
//   Who can like and reply · People you follow      "For new trackers" under it: the
//                                 default only stamps new trackers (docs/MODERATION.md
//                                 §2); its sheet says so and offers "Use it for all"
//   Show my streak on my profile · Off              (D-10, D-16) + the one honest line
//   Private spaces · Just you     (P6.10: Not available, Just you or 2 groups)
//   Theme · System                (D-5; applies at once, synced)
//   Units · Metric                (D-24; synced; the device's region until chosen)
//   Keyboard shortcuts · On       (spec §8, D-17; this device)
//   Accounts · 2 signed in        (P9.1: switch, add, sign out of another,
//                                 forget; the value only once there are two)
//   Notifications · 2 new, Blocked accounts · 2
//   Email newsletter · Off, Email notifications · Off   (Settings only, D-41:
//                                 only once the backend says an address is
//                                 kept, which the account's host shares at
//                                 sign-in; both start off, and the newsletter
//                                 can be turned on at the terms step too;
//                                 hooks/useEmailChoices)
//   Bluesky follows and blocks · On   (Settings only, D-36: whether they count
//                                 here, BskyGraphSheet; once the AppView can)
//   Your data · Download          (P6.17: the account as one JSON file)
//   Agent access                  (Settings only: the instructions for an AI
//                                 agent and SKILL.md, AgentSheet)
//   Delete account                (Settings only, last in Your account: its
//                                 page, DeleteAccount.jsx)
//   Support the app · Supporter   (P6.15: Monthly, Yearly, Patreon; Manage
//                                 once you are one; hidden when none of
//                                 them is set up and you aren't one; no
//                                 value on You, whose head wears the badge)
//   You were invited · Mira Okafor  while a ?ref= invite is unanswered: the
//                                 same prompt as first run (ReferralSheet)
//   Invite friends                the invites page (/settings/invites)
//   Privacy policy, Terms of use, Contact   (Settings only: the legal pages)
//   Sign out                      (asks first when it would lose something;
//                                 "Signed in as" beside it, except on You,
//                                 whose head prints the handle)
//
// Before the first load lands (a new device with no snapshot) the account
// rows print no value rather than defaults that may not be yours (P6.18);
// Blocked accounts says "None" only once a load has read them all.
//
// `layout="list"` is You's one list; `layout="sections"` (with `full`) is the
// Settings page: the same rows under headings, plus Haptics (on a touch
// device that can vibrate), posting to Bluesky, Replay first run and the
// app's version.
import { useId, useMemo, useRef, useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, List, ListRow, ResponsiveSheet, Section } from '../../ui'
import { CHECKINS_PATH, DELETE_ACCOUNT_PATH, INVITES_PATH, SPACES_PATH } from '../../app/nav.js'
import { CONTACT_PATH, PRIVACY_PATH, TERMS_PATH } from '../../constants/legal.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useOwnGraph } from '../../hooks/useOwnRecords.js'
import { useGraphOffered } from '../../hooks/useBskyGraph.js'
import { useReferralInvite } from '../../hooks/useReferralInvite.js'
import { FromSettingsLink, FromYouLink } from '../../hooks/useYouBack.js'
import { useSettingsTheme } from '../../hooks/useSettingsTheme.js'
import { useSupportInfo, supportSheetChoice } from '../../hooks/useSupportInfo.js'
import { useEmailChoices } from '../../hooks/useEmailChoices.js'
import { useAuth } from '../../hooks/useAuth.js'
import { openAccounts } from '../../app/overlays.js'
import { accountsRowValue } from '../../utils/accounts.js'
import {
  applyEngagementToAll,
  setAutoShareEnabled,
  setDefaultEngagement,
  setDefaultVisibility,
  setHaptics,
  setShowStreak,
  setUnits,
  useCheckinConfig,
  useCheckinsKnown,
  useDefaultVisibility,
  usePartsState,
  useTrackers,
} from '../../state/trackerStore.js'
import { setKeyboardShortcuts, useCheckinDevice } from '../../state/checkinDevice.js'
import { unreadCount, useNotifications } from '../../state/notificationStore.js'
import { openOnboarding } from '../../state/onboardingStore.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { accountExportNote, accountPartsHold, exportAllJson } from '../../utils/exportData.js'
import { effectiveEngagement } from '../../utils/engagement.js'
import { DELETE_WORDS } from '../../utils/accountDeletion.js'
import { isHapticsSupported } from '../../utils/haptics.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import { spacesRowValue } from '../../utils/spacesView.js'
import { useSpaces } from '../../state/spaceStore.js'
import { checkForUpdates, getVersionInfo } from '../../utils/versionService.js'
import {
  ENGAGEMENT_SCOPE,
  ENGAGEMENT_SHEET_WORDS,
  STREAK_HONESTY,
  STREAK_HONESTY_FULL,
  YOUR_DATA_WORDS,
  autoShareChoices,
  blockedWord,
  checkinsWord,
  emailNewsChoices,
  emailNotificationChoices,
  emailSheetWords,
  engagementAppliedWords,
  engagementChoices,
  engagementOf,
  engagementTargets,
  engagementWord,
  notificationsWord,
  onOffWord,
  pauseOf,
  pauseWord,
  shortcutChoices,
  showStreakOf,
  streakChoices,
  themeChoices,
  themeWord,
  unitsChoices,
  unitsOf,
  unitsWord,
  updateCheckWords,
  visibilityChoices,
  visibilityWord,
} from '../../utils/youSettings.js'
import { GRAPH_ROW, graphSettings, graphWord } from '../../utils/bskyGraph.js'
import AgentSheet from './AgentSheet.jsx'
import BskyGraphSheet from './BskyGraphSheet.jsx'
import ChoiceSheet from './ChoiceSheet.jsx'
import NotLoadedNote from './NotLoadedNote.jsx'
import PauseSheet from './PauseSheet.jsx'
import ReferralSheet from './ReferralSheet.jsx'
import SignOut from './SignOut.jsx'
import s from './Settings.module.css'

const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`
const inSpace = (t) => isSpaceUri(t?.uri)

// "Vibrate on a tap" only where a tap can vibrate: the API alone is not
// enough (desktop Chromium has navigator.vibrate and no motor).
function canVibrate() {
  if (!isHapticsSupported()) return false
  try {
    return typeof window !== 'undefined' && !!window.matchMedia?.('(pointer: coarse)').matches
  } catch {
    return false
  }
}

/** The rows as data: [{ id, group, title, subtitle?, value?, href?, onClick?, dialog? }]. */
function useRows({ full, open, theme, referrerName, supporterInHead, email }) {
  const { preferences, trackers, graph, status, pendingReferrer } = useTrackers()
  const config = useCheckinConfig()
  const known = useCheckinsKnown()
  const startsAs = useDefaultVisibility()
  const { keyboardShortcuts } = useCheckinDevice()
  const spaces = useSpaces()
  const { items, lastSeen } = useNotifications()
  const support = useSupportInfo()
  const now = useMinute()
  const own = useOwnGraph('block')
  const { accounts } = useAuth()
  const p = preferences?.value
  const bsky = graphSettings(p)
  const graphOffered = useGraphOffered(full) || bsky.follows || bsky.blocks
  // A first load with no snapshot: the account's own values aren't in yet.
  const ready = status === 'ready'
  const checkinsKnown = known || !!config
  const count = (config?.value?.checkins || []).filter((c) => c && typeof c.id === 'string').length
  const pause = pauseOf(config?.value, now)
  const when = (word) => (ready ? word : '')
  // A row that opens a sheet says so: aria-haspopup="dialog" (a sheet is a dialog at every size).
  const opens = (id) => ({ onClick: () => open(id), dialog: true })

  const rows = [
    { id: 'checkins', group: 'checkins', title: 'Check-ins', value: checkinsWord(count, checkinsKnown), href: CHECKINS_PATH },
    // Pausing with nothing to pause means nothing; the row comes with the first check-in.
    count || pause.paused ? { id: 'pause', group: 'checkins', title: 'Pause check-ins', value: pauseWord(pause, now), ...opens('pause') } : null,
    { id: 'visibility', group: 'sharing', title: 'New trackers start as', value: when(visibilityWord(startsAs)), ...opens('visibility') },
    // The default reaches new trackers only (docs/MODERATION.md §2), so the row says its scope.
    {
      id: 'engagement',
      group: 'sharing',
      title: 'Who can like and reply',
      subtitle: ENGAGEMENT_SCOPE,
      value: when(engagementWord(engagementOf(p))),
      ...opens('engagement'),
    },
    // With no check-ins there is no streak to show; the row comes with the first one.
    !checkinsKnown || count
      ? {
          id: 'streak',
          group: 'sharing',
          title: 'Show my streak on my profile',
          subtitle: STREAK_HONESTY,
          value: when(onOffWord(showStreakOf(p))),
          ...opens('streak'),
        }
      : null,
    // Private spaces (P6.10): whether they work here, else how many groups.
    // On You's short list only where they work (D16 draws no dead end);
    // Settings always has it, so the reason stays reachable.
    full || spaces.supported ? { id: 'spaces', group: 'sharing', title: 'Private spaces', value: spacesRowValue(spaces), href: SPACES_PATH } : null,
    full ? { id: 'autoShare', group: 'sharing', title: 'Post to Bluesky as you log', value: when(p?.autoShareEnabled === false ? 'Paused' : 'On'), ...opens('autoShare') } : null,
    { id: 'theme', group: 'device', title: 'Theme', value: themeWord(theme), ...opens('theme') },
    // Metric or Imperial (D-24): until the account chooses, the device's region.
    { id: 'units', group: 'device', title: 'Units', value: when(unitsWord(unitsOf(p))), ...opens('units') },
    { id: 'keys', group: 'device', title: 'Keyboard shortcuts', value: onOffWord(keyboardShortcuts), ...opens('keys') },
    full && canVibrate() ? { id: 'haptics', group: 'device', title: 'Vibrate on a tap', value: when(onOffWord(p?.haptics !== false)), ...opens('haptics') } : null,
    { id: 'accounts', group: 'account', title: 'Accounts', value: accountsRowValue((accounts || []).filter((a) => a.signedIn).length), onClick: () => openAccounts(), dialog: true },
    { id: 'notifications', group: 'account', title: 'Notifications', value: notificationsWord(unreadCount(items, lastSeen)), href: '/notifications' },
    // Settings only, and only where an address is kept: with none there is
    // nothing to choose.
    full && email?.email ? { id: 'emailNews', group: 'account', title: 'Email newsletter', value: onOffWord(email.news), ...opens('emailNews') } : null,
    full && email?.email ? { id: 'emailNotify', group: 'account', title: 'Email notifications', value: onOffWord(email.notifications), ...opens('emailNotify') } : null,
    // "None" only once the blocks are known to be all of them (hooks/useOwnRecords).
    { id: 'blocked', group: 'account', title: 'Blocked accounts', value: own === 'known' || graph.blocks.length ? blockedWord(graph.blocks.length) : '', href: '/settings/blocked' },
    full && graphOffered ? { id: 'bskyGraph', group: 'account', title: GRAPH_ROW, value: when(graphWord(bsky)), ...opens('bskyGraph') } : null,
    { id: 'data', group: 'account', title: 'Your data', value: when('Download'), ...opens('data') },
    full ? { id: 'agent', group: 'account', title: 'Agent access', ...opens('agent') } : null,
    full ? { id: 'deleteAccount', group: 'account', title: DELETE_WORDS.row, href: DELETE_ACCOUNT_PATH } : null,
    support.showStripe || support.patreonUrl || support.isSupporter
      ? {
          id: 'support',
          group: 'support',
          title: 'Support the app',
          // Where the head already wears the Supporter badge (You), the row doesn't say it again.
          value: support.isSupporter && !supporterInHead ? 'Supporter' : '',
          ...opens('support'),
        }
      : null,
    pendingReferrer?.did ? { id: 'referral', group: 'support', title: 'You were invited', value: referrerName, ...opens('referral') } : null,
    { id: 'invite', group: 'support', title: 'Invite friends', href: INVITES_PATH },
    full ? { id: 'replay', group: 'about', title: 'Replay first run', onClick: () => openOnboarding() } : null,
    // The legal pages (constants/legal.js), also public and linked from the landing.
    full ? { id: 'privacy', group: 'about', title: 'Privacy policy', href: PRIVACY_PATH } : null,
    full ? { id: 'terms', group: 'about', title: 'Terms of use', href: TERMS_PATH } : null,
    full ? { id: 'contact', group: 'about', title: 'Contact', href: CONTACT_PATH } : null,
  ].filter(Boolean)
  return { rows, startsAs, pause, now, preferences: p, trackers, support, ready, pendingReferrer }
}

const GROUPS = [
  { id: 'checkins', title: 'When you’re asked' },
  { id: 'sharing', title: 'Sharing' },
  { id: 'device', title: 'Appearance and keys' },
  { id: 'account', title: 'Your account' },
  { id: 'support', title: 'Support' },
  { id: 'about', title: 'About' },
]

function Rows({ rows, label, labelledBy, linkAs }) {
  return (
    <List label={label} labelledBy={labelledBy}>
      {rows.map((r) => (
        <ListRow
          key={r.id}
          // A subtitle would lift the title to 800 (D12's rows); D16 keeps every settings title at 700.
          title={r.subtitle ? <span className={s.rowTitle}>{r.title}</span> : r.title}
          subtitle={r.subtitle}
          value={r.value || undefined}
          href={r.href}
          linkAs={r.href ? linkAs : undefined}
          onClick={r.onClick}
          aria-haspopup={r.dialog ? 'dialog' : undefined}
          size="sm"
          data-row={r.id}
        />
      ))}
    </List>
  )
}

/**
 * Units (D-24): ChoiceSheet's look, with one difference. Until the account
 * chooses, the device's region shows selected; a press on it is the choice
 * too (a radio already checked fires no change, and Space on it no click),
 * so the device's default can become every device's. Opening and closing
 * write nothing.
 */
function UnitsSheet({ open, onClose, preferences }) {
  const options = unitsChoices()
  const shown = unitsOf(preferences)
  const chosen = options.some((o) => o.value === preferences?.units)
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Units"
      footer={
        <Button full onClick={onClose}>
          Done
        </Button>
      }
    >
      <div className={s.sheetBody}>
        <ChoiceGroup legend="Units" hideLegend value={shown} onChange={(v) => setUnits(v)}>
          {options.map((o) => {
            // Another option writes through onChange; only the shown one, unchosen,
            // needs the press: a click, or Space (which a checked radio ignores).
            const pick = !chosen && o.value === shown ? () => setUnits(o.value) : undefined
            return (
              <ChoiceCard
                key={o.value}
                value={o.value}
                title={o.title}
                description={o.description}
                onClick={pick}
                onKeyUp={pick && ((e) => e.key === ' ' && pick())}
              />
            )
          })}
        </ChoiceGroup>
      </div>
    </ResponsiveSheet>
  )
}

/** The app's version and a check for a new one (Settings page only). */
function About() {
  const v = getVersionInfo()
  const { online } = useSync()
  const [busy, setBusy] = useState(false)
  const check = async () => {
    setBusy(true)
    try {
      pushToast(updateCheckWords(await checkForUpdates()))
    } finally {
      setBusy(false)
    }
  }
  const built = v.buildTime ? v.buildTime.toLocaleDateString(undefined, { day: 'numeric', month: 'long', year: 'numeric' }) : ''
  return (
    <div className={s.about}>
      <p className={s.aboutLine}>
        Version {v.version || 'unknown'}
        {v.commit ? ` (${v.commit})` : ''}
        {built ? `, built ${built}` : ''}
      </p>
      <div>
        <Button variant="secondary" size="sm" onClick={check} busy={busy} busyLabel="Checking" disabled={!online}>
          Check for a new version
        </Button>
      </div>
      {!online && <p className={s.aboutLine}>You’re offline. Checking needs a connection.</p>}
    </div>
  )
}

/**
 * @param {{ layout?: 'list' | 'sections', full?: boolean, labelledBy?: string, supporterInHead?: boolean, handleInHead?: boolean }} props
 *   labelledBy: the heading that names the one list (You's "Settings")
 *   supporterInHead: the screen's head wears the Supporter badge whenever you
 *   are one (You), so the Support row prints no value (one fact, one place)
 *   handleInHead: the screen's head prints your handle (You), so Sign out
 *   doesn't say "Signed in as" it again
 */
export default function SettingsRows({ layout = 'list', full = false, labelledBy, supporterInHead = false, handleInHead = false }) {
  // A page a row opens names where it was opened from (hooks/useYouBack).
  const rowLink = layout === 'sections' ? FromSettingsLink : FromYouLink
  const [sheet, setSheet] = useState(null)
  const close = () => setSheet(null)
  const groupId = useId()
  const { online } = useSync()
  const { keyboardShortcuts } = useCheckinDevice()
  const [theme, chooseTheme] = useSettingsTheme()
  const store = useTrackers()
  // Who sent a pending invite, by the same lookup the prompt uses.
  const referrerName = useReferralInvite(store.pendingReferrer).name || ''
  // The address and the two email choices: read only where they are shown.
  const email = useEmailChoices({ enabled: full })
  const { rows, startsAs, pause, now, preferences: p, trackers, support, ready, pendingReferrer } = useRows({ full, open: setSheet, theme, referrerName, supporterInHead, email })
  const [applying, setApplying] = useState(false)
  const supportRef = useRef(null)
  // Your data's Try again (NotLoadedNote): once the trackers land, focus goes to Download.
  const dataRef = useRef(null)
  const dataAgain = useLoadRetry('data', sheet === 'data' && !ready, { target: () => dataRef.current })
  // A form's private values (D-26): the file waits for the parts while they
  // may still be read, and says which columns it leaves out where they can't.
  const partsState = usePartsState()
  const dataHeld = useMemo(() => accountPartsHold(store, partsState), [store.trackers, store.entriesByTracker, partsState]) // eslint-disable-line react-hooks/exhaustive-deps
  const dataWaits = dataHeld?.hold === 'loading'
  // Patreon's own page, the Apple Account line, or Stripe's portal (a Stripe
  // plan that counts keeps Manage your support while Stripe is offered).
  const { manageOnPatreon, appStoreOnly, manageStripe, actions: supportActions } = supportSheetChoice(support)

  const grouped = useMemo(
    () => GROUPS.map((g) => ({ ...g, rows: rows.filter((r) => r.group === g.id) })).filter((g) => g.rows.length),
    [rows],
  )

  const engagement = engagementOf(p)
  // Trackers in a space can't be liked or replied to: they aren't counted or rewritten.
  const targets = engagementTargets(trackers, inSpace)
  // A viewer reads a tracker's own mode, never this default (utils/engagement.js),
  // so the sheet says how many don't use it yet.
  const differ = targets.filter((t) => effectiveEngagement(t) !== engagement).length
  const applyAll = async () => {
    setApplying(true)
    try {
      const n = await applyEngagementToAll(engagement, { include: (t) => !inSpace(t) })
      pushToast(engagementAppliedWords(engagement, n))
    } catch {
      pushToast('Couldn’t change every tracker. Try again.', 'error')
    } finally {
      setApplying(false)
    }
  }

  const download = () => {
    if (!ready || dataWaits) return
    try {
      exportAllJson(store)
      pushToast('Saved tracker-data.json to this device.')
      close()
    } catch {
      pushToast('Couldn’t make the file. Try again.', 'error')
    }
  }

  return (
    <>
      {layout === 'sections' ? (
        // Headings over lists, not landmarks: six regions each holding a list
        // of the same name would read "Sharing region, Sharing heading,
        // Sharing list". Each list is named by its heading.
        <div className={s.sections}>
          {grouped.map((g) => (
            <Section key={g.id} as="div" id={`${groupId}-${g.id}`} title={g.title} className={s.panel}>
              <Rows rows={g.rows} labelledBy={`${groupId}-${g.id}`} linkAs={rowLink} />
              {g.id === 'about' && <About />}
            </Section>
          ))}
        </div>
      ) : (
        <Rows rows={rows} labelledBy={labelledBy} label={labelledBy ? undefined : 'Settings'} linkAs={rowLink} />
      )}

      <SignOut handleInHead={handleInHead} />

      <PauseSheet open={sheet === 'pause'} onClose={close} pause={pause} now={now} />

      <ChoiceSheet
        open={sheet === 'visibility'}
        onClose={close}
        title="New trackers start as"
        description="Each tracker can change it later, in its own settings. Copies start this way too, unless your original is off your profile. Health trackers always ask."
        options={visibilityChoices()}
        value={startsAs}
        onChange={(v) => setDefaultVisibility(v)}
      />

      <ChoiceSheet
        open={sheet === 'engagement'}
        onClose={close}
        title="Who can like and reply"
        description={ENGAGEMENT_SHEET_WORDS}
        options={engagementChoices()}
        value={engagement}
        onChange={(v) => setDefaultEngagement(v)}
      >
        {differ > 0 && (
          <div className={s.sheetExtra}>
            <div>
              <Button variant="secondary" size="sm" onClick={applyAll} busy={applying} busyLabel="Changing every tracker">
                {`Use it for all ${plural(targets.length, 'tracker')}`}
              </Button>
            </div>
            <p className={s.sheetNote}>
              {`${differ === targets.length ? 'None of them use it yet' : `${differ} of them ${differ === 1 ? 'uses' : 'use'} something else now`}. This replaces what each one says; likes and replies they already have stay.`}
            </p>
          </div>
        )}
      </ChoiceSheet>

      <ChoiceSheet
        open={sheet === 'streak'}
        onClose={close}
        title="Show my streak on my profile"
        options={streakChoices()}
        value={showStreakOf(p) ? 'on' : 'off'}
        onChange={(v) => setShowStreak(v === 'on')}
        note={STREAK_HONESTY_FULL}
      />

      <ChoiceSheet
        open={sheet === 'autoShare'}
        onClose={close}
        title="Post to Bluesky as you log"
        description="For every tracker at once. Each one chooses whether and when it posts."
        options={autoShareChoices()}
        value={p?.autoShareEnabled === false ? 'off' : 'on'}
        onChange={(v) => setAutoShareEnabled(v === 'on')}
      />

      <ChoiceSheet
        open={sheet === 'emailNews'}
        onClose={close}
        title="Email newsletter"
        description={emailSheetWords(email.email)}
        options={emailNewsChoices()}
        value={email.news ? 'on' : 'off'}
        onChange={(v) => email.set('news', v === 'on')}
      />

      <ChoiceSheet
        open={sheet === 'emailNotify'}
        onClose={close}
        title="Email notifications"
        description={emailSheetWords(email.email)}
        options={emailNotificationChoices()}
        value={email.notifications ? 'on' : 'off'}
        onChange={(v) => email.set('notifications', v === 'on')}
      />

      {full && <BskyGraphSheet open={sheet === 'bskyGraph'} onClose={close} />}

      {full && <AgentSheet open={sheet === 'agent'} onClose={close} />}

      <ChoiceSheet open={sheet === 'theme'} onClose={close} title="Theme" options={themeChoices()} value={theme} onChange={chooseTheme} />

      <UnitsSheet open={sheet === 'units'} onClose={close} preferences={p} />

      <ChoiceSheet
        open={sheet === 'keys'}
        onClose={close}
        title="Keyboard shortcuts"
        description="On this device only. They never fire while you type."
        options={shortcutChoices()}
        value={keyboardShortcuts ? 'on' : 'off'}
        onChange={(v) => setKeyboardShortcuts(v === 'on')}
      />

      <ChoiceSheet
        open={sheet === 'haptics'}
        onClose={close}
        title="Vibrate on a tap"
        description="A short buzz when you log, like or tick a step, where the device can."
        options={[
          { value: 'on', title: 'On' },
          { value: 'off', title: 'Off' },
        ]}
        value={p?.haptics !== false ? 'on' : 'off'}
        onChange={(v) => setHaptics(v === 'on')}
      />

      <ResponsiveSheet
        open={sheet === 'data'}
        onClose={close}
        title="Your data"
        description={YOUR_DATA_WORDS}
        footer={
          <>
            <Button variant="secondary" onClick={close}>
              Cancel
            </Button>
            <Button ref={dataRef} full onClick={download} disabled={!ready || dataWaits}>
              Download
            </Button>
          </>
        }
      >
        <div className={s.sheetExtra}>
          {!ready && <NotLoadedNote what="the file" again={dataAgain} />}
          {ready && dataHeld && <p className={s.sheetNote}>{accountExportNote(dataHeld)}</p>}
          <p className={s.sheetNote}>For one tracker as a spreadsheet, export it from that tracker’s settings.</p>
        </div>
      </ResponsiveSheet>

      <ResponsiveSheet
        open={sheet === 'support'}
        onClose={close}
        title="Support the app"
        description={
          support.isSupporter
            ? 'You’re a supporter. Thank you.'
            : 'Support pays for running the app, and a supporter badge shows beside your name. Nothing you track depends on it.'
        }
        // A disabled button can't take focus: offline, focus starts on the sheet itself.
        initialFocus={online && supportActions ? supportRef : undefined}
        // Not "Close" again: the sheet's × has that name.
        footer={
          <Button variant="secondary" full onClick={close}>
            {support.isSupporter ? 'Done' : 'Not now'}
          </Button>
        }
      >
        <div className={s.sheetExtra}>
          {support.isSupporter ? (
            manageOnPatreon ? (
              <div className={s.actions}>
                <Button ref={supportRef} variant="secondary" size="sm" href={support.patreonUrl} target="_blank" rel="noopener noreferrer">
                  Manage on Patreon
                </Button>
              </div>
            ) : appStoreOnly ? (
              <p className={s.sheetNote}>You support the app through the App Store. You can change it in your Apple Account settings.</p>
            ) : (
              manageStripe && (
                <div className={s.actions}>
                  <Button ref={supportRef} variant="secondary" size="sm" onClick={support.manage} disabled={!online}>
                    Manage your support
                  </Button>
                </div>
              )
            )
          ) : (
            <>
              <div className={s.actions}>
                {support.showStripe && (
                  <>
                    <Button ref={supportRef} size="sm" onClick={() => support.support('monthly')} busy={support.starting} busyLabel="Opening checkout" disabled={!online}>
                      Monthly
                    </Button>
                    <Button variant="secondary" size="sm" onClick={() => support.support('yearly')} disabled={!online || support.starting}>
                      Yearly
                    </Button>
                  </>
                )}
                {support.patreonUrl && (
                  <Button ref={support.showStripe ? undefined : supportRef} variant="secondary" size="sm" href={support.patreonUrl} target="_blank" rel="noopener noreferrer">
                    On Patreon
                  </Button>
                )}
              </div>
              {support.showStripe && <p className={s.sheetNote}>Checkout shows the price before you pay, and you can stop any time.</p>}
            </>
          )}
          {!online && supportActions && <p className={s.sheetNote}>You’re offline. Supporting needs a connection.</p>}
        </div>
      </ResponsiveSheet>

      <ReferralSheet
        open={sheet === 'referral'}
        onClose={(answered) => {
          close()
          // The row that opened it has gone: focus the next one rather than the page.
          if (answered) requestAnimationFrame(() => document.querySelector('[data-row="invite"]')?.focus())
        }}
        referrer={pendingReferrer}
      />
    </>
  )
}

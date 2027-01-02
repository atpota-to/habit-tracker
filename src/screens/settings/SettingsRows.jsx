// The settings rows (D16 "Settings"; plan P5.5), on the Settings page alone
// since You became your profile (D-63). Each row is a D16 row, one line: its title, its value in --dim, a
// chevron, and nothing under them (owner, 2027-01-01: what a row's choice
// reaches, or leaves public, is said in the sheet it opens). A press opens
// the choices in a sheet (a dialog on desktop), which apply at once. Every
// write goes through the store's offline-first actions.
//
//   Check-ins · 3                 the list of check-ins (spec §10.9)
//   Pause check-ins · Off         until when (D-1 pausedUntil)
//   New trackers start as · Public                  (D-6, D-20, D-35)
//   Who can like and reply · People you follow      the default only stamps new
//                                 trackers (docs/MODERATION.md §2): its sheet
//                                 says so and offers "Use it for all"
//   Show my streak on my profile · Off              (D-10, D-16; its sheet has
//                                 the one honest line)
//   Private spaces · Just you     (P6.10: Not available, Just you or 2 groups;
//                                 always there, so the reason is reachable)
//   Bluesky app · Ask each time   (D-70: where Bluesky profiles and posts
//                                 open; screens/bluesky/AppSheet.jsx)
//   Theme · System                (D-5; applies at once, synced)
//   Units · Metric                (D-24; synced; the device's region until chosen)
//   Keyboard shortcuts · On       (spec §8, D-17; this device)
//   Accounts · 2 signed in        (P9.1: switch, add, sign out of another,
//                                 forget; the value only once there are two)
//   Notifications · 2 new, Blocked accounts · 2
//   Email newsletter · Off, Email notifications · Off   (D-41:
//                                 only once the backend says an address is
//                                 kept, which the account's host shares at
//                                 sign-in; both start off, and the newsletter
//                                 can be turned on at the terms step too;
//                                 hooks/useEmailChoices)
//   Groups we host                (for a moderator or an admin,
//                                 D-70: its page, HostedGroups.jsx)
//   Bluesky follows and blocks · On   (D-36: whether they count
//                                 here, BskyGraphSheet; once the AppView can)
//   Your data · Download          (P6.17: the account as one JSON file)
//   Agent access                  (the instructions for an AI
//                                 agent and SKILL.md, AgentSheet)
//   Delete account                (last in Your account: its
//                                 page, DeleteAccount.jsx)
//   Support the app · Supporter   (Anisota member or Full access for who
//                                 doesn't pay, D-55; P6.15: Monthly, Yearly, Patreon; Manage
//                                 once you are one; hidden when none of
//                                 them is set up and you aren't one)
//   You were invited · Mira Okafor  while a ?ref= invite is unanswered: the
//                                 same prompt as first run (ReferralSheet)
//   Invite friends                the invites page (/settings/invites)
//   People with full access       (for the app's admins alone,
//                                 D-55: its page, Access.jsx)
//   Privacy policy, Terms of use, Contact   (the legal pages)
//   Sign out                      (asks first when it would lose something;
//                                 "Signed in as" beside it)
//
// Before the first load lands (a new device with no snapshot) the account
// rows print no value rather than defaults that may not be yours (P6.18);
// Blocked accounts says "None" only once a load has read them all.
//
// The rows sit under headings, with Vibrate on a tap only on a touch device
// that can vibrate, and that the app is a beta and its version at the foot.
import { useId, useMemo, useRef, useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, List, ListRow, ResponsiveSheet, Section } from '../../ui'
import { ACCESS_PATH, CHECKINS_PATH, DELETE_ACCOUNT_PATH, FEEDBACK_PATH, HOSTED_GROUPS_PATH, INVITES_PATH, MODERATION_PATH, NEWS_PATH, SPACES_PATH } from '../../app/nav.js'
import { APP_STAGE_LINE } from '../../constants/app.js'
import { CONTACT_PATH, PRIVACY_PATH, TERMS_PATH } from '../../constants/legal.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useOwnGraph } from '../../hooks/useOwnRecords.js'
import { useGraphOffered } from '../../hooks/useBskyGraph.js'
import { useReferralInvite } from '../../hooks/useReferralInvite.js'
import { FromSettingsLink } from '../../hooks/useYouBack.js'
import { useSettingsTheme } from '../../hooks/useSettingsTheme.js'
import { useSupportPlaces } from '../../hooks/useSupportPitch.js'
import { useEmailChoices } from '../../hooks/useEmailChoices.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useModerator } from '../../hooks/useModerator.js'
import { MOD_ROW, reportsCount } from '../../utils/moderator.js'
import { openAccounts, openBskyApps, openShortcuts, openSupport } from '../../app/overlays.js'
import { accountsRowValue } from '../../utils/accounts.js'
import {
  applyEngagementToAll,
  setAutoShareEnabled,
  setDefaultEngagement,
  setDefaultVisibility,
  setHaptics,
  setShowStreak,
  setTimeFormat,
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
import { useOnline } from '../../state/syncStore.js'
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
  ENGAGEMENT_SHEET_WORDS,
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
  timeFormatChoices,
  timeFormatOf,
  timeFormatWord,
  unitsChoices,
  unitsOf,
  unitsWord,
  updateCheckWords,
  visibilityChoices,
  visibilityWord,
} from '../../utils/youSettings.js'
import { BSKY_APP_ROW, bskyAppOf, bskyAppWord } from '../../utils/bskyApps.js'
import { GRAPH_ROW, graphSettings, graphWord } from '../../utils/bskyGraph.js'
import { ACCESS_ROW } from '../../utils/fullAccess.js'
import { HOSTED_ROW, hostedRowShown } from '../../utils/hostedGroups.js'
import { supportRowWord } from '../../utils/supportPitch.js'
import AgentSheet from './AgentSheet.jsx'
import BskyGraphSheet from './BskyGraphSheet.jsx'
import ChoiceSheet from './ChoiceSheet.jsx'
import NotLoadedNote from './NotLoadedNote.jsx'
import PauseSheet from './PauseSheet.jsx'
import ReferralSheet from './ReferralSheet.jsx'
import SignOut from './SignOut.jsx'
import { SHORTCUT_WORDS } from '../../utils/shortcuts.js'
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

/** The rows as data: [{ id, group, title, value?, href?, onClick?, dialog? }]. */
function useRows({ open, theme, referrerName, email }) {
  const { settings, trackers, graph, status, pendingReferrer } = useTrackers()
  const config = useCheckinConfig()
  const known = useCheckinsKnown()
  const startsAs = useDefaultVisibility()
  const { keyboardShortcuts } = useCheckinDevice()
  const spaces = useSpaces()
  const { items, lastSeen } = useNotifications()
  const supportPlaces = useSupportPlaces()
  const now = useMinute()
  const own = useOwnGraph('block')
  const { accounts, hostsGroups } = useAuth()
  const staff = useModerator({ load: true })
  const p = settings?.value
  const bsky = graphSettings(p)
  const graphOffered = useGraphOffered(true) || bsky.follows || bsky.blocks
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
    // The default reaches new trackers only (docs/MODERATION.md §2): its sheet says so.
    { id: 'engagement', group: 'sharing', title: 'Who can like and reply', value: when(engagementWord(engagementOf(p))), ...opens('engagement') },
    // With no check-ins there is no streak to show; the row comes with the first one.
    !checkinsKnown || count ? { id: 'streak', group: 'sharing', title: 'Show my streak on my profile', value: when(onOffWord(showStreakOf(p))), ...opens('streak') } : null,
    // Private spaces (P6.10): whether they work here, else how many groups.
    // There even where they don't work, so the reason stays reachable.
    { id: 'spaces', group: 'sharing', title: 'Private spaces', value: spacesRowValue(spaces), href: SPACES_PATH },
    { id: 'autoShare', group: 'sharing', title: 'Post to Bluesky as you log', value: when(p?.autoShareEnabled === false ? 'Paused' : 'On'), ...opens('autoShare') },
    // Where a Bluesky profile or post opens (D-70): one app, or the list each time.
    { id: 'bskyApp', group: 'sharing', title: BSKY_APP_ROW, value: when(bskyAppWord(bskyAppOf(p))), onClick: () => openBskyApps(), dialog: true },
    { id: 'theme', group: 'device', title: 'Theme', value: themeWord(theme), ...opens('theme') },
    // Metric or Imperial (D-24): until the account chooses, the device's region.
    { id: 'units', group: 'device', title: 'Units', value: when(unitsWord(unitsOf(p))), ...opens('units') },
    // How a time of day is written (D-64); the clock itself is always this device's.
    { id: 'timeFormat', group: 'device', title: 'Time format', value: when(timeFormatWord(timeFormatOf(p))), ...opens('timeFormat') },
    { id: 'keys', group: 'device', title: 'Keyboard shortcuts', value: onOffWord(keyboardShortcuts), ...opens('keys') },
    canVibrate() ? { id: 'haptics', group: 'device', title: 'Vibrate on a tap', value: when(onOffWord(p?.haptics !== false)), ...opens('haptics') } : null,
    { id: 'accounts', group: 'account', title: 'Accounts', value: accountsRowValue((accounts || []).filter((a) => a.signedIn).length), onClick: () => openAccounts(), dialog: true },
    { id: 'notifications', group: 'account', title: 'Notifications', value: notificationsWord(unreadCount(items, lastSeen)), href: '/notifications' },
    // Only where an address is kept: with none there is nothing to choose.
    email?.email ? { id: 'emailNews', group: 'account', title: 'Email newsletter', value: onOffWord(email.news), ...opens('emailNews') } : null,
    email?.email ? { id: 'emailNotify', group: 'account', title: 'Email notifications', value: onOffWord(email.notifications), ...opens('emailNotify') } : null,
    // "None" only once the blocks are known to be all of them (hooks/useOwnRecords).
    { id: 'blocked', group: 'account', title: 'Blocked accounts', value: own === 'known' || graph.blocks.length ? blockedWord(graph.blocks.length) : '', href: '/settings/blocked' },
    // For a moderator alone (D-66): the reports waiting, once read.
    staff.moderator
      ? { id: 'moderation', group: 'account', title: MOD_ROW, value: staff.state?.loadedAt ? (staff.state.reports.length ? reportsCount(staff.state.reports.length) : 'No reports') : '', href: MODERATION_PATH }
      : null,
    // How many people are in each group on our own host (D-70). No figure here: it would ask the host each time Settings opens.
    hostedRowShown({ moderator: staff.moderator, admin: supportPlaces.admin, hosts: hostsGroups }) ? { id: 'hostedGroups', group: 'account', title: HOSTED_ROW, href: HOSTED_GROUPS_PATH } : null,
    graphOffered ? { id: 'bskyGraph', group: 'account', title: GRAPH_ROW, value: when(graphWord(bsky)), ...opens('bskyGraph') } : null,
    { id: 'data', group: 'account', title: 'Your data', value: when('Download'), ...opens('data') },
    { id: 'agent', group: 'account', title: 'Agent access', ...opens('agent') },
    { id: 'deleteAccount', group: 'account', title: DELETE_WORDS.row, href: DELETE_ACCOUNT_PATH },
    // A supporter's row, where support is changed. Anyone else is offered it
    // by the Support card above the rows (D-47; screens/you/SupportCard.jsx).
    supportPlaces.row
      ? {
          id: 'support',
          group: 'support',
          title: 'Support the app',
          value: supportRowWord(supportPlaces.via),
          onClick: () => openSupport(),
          dialog: true,
        }
      : null,
    pendingReferrer?.did ? { id: 'referral', group: 'support', title: 'You were invited', value: referrerName, ...opens('referral') } : null,
    { id: 'invite', group: 'support', title: 'Invite friends', href: INVITES_PATH },
    // The feedback board (D-61): bugs, suggestions and questions, and what became of them.
    { id: 'feedback', group: 'support', title: 'Feedback', href: FEEDBACK_PATH },
    // The news about the app (D-68); who can write one does so from there.
    { id: 'updates', group: 'support', title: 'Updates', href: NEWS_PATH },
    // For the app's admins alone (D-55): the status says so, and the server asks again.
    supportPlaces.admin ? { id: 'access', group: 'support', title: ACCESS_ROW, href: ACCESS_PATH } : null,
    { id: 'replay', group: 'about', title: 'Replay first run', onClick: () => openOnboarding() },
    // The legal pages (constants/legal.js), also public and linked from the landing.
    { id: 'privacy', group: 'about', title: 'Privacy policy', href: PRIVACY_PATH },
    { id: 'terms', group: 'about', title: 'Terms of use', href: TERMS_PATH },
    { id: 'contact', group: 'about', title: 'Contact', href: CONTACT_PATH },
  ].filter(Boolean)
  return { rows, startsAs, pause, now, preferences: p, trackers, ready, pendingReferrer }
}

const GROUPS = [
  { id: 'checkins', title: 'When you’re asked' },
  { id: 'sharing', title: 'Sharing' },
  { id: 'device', title: 'Appearance and keys' },
  { id: 'account', title: 'Your account' },
  { id: 'support', title: 'Support' },
  { id: 'about', title: 'About' },
]

function Rows({ rows, labelledBy }) {
  return (
    <List labelledBy={labelledBy}>
      {rows.map((r) => (
        <ListRow
          key={r.id}
          title={r.title}
          value={r.value || undefined}
          href={r.href}
          // The page a row opens says Back to Settings (hooks/useYouBack).
          linkAs={r.href ? FromSettingsLink : undefined}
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

/** That the app is a beta, its version and a check for a new one. */
function About() {
  const v = getVersionInfo()
  const online = useOnline()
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
      {APP_STAGE_LINE && <p className={s.aboutLine}>{APP_STAGE_LINE}</p>}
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

export default function SettingsRows() {
  const [sheet, setSheet] = useState(null)
  const close = () => setSheet(null)
  const groupId = useId()
  const { keyboardShortcuts } = useCheckinDevice()
  const [theme, chooseTheme] = useSettingsTheme()
  const store = useTrackers()
  // Who sent a pending invite, by the same lookup the prompt uses.
  const referrerName = useReferralInvite(store.pendingReferrer).name || ''
  // The address and the two email choices: read only here, where they are shown.
  const email = useEmailChoices({ enabled: true })
  const { rows, startsAs, pause, now, preferences: p, trackers, ready, pendingReferrer } = useRows({ open: setSheet, theme, referrerName, email })
  const [applying, setApplying] = useState(false)
  // Your data's Try again (NotLoadedNote): once the trackers land, focus goes to Download.
  const dataRef = useRef(null)
  const dataAgain = useLoadRetry('data', sheet === 'data' && !ready, { target: () => dataRef.current })
  // A form's private values (D-26): the file waits for the parts while they
  // may still be read, and says which columns it leaves out where they can't.
  const partsState = usePartsState()
  const dataHeld = useMemo(() => accountPartsHold(store, partsState), [store.trackers, store.entriesByTracker, partsState]) // eslint-disable-line react-hooks/exhaustive-deps
  const dataWaits = dataHeld?.hold === 'loading'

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
      {/* Headings over lists, not landmarks: six regions each holding a list
          of the same name would read "Sharing region, Sharing heading,
          Sharing list". Each list is named by its heading. */}
      <div className={s.sections}>
        {grouped.map((g) => (
          <Section key={g.id} as="div" id={`${groupId}-${g.id}`} title={g.title} className={s.panel}>
            <Rows rows={g.rows} labelledBy={`${groupId}-${g.id}`} />
            {g.id === 'about' && <About />}
          </Section>
        ))}
      </div>

      <SignOut />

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

      <BskyGraphSheet open={sheet === 'bskyGraph'} onClose={close} />

      <AgentSheet open={sheet === 'agent'} onClose={close} />

      <ChoiceSheet open={sheet === 'theme'} onClose={close} title="Theme" options={themeChoices()} value={theme} onChange={chooseTheme} />

      <UnitsSheet open={sheet === 'units'} onClose={close} preferences={p} />

      <ChoiceSheet open={sheet === 'timeFormat'} onClose={close} title="Time format" options={timeFormatChoices()} value={timeFormatOf(p)} onChange={setTimeFormat} />

      <ChoiceSheet
        open={sheet === 'keys'}
        onClose={close}
        title="Keyboard shortcuts"
        description="On this device only. They never fire while you type."
        options={shortcutChoices()}
        value={keyboardShortcuts ? 'on' : 'off'}
        onChange={(v) => setKeyboardShortcuts(v === 'on')}
      >
        {/* The whole list (D-49): one sheet gives way to the other. */}
        <div className={s.sheetExtra}>
          <div>
            <Button
              variant="secondary"
              size="sm"
              onClick={() => {
                close()
                openShortcuts()
              }}
            >
              {SHORTCUT_WORDS.seeAll}
            </Button>
          </div>
        </div>
      </ChoiceSheet>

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

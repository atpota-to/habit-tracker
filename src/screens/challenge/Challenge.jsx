// A challenge (plan P5.3, P5.4; artboard D13) at /challenge/:did/:rkey, or a
// challenge's record permalink (old links and challenges in a space, which
// app/RecordRoute.jsx sends here with `uri`; one whose handle didn't resolve
// says so, friends/UnresolvedLink.jsx).
//
//   - the head in the challenge's colour: back, Share (public only: a post
//     would name a group in public) and More (edit and delete when it is
//     yours, leave when you are in it; leaving one you joined with a copy
//     made for it offers "Also delete my copy (12 entries)", off by default;
//     while you are in it, another tracker of yours that could count it,
//     D-57;
//     the owner's edit changes the name, what it's about, the dates and the
//     target, each locked with its reason once it starts or someone else
//     joins: utils/challengeEdit.js), "Public challenge · 6 people" (the
//     board's field, or the people in it from the AppView,
//     hooks/useChallengePeople, before anyone has logged: D14's "214
//     people"), the name, the rule and the end, and your rank big ("3rd")
//     with your total and the gap in ranks, not names ("4.4 km to 2nd"), and
//     under it your pace, how your run stands today (D-67: "2 of 3 days this
//     week.") or, once it has ended, how it came out ("You won."); in one
//     everyone reaches together (D-81 §14, hooks/useSharedTotal) what they
//     have all added up, "3,412 of 10,000 km", over its bar and its pace, and
//     your own figure only until that is known;
//   - Standings (hooks/useChallengeBoard): a private group's board,
//     assembled from the members' repos (works today); a public challenge's
//     cross-user board from the AppView once it is online, and until then
//     your own figure with an honest note (one still to start says its
//     standings start when it does; an empty board says nobody has logged
//     yet only once its own read answered and the AppView is known to be
//     live, data-map §3.1, and the owner's edit keeps "nobody else has
//     joined" locked until then; a read that failed says so, with Try again,
//     or offline that it needs a connection; while the board reads, the
//     hero's figure waits too, rather than your own figure turning into a
//     rank). A tracker that stopped counting (P8.3: the column or total it
//     counts went private, utils/challenge.js#challengeProgressFor's
//     `stopped`) is treated as one that is gone: no figure, one line says
//     why, no log action in the foot but Join again (to count with
//     another), and the desktop rail's card reads "Joined with", not
//     "Counted with";
//   - the people it invites, for an invite-only public challenge;
//   - the foot: Invite and the main log action for the tracker you count it
//     with, named for it ("Log Run", "Start Reading"; the log sheet, or the
//     clock), or, once it has ended, Do it again (D-67, AgainSheet.jsx) for
//     whoever was in it or made it, or Join (D14's sheet) when you are not in it (or the tracker
//     you joined with is gone); once you join, focus moves to the main
//     action that took Join's place. Not being in it is known only once the
//     store has loaded your challenges (hooks/useOwnRecords): until then
//     neither is offered (Join would rewrite your place in it), and after a
//     failed load the foot says so with Try again. "Hide my rank" is not
//     offered: no record can say it yet;
//   - Notes (Notes.jsx): the people in it leave notes for each other;
//   - Report (the one report sheet, screens/moderation/ReportSheet.jsx), from
//     More, for a challenge someone else made,
//     where the app has a backend to report to.
//
// Signed out (a visitor opening a shared link, P6.19, D-22; app/PublicLayout
// draws the bar with the way in) the page only reads: the hero, Standings
// (the public board, as honest about a dark AppView as signed in), the
// people it invites (and that it is invite only, the one line a visitor's
// choice turns on), the notes without their More menus. No Share (an invite says who is asking),
// More, foot, Invite or note field, and none of the sheets is mounted. A
// challenge is the root of a shared link: Back is nav.js#usePublicBack(null),
// handed to SolidHero as it comes (pushed, it pops; opened cold on a phone it
// is "What is Ethogram?", drawn as the sign-in page's text link in the
// band's on-solid colour; on desktop the bar's brand is the way to the
// landing), and a challenge that can't be shown offers the landing, not
// Groups and challenges. One in a group's space is never read signed out
// (hooks/useChallengeRecord says `members`). The tab says its name ("100 km
// in November · Ethogram").
//
// Phone: D13, the foot in place of the tab bar (signed out, the public bar's
// foot). Desktop (not drawn): the head as a rounded card, the actions under
// it, the board beside a rail card for the tracker you count it with (or the
// people it invites: alone, that card's heading names the rail; a handle
// too long for the rail breaks before a dot).
import { useEffect, useId, useRef, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import {
  Avatar,
  Button,
  Card,
  Checkbox,
  Empty,
  Field,
  IconButton,
  Icons,
  List,
  ListRow,
  Loading,
  MainColumn,
  Menu,
  PageBody,
  PageColumns,
  PrivacyNote,
  Rail,
  ResponsiveSheet,
  RowIcon,
  Section,
  Skeleton,
  SkeletonText,
  SolidHero,
  ScrollFoot,
  SolidPanel,
  Standings,
  TextArea,
} from '../../ui'
import { Screen, ScreenHeader } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { usePageFoot } from '../../app/usePageFoot.js'
import { COMMUNITY_PATH, GROUPS_PATH, HOME_PATH, isPushed, profilePath, trackerPath, useBack, useGoBack, usePublicBack } from '../../app/nav.js'
import { openInvite, openLibrarySheet, openLogSheet, openSupport } from '../../app/overlays.js'
import {
  deleteChallenge,
  deleteTracker,
  joinChallenge,
  leaveChallenge,
  spaceOf,
  toggleArchive,
  toggleMilestone,
  updateChallenge,
  updateTracker,
  useClock,
  usePartsState,
  useTrackers,
} from '../../state/trackerStore.js'
import { dismissToast, pushToast } from '../../state/toastStore.js'
import { useOnline } from '../../state/syncStore.js'
import { getProfiles } from '../../services/bskyService.js'
import { beginChallengeReads } from '../../services/challengeService.js'
import { beginEngagement } from '../../services/feedService.js'
import { TRACKER_COLLECTIONS } from '../../services/trackerService.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useUserLevel } from '../../hooks/useUserLevel.js'
import { useChallengeRecord } from '../../hooks/useChallengeRecord.js'
import { useChallengeBlocks } from '../../hooks/useChallengeBlocks.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { useChallengeLines } from '../../hooks/useChallengeLines.js'
import { useChallengePeople } from '../../hooks/useChallengePeople.js'
import { useSharedTotal } from '../../hooks/useSharedTotal.js'
import { cachedChallenge } from '../../hooks/useChallengeRecord.js'
import { useFriendsAppView } from '../../hooks/useFriendsAppView.js'
import { useHeadStart } from '../../hooks/useHeadStart.js'
import { ownBlockRead, useOwnRecords } from '../../hooks/useOwnRecords.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { forgetGroupChallenge } from '../../hooks/useGroups.js'
import { useSpaceKind } from '../../hooks/useSpaceKind.js'
import { startClockWithToast, stopClockWithToast } from '../../hooks/useTrackerClock.js'
import { mainAction } from '../../utils/trackerPage.js'
import AgainSheet from './AgainSheet.jsx'
import { useStartGroups } from '../../hooks/useStartGroups.js'
import { challengeStoppedWords, compatibleTrackers, dayTrackers } from '../../utils/challenge.js'
import { paceLine, sharedMark, sharedNote } from '../../utils/challengeView.js'
import { paceStandings } from '../../utils/challengeLines.js'
import { isCommunity } from '../../utils/community.js'
import { COMMUNITY_COPY } from '../../utils/communityView.js'
import { canInviteToChallenge } from '../../utils/atgroups.js'
import { kindWord } from '../../utils/groupKind.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import { challengeTarget } from '../../utils/inviteTargets.js'
import { levelingFromXp } from '../../utils/leveling.js'
import { isTouchDevice } from '../../utils/device.js'
import { viewerLocale } from '../../utils/format.js'
import { remoteSpaceWhy } from '../../utils/spacesView.js'
import { editFields, editModel, leaveModel, othersJoined } from '../../utils/challengeEdit.js'
import {
  ABOUT_MAX,
  actionWords,
  boardFormat,
  boardNote,
  boardRows,
  challengeColor,
  colorTrackerFor,
  dayOf,
  doersNote,
  eyebrowFor,
  gapWords,
  joinable,
  notInvited,
  ordinal,
  phaseOf,
  ruleSentence,
  standingFor,
  resultLine,
  resultNotes,
  streakNote,
} from '../../utils/groups.js'
import { readOnlyWords } from '../../utils/limits.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import JoinSheet from './JoinSheet.jsx'
import InviteSheet from './InviteSheet.jsx'
import Notes from './Notes.jsx'
import ReadFailed from '../friends/ReadFailed.jsx'
import HowItsGoing, { hasLines } from './HowItsGoing.jsx'
import UnresolvedLink, { unresolved } from '../friends/UnresolvedLink.jsx'
import { useStoreRetry } from '../groups/OwnUnknown.jsx'
import { moderatorItems, reportItem } from '../moderation/items.jsx'
import { TakenDown } from '../moderation/TakenDown.jsx'
import MissingRecord from '../shared/MissingRecord.jsx'
import { useModerated } from '../../hooks/useModerated.js'
import { useModerator } from '../../hooks/useModerator.js'
import { APP_NAME } from '../auth/Brand.jsx'
import s from './Challenge.module.css'

/**
 * The foot (spec 4.1): Invite, and the main action or Join. `main` comes from
 * the page (utils/trackerPage.js#mainAction for the tracker you count it
 * with), so the page knows whether there is a foot at all.
 */
function Foot({ main, tracker, join, canInvite, onInvite, onJoin, onAgain = null, retry = null, color, size = 'lg', className, mainRef, footRef }) {
  const name = tracker?.value?.name || ''
  const onMain = () => {
    if (!main || !tracker) return
    if (main.kind === 'sheet') openLogSheet(tracker.uri)
    else if (main.kind === 'library') openLibrarySheet(tracker.uri)
    else if (main.kind === 'start') startClockWithToast(tracker)
    else if (main.kind === 'stop') stopClockWithToast()
    else if (main.kind === 'milestone') toggleMilestone(tracker, main.milestoneId)
    // The current store tracker (data-map rule 2), so the guard reads what is there now.
    else if (main.kind === 'unarchive') toggleArchive(tracker)
    else if (main.kind === 'support') openSupport()
    else openLogSheet(tracker.uri)
  }
  if (!main && !join && !canInvite && !retry && !onAgain) return null
  return (
    <ScrollFoot ref={footRef} className={[s.foot, className].filter(Boolean).join(' ')} data-label={color} hint>
      {canInvite && (
        <Button variant="secondary" size={size} onClick={onInvite} full={!main && !join && !retry}>
          Invite
        </Button>
      )}
      {retry && (
        // Your challenges didn't load: whether you're in this one waits on them.
        <Button variant="secondary" size={size} full onClick={retry.onClick} busy={retry.busy} busyLabel="Loading again">
          Try again
        </Button>
      )}
      {main && (
        <Button ref={mainRef} variant={main.kind === 'support' ? 'secondary' : 'label'} color={color} size={size} full onClick={onMain}>
          {actionWords(main, name)}
        </Button>
      )}
      {join && (
        <Button variant="label" color={color} size={size} full onClick={onJoin}>
          {join === 'again' ? 'Join again' : 'Join'}
        </Button>
      )}
      {onAgain && (
        <Button variant="label" color={color} size={size} full onClick={onAgain}>
          Do it again
        </Button>
      )}
    </ScrollFoot>
  )
}

function StandingsBlock({ challenge, board, shared = null, retry = board.retry, peopleFailed = false, joined, tracker, trackerGone, stopped = '', again = false, counted, now, color, notes = false, live = false, measure = null, desk }) {
  const v = challenge.value || {}
  const space = spaceOf(challenge)
  const kindOf = useSpaceKind()
  // The viewer's unit for a measured challenge ("km", "mi", D-25), else the
  // template's words; none for time, nor for one won on days, whose rows say theirs.
  const unit = boardFormat(v).unit
  const phase = phaseOf(v, now)
  const upcoming = phase === 'upcoming'
  // Where each row stands against the even pace to the target (D-51), under its figure.
  const paceNotes = measure === 'total' && board.ranked.length ? paceStandings(v, board.ranked, { now, measure }) : null
  // Over, they say how it came out (D-67), once everyone's figure is in.
  const over = phase === 'ended' && !board.loading && !board.partial
  const rows = boardRows(board.ranked, v, { hrefFor: (did) => profilePath(did), notes: over ? resultNotes(board.ranked, v) : paceNotes })
  // Ink with the alert icon and Try again online; offline, that it needs a connection.
  const failed = (online, offline) => (
    <ReadFailed onRetry={retry} busy={board.loading} offline={offline} className={s.readFailed}>
      {online}
    </ReadFailed>
  )
  // How many are in it (the head's "6 people") is the people count's alone
  // while the board has one row or none; when that read failed, it says so
  // here, and the standings' Try again (`retry`) reads it again.
  const countFailed =
    peopleFailed && !space && rows.length <= 1 ? failed('Couldn’t load how many people are in it.', 'How many people are in it shows when you’re back online.') : null
  // What everyone has added up couldn't be read, or isn't online yet: the head
  // shows your own figure, or none. A group's comes with its board, which says
  // so itself, as the standings do while the whole index isn't there.
  const totalNote =
    !shared || space || upcoming
      ? null
      : shared.failed
        ? failed('Couldn’t load what everyone has added up.', 'What everyone has added up shows when you’re back online.')
        : shared.online || !live
          ? null
          : <p className={s.note}>What everyone has added up shows here once it’s online.</p>
  // Your tracker stopped counting (P8.3: its column went private): why, and
  // the way forward when the foot offers Join again, as for one that is gone.
  const stoppedLine = stopped ? (again ? `${stopped} Join again to count with another.` : stopped) : ''
  // Past the free limit (D-43) it takes no log: said here, where the foot offers Support the app.
  const readOnly = joined && !stopped && tracker?.overLimit && !tracker.value?.archivedAt && phase !== 'ended' ? readOnlyWords(tracker.overLimit, tracker.value?.name) : ''
  let body
  // A read that failed stays on screen while Try again reads it again (busy).
  if (board.loading && !rows.length && !board.error) {
    body = (
      <Loading label="Loading the standings">
        <SkeletonText lines={3} />
      </Loading>
    )
  } else if (rows.length) {
    body = (
      <>
        <Standings rows={rows} color={color} unit={unit || undefined} linkAs={Link} ariaLabel="Standings" />
        <p className={s.note}>{boardNote(v)}</p>
        {board.partial && <p className={s.note}>Some members’ hosts didn’t answer, so someone may be missing.</p>}
        {joined && !counted && <p className={s.note}>It counts only the people it invites, so the board leaves you out.</p>}
        {stoppedLine && <p className={s.note}>{stoppedLine}</p>}
        {totalNote || countFailed}
      </>
    )
  } else {
    // Before it starts there is nothing of yours to count yet; a tracker that
    // stopped counting has no figure, only the line that says why.
    const mine = trackerGone || stopped || upcoming ? null : standingFor({ v, status: board.status })
    const from = tracker?.value?.name || 'your tracker'
    const trouble =
      trackerGone || stopped
        ? null
        : space
          ? board.error && !upcoming
            ? failed(`Couldn’t load the ${kindWord(kindOf(space))}’s standings.`, `The ${kindWord(kindOf(space))}’s standings need a connection.`)
            : null
          : joined && !counted
            ? null
            : !upcoming && board.error === 'failed'
              ? joined
                ? failed(`Couldn’t load everyone’s standings. This is your own figure, from ${from}.`, `Everyone’s standings need a connection. This is your own figure, from ${from}.`)
                : failed('Couldn’t load everyone’s standings.', 'Everyone’s standings need a connection.')
              : null
    body = (
      <>
        {joined && mine && (
          <div data-label={color}>
            <List label="Your standing" className={s.youList}>
              <ListRow
                title="You"
                leading={<Avatar initials="You" tone="ink" size={32} />}
                value={
                  <>
                    <strong>{mine.strong}</strong> {mine.rest}
                  </>
                }
                className={s.youRow}
                current
              />
            </List>
          </div>
        )}
        {trouble || (
          <p className={s.note}>
            {trackerGone
              ? 'The tracker you counted it with is gone, so nothing counts for you now. Join again to count with another.'
              : stopped
                ? stoppedLine
                : space
                  ? upcoming
                    ? 'The standings start when the challenge does.'
                    : 'Nobody has joined yet.'
                  : joined && !counted
                    ? 'It counts only the people it invites, so its board leaves you out.'
                    : upcoming
                      ? // Nothing counts before the first day, whoever is in.
                        'The standings start when the challenge does.'
                      : live && board.measure
                        ? // Its own read answered and the AppView is known to be live: its board (sql/039) only has people who logged inside the window.
                          joined && mine
                          ? 'Nobody else has logged anything for it yet.'
                          : 'Nobody has logged anything for it yet.'
                        : joined
                          ? `Everyone’s standings show here once they’re online. Until then this is your own figure, from ${from}.`
                          : 'Everyone’s standings show here once they’re online.'}
          </p>
        )}
        {!trouble && (totalNote || countFailed)}
      </>
    )
  }
  const note = space ? (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.privacy}>
      {`Only the ${kindWord(kindOf(space))}’s members can see these standings${notes ? ' and notes' : ''}.`}
    </PrivacyNote>
  ) : null
  const title = phase === 'ended' && rows.length ? 'Final standings' : 'Standings'
  return desk ? (
    <Card title={title} pad="lg">
      {body}
      {readOnly && <p className={s.note}>{readOnly}</p>}
      {note}
    </Card>
  ) : (
    <Section title={title} className={s.standings}>
      {body}
      {readOnly && <p className={s.note}>{readOnly}</p>}
      {note}
    </Section>
  )
}

// One row under the card's heading: no list of one, named again "Counted with".
// A tracker that stopped counting (P8.3) is only what you joined with.
function CountedWith({ tracker, stopped = false }) {
  return (
    <Card title={stopped ? 'Joined with' : 'Counted with'} pad="list">
      <ListRow
        as="div"
        title={tracker.value?.name || 'Your tracker'}
        subtitle={spaceOf(tracker) ? 'A private space' : tracker.value?.visibility === 'public' ? 'Public' : 'Off your profile'}
        leading={<RowIcon color={colorIdOf(tracker)} icon={<TrackerGlyph tracker={tracker} size={20} />} />}
        href={trackerPath(tracker.uri)}
        linkAs={Link}
      />
    </Card>
  )
}

// A handle too long for the 300px rail breaks before a dot ("@samlee.bsky" /
// ".social"), as a long address does, not mid-word; ListRow's wrap stays the
// fallback for one part too long for its line. <wbr> adds no text, so the
// row still reads "@samlee.bsky.social".
function handleWords(handle) {
  return `@${handle}`.split('.').flatMap((part, i) => (i ? [<wbr key={i} />, `.${part}`] : [part]))
}

function InvitedRow({ person }) {
  const { level } = useUserLevel(person.did)
  return (
    <ListRow
      title={person.displayName || (person.handle ? handleWords(person.handle) : 'Someone')}
      subtitle={person.displayName && person.handle ? handleWords(person.handle) : undefined}
      leading={<Avatar name={person.displayName || person.handle || '?'} src={person.avatar || undefined} size={36} />}
      value={level?.xp ? `Level ${levelingFromXp(level.xp).level}` : undefined}
      href={profilePath(person.did)}
      linkAs={Link}
    />
  )
}

/**
 * The people an invite-only public challenge counts (its allowlist), with
 * their level. `headingId`: the card is the rail's only one and its heading
 * names the rail, so the card is no region of its own (one landmark, not
 * "Invited" inside "The people it invites").
 */
function Invited({ challenge, myDid, desk, headingId }) {
  const allow = Array.isArray(challenge.value?.allowlist) ? challenge.value.allowlist : []
  const people = useProfiles(allow.filter((d) => d && d !== myDid))
  if (spaceOf(challenge) || !people.length) return null
  const list = (
    <List label="Invited">
      {people.map((p) => (
        <InvitedRow key={p.did} person={p} />
      ))}
    </List>
  )
  return desk ? (
    <Card title="Invited" pad="list" id={headingId} as={headingId ? 'div' : undefined}>
      {list}
    </Card>
  ) : (
    <Section title="Invited" className={[s.standings, s.afterSection].join(' ')}>
      {list}
    </Section>
  )
}

/**
 * The owner's edit (utils/challengeEdit.js): the name and what it's about,
 * the dates and the target, each locked with its reason once it starts or
 * someone else joins (`others`: people other than you in it, null while
 * that can't be read). What it counts and how it's won stay fixed. A copy
 * of yours made for it (`copy`) takes a new target too, so you aim where
 * everyone does.
 */
function EditSheet({ open, onClose, challenge, others, copy }) {
  const v = challenge.value || {}
  const now = useMinute()
  const model = editModel(challenge, { now, others })
  const blank = { name: '', about: '', start: '', end: '', target: '' }
  const [draft, setDraft] = useState(blank)
  const [problem, setProblem] = useState(null)
  const [busy, setBusy] = useState(false)
  const nameRef = useRef(null)
  const refs = { name: nameRef, start: useRef(null), end: useRef(null), target: useRef(null) }
  // A touch screen blurs a field focused on open (utils/mobileAutofocus.js, so
  // the keyboard doesn't jump up), which would leave focus on <body>: there
  // the sheet's panel takes it, as InviteSheet's does.
  const [touch] = useState(() => isTouchDevice())
  useEffect(() => {
    if (!open) return
    const t = model.target
    setDraft({ name: v.name || '', about: v.description || '', start: dayOf(v.startDate), end: dayOf(v.endDate), target: t ? String(t.value) : '' })
    setProblem(null)
    setBusy(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])
  const set = (k) => (e) => setDraft((d) => ({ ...d, [k]: e.target.value }))
  const err = (k) => (problem?.field === k ? problem.message : undefined)

  const save = async () => {
    if (busy) return
    const res = editFields(challenge, draft, model, { locale: viewerLocale() })
    if (res.problem) {
      setProblem(res.problem)
      refs[res.problem.field]?.current?.focus()
      return
    }
    setBusy(true)
    try {
      if ((await updateChallenge(challenge, res.fields)) === false) return
      // Your copy made for it aims where everyone does.
      if (res.fields.goal && copy) await updateTracker(copy, { goal: res.fields.goal })
      pushToast(`${res.fields.name} is saved.`)
      onClose?.()
    } finally {
      setBusy(false)
    }
  }
  const t = model.target
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Edit ${v.name || 'the challenge'}`}
      description="What it counts and how it’s won stay as they are."
      initialFocus={touch ? undefined : nameRef}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={save} busy={busy} busyLabel="Saving">
            Save
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <Field ref={nameRef} label="Name" value={draft.name} maxLength={200} onChange={set('name')} error={err('name')} />
        <TextArea label="About it" note="optional" rows={3} maxLength={ABOUT_MAX} value={draft.about} onChange={set('about')} />
        <Field
          ref={refs.start}
          label="Starts"
          type="date"
          value={draft.start}
          min={model.start.editable ? model.start.min : undefined}
          readOnly={!model.start.editable}
          hint={model.start.reason || undefined}
          onChange={set('start')}
          error={err('start')}
        />
        <Field
          ref={refs.end}
          label="Ends"
          type="date"
          value={draft.end}
          min={model.end.min || undefined}
          readOnly={!model.end.editable}
          hint={model.end.reason || undefined}
          onChange={set('end')}
          error={err('end')}
        />
        {t && (
          <Field
            ref={refs.target}
            label={t.shared ? 'Target for everyone' : 'Target'}
            type="number"
            unit={t.unit || undefined}
            value={draft.target}
            readOnly={!t.editable}
            hint={t.reason || (t.shared ? doersNote(v, { ...draft, now, locale: viewerLocale() }) : copy && 'Your copy takes the new target too.') || undefined}
            onChange={set('target')}
            error={err('target')}
          />
        )}
      </div>
    </ResponsiveSheet>
  )
}

/** The list it was opened from, for the way back: the community's page (D-81) says so, else Groups and challenges. */
const listOf = (location) => (location.state?.from === COMMUNITY_PATH ? [COMMUNITY_PATH, COMMUNITY_COPY.title] : [GROUPS_PATH, 'Groups and challenges'])

function Page({ challenge }) {
  const titleId = useId()
  const invitedId = useId()
  const phone = useIsMobile()
  const now = useMinute()
  const navigate = useNavigate()
  const location = useLocation()
  const { session } = useAuth()
  const myDid = session?.did || null
  const staff = useModerator()
  const online = useOnline()
  const store = useTrackers()
  const { participations, trackers } = store
  const { running } = useClock()
  const signedOut = useSignedOut()
  const appBack = useBack(...listOf(location))
  const leavePage = useGoBack(GROUPS_PATH)
  const publicBack = usePublicBack(null)
  const v = challenge.value || {}
  const space = spaceOf(challenge)
  const kindOf = useSpaceKind()
  const participation = (participations || []).find((p) => p.value?.challenge === challenge.uri) || null
  const joined = !!participation
  // No place of yours in the store proves you aren't in it only once the
  // store has loaded your challenges (a failed first load holds none).
  const own = useOwnRecords()
  const placeUnknown = !joined && own !== 'known'
  const tracker = participation ? (trackers || []).find((t) => t.uri === participation.value?.tracker) || null : null
  // Joined, the store loaded, and the tracker it names isn't there: deleted.
  const trackerGone = joined && !tracker && own === 'known'
  const owner = splitAtUri(challenge.uri)?.did === myDid
  const phase = phaseOf(v, now)
  const color = challengeColor(challenge, colorTrackerFor(challenge, tracker, trackers, spaceOf))
  const board = useChallengeBoard(challenge, { myDid, joined, now })
  // How it's going (D-51): everyone's running total against the pace. A
  // tracker that stopped counting or is gone has no line of yours to draw.
  const lines = useChallengeLines(challenge, board, { myDid, joined, tracker, now })
  const showLines = hasLines(lines)
  // What everyone has added up, in one they reach a target in together (null in any other).
  const shared = useSharedTotal(challenge, board, { now })
  // How many are in (D14 "214 people"), which the board can't say before anyone logs.
  const people = useChallengePeople(challenge, { enabled: !space })
  // The standings' Try again reads the people count again too, when it failed.
  const retryReads = () => {
    board.retry()
    if (people.failed) people.retry()
    if (shared?.failed) shared.retry()
  }
  // Whoever made it, by name, for Report's words ("made by Ana Ruiz", "Block
  // Ana Ruiz"): not read signed out, where there is no Report.
  const makerDid = splitAtUri(challenge.uri)?.did || null
  const [maker] = useProfiles(!owner && makerDid && !signedOut ? [makerDid] : [])
  const status = board.status
  // Joined with a tracker whose counted column or total went private (P8.3,
  // utils/challenge.js#challengeProgressFor's `stopped`): it doesn't count
  // here, so, as for one that is gone, no figure of yours, no log action and
  // Join again to count with another; the line says why.
  const stopped = joined && tracker ? challengeStoppedWords(status, tracker.value?.name) : ''
  const ranked = board.ranked
  const peopleIn = Math.max(ranked.length > 1 ? ranked.length : 0, people.count || 0) || null
  const you = ranked.find((r) => r.you)
  // Days, weeks or months in words ("1 day", "5 weeks"); any other figure with the template's unit.
  const { fmt, unit } = boardFormat(v)
  const canInvite = !signedOut && canInviteToChallenge({ space, myDid, owner, joined, ended: phase === 'ended', online })
  const counted = !notInvited(challenge, myDid)
  const open = joinable(v, now)

  // The main action for the tracker you count it with, worked out once, so the
  // foot and whether the tab bar steps aside agree.
  const partsState = usePartsState()
  let act = { main: null, reason: '' }
  if (joined && tracker && !stopped && phase !== 'ended') {
    const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker, partsState }
    act = mainAction(tracker, store.entriesByTracker[tracker.uri] || [], running, { ctx, now })
  }
  const main = act.main
  const join = !signedOut && !placeUnknown && open && counted && (!joined ? 'join' : trackerGone || stopped ? 'again' : null)
  const name = tracker?.value?.name || 'Your tracker'
  // Your challenges didn't load: the foot offers the store's Try again instead
  // of Join (signed out the store never loads, so nothing here waits on it).
  const storeRetry = useStoreRetry()
  const askAgain = !signedOut && placeUnknown && own === 'failed' && phase !== 'ended'
  useLoadErrorCard(!signedOut && placeUnknown && (own === 'failed' || own === 'offline') && phase !== 'ended')
  // A board row that is you proves you're in it: then only the tracker is unknown.
  const onBoard = placeUnknown && board.ranked.some((r) => r.you)
  const unknownWords =
    !signedOut && placeUnknown && phase !== 'ended' && (own === 'failed' || own === 'offline')
      ? onBoard
        ? { online: 'Couldn’t load your challenges, so the tracker you count it with isn’t known yet.', offline: 'The tracker you count it with loads when you’re back online.' }
        : { online: 'Couldn’t load your challenges, so whether you’re in this one isn’t known yet.', offline: 'Whether you’re in it shows when you’re back online.' }
      : null
  const inviteOnly = 'This challenge is invite only. Its board counts only the people it invites.'
  // A visitor is told only that it is invite only: signing in may not let them in.
  const visitorReason = open && !counted ? inviteOnly : ''
  const reason = signedOut
    ? visitorReason
    : placeUnknown
      ? ''
      : main?.kind === 'unarchive'
        ? `${name} is archived. Unarchive it to log again.`
        : !main && act.reason
          ? act.reason
          : !joined && open && !counted
            ? inviteOnly
            : ''
  // Signed out the public bar is the foot.
  const startGroups = useStartGroups()
  // An ended one you were in, or made, can be done again, where you can start one.
  const again = !signedOut && phase === 'ended' && (joined || owner) && (!space || startGroups.some((g) => g.uri === space))
  const hasFoot = !signedOut && (!!main || !!join || canInvite || askAgain || again)

  const [joinOpen, setJoinOpen] = useState(false)
  // A join takes Join away with the sheet: focus goes to the foot's new main
  // action ("Log Run") once it is there, unless something else has taken it.
  // Until then it is on the sheet's Join (the sheet plays its exit) or on
  // <main>, where the sheet hands it when its opener has gone (spec §8,
  // WCAG 2.4.3).
  const [afterJoin, setAfterJoin] = useState(false)
  const mainRef = useRef(null)
  const footRef = usePageFoot(phone && hasFoot)
  useEffect(() => {
    if (!afterJoin || joinOpen) return
    const el = mainRef.current
    if (!el) return
    setAfterJoin(false)
    const at = document.activeElement
    const lost = !at || at === document.body || at.id === 'main' || !at.isConnected || !!at.closest?.('[data-overlay="closing"]')
    if (lost) el.focus()
  }, [afterJoin, joinOpen, main])
  const [inviteOpen, setInviteOpen] = useState(false)
  const [editOpen, setEditOpen] = useState(false)
  const [switchOpen, setSwitchOpen] = useState(false)
  const [againOpen, setAgainOpen] = useState(false)
  const [confirm, setConfirm] = useState(null) // 'leave' | 'delete'
  const [busy, setBusy] = useState(false)
  // Leaving one you joined with a copy made for it may take the copy too (off by default).
  const [dropCopy, setDropCopy] = useState(false)
  const leftToast = useRef(null)
  // Another challenge the copy also counts for is named where this device knows it.
  const nameOf = (uri) => ((store.challenges || []).find((c) => c.uri === uri) || cachedChallenge(uri, myDid))?.value?.name || ''
  const leaving = leaveModel({ challenge, participation, tracker, entries: tracker ? store.entriesByTracker?.[tracker.uri] || [] : [], participations, nameOf })
  // A configured AppView answers empty until the consumer runs (data-map
  // §3.1), so an empty answer counts only once a read this session has come
  // back with something (hooks/useFriendsAppView).
  const av = useFriendsAppView()
  const peopleKnown = av.live && people.answered
  // Who else is in it, for the owner's edit: a group's board, else the
  // AppView's count of participant records (null while neither can say).
  const others = space
    ? board.loading || board.error || board.partial
      ? null
      : ranked.filter((r) => !r.you).length
    : peopleKnown
      ? othersJoined(people.count, joined)
      : null

  const openJoin = () => {
    // The leave toast would sit over the sheet's privacy sentence.
    if (leftToast.current) dismissToast(leftToast.current)
    leftToast.current = null
    setAfterJoin(false)
    setJoinOpen(true)
  }

  // From "Starting soon": open the join sheet once, then forget the request
  // (once your challenges are known: you may be in it already).
  useEffect(() => {
    if (placeUnknown || signedOut) return
    if (location.state?.join && !joined && joinable(v, now) && counted) {
      setJoinOpen(true)
      navigate(`${location.pathname}${location.search}`, { replace: true, state: { ...location.state, join: false } })
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [placeUnknown])

  // The figure: what everyone has added up where they reach a target together;
  // else your rank on a board; else your own reading.
  let value
  let unitText
  let aside
  let figureLabel
  let progress
  if (shared?.figure) {
    figureLabel = 'Together'
    value = shared.figure.strong
    unitText = shared.figure.rest
    progress = { value: shared.figure.value, max: shared.figure.max, mark: sharedMark(v, shared.figure, phase, now) }
  } else if (shared?.loading) {
    figureLabel = 'Together'
    value = (
      <>
        <span className="sr">Loading what everyone has added up</span>
        <Skeleton width={160} height="var(--hero-rank-h)" radius={12} className={`${s.heroSkeleton} ${s.heroRank}`} />
      </>
    )
    progress = { value: 0, max: 1 }
  } else if (!shared && you && ranked.length > 1 && !stopped) {
    value = ordinal(you.rank)
    const cur = you.current == null ? NaN : Number(you.current)
    const gap = gapWords(ranked, v, { over: phase === 'ended' })
    aside = (
      <>
        <strong>{Number.isFinite(cur) ? `${fmt(cur)}${unit ? ` ${unit}` : ''}` : ''}</strong>
        {gap && <span>{gap}</span>}
      </>
    )
  } else if (joined && !trackerGone && !stopped && phase !== 'upcoming' && board.loading && !ranked.length) {
    // The board is still being read: no figure yet, rather than your own
    // figure that turns into a rank a moment later (as the Friends card does).
    // The rank's shape (its line, and the words beside it), so nothing moves when it lands.
    value = (
      <>
        <span className="sr">Loading your place</span>
        <Skeleton width={96} height="var(--hero-rank-h)" radius={12} className={`${s.heroSkeleton} ${s.heroRank}`} />
      </>
    )
    aside = (
      <span className={s.heroAsideSkeleton}>
        <Skeleton width={72} height={16} className={s.heroSkeleton} />
        <Skeleton width={112} height={12} className={s.heroSkeleton} />
      </span>
    )
  } else if (joined && !trackerGone && !stopped && phase !== 'upcoming') {
    // Before it starts nothing counts yet: the head says when it starts.
    const mine = standingFor({ v, status })
    if (mine) {
      if (shared) figureLabel = 'You'
      value = mine.strong
      unitText = mine.rest || undefined
    }
  }

  // Your pace toward its target (D-30 §6), or how your run stands today: while
  // it runs, with you in it and counting ('' for anything else).
  // Once it has ended, how it came out for you (D-67), when everyone's figure is in.
  const pace = shared
    ? sharedNote(v, board.partial ? null : shared.figure, phase, now)
    : !joined || trackerGone || stopped
      ? ''
      : phase === 'ended'
        ? board.loading || board.partial
          ? ''
          : resultLine(ranked, v, status)
        : streakNote(status) || paceLine(v, status, phase, now)

  const share = () => openInvite(challengeTarget(challenge))
  // You don't report your own; someone else's, where there is a backend to report to.
  const report = owner
    ? null
    : reportItem(
        {
          type: 'challenge',
          uri: challenge.uri,
          did: makerDid,
          collection: TRACKER_COLLECTIONS.challenge,
          handle: maker?.handle || undefined,
          name: maker?.displayName || undefined,
          label: v.name || undefined,
        },
        myDid,
        'Report this challenge',
        { separated: joined },
      )
  // A moderator: hide it for everyone, or keep its maker off feeds (D-66). Never one in a space.
  const staffItems =
    owner || !String(challenge.uri || '').startsWith('at://')
      ? []
      : moderatorItems(staff, { type: 'challenge', uri: challenge.uri, did: makerDid, handle: maker?.handle || undefined, name: maker?.displayName || undefined, label: v.name || undefined })
  // Another tracker of yours could count it (D-57): offered once the one that
  // does is known, until it ends.
  const canSwitch = joined && !!tracker && !stopped && phase !== 'ended' && [compatibleTrackers, dayTrackers].some((find) => find(challenge, trackers, spaceOf).some((t) => t.uri !== tracker.uri))
  const menuItems = [
    ...(owner ? [{ label: 'Edit the challenge', icon: <Icons.edit size={18} />, onSelect: () => setEditOpen(true) }] : []),
    ...(canSwitch ? [{ label: 'Count it with another tracker', icon: <Icons.plug size={18} />, onSelect: () => setSwitchOpen(true) }] : []),
    ...(joined
      ? [
          {
            label: 'Leave the challenge',
            icon: <Icons.leave size={18} />,
            onSelect: () => {
              setDropCopy(false)
              setConfirm('leave')
            },
          },
        ]
      : []),
    ...(owner ? [{ label: 'Delete the challenge', icon: <Icons.close size={18} />, onSelect: () => setConfirm('delete'), separated: true }] : []),
    ...(report ? [report] : []),
    ...staffItems,
  ]
  const menuWords = [owner && 'edit', joined && 'leave', owner && 'delete', report && 'report', staffItems.length && 'hide'].filter(Boolean)
  const menuLabel = `More: ${menuWords.length > 2 ? `${menuWords.slice(0, -1).join(', ')} or ${menuWords.at(-1)}` : menuWords.join(' or ')} the challenge`

  const doConfirm = async () => {
    if (busy) return
    setBusy(true)
    try {
      if (confirm === 'leave') {
        const drop = leaving.copy && dropCopy && tracker
        await leaveChallenge(challenge.uri)
        if (drop) await deleteTracker(tracker)
        leftToast.current = pushToast(
          trackerGone
            ? `You left ${v.name || 'the challenge'}.`
            : drop
              ? `You left ${v.name || 'the challenge'}. Your copy is deleted.`
              : `You left ${v.name || 'the challenge'}. ${name} and everything in it stay yours.`,
        )
        setConfirm(null)
      } else if (confirm === 'delete') {
        // Your own place in it goes too, or it would stay in your list as a challenge that can't be read.
        if (joined) await leaveChallenge(challenge.uri)
        await deleteChallenge(challenge)
        forgetGroupChallenge(challenge.uri)
        pushToast(`${v.name || 'The challenge'} is deleted.`)
        setConfirm(null)
        leavePage()
      }
    } finally {
      setBusy(false)
    }
  }

  // Signed out there is nobody to invite as, and nothing to choose from More.
  const backActions = signedOut ? undefined : (
    <>
      {/* The sync status on a phone (spec 10.5); desktop has it in the sidebar. */}
      {phone && <SyncStatus layout="phone" surface="solid" />}
      {!space && (
        <IconButton
          variant="bare"
          label="Share this challenge"
          icon={<Icons.share size={20} />}
          aria-haspopup="dialog"
          onClick={share}
        />
      )}
      {menuItems.length > 0 && <Menu label={menuLabel} items={menuItems} />}
    </>
  )

  const foot = (
    <Foot
      main={main}
      tracker={tracker}
      join={join}
      canInvite={canInvite}
      onInvite={() => setInviteOpen(true)}
      onJoin={openJoin}
      onAgain={again ? () => setAgainOpen(true) : null}
      retry={askAgain ? { onClick: storeRetry.retry, busy: storeRetry.busy } : null}
      color={color}
      size={phone ? 'lg' : 'md'}
      className={phone ? s.stickyFoot : s.deskFoot}
      mainRef={mainRef}
      footRef={footRef}
    />
  )
  const reasonNote = unknownWords ? (
    <ReadFailed offline={unknownWords.offline} className={s.reason}>
      {unknownWords.online}
    </ReadFailed>
  ) : reason ? (
    <p className={s.reason}>{reason}</p>
  ) : null
  // What it is about, in its maker's words (their edit's About it): under the
  // head, which says the rule.
  const aboutText = String(v.description || '').trim()
  const about = aboutText ? <p className={s.about}>{aboutText}</p> : null
  // The people in it (and whoever made it) leave notes; anyone else reads
  // them (a visitor with no line: the public bar is the way in).
  const canNote = !signedOut && (joined || owner)
  const noteLine = !canNote && !signedOut && !placeUnknown && open && counted ? 'Join it to add a note.' : ''

  return (
    // Signed out on a phone the page doesn't fill the screen: the public bar's foot follows it.
    <Screen name="challenge" labelledBy={titleId} className={signedOut ? undefined : s.screen} data-tabbar={phone && hasFoot ? 'off' : phone && !signedOut ? 'none' : undefined}>
      <div className={s.page}>
        <SolidHero
          color={color}
          back={signedOut ? publicBack : appBack}
          backActions={backActions}
          eyebrow={eyebrowFor({ kind: kindOf(space), community: isCommunity(challenge), visibility: v.visibility, count: peopleIn })}
          eyebrowIcon={space ? <Icons.lock size={14} /> : <Icons.globe size={14} />}
          title={v.name || 'Challenge'}
          titleId={titleId}
          description={ruleSentence(v, now)}
          figureLabel={figureLabel}
          value={value}
          unit={unitText}
          aside={aside}
          progress={progress}
          note={pace || undefined}
          className={s.hero}
        />
        <SolidPanel className={s.panel}>
          {!phone && reasonNote}
          {!phone && hasFoot && foot}
          {phone ? (
            <>
              {reasonNote}
              {about}
              {showLines && <HowItsGoing challenge={challenge} lines={lines} color={color} now={now} space={!!space} />}
              <StandingsBlock challenge={challenge} board={board} shared={shared} retry={retryReads} peopleFailed={people.failed} joined={joined} tracker={tracker} trackerGone={trackerGone} stopped={stopped} again={join === 'again'} counted={counted} now={now} color={color} notes={canNote} live={av.live && board.answered} measure={lines.measure} />
              <Invited challenge={challenge} myDid={myDid} />
              <Notes challenge={challenge} canPost={canNote} readOnlyLine={noteLine} />
              {foot}
            </>
          ) : (
            <PageColumns>
              <MainColumn>
                {about}
                {showLines && <HowItsGoing challenge={challenge} lines={lines} color={color} now={now} space={!!space} desk />}
                <StandingsBlock challenge={challenge} board={board} shared={shared} retry={retryReads} peopleFailed={people.failed} joined={joined} tracker={tracker} trackerGone={trackerGone} stopped={stopped} again={join === 'again'} counted={counted} now={now} color={color} notes={canNote} live={av.live && board.answered} measure={lines.measure} desk />
                <Notes challenge={challenge} canPost={canNote} readOnlyLine={noteLine} desk />
              </MainColumn>
              {(tracker || (!space && Array.isArray(v.allowlist) && v.allowlist.length > 0)) && (
                // Named for what it holds: your place in it, or, with no tracker of
                // yours (a visitor's), the Invited card alone, whose heading names
                // the rail (the label stands in while its people read).
                <Rail label={tracker ? 'About your place in it' : 'The people it invites'} aria-labelledby={tracker ? undefined : invitedId}>
                  {tracker && <CountedWith tracker={tracker} stopped={!!stopped} />}
                  <Invited challenge={challenge} myDid={myDid} desk headingId={tracker ? undefined : invitedId} />
                </Rail>
              )}
            </PageColumns>
          )}
        </SolidPanel>
      </div>
      {/* Every sheet writes: none is mounted signed out. */}
      {!signedOut && (
        <>
          <JoinSheet open={joinOpen} onClose={() => setJoinOpen(false)} onJoined={() => setAfterJoin(true)} challenge={challenge} displayName={session?.displayName || undefined} color={color} />
          {tracker && <JoinSheet open={switchOpen} onClose={() => setSwitchOpen(false)} challenge={challenge} displayName={session?.displayName || undefined} current={tracker.uri} />}
          {again && <AgainSheet open={againOpen} onClose={() => setAgainOpen(false)} challenge={challenge} tracker={tracker} />}
          <InviteSheet open={inviteOpen} onClose={() => setInviteOpen(false)} challenge={challenge} session={session} mine={owner} />
          {owner && <EditSheet open={editOpen} onClose={() => setEditOpen(false)} challenge={challenge} others={others} copy={leaving.copy ? tracker : null} />}
          <ResponsiveSheet
            open={!!confirm}
            onClose={() => setConfirm(null)}
            title={confirm === 'delete' ? `Delete ${v.name || 'this challenge'}?` : `Leave ${v.name || 'this challenge'}?`}
            description={
              confirm === 'delete'
                ? 'It goes for everyone. The trackers people joined with stay theirs.'
                : trackerGone
                  ? 'You come off the board and it leaves your list.'
                  : leaving.copy && dropCopy
                    ? 'You come off the board, and the copy made for it is deleted with everything logged in it. That can’t be undone.'
                    : `You come off the board. ${name} and everything in it stay yours.`
            }
            footer={
              <>
                <Button variant="secondary" onClick={() => setConfirm(null)}>
                  {confirm === 'delete' ? 'Keep it' : 'Stay in'}
                </Button>
                <Button full data-final={confirm === 'delete' || (leaving.copy && dropCopy) ? '' : undefined} onClick={doConfirm} busy={busy} busyLabel={confirm === 'delete' ? 'Deleting' : 'Leaving'}>
                  {confirm === 'delete' ? 'Delete' : leaving.copy && dropCopy ? 'Leave and delete' : 'Leave'}
                </Button>
              </>
            }
          >
            {confirm === 'leave' && leaving.copy && !trackerGone && (
              <div className={s.sheetBody}>
                <Checkbox label={leaving.label} description={leaving.note || undefined} checked={dropCopy} onChange={(e) => setDropCopy(e.target.checked)} />
              </div>
            )}
          </ResponsiveSheet>
        </>
      )}
    </Screen>
  )
}

function State({ title, children, back, loading = false }) {
  const titleId = useId()
  return (
    <Screen name="challenge" labelledBy={titleId}>
      <ScreenHeader back={back} title={loading ? 'Challenge' : title} titleId={titleId} />
      <PageBody className={s.state}>
        {loading ? (
          <Loading label="Loading the challenge">
            <SkeletonText lines={3} />
          </Loading>
        ) : (
          children
        )}
      </PageBody>
    </Screen>
  )
}

/**
 * A challenge that couldn't be shown: gone, or not reachable just now (its
 * owner's DID or host no longer answers, or you're offline). Your place in
 * it can be cleared here either way, so a challenge that never comes back
 * doesn't sit in your list for good; for one that may come back, Undo puts
 * your place back as it was.
 *
 * Signed out (a visitor) there is no place to clear: the words are a
 * visitor's (nothing is kept on this device for them), one in a group's
 * space (`members`) says only its members can open it, and the way on is
 * `home` (the landing, or null where the back slot already is that link).
 */
function Unavailable({ uri, back, missing, members = false, retry, home = null }) {
  const online = useOnline()
  const signedOut = useSignedOut()
  const { participations } = useTrackers()
  const leavePage = useGoBack(GROUPS_PATH)
  const [busy, setBusy] = useState(false)
  const place = signedOut ? null : (participations || []).find((p) => p.value?.challenge === uri) || null
  const joined = !!place
  // A space signed out is as good as gone here: no read could open it.
  const gone = missing || members
  const remove = async () => {
    if (busy || !place) return
    setBusy(true)
    const p = place.value || {}
    try {
      await leaveChallenge(uri)
      pushToast(
        'It’s off your list.',
        'info',
        gone ? 3500 : 6000,
        gone
          ? null
          : {
              label: 'Undo',
              onAction: () =>
                joinChallenge({ challengeUri: uri, trackerUri: p.tracker, substrate: p.trackerKind, joinedVia: p.joinedVia, displayName: p.displayName }),
            },
      )
      leavePage()
    } finally {
      setBusy(false)
    }
  }
  const title = members
    ? 'This challenge can’t be shown'
    : gone
      ? 'This challenge is gone'
      : online
        ? 'This challenge can’t be reached'
        : signedOut
          ? 'This challenge needs a connection'
          : 'This challenge isn’t on this device yet'
  const line = members
    ? remoteSpaceWhy('signedout')
    : gone
      ? signedOut
        ? 'It may have been deleted, or the link is wrong.'
        : 'It may have been deleted, or it is in a group or circle you are not in.'
      : online
        ? joined
          ? 'Its host didn’t answer. Try again, or take it off your list if it doesn’t come back.'
          : 'Its host didn’t answer. It may load if you try again.'
        : joined
          ? 'It needs a connection to load. You can still take it off your list.'
          : signedOut
            ? 'It opens once you’re back online.'
            : 'It needs a connection to load. It opens once you are back online.'
  const removeButton = (
    <Button variant="secondary" onClick={remove} busy={busy} busyLabel="Removing">
      Remove it from your list
    </Button>
  )
  return (
    <State back={back} title="Challenge">
      <Empty
        icon={<Icons.alert size={22} />}
        title={title}
        live
        action={
          !gone && online ? (
            <>
              <Button variant="secondary" onClick={retry}>
                Try again
              </Button>
              {joined && removeButton}
            </>
          ) : joined ? (
            removeButton
          ) : signedOut ? (
            home
          ) : (
            <Button variant="secondary" href={GROUPS_PATH} linkAs={Link}>
              Groups and challenges
            </Button>
          )
        }
      >
        {line}
      </Empty>
    </State>
  )
}

// A challenge a moderator hid, for someone who joined it (D-66): the way to
// take it off their list, as a challenge that is gone has. null for anyone else.
function OffYourList({ uri }) {
  const signedOut = useSignedOut()
  const { participations } = useTrackers()
  const leavePage = useGoBack(GROUPS_PATH)
  const [busy, setBusy] = useState(false)
  const place = signedOut ? null : (participations || []).find((p) => p.value?.challenge === uri) || null
  if (!place) return null
  const remove = async () => {
    if (busy) return
    setBusy(true)
    const p = place.value || {}
    try {
      await leaveChallenge(uri)
      pushToast('It’s off your list.', 'info', 6000, {
        label: 'Undo',
        onAction: () => joinChallenge({ challengeUri: uri, trackerUri: p.tracker, substrate: p.trackerKind, joinedVia: p.joinedVia, displayName: p.displayName }),
      })
      leavePage()
    } finally {
      setBusy(false)
    }
  }
  return (
    <Button variant="secondary" size="sm" onClick={remove} busy={busy} busyLabel="Removing">
      Remove it from your list
    </Button>
  )
}

export default function Challenge({ uri: given, uriStatus, retryUri }) {
  const { did, rkey } = useParams()
  const location = useLocation()
  const signedOut = useSignedOut()
  const appBack = useBack(...listOf(location))
  const publicBack = usePublicBack(null)
  const back = signedOut ? publicBack : appBack
  // The route hands over the record's address, its handle resolved
  // (app/RecordRoute.jsx); the params are read only for a DID.
  const uri = given || (did && rkey && String(did).startsWith('did:') ? `at://${did}/${TRACKER_COLLECTIONS.challenge}/${rkey}` : null)
  const hint = location.state?.hint?.value || null
  const { challenge, loading, missing, unreachable, members, retry } = useChallengeRecord(uri, { initial: hint })
  const { status } = useTrackers()
  // One a moderator hid, or whose maker isn't shown (D-66): the page reads
  // the challenge from its maker's own server, so the index is asked. Never
  // about your own, nor one in a space.
  const { session } = useAuth()
  const myDid = session?.did || null
  const publicUri = typeof uri === 'string' && uri.startsWith('at://') ? uri : null
  const makerDid = publicUri ? splitAtUri(publicUri)?.did || null : null
  const taken = useModerated({ viewerDid: myDid, did: makerDid, uris: publicUri ? [publicUri] : [] })
  const down = taken.known && (taken.stopped || taken.hidden)
  // Opened by its address alone: while the record is read, what the address
  // already says to ask is asked beside it, for Page's hooks to take. Nothing
  // is drawn of it until the record is here, and one in a group's space is
  // never asked about. Who blocked whom is read with it, as the board needs it.
  const online = useOnline()
  const cold = loading && !challenge && online !== false && !!uri && !isSpaceUri(uri) && !!splitAtUri(uri)?.did?.startsWith('did:')
  useChallengeBlocks(cold ? myDid : null)
  useHeadStart(cold ? `${uri} ${myDid || ''}` : null, () => {
    const ends = [beginChallengeReads(uri, myDid), beginEngagement(uri, myDid, ownBlockRead())]
    // Signed in, More names whoever made it.
    if (myDid) getProfiles([splitAtUri(uri).did])
    return () => ends.forEach((end) => end())
  })
  // Signed out the tab is the page's h1: the challenge's name once it shows.
  useDocumentTitle(signedOut ? `${(!down && taken.known && challenge?.value?.name) || 'Challenge'} · ${APP_NAME}` : null)
  // A visitor's way on is the landing, unless the back slot already is that
  // link (a phone, opened cold: nav.js#usePublicBack).
  const home = (size) =>
    signedOut && !(publicBack && !isPushed(location)) ? (
      <Button variant="secondary" size={size} href={HOME_PATH} linkAs={Link}>
        What is {APP_NAME}?
      </Button>
    ) : null

  // A permalink whose handle didn't resolve (app/RecordRoute.jsx): said, not loaded forever.
  if (!uri && unresolved(uriStatus)) {
    return (
      <State back={back} title="Challenge">
        <UnresolvedLink
          status={uriStatus}
          retry={retryUri}
          what="challenge"
          action={
            signedOut ? (
              home('sm')
            ) : (
              <Button variant="secondary" size="sm" href={GROUPS_PATH} linkAs={Link}>
                Groups and challenges
              </Button>
            )
          }
        />
      </State>
    )
  }
  if (members) return <Unavailable uri={uri} back={back} members home={home()} />
  // Signed out the store never loads: the read alone says when it is done.
  if (!uri || (loading && !challenge) || (!challenge && !missing && !unreachable && !signedOut && status !== 'ready')) return <State back={back} loading />
  if (!challenge) return <Unavailable uri={uri} back={back} missing={missing} retry={retry} home={home()} />
  if (down) {
    return (
      <State back={back} title="Challenge">
        <TakenDown noun="challenge" target={{ type: 'challenge', uri: publicUri, did: makerDid }} stopped={taken.stopped} extra={<OffYourList uri={publicUri} />} />
      </State>
    )
  }
  // Until the index has said, nothing of it is shown; a read that failed says so.
  if (!taken.known) {
    if (!taken.failed) return <State back={back} loading />
    return (
      <State back={back} title="Challenge">
        <MissingRecord why="failed" title="This challenge didn’t load" live onRetry={taken.retry} busy={!!taken.busy} />
      </State>
    )
  }
  return <Page challenge={challenge} />
}

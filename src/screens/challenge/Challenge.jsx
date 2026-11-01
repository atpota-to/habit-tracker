// A challenge (plan P5.3, P5.4; artboard D13) at /challenge/:did/:rkey, or a
// challenge's record permalink (old links and challenges in a space, which
// app/RecordRoute.jsx sends here with `uri`; one whose handle didn't resolve
// says so, friends/UnresolvedLink.jsx).
//
//   - the head in the challenge's colour: back, Share (public only: a post
//     would name a group in public) and More (edit and delete when it is
//     yours, leave when you are in it; leaving one you joined with a copy
//     made for it offers "Also delete my copy (12 entries)", off by default;
//     the owner's edit changes the name, what it's about, the dates and the
//     target, each locked with its reason once it starts or someone else
//     joins: utils/challengeEdit.js), "Public challenge · 6 people" (the
//     board's field, or the people in it from the AppView,
//     hooks/useChallengePeople, before anyone has logged: D14's "214
//     people"), the name, the rule and the end, and your rank big ("3rd")
//     with your total and the gap in ranks, not names ("4.4 km to 2nd");
//   - Standings (hooks/useChallengeBoard): a private group's board,
//     assembled from the members' repos (works today; one read in part
//     lists the members heard from with no place, and the hero gives your
//     own figure: ../groups/HeardFrom.jsx; in a group closed to you, why,
//     spacesView#closedGroupWords, with no Try again); a public challenge's
//     cross-user board from the AppView once it is online, and until then
//     your own figure with an honest note (one still to start says its
//     standings start when it does; an empty board says nobody has logged
//     yet only once its own read answered and the AppView is known to be
//     live, data-map §3.1, and the owner's edit keeps "nobody else has
//     joined" locked until then; a read that failed says so, with Try again,
//     or offline that it needs a connection; while the board reads, the
//     hero's figure waits too, rather than your own figure turning into a
//     rank);
//   - the people it invites, for an invite-only public challenge;
//   - the foot: Invite and the main log action for the tracker you count it
//     with, named for it ("Log Run", "Start Reading"; the log sheet, or the
//     clock; in a group closed to you none but Stop on a clock already
//     running, the store's one write there, and the group's being closed is
//     said once on the page: in Standings, else beside the foot, never again
//     in Notes), or Join (D14's sheet) when you are not in it (or the tracker
//     you joined with is gone); once you join, focus moves to the main
//     action that took Join's place. Not being in it is known only once the
//     store has loaded your challenges (hooks/useOwnRecords): until then
//     neither is offered (Join would rewrite your place in it), and after a
//     failed load the foot says so with Try again. "Hide my rank" is not
//     offered: no record can say it yet;
//   - Notes (Notes.jsx): the people in it leave notes for each other (in a
//     group closed to you, why they can't be read, and no note field);
//   - Report (the one report sheet, screens/moderation/ReportSheet.jsx), from
//     More, for a challenge someone else made,
//     where the app has a backend to report to.
//
// Signed out (a visitor opening a shared link, P6.19, D-22; app/PublicLayout
// draws the bar with the way in) the page only reads: the hero, Standings
// (the public board, as honest about a dark AppView as signed in), the
// people it invites (and that it is invite only, the one line a visitor's
// choice turns on), the notes without their More menus. No Share (it posts),
// More, foot, Invite or note field, and none of the sheets is mounted. A
// challenge is the root of a shared link: Back is nav.js#usePublicBack(null),
// handed to SolidHero as it comes (pushed, it pops; opened cold on a phone it
// is "What is [App name]?", drawn as the sign-in page's text link in the
// band's on-solid colour; on desktop the bar's brand is the way to the
// landing), and a challenge that can't be shown offers the landing, not
// Groups and challenges. One in a group's space is never read signed out
// (hooks/useChallengeRecord says `members`); signed in, one in a group that
// isn't one of yours, from a link, asks first and reads nothing until Open
// it (screens/shared/SpaceLinkConfirm). The tab says its name ("100 km
// in November · [App name]").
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
  SolidPanel,
  Standings,
  TextArea,
} from '../../ui'
import { BackWithSync, Screen, ScreenHeader, carriesSync } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { GROUPS_PATH, HOME_PATH, isPushed, keepVisit, profilePath, trackerPath, useBack, usePublicBack } from '../../app/nav.js'
import { openLogSheet } from '../../app/overlays.js'
import {
  deleteChallenge,
  deleteTracker,
  entriesFor,
  joinChallenge,
  leaveChallenge,
  spaceOf,
  toggleArchive,
  toggleMilestone,
  updateChallenge,
  updateTracker,
  useTrackers,
} from '../../state/trackerStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { dismissToast, pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { confirmSpaceLink, groupRowFor, isSpaceClosed, refreshSpaces, spaceLinkState, useSpaces } from '../../state/spaceStore.js'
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
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { useChallengePeople } from '../../hooks/useChallengePeople.js'
import { cachedChallenge } from '../../hooks/useChallengeRecord.js'
import { useFriendsAppView } from '../../hooks/useFriendsAppView.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { forgetGroupChallenge } from '../../hooks/useGroups.js'
import { startClockWithToast, stopClockWithToast, useTrackerClock } from '../../hooks/useTrackerClock.js'
import { mainAction, visibilityOf } from '../../utils/trackerPage.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { challengeInvitePayload } from '../../utils/shareText.js'
import { levelingFromXp } from '../../utils/leveling.js'
import { daysFmt } from '../../utils/homeModel.js'
import { isTouchDevice } from '../../utils/device.js'
import { CLOSED_STOP_WORDS, closedGroupWords, closedLockOf, closedTrackerWords, heardFromRows, hostedStandingsLead, remoteSpaceWhy, spaceGate, trackerVisibility, unreadSpaceWords } from '../../utils/spacesView.js'
import { groupKindOf, isSpaceUri, spaceOfUri } from '../../utils/spaceUri.js'
import { editFields, editModel, leaveModel, othersJoined } from '../../utils/challengeEdit.js'
import {
  actionWords,
  boardNote,
  challengeColor,
  colorTrackerFor,
  dayOf,
  eyebrowFor,
  fmtFor,
  gapWords,
  inviteMode,
  joinable,
  notInvited,
  ordinal,
  phaseOf,
  rankOrder,
  rankedBoard,
  readingOf,
  ruleSentence,
  standingFor,
} from '../../utils/groups.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import SpaceLinkConfirm from '../shared/SpaceLinkConfirm.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import JoinSheet from './JoinSheet.jsx'
import InviteSheet from './InviteSheet.jsx'
import Notes from './Notes.jsx'
import ReadFailed from '../friends/ReadFailed.jsx'
import UnresolvedLink, { unresolved } from '../friends/UnresolvedLink.jsx'
import { useStoreRetry } from '../groups/OwnUnknown.jsx'
import HeardFrom from '../groups/HeardFrom.jsx'
import { reportItem } from '../moderation/items.jsx'
import { APP_NAME } from '../auth/Brand.jsx'
import s from './Challenge.module.css'

const unitWords = (v) => (v?.substrate === 'time' ? '' : String(v?.template?.unit || '').trim())
// A streak, or a board of days logged, counts days, never the template's unit.
const countsDays = (v, board) => board.measure === 'days' || v?.goal?.type === 'streak'

function boardRows(ranked, v, { days = false } = {}) {
  const order = rankOrder(v)
  // A member with nothing logged yet (`current` null) has no figure and no
  // bar, never "0", and takes no part in the leader's scale (groups.js#readingOf).
  const vals = ranked.map((r) => readingOf(r.current)).filter((n) => n != null)
  const top = vals.length ? (order === 'asc' ? Math.min(...vals) : Math.max(...vals)) : 0
  const fmt = fmtFor(v, days || v?.goal?.type === 'streak' ? 'streak' : 'reach')
  return ranked.map((r) => {
    const cur = readingOf(r.current)
    const known = cur != null
    const fraction = !known ? 0 : order === 'asc' ? (cur > 0 ? top / cur : 1) : top > 0 ? cur / top : 0
    return {
      id: r.id,
      rank: r.rank,
      name: r.you ? 'You' : r.name || 'A member',
      value: known ? fmt(cur) : '',
      fraction,
      you: !!r.you,
      href: r.you || !r.did ? undefined : profilePath(r.did),
    }
  })
}

/**
 * The foot (spec 4.1): Invite, and the main action or Join. `main` comes from
 * the page (utils/trackerPage.js#mainAction for the tracker you count it
 * with), so the page knows whether there is a foot at all.
 */
function Foot({ main, tracker, join, canInvite, onInvite, onJoin, retry = null, color, size = 'lg', className, mainRef }) {
  const name = tracker?.value?.name || ''
  const onMain = () => {
    if (!main || !tracker) return
    if (main.kind === 'sheet') openLogSheet(tracker.uri)
    else if (main.kind === 'start') startClockWithToast(tracker)
    else if (main.kind === 'stop') stopClockWithToast()
    else if (main.kind === 'milestone') toggleMilestone(tracker, main.milestoneId)
    // The current store tracker (data-map rule 2), so the guard reads what is there now.
    else if (main.kind === 'unarchive') toggleArchive(tracker)
    else openLogSheet(tracker.uri)
  }
  if (!main && !join && !canInvite && !retry) return null
  return (
    <div className={[s.foot, className].filter(Boolean).join(' ')} data-label={color}>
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
        <Button ref={mainRef} variant="label" color={color} size={size} full onClick={onMain}>
          {actionWords(main, name)}
        </Button>
      )}
      {join && (
        <Button variant="label" color={color} size={size} full onClick={onJoin}>
          {join === 'again' ? 'Join again' : 'Join'}
        </Button>
      )}
    </div>
  )
}

/**
 * Whether Standings says a group is closed to you (`closed`, the page's
 * spaceStore#isSpaceClosed): its board's read was refused and none of it
 * shows. The page asks too, so the fact is said once (spec §7): the foot and
 * Notes leave it out when Standings has said it.
 */
function standingsSayClosed(space, board, closed) {
  return !!(space && closed && board.error && !(board.ranked || []).length)
}

function StandingsBlock({ challenge, board, retry = board.retry, peopleFailed = false, joined, tracker, trackerGone, counted, now, color, notes = false, live = false, group = null, closed = null, desk }) {
  const v = challenge.value || {}
  const space = spaceOf(challenge)
  const days = board.measure === 'days'
  const unit = countsDays(v, board) ? '' : unitWords(v)
  const upcoming = phaseOf(v, now) === 'upcoming'
  const rows = boardRows(board.ranked, v, { days })
  // Not every member could be read (a server that didn't answer, a read that
  // ran out of room or was cut): only what came back, never a place
  // (with nobody heard from, only that: never "Nobody has joined"). A read
  // that failed outright says so instead.
  const partial = !!board.partial && (rows.length > 0 || !board.error)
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
  let body
  // A read that failed stays on screen while Try again reads it again (busy).
  if (board.loading && !rows.length && !board.error) {
    body = (
      <Loading label="Loading the standings">
        <SkeletonText lines={3} />
      </Loading>
    )
  } else if (partial) {
    body = (
      <HeardFrom rows={heardFromRows(board.ranked, v, { days, hrefFor: (did) => profilePath(did) })} unit={unit} color={color} onRetry={retry} busy={board.loading} lineClassName={s.readFailed}>
        {rows.length > 0 && <p className={s.note}>{boardNote(v, { days })}</p>}
      </HeardFrom>
    )
  } else if (rows.length) {
    body = (
      <>
        <Standings rows={rows} color={color} unit={unit || undefined} linkAs={Link} ariaLabel="Standings" />
        <p className={s.note}>{boardNote(v, { days })}</p>
        {joined && !counted && <p className={s.note}>It counts only the people it invites, so the board leaves you out.</p>}
        {countFailed}
      </>
    )
  } else {
    // Before it starts there is nothing of yours to count yet.
    const mine = trackerGone || upcoming ? null : standingFor({ v, status: board.status, entries: tracker ? entriesFor(tracker.uri) : null, now })
    const from = tracker?.value?.name || 'your tracker'
    // A group closed to you (`closed`, spaceStore#isSpaceClosed: its read
    // was refused, the group deleted or switched off…): a definite no, so
    // why, and no Try again; never "couldn't load", whatever else holds.
    const shut = standingsSayClosed(space, board, closed) ? <p className={s.note}>{closedGroupWords(closed)}</p> : null
    const trouble = shut
      ? shut
      : trackerGone
        ? null
        : space
          ? board.error && !upcoming
            ? failed('Couldn’t load the group’s standings.', 'The group’s standings need a connection.')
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
              : space
                ? upcoming
                  ? 'The standings start when the challenge does.'
                  : 'Nobody in the group has joined yet.'
                : joined && !counted
                  ? 'It counts only the people it invites, so its board leaves you out.'
                  : upcoming
                    ? // Nothing counts before the first day, whoever is in.
                      'The standings start when the challenge does.'
                    : live && board.measure
                      ? // Its own read answered and the AppView is known to be live: its board (sql/022) only has people who logged inside the window.
                        joined && mine
                        ? 'Nobody else has logged anything for it yet.'
                        : 'Nobody has logged anything for it yet.'
                      : joined
                        ? `Everyone’s standings show here once they’re online. Until then this is your own figure, from ${from}.`
                        : 'Everyone’s standings show here once they’re online.'}
          </p>
        )}
        {!trouble && countFailed}
      </>
    )
  }
  // A group host's group: its admins decide who reads it (and may open it to anyone).
  const note = space ? (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.privacy}>
      {groupKindOf(space) === 'hosted'
        ? hostedStandingsLead(group)
        : notes
          ? 'Only the group’s members can see these standings and notes.'
          : 'Only the group’s members can see these standings.'}
    </PrivacyNote>
  ) : null
  return desk ? (
    <Card title="Standings" pad="lg">
      {body}
      {note}
    </Card>
  ) : (
    <Section title="Standings" className={s.standings}>
      {body}
      {note}
    </Section>
  )
}

// One row under the card's heading: no list of one, named again "Counted with".
function CountedWith({ tracker }) {
  // Who can see it, as its own page's Who can see it row reads it
  // (spacesView#trackerVisibility): a group host's group its admins opened
  // to anyone is "Open to anyone", never "A private group".
  const sp = useSpaces()
  const space = spaceOf(tracker)
  const group = groupKindOf(space) ? groupRowFor(space, sp) || { kind: groupKindOf(space) } : null
  return (
    <Card title="Counted with" pad="list">
      <ListRow
        as="div"
        title={tracker.value?.name || 'Your tracker'}
        subtitle={trackerVisibility(visibilityOf(tracker), group).word}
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
    const res = editFields(challenge, draft, model)
    if (res.problem) {
      setProblem(res.problem)
      refs[res.problem.field]?.current?.focus()
      return
    }
    setBusy(true)
    try {
      const put = await updateChallenge(challenge, res.fields)
      // Refused (its group closed to you): the store's toast says why, and the sheet keeps the edit.
      if (put?.ok === false) return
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
        <TextArea label="About it" note="optional" rows={3} maxLength={3000} value={draft.about} onChange={set('about')} />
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
            label="Target"
            type="number"
            unit={t.unit || undefined}
            value={draft.target}
            readOnly={!t.editable}
            hint={t.reason || (copy ? 'Your copy takes the new target too.' : undefined)}
            onChange={set('target')}
            error={err('target')}
          />
        )}
      </div>
    </ResponsiveSheet>
  )
}

function Page({ challenge }) {
  const titleId = useId()
  const invitedId = useId()
  const phone = useIsMobile()
  const now = useMinute()
  const navigate = useNavigate()
  const location = useLocation()
  const { session } = useAuth()
  const myDid = session?.did || null
  const { online } = useSync()
  const store = useTrackers()
  const { participations, trackers } = store
  // Only which tracker the clock is on (Start or Stop): no figure here counts its seconds.
  const { running } = useTrackerClock({ tick: false })
  const signedOut = useSignedOut()
  const appBack = useBack(GROUPS_PATH, 'Groups and challenges')
  const publicBack = usePublicBack(null)
  const v = challenge.value || {}
  const space = spaceOf(challenge)
  // The group it is in, as your list has it (a group host's says who can read it).
  const sp = useSpaces()
  const groupRow = space ? groupRowFor(space, sp) : null
  // A group closed to you (a read refused, the group deleted or switched
  // off…), as the spaces store has it (`sp` re-renders on a change): the
  // standings and the notes say why rather than that they didn't load.
  const closed = space ? isSpaceClosed(space) : null
  const participation = (participations || []).find((p) => p.value?.challenge === challenge.uri) || null
  const joined = !!participation
  // No place of yours in the store proves you aren't in it only once the
  // store has loaded your challenges (a failed first load holds none), in
  // every space it names too (a place in a group is kept there).
  const own = useOwnRecords({ spaces: true })
  const placeUnknown = !joined && own !== 'known'
  const tracker = participation ? (trackers || []).find((t) => t.uri === participation.value?.tracker) || null : null
  // Joined, the store loaded, and the tracker it names isn't there: deleted.
  const trackerGone = joined && !tracker && own === 'known'
  const owner = splitAtUri(challenge.uri)?.did === myDid
  const phase = phaseOf(v, now)
  const color = challengeColor(challenge, colorTrackerFor(challenge, tracker, trackers, spaceOf))
  const board = useChallengeBoard(challenge, { myDid, joined, tracker, now })
  // How many are in (D14 "214 people"), which the board can't say before anyone logs.
  const people = useChallengePeople(challenge, { enabled: !space })
  // The standings' Try again reads the people count again too, when it failed.
  const retryReads = () => {
    board.retry()
    if (people.failed) people.retry()
  }
  // Whoever made it, by name, for Report's words ("made by Ana Ruiz", "Block
  // Ana Ruiz"): not read signed out, where there is no Report.
  const makerDid = splitAtUri(challenge.uri)?.did || null
  const [maker] = useProfiles(!owner && makerDid && !signedOut ? [makerDid] : [])
  const status = board.status
  // A board some members' servers didn't answer for ranks nobody: the hero
  // gives your own figure, and the head no count of people (rankedBoard).
  const ranked = rankedBoard(board)
  const peopleIn = Math.max(ranked.length > 1 ? ranked.length : 0, people.count || 0) || null
  const you = ranked.find((r) => r.you)
  const inDays = countsDays(v, board)
  const unit = inDays ? '' : unitWords(v)
  // Days in words ("1 day", "5 days"); any other figure with the template's unit.
  const fmt = inDays ? daysFmt : fmtFor(v, 'reach')
  // A group this app made: its owner adds people, anyone else passes its
  // link on; a group host's group: nobody here (its admins run it).
  const invite = inviteMode(space, myDid)
  // A group closed to you takes no one new: no Invite, and no Join below
  // (the standings and the notes say why).
  const canInvite = !signedOut && !closed && (space ? !!invite : phase !== 'ended' && (joined || owner))
  const counted = !notInvited(challenge, myDid)
  const open = joinable(v, now)

  // The main action for the tracker you count it with, worked out once, so the
  // foot and whether the tab bar steps aside agree.
  let act = { main: null, reason: '' }
  if (joined && tracker && phase !== 'ended') {
    const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker }
    act = mainAction(tracker, store.entriesByTracker[tracker.uri] || [], running, { ctx, now })
  }
  // The tracker you count it with is in a group closed to you (it is in the
  // challenge's group): the store refuses every write to it but Stop on a
  // clock already running (as TrackerFoot's LockedFoot), so the foot offers
  // no other. The group being closed is said once (spec §7): in Standings
  // when its read was refused, else here, beside what the foot withholds;
  // Notes then leaves it out.
  const trackerLock =
    joined && tracker && phase !== 'ended'
      ? closedLockOf(tracker) || (closed && spaceOf(tracker) === space ? { code: closed, line: closedTrackerWords(closed) } : null)
      : null
  const stops = act.main?.kind === 'stop'
  const main = trackerLock && !stops ? null : act.main
  const closedInStandings = standingsSayClosed(space, board, closed)
  const lockLine = trackerLock ? [closedInStandings ? '' : trackerLock.line, stops ? CLOSED_STOP_WORDS : ''].filter(Boolean).join(' ') : ''
  const closedSaid = closedInStandings || !!lockLine
  const join = !signedOut && !placeUnknown && !closed && open && counted && (!joined ? 'join' : trackerGone ? 'again' : null)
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
      : trackerLock
        ? lockLine
        : main?.kind === 'unarchive'
          ? `${name} is archived. Unarchive it to log again.`
          : !main && act.reason
            ? act.reason
            : !joined && open && !counted
              ? inviteOnly
              : ''
  // Signed out the public bar is the foot.
  const hasFoot = !signedOut && (!!main || !!join || canInvite || askAgain)

  const [joinOpen, setJoinOpen] = useState(false)
  // A join takes Join away with the sheet: focus goes to the foot's new main
  // action ("Log Run") once it is there, unless something else has taken it.
  // Until then it is on the sheet's Join (the sheet plays its exit) or on
  // <main>, where the sheet hands it when its opener has gone (spec §8,
  // WCAG 2.4.3).
  const [afterJoin, setAfterJoin] = useState(false)
  const mainRef = useRef(null)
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
    if (location.state?.join && !joined && !closed && joinable(v, now) && counted) {
      setJoinOpen(true)
      navigate(`${location.pathname}${location.search}`, { replace: true, state: keepVisit(location, { ...location.state, join: false }) })
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [placeUnknown])

  // The figure: your rank on a board; else your own reading.
  let value
  let unitText
  let aside
  if (you && ranked.length > 1) {
    value = ordinal(you.rank)
    // Your figure beside your place: none with nothing logged yet, never "0".
    const cur = readingOf(you.current)
    const gap = gapWords(ranked, v, fmt, unit)
    aside = (
      <>
        <strong>{cur != null ? `${fmt(cur)}${unit ? ` ${unit}` : ''}` : ''}</strong>
        {gap && <span>{gap}</span>}
      </>
    )
  } else if (joined && !trackerGone && phase !== 'upcoming' && board.loading && !board.ranked.length) {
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
  } else if (joined && !trackerGone && phase !== 'upcoming') {
    // Before it starts nothing counts yet: the head says when it starts.
    const mine = standingFor({ v, status, entries: tracker ? entriesFor(tracker.uri) : null, now })
    if (mine) {
      value = mine.strong
      unitText = mine.rest || undefined
    }
  }

  const share = () => openBskyCompose(challengeInvitePayload({ challenge, session }))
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
  const menuItems = [
    ...(owner ? [{ label: 'Edit the challenge', icon: <Icons.edit size={18} />, onSelect: () => setEditOpen(true) }] : []),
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
  ]
  const menuWords = [owner && 'edit', joined && 'leave', owner && 'delete', report && 'report'].filter(Boolean)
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
        navigate(GROUPS_PATH, { replace: true, state: keepVisit(location) })
      }
    } finally {
      setBusy(false)
    }
  }

  // Signed out there is nothing to share (the composer posts) or choose from More.
  const backActions = signedOut ? undefined : (
    <>
      {/* The sync status on a phone (spec 10.5), when the back can't carry it (BackWithSync); desktop has it in the sidebar. */}
      {phone && !carriesSync(appBack) && <SyncStatus layout="phone" surface="solid" />}
      {!space && (
        <IconButton
          variant="bare"
          label={online ? 'Share this challenge' : 'Share this challenge (needs a connection)'}
          icon={<Icons.share size={20} />}
          // Offline it stays in reach and says why it can't post (architecture rule 8).
          aria-disabled={!online || undefined}
          onClick={online ? share : () => pushToast('Sharing to Bluesky needs a connection.', 'info')}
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
      retry={askAgain ? { onClick: storeRetry.retry, busy: storeRetry.busy } : null}
      color={color}
      size={phone ? 'lg' : 'md'}
      className={phone ? s.stickyFoot : s.deskFoot}
      mainRef={mainRef}
    />
  )
  const reasonNote = unknownWords ? (
    <ReadFailed offline={unknownWords.offline} className={s.reason}>
      {unknownWords.online}
    </ReadFailed>
  ) : reason ? (
    <p className={s.reason}>{reason}</p>
  ) : null
  // The people in it (and whoever made it) leave notes; anyone else reads
  // them (a visitor with no line: the public bar is the way in).
  const canNote = !signedOut && (joined || owner)
  // The standings' privacy note names the notes only where they can be
  // posted: in a group closed to you there is no note field, and with the
  // group's being closed said in Standings there may be no Notes at all.
  const noteLine = !canNote && !signedOut && !placeUnknown && !closed && open && counted ? 'Join it to add a note.' : ''

  return (
    // Signed out on a phone the page doesn't fill the screen: the public bar's foot follows it.
    <Screen name="challenge" labelledBy={titleId} className={signedOut ? undefined : s.screen} data-tabbar={phone && hasFoot ? 'off' : undefined}>
      <div className={s.page}>
        <SolidHero
          color={color}
          back={signedOut ? publicBack : phone && carriesSync(appBack) ? <BackWithSync back={appBack} surface="solid" /> : appBack}
          backActions={backActions}
          eyebrow={eyebrowFor({ space: !!space, open: !!groupRow?.open, visibility: v.visibility, count: peopleIn })}
          eyebrowIcon={space && !groupRow?.open ? <Icons.lock size={14} /> : <Icons.globe size={14} />}
          title={v.name || 'Challenge'}
          titleId={titleId}
          description={ruleSentence(v, now)}
          value={value}
          unit={unitText}
          aside={aside}
          className={s.hero}
        />
        <SolidPanel className={s.panel}>
          {!phone && reasonNote}
          {!phone && hasFoot && foot}
          {phone ? (
            <>
              {reasonNote}
              <StandingsBlock challenge={challenge} board={board} retry={retryReads} peopleFailed={people.failed} joined={joined} tracker={tracker} trackerGone={trackerGone} counted={counted} now={now} color={color} notes={canNote && !closed} live={av.live && board.answered} group={groupRow} closed={closed} />
              <Invited challenge={challenge} myDid={myDid} />
              <Notes challenge={challenge} canPost={canNote} readOnlyLine={noteLine} closed={closed} closedSaid={closedSaid} />
              {foot}
            </>
          ) : (
            <PageColumns>
              <MainColumn>
                <StandingsBlock challenge={challenge} board={board} retry={retryReads} peopleFailed={people.failed} joined={joined} tracker={tracker} trackerGone={trackerGone} counted={counted} now={now} color={color} notes={canNote && !closed} live={av.live && board.answered} group={groupRow} closed={closed} desk />
                <Notes challenge={challenge} canPost={canNote} readOnlyLine={noteLine} closed={closed} closedSaid={closedSaid} desk />
              </MainColumn>
              {(tracker || (!space && Array.isArray(v.allowlist) && v.allowlist.length > 0)) && (
                // Named for what it holds: your place in it, or, with no tracker of
                // yours (a visitor's), the Invited card alone, whose heading names
                // the rail (the label stands in while its people read).
                <Rail label={tracker ? 'About your place in it' : 'The people it invites'} aria-labelledby={tracker ? undefined : invitedId}>
                  {tracker && <CountedWith tracker={tracker} />}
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
          <InviteSheet open={inviteOpen} onClose={() => setInviteOpen(false)} challenge={challenge} session={session} mine={owner} mode={invite} />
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
                <Button full onClick={doConfirm} busy={busy} busyLabel={confirm === 'delete' ? 'Deleting' : 'Leaving'}>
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
  const { online } = useSync()
  const signedOut = useSignedOut()
  const { participations } = useTrackers()
  const navigate = useNavigate()
  const location = useLocation()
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
      navigate(GROUPS_PATH, { replace: true, state: keepVisit(location) })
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
    ? remoteSpaceWhy('signedout', { group: groupKindOf(spaceOfUri(uri)) })
    : gone
      ? signedOut
        ? 'It may have been deleted, or the link is wrong.'
        : 'It may have been deleted, or it is in a group you are not in.'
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

/**
 * A challenge in a group where private spaces don't work on this account
 * (spacesView.js#unreadSpaceWords): it can't be opened here, so the page
 * never asks to open the group. Where the spaces check had no answer, Check
 * again asks once more (spaceStore#refreshSpaces).
 */
function SpacesOff({ back, words }) {
  const { online } = useSync()
  const [checking, setChecking] = useState(false)
  const recheck = async () => {
    if (checking) return
    setChecking(true)
    try {
      await refreshSpaces({ force: true }).catch(() => null)
    } finally {
      setChecking(false)
    }
  }
  return (
    <State back={back} title="Challenge">
      <Empty
        title={words.title}
        live
        action={
          words.recheck ? (
            <Button variant="secondary" onClick={recheck} busy={checking} busyLabel="Checking" disabled={online === false}>
              Check again
            </Button>
          ) : (
            <Button variant="secondary" href={GROUPS_PATH} linkAs={Link}>
              Groups and challenges
            </Button>
          )
        }
      >
        {words.line}
      </Empty>
    </State>
  )
}

export default function Challenge({ uri: given, uriStatus, retryUri }) {
  const { did, rkey } = useParams()
  const location = useLocation()
  const signedOut = useSignedOut()
  const appBack = useBack(GROUPS_PATH, 'Groups and challenges')
  const publicBack = usePublicBack(null)
  const back = signedOut ? publicBack : appBack
  const uri = given || (did && rkey ? `at://${did}/${TRACKER_COLLECTIONS.challenge}/${rkey}` : null)
  const hint = location.state?.hint?.value || null
  const { challenge, local, loading, missing, unreachable, members, retry } = useChallengeRecord(uri, { initial: hint })
  const { status } = useTrackers()
  // A challenge in a group that isn't one of yours, from a link: nothing of
  // the group is read until you say to (spaceStore#spaceLinkState), then it
  // is read again (SpaceLinkConfirm). Signed out it is `members` below.
  const sp = useSpaces()
  const { online } = useSync()
  const space = uri && isSpaceUri(uri) ? spaceOfUri(uri) : null
  // Where private spaces don't work on this account nothing of a group can
  // be read, so the page says it can't be opened here rather than asking to
  // open it (as hooks/useSpaceRecord does for a tracker).
  const gate = space && !signedOut && !local && !challenge ? spaceGate(sp, { online }) : null
  const off = gate?.state === 'off' ? unreadSpaceWords('challenge', { gate, group: groupKindOf(space) }) : null
  const asks = !off && !signedOut && !local && !!space && spaceLinkState(space, sp) === 'confirm'
  const openGroup = () => {
    confirmSpaceLink(space)
    retry()
  }
  // Signed out the tab is the page's h1: the challenge's name once it shows.
  useDocumentTitle(signedOut ? `${challenge?.value?.name || 'Challenge'} · ${APP_NAME}` : null)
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
  if (off) return <SpacesOff back={back} words={off} />
  if (asks) return <SpaceLinkConfirm name="challenge" uri={space} back={back} onOpen={openGroup} />
  // Signed out the store never loads: the read alone says when it is done.
  if (!uri || (loading && !challenge) || (!challenge && !missing && !unreachable && !signedOut && status !== 'ready')) return <State back={back} loading />
  if (!challenge) return <Unavailable uri={uri} back={back} missing={missing} retry={retry} home={home()} />
  return <Page challenge={challenge} />
}

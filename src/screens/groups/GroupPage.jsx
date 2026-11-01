// A group's page (plan P6.10, decision D-24; not drawn: built from D12's
// rows), at /friends/groups?group=<space uri>, for both kinds of group: one
// this app made, and an Open Social group on a group host (design §7). It
// draws one state per answer of hooks/useGroups#useGroup:
//
//   - loading: the spaces are still being checked, or the link is opening;
//   - confirm: a group link that isn't in your list. Nothing is read until
//     you say Open it (SPACE_COPY.openUnknown says what opening tells whom);
//   - error: the link didn't open, with Try again;
//   - refused: why it can't be shown, in its code's words
//     (utils/spacesView.js#groupRefusedPage), and, when the store holds your
//     own records in a group closed to you, Delete what I wrote (it says
//     how many first);
//   - invitee: an app-made group you were added to, "You were added to …"
//     with Join (NET), over what you can already read in it;
//   - ready, a group this app made: its challenges with their standings
//     (useGroups#useGroupBoard: your place, ranked rows, the combined total
//     without a target, D-9; a board some members' servers didn't answer
//     for gives your own figure and the members heard from, never a place
//     or a total, HeardFrom.jsx), a member's row opening their tracker in it
//     (the space case of RemoteTracker), else their profile; Start a
//     challenge here for anyone who can write in it; who is in it and, for
//     its owner, who was added and hasn't joined yet, with Copy invite link
//     (SPACE_COPY.inviteSend). The owner adds and removes people and deletes
//     the group, each with a confirm that names what goes; a group of theirs
//     without a name gets Name it (New group stopped part way; from there
//     the people it didn't add wait in Add people, location state
//     { add, name });
//   - ready, a group on a group host: added and private, its challenges,
//     Start a challenge here, the host's roster and Open the group's site;
//     added and open to anyone, the same without Start (SPACE_COPY
//     .hostedOpen in the note: it isn't a place for new private data); not
//     added yet, Add [App name] to this group for whoever may, else who can
//     and the site; one whose add didn't finish, who can sort it out, and Add
//     [App name] again for whoever may (how it went beside it); one the host
//     hasn't answered for waits, then says it didn't reach the host, with Try
//     again (busy while it asks). Never Add people or Delete: its admins run it.
//
// One privacy note: the lead for the group's kind, then the not-encrypted
// sentence verbatim (D-8). Everything that changes a group is NET (spaceStore
// toasts its own failures): offline the buttons stay in reach (aria-disabled)
// and a line beside them says why (architecture rule 8). A read that failed
// says so with Try again, never as none, and "needs a connection" only while
// offline. Leaving a group isn't offered (spec §10.23).
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import {
  Avatar,
  Button,
  Card,
  Field,
  Icons,
  List,
  ListRow,
  Loading,
  MainColumn,
  PageColumns,
  PrivacyNote,
  Rail,
  ResponsiveSheet,
  RowIcon,
  Section,
  SkeletonText,
  Standings,
} from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { GROUPS_PATH, NEW_CHALLENGE_PATH, challengePath, groupPagePath, keepVisit, profilePath, trackerPath, useBack } from '../../app/nav.js'
import { entriesFor, spaceOf, useTrackers } from '../../state/trackerStore.js'
import { addAppToGroup, addMember, deleteGroup, deleteMyData, nameGroup, refreshHostedGroup, refreshSpaces, removeMember, useSpaces, useWritableGroups } from '../../state/spaceStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { APP_NAME } from '../../constants/app.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useGroup, useGroupBoard } from '../../hooks/useGroups.js'
import { isTouchDevice } from '../../utils/device.js'
import { groupKindOf, parseSpaceUri } from '../../utils/spaceUri.js'
import { challengeColor, colorTrackerFor, isClosedCode, myRecordsIn, phaseOf, profilesByDid, splitMembers, standingFor } from '../../utils/groups.js'
import {
  ADDED_NOT_JOINED,
  GROUP_NAME_MAX,
  addAppRefusedWords,
  boardLine,
  deleteGroupWords,
  deleteMyDataWords,
  groupBoardRows,
  groupDoneWords,
  groupKicker,
  partialChallengesWords,
  partialMembersWords,
  shownMemberCount,
  groupPlace,
  groupPrivacyLead,
  groupRefusedPage,
  groupWaitTitle,
  heardFromRows,
  hostedStateWords,
  inviteeWords,
  memberRoleWords,
  openGroupWords,
  spaceGate,
  trackersInSpace,
} from '../../utils/spacesView.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import ChallengeLine from './ChallengeLine.jsx'
import HeardFrom from './HeardFrom.jsx'
import PeoplePicker from './PeoplePicker.jsx'
import ReadFailed from '../friends/ReadFailed.jsx'
import { copyLink } from '../friends/share.js'
import s from './Groups.module.css'
import g from './GroupPage.module.css'

const personName = (p) => p?.displayName || (p?.handle ? `@${p.handle}` : 'A member')
// A member's row opens their tracker in the group where the board knows it.
const memberHref = (did, r) => (r?.trackerUri ? trackerPath(r.trackerUri) : profilePath(did))
// The link an added person opens to join: this page, on this app.
const inviteUrl = (uri) => `${window.location.origin}${groupPagePath(uri)}`
const NEEDS_NET = 'Changing who’s in it needs a connection.'

/**
 * One of the group's challenges: its row (opening its page, your place on
 * the right), then its standings as the members' repos have them, and the
 * line under them (the combined total, D-9; what the figures are; a member
 * whose server didn't answer).
 */
function GroupChallenge({ challenge, myDid, now, trackers, participations }) {
  const v = challenge.value || {}
  // An ended one reads its standings only when asked (See how it ended).
  const ended = phaseOf(v, now) === 'ended'
  const [asked, setAsked] = useState(false)
  const reading = !ended || asked
  const board = useGroupBoard(challenge, myDid, reading)
  const name = v.name || 'Challenge'
  // The tracker you count it with, as Groups' row has it: the row's colour
  // and its glyph (a streak wears that tracker's) come from the same one.
  const part = (participations || []).find((p) => p.value?.challenge === challenge.uri)
  const yours = (part && (trackers || []).find((t) => t.uri === part.value?.tracker)) || null
  const color = challengeColor(challenge, colorTrackerFor(challenge, yours, trackers, spaceOf))
  const rows = groupBoardRows(board.ranked, v, { hrefFor: memberHref })
  // Some members' servers didn't answer: no place, no total, only what came
  // back (with nobody heard from, only that: never "Nobody has joined").
  const partial = !!board.partial
  const place = groupPlace(board.ranked, { partial })
  // Your own figure where there is no place to give (rule 9: never a place among the members heard from).
  const mine = partial ? standingFor({ v, status: board.ranked.find((r) => r.you)?.status || null, entries: yours ? entriesFor(yours.uri) : null, now }) : null
  const unit = v.substrate === 'time' ? '' : String(v.template?.unit || '').trim()
  const counted = rows.some((r) => r.value)
  let foot
  if (!reading) {
    foot = (
      <div className={g.ask}>
        <Button variant="text" size="sm" onClick={() => setAsked(true)} aria-label={`See how ${name} ended`}>
          See how it ended
        </Button>
      </div>
    )
  } else if (board.loading && !rows.length) {
    foot = (
      <Loading label={`Loading the standings for ${name}`}>
        <SkeletonText lines={2} />
      </Loading>
    )
  } else if (!rows.length && (board.error || !partial)) {
    foot = board.error ? (
      <ReadFailed onRetry={board.retry} busy={board.loading} offline="Its standings need a connection.">
        Couldn’t load its standings.
      </ReadFailed>
    ) : (
      <p className={g.line}>Nobody in the group has joined it yet.</p>
    )
  } else if (partial) {
    foot = (
      <HeardFrom rows={heardFromRows(board.ranked, v, { hrefFor: memberHref })} unit={unit} compact label={`Figures so far, ${name}`} color={color} onRetry={board.retry} busy={board.loading}>
        {rows.length > 0 && <p className={g.line}>{boardLine(board.ranked, v, { partial })}</p>}
      </HeardFrom>
    )
  } else {
    const shown = rows.length > 1 && counted
    const line = shown
      ? boardLine(board.ranked, v)
      : rows.length === 1
        ? rows[0].you
          ? 'Only you so far. The standings show once someone else joins.'
          : 'One member has joined so far.'
        : 'Nobody has logged anything for it yet.'
    foot = (
      <>
        {shown && <Standings rows={rows} color={color} unit={unit || undefined} compact linkAs={Link} ariaLabel={`Standings, ${name}`} />}
        <p className={g.line}>{line}</p>
      </>
    )
  }
  return (
    <li className={g.challenge}>
      <ListRow
        as="div"
        title={name}
        subtitle={<ChallengeLine value={v} now={now} />}
        leading={<RowIcon color={color} icon={<ChallengeIcon challenge={challenge} tracker={yours} />} />}
        value={
          place || mine ? (
            <>
              <strong>{(place || mine).strong}</strong> {(place || mine).rest}
            </>
          ) : undefined
        }
        chevron={!place && !mine}
        href={challengePath(challenge.uri)}
        linkAs={Link}
      />
      <div className={g.board}>{foot}</div>
    </li>
  )
}

/** A block under its heading: a card on desktop, a section on a phone. */
function Block({ title, desk, children }) {
  return desk ? (
    <Card title={title} pad="list">
      {children}
    </Card>
  ) : (
    <Section title={title} className={s.section}>
      {children}
    </Section>
  )
}

function ChallengesBlock({ group, now, canStart, desk, myDid, onRetry }) {
  const { trackers, participations } = useTrackers()
  const list = group.challenges || []
  let body
  if (!list.length && group.challengesState === 'loading') {
    body = (
      <Loading label="Loading the group’s challenges">
        <SkeletonText lines={2} />
      </Loading>
    )
  } else if (!list.length) {
    // A read that came back in part (`challengesPartial`: a member's server
    // didn't answer) with nothing in it isn't none either (rule 9).
    body =
      group.challengesState === 'error' ? (
        <ReadFailed onRetry={onRetry} offline="Its challenges need a connection." className={s.line}>
          Couldn’t load its challenges.
        </ReadFailed>
      ) : group.challengesPartial ? (
        <ReadFailed onRetry={onRetry} offline="Its challenges need a connection." className={s.line}>
          {partialChallengesWords()}
        </ReadFailed>
      ) : (
        <p className={s.line}>Nothing running yet.</p>
      )
  } else {
    body = (
      <>
        <ul className={g.challenges} role="list" aria-label="The group’s challenges">
          {list.map((c) => (
            <GroupChallenge key={c.uri} challenge={c} myDid={myDid} now={now} trackers={trackers} participations={participations} />
          ))}
        </ul>
        {group.challengesPartial && (
          <ReadFailed onRetry={onRetry} offline="Its challenges need a connection." className={s.line}>
            {partialChallengesWords()}
          </ReadFailed>
        )}
      </>
    )
  }
  return (
    <Block title="Challenges" desk={desk}>
      {body}
      {canStart && (
        <div className={s.blockAction}>
          <Button variant="secondary" size="sm" href={NEW_CHALLENGE_PATH} linkAs={Link} state={{ group: group.uri }} icon={<Icons.plus size={18} />}>
            Start a challenge here
          </Button>
        </div>
      )}
    </Block>
  )
}

/**
 * A group on a group host that this app isn't in yet, or that the host
 * hasn't answered for, where its challenges would be: `part` is 'waiting',
 * 'unreached', 'off', 'not-added' or 'stuck'.
 */
function HostedBlock({ group, part, desk, online }) {
  const netId = useId()
  const againId = useId()
  const againRef = useRef(null)
  const [busy, setBusy] = useState(false)
  // Try again on a host that didn't answer: busy while it's asked again.
  const [asking, setAsking] = useState(false)
  // How the last Add again went, said beside it: '' | 'stuck' | a refusal's code.
  const [tried, setTried] = useState('')
  const offline = online === false
  const words = hostedStateWords(group)
  const site = group.url ? (
    <Button variant="secondary" size="sm" href={group.url} target="_blank" rel="noopener noreferrer">
      Open the group’s site
    </Button>
  ) : null
  const add = async ({ again = false } = {}) => {
    if (busy) return
    if (offline) {
      pushToast('Adding it needs a connection.', 'info')
      return
    }
    setBusy(true)
    if (again) setTried('')
    try {
      const r = await addAppToGroup(group.did)
      if (r?.ok) pushToast(groupDoneWords('app', { name: group.name || group.handle }), 'success')
      // Add again that comes back stuck or refused says so beside it, and keeps its focus
      // while it is still there: a refusal that changes the group ('forbidden' turns
      // canAdd off, 'deactivated' or 'unknown-host' closes the page) takes the button
      // away, and then focus waits on the page rather than on nothing.
      if (again && !r?.ok) {
        setTried(r?.stuck ? 'stuck' : r?.offline ? 'offline' : r?.refused || 'error')
        requestAnimationFrame(() => {
          if (!againRef.current?.isConnected) document.getElementById('main')?.focus({ preventScroll: true })
        })
      }
      // Added, stuck or refused, the button goes with what it offered: focus waits on the page.
      else if (r?.ok || r?.stuck || r?.refused) document.getElementById('main')?.focus({ preventScroll: true })
    } finally {
      setBusy(false)
    }
  }
  const askAgain = async () => {
    if (asking) return
    setAsking(true)
    try {
      await refreshHostedGroup(group.uri)
    } finally {
      setAsking(false)
    }
  }
  let body
  if (part === 'waiting') {
    body = (
      <Loading label="Loading the group">
        <SkeletonText lines={2} />
      </Loading>
    )
  } else if (part === 'unreached') {
    body = (
      <ReadFailed onRetry={askAgain} busy={asking} offline="The group’s host needs a connection." className={s.line}>
        Couldn’t reach the group’s host.
      </ReadFailed>
    )
  } else if (part === 'stuck') {
    // Adding it didn't finish: try once more (the host may have caught up),
    // where you may add it; else who can sort it out, on the group's site.
    const again = group.canAdd ? (tried === 'stuck' ? 'It still didn’t finish.' : tried ? addAppRefusedWords(tried) : '') : ''
    body = (
      <>
        <p className={s.line}>{words?.line}</p>
        {group.canAdd && (
          <div className={s.blockAction}>
            <Button
              ref={againRef}
              variant="secondary"
              size="sm"
              onClick={() => add({ again: true })}
              busy={busy}
              busyLabel="Adding"
              aria-disabled={offline || undefined}
              aria-describedby={offline || again ? againId : undefined}
            >
              {`Add ${APP_NAME} again`}
            </Button>
            <p id={againId} className={[s.line, g.netLine].join(' ')} role="status">
              {offline ? 'Adding it needs a connection.' : again}
            </p>
          </div>
        )}
        {site && <div className={s.blockAction}>{site}</div>}
      </>
    )
  } else if (part === 'off') {
    body = <p className={s.line}>Groups on other servers aren’t available on this account.</p>
  } else if (words?.action) {
    body = (
      <>
        <p className={s.line}>{words.line}</p>
        <div className={s.blockAction}>
          <Button
            size="sm"
            onClick={() => add()}
            busy={busy}
            busyLabel="Adding"
            aria-disabled={offline || undefined}
            aria-describedby={offline ? netId : undefined}
            icon={<Icons.plus size={18} />}
          >
            {words.action}
          </Button>
          <p id={netId} className={[s.line, g.netLine].join(' ')} role="status">
            {offline ? 'Adding it needs a connection.' : ''}
          </p>
        </div>
      </>
    )
  } else {
    body = (
      <>
        <p className={s.line}>{words?.line}</p>
        {site && <div className={s.blockAction}>{site}</div>}
      </>
    )
  }
  return (
    <Block title="Challenges" desk={desk}>
      {body}
    </Block>
  )
}

function MemberRow({ m, p, you, authority, removable, offline, netId, onRemove }) {
  const name = you ? 'You' : m.name || personName(p)
  const handle = m.handle || p?.handle || ''
  return (
    <ListRow
      title={name}
      subtitle={!you && (m.name || p?.displayName) && handle ? `@${handle}` : undefined}
      leading={you ? <Avatar initials="You" tone="ink" size={36} /> : <Avatar name={m.name || p?.displayName || handle || '?'} src={p?.avatar || undefined} size={36} />}
      value={memberRoleWords(m, { authority }) || undefined}
      href={you ? undefined : profilePath(m.did)}
      linkAs={Link}
      trailing={
        removable ? (
          <Button
            variant="text"
            size="sm"
            onClick={() => (offline ? pushToast(NEEDS_NET, 'info') : onRemove({ did: m.did, name }))}
            aria-disabled={offline || undefined}
            aria-describedby={offline ? netId : undefined}
            aria-label={`Remove ${name} from the group`}
          >
            Remove
          </Button>
        ) : undefined
      }
    />
  )
}

function MembersBlock({ group, owner, authority, myDid, online, loaded, onAdd, onRemove, onRetry, desk }) {
  const hosted = group.kind === 'hosted'
  // Who was found when the read came back in part: the list, then that someone may be missing (rule 9).
  const sp = useSpaces()
  const partial = !!sp.membersPartialBySpace?.[group.uri]
  const reading = sp.membersStateBySpace?.[group.uri] === 'loading'
  const { joined, pending } = splitMembers(group.memberList || [], hosted ? null : authority)
  // A group host's roster carries names; anyone else's come from Bluesky.
  const dids = (group.memberList || []).filter((m) => !m.name || !hosted).map((m) => m.did)
  const people = useProfiles(dids)
  // By DID, never by place: a list that shifts (someone removed) keeps each name on its row.
  const byDid = useMemo(() => profilesByDid(people), [people])
  // Offline the owner's buttons stay in reach and point at the line that says why.
  const netId = useId()
  const offline = online === false
  const row = (m) => (
    <MemberRow
      key={m.did}
      m={m}
      p={byDid.get(m.did)}
      you={m.did === myDid}
      authority={hosted ? null : authority}
      removable={owner && m.did !== myDid}
      offline={offline}
      netId={netId}
      onRemove={onRemove}
    />
  )
  let body
  if (!group.memberList) {
    body = !loaded ? (
      <Loading label="Loading the members">
        <SkeletonText lines={2} />
      </Loading>
    ) : (
      <ReadFailed onRetry={onRetry} offline="The members need a connection." className={s.line}>
        Couldn’t load the members.
      </ReadFailed>
    )
  } else {
    body = (
      <>
        <List label="Members">{joined.map(row)}</List>
        {partial && (
          <ReadFailed onRetry={onRetry} busy={reading} offline="Someone may be missing. Loading the rest needs a connection." className={s.line}>
            {partialMembersWords()}
          </ReadFailed>
        )}
        {owner && pending.length > 0 && (
          <>
            <h3 className={g.subhead}>{ADDED_NOT_JOINED}</h3>
            <List label={ADDED_NOT_JOINED}>{pending.map(row)}</List>
          </>
        )}
      </>
    )
  }
  return (
    <Block title="Members" desk={desk}>
      {body}
      {owner ? (
        <>
          <div className={s.blockAction}>
            <Button
              variant="secondary"
              size="sm"
              onClick={offline ? () => pushToast(NEEDS_NET, 'info') : onAdd}
              aria-disabled={offline || undefined}
              aria-describedby={offline ? netId : undefined}
              icon={<Icons.invite size={18} />}
            >
              Add people
            </Button>
            {pending.length > 0 && (
              <Button variant="secondary" size="sm" onClick={() => copyLink(inviteUrl(group.uri), 'Invite link')} icon={<Icons.share size={18} />}>
                Copy invite link
              </Button>
            )}
            <p id={netId} className={[s.line, g.netLine].join(' ')} role="status">
              {offline ? NEEDS_NET : ''}
            </p>
          </div>
          {pending.length > 0 && <p className={[s.line, g.after].join(' ')}>{SPACE_COPY.inviteSend}</p>}
        </>
      ) : !hosted ? (
        <p className={s.line}>Only the group’s owner can add or remove people.</p>
      ) : null}
    </Block>
  )
}

function AddSheet({ open, onClose, group, initial = null }) {
  const { online } = useSync()
  const netId = useId()
  const offline = online === false
  // People New group couldn't add, waiting here (location state `add`).
  const [people, setPeople] = useState(() => (Array.isArray(initial) ? initial.filter((p) => p?.did) : []))
  const [busy, setBusy] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const searchRef = useRef(null)
  const exclude = (group.memberList || []).map((m) => m.did)
  const send = async () => {
    if (busy || !people.length) return
    if (offline) {
      pushToast('Adding people needs a connection.', 'info')
      return
    }
    setBusy(true)
    try {
      let added = 0
      for (const p of people) if (await addMember(group.uri, p.did)) added++
      if (added) pushToast(groupDoneWords('added', { name: group.name, count: added, who: personName(people[0]) }))
      setPeople([])
      onClose?.()
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={() => {
        setPeople([])
        onClose?.()
      }}
      title={`Add people to ${group.name || 'the group'}`}
      description={SPACE_COPY.inviteSend}
      initialFocus={touch ? undefined : searchRef}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          {/* Offline it stays in reach and the line under the picker says why (architecture rule 8). */}
          <Button
            full
            onClick={send}
            busy={busy}
            busyLabel="Adding"
            disabled={!people.length}
            aria-disabled={(offline && people.length > 0) || undefined}
            aria-describedby={offline && people.length > 0 ? netId : undefined}
          >
            Add them
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <PeoplePicker value={people} onChange={setPeople} label="Who to add" verb="Add" exclude={exclude} inputRef={searchRef} />
        {offline && people.length > 0 && (
          <p id={netId} className={s.line}>
            Adding people needs a connection.
          </p>
        )}
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
          {SPACE_COPY.ownGroupLead}
        </PrivacyNote>
      </div>
    </ResponsiveSheet>
  )
}

/** Name a group of yours that has none (New group stopped before writing it). */
function NameSheet({ open, onClose, uri, initial = '' }) {
  const { online } = useSync()
  const netId = useId()
  const [value, setValue] = useState(initial)
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const fieldRef = useRef(null)
  const clean = value.trim()
  const save = async (e) => {
    e?.preventDefault?.()
    if (busy) return
    if (!clean) {
      setTried(true)
      fieldRef.current?.focus()
      return
    }
    if (!online) {
      pushToast('Naming it needs a connection.', 'info')
      return
    }
    setBusy(true)
    try {
      if (await nameGroup(uri, { name: clean.slice(0, GROUP_NAME_MAX) })) {
        pushToast(`It’s called ${clean} now.`)
        onClose?.()
      }
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Name the group"
      initialFocus={touch ? undefined : fieldRef}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={save} busy={busy} busyLabel="Saving" aria-disabled={!online || undefined} aria-describedby={!online ? netId : undefined}>
            Save the name
          </Button>
        </>
      }
    >
      <form className={s.sheetBody} onSubmit={save} noValidate>
        <Field
          ref={fieldRef}
          label="Name"
          value={value}
          maxLength={GROUP_NAME_MAX}
          autoComplete="off"
          error={tried && !clean ? 'Give the group a name.' : undefined}
          onChange={(e) => setValue(e.target.value)}
        />
        {!online && (
          <p id={netId} className={s.line}>
            Naming it needs a connection.
          </p>
        )}
      </form>
    </ResponsiveSheet>
  )
}

/**
 * A page that is one state: the header and what goes in the body. One page
 * turning into another (loading into refused) says the new one politely:
 * `announce`, in a status whose words arrive just after it mounts, so a
 * screen reader hears them once (as ReadFailed does).
 */
function StatePage({ title, kicker, back, announce = '', children }) {
  const titleId = useId()
  const [said, setSaid] = useState('')
  useEffect(() => {
    const t = setTimeout(() => setSaid(announce), 60)
    return () => clearTimeout(t)
  }, [announce])
  return (
    <Screen name="groups" labelledBy={titleId}>
      <ScreenHeader back={back} kicker={kicker} title={title} titleId={titleId} />
      <ScreenBody className={s.body}>
        <p className="sr" role="status">
          {said}
        </p>
        <div className={g.state}>{children}</div>
      </ScreenBody>
    </Screen>
  )
}

/** A group link that isn't one of yours: its address, what opening it tells whom, then Open it or Back. */
function ConfirmPage({ uri, back, onOpen }) {
  const kind = groupKindOf(uri)
  const authority = parseSpaceUri(uri)?.authority || null
  const [profile] = useProfiles(authority ? [authority] : [])
  const { online } = useSync()
  const offline = online === false
  const netId = useId()
  const [busy, setBusy] = useState(false)
  const words = openGroupWords(kind, { handle: profile?.handle || null, did: authority })
  const open = async () => {
    if (busy) return
    if (offline) {
      pushToast('Opening it needs a connection.', 'info')
      return
    }
    setBusy(true)
    try {
      await onOpen()
    } finally {
      setBusy(false)
    }
  }
  return (
    <StatePage title={words.title} back={back} announce={words.title}>
      <Card pad="list">
        <List label="The group">
          <ListRow title={words.address.title} subtitle={words.address.subtitle || undefined} leading={<RowIcon tone="neutral" icon={<Icons.lock size={18} />} />} />
        </List>
      </Card>
      <p className={g.lede}>{words.line}</p>
      <div className={g.actions}>
        <Button variant="secondary" href={back.href} linkAs={back.linkAs} onClick={back.onClick}>
          Back
        </Button>
        <Button onClick={open} busy={busy} busyLabel="Opening" aria-disabled={offline || undefined} aria-describedby={offline ? netId : undefined}>
          {words.open}
        </Button>
      </div>
      <p id={netId} className={g.netLine} role="status">
        {offline ? 'Opening it needs a connection.' : ''}
      </p>
    </StatePage>
  )
}

/**
 * A group that can't be shown: why, in its code's words, and, in a group
 * closed to you where the store holds what you wrote, Delete what I wrote.
 */
function RefusedPage({ uri, code, group, back }) {
  const sp = useSpaces()
  const { online } = useSync()
  const store = useTrackers()
  const [asking, setAsking] = useState(false)
  const [busy, setBusy] = useState(false)
  const [checking, setChecking] = useState(false)
  const [checkedAgain, setCheckedAgain] = useState(false)
  const netId = useId()
  const offline = online === false
  // A group host's group where this sign-in doesn't reach group hosts.
  const hostedOff = groupKindOf(uri) === 'hosted' && !sp.capabilities?.groups
  const words = groupRefusedPage(code, spaceGate(sp, { online }), { hostedOff })
  // The spaces check had no answer: not a no, so Check again (as New group's).
  const recheck = async () => {
    if (checking) return
    setChecking(true)
    try {
      const r = await refreshSpaces({ force: true }).catch(() => null)
      setCheckedAgain(!r?.answered)
    } finally {
      setChecking(false)
    }
  }
  const name = group?.name || group?.handle || ''
  const mine = myRecordsIn(uri, store, spaceOf)
  // Cleared this session (spaceStore's `cleared`): the tracker store drops
  // those records as it hears of it; until then the page never offers to
  // delete again what is already gone (nothing new goes into a closed group).
  const holds = isClosedCode(code) && !sp.cleared?.[uri] && mine.trackers + mine.entries + mine.other > 0
  const clearing = deleteMyDataWords(mine)
  const site = group?.kind === 'hosted' && code === 'closed-to-members' && group.url
  const clear = async () => {
    if (busy) return
    setBusy(true)
    try {
      if (await deleteMyData(uri)) {
        pushToast(groupDoneWords('cleared', { name }), 'success')
        setAsking(false)
      }
    } finally {
      setBusy(false)
    }
  }
  return (
    <StatePage title={words.title} kicker={name || (group ? groupKicker(group) : groupKindOf(uri) === 'own' ? groupKicker({ kind: 'own' }) : undefined)} back={back} announce={[words.title, words.line].filter(Boolean).join('. ')}>
      {words.line && <p className={g.lede}>{words.line}</p>}
      {words.recheck && (
        <>
          <div className={g.actions}>
            <Button variant="secondary" size="sm" onClick={recheck} busy={checking} busyLabel="Checking" disabled={offline}>
              Check again
            </Button>
          </div>
          <p className={g.netLine} role="status">
            {online && checkedAgain ? 'Still no answer. Try again in a moment.' : ''}
          </p>
        </>
      )}
      {(site || holds) && (
        <div className={g.actions}>
          {site && (
            <Button variant="secondary" size="sm" href={group.url} target="_blank" rel="noopener noreferrer">
              Open the group’s site
            </Button>
          )}
          {holds && (
            <Button
              variant="secondary"
              size="sm"
              onClick={() => (offline ? pushToast('Deleting it needs a connection.', 'info') : setAsking(true))}
              aria-disabled={offline || undefined}
              aria-describedby={offline ? netId : undefined}
            >
              {clearing.button}
            </Button>
          )}
        </div>
      )}
      {holds && (
        <p id={netId} className={g.netLine} role="status">
          {offline ? 'Deleting it needs a connection.' : ''}
        </p>
      )}
      <ResponsiveSheet
        open={asking}
        onClose={() => setAsking(false)}
        title={name ? `Delete what you wrote in ${name}?` : 'Delete what you wrote in this group?'}
        description={clearing.description}
        footer={
          <>
            <Button variant="secondary" onClick={() => setAsking(false)}>
              Keep it
            </Button>
            <Button full onClick={clear} busy={busy} busyLabel="Deleting" aria-disabled={offline || undefined}>
              {clearing.button}
            </Button>
          </>
        }
      />
    </StatePage>
  )
}

export default function GroupPage({ uri }) {
  const back = useBack(GROUPS_PATH, 'Groups and challenges')
  const { session } = useAuth()
  const myDid = session?.did || null
  const now = useMinute()
  const state = useGroup(uri, now)
  const { group, status, refused, confirm, retry } = state
  const kind = groupKindOf(uri)

  if (status === 'loading') {
    return (
      <StatePage title={group?.name || groupWaitTitle(kind)} back={back}>
        <Loading label="Loading the group">
          <SkeletonText lines={3} />
        </Loading>
      </StatePage>
    )
  }
  if (status === 'confirm') return <ConfirmPage uri={uri} back={back} onOpen={confirm} />
  if (status === 'error') {
    return (
      <StatePage title="This group didn’t open" back={back}>
        <ReadFailed onRetry={retry} offline="Opening the group needs a connection.">
          Couldn’t open the group.
        </ReadFailed>
      </StatePage>
    )
  }
  if (status === 'refused' || !group) return <RefusedPage uri={uri} code={refused || 'not-member'} group={group} back={back} />
  return <GroupBody uri={uri} group={group} state={state} back={back} myDid={myDid} now={now} />
}

/** A group you can read: one of yours, one you were added to, or a group host's. */
function GroupBody({ uri, group, state, back, myDid, now }) {
  const titleId = useId()
  const navigate = useNavigate()
  const location = useLocation()
  // From a New group that stopped part way: who it didn't add, and the name.
  const [handoff] = useState(() => ({ add: Array.isArray(location.state?.add) ? location.state.add : [], name: String(location.state?.name || '') }))
  const phone = useIsMobile()
  const { online } = useSync()
  const sp = useSpaces()
  const writable = useWritableGroups()
  const { status, membersLoaded, join, joining, retry: readAgain } = state
  const delId = useId()
  const joinId = useId()
  const confirmNetId = useId()
  const offline = online === false
  const authority = parseSpaceUri(uri)?.authority || null
  const hosted = group.kind === 'hosted'
  const owner = group.kind === 'own' && !!group.mine
  const invitee = status === 'invitee'
  const { trackers, entriesByTracker, folders, status: storeStatus } = useTrackers()
  const [adding, setAdding] = useState(() => owner && handoff.add.length > 0)
  const [naming, setNaming] = useState(false)
  const [confirm, setConfirm] = useState(null) // { kind: 'remove', did, name } | { kind: 'delete' }
  const [busy, setBusy] = useState(false)
  const desk = !phone

  // A group on a group host: what its host said of it, where its challenges would be.
  let hostedPart = null
  if (hosted) {
    if (!group.known) hostedPart = sp.hosted?.status === 'off' ? 'off' : membersLoaded ? 'unreached' : 'waiting'
    else if (group.stuck) hostedPart = 'stuck'
    else if (!group.added) hostedPart = 'not-added'
    else hostedPart = 'added'
  }
  const canStart = status === 'ready' && writable.some((w) => w.uri === uri)

  // The owner's descriptor folder is in their own repo in the space, so the
  // store holds it: its name stands in until the label read lands, and no
  // descriptor at all means the group never got its name.
  const descriptor = owner ? (folders || []).find((f) => spaceOf(f) === uri && f.value?.name) : null
  const name = group.name || descriptor?.value?.name || (hosted ? group.handle || 'A group' : 'A private group')
  const unnamed = owner && !group.name && !descriptor && storeStatus === 'ready'
  // What deleting it takes: your trackers in it and their entries.
  const mineInIt = trackersInSpace(trackers, uri, spaceOf).map((t) => ({ name: t.value?.name, entries: (entriesByTracker?.[t.uri] || []).length }))
  const deleting = deleteGroupWords({ trackers: mineInIt })
  const confirmNeedsNet = confirm?.kind === 'delete' ? 'Deleting the group needs a connection.' : 'Removing them needs a connection.'
  const doConfirm = async () => {
    if (busy || !confirm) return
    if (offline) {
      pushToast(confirmNeedsNet, 'info')
      return
    }
    setBusy(true)
    try {
      if (confirm.kind === 'remove') {
        if (await removeMember(uri, confirm.did)) pushToast(`${confirm.name} is out of ${name}.`)
        setConfirm(null)
      } else if (confirm.kind === 'delete') {
        if (await deleteGroup(uri)) {
          pushToast(`${name} is deleted.`)
          setConfirm(null)
          navigate(GROUPS_PATH, { replace: true, state: keepVisit(location) })
        }
      }
    } finally {
      setBusy(false)
    }
  }
  const doJoin = async () => {
    // spaceStore#joinGroup says offline and failures itself.
    const r = await join()
    if (r?.ok) {
      pushToast(groupDoneWords('joined', { name }), 'success')
      // Its members again: you are one of them now.
      readAgain()
      // Join goes with the line over it: focus waits on the page, not the document.
      document.getElementById('main')?.focus({ preventScroll: true })
    }
  }

  const welcome = invitee ? (
    <Card pad="md" className={g.invite}>
      <p className={g.inviteLine}>{inviteeWords(name)}</p>
      <div className={g.actions}>
        <Button onClick={doJoin} busy={joining} busyLabel="Joining" aria-disabled={offline || undefined} aria-describedby={offline ? joinId : undefined}>
          Join
        </Button>
      </div>
      <p id={joinId} className={g.netLine} role="status">
        {offline ? 'Joining needs a connection.' : ''}
      </p>
    </Card>
  ) : null
  const challenges =
    hostedPart && hostedPart !== 'added' ? (
      <HostedBlock group={group} part={hostedPart} desk={desk} online={online} />
    ) : (
      <ChallengesBlock group={group} now={now} canStart={canStart} desk={desk} myDid={myDid} onRetry={readAgain} />
    )
  // A group host's group it hasn't answered for: the block above says so, and there is no roster to show.
  const members = hostedPart === 'waiting' || hostedPart === 'unreached' || hostedPart === 'off' ? null : (
    <MembersBlock
      group={group}
      owner={owner}
      authority={authority}
      myDid={myDid}
      online={online}
      loaded={membersLoaded}
      onAdd={() => setAdding(true)}
      onRemove={(m) => setConfirm({ kind: 'remove', ...m })}
      onRetry={readAgain}
      desk={desk}
    />
  )
  // The group's site, where its admins run it (unless the block above already offers it).
  const siteShown = hostedPart === 'stuck' || (hostedPart === 'not-added' && !group.canAdd)
  const site =
    hosted && group.url && !siteShown ? (
      <div className={g.siteRow}>
        <Button variant="secondary" size="sm" href={group.url} target="_blank" rel="noopener noreferrer">
          Open the group’s site
        </Button>
      </div>
    ) : null
  const note = (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.spaceNote}>
      {groupPrivacyLead(group)}
    </PrivacyNote>
  )
  // Offline it stays in reach and the line beside it says why (architecture rule 8).
  const del = owner ? (
    <div className={g.deleteBlock}>
      <Button
        variant="secondary"
        size={phone ? 'lg' : 'md'}
        full={phone}
        onClick={() => (offline ? pushToast('Deleting the group needs a connection.', 'info') : setConfirm({ kind: 'delete' }))}
        aria-disabled={offline || undefined}
        aria-describedby={offline ? delId : undefined}
        icon={<Icons.close size={18} />}
      >
        Delete the group
      </Button>
      <p id={delId} className={g.netLine} role="status">
        {offline ? 'Deleting the group needs a connection.' : ''}
      </p>
    </div>
  ) : null

  return (
    <Screen name="groups" labelledBy={titleId}>
      <ScreenHeader
        back={back}
        backActions={
          unnamed ? (
            <Button
              variant="secondary"
              size="sm"
              onClick={() => (offline ? pushToast('Naming it needs a connection.', 'info') : setNaming(true))}
              aria-disabled={offline || undefined}
              aria-label={offline ? 'Name it (needs a connection)' : undefined}
            >
              Name it
            </Button>
          ) : undefined
        }
        kicker={groupKicker(group, shownMemberCount(group.members, { partial: !!sp.membersPartialBySpace?.[uri] }))}
        title={name}
        titleId={titleId}
      />
      <ScreenBody className={s.body}>
        <PageColumns>
          <MainColumn className={s.main}>
            {welcome}
            {challenges}
            {members}
            {phone && site}
            {phone && note}
            {phone && del && <div className={s.groupDelete}>{del}</div>}
          </MainColumn>
          {desk && (
            <Rail label="About this group" className={s.rail}>
              <Card pad="md" className={s.startCard}>
                {site}
                {note}
                {del}
              </Card>
            </Rail>
          )}
        </PageColumns>
      </ScreenBody>
      {owner && <AddSheet open={adding} onClose={() => setAdding(false)} group={{ ...group, name: group.name || descriptor?.value?.name || '' }} initial={handoff.add} />}
      {unnamed && <NameSheet open={naming} onClose={() => setNaming(false)} uri={uri} initial={handoff.name} />}
      {owner && (
        <ResponsiveSheet
          open={!!confirm}
          onClose={() => setConfirm(null)}
          title={confirm?.kind === 'delete' ? `Delete ${name}?` : `Remove ${confirm?.name || 'them'} from ${name}?`}
          description={confirm?.kind === 'delete' ? deleting.description : 'They can’t open the group any more. What their apps have already synced can’t be recalled.'}
          footer={
            <>
              <Button variant="secondary" onClick={() => setConfirm(null)}>
                {confirm?.kind === 'delete' ? 'Keep it' : 'Keep them'}
              </Button>
              <Button
                full
                onClick={doConfirm}
                busy={busy}
                busyLabel={confirm?.kind === 'delete' ? 'Deleting' : 'Removing'}
                aria-disabled={offline || undefined}
                aria-describedby={offline ? confirmNetId : undefined}
              >
                {confirm?.kind === 'delete' ? deleting.button : 'Remove'}
              </Button>
            </>
          }
        >
          {offline && (
            <p id={confirmNetId} className={s.line}>
              {confirmNeedsNet}
            </p>
          )}
        </ResponsiveSheet>
      )}
    </Screen>
  )
}

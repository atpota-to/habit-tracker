// A private group's page (plan P6.10; not drawn: built from D12's rows), at
// /friends/groups?group=<space uri>, opened from its row on Groups and
// challenges (every group row leads somewhere, as D12's chevrons say).
//
//   - Challenges: every challenge in the group, read across its members
//     (useGroups#useGroup), each opening its page, with its standings
//     assembled from the members' repos (useGroups#useGroupBoard: your place
//     in the row, ranked rows under it, ranks not names in the words) and
//     the group's combined total without a target (decision D-9, "103 km
//     together"); a member's row opens their tracker in the group (the space
//     case of RemoteTracker), else their profile. Running and upcoming ones
//     read their standings as the page opens; an ended one only when asked
//     (See how it ended), so a long-lived group doesn't read every old
//     league each time. The owner can start one in the group (New challenge
//     opens with the group chosen);
//   - Members: who is in it (spaceStore#loadMembers; a member who isn't the
//     owner may be refused the list, and the page says so). The owner adds
//     people (the people picker) and removes them (each person's three dots),
//     each with a confirm;
//   - a group of yours without a name (New group stopped before writing it)
//     gets Name it, with the name you typed ready (spaceStore#nameGroup);
//     coming from that New group, the people it didn't add wait in Add
//     people (location state { add, name });
//   - the owner deletes the group, after a confirm that names what goes with
//     it: your trackers in it and their entries (they can't come back), and
//     everything the others keep there; copies already synced can't be
//     recalled;
//   - the not-encrypted sentence, verbatim (decision D-8).
//
// Changing who is in it is NET (spaceStore toasts its own failures): offline
// Add people (aria-disabled) and each person's menu stay in reach, and a line
// beside them says why, as does a press (architecture rule 8). A read that failed says so with Try again, and
// "needs a connection" only while offline. Leaving a group you don't own has
// no call yet (atproto Spaces has no "leave"), so it isn't offered.
import { useId, useRef, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import {
  Avatar,
  Button,
  Card,
  Empty,
  Field,
  Icons,
  List,
  ListRow,
  Loading,
  MainColumn,
  Menu,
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
import { useNoTabBar } from '../../app/usePageFoot.js'
import { GROUPS_PATH, NEW_CHALLENGE_PATH, challengePath, profilePath, trackerPath, pageHere, useBack, useGoBack } from '../../app/nav.js'
import { spaceOf, useTrackers } from '../../state/trackerStore.js'
import { addMember, deleteGroup, nameGroup, removeMember } from '../../state/spaceStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useOnline } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useGroup, useGroupBoard } from '../../hooks/useGroups.js'
import { isTouchDevice } from '../../utils/device.js'
import { parseSpaceUri } from '../../utils/spaceUri.js'
import { boardFormat, boardRows, challengeColor, colorTrackerFor, memberWords, phaseOf, resultNotes } from '../../utils/groups.js'
import { GROUP_NAME_MAX, addedWords, boardLine, deleteGroupWords, groupPlace, trackersInSpace } from '../../utils/spacesView.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import ChallengeLine from './ChallengeLine.jsx'
import PeoplePicker from './PeoplePicker.jsx'
import ReadFailed from '../friends/ReadFailed.jsx'
import s from './Groups.module.css'
import g from './GroupPage.module.css'

const personName = (p) => p?.displayName || (p?.handle ? `@${p.handle}` : 'A member')
// A member's row opens their tracker in the group where the board knows it.
const memberHref = (did, r) => (r?.trackerUri ? trackerPath(r.trackerUri) : profilePath(did))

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
  const rows = boardRows(board.ranked, v, { hrefFor: memberHref, notes: ended && !board.partial ? resultNotes(board.ranked, v) : null })
  const place = groupPlace(board.ranked)
  // The viewer's unit for a measured challenge ("km", "mi"), else the template's words; none for one won on days, whose rows say theirs.
  const { unit } = boardFormat(v)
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
  } else if (!rows.length) {
    foot = board.error ? (
      <ReadFailed onRetry={board.retry} busy={board.loading} offline="Its standings need a connection.">
        Couldn’t load its standings.
      </ReadFailed>
    ) : (
      <p className={g.line}>Nobody in the group has joined it yet.</p>
    )
  } else {
    const shown = rows.length > 1 && counted
    const line = shown
      ? boardLine(board.ranked, v)
      : rows.length === 1
        ? rows[0].you
          ? ended && !board.partial
            ? 'Nobody else joined it.'
            : 'Only you so far. The standings show once someone else joins.'
          : ended && !board.partial
            ? 'One member joined it.'
            : 'One member has joined so far.'
        : 'Nobody has logged anything for it yet.'
    foot = (
      <>
        {shown && <Standings rows={rows} color={color} unit={unit || undefined} compact linkAs={Link} ariaLabel={`Standings, ${name}`} />}
        <p className={g.line}>{line}</p>
        {board.partial && <p className={g.line}>Some members’ servers didn’t answer, so someone may be missing.</p>}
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
          place ? (
            <>
              <strong>{place.strong}</strong> {place.rest}
            </>
          ) : undefined
        }
        chevron={!place}
        href={challengePath(challenge.uri)}
        linkAs={Link}
      />
      <div className={g.board}>{foot}</div>
    </li>
  )
}

export function ChallengesBlock({ group, now, owner, desk, myDid, onRetry }) {
  const { trackers, participations } = useTrackers()
  const list = group.challenges || []
  const start = owner ? (
    <Button variant="secondary" size="sm" href={NEW_CHALLENGE_PATH} linkAs={Link} state={{ group: group.uri }} icon={<Icons.plus size={18} />}>
      Start one in this group
    </Button>
  ) : null
  let body
  if (!list.length && group.challengesState === 'loading') {
    body = (
      <Loading label="Loading the group’s challenges">
        <SkeletonText lines={2} />
      </Loading>
    )
  } else if (!list.length) {
    body =
      group.challengesState === 'error' ? (
        <ReadFailed onRetry={onRetry} offline="Its challenges need a connection." className={s.line}>
          Couldn’t load its challenges.
        </ReadFailed>
      ) : (
        <p className={s.line}>Nothing running yet.</p>
      )
  } else {
    body = (
      <ul className={g.challenges} role="list" aria-label="The group’s challenges">
        {list.map((c) => (
          <GroupChallenge key={c.uri} challenge={c} myDid={myDid} now={now} trackers={trackers} participations={participations} />
        ))}
      </ul>
    )
  }
  const inner = (
    <>
      {body}
      {start && <div className={s.blockAction}>{start}</div>}
    </>
  )
  return desk ? (
    <Card title="Challenges" pad="list">
      {inner}
    </Card>
  ) : (
    <Section title="Challenges" className={s.section}>
      {inner}
    </Section>
  )
}

function MembersBlock({ group, owner, authority, myDid, online, loaded, onAdd, onRemove, onRetry, desk }) {
  const dids = (group.memberList || []).map((m) => m.did)
  const people = useProfiles(dids)
  // Offline Add people and each person's menu stay in reach and point at the line that says why.
  const netId = useId()
  const offline = online === false
  let body
  if (!group.memberList) {
    body = !loaded ? (
      <Loading label="Loading the members">
        <SkeletonText lines={2} />
      </Loading>
    ) : owner ? (
      <ReadFailed onRetry={onRetry} offline="The members need a connection." className={s.line}>
        Couldn’t load the members.
      </ReadFailed>
    ) : (
      <p className={s.line}>Only the group’s owner can see who’s in it.</p>
    )
  } else {
    body = (
      <List label="Members">
        {dids.map((did, i) => {
          const p = people[i] || { did }
          const you = did === myDid
          const name = you ? 'You' : personName(p)
          return (
            <ListRow
              key={did}
              title={name}
              subtitle={!you && p.displayName && p.handle ? `@${p.handle}` : undefined}
              leading={you ? <Avatar initials="You" tone="ink" size={36} /> : <Avatar name={p.displayName || p.handle || '?'} src={p.avatar || undefined} size={36} />}
              value={did === authority ? 'Owner' : undefined}
              href={you ? undefined : profilePath(did)}
              linkAs={Link}
              trailing={
                owner && !you ? (
                  <Menu
                    label={`More for ${name}`}
                    describedBy={offline ? netId : undefined}
                    items={[
                      {
                        label: 'Remove from group',
                        icon: <Icons.close size={18} />,
                        onSelect: () => (offline ? pushToast('Changing who’s in it needs a connection.', 'info') : onRemove({ did, name })),
                      },
                    ]}
                  />
                ) : undefined
              }
            />
          )
        })}
      </List>
    )
  }
  const inner = (
    <>
      {body}
      {owner ? (
        <div className={s.blockAction}>
          <Button
            variant="secondary"
            size="sm"
            onClick={offline ? () => pushToast('Changing who’s in it needs a connection.', 'info') : onAdd}
            aria-disabled={offline || undefined}
            aria-describedby={offline ? netId : undefined}
            icon={<Icons.invite size={18} />}
          >
            Add people
          </Button>
          <p id={netId} className={[s.line, g.netLine].join(' ')} role="status">
            {offline ? 'Changing who’s in it needs a connection.' : ''}
          </p>
        </div>
      ) : (
        <p className={s.line}>Only the group’s owner can add or remove people.</p>
      )}
    </>
  )
  return desk ? (
    <Card title="Members" pad="list">
      {inner}
    </Card>
  ) : (
    <Section title="Members" className={s.section}>
      {inner}
    </Section>
  )
}

function AddSheet({ open, onClose, group, initial = null }) {
  const online = useOnline()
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
      const added = []
      for (const p of people) if (await addMember(group.uri, p.did)) added.push(personName(p))
      if (added.length) pushToast(addedWords(added, group.name))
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
      description="They can open the group and everything in it, and join its challenges."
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
          Members can open the group and everything in it.
        </PrivacyNote>
      </div>
    </ResponsiveSheet>
  )
}

/** Name a group of yours that has none (New group stopped before writing it). */
function NameSheet({ open, onClose, uri, initial = '' }) {
  const online = useOnline()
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

export default function GroupPage({ uri }) {
  const titleId = useId()
  const back = useBack(GROUPS_PATH, 'Groups and challenges')
  const leave = useGoBack(GROUPS_PATH)
  const location = useLocation()
  // From a New group that stopped part way: who it didn't add, and the name.
  const [handoff] = useState(() => ({ add: Array.isArray(location.state?.add) ? location.state.add : [], name: String(location.state?.name || '') }))
  const phone = useIsMobile()
  // Further in than Groups, whose foot took the tab bar's place: no bar here.
  const tabbar = useNoTabBar()
  const now = useMinute()
  const { session } = useAuth()
  const myDid = session?.did || null
  const online = useOnline()
  const { group, status, membersLoaded, retry: readAgain } = useGroup(uri, now)
  const delId = useId()
  const confirmNetId = useId()
  const offline = online === false
  const authority = parseSpaceUri(uri)?.authority || null
  const owner = !!myDid && authority === myDid
  const { trackers, entriesByTracker, folders, status: storeStatus } = useTrackers()
  const [adding, setAdding] = useState(() => owner && handoff.add.length > 0)
  const [naming, setNaming] = useState(false)
  const [confirm, setConfirm] = useState(null) // { kind: 'remove', did, name } | { kind: 'delete' }
  const [busy, setBusy] = useState(false)
  const desk = !phone

  if (!group) {
    const waiting = status === 'idle' || status === 'checking'
    return (
      <Screen name="groups" labelledBy={titleId} data-tabbar={tabbar}>
        <ScreenHeader back={back} title={waiting ? 'A private group' : 'This group isn’t open to you'} titleId={titleId} />
        <ScreenBody className={s.body}>
          {waiting ? (
            <Loading label="Loading the group">
              <SkeletonText lines={3} />
            </Loading>
          ) : (
            <Empty
              icon={<Icons.people size={22} />}
              title="It isn’t one of your groups"
              live
              action={
                <Button variant="secondary" href={GROUPS_PATH} linkAs={Link}>
                  Groups and challenges
                </Button>
              }
            >
              It may have been deleted, or you were taken out of it.
            </Empty>
          )}
        </ScreenBody>
      </Screen>
    )
  }

  // The owner's descriptor folder is in their own repo in the space, so the
  // store holds it: its name stands in until the label read lands, and no
  // descriptor at all means the group never got its name.
  const descriptor = owner ? (folders || []).find((f) => spaceOf(f) === uri && f.value?.name) : null
  const name = group.name || descriptor?.value?.name || 'A private group'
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
        const here = pageHere()
        if (await deleteGroup(uri)) {
          pushToast(`${name} is deleted.`)
          setConfirm(null)
          if (here()) leave()
        }
      }
    } finally {
      setBusy(false)
    }
  }

  const challenges = <ChallengesBlock group={group} now={now} owner={owner} desk={desk} myDid={myDid} onRetry={readAgain} />
  const members = (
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
  const note = (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.spaceNote}>
      Only members can open a group.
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
    <Screen name="groups" labelledBy={titleId} data-tabbar={tabbar}>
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
        kicker={group.members ? `Private group · ${memberWords(group.members)}` : 'Private group'}
        title={name}
        titleId={titleId}
      />
      <ScreenBody className={s.body}>
        <PageColumns>
          <MainColumn className={s.main}>
            {challenges}
            {members}
            {phone && note}
            {phone && del && <div className={s.groupDelete}>{del}</div>}
          </MainColumn>
          {desk && (
            <Rail label="About this group" className={s.rail}>
              <Card pad="md" className={s.startCard}>
                {note}
                {del}
              </Card>
            </Rail>
          )}
        </PageColumns>
      </ScreenBody>
      <AddSheet open={adding} onClose={() => setAdding(false)} group={{ ...group, name: group.name || descriptor?.value?.name || '' }} initial={handoff.add} />
      {unnamed && <NameSheet open={naming} onClose={() => setNaming(false)} uri={uri} initial={handoff.name} />}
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
              data-final={confirm?.kind === 'delete' ? '' : undefined}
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
    </Screen>
  )
}

// A private group's page (plan P6.10; not drawn: built from D12's rows), at
// /friends/groups?group=<space uri>, opened from its row on Groups and
// challenges (every group row leads somewhere, as D12's chevrons say).
//
//   - Challenges: every challenge in the group, read across its members
//     (useGroups#useGroup), each opening its page; the owner can start one
//     in the group (New challenge opens with the group chosen);
//   - Members: who is in it (spaceStore#loadMembers; a member who isn't the
//     owner may be refused the list, and the page says so). The owner adds
//     people (the people picker) and removes them, each with a confirm;
//   - the owner deletes the group, after a confirm that says copies already
//     synced can't be recalled;
//   - the not-encrypted sentence, verbatim (decision D-8).
//
// Changing who is in it is NET (spaceStore toasts its own failures): offline
// the buttons are off and a line says why. Leaving a group you don't own has
// no call yet (atproto Spaces has no "leave"), so it isn't offered.
import { useId, useRef, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import {
  Avatar,
  Button,
  Card,
  Empty,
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
} from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { GROUPS_PATH, NEW_CHALLENGE_PATH, challengePath, profilePath, useBack } from '../../app/nav.js'
import { spaceOf, useTrackers } from '../../state/trackerStore.js'
import { addMember, deleteGroup, removeMember } from '../../state/spaceStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useGroup } from '../../hooks/useGroups.js'
import { isTouchDevice } from '../../utils/device.js'
import { parseSpaceUri } from '../../utils/spaceUri.js'
import { challengeColor, colorTrackerFor, memberWords, rowSubtitle } from '../../utils/groups.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import PeoplePicker from './PeoplePicker.jsx'
import s from './Groups.module.css'

const personName = (p) => p?.displayName || (p?.handle ? `@${p.handle}` : 'A member')

function ChallengesBlock({ group, now, owner, desk }) {
  const { trackers } = useTrackers()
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
    body = (
      <p className={s.line}>
        {group.challengesState === 'error' ? 'Its challenges couldn’t be read just now. They need a connection.' : 'Nothing running yet.'}
      </p>
    )
  } else {
    body = (
      <List label="The group’s challenges">
        {list.map((c) => (
          <ListRow
            key={c.uri}
            title={c.value?.name || 'Challenge'}
            subtitle={<span className={s.oneLine}>{rowSubtitle(c.value, now)}</span>}
            leading={<RowIcon color={challengeColor(c, colorTrackerFor(c, null, trackers, spaceOf))} icon={<ChallengeIcon challenge={c} />} />}
            href={challengePath(c.uri)}
            linkAs={Link}
          />
        ))}
      </List>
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

function MembersBlock({ group, owner, authority, myDid, online, loaded, onAdd, onRemove, desk }) {
  const dids = (group.memberList || []).map((m) => m.did)
  const people = useProfiles(dids)
  let body
  if (!group.memberList) {
    body = !loaded ? (
      <Loading label="Loading the members">
        <SkeletonText lines={2} />
      </Loading>
    ) : (
      <p className={s.line}>{owner ? 'The members couldn’t be read just now. They need a connection.' : 'Only the group’s owner can see who’s in it.'}</p>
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
                  <Button variant="text" size="sm" onClick={() => onRemove({ did, name })} disabled={!online} aria-label={`Remove ${name} from the group`}>
                    Remove
                  </Button>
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
          <Button variant="secondary" size="sm" onClick={onAdd} disabled={!online} icon={<Icons.invite size={18} />}>
            Add people
          </Button>
          {!online && <p className={s.line}>Changing who’s in it needs a connection.</p>}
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

function AddSheet({ open, onClose, group }) {
  const { online } = useSync()
  const [people, setPeople] = useState([])
  const [busy, setBusy] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const searchRef = useRef(null)
  const exclude = (group.memberList || []).map((m) => m.did)
  const send = async () => {
    if (busy || !people.length) return
    setBusy(true)
    try {
      let added = 0
      for (const p of people) if (await addMember(group.uri, p.did)) added++
      if (added) pushToast(`${added === 1 ? `${personName(people[0])} is` : `${added} people are`} in ${group.name || 'the group'} now.`)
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
          <Button full onClick={send} busy={busy} busyLabel="Adding" disabled={!people.length || !online}>
            Add them
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <PeoplePicker value={people} onChange={setPeople} label="Who to add" verb="Add" exclude={exclude} inputRef={searchRef} />
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
          Members can open the group and everything in it.
        </PrivacyNote>
      </div>
    </ResponsiveSheet>
  )
}

export default function GroupPage({ uri }) {
  const titleId = useId()
  const back = useBack(GROUPS_PATH, 'Groups and challenges')
  const navigate = useNavigate()
  const phone = useIsMobile()
  const now = useMinute()
  const { session } = useAuth()
  const myDid = session?.did || null
  const { online } = useSync()
  const { group, status, membersLoaded } = useGroup(uri, now)
  const authority = parseSpaceUri(uri)?.authority || null
  const owner = !!myDid && authority === myDid
  const [adding, setAdding] = useState(false)
  const [confirm, setConfirm] = useState(null) // { kind: 'remove', did, name } | { kind: 'delete' }
  const [busy, setBusy] = useState(false)
  const desk = !phone

  if (!group) {
    const waiting = status === 'idle' || status === 'checking'
    return (
      <Screen name="groups" labelledBy={titleId}>
        <ScreenHeader back={back} title={waiting ? 'A private group' : 'This group isn’t open to you'} titleId={titleId} />
        <ScreenBody className={s.body}>
          {waiting ? (
            <Loading label="Loading the group">
              <SkeletonText lines={3} />
            </Loading>
          ) : (
            <Empty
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

  const name = group.name || 'A private group'
  const doConfirm = async () => {
    if (busy || !confirm) return
    setBusy(true)
    try {
      if (confirm.kind === 'remove') {
        if (await removeMember(uri, confirm.did)) pushToast(`${confirm.name} is out of ${name}.`)
        setConfirm(null)
      } else if (confirm.kind === 'delete') {
        if (await deleteGroup(uri)) {
          pushToast(`${name} is deleted.`)
          setConfirm(null)
          navigate(GROUPS_PATH, { replace: true })
        }
      }
    } finally {
      setBusy(false)
    }
  }

  const challenges = <ChallengesBlock group={group} now={now} owner={owner} desk={desk} />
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
      desk={desk}
    />
  )
  const note = (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.spaceNote}>
      Only members can open a group.
    </PrivacyNote>
  )
  const del = owner ? (
    <Button variant="secondary" size={phone ? 'lg' : 'md'} full={phone} onClick={() => setConfirm({ kind: 'delete' })} disabled={!online} icon={<Icons.close size={18} />}>
      Delete the group
    </Button>
  ) : null

  return (
    <Screen name="groups" labelledBy={titleId}>
      <ScreenHeader back={back} kicker={group.members ? `Private group · ${memberWords(group.members)}` : 'Private group'} title={name} titleId={titleId} />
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
      <AddSheet open={adding} onClose={() => setAdding(false)} group={group} />
      <ResponsiveSheet
        open={!!confirm}
        onClose={() => setConfirm(null)}
        title={confirm?.kind === 'delete' ? `Delete ${name}?` : `Remove ${confirm?.name || 'them'} from ${name}?`}
        description={
          confirm?.kind === 'delete'
            ? 'Everyone loses access to it and its challenges. What their apps have already synced can’t be recalled.'
            : 'They can’t open the group any more. What their apps have already synced can’t be recalled.'
        }
        footer={
          <>
            <Button variant="secondary" onClick={() => setConfirm(null)}>
              {confirm?.kind === 'delete' ? 'Keep it' : 'Keep them'}
            </Button>
            <Button full onClick={doConfirm} busy={busy} busyLabel={confirm?.kind === 'delete' ? 'Deleting' : 'Removing'} disabled={!online}>
              {confirm?.kind === 'delete' ? 'Delete' : 'Remove'}
            </Button>
          </>
        }
      />
    </Screen>
  )
}

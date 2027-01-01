// Groups and challenges' "Groups" (docs/GROUPS.md): your Atmosphere Groups,
// each a row opening its page (AtGroupPage.jsx), and the invites waiting in
// your inbox, each opening the group that sent it. The section's action makes
// a group (New group asks which kind); Join a group opens one by its handle.
// Shown only where groups work (state/groupStore.js: the backend has them on
// and the account's server serves spaces).
//
// Under it, Find a group: groups that published a declaration for anyone to
// find (the AppView's index, sql/030), each with its name and about read from
// its own meta space. Only once that list came back with groups in it: it is
// a way in, never a claim that there are none (the AppView may be dark).
import { useEffect, useRef, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { Avatar, Button, Card, Field, List, ListRow, Loading, ResponsiveSheet, Section, SkeletonText } from '../../ui'
import { NEW_GROUP_PATH, groupPagePath } from '../../app/nav.js'
import { loadDiscover, loadMemberCounts, refreshGroups, rereadGroups, useGroupStore } from '../../state/groupStore.js'
import { useAtGroups, useFindGroups, useGroupAvatar } from '../../hooks/useAtGroups.js'
import { isTouchDevice } from '../../utils/device.js'
import { FOUND_SHOWN, cleanGroupRef, groupName, isGroupRef } from '../../utils/atgroups.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import s from './Groups.module.css'

function GroupRow({ row }) {
  const avatar = useGroupAvatar(row.did, row.avatar)
  const name = row.name || 'A group'
  return (
    <ListRow
      title={name}
      subtitle={row.line || undefined}
      leading={<Avatar name={name.replace(/^@/, '')} src={avatar || undefined} size={40} />}
      href={groupPagePath(row.handle || row.did)}
      linkAs={Link}
    />
  )
}

function InviteRow({ invite }) {
  const st = useGroupStore()
  const e = st.groups[invite.group]
  const avatar = useGroupAvatar(invite.group, e?.profile?.about?.avatar)
  const name = groupName(e?.profile, e?.handle)
  return (
    <ListRow
      title={name}
      subtitle={invite.message ? `Invited you: ${invite.message}` : 'Invited you'}
      leading={<Avatar name={name.replace(/^@/, '')} src={avatar || undefined} size={40} />}
      href={groupPagePath(e?.handle || invite.group)}
      linkAs={Link}
    />
  )
}

function JoinByHandleSheet({ open, onClose }) {
  const navigate = useNavigate()
  const [value, setValue] = useState('')
  const [tried, setTried] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const ref = useRef(null)
  const clean = cleanGroupRef(value)
  const problem = !clean ? 'Type the group’s handle.' : !isGroupRef(clean) ? 'A handle looks like crew.groups.example.com.' : null
  const open_ = (e) => {
    e?.preventDefault?.()
    if (problem) {
      setTried(true)
      ref.current?.focus()
      return
    }
    onClose()
    setValue('')
    setTried(false)
    navigate(groupPagePath(clean))
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Join a group"
      description="Open a group by its handle, then join it there."
      initialFocus={touch ? undefined : ref}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={open_}>
            Open it
          </Button>
        </>
      }
    >
      <form className={s.sheetBody} onSubmit={open_} noValidate>
        <Field
          ref={ref}
          label="The group’s handle"
          value={value}
          autoComplete="off"
          autoCapitalize="none"
          spellCheck={false}
          inputMode="url"
          error={tried ? problem || undefined : undefined}
          onChange={(e) => setValue(e.target.value)}
        />
      </form>
    </ResponsiveSheet>
  )
}

function FindGroups({ desk }) {
  const { state, rows } = useFindGroups()
  if (state !== 'ready' || !rows.length) return null
  const list = (
    <List label="Groups to join">
      {rows.slice(0, FOUND_SHOWN).map((r) => (
        <GroupRow key={r.did} row={r} />
      ))}
    </List>
  )
  return desk ? (
    <Card title="Find a group" pad="list">
      {list}
    </Card>
  ) : (
    <Section title="Find a group" className={s.section}>
      {list}
    </Section>
  )
}

export default function AtGroupsSection({ desk }) {
  const st = useAtGroups()
  const [joining, setJoining] = useState(false)
  useEffect(() => {
    // The list is read at sign-in; opening Groups reads it again, so an
    // invite or a join from another app shows.
    if (st.status === 'ready') rereadGroups()
  }, []) // eslint-disable-line react-hooks/exhaustive-deps
  // How many are in each is asked of every member, so only here.
  useEffect(() => {
    if (st.status === 'ready') loadMemberCounts()
  }, [st.status, st.mine])
  const capable = st.capable
  useEffect(() => {
    if (capable) loadDiscover()
  }, [capable])
  if (!st.capable) return null

  // New group opens on "A group of its own" from here (?kind=own).
  const action = { label: 'New group', href: `${NEW_GROUP_PATH}?kind=own`, linkAs: Link }
  let body
  if (!st.rows.length && (st.status === 'waiting' || st.status === 'loading')) {
    body = (
      <Loading label="Loading your groups">
        <SkeletonText lines={2} />
      </Loading>
    )
  } else {
    body = (
      <>
        {st.invites.length > 0 && (
          <List label="Invites">
            {st.invites.map((i) => (
              <InviteRow key={i.uri} invite={i} />
            ))}
          </List>
        )}
        {st.rows.length > 0 ? (
          <List label="Your groups">
            {st.rows.map((r) => (
              <GroupRow key={r.did} row={r} />
            ))}
          </List>
        ) : st.status === 'error' ? (
          <ReadFailed onRetry={() => refreshGroups()} offline="Your groups need a connection." className={s.line}>
            Couldn’t load your groups.
          </ReadFailed>
        ) : (
          <p className={s.line}>No groups yet. Start one, or join one by its handle.</p>
        )}
        {!st.grant && <p className={s.line}>Sign out and back in to let this app take part in groups for you.</p>}
        <div className={s.blockAction}>
          <Button variant="secondary" size="sm" onClick={() => setJoining(true)}>
            Join a group
          </Button>
        </div>
      </>
    )
  }
  return (
    <>
      {desk ? (
        <Card title="Groups" pad="list" action={action}>
          {body}
        </Card>
      ) : (
        <Section title="Groups" action={action} className={s.section}>
          {body}
        </Section>
      )}
      <FindGroups desk={desk} />
      <JoinByHandleSheet open={joining} onClose={() => setJoining(false)} />
    </>
  )
}

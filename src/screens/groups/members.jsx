// The people in a group as rows, for its page (a few of them, over See all)
// and for the page of everyone in it (GroupMembers.jsx), with what whoever
// runs the group does to one of them: a row's three dots, and the sheets
// they open.
//
//   const members = useAtMembers({ … })         an Atmosphere Group's
//   const members = usePrivateMembers({ … })    a private group's
//     { list, menuFor(row), sheets }            (list: utils/groupMembers.js)
//   const { rows, named } = useMemberRows(list, myDid)
//   <MemberRows rows={rows} menuFor={members.menuFor} label="Members" />
//
// `named` is false until their names are in, so that nobody is drawn as
// "A member" for a moment. Changing who is in a group is NET (the stores toast
// their own failures): offline a row's menu stays in reach and says why
// (architecture rule 8).
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, Button, Checkbox, CheckboxList, Icons, List, ListRow, Loading, Menu, ResponsiveSheet, SkeletonRow } from '../../ui'
import { profilePath } from '../../app/nav.js'
import { removeFromGroup, setRoles } from '../../state/groupStore.js'
import { removeMember } from '../../state/spaceStore.js'
import { pushToast } from '../../state/toastStore.js'
import { MEMBER_ROLE } from '../../constants/groups.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useSteps } from '../../hooks/useSteps.js'
import { canChangeRoles, canRemove, roleName } from '../../utils/atgroups.js'
import { groupMembers, memberRow, privateMembers } from '../../utils/groupMembers.js'
import s from './Groups.module.css'
import a from './AtGroupPage.module.css'

export const WHO_NEEDS_NET = 'Changing who’s in it needs a connection.'
// As many row shapes as a screen shows while the names are on their way.
const SHAPES = 12

/* ---- the rows ---- */

export function useMemberRows(list, myDid) {
  const people = useProfiles(list.map((m) => m.did))
  const rows = useMemo(() => {
    const byDid = new Map(people.map((p) => [p.did, p]))
    return list.map((m) => memberRow(m, byDid.get(m.did), myDid))
  }, [list, people, myDid])
  return { rows, named: !list.length || people.length > 0 }
}

export function PeopleLoading({ count = 3, label = 'Loading the members' }) {
  return (
    <Loading label={label}>
      {Array.from({ length: Math.min(count, SHAPES) }, (_, i) => (
        <SkeletonRow key={i} />
      ))}
    </Loading>
  )
}

export function MemberRows({ rows, menuFor, describedBy, label, labelledBy }) {
  const [drawn, last] = useSteps(rows.length)
  return (
    <List label={label} labelledBy={labelledBy}>
      {rows.slice(0, drawn).map((r, i) => {
        const items = menuFor(r)
        return (
          <ListRow
            key={r.did}
            ref={i === drawn - 1 ? last : undefined}
            title={r.name}
            subtitle={r.sub || undefined}
            leading={r.you ? <Avatar initials="You" tone="ink" size={36} /> : <Avatar name={r.displayName || r.handle || '?'} src={r.avatar || undefined} size={36} />}
            value={r.owner ? 'Owner' : undefined}
            href={r.you ? undefined : profilePath(r.did)}
            linkAs={Link}
            trailing={items.length ? <Menu label={`More for ${r.name}`} describedBy={describedBy} items={items} /> : undefined}
          />
        )
      })}
    </List>
  )
}

/* ---- what can be done to one of them ---- */

const removeItem = (kind, onSelect, rest) => ({ label: `Remove from ${kind}`, icon: <Icons.close size={18} />, onSelect, ...rest })
// Nothing goes out offline: a press says why instead.
const online = (offline, fn) => () => (offline ? pushToast(WHO_NEEDS_NET, 'info') : fn())

/** An Atmosphere Group's: signed in as the group, whoever's roles allow it changes roles and puts people out. */
export function useAtMembers({ groupDid, name, roster, abilities, signedIn, offline }) {
  const list = useMemo(() => groupMembers(roster), [roster])
  const [roles, setRolesFor] = useState(null)
  const [out, setOut] = useState(null)
  const menuFor = (row) => {
    if (!signedIn || row.you) return []
    const mayRoles = abilities.assignRoles
    return [
      ...(mayRoles ? [{ label: 'Change roles', icon: <Icons.edit size={18} />, onSelect: online(offline, () => setRolesFor(row)) }] : []),
      ...(canRemove(abilities, row.member) ? [removeItem('group', online(offline, () => setOut(row)), { separated: mayRoles })] : []),
    ]
  }
  const sheets = (
    <>
      {roles && <RolesSheet target={roles} onClose={() => setRolesFor(null)} roster={roster} abilities={abilities} groupDid={groupDid} />}
      <RemoveSheet target={out} onClose={() => setOut(null)} group={name} offline={offline} kind="group" remove={(did) => removeFromGroup(groupDid, did)} />
    </>
  )
  return { list, menuFor, sheets }
}

/** A private group's: its owner takes people out. */
export function usePrivateMembers({ uri, name, memberList, authority, owner, offline }) {
  const list = useMemo(() => privateMembers(memberList, authority), [memberList, authority])
  const [out, setOut] = useState(null)
  const menuFor = (row) => (owner && !row.you ? [removeItem('circle', online(offline, () => setOut(row)))] : [])
  const sheets = <RemoveSheet target={out} onClose={() => setOut(null)} group={name} offline={offline} kind="circle" remove={(did) => removeMember(uri, did)} />
  return { list, menuFor, sheets }
}

function RemoveSheet({ target, onClose, kind, group, offline, remove }) {
  const netId = useId()
  const [busy, setBusy] = useState(false)
  // Whom it names while it goes, too.
  const named = useRef(null)
  if (target) named.current = target
  const who = named.current?.name || 'them'
  const confirm = async () => {
    if (busy || !target) return
    if (offline) return pushToast(WHO_NEEDS_NET, 'info')
    setBusy(true)
    try {
      if (await remove(target.did)) {
        pushToast(`${target.name} is out of ${group}.`)
        onClose()
      }
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={!!target}
      onClose={onClose}
      title={`Remove ${who} from ${group}?`}
      description={`They can’t open the ${kind} any more. What their apps have already synced can’t be recalled.`}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Keep them
          </Button>
          <Button full onClick={confirm} busy={busy} busyLabel="Removing" aria-disabled={offline || undefined} aria-describedby={offline ? netId : undefined}>
            Remove
          </Button>
        </>
      }
    >
      {offline && (
        <p id={netId} className={s.line}>
          {WHO_NEEDS_NET}
        </p>
      )}
    </ResponsiveSheet>
  )
}

function RolesSheet({ target, onClose, roster, abilities, groupDid }) {
  const [picked, setPicked] = useState(() => new Set(target?.member?.roles || []))
  const [busy, setBusy] = useState(false)
  useEffect(() => setPicked(new Set(target?.member?.roles || [])), [target])
  // They left, or were put out, with this open: there is nobody to give roles to.
  const gone = !!target && !(roster?.members || []).some((m) => m.did === target.member.did)
  useEffect(() => {
    if (gone) onClose()
  }, [gone]) // eslint-disable-line react-hooks/exhaustive-deps
  if (!target || gone) return null
  const roles = (roster?.roles || []).filter((r) => r.id !== MEMBER_ROLE)
  const from = target.member.roles
  const to = [MEMBER_ROLE, ...roles.filter((r) => picked.has(r.id)).map((r) => r.id)]
  const allowed = canChangeRoles(abilities.assignable, from, to)
  const may = (id) => abilities.assignable === '*' || (abilities.assignable || []).includes(id)
  const save = async () => {
    if (busy) return
    setBusy(true)
    try {
      if (await setRoles(groupDid, target.member.did, to, from)) {
        pushToast(`${target.name}’s roles are saved.`)
        onClose()
      }
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open
      onClose={onClose}
      title={`${target.name}’s roles`}
      description="Everyone in the group has the member role too."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={save} busy={busy} busyLabel="Saving" disabled={!allowed}>
            Save
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <CheckboxList legend="Roles" hideLegend>
          {roles.map((r) => (
            <Checkbox
              key={r.id}
              row
              label={roleName(r)}
              description={r.description || undefined}
              checked={picked.has(r.id)}
              disabled={!may(r.id)}
              onChange={(e) => {
                const next = new Set(picked)
                if (e.target.checked) next.add(r.id)
                else next.delete(r.id)
                setPicked(next)
              }}
            />
          ))}
        </CheckboxList>
        {roles.some((r) => !may(r.id)) && <p className={a.small}>Your roles let you give or take only some of these.</p>}
      </div>
    </ResponsiveSheet>
  )
}

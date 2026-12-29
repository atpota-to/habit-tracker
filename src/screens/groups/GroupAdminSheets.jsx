// Running an Atmosphere Group, as the group (docs/GROUPS.md): the sheets
// AtGroupPage's "Run the group" opens beyond details, join policy and
// invites. Each writes through this person's own group session, which the
// host narrowed to their roles; the host has the last word on every write,
// and a refusal says why in its words (utils/atgroups.js#groupErrorWords).
//
//   RoleListSheet    the group's roles, each opening its editor in place
//                    (name, about, new members get it, what it can do, which
//                    roles it can give), New role, Remove a role nobody has
//   RulesSheet       the rules in order, each opening its editor in place
//                    (title, what it means, Remove this rule), Add a rule,
//                    and Change the order, whose moves wait for one Save
//   VisibilitySheet  who can see its name and about (the meta space's publicRead)
//   TrackingSheet    which roles take part in its tracking (the tracker space's grants)
//   InvitesSentSheet the invites still out, each to take back (group-host's list)
//   DeleteGroupSheet ending the group, on its host
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { Avatar, Button, Checkbox, CheckboxList, ChoiceCard, ChoiceGroup, Field, IconButton, Icons, List, ListRow, Loading, ResponsiveSheet, SkeletonText, TextArea } from '../../ui'
import {
  deleteWholeGroup,
  loadDetail,
  loadInvitesSent,
  loadDeclared,
  loadPolicy,
  removeRole,
  removeRule,
  revokeInviteSent,
  saveRole,
  saveRule,
  setListed,
  setProfilePublic,
  setRuleOrder,
  setTrackingRoles,
} from '../../state/groupStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { isTouchDevice } from '../../utils/device.js'
import {
  ROLE_CAPABILITIES,
  canEditRole,
  capabilitiesOf,
  grantableCapabilities,
  metaSpaceOf,
  roleDeleteProblem,
  roleIdFrom,
  roleName,
  roleProblem,
  roleSummary,
  rolesTakingPart,
  ruleProblem,
  rulesInOrder,
} from '../../utils/atgroups.js'
import { moveIn } from '../../utils/checkinSetup.js'
import { MEMBER_ROLE } from '../../constants/groups.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import s from './Groups.module.css'
import a from './AtGroupPage.module.css'

const personName = (p) => p?.displayName || (p?.handle ? `@${p.handle}` : 'Someone')
const countOf = (n, one, many) => `${n} ${n === 1 ? one : many}`

// ---- roles ----

function RoleEditorSheet({ open, onClose, groupDid, roster, abilities, myDid, grantable, role, onDone, onCancel }) {
  const isNew = !role
  const held = useMemo(() => capabilitiesOf(role?.permissions || []), [role])
  const [draft, setDraft] = useState(() => ({
    displayName: role ? role.displayName || roleName(role) : '',
    description: role?.description || '',
    isDefault: !!role?.default,
    capabilities: held.ids,
    canAssign: role?.canAssign || [],
  }))
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(null)
  const nameRef = useRef(null)
  const may = new Set(grantableCapabilities(roster, myDid, grantable))
  const assignable = abilities.assignable
  const giveable = (roster?.roles || []).filter((r) => r.id !== role?.id && (assignable === '*' || (assignable || []).includes(r.id)))
  const problem = roleProblem(draft, roster, { isNew })
  const id = role?.id || roleIdFrom(draft.displayName)
  const deleteProblem = role ? roleDeleteProblem(roster, role.id) : null
  const toggle = (key, value, on) => setDraft((d) => ({ ...d, [key]: on ? [...new Set([...d[key], value])] : d[key].filter((x) => x !== value) }))

  const save = async () => {
    if (busy) return
    if (problem) {
      setTried(true)
      nameRef.current?.focus()
      return
    }
    setBusy('save')
    try {
      const ok = await saveRole(groupDid, id, { ...draft, other: held.other })
      if (ok) {
        pushToast(isNew ? `${draft.displayName.trim()} is a role now.` : `${draft.displayName.trim()} is saved.`)
        onDone()
      }
    } finally {
      setBusy(null)
    }
  }
  const remove = async () => {
    if (busy || deleteProblem) return
    setBusy('remove')
    try {
      if (await removeRole(groupDid, role.id)) {
        pushToast(`${roleName(role)} is gone.`)
        onDone()
      }
    } finally {
      setBusy(null)
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={isNew ? 'New role' : roleName(role)}
      footer={
        <>
          <Button variant="secondary" onClick={onCancel}>
            Back
          </Button>
          <Button full onClick={save} busy={busy === 'save'} busyLabel="Saving">
            {isNew ? 'Make the role' : 'Save'}
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <Field
          ref={nameRef}
          label="Name"
          value={draft.displayName}
          maxLength={64}
          autoComplete="off"
          hint={isNew && id ? `Its id: ${id}` : undefined}
          error={tried && problem?.field === 'name' ? problem.message : undefined}
          onChange={(e) => setDraft({ ...draft, displayName: e.target.value })}
        />
        <TextArea label="What it’s for (optional)" rows={2} maxLength={2000} value={draft.description} onChange={(e) => setDraft({ ...draft, description: e.target.value })} />
        <Checkbox label="New members get it" description="Given to everyone the group lets in." checked={draft.isDefault} onChange={(e) => setDraft({ ...draft, isDefault: e.target.checked })} />
        <CheckboxList legend="What it can do" hint="Only what your own roles let you give.">
          {ROLE_CAPABILITIES.map((c) => (
            <Checkbox
              key={c.id}
              row
              label={c.label}
              description={c.description}
              checked={draft.capabilities.includes(c.id)}
              disabled={!may.has(c.id)}
              onChange={(e) => toggle('capabilities', c.id, e.target.checked)}
            />
          ))}
        </CheckboxList>
        {held.other.length > 0 && <p className={a.small}>{held.other.length === 1 ? 'It has one more permission this app doesn’t name. It stays as it is.' : `It has ${held.other.length} more permissions this app doesn’t name. They stay as they are.`}</p>}
        {(assignable === '*' || giveable.length > 0) && (
          <CheckboxList legend="Which roles it can give" hint="Holders can give or take these, and remove people who have only these.">
            {assignable === '*' && (
              <Checkbox row label="Every role" description="Including roles made later." checked={draft.canAssign.includes('*')} onChange={(e) => toggle('canAssign', '*', e.target.checked)} />
            )}
            {!draft.canAssign.includes('*') &&
              giveable.map((r) => <Checkbox key={r.id} row label={roleName(r)} checked={draft.canAssign.includes(r.id)} onChange={(e) => toggle('canAssign', r.id, e.target.checked)} />)}
          </CheckboxList>
        )}
        {role && role.id !== MEMBER_ROLE && (
          <div className={a.manage}>
            <div>
              <Button variant="secondary" size="sm" onClick={remove} busy={busy === 'remove'} busyLabel="Removing" aria-disabled={!!deleteProblem || undefined} aria-describedby={deleteProblem ? `why-${role.id}` : undefined}>
                Remove this role
              </Button>
            </div>
            {deleteProblem && (
              <p id={`why-${role.id}`} className={a.small}>
                {deleteProblem}
              </p>
            )}
          </div>
        )}
      </div>
    </ResponsiveSheet>
  )
}

export function RoleListSheet({ open, onClose, groupDid, entry, abilities, myDid }) {
  const [editing, setEditing] = useState(null) // null | 'new' | role id
  const roster = entry?.roster
  useEffect(() => {
    if (open) {
      setEditing(null)
      if (entry?.detail === undefined) loadDetail(groupDid)
    }
  }, [open]) // eslint-disable-line react-hooks/exhaustive-deps
  const role = editing && editing !== 'new' ? (roster?.roles || []).find((r) => r.id === editing) : null
  if (editing) {
    return (
      <RoleEditorSheet
        key={editing}
        open={open}
        onClose={onClose}
        groupDid={groupDid}
        roster={roster}
        abilities={abilities}
        myDid={myDid}
        grantable={entry?.detail?.grantable ?? null}
        role={role}
        onDone={() => setEditing(null)}
        onCancel={() => setEditing(null)}
      />
    )
  }
  const holders = (id) => (roster?.members || []).filter((m) => m.confirmed && m.roles.includes(id)).length
  const list = (
    <div className={s.sheetBody}>
      <List label="Roles">
        {(roster?.roles || []).map((r) => {
          const editable = canEditRole(abilities, r.id)
          return (
            <ListRow
              key={r.id}
              title={roleName(r)}
              subtitle={roleSummary(r)}
              value={holders(r.id) ? countOf(holders(r.id), 'person', 'people') : 'Nobody'}
              onClick={editable ? () => setEditing(r.id) : undefined}
              chevron={editable}
            />
          )
        })}
      </List>
      {(roster?.roles || []).some((r) => !canEditRole(abilities, r.id)) && <p className={a.small}>You can change only the roles yours let you give.</p>}
    </div>
  )
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Roles"
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Done
          </Button>
          {abilities.editRoles && (
            <Button full onClick={() => setEditing('new')}>
              New role
            </Button>
          )}
        </>
      }
    >
      {list}
    </ResponsiveSheet>
  )
}

// ---- rules ----

/**
 * Three pages of one sheet: the rules, one rule's editor, and Change the
 * order. The order is this device's until Save, which writes it once
 * (setRuleOrder); Back drops it.
 */
export function RulesSheet({ open, onClose, groupDid, entry }) {
  const rules = entry?.roster?.rules || []
  const [editing, setEditing] = useState(null) // null | 'new' | rkey
  const [draft, setDraft] = useState({ title: '', text: '' })
  const [tried, setTried] = useState(false)
  const [order, setOrder] = useState(null) // null | the rkeys, as Change the order has them so far
  const [said, setSaid] = useState('')
  const [unsaved, setUnsaved] = useState(false) // a save of the order that hasn't landed: under way, or refused
  const [busy, setBusy] = useState(null)
  const [touch] = useState(() => isTouchDevice())
  const refs = useRef(new Map())
  const setRef = (key) => (el) => (el ? refs.current.set(key, el) : refs.current.delete(key))
  // The sheet stays up while its page changes, and its body keeps the scroll
  // the last page left it, so a page just drawn starts at its top and takes
  // focus itself (else it falls to the document with the button that went).
  // After a move it stays on the button pressed: moving the row's node takes
  // it off. Either way what has focus is brought into view.
  const focusNext = useRef(null)
  const ordering = !!order
  useLayoutEffect(() => {
    const body = refs.current.get('page')?.parentElement
    if (body) body.scrollTop = 0
  }, [editing, ordering])
  useLayoutEffect(() => {
    const want = focusNext.current
    if (!want) return
    focusNext.current = null
    const el = refs.current.get(want) || refs.current.get('add')
    if (el && document.activeElement !== el) el.focus({ preventScroll: true })
    ;(el?.closest('li') || el)?.scrollIntoView({ block: 'nearest' })
  }, [editing, order])
  // The rules can change under a page (another admin's, or read again after a
  // save stopped half way) and take what had focus with them, or leave Save
  // with nothing to save: Back has it then, or Add a rule on the list.
  useLayoutEffect(() => {
    const at = document.activeElement
    if (open && (at === document.body || at?.disabled)) (refs.current.get('back') || refs.current.get('add'))?.focus({ preventScroll: true })
  }, [rules]) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    if (!open) return
    focusNext.current = null
    setEditing(null)
    setOrder(null)
  }, [open])
  // With one rule left, or none, there is nothing to order: the list comes back.
  useEffect(() => {
    if (order && rules.length < 2) setOrder(null)
  }, [order, rules.length])

  // Back to the list, at the rule that was open (Add a rule for a new one, or
  // one that has gone). A save can land after Back, with another page up by
  // then, so only the page that asked for it is left; leaveOrder the same.
  const leaveEditor = (page) => {
    focusNext.current = `open|${page}`
    setEditing((now) => (now === page ? null : now))
  }
  const start = (rule) => {
    setDraft(rule ? { title: rule.title, text: rule.text } : { title: '', text: '' })
    setTried(false)
    // On a phone the title's keyboard would cover the rest of the sheet.
    focusNext.current = touch ? 'back' : 'title'
    setEditing(rule ? rule.rkey : 'new')
  }
  const rule = rules.find((r) => r.rkey === editing)
  const problem = ruleProblem(draft)
  const save = async () => {
    if (busy) return
    if (problem) {
      setTried(true)
      refs.current.get('title')?.focus()
      return
    }
    setBusy('save')
    try {
      if (await saveRule(groupDid, draft, editing === 'new' ? null : editing)) leaveEditor(editing)
    } finally {
      setBusy(null)
    }
  }
  const remove = async () => {
    if (busy) return
    setBusy('remove')
    try {
      if (await removeRule(groupDid, rule.rkey)) {
        pushToast(`${rule.title} is gone.`)
        leaveEditor(rule.rkey)
      }
    } finally {
      setBusy(null)
    }
  }

  const shown = order ? rulesInOrder(rules, order) : rules
  const changed = shown.some((r, i) => r !== rules[i])
  const startOrder = () => {
    setSaid('')
    setUnsaved(false)
    focusNext.current = `${rules[0].rkey}|1`
    setOrder(rules.map((r) => r.rkey))
  }
  const leaveOrder = () => {
    focusNext.current = 'order'
    setOrder((now) => (now === order ? null : now))
  }
  const move = (r, dir) => {
    const res = moveIn(shown.map((x) => x.rkey), r.rkey, dir)
    if (!res) return
    focusNext.current = `${r.rkey}|${dir}`
    setOrder(res.list)
    setSaid(`${r.title} moved to ${res.index + 1} of ${res.total}.`)
  }
  const saveOrder = async () => {
    if (busy) return
    setBusy('order')
    setUnsaved(true)
    try {
      if (await setRuleOrder(groupDid, order)) {
        setUnsaved(false)
        leaveOrder()
      }
    } finally {
      setBusy(null)
    }
  }

  if (editing) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={editing === 'new' ? 'New rule' : 'Edit the rule'}
        footer={
          <>
            <Button ref={setRef('back')} variant="secondary" onClick={() => leaveEditor(editing)}>
              Back
            </Button>
            <Button full onClick={save} busy={busy === 'save'} busyLabel="Saving">
              {editing === 'new' ? 'Add the rule' : 'Save'}
            </Button>
          </>
        }
      >
        <div ref={setRef('page')} className={s.sheetBody}>
          <Field ref={setRef('title')} label="Title" value={draft.title} maxLength={64} autoComplete="off" error={tried && problem ? problem.message : undefined} onChange={(e) => setDraft({ ...draft, title: e.target.value })} />
          <TextArea label="What it means (optional)" rows={3} maxLength={2000} value={draft.text} onChange={(e) => setDraft({ ...draft, text: e.target.value })} />
          {rule && (
            <div className={a.manage}>
              <div>
                <Button variant="secondary" size="sm" onClick={remove} busy={busy === 'remove'} busyLabel="Removing">
                  Remove this rule
                </Button>
              </div>
            </div>
          )}
        </div>
      </ResponsiveSheet>
    )
  }
  if (order && rules.length > 1) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title="Change the order"
        footer={
          <>
            <Button ref={setRef('back')} variant="secondary" onClick={leaveOrder}>
              Back
            </Button>
            <Button full onClick={saveOrder} busy={busy === 'order'} busyLabel="Saving" disabled={!changed && !unsaved}>
              Save
            </Button>
          </>
        }
      >
        <div ref={setRef('page')} className={s.sheetBody}>
          <List label="Rules">
            {shown.map((r, i) => (
              <ListRow
                key={r.rkey}
                size="lg"
                title={r.title}
                trailing={
                  <span className={a.moves}>
                    <IconButton
                      ref={setRef(`${r.rkey}|-1`)}
                      label={`Move ${r.title} up`}
                      icon={<Icons.chevronDown size={20} className={a.up} />}
                      aria-disabled={i === 0 || undefined}
                      onClick={() => move(r, -1)}
                    />
                    <IconButton
                      ref={setRef(`${r.rkey}|1`)}
                      label={`Move ${r.title} down`}
                      icon={<Icons.chevronDown size={20} />}
                      aria-disabled={i === shown.length - 1 || undefined}
                      onClick={() => move(r, 1)}
                    />
                  </span>
                }
              />
            ))}
          </List>
          <p className="sr" role="status" aria-live="polite">
            {said}
          </p>
        </div>
      </ResponsiveSheet>
    )
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Rules"
      description="Members see them in this order."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Done
          </Button>
          <Button ref={setRef('add')} full onClick={() => start(null)}>
            Add a rule
          </Button>
        </>
      }
    >
      <div ref={setRef('page')} className={s.sheetBody}>
        {rules.length ? (
          <List label="Rules">
            {rules.map((r) => (
              <ListRow key={r.rkey} ref={setRef(`open|${r.rkey}`)} title={r.title} subtitle={r.text || undefined} onClick={() => start(r)} />
            ))}
          </List>
        ) : (
          <p className={s.line}>No rules yet.</p>
        )}
        {rules.length > 1 && (
          <div className={a.manage}>
            <div>
              <Button ref={setRef('order')} variant="secondary" size="sm" onClick={startOrder}>
                Change the order
              </Button>
            </div>
          </div>
        )}
      </div>
    </ResponsiveSheet>
  )
}

// ---- who can see it ----

export function VisibilitySheet({ open, onClose, groupDid, entry }) {
  const space = metaSpaceOf(groupDid)
  const policy = entry?.policies?.[space]
  const [value, setValue] = useState(null)
  const [state, setState] = useState('idle')
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    if (!open) return
    setValue(null)
    if (policy) return
    setState('loading')
    loadPolicy(groupDid, space).then((p) => setState(p ? 'ready' : 'error'))
  }, [open]) // eslint-disable-line react-hooks/exhaustive-deps
  const current = policy ? (policy.publicRead ? 'anyone' : 'members') : null
  const chosen = value || current
  const save = async () => {
    if (busy || !chosen || chosen === current) return
    setBusy(true)
    try {
      if (await setProfilePublic(groupDid, chosen === 'anyone')) {
        pushToast(chosen === 'anyone' ? 'Anyone can see its name and about now.' : 'Only members see its name and about now.')
        onClose()
      }
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Who can see it"
      description="Its name, picture, about and how to join. What’s inside the group is for members either way."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={save} busy={busy} busyLabel="Saving" disabled={!chosen || chosen === current}>
            Save
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        {!policy ? (
          state === 'error' ? (
            <ReadFailed onRetry={() => loadPolicy(groupDid, space)} offline="Its settings need a connection." className={s.line}>
              Couldn’t read its settings.
            </ReadFailed>
          ) : (
            <Loading label="Reading its settings">
              <SkeletonText lines={2} />
            </Loading>
          )
        ) : (
          <ChoiceGroup legend="Who can see it" hideLegend value={chosen} onChange={setValue}>
            <ChoiceCard value="anyone" title="Anyone, in any app" description="So people can find it and ask to join." />
            <ChoiceCard value="members" title="Only its members" description="Others see its handle and nothing more." />
          </ChoiceGroup>
        )}
      </div>
    </ResponsiveSheet>
  )
}

// ---- who can find it ----

export function ListingSheet({ open, onClose, groupDid, entry }) {
  const declared = entry?.declared
  const meta = entry?.policies?.[metaSpaceOf(groupDid)]
  const [value, setValue] = useState(null)
  const [state, setState] = useState('idle')
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    if (!open) return
    setValue(null)
    if (typeof declared === 'boolean') return
    setState('loading')
    loadDeclared(groupDid).then((d) => setState(typeof d === 'boolean' ? 'ready' : 'error'))
  }, [open]) // eslint-disable-line react-hooks/exhaustive-deps
  const current = typeof declared === 'boolean' ? (declared ? 'listed' : 'unlisted') : null
  const chosen = value || current
  const save = async () => {
    if (busy || !chosen || chosen === current) return
    setBusy(true)
    try {
      if (await setListed(groupDid, chosen === 'listed')) {
        pushToast(chosen === 'listed' ? 'The group is listed for finding.' : 'The group isn’t listed any more.')
        onClose()
      }
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Who can find it"
      description="Listing it publishes a public record saying the account is a group, which apps that support Atmosphere Groups use to show it."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={save} busy={busy} busyLabel="Saving" disabled={!chosen || chosen === current}>
            Save
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        {current == null ? (
          state === 'error' ? (
            <ReadFailed onRetry={() => loadDeclared(groupDid).then((d) => setState(typeof d === 'boolean' ? 'ready' : 'error'))} offline="Its settings need a connection." className={s.line}>
              Couldn’t read whether it’s listed.
            </ReadFailed>
          ) : (
            <Loading label="Reading whether it’s listed">
              <SkeletonText lines={2} />
            </Loading>
          )
        ) : (
          <>
            <ChoiceGroup legend="Who can find it" hideLegend value={chosen} onChange={setValue}>
              <ChoiceCard value="listed" title="Listed for finding" description="People can come across it and ask to join." />
              <ChoiceCard value="unlisted" title="Not listed" description="People join by its handle or an invite." />
            </ChoiceGroup>
            {chosen === 'listed' && meta && !meta.publicRead && <p className={a.small}>Only its members can see its name and about, so apps won’t show it until Who can see it is Anyone.</p>}
          </>
        )}
      </div>
    </ResponsiveSheet>
  )
}

// ---- who takes part in tracking ----

export function TrackingSheet({ open, onClose, groupDid, entry, trackerSpace }) {
  const policy = entry?.policies?.[trackerSpace]
  const roles = entry?.roster?.roles || []
  const [picked, setPicked] = useState(null)
  const [state, setState] = useState('idle')
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    if (!open || !trackerSpace) return
    setPicked(null)
    if (policy) return
    setState('loading')
    loadPolicy(groupDid, trackerSpace).then((p) => setState(p ? 'ready' : 'error'))
  }, [open, trackerSpace]) // eslint-disable-line react-hooks/exhaustive-deps
  const current = policy ? rolesTakingPart(policy) : null
  const chosen = picked || current || []
  const changed = !!current && (chosen.length !== current.length || chosen.some((r) => !current.includes(r)))
  const save = async () => {
    if (busy || !changed) return
    if (!chosen.length) return pushToast('Pick at least one role, or nobody can take part.', 'info')
    setBusy(true)
    try {
      if (await setTrackingRoles(groupDid, trackerSpace, chosen)) {
        pushToast('Saved. Who takes part changes at once.')
        onClose()
      }
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Who takes part in tracking"
      description="People with these roles see the group’s challenges and log into them."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={save} busy={busy} busyLabel="Saving" disabled={!changed}>
            Save
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        {!policy ? (
          state === 'error' ? (
            <ReadFailed onRetry={() => loadPolicy(groupDid, trackerSpace)} offline="Its settings need a connection." className={s.line}>
              Couldn’t read its settings.
            </ReadFailed>
          ) : (
            <Loading label="Reading who takes part">
              <SkeletonText lines={2} />
            </Loading>
          )
        ) : (
          <CheckboxList legend="Roles" hideLegend>
            {roles.map((r) => (
              <Checkbox
                key={r.id}
                row
                label={roleName(r)}
                description={r.id === MEMBER_ROLE ? 'Everyone in the group' : undefined}
                checked={chosen.includes(r.id)}
                onChange={(e) => setPicked(e.target.checked ? [...new Set([...chosen, r.id])] : chosen.filter((x) => x !== r.id))}
              />
            ))}
          </CheckboxList>
        )}
      </div>
    </ResponsiveSheet>
  )
}

// ---- invites still out ----

export function InvitesSentSheet({ open, onClose, groupDid, entry }) {
  const sent = entry?.sent
  const people = useProfiles((sent || []).map((i) => i.invitee).filter(Boolean))
  const [busy, setBusy] = useState(null)
  useEffect(() => {
    if (open) loadInvitesSent(groupDid)
  }, [open]) // eslint-disable-line react-hooks/exhaustive-deps
  let body
  if (entry?.sentState === 'refused') body = <p className={s.line}>Its host doesn’t list the invites it has out, or your roles don’t show them.</p>
  else if (!sent) {
    body =
      entry?.sentState === 'error' ? (
        <ReadFailed onRetry={() => loadInvitesSent(groupDid)} offline="Invites need a connection." className={s.line}>
          Couldn’t load the invites.
        </ReadFailed>
      ) : (
        <Loading label="Loading the invites">
          <SkeletonText lines={2} />
        </Loading>
      )
  } else if (!sent.length) body = <p className={s.line}>No invites waiting.</p>
  else {
    body = (
      <List label="Invites waiting">
        {sent.map((inv, i) => {
          const p = people[i] || { did: inv.invitee }
          const name = personName(p)
          return (
            <ListRow
              key={inv.uri || inv.invitee}
              title={name}
              subtitle={inv.message || (p.displayName && p.handle ? `@${p.handle}` : undefined)}
              leading={<Avatar name={p.displayName || p.handle || '?'} src={p.avatar || undefined} size={36} />}
              trailing={
                inv.uri ? (
                  <Button
                    variant="text"
                    size="sm"
                    busy={busy === inv.uri}
                    busyLabel="Taking back"
                    onClick={async () => {
                      setBusy(inv.uri)
                      try {
                        if (await revokeInviteSent(groupDid, inv.uri)) pushToast(`The invite to ${name} is taken back.`)
                      } finally {
                        setBusy(null)
                      }
                    }}
                    aria-label={`Take back the invite to ${name}`}
                  >
                    Take back
                  </Button>
                ) : undefined
              }
            />
          )
        })}
      </List>
    )
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Invites waiting"
      footer={
        <Button variant="secondary" full onClick={onClose}>
          Done
        </Button>
      }
    >
      <div className={s.sheetBody}>{body}</div>
    </ResponsiveSheet>
  )
}

// ---- ending the group ----

export function DeleteGroupSheet({ open, onClose, groupDid, name, onDeleted }) {
  const [busy, setBusy] = useState(false)
  const del = async () => {
    if (busy) return
    setBusy(true)
    try {
      if (await deleteWholeGroup(groupDid)) {
        pushToast(`${name} is deleted.`)
        onDeleted?.()
      }
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Delete ${name}?`}
      description="The group’s account and its spaces go for good, in every app, and nobody can open what was logged in it again."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Keep it
          </Button>
          <Button full onClick={del} busy={busy} busyLabel="Deleting">
            Delete the group
          </Button>
        </>
      }
    />
  )
}

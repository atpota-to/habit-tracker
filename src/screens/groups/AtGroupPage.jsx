// An Atmosphere Group's page (docs/GROUPS.md; not drawn: built from the
// friends group's page, GroupPage.jsx, in D12's language), at
// /friends/groups?group=<handle or DID>. A group here is an account of its
// own on a group host, with its own name, members and roles, the same in every
// app that supports Atmosphere Groups.
//
//   - The head: its picture, @handle, what it says about itself, and how you
//     stand with it (utils/atgroups.js#joinState): Join, Ask to join (with a
//     message), Withdraw the request, Confirm (it let you in; your side isn't
//     written yet), or invite only. A group only its members can see says so.
//   - Challenges: the group's tracker space (the one its space index lists),
//     its challenges and their standings, with the friends group's blocks; any
//     member can start one. No tracker space yet: someone whose roles make
//     spaces sets it up.
//   - Members: who is in it and their roles (the group's memberships, each
//     beside the member's own confirmation). Someone whose roles allow it
//     changes roles and puts people out, as the group.
//   - Run the group: what your roles let you do as the group (edit its
//     details and picture, who can join, requests, invites, set up tracking).
//     Acting as the group needs your own session for it: Sign in as the group
//     sends you to its host to approve the app, and back here (spec §6,
//     per-person sessions; the host narrows the session to your roles).
//   - Leave the group, and the not-encrypted sentence, verbatim (D-8).
//   - More, for anyone who doesn't run it: Report the group, about its
//     account, to the app's moderators (utils/atgroups.js#canReportGroup).
//
// Everything here is NET (the store toasts its failures); offline the
// buttons stay in reach (aria-disabled) and say why, as GroupPage's do.
import { useEffect, useId, useRef, useState } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router-dom'
import {
  Avatar,
  Button,
  Card,
  Checkbox,
  CheckboxList,
  ChoiceCard,
  ChoiceGroup,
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
  Section,
  SkeletonText,
  TextArea,
} from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { useNoTabBar } from '../../app/usePageFoot.js'
import { GROUPS_PATH, profilePath, useBack } from '../../app/nav.js'
import {
  admit,
  confirmGroup,
  declineGroupInvite,
  deny,
  invitePeople,
  joinGroup,
  leaveGroup,
  loadDeclared,
  loadPolicy,
  loadRequests,
  loadSession,
  removeFromGroup,
  saveGroupProfile,
  setJoinPolicy,
  setRoles,
  setUpTracking,
  signInAsGroup,
  signOutOfGroup,
  useGroupStore,
  withdrawRequest,
} from '../../state/groupStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useOnline } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { GROUP_COPY, GROUP_DESCRIPTION_MAX, GROUP_NAME_MAX, JOIN_MESSAGE_MAX, JOIN_POLICIES, MEMBER_ROLE } from '../../constants/groups.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useAtGroup, useGroupAvatar, useTrackerSpaceGroup } from '../../hooks/useAtGroups.js'
import { isTouchDevice } from '../../utils/device.js'
import {
  aboutPatch,
  canChangeRoles,
  canRemove,
  canReportGroup,
  countsAsMember,
  metaSpaceOf,
  groupName,
  joinPolicyWords,
  joinState,
  joinWords,
  memberCount,
  memberCountWords,
  membersRead,
  roleName,
  rolesWords,
} from '../../utils/atgroups.js'
import { ChallengesBlock } from './GroupPage.jsx'
import { DeleteGroupSheet, InvitesSentSheet, ListingSheet, RoleListSheet, RulesSheet, TrackingSheet, VisibilitySheet } from './GroupAdminSheets.jsx'
import PeoplePicker from './PeoplePicker.jsx'
import ReadFailed from '../friends/ReadFailed.jsx'
import { reportItem } from '../moderation/items.jsx'
import s from './Groups.module.css'
import g from './GroupPage.module.css'
import a from './AtGroupPage.module.css'

const personName = (p) => p?.displayName || (p?.handle ? `@${p.handle}` : 'A member')
const NEEDS_NET = 'This needs a connection.'
const SETUP_KEY = (did) => `tracker-group-setup:${did}`

function offlineGuard(offline, fn, words = NEEDS_NET) {
  return () => (offline ? pushToast(words, 'info') : fn())
}

// ---- the head and joining ----

function Head({ did, entry, name, handle, avatarUrl, state, busy, onAct, onDecline, offline, netId, inviteMessage }) {
  const about = entry?.profile?.about
  const policy = entry?.profile?.config?.joinPolicy || null
  const words = joinWords(state)
  const closed = entry?.profileState === 'closed'
  return (
    <div>
      <div className={a.head}>
        <Avatar name={name.replace(/^@/, '')} src={avatarUrl || undefined} size={60} />
        <div className={a.headWords}>
          {handle && <p className={a.handle}>@{handle}</p>}
          {about?.description ? <p className={a.about}>{about.description}</p> : closed ? <p className={a.about}>Only its members can see what this group says about itself.</p> : null}
          {about?.website && (
            <a className={a.site} href={about.website} target="_blank" rel="noopener noreferrer">
              {about.website.replace(/^https?:\/\//, '').replace(/\/$/, '')}
            </a>
          )}
          {policy && state === 'member' && <p className={a.handle}>{joinPolicyWords(policy)}</p>}
        </div>
      </div>
      {state !== 'member' && (
        <div className={a.join}>
          {words.action && (
            <div className={a.manageButtons}>
              <Button
                onClick={offline ? () => pushToast(NEEDS_NET, 'info') : onAct}
                busy={busy}
                busyLabel={state === 'pending' ? 'Withdrawing' : state === 'confirm' ? 'Confirming' : 'Asking'}
                variant={state === 'pending' ? 'secondary' : undefined}
                aria-disabled={offline || undefined}
                aria-describedby={offline ? netId : undefined}
              >
                {words.action}
              </Button>
              {state === 'invited' && onDecline && (
                <Button variant="secondary" onClick={offline ? () => pushToast(NEEDS_NET, 'info') : onDecline} aria-disabled={offline || undefined}>
                  Turn down
                </Button>
              )}
            </div>
          )}
          {words.line && <p className={a.joinLine}>{state === 'invited' && inviteMessage ? `The group invited you: “${inviteMessage}”` : words.line}</p>}
          <p id={netId} className={a.joinLine} role="status">
            {offline && words.action ? NEEDS_NET : ''}
          </p>
          {!did && <p className={a.joinLine}>Finding the group…</p>}
        </div>
      )}
    </div>
  )
}

function JoinSheet({ open, onClose, name, onSend, busy }) {
  const [message, setMessage] = useState('')
  const [touch] = useState(() => isTouchDevice())
  const ref = useRef(null)
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Ask to join ${name}`}
      description="Its admins see your request, and the message if you write one."
      initialFocus={touch ? undefined : ref}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={() => onSend(message)} busy={busy} busyLabel="Asking">
            Ask to join
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <TextArea ref={ref} label="Message (optional)" rows={3} maxLength={JOIN_MESSAGE_MAX} value={message} onChange={(e) => setMessage(e.target.value)} />
      </div>
    </ResponsiveSheet>
  )
}

// ---- members ----

function MembersBlock({ entry, myDid, abilities, signedIn, offline, onRoles, onRemove, desk }) {
  const roster = entry?.roster
  const confirmed = (roster?.members || []).filter((m) => m.confirmed)
  const waiting = (roster?.members || []).filter((m) => m.confirmed === false)
  const people = useProfiles(confirmed.map((m) => m.did))
  let body
  if (!membersRead(entry)) {
    body =
      ['error', 'closed'].includes(entry?.membersState) ? (
        <ReadFailed onRetry={entry.retry} offline="The members need a connection." className={s.line}>
          Couldn’t load the members.
        </ReadFailed>
      ) : (
        <Loading label="Loading the members">
          <SkeletonText lines={2} />
        </Loading>
      )
  } else {
    body = (
      <>
        <List label="Members">
          {confirmed.map((m, i) => {
            const p = people[i] || { did: m.did }
            const you = m.did === myDid
            const name = you ? 'You' : personName(p)
            const roles = rolesWords(roster, m)
            const mayRoles = signedIn && abilities.assignRoles && !you
            const mayRemove = signedIn && !you && canRemove(abilities, m)
            return (
              <ListRow
                key={m.did}
                title={name}
                subtitle={roles || (!you && p.displayName && p.handle ? `@${p.handle}` : undefined)}
                leading={you ? <Avatar initials="You" tone="ink" size={36} /> : <Avatar name={p.displayName || p.handle || '?'} src={p.avatar || undefined} size={36} />}
                href={you ? undefined : profilePath(m.did)}
                linkAs={Link}
                trailing={
                  mayRoles || mayRemove ? (
                    <Menu
                      label={`More for ${name}`}
                      items={[
                        ...(mayRoles ? [{ label: 'Change roles', icon: <Icons.edit size={18} />, onSelect: offlineGuard(offline, () => onRoles({ member: m, name })) }] : []),
                        ...(mayRemove
                          ? [{ label: 'Remove from group', icon: <Icons.close size={18} />, onSelect: offlineGuard(offline, () => onRemove({ did: m.did, name })), separated: mayRoles }]
                          : []),
                      ]}
                    />
                  ) : undefined
                }
              />
            )
          })}
        </List>
        {waiting.length > 0 && abilities.admit && (
          <p className={s.line}>
            {waiting.length === 1 ? 'One person it let in hasn’t confirmed yet.' : `${waiting.length} people it let in haven’t confirmed yet.`}
          </p>
        )}
        {entry.partial && <p className={s.line}>Some members’ servers didn’t answer, so someone may be missing.</p>}
      </>
    )
  }
  return desk ? (
    <Card title="Members" pad="list">
      {body}
    </Card>
  ) : (
    <Section title="Members" className={s.section}>
      {body}
    </Section>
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

// ---- running the group ----

function RequestsBlock({ groupDid, entry, offline }) {
  const requests = entry?.requests
  const people = useProfiles((requests || []).map((r) => r.member))
  const [busy, setBusy] = useState(null)
  useEffect(() => {
    if (!requests && entry?.requestsState !== 'loading' && entry?.requestsState !== 'refused') loadRequests(groupDid)
  }, [groupDid]) // eslint-disable-line react-hooks/exhaustive-deps
  if (entry?.requestsState === 'refused') return null
  let body
  if (!requests) {
    body =
      entry?.requestsState === 'error' ? (
        <ReadFailed onRetry={() => loadRequests(groupDid)} offline="Requests need a connection." className={s.line}>
          Couldn’t load the requests.
        </ReadFailed>
      ) : (
        <Loading label="Loading requests to join">
          <SkeletonText lines={1} />
        </Loading>
      )
  } else if (!requests.length) {
    body = <p className={s.line}>Nobody is waiting to join.</p>
  } else {
    body = (
      <ul className={g.challenges} role="list" aria-label="Waiting to join">
        {requests.map((r, i) => {
          const p = people[i] || { did: r.member }
          const name = personName(p)
          const act = async (fn, words) => {
            if (offline) return pushToast(NEEDS_NET, 'info')
            setBusy(r.member)
            try {
              if (await fn(groupDid, r.member)) pushToast(words(name))
            } finally {
              setBusy(null)
            }
          }
          // The actions go under the request, so its message keeps the row's
          // width (the rail on desktop is narrow).
          return (
            <li key={r.member} className={g.challenge}>
              <ListRow
                as="div"
                title={name}
                subtitle={r.message || (p.displayName && p.handle ? `@${p.handle}` : undefined)}
                leading={<Avatar name={p.displayName || p.handle || '?'} src={p.avatar || undefined} size={36} />}
                href={profilePath(r.member)}
                linkAs={Link}
              />
              <div className={a.requestButtons}>
                <Button size="sm" onClick={() => act(admit, (n) => `${n} is in.`)} busy={busy === r.member} busyLabel="Letting in" aria-label={`Let in ${name}`}>
                  Let in
                </Button>
                <Button variant="secondary" size="sm" onClick={() => act(deny, (n) => `${n}’s request is turned down.`)} aria-label={`Turn down ${name}’s request`}>
                  Turn down
                </Button>
              </div>
            </li>
          )
        })}
      </ul>
    )
  }
  return (
    <Section title="Waiting to join" className={s.section}>
      {body}
    </Section>
  )
}

function ManageBlock({ groupDid, entry, name, abilities, session, trackerSpace, offline, open, onSetUp, onSignIn, onSignOut, busy }) {
  const signedIn = !!session?.signedIn
  const guard = (fn) => offlineGuard(offline, fn)
  const metaSpace = metaSpaceOf(groupDid)
  const metaRead = !!entry?.policies?.[metaSpace]
  useEffect(() => {
    if (signedIn && abilities.editVisibility && !metaRead && !offline) loadPolicy(groupDid, metaSpace, { quiet: true })
  }, [signedIn, abilities.editVisibility, metaRead, offline, groupDid, metaSpace])
  const declaredRead = typeof entry?.declared === 'boolean'
  useEffect(() => {
    if (signedIn && abilities.editVisibility && !declaredRead && !offline) loadDeclared(groupDid)
  }, [signedIn, abilities.editVisibility, declaredRead, offline, groupDid])
  let body
  if (!session) {
    body = (
      <Loading label="Checking whether you’re signed in as the group">
        <SkeletonText lines={1} />
      </Loading>
    )
  } else if (!signedIn) {
    body = (
      <>
        <p className={g.line}>
          To change {name}, sign in as it. Its host asks you to approve this app, and the app can then do only what your roles let you.
        </p>
        <div className={a.manageButtons}>
          <Button size="sm" onClick={guard(onSignIn)} busy={busy === 'signin'} busyLabel="Opening" aria-disabled={offline || undefined}>
            Sign in as the group
          </Button>
        </div>
      </>
    )
  } else {
    const policy = entry?.profile?.config?.joinPolicy
    const meta = entry?.policies?.[metaSpace]
    const roster = entry?.roster
    body = (
      <>
        <List label="Run the group">
          {abilities.editProfile && <ListRow title="Details" subtitle="Name, picture and about" onClick={guard(() => open('edit'))} />}
          {abilities.editJoinPolicy && <ListRow title="Who can join" value={policy ? GROUP_COPY.joinPolicy[policy]?.short : undefined} onClick={guard(() => open('policy'))} />}
          {abilities.editVisibility && <ListRow title="Who can see it" value={meta ? (meta.publicRead ? 'Anyone' : 'Members') : undefined} onClick={guard(() => open('visibility'))} />}
          {abilities.editVisibility && <ListRow title="Who can find it" value={declaredRead ? (entry.declared ? 'Listed' : 'Not listed') : undefined} onClick={guard(() => open('listing'))} />}
          {(abilities.editRoles || abilities.assignRoles) && <ListRow title="Roles" value={roster ? String(roster.roles.length) : undefined} onClick={guard(() => open('roles'))} />}
          {abilities.editRules && <ListRow title="Rules" value={roster ? String(roster.rules.length) : undefined} onClick={guard(() => open('rules'))} />}
          {trackerSpace
            ? abilities.configureTracking && <ListRow title="Who takes part in tracking" onClick={guard(() => open('tracking'))} />
            : abilities.createSpace && <ListRow title="Set up tracking" subtitle="So the group can start challenges together" onClick={guard(onSetUp)} />}
          {abilities.invite && <ListRow title="Invite people" onClick={guard(() => open('invite'))} />}
          {abilities.invite && <ListRow title="Invites waiting" onClick={guard(() => open('sent'))} />}
        </List>
        <p className={a.small}>You’re signed in as the group on this app.</p>
        <div className={a.manageButtons}>
          <Button variant="secondary" size="sm" onClick={guard(onSignOut)} aria-disabled={offline || undefined}>
            Sign out as the group
          </Button>
          {abilities.deleteGroup && (
            <Button variant="secondary" size="sm" onClick={guard(() => open('delete'))} aria-disabled={offline || undefined}>
              Delete the group
            </Button>
          )}
        </div>
      </>
    )
  }
  return (
    <Section title="Run the group" className={s.section}>
      <div className={a.manage}>{body}</div>
    </Section>
  )
}

function EditSheet({ open, onClose, groupDid, about, avatarUrl }) {
  const [draft, setDraft] = useState(() => ({ displayName: about?.displayName || '', description: about?.description || '', website: about?.website || '' }))
  const [opened, setOpened] = useState(draft) // the draft as the sheet opened
  const [file, setFile] = useState(null)
  const [preview, setPreview] = useState(null)
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const fileRef = useRef(null)
  useEffect(() => {
    if (open) {
      const words = { displayName: about?.displayName || '', description: about?.description || '', website: about?.website || '' }
      setDraft(words)
      setOpened(words)
      setFile(null)
      setPreview(null)
      setTried(false)
    }
  }, [open]) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => () => preview && URL.revokeObjectURL(preview), [preview])
  const nameProblem = !draft.displayName.trim() ? 'Give the group a name.' : null
  const siteProblem = draft.website.trim() && !/^https?:\/\/\S+$/i.test(draft.website.trim()) ? 'A web address starting with http:// or https://.' : null
  const save = async () => {
    if (busy) return
    if (nameProblem || siteProblem) return setTried(true)
    setBusy(true)
    try {
      // With its details gone since (REFUSALS.details), all of these are new.
      if (await saveGroupProfile(groupDid, aboutPatch(draft, about ? opened : null), file)) {
        pushToast('The group’s details are saved.')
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
      title="Edit the group’s details"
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
        <div className={a.avatarPick}>
          <Avatar name={draft.displayName || '?'} src={preview || avatarUrl || undefined} size={60} />
          <Button variant="secondary" size="sm" onClick={() => fileRef.current?.click()}>
            {preview || avatarUrl ? 'Change the picture' : 'Add a picture'}
          </Button>
          <input
            ref={fileRef}
            type="file"
            accept="image/png,image/jpeg,image/webp,image/gif,image/heic"
            className="sr"
            tabIndex={-1}
            aria-hidden="true"
            onChange={(e) => {
              const f = e.target.files?.[0]
              if (!f) return
              setFile(f)
              setPreview(URL.createObjectURL(f))
            }}
          />
        </div>
        <Field label="Name" value={draft.displayName} maxLength={GROUP_NAME_MAX} autoComplete="off" error={tried ? nameProblem || undefined : undefined} onChange={(e) => setDraft({ ...draft, displayName: e.target.value })} />
        <TextArea label="About it" rows={3} maxLength={GROUP_DESCRIPTION_MAX} value={draft.description} onChange={(e) => setDraft({ ...draft, description: e.target.value })} />
        <Field label="Website (optional)" inputMode="url" value={draft.website} autoComplete="url" error={tried ? siteProblem || undefined : undefined} onChange={(e) => setDraft({ ...draft, website: e.target.value })} />
      </div>
    </ResponsiveSheet>
  )
}

function PolicySheet({ open, onClose, groupDid, current }) {
  const [value, setValue] = useState(current || 'approval')
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    if (open) setValue(current || 'approval')
  }, [open, current])
  const save = async () => {
    if (busy) return
    setBusy(true)
    try {
      if (await setJoinPolicy(groupDid, value)) {
        pushToast(`${joinPolicyWords(value)}.`)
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
      title="Who can join"
      description="Someone the group invites can join whichever you choose."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={save} busy={busy} busyLabel="Saving" disabled={value === current}>
            Save
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <ChoiceGroup legend="Who can join" hideLegend value={value} onChange={setValue}>
          {JOIN_POLICIES.map((p) => (
            <ChoiceCard key={p} value={p} title={GROUP_COPY.joinPolicy[p].label} />
          ))}
        </ChoiceGroup>
      </div>
    </ResponsiveSheet>
  )
}

function InviteSheet({ open, onClose, groupDid, name, exclude }) {
  const [people, setPeople] = useState([])
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const searchRef = useRef(null)
  const send = async () => {
    if (busy || !people.length) return
    setBusy(true)
    try {
      const sent = await invitePeople(
        groupDid,
        people.map((p) => p.did),
        { message },
      )
      if (sent) pushToast(sent === 1 ? `${personName(people[0])} is invited.` : `${sent} people are invited.`)
      if (sent === people.length) {
        setPeople([])
        setMessage('')
        onClose()
      } else setPeople(people.slice(sent))
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Invite people to ${name}`}
      description="An invite lets them in whoever the group lets join. They see it in an app that supports groups."
      initialFocus={touch ? undefined : searchRef}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={send} busy={busy} busyLabel="Inviting" disabled={!people.length}>
            {people.length > 1 ? `Invite ${people.length} people` : 'Invite'}
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <PeoplePicker value={people} onChange={setPeople} label="Who to invite" verb="Invite" exclude={exclude} inputRef={searchRef} />
        <TextArea label="Message (optional)" rows={2} maxLength={JOIN_MESSAGE_MAX} value={message} onChange={(e) => setMessage(e.target.value)} />
      </div>
    </ResponsiveSheet>
  )
}

// ---- the page ----

export default function AtGroupPage({ groupRef }) {
  const titleId = useId()
  const joinNetId = useId()
  const leaveId = useId()
  const back = useBack(GROUPS_PATH, 'Groups and challenges')
  const navigate = useNavigate()
  const [params, setParams] = useSearchParams()
  const phone = useIsMobile()
  // Further in than Groups, whose foot took the tab bar's place: no bar here.
  const tabbar = useNoTabBar()
  const desk = !phone
  const now = useMinute()
  const { session } = useAuth()
  const myDid = session?.did || null
  const online = useOnline()
  const offline = online === false
  const store = useGroupStore()
  const { did, status, entry, member, abilities, manages, trackerSpace, asked, invite, mine, retry } = useAtGroup(groupRef)
  const avatarUrl = useGroupAvatar(did, entry?.profile?.about?.avatar)
  const tracker = useTrackerSpaceGroup(member ? trackerSpace : null, now)
  const [sheet, setSheet] = useState(null) // 'join' | 'edit' | 'policy' | 'invite' | { roles } | { remove } | 'leave'
  const [busy, setBusy] = useState(null)

  // Back from the group's host after Sign in as the group.
  useEffect(() => {
    const done = params.get('group-signin')
    if (!done || !did) return
    const error = params.get('error')
    const next = new URLSearchParams(params)
    next.delete('group-signin')
    next.delete('error')
    setParams(next, { replace: true })
    if (done === 'done') {
      pushToast('You’re signed in as the group.')
      loadSession(did).then(() => {
        let setup = false
        try {
          setup = sessionStorage.getItem(SETUP_KEY(did)) === '1'
          sessionStorage.removeItem(SETUP_KEY(did))
        } catch {}
        if (setup) setUpTracking(did).then((sp) => sp && pushToast('Tracking is set up. Start a challenge in the group.'))
      })
    } else {
      pushToast(error ? `Couldn’t sign in as the group: ${error}` : 'Couldn’t sign in as the group.', 'error')
    }
  }, [params, did]) // eslint-disable-line react-hooks/exhaustive-deps

  if (store.status === 'off') {
    return (
      <Screen name="groups" labelledBy={titleId} data-tabbar={tabbar}>
        <ScreenHeader back={back} title="Groups aren’t available here" titleId={titleId} />
        <ScreenBody className={s.body}>
          <Empty icon={<Icons.people size={22} />} title="Groups don’t work on this account yet" live>
            {store.reason === 'pds' ? 'A group keeps what’s in it in private spaces, and the server that hosts your account doesn’t serve them yet.' : 'This app isn’t set up for Atmosphere Groups yet.'}
          </Empty>
        </ScreenBody>
      </Screen>
    )
  }

  if (status === 'notfound') {
    return (
      <Screen name="groups" labelledBy={titleId} data-tabbar={tabbar}>
        <ScreenHeader back={back} title="That group couldn’t be found" titleId={titleId} />
        <ScreenBody className={s.body}>
          <Empty
            icon={<Icons.search size={22} />}
            title="Nothing answered to that name"
            live
            action={
              <Button variant="secondary" href={GROUPS_PATH} linkAs={Link}>
                Groups and challenges
              </Button>
            }
          >
            Check the group’s handle, or ask whoever shared it for its link.
          </Empty>
        </ScreenBody>
      </Screen>
    )
  }

  const handle = entry?.handle || (!/^did:/.test(String(groupRef || '')) ? String(groupRef).replace(/^@/, '') : null)
  const name = groupName(entry?.profile, handle)
  const policy = entry?.profile?.config?.joinPolicy || null
  const inside = countsAsMember({ member, mine, roster: entry?.roster, rosterState: entry?.rosterState })
  const state = joinState({ member: inside, confirmed: member?.confirmed, pending: asked, invited: !!invite, joinPolicy: policy })
  const count = memberCount(entry)
  const groupSession = entry?.session || null
  const signedIn = !!groupSession?.signedIn

  const act = async () => {
    if (!did) return
    if (state === 'approval' || state === 'unknown') return setSheet('join')
    setBusy('join')
    try {
      if (state === 'pending') {
        if (await withdrawRequest(did)) pushToast('Your request is withdrawn.')
      } else if (state === 'confirm') {
        if (await confirmGroup(did)) pushToast(`You’re in ${name}.`)
      } else {
        const out = await joinGroup(did, { invite: invite?.uri })
        if (out === 'admitted') pushToast(`You’re in ${name}.`)
        else if (out === 'pending') pushToast('Asked. An admin lets you in.')
      }
    } finally {
      setBusy(null)
    }
  }
  const sendRequest = async (message) => {
    setBusy('join')
    try {
      const out = await joinGroup(did, { message })
      if (out === 'admitted') pushToast(`You’re in ${name}.`)
      else if (out === 'pending') pushToast('Asked. An admin lets you in.')
      if (out) setSheet(null)
    } finally {
      setBusy(null)
    }
  }
  const signIn = async ({ setup = false } = {}) => {
    if (!did) return
    try {
      if (setup) sessionStorage.setItem(SETUP_KEY(did), '1')
    } catch {}
    setBusy('signin')
    const ok = await signInAsGroup(did, window.location.href)
    if (!ok) setBusy(null)
  }
  const setUp = async () => {
    if (!signedIn) return signIn({ setup: true })
    setBusy('setup')
    try {
      if (await setUpTracking(did)) pushToast('Tracking is set up. Start a challenge in the group.')
    } finally {
      setBusy(null)
    }
  }
  const confirmRemove = async () => {
    const t = sheet?.remove
    if (!t) return
    setBusy('remove')
    try {
      if (await removeFromGroup(did, t.did)) {
        pushToast(`${t.name} is out of ${name}.`)
        setSheet(null)
      }
    } finally {
      setBusy(null)
    }
  }
  const confirmLeave = async () => {
    setBusy('leave')
    try {
      if (await leaveGroup(did)) {
        pushToast(`You left ${name}.`)
        setSheet(null)
        navigate(GROUPS_PATH, { replace: true })
      }
    } finally {
      setBusy(null)
    }
  }

  const head = (
    <Head
      did={did}
      entry={entry}
      name={name}
      handle={handle}
      avatarUrl={avatarUrl}
      state={state}
      busy={busy === 'join'}
      onAct={act}
      offline={offline}
      netId={joinNetId}
      inviteMessage={invite?.message || ''}
      onDecline={async () => (await declineGroupInvite(did)) && pushToast('The invite is turned down.')}
    />
  )

  let challenges = null
  if (member && trackerSpace && tracker) {
    challenges = <ChallengesBlock group={tracker} now={now} owner desk={desk} myDid={myDid} onRetry={retry} />
  } else if (member && entry?.roster) {
    const line = abilities.createSpace ? 'Set up tracking, and the group can start challenges together.' : 'Nothing to track here yet. Someone who runs the group sets up tracking first.'
    const inner = (
      <>
        <p className={s.line}>{line}</p>
        {abilities.createSpace && (
          <div className={s.blockAction}>
            <Button variant="secondary" size="sm" onClick={offlineGuard(offline, setUp)} busy={busy === 'setup' || busy === 'signin'} busyLabel="Setting up" aria-disabled={offline || undefined}>
              Set up tracking
            </Button>
          </div>
        )}
      </>
    )
    challenges = desk ? (
      <Card title="Challenges" pad="list">
        {inner}
      </Card>
    ) : (
      <Section title="Challenges" className={s.section}>
        {inner}
      </Section>
    )
  }

  const rules = member && entry?.roster?.rules?.length ? (
    <Section title="Rules" className={s.section}>
      <ol className={a.rules}>
        {entry.roster.rules.map((r) => (
          <li key={r.uri}>
            <span className={a.ruleTitle}>{r.title}</span>
            {r.text ? `. ${r.text}` : ''}
          </li>
        ))}
      </ol>
    </Section>
  ) : null

  const members = member ? (
    <MembersBlock
      entry={{ ...entry, retry }}
      myDid={myDid}
      abilities={abilities}
      signedIn={signedIn}
      offline={offline}
      onRoles={(t) => setSheet({ roles: t })}
      onRemove={(t) => setSheet({ remove: t })}
      desk={desk}
    />
  ) : null

  const manage =
    member && manages ? (
      <ManageBlock
        groupDid={did}
        entry={entry}
        name={name}
        abilities={abilities}
        session={groupSession}
        trackerSpace={trackerSpace}
        offline={offline}
        busy={busy}
        open={setSheet}
        onSetUp={setUp}
        onSignIn={() => signIn()}
        onSignOut={async () => (await signOutOfGroup(did)) && pushToast('You’re signed out as the group.')}
      />
    ) : null
  const requests = member && signedIn && abilities.admit ? <RequestsBlock groupDid={did} entry={entry} offline={offline} /> : null

  const note = (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.spaceNote}>
      {state === 'member' ? 'Only the group’s members can open what’s in it.' : 'What’s in the group is for its members.'}
    </PrivacyNote>
  )
  const leave = member ? (
    <div className={g.deleteBlock}>
      <Button
        variant="secondary"
        size={phone ? 'lg' : 'md'}
        full={phone}
        icon={<Icons.leave size={18} />}
        onClick={offlineGuard(offline, () => setSheet('leave'), 'Leaving needs a connection.')}
        aria-disabled={offline || undefined}
        aria-describedby={offline ? leaveId : undefined}
      >
        Leave the group
      </Button>
      <p id={leaveId} className={g.netLine} role="status">
        {offline ? 'Leaving needs a connection.' : ''}
      </p>
    </div>
  ) : null

  const kicker = count != null ? `Group · ${memberCountWords(count)}` : policy ? `Group · ${GROUP_COPY.joinPolicy[policy]?.short || ''}` : 'Group'
  const loadingProfile = !entry?.profile && (entry?.profileState === 'loading' || entry?.profileState === 'idle' || status === 'resolving')

  const report = canReportGroup({ did, loading: loadingProfile, mine, entry, manages }) ? reportItem({ type: 'account', did, handle, name: entry?.profile?.about?.displayName || undefined }, myDid, 'Report the group') : null

  return (
    <Screen name="groups" labelledBy={titleId} data-tabbar={tabbar}>
      <ScreenHeader
        back={back}
        kicker={kicker}
        title={loadingProfile ? 'A group' : name}
        titleId={titleId}
        backActions={report ? <Menu label="More: report the group" items={[report]} /> : undefined}
      />
      <ScreenBody className={s.body}>
        <PageColumns>
          <MainColumn className={s.main}>
            {loadingProfile ? (
              <Loading label="Loading the group">
                <SkeletonText lines={3} />
              </Loading>
            ) : (
              head
            )}
            {entry?.profileState === 'error' && !entry?.profile && (
              <ReadFailed onRetry={retry} offline="The group needs a connection." className={s.line}>
                Couldn’t load the group.
              </ReadFailed>
            )}
            {challenges}
            {phone && requests}
            {members}
            {rules}
            {phone && manage}
            {phone && note}
            {phone && leave && <div className={s.groupDelete}>{leave}</div>}
          </MainColumn>
          {desk && (
            <Rail label="About this group" className={s.rail}>
              {(manage || requests) && (
                <Card pad="md" className={s.startCard}>
                  {requests}
                  {manage}
                </Card>
              )}
              <Card pad="md" className={s.startCard}>
                {note}
                <p className={a.small}>{GROUP_COPY.beta}</p>
                {leave}
              </Card>
            </Rail>
          )}
        </PageColumns>
        {phone && <p className={[s.line, a.small].join(' ')}>{GROUP_COPY.beta}</p>}
      </ScreenBody>

      <JoinSheet open={sheet === 'join'} onClose={() => setSheet(null)} name={name} onSend={sendRequest} busy={busy === 'join'} />
      {member && <EditSheet open={sheet === 'edit'} onClose={() => setSheet(null)} groupDid={did} about={entry?.profile?.about} avatarUrl={avatarUrl} />}
      {member && <PolicySheet open={sheet === 'policy'} onClose={() => setSheet(null)} groupDid={did} current={policy} />}
      {member && (
        <InviteSheet open={sheet === 'invite'} onClose={() => setSheet(null)} groupDid={did} name={name} exclude={(entry?.roster?.members || []).map((m) => m.did)} />
      )}
      {member && <RoleListSheet open={sheet === 'roles'} onClose={() => setSheet(null)} groupDid={did} entry={entry} abilities={abilities} myDid={myDid} />}
      {member && <RulesSheet open={sheet === 'rules'} onClose={() => setSheet(null)} groupDid={did} entry={entry} />}
      {member && <VisibilitySheet open={sheet === 'visibility'} onClose={() => setSheet(null)} groupDid={did} entry={entry} />}
      {member && <ListingSheet open={sheet === 'listing'} onClose={() => setSheet(null)} groupDid={did} entry={entry} />}
      {member && trackerSpace && <TrackingSheet open={sheet === 'tracking'} onClose={() => setSheet(null)} groupDid={did} entry={entry} trackerSpace={trackerSpace} />}
      {member && <InvitesSentSheet open={sheet === 'sent'} onClose={() => setSheet(null)} groupDid={did} entry={entry} />}
      {member && abilities.deleteGroup && (
        <DeleteGroupSheet open={sheet === 'delete'} onClose={() => setSheet(null)} groupDid={did} name={name} onDeleted={() => navigate(GROUPS_PATH, { replace: true })} />
      )}
      {sheet?.roles && <RolesSheet target={sheet.roles} onClose={() => setSheet(null)} roster={entry?.roster} abilities={abilities} groupDid={did} />}
      <ResponsiveSheet
        open={!!sheet?.remove || sheet === 'leave'}
        onClose={() => setSheet(null)}
        title={sheet === 'leave' ? `Leave ${name}?` : `Remove ${sheet?.remove?.name || 'them'} from ${name}?`}
        description={
          sheet === 'leave'
            ? 'You stop seeing what’s in the group. What you logged in it stays in your own repo there. To come back, you ask again.'
            : 'They can’t open the group any more. What their apps have already synced can’t be recalled.'
        }
        footer={
          <>
            <Button variant="secondary" onClick={() => setSheet(null)}>
              {sheet === 'leave' ? 'Stay' : 'Keep them'}
            </Button>
            <Button full onClick={sheet === 'leave' ? confirmLeave : confirmRemove} busy={busy === 'leave' || busy === 'remove'} busyLabel={sheet === 'leave' ? 'Leaving' : 'Removing'}>
              {sheet === 'leave' ? 'Leave' : 'Remove'}
            </Button>
          </>
        }
      />
    </Screen>
  )
}

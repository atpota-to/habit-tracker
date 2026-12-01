// New group (plan P6.10; data-map §2.20, §6.11; not drawn: built in New
// tracker's and Start something together's language) at
// /friends/groups/new-group, a flow in FocusLayout. One page: the group's
// name (required), the people in it (the people picker, Bluesky's
// typeahead; Enter there adds the top match, it never makes the group) and
// the not-encrypted sentence, then Create. There is no "what it's for":
// nothing shows a group's description yet, so the page doesn't ask for one.
//
// Making a group is NET, not queued: it is a space on the server that hosts
// your account, made now. Offline, Create is off and the foot says why from
// the start. It is several writes (spaceStore#createGroupSteps: the space,
// each person, then its name), and the result says where it stopped:
//
//   - all done: it lands on the new group's page;
//   - made but not finished (a person or the name didn't go through): the
//     page says exactly what is missing, Finish it runs the rest
//     again with the same draft (its name, the people still to add), and
//     Open it as it is goes to the group with the people still to add
//     waiting in its Add people sheet and the name ready to give it;
//   - the space step failed: the spaces are listed again to tell. Found, it
//     is made but not finished (as above); a fresh listing without it means
//     nothing was made and the draft stays to try again; a listing that
//     failed means it can't tell, so it says so and offers Check again
//     before another try could make a second group.
//
// Cancel (Esc, or the X on a phone) leaves; with something typed or chosen,
// leaving asks first. Where spaces don't work it says so and points at
// Settings → Private spaces, which says which gate failed; where the check
// had no answer (not a no) it says that, and offers Check again here.
import { useCallback, useEffect, useId, useRef, useState } from 'react'
import { Link, useBlocker, useLocation, useNavigate } from 'react-router-dom'
import { Button, Card, ChoiceCard, ChoiceGroup, Field, Icons, List, ListRow, Loading, PrivacyNote, ResponsiveSheet, RowIcon, SkeletonText } from '../../ui'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { GROUPS_PATH, SPACES_PATH, groupPagePath, isPushed } from '../../app/nav.js'
import { createGroupSteps, getSpaceState, refreshSpaces, useSpaces } from '../../state/spaceStore.js'
import { loadHost, useGroupStore } from '../../state/groupStore.js'
import { GROUP_COPY } from '../../constants/groups.js'
import NewAtGroupForm from './NewAtGroupForm.jsx'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import {
  GROUP_NAME_MAX,
  afterFailedCreate,
  cleanGroupDraft,
  groupDraftHasContent,
  groupRowWords,
  halfMadeWords,
  newGroupProblem,
  newGroupWhy,
  spaceGate,
} from '../../utils/spacesView.js'
import { groupMembersToAdd } from '../../utils/spacesCreate.js'
import PeoplePicker from './PeoplePicker.jsx'
import c from './NewChallenge.module.css'
import s from './NewGroup.module.css'

/** Desktop: the group's row as Groups and challenges will show it. */
function Preview({ draft }) {
  const name = String(draft.name || '').trim()
  return (
    <aside className={c.preview} aria-label="How it will look">
      <h2 className={c.previewTitle}>How it will look</h2>
      <Card pad="list">
        {name ? (
          <List label="Preview">
            <ListRow
              title={name}
              subtitle={groupRowWords({ mine: true, members: 1 + (draft.members || []).length })}
              leading={<RowIcon tone="neutral" icon={<Icons.lock size={18} />} />}
            />
          </List>
        ) : (
          <p className={c.previewEmpty}>Give it a name to see it here.</p>
        )}
      </Card>
    </aside>
  )
}

export default function NewGroup() {
  const navigate = useNavigate()
  const location = useLocation()
  const phone = useIsMobile()
  const titleId = useId()
  const whyId = useId()
  const nameRef = useRef(null)
  const { session } = useAuth()
  const myDid = session?.did || null
  const sp = useSpaces()
  const { online } = useSync()
  const cameFromApp = useRef(isPushed(location))
  const [draft, setDraft] = useState({ name: '', members: [] })
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  // What a failed create found: 'none' (nothing made: the form, to try
  // again) or 'unsure' (couldn't tell: Check again first).
  const [outcome, setOutcome] = useState(null)
  // Made but not finished: createGroupSteps' result, to carry on from.
  const [half, setHalf] = useState(null)
  const [retried, setRetried] = useState(false)
  const [checkedAgain, setCheckedAgain] = useState(false)
  const before = useRef([])
  const done = useRef(false)
  // Which kind (docs/GROUPS.md): a group of its own (an Atmosphere Group on
  // the app's group host), offered where groups work and a host is set, or a
  // private group on your account (a space with a member list).
  const atg = useGroupStore()
  const [kind, setKind] = useState(() => (new URLSearchParams(location.search).get('kind') === 'own' ? 'own' : 'private'))
  const [ownDraft, setOwnDraft] = useState(false)
  useEffect(() => {
    if (atg.status !== 'off' && atg.status !== 'idle') loadHost()
  }, [atg.status])
  const canOwn = atg.status !== 'off' && atg.status !== 'idle' && !!atg.host?.url && (atg.host.domains || []).length > 0
  const own = canOwn && kind === 'own'
  const patch = useCallback((p) => {
    setOutcome(null)
    setDraft((d) => ({ ...d, ...p }))
  }, [])

  // Leaving with something typed or chosen asks first; making it never does.
  const hasDraft = (own ? ownDraft : groupDraftHasContent(draft)) && !half
  const guard = useBlocker(useCallback(() => hasDraft && !done.current, [hasDraft]))
  useEffect(() => {
    if (!hasDraft) return undefined
    const onUnload = (e) => {
      e.preventDefault()
      e.returnValue = ''
    }
    window.addEventListener('beforeunload', onUnload)
    return () => window.removeEventListener('beforeunload', onUnload)
  }, [hasDraft])

  const exit = useCallback(() => {
    if (cameFromApp.current) navigate(-1)
    else navigate(GROUPS_PATH, { replace: true })
  }, [navigate])

  const gate = spaceGate(sp, { online })
  const problem = newGroupProblem(draft, { online, supported: !!sp.supported })
  const name = String(draft.name || '').trim()
  const clean = cleanGroupDraft(draft, myDid)

  const finished = (uri) => {
    done.current = true
    pushToast(`${clean.name} is ready.`)
    navigate(groupPagePath(uri), { replace: true })
  }
  // A space that exists without everything in it: say what's missing.
  const madeButNot = (r) => {
    done.current = true
    setHalf(r)
  }
  // The spaces listed again after the space step failed: was it made?
  const tell = (listed) => {
    const found = afterFailedCreate(before.current, getSpaceState().groups, { listed })
    if (found.state === 'made') {
      setOutcome(null)
      madeButNot({ uri: found.uri, failed: 'members', pending: groupMembersToAdd(myDid, clean.members), named: false })
    } else setOutcome(found.state)
    return found.state
  }

  const create = async () => {
    if (busy) return
    if (problem) {
      setTried(true)
      if (problem.field === 'name') nameRef.current?.focus()
      return
    }
    setBusy(true)
    setOutcome(null)
    before.current = (getSpaceState().groups || []).map((g) => g.uri)
    try {
      const r = await createGroupSteps(clean)
      if (r.stale || r.unsupported) return
      if (!r.failed) return finished(r.uri)
      if (r.uri) return madeButNot(r)
      // The space step failed, but its answer may only have been lost on
      // the way back: list the spaces again before saying nothing was made.
      const listing = await refreshSpaces().catch(() => null)
      tell(!!listing?.listed)
    } finally {
      setBusy(false)
    }
  }
  const onSubmit = (e) => {
    e.preventDefault()
    create()
  }

  const finish = async () => {
    if (busy || !half) return
    setBusy(true)
    try {
      const r = await createGroupSteps(clean, half)
      if (r.stale || r.unsupported) return
      if (!r.failed) return finished(r.uri)
      setHalf({ ...r, uri: r.uri || half.uri })
      setRetried(true)
    } finally {
      setBusy(false)
    }
  }

  const checkAgain = async () => {
    if (busy) return
    setBusy(true)
    try {
      const listing = await refreshSpaces().catch(() => null)
      setCheckedAgain(tell(!!listing?.listed) === 'unsure')
    } finally {
      setBusy(false)
    }
  }

  // Whether spaces work at all, asked again (the check had no answer).
  const recheck = async () => {
    if (busy) return
    setBusy(true)
    try {
      const r = await refreshSpaces({ force: true }).catch(() => null)
      setCheckedAgain(!r?.answered)
    } finally {
      setBusy(false)
    }
  }

  // The group as it is: the people not added yet wait in its Add people
  // sheet, and the name it didn't get is ready to give it.
  const openAsIs = () => {
    const left = new Set(half?.pending || [])
    const add = (draft.members || []).filter((p) => left.has(p.did))
    navigate(groupPagePath(half.uri), { replace: true, state: { add, ...(half.named ? {} : { name: clean.name }) } })
  }

  const frame = (children, { exitLabel = 'Cancel' } = {}) => (
    <FocusScreen
      name="new-group"
      labelledBy={titleId}
      title="New group"
      exit={{ label: exitLabel, ariaLabel: exitLabel === 'Cancel' ? 'Cancel the new group' : 'Close', onClick: exit }}
      bodyClassName={c.body}
    >
      {children}
    </FocusScreen>
  )
  // A page with a title, one line and the foot's actions (the states that
  // replace the form).
  const statePage = ({ title, lede, status = '', actions, exitLabel = 'Close' }) =>
    frame(
      <div className={`${c.columns} ${s.centred}`}>
        <div className={c.form}>
          <div className={c.content}>
            <h1 id={titleId} className={c.title}>
              {title}
            </h1>
            {lede && <p className={c.lede}>{lede}</p>}
          </div>
          <div className={c.foot}>
            <p id={whyId} className={`${c.footNote} ${s.why}`} role="status">
              {status}
            </p>
            <div className={c.footRow}>{actions}</div>
          </div>
        </div>
      </div>,
      { exitLabel },
    )

  // Made, but not finished: what's missing, and the rest again.
  if (half) {
    const status = !online ? 'You’re offline. Finishing it needs a connection.' : retried ? 'It still didn’t finish. Try again in a moment.' : ''
    return statePage({
      title: 'The group is made, but not finished',
      lede: halfMadeWords({ failed: half.failed, pending: half.pending, owner: myDid, picked: clean.members.length }),
      status,
      actions: (
        <>
          <Button variant="secondary" onClick={openAsIs} disabled={busy}>
            Open it as it is
          </Button>
          <Button full onClick={finish} busy={busy} busyLabel="Finishing" disabled={!online} aria-describedby={status ? whyId : undefined}>
            Finish it
          </Button>
        </>
      ),
    })
  }

  // Couldn't tell whether the space was made: look again before another try.
  if (outcome === 'unsure') {
    const status = !online ? 'You’re offline. Checking needs a connection.' : checkedAgain ? 'Still couldn’t tell. Try again in a moment.' : ''
    return statePage({
      title: 'Couldn’t tell whether it was made',
      lede: 'The answer didn’t come back. Check again before trying once more, so you don’t end up with two groups.',
      status,
      exitLabel: 'Cancel',
      actions: (
        <Button full onClick={checkAgain} busy={busy} busyLabel="Checking" disabled={!online} aria-describedby={status ? whyId : undefined}>
          Check again
        </Button>
      ),
    })
  }

  // Spaces not known yet (a cold link): wait for the check.
  if (gate.state === 'checking') {
    return frame(
      <div className={`${c.columns} ${s.centred}`}>
        <div className={c.form}>
          <div className={c.content}>
            <h1 id={titleId} className={c.title}>
              Make a private group
            </h1>
            <Loading label="Checking whether private spaces work on this account">
              <SkeletonText lines={3} />
            </Loading>
          </div>
        </div>
      </div>,
    )
  }

  // The check had no answer (not a no): its own words, and Check again here.
  if (gate.state === 'off' && gate.reason == null) {
    const status = online && checkedAgain ? 'Still no answer. Try again in a moment.' : ''
    return statePage({
      title: 'Couldn’t check whether groups work here',
      lede: gate.after ? `${gate.line} ${gate.after}` : gate.line,
      status,
      actions: (
        <Button full onClick={recheck} busy={busy} busyLabel="Checking" disabled={!online} aria-describedby={status ? whyId : undefined}>
          Check again
        </Button>
      ),
    })
  }

  // Spaces don't work here: say so, and where the reason is.
  if (gate.state === 'off') {
    return statePage({
      title: 'Groups aren’t available here',
      lede: 'A group is a private space, and private spaces don’t work on this account yet.',
      actions: (
        <Button full href={SPACES_PATH} linkAs={Link} replace>
          See why
        </Button>
      ),
    })
  }

  const why = newGroupWhy(draft, { online, supported: !!sp.supported, tried, outcome })
  const kindPicker = canOwn ? (
    <ChoiceGroup legend="What kind of group" value={kind} onChange={setKind}>
      <ChoiceCard value="own" title={GROUP_COPY.kindGroup} description={GROUP_COPY.kindGroupSub} />
      <ChoiceCard value="private" title={GROUP_COPY.kindPrivate} description={GROUP_COPY.kindPrivateSub} />
    </ChoiceGroup>
  ) : null
  const leaveSheet = (
    <ResponsiveSheet
      open={guard.state === 'blocked'}
      onClose={() => guard.state === 'blocked' && guard.reset()}
      closeLabel="Keep setting it up"
      title={name ? `Leave without making ${name}?` : 'Leave without making it?'}
      description="What you’ve set up so far isn’t kept."
      footer={
        <>
          <Button variant="secondary" onClick={() => guard.state === 'blocked' && guard.reset()}>
            Keep going
          </Button>
          <Button
            full
            onClick={() => {
              done.current = true
              if (guard.state === 'blocked') guard.proceed()
            }}
          >
            Leave
          </Button>
        </>
      }
    />
  )
  if (own) {
    return frame(
      <>
        <div className={`${c.columns} ${s.centred}`}>
          <NewAtGroupForm
            titleId={titleId}
            kindPicker={kindPicker}
            host={atg.host}
            online={online}
            phone={phone}
            onDraft={setOwnDraft}
            onMade={({ handle, name: made }) => {
              done.current = true
              pushToast(`${made} is made.`)
              navigate(groupPagePath(handle), { replace: true })
            }}
          />
        </div>
        {leaveSheet}
      </>,
    )
  }
  return frame(
    <>
      <div className={`${c.columns} ${s.centred}`}>
        <form className={c.form} onSubmit={onSubmit} noValidate>
          <div className={c.content}>
            <h1 id={titleId} className={c.title}>
              Make a private group
            </h1>
            {kindPicker}
            <Field
              ref={nameRef}
              label="Name"
              value={draft.name}
              maxLength={GROUP_NAME_MAX}
              autoComplete="off"
              error={tried && problem?.field === 'name' ? problem.message : undefined}
              onChange={(e) => patch({ name: e.target.value })}
            />
            <PeoplePicker
              value={draft.members}
              onChange={(members) => patch({ members })}
              label="Who’s in it"
              verb="Add"
              hint="You’re in it. You can add people later too."
            />
            <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.note}>
              Members can open the group and everything in it.
            </PrivacyNote>
          </div>
          <div className={c.foot}>
            <p id={whyId} className={`${c.footNote} ${s.why}`} role="status">
              {why}
            </p>
            <div className={c.footRow}>
              <Button
                type="submit"
                full
                busy={busy}
                busyLabel="Creating"
                disabled={!online}
                kbd={phone ? undefined : 'Enter'}
                aria-describedby={why ? whyId : undefined}
              >
                {name ? `Create ${name}` : 'Create the group'}
              </Button>
            </div>
          </div>
        </form>
        {!phone && <Preview draft={draft} />}
      </div>
      {leaveSheet}
    </>,
  )
}

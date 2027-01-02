// New group or circle (D-84: a circle is the code's "private group"; plan P6.10; data-map §2.20, §6.11; not drawn: built in New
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
// each person, then its name), run by utils/groupMaking.js, which says where
// it stopped and carries on from there:
//
//   - all done: it lands on the new group's page, someone picked while it
//     was made waiting in its Add people sheet;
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
import { useCallback, useEffect, useId, useRef, useState, useSyncExternalStore } from 'react'
import { Link, useBlocker, useLocation, useNavigate } from 'react-router-dom'
import { Button, Card, ChoiceCard, ChoiceGroup, Field, Icons, List, ListRow, Loading, PrivacyNote, ResponsiveSheet, RowIcon, SkeletonText } from '../../ui'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { GROUPS_PATH, SPACES_PATH, groupPagePath, isPushed, pageHere } from '../../app/nav.js'
import { createGroupSteps, getSpaceState, refreshSpaces, useSpaces } from '../../state/spaceStore.js'
import { loadHost, loadRoom, useGroupStore } from '../../state/groupStore.js'
import { GROUP_COPY } from '../../constants/groups.js'
import NewAtGroupForm from './NewAtGroupForm.jsx'
import NoGroupRoom from './NoGroupRoom.jsx'
import { pushToast } from '../../state/toastStore.js'
import { spaceOf, useTrackers } from '../../state/trackerStore.js'
import { useOnline } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import {
  GROUP_NAME_MAX,
  cleanGroupDraft,
  groupDraftHasContent,
  groupRowWords,
  newGroupProblem,
  newGroupWhy,
  spaceGate,
  stoppedGroup,
} from '../../utils/spacesView.js'
import { groupMaker } from '../../utils/groupMaking.js'
import { roomView } from '../../utils/groupRoom.js'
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
  const online = useOnline()
  const { trackers } = useTrackers()
  const cameFromApp = useRef(isPushed(location))
  const [draft, setDraft] = useState({ name: '', members: [] })
  // The draft and account as they are when an answer lands.
  const latest = useRef({})
  latest.current = { draft, myDid }
  const [maker] = useState(() =>
    groupMaker({
      owner: () => latest.current.myDid,
      draft: () => latest.current.draft,
      groups: () => getSpaceState().groups,
      steps: createGroupSteps,
      relist: refreshSpaces,
    }),
  )
  const making = useSyncExternalStore(maker.subscribe, maker.read)
  const { outcome, half } = making
  const [tried, setTried] = useState(false)
  // Whether spaces work at all, being asked again.
  const [checking, setChecking] = useState(false)
  const [noAnswer, setNoAnswer] = useState(false)
  const busy = making.busy || checking
  const done = useRef(false)
  // Which kind (docs/GROUPS.md): a group of its own (an Atmosphere Group on
  // the app's group host), offered where groups work and a host is set, or a
  // circle on your account (a space with a member list).
  const atg = useGroupStore()
  const [kind, setKind] = useState(() => (new URLSearchParams(location.search).get('kind') === 'own' ? 'own' : 'private'))
  const [ownDraft, setOwnDraft] = useState(false)
  useEffect(() => {
    if (atg.status !== 'off' && atg.status !== 'idle') loadHost()
  }, [atg.status])
  const canOwn = atg.status !== 'off' && atg.status !== 'idle' && !!atg.host?.url && (atg.host.domains || []).length > 0
  const own = canOwn && kind === 'own'
  // Whether they may start one there now (D-73): the server's to say, each time.
  useEffect(() => {
    if (own && online) loadRoom()
  }, [own, online])
  const noRoom = own ? roomView(atg.room, { hasPrivate: trackers.some((t) => !!spaceOf(t)) }) : null
  const patch = useCallback(
    (p) => {
      maker.edited()
      setDraft((d) => ({ ...d, ...p }))
    },
    [maker],
  )

  // Leaving with something typed or chosen asks first; making it never does.
  const hasDraft = (own ? ownDraft && !noRoom : groupDraftHasContent(draft)) && !half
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

  // Made and finished: on to it, whoever was picked meanwhile still to add.
  // Left while it was made, it only says so.
  const go = (uri, here) => {
    if (!uri) return
    done.current = true
    pushToast(`${clean.name} is ready.`)
    if (!here()) return
    const add = maker.late()
    navigate(groupPagePath(uri), { replace: true, ...(add.length ? { state: { add } } : {}) })
  }

  const create = async () => {
    if (busy) return
    if (problem) {
      setTried(true)
      if (problem.field === 'name') nameRef.current?.focus()
      return
    }
    const here = pageHere()
    go(await maker.create(), here)
  }
  const onSubmit = (e) => {
    e.preventDefault()
    create()
  }

  const finish = async () => {
    const here = pageHere()
    go(await maker.finish(), here)
  }

  // Whether spaces work at all, asked again (the check had no answer).
  const recheck = async () => {
    if (busy) return
    setChecking(true)
    try {
      const r = await refreshSpaces({ force: true }).catch(() => null)
      setNoAnswer(!r?.answered)
    } finally {
      setChecking(false)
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
      title={canOwn ? 'New group or circle' : 'New circle'}
      exit={{ label: exitLabel, ariaLabel: exitLabel === 'Cancel' ? canOwn ? 'Cancel the new group or circle' : 'Cancel the new circle' : 'Close', onClick: exit }}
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

  // Made, but not finished: what's missing, and the rest again. Or it couldn't
  // tell whether it was made: look again before another try.
  const stopped = stoppedGroup(making, { owner: myDid, online })
  if (stopped) {
    return statePage({
      title: stopped.title,
      lede: stopped.line,
      status: stopped.status,
      ...(half ? {} : { exitLabel: 'Cancel' }),
      actions: (
        <>
          {half && (
            <Button variant="secondary" onClick={openAsIs} disabled={busy}>
              Open it as it is
            </Button>
          )}
          <Button
            full
            onClick={half ? finish : maker.checkAgain}
            busy={busy}
            busyLabel={stopped.busyLabel}
            disabled={!online}
            aria-describedby={stopped.status ? whyId : undefined}
          >
            {stopped.action}
          </Button>
        </>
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
              Make a circle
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
    const status = online && noAnswer ? 'Still no answer. Try again in a moment.' : ''
    return statePage({
      title: 'Couldn’t check whether circles work here',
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
      title: 'Circles aren’t available here',
      lede: 'A circle is a private space, and private spaces don’t work on this account yet.',
      actions: (
        <Button full href={SPACES_PATH} linkAs={Link} replace>
          See why
        </Button>
      ),
    })
  }

  const why = newGroupWhy(draft, { online, supported: !!sp.supported, tried, outcome })
  const kindPicker = canOwn ? (
    <ChoiceGroup legend={GROUP_COPY.kindAsk} hideLegend value={kind} onChange={setKind}>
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
            data-final=""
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
  if (own && (noRoom || (atg.room === undefined && online))) {
    return frame(
      <>
        <div className={`${c.columns} ${s.centred}`}>
          <NoGroupRoom titleId={titleId} kindPicker={kindPicker} view={noRoom} />
        </div>
        {leaveSheet}
      </>,
    )
  }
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
              {kindPicker ? GROUP_COPY.kindAsk : 'Make a circle'}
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
              Members can open the circle and everything in it.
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
                {name ? `Create ${name}` : 'Create the circle'}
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

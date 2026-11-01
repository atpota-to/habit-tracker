// Start something together (plan P5.4, P6.10; not drawn: built in the
// language of D7 to D10 and DD4) at /friends/groups/new, a flow in
// FocusLayout. Three steps on one address, then done:
//
//   1. What it counts: one of your trackers (its kind, settings and icon
//      become everyone's template: utils/challenge.js#templateFromTracker) or
//      something new (an amount, a count, yes or no, time, entries).
//   2. The rules: how it is won (the most, a target, every day), the name and
//      the dates.
//   3. Who it is for: a public challenge, or a private group (only where
//      spaces work): one you can put data in (spaceStore#writableGroups:
//      one this app made that you made or joined, or an Open Social group
//      that added this app and keeps it private) or a new one; the people
//      to invite (Bluesky's typeahead: a public challenge's allowlist, a
//      group's members, only in a group you made or a new one: anyone
//      else's group is run by whoever made it, or by its admins) and
//      whether you take part. The one privacy note leads with the picked
//      group's kind (utils/spacesView.js#pickedGroupLead).
//   Done: invite them on Bluesky (the composer, P6.14) or open it; in a
//   group you made, Copy invite link (adding someone doesn't tell them).
//
// The draft lives here only; leaving with something chosen asks first.
// Writes go through the store (createChallenge, joinChallenge,
// joinChallengeByClone) and spaceStore (createGroupSteps, addMember). Opened from
// a group's page (`location.state.group`), it starts in that group; from a
// profile's "Invite to a challenge" (`location.state.invite`, people as
// `{ did, handle, displayName }`), with them already invited.
//
// Next with something missing marks the first problem where it is (its
// field's error, or a line under How it's won) and focuses it, and the foot
// says the same words (utils/groups.js#draftProblem).
//
// Taking part binds the tracker it was built from only where it can count as
// it is (the same repo, and public for a public challenge: D-3); otherwise a
// new tracker set up the same way counts (bindsAsIs, takePartWords). A
// tracker in a private space is marked as one, and when its setup would
// leave the space (a public challenge, another group) the privacy sentence
// says so (setupLeaves).
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { useBlocker, useLocation, useNavigate } from 'react-router-dom'
import {
  AlertIcon,
  Button,
  Card,
  Checkbox,
  ChoiceCard,
  ChoiceGroup,
  Field,
  FieldLabel,
  Icons,
  List,
  ListRow,
  PrivacyNote,
  ResponsiveSheet,
  RowIcon,
  Segmented,
  Select,
  StepList,
} from '../../ui'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { GROUPS_PATH, challengePath, groupPagePath, isPushed, keepVisit } from '../../app/nav.js'
import { stepTransition } from '../../app/viewTransitions.js'
import { createChallenge, joinChallenge, joinChallengeByClone, spaceOf, updateTracker, useTrackers } from '../../state/trackerStore.js'
import { addMember, createGroupSteps, loadSpaceLabel, useSpaces, useWritableGroups } from '../../state/spaceStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { challengeInvitePayload } from '../../utils/shareText.js'
import { groupKindOf, sameRepo } from '../../utils/spaceUri.js'
import { pickedGroupLead } from '../../utils/spacesView.js'
import { kindById, kindOf, precisionOptions } from '../../utils/trackerForm.js'
import { inputMethodOf, substrateOf } from '../../constants/kinds.js'
import {
  SCRATCH_KINDS,
  bindsAsIs,
  challengeColor,
  challengeFields,
  colorTrackerFor,
  createNeedsNet,
  createNetWords,
  draftProblem,
  draftRule,
  emptyDraft,
  groupChoices,
  inviteMode,
  metricOf,
  setupLeaves,
  sourceTrackers,
  takePartWords,
  targetKind,
  winOptions,
} from '../../utils/groups.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import PeoplePicker from './PeoplePicker.jsx'
import { copyLink } from '../friends/share.js'
import s from './NewChallenge.module.css'

const DID_RE = /^did:[a-z]+:[A-Za-z0-9._:%-]+$/

/** The people a profile sent along to invite: real DIDs with a name to show, not you, once each. */
function seedInvitees(list, myDid) {
  if (!Array.isArray(list)) return []
  const seen = new Set()
  const out = []
  for (const x of list) {
    const did = typeof x?.did === 'string' ? x.did : ''
    if (!DID_RE.test(did) || did === myDid || seen.has(did) || !(x.handle || x.displayName)) continue
    seen.add(did)
    out.push({ did, handle: String(x.handle || ''), displayName: String(x.displayName || '') })
  }
  return out
}

const STEPS = [
  { id: 'what', title: 'What it counts' },
  { id: 'rules', title: 'The rules' },
  { id: 'who', title: 'Who it’s for' },
]
const TITLES = { what: 'What will it count?', rules: 'How does it work?', who: 'Who’s it for?' }
const NEXT = { what: 'Next: the rules', rules: 'Next: who it’s for' }

// What a tracker is, in the words New tracker uses (spec 2.6: never a substrate): "An amount · km", "… · A private space"
// (your own), "… · A private group" (a group is never called a space).
function sourceWords(t) {
  const kind = kindById(kindOf({ substrate: substrateOf(t), inputMethod: inputMethodOf(t) }))
  const unit = String(t.value?.unit || '').trim()
  const space = spaceOf(t)
  return [kind?.title, unit, space ? (groupKindOf(space) ? 'A private group' : 'A private space') : ''].filter(Boolean).join(' · ') || undefined
}

/** DD4's "How precise": 5 · 5.2 · 5.25, a radio Segmented (fixed for everyone once it is made). */
function Precision({ value, onChange }) {
  const id = useId()
  return (
    <div className={s.precision}>
      <FieldLabel id={id}>How precise</FieldLabel>
      <Segmented kind="radio" labelledBy={id} value={value} onChange={onChange} items={precisionOptions(value)} />
    </div>
  )
}

function WhatStep({ draft, patch, trackers }) {
  const sources = sourceTrackers(trackers)
  const kind = SCRATCH_KINDS.find((k) => k.id === draft.kind)
  return (
    <>
      <ChoiceGroup legend="Start from" hideLegend value={draft.source} onChange={(v) => patch({ source: v, win: null, target: '' })}>
        <ChoiceCard
          value="tracker"
          title="One of my trackers"
          description="How it’s set up becomes everyone’s, so all count the same way."
          disabled={!sources.length}
        />
        <ChoiceCard value="scratch" title="Something new" description="Pick what it counts. Everyone gets a tracker set up for it." />
      </ChoiceGroup>
      {draft.source === 'tracker' && (
        <ChoiceGroup
          legend="Which tracker"
          value={draft.trackerUri}
          onChange={(uri) => patch({ trackerUri: uri, win: null, target: '' })}
        >
          {sources.map((t) => (
            <ChoiceCard
              key={t.uri}
              value={t.uri}
              title={t.value?.name || 'Untitled'}
              description={sourceWords(t)}
              color={colorIdOf(t)}
              icon={<TrackerGlyph tracker={t} size={13} />}
            />
          ))}
        </ChoiceGroup>
      )}
      {draft.source === 'scratch' && (
        <>
          <ChoiceGroup legend="It counts" layout="grid" value={draft.kind} onChange={(k) => patch({ kind: k, win: null, target: '' })} className={s.kinds}>
            {SCRATCH_KINDS.map((k) => {
              const Glyph = Icons[k.icon] || Icons.amount
              return <ChoiceCard key={k.id} value={k.id} layout="tile" title={k.title} description={k.sub} icon={<Glyph size={22} />} />
            })}
          </ChoiceGroup>
          {kind && (kind.inputMethod === 'value' || kind.inputMethod === 'counter') && (
            <div className={s.pair}>
              <Field label="Unit" placeholder={kind.inputMethod === 'value' ? 'km, pages, kg' : 'glasses, push-ups'} value={draft.unit} maxLength={32} onChange={(e) => patch({ unit: e.target.value })} className={s.grow} />
              {kind.inputMethod === 'value' && <Precision value={Number(draft.scale) || 0} onChange={(v) => patch({ scale: Number(v) })} />}
            </div>
          )}
        </>
      )}
    </>
  )
}

function RulesStep({ draft, patch, metric, problem, refs }) {
  const uid = useId()
  const wins = winOptions(metric)
  const tk = targetKind(metric)
  const unit = tk === 'hours' ? 'h' : tk === 'count' ? (metric?.substrate === 'dataset' ? 'rows' : 'entries') : metric?.unit || ''
  const errorOf = (field) => (problem?.field === field ? problem.message : undefined)
  const winError = errorOf('win')
  const winErrorId = `${uid}-win-e`
  return (
    <>
      {wins.length > 0 ? (
        <div className={s.labelled}>
          <p className={s.whereLine} aria-hidden="true">
            How it’s won
          </p>
          {winError && (
            <p id={winErrorId} className={s.choiceError}>
              <AlertIcon />
              <span>{winError}</span>
            </p>
          )}
          <ChoiceGroup legend="How it’s won" hideLegend value={draft.win} onChange={(w) => patch({ win: w })}>
            {wins.map((w, i) => (
              <ChoiceCard
                key={w.id}
                ref={i === 0 ? refs.win : undefined}
                id={`${uid}-${w.id}`}
                value={w.id}
                title={w.title}
                description={w.description}
                aria-describedby={[`${uid}-${w.id}-d`, winError ? winErrorId : ''].filter(Boolean).join(' ')}
              >
                {w.id === 'reach' && draft.win === 'reach' && (
                  <Field
                    ref={refs.target}
                    label={tk === 'hours' ? 'Target, in hours' : 'Target'}
                    type="number"
                    unit={unit || undefined}
                    value={draft.target}
                    onChange={(e) => patch({ target: e.target.value })}
                    error={errorOf('target')}
                  />
                )}
              </ChoiceCard>
            ))}
          </ChoiceGroup>
        </div>
      ) : (
        <p className={s.lede}>The most steps done wins.</p>
      )}
      <Field
        ref={refs.name}
        label="Name"
        placeholder="Autumn kilometres"
        value={draft.name}
        maxLength={200}
        onChange={(e) => patch({ name: e.target.value })}
        error={errorOf('name')}
      />
      <div className={s.pair}>
        <Field ref={refs.start} label="Starts" type="date" value={draft.start} onChange={(e) => patch({ start: e.target.value })} error={errorOf('start')} className={s.grow} />
        <Field ref={refs.end} label="Ends" type="date" value={draft.end} min={draft.start || undefined} onChange={(e) => patch({ end: e.target.value })} error={errorOf('end')} className={s.grow} />
      </div>
    </>
  )
}

function WhoStep({ draft, patch, spaces, tracker, myGroups, myDid, problem, groupRef }) {
  const group = draft.where === 'group'
  const take = takePartWords(tracker, draft, spaceOf)
  const leaves = setupLeaves(tracker, draft, spaceOf)
  const setupName = tracker?.value?.name || 'your tracker'
  const groupError = problem?.field === 'group' ? problem.message : undefined
  // The group picked (null: a new one, which this app makes), and whether
  // you can add people to it: only to a group you made (or a new one).
  const picked = group && draft.group ? myGroups.find((g) => g.uri === draft.group) || null : null
  const canAdd = !group || !draft.group || inviteMode(draft.group, myDid) === 'add'
  return (
    <>
      {spaces.supported ? (
        <ChoiceGroup legend="Where it runs" value={draft.where} onChange={(w) => patch({ where: w })}>
          <ChoiceCard value="public" title="A public challenge" description="Anyone with the link can join. Names and totals show on the board." />
          {/* Once chosen, the privacy note under it says who can read the group picked, for its kind. */}
          <ChoiceCard value="group" title="A private group" description={group ? undefined : 'Only the group’s members can open it.'}>
            {group && (
              <div className={s.inner}>
                {myGroups.length > 0 && (
                  <div className={s.labelled}>
                    <span className={s.fieldLabel} aria-hidden="true">
                      Which group
                    </span>
                    <Select
                      label="Which group"
                      look="outline"
                      value={draft.group || ''}
                      onChange={(v) => patch({ group: v || null })}
                      options={[{ value: '', label: 'A new group' }, ...groupChoices(myGroups)]}
                    />
                  </div>
                )}
                {!draft.group && (
                  <Field
                    ref={groupRef}
                    label="Group name"
                    value={draft.groupName}
                    maxLength={100}
                    onChange={(e) => patch({ groupName: e.target.value })}
                    error={groupError}
                  />
                )}
              </div>
            )}
          </ChoiceCard>
        </ChoiceGroup>
      ) : (
        // One place it can run: a line, not a choice of one.
        <p className={s.whereLine}>A public challenge</p>
      )}
      {group ? (
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
          {pickedGroupLead(picked, { leaves, setupName })}
        </PrivacyNote>
      ) : (
        <PrivacyNote kind="public">
          {leaves ? `The challenge, its board and who joined are public, and so is how ${setupName} is set up.` : 'The challenge, its board and who joined are public.'}
        </PrivacyNote>
      )}
      {canAdd ? (
        <PeoplePicker
          value={draft.invitees}
          onChange={(v) => patch({ invitees: v })}
          label={group ? 'Add people' : 'Invite people'}
          verb={group ? 'Add' : 'Invite'}
          hint={group ? 'They become members of the group.' : 'Only the people you invite, and you, count on the board. Leave it empty to let anyone join.'}
        />
      ) : (
        <p className={s.hint}>{picked?.kind === 'hosted' ? 'The group’s admins decide who’s in it.' : 'Only the person who made the group can add people.'}</p>
      )}
      <Checkbox label={take.label} description={draft.takePart && take.description ? take.description : undefined} checked={draft.takePart} onChange={(e) => patch({ takePart: e.target.checked })} />
    </>
  )
}

function Preview({ draft, trackers }) {
  const fields = challengeFields(draft, { trackers })
  const tracker = draft.source === 'tracker' ? trackers.find((t) => t.uri === draft.trackerUri) : null
  // The glyph is the tracker you'll count it with: the one it was built from
  // when that one counts as it is (as making it binds it), else none, so a
  // streak wears what its own setup makes (ChallengeIcon), which is what
  // taking part with a new tracker set up for it gets, and what Groups shows
  // when you don't take part.
  const counted = draft.takePart && tracker && bindsAsIs(tracker, draft, spaceOf) ? tracker : null
  const rule = draftRule(draft, { trackers })
  const name = String(draft.name || '').trim()
  return (
    <aside className={s.preview} aria-label="How it will look">
      <h2 className={s.previewTitle}>How it will look</h2>
      <Card pad="list">
        {fields && name ? (
          <List label="Preview">
            <ListRow
              title={name}
              subtitle={rule || undefined}
              leading={<RowIcon color={challengeColor({ uri: 'draft', value: fields }, tracker)} icon={<ChallengeIcon challenge={{ value: fields }} tracker={counted} />} />}
            />
          </List>
        ) : (
          <p className={s.previewEmpty}>Pick what it counts and give it a name to see it here.</p>
        )}
      </Card>
    </aside>
  )
}

export default function NewChallenge() {
  const navigate = useNavigate()
  const location = useLocation()
  const phone = useIsMobile()
  const now = useMinute()
  const titleId = useId()
  const refs = { win: useRef(null), target: useRef(null), name: useRef(null), start: useRef(null), end: useRef(null), group: useRef(null) }
  const { session } = useAuth()
  const { trackers } = useTrackers()
  const spaces = useSpaces()
  const { online } = useSync()
  const cameFromApp = useRef(isPushed(location))
  // From a group's page: start in that group. From a profile: with them invited.
  const [draft, setDraft] = useState(() => {
    const d = { ...emptyDraft(new Date()), invitees: seedInvitees(location.state?.invite, session?.did || null) }
    const g = location.state?.group
    return typeof g === 'string' && g ? { ...d, where: 'group', group: g } : d
  })
  const [step, setStep] = useState('what')
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const [made, setMade] = useState(null)
  const done = useRef(false)
  const patch = useCallback((p) => setDraft((d) => ({ ...d, ...p })), [])
  // A new step starts unmarked, unless Create sent you back to a problem on it.
  const keepTried = useRef(false)
  const focusField = useRef(null)
  useEffect(() => {
    if (keepTried.current) keepTried.current = false
    else setTried(false)
    const field = focusField.current
    focusField.current = null
    if (field) requestAnimationFrame(() => refs[field]?.current?.focus())
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [step])

  const metric = metricOf(draft, trackers)
  // What Create needs the network for in a group ('group' | 'people' | null).
  const netNeed = createNeedsNet(draft, session?.did || null)
  const tracker = draft.source === 'tracker' ? trackers.find((t) => t.uri === draft.trackerUri) || null : null
  // The groups a challenge can be put in (spaceStore#writableGroups): both kinds.
  const writable = useWritableGroups()
  const myGroups = useMemo(
    () => writable.map((g) => ({ uri: g.uri, skey: g.skey, kind: g.kind, open: !!g.open, name: spaces.labelsBySpace?.[g.uri] || g.name || '' })),
    [writable, spaces.labelsBySpace],
  )
  // The groups' names: read here too, since this flow opens without the
  // Groups screen (which reads them for its rows) having been visited. A
  // group host's names come with the host's answer.
  const unnamed = writable
    .filter((g) => g.kind === 'own' && spaces.labelsBySpace?.[g.uri] === undefined)
    .map((g) => g.uri)
    .join(' ')
  useEffect(() => {
    for (const uri of unnamed ? unnamed.split(' ') : []) loadSpaceLabel(uri).catch(() => {})
  }, [unnamed])
  // A group it opened with that can't take a challenge (closed to you, or a
  // group host's opened to anyone) reads as unpicked, once the groups are
  // known: the host's word on its groups included.
  const pickable = !draft.group || myGroups.some((g) => g.uri === draft.group)
  const groupsKnown = spaces.status === 'ready' && spaces.hosted?.status !== 'loading'
  useEffect(() => {
    if (!pickable && groupsKnown) patch({ group: null })
  }, [pickable, groupsKnown, patch])
  const index = STEPS.findIndex((x) => x.id === step)

  const hasDraft = !!draft.source && !made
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
    // Opened cold, Groups and challenges takes its place as the visit's first page (keepVisit), so its Back stays in the app.
    else navigate(GROUPS_PATH, { replace: true, state: keepVisit(location) })
  }, [navigate, location])

  const create = async () => {
    setBusy(true)
    try {
      const displayName = session?.displayName || undefined
      let space = null
      const people = draft.invitees || []
      if (draft.where === 'group') {
        // Only making a group, or adding people to yours, needs the network
        // now; a challenge in an existing group queues like any write.
        if (!online && netNeed) {
          pushToast(createNetWords(netNeed), 'error')
          return
        }
        if (draft.group && !pickable) {
          pushToast('You can’t start a challenge in that group.', 'error')
          return
        }
        if (draft.group) {
          space = draft.group
          // Only a group you made takes people from here (its owner adds them).
          if (inviteMode(space, session?.did || null) === 'add') for (const p of people) await addMember(space, p.did)
        } else {
          // A new group, step by step (space, name, people): a group made part
          // way is still yours, listed, and finished from its page.
          const r = await createGroupSteps({ name: String(draft.groupName || '').trim(), members: people.map((p) => p.did) })
          if (r.stale || r.unsupported) return
          if (!r.uri) {
            pushToast('Couldn’t make the group.', 'error')
            return
          }
          if (r.failed === 'name') pushToast('The group was made, but its name didn’t save. Name it from its page.', 'error')
          else if (r.failed === 'members') pushToast('The group was made, but not everyone was added. Add them from its page.', 'error')
          space = r.uri
        }
        if (!space) return
      }
      const fields = challengeFields(draft, { trackers, myDid: session?.did || null })
      const challenge = await createChallenge(fields, { space })
      if (draft.takePart) {
        // The leak rule (utils/spaceUri.js#sameRepo, over the records' spaces, never their URIs): a
        // public place may only name a public tracker, a group's only one in that group.
        if (tracker && bindsAsIs(tracker, draft, spaceOf) && sameRepo({ space: spaceOf(tracker) }, { space: spaceOf(challenge) })) {
          await joinChallenge({ challengeUri: challenge.uri, trackerUri: tracker.uri, substrate: fields.substrate, joinedVia: 'bind', displayName })
        } else {
          // The copy wears the colour the challenge shows, so it looks the same once you're in.
          const color = challengeColor(challenge, colorTrackerFor(challenge, null, trackers, spaceOf))
          const copy = await joinChallengeByClone(challenge, displayName)
          if (copy && color && color !== 'grey' && !copy.value?.color) await updateTracker(copy, { color })
        }
      }
      done.current = true
      setMade(challenge)
    } finally {
      setBusy(false)
    }
  }

  // Steps live in state: the step slides the way it goes (app/viewTransitions.js).
  const moveTo = (id) => stepTransition(STEPS.findIndex((x) => x.id === id) < index ? 'back' : 'forward', () => setStep(id))

  // The last step checks everything before it makes anything.
  const problem = draftProblem(draft, { trackers, now, step: step === 'who' ? 'all' : step })
  const blocker = problem?.message || ''
  const shown = tried ? problem : null
  const onSubmit = (e) => {
    e.preventDefault()
    if (problem) {
      setTried(true)
      if (problem.step !== step) {
        // A problem on an earlier step (only the last step checks them all): go back to it, marked.
        keepTried.current = true
        focusField.current = problem.field
        moveTo(problem.step)
      } else refs[problem.field]?.current?.focus()
      return
    }
    if (step === 'who') create()
    else moveTo(STEPS[index + 1].id)
  }

  const steps = STEPS.map((st, i) => ({
    id: st.id,
    title: st.title,
    state: made ? 'done' : i < index ? 'done' : i === index ? 'current' : 'todo',
    value:
      i < index
        ? st.id === 'what'
          ? tracker?.value?.name || SCRATCH_KINDS.find((k) => k.id === draft.kind)?.title
          : st.id === 'rules'
            ? draftRule(draft, { trackers })
            : undefined
        : undefined,
    onSelect: !made && i < index ? () => moveTo(st.id) : undefined,
  }))

  const progress =
    phone && !made
      ? {
          total: STEPS.length,
          current: index + 1,
          states: STEPS.map((_, i) => (i < index ? 'done' : 'todo')),
          ariaLabel: 'Start something together progress',
          valueText: `Step ${index + 1} of ${STEPS.length}`,
        }
      : undefined

  const name = String(draft.name || '').trim()

  if (made) {
    const v = made.value || {}
    const people = draft.invitees || []
    const space = spaceOf(made)
    const group = !!space
    // A group you made: the link the people you added open to join (adding someone doesn't tell them).
    const yours = group && inviteMode(space, session?.did || null) === 'add'
    // Started on the visit's first page, the challenge's page is still the first (keepVisit): its Back goes to Groups and challenges.
    const open = () => navigate(challengePath(made.uri), { replace: true, state: keepVisit(location) })
    return (
      <FocusScreen name="new-challenge" labelledBy={titleId} title="Start something together" exit={{ label: 'Close', ariaLabel: 'Close', onClick: open }} bodyClassName={s.body}>
        <div className={s.columns}>
          {/* The steps stay where they were, all done, so the page doesn't jump. */}
          <div className={s.steps}>
            <StepList steps={steps} label="Steps" />
          </div>
          <div className={s.form}>
            <div className={s.content}>
              <h1 id={titleId} className={s.title}>
                {v.name || 'It'} is ready
              </h1>
              <p className={s.lede}>
                {group
                  ? // Made offline it waits in the outbox: nobody else sees it until it syncs.
                    online
                    ? 'The group’s members can open it now.'
                    : 'The group’s members can open it once it syncs.'
                  : people.length
                    ? 'Post the invite so they hear about it. It mentions them on Bluesky.'
                    : 'Share it to Bluesky so people can find it.'}
              </p>
            </div>
            <div className={s.foot}>
              {!group && (
                <p id={`${titleId}-net`} className={s.footNote} role="status">
                  {online ? null : 'Sharing to Bluesky needs a connection.'}
                </p>
              )}
              {yours && people.length > 0 && <p className={s.footNote}>{SPACE_COPY.inviteSend}</p>}
              <div className={s.footRow}>
                {!group && (
                  <Button variant={phone ? 'secondary' : 'outline'} onClick={open}>
                    Open it
                  </Button>
                )}
                {yours && (
                  <Button variant={phone ? 'secondary' : 'outline'} onClick={() => copyLink(`${window.location.origin}${groupPagePath(space)}`, 'Invite link')}>
                    Copy invite link
                  </Button>
                )}
                {group ? (
                  <Button full onClick={open}>
                    Open it
                  </Button>
                ) : (
                  <Button
                    full
                    // Offline it stays in reach and the line above says why (architecture rule 8).
                    aria-disabled={!online || undefined}
                    aria-describedby={!online ? `${titleId}-net` : undefined}
                    onClick={() => {
                      if (online) openBskyCompose(challengeInvitePayload({ challenge: made, mentions: people, session }))
                    }}
                  >
                    {people.length ? 'Write the invite post' : 'Share to Bluesky'}
                  </Button>
                )}
              </div>
            </div>
          </div>
          {!phone && <Preview draft={draft} trackers={trackers} />}
        </div>
      </FocusScreen>
    )
  }

  const last = step === 'who'
  // Offline, Create stays in reach and the line above it says why, before it is pressed (architecture rule 8).
  const netLine = last && !online ? createNetWords(netNeed) : ''
  const describedBy = [tried && blocker ? `${titleId}-why` : '', netLine ? `${titleId}-net` : ''].filter(Boolean).join(' ') || undefined
  return (
    <FocusScreen
      name="new-challenge"
      labelledBy={titleId}
      title="Start something together"
      step={`${index + 1} of ${STEPS.length}`}
      progress={progress}
      exit={{ label: 'Cancel', ariaLabel: 'Cancel starting something together', onClick: exit }}
      bodyClassName={s.body}
    >
      <div className={s.columns}>
        <div className={s.steps}>
          <StepList steps={steps} label="Steps" />
        </div>
        <form className={s.form} onSubmit={onSubmit} noValidate>
          <div className={s.content} data-step>
            <h1 id={titleId} className={s.title}>
              {TITLES[step]}
            </h1>
            {step === 'what' && <WhatStep draft={draft} patch={patch} trackers={trackers} />}
            {step === 'rules' && <RulesStep draft={draft} patch={patch} metric={metric} problem={shown} refs={refs} />}
            {step === 'who' && <WhoStep draft={draft} patch={patch} spaces={spaces} tracker={tracker} myGroups={myGroups} myDid={session?.did || null} problem={shown} groupRef={refs.group} />}
          </div>
          <div className={s.foot}>
            {tried && blocker && (
              <p id={`${titleId}-why`} className={s.footNote} role="status">
                {blocker}
              </p>
            )}
            {netLine && (
              <p id={`${titleId}-net`} className={s.footNote} role="status">
                {netLine}
              </p>
            )}
            <div className={s.footRow}>
              {index > 0 && (
                <Button variant={phone ? 'secondary' : 'outline'} onClick={() => moveTo(STEPS[index - 1].id)}>
                  Back
                </Button>
              )}
              <Button
                type="submit"
                full
                busy={busy}
                busyLabel="Creating"
                kbd={phone ? undefined : 'Enter'}
                aria-disabled={netLine ? true : undefined}
                aria-describedby={describedBy}
              >
                {last ? (name ? `Create ${name}` : 'Create it') : NEXT[step]}
              </Button>
            </div>
          </div>
        </form>
        {!phone && <Preview draft={draft} trackers={trackers} />}
      </div>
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
    </FocusScreen>
  )
}

// Start something together (plan P5.4, P6.10; not drawn: built in the
// language of D7 to D10 and DD4) at /friends/groups/new, a flow in
// FocusLayout. Three steps on one address, then done:
//
//   1. What it counts: one of your trackers (its kind, settings and icon
//      become everyone's template: utils/challenge.js#templateFromTracker) or
//      something new (an amount, a count, yes or no, time, entries).
//   2. The rules: how it is won (the most, a target, every day), the name and
//      the dates.
//   3. Who it is for: a public challenge, or a private group (a space, only
//      where spaces work: an existing group of yours or a new one), the
//      people to invite (Bluesky's typeahead: a public challenge's
//      allowlist, a group's members) and whether you take part.
//   Done: invite them on Bluesky (the composer, P6.14) or open it.
//
// The draft lives here only; leaving with something chosen asks first.
// Writes go through the store (createChallenge, joinChallenge,
// joinChallengeByClone) and spaceStore (createGroup, addMember).
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { useBlocker, useLocation, useNavigate } from 'react-router-dom'
import {
  Button,
  Card,
  Checkbox,
  ChoiceCard,
  ChoiceGroup,
  Field,
  Icons,
  List,
  ListRow,
  PrivacyNote,
  ResponsiveSheet,
  RowIcon,
  Select,
  StepList,
} from '../../ui'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { GROUPS_PATH, challengePath } from '../../app/nav.js'
import { createChallenge, joinChallenge, joinChallengeByClone, spaceOf, updateTracker, useTrackers } from '../../state/trackerStore.js'
import { addMember, createGroup, useSpaces } from '../../state/spaceStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { challengeInvitePayload } from '../../utils/shareText.js'
import { sameRepo } from '../../utils/spaceUri.js'
import { kindById, kindOf } from '../../utils/trackerForm.js'
import { inputMethodOf, substrateOf } from '../../constants/kinds.js'
import {
  PRECISION,
  SCRATCH_KINDS,
  challengeColor,
  challengeFields,
  colorTrackerFor,
  draftBlocker,
  draftRule,
  emptyDraft,
  metricOf,
  sourceTrackers,
  targetKind,
  winOptions,
} from '../../utils/groups.js'
import { TrackerGlyph, colorOf } from '../tracker/TrackerIcon.jsx'
import PeoplePicker from './PeoplePicker.jsx'
import s from './NewChallenge.module.css'

const STEPS = [
  { id: 'what', title: 'What it counts' },
  { id: 'rules', title: 'The rules' },
  { id: 'who', title: 'Who it’s for' },
]
const TITLES = { what: 'What will it count?', rules: 'How does it work?', who: 'Who’s it for?' }
const NEXT = { what: 'Next: the rules', rules: 'Next: who it’s for' }

// What a tracker is, in the words New tracker uses (spec 2.6: never a substrate): "An amount · km".
function sourceWords(t) {
  const kind = kindById(kindOf({ substrate: substrateOf(t), inputMethod: inputMethodOf(t) }))
  const unit = String(t.value?.unit || '').trim()
  return [kind?.title, unit].filter(Boolean).join(' · ') || undefined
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
              color={colorOf(t)}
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
              {kind.inputMethod === 'value' && (
                <div className={s.precision}>
                  <span className={s.fieldLabel} aria-hidden="true">
                    How precise
                  </span>
                  <Select label="How precise" look="sunken" value={String(draft.scale || 0)} onChange={(v) => patch({ scale: Number(v) })} options={PRECISION} />
                </div>
              )}
            </div>
          )}
        </>
      )}
    </>
  )
}

function RulesStep({ draft, patch, metric, tried, nameRef }) {
  const wins = winOptions(metric)
  const tk = targetKind(metric)
  const unit = tk === 'hours' ? 'h' : tk === 'count' ? (metric?.substrate === 'dataset' ? 'rows' : 'entries') : metric?.unit || ''
  const nameError = tried && !String(draft.name || '').trim() ? 'Give it a name.' : undefined
  const dateError = tried && draft.end && draft.start && draft.end < draft.start ? 'The end is before the start.' : undefined
  return (
    <>
      {wins.length > 0 ? (
        <ChoiceGroup legend="How it’s won" value={draft.win} onChange={(w) => patch({ win: w })}>
          {wins.map((w) => (
            <ChoiceCard key={w.id} value={w.id} title={w.title} description={w.description}>
              {w.id === 'reach' && draft.win === 'reach' && (
                <Field
                  label={tk === 'hours' ? 'Target, in hours' : 'Target'}
                  type="number"
                  unit={unit || undefined}
                  value={draft.target}
                  onChange={(e) => patch({ target: e.target.value })}
                  error={tried && !(Number(draft.target) > 0) ? 'Set a target above 0.' : undefined}
                />
              )}
            </ChoiceCard>
          ))}
        </ChoiceGroup>
      ) : (
        <p className={s.lede}>The most steps done wins.</p>
      )}
      <Field
        ref={nameRef}
        label="Name"
        placeholder="Autumn kilometres"
        value={draft.name}
        maxLength={200}
        onChange={(e) => patch({ name: e.target.value })}
        error={nameError}
      />
      <div className={s.pair}>
        <Field label="Starts" type="date" value={draft.start} onChange={(e) => patch({ start: e.target.value })} className={s.grow} />
        <Field label="Ends" type="date" value={draft.end} min={draft.start || undefined} onChange={(e) => patch({ end: e.target.value })} error={dateError} className={s.grow} />
      </div>
    </>
  )
}

/** Can the tracker it is built from count as it is, where the challenge will live (the leak rule: same repo)? */
function bindsHere(tracker, draft) {
  if (!tracker) return false
  const at = spaceOf(tracker) || null
  if (draft.where !== 'group') return !at
  return !!draft.group && at === draft.group
}

function WhoStep({ draft, patch, spaces, tracker, myGroups }) {
  const group = draft.where === 'group'
  const binds = bindsHere(tracker, draft)
  const offProfile = binds && !group && tracker.value?.visibility !== 'public'
  const takeLabel = binds ? `Take part, counting ${tracker.value?.name || 'your tracker'}` : 'Take part with a tracker set up for it'
  return (
    <>
      <ChoiceGroup legend="Where it runs" value={draft.where} onChange={(w) => patch({ where: w })}>
        <ChoiceCard value="public" title="A public challenge" description="Anyone with the link can join. Names and totals show on the board." />
        {spaces.supported && (
          <ChoiceCard value="group" title="A private group" description="Only the people you add can open it.">
            {group && (
              <div className={s.inner}>
                {myGroups.length > 0 && (
                  <div className={s.precision}>
                    <span className={s.fieldLabel} aria-hidden="true">
                      Which group
                    </span>
                    <Select
                      label="Which group"
                      look="outline"
                      value={draft.group || ''}
                      onChange={(v) => patch({ group: v || null })}
                      options={[{ value: '', label: 'A new group' }, ...myGroups.map((g) => ({ value: g.uri, label: g.name || 'A private group' }))]}
                    />
                  </div>
                )}
                {!draft.group && <Field label="Group name" placeholder="Morning run crew" value={draft.groupName} maxLength={100} onChange={(e) => patch({ groupName: e.target.value })} />}
              </div>
            )}
          </ChoiceCard>
        )}
      </ChoiceGroup>
      {group ? (
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
          Only members can open a group.
        </PrivacyNote>
      ) : (
        <PrivacyNote kind="public">The challenge, its board and who joined are public.</PrivacyNote>
      )}
      <PeoplePicker
        value={draft.invitees}
        onChange={(v) => patch({ invitees: v })}
        label={group ? 'Add people' : 'Invite people'}
        hint={group ? 'They become members of the group.' : 'Only the people you invite, and you, count on the board. Leave it empty to let anyone join.'}
      />
      <Checkbox
        label={takeLabel}
        description={draft.takePart && offProfile ? `${tracker.value?.name} is off your profile; its totals for this challenge show on the board.` : undefined}
        checked={draft.takePart}
        onChange={(e) => patch({ takePart: e.target.checked })}
      />
    </>
  )
}

function Preview({ draft, trackers }) {
  const fields = challengeFields(draft, { trackers })
  const tracker = draft.source === 'tracker' ? trackers.find((t) => t.uri === draft.trackerUri) : null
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
              leading={<RowIcon color={challengeColor({ uri: 'draft', value: fields }, tracker)} icon={<Icons.trophy size={20} />} />}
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
  const nameRef = useRef(null)
  const { session } = useAuth()
  const { trackers } = useTrackers()
  const spaces = useSpaces()
  const { online } = useSync()
  const cameFromApp = useRef(location.key !== 'default')
  const [draft, setDraft] = useState(() => emptyDraft(new Date()))
  const [step, setStep] = useState('what')
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const [made, setMade] = useState(null)
  const done = useRef(false)
  const patch = useCallback((p) => setDraft((d) => ({ ...d, ...p })), [])
  useEffect(() => setTried(false), [step])

  const metric = metricOf(draft, trackers)
  const tracker = draft.source === 'tracker' ? trackers.find((t) => t.uri === draft.trackerUri) || null : null
  const myGroups = useMemo(
    () => (spaces.groups || []).filter((g) => g.mine).map((g) => ({ uri: g.uri, name: spaces.labelsBySpace?.[g.uri] || '' })),
    [spaces.groups, spaces.labelsBySpace],
  )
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
    else navigate(GROUPS_PATH, { replace: true })
  }, [navigate])

  const create = async () => {
    setBusy(true)
    try {
      const displayName = session?.displayName || undefined
      let space = null
      const people = draft.invitees || []
      if (draft.where === 'group') {
        if (!online) {
          pushToast('Making a private group needs a connection.', 'error')
          return
        }
        if (draft.group) {
          space = draft.group
          for (const p of people) await addMember(space, p.did)
        } else {
          space = await createGroup({ name: String(draft.groupName || '').trim(), members: people.map((p) => p.did) })
        }
        if (!space) return
      }
      const fields = challengeFields(draft, { trackers, myDid: session?.did || null })
      const challenge = await createChallenge(fields, { space })
      if (draft.takePart) {
        if (tracker && bindsHere(tracker, draft) && sameRepo(tracker.uri, challenge.uri)) {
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

  // The last step checks everything before it makes anything.
  const blocker = draftBlocker(draft, { trackers, now, step: step === 'who' ? 'all' : step })
  const onSubmit = (e) => {
    e.preventDefault()
    if (blocker) {
      setTried(true)
      if (step === 'rules' && !String(draft.name || '').trim()) nameRef.current?.focus()
      return
    }
    if (step === 'who') create()
    else setStep(STEPS[index + 1].id)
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
    onSelect: !made && i < index ? () => setStep(st.id) : undefined,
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
    const group = !!spaceOf(made)
    const open = () => navigate(challengePath(made.uri), { replace: true })
    return (
      <FocusScreen name="new-challenge" labelledBy={titleId} title="Start something together" exit={{ label: 'Close', ariaLabel: 'Close', onClick: open }} bodyClassName={s.body}>
        <div className={s.columns}>
          <div className={s.form}>
            <div className={s.content}>
              <h1 id={titleId} className={s.title}>
                {v.name || 'It'} is ready
              </h1>
              <p className={s.lede}>
                {group
                  ? 'The group’s members can open it now.'
                  : people.length
                    ? 'Post the invite so they hear about it. It mentions them on Bluesky.'
                    : 'Share it on Bluesky so people can find it, or send them the link.'}
              </p>
            </div>
            <div className={s.foot}>
              <div className={s.footRow}>
                {!group && (
                  <Button variant={phone ? 'secondary' : 'outline'} onClick={open}>
                    Open it
                  </Button>
                )}
                {group ? (
                  <Button full onClick={open}>
                    Open the challenge
                  </Button>
                ) : (
                  <Button
                    full
                    disabled={!online}
                    onClick={() => {
                      openBskyCompose(challengeInvitePayload({ challenge: made, mentions: people, session }))
                    }}
                  >
                    {people.length ? 'Write the invite post' : 'Share on Bluesky'}
                  </Button>
                )}
              </div>
            </div>
          </div>
        </div>
      </FocusScreen>
    )
  }

  const last = step === 'who'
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
          <div className={s.content}>
            <h1 id={titleId} className={s.title}>
              {TITLES[step]}
            </h1>
            {step === 'what' && <WhatStep draft={draft} patch={patch} trackers={trackers} />}
            {step === 'rules' && <RulesStep draft={draft} patch={patch} metric={metric} tried={tried} nameRef={nameRef} />}
            {step === 'who' && <WhoStep draft={draft} patch={patch} spaces={spaces} tracker={tracker} myGroups={myGroups} />}
          </div>
          <div className={s.foot}>
            {tried && blocker && (
              <p id={`${titleId}-why`} className={s.footNote} role="status">
                {blocker}
              </p>
            )}
            <div className={s.footRow}>
              {index > 0 && (
                <Button variant={phone ? 'secondary' : 'outline'} onClick={() => setStep(STEPS[index - 1].id)}>
                  Back
                </Button>
              )}
              <Button type="submit" full busy={busy} busyLabel="Creating" aria-describedby={tried && blocker ? `${titleId}-why` : undefined}>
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

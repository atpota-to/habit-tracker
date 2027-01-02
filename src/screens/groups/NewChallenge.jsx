// Start something together (plan P5.4, P6.10; not drawn: built in the
// language of D7 to D10 and DD4) at /friends/groups/new, a flow in
// FocusLayout. Three steps on one address, then done:
//
//   1. What it counts: one of your trackers (its kind, settings and icon
//      become everyone's template: utils/challenge.js#templateFromTracker) or
//      something new, every kind New tracker has but a game (D-57). An amount,
//      a count, yes or no, time and entries take a unit at most; the others
//      (a rating, a workout, a form, a project, Books, Films, Coffee, another app's
//      records) are set up with New tracker's own editors over a draft of
//      their own (utils/challengeMake.js).
//   2. The rules: what a form or a workout is raced on (its distance, its
//      rows…), how it is won (the most, a target, or on days: the longest
//      streak, or the most weeks or months with enough days done, D-67), the
//      name and the dates, which are whole weeks or months for one won on them
//      until someone picks others.
//   3. Who it is for: a public challenge, or a group or circle (a space, only
//      where spaces work: one of yours or a new circle, D-84), the
//      people to invite (PeoplePicker: a public challenge's
//      allowlist, a group's members) and whether you take part.
//   Done: invite them on Bluesky (the composer, P6.14) or open it.
//
// The draft lives here only; leaving with something chosen asks first.
// Writes go through the store (createChallenge, joinChallenge,
// joinChallengeByClone) and spaceStore (createGroupSteps, addMember). A new
// group is made as New group makes one (utils/groupMaking.js): where that
// stops part way, a line under its name says what is missing, the next press
// goes on with the same group, and the challenge waits until everyone still
// picked is in it. Opened from
// a group's page (`location.state.group`), it starts in that group; from a
// profile's "Invite to a challenge" (`location.state.invite`, people as
// `{ did, handle, displayName }`), with them already invited.
//
// Next with something missing marks the first problem where it is (its
// field's error, or a line under How it's won) and focuses it, and the foot
// says the same words (utils/groups.js#draftProblem).
//
// Taking part counts it with a tracker of yours that can, or a new one
// (utils/groups.js#countModel, as the Join sheet offers them): the one it was
// built from where it can count as it is, and for a group one of your public
// trackers can (D-57). The choice is there only when there is one. A
// tracker in a private space is marked as one, and when its setup would
// leave the space (a public challenge, another group) the privacy sentence
// says so (setupLeaves).
//
// In the account that hosts the community challenges (D-81,
// constants/community.js) a public one is one of those, unless someone is
// invited: the same flow in those words, with what it is about beside its
// name, and Take part off until it is asked for.
//
// Units (D-24, P8.1; no artboard, built from Select and Button): an amount
// from scratch can measure (Measures: Something else, or a distance, a
// weight…). Measured, its template names the dimension in the base unit and
// never pins one, so everyone types and reads in their own units (D-25):
// there is no Unit to pick and no precision, and the target is typed in the
// maker's unit (utils/groups.js#metricTarget, goalForWin). A unit typed under
// Something else that the app knows is offered as one, never applied.
import { useCallback, useEffect, useId, useImperativeHandle, useMemo, useRef, useState, useSyncExternalStore } from 'react'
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
  ScrollFoot,
  Segmented,
  Select,
  StepList,
  Stepper,
  TextArea,
} from '../../ui'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { GROUPS_PATH, challengePath, isPushed } from '../../app/nav.js'
import { stepTransition } from '../../app/viewTransitions.js'
import { createChallenge, joinChallenge, joinChallengeByClone, spaceOf, updateTracker, useTrackers } from '../../state/trackerStore.js'
import { addMember, createGroupSteps, getSpaceState, loadSpaceLabel, refreshSpaces, useSpaces } from '../../state/spaceStore.js'
import { openInvite } from '../../app/overlays.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useOnline } from '../../state/syncStore.js'
import { COMMUNITY_OWNER_DID } from '../../constants/community.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useStartGroups } from '../../hooks/useStartGroups.js'
import { isCommunity } from '../../utils/community.js'
import { COMMUNITY_COPY } from '../../utils/communityView.js'
import { challengeInvitePayload } from '../../utils/shareText.js'
import { challengeTarget } from '../../utils/inviteTargets.js'
import { groupMaker, unfinished } from '../../utils/groupMaking.js'
import { newGroupWhy, stoppedGroup } from '../../utils/spacesView.js'
import { trackersFullWords } from '../../utils/limits.js'
import { viewerLocale } from '../../utils/format.js'
import { builtFrom, editedMake, makeFor, makeProblem } from '../../utils/challengeMake.js'
import { kindById, kindOf, precisionOptions } from '../../utils/trackerForm.js'
import { inputMethodOf, substrateOf } from '../../constants/kinds.js'
import { DIMENSIONS, recogniseUnit } from '../../utils/units.js'
import { SportGrid } from '../create/Steps.jsx'
import { MEASURE_OPTIONS, measureOfferWords } from '../tracker/settings/FieldsEditor.jsx'
import { KindConfig, UnitPrecision } from '../tracker/settings/InputFields.jsx'
import { figureUnit, isMeasured } from '../../utils/figures.js'
import { isWorkout, sportOf } from '../../utils/workout.js'
import {
  ABOUT_MAX,
  WITH_TARGET,
  SCRATCH_KINDS,
  STREAK_EVERY,
  cardOf,
  challengeColor,
  challengeFields,
  colorTrackerFor,
  countChoices,
  countModel,
  datesNote,
  draftCount,
  draftDoers,
  draftProblem,
  draftRule,
  draftSource,
  draftStreak,
  emptyDraft,
  groupChoices,
  metricOf,
  metricTarget,
  pickOn,
  scratchKind,
  setupLeaves,
  sourceTrackers,
  targetKind,
  winOptions,
  winPatch,
} from '../../utils/groups.js'
import { NEED_MAX } from '../../utils/challengeStreaks.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import DayTrackers from '../challenge/DayTrackers.jsx'
import PeoplePicker from './PeoplePicker.jsx'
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

// What it counts changed: how it's won and what it's counted with are asked again, and dates that went with how it was won go back.
const startOver = (draft, change, now) => winPatch(draft, { ...change, count: null, win: null, target: '', countWith: null }, now)

// What a tracker is, in the words New tracker uses (spec 2.6: never a substrate): "An amount · km", "… · A private space".
// A workout (D-28) is its own kind, in its distance's unit ("A workout · km", a swim's "m").
// One that fills itself in says so ("From another app · plays"), Books, Films and Coffee where they are kept (D-31).
function sourceWords(t) {
  const kind = kindById(kindOf({ substrate: substrateOf(t), inputMethod: inputMethodOf(t), connection: t.value?.connection, config: { entryMode: t.value?.entryMode } }))
  if (kind?.library) return kind.sub
  // A measured one in the unit you read it in ("mi"), never its stored base.
  const unit = isMeasured(t) ? figureUnit(t) : isWorkout(t) ? workoutUnit(t) : String(t.value?.unit || '').trim()
  return [kind?.title, unit, spaceOf(t) ? 'A private space' : ''].filter(Boolean).join(' · ') || undefined
}

// A workout's distance in the unit you read it in, or '' when it has no distance column.
const workoutUnit = (t) => (isMeasured(t, { field: 'distance' }) ? figureUnit(t, { field: 'distance' }) : '')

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

// A kind with a setup of its own, edited with New tracker's editors. `form` is
// the shape they take, `shared` what a challenge leaves out of them.
const NO_KEYS = new Set()

function MakeFields({ make, onMake, tried, phone, online, fieldRef }) {
  const box = useRef(null)
  // A problem with it puts focus on the first thing to fill in or pick.
  useImperativeHandle(fieldRef, () => ({ focus: () => box.current?.querySelector('input:not([disabled]), textarea, select, button')?.focus() }), [])
  const k = kindOf(make)
  // Its first control shows as it appears, under a grid of twelve (New tracker's sports do the same).
  useEffect(() => {
    box.current?.firstElementChild?.scrollIntoView?.({ block: 'nearest', inline: 'nearest' })
  }, [k])
  const setDraft = (next) => onMake((m) => editedMake(m, typeof next === 'function' ? next(m) : next))
  const form = {
    draft: make,
    setDraft,
    patch: (p) => setDraft((d) => ({ ...d, ...p })),
    patchConfig: (p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } })),
    locks: null,
    mode: 'create',
    storedKeys: NO_KEYS,
    storedRollupKeys: NO_KEYS,
    online,
    shared: true,
    tried,
    surface: phone ? 'page' : 'canvas',
  }
  return (
    <div ref={box} className={s.make}>
      {k === 'workout' && <SportGrid c={{ draft: make, setDraft }} />}
      {(k !== 'workout' || make.config?.sport) && <KindConfig form={form} />}
      {k === 'auto' && make.connection?.collection && <UnitPrecision form={form} />}
    </div>
  )
}

function WhatStep({ draft, patch, onMake, trackers, tried, phone, online, makeRef, now }) {
  const sources = sourceTrackers(trackers)
  const kind = scratchKind(draft.kind)
  // Only an amount measures (a count never does). A new measure moves the
  // target's unit, so the target starts again.
  const amount = kind?.inputMethod === 'value'
  const measures = amount && DIMENSIONS[draft.dimension] ? draft.dimension : null
  const offer = amount && !measures ? recogniseUnit(draft.unit) : null
  const measure = (dimension) => patch({ dimension: dimension || null, target: '' })
  // Taking the offer takes its button away: focus goes to what it set.
  const measuresRef = useRef(null)
  const takeOffer = () => {
    measure(offer.dimension)
    requestAnimationFrame(() => measuresRef.current?.focus())
  }
  return (
    <>
      <ChoiceGroup legend="Start from" hideLegend value={draft.source} onChange={(v) => patch(startOver(draft, { source: v }, now))}>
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
          onChange={(uri) => patch(startOver(draft, { trackerUri: uri }, now))}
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
          <ChoiceGroup legend="It counts" layout="grid" value={draft.kind} onChange={(k) => patch(startOver(draft, { kind: k, make: makeFor(k) }, now))} className={s.kinds}>
            {SCRATCH_KINDS.map((k) => {
              const Glyph = Icons[k.icon] || Icons.amount
              return <ChoiceCard key={k.id} value={k.id} layout="tile" title={k.title} description={k.sub} icon={<Glyph size={22} />} />
            })}
          </ChoiceGroup>
          {draft.make && <MakeFields make={draft.make} onMake={onMake} tried={tried} phone={phone} online={online} fieldRef={makeRef} />}
          {amount && (
            <div>
              <Select ref={measuresRef} label="Measures" lead="Measures" look="outline" value={measures || ''} options={MEASURE_OPTIONS} onChange={measure} />
            </div>
          )}
          {kind && (kind.inputMethod === 'value' || kind.inputMethod === 'counter') && !measures && (
            <div className={s.pair}>
              <Field label="Unit" placeholder={kind.inputMethod === 'value' ? 'km, pages, kg' : 'glasses, push-ups'} value={draft.unit} maxLength={32} onChange={(e) => patch({ unit: e.target.value })} className={s.grow} />
              {kind.inputMethod === 'value' && <Precision value={Number(draft.scale) || 0} onChange={(v) => patch({ scale: Number(v) })} />}
            </div>
          )}
          {offer && (
            <div>
              <Button variant="outline" size="sm" onClick={takeOffer}>
                {measureOfferWords(offer.dimension)}
              </Button>
            </div>
          )}
        </>
      )}
    </>
  )
}

// How one won on days counts (D-67): what the run is of, or what there can be
// the most of, and how many days a week or a month of them takes.
function DaysFields({ draft, patchWin }) {
  const id = useId()
  const { by, freq, need } = draftStreak(draft)
  const noun = freq === 'monthly' ? 'month' : 'week'
  return (
    <div className={s.inner}>
      <div className={s.labelled}>
        <FieldLabel id={id}>{by === 'run' ? 'In a row' : 'The most'}</FieldLabel>
        <Segmented kind="radio" surface="sunken" labelledBy={id} value={freq} onChange={(every) => patchWin({ every })} items={STREAK_EVERY.filter((x) => by === 'run' || x.value !== 'daily')} />
      </div>
      {freq !== 'daily' && (
        <div className={s.labelled}>
          <span className={s.fieldLabel} aria-hidden="true">{`A ${noun} counts with`}</span>
          <Stepper
            label={`Days done for a ${noun} to count`}
            unit={need === 1 ? 'day' : 'days'}
            value={need}
            min={1}
            max={NEED_MAX[freq]}
            lessLabel="1 day less"
            moreLabel="1 day more"
            onChange={(n) => patchWin({ every: freq, need: { ...draft.need, [freq]: n } })}
          />
        </div>
      )}
    </div>
  )
}

function RulesStep({ draft, patch, source, metric, problem, refs, now, hosting }) {
  const uid = useId()
  // The dates move to whole weeks or months with how it's won, until someone picks others.
  const patchWin = (p) => patch(winPatch(draft, p, now))
  const note = datesNote(draft)
  const counts = countChoices(source)
  const wins = winOptions(metric)
  const tk = targetKind(metric)
  // A measured amount is typed in your unit ("km" or "mi") and stored in the base.
  // A workout's count reads in its sport's nouns ("runs", D-28).
  const unit = tk === 'hours' ? 'h' : tk === 'count' ? (metric?.substrate === 'dataset' ? (sportOf(metric)?.plural ?? 'rows') : 'entries') : metricTarget(metric).unit
  const errorOf = (field) => (problem?.field === field ? problem.message : undefined)
  const winError = errorOf('win')
  const winErrorId = `${uid}-win-e`
  return (
    <>
      {counts.length > 1 && (
        <div>
          <Select label="Counts" lead="Counts" look="outline" value={draftCount(draft, source)} options={counts} onChange={(count) => patch({ count, target: '' })} />
        </div>
      )}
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
          <ChoiceGroup legend="How it’s won" hideLegend value={draft.win} onChange={(win) => patchWin({ win })}>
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
                {draft.win !== w.id ? null : WITH_TARGET.has(w.id) ? (
                  <Field
                    ref={refs.target}
                    label={`${w.id === 'together' ? 'Target for everyone' : 'Target'}${tk === 'hours' ? ', in hours' : ''}`}
                    type="number"
                    unit={unit || undefined}
                    value={draft.target}
                    onChange={(e) => patch({ target: e.target.value })}
                    hint={draftDoers(draft, metric, { now, locale: viewerLocale() }) || undefined}
                    error={errorOf('target')}
                  />
                ) : w.id === 'streak' || w.id === 'periods' ? (
                  <DaysFields draft={draft} patchWin={patchWin} />
                ) : null}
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
      {hosting && (
        <TextArea
          label={COMMUNITY_COPY.make.about}
          note={COMMUNITY_COPY.make.aboutNote}
          hint={COMMUNITY_COPY.make.aboutHint}
          rows={3}
          maxLength={ABOUT_MAX}
          value={draft.about}
          onChange={(e) => patch({ about: e.target.value })}
        />
      )}
      <div className={s.pair}>
        <Field ref={refs.start} label="Starts" type="date" value={draft.start} onChange={(e) => patch({ start: e.target.value })} error={errorOf('start')} className={s.grow} />
        <Field ref={refs.end} label="Ends" type="date" value={draft.end} min={draft.start || undefined} onChange={(e) => patch({ end: e.target.value })} error={errorOf('end')} className={s.grow} />
        {note && <p className={s.pairNote}>{note}</p>}
      </div>
    </>
  )
}

function WhoStep({ draft, patch, full, counting, spaces, tracker, myGroups, problem, refs, inside, stopped, hosting }) {
  const group = draft.where === 'group'
  const atgrp = group && myGroups.some((g) => g.uri === draft.group && g.atgrp)
  const anyAtgrp = myGroups.some((g) => g.atgrp)
  const leaves = setupLeaves(tracker, draft, spaceOf)
  const setupName = tracker?.value?.name || 'your tracker'
  const groupError = problem?.field === 'group' ? problem.message : undefined
  // Nothing of yours can count it, and there is no room for a new one (D-43).
  const noWay = !!full && !counting.options.length
  const taking = draft.takePart && !noWay
  // Who is in the group already isn't asked for in it again.
  const isIn = (p) => inside.includes(p.did)
  const host = hosting ? COMMUNITY_COPY.make : null
  const open = host ? host.kind : 'A public challenge'
  return (
    <>
      {spaces.supported ? (
        <ChoiceGroup legend="Where it runs" value={draft.where} onChange={(w) => patch({ where: w })}>
          <ChoiceCard value="public" title={open} description={host ? host.kindLine : 'Anyone with the link can join. Names and totals show on the board.'} />
          <ChoiceCard value="group" title={anyAtgrp ? 'A group or circle' : 'A circle'} description={anyAtgrp ? 'Only its members can open it.' : 'Only the people you add can open it.'}>
            {group && (
              <div className={s.inner}>
                {myGroups.length > 0 && (
                  <div className={s.labelled}>
                    <span className={s.fieldLabel} aria-hidden="true">
                      Which one
                    </span>
                    <Select
                      label="Which one"
                      look="outline"
                      value={draft.group || ''}
                      onChange={(v) => patch({ group: v || null })}
                      options={[{ value: '', label: 'A new circle' }, ...groupChoices(myGroups)]}
                    />
                  </div>
                )}
                {!draft.group && (
                  <Field
                    ref={refs.group}
                    label="Circle name"
                    value={draft.groupName}
                    maxLength={100}
                    onChange={(e) => patch({ groupName: e.target.value })}
                    error={groupError}
                  />
                )}
                {/* The foot says that it stopped; what is missing is said here. */}
                {stopped && <p className={s.hint}>{stopped.line}</p>}
              </div>
            )}
          </ChoiceCard>
        </ChoiceGroup>
      ) : (
        // One place it can run: a line, not a choice of one.
        <p className={s.whereLine}>{open}</p>
      )}
      {group ? (
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
          {leaves ? `Only members can open it, and they see how ${setupName} is set up.` : 'Only members can open it.'}
        </PrivacyNote>
      ) : (
        <PrivacyNote kind="public">
          {leaves ? `The challenge, its board and who joined are public, and so is how ${setupName} is set up.` : 'The challenge, its board and who joined are public.'}
        </PrivacyNote>
      )}
      {atgrp ? (
        <p className={s.whereLine}>Everyone in the group can open it and join.</p>
      ) : (
        <PeoplePicker
          value={draft.invitees.filter((p) => !isIn(p))}
          onChange={(v) => patch({ invitees: [...draft.invitees.filter(isIn), ...v] })}
          exclude={inside}
          label={group ? 'Add people' : 'Invite people'}
          verb={group ? 'Add' : 'Invite'}
          hint={group ? 'They become members of the circle.' : host ? host.people : 'Only the people you invite, and you, count on the board. Leave it empty to let anyone join.'}
        />
      )}
      <Checkbox
        label={counting.options.length ? 'Take part' : 'Take part with a tracker set up for it'}
        description={noWay ? full : (taking && !counting.options.length && counting.copyNote) || undefined}
        checked={taking}
        disabled={noWay}
        onChange={(e) => patch({ takePart: e.target.checked })}
      />
      {taking && counting.options.length > 0 && (
        <ChoiceGroup legend="Count it with" value={cardOf(counting.options, counting.value)} onChange={(card) => patch({ countWith: pickOn(counting.options, card) })}>
          {counting.options.map((o, i) => (
            <ChoiceCard
              key={o.value}
              ref={i === 0 ? refs.countWith : undefined}
              value={o.value}
              title={o.label}
              description={o.note || undefined}
              disabled={o.disabled}
              color={o.tracker ? colorIdOf(o.tracker) : undefined}
              icon={o.tracker ? <TrackerGlyph tracker={o.tracker} size={13} /> : undefined}
            >
              {o.others && cardOf(counting.options, counting.value) === o.value && <DayTrackers option={o} value={counting.value} onChange={(countWith) => patch({ countWith })} />}
            </ChoiceCard>
          ))}
        </ChoiceGroup>
      )}
    </>
  )
}

function Preview({ draft, trackers, counted }) {
  const fields = challengeFields(draft, { trackers, locale: viewerLocale() })
  const tracker = draft.source === 'tracker' ? draftSource(draft, trackers) : null
  // The glyph is the tracker you'll count it with (`counted`), else none, so a
  // streak wears what its own setup makes (ChallengeIcon), which is what
  // taking part with a new tracker set up for it gets, and what Groups shows
  // when you don't take part.
  const rule = draftRule(draft, { trackers, locale: viewerLocale() })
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
  const refs = { make: useRef(null), win: useRef(null), target: useRef(null), name: useRef(null), start: useRef(null), end: useRef(null), group: useRef(null), countWith: useRef(null) }
  const { session } = useAuth()
  const hosting = session?.did === COMMUNITY_OWNER_DID
  const { trackers, room } = useTrackers()
  const spaces = useSpaces()
  const online = useOnline()
  const cameFromApp = useRef(isPushed(location))
  // From a group's page: start in that group. From a profile: with them invited.
  const [held, setDraft] = useState(() => {
    const d = { ...emptyDraft(new Date(), { hosting }), invitees: seedInvitees(location.state?.invite, session?.did || null) }
    const g = location.state?.group
    return typeof g === 'string' && g ? { ...d, where: 'group', group: g } : d
  })
  // What a kind with its own setup makes, worked out once per edit (`built`).
  const built = useMemo(() => builtFrom(held.make), [held.make])
  const draft = useMemo(() => ({ ...held, built }), [held, built])
  const [step, setStep] = useState('what')
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const [made, setMade] = useState(null)
  const done = useRef(false)
  // The draft and account as they are when an answer lands: the fields stay
  // open while a group is made.
  const latest = useRef({})
  latest.current = { draft, myDid: session?.did || null }
  const [maker] = useState(() =>
    groupMaker({
      owner: () => latest.current.myDid,
      draft: () => ({ name: latest.current.draft.groupName, members: latest.current.draft.invitees }),
      groups: () => getSpaceState().groups,
      steps: createGroupSteps,
      relist: refreshSpaces,
    }),
  )
  const making = useSyncExternalStore(maker.subscribe, maker.read)
  const half = unfinished(making)
  // It goes into a group made here: a new one, or the one that stopped part
  // way, which Which one lists by then.
  const isInNewGroup = draft.where === 'group' && (!draft.group || draft.group === half?.uri)
  const stopped = isInNewGroup && !made && !making.done ? stoppedGroup(making, { owner: session?.did || null }) : null
  const patch = useCallback(
    (p) => {
      maker.edited()
      setDraft((d) => ({ ...d, ...p }))
    },
    [maker],
  )
  // An edit to what a kind sets up. Books, Films or Coffee picked from your other apps
  // is that kind, and what it is won on starts again with it.
  const onMake = useCallback(
    (fn) => {
      maker.edited()
      setDraft((d) => {
        const make = fn(d.make)
        if (make === d.make) return d
        const kind = scratchKind(kindOf(make)) ? kindOf(make) : d.kind
        return { ...d, ...(kind !== d.kind ? startOver(d, { make, kind }, new Date()) : { make }) }
      })
    },
    [maker],
  )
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
  const source = draftSource(draft, trackers)
  const tracker = draft.source === 'tracker' ? source : null
  const myGroups = useStartGroups()
  // The groups' names: read here too, since this flow opens without the
  // Groups screen (which reads them for its rows) having been visited.
  const unnamed = (spaces.groups || [])
    .filter((g) => g.mine && spaces.labelsBySpace?.[g.uri] === undefined)
    .map((g) => g.uri)
    .join(' ')
  useEffect(() => {
    for (const uri of unnamed ? unnamed.split(' ') : []) loadSpaceLabel(uri).catch(() => {})
  }, [unnamed])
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

  // Whoever is picked for a group that is there and isn't in it, someone picked
  // while the others were being added with them, while the form still says
  // that group. One who couldn't be added is said, and stops nothing.
  const addPeople = async (space, inside, isIt) => {
    const tried = new Set(inside)
    let people = draft.invitees
    for (;;) {
      const now = latest.current.draft
      if (now.where === 'group' && isIt(now.group)) people = now.invitees
      const next = people.find((p) => !tried.has(p.did))
      if (!next) return
      tried.add(next.did)
      await addMember(space, next.did)
    }
  }

  // What you can count it with: a new tracker for your own needs room for one (D-43).
  const full = room.trackers === 0 ? trackersFullWords(room) : ''
  const counting = countModel(draft, { trackers, myDid: session?.did || null, locale: viewerLocale(), spaceOf, full })
  const counted = draft.takePart ? counting.tracker : null

  const create = async () => {
    setBusy(true)
    try {
      const displayName = session?.displayName || undefined
      let space = null
      if (draft.where === 'group') {
        if (!online) {
          pushToast(`${isInNewGroup ? 'Making a circle' : 'Starting a challenge there'} needs a connection.`, 'error')
          return
        }
        if (isInNewGroup) {
          space = await maker.press()
          if (!space) return
          await addPeople(space, maker.read().inside, (g) => !g || g === space)
          // It is there from now on, whatever comes of the challenge.
          setDraft((d) => (d.where === 'group' && !d.group ? { ...d, group: space } : d))
        } else {
          space = draft.group
          // An Atmosphere Group's members are the group's to change (its page
          // invites people, as the group); a circle's are yours to add.
          if (!myGroups.some((g) => g.uri === space && g.atgrp)) await addPeople(space, [], (g) => g === space)
        }
      }
      const fields = challengeFields(draft, { trackers, myDid: session?.did || null, locale: viewerLocale() })
      const challenge = await createChallenge(fields, { space })
      if (!challenge) return
      if (draft.takePart && counting.value) {
        if (counted) {
          await joinChallenge({ challengeUri: challenge.uri, trackerUri: counted.uri, substrate: substrateOf(counted), joinedVia: 'bind', displayName })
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
  const problem = draftProblem(draft, { trackers, now, step: step === 'who' ? 'all' : step, locale: viewerLocale(), makeProblem: makeProblem(draft.make), counting })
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
          ? tracker?.value?.name || sportOf(metric)?.name || scratchKind(draft.kind)?.title
          : st.id === 'rules'
            ? draftRule(draft, { trackers, locale: viewerLocale() })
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
  // What is missing, else how its group went.
  const footLine =
    tried && blocker
      ? blocker
      : step === 'who' && isInNewGroup
        ? stopped
          ? stopped.status || stopped.title
          : newGroupWhy({ name: draft.groupName, members: draft.invitees }, { outcome: making.outcome })
        : ''
  // It looks for the group again before it makes another.
  const looksAgain = step === 'who' && stopped && !half

  if (made) {
    const v = made.value || {}
    const people = draft.invitees || []
    const group = !!spaceOf(made)
    const open = () => navigate(challengePath(made.uri), { replace: true })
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
                  ? 'Its members can open it now.'
                  : isCommunity(made)
                  ? COMMUNITY_COPY.make.made
                  : people.length
                    ? 'Post the invite so they hear about it. It mentions them on Bluesky.'
                    : 'Now it needs people. Send them its link, or post it.'}
              </p>
            </div>
            <ScrollFoot className={s.foot}>
              {!group && people.length > 0 && (
                <p id={`${titleId}-net`} className={s.footNote} role="status">
                  {online ? null : 'Sharing to Bluesky needs a connection.'}
                </p>
              )}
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
                ) : !people.length ? (
                  <Button full aria-haspopup="dialog" onClick={() => openInvite(challengeTarget(made))}>
                    Invite friends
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
                    Write the invite post
                  </Button>
                )}
              </div>
            </ScrollFoot>
          </div>
          {!phone && <Preview draft={draft} trackers={trackers} counted={counted} />}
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
          <div className={s.content} data-step>
            <h1 id={titleId} className={s.title}>
              {TITLES[step]}
            </h1>
            {step === 'what' && <WhatStep draft={draft} patch={patch} onMake={onMake} trackers={trackers} tried={tried} phone={phone} online={online} makeRef={refs.make} now={now} />}
            {step === 'rules' && <RulesStep draft={draft} patch={patch} source={source} metric={metric} problem={shown} refs={refs} now={now} hosting={hosting} />}
            {step === 'who' && <WhoStep draft={draft} patch={patch} full={full} counting={counting} spaces={spaces} tracker={tracker} myGroups={myGroups} problem={shown} refs={refs} inside={isInNewGroup && half ? making.inside : []} stopped={stopped} hosting={hosting} />}
          </div>
          {/* On each step, while a lot is hidden under it, an arrow says so. */}
          <ScrollFoot className={s.foot} hint={step}>
            {footLine && (
              <p id={`${titleId}-why`} className={s.footNote} role="status">
                {footLine}
              </p>
            )}
            <div className={s.footRow}>
              {index > 0 && (
                <Button variant={phone ? 'secondary' : 'outline'} onClick={() => moveTo(STEPS[index - 1].id)}>
                  Back
                </Button>
              )}
              <Button type="submit" full busy={busy} busyLabel={looksAgain ? stopped.busyLabel : 'Creating'} kbd={phone ? undefined : 'Enter'} aria-describedby={footLine ? `${titleId}-why` : undefined}>
                {looksAgain ? stopped.action : last ? (name ? `Create ${name}` : 'Create it') : NEXT[step]}
              </Button>
            </div>
          </ScrollFoot>
        </form>
        {!phone && <Preview draft={draft} trackers={trackers} counted={counted} />}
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
    </FocusScreen>
  )
}

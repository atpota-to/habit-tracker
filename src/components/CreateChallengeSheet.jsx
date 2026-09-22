import { useState, useEffect, useMemo } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Empty from './mt/Empty.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import Field, { TextInput, TextArea } from './mt/Field.jsx'
import { cx } from './mt/cx.js'
import { goalLine } from './mt/spec.js'
import EmojiPicker from './EmojiPicker.jsx'
import HandleTypeahead from './HandleTypeahead.jsx'
import SpaceDestination from './SpaceDestination.jsx'
import CreatePresetGrid from './CreatePresetGrid.jsx'
import NumberInputConfig from './NumberInputConfig.jsx'
import TimeInputConfig from './TimeInputConfig.jsx'
import ListInputConfig from './ListInputConfig.jsx'
import StructuredFieldBuilder, { numericFieldKeys, serializeFields } from './StructuredFieldBuilder.jsx'
import RollupEditor, { serializeRollups } from './RollupEditor.jsx'
import ProjectMilestoneBuilder from './ProjectMilestoneBuilder.jsx'
import GoalPicker from './GoalPicker.jsx'
import { buildFields } from './CreateTrackerSheet.jsx'
import { useTrackers, createChallenge, updateChallenge, spaceOf } from '../state/trackerStore.js'
import { useSpaces, loadSpaceLabel } from '../state/spaceStore.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { shortSpaceLabel } from '../utils/spaceUri.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useAuth } from '../hooks/useAuth.js'
import { isChallengeEligible, substrateOf, SUBSTRATE_META, SUBSTRATE_ORDER } from '../constants/kinds.js'
import { rankDescriptor } from '../utils/challenge.js'
import { challengeInviteText, challengeCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { resolveDidToHandle } from '../utils/didResolver.js'
import { isTouchDevice } from '../utils/device.js'
import { pathForSheet, splitAtUri } from '../utils/sheetRoutes.js'
import { setNextNav } from '../utils/navDirection.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'

// ─────────────────────────────────────────────────────────────────────────────
// NEW LEAGUE — the tracker wizard's grammar (New-1-Kind … New-3-Goal), applied
// to a shared goal: option rows, word choices, typed inputs, one primary in
// the dock's action row. It reuses the create wizard's own fragments, so a
// league and a track can never describe the same metric two different ways.
//
// The page at /challenges/new (uiStore.openChallengeCreate). THUMB FIRST, as
// CreateTrackerSheet is: the step you are on is named in the bar ("NEW LEAGUE
// · 2 OF 4"), the step words sit in the dock's word row (tap one to go there;
// a step you cannot take yet is a word without a press), the primary at the
// right of the action row and a dim read-back at its left. The bar's left
// word is the way out — Cancel before a path is chosen and when editing,
// ‹ Back inside one — and the tab row is hidden while you are inside. A
// league being edited, and the person an invite was pressed on, ride
// history.state as the `hint` (`uri`, `invite`).
//
// The flow, the records written and the invite compose are unchanged.
// ─────────────────────────────────────────────────────────────────────────────

const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']
const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)
const isoToDate = (iso) => (iso ? String(iso).slice(0, 10) : '')
const plusDays = (n) => {
  const d = new Date()
  d.setDate(d.getDate() + n)
  return d.toISOString().slice(0, 10)
}

const VISIBILITY = [
  { id: 'public', label: 'Public' },
  { id: 'unlisted', label: 'Unlisted' },
]

// The template subset (the metric config a joiner clones) from a create draft,
// reusing the tracker serialization so a league and a real track never diverge.
function templateFromDraft(draft) {
  const rec = buildFields({ ...draft, name: draft.name || ' ', description: '', visibility: 'public' })
  const tpl = {}
  for (const k of ['inputMethod', 'unit', 'scale', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']) {
    if (rec[k] !== undefined) tpl[k] = rec[k]
  }
  return tpl
}
// The same subset lifted off an existing track record.
function templateFromTracker(tracker) {
  const v = tracker?.value || {}
  const tpl = {}
  for (const k of ['inputMethod', 'unit', 'scale', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']) {
    if (v[k] !== undefined) tpl[k] = v[k]
  }
  return tpl
}

/** The 22px question and its one dim sentence, over every step (New-1-Kind). */
function StepHead({ q, lede }) {
  return (
    <div className="mt-league-step">
      <h2 className="mt-h">{q}</h2>
      {lede ? <p className="mt-league-lede mt-dim">{lede}</p> : null}
    </div>
  )
}

/** One entry-point option: a name, what it does, and the way in. */
function OptionRow({ title, sub, on, disabled, onClick }) {
  return (
    <button
      type="button"
      className={cx('mt-opt', on && 'mt-opt--on')}
      disabled={disabled}
      aria-disabled={disabled || undefined}
      onClick={onClick}
    >
      <span className="mt-col">
        <span className="mt-m">{title}</span>
        <span className="mt-meta mt-dim">{sub}</span>
      </span>
      <span className="mt-row-t mt-right">›</span>
    </button>
  )
}

// Only the substrates a league can actually rank (constants/kinds.js's own
// predicate, asked of each substrate rather than of a tracker).
const CHALLENGE_SUBSTRATES = SUBSTRATE_ORDER.filter((sub) => isChallengeEligible({ substrate: sub }))

export default function CreateChallengeSheet() {
  const close = useClosePage('/challenges')
  const { state } = useLocation()
  const hint = state?.hint || null
  const uri = hint?.uri || null
  const invite = hint?.invite || null
  const { challenges, trackers, status } = useTrackers()
  const editing = (uri && challenges.find((c) => c.uri === uri)) || null
  // Only a league's own uri means "edit it"; any other source starts a new
  // league, as it always did.
  const wantsLeague = !!uri && splitAtUri(uri)?.collection === TRACKER_COLLECTIONS.challenge

  if (wantsLeague && !editing) {
    return (
      <PageFrame
        title="Edit league"
        left={
          <button type="button" className="mt-s mt-dim" onClick={close}>
            Cancel
          </button>
        }
        onClose={close}
        tabs={false}
      >
        {status !== 'ready' ? (
          <SkeletonLines n={4} />
        ) : (
          <Empty
            title="No league to edit"
            copy="This league isn’t one of yours, or it has been deleted."
            action={<Btn onClick={close}>Back</Btn>}
          />
        )}
      </PageFrame>
    )
  }

  // The wizard seeds from the league once; a different league is a fresh
  // wizard.
  return <LeagueWizard key={editing ? editing.uri : 'new'} editing={editing} invite={invite} close={close} />
}

function LeagueWizard({ editing, invite, close }) {
  const { trackers } = useTrackers()
  const { session } = useAuth()
  const navigate = useNavigate()

  // 'choose' (pick entry point) | 'tracker' | 'scratch' | 'edit'
  const [mode, setMode] = useState(editing ? 'edit' : 'choose')
  const [step, setStep] = useState(1)
  const [submitting, setSubmitting] = useState(false)

  // shared league meta — seeded once from the league being edited, else blank
  const v0 = editing?.value || null
  const [name, setName] = useState(() => v0?.name || '')
  const [description, setDescription] = useState(() => v0?.description || '')
  const [icon, setIcon] = useState(() => v0?.icon || '')
  const [startDate, setStartDate] = useState(() => (v0 ? isoToDate(v0.startDate) || plusDays(0) : plusDays(0)))
  const [endDate, setEndDate] = useState(() => (v0 ? isoToDate(v0.endDate) || plusDays(30) : plusDays(30)))
  // "Invite to a league" from someone's profile opens the wizard with them
  // already on the list (state/uiStore.js#openChallengeCreate).
  const [invited, setInvited] = useState(() =>
    !editing && invite?.did ? [{ did: invite.did, handle: invite.handle || invite.did }] : [],
  )
  // atproto Spaces: run the league inside a group space so only its members
  // can see the field. null = the public network, which stays the default.
  const [space, setSpace] = useState(() => (editing ? spaceOf(editing) : null))
  const [goal, setGoal] = useState(() => v0?.goal || null)
  const [visibility, setVisibility] = useState(() => (v0?.visibility === 'unlisted' ? 'unlisted' : 'public'))

  // from-a-track source + from-scratch draft
  const [sourceUri, setSourceUri] = useState('')
  const [draft, setDraft] = useState(() => {
    if (!editing) return { substrate: null, inputMethod: null, config: {} }
    // Seed the draft from the STORED TEMPLATE, not an empty object: edit mode
    // reads its metric from `editing.value.template` and never renders the
    // config editors, so `{}` would leave `draft` lying about the league.
    const t = v0.template || {}
    return {
      substrate: v0.substrate,
      inputMethod: t.inputMethod || null,
      config: {
        scale: t.scale,
        unit: t.unit,
        rating: t.rating,
        fields: t.fields || [],
        rollups: t.rollups || [],
        milestones: t.milestones || [],
      },
    }
  })

  // The allowlist is DIDs; the invite rows want handles, resolved once.
  useEffect(() => {
    const dids = editing?.value?.allowlist || []
    if (!dids.length) return undefined
    let alive = true
    Promise.all(dids.map(async (d) => ({ did: d, handle: (await resolveDidToHandle(d)) || d }))).then(
      (list) => alive && setInvited(list),
    )
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  // Each step is its own screen, so it opens at its own top rather than at
  // the last step's scroll offset.
  useEffect(() => {
    window.scrollTo(0, 0)
  }, [mode, step])

  const sourceTracker = trackers.find((t) => t.uri === sourceUri) || null
  const eligible = trackers.filter((t) => !t.value?.archivedAt && isChallengeEligible(t))

  // A group space carries no name of its own, so the name is a descriptor
  // record inside it; until that read lands the short form of its URI stands in.
  const { labelsBySpace } = useSpaces()
  useEffect(() => {
    if (space) loadSpaceLabel(space)
  }, [space])
  const spaceLabel = space ? labelsBySpace[space] || shortSpaceLabel(space) : ''

  // The active metric (substrate + config) — from the picked track, the scratch
  // draft, or (when editing) the stored template. Drives GoalPicker + template.
  const metric = useMemo(() => {
    if (mode === 'tracker' && sourceTracker) {
      const v = sourceTracker.value || {}
      return {
        substrate: substrateOf(sourceTracker),
        inputMethod: v.inputMethod || null,
        scale: Math.max(0, Math.min(6, Number(v.scale) || 0)),
        unit: v.unit || '',
        rating: v.rating || null,
        fields: v.fields || [],
        rollups: v.rollups || [],
      }
    }
    if (mode === 'edit' && editing) {
      const t = editing.value.template || {}
      return {
        substrate: editing.value.substrate,
        inputMethod: t.inputMethod || null,
        scale: Math.max(0, Math.min(6, Number(t.scale) || 0)),
        unit: t.unit || '',
        rating: t.rating || null,
        fields: t.fields || [],
        rollups: t.rollups || [],
      }
    }
    // scratch
    const cfg = draft.config || {}
    const fields = serializeFields(cfg.fields || [])
    return {
      substrate: draft.substrate,
      inputMethod: draft.inputMethod,
      scale: Math.max(0, Math.min(6, Number(cfg.scale) || 0)),
      unit: cfg.unit || '',
      rating: cfg.rating || null,
      fields,
      rollups:
        serializeRollups(
          cfg.rollups || [],
          fields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key),
        ) || [],
    }
  }, [mode, sourceTracker, draft, editing])

  const substrate = metric.substrate
  // Before a metric is chosen the flow still HAS a goal step — only a project
  // drops it — so the head must not count "1 of 3" and then "2 of 4".
  const hasGoalStep = substrate ? substrate !== 'project' : true

  const patchConfig = (p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } }))
  const pickPreset = (preset) => {
    setDraft({
      substrate: preset.substrate,
      inputMethod: preset.inputMethod,
      presetId: preset.id,
      config: { ...(preset.defaults || {}) },
    })
    setGoal(null)
    setStep(2)
  }
  const pickTracker = (t) => {
    setSourceUri(t.uri)
    if (!name.trim()) setName(t.value?.name || '')
    if (!icon) setIcon(t.value?.icon || '')
    setGoal(t.value?.goal || null)
    setStep(2)
  }

  // Steps per mode. scratch: 1 preset · 2 config · 3 goal(if any) · meta.
  // tracker: 1 pick · 2 goal(if any) · meta. edit: a single form.
  const scratchLast = hasGoalStep ? 4 : 3
  const trackerLast = hasGoalStep ? 3 : 2

  const buildTemplate = () => {
    if (mode === 'tracker' && sourceTracker) return { icon: sourceTracker.value?.icon, ...templateFromTracker(sourceTracker) }
    if (mode === 'edit' && editing) return editing.value.template
    return templateFromDraft({ ...draft, icon })
  }

  const submit = async () => {
    if (!name.trim() || !substrate || submitting) return
    setSubmitting(true)
    try {
      const fields = {
        name: name.trim(),
        substrate,
        description: description.trim() || undefined,
        icon: icon || undefined,
        startDate: dateToIso(startDate) || new Date().toISOString(),
        endDate: dateToIso(endDate) || dateToIso(plusDays(30)),
        visibility,
      }
      if (goal && goal.type) fields.goal = goal
      if (invited.length) fields.allowlist = invited.map((a) => a.did)
      if (editing) {
        // Substrate + template lock once created (participants may have cloned).
        await updateChallenge(editing, fields)
        close()
        return
      }
      fields.template = buildTemplate()
      const created = await createChallenge(fields, { space })
      // A league inside a group is invited to through the group itself: a
      // public post would name a door nobody outside the space can open.
      if (invited.length && session?.did && !space) {
        const og = {
          kind: 'challenge',
          title: fields.name,
          subtitle: fields.description || rankDescriptor(fields),
          handle: session.handle,
        }
        const link = shareUrl({ ...og, ref: session.handle || session.did, to: '/challenges' })
        // The wizard is finished, so the composer takes its place in history
        // (the same descriptor uiStore.openBskyCompose navigates with, but a
        // REPLACE): Back from the post returns to Leagues, not to an empty
        // wizard under it.
        const sheet = {
          type: 'bskyCompose',
          payload: {
            kind: 'challenge',
            message: challengeInviteText({
              challengeName: fields.name,
              unit: fields.template?.unit,
              goalType: fields.goal?.type,
            }),
            mentions: invited.filter((a) => a.handle).map((a) => ({ did: a.did, handle: a.handle })),
            embed: challengeCardEmbed({ link, challengeName: fields.name, description: fields.description }),
            link,
            ogImageUrl: ogImageUrl(og),
          },
        }
        setNextNav('push')
        navigate(pathForSheet(sheet), { replace: true, state: { hint: sheet }, viewTransition: true })
      } else {
        close()
      }
      return created
    } catch {
      /* the store surfaces a toast */
    } finally {
      setSubmitting(false)
    }
  }

  /* ---- derived flow flags ---- */
  const isMeta = (mode === 'scratch' && step === scratchLast) || (mode === 'tracker' && step === trackerLast) || mode === 'edit'
  const isGoal = hasGoalStep && ((mode === 'scratch' && step === 3) || (mode === 'tracker' && step === 2))
  const isConfig = mode === 'scratch' && step === 2
  const isPreset = mode === 'scratch' && step === 1
  const isPickTracker = mode === 'tracker' && step === 1
  const lastStep = mode === 'scratch' ? scratchLast : mode === 'tracker' ? trackerLast : 1
  const datasetOk = substrate !== 'dataset' || serializeFields(draft.config.fields || []).length > 0
  const canAdvance = isPickTracker ? !!sourceUri : isPreset ? !!draft.substrate : isConfig ? datasetOk : true
  // A dataset league needs columns before it can be CREATED — that is when the
  // template is written. An edit never resubmits the template, so the rule
  // would only block correcting a name or a date.
  const needsColumns = !editing && substrate === 'dataset' && (metric.fields || []).length === 0
  const canSubmit = !!name.trim() && !!substrate && !needsColumns

  const back = () => {
    if (mode === 'edit') return close()
    if (step > 1) return setStep((s) => s - 1)
    setMode('choose')
  }

  // "Next" alone is not a verb with its object (§I): the word says what the
  // next step asks for.
  const nextStep = step + 1
  const nextLabel =
    mode === 'scratch' && nextStep === 2
      ? 'Next: the metric'
      : (mode === 'scratch' && nextStep === 3 && hasGoalStep) || (mode === 'tracker' && nextStep === 2 && hasGoalStep)
        ? 'Next: a goal'
        : 'Next: the details'

  const ranking = rankDescriptor({ substrate, goal, template: { unit: metric.unit } })
  // The action row's left slot reads the draft back — what is chosen, or what
  // is missing, never in place of the verb (§I).
  const reading = isPickTracker
    ? sourceTracker
      ? `Chosen: ${sourceTracker.value?.name || 'Untitled'}`
      : 'Nothing chosen yet'
    : isPreset
      ? draft.substrate
        ? `Chosen: ${SUBSTRATE_META[draft.substrate]?.label || 'Track'}`
        : 'Nothing chosen yet'
      : isConfig
        ? datasetOk
          ? SUBSTRATE_META[substrate]?.label || 'Track'
          : 'Add a column to continue'
        : isGoal
          ? ranking
          : !name.trim()
            ? 'Name it to continue'
            : needsColumns
              ? 'Add a column before creating it'
              : ranking

  const foot =
    mode === 'choose' ? null : (
      <>
        {mode === 'edit' ? (
          /* Cancel is already the bar's word; a second one under it would be
             the same escape twice. */
          <span />
        ) : (
          <span className="mt-meta mt-dim mt-ellipsis">{reading}</span>
        )}
        {isMeta ? (
          <Btn onClick={submit} disabled={!canSubmit || submitting}>
            {submitting ? 'Saving…' : editing ? 'Save the league' : 'Create league'}
          </Btn>
        ) : (
          <Btn onClick={() => setStep((s) => Math.min(lastStep, s + 1))} disabled={!canAdvance}>
            {nextLabel}
          </Btn>
        )}
      </>
    )

  // The bar's left word: the way out before a path is chosen and when
  // editing; ‹ Back inside a path (a step back, or back to the choice).
  const left =
    mode === 'choose' || mode === 'edit' ? (
      <button type="button" className="mt-s mt-dim" onClick={close}>
        Cancel
      </button>
    ) : (
      <button type="button" className="mt-s mt-dim" onClick={back}>
        <span aria-hidden="true">{'‹\u00A0'}</span>Back
      </button>
    )

  // The dock's word row: the fork ("Start" — the choice of path, a step you
  // can come back to) and then the path's steps, the current one underlined,
  // each a way to go there. A step you cannot take yet reads as a word
  // without a press (no track or shape chosen; a dataset without a column
  // yet); before a path is chosen only the steps both paths share are known.
  // A project has no goal step, so its words count without one. Editing is
  // one form, not a run of steps, so it has no words.
  const goToStart = () => {
    setMode('choose')
    setStep(1)
  }
  let stepWords = null
  if (mode !== 'edit') {
    let path
    if (mode === 'scratch') {
      const stuck = !draft.substrate || !datasetOk
      path = [
        { id: 1, label: 'Kind' },
        { id: 2, label: 'Metric', disabled: !draft.substrate },
        ...(hasGoalStep ? [{ id: 3, label: 'Goal', disabled: stuck }] : []),
        { id: scratchLast, label: 'Details', disabled: stuck },
      ]
    } else if (mode === 'tracker') {
      path = [
        { id: 1, label: 'Track' },
        ...(hasGoalStep ? [{ id: 2, label: 'Goal', disabled: !sourceUri }] : []),
        { id: trackerLast, label: 'Details', disabled: !sourceUri },
      ]
    } else {
      path = [
        { id: 'goal', label: 'Goal', disabled: true },
        { id: 'details', label: 'Details', disabled: true },
      ]
    }
    stepWords = (
      <Words
        value={mode === 'choose' ? 'start' : step}
        ariaLabel="Step"
        options={[{ id: 'start', label: 'Start' }, ...path]}
        onChange={(id) => (id === 'start' ? goToStart() : setStep(id))}
      />
    )
  }

  // One editor, two places: its own step in the wizard, and a section of the
  // single edit form (where it follows Details rather than opening a page).
  const goalBlock = (
    <Section label="Goal" note="it ranks the board">
      <GoalPicker
        layout="rows"
        substrate={substrate}
        inputMethod={metric.inputMethod}
        scale={metric.scale}
        unit={metric.unit}
        rating={metric.rating}
        fields={metric.fields}
        rollups={metric.rollups}
        goal={goal}
        onChange={setGoal}
      />
    </Section>
  )

  const title =
    mode === 'edit'
      ? 'Edit league'
      : mode === 'choose'
        ? 'New league'
        : `New league · ${step} of ${lastStep}`

  return (
    <PageFrame title={title} left={left} foot={foot} zoom={stepWords} tabs={false} onClose={close}>
      {mode === 'choose' ? (
        <>
          <StepHead
            q="Start a league"
            lede="A league is one goal several people chase on identical tracks. Everyone who joins clones the metric you set here."
          />
          <Section label="Start from">
            <OptionRow
              title="From a track"
              sub={eligible.length ? 'Reuse a track’s setup and its goal' : 'No eligible tracks yet'}
              disabled={!eligible.length}
              onClick={() => setMode(eligible.length ? 'tracker' : 'scratch')}
            />
            <OptionRow title="From scratch" sub="Define the metric and the goal here" onClick={() => setMode('scratch')} />
          </Section>
        </>
      ) : null}

      {isPickTracker ? (
        <>
          <StepHead q="Which track?" lede="Its setup and its goal become the template everyone who joins clones." />
          <Section label="From a track" note="its setup becomes the template">
          <Group>
            {eligible.map((t) => (
              <Row
                key={t.uri}
                onClick={() => pickTracker(t)}
                k={SUBSTRATE_META[substrateOf(t)]?.label || 'Track'}
                v={t.value?.name || 'Untitled'}
                swatch={t.value?.color}
                t={t.uri === sourceUri ? 'Chosen' : '›'}
              />
            ))}
            </Group>
          </Section>
        </>
      ) : null}

      {isPreset ? (
        <>
          <StepHead q="What does a mark record?" />
          <CreatePresetGrid
            onPick={pickPreset}
            selectedId={draft.presetId}
            substrates={CHALLENGE_SUBSTRATES}
            lede="Pick the shape of the mark. Everyone who joins clones this exact metric, and nothing here is fixed until you create it."
          />
        </>
      ) : null}

      {isConfig ? (
        <>
          <StepHead q="Tune the metric" lede="Units, figures and columns — the shape everyone competes in." />
          <Section label="The metric">
          {substrate === 'number' ? (
            <NumberInputConfig inputMethod={draft.inputMethod} config={draft.config} patch={patchConfig} />
          ) : null}
          {substrate === 'time' ? <TimeInputConfig config={draft.config} patch={patchConfig} /> : null}
          {substrate === 'list' ? (
            <ListInputConfig inputMethod={draft.inputMethod} config={draft.config} patch={patchConfig} />
          ) : null}
          {substrate === 'dataset' ? (
            <>
              <Field k="Columns" as="div" top>
                <StructuredFieldBuilder
                  fields={draft.config.fields || []}
                  onChange={(f) => patchConfig({ fields: f })}
                />
              </Field>
              <Field k="Computed" as="div" top>
                <RollupEditor
                  rollups={draft.config.rollups || []}
                  fieldKeys={numericFieldKeys(draft.config.fields || [])}
                  onChange={(r) => patchConfig({ rollups: r })}
                />
              </Field>
            </>
          ) : null}
          {substrate === 'project' ? (
            <Field k="Steps" as="div" top>
              <ProjectMilestoneBuilder
                milestones={draft.config.milestones || []}
                onChange={(m) => patchConfig({ milestones: m })}
                owner={{ space }}
              />
            </Field>
          ) : null}
          </Section>
        </>
      ) : null}

      {isGoal ? (
        <>
          <StepHead
            q="What does everyone chase?"
            lede="The goal ranks the board. Whoever joins clones this exact metric and this exact goal."
          />
          {goalBlock}
        </>
      ) : null}

      {isMeta ? (
        <>
          <StepHead
            q={editing ? 'Edit the league' : 'Name it, and set the window'}
            lede={
              editing
                ? 'The metric everyone cloned is fixed; the name, the window, the goal and who is invited are yours to change.'
                : 'A name people will recognise, the dates it runs between, and who you are asking.'
            }
          />
          <Section label="Details">
            <Field k="Name">
              <TextInput
                value={name}
                onChange={setName}
                maxLength={100}
                placeholder="October running league"
                autoFocus={!isTouchDevice()}
              />
            </Field>
            <Field k="Icon" as="div">
              <EmojiPicker
                value={icon}
                onChange={setIcon}
                kind={substrate || 'number'}
                suggestFrom={`${name} ${description}`}
              />
            </Field>
            <Field k="Description" as="div" top>
              <TextArea
                value={description}
                onChange={setDescription}
                rows={3}
                maxLength={1000}
                label="Description"
                placeholder="What is it, and are there any rules?"
              />
            </Field>
            <Field k="Starts">
              <TextInput type="date" value={startDate} onChange={setStartDate} />
            </Field>
            <Field k="Ends">
              <TextInput type="date" value={endDate} onChange={setEndDate} />
            </Field>
          </Section>

          {/* Editing is one form, not a run of steps, so the goal editor sits
              here — after the name, before who is asked. */}
          {mode === 'edit' && hasGoalStep ? goalBlock : null}

          {/* A group space is the only way this app can make a league
              genuinely member-only: membership is enforced by the space
              authority, which simply won't issue a credential to anyone else.
              Absent unless the PDS serves spaces and there is a group to run
              it in. The destination is fixed at create (it would rewrite the
              league's own at:// URI and every URI pointing at it), so editing
              prints where it lives instead of offering the choice again. */}
          {editing ? (
            space ? (
              <Section label="Where it runs">
                <Group>
                  <Row
                    k="Saved in"
                    v={spaceLabel}
                    lock
                    note={`Fixed when the league was created — moving it would rewrite its address and every link to it. ${SPACE_COPY.notEncrypted}`}
                  />
                </Group>
              </Section>
            ) : null
          ) : (
            <SpaceDestination value={space} onChange={setSpace} label="Run it in" groupsOnly />
          )}

          <Section label="Invite">
            <HandleTypeahead selected={invited} onChange={setInvited} />
            <p className="mt-note">
              {space
                ? 'Everyone in the group can already see this league. Naming people here just marks who is ranked.'
                : 'Only invited people are ranked; leave it empty to let anyone join. The list is advisory, not private — like every record on the network, anyone can read it.'}
            </p>
          </Section>

          {/* Visibility governs the feed, public profiles and the AppView, and
              none of them can reach a permissioned repo — so a league in a
              group gets the explanation, not a control with nothing to act
              on. */}
          {space ? (
            <Section label="Visibility">
              <p className="mt-note">
                Saved in a group space, so the feed and public profiles can’t see it either way. {SPACE_COPY.notEncrypted}
              </p>
            </Section>
          ) : (
            <Section label="Visibility">
              <Field k="Listing" as="div" top>
                <Words value={visibility} onChange={setVisibility} options={VISIBILITY} ariaLabel="Visibility" />
              </Field>
              <p className="mt-note">
                Every record is public on the network either way. Unlisted only keeps this league out of discovery —
                anyone with the link can still open it and join.
              </p>
            </Section>
          )}

          <Section label="This league">
            <Group>
              <Row k="Metric" v={SUBSTRATE_META[substrate]?.label || 'Track'} />
              <Row k="Ranks by" v={ranking} />
              <Row k="Goal" v={goal?.type ? goalLine(goal, metric.scale, substrate) : 'none'} />
              {space ? <Row k="Runs in" v={spaceLabel} note={SPACE_COPY.groupSub} /> : null}
              {needsColumns ? (
                <Row k="Columns" v="Add a column before creating it" t={<span className="mt-neg">Needed</span>} />
              ) : null}
            </Group>
          </Section>
        </>
      ) : null}
    </PageFrame>
  )
}

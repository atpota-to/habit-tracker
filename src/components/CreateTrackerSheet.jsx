import { useEffect, useId, useMemo, useState } from 'react'
import PageFrame from './PageFrame.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Row, { Group } from './mt/Row.jsx'
import { TextArea } from './mt/Field.jsx'
import { goalLine, parseSpec } from './mt/spec.js'
import CreatePresetGrid from './CreatePresetGrid.jsx'
import CreateInputConfig from './CreateInputConfig.jsx'
import CreatePreviewLane from './CreatePreviewLane.jsx'
import GoalPicker from './GoalPicker.jsx'
import ConnectionForm from './ConnectionForm.jsx'
import { deserializePresets, serializePresets } from './PresetEditor.jsx'
import { serializeFields } from './StructuredFieldBuilder.jsx'
import { serializeRollups } from './RollupEditor.jsx'
import { serializeMilestones } from './ProjectMilestoneBuilder.jsx'
import { cleanRating } from './RatingRangeEditor.jsx'
import {
  createTracker,
  refreshConnection,
  backfillWithFeedback,
  toggleFolderMember,
  useTrackers,
} from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { INPUT_METHODS, INPUT_METHOD_META, SUBSTRATE_META, isConnectable } from '../constants/kinds.js'
import { cleanConnection } from '../utils/connection.js'
import { toDraftRoundFields } from '../constants/gamePresets.js'
import { generateRkey } from '../utils/tid.js'
import { sameRepo } from '../utils/spaceUri.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { labelName, labelOf } from '../utils/labels.js'
import { OPTION_GROUPS, optionForPreset, previewPace, previewReading, specVerdict, summaryLine } from '../utils/createView.js'

const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)
const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']

const EMPTY_DRAFT = {
  substrate: null,
  inputMethod: null,
  presetId: null,
  name: '',
  description: '',
  icon: '',
  // The tape label (the lexicon `color` field): one of the six label ids, or
  // '' for none. Colour names the track — never its status.
  color: '',
  visibility: 'unlisted',
  engagement: '',
  folderUri: '',
  // atproto Spaces destination: null = the public repo (the default), or a
  // space URI to write the track and its entries into a permissioned repo.
  // Fixed at create — see trackerStore.createTracker and docs/SPACES.md.
  space: null,
  config: {},
  connection: null,
  // UI-only intent: import the source collection's pre-connection history the
  // moment the track is created. Never part of the record (cleanConnection
  // whitelists the stored connection fields).
  connectionBackfill: false,
  goal: null,
}

/**
 * Build the tracker record fields from the create draft. Emits
 * `{...shared, inputMethod, ...config, goal}`; datetime fields are full ISO
 * and every figure is a scaled integer. Exported because the league wizard
 * reuses the exact serialization.
 */
export function buildFields(draft) {
  const { substrate, inputMethod, config } = draft
  const scale = Math.max(0, Math.min(6, Number(config.scale) || 0))
  const base = { name: draft.name.trim(), visibility: draft.visibility }
  if (draft.description.trim()) base.description = draft.description.trim()
  if (draft.icon) base.icon = draft.icon
  // The tape label. 'grey' is the absence of one, so it is not written.
  if (draft.color && draft.color !== 'grey') base.color = draft.color
  // Absent = inherit preferences.defaultEngagement (stamped by createTracker).
  if (draft.engagement) base.engagement = draft.engagement

  if (substrate === 'project') {
    base.milestones = serializeMilestones(config.milestones || [])
    base.startDate = new Date().toISOString()
    if (config.targetDate) base.targetDate = dateToIso(config.targetDate)
    return base
  }

  base.inputMethod = substrate === 'dataset' ? 'form' : inputMethod

  // isConnectable reads a tracker-shaped object, not a bare string.
  if (isConnectable({ substrate }) && draft.connection) {
    const conn = cleanConnection(draft.connection)
    if (conn) base.connection = { ...conn, connectedAt: new Date().toISOString() }
  }

  if (substrate === 'number') {
    if (inputMethod === 'toggle') {
      base.scale = 0
    } else if (inputMethod === 'counter') {
      base.scale = 0
      if ((config.unit || '').trim()) base.unit = config.unit.trim()
      const step = Math.max(1, Math.floor(Number(config.step) || 1))
      if (step > 1) base.entry = { step }
      const presets = serializePresets(config.presets, 0)
      if (presets) base.presets = presets
    } else if (inputMethod === 'value') {
      if ((config.unit || '').trim()) base.unit = config.unit.trim()
      base.scale = scale
      const presets = serializePresets(config.presets, scale)
      if (presets) base.presets = presets
    } else if (inputMethod === 'rating') {
      base.scale = 0
      const r = cleanRating(config.rating)
      if (r) base.rating = r
    }
  } else if (substrate === 'time') {
    // Session buckets only — no unit/scale/presets (a time entry's value is
    // whole seconds, scale 0 by definition).
    base.categories = (config.categories || []).map((c) => (c || '').trim()).filter(Boolean)
  } else if (substrate === 'list') {
    if (inputMethod === 'choice') {
      const vocab = (config.vocabulary || []).map((v) => (v || '').trim()).filter(Boolean)
      if (vocab.length) base.vocabulary = vocab
    }
  } else if (substrate === 'dataset') {
    const fields = serializeFields(config.fields || [])
    base.fields = fields
    const numericKeys = fields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key)
    const rollups = serializeRollups(config.rollups || [], numericKeys)
    if (rollups) base.rollups = rollups
  } else if (substrate === 'game') {
    base.format = config.format === 'solo' ? 'solo' : 'versus'
    if (config.entryMode && config.entryMode !== 'generic') base.entryMode = config.entryMode
    const roundFields = serializeFields(config.roundFields || [])
    base.roundFields = roundFields
    const numericKeys = roundFields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key)
    const rollups = serializeRollups(config.rollups || [], numericKeys)
    if (rollups) base.rollups = rollups
    if (config.scoring?.key) {
      base.scoring = {
        key: config.scoring.key,
        aggregation: config.scoring.aggregation || 'sum',
        direction: config.scoring.direction || 'high',
      }
    }
    if (config.resultMode) base.resultMode = config.resultMode
  }

  if (draft.goal && draft.goal.type) base.goal = draft.goal
  return base
}

/**
 * What is stopping Create, in the user's words — it becomes the primary
 * button's label, so a disabled primary always says why it is disabled. It
 * reads a whole draft, so the pasted-spec path is held to the same bar as the
 * typed one (a dataset spec with no columns would otherwise write a
 * column-less record).
 */
export function blockerFor(d) {
  if (!d?.name?.trim()) return 'Name it to continue'
  const c = d.config || {}
  if (d.substrate === 'dataset' && serializeFields(c.fields || []).length === 0) {
    return (c.fields || []).length ? 'Name your column to continue' : 'Add a column to continue'
  }
  if (d.substrate === 'game' && serializeFields(c.roundFields || []).length === 0) {
    return (c.roundFields || []).length ? 'Name your score column to continue' : 'Add a score column to continue'
  }
  return ''
}

// A Build / Break yes-or-no gets a habit-flavoured goal the moment the goal
// step is reachable — still switchable to No goal (an open track).
function withDefaultGoal(d) {
  if (d.goal || d.substrate !== 'number' || d.inputMethod !== 'toggle') return d
  const goal =
    (d.config.polarity || 'good') === 'bad'
      ? { type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }
      : { type: 'streak', cadence: { frequency: 'daily' } }
  return { ...d, goal }
}

const presetFor = (substrate, inputMethod) => {
  for (const g of OPTION_GROUPS) {
    for (const o of g.options) {
      if (o.preset.substrate === substrate && (o.preset.inputMethod || null) === (inputMethod || null)) return o.preset
    }
  }
  for (const g of OPTION_GROUPS) for (const o of g.options) if (o.preset.substrate === substrate) return o.preset
  return null
}

/**
 * A parsed spec (`mt/spec.js#parseSpec`, LEXICON-shaped) hydrated into the
 * wizard's editable draft: figures back to real-number strings, columns and
 * round fields back to builder rows with ids.
 */
function draftFromSpec(res) {
  const v = res?.value
  if (!v?.substrate) return null
  const substrate = v.substrate
  const methods = INPUT_METHODS[substrate] || []
  const inputMethod = v.inputMethod && methods.includes(v.inputMethod) ? v.inputMethod : methods[0] || null
  const c = v.config || {}
  const scale = Math.max(0, Math.min(6, Number(c.scale) || 0))

  const config = {}
  if (c.unit) config.unit = c.unit
  if (scale) config.scale = scale
  if (c.rating) config.rating = { ...c.rating, labels: c.rating.labels || [] }
  if (c.categories) config.categories = c.categories
  if (c.vocabulary) config.vocabulary = c.vocabulary
  if (c.presets) config.presets = deserializePresets(c.presets, scale)
  if (c.entry?.step != null) config.step = Math.max(1, Math.round(fromStored(c.entry.step, scale)))
  if (substrate === 'dataset') {
    config.fields = toDraftRoundFields(c.fields || [])
    config.rollups = (c.rollups || []).map((r) => ({ id: generateRkey(), key: r.key || '', label: r.label || '', expr: r.expr || '' }))
  }
  if (substrate === 'game') {
    const preset = presetFor('game', 'scorecard')
    Object.assign(config, preset?.defaults || {})
    if (c.fields?.length) config.roundFields = toDraftRoundFields(c.fields)
    else config.roundFields = toDraftRoundFields(config.roundFields || [])
  }
  if (substrate === 'project') config.milestones = []

  const preset = presetFor(substrate, inputMethod)
  return {
    ...EMPTY_DRAFT,
    substrate,
    inputMethod,
    presetId: preset?.id || null,
    name: v.name || '',
    description: v.description || '',
    // `label: brick` — the tape label round-trips through a spec (mt/spec.js).
    color: v.color || '',
    visibility: v.visibility === 'public' ? 'public' : 'unlisted',
    engagement: v.engagement || '',
    config,
    connection: c.connection || null,
    goal: v.goal || null,
  }
}

const SPEC_PLACEHOLDER = `name: Run
substrate: number
input: value
unit: km
label: brick
decimals: 1
preset: Easy = 3
preset: Long = 10
goal: reach 20 sum per week
visibility: public`

/**
 * NEW TRACK — the wizard, as the page at /trackers/new (New-1-Kind,
 * New-2-Tune, New-3-Goal, New-Spec, New-Connect .dc.html).
 *
 * THUMB FIRST. The step you are on is named in the bar ("NEW TRACK · 2 OF
 * 3"); everything you press to move is in the dock: the step words KIND ·
 * TUNE · GOAL in the word row (tap one to go there), the primary at the right
 * of the action row ("Next: tune it", "Create track") and the quiet
 * alternative at its left. The bar's left word is the way out — Cancel on the
 * first step, ‹ Back after it — and the tab row is hidden while you are inside
 * (a draft is not something to lose to a stray tap). Each step opens at its
 * own top.
 */
export default function CreateTrackerSheet() {
  const close = useClosePage('/')
  // 'kind' · 'tune' · 'goal' are steps 1–3; 'spec' and 'connect' are the two
  // side doors step 1 offers, and both come back into 'tune'.
  const [view, setView] = useState('kind')
  const [draft, setDraft] = useState(EMPTY_DRAFT)
  const [submitting, setSubmitting] = useState(false)
  const [specText, setSpecText] = useState('')
  // Which step the collection screen was opened from, so ‹ Back goes back.
  const [connectFrom, setConnectFrom] = useState('kind')
  const state = useTrackers()
  const verdictId = `${useId()}-verdict`

  // Each view is its own screen, so it opens at its own top rather than at
  // the last step's scroll offset.
  useEffect(() => {
    window.scrollTo(0, 0)
  }, [view])

  const patch = (p) => setDraft((d) => ({ ...d, ...p }))
  const patchConfig = (p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } }))

  // Picking a shape re-seeds the config (and drops a goal or connection tuned
  // for the old one) but never touches what has been typed.
  const applyPreset = (d, p) => ({
    ...d,
    substrate: p.substrate,
    inputMethod: p.inputMethod,
    presetId: p.id,
    config: { ...(p.defaults || {}) },
    connection: null,
    connectionBackfill: false,
    goal: null,
  })
  // Re-touching the shape already chosen must not wipe a tuned config.
  const pickPreset = (p) => setDraft((d) => (d.presetId === p.id ? d : applyPreset(d, p)))

  const { substrate, inputMethod, config } = draft
  const scale = Math.max(0, Math.min(6, Number(config.scale) || 0))
  const substrateLabel = SUBSTRATE_META[substrate]?.label || 'Track'
  const unit = (config.unit || '').trim()

  const blocker = blockerFor(draft)
  const canSubmit = !!substrate && !blocker
  const willImport = !!draft.connectionBackfill && !!draft.connection?.collection

  const goalFields = useMemo(() => serializeFields(config.fields || []), [config.fields])
  const goalRollups = useMemo(
    () =>
      serializeRollups(
        config.rollups || [],
        goalFields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key),
      ) || [],
    [config.rollups, goalFields],
  )

  const pace = previewPace(draft.goal, substrate === 'number' ? scale : 0, unit, substrate)

  // An empty box is not a mistake: the verdict and the errors only speak once
  // there is something to read.
  const spec = useMemo(() => (view === 'spec' && specText.trim() ? parseSpec(specText) : null), [view, specText])
  const specDraft = useMemo(() => (spec ? draftFromSpec(spec) : null), [spec])
  const verdict = specVerdict(specText, spec?.errors || [])
  // The pasted spec answers to the same bar as the typed draft.
  const specBlocker = specDraft ? blockerFor(specDraft) : ''

  const toGoal = () => {
    setDraft((d) => withDefaultGoal(d))
    setView('goal')
  }

  const startConnect = (from = 'kind') => {
    setConnectFrom(from)
    setDraft((d) => {
      const base = d.substrate === 'number' ? d : applyPreset(d, presetFor('number', 'value'))
      return { ...base, connection: d.connection || { metric: 'count', dateField: 'createdAt' } }
    })
    setView('connect')
  }

  const submit = async (d = draft) => {
    if (submitting) return
    setSubmitting(true)
    try {
      const t = await createTracker(d.substrate, buildFields(d), { space: d.space || null })
      if (d.folderUri) {
        const folder = (state.folders || []).find((f) => f.uri === d.folderUri)
        // Only file it where the folder can actually reach it: a public folder
        // listing a permissioned track's URI would publish that the record
        // exists (and where) to the firehose, which is the one thing choosing
        // a space was meant to avoid (utils/spaceUri.js#sameRepo).
        if (folder && sameRepo(folder, t)) toggleFolderMember(folder, t.uri)
      }
      if (t?.value?.connection?.collection) {
        // A history import derives EVERY day, so it supersedes the forward
        // refresh rather than racing it. Both run past onClose(); the toasts
        // are global.
        if (d.connectionBackfill) {
          pushToast('Importing history…')
          backfillWithFeedback(t)
        } else {
          refreshConnection(t)
        }
      }
      close()
    } catch {
      /* the store toasts */
    } finally {
      setSubmitting(false)
    }
  }

  const createFromSpec = () => {
    if (!specDraft || blockerFor(specDraft)) return
    submit(withDefaultGoal(specDraft))
  }

  const chosen = optionForPreset(draft.presetId)
  // The foot reads the draft back only once it has a name of its own: a bare
  // "Number" is not a read-back of anything (§I — readings are figures with a
  // unit and a scope).
  const summary = draft.name.trim() ? summaryLine(draft, { substrateLabel }) : ''

  const title =
    view === 'spec'
      ? 'New track · from a spec'
      : view === 'connect'
        ? 'New track · a collection'
        : `New track · ${view === 'kind' ? 1 : view === 'tune' ? 2 : 3} of 3`

  const back =
    view === 'kind'
      ? null
      : view === 'goal'
        ? () => setView('tune')
        : view === 'connect'
          ? () => setView(connectFrom)
          : () => setView('kind')

  const left = back ? (
    <button type="button" className="mt-s mt-dim" onClick={back}>
      <span aria-hidden="true">{'‹\u00A0'}</span>Back
    </button>
  ) : (
    <button type="button" className="mt-s mt-dim" onClick={close}>
      Cancel
    </button>
  )

  // The dock's word row: the three steps, the current one underlined, each a
  // way to go there. A step you cannot take yet reads as a word without a
  // press (nothing chosen yet; a project has no goal step; a collection not
  // picked yet). On a side door none is underlined.
  const stepWords = (
    <Words
      value={view}
      ariaLabel="Step"
      options={[
        { id: 'kind', label: 'Kind' },
        { id: 'tune', label: 'Tune', disabled: !substrate || (view === 'connect' && !draft.connection?.collection) },
        {
          id: 'goal',
          label: 'Goal',
          disabled: !substrate || substrate === 'project' || (view === 'connect' && !draft.connection?.collection),
        },
      ]}
      onChange={(id) => {
        if (id === 'goal') toGoal()
        else setView(id)
      }}
    />
  )

  let foot = null
  if (view === 'kind') {
    foot = (
      <>
        <span className="mt-meta mt-dim">{chosen ? `Chosen: ${chosen.name}` : 'Nothing chosen yet'}</span>
        <Btn onClick={() => setView('tune')} disabled={!substrate}>
          Next: tune it
        </Btn>
      </>
    )
  } else if (view === 'tune') {
    // A project carries no goal of its own (its steps are the goal), so step 2
    // is its last step and the primary creates it.
    const noGoalStep = substrate === 'project'
    // The primary keeps its VERB at every step (New-1-Kind / 2-Tune / 3-Goal
    // all print one); what is missing is said in the LEFT slot, beside the
    // draft's read-back, never in place of the verb.
    foot = (
      <>
        {noGoalStep || blocker ? (
          <span className="mt-meta mt-dim mt-ellipsis">{blocker || summary}</span>
        ) : (
          <Btn variant="text" onClick={() => submit()} disabled={submitting}>
            {submitting ? 'Creating…' : willImport ? 'Create and import' : 'Create without a goal'}
          </Btn>
        )}
        {noGoalStep ? (
          <Btn onClick={() => submit()} disabled={!canSubmit || submitting}>
            {submitting ? 'Creating…' : willImport ? 'Create and import' : 'Create track'}
          </Btn>
        ) : (
          <Btn onClick={toGoal}>Next: a goal</Btn>
        )}
      </>
    )
  } else if (view === 'goal') {
    // New-3-Goal.dc.html line 62: the spec line at the left, "Create track" at
    // the right. A blocker replaces the read-back, never the verb.
    foot = (
      <>
        <span className="mt-meta mt-dim mt-ellipsis">{blocker || summary}</span>
        <Btn onClick={() => submit()} disabled={!canSubmit || submitting}>
          {submitting ? 'Creating…' : willImport ? 'Create and import' : 'Create track'}
        </Btn>
      </>
    )
  } else if (view === 'spec') {
    foot = (
      <>
        <Btn
          variant="text"
          onClick={() => {
            if (specDraft) setDraft(specDraft)
            setView('tune')
          }}
          disabled={!specDraft}
        >
          Edit the fields instead
        </Btn>
        <Btn onClick={createFromSpec} disabled={!specDraft || !!specBlocker || submitting}>
          {submitting ? 'Creating…' : specBlocker || 'Create from spec'}
        </Btn>
      </>
    )
  } else {
    foot = (
      <>
        <Btn
          variant="text"
          onClick={() => {
            patch({ connection: null, connectionBackfill: false })
            setView('tune')
          }}
        >
          Log it by hand instead
        </Btn>
        <Btn onClick={() => setView('tune')} disabled={!draft.connection?.collection}>
          Next: tune it
        </Btn>
      </>
    )
  }

  return (
    <PageFrame title={title} left={left} foot={foot} zoom={stepWords} tabs={false} onClose={close}>
      {view === 'kind' ? (
        <>
          <h2 className="mt-h mt-new-h">What does it record?</h2>
          <CreatePresetGrid onPick={pickPreset} selectedId={draft.presetId} />
          <Group className="mt-new-doors">
            <Row onClick={() => setView('spec')}>
              <span className="mt-m">Paste a spec</span>
              <span className="mt-meta mt-dim">a dozen key: value lines ›</span>
            </Row>
            <Row onClick={() => startConnect('kind')}>
              <span className="mt-m">Connect a collection</span>
              <span className="mt-meta mt-dim">count records from your repo ›</span>
            </Row>
          </Group>
        </>
      ) : null}

      {view === 'tune' && substrate ? (
        <>
          <CreatePreviewLane
            draft={draft}
            caption="Week zoom"
            reading={previewReading(draft)}
          />
          <CreateInputConfig draft={draft} patch={patch} patchConfig={patchConfig} onConnect={() => startConnect('tune')} />
        </>
      ) : null}

      {view === 'goal' && substrate ? (
        <>
          <CreatePreviewLane
            draft={draft}
            caption={pace ? `Pace line at ${pace.label}` : 'Week zoom'}
            reading={previewReading(draft)}
            pace={pace}
          />
          <h2 className="mt-new-goalh">A goal? Optional.</h2>
          <p className="mt-new-goalsub">
            A goal draws the pace line and counts the days you kept. Change or remove it any time.
          </p>
          <GoalPicker
            substrate={substrate}
            inputMethod={inputMethod}
            scale={scale}
            unit={unit}
            rating={config.rating || null}
            fields={goalFields}
            rollups={goalRollups}
            goal={draft.goal}
            onChange={(g) => patch({ goal: g })}
            layout="rows"
            tape={draft.color}
          />
        </>
      ) : null}

      {view === 'spec' ? (
        <>
          <h2 className="mt-h mt-new-h">Paste a spec</h2>
          <p className="mt-copy mt-dim mt-new-lede">
            A track is a dozen key: value lines. Paste one from a friend, a post, or your own notes; the same text is
            what Copy spec gives you.
          </p>
          <TextArea
            value={specText}
            onChange={setSpecText}
            label="Spec text"
            rows={10}
            placeholder={SPEC_PLACEHOLDER}
            className="mt-new-spec"
            aria-invalid={spec?.errors?.length ? true : undefined}
            aria-describedby={verdictId}
          />
          {/* The verdict reads itself out as the box fills — politely, since
              it changes on every keystroke. */}
          <div id={verdictId} className="mt-new-verdict" aria-live="polite">
            <span className="mt-m mt-num">{verdict.text}</span>
            {spec?.errors?.length ? <span className="mt-meta mt-dim">{spec.errors[0]}</span> : null}
          </div>
          {spec?.errors?.length > 1 ? (
            <ul className="mt-new-errs">
              {spec.errors.slice(1).map((e) => (
                <li key={e} className="mt-meta mt-dim">
                  {e}
                </li>
              ))}
            </ul>
          ) : null}

          {specDraft ? (
            <>
              <CreatePreviewLane
                draft={specDraft}
                head="Read back"
                caption="Week zoom"
                reading={previewReading(specDraft)}
                pace={previewPace(
                  specDraft.goal,
                  specDraft.substrate === 'number' ? Math.max(0, Math.min(6, Number(specDraft.config.scale) || 0)) : 0,
                  (specDraft.config.unit || '').trim(),
                  specDraft.substrate,
                )}
              />
              <dl className="mt-new-read">
                {specReadBack(specDraft).map(([k, v]) => (
                  <div key={k}>
                    <dt className="mt-meta mt-dim">{k}</dt>
                    <dd className="mt-meta">{v}</dd>
                  </div>
                ))}
              </dl>
            </>
          ) : null}
        </>
      ) : null}

      {view === 'connect' ? (
        <>
          <h2 className="mt-h mt-new-h">Count a collection</h2>
          <p className="mt-copy mt-dim mt-new-lede">
            A number track can read its figures from another collection in your own repository — posts a day, scrobbles
            a week — instead of being logged by hand.
          </p>
          <ConnectionForm
            value={draft.connection}
            onChange={(c) => patch({ connection: c })}
            scale={scale}
            backfill={!!draft.connectionBackfill}
            onBackfillChange={(b) => patch({ connectionBackfill: b })}
          />
        </>
      ) : null}
    </PageFrame>
  )
}

/** The key: value grid a pasted spec reads back as (New-Spec.dc.html). */
function specReadBack(d) {
  const scale = Math.max(0, Math.min(6, Number(d.config.scale) || 0))
  const unit = (d.config.unit || '').trim()
  const method = INPUT_METHOD_META[d.inputMethod]?.label
  const out = [
    ['name', d.name || 'unnamed'],
    ['substrate', `${d.substrate}${method ? ` · ${method.toLowerCase()}` : ''}`],
  ]
  if (unit || scale) out.push(['unit', `${unit || 'none'}${scale ? ` · step ${1 / 10 ** scale}` : ''}`])
  const presets = serializePresets(d.config.presets, scale)
  if (presets) out.push(['quick', presets.map((p) => formatNum(fromStored(p.value, scale))).join(' · ')])
  if ((d.config.categories || []).length) out.push(['categories', d.config.categories.join(' · ')])
  if ((d.config.vocabulary || []).length) out.push(['choices', d.config.vocabulary.join(' · ')])
  const columns = serializeFields(d.config.fields || [])
  if (columns.length) out.push(['columns', columns.map((f) => f.label).join(' · ')])
  if (d.goal) out.push(['goal', goalLine(d.goal, scale, d.substrate)])
  if (d.connection?.collection) out.push(['connection', `${d.connection.collection} · ${d.connection.metric || 'count'}`])
  // "label  brick · public" — the tape label and who sees it read as one line
  // (New-Spec.dc.html).
  const lab = labelOf(d.color)
  out.push(['label', `${lab ? labelName(lab).toLowerCase() : 'none'} · ${d.visibility}`])
  return out
}

import { useState, useEffect, useMemo, useRef } from 'react'
import { ChevronLeft } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Field, { TextField } from './grain/Field.jsx'
import CreatePresetGrid from './CreatePresetGrid.jsx'
import CreateInputConfig from './CreateInputConfig.jsx'
import { serializePresets } from './PresetEditor.jsx'
import { serializeFields } from './StructuredFieldBuilder.jsx'
import { serializeRollups } from './RollupEditor.jsx'
import { serializeMilestones } from './ProjectMilestoneBuilder.jsx'
import { cleanRating } from './RatingRangeEditor.jsx'
import { createTracker, refreshConnection, backfillWithFeedback, toggleFolderMember, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { isConnectable, INPUT_METHODS, INPUT_METHOD_META, PRESET_CATALOG, SUBSTRATE_META, SUBSTRATE_ORDER } from '../constants/kinds.js'
import { cleanConnection } from '../utils/connection.js'

const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)
const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']

const EMPTY_DRAFT = {
  substrate: null,
  inputMethod: null,
  presetId: null,
  name: '',
  description: '',
  icon: '',
  visibility: 'unlisted',
  engagement: '',
  folderUri: '',
  // atproto Spaces destination: null = the public repo (the default), or a
  // space URI to write the tracker and its entries into a permissioned repo.
  // Fixed at create — see trackerStore.createTracker.
  space: null,
  config: {},
  connection: null,
  // UI-only intent: import the source collection's pre-connection history the
  // moment the tracker is created. Never part of the record (cleanConnection
  // whitelists the stored connection fields).
  connectionBackfill: false,
  goal: null,
}

// Build the tracker record fields from the create draft. Emits
// {...shared, inputMethod, ...config, goal}; datetime fields are full ISO.
// Exported so the challenge create wizard can reuse the exact serialization.
export function buildFields(draft) {
  const { substrate, inputMethod, config } = draft
  const scale = Math.max(0, Math.min(6, Number(config.scale) || 0))
  const base = { name: draft.name.trim(), visibility: draft.visibility }
  if (draft.description.trim()) base.description = draft.description.trim()
  if (draft.icon) base.icon = draft.icon
  // Absent = inherit preferences.defaultEngagement (stamped by createTracker).
  if (draft.engagement) base.engagement = draft.engagement

  if (substrate === 'project') {
    base.milestones = serializeMilestones(config.milestones || [])
    base.startDate = new Date().toISOString()
    if (config.targetDate) base.targetDate = dateToIso(config.targetDate)
    return base
  }

  base.inputMethod = substrate === 'dataset' ? 'form' : inputMethod

  // substrateOf() reads `.substrate` off a tracker-shaped object; a bare
  // string always returned false, so a configured connection was dropped.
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

// ---- step 1: live suggestions -------------------------------------------------
// A typed name usually already says what shape it wants ("workout time" is a
// clock, "workouts" is a table of sets). These are cheap keyword reads over the
// SAME preset objects step 2 offers — never a separate code path.
const preset = (id) => PRESET_CATALOG.find((p) => p.id === id)
const NOTE_PRESET = { id: 'note', label: 'Note', blurb: 'Quick lines', icon: 'PenLine', substrate: 'list', inputMethod: 'note', defaults: {} }

const RULES = [
  { re: /\b(time|hours?|hrs?|minutes?|mins?|practice|session|focus|deep work|study|rehears)\b/i, id: 'stopwatch', hint: 'a clock' },
  { re: /\b(workout|lift|lifting|gym|sets?|reps?|meal|meals|recipe|macros|wine|coffee|books?|reading|film|films|movies?|shows?|birds?)\b/i, id: 'multifield', hint: 'a table of columns' },
  { re: /\b(mood|energy|pain|stress|sleep quality|rating|rate|feel|feeling|happiness)\b/i, id: 'rating', hint: 'a comb, 1 to 10' },
  { re: /\b(weight|kg|lbs?|km|miles?|distance|steps?|water|litres?|liters?|ml|money|spend|spent|cost|budget|calories|pages?)\b/i, id: 'measurement', hint: 'a measurement' },
  { re: /\b(cups?|glasses|coffees?|cigarettes?|posts?|count|number of|smokes?|beers?)\b/i, id: 'counter', hint: 'a count you tap' },
  { re: /\b(journal|diary|notes?|note|ideas?|dreams?|thoughts?|gratitude|log)\b/i, id: 'textlog', hint: 'a written log' },
  { re: /\b(darts|golf|tennis|chess|pool|snooker|game|games|match|matches|score|scores)\b/i, id: 'game', hint: 'a scorecard' },
  { re: /\b(project|launch|ship|build|renovation|milestones?|thesis)\b/i, id: 'project', hint: 'a milestone list' },
  { re: /\b(type|kind|category|which|choice|choose)\b/i, id: 'choice', hint: 'a pick from a list' },
]
const FALLBACKS = [
  { id: 'yesno', hint: 'a yes / no a day' },
  { id: 'counter', hint: 'a count you tap' },
  { id: 'measurement', hint: 'a measurement' },
]

function suggestFor(name) {
  const q = (name || '').trim()
  if (!q) return []
  const out = []
  const push = (id, hint) => {
    const p = id === 'note' ? NOTE_PRESET : preset(id)
    if (p && !out.some((s) => s.preset.id === p.id)) out.push({ preset: p, hint })
  }
  for (const r of RULES) if (r.re.test(q)) push(r.id, r.hint)
  for (const f of FALLBACKS) if (out.length < 3) push(f.id, f.hint)
  return out.slice(0, 4)
}

// ---- step 1: paste a spec -----------------------------------------------------
// The inverse of the SpecList a tracker screen copies: `key: value` lines. Only
// the shape-defining keys are read; anything unknown is ignored, and the result
// always lands on step 3 so the user sees exactly what it built.
const lc = (s) => String(s || '').trim().toLowerCase()

function resolveSubstrate(v) {
  const s = lc(v)
  if (SUBSTRATE_ORDER.includes(s)) return s
  return SUBSTRATE_ORDER.find((k) => lc(SUBSTRATE_META[k]?.label) === s) || null
}
function resolveInput(v) {
  const s = lc(v)
  if (INPUT_METHOD_META[s]) return s
  return Object.keys(INPUT_METHOD_META).find((k) => lc(INPUT_METHOD_META[k].label) === s) || null
}

export function parseSpec(text) {
  const map = {}
  for (const line of String(text || '').split(/\r?\n/)) {
    const i = line.indexOf(':')
    if (i < 0) continue
    const k = lc(line.slice(0, i))
    const v = line.slice(i + 1).trim()
    if (k && !(k in map)) map[k] = v
  }

  let substrate = resolveSubstrate(map.substrate)
  let inputMethod = resolveInput(map.input || map.inputmethod)
  if (!substrate && inputMethod) substrate = INPUT_METHOD_META[inputMethod].substrate
  if (!substrate) return { error: 'No substrate line found — a spec needs at least “substrate: number”.' }
  const methods = INPUT_METHODS[substrate] || []
  if (!inputMethod || !methods.includes(inputMethod)) inputMethod = methods[0] || null

  const config = {}
  if (map.unit) config.unit = map.unit
  if (map.scale != null && map.scale !== '') config.scale = Math.max(0, Math.min(6, Math.floor(Number(map.scale) || 0)))
  if (map.rating) {
    const m = map.rating.match(/(-?\d+)\s*[–-]\s*(-?\d+)/)
    if (m) config.rating = { min: Number(m[1]), max: Number(m[2]) }
  }
  if (map.categories) config.categories = map.categories.split(',').map((s) => s.trim()).filter(Boolean)
  if (map.vocabulary) config.vocabulary = map.vocabulary.split(',').map((s) => s.trim()).filter(Boolean)
  if (substrate === 'dataset') {
    config.fields = []
    config.rollups = []
  }
  if (substrate === 'game') Object.assign(config, preset('game')?.defaults || {})
  if (substrate === 'project') config.milestones = []

  // goal: "streak · daily" / "reach · sum · target 2000 · daily" / "none (open)"
  let goal = null
  if (map.goal && !/^none/i.test(map.goal)) {
    const parts = map.goal.split('·').map((s) => s.trim()).filter(Boolean)
    const type = ['streak', 'reach', 'range', 'limit'].find((t) => lc(parts[0]) === t)
    if (type) {
      goal = { type }
      for (const p of parts.slice(1)) {
        const t = lc(p)
        if (['latest', 'sum', 'mean'].includes(t)) goal.aggregation = t
        else if (['daily', 'weekly', 'monthly', 'yearly'].includes(t)) goal.cadence = { frequency: t }
        else {
          const m = t.match(/^target\s+(-?\d+(?:\.\d+)?)$/)
          if (m) goal.targetValue = Number(m[1])
        }
      }
    }
  }

  return {
    draft: {
      ...EMPTY_DRAFT,
      substrate,
      inputMethod,
      presetId: null,
      name: map.name && map.name !== '—' ? map.name : '',
      description: map.description || '',
      icon: map.icon || '',
      visibility: lc(map.visibility) === 'public' ? 'public' : 'unlisted',
      engagement: ['everyone', 'followers', 'following', 'mutuals', 'nobody'].includes(lc(map.engagement)) ? lc(map.engagement) : '',
      config,
      goal,
    },
    note:
      substrate === 'dataset' || substrate === 'game'
        ? 'Columns can’t be read from a spec — add them below before creating.'
        : null,
  }
}

// A Build/Break toggle gets a habit-flavoured goal the moment the goal step is
// reachable — still switchable to None (an open tracker).
function withDefaultGoal(d) {
  if (d.goal || d.substrate !== 'number' || d.inputMethod !== 'toggle') return d
  const goal =
    (d.config.polarity || 'good') === 'bad'
      ? { type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }
      : { type: 'streak', cadence: { frequency: 'daily' } }
  return { ...d, goal }
}

export default function CreateTrackerSheet({ open, onClose }) {
  const [step, setStep] = useState(1)
  const [draft, setDraft] = useState(EMPTY_DRAFT)
  const [submitting, setSubmitting] = useState(false)
  const [pasting, setPasting] = useState(false)
  const [specText, setSpecText] = useState('')
  const [specErr, setSpecErr] = useState('')
  const [specNote, setSpecNote] = useState('')
  const specErrRef = useRef(null)
  const state = useTrackers()

  useEffect(() => {
    if (!open) return
    setStep(1)
    setDraft(EMPTY_DRAFT)
    setSubmitting(false)
    setPasting(false)
    setSpecText('')
    setSpecErr('')
    setSpecNote('')
  }, [open])

  const patch = (p) => setDraft((d) => ({ ...d, ...p }))
  const patchConfig = (p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } }))

  // Picking a shape re-seeds the config (and drops a goal/connection that was
  // configured for the old one) but never touches what the user already typed.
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
  // Re-touching the shape you already chose must not wipe the config you tuned.
  const pickPreset = (p) => setDraft((d) => (d.presetId === p.id ? d : applyPreset(d, p)))

  const { substrate } = draft
  const datasetOk = substrate !== 'dataset' || serializeFields(draft.config.fields || []).length > 0
  const gameOk = substrate !== 'game' || serializeFields(draft.config.roundFields || []).length > 0
  const nameOk = !!draft.name.trim()
  const canSubmit = nameOk && !!substrate && datasetOk && gameOk

  const suggestions = useMemo(() => suggestFor(draft.name), [draft.name])
  // A connection with no collection picked is dropped by buildFields, so the
  // import intent only counts once there's something to import from.
  const willImport = !!draft.connectionBackfill && !!draft.connection?.collection

  const goStep3 = () => setDraft((d) => withDefaultGoal(d))
  const toStep = (n) => {
    if (n === 3) goStep3()
    setStep(n)
  }

  const takeSuggestion = (s) => {
    setDraft((d) => withDefaultGoal(d.presetId === s.preset.id ? d : applyPreset(d, s.preset)))
    setStep(3)
  }

  const stopPasting = () => {
    setPasting(false)
    setSpecErr('')
  }

  const applySpec = () => {
    const res = parseSpec(specText)
    if (res.error) {
      setSpecErr(res.error)
      // The message sits under the textarea, which can be below the fold on a
      // short sheet — bring it to the user rather than making them hunt for it.
      requestAnimationFrame(() => specErrRef.current?.scrollIntoView({ block: 'nearest' }))
      return
    }
    setSpecErr('')
    setSpecNote(res.note || '')
    setDraft(withDefaultGoal(res.draft))
    setPasting(false)
    setStep(3)
  }

  const submit = async () => {
    if (!canSubmit || submitting) return
    setSubmitting(true)
    try {
      const t = await createTracker(substrate, buildFields(draft), { space: draft.space || null })
      if (draft.folderUri) {
        const folder = (state.folders || []).find((f) => f.uri === draft.folderUri)
        // Only file it where the folder can actually reach it: a public folder
        // listing a permissioned tracker's URI would publish that the record
        // exists (and where) to the firehose, which is the one thing choosing a
        // space was meant to avoid.
        if (folder && (folder.space || null) === (t.space || null)) toggleFolderMember(folder, t.uri)
      }
      if (t?.value?.connection?.collection) {
        // A history import derives EVERY day, so it supersedes the forward
        // refresh rather than racing it through syncConnectedTracker's
        // in-flight de-dupe. Both run past onClose(); the toasts are global.
        if (willImport) {
          pushToast('Importing history…')
          backfillWithFeedback(t)
        } else {
          refreshConnection(t)
        }
      }
      onClose()
    } catch {
      /* toast shown by store */
    } finally {
      setSubmitting(false)
    }
  }

  // Every step is named for the step, including the last — a title that becomes
  // the tracker's name repeats the Name field 90px below it and stops saying
  // what the step is for.
  const title = step === 1 ? 'Name it' : step === 2 ? 'How you’ll log it' : 'Anything else'

  // What is stopping Create, in the user's words. It becomes the button label so
  // a disabled primary always says why it is disabled. A started-but-unnamed
  // column already reads as a column on screen, so "add" would be a lie there.
  const blocker = !nameOk
    ? 'Name it to continue'
    : !datasetOk
      ? (draft.config.fields || []).length
        ? 'Name your column to continue'
        : 'Add a column to continue'
      : !gameOk
        ? (draft.config.roundFields || []).length
          ? 'Name your score column to continue'
          : 'Add a score column to continue'
        : ''

  const footer =
    step === 1 && pasting ? (
      // While the paste form is open the footer IS its action — an inline
      // Read it / Cancel pair 33px above a second Cancel is two of everything.
      <div className="g-inline">
        <Btn variant="quiet" onClick={stopPasting}>
          Cancel
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={applySpec} disabled={!specText.trim()}>
          Read it
        </Btn>
      </div>
    ) : step === 1 ? (
      <div className="g-inline">
        <Btn variant="quiet" onClick={onClose} disabled={submitting}>
          Cancel
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={() => setStep(2)} disabled={!nameOk}>
          Next
        </Btn>
      </div>
    ) : step === 2 ? (
      <div className="g-inline">
        <Btn variant="quiet" icon={<ChevronLeft size={16} />} onClick={() => setStep(1)}>
          Back
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={() => toStep(3)} disabled={!substrate}>
          Next
        </Btn>
      </div>
    ) : (
      <div className="g-inline">
        <Btn variant="quiet" icon={<ChevronLeft size={16} />} onClick={() => setStep(2)} disabled={submitting}>
          Back
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={submit} disabled={!canSubmit || submitting} loading={submitting}>
          {submitting ? 'Creating…' : blocker || (willImport ? 'Create & import' : 'Create')}
        </Btn>
      </div>
    )

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={title}
      headerActions={<span className="g-count">{step} of 3</span>}
      footer={footer}
      scrollResetKey={step}
    >
      {step === 1 && !pasting && (
        <>
          <TextField
            className="g-mt-5"
            label="What are you tracking?"
            value={draft.name}
            onChange={(v) => patch({ name: v })}
            placeholder="Water, Workouts, Reading time…"
            maxLength={100}
            autoFocus
          />

          {suggestions.length > 0 && (
            <Section label="Sounds like">
              <Group>
                {suggestions.map((s) => (
                  // The shape is the choice here, so the shape gets the name
                  // slot; the typed name is already in the input just above.
                  <Row
                    key={s.preset.id}
                    label={s.preset.label}
                    sub={s.hint}
                    on={draft.presetId === s.preset.id}
                    onPress={() => takeSuggestion(s)}
                    chevron
                  />
                ))}
              </Group>
            </Section>
          )}

          {/* The link's own 44px box already holds ~15px of air on each side of
              the underline; a 1u block margin on top of that put it 47px adrift
              of the field it belongs under. */}
          <div className="g-mt-3">
            <Btn variant="quiet" size="sm" className="g-spec-link" onClick={() => setPasting(true)}>
              or paste a spec
            </Btn>
          </div>
        </>
      )}

      {step === 1 && pasting && (
        <Field
          className="g-mt-5"
          label="Paste a spec"
          hint={specErr ? undefined : 'Any tracker’s copied spec — “substrate: number”, “unit: ml”, one per line.'}
        >
          <textarea
            className={specErr ? 'g-textarea g-input--err' : 'g-textarea'}
            rows={6}
            value={specText}
            onChange={(e) => {
              setSpecText(e.target.value)
              if (specErr) setSpecErr('')
            }}
            placeholder={'name: Water\nsubstrate: number\ninput: Measurement\nunit: ml\ngoal: reach · sum · target 2000 · daily'}
            aria-label="Tracker spec"
            aria-invalid={specErr ? true : undefined}
            autoFocus
          />
          {specErr && (
            <span className="g-field-err" ref={specErrRef} role="alert">
              {specErr}
            </span>
          )}
        </Field>
      )}

      {step === 2 && <CreatePresetGrid onPick={pickPreset} selectedId={draft.presetId} />}

      {step === 3 && substrate && (
        <>
          {specNote && <p className="g-banner g-mt-5 g-mb-3">{specNote}</p>}
          <CreateInputConfig draft={draft} patch={patch} patchConfig={patchConfig} />
        </>
      )}
    </Sheet>
  )
}

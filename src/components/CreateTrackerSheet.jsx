import { useState, useEffect } from 'react'
import { ChevronLeft } from 'lucide-react'
import Sheet from './Sheet.jsx'
import CreatePresetGrid from './CreatePresetGrid.jsx'
import CreateInputConfig from './CreateInputConfig.jsx'
import GoalPicker from './GoalPicker.jsx'
import { serializePresets } from './PresetEditor.jsx'
import { serializeFields } from './StructuredFieldBuilder.jsx'
import { serializeRollups } from './RollupEditor.jsx'
import { serializeMilestones } from './ProjectMilestoneBuilder.jsx'
import { cleanRating } from './RatingRangeEditor.jsx'
import { createTracker, refreshConnection, toggleFolderMember, useTrackers } from '../state/trackerStore.js'
import { isConnectable, substrateStyle, SUBSTRATE_META } from '../constants/kinds.js'
import { cleanConnection } from '../utils/connection.js'

const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)
const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']

const EMPTY_DRAFT = {
  substrate: null,
  inputMethod: null,
  name: '',
  description: '',
  icon: '',
  visibility: 'unlisted',
  folderUri: '',
  config: {},
  connection: null,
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

  if (substrate === 'project') {
    base.milestones = serializeMilestones(config.milestones || [])
    base.startDate = new Date().toISOString()
    if (config.targetDate) base.targetDate = dateToIso(config.targetDate)
    return base
  }

  base.inputMethod = substrate === 'dataset' ? 'form' : inputMethod

  if (isConnectable(substrate) && draft.connection) {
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
    } else if (inputMethod === 'timer') {
      base.unit = (config.unit || 'min').trim() || 'min'
      base.scale = scale
      const presets = serializePresets(config.presets, scale)
      if (presets) base.presets = presets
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

export default function CreateTrackerSheet({ open, onClose }) {
  const [step, setStep] = useState(1)
  const [draft, setDraft] = useState(EMPTY_DRAFT)
  const [submitting, setSubmitting] = useState(false)
  const state = useTrackers()

  useEffect(() => {
    if (!open) return
    setStep(1)
    setDraft(EMPTY_DRAFT)
    setSubmitting(false)
  }, [open])

  const patch = (p) => setDraft((d) => ({ ...d, ...p }))
  const patchConfig = (p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } }))

  const pickPreset = (preset) => {
    setDraft((d) => ({
      ...EMPTY_DRAFT,
      // keep any name the user might have typed before? No — start clean per preset.
      substrate: preset.substrate,
      inputMethod: preset.inputMethod,
      config: { ...(preset.defaults || {}) },
      goal: null,
    }))
    setStep(2)
  }

  const { substrate } = draft
  const lastStep = substrate === 'project' ? 2 : 3
  const datasetOk = substrate !== 'dataset' || serializeFields(draft.config.fields || []).length > 0
  const gameOk = substrate !== 'game' || serializeFields(draft.config.roundFields || []).length > 0
  const nameOk = !!draft.name.trim()
  const canAdvance = nameOk && datasetOk && gameOk
  const canSubmit = canAdvance

  const goNext = () => {
    if (!canAdvance) return
    // Entering the goal step, give a Toggle a habit-flavored default goal (streak
    // for "Build", limit-0 for "Break") — still switchable to None (open tracker).
    if (step === 2 && substrate === 'number' && draft.inputMethod === 'toggle' && !draft.goal) {
      const polarity = draft.config.polarity || 'good'
      const goal =
        polarity === 'bad'
          ? { type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }
          : { type: 'streak', cadence: { frequency: 'daily' } }
      patch({ goal })
    }
    setStep((s) => Math.min(lastStep, s + 1))
  }

  const submit = async () => {
    if (!canSubmit || submitting) return
    setSubmitting(true)
    try {
      const t = await createTracker(substrate, buildFields(draft))
      if (draft.folderUri) {
        const folder = (state.folders || []).find((f) => f.uri === draft.folderUri)
        if (folder) toggleFolderMember(folder, t.uri)
      }
      if (t?.value?.connection?.collection) refreshConnection(t)
      onClose()
    } catch {
      /* toast shown by store */
    } finally {
      setSubmitting(false)
    }
  }

  const backOrCancel = step === 1 ? onClose : () => setStep((s) => Math.max(1, s - 1))

  const footer =
    step === 1 ? (
      <button className="btn btn-ghost grow" onClick={onClose} disabled={submitting}>
        Cancel
      </button>
    ) : (
      <>
        <button className="btn btn-ghost" onClick={backOrCancel} disabled={submitting}>
          <ChevronLeft size={16} /> Back
        </button>
        {step < lastStep ? (
          <button className="btn btn-primary grow" onClick={goNext} disabled={!canAdvance}>
            Next
          </button>
        ) : (
          <button className="btn btn-primary grow" onClick={submit} disabled={!canSubmit || submitting}>
            {submitting ? 'Creating…' : 'Create'}
          </button>
        )}
      </>
    )

  const title = step === 1 ? 'New tracker' : SUBSTRATE_META[substrate]?.label || 'New tracker'

  return (
    <Sheet open={open} onClose={onClose} title={title} footer={footer} scrollResetKey={step}>
      <div className="stack gap-16" style={substrate ? substrateStyle(substrate) : undefined}>
        <div className="wizard-steps" aria-hidden="true">
          {[1, 2, lastStep === 3 ? 3 : null].filter(Boolean).map((n) => (
            <span key={n} className={`wizard-dot${step >= n ? ' active' : ''}`} />
          ))}
        </div>

        {step === 1 && <CreatePresetGrid onPick={pickPreset} />}
        {step === 2 && <CreateInputConfig draft={draft} patch={patch} patchConfig={patchConfig} />}
        {step === 3 && substrate !== 'project' && (
          <div className="stack gap-16">
            <p className="muted" style={{ margin: 0 }}>
              Any goal? <span className="tiny muted">(optional; leave on None for an open tracker)</span>
            </p>
            <GoalPicker
              substrate={substrate}
              inputMethod={draft.inputMethod}
              scale={Math.max(0, Math.min(6, Number(draft.config.scale) || 0))}
              unit={draft.config.unit || ''}
              rating={draft.config.rating || null}
              fields={serializeFields(draft.config.fields || [])}
              rollups={serializeRollups(draft.config.rollups || [], serializeFields(draft.config.fields || []).filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key)) || []}
              goal={draft.goal}
              onChange={(g) => patch({ goal: g })}
            />
          </div>
        )}
      </div>
    </Sheet>
  )
}

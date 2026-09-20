import { useEffect, useState } from 'react'
import PresetEditor, { deserializePresets, serializePresets } from './PresetEditor.jsx'
import RatingRangeEditor, { cleanRating } from './RatingRangeEditor.jsx'
import Row from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import { Field, TextInput, NumberInput } from './mt/Field.jsx'
import { updateTracker, useTrackers, entriesFor } from '../state/trackerStore.js'
import { inputMethodOf } from '../constants/kinds.js'
import { lockNote } from '../utils/trackSettingsView.js'
import { pushToast } from '../state/toastStore.js'

/**
 * A number track's input settings, as rows inside the Input section.
 *
 * It renders ROWS, not a section of its own: `TrackerSettings` owns the "Input"
 * head so every substrate's settings read as one run (Settings.dc.html).
 *
 * TWO THINGS LOCK ONCE ENTRIES EXIST (R16): the step a measure snaps to (the
 * lexicon `scale`) and a rating's bounds. Both re-interpret integers already
 * written, so the row prints LOCKED and the reason rather than vanishing
 * (rule 5). Unit, quick figures and rating names stay editable forever.
 */
const STEPS = [
  { id: '0', label: '1' },
  { id: '1', label: '0.1' },
  { id: '2', label: '0.01' },
  { id: '3', label: '0.001' },
]

const stepWord = (scale) => String(1 / 10 ** (Number(scale) || 0))

export default function NumberConfigSettings({ tracker }) {
  useTrackers() // subscribe so the lock re-evaluates as entries load
  const v = tracker.value || {}
  const inputMethod = inputMethodOf(tracker)
  const scale = v.scale || 0

  const [unit, setUnit] = useState(v.unit || '')
  const [step, setStep] = useState(String(v.entry?.step ?? 1))
  const [presets, setPresets] = useState(() => deserializePresets(v.presets, scale))
  const [rating, setRating] = useState(v.rating || { min: 1, max: 5, labels: [] })
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    const cur = tracker.value || {}
    setUnit(cur.unit || '')
    setStep(String(cur.entry?.step ?? 1))
    setPresets(deserializePresets(cur.presets, cur.scale || 0))
    setRating(cur.rating || { min: 1, max: 5, labels: [] })
    setDirty(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])

  if (inputMethod === 'toggle') return null // yes / no has nothing to configure

  const count = entriesFor(tracker.uri).length
  const locked = count > 0
  const numeric = inputMethod === 'value' || inputMethod === 'counter'

  const commitUnit = () => {
    const next = unit.trim()
    if ((v.unit || '') === next) return
    updateTracker(tracker, { unit: next || undefined })
  }
  const commitStep = () => {
    const n = Math.max(1, Math.floor(Number(step) || 1))
    setStep(String(n))
    if ((v.entry?.step ?? 1) === n) return
    updateTracker(tracker, { entry: { ...(v.entry || {}), step: n } })
  }
  const setScale = (id) => {
    const next = Math.max(0, Math.min(6, Number(id) || 0))
    if (next === scale) return
    updateTracker(tracker, { scale: next })
  }
  const saveDraft = () => {
    const fields = {}
    if (numeric) fields.presets = serializePresets(presets, scale)
    if (inputMethod === 'rating') fields.rating = cleanRating(rating) || v.rating
    updateTracker(tracker, fields)
    setDirty(false)
    pushToast('Input saved')
  }

  return (
    <>
      {numeric ? (
        <Field k="Unit">
          <TextInput
            value={unit}
            onChange={setUnit}
            onBlur={commitUnit}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault()
                commitUnit()
              }
            }}
            label="Unit"
            maxLength={16}
            placeholder="km, ml, pages…"
          />
        </Field>
      ) : null}

      {inputMethod === 'value' ? (
        locked ? (
          <Row
            k="Step"
            v={stepWord(scale)}
            lock
            note={lockNote(count, 'Changing how many decimals a figure carries')}
          />
        ) : (
          <Field k="Step" as="div" note="Figures snap to this. It can only be set before the first entry.">
            <Words ariaLabel="Step" value={String(scale)} onChange={setScale} options={STEPS} />
          </Field>
        )
      ) : null}

      {inputMethod === 'counter' ? (
        <Field k="Step" note="How much one tap adds.">
          <NumberInput
            value={step}
            onChange={setStep}
            onBlur={commitStep}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault()
                commitStep()
              }
            }}
            label="Step"
            placeholder="1"
          />
        </Field>
      ) : null}

      {inputMethod === 'rating' && locked ? (
        <Row
          k="Rating"
          v={`${rating.min ?? 1} to ${rating.max ?? 5}`}
          lock
          note={lockNote(count, 'Changing the range a rating is read in')}
        />
      ) : null}

      {numeric ? (
        <div className="mt-tset-sub-block">
          <div className="mt-caps--s mt-mb-1">Quick figures</div>
          <PresetEditor
            presets={presets}
            unit={unit}
            onChange={(p) => {
              setPresets(p)
              setDirty(true)
            }}
          />
          <p className="mt-copy mt-dim mt-mt-2">
            The figures the mark sheet offers in one tap. “Add” stacks onto the day, “Set” replaces it.
          </p>
        </div>
      ) : null}

      {inputMethod === 'rating' ? (
        <div className="mt-tset-sub-block">
          <div className="mt-caps--s mt-mb-1">Rating</div>
          <RatingRangeEditor
            value={rating}
            locked={locked}
            onChange={(r) => {
              setRating(r)
              setDirty(true)
            }}
          />
        </div>
      ) : null}

      {dirty ? (
        <div className="mt-tset-save">
          <Btn onClick={saveDraft}>Save the input</Btn>
        </div>
      ) : null}
    </>
  )
}

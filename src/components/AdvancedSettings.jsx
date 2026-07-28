import { useState, useEffect } from 'react'
import { Plus, X } from 'lucide-react'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import Field, { TextField } from './grain/Field.jsx'
import OptionList from './grain/OptionList.jsx'
import { updateTracker } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { toStored, fromStored } from '../utils/scale.js'
import { generateRkey } from '../utils/tid.js'

// The logging control, with what each one costs you stated on the row. The stored
// lexicon values are unchanged — only the words are Grain's (there are no sliders
// here any more; a value is scrubbed along its own row).
const METHODS = [
  { value: 'manual', label: 'Manual', sub: 'Type the number yourself.' },
  { value: 'slider', label: 'Scrub', sub: 'Drag along the row between min and max.' },
  { value: 'dropdown', label: 'List', sub: 'Pick one of the choices below.' },
  { value: 'cycle', label: 'Cycle', sub: 'Each tap advances to the next choice.' },
]
const METHOD_LABEL = Object.fromEntries(METHODS.map((m) => [m.value, m.label]))

const numStr = (scaled, scale) => (scaled == null ? '' : String(fromStored(scaled, scale)))
const has = (s) => String(s).trim() !== '' && Number.isFinite(Number(s))

// Editable option rows (real-number strings) <-> lexicon entryOptions (scaled).
function toRows(options, scale) {
  return (options || []).map((o) => ({ id: generateRkey(), label: o.label || '', value: o.value == null ? '' : String(fromStored(o.value, scale)) }))
}
function toOptions(rows, scale) {
  const out = rows
    .filter((r) => has(r.value))
    .map((r) => {
      const o = { value: toStored(Number(r.value), scale) }
      if (r.label.trim()) o.label = r.label.trim()
      return o
    })
  return out.length ? out : undefined
}

// Data-entry settings for numeric trackers: the logging control plus min/max
// guardrails that block out-of-range entries (a per-day hard cap). Writes the
// tracker's `entry` config.
//
// GRAIN: nothing here is "advanced" any more — it is on the screen, flat, like
// every other option (rule 5).
export default function AdvancedSettings({ tracker }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const e = v.entry || {}

  const [method, setMethod] = useState(e.method || 'manual')
  const [min, setMin] = useState(numStr(e.min, scale))
  const [max, setMax] = useState(numStr(e.max, scale))
  const [step, setStep] = useState(numStr(e.step, scale))
  const [rows, setRows] = useState(() => toRows(e.options, scale))
  const [dirty, setDirty] = useState(false)
  const [pickMethod, setPickMethod] = useState(false)

  useEffect(() => {
    const ee = tracker.value?.entry || {}
    const sc = tracker.value?.scale || 0
    setMethod(ee.method || 'manual')
    setMin(numStr(ee.min, sc))
    setMax(numStr(ee.max, sc))
    setStep(numStr(ee.step, sc))
    setRows(toRows(ee.options, sc))
    setDirty(false)
  }, [tracker.uri])

  const touch = (fn) => (val) => {
    fn(val)
    setDirty(true)
  }
  const updateRow = (id, patch) => {
    setRows((rs) => rs.map((r) => (r.id === id ? { ...r, ...patch } : r)))
    setDirty(true)
  }
  const addRow = () => {
    setRows((rs) => [...rs, { id: generateRkey(), label: '', value: '' }])
    setDirty(true)
  }
  const removeRow = (id) => {
    setRows((rs) => rs.filter((r) => r.id !== id))
    setDirty(true)
  }

  const usesOptions = method === 'dropdown' || method === 'cycle'
  const rangeBad = method === 'slider' && has(min) && has(max) && Number(max) <= Number(min)
  const noOptions = usesOptions && rows.filter((r) => has(r.value)).length === 0

  const save = () => {
    const entry = { method }
    if (has(min)) entry.min = toStored(Number(min), scale)
    if (has(max)) entry.max = toStored(Number(max), scale)
    if (method === 'slider' && has(step) && Number(step) > 0) entry.step = Math.max(1, toStored(Number(step), scale))
    if (usesOptions) entry.options = toOptions(rows, scale)
    // Nothing worth storing (plain manual, no guardrails) -> clear the config.
    const bare = entry.method === 'manual' && entry.min == null && entry.max == null && !entry.options
    updateTracker(tracker, { entry: bare ? undefined : entry })
    setDirty(false)
    pushToast('Advanced settings saved', 'success')
  }

  return (
    <Section label="Input & limits">
      <div className="g-stack">
        {/* Flush groups: the control list expands directly under its row. */}
        <div>
          <Group>
            <Row
              units={2}
              label="Logging control"
              sub={METHODS.find((m) => m.value === method)?.sub}
              value={METHOD_LABEL[method] || method}
              onPress={() => setPickMethod((o) => !o)}
              aria-expanded={pickMethod}
            />
          </Group>
          {pickMethod && (
            <OptionList
              ariaLabel="Logging control"
              value={method}
              onChange={(m) => {
                setPickMethod(false)
                touch(setMethod)(m)
              }}
              options={METHODS}
            />
          )}
        </div>

        <div className="g-cols">
          <TextField
            label={`Min value${v.unit ? ` (${v.unit})` : ''}`}
            type="number"
            inputMode="decimal"
            value={min}
            placeholder="none"
            onChange={touch(setMin)}
          />
          <TextField
            label={`Max / daily cap${v.unit ? ` (${v.unit})` : ''}`}
            type="number"
            inputMode="decimal"
            value={max}
            placeholder="none"
            onChange={touch(setMax)}
          />
        </div>
        <p className="g-lede">
          Guardrails: a day’s value outside this range is blocked. For sum trackers the day’s total is capped, so Max
          acts as a daily limit. It also sets the scrub range.
        </p>

        {method === 'slider' && (
          <TextField
            label="Step"
            type="number"
            inputMode="decimal"
            value={step}
            placeholder="1"
            onChange={touch(setStep)}
            error={rangeBad ? 'Max must be greater than Min.' : !has(min) || !has(max) ? 'Set both Min and Max to scrub.' : undefined}
          />
        )}

        {usesOptions && (
          <Field label="Choices" error={noOptions ? 'Add at least one choice to use this control.' : undefined}>
            <div className="g-stack">
              {rows.map((r, i) => (
                <div className="g-inline" key={r.id}>
                  <input
                    className="g-input g-grow"
                    value={r.label}
                    onChange={(ev) => updateRow(r.id, { label: ev.target.value })}
                    placeholder="Label (optional)"
                    maxLength={40}
                    aria-label={`Choice ${i + 1} label`}
                  />
                  <input
                    className="g-input"
                    style={{ maxWidth: 'calc(var(--u) * 4)' }}
                    type="number"
                    inputMode="decimal"
                    value={r.value}
                    onChange={(ev) => updateRow(r.id, { value: ev.target.value })}
                    placeholder={v.unit || 'value'}
                    aria-label={`Choice ${i + 1} value`}
                  />
                  <Btn iconOnly variant="quiet" icon={<X size={15} />} ariaLabel={`Remove choice ${i + 1}`} onClick={() => removeRow(r.id)} />
                </div>
              ))}
              <Btn icon={<Plus size={16} />} onClick={addRow}>
                Add choice
              </Btn>
            </div>
          </Field>
        )}

        {dirty && (
          <Btn variant="primary" onClick={save} disabled={rangeBad}>
            Save input &amp; limits
          </Btn>
        )}
      </div>
    </Section>
  )
}

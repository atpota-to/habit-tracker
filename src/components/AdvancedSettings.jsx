import { useState, useEffect } from 'react'
import { ChevronDown, ChevronRight, Plus, X } from 'lucide-react'
import Segmented from './Segmented.jsx'
import { updateTracker } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { toStored, fromStored } from '../utils/scale.js'
import { generateRkey } from '../utils/tid.js'

const METHODS = [
  { value: 'manual', label: 'Manual' },
  { value: 'slider', label: 'Slider' },
  { value: 'dropdown', label: 'List' },
  { value: 'cycle', label: 'Cycle' },
]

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

// Advanced, drill-down data-entry settings for numeric trackers: the logging
// control (manual / slider / list / cycle) plus min/max guardrails that block
// out-of-range entries (a per-day hard cap). Writes the tracker's `entry` config.
export default function AdvancedSettings({ tracker }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const e = v.entry || {}

  const [open, setOpen] = useState(false)
  const [method, setMethod] = useState(e.method || 'manual')
  const [min, setMin] = useState(numStr(e.min, scale))
  const [max, setMax] = useState(numStr(e.max, scale))
  const [step, setStep] = useState(numStr(e.step, scale))
  const [rows, setRows] = useState(() => toRows(e.options, scale))
  const [dirty, setDirty] = useState(false)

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
    <div className="field">
      <button type="button" className="adv-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        {open ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
        <span className="grow" style={{ textAlign: 'left' }}>Advanced · input &amp; limits</span>
        <span className="tiny muted">{METHODS.find((m) => m.value === method)?.label}</span>
      </button>

      {open && (
        <div className="stack" style={{ gap: 12, marginTop: 6 }}>
          <div className="field">
            <label>Logging control</label>
            <Segmented value={method} onChange={touch(setMethod)} options={METHODS} />
            <p className="tiny muted">
              How you enter values: a number field, a slider between min/max, a list of choices, or a cycle button that advances to the next choice on each tap.
            </p>
          </div>

          <div className="row gap-16">
            <div className="field grow">
              <label>Min value{v.unit ? ` (${v.unit})` : ''}</label>
              <input className="input tnum" type="number" inputMode="decimal" value={min} onChange={(ev) => touch(setMin)(ev.target.value)} placeholder="none" />
            </div>
            <div className="field grow">
              <label>Max / daily cap{v.unit ? ` (${v.unit})` : ''}</label>
              <input className="input tnum" type="number" inputMode="decimal" value={max} onChange={(ev) => touch(setMax)(ev.target.value)} placeholder="none" />
            </div>
          </div>
          <p className="tiny muted" style={{ marginTop: -4 }}>
            Guardrails: a day’s value outside this range is blocked. For sum trackers the day’s total is capped, so Max acts as a daily limit. Also sets the slider range.
          </p>

          {method === 'slider' && (
            <div className="field">
              <label>Slider step</label>
              <input className="input tnum" type="number" inputMode="decimal" value={step} onChange={(ev) => touch(setStep)(ev.target.value)} placeholder="1" style={{ maxWidth: 140 }} />
              {(!has(min) || !has(max)) && <p className="tiny danger-text">Set both Min and Max to use the slider.</p>}
              {rangeBad && <p className="tiny danger-text">Max must be greater than Min.</p>}
            </div>
          )}

          {usesOptions && (
            <div className="field">
              <label>Choices</label>
              <div className="stack" style={{ gap: 8 }}>
                {rows.map((r) => (
                  <div className="row" key={r.id} style={{ gap: 8, alignItems: 'flex-start' }}>
                    <input className="input grow" value={r.label} onChange={(ev) => updateRow(r.id, { label: ev.target.value })} placeholder="Label (optional)" maxLength={40} />
                    <input
                      className="input tnum"
                      style={{ maxWidth: 96 }}
                      type="number"
                      inputMode="decimal"
                      value={r.value}
                      onChange={(ev) => updateRow(r.id, { value: ev.target.value })}
                      placeholder={v.unit || 'value'}
                    />
                    <button className="btn btn-icon btn-ghost" onClick={() => removeRow(r.id)} aria-label="Remove choice">
                      <X size={15} />
                    </button>
                  </div>
                ))}
                <button className="btn" type="button" onClick={addRow}>
                  <Plus size={16} /> Add choice
                </button>
              </div>
              {rows.filter((r) => has(r.value)).length === 0 && <p className="tiny danger-text">Add at least one choice to use this control.</p>}
            </div>
          )}

          {dirty && (
            <button className="btn btn-primary" onClick={save} disabled={rangeBad}>
              Save advanced settings
            </button>
          )}
        </div>
      )}
    </div>
  )
}

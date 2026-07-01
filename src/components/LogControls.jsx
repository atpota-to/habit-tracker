import { useState, useEffect } from 'react'
import { RotateCw } from 'lucide-react'
import { logValue } from '../state/trackerStore.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { todayValueScaled } from '../utils/metrics.js'

// Alternative data-entry controls for numeric trackers, driven by the tracker's
// advanced `entry` config: slider, dropdown, and cycle (each tap advances to the
// next option). Manual (number field) stays in each surface's own markup. All
// controls SET today's datapoint to the chosen scaled value.

// Resolve the effective method, degrading to 'manual' when the chosen control
// lacks the config it needs (a slider with no range, a list with no options).
export function entryMethod(tracker) {
  const e = tracker?.value?.entry
  const m = e?.method
  if (m === 'slider') return e.min != null && e.max != null && e.max > e.min ? 'slider' : 'manual'
  if (m === 'dropdown' || m === 'cycle') return (e.options || []).length ? m : 'manual'
  return 'manual'
}

// Slider needs its own full-width row; inline controls (dropdown/cycle) sit in a
// compact control slot.
export function isBlockControl(method) {
  return method === 'slider'
}

function optionText(o, scale, unit) {
  if (o.label) return o.label
  return `${formatNum(fromStored(o.value, scale))}${unit ? ` ${unit}` : ''}`
}

function SliderControl({ tracker, entries, variant }) {
  const v = tracker.value || {}
  const e = v.entry || {}
  const scale = v.scale || 0
  const step = e.step && e.step > 0 ? e.step : Math.max(1, 10 ** scale)
  const today = todayValueScaled(entries)
  const clamp = (n) => Math.min(e.max, Math.max(e.min, n))
  const [val, setVal] = useState(() => clamp(today != null ? today : e.min))
  useEffect(() => {
    setVal(clamp(today != null ? today : e.min))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])

  const big = variant === 'footer'
  return (
    <>
      <div className="log-slider grow">
        <input
          className="log-range"
          type="range"
          min={e.min}
          max={e.max}
          step={step}
          value={val}
          onChange={(ev) => setVal(Number(ev.target.value))}
          aria-label="Choose value"
        />
        <div className="log-slider-readout tnum">
          {formatNum(fromStored(val, scale))}
          {v.unit ? ` ${v.unit}` : ''}
        </div>
      </div>
      <button className={`btn btn-primary${big ? ' btn-lg' : ''}`} onClick={() => logValue(tracker, val)}>
        Log
      </button>
    </>
  )
}

function DropdownControl({ tracker, variant }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const options = v.entry?.options || []
  const onPick = (ev) => {
    const i = ev.target.value
    if (i === '') return
    logValue(tracker, options[Number(i)].value)
    ev.target.value = '' // reset so the same value can be logged again
  }
  return (
    <select className={`select log-select${variant === 'footer' ? ' grow' : ''}`} defaultValue="" onChange={onPick} aria-label="Log a value">
      <option value="" disabled>
        Log a value…
      </option>
      {options.map((o, i) => (
        <option key={i} value={i}>
          {optionText(o, scale, v.unit)}
        </option>
      ))}
    </select>
  )
}

function CycleControl({ tracker, entries, variant }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const options = v.entry?.options || []
  const today = todayValueScaled(entries)
  const curIdx = options.findIndex((o) => o.value === today)
  const advance = () => {
    const next = options[(curIdx + 1 + options.length) % options.length]
    logValue(tracker, next.value)
  }
  const label = curIdx >= 0 ? optionText(options[curIdx], scale, v.unit) : 'Tap to log'
  return (
    <button
      className={`btn log-cycle${variant === 'footer' ? ' btn-lg grow' : ''}`}
      onClick={advance}
      aria-label="Advance to next value"
      title="Each tap advances to the next value"
    >
      <RotateCw size={15} />
      <span className="tnum">{label}</span>
    </button>
  )
}

// One control for the current method. Callers render this for slider/dropdown/
// cycle; manual falls through to their existing number field.
export default function EntryControl({ tracker, entries, variant = 'footer' }) {
  const method = entryMethod(tracker)
  if (method === 'slider') return <SliderControl tracker={tracker} entries={entries} variant={variant} />
  if (method === 'dropdown') return <DropdownControl tracker={tracker} variant={variant} />
  if (method === 'cycle') return <CycleControl tracker={tracker} entries={entries} variant={variant} />
  return null
}

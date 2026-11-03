// Value guardrails for number trackers (value/counter/rating inputs). The
// advanced `entry` config carries optional min/max bounds (scaled integers)
// applied to a day's final datapoint — a hard block that prevents fat-fingered
// entries and, for reach:sum goals whose datapoint is the day's running total,
// doubles as a daily cap. Enforcement is centralized in the store's logNumber()/
// editDay() so every entry path (manual, presets, slider, dropdown, cycle) is covered.
//
// A measured tracker (D-24) stores its bounds in its base unit like every
// figure, so the comparison stays on stored integers; only the message's
// figure converts, into the reader's unit ("Over the daily cap of 31.07 mi").
import { fromStored } from './scale.js'
import { formatNum } from './format.js'
import { measuredFigureStored } from './figures.js'

// Validate a final (per-day) scaled datapoint against a tracker's entry bounds.
// Returns { ok: true } or { ok: false, message } describing the breached limit.
// `tracker` (optional) lets a measured tracker say its bound in the reader's unit.
export function checkGuardrail(entry, finalScaled, scale = 0, unit = '', tracker = null) {
  if (!entry || finalScaled == null) return { ok: true }
  const u = unit ? ` ${unit}` : ''
  const bound = (stored) => measuredFigureStored(tracker, stored, { trim: true }) ?? `${formatNum(fromStored(stored, scale))}${u}`
  if (entry.min != null && finalScaled < entry.min) {
    return { ok: false, message: `Below the minimum of ${bound(entry.min)}` }
  }
  if (entry.max != null && finalScaled > entry.max) {
    return { ok: false, message: `Over the daily cap of ${bound(entry.max)}` }
  }
  return { ok: true }
}

// Whether a tracker enforces any guardrail (used for UI hints).
export function hasGuardrail(entry) {
  return !!entry && (entry.min != null || entry.max != null)
}

// Value guardrails for number trackers (value/counter/rating/timer inputs). The
// advanced `entry` config carries optional min/max bounds (scaled integers)
// applied to a day's final datapoint — a hard block that prevents fat-fingered
// entries and, for reach:sum goals whose datapoint is the day's running total,
// doubles as a daily cap. Enforcement is centralized in the store's logNumber()/
// editDay() so every entry path (manual, presets, slider, dropdown, cycle) is covered.
import { fromStored } from './scale.js'
import { formatNum } from './format.js'

// Validate a final (per-day) scaled datapoint against a tracker's entry bounds.
// Returns { ok: true } or { ok: false, message } describing the breached limit.
export function checkGuardrail(entry, finalScaled, scale = 0, unit = '') {
  if (!entry || finalScaled == null) return { ok: true }
  const u = unit ? ` ${unit}` : ''
  if (entry.min != null && finalScaled < entry.min) {
    return { ok: false, message: `Below the minimum of ${formatNum(fromStored(entry.min, scale))}${u}` }
  }
  if (entry.max != null && finalScaled > entry.max) {
    return { ok: false, message: `Over the daily cap of ${formatNum(fromStored(entry.max, scale))}${u}` }
  }
  return { ok: true }
}

// Whether a tracker enforces any guardrail (used for UI hints).
export function hasGuardrail(entry) {
  return !!entry && (entry.min != null || entry.max != null)
}

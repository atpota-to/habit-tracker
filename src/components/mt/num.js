/**
 * The pure maths the mt primitives run inside a pointermove or an rAF tick:
 * zero imports, zero React, zero DOM, side-effect free.
 *
 * Multitrack's replacement for the helper half of the deleted `utils/grain.js`
 * (docs/multitrack.md §0.2, which retires that file with the GRAIN library);
 * `cx` lives next door in `cx.js`. Nothing here knows about trackers,
 * entries or the store.
 */

/** Clamp `v` into [lo, hi]. */
export function clamp(v, lo, hi) {
  return v < lo ? lo : v > hi ? hi : v
}

/**
 * Snap a raw number onto the step grid and clamp it into range.
 * Values across the app are SCALED INTEGERS (utils/scale.js), so the result is
 * rounded to the nearest whole step rather than floored.
 */
export function snapToStep(raw, step = 1, min = 0, max = 100) {
  const s = Number(step) || 1
  const n = Math.round(Number(raw) / s) * s
  // Re-round to kill float drift from `raw / s * s` on fractional steps.
  const fixed = Math.abs(s) < 1 ? Number(n.toFixed(6)) : n
  return clamp(fixed, min, max)
}

/** 0…1 position of `value` inside [min, max]. Degenerate ranges read as 0. */
export function ratio(value, min, max) {
  const span = max - min
  if (!Number.isFinite(span) || span === 0) return 0
  return clamp((value - min) / span, 0, 1)
}

/** 0…100 — the number you put in an inline `width: N%`. */
export function pct(value, min, max) {
  return ratio(value, min, max) * 100
}

/** A CSS percentage string, rounded to 2dp so we don't churn the style attr. */
export function pctStr(value, min, max) {
  return `${Math.round(pct(value, min, max) * 100) / 100}%`
}

/** Local wall clock as HH:MM — the Jot's gutter voice. */
export function hhmm(date = new Date()) {
  const d = date instanceof Date ? date : new Date(date)
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

/** Up to two initials for the square avatar fallback. */
export function initials(name) {
  const s = String(name || '').trim()
  if (!s) return '?'
  const parts = s.replace(/^@/, '').split(/[\s._-]+/).filter(Boolean)
  if (parts.length === 0) return '?'
  if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase()
  return (parts[0][0] + parts[1][0]).toUpperCase()
}

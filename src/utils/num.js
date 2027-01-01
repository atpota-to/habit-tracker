// Small pure maths for controls and drawing: clamping, stepping, ratios and
// the avatar initials. Zero imports, nothing about trackers or the store.
//
// Salvaged from the legacy `components/mt/num.js` (its `hhmm` is
// `utils/timeOfDay.js#clockTime` now).

/** Clamp `v` into [lo, hi]. */
export function clamp(v, lo, hi) {
  return v < lo ? lo : v > hi ? hi : v
}

/**
 * Snap a raw number onto the step grid and clamp it into range. Values are
 * scaled integers (utils/scale.js), so it rounds to the nearest whole step.
 */
export function snapToStep(raw, step = 1, min = 0, max = 100) {
  const s = Number(step) || 1
  const n = Math.round(Number(raw) / s) * s
  // Re-round to kill float drift from `raw / s * s` on fractional steps.
  const fixed = Math.abs(s) < 1 ? Number(n.toFixed(6)) : n
  return clamp(fixed, min, max)
}

/** 0..1 position of `value` inside [min, max]. Degenerate ranges read as 0. */
export function ratio(value, min, max) {
  const span = max - min
  if (!Number.isFinite(span) || span === 0) return 0
  return clamp((value - min) / span, 0, 1)
}

/** 0..100, for an inline `width: N%`. */
export function pct(value, min, max) {
  return ratio(value, min, max) * 100
}

/** A CSS percentage string, rounded to 2dp so a style attribute does not churn. */
export function pctStr(value, min, max) {
  return `${Math.round(pct(value, min, max) * 100) / 100}%`
}

/** Up to two initials for an avatar fallback ('?' for an empty name). */
export function initials(name) {
  const s = String(name || '').trim()
  if (!s) return '?'
  const parts = s.replace(/^@/, '').split(/[\s._-]+/).filter(Boolean)
  if (parts.length === 0) return '?'
  if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase()
  return (parts[0][0] + parts[1][0]).toUpperCase()
}

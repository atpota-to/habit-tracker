// Pure helpers for the GRAIN primitive library (`src/components/grain/*`).
//
// Zero imports, zero React, zero DOM: every function here is called from inside
// a pointermove or a requestAnimationFrame tick, so it has to be cheap and
// side-effect free. Presentation only — nothing in here knows about trackers,
// entries or the store.
//
// See docs/grain.md §D for the primitives that consume these.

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

/** Local wall clock as HH:MM — the margin-jot gutter voice. */
export function hhmm(date = new Date()) {
  const d = date instanceof Date ? date : new Date(date)
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

/**
 * A ticking stopwatch reading: `M:SS`, or `H:MM:SS` past an hour.
 * (utils/duration.js#formatClock is the app-wide seconds formatter; this is the
 * millisecond form the RunningBand ticks on, kept here so the primitives have
 * no dependency on feature utils.)
 */
export function formatClockMs(ms) {
  const total = Math.max(0, Math.floor(Number(ms) || 0) / 1000)
  const h = Math.floor(total / 3600)
  const m = Math.floor((total % 3600) / 60)
  const s = Math.floor(total % 60)
  const ss = String(s).padStart(2, '0')
  return h ? `${h}:${String(m).padStart(2, '0')}:${ss}` : `${m}:${ss}`
}

/** Epoch ms from an ISO string, a Date, or a number. `null` when unparseable. */
export function toMs(v) {
  if (v == null) return null
  if (typeof v === 'number') return Number.isFinite(v) ? v : null
  if (v instanceof Date) return Number.isFinite(v.getTime()) ? v.getTime() : null
  const t = Date.parse(v)
  return Number.isFinite(t) ? t : null
}

/** Local YYYY-MM-DD for a Date (never UTC — days are local everywhere here). */
export function dayKey(date = new Date()) {
  const d = date instanceof Date ? date : new Date(date)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

/** Is this date-ish value today, in local time? Accepts 'YYYY-MM-DD' or an ISO stamp. */
export function isToday(date) {
  if (!date) return false
  const today = dayKey()
  if (typeof date === 'string') return date.slice(0, 10) === today
  const d = date instanceof Date ? date : new Date(date)
  return Number.isFinite(d.getTime()) && dayKey(d) === today
}

/**
 * Right-align a series into a fixed number of cells — the CORE SAMPLE rule:
 * today is the RIGHT-MOST cell, and a short history is padded on the LEFT.
 * Longer histories are trimmed from the left (oldest first).
 */
export function rightAlign(items, cells, pad = null) {
  const list = Array.isArray(items) ? items : []
  const n = Math.max(0, Math.floor(cells) || 0)
  if (list.length >= n) return list.slice(list.length - n)
  return Array.from({ length: n - list.length }, () => pad).concat(list)
}

/**
 * TAP TEMPO statistics from a list of `performance.now()` stamps.
 * `slowed` is the honest reading the rig surfaced: the last gap is meaningfully
 * longer than the first, i.e. the reps got harder.
 */
export function tapStats(times, slowedRatio = 1.6) {
  const t = Array.isArray(times) ? times : []
  const gapsMs = []
  for (let i = 1; i < t.length; i++) gapsMs.push(t[i] - t[i - 1])
  const avgMs = gapsMs.length ? gapsMs.reduce((a, b) => a + b, 0) / gapsMs.length : 0
  const firstMs = gapsMs.length ? gapsMs[0] : 0
  const lastMs = gapsMs.length ? gapsMs[gapsMs.length - 1] : 0
  return {
    count: t.length,
    gapsMs,
    avgMs,
    firstMs,
    lastMs,
    slowed: gapsMs.length > 1 && lastMs > firstMs * slowedRatio,
  }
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

/**
 * SPEC TEXT as plain lines — `key: value`, one per row. This is the whole point
 * of the spec block: a tracker's configuration is pasteable, diffable and
 * shareable as text.
 */
export function specToText(items) {
  return (Array.isArray(items) ? items : [])
    .map((it) => {
      const k = it?.key ?? it?.label ?? ''
      const v = it?.text ?? (typeof it?.value === 'string' || typeof it?.value === 'number' ? it.value : '')
      return `${k}: ${v}`
    })
    .filter((line) => line.trim() !== ':')
    .join('\n')
}

/**
 * Reduced-motion, as a plain function (no hook, safe inside event handlers).
 * The CSS clamps transitions already; this gates JS-driven loops and the pulse.
 */
export function prefersReducedMotion() {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false
  try {
    return window.matchMedia('(prefers-reduced-motion: reduce)').matches
  } catch {
    return false
  }
}

/** Join class names, dropping falsy ones. `className` is always appended last. */
export function cx(...parts) {
  return parts.filter(Boolean).join(' ')
}

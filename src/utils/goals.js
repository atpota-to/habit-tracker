// Pure goal engine — the single source of truth for whether a tracker's goal is
// met. Like leveling, it DERIVES status from world-readable records and NEVER
// stores it: the same tracker + entries recompute the same status on any device,
// offline, with no AppView read. Reused by tracker goal badges, DashboardWidget
// goal lines, and Project linked-milestone completion (§2d of the build spec).
//
// Contract (deriveGoalStatus return shape, R12):
//   { type, met, progress, current, target, min, max, unit, direction, label, indeterminate }
//   - type:  'none'|'streak'|'reach'|'range'|'limit'
//   - met:   bool | null   (null for no-goal or unresolvable — NEVER true for no-goal)
//   - progress: 0..1 | null
//   - current/target/min/max: REAL (unscaled) numbers | null
//   - indeterminate: true when data not loaded / linked target missing / bound key gone
//
// Composes metrics.js internals (habitStreak/targetCurrentScaled/meanScaled/
// entriesInScope/successCount/loggedPeriodCount/periodProgress) — imported, never
// duplicated. Dataset/list goals project entries → scalar-per-day via the pure
// analytics helpers before running the shared number logic.

import { fromStored } from './scale.js'
import { formatFixed } from './format.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import {
  habitStreak,
  successCount,
  loggedPeriodCount,
  periodProgress,
  targetCurrentScaled,
  meanScaled,
  entriesInScope,
  PERIOD_LABEL,
} from './metrics.js'
import { dailyItemCounts, dailyDurationTotals, fieldSeries, rollupSeries } from './analytics.js'
import { formatDuration } from './duration.js'
import { measuredFigure } from './figures.js'
import { goalFigureOpts } from './figureHelpers.js'
import { stampDay } from './dates.js'

const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : null)

function startOfDay(d) {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}

// Fraction of the way from `start` to `target`, direction-aware (mirrors the old
// TargetDetail math). Returns 0..∞ (clamp at the call site).
function targetFraction(current, start, target, direction) {
  const denom = direction === 'increase' ? target - start : start - target
  const numer = direction === 'increase' ? current - start : start - current
  if (!denom) return current === target ? 1 : 0
  return numer / denom
}

// Latest logged reading in a series, as a REAL number (null when none).
function latestReading(series, scale) {
  const arr = series || []
  if (!arr.length) return null
  const v = Number(arr[arr.length - 1]?.value?.value)
  return Number.isFinite(v) ? fromStored(v, scale) : null
}

// Days since the most recent positive value in a series (for Limit cap-0 "days
// since / quit"). null when nothing positive was ever logged.
function daysSinceLastPositive(series, now) {
  let latest = null
  for (const e of series || []) {
    if ((Number(e.value?.value) || 0) > 0) {
      const d = e.value?.date
      if (d != null && (latest == null || d > latest)) latest = d
    }
  }
  if (latest == null) return null
  const last = startOfDay(new Date(`${latest}T00:00:00`))
  return Math.max(0, Math.round((startOfDay(now) - last) / 86400000))
}

// The full return shape with sane defaults; callers override what they compute.
function shape(over = {}) {
  return {
    type: 'none',
    met: null,
    progress: null,
    current: null,
    target: null,
    min: null,
    max: null,
    unit: '',
    direction: null,
    label: null,
    indeterminate: false,
    ...over,
  }
}

// Resolve a tracker's entries into a scalar-per-something series plus the scale
// used to convert metric outputs and goal targets into REAL numbers. Used for
// reach/range/limit (streak resolves its own count series). Returns a flag object
// { missing } (dataset bound key gone) or { invalid } (basis=value on a dataset).
function resolveSeries(tracker, entries, goal) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  if (substrate === 'number') {
    // Entry values are scaled ints at the tracker scale; targets share that scale.
    const scale = v.scale || 0
    return { series: entries, outputScale: scale, targetScale: scale, unit: v.unit || '' }
  }
  if (substrate === 'time') {
    // Sessions collapse to summed seconds per LOCAL day — REAL whole seconds
    // (scale 0), and goal targets are stored in raw seconds too. Aggregation
    // stays goal-driven (reach sum = cumulative total, mean = avg/day), so no
    // basisCount. `fmt` renders second-counts as durations in derived labels.
    return { series: dailyDurationTotals(entries), outputScale: 0, targetScale: 0, unit: '', fmt: formatDuration }
  }
  if (substrate === 'list') {
    // List has no per-entry value beyond 1 → basis is forced to count (R/§2d).
    return { series: dailyItemCounts(entries), outputScale: 0, targetScale: 0, unit: 'items', basisCount: true }
  }
  if (substrate === 'game') {
    // v1: a game goal measures matches played per day (basis forced to count) —
    // like list. Score/best/wins goals are deferred (they'd need a game-specific
    // basis, which would break the byte-identical #goal parity contract).
    return { series: dailyItemCounts(entries), outputScale: 0, targetScale: 0, unit: 'games', basisCount: true }
  }
  if (substrate === 'dataset') {
    const basis = goal?.basis
    if (basis === 'count') {
      return { series: dailyItemCounts(entries), outputScale: 0, targetScale: 0, unit: 'rows', basisCount: true }
    }
    if (basis === 'field') {
      const f = (v.fields || []).find((x) => x.key === goal.key)
      if (!f) return { missing: true }
      // fieldSeries applies fromStored with the field scale → REAL values; the
      // goal target is stored at the same field scale.
      return { series: fieldSeries(entries, goal.key, f.scale || 0), outputScale: 0, targetScale: f.scale || 0, unit: f.unit || '' }
    }
    if (basis === 'rollup') {
      const r = (v.rollups || []).find((x) => x.key === goal.key)
      if (!r) return { missing: true }
      const fieldScales = {}
      for (const f of v.fields || []) fieldScales[f.key] = f.scale || 0
      // Rollups evaluate over REAL field values → REAL output (scale 0).
      return { series: rollupSeries(entries, r, fieldScales), outputScale: 0, targetScale: 0, unit: '' }
    }
    // basis:'value' (or absent) on a dataset is invalid — no single per-row value.
    return { invalid: true }
  }
  // project / unknown — no time-series goal; treated as open by the caller.
  return { series: entries, outputScale: v.scale || 0, targetScale: v.scale || 0, unit: v.unit || '' }
}

function deriveStreak(tracker, entries, goal, now) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  // Streak counts activity per period: number uses raw entries (value = the
  // logged count), list/dataset use per-day row counts ("logged a row on time").
  const series = substrate === 'number' ? entries || [] : dailyItemCounts(entries)
  const cadence = goal.cadence || {}
  const freq = cadence.frequency || 'daily'
  const times = Math.max(1, Math.floor(Number(cadence.timesPerPeriod)) || 1)
  const unitWord = (Object.hasOwn(PERIOD_LABEL, freq) && PERIOD_LABEL[freq]) || 'day'
  const streak = habitStreak(series, freq, times, now)
  const rate = Math.floor(Number(cadence.rate)) || 0

  if (rate > 0) {
    // Forgiving streak: hit ≥ rate% of logged periods.
    const done = successCount(series, freq, times)
    const total = loggedPeriodCount(series, freq)
    const pct = total ? Math.round((done / total) * 100) : 0
    return shape({
      type: 'streak',
      met: pct >= rate,
      progress: clamp01(pct / rate),
      current: pct,
      target: rate,
      unit: '%',
      label: `${pct}% of ${unitWord}s (goal ${rate}%)`,
    })
  }

  const prog = periodProgress(series, freq, times, now)
  return shape({
    type: 'streak',
    met: prog.met,
    progress: clamp01(prog.count / times),
    current: streak,
    target: null,
    label: `${streak} ${unitWord} streak`,
  })
}

/**
 * The day a total or a count counts from (D-30: `countFrom: 'start'`, a dated
 * goal renewed or begun afresh, "24 books by 31 Dec" counting this year's),
 * as a day key; '' when it counts everything (absent, `'all'`, a latest
 * reading, a mean, or a total over a period, which its period windows).
 * `agg` is how the goal adds up (a count sums); `tracker`, when given, dates
 * a goal with no `startDate` from the tracker's `createdAt`.
 */
export function countFromDay(goal, agg = goal?.aggregation || 'latest', tracker = null) {
  if (!goal || goal.type !== 'reach' || goal.countFrom !== 'start') return ''
  if (agg !== 'sum' || goal.scope === 'current') return ''
  // A goal saved with it always carries its start; else the tracker's own.
  return stampDay(goal.startDate) || stampDay(tracker?.value?.createdAt)
}

function deriveReach(goal, series, outputScale, targetScale, unit, now, tracker = null) {
  const agg = series.basisCount ? 'sum' : goal.aggregation || 'latest'
  const startScaled = Number(goal.startValue) || 0
  // `scope`/`period` narrow the entries to the current period. They were only
  // honoured for `mean`; a summed reach ("20 km a week") needs the same window,
  // and the shared #goal def already carries the fields for every aggregation.
  // `latest` is a single reading, so a window changes nothing for it. A total
  // or a count counting from its start (countFromDay) counts from that day.
  const from = countFromDay(goal, agg, tracker)
  const windowed = from ? series.list.filter((e) => String(e?.value?.date || '') >= from) : series.list
  const scoped = goal.scope && agg !== 'latest' ? entriesInScope(windowed, goal, now) : windowed
  const raw = agg === 'mean' ? meanScaled(scoped) : targetCurrentScaled(scoped, agg, startScaled)
  const currentReal = fromStored(raw, outputScale)
  const targetReal = fromStored(Number(goal.targetValue) || 0, targetScale)
  const startReal = fromStored(startScaled, targetScale)
  const direction = goal.direction || 'increase'
  const met = direction === 'increase' ? currentReal >= targetReal : currentReal <= targetReal
  const disp = series.fmt || round
  return shape({
    type: 'reach',
    met,
    progress: clamp01(targetFraction(currentReal, startReal, targetReal, direction)),
    current: currentReal,
    target: targetReal,
    unit,
    direction,
    label: series.figure
      ? `${series.figure(currentReal, { bare: true })} / ${series.figure(targetReal, { trim: true })}`
      : `${disp(currentReal)} / ${disp(targetReal)} ${unit}`.trim(),
  })
}

function deriveRange(goal, series, outputScale, targetScale, unit) {
  const currentReal = latestReading(series.list, outputScale)
  const min = goal.min != null ? fromStored(Number(goal.min), targetScale) : null
  const max = goal.max != null ? fromStored(Number(goal.max), targetScale) : null
  const met = currentReal != null && (min == null || currentReal >= min) && (max == null || currentReal <= max)
  return shape({
    type: 'range',
    met: currentReal == null ? null : met,
    indeterminate: currentReal == null,
    progress: currentReal == null ? null : met ? 1 : 0,
    current: currentReal,
    min,
    max,
    unit,
    label: series.figure
      ? `${series.figure(currentReal)} (${series.figure(min, { bare: true, trim: true })}–${series.figure(max, { bare: true, trim: true })})`.trim()
      : `${round(currentReal)} ${unit} (${round(min)}–${round(max)})`.trim(),
  })
}

function deriveLimit(goal, series, outputScale, targetScale, unit, now) {
  const cadence = goal.cadence || {}
  const window = cadence.frequency || 'daily'
  const targetReal = fromStored(Number(goal.targetValue) || 0, targetScale)
  const direction = goal.direction || 'decrease'

  // Cap 0 → "days since" / quit treatment: maximize the run of clean days.
  if (targetReal === 0) {
    const windowCount = fromStored(periodProgress(series.list, window, 1, now).count, outputScale)
    const since = daysSinceLastPositive(series.list, now)
    return shape({
      type: 'limit',
      met: windowCount <= 0,
      progress: null,
      current: since,
      target: 0,
      unit: 'days',
      direction,
      label: since == null ? 'no logs yet' : `${since} days clean`,
    })
  }

  const currentReal = fromStored(periodProgress(series.list, window, 1, now).count, outputScale)
  const met = currentReal <= targetReal
  const disp = series.fmt || round
  return shape({
    type: 'limit',
    met,
    progress: targetReal > 0 ? clamp01(currentReal / targetReal) : currentReal <= 0 ? 1 : 0,
    current: currentReal,
    target: targetReal,
    unit,
    direction,
    label: series.figure
      ? `${series.figure(currentReal, { bare: true })} / ${series.figure(targetReal, { trim: true })}`
      : `${disp(currentReal)} / ${disp(targetReal)} ${unit}`.trim(),
  })
}

function round(n) {
  if (n == null || !Number.isFinite(n)) return ''
  return formatFixed(n, 2, { trim: true })
}

/**
 * A reach goal's figure day by day, as this engine reads it (the same series
 * resolveSeries gives deriveReach), for the pace toward it (utils/goalPace.js,
 * D-30): `{ agg, days, targetScale }`, `days` ascending `[{ date, value }]`
 * in REAL numbers, each the day's total ('sum', a count too) or its last
 * reading ('latest'), from the day it counts from when it counts from its
 * start (countFromDay); `targetScale` the scale the goal's own figures
 * (targetValue, checkpoints) are stored at. null for another goal, entries
 * not loaded, or a dataset key that is gone.
 */
export function goalSeriesDays(tracker, entries, goal = goalOf(tracker)) {
  if (!tracker || !goal || goal.type !== 'reach' || entries == null) return null
  const r = resolveSeries(tracker, entries, goal)
  if (!r || r.missing || r.invalid) return null
  const agg = r.basisCount ? 'sum' : goal.aggregation || 'latest'
  if (agg === 'mean') return null
  // Counting from its start, the days before it count for nothing, as the
  // engine reads them (deriveReach's window).
  const from = countFromDay(goal, agg, tracker)
  const byDay = new Map()
  // Stable by date: the series' own order within a day decides its last reading.
  const list = (r.series || []).filter((e) => e?.value?.date && (!from || String(e.value.date) >= from)).map((e, i) => [e, i])
  list.sort((a, b) => String(a[0].value.date).localeCompare(String(b[0].value.date)) || a[1] - b[1])
  for (const [e] of list) {
    const v = fromStored(Number(e.value?.value) || 0, r.outputScale)
    const d = e.value.date
    byDay.set(d, agg === 'sum' ? (byDay.get(d) || 0) + v : v)
  }
  const days = [...byDay.entries()].map(([date, value]) => ({ date, value }))
  return { agg, days, targetScale: r.targetScale }
}

/**
 * Derive a tracker's current goal status. Pure, offline-safe, device-independent.
 *
 * @param {object} tracker  a loaded tracker ({ substrate, value:{ goal, scale, ... } })
 * @param {Array}  entries  its entries ([{ value:{ date, value, fields, ... } }]).
 *                          `null`/`undefined` = NOT YET LOADED → indeterminate.
 * @param {{now?: Date}} [opts]
 * @returns the §2d shape. Renders NOTHING when type==='none'.
 */
export function deriveGoalStatus(tracker, entries, { now = new Date() } = {}) {
  // Linked target missing / not passed → indeterminate (never a false complete).
  if (!tracker) return shape({ indeterminate: true })

  const goal = goalOf(tracker)
  // No goal, or a goal object with an absent type = OPEN (R12 sentinel). The
  // `current` peek is still handy (latest reading) but met/target/progress are null.
  if (!goal || goal.type == null) {
    const v = tracker.value || {}
    const current = substrateOf(tracker) === 'number' ? latestReading(entries, v.scale || 0) : null
    return shape({ type: 'none', current, unit: v.unit || '', met: null, progress: null, indeterminate: false })
  }

  // Entries not loaded yet → indeterminate (callers must not paint a false 100%).
  if (entries == null) return shape({ type: goal.type, indeterminate: true })

  if (goal.type === 'streak') return deriveStreak(tracker, entries, goal, now)

  // reach/range/limit all read a projected scalar series.
  const resolved = resolveSeries(tracker, entries, goal)
  if (resolved.missing || resolved.invalid) {
    // Dataset bound field/rollup key gone, or basis=value on a dataset.
    return shape({ type: goal.type, indeterminate: true })
  }
  // A measured goal's label reads in the viewer's units ("14.10 / 20 km");
  // every number in the shape (current, target, min, max) and `unit` stay the
  // record's (base units for a measured tracker: the R12 contract).
  const o = goalFigureOpts(tracker, goal)
  const figure = o ? (n, x) => measuredFigure(tracker, n, { ...o, ...x }) : null
  const bag = { list: resolved.series, basisCount: !!resolved.basisCount, fmt: resolved.fmt || null, figure }
  const { outputScale, targetScale, unit } = resolved

  if (goal.type === 'reach') return deriveReach(goal, bag, outputScale, targetScale, unit, now, tracker)
  if (goal.type === 'range') return deriveRange(goal, bag, outputScale, targetScale, unit)
  if (goal.type === 'limit') return deriveLimit(goal, bag, outputScale, targetScale, unit, now)

  // Unknown goal type — treat as unresolvable rather than complete.
  return shape({ type: goal.type, indeterminate: true })
}

export default deriveGoalStatus

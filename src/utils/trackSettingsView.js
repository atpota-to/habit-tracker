// Pure readers for the TRACK SETTINGS screen (MULTITRACK §G "Track settings",
// artboards Settings / Settings-Goal / Settings-Fields / Settings-Categories).
//
// PRESENTATION ONLY. Nothing here writes, derives a goal status or reaches the
// store: it turns a tracker record + its entries into the words and figures the
// settings rows print. The real derivation lives in `utils/goals.js`,
// `utils/metrics.js` and `utils/analytics.js` and is only ever READ from here.

import {
  SUBSTRATE_META,
  INPUT_METHOD_META,
  substrateOf,
  inputMethodOf,
} from '../constants/kinds.js'
import { buckets, dailyItemCounts, dailyDurationTotals, fieldSeries, rollupSeries } from './analytics.js'
import { formatDuration } from './duration.js'
import { formatNum } from './format.js'
import { fromStored, formatStored } from './scale.js'
import { TINTS } from './labels.js'

/** "2 entries" / "1 entry" — misses are counted, never scolded (§I). */
export const plural = (n, one, many) => `${formatNum(n)} ${n === 1 ? one : many}`

const MONTH = { month: 'short', day: 'numeric' }

/** The oldest entry's local day, as "Jun 2" — or null when there are none. */
export function firstEntryDay(entries) {
  let first = null
  for (const e of entries || []) {
    const d = e.value?.date
    if (d && (first == null || d < first)) first = d
  }
  if (!first) return null
  const dt = new Date(`${first}T00:00:00`)
  return Number.isNaN(dt.getTime()) ? null : dt.toLocaleDateString(undefined, MONTH)
}

/**
 * The one dim sentence under the track's name on the settings screen —
 * "Number · km · 71 entries since Jun 2 · public · every setting is a row".
 */
export function settingsSummary(tracker, entries = []) {
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  const method = inputMethodOf(tracker)
  const out = []
  const meta = SUBSTRATE_META[substrate]
  if (meta) out.push(meta.label)
  const mm = method ? INPUT_METHOD_META[method] : null
  if (mm && mm.label !== meta?.label) out.push(mm.label)
  if (v.unit) out.push(v.unit)
  else if ((v.categories || []).length) out.push(plural(v.categories.length, 'category', 'categories'))
  else if ((v.fields || []).length) out.push(plural(v.fields.length, 'field', 'fields'))
  else if ((v.milestones || []).length) out.push(plural(v.milestones.length, 'step', 'steps'))
  const n = (entries || []).length
  const since = firstEntryDay(entries)
  if (n) out.push(since ? `${plural(n, 'entry', 'entries')} since ${since}` : plural(n, 'entry', 'entries'))
  else out.push('nothing logged yet')
  out.push(v.visibility === 'public' ? 'public' : 'unlisted')
  out.push('every setting is a row')
  return out.join(' · ')
}

/** The reason an input setting is locked, with the count that locks it. */
export function lockNote(count, what = 'Changing how figures are read') {
  return `${what} would re-interpret ${plural(count, 'stored entry', 'stored entries')}. Duplicate the track to start fresh.`
}

/**
 * The scale a goal's numbers are written in: a dataset goal bound to a field
 * reads that field's decimals, a count or rollup none, everything else the
 * track's own. (Mirrors `mt/spec.js#goalScale` — one rule, two readers.)
 */
export function goalScaleOf(v, goal) {
  if (goal?.basis === 'field' && goal.key) return (v?.fields || []).find((f) => f.key === goal.key)?.scale || 0
  if (goal?.basis === 'count' || goal?.basis === 'rollup') return 0
  return v?.scale || 0
}

/**
 * What a goal measures, as a REAL-valued per-day series plus how to print it.
 * The same split `utils/goals.js#resolveSeries` makes, for the settings chart
 * alone — it never decides whether a goal is met.
 *
 * @returns {{points:Array, scale:number, unit:string, fmt:Function}}
 */
export function goalMeasure(tracker, entries = [], goal = null) {
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  const num = (n) => formatNum(Math.round(n * 100) / 100)
  if (substrate === 'time') {
    return { points: dailyDurationTotals(entries), scale: 0, unit: '', fmt: (s) => formatDuration(Math.round(s)) }
  }
  if (substrate === 'list' || substrate === 'game') {
    return { points: dailyItemCounts(entries), scale: 0, unit: substrate === 'game' ? 'games' : 'items', fmt: num }
  }
  if (substrate === 'dataset') {
    const basis = goal?.basis
    if (basis === 'field') {
      const f = (v.fields || []).find((x) => x.key === goal.key)
      if (!f) return { points: [], scale: 0, unit: '', fmt: num }
      return { points: fieldSeries(entries, goal.key, f.scale || 0), scale: 0, unit: f.unit || '', fmt: num }
    }
    if (basis === 'rollup') {
      const r = (v.rollups || []).find((x) => x.key === goal.key)
      if (!r) return { points: [], scale: 0, unit: '', fmt: num }
      const scales = {}
      for (const f of v.fields || []) scales[f.key] = f.scale || 0
      return { points: rollupSeries(entries, r, scales), scale: 0, unit: '', fmt: num }
    }
    return { points: dailyItemCounts(entries), scale: 0, unit: 'rows', fmt: num }
  }
  const s = v.scale || 0
  return { points: entries || [], scale: s, unit: v.unit || '', fmt: (n) => formatStored(Math.round(n * 10 ** s), s) }
}

const PERIOD_OF = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

/** The bucket a goal is read in: its cadence, its period, else the week. */
export function goalPeriod(goal) {
  if (!goal) return 'week'
  if (goal.type === 'streak' || goal.type === 'limit') return PERIOD_OF[goal.cadence?.frequency || 'daily'] || 'day'
  if (goal.period === 'rolling') return 'week'
  return goal.period || 'week'
}

const PERIOD_WORD = { day: 'days', week: 'weeks', month: 'months', year: 'years' }
const PERIOD_DAYS = { day: 1, week: 7, month: 31, year: 366 }

/**
 * The last `n` periods read against the goal — the bar strip at the top of the
 * goal editor (Settings-Goal.dc.html: "Last 4 weeks against this goal · Met 2
 * of 4", bars in the tape colour with the goal line across them).
 *
 * @returns {{bars:Array<{key,label,value,met}>, target:number|null, unit:string,
 *            fmt:Function, met:number, of:number, period:string, periodWord:string}}
 */
export function goalPeriods(tracker, entries = [], goal = null, n = 4) {
  const v = tracker?.value || {}
  const period = goalPeriod(goal)
  const { points, scale, unit, fmt } = goalMeasure(tracker, entries, goal)
  const agg =
    goal?.type === 'streak' ? 'count' : goal?.aggregation === 'mean' ? 'mean' : goal?.aggregation === 'latest' ? 'last' : 'sum'
  const all = buckets(points, { period, aggregation: agg, scale, fill: true, rangeDays: PERIOD_DAYS[period] * n })
  const bars = all.slice(-n)

  const gScale = goalScaleOf(v, goal)
  let target = null
  if (goal?.type === 'reach' || goal?.type === 'limit') target = fromStored(Number(goal.targetValue) || 0, gScale)
  else if (goal?.type === 'range') target = fromStored(Number(goal.max) || 0, gScale)
  else if (goal?.type === 'streak') target = Math.max(1, Number(goal.cadence?.timesPerPeriod) || 1)

  const hit = (val) => {
    if (goal?.type === 'limit') return val <= (target ?? 0)
    if (goal?.type === 'range') {
      const lo = fromStored(Number(goal.min) || 0, gScale)
      return val >= lo && val <= (target ?? 0)
    }
    if (target == null) return false
    return goal?.direction === 'decrease' ? val <= target : val >= target
  }

  const marked = bars.map((b) => ({ key: b.key, label: b.label, value: b.value, met: goal ? hit(b.value) : false }))
  return {
    bars: marked,
    target,
    unit,
    fmt,
    met: marked.filter((b) => b.met).length,
    of: marked.length,
    period,
    periodWord: PERIOD_WORD[period] || 'weeks',
  }
}

/** "8.0 km" — a target with its unit, in the measure's own voice. */
export function readTarget(fmt, unit, value) {
  if (value == null) return ''
  const f = fmt(value)
  return unit ? `${f} ${unit}` : f
}

// ---------------------------------------------------------------- dataset

const FIELD_TYPE_WORD = {
  number: 'number',
  text: 'text',
  choice: 'choice',
  rating: 'rating',
  duration: 'duration',
  toggle: 'yes / no',
}

/** The type tag printed at the right of a field row (Settings-Fields). */
export const fieldTypeWord = (f) => FIELD_TYPE_WORD[f?.type] || 'number'

/** The dim line under a field's name — "kg · step 0.5 · required". */
export function fieldDetail(f) {
  if (!f) return ''
  const bits = []
  if (f.unit) bits.push(f.unit)
  if ((f.type === 'number' || f.type === 'duration') && f.scale) bits.push(`step ${1 / 10 ** f.scale}`)
  if (f.type === 'rating') bits.push(`${f.min ?? 1} to ${f.max ?? 5}`)
  if (f.type === 'choice') bits.push((f.vocabulary || []).join(' · ') || 'no choices yet')
  if (f.required) bits.push('required')
  return bits.join(' · ')
}

/** "sets × reps × weight" — the rollup's expression in reading signs. */
export function rollupDetail(r, fields = []) {
  const expr = String(r?.expr || '')
  const names = new Map((fields || []).map((f) => [f.key, f.label || f.key]))
  const pretty = expr
    .replace(/[a-z0-9_]+/gi, (k) => names.get(k) || k)
    .replace(/\*/g, '×')
    .replace(/\//g, '÷')
  return pretty.trim()
}

// ---------------------------------------------------------------- time

/**
 * One row per category in a time track (Settings-Categories): its tint, how
 * many sessions it holds this week, and its share of the week's seconds.
 * Uncategorised sessions are counted but never invented as a category.
 */
export function categoryRows(tracker, entries = []) {
  const cats = tracker?.value?.categories || []
  const week = new Map()
  const all = new Map()
  let weekTotal = 0
  const cutoff = new Date()
  cutoff.setHours(0, 0, 0, 0)
  cutoff.setDate(cutoff.getDate() - 6)
  const from = `${cutoff.getFullYear()}-${String(cutoff.getMonth() + 1).padStart(2, '0')}-${String(cutoff.getDate()).padStart(2, '0')}`

  for (const e of entries || []) {
    const label = e.value?.choice || ''
    const secs = Number(e.value?.value) || 0
    all.set(label, (all.get(label) || 0) + 1)
    if ((e.value?.date || '') >= from) {
      week.set(label, (week.get(label) || 0) + secs)
      weekTotal += secs
    }
  }

  const rows = cats.map((label, i) => {
    const secs = week.get(label) || 0
    return {
      label,
      tint: TINTS[Math.min(i, TINTS.length - 1)],
      sessions: all.get(label) || 0,
      seconds: secs,
      pct: weekTotal ? secs / weekTotal : 0,
    }
  })
  const loose = week.get('') || 0
  return { rows, weekTotal, uncategorised: all.get('') || 0, uncategorisedSeconds: loose }
}

export default settingsSummary

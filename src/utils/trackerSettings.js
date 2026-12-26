// Tracker settings readers (pure): the summary line, why a setting is fixed,
// what a goal measures and how it did over its last periods, whether an
// edited goal differs from the stored one, and the words the field,
// rollup and category rows print.
//
// Salvaged from the legacy `trackSettingsView.js` and
// `components/TrackerSettings.jsx#configLine`. Changes: the copy follows
// docs/design/spec.md §7 (the three visibility words, "Fixed once you log",
// "tracker" for the noun); `categoryRows` reports counts and shares only, no
// tints (the new UI shades categories from tokens); `configLine` resolves a
// project's linked steps through `project.js#resolveMilestones`, given the
// trackers and entries, instead of the store.

import { SUBSTRATE_META, INPUT_METHOD_META, substrateOf } from '../constants/kinds.js'
import { buckets, dailyItemCounts, dailyDurationTotals, fieldSeries, rollupSeries } from './analytics.js'
import { formatDurationPadded } from './duration.js'
import { formatFixed, formatNum } from './format.js'
import { fromStored } from './scale.js'
import { dayKey } from './dates.js'
import { projectSteps } from './project.js'
import { figureUnit, isMeasured, measuredFigure } from './figures.js'

/** "2 entries" / "1 entry", the count grouped like every other figure. */
export const plural = (n, one, many) => `${formatNum(n)} ${n === 1 ? one : many}`

/** The oldest entry's local day as "Jun 2", or null when there are none. */
export function firstEntryDay(entries) {
  let first = null
  for (const e of entries || []) {
    const d = e.value?.date
    if (d && (first == null || d < first)) first = d
  }
  if (!first) return null
  const dt = new Date(`${first}T00:00:00`)
  return Number.isNaN(dt.getTime()) ? null : dt.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
}

/** Who sees a tracker, in the spec's words: 'public', 'off your profile' or 'a private space'. */
export function visibilityWords(tracker) {
  if (tracker?.space) return 'a private space'
  return tracker?.value?.visibility === 'public' ? 'public' : 'off your profile'
}

/**
 * The one line under a tracker's name in its settings: what it is, what it
 * counts in, how much it holds since when, and who sees it.
 * "Number · km · 71 entries since Jun 2 · public".
 */
export function settingsSummary(tracker, entries = []) {
  const v = tracker?.value || {}
  const out = []
  const meta = SUBSTRATE_META[substrateOf(tracker)]
  if (meta) out.push(meta.label)
  // A measured one (D-24) in the unit its reader reads, never its base unit.
  if (isMeasured(tracker)) out.push(figureUnit(tracker))
  else if (v.unit) out.push(v.unit)
  else if ((v.categories || []).length) out.push(plural(v.categories.length, 'category', 'categories'))
  else if ((v.fields || []).length) out.push(plural(v.fields.length, 'field', 'fields'))
  else if ((v.milestones || []).length) out.push(plural(v.milestones.length, 'step', 'steps'))
  const n = (entries || []).length
  const since = firstEntryDay(entries)
  if (n) out.push(since ? `${plural(n, 'entry', 'entries')} since ${since}` : plural(n, 'entry', 'entries'))
  else out.push('nothing logged yet')
  out.push(visibilityWords(tracker))
  return out.join(' · ')
}

/**
 * Why a setting cannot change, with the count that fixes it: changing it
 * would re-read figures already written.
 */
export function lockNote(count) {
  return `Fixed once you log: ${plural(count, 'entry', 'entries')} already use it. Duplicate the tracker to start fresh.`
}

/**
 * The scale a goal's numbers are written in: a dataset goal bound to a field
 * reads that field's decimals, a count or rollup none, else the tracker's own.
 */
export function goalScaleOf(v, goal) {
  if (goal?.basis === 'field' && goal.key) return (v?.fields || []).find((f) => f.key === goal.key)?.scale || 0
  if (goal?.basis === 'count' || goal?.basis === 'rollup') return 0
  return v?.scale || 0
}

/**
 * What a goal measures, as a REAL-valued per-day series and how to print it
 * (the same split `utils/goals.js#resolveSeries` makes; it never decides
 * whether a goal is met).
 *
 * A measured amount, column or total (D-24) keeps its series and scale in
 * record (base) units; `unit` and `fmt` read them as its reader does
 * ("km", "5.23"), through `figure` (its utils/figures.js opts). `measured`
 * says so; a free-text one is unchanged.
 *
 * @returns {{ points: Array, scale: number, unit: string, fmt: Function, figure: object|null, measured: boolean }}
 */
export function goalMeasure(tracker, entries = [], goal = null) {
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  const num = (n) => formatNum(Math.round(n * 100) / 100)
  // The measured reading of `base` for these figures opts, or `base` as it is.
  const read = (base, figure) => {
    if (!figure || !isMeasured(tracker, figure)) return { ...base, figure: null, measured: false }
    return { ...base, unit: figureUnit(tracker, figure), fmt: (n) => measuredFigure(tracker, n, { ...figure, bare: true }), figure, measured: true }
  }
  if (substrate === 'time') {
    return read({ points: dailyDurationTotals(entries), scale: 0, unit: '', fmt: (s) => formatDurationPadded(Math.round(s)) }, null)
  }
  if (substrate === 'list' || substrate === 'game') {
    return read({ points: dailyItemCounts(entries), scale: 0, unit: substrate === 'game' ? 'games' : 'items', fmt: num }, null)
  }
  if (substrate === 'dataset') {
    const basis = goal?.basis
    if (basis === 'field') {
      const f = (v.fields || []).find((x) => x.key === goal.key)
      if (!f) return read({ points: [], scale: 0, unit: '', fmt: num }, null)
      return read({ points: fieldSeries(entries, goal.key, f.scale || 0), scale: 0, unit: f.unit || '', fmt: num }, { field: goal.key })
    }
    if (basis === 'rollup') {
      const r = (v.rollups || []).find((x) => x.key === goal.key)
      if (!r) return read({ points: [], scale: 0, unit: '', fmt: num }, null)
      const scales = {}
      for (const f of v.fields || []) scales[f.key] = f.scale || 0
      return read({ points: rollupSeries(entries, r, scales), scale: 0, unit: '', fmt: num }, { field: { rollup: goal.key } })
    }
    return read({ points: dailyItemCounts(entries), scale: 0, unit: 'rows', fmt: num }, null)
  }
  const s = v.scale || 0
  return read({ points: entries || [], scale: s, unit: v.unit || '', fmt: (n) => formatFixed(Math.round(n * 10 ** s) / 10 ** s, s) }, {})
}

const PERIOD_OF = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

/** The bucket a goal is read in ('day' | 'week' | 'month' | 'year'): its cadence, its period, else the week. */
export function goalPeriod(goal) {
  if (!goal) return 'week'
  if (goal.type === 'streak' || goal.type === 'limit') return PERIOD_OF[goal.cadence?.frequency || 'daily'] || 'day'
  if (goal.period === 'rolling') return 'week'
  if (goal.period) return goal.period
  // A reach with a cadence and no period ("8 glasses a day", the latest
  // reading each day) is read in its cadence's buckets.
  return PERIOD_OF[goal.cadence?.frequency] || 'week'
}

const PERIOD_WORD = { day: 'days', week: 'weeks', month: 'months', year: 'years' }
const PERIOD_DAYS = { day: 1, week: 7, month: 31, year: 366 }

// The start of the period after the one starting at `d`.
function nextPeriod(d, period) {
  const x = new Date(d)
  if (period === 'week') x.setDate(x.getDate() + 7)
  else if (period === 'month') x.setMonth(x.getMonth() + 1)
  else if (period === 'year') x.setFullYear(x.getFullYear() + 1)
  else x.setDate(x.getDate() + 1)
  return x
}

// When the tracker began: its createdAt, or its first entry's day if that
// is earlier (an imported history), else null.
function bornAt(tracker, entries) {
  let born = null
  const c = tracker?.value?.createdAt ? new Date(tracker.value.createdAt) : null
  if (c && !Number.isNaN(c.getTime())) born = c
  for (const e of entries || []) {
    const d = e?.value?.date
    if (!d) continue
    const day = new Date(`${d}T00:00:00`)
    if (!Number.isNaN(day.getTime()) && (!born || day < born)) born = day
  }
  return born
}

/**
 * The last `n` periods read against a goal (the note under a goal editor:
 * "Met 3 of the last 4 days").
 *
 * Only periods the tracker existed in are read. The period under way is not
 * over, so it never reads as a miss: it counts once it is met in a way more
 * logging can't undo (a streak, or a reach that grows), and otherwise the
 * window is the `n` periods before it.
 *
 * @param {{ now?: Date }} [opts]
 * @returns {{ bars: Array<{ key, label, value, met }>, target: number|null,
 *   unit: string, fmt: Function, met: number, of: number, period: string,
 *   periodWord: string, current: boolean }}
 *   current: the window ends with the period under way
 */
export function goalPeriods(tracker, entries = [], goal = null, n = 4, { now = new Date() } = {}) {
  const v = tracker?.value || {}
  const period = goalPeriod(goal)
  const { points, scale, unit, fmt } = goalMeasure(tracker, entries, goal)
  const agg =
    goal?.type === 'streak' ? 'count' : goal?.aggregation === 'mean' ? 'mean' : goal?.aggregation === 'latest' ? 'last' : 'sum'
  // One period more than asked, so the window still holds `n` once the
  // period under way is set aside.
  const all = buckets(points, { period, aggregation: agg, scale, fill: true, rangeDays: PERIOD_DAYS[period] * (n + 1) })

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

  const born = bornAt(tracker, entries)
  let marked = all
    .filter((b) => !(b.date instanceof Date) || !born || nextPeriod(b.date, period) > born)
    .filter((b) => !(b.date instanceof Date) || b.date <= now)
    .map((b) => ({ key: b.key, label: b.label, value: b.value, met: goal ? hit(b.value) : false, date: b.date }))
  const last = marked[marked.length - 1]
  const underWay = !!last && last.date instanceof Date && now < nextPeriod(last.date, period)
  // Met so far, for good: a streak's count or a growing reach only rises
  // (a limit, a range, an average or a "less" goal can still turn).
  const settled = goal?.type === 'streak' || (goal?.type === 'reach' && goal.direction !== 'decrease' && goal.aggregation !== 'mean')
  if (underWay && !(last.met && settled)) marked = marked.slice(0, -1)
  const bars = marked.slice(-n).map(({ date, ...b }) => b)
  return {
    bars,
    target,
    unit,
    fmt,
    met: bars.filter((b) => b.met).length,
    of: bars.length,
    period,
    periodWord: PERIOD_WORD[period] || 'weeks',
    current: underWay && marked.length > 0 && marked[marked.length - 1] === last,
  }
}

const FIELD_TYPE_WORD = {
  number: 'Number',
  text: 'Text',
  choice: 'Choice',
  rating: 'Rating',
  duration: 'Duration',
  toggle: 'Yes or no',
}

/** The type word a field row prints ("Number", "Yes or no"). */
export const fieldTypeWord = (f) => FIELD_TYPE_WORD[f?.type] || 'Number'

/**
 * The line under a field's name: "kg · step 0.5 · required". A field with
 * nothing else to say shows the key a rollup writes it as. A measured
 * column (D-24) names the unit its reader reads ("mi") and no step (its
 * stored scale is the base unit's); `tracker`, when given, says whose pin
 * it is.
 */
export function fieldDetail(f, tracker = null) {
  if (!f) return ''
  const bits = []
  const holder = tracker || { fields: [f] }
  const measured = !!f.key && isMeasured(holder, { field: f.key })
  if (measured) bits.push(figureUnit(holder, { field: f.key }))
  else if (f.unit) bits.push(f.unit)
  if (!measured && (f.type === 'number' || f.type === 'duration') && f.scale) bits.push(`step ${formatFixed(1 / 10 ** f.scale, f.scale)}`)
  if (f.type === 'rating') bits.push(`${f.min ?? 1} to ${f.max ?? 5}`)
  if (f.type === 'choice') bits.push((f.vocabulary || []).join(' · ') || 'no choices yet')
  if (f.required) bits.push('required')
  if (!bits.length && f.key) bits.push(f.key)
  return bits.join(' · ')
}

/** "Sets × Reps × Weight": a rollup's expression with field names and reading signs. */
export function rollupDetail(r, fields = []) {
  const expr = String(r?.expr || '')
  const names = new Map((fields || []).map((f) => [f.key, f.label || f.key]))
  return expr
    .replace(/[a-z0-9_]+/gi, (k) => names.get(k) || k)
    .replace(/\*/g, '×')
    .replace(/\//g, '÷')
    .trim()
}

/**
 * One row per category of a time tracker: how many sessions it holds in all,
 * its seconds over the last seven days and its share of them. Sessions with
 * no category are counted apart, never invented as a category.
 *
 * @returns {{ rows: Array<{ label, sessions, seconds, pct }>, weekTotal: number,
 *   uncategorised: number, uncategorisedSeconds: number }}
 */
export function categoryRows(tracker, entries = [], now = new Date()) {
  const cats = tracker?.value?.categories || []
  const week = new Map()
  const all = new Map()
  let weekTotal = 0
  const cutoff = new Date(now)
  cutoff.setHours(0, 0, 0, 0)
  cutoff.setDate(cutoff.getDate() - 6)
  const from = dayKey(cutoff)

  for (const e of entries || []) {
    const label = e.value?.choice || ''
    const secs = Number(e.value?.value) || 0
    all.set(label, (all.get(label) || 0) + 1)
    if ((e.value?.date || '') >= from) {
      week.set(label, (week.get(label) || 0) + secs)
      weekTotal += secs
    }
  }

  const rows = cats.map((label) => {
    const secs = week.get(label) || 0
    return { label, sessions: all.get(label) || 0, seconds: secs, pct: weekTotal ? secs / weekTotal : 0 }
  })
  return { rows, weekTotal, uncategorised: all.get('') || 0, uncategorisedSeconds: week.get('') || 0 }
}

const stable = (o) => {
  if (o == null) return 'null'
  if (typeof o !== 'object') return JSON.stringify(o)
  if (Array.isArray(o)) return `[${o.map(stable).join(',')}]`
  return `{${Object.keys(o)
    .sort()
    .filter((k) => o[k] !== undefined)
    .map((k) => `${k}:${stable(o[k])}`)
    .join(',')}}`
}

/**
 * Are these two goals the same goal? Decides whether Save is offered, and
 * nothing else. Key order does not matter, and keys the goal engine ignores
 * for that kind of goal (`basis: 'value'`, a cadence on a range, a total
 * or an average) or
 * treats as absent (`direction: 'increase'`, a scope without a period) are
 * not differences.
 */
export function goalEquals(a, b) {
  const canon = (g) => {
    if (!g || !g.type) return null
    const out = { ...g }
    if (out.direction === 'increase') delete out.direction
    if (out.scope && !out.period) delete out.scope
    if (out.basis === 'value') delete out.basis
    // A range has no cadence, nor does the engine read a total's or an
    // average's; a latest reading's ("8 glasses a day") is what it is, kept
    // by the goal form while it still reads the same.
    if (out.cadence && (out.type === 'range' || (out.type === 'reach' && (out.basis === 'count' || (out.aggregation && out.aggregation !== 'latest'))))) delete out.cadence
    for (const k of Object.keys(out)) if (out[k] === undefined) delete out[k]
    return out
  }
  return stable(canon(a)) === stable(canon(b))
}

/**
 * What a tracker IS, as up to three clauses (`config`: kind, input, unit or
 * categories) plus a project's progress (`status`: "3 of 5 done").
 *
 * @param {{ trackers: Array, entriesByTracker: object }} ctx  for a project's
 *   linked steps (the legacy line read them through the store); without it
 *   they read as not done and `project.missingLinkCtx` warns
 */
export function configLine(tracker, entries, substrate, method, ctx = undefined) {
  const config = []
  const status = []
  const meta = SUBSTRATE_META[substrate]
  if (meta) config.push(meta.label)
  const mm = method ? INPUT_METHOD_META[method] : null
  if (mm && mm.label !== meta?.label) config.push(mm.label)
  if (substrate === 'project') {
    const ms = tracker.value?.milestones || []
    if (ms.length) {
      const { done } = projectSteps(tracker, ctx, 'trackerSettings.configLine')
      status.push(`${done} of ${ms.length} done`)
    }
    return { config, status }
  }
  const v = tracker.value || {}
  // A measured one (D-24) in the unit its reader reads, never its base unit.
  if (isMeasured(tracker)) config.push(figureUnit(tracker))
  else if (v.unit) config.push(v.unit)
  else if ((v.categories || []).length) config.push(plural(v.categories.length, 'category', 'categories'))
  return { config: config.slice(0, 3), status }
}

// A tracker's trends (pure; plan P26.1, D-51; spec §6 "Trends and Insights").
//
// What a tracker's page draws under its head: one chart over a range the
// reader picks (4 weeks by day, 3 months by week, a year by month, all of
// it), three figures beside it, the month's calendar shaded by how much each
// day held, and the days of the week against each other. The Insights view
// (utils/insights.js) reads the same series.
//
//   trendBasis(t, { viewer })      what the trend counts, and whether it adds up
//   trendReadsPrivate(t, basis)    does it read a column kept in the private part
//   dayTotals(t, entries, basis)   a day key -> that day's figure
//   trendRanges(days, now)         the ranges worth offering
//   trendModel(t, entries, opts)   the chart: points, axis, goal line, figures
//   weekdayModel(t, entries, opts) the days of the week against each other
//   monthShades(t, entries, key)   a month's days as steps of one ramp
//   niceTicks(lo, hi)              an axis with round steps
//
// Everything is derived, never stored (a chart is not a record), on numbers
// in the record's own units; only the words and the axis convert to the
// reader's (utils/figures.js), so a reader in miles gets round miles on the
// axis. `viewer: true` is someone else's view: it reads only what
// fieldPrivacy.js lets them read, and a trend that would need a private
// column counts the rows instead.
//
// No React, no store, no clock without `now` (scripts/check-insights.mjs).
// Copy follows spec §7: sentence case, units after values, durations as
// "1h 06m", no em dashes.

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { fromStored } from './scale.js'
import { formatFixed, formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, parseDayKey } from './dates.js'
import { rollupSeries } from './analytics.js'
import { figureUnit, isMeasured, measuredFigure, recordToDisplay } from './figures.js'
import { countsRecords, unitFor } from './connection.js'
import { isWorkout, sportOf } from './workout.js'
import { fieldShownToOthers, goalInputs, privateFieldKeys, rollupInputs } from './fieldPrivacy.js'

const DAY_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const MONTH_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
const MONTH_LONG = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']
/** The week as the app draws it, Monday first: one letter, and the plural a sentence uses. */
export const WEEKDAY_LETTERS = Object.freeze(['M', 'T', 'W', 'T', 'F', 'S', 'S'])
export const WEEKDAY_PLURALS = Object.freeze(['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'])
export const WEEKDAY_NAMES = Object.freeze(['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'])

const DAYS = Object.freeze({ one: 'day', many: 'days' })
const ROWS = Object.freeze({ one: 'row', many: 'rows' })
const SESSIONS = Object.freeze({ one: 'session', many: 'sessions' })
const MATCHES = Object.freeze({ one: 'match', many: 'matches' })
const LIST_NOUNS = Object.freeze({
  choice: Object.freeze({ one: 'pick', many: 'picks' }),
  composer: Object.freeze({ one: 'entry', many: 'entries' }),
  note: Object.freeze({ one: 'note', many: 'notes' }),
})

const startOfDay = (d) => {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}
const addDays = (d, n) => {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}
const mondayOf = (d) => addDays(startOfDay(d), -((d.getDay() + 6) % 7))
/** 0 for Monday to 6 for Sunday. */
export const weekdayOf = (d) => (d.getDay() + 6) % 7
const plural = (n, noun) => (Math.abs(Number(n)) === 1 ? noun.one : noun.many)
const cap = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s)
// Float sums drift ("0.30000000000000004"): every total is rounded where it is read.
const tidy = (n) => Math.round(n * 1e6) / 1e6

/* ==========================================================================
   What a trend counts
   ========================================================================== */

const columnOf = (tracker, key) => (tracker?.value?.fields || []).find((f) => f && f.key === key) || null
const rollupOf = (tracker, key) => (tracker?.value?.rollups || []).find((r) => r && r.key === key) || null

/**
 * What a tracker's trend counts: `{ kind, key?, mode, noun, rating? }`, or
 * null for one with nothing to chart (a project has steps, not days).
 *
 *   kind  'value'    a number tracker's own value
 *         'done'     a yes/no: the days done
 *         'seconds'  a time tracker's seconds
 *         'count'    entries, rows or matches
 *         'field'    a form column (`key`)
 *         'rollup'   a form total (`key`)
 *   mode  'sum'      the figures add up: bars, and a total
 *         'mean'     they are readings: a line, and an average
 *   noun  what one of the things counted beside the figure is called
 *
 * A form reads what its goal reads, a workout its distance, else its rows.
 * For `viewer` (someone else's view) a column kept in the owner's private
 * part is never read: the trend counts the rows instead.
 */
export function trendBasis(tracker, { viewer = false } = {}) {
  const substrate = substrateOf(tracker)
  if (substrate === 'number') {
    const input = inputMethodOf(tracker) || 'value'
    if (input === 'toggle') return { kind: 'done', mode: 'sum', noun: DAYS }
    if (input === 'rating') return { kind: 'value', mode: 'mean', rating: true, noun: DAYS }
    const g = goalOf(tracker)
    const sums = input === 'counter' || countsRecords(tracker) || (g?.type === 'reach' && g.aggregation === 'sum') || g?.type === 'limit'
    return { kind: 'value', mode: sums ? 'sum' : 'mean', noun: DAYS }
  }
  if (substrate === 'time') return { kind: 'seconds', mode: 'sum', noun: SESSIONS }
  if (substrate === 'list') return { kind: 'count', mode: 'sum', noun: LIST_NOUNS[inputMethodOf(tracker)] || LIST_NOUNS.note }
  if (substrate === 'game') return { kind: 'count', mode: 'sum', noun: MATCHES }
  if (substrate === 'dataset') {
    const shown = (f) => !viewer || fieldShownToOthers(tracker, f)
    if (isWorkout(tracker)) {
      const sport = sportOf(tracker)
      const noun = { one: sport.noun, many: sport.plural }
      const distance = columnOf(tracker, 'distance')
      if (distance && shown(distance)) return { kind: 'field', key: 'distance', mode: 'sum', noun }
      return { kind: 'count', mode: 'sum', noun }
    }
    const g = goalOf(tracker)
    if (g && (g.basis === 'field' || g.basis === 'rollup') && g.key) {
      const holder = g.basis === 'field' ? columnOf(tracker, g.key) : rollupOf(tracker, g.key)
      const inputs = goalInputs(tracker, g)
      if (holder && inputs.length && inputs.every(shown)) {
        const sums = (g.type === 'reach' && g.aggregation === 'sum') || g.type === 'limit'
        return { kind: g.basis, key: g.key, mode: sums ? 'sum' : 'mean', noun: ROWS }
      }
    }
    return { kind: 'count', mode: 'sum', noun: ROWS }
  }
  return null
}

/** Does the trend read a column kept in the owner's private part (so the owner's page waits for the parts)? */
export function trendReadsPrivate(tracker, basis) {
  if (!basis || (basis.kind !== 'field' && basis.kind !== 'rollup')) return false
  const priv = new Set(privateFieldKeys(tracker))
  if (!priv.size) return false
  if (basis.kind === 'field') return priv.has(basis.key)
  return rollupInputs(tracker, basis.key).some((f) => priv.has(f.key))
}

/* ==========================================================================
   Days
   ========================================================================== */

/**
 * A tracker's entries as one figure a day: a Map of day key to
 * `{ total, n, note }`. `total` is the day's figure in the record's own
 * units (a sum of what it held; for readings, see dayValue), `n` how many
 * entries made it, `note` the day's one note when there was exactly one
 * entry carrying one. A yes/no's recorded "no" is not a day.
 */
export function dayTotals(tracker, entries, basis = trendBasis(tracker)) {
  const map = new Map()
  if (!basis) return map
  const v = tracker?.value || {}
  const put = (date, amount, entry) => {
    if (typeof date !== 'string' || !date || !Number.isFinite(amount)) return
    const d = map.get(date)
    const note = typeof entry?.value?.note === 'string' ? entry.value.note.trim() : ''
    if (d) {
      d.total = tidy(d.total + amount)
      d.n += 1
      d.note = ''
    } else map.set(date, { total: amount, n: 1, note })
  }
  if (basis.kind === 'rollup') {
    const def = rollupOf(tracker, basis.key)
    const scales = {}
    for (const f of v.fields || []) scales[f.key] = f.scale || 0
    for (const p of def ? rollupSeries(entries, def, scales) : []) put(p.value.date, Number(p.value.value), null)
    return map
  }
  const column = basis.kind === 'field' ? columnOf(tracker, basis.key) : null
  for (const e of entries || []) {
    const val = e?.value
    if (!val) continue
    if (basis.kind === 'count') put(val.date, 1, e)
    else if (basis.kind === 'done') {
      if ((Number(val.value) || 0) > 0) put(val.date, 1, e)
    } else if (basis.kind === 'seconds') {
      if (val.value != null) put(val.date, Number(val.value) || 0, e)
    } else if (basis.kind === 'value') {
      if (val.value != null) put(val.date, fromStored(Number(val.value), v.scale || 0), e)
    } else if (basis.kind === 'field') {
      const fv = (val.fields || []).find((f) => f && f.key === basis.key)
      if (fv && fv.value != null) put(val.date, fromStored(Number(fv.value), column?.scale || 0), e)
    }
  }
  return map
}

/**
 * A day's own figure: what it added up to, or for readings the mean of the
 * day's entries (a number tracker has one a day; a form may have several).
 */
export const dayValue = (d, basis) => (basis.mode === 'mean' ? tidy(d.total / d.n) : d.total)

/* ==========================================================================
   Figures in words
   ========================================================================== */

/**
 * How a basis prints: `{ unit, time, integer, axis(n), text(n, { mean }),
 * short(n), parts(n, { mean }) }`. `axis` turns a record number into the number the
 * axis draws (the reader's unit for a measured tracker); `text` is the
 * figure with its unit ("14.1 km", "1h 06m", "3 notes"); `short` the same with
 * no trailing zeros (a target: "20 km"); `parts` the figure as `{ value,
 * unit }` for a big figure with a small unit.
 */
export function trendFigure(tracker, basis) {
  const v = tracker?.value || {}
  if (basis.kind === 'seconds') {
    const text = (n) => formatDurationPadded(Math.max(0, Math.round(n)))
    return { unit: '', time: true, integer: false, axis: (n) => n, text, short: text, parts: (n) => ({ value: text(n), unit: '' }) }
  }
  if (basis.kind === 'count' || basis.kind === 'done') {
    const num = (n) => formatNum(Math.round(n * 10) / 10)
    return {
      unit: basis.noun.many,
      time: false,
      integer: true,
      axis: (n) => n,
      text: (n) => `${num(n)} ${plural(Math.round(n * 10) / 10, basis.noun)}`,
      short: (n) => `${num(n)} ${plural(Math.round(n * 10) / 10, basis.noun)}`,
      parts: (n) => ({ value: num(n), unit: plural(Math.round(n * 10) / 10, basis.noun) }),
    }
  }
  const opts = basis.kind === 'field' ? { field: basis.key } : basis.kind === 'rollup' ? { field: { rollup: basis.key } } : {}
  if (isMeasured(tracker, opts)) {
    const unit = figureUnit(tracker, opts)
    return {
      unit,
      time: false,
      integer: false,
      axis: (n) => recordToDisplay(tracker, n, opts),
      text: (n) => measuredFigure(tracker, n, opts),
      short: (n) => measuredFigure(tracker, n, { ...opts, trim: true }),
      parts: (n) => ({ value: measuredFigure(tracker, n, { ...opts, bare: true }), unit }),
    }
  }
  const holder = basis.kind === 'field' ? columnOf(tracker, basis.key) || {} : basis.kind === 'rollup' ? rollupOf(tracker, basis.key) || {} : v
  const places = Math.max(0, Math.min(Number(holder.scale) || 0, 3))
  // A reading's average carries one more place than the readings do ("3.1" from 1 to 5).
  const num = (n, mean) => (mean ? formatFixed(n, Math.max(places, 1), { trim: true }) : places ? formatFixed(n, places) : formatNum(Math.round(n * 1000) / 1000))
  const unitOf = (n) => (basis.kind === 'value' ? unitFor(tracker, n) : holder.unit || '')
  return {
    unit: holder.unit || '',
    time: false,
    integer: places === 0 && basis.mode === 'sum',
    axis: (n) => n,
    text: (n, { mean = false } = {}) => `${num(n, mean)}${unitOf(n) ? ` ${unitOf(n)}` : ''}`,
    // A target or a bar's figure as short as it is true: "20 km", not "20.0 km".
    short: (n) => `${places ? formatFixed(n, places, { trim: true }) : num(n, false)}${unitOf(n) ? ` ${unitOf(n)}` : ''}`,
    parts: (n, { mean = false } = {}) => ({ value: num(n, mean), unit: unitOf(n) }),
  }
}

/** A rating's word for a value ("Good" for 4), or '' where it has none. */
function ratingWord(tracker, value) {
  const r = tracker?.value?.rating || {}
  const labels = Array.isArray(r.labels) ? r.labels : []
  const i = Math.round(Number(value)) - (Number.isFinite(Number(r.min)) ? Number(r.min) : 1)
  return typeof labels[i] === 'string' ? labels[i] : ''
}

/* ==========================================================================
   Axes
   ========================================================================== */

const round10 = (n) => Math.round(n * 1e10) / 1e10

/**
 * An axis from `lo` to `hi` in round steps: `{ min, max, step, ticks }`,
 * about `count` steps (never more than count + 1), each 1, 2, 2.5 or 5
 * times a power of ten; `integer` keeps the steps whole.
 */
export function niceTicks(lo, hi, { count = 4, integer = false } = {}) {
  let a = Number.isFinite(lo) ? lo : 0
  let b = Number.isFinite(hi) ? hi : 1
  if (!(b > a)) b = a + (integer ? 1 : Math.abs(a) > 0 ? Math.abs(a) * 0.1 : 1)
  const raw = (b - a) / count
  const pow = 10 ** Math.floor(Math.log10(raw))
  const f = raw / pow
  const bases = integer && pow <= 1 ? [1, 2, 5, 10] : [1, 2, 2.5, 5, 10]
  let step = (bases.find((x) => f <= x + 1e-9) || 10) * pow
  if (integer) step = Math.max(1, Math.round(step))
  const min = round10(Math.floor(a / step + 1e-9) * step)
  const max = round10(Math.ceil(b / step - 1e-9) * step)
  const ticks = []
  for (let t = min; t <= max + step * 1e-6; t = round10(t + step)) ticks.push(t)
  return { min, max, step, ticks }
}

const TIME_STEPS = [60, 120, 300, 600, 900, 1800, 3600, 7200, 10800, 14400, 21600, 43200, 86400]

/** A time axis from 0: steps of whole minutes or hours, at most `count` of them. */
export function timeTicks(hi, { count = 4 } = {}) {
  const top = Math.max(60, Number(hi) || 0)
  let step = TIME_STEPS.find((s) => top / s <= count)
  if (!step) step = niceTicks(0, top / 3600, { count, integer: true }).step * 3600
  const max = Math.ceil(top / step - 1e-9) * step
  const ticks = []
  for (let t = 0; t <= max; t += step) ticks.push(t)
  return { min: 0, max, step, ticks }
}

/** A tick on a time axis: "45m", "1h", "1h 30m". */
export function tickDuration(seconds) {
  const s = Math.round(Number(seconds) || 0)
  if (s === 0) return '0'
  const h = Math.floor(s / 3600)
  const m = Math.round((s % 3600) / 60)
  if (!h) return `${m}m`
  return m ? `${h}h ${m}m` : `${h}h`
}

/* ==========================================================================
   Ranges and buckets
   ========================================================================== */

/** A trend is drawn once this many days hold something: one day is a figure, not a trend. */
export const TREND_MIN_DAYS = 2

/** The ranges, shortest first: how far back, and the bucket each bar or point stands for. */
export const TREND_RANGES = Object.freeze([
  Object.freeze({ id: '4w', label: '4 weeks', bucket: 'day', count: 28, scope: 'The last 4 weeks', before: 'The 4 weeks before', by: 'by day' }),
  Object.freeze({ id: '3m', label: '3 months', bucket: 'week', count: 13, scope: 'The last 3 months', before: 'The 3 months before', by: 'by week' }),
  Object.freeze({ id: '1y', label: '1 year', bucket: 'month', count: 12, scope: 'The last year', before: 'The year before', by: 'by month' }),
  Object.freeze({ id: 'all', label: 'All', bucket: 'month', count: 0, scope: '', before: '', by: 'by month' }),
])
const RANGE_BY_ID = Object.fromEntries(TREND_RANGES.map((r) => [r.id, r]))

const monthStart = (d) => new Date(d.getFullYear(), d.getMonth(), 1)
const monthsBetween = (a, b) => (b.getFullYear() - a.getFullYear()) * 12 + (b.getMonth() - a.getMonth())

/**
 * The ranges worth offering for entries that begin on `firstDay` (a day key,
 * or '' for none): a longer range is offered only once it would show
 * something the shorter one doesn't. Always at least the first.
 */
export function trendRanges(firstDay, now = new Date()) {
  const out = [TREND_RANGES[0]]
  if (!firstDay) return out
  const first = parseDayKey(firstDay)
  const today = startOfDay(now)
  if (first < addDays(today, -27)) out.push(TREND_RANGES[1])
  if (first < addDays(mondayOf(today), -7 * 12)) out.push(TREND_RANGES[2])
  if (monthsBetween(monthStart(first), monthStart(today)) >= 12) out.push(TREND_RANGES[3])
  return out
}

/** The range a trend opens on: three months for what adds up, four weeks for readings, each where offered. */
export function defaultRange(ranges, basis) {
  const ids = ranges.map((r) => r.id)
  if (basis?.mode === 'sum' && ids.includes('3m')) return '3m'
  return ids[0] || '4w'
}

// The buckets of a range, oldest first: [{ key, from, to, bucket }], `from`
// and `to` day keys (inclusive).
function bucketsFor(range, firstDay, now) {
  const today = startOfDay(now)
  const out = []
  const day = (d) => dayKey(d)
  if (range.id === '4w') {
    for (let i = range.count - 1; i >= 0; i--) {
      const d = addDays(today, -i)
      out.push({ key: day(d), from: day(d), to: day(d), start: d, bucket: 'day' })
    }
    return out
  }
  if (range.id === '3m') {
    const last = mondayOf(today)
    for (let i = range.count - 1; i >= 0; i--) {
      const d = addDays(last, -7 * i)
      out.push({ key: day(d), from: day(d), to: day(addDays(d, 6)), start: d, bucket: 'week' })
    }
    return out
  }
  const thisMonth = monthStart(today)
  let months = range.count
  let bucket = 'month'
  if (range.id === 'all') {
    const first = firstDay ? monthStart(parseDayKey(firstDay)) : thisMonth
    months = Math.max(1, monthsBetween(first, thisMonth) + 1)
    // More than three years of months is too many bars to read: years instead.
    if (months > 36) bucket = 'year'
  }
  if (bucket === 'year') {
    const firstYear = parseDayKey(firstDay).getFullYear()
    for (let y = firstYear; y <= today.getFullYear(); y++) {
      out.push({ key: `${y}-01-01`, from: `${y}-01-01`, to: `${y}-12-31`, start: new Date(y, 0, 1), bucket: 'year' })
    }
    return out
  }
  for (let i = months - 1; i >= 0; i--) {
    const d = new Date(thisMonth.getFullYear(), thisMonth.getMonth() - i, 1)
    const end = new Date(d.getFullYear(), d.getMonth() + 1, 0)
    out.push({ key: day(d), from: day(d), to: day(end), start: d, bucket: 'month' })
  }
  return out
}

/** A day in the chart's words: "Sat 17 Oct", with its year once it isn't this one. */
export function dayInWords(key, now = new Date()) {
  const d = key instanceof Date ? key : parseDayKey(String(key))
  const year = d.getFullYear() !== now.getFullYear() ? ` ${d.getFullYear()}` : ''
  return `${DAY_SHORT[d.getDay()]} ${d.getDate()} ${MONTH_SHORT[d.getMonth()]}${year}`
}

// What a bucket (`{ start, bucket }`) is called when it is picked. The admins'
// usage charts (utils/usage.js) name theirs with it and with tickWords.
export function whenWords(b, now) {
  const d = b.start
  const year = d.getFullYear() !== now.getFullYear() ? ` ${d.getFullYear()}` : ''
  if (b.bucket === 'day') return dayInWords(d, now)
  if (b.bucket === 'week') return `Week of ${d.getDate()} ${MONTH_SHORT[d.getMonth()]}${year}`
  if (b.bucket === 'month') return `${MONTH_LONG[d.getMonth()]}${year}`
  return String(d.getFullYear())
}

// The label under the axis, only where one fits: a week's Monday on a run of
// days, a month's name where it begins, every month or every year.
export function tickWords(b, i, list) {
  const d = b.start
  if (b.bucket === 'day') return d.getDay() === 1 ? `${d.getDate()} ${MONTH_SHORT[d.getMonth()]}` : ''
  if (b.bucket === 'week') {
    // The week the month's first Monday opens.
    return d.getDate() <= 7 ? MONTH_SHORT[d.getMonth()] : ''
  }
  if (b.bucket === 'month') {
    if (list.length <= 13) return MONTH_SHORT[d.getMonth()]
    if (d.getMonth() === 0) return String(d.getFullYear())
    return list.length <= 26 && d.getMonth() % 3 === 0 ? MONTH_SHORT[d.getMonth()] : ''
  }
  return String(d.getFullYear())
}

const BUCKET_WORD = { day: 'day', week: 'week', month: 'month', year: 'year' }

/* ==========================================================================
   The goal's line
   ========================================================================== */

const FREQ_BUCKET = { __proto__: null, daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

// The scale a goal's own figures are stored at, for the basis it reads.
function goalScale(tracker, basis) {
  if (basis.kind === 'value') return tracker?.value?.scale || 0
  if (basis.kind === 'field') return columnOf(tracker, basis.key)?.scale || 0
  return 0
}

// Does the goal count what the trend counts?
function goalMatches(tracker, basis, g) {
  const substrate = substrateOf(tracker)
  if (substrate === 'dataset') {
    if (basis.kind === 'count') return g.basis === 'count' && !isWorkout(tracker)
    return g.basis === basis.kind && g.key === basis.key
  }
  return basis.kind === 'value' || basis.kind === 'seconds' || basis.kind === 'count'
}

/**
 * The goal as a line across the chart, for the bucket its period is: a
 * total to reach each week on the weekly chart ("Goal 20 km"), a day's
 * target on the daily one, a limit the same way ("Limit 3"). `{ kind,
 * value }` in the record's units, or null where the goal has no period, the
 * chart's bucket isn't it, or it counts something else.
 */
export function goalLineFor(tracker, basis, bucket) {
  const g = goalOf(tracker)
  if (!g || !basis || basis.mode !== 'sum' || basis.kind === 'done') return null
  if (!goalMatches(tracker, basis, g)) return null
  const target = fromStored(Number(g.targetValue), goalScale(tracker, basis))
  if (!(target > 0)) return null
  if (g.type === 'limit') return (FREQ_BUCKET[g.cadence?.frequency] || 'day') === bucket ? { kind: 'limit', value: target } : null
  if (g.type !== 'reach' || (g.direction || 'increase') !== 'increase') return null
  const agg = g.aggregation || 'latest'
  if (agg === 'sum' || basis.kind === 'count') {
    return g.scope === 'current' && g.period === bucket ? { kind: 'goal', value: target } : null
  }
  // A per-day benchmark ("8 glasses a day") reads each day against it.
  if (agg === 'latest' && (g.cadence?.frequency === 'daily' || g.period === 'day')) return bucket === 'day' ? { kind: 'goal', value: target } : null
  return null
}

/* ==========================================================================
   The chart
   ========================================================================== */

/** The earliest day a dayTotals map holds, '' for none. */
export const firstDayOf = (days) => {
  let first = ''
  for (const k of days.keys()) if (!first || k < first) first = k
  return first
}

/**
 * The days between two keys (inclusive) as one reading: `{ total, logged,
 * entries, mean, lo, hi }`, `total` the days' figures added up, `logged` how
 * many days held something, `mean` the average day that did (null for none).
 */
export function windowOf(days, from, to, basis) {
  let total = 0
  let logged = 0
  let entries = 0
  let lo = null
  let hi = null
  for (const [k, d] of days) {
    if (k < from || k > to) continue
    const val = dayValue(d, basis)
    total += val
    logged += 1
    entries += d.n
    lo = lo == null ? val : Math.min(lo, val)
    hi = hi == null ? val : Math.max(hi, val)
  }
  total = tidy(total)
  return { total, logged, entries, mean: logged ? tidy(total / logged) : null, lo, hi }
}

/** How two figures differ, in words: "25.7 km more", "3 fewer", "0.2 higher", "About the same". */
export function changeWords(basis, fig, now, before) {
  const d = tidy(now - before)
  if (basis.mode === 'mean') {
    const mag = Math.abs(d)
    const shown = fig.parts(mag, { mean: true }).value
    if (fig.parts(0, { mean: true }).value === shown) return 'About the same'
    return `${shown} ${d > 0 ? 'higher' : 'lower'}`
  }
  const mag = Math.abs(d)
  if (fig.text(mag) === fig.text(0)) return 'About the same'
  if (basis.kind === 'count' || basis.kind === 'done') return `${fig.parts(mag).value} ${d > 0 ? 'more' : 'fewer'}`
  // A unit in the owner's own words is a plural ("glasses"): one of them is said without it, never "1 glasses more".
  const one = fig.parts(mag).value === '1' && /[^\W\d_]{3,}s$/u.test(fig.unit || '')
  return `${one ? '1' : fig.text(mag)} ${d > 0 ? 'more' : 'less'}`
}

// What a bar says under its figure: how it stands against the goal's line,
// else how many entries made it.
function noteFor({ basis, fig, line, value, b, w, isNow }) {
  if (line && value != null) {
    const gap = tidy(line.value - value)
    if (line.kind === 'limit') return gap >= 0 ? 'Within the limit' : `${fig.text(-gap)} over the limit`
    if (gap <= 0) return 'Goal met'
    return isNow ? `${fig.text(gap)} to go` : `${fig.text(gap)} short of the goal`
  }
  if (b.bucket === 'day' || !w.entries) return ''
  // A count's own figure already says how many; for the rest, say what made the total.
  if (basis.kind === 'count') return ''
  if (basis.kind === 'done') return ''
  const n = basis.noun === DAYS ? w.logged : w.entries
  return `${formatNum(n)} ${plural(n, basis.noun)}`
}

/**
 * A tracker's trend over a range:
 *
 *   { range, ranges, kind, mode, bucket, points, axis, reference, stats,
 *     pick, unit, label, empty }
 *
 * `kind` is 'bars' (what adds up) or 'line' (readings). `points`, oldest
 * first, one per bucket: `{ key, value, text, when, note, said, tick, now,
 * before }`, `value` the number the axis draws (null for nothing logged:
 * a gap in a line, no bar), `text` the figure in words ("14.1 km"; "Nothing"
 * for an empty bucket), `when` the bucket's name ("Week of 12 Oct"), `note`
 * its standing against the goal or what made it ("5.9 km short of the
 * goal", "3 runs"), `said` a day's own note (the owner's view only), `tick`
 * the label under the axis where one fits, `now` the bucket today is in,
 * `before` one from before the tracker's first entry. `axis` is `{ min,
 * max, ticks: [{ value, label }] }`; `reference` the dashed line `{ kind:
 * 'goal' | 'limit' | 'average', value, label }` or null; `stats` up to
 * three `{ label, value, unit }`; `pick` the point a readout opens on (the
 * newest with something in it); `label` the chart's text alternative.
 * `empty` is true when the range holds nothing.
 *
 * null when the tracker has nothing to chart, or fewer than TREND_MIN_DAYS
 * days with anything in them.
 *
 * @param {object} tracker
 * @param {Array} entries  for someone else's view, what they may read (fieldPrivacy#viewerRows)
 * @param {{ range?: string, now?: Date, viewer?: boolean, basis?: object }} [opts]
 *   `basis`: what to count in place of trendBasis's answer (the owner's
 *   device where the private parts can't be read charts what it can: the
 *   viewer's basis).
 */
export function trendModel(tracker, entries, { range: wanted, now = new Date(), viewer = false, basis = trendBasis(tracker, { viewer }) } = {}) {
  if (!basis) return null
  const days = dayTotals(tracker, entries, basis)
  if (days.size < TREND_MIN_DAYS) return null
  const firstDay = firstDayOf(days)
  const ranges = trendRanges(firstDay, now)
  const range = ranges.find((r) => r.id === wanted) || RANGE_BY_ID[defaultRange(ranges, basis)]
  const fig = trendFigure(tracker, basis)
  const list = bucketsFor(range, firstDay, now)
  const bucket = list[0].bucket
  const today = dayKey(now)
  const line = goalLineFor(tracker, basis, bucket)
  const isMean = basis.mode === 'mean'

  const points = list.map((b, i) => {
    const w = windowOf(days, b.from, b.to, basis)
    const isNow = b.from <= today && today <= b.to
    const before = b.to < firstDay
    const raw = w.logged ? (isMean ? w.mean : w.total) : null
    // Nothing logged: a count of zero for what adds up (once the tracker had begun), a gap for a reading.
    const value = raw != null ? raw : !isMean && !before ? 0 : null
    let text = raw != null ? fig.text(raw, { mean: isMean && b.bucket !== 'day' }) : before ? 'Not started yet' : 'Nothing'
    if (raw != null && basis.rating && b.bucket === 'day') {
      const word = ratingWord(tracker, raw)
      if (word) text = `${word} · ${text}`
    }
    const day = b.bucket === 'day' ? days.get(b.key) : null
    return {
      key: b.key,
      value: value == null ? null : fig.axis(value),
      text,
      when: whenWords(b, now),
      note: noteFor({ basis, fig, line, value: raw ?? (before ? null : 0), b, w, isNow }),
      said: !viewer && day?.note ? day.note : '',
      tick: tickWords(b, i, list),
      now: isNow,
      before,
      empty: raw == null,
    }
  })

  // The whole range, and the one before it.
  const from = list[0].from
  const to = list[list.length - 1].to
  const whole = windowOf(days, from, to, basis)
  const inPlay = list.filter((b) => b.to >= firstDay).length || 1

  const stats = []
  const scope = range.id === 'all' ? `Since ${sinceWords(firstDay, now)}` : range.scope
  if (isMean) {
    if (whole.mean != null) stats.push({ label: scope, ...fig.parts(whole.mean, { mean: true }), suffix: 'average' })
  } else {
    stats.push({ label: scope, ...fig.parts(whole.total) })
    const per = averageStat({ basis, fig, whole, bucket, inPlay, tracker })
    if (per) stats.push(per)
  }
  let compared = false
  if (range.count && firstDay < from) {
    const span = list.length
    const prev = previousWindow(range, list, span)
    const w = windowOf(days, prev.from, prev.to, basis)
    if (w.logged) {
      const a = isMean ? whole.mean : whole.total
      const b2 = isMean ? w.mean : w.total
      if (a != null) {
        stats.push({ label: range.before, value: changeWords(basis, fig, a, b2), unit: '' })
        compared = true
      }
    }
  }
  if (!compared && whole.logged) {
    const n = basis.noun === DAYS || isMean || basis.kind === 'count' || basis.kind === 'done' ? whole.logged : whole.entries
    const noun = basis.noun === DAYS || isMean || basis.kind === 'count' || basis.kind === 'done' ? DAYS : basis.noun
    stats.push({ label: noun === DAYS ? 'Days logged' : cap(noun.many), value: formatNum(n), unit: '' })
  }

  // The axis.
  const drawn = points.filter((p) => p.value != null).map((p) => p.value)
  let axis
  let reference = null
  if (isMean) {
    const r = tracker?.value?.rating
    if (basis.rating && Number.isFinite(Number(r?.min)) && Number.isFinite(Number(r?.max)) && Number(r.max) > Number(r.min)) {
      const lo = Number(r.min)
      const hi = Number(r.max)
      const step = hi - lo <= 6 ? 1 : niceTicks(lo, hi, { count: 4, integer: true }).step
      const ticks = []
      for (let t = lo; t <= hi; t += step) ticks.push(t)
      axis = { min: lo, max: hi, ticks: ticks.map((t) => ({ value: t, label: formatNum(t) })) }
    } else {
      const lo = drawn.length ? Math.min(...drawn) : 0
      const hi = drawn.length ? Math.max(...drawn) : 1
      // A reading's axis hugs its readings: a weight's line from 0 would be flat.
      const pad = hi > lo ? (hi - lo) * 0.12 : Math.max(Math.abs(hi) * 0.05, 0.5)
      const t = niceTicks(lo - pad, hi + pad, { count: 4 })
      axis = { min: t.min, max: t.max, ticks: t.ticks.map((x) => ({ value: x, label: formatNum(x) })) }
    }
    if (whole.mean != null) reference = { kind: 'average', value: fig.axis(whole.mean), label: 'Average' }
  } else {
    const lineAt = line ? fig.axis(line.value) : 0
    const top = Math.max(lineAt, ...(drawn.length ? drawn : [0]))
    if (fig.time) {
      const t = timeTicks(top)
      axis = { min: 0, max: t.max, ticks: t.ticks.map((x) => ({ value: x, label: tickDuration(x) })) }
    } else {
      const t = niceTicks(0, top > 0 ? top : 1, { count: 4, integer: fig.integer })
      axis = { min: 0, max: t.max, ticks: t.ticks.map((x) => ({ value: x, label: formatNum(x) })) }
    }
    if (line) reference = { kind: line.kind, value: lineAt, label: `${line.kind === 'limit' ? 'Limit' : 'Goal'} ${fig.short(line.value)}` }
  }

  let pick = -1
  for (let i = points.length - 1; i >= 0; i--) {
    if (!points[i].empty) {
      pick = i
      break
    }
  }
  if (pick < 0) pick = points.length - 1

  const name = tracker?.value?.name || 'This tracker'
  const head = stats[0]
  const said = head ? `${head.value}${head.unit ? ` ${head.unit}` : ''}${head.suffix ? ` ${head.suffix}` : ''}` : ''
  const label = whole.logged
    ? `${name}, ${scope[0].toLowerCase()}${scope.slice(1)}, ${range.id === 'all' ? `by ${BUCKET_WORD[bucket]}` : range.by}: ${said}${isMean ? '' : ' in all'}.`
    : `${name}, ${scope[0].toLowerCase()}${scope.slice(1)}: nothing logged.`

  return {
    range: range.id,
    ranges: ranges.map((r) => ({ value: r.id, label: r.label })),
    kind: isMean ? 'line' : 'bars',
    mode: basis.mode,
    bucket,
    points,
    axis,
    reference,
    stats,
    pick,
    unit: fig.unit,
    label,
    empty: !whole.logged,
  }
}

// "March" in this year, "Mar 2025" before it.
function sinceWords(firstDay, now) {
  const d = parseDayKey(firstDay)
  return d.getFullYear() === now.getFullYear() ? MONTH_LONG[d.getMonth()] : `${MONTH_SHORT[d.getMonth()]} ${d.getFullYear()}`
}

// The window of the same length just before a range's.
function previousWindow(range, list, span) {
  const first = list[0].start
  if (range.id === '4w') return { from: dayKey(addDays(first, -span)), to: dayKey(addDays(first, -1)) }
  if (range.id === '3m') return { from: dayKey(addDays(first, -7 * span)), to: dayKey(addDays(first, -1)) }
  const start = new Date(first.getFullYear(), first.getMonth() - span, 1)
  return { from: dayKey(start), to: dayKey(addDays(first, -1)) }
}

// The second figure of what adds up: an average week or month over the
// buckets since the tracker began, or on a run of days the average day that
// had something (a workout's average run).
function averageStat({ basis, fig, whole, bucket, inPlay, tracker }) {
  if (!whole.logged) return null
  if (bucket === 'day') {
    if (basis.kind === 'done') return null
    if (basis.kind === 'field' && isWorkout(tracker)) return { label: `Average ${basis.noun.one}`, ...fig.parts(tidy(whole.total / whole.entries), { mean: true }) }
    if (basis.kind === 'count') return null
    return { label: 'Average day logged', ...fig.parts(tidy(whole.total / whole.logged), { mean: true }) }
  }
  return { label: `Average ${BUCKET_WORD[bucket]}`, ...fig.parts(tidy(whole.total / inPlay), { mean: true }) }
}

/* ==========================================================================
   The days of the week
   ========================================================================== */

/**
 * The days of the week against each other over a range: `{ days, caption,
 * label }`, `days` Monday first, each `{ letter, name, value, text, best }`
 * with `value` the number a bar draws (0 for none) and `text` its figure
 * ('' for none). What adds up is totalled per weekday; readings are
 * averaged. `caption` says which day leads when one or two do ("Most on
 * Saturdays"), and what the bars are. null with fewer than four logged days
 * in the range, or a tracker with nothing to chart.
 */
export function weekdayModel(tracker, entries, { range: wanted, now = new Date(), viewer = false, basis = trendBasis(tracker, { viewer }) } = {}) {
  if (!basis) return null
  const days = dayTotals(tracker, entries, basis)
  if (!days.size) return null
  const firstDay = firstDayOf(days)
  const ranges = trendRanges(firstDay, now)
  const range = ranges.find((r) => r.id === wanted) || RANGE_BY_ID[defaultRange(ranges, basis)]
  const list = bucketsFor(range, firstDay, now)
  const from = list[0].from
  const to = list[list.length - 1].to
  const fig = trendFigure(tracker, basis)
  const isMean = basis.mode === 'mean'
  const sums = Array.from({ length: 7 }, () => ({ total: 0, n: 0 }))
  let logged = 0
  for (const [k, d] of days) {
    if (k < from || k > to) continue
    const s = sums[weekdayOf(parseDayKey(k))]
    s.total += dayValue(d, basis)
    s.n += 1
    logged += 1
  }
  if (logged < 4) return null
  const raw = sums.map((s) => (s.n ? tidy(isMean ? s.total / s.n : s.total) : null))
  const top = Math.max(...raw.map((x) => (x == null ? -Infinity : x)))
  const leaders = raw.map((x, i) => (x != null && x === top ? i : -1)).filter((i) => i >= 0)
  const lead = leaders.length <= 2 && top > 0
  const out = raw.map((x, i) => ({
    letter: WEEKDAY_LETTERS[i],
    name: WEEKDAY_NAMES[i],
    value: x == null ? 0 : fig.axis(x),
    text: x == null ? '' : isMean ? fig.parts(x, { mean: true }).value : bareOf(fig.short(x), fig),
    best: lead && leaders.includes(i),
  }))
  const scope = range.id === 'all' ? `since ${sinceWords(firstDay, now)}` : `${range.scope[0].toLowerCase()}${range.scope.slice(1)}`
  const what = isMean ? 'average' : fig.time ? 'time' : fig.unit || 'total'
  const who = leaders.map((i) => WEEKDAY_PLURALS[i]).join(' and ')
  const caption = lead ? `${isMean ? 'Highest' : 'Most'} on ${who} · ${what}, ${scope}` : `${cap(what)}, ${scope}`
  const name = tracker?.value?.name || 'This tracker'
  const label = `${name} by day of the week, ${scope}: ${out.map((d) => `${d.name} ${d.text || 'nothing'}`).join(', ')}.`
  return { days: out, caption, label, max: Math.max(...out.map((d) => d.value), 0) }
}

/* ==========================================================================
   A month, shaded
   ========================================================================== */

// A short figure without its unit, for a bar's own label (the caption names the unit).
const bareOf = (text, fig) => (fig.time || !fig.unit ? text : text.replace(/\s+\S+$/u, (m) => (/\d/.test(m) ? m : '')))

// The value a tenth of the days reach or pass: the top of the ramp, so one
// huge day doesn't wash the rest out.
function topOf(values) {
  if (!values.length) return 0
  const sorted = [...values].sort((a, b) => a - b)
  return sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.9))]
}

/**
 * One month's days as steps of one ramp, for the calendar: `{ steps,
 * shades, texts, legend }`. `shades[d - 1]` is the step of day `d` (1 the
 * faintest to `steps` the strongest, 0 for a day with nothing); `texts[d -
 * 1]` the day's figure ("7.8 km", "Good · 4", '' for none); `legend` the
 * two words at the ramp's ends. What adds up is shaded against the tracker's
 * own busy day (the value a tenth of its days reach), readings between
 * their lowest and highest, a rating by its own steps. null for a yes/no
 * (a day is done or it isn't), a tracker with nothing to chart, or one
 * whose days all hold the same.
 *
 * @param {string} monthKey  'YYYY-MM'
 */
export function monthShades(tracker, entries, monthKey, { viewer = false, basis = trendBasis(tracker, { viewer }) } = {}) {
  if (!basis || basis.kind === 'done') return null
  const days = dayTotals(tracker, entries, basis)
  if (!days.size) return null
  const fig = trendFigure(tracker, basis)
  const isMean = basis.mode === 'mean'
  const all = [...days.values()].map((d) => dayValue(d, basis))
  const lo = Math.min(...all)
  const hi = Math.max(...all)
  if (!(hi > lo)) return null
  const [y, m] = String(monthKey).split('-').map(Number)
  const count = new Date(y, m, 0).getDate()
  const r = tracker?.value?.rating
  let steps = 4
  let stepOf
  let legend = isMean ? ['Lower', 'Higher'] : ['Less', 'More']
  if (basis.rating && Number.isFinite(Number(r?.min)) && Number.isFinite(Number(r?.max)) && Number(r.max) > Number(r.min)) {
    const rmin = Number(r.min)
    const rmax = Number(r.max)
    steps = Math.min(5, rmax - rmin + 1)
    stepOf = (x) => Math.max(1, Math.min(steps, Math.round(((x - rmin) / (rmax - rmin)) * (steps - 1)) + 1))
    const labels = Array.isArray(r.labels) ? r.labels : []
    if (typeof labels[0] === 'string' && typeof labels[rmax - rmin] === 'string') legend = [labels[0], labels[rmax - rmin]]
  } else if (isMean) {
    stepOf = (x) => Math.max(1, Math.min(steps, Math.floor(((x - lo) / (hi - lo)) * steps) + 1))
  } else {
    const top = topOf(all.filter((x) => x > 0)) || hi
    stepOf = (x) => (x > 0 ? Math.max(1, Math.min(steps, Math.ceil((x / top) * steps - 1e-9))) : 0)
  }
  const shades = []
  const texts = []
  for (let d = 1; d <= count; d++) {
    const key = `${y}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`
    const day = days.get(key)
    if (!day) {
      shades.push(0)
      texts.push('')
      continue
    }
    const val = dayValue(day, basis)
    shades.push(stepOf(val))
    let text = fig.text(val)
    if (basis.rating) {
      const word = ratingWord(tracker, val)
      if (word) text = `${word} · ${text}`
    }
    texts.push(text)
  }
  return { steps, shades, texts, legend }
}

/* ==========================================================================
   A trend kept on a board
   ========================================================================== */

const RANGE_DAYS = { '4w': 30, '3m': 90, '1y': 365, all: 0 }

/**
 * The trend as a board chart's draft (utils/dashboard.js#draftFields takes
 * it over defaultDraft): bars by the trend's bucket for what adds up, a line
 * of each day for readings, over the nearest range a chart has, with the
 * goal's line where the trend draws one. A chart is a record; the trend
 * itself never is.
 */
export function trendChartDraft(model, basis) {
  const source = basis?.kind === 'field' ? `field:${basis.key}` : basis?.kind === 'rollup' ? `rollup:${basis.key}` : 'count'
  return {
    type: model.kind === 'line' ? 'line' : 'bar',
    rangeDays: RANGE_DAYS[model.range] ?? 90,
    period: model.bucket,
    aggregation: model.mode === 'mean' ? 'mean' : 'sum',
    showGoal: !!model.reference && model.reference.kind !== 'average',
    source,
  }
}

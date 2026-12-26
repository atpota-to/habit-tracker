// Metrics on a tracker (pure, D-26, P8.2): the figures a tracker works out
// from its own entries over a period, "This week’s distance", "Longest run",
// "Pace", each optionally with a target of its own.
//
// A metric lives in the tracker record (`value.metrics[]`, the lexicons'
// byte-identical `#metric` on number, time and dataset) and is DERIVED, never
// stored: the same record and entries give the same figure on any device.
// It is exactly as visible as its tracker (P8.3 adds a visibility per field).
// The tracker's own `goal` stays its main goal: Home, check-ins, challenges,
// linked milestones and auto-share read only that, never a metric.
//
//   { key, label, basis, field?, over?, choice?, aggregation, period, goal? }
//
// NUMBERS. Three kinds, as in utils/figures.js; never mix them:
//   stored   an integer in a record (an entry's value, a goal's targetValue)
//   record   stored / 10^scale: what every metric computes on. A measured
//            tracker's or column's BASE unit (metres, grams), seconds for a
//            time tracker and for a duration column with a time unit, else
//            the record's own free-text unit
//   display  what a person reads or types, only at printing and typing
//
// WHAT EACH BASIS READS, per entry, as a record number:
//   value   number: the day's value; time: a session's seconds (none on a dataset)
//   field   a numeric dataset column (number, duration, rating, toggle)
//   rollup  a dataset total per row (dataset.rowRollup: a row missing a column
//           the total reads gives nothing, never 0)
//   count   1 per entry: days logged (number), sessions (time), rows (dataset)
//   ratio   the total of `field` over the total of `over` across the rows in
//           the window carrying both: pace = time over distance, speed =
//           distance over time; never a mean of per-row ratios
// `choice` keeps only the entries filed under it (a time category).
// `aggregation` (sum, mean, max, min, latest, count) is ignored for count and
// ratio. A temperature never sums (its scale is affine: no Total is offered,
// and a stored one computes nothing). Backfilled and auto entries count, as
// they do in every tracker figure.
//
// WINDOWS (`period`), on local day keys and an explicit `now`: day = today;
// week = the current Monday-start week (dates.weekWindow, the week goals and
// the hero use); month, year = the current calendar ones; all = every entry.
// A window with no entries has value null.
//
// DURATION COLUMNS ARE NOT SECONDS. A dataset `duration` column is a scaled
// number in a free-text unit. Its unit word decides: s/sec/second(s) = 1,
// m/min/minute(s) = 60, h/hr/hour(s) = 3600 seconds per record unit; such a
// column reads in seconds (printed "1h 06m") and can make a pace or a speed.
// A BLANK or any other unit is not read as time (decided here, P8.2): the
// column prints as the plain number it prints everywhere else, and Pace and
// Speed are not offered for it. Seconds come first, so a stored ratio target
// is always s/m (pace) or m/s (speed), whatever the column's unit.
//
// TARGETS. A metric's goal carries only { type: 'reach', targetValue,
// direction } (the shared #goal's enums can't hold a 'year' period or a 'max'
// aggregation). targetValue is stored at the metric's own scale
// (`metricTargetScale`): the tracker's scale for value on a number tracker,
// the column's for field, 0 for count, rollup and anything in seconds, 6 for
// a ratio (record units over record units: a pace target is seconds per metre
// x 10^6, a speed metres per second x 10^6). Typed in the viewer's units
// through utils/figures.js (or the pace and speed helpers here), never
// written as a display number.
//
// PRINTING follows P8.1: a measured figure through figures.js in the
// viewer's units (the owner's pin for the owner: pass the store record
// { uri, value }), seconds through duration.js#formatDurationPadded, pace and
// speed through units.formatPace/formatSpeed in the viewer's SYSTEM (they
// ignore a pin), counts as whole numbers, anything else in the tracker's own
// free-text voice. This file never sets the units viewer.
//
// WORKOUTS (D-28, P8.5): a workout (a form with entryMode 'workout',
// utils/workout.js) reads its pace per its sport's distance
// (workout.paceDistanceFor: per km or mi; a swim's per 100 m or 100 yd, a
// row's per 500 m), so a pace prints "1:52 /100 m" and its target is typed
// per 100 m; the stored figure is still seconds per metre. Its names use
// the sport's noun ("Longest run", "Runs this week"). Everything else is as
// it was.
//
// Pure (architecture rule 10): no state, hooks, ui or app. `now` is always a
// parameter. scripts/check-metrics.mjs asserts it.

import { fromStored, toStored } from './scale.js'
import { formatNum } from './format.js'
import { buckets, bucketLabel } from './analytics.js'
import { NUMERIC_FIELD_TYPES, fieldScalesOf, rollupAstsFor, rowRollup } from './dataset.js'
import { dayKey, parseDayKey, shortDate, weekWindow, weekdayName } from './dates.js'
import { formatDurationPadded } from './duration.js'
import { displayToRecord, figureDecimals, figureStep, figureUnit, isMeasured, measureFor, measuredFigure, recordScale, recordToDisplay } from './figures.js'
import { inputText } from './figureHelpers.js'
import { DIMENSIONS, SYSTEMS, UNITS, decimalsFor, formatPace, formatSpeed, stepFor, toBase, toDisplay, viewerSystem } from './units.js'
import { fmtReal, fmtShort } from './readings.js'
import { unitFor } from './connection.js'
import { substrateOf } from '../constants/kinds.js'
import { clockText, parseClock } from './duration.js'
import { isMovingField, isWorkout, movingUnitSeconds, paceDistanceFor, sportOf, timeUnitSeconds } from './workout.js'

// ---- the vocabulary ------------------------------------------------------------

/** The most metrics a tracker carries (the lexicon's `maxLength`). */
export const MAX_METRICS = 8

/** What a metric reads per entry (the lexicon's knownValues). */
export const METRIC_BASES = Object.freeze(['value', 'field', 'rollup', 'count', 'ratio'])

/** How a window's values fold into one (the lexicon's knownValues). */
export const METRIC_AGGREGATIONS = Object.freeze(['sum', 'mean', 'max', 'min', 'latest', 'count'])

/** The windows (the lexicon's knownValues). */
export const METRIC_PERIODS = Object.freeze(['day', 'week', 'month', 'year', 'all'])

/** The substrates whose records carry metrics. */
export const METRIC_SUBSTRATES = Object.freeze(['number', 'time', 'dataset'])

/** The bases each substrate reads. */
export const BASES_FOR = Object.freeze({
  number: Object.freeze(['value', 'count']),
  time: Object.freeze(['value', 'count']),
  dataset: Object.freeze(['field', 'rollup', 'count', 'ratio']),
})

/** A window in words, after a figure ("12.1 km this week"). */
export const PERIOD_WORDS = Object.freeze({ day: 'today', week: 'this week', month: 'this month', year: 'this year', all: 'all time' })

/** The Over choices, in order. */
export const PERIOD_OPTIONS = Object.freeze([
  { id: 'day', label: 'Today' },
  { id: 'week', label: 'This week' },
  { id: 'month', label: 'This month' },
  { id: 'year', label: 'This year' },
  { id: 'all', label: 'All time' },
])

/** The How choices, in order ('count' is read but not offered). */
export const AGGREGATION_OPTIONS = Object.freeze([
  { id: 'sum', label: 'Total' },
  { id: 'mean', label: 'Average' },
  { id: 'max', label: 'Most' },
  { id: 'min', label: 'Least' },
  { id: 'latest', label: 'Latest' },
])

const HOW = Object.freeze(AGGREGATION_OPTIONS.map((o) => o.id))

/** The aggregation a writer puts on a basis that ignores it (the lexicon requires one). */
export const IMPLIED_AGGREGATION = Object.freeze({ count: 'count', ratio: 'sum' })

/** How many periods a metric's small chart draws ('all' charts by month). */
export const SERIES_LENGTH = Object.freeze({ day: 7, week: 8, month: 6, year: 5, all: 12 })

/** The scale a ratio's target is stored at. */
export const RATIO_SCALE = 6

const NO_METRICS = Object.freeze([])
// Dimensions whose figures go below zero, so a target on one may too.
const SIGNED = new Set(['temperature', 'elevation'])
const PERIOD_DAYS = { day: 1, week: 7, month: 31, year: 366 }
const BUCKET_AGG = { sum: 'sum', mean: 'mean', max: 'max', min: 'min', latest: 'last', count: 'count' }
const POSSESSIVE = { day: 'Today’s', week: 'This week’s', month: 'This month’s', year: 'This year’s' }

const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)
const valueOf = (t) => (t?.value && typeof t.value === 'object' ? t.value : {})
const round2 = (n) => Math.round(n * 100) / 100
const withUnit = (s, unit) => `${s}${unit ? ` ${unit}` : ''}`
const lowerFirst = (s) => {
  const t = String(s || '').trim()
  // An acronym or a capitalised name stays ("HR", "VO2"); only a capitalised word lowers.
  return /^[A-Z][a-z]/.test(t) ? t[0].toLowerCase() + t.slice(1) : t
}
const capFirst = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s)
const hasText = (s) => typeof s === 'string' && s.trim() !== ''

// ---- which trackers carry metrics ------------------------------------------------

/**
 * Does a tracker of this substrate and input method take metrics? Number
 * amounts and counters (connected ones too: their entries are real), time and
 * dataset trackers; not a yes/no or a rating, a list, a game or a project. A
 * number tracker without an input method, or the retired 'timer', reads as an
 * amount (readings.quickInputFor).
 */
export function metricsOfferedFor(substrate, inputMethod) {
  if (substrate === 'time' || substrate === 'dataset') return true
  if (substrate !== 'number') return false
  const m = inputMethod || 'value'
  return m === 'value' || m === 'counter' || m === 'timer'
}

/** The same for a tracker ({ substrate, value }). */
export function offersMetrics(tracker) {
  return metricsOfferedFor(substrateOf(tracker), valueOf(tracker).inputMethod)
}

/**
 * A tracker's metrics as its record holds them, in order: [] (one frozen
 * empty array) when it has none or doesn't take them, at most 8, objects
 * only (another client's record may carry anything).
 */
export function metricsOf(tracker) {
  if (!offersMetrics(tracker)) return NO_METRICS
  const list = valueOf(tracker).metrics
  if (!Array.isArray(list) || !list.length) return NO_METRICS
  if (list.length <= MAX_METRICS && list.every(isObj)) return list
  const out = list.filter(isObj).slice(0, MAX_METRICS)
  return out.length ? out : NO_METRICS
}

// ---- columns ----------------------------------------------------------------------

function columnOf(tracker, key) {
  if (!hasText(key)) return null
  return (valueOf(tracker).fields || []).find((f) => f && f.key === key) || null
}

function rollupOf(tracker, key) {
  if (!hasText(key)) return null
  return (valueOf(tracker).rollups || []).find((r) => r && r.key === key) || null
}

const typeOf = (f) => f?.type || 'number'
const isNumericColumn = (f) => !!f && NUMERIC_FIELD_TYPES.includes(typeOf(f))
const isDistanceColumn = (f) => !!f && typeOf(f) === 'number' && f.dimension === 'distance'

/**
 * Seconds in one unit of a duration column's free-text unit word ("min" →
 * 60), or null when the word isn't a time unit. A blank unit is null: it is
 * not read as seconds (see the header). The one word table is
 * workout.js#timeUnitSeconds.
 */
export function durationUnitSeconds(unit) {
  return timeUnitSeconds(unit)
}

/**
 * Seconds per record unit of a dataset column: a duration column with a time
 * unit, else null. A workout's moving column (workout.js#isMovingField,
 * given its `tracker`) always reads as a time: whole seconds unless its unit
 * word says otherwise (workout.js#movingUnitSeconds), as its row reads it.
 */
export function columnSeconds(field, tracker = null) {
  if (!field || typeOf(field) !== 'duration') return null
  if (tracker && isMovingField(tracker, field)) return movingUnitSeconds(field)
  return durationUnitSeconds(field.unit)
}

// The parsed rollup of a total, or null when it is gone or doesn't parse.
function rollupAst(tracker, key) {
  const r = rollupOf(tracker, key)
  if (!r) return null
  const fields = valueOf(tracker).fields || []
  return rollupAstsFor([r], Object.keys(fieldScalesOf(fields)))[0]?.ast || null
}

// Does a metric read a temperature (a measured amount or column)? Its
// readings sit on an affine scale, so a Total of them means nothing and
// would print wrong in °F (one reading converts with the 32° offset; a sum
// of n would need it n times). Its How offers no Total, and a stored Total
// computes nothing (metricProblem). dataset.inferRollupDimension already
// refuses a temperature total for the same reason.
function readsTemperature(tracker, metric) {
  if (!['value', 'field', 'rollup'].includes(metric?.basis)) return false
  return measureFor(tracker, metricFigureOpts(metric))?.dimension === 'temperature'
}

// ---- what a metric is -------------------------------------------------------------

/**
 * What is wrong with a metric on this tracker, or null when it computes:
 * { code, name }. Codes: 'input' (the tracker doesn't take metrics: a yes/no,
 * a rating, a list…), 'basis' (unknown, or not one this substrate reads),
 * 'period', 'aggregation' (unknown, or a Total of temperatures, which adds
 * nothing true up: name 'sum'), 'choice' (a category the tracker no
 * longer offers, or a choice on a tracker without categories), 'field' and
 * 'over' (a column that is gone or isn't a number), 'rollup' (a total that is
 * gone or doesn't parse). `name` is the word the metric names ('' when none).
 */
export function metricProblem(tracker, metric) {
  if (!isObj(metric)) return { code: 'basis', name: '' }
  const substrate = substrateOf(tracker)
  const v = valueOf(tracker)
  if (!metricsOfferedFor(substrate, v.inputMethod)) return { code: 'input', name: String(v.inputMethod || substrate || '') }
  const basis = metric.basis
  if (!(BASES_FOR[substrate] || []).includes(basis)) return { code: 'basis', name: String(basis ?? '') }
  if (!METRIC_PERIODS.includes(metric.period)) return { code: 'period', name: String(metric.period ?? '') }
  if (!IMPLIED_AGGREGATION[basis] && !METRIC_AGGREGATIONS.includes(metric.aggregation)) {
    return { code: 'aggregation', name: String(metric.aggregation ?? '') }
  }
  if (metric.choice != null && metric.choice !== '') {
    const offered = substrate === 'time' && Array.isArray(v.categories) && v.categories.includes(metric.choice)
    if (!offered) return { code: 'choice', name: String(metric.choice) }
  }
  if (basis === 'field' && !isNumericColumn(columnOf(tracker, metric.field))) return { code: 'field', name: String(metric.field ?? '') }
  if (basis === 'rollup' && !rollupAst(tracker, metric.field)) return { code: 'rollup', name: String(metric.field ?? '') }
  if (basis === 'ratio') {
    if (!isNumericColumn(columnOf(tracker, metric.field))) return { code: 'field', name: String(metric.field ?? '') }
    if (!isNumericColumn(columnOf(tracker, metric.over))) return { code: 'over', name: String(metric.over ?? '') }
  }
  // A Total of temperatures (another client's record, or a measure changed
  // under one): nothing true to print, so nothing is worked out.
  if (metric.aggregation === 'sum' && readsTemperature(tracker, metric)) return { code: 'aggregation', name: 'sum' }
  return null
}

/** Does a metric name something this tracker no longer has (so it computes nothing)? */
export function isBrokenMetric(tracker, metric) {
  return !!metricProblem(tracker, metric)
}

/** A ratio's reading: 'pace' (time over a distance), 'speed' (a distance over time) or 'ratio'. */
export function ratioKind(tracker, metric) {
  const a = columnOf(tracker, metric?.field)
  const b = columnOf(tracker, metric?.over)
  if (columnSeconds(a, tracker) != null && isDistanceColumn(b)) return 'pace'
  if (isDistanceColumn(a) && columnSeconds(b, tracker) != null) return 'speed'
  return 'ratio'
}

/**
 * How a metric's figure reads and is typed: 'count' (a whole number),
 * 'duration' (seconds), 'pace', 'speed', 'ratio' (a plain number), 'measure'
 * (a measured value, column or total, in the viewer's units) or 'number' (the
 * tracker's free-text voice); null when the basis is unknown.
 */
export function metricKind(tracker, metric) {
  if (!isObj(metric)) return null
  const basis = metric.basis
  if (basis === 'count') return 'count'
  if (basis === 'ratio') return ratioKind(tracker, metric)
  if (!['value', 'field', 'rollup'].includes(basis)) return null
  if (metric.aggregation === 'count') return 'count'
  if (basis === 'value') {
    if (substrateOf(tracker) === 'time') return 'duration'
    return isMeasured(tracker) ? 'measure' : 'number'
  }
  if (basis === 'field') {
    if (columnSeconds(columnOf(tracker, metric.field), tracker) != null) return 'duration'
    return isMeasured(tracker, { field: metric.field }) ? 'measure' : 'number'
  }
  return isMeasured(tracker, { field: { rollup: metric.field } }) ? 'measure' : 'number'
}

/** The utils/figures.js opts that print a metric's figure: {}, { field } or { field: { rollup } }. */
export function metricFigureOpts(metric) {
  if (metric?.basis === 'field') return { field: metric.field }
  if (metric?.basis === 'rollup') return { field: { rollup: metric.field } }
  return {}
}

/**
 * The scale a metric's target is stored at (THE rule, one place): the
 * tracker's scale for value on a number tracker (the dimension's for a
 * measured one), the column's for field, 0 for count, rollup (the goal
 * convention: figureHelpers.goalStoredScale) and anything in seconds (time,
 * a duration column with a time unit), 6 for a ratio.
 */
export function metricTargetScale(tracker, metric) {
  const kind = metricKind(tracker, metric)
  if (kind === 'count' || kind === 'duration') return 0
  if (kind === 'pace' || kind === 'speed' || kind === 'ratio') return RATIO_SCALE
  if (metric?.basis === 'rollup') return 0
  if (metric?.basis === 'field') return recordScale(tracker, { field: metric.field })
  return recordScale(tracker)
}

// ---- windows ------------------------------------------------------------------------

/**
 * A period's window around `now` as local day keys, { from, to } (inclusive),
 * or null for 'all' (every entry). Monday-start weeks.
 */
export function metricWindow(period, now = new Date()) {
  const d = now instanceof Date ? now : new Date(now)
  if (period === 'day') {
    const k = dayKey(d)
    return { from: k, to: k }
  }
  if (period === 'week') {
    const w = weekWindow(d, d)
    return { from: w.cols[0].key, to: w.cols[6].key }
  }
  if (period === 'month') return { from: dayKey(new Date(d.getFullYear(), d.getMonth(), 1)), to: dayKey(new Date(d.getFullYear(), d.getMonth() + 1, 0)) }
  if (period === 'year') return { from: `${d.getFullYear()}-01-01`, to: `${d.getFullYear()}-12-31` }
  return null
}

// ---- reading entries ------------------------------------------------------------------

function fieldReal(entry, field, scale, secs) {
  const fv = (entry?.value?.fields || []).find((x) => x && x.key === field.key)
  if (!fv || fv.value == null || !Number.isFinite(Number(fv.value))) return null
  const real = fromStored(Number(fv.value), scale)
  return secs != null ? real * secs : real
}

// One point per entry the metric reads, oldest first: { date, value, over, at }.
// `value` is the record number (null when the entry doesn't carry it), `over`
// a ratio's denominator, `at` the time within the day (latest's tiebreak).
function pointsOf(tracker, entries, metric) {
  const substrate = substrateOf(tracker)
  const basis = metric.basis
  const choice = metric.choice != null && metric.choice !== '' ? metric.choice : null
  let read = () => null
  // A time entry without a value is no session (analytics.dailyDurationTotals skips it too).
  const timed = substrate === 'time'
  if (basis === 'count') read = timed ? (e) => (e.value?.value == null || !Number.isFinite(Number(e.value.value)) ? null : 1) : () => 1
  else if (basis === 'value' && timed) {
    read = (e) => {
      const n = e.value?.value
      return n == null || !Number.isFinite(Number(n)) ? null : Number(n)
    }
  } else if (basis === 'value') {
    const scale = recordScale(tracker)
    read = (e) => {
      const n = e.value?.value
      return n == null || !Number.isFinite(Number(n)) ? null : fromStored(Number(n), scale)
    }
  } else if (basis === 'field' || basis === 'ratio') {
    const col = (key) => {
      const f = columnOf(tracker, key)
      return { f, scale: recordScale(tracker, { field: key }), secs: columnSeconds(f, tracker) }
    }
    const a = col(metric.field)
    read = (e) => fieldReal(e, a.f, a.scale, a.secs)
    if (basis === 'ratio') {
      const b = col(metric.over)
      const num = read
      read = (e) => {
        const top = num(e)
        const bottom = fieldReal(e, b.f, b.scale, b.secs)
        return top == null || bottom == null ? null : [top, bottom]
      }
    }
  } else if (basis === 'rollup') {
    const ast = rollupAst(tracker, metric.field)
    const scales = fieldScalesOf(valueOf(tracker).fields || [])
    read = (e) => rowRollup(e, ast, scales)
  }

  const out = []
  for (const e of entries || []) {
    const v = e?.value
    const date = v?.date
    if (typeof date !== 'string' || !date) continue
    if (choice != null && v.choice !== choice) continue
    const r = read(e)
    if (r == null) continue
    const at = String(v.startedAt || v.createdAt || '')
    if (Array.isArray(r)) out.push({ date, value: r[0], over: r[1], at })
    else if (Number.isFinite(r)) out.push({ date, value: r, over: null, at })
  }
  // By day, then by time within it (dataset.newestFirst's order, oldest first).
  return out.sort((a, b) => a.date.localeCompare(b.date) || a.at.localeCompare(b.at))
}

function inWindow(points, win) {
  if (!win) return points
  return points.filter((p) => p.date >= win.from && p.date <= win.to)
}

// The window's points folded into one record number, or null for none.
function fold(points, metric) {
  if (!points.length) return null
  const basis = metric.basis
  if (basis === 'count' || metric.aggregation === 'count') return points.length
  if (basis === 'ratio') {
    let top = 0
    let bottom = 0
    for (const p of points) {
      top += p.value
      bottom += p.over
    }
    return bottom !== 0 && Number.isFinite(top / bottom) ? top / bottom : null
  }
  const vals = points.map((p) => p.value)
  switch (metric.aggregation) {
    case 'mean':
      return vals.reduce((s, x) => s + x, 0) / vals.length
    case 'max':
      return Math.max(...vals)
    case 'min':
      return Math.min(...vals)
    case 'latest':
      return vals[vals.length - 1]
    default:
      return vals.reduce((s, x) => s + x, 0)
  }
}

// Sums and counts read an empty window as 0 where a status needs a number.
const sumsUp = (metric) => metric.basis === 'count' || metric.aggregation === 'sum' || metric.aggregation === 'count'

// ---- printing ------------------------------------------------------------------------

function systemOf(opts = {}) {
  return SYSTEMS.includes(opts.system) ? opts.system : viewerSystem()
}

function viewerOpts(opts = {}) {
  const o = {}
  if (SYSTEMS.includes(opts.system)) o.system = opts.system
  if (typeof opts.owner === 'boolean') o.owner = opts.owner
  return o
}

function plainRatio(n) {
  if (n == null || !Number.isFinite(Number(n))) return ''
  const x = Number(n)
  if (x !== 0 && Math.abs(x) < 1) return formatNum(Number(x.toPrecision(3)))
  return formatNum(round2(x))
}

// The printer for a metric's figures: { text, bare, trim, unit(n), base }.
// text = the figure with its unit ("12.10 km"), bare = without ("12.10"),
// trim = a target's ("10 km"), unit(n) = the unit a reader sees beside n,
// base = the record unit (the status's `unit`).
function printerOf(tracker, metric, kind, opts = {}) {
  const system = systemOf(opts)
  const fo = { ...metricFigureOpts(metric), ...viewerOpts(opts) }
  if (kind === 'count') {
    const f = (n) => formatNum(Math.round(n))
    return { text: f, bare: f, trim: f, ...unitBag('', '') }
  }
  if (kind === 'duration') {
    const f = (n) => formatDurationPadded(Math.round(n))
    return { text: f, bare: f, trim: f, ...unitBag('', 's') }
  }
  if (kind === 'pace') {
    // Per km or mi; a workout's sport may read it per 100 m or 500 m.
    const { unit: per, count } = paceDistanceFor(tracker, system)
    const po = { system, per, count }
    return {
      text: (n) => formatPace(n, 1, po),
      bare: (n) => formatPace(n, 1, { ...po, bare: true }),
      trim: (n) => formatPace(n, 1, po),
      ...unitBag(paceWords(per, count), 's/m'),
    }
  }
  if (kind === 'speed') {
    return {
      text: (n) => formatSpeed(1, n, { system }),
      bare: (n) => formatSpeed(1, n, { system, bare: true }),
      trim: (n) => formatSpeed(1, n, { system, trim: true }),
      ...unitBag(DIMENSIONS.speed[system], 'm/s'),
    }
  }
  if (kind === 'ratio') return { text: plainRatio, bare: plainRatio, trim: plainRatio, ...unitBag('', '') }
  if (kind === 'measure') {
    return {
      text: (n) => measuredFigure(tracker, n, fo),
      bare: (n) => measuredFigure(tracker, n, { ...fo, bare: true }),
      trim: (n) => measuredFigure(tracker, n, { ...fo, trim: true }),
      ...unitBag(figureUnit(tracker, fo), measureFor(tracker, fo)?.base || ''),
    }
  }
  // The tracker's free-text voice.
  if (metric.basis === 'value') {
    const scale = recordScale(tracker)
    const mean = metric.aggregation === 'mean'
    const num = (n) => (mean ? fmtShort(Math.round(n * 10) / 10, Math.max(scale, 1)) : fmtReal(n, scale))
    return {
      text: (n) => withUnit(num(n), unitFor(tracker, n)),
      bare: num,
      trim: (n) => withUnit(fmtShort(n, scale), unitFor(tracker, n)),
      unit: (n) => unitFor(tracker, n),
      base: valueOf(tracker).unit || '',
    }
  }
  const holder = metric.basis === 'rollup' ? rollupOf(tracker, metric.field) : columnOf(tracker, metric.field)
  const unit = String(holder?.unit || '')
  const num = (n) => formatNum(round2(n))
  return { text: (n) => withUnit(num(n), unit), bare: num, trim: (n) => withUnit(num(n), unit), ...unitBag(unit, unit) }
}

// A printer's units when they don't depend on the figure: what a reader sees, and the record's.
function unitBag(unit, base) {
  return { unit: () => unit, base }
}

// A pace's unit words: "/km", "/100 m".
const paceWords = (per, count = 1) => `/${count !== 1 ? `${count} ` : ''}${per}`

// ---- targets ---------------------------------------------------------------------------

/**
 * How a metric's target is typed: { kind, unit, step, decimals, scale,
 * direction, per?, dimension?, signed? }. `unit` is the viewer's ("km",
 * "/km", "km/h", '' for a duration or a count), `scale` the stored scale
 * (metricTargetScale), `direction` the sensible default ('decrease', At
 * most, for a pace; else 'increase'); a measured figure also says its
 * `dimension` and whether it can be below zero (`signed`: a temperature, an
 * elevation). The display number by kind: the figure in the viewer's unit
 * (measure, number, speed, ratio), whole seconds (duration: type hours and
 * minutes, duration.hmsToSeconds), seconds per km or mi (pace, `per`; or the
 * typed text through parsePace), a whole number (count). A workout's pace
 * may be per `count` of `per` (a swim's 100 m: unit "/100 m", count 100;
 * the key is there only when it isn't 1). null when the metric's basis is
 * unknown.
 */
export function metricTargetSpec(tracker, metric, opts = {}) {
  const kind = metricKind(tracker, metric)
  if (!kind) return null
  const system = systemOf(opts)
  const scale = metricTargetScale(tracker, metric)
  const fo = { ...metricFigureOpts(metric), ...viewerOpts(opts) }
  const direction = kind === 'pace' ? 'decrease' : 'increase'
  if (kind === 'count') return { kind, unit: '', step: 1, decimals: 0, scale, direction }
  if (kind === 'duration') return { kind, unit: '', step: 60, decimals: 0, scale, direction }
  if (kind === 'pace') {
    const { unit: per, count } = paceDistanceFor(tracker, system)
    return { kind, unit: paceWords(per, count), per, ...(count !== 1 ? { count } : {}), step: 5, decimals: 0, scale, direction }
  }
  if (kind === 'speed') {
    const unit = DIMENSIONS.speed[system]
    return { kind, unit, step: stepFor(unit), decimals: decimalsFor(unit), scale, direction }
  }
  if (kind === 'ratio') return { kind, unit: '', step: 0.01, decimals: 3, scale, direction }
  if (kind === 'measure') {
    // A temperature or an elevation can be below zero ("Coldest night at
    // least -5 °C"): `signed`, so its amount takes a negative figure.
    const dimension = measureFor(tracker, fo)?.dimension || null
    const signed = SIGNED.has(dimension)
    return { kind, unit: figureUnit(tracker, fo), step: figureStep(tracker, fo), decimals: figureDecimals(tracker, fo), scale, direction, dimension, signed }
  }
  const holder = metric.basis === 'value' ? valueOf(tracker) : metric.basis === 'rollup' ? rollupOf(tracker, metric.field) : columnOf(tracker, metric.field)
  return { kind, unit: String(holder?.unit || ''), step: 1 / 10 ** scale, decimals: Math.min(scale, 3), scale, direction }
}

/** A stored target → the display number it is typed as (see metricTargetSpec); null for none. */
export function metricTargetToDisplay(tracker, metric, stored, opts = {}) {
  const n = Number(stored)
  if (stored == null || stored === '' || !Number.isFinite(n)) return null
  const spec = metricTargetSpec(tracker, metric, opts)
  if (!spec) return null
  const record = fromStored(n, spec.scale)
  if (spec.kind === 'count' || spec.kind === 'duration' || spec.kind === 'ratio' || spec.kind === 'number') return record
  if (spec.kind === 'pace') return record * UNITS[spec.per].toBase(1) * (spec.count || 1)
  if (spec.kind === 'speed') return toDisplay(record, spec.unit)
  return recordToDisplay(tracker, record, { ...metricFigureOpts(metric), ...viewerOpts(opts) })
}

// A display number as the text an input holds, at the target's places.
function typedText(tracker, metric, spec, display, opts) {
  if (display == null || !Number.isFinite(Number(display))) return ''
  const n = Number(display)
  if (spec.kind === 'pace') return paceText(n)
  if (spec.kind === 'count' || spec.kind === 'duration') return String(Math.round(n))
  if (spec.kind === 'measure') return inputText(tracker, n, { ...metricFigureOpts(metric), ...viewerOpts(opts) })
  return String(Number(n.toFixed(spec.decimals)))
}

/**
 * The text a target's input holds for a stored target ("10", "6.21", "5:30",
 * "3600" seconds for a duration); '' for none. Ungrouped, so it reads back.
 */
export function metricTargetInputText(tracker, metric, stored, opts = {}) {
  const spec = metricTargetSpec(tracker, metric, opts)
  if (!spec) return ''
  return typedText(tracker, metric, spec, metricTargetToDisplay(tracker, metric, stored, opts), opts)
}

/**
 * A typed target → the integer the metric's goal stores, or null when nothing
 * (or nothing readable) is typed. `display` is the number metricTargetSpec
 * describes; a pace may also be the typed text ("5:30"). `opts.seeds`
 * ([{ stored }], or `opts.seed`, a stored integer) keeps a stored target
 * untouched when the typed text is what it printed, so opening and saving
 * never rewrites one.
 */
export function metricTargetToStored(tracker, metric, display, opts = {}) {
  const spec = metricTargetSpec(tracker, metric, opts)
  if (!spec) return null
  let n = null
  if (spec.kind === 'pace' && typeof display === 'string') n = parsePace(display)
  else if (display != null && display !== '' && Number.isFinite(Number(display))) n = Number(display)
  if (n == null) return null
  const seeds = [...(Array.isArray(opts.seeds) ? opts.seeds : []), ...(opts.seed != null ? [{ stored: opts.seed }] : [])]
  const typed = typedText(tracker, metric, spec, n, opts)
  for (const s of seeds) {
    const stored = Number(s?.stored)
    if (!Number.isInteger(stored)) continue
    if (typedText(tracker, metric, spec, metricTargetToDisplay(tracker, metric, stored, opts), opts) === typed) return stored
  }
  if (spec.kind === 'count' || spec.kind === 'duration') return Math.round(n)
  if (spec.kind === 'pace') return n > 0 ? Math.round((n / (UNITS[spec.per].toBase(1) * (spec.count || 1))) * 10 ** RATIO_SCALE) : null
  if (spec.kind === 'speed') return toStored(toBase(n, spec.unit), RATIO_SCALE)
  if (spec.kind === 'ratio' || spec.kind === 'number') return toStored(n, spec.scale)
  const record = displayToRecord(tracker, n, { ...metricFigureOpts(metric), ...viewerOpts(opts) })
  return record == null ? null : toStored(record, spec.scale)
}

/** A stored target as a reader reads it ("10 km", "5:30 /km", "2h", "12"); '' for none. */
export function metricTargetText(tracker, metric, stored, opts = {}) {
  const n = Number(stored)
  if (stored == null || stored === '' || !Number.isFinite(n)) return ''
  const kind = metricKind(tracker, metric)
  if (!kind) return ''
  return printerOf(tracker, metric, kind, opts).trim(fromStored(n, metricTargetScale(tracker, metric))) || ''
}

/**
 * A typed pace → seconds per km or mi (or per a workout's 100 m, 100 yd or
 * 500 m), or null: "5:30", "1:05:30", "5:30 /km", "1:52 /100 m", "2:05
 * per 500 m", or whole or decimal minutes ("5", "5.5"). Seconds past a
 * colon are under 60 (duration.parseClock's grammar).
 */
export function parsePace(text) {
  const s = String(text ?? '')
    .trim()
    .toLowerCase()
    .replace(/\s*(?:min\s*)?(?:\/|per)\s*(?:km|mi|mile|kilometre|kilometer)s?\.?$/, '')
    .replace(/\s*(?:min\s*)?(?:\/|per)\s*\d+\s*(?:m|metre|meter|yd|yard)s?\.?$/, '')
    .trim()
  return parseClock(s)
}

/** Seconds per km or mi as a pace's clock text ("5:30", "1:02:05"); '' for none. */
export function paceText(seconds) {
  return clockText(seconds)
}

// ---- status ----------------------------------------------------------------------------

// utils/goals.js's R12 shape (its builder is private there; kept identical).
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

/** A metric's goal when it has a usable one: { targetValue, direction }, else null. */
export function metricGoalOf(metric) {
  const g = metric?.goal
  if (!isObj(g) || g.type !== 'reach') return null
  const t = Number(g.targetValue)
  if (g.targetValue == null || !Number.isFinite(t)) return null
  return { targetValue: t, direction: g.direction === 'decrease' ? 'decrease' : 'increase' }
}

const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : null)

function statusOf(metric, value, target, printer) {
  const goal = metricGoalOf(metric)
  if (!goal) return shape({ type: 'none', current: value, unit: printer.base })
  const current = value ?? (sumsUp(metric) ? 0 : null)
  if (current == null) {
    // Nothing in the window to be at least or at most anything: open, not failed.
    return shape({ type: 'reach', met: null, progress: 0, target, unit: printer.base, direction: goal.direction })
  }
  const met = goal.direction === 'increase' ? current >= target : current <= target
  // goals.js's targetFraction from 0: current / target, both ways. A target
  // at or below zero ("at least 0m", "at least -5 °C") has no fraction of
  // itself to fill: met is all of it, short is none (never an empty bar on
  // a met target).
  const progress = target > 0 ? current / target : met ? 1 : 0
  return shape({
    type: 'reach',
    met,
    progress: clamp01(progress),
    current,
    target,
    unit: printer.base,
    direction: goal.direction,
    label: `${printer.bare(current)} / ${printer.trim(target)}`,
  })
}

// ---- deriving ----------------------------------------------------------------------------

// The end of the current period (the series' last bucket) as a day key.
function periodEnd(period, now) {
  const win = metricWindow(period === 'all' ? 'month' : period, now)
  return win.to
}

function longLabel(key, period) {
  if (period === 'day') return `${weekdayName(key)}, ${shortDate(key)}`
  if (period === 'week') return `Week of ${shortDate(key)}`
  if (period === 'year') return key.slice(0, 4)
  return parseDayKey(key).toLocaleDateString(undefined, { month: 'long', year: 'numeric' })
}

// The last periods for a small chart: [{ key, label, long, value, text, empty }].
function seriesOf(points, metric, printer, now, live) {
  const period = metric.period === 'all' ? 'month' : metric.period
  const n = SERIES_LENGTH[metric.period]
  if (!n) return []
  const end = periodEnd(metric.period, now)
  const pts = points.filter((p) => p.date <= end)
  const rangeDays = PERIOD_DAYS[period] * (n + 1)
  const opts = { period, scale: 0, fill: true, rangeDays, now }
  const toEntries = (pick) => pts.map((p) => ({ value: { date: p.date, value: pick(p) } }))
  let bars
  if (metric.basis === 'ratio') {
    const top = buckets(toEntries((p) => p.value), { ...opts, aggregation: 'sum', empty: null }).slice(-n)
    const bottom = new Map(buckets(toEntries((p) => p.over), { ...opts, aggregation: 'sum', empty: null }).map((b) => [b.key, b.value]))
    bars = top.map((b) => {
      const d = bottom.get(b.key)
      return { ...b, value: b.value != null && d ? b.value / d : null }
    })
  } else {
    const sums = sumsUp(metric)
    const aggregation = metric.basis === 'count' ? 'sum' : BUCKET_AGG[metric.aggregation] || 'sum'
    bars = buckets(toEntries((p) => p.value), { ...opts, aggregation, empty: sums ? 0 : null }).slice(-n)
  }
  if (live && bars.length) {
    const last = bars[bars.length - 1]
    bars[bars.length - 1] = { ...last, value: (last.value || 0) + live, empty: false }
  }
  return bars.map((b) => ({
    key: b.key,
    label: b.label || bucketLabel(b.date, period),
    long: longLabel(b.key, period),
    value: b.value ?? null,
    text: b.value == null ? '' : printer.text(b.value) || '',
    empty: !!b.empty,
  }))
}

/**
 * One metric worked out for a viewer. Pure; `now` is a parameter.
 *
 * @param tracker  the store record ({ uri, substrate, value }); pass the
 *                 record so its owner reads their pin and everyone else the
 *                 counterpart (D-25)
 * @param entries  its entries, unfiltered (backfill included); null or
 *                 undefined = not loaded yet (value null, status indeterminate;
 *                 the target and its words still read, from the record)
 * @param metric   one #metric
 * @param opts     { now, system, owner, live } — `system`/`owner` override
 *                 the units viewer; `live` = { seconds, category } adds a
 *                 running clock's session to a time tracker's summed time
 *                 (every window holds today), as the head does
 * @returns {{
 *   key, label, basis, aggregation, period, kind, broken, problem,
 *   value,            record number, null for an empty window
 *   count,            how many entries the window holds
 *   text,             "12.10 km", "1h 06m", "5:24 /km"; '' when value is null
 *   figure, unit,     the same split for a tile ("12.10" + "km"); unitText = unit
 *   periodWords,      'today' | 'this week' | 'this month' | 'this year' | 'all time'
 *   target,           the goal's target as a record number, else null
 *   targetText,       "10 km", "5:30 /km" (viewer's units, trimmed), else ''
 *   targetWords,      "at least 10 km", "at most 5:30 /km", else ''
 *   direction,        'increase' | 'decrease' | null
 *   status,           goals.js's R12 shape: met null without a goal (never true)
 *   series            [{ key, label, long, value, text, empty }], oldest first
 * }}
 */
export function deriveMetric(tracker, entries, metric, opts = {}) {
  const { now = new Date(), live = null } = opts
  const m = isObj(metric) ? metric : {}
  const goal = metricGoalOf(m)
  const problem = metricProblem(tracker, m)
  const label = String(m.label ?? '').trim() || suggestedLabel(tracker, m)
  const base = {
    key: String(m.key ?? ''),
    label,
    basis: m.basis ?? null,
    aggregation: m.aggregation ?? null,
    period: m.period ?? null,
    periodWords: PERIOD_WORDS[m.period] || '',
    direction: goal ? goal.direction : null,
  }
  const kind = problem ? null : metricKind(tracker, m)
  // The target comes from the record, not the entries, so a metric still
  // loading keeps its target words; a broken one has none.
  const printer = problem || !kind ? null : printerOf(tracker, m, kind, opts)
  const target = printer && goal ? fromStored(goal.targetValue, metricTargetScale(tracker, m)) : null
  const targetText = printer && goal ? printer.trim(target) || '' : ''
  const targetWords = printer && goal ? `${goal.direction === 'decrease' ? 'at most' : 'at least'} ${targetText}` : ''
  if (!printer || entries == null) {
    return {
      ...base,
      kind,
      broken: !!problem,
      problem,
      value: null,
      count: 0,
      text: '',
      figure: '',
      unit: '',
      unitText: '',
      target,
      targetText,
      targetWords,
      status: shape({ type: goal ? 'reach' : 'none', indeterminate: true, direction: base.direction }),
      series: [],
    }
  }

  const all = pointsOf(tracker, entries, m)
  const win = inWindow(all, metricWindow(m.period, now))
  let value = fold(win, m)
  // A running clock counts toward a time tracker's summed time (each window holds today).
  const liveSecs =
    live && substrateOf(tracker) === 'time' && m.basis === 'value' && m.aggregation === 'sum' && (!hasText(m.choice) || live.category === m.choice)
      ? Math.max(0, Math.floor(Number(live.seconds) || 0))
      : 0
  if (liveSecs) value = (value || 0) + liveSecs

  const text = value == null ? '' : printer.text(value) || ''
  const unit = value == null ? '' : printer.unit(value)
  return {
    ...base,
    kind,
    broken: false,
    problem: null,
    value,
    count: win.length,
    text,
    figure: value == null ? '' : printer.bare(value) || '',
    unit,
    unitText: unit,
    target,
    targetText,
    targetWords,
    status: statusOf(m, value, target, printer),
    series: seriesOf(all, m, printer, now, liveSecs),
  }
}

/** Every metric of a tracker worked out (deriveMetric each, in order); [] when it has none. */
export function deriveMetrics(tracker, entries, opts = {}) {
  const list = metricsOf(tracker)
  if (!list.length) return NO_METRICS
  return list.map((m) => deriveMetric(tracker, entries, m, opts))
}

// ---- choosing what a metric counts ---------------------------------------------------------

/**
 * What a metric can count on this tracker, in the order the editor offers
 * them: [{ id, label, basis, field?, over?, aggregation?, kind, aggregations,
 * categories }]. `aggregation` is set where the basis implies one (count,
 * ratio); `aggregations` are the How ids that fit ([] where How is hidden;
 * no Total for a temperature); `categories` says a time category may narrow it.
 *   number  The amount, Days logged
 *   time    Time, Sessions (each with an optional category)
 *   dataset each numeric column, each total that parses, Rows, and Pace and
 *           Speed for each duration column with a time unit and number column
 *           measuring distance
 * [] for a tracker that doesn't take metrics.
 */
export function metricOptions(tracker) {
  if (!offersMetrics(tracker)) return []
  const substrate = substrateOf(tracker)
  // A temperature's How has no Total (readsTemperature).
  const howFor = (o) => (o.aggregation ? [] : readsTemperature(tracker, o) ? HOW.filter((a) => a !== 'sum') : [...HOW])
  const opt = (o) => ({ aggregations: howFor(o), categories: false, ...o, kind: metricKind(tracker, o) })
  if (substrate === 'number') {
    return [opt({ id: 'value', label: 'The amount', basis: 'value' }), opt({ id: 'count', label: 'Days logged', basis: 'count', aggregation: 'count' })]
  }
  if (substrate === 'time') {
    return [
      opt({ id: 'value', label: 'Time', basis: 'value', categories: true }),
      opt({ id: 'count', label: 'Sessions', basis: 'count', aggregation: 'count', categories: true }),
    ]
  }
  const v = valueOf(tracker)
  const fields = (v.fields || []).filter((f) => f && hasText(f.key))
  const out = []
  for (const f of fields) {
    if (isNumericColumn(f)) out.push(opt({ id: `field:${f.key}`, label: f.label || f.key, basis: 'field', field: f.key }))
  }
  for (const r of v.rollups || []) {
    if (r && hasText(r.key) && rollupAst(tracker, r.key)) out.push(opt({ id: `rollup:${r.key}`, label: r.label || r.key, basis: 'rollup', field: r.key }))
  }
  out.push(opt({ id: 'count', label: 'Rows', basis: 'count', aggregation: 'count' }))
  const times = fields.filter((f) => columnSeconds(f, tracker) != null)
  const distances = fields.filter(isDistanceColumn)
  const pairs = []
  for (const t of times) for (const d of distances) pairs.push([t, d])
  const named = (word, t, d) => (pairs.length > 1 ? `${word} (${t.label || t.key}, ${d.label || d.key})` : word)
  for (const [t, d] of pairs) {
    out.push(opt({ id: `ratio:${t.key}/${d.key}`, label: named('Pace', t, d), basis: 'ratio', field: t.key, over: d.key, aggregation: 'sum' }))
    out.push(opt({ id: `ratio:${d.key}/${t.key}`, label: named('Speed', t, d), basis: 'ratio', field: d.key, over: t.key, aggregation: 'sum' }))
  }
  return out
}

/** The option id a metric's What it counts reads as ('value', 'count', 'field:distance', 'ratio:time/distance'). */
export function metricOptionId(metric) {
  const b = metric?.basis
  if (b === 'value' || b === 'count') return b
  if (b === 'field' || b === 'rollup') return `${b}:${metric.field ?? ''}`
  if (b === 'ratio') return `ratio:${metric.field ?? ''}/${metric.over ?? ''}`
  return String(b ?? '')
}

/** A time tracker's categories, the choices a metric may narrow to. */
export function metricCategories(tracker) {
  if (substrateOf(tracker) !== 'time') return []
  return (valueOf(tracker).categories || []).filter(hasText)
}

/**
 * A metric with What it counts set to `option` (from metricOptions): its
 * basis, field and over, the aggregation the basis implies (else the metric's
 * own when it is one of the option's How choices, else 'sum', or 'mean'
 * where the option offers no Total: a temperature), a category kept only
 * where the option takes one. A target is dropped when the option changes
 * (it was typed for another figure); key, label and period are kept.
 */
export function withMetricOption(metric, option) {
  const m = isObj(metric) ? metric : {}
  const { field, over, choice, goal, ...rest } = m
  const out = { ...rest, basis: option.basis }
  if (option.field != null) out.field = option.field
  if (option.over != null) out.over = option.over
  const how = Array.isArray(option.aggregations) && option.aggregations.length ? option.aggregations : HOW
  out.aggregation = option.aggregation || (how.includes(m.aggregation) ? m.aggregation : how.includes('sum') ? 'sum' : how.includes('mean') ? 'mean' : how[0])
  if (option.categories && hasText(choice)) out.choice = choice
  if (goal && metricOptionId(m) === option.id) out.goal = goal
  return ordered(out)
}

const ORDER = ['key', 'label', 'basis', 'field', 'over', 'choice', 'aggregation', 'period', 'goal']

// A metric's keys in the lexicon's order (then anything else), so records read alike.
function ordered(m) {
  const out = {}
  for (const k of ORDER) if (m[k] !== undefined) out[k] = m[k]
  for (const k of Object.keys(m)) if (!ORDER.includes(k) && m[k] !== undefined) out[k] = m[k]
  return out
}

// ---- names and keys -----------------------------------------------------------------------

const SUP_MAX = { distance: 'Longest', length: 'Longest', elevation: 'Highest', mass: 'Heaviest', volume: 'Most', temperature: 'Highest', speed: 'Fastest', duration: 'Longest' }
const SUP_MIN = { distance: 'Shortest', length: 'Shortest', elevation: 'Lowest', mass: 'Lightest', volume: 'Least', temperature: 'Lowest', speed: 'Slowest', duration: 'Shortest' }
// Read alone: "Heaviest", not "Heaviest day".
const ALONE = new Set(['mass', 'temperature'])

// What a measured or timed figure is ('distance', 'mass', 'duration'), else null.
function dimensionOf(tracker, metric, kind) {
  if (kind === 'duration') return 'duration'
  if (kind !== 'measure') return null
  return measureFor(tracker, metricFigureOpts(metric))?.dimension || null
}

/**
 * The name offered for a metric until its owner types one: "This week’s
 * distance", "Longest ride", "Days logged this month", "Pace", "Heaviest".
 * Sentence case, the app's typographic apostrophe.
 */
export function suggestedLabel(tracker, metric) {
  const m = isObj(metric) ? metric : {}
  const substrate = substrateOf(tracker)
  const period = METRIC_PERIODS.includes(m.period) ? m.period : 'all'
  const inPeriod = (s) => (period === 'all' ? s : `${s} ${PERIOD_WORDS[period]}`)
  const kind = metricKind(tracker, m)
  const choice = hasText(m.choice) ? m.choice.trim() : ''
  const colLabel = (key) => {
    const f = columnOf(tracker, key)
    return String(f?.label || key || '').trim()
  }

  if (m.basis === 'ratio') {
    if (kind === 'pace') return inPeriod('Pace')
    if (kind === 'speed') return inPeriod('Speed')
    return capFirst(inPeriod(`${colLabel(m.field) || 'Ratio'} per ${lowerFirst(colLabel(m.over)) || 'row'}`))
  }
  // A workout counts its sport's nouns: "Runs this week", "Rides with cadence".
  const sport = isWorkout(tracker) ? sportOf(tracker) : null
  const rows = sport ? capFirst(sport.plural) : 'Rows'
  if (kind === 'count') {
    if (substrate === 'number') return inPeriod('Days logged')
    if (substrate === 'time') return inPeriod(choice ? `${choice} sessions` : 'Sessions')
    if (m.basis === 'count') return inPeriod(rows)
    const what = m.basis === 'rollup' ? rollupOf(tracker, m.field)?.label || m.field : colLabel(m.field)
    return capFirst(inPeriod(`${rows} with ${lowerFirst(what) || 'a value'}`))
  }

  const dim = dimensionOf(tracker, m, kind)
  let noun = 'total'
  if (substrate === 'number') noun = dim ? DIMENSIONS[dim].label.toLowerCase() : 'total'
  else if (substrate === 'time') noun = choice ? lowerFirst(choice) : 'time'
  else if (m.basis === 'rollup') noun = lowerFirst(rollupOf(tracker, m.field)?.label || m.field || 'total')
  else noun = lowerFirst(colLabel(m.field) || 'total')

  const agg = m.aggregation
  if (agg === 'sum' || !METRIC_AGGREGATIONS.includes(agg)) {
    if (period === 'all') return noun === 'total' ? 'Total' : `Total ${noun}`
    return `${POSSESSIVE[period]} ${noun}`
  }
  if (agg === 'mean') {
    // A workout's "Average heart rate" averaged is still "Average heart rate".
    if (sport && /^average /.test(noun)) return capFirst(inPeriod(noun))
    if (substrate === 'number') return inPeriod('Daily average')
    if (substrate === 'time') return inPeriod(choice ? `Average ${noun} session` : 'Average session')
    return inPeriod(`Average ${noun}`)
  }
  if (agg === 'latest') {
    if (substrate === 'number') return inPeriod('Latest')
    if (substrate === 'time') return inPeriod(choice ? `Latest ${noun} session` : 'Latest session')
    return inPeriod(`Latest ${noun}`)
  }
  // max, min
  const most = agg === 'max'
  // A workout's own words: "Longest run" for its distance, the column's for
  // the rest ("Longest moving time", "Most elevation gain", "Highest cadence").
  if (sport && m.basis === 'field') return capFirst(inPeriod(workoutSuperlative(m.field, most, sport, noun)))
  const sup = (most ? SUP_MAX : SUP_MIN)[dim]
  let words
  if (substrate === 'number') words = !sup ? (most ? 'Best day' : 'Lowest day') : ALONE.has(dim) ? sup : `${sup} day`
  // A session has no columns, so a metric naming one has no word for its most.
  else if (substrate === 'time') words = [sup, choice ? noun : '', 'session'].filter(Boolean).join(' ')
  else if (!sup) words = `${most ? 'Most' : 'Least'} ${noun}`
  else if (ALONE.has(dim)) words = sup
  else {
    // A workout's own name reads best: "Longest ride", else the column's.
    const name = String(valueOf(tracker).name || '').trim()
    words = /^[A-Za-z]+$/.test(name) && name.length <= 16 ? `${sup} ${name.toLowerCase()}` : `${sup} ${noun}`
  }
  return capFirst(inPeriod(words))
}

// A workout column's superlative: its distance in the sport's noun, its time
// longest or shortest, its climb and calories most or least, its heart rates
// and cadence highest or lowest.
function workoutSuperlative(key, most, sport, noun) {
  if (key === 'distance') return `${most ? 'Longest' : 'Shortest'} ${sport.noun}`
  if (key === 'moving') return `${most ? 'Longest' : 'Shortest'} ${noun}`
  if (key === 'elevation' || key === 'calories') return `${most ? 'Most' : 'Least'} ${noun}`
  if (key === 'hr' || key === 'hrMax' || key === 'cadence') return `${most ? 'Highest' : 'Lowest'} ${noun}`
  return `${most ? 'Most' : 'Least'} ${noun}`
}

/** A key made from a label ("This week’s distance" → "this-weeks-distance"), at most 64 characters. */
export function metricKeyFrom(label) {
  return String(label || '')
    .normalize('NFKD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[’']/g, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 64)
    .replace(/-+$/, '')
}

/** A key for a new metric, unique among `existing` (metrics or keys): its label's, then "-2", "-3"… Made once; a rename never changes it. */
export function newMetricKey(label, existing = []) {
  const taken = new Set((existing || []).map((x) => (typeof x === 'string' ? x : x?.key)).filter(Boolean))
  const base = metricKeyFrom(label) || 'metric'
  if (!taken.has(base)) return base
  for (let n = 2; ; n++) {
    const suffix = `-${n}`
    const k = `${base.slice(0, 64 - suffix.length)}${suffix}`
    if (!taken.has(k)) return k
  }
}

// Readings that never add up: a total of them is no figure anyone reads.
const READINGS = new Set(['temperature', 'speed'])

// Does the tracker's own goal total this option's figure (a reach on its sum)?
function goalTotals(tracker, option) {
  const g = valueOf(tracker).goal
  if (!isObj(g) || g.type !== 'reach' || g.aggregation !== 'sum') return false
  if (option.basis === 'value') return true
  return g.basis === option.basis && g.key === option.field
}

/**
 * How a fresh metric on `option` (from metricOptions) folds its figure: a
 * Total, except for a reading that doesn't add up, which starts as an
 * Average: a temperature or a speed, or a weight unless the tracker's own
 * goal totals it (a weigh-in, as the tracker's month heading reads an amount
 * without a summing goal). The option's implied one where it has one.
 */
export function freshAggregation(tracker, option) {
  if (option?.aggregation) return option.aggregation
  const how = option.aggregations || []
  if (!how.includes('sum')) return how.includes('mean') ? 'mean' : 'sum'
  const dim = dimensionOf(tracker, option, option.kind)
  if (READINGS.has(dim) || (dim === 'mass' && !goalTotals(tracker, option))) return how.includes('mean') ? 'mean' : 'sum'
  return 'sum'
}

/**
 * A fresh metric for Add a metric: the first thing the tracker offers (the
 * amount, time, its first numeric column…), this week, a total (an average
 * for a reading that doesn't add up: freshAggregation), its suggested name
 * and a key unique among `existing`. null when the tracker takes none.
 */
export function newMetric(tracker, existing = []) {
  const [first] = metricOptions(tracker)
  if (!first) return null
  const draft = withMetricOption({ period: 'week', aggregation: freshAggregation(tracker, first) }, first)
  const label = suggestedLabel(tracker, draft)
  return ordered({ ...draft, key: newMetricKey(label, existing), label })
}

// ---- cleaning for a write ------------------------------------------------------------------

const segmenter = typeof Intl !== 'undefined' && Intl.Segmenter ? new Intl.Segmenter(undefined, { granularity: 'grapheme' }) : null
function clampText(s, maxGraphemes, maxBytes) {
  const parts = segmenter ? Array.from(segmenter.segment(String(s)), (x) => x.segment) : Array.from(String(s))
  const out = []
  let bytes = 0
  for (const g of parts) {
    if (out.length >= maxGraphemes) break
    const b = new TextEncoder().encode(g).length
    if (bytes + b > maxBytes) break
    out.push(g)
    bytes += b
  }
  return out.join('')
}

function cleanGoal(g) {
  if (!isObj(g) || (g.type != null && g.type !== 'reach')) return undefined
  const t = Number(g.targetValue)
  if (g.targetValue == null || g.targetValue === '' || !Number.isFinite(t)) return undefined
  return { type: 'reach', targetValue: Math.round(t), direction: g.direction === 'decrease' ? 'decrease' : 'increase' }
}

/**
 * Metrics as a record takes them (what trackerDraft.buildFields writes): at
 * most 8, objects only; the label trimmed to 64 graphemes, a key made from it
 * when there is none and made unique ("-2"); field kept for field, rollup and
 * ratio, over for ratio, a choice when one is named; a missing aggregation
 * filled (the basis's implied one, else 'sum') and a missing period 'all';
 * the goal reduced to { type: 'reach', targetValue, direction }.
 *
 * A metric naming a column, total or category that is gone is KEPT (a save
 * never silently drops one; its row says it is broken). A metric with an
 * unknown basis is dropped unless `keepUnknown` (another client's knownValue
 * then rides through as it came, broken here). Returns [] for none: a caller
 * writes no `metrics` key rather than [].
 */
export function cleanMetrics(list, { keepUnknown = false } = {}) {
  if (!Array.isArray(list)) return []
  const out = []
  const seen = new Set()
  for (const m of list) {
    if (out.length >= MAX_METRICS) break
    if (!isObj(m) || !hasText(m.basis)) continue
    const basis = m.basis.trim()
    const known = METRIC_BASES.includes(basis)
    if (!known && !keepUnknown) continue
    const label = clampText(String(m.label ?? '').replace(/\s+/g, ' ').trim(), 64, 640)
    const base = String(m.key ?? '').trim().slice(0, 64) || metricKeyFrom(label) || 'metric'
    let key = base
    for (let n = 2; seen.has(key); n++) key = `${base.slice(0, 64 - String(n).length - 1)}-${n}`
    seen.add(key)
    const o = { key, label, basis }
    if ((!known || basis === 'field' || basis === 'rollup' || basis === 'ratio') && hasText(m.field)) o.field = m.field.trim().slice(0, 64)
    if ((!known || basis === 'ratio') && hasText(m.over)) o.over = m.over.trim().slice(0, 64)
    if (hasText(m.choice)) o.choice = clampText(m.choice.trim(), 40, 80)
    o.aggregation = hasText(m.aggregation) ? m.aggregation.trim() : IMPLIED_AGGREGATION[basis] || 'sum'
    o.period = hasText(m.period) ? m.period.trim() : 'all'
    const goal = cleanGoal(m.goal)
    if (goal) o.goal = goal
    out.push(o)
  }
  return out
}

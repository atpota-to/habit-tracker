// Board widgets (pure): which series a chart reads, its headline figure, its
// words, the config a widget record stores, and one model per widget for a
// renderer to draw.
//
// Salvaged from the legacy `insightsView.js`, `components/WidgetSheet.jsx`
// and `components/DashboardWidget.jsx`. Every number is still derived by
// `analytics.js`, `metrics.js` and `goals.js`. Changes: a `line`/`area`
// widget is a day series for every substrate (the legacy UI drew it as a
// timeline lane, which is gone, so its word is "Days"); `cellTint` names the
// label role a calendar cell takes (`--l-solid`, `--l-mark`, `--l-mid`,
// `--l-soft`) instead of an opacity ramp; a widget whose tracker is gone
// says so in spec §7 words; durations read in the spec's voice ('1h 06m',
// `formatDurationPadded`), the headline and its share text included. A
// measured amount or column (D-24, P8.1) prints its figures in its reader's
// units through the figures adapter (utils/figures.js); its series stay
// record numbers in the base unit, so the geometry never changes with them.

import {
  series,
  buckets,
  calendarCells,
  dailyItemCounts,
  dailyDurationTotals,
  durationByCategory,
  distributionByChoice,
  fieldSeries,
  rollupSeries,
} from './analytics.js'
import { habitStreak, habitPeriod, habitTarget, successCount, loggedPeriodCount, PERIOD_LABEL } from './metrics.js'
import { deriveGoalStatus } from './goals.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { figureUnit, isMeasured, measuredFigure } from './figures.js'

/** A stable empty list, so memos hold for a tracker with no entries. */
export const NO_ENTRIES = []
/** A stable empty config. */
export const NO_CONFIG = {}

/** The substrates a chart can bind to (a project has steps, not datapoints). */
export const CHARTABLE = ['number', 'time', 'list', 'dataset']

/** What a widget draws, as a word (the stored `type` id never changes). */
export const TYPE_WORD = {
  heatmap: 'Calendar',
  line: 'Days',
  area: 'Days',
  bar: 'Periods',
  stat: 'Figure',
  distribution: 'Split',
}

/** A bar widget's bucket as a word. */
export const PERIOD_WORD = { day: 'Daily', week: 'Weekly', month: 'Monthly', year: 'Yearly' }

/** A figure widget's stat as words. */
export const STAT_WORD = {
  total: 'Total',
  average: 'Average',
  current: 'Current',
  streak: 'Streak',
  best: 'Best day',
  days: 'Days logged',
  rate: 'Success rate',
}

/** The split a time tracker ("Categories") or a list ("Choices") draws. */
export function splitWord(substrate) {
  return substrate === 'time' ? 'Categories' : 'Choices'
}

/**
 * The chart kinds a tracker can take, `[{ id, label }]`. `area` is offered
 * only to a widget that already has it; a split only to a list or a time
 * tracker.
 */
export function TYPE_WORDS(substrate, current) {
  const base = [
    { id: 'heatmap', label: 'Calendar' },
    { id: 'line', label: 'Days' },
    { id: 'bar', label: 'Periods' },
    { id: 'stat', label: 'Figure' },
  ]
  if (current === 'area') base.push({ id: 'area', label: 'Days (area)' })
  if (substrate === 'list') base.push({ id: 'distribution', label: 'Choices' })
  if (substrate === 'time') base.push({ id: 'distribution', label: 'Categories' })
  return base
}

/** The ranges, buckets, reductions and figures a widget editor offers. */
export const WIDGET_OPTIONS = {
  range: [
    { id: '0', label: 'All time' },
    { id: '30', label: '30 days' },
    { id: '90', label: '90 days' },
    { id: '180', label: '6 months' },
    { id: '365', label: '1 year' },
  ],
  period: [
    { id: 'day', label: 'Day' },
    { id: 'week', label: 'Week' },
    { id: 'month', label: 'Month' },
    { id: 'year', label: 'Year' },
  ],
  aggregation: ['sum', 'mean', 'max', 'min', 'last', 'count'].map((a) => ({ id: a, label: a[0].toUpperCase() + a.slice(1) })),
  stat: Object.entries(STAT_WORD).map(([id, label]) => ({ id, label })),
}

const BINDABLE = ['number', 'rating', 'duration', 'toggle']

/** A dataset's chart sources as one id each: 'count', 'field:<key>', 'rollup:<key>'. */
export function datasetSources(tracker) {
  const v = tracker?.value || {}
  const opts = [{ id: 'count', label: 'Rows' }]
  for (const f of v.fields || []) if (BINDABLE.includes(f.type)) opts.push({ id: `field:${f.key}`, label: f.label || f.key })
  for (const r of v.rollups || []) opts.push({ id: `rollup:${r.key}`, label: r.label || r.key })
  return opts
}

/** The trackers a chart can be made for: live, chartable, and not in a space (a widget is a public record naming its tracker). */
export function chartableTrackers(trackers) {
  return (trackers || []).filter((t) => !t.value?.archivedAt && !t.space && CHARTABLE.includes(substrateOf(t)))
}

/**
 * The editor's choices → the widget record's `config`: only the keys the
 * chosen type reads, undefined for a default.
 *
 * @param {{ type, rangeDays?, period?, aggregation?, stat?, showGoal?, isDataset?, source? }} c
 */
export function widgetConfig({ type, rangeDays = 0, period = 'week', aggregation = 'sum', stat = 'total', showGoal = false, isDataset = false, source = 'count' }) {
  const c = {}
  if (type !== 'stat' && type !== 'distribution') c.rangeDays = rangeDays || undefined
  if (type === 'bar') {
    c.period = period
    c.aggregation = aggregation
  }
  if (type === 'line' || type === 'area' || type === 'bar') c.showGoal = showGoal || undefined
  if (type === 'stat') c.stat = stat
  if (isDataset && type !== 'distribution') {
    const [basis, key] = String(source || 'count').split(':')
    c.basis = basis
    if (key) c.fieldKey = key
  }
  return c
}

/** A stored config's dataset source back as the editor's one id. */
export function sourceOf(config) {
  const c = config || {}
  return c.basis === 'field' || c.basis === 'rollup' ? `${c.basis}:${c.fieldKey || ''}` : 'count'
}

/** The scope a widget's head prints after its kind ("30 days", "all time"). */
export function rangeWord(rangeDays) {
  const n = Number(rangeDays) || 0
  if (!n) return 'all time'
  if (n === 365) return '1 year'
  if (n === 180) return '6 months'
  return `${n} days`
}

/**
 * An unlogged day's worth for a NUMBER tracker: a count or a yes reads zero,
 * a measure reads as a gap (so one missed day cannot pull the chart down).
 */
export function emptyDayValue(tracker) {
  const input = tracker?.value?.inputMethod
  return input === 'counter' || input === 'toggle' ? 0 : null
}

/** Does a filled series carry any reading, or is it all gap? */
export const hasReading = (points) => points.some((p) => !p.empty)

// The figures opts of a measured series (utils/figures.js), or null for a free-text one.
const measureOpts = (tracker, opts) => (isMeasured(tracker, opts) ? opts : null)

/**
 * A tracker's entries projected into the numeric series a chart reads,
 * `{ entries, scale, unit, measure }` in the `[{ value: { date, value } }]` shape:
 *   number   the entries at the tracker's scale
 *   time     summed seconds per local day
 *   list     entries per day
 *   dataset  `cfg.basis`: row count, a field, or a rollup
 * `measure` is the figures opts of a measured series (`{}` for an amount,
 * `{ field }` for a column or a rollup), null otherwise; its `unit` is then
 * the reader's ("km", "mi") and its values stay record numbers (the base unit).
 */
export function projectSeries(substrate, rawEntries, tracker, cfg = NO_CONFIG) {
  const v = tracker?.value || {}
  if (substrate === 'time') return { entries: dailyDurationTotals(rawEntries), scale: 0, unit: '', measure: null }
  if (substrate === 'list') return { entries: dailyItemCounts(rawEntries), scale: 0, unit: 'entries', measure: null }
  if (substrate === 'dataset') {
    const basis = cfg.basis || 'count'
    if (basis === 'field' && cfg.fieldKey) {
      const f = (v.fields || []).find((x) => x.key === cfg.fieldKey)
      const measure = measureOpts(tracker, { field: cfg.fieldKey })
      return { entries: fieldSeries(rawEntries, cfg.fieldKey, f?.scale || 0), scale: 0, unit: measure ? figureUnit(tracker, measure) : f?.unit || '', measure }
    }
    if (basis === 'rollup' && cfg.fieldKey) {
      const r = (v.rollups || []).find((x) => x.key === cfg.fieldKey)
      const fieldScales = {}
      for (const f of v.fields || []) fieldScales[f.key] = f.scale || 0
      const measure = measureOpts(tracker, { field: { rollup: cfg.fieldKey } })
      return { entries: r ? rollupSeries(rawEntries, r, fieldScales) : NO_ENTRIES, scale: 0, unit: measure ? figureUnit(tracker, measure) : r?.unit || '', measure }
    }
    return { entries: dailyItemCounts(rawEntries), scale: 0, unit: 'rows', measure: null }
  }
  const measure = measureOpts(tracker, {})
  return { entries: rawEntries, scale: v.scale || 0, unit: measure ? figureUnit(tracker) : v.unit || '', measure }
}

/**
 * A figure widget's headline `{ value, unit, sublabel }`. `fmt` prints the
 * value-bearing stats (a duration for time); `streakEntries` is the series a
 * streak and a rate count over (a time tracker's sessions per day).
 */
export function computeStat(stat, entries, scale, unit, tracker, fmt = formatNum, streakEntries = entries, now = new Date()) {
  const pts = series(entries, { scale })
  const vals = pts.map((p) => p.value)
  const sum = vals.reduce((s, v) => s + v, 0)
  switch (stat) {
    case 'average':
      return { value: fmt(vals.length ? sum / vals.length : 0), unit, sublabel: `over ${vals.length} days` }
    case 'current':
      return { value: fmt(vals.length ? vals[vals.length - 1] : 0), unit, sublabel: pts.length ? pts[pts.length - 1].key : '' }
    case 'best':
      return { value: fmt(vals.length ? Math.max(...vals) : 0), unit, sublabel: 'best single day' }
    case 'days':
      return { value: formatNum(new Set(pts.map((p) => p.key)).size), unit: '', sublabel: 'days logged' }
    case 'streak': {
      // As of `now`, never the real clock (a streak still running today counts today).
      const s = habitStreak(streakEntries, habitPeriod(tracker), habitTarget(tracker), now)
      return { value: formatNum(s), unit: '', sublabel: `${habitPeriod(tracker)} streak` }
    }
    case 'rate': {
      const period = habitPeriod(tracker)
      const target = habitTarget(tracker)
      const done = successCount(streakEntries, period, target)
      const logged = loggedPeriodCount(streakEntries, period)
      const word = PERIOD_LABEL[period] || 'day'
      return {
        value: logged ? Math.round((100 * done) / logged) : 0,
        unit: '%',
        sublabel: `${done} of ${logged} ${logged === 1 ? word : `${word}s`} met`,
      }
    }
    default:
      return { value: fmt(sum), unit, sublabel: `over ${new Set(pts.map((p) => p.key)).size} days` }
  }
}

/** The bars a bar list draws, newest last, capped: `{ rows, of }` (`of` = how many before the cap). */
export function capBars(bars, cap = 12) {
  const list = bars || []
  if (list.length <= cap) return { rows: list, of: list.length }
  return { rows: list.slice(list.length - cap), of: list.length }
}

/** The label roles a calendar cell takes, strongest first. */
export const CELL_ROLES = ['solid', 'mark', 'mid', 'soft']

/**
 * The label role a calendar cell takes against the window's top value, for
 * `background: var(--l-<role>)`: 'solid' over three quarters, then 'mark',
 * 'mid' and 'soft'. null for zero or nothing, which is an empty cell.
 */
export function cellTint(value, top) {
  if (!(Number(value) > 0)) return null
  if (!(Number(top) > 0)) return CELL_ROLES[0]
  const r = Number(value) / Number(top)
  if (r > 0.75) return CELL_ROLES[0]
  if (r > 0.5) return CELL_ROLES[1]
  if (r > 0.25) return CELL_ROLES[2]
  return CELL_ROLES[3]
}

/** A widget's goal line in REAL units from a derived goal status, or null. */
export function goalLineOf(status) {
  if (!status || status.type === 'none' || status.indeterminate) return null
  return status.target != null ? status.target : null
}

/**
 * Everything a renderer needs to draw one widget:
 *
 *   { missing, heading, kindWord, scope, isTime, fmt, headline, share, body }
 *
 * `missing` is true when the tracker is gone (body says so). `headline` is
 * the figure line (`{ value, unit, sublabel }`); `share` is its text for a
 * post (`{ valueText, sublabel }`). `body` is one of:
 *   { kind: 'distribution', data, valueKey, format }   a split
 *   { kind: 'heatmap', cells, weeks }                  calendar cells
 *   { kind: 'bars', bars, period, goal }               period buckets
 *   { kind: 'days', points, area, goal }               a day series
 *   { kind: 'empty', text }                            nothing logged yet
 *   { kind: 'missing', text }                          the tracker is gone
 *   null                                               a figure widget (headline only)
 *
 * @param {object} widget  the widget record `{ value: { type, tracker, title, config } }`
 * @param {object|null} tracker
 * @param {Array} entries  the tracker's raw entries
 */
export function widgetModel(widget, tracker, entries = NO_ENTRIES, now = new Date()) {
  const cfg = widget?.value?.config || NO_CONFIG
  const type = widget?.value?.type || 'line'
  const substrate = substrateOf(tracker)
  const name = tracker?.value?.name || 'Untitled'
  const heading = widget?.value?.title || name
  const isTime = substrate === 'time'
  const fmt = isTime ? formatDurationPadded : formatNum

  const kindWord =
    type === 'bar'
      ? `${PERIOD_WORD[cfg.period || 'week'] || 'Weekly'} bars`
      : type === 'stat'
        ? STAT_WORD[cfg.stat || 'total']
        : type === 'distribution'
          ? splitWord(substrate)
          : TYPE_WORD[type] || 'Days'
  const scope = type === 'stat' || type === 'distribution' || !cfg.rangeDays ? null : rangeWord(cfg.rangeDays)

  if (!tracker) {
    return {
      missing: true,
      heading,
      kindWord,
      scope,
      isTime,
      fmt,
      headline: null,
      share: null,
      body: { kind: 'missing', text: 'This tracker was deleted. Edit this chart or remove it from the board.' },
    }
  }

  const raw = entries || NO_ENTRIES
  const projected = projectSeries(substrate, raw, tracker, cfg)
  const points = projected.entries
  const scale = projected.scale
  const streakEntries = isTime ? dailyItemCounts(raw) : points
  const isCount = substrate === 'list' || (substrate === 'dataset' && (cfg.basis || 'count') === 'count')
  const emptyDay = isCount || isTime ? 0 : emptyDayValue(tracker)
  const status = deriveGoalStatus(tracker, raw, { now })
  const goalLine = goalLineOf(status)

  const statKind = type === 'stat' ? cfg.stat || 'total' : goalOf(tracker)?.type === 'streak' ? 'streak' : 'total'
  // A measured series' value figures (total, average, current, best) in its reader's units.
  const statFmt = projected.measure ? (x) => measuredFigure(tracker, x, { ...projected.measure, bare: true }) : fmt
  const headline = computeStat(statKind, points, scale, projected.unit, tracker, statFmt, streakEntries, now)
  const share = { valueText: `${headline.value}${headline.unit ? ` ${headline.unit}` : ''}`.trim(), sublabel: headline.sublabel || '' }

  let body = null
  if (type === 'distribution') {
    body = isTime
      ? { kind: 'distribution', data: durationByCategory(raw, { now }), valueKey: 'seconds', format: formatDurationPadded }
      : { kind: 'distribution', data: distributionByChoice(raw), valueKey: 'count', format: formatNum }
  } else if (type === 'heatmap') {
    const weeks = cfg.rangeDays ? Math.max(4, Math.ceil(cfg.rangeDays / 7)) : 26
    body = { kind: 'heatmap', cells: calendarCells(points, { weeks, scale, now }), weeks }
  } else if (type === 'bar') {
    const agg = cfg.aggregation || 'sum'
    const bars = buckets(points, {
      period: cfg.period || 'week',
      aggregation: agg,
      rangeDays: cfg.rangeDays || 0,
      scale,
      fill: true,
      empty: agg === 'count' ? 0 : agg === 'sum' ? emptyDay : null,
      now,
    })
    body = hasReading(bars)
      ? { kind: 'bars', bars, period: cfg.period || 'week', goal: cfg.showGoal ? goalLine : null }
      : { kind: 'empty', text: 'Nothing logged yet.' }
  } else if (type !== 'stat') {
    const pts = series(points, { rangeDays: cfg.rangeDays || 0, scale, fill: true, empty: emptyDay, now })
    body = hasReading(pts)
      ? { kind: 'days', points: pts, area: type === 'area', goal: cfg.showGoal ? goalLine : null }
      : { kind: 'empty', text: 'Nothing logged yet.' }
  }

  return { missing: false, heading, kindWord, scope, isTime, fmt: statFmt, headline, share, body }
}

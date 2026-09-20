// Pure helpers for the CHARTS screen — MULTITRACK §G "Charts (insights)".
//
// Presentation shaping only. Every number on the Charts tab is still derived
// by `utils/analytics.js`, `utils/metrics.js` and `utils/goals.js`; this file
// only picks WHICH projection a widget reads and how its head reads. Nothing
// here imports a store or a service, and nothing here derives anything the
// shared utils do not already derive.

import { series, dailyItemCounts, dailyDurationTotals, fieldSeries, rollupSeries } from './analytics.js'
import { habitStreak, habitPeriod, habitTarget, successCount, loggedPeriodCount } from './metrics.js'
import { formatNum } from './format.js'
import { formatDuration } from './duration.js'

/** A stable empty list, so a widget's memos hold for a track with no entries. */
export const NO_ENTRIES = []
/** The same, for an absent `config`. */
export const NO_CONFIG = {}

/**
 * What the widget DRAWS, as a word — the caps line names the mark, not the
 * stored `type` id (which is lexicon-backed and never changes under us).
 * `line`/`area` both draw one mark per day, so both read the same.
 */
export const TYPE_WORD = {
  heatmap: 'Calendar',
  line: 'Days',
  area: 'Days',
  bar: 'Periods',
  stat: 'Figure',
  distribution: 'Split',
}

export const PERIOD_WORD = { day: 'Daily', week: 'Weekly', month: 'Monthly', year: 'Yearly' }

/**
 * The word a split widget's head prints — the SAME word the editor offers, so
 * the head names the mark the user picked ("Categories" for a time track's
 * tints, "Choices" for a list's vocabulary).
 */
export function splitWord(substrate) {
  return substrate === 'time' ? 'Categories' : 'Choices'
}

export const STAT_WORD = {
  total: 'Total',
  average: 'Average',
  current: 'Current',
  streak: 'Streak',
  best: 'Best day',
  days: 'Days logged',
  rate: 'Success rate',
}

/** The scope word a widget's head prints after the mark ("30 days", "all time"). */
export function rangeWord(rangeDays) {
  const n = Number(rangeDays) || 0
  if (!n) return 'all time'
  if (n === 365) return '1 year'
  if (n === 180) return '6 months'
  return `${n} days`
}

/**
 * A `line`/`area` widget reads as a LANE, so it is drawn by the timeline
 * engine instead of a chart (§G). ANY track is a lane — a list draws flags, a
 * dataset row stacks — so every substrate but project takes this path. The
 * widget lexicon's `type` enum has no `timeline` member, so nothing is written
 * differently; only the rendering changes.
 */
export function usesTimeline(type, substrate) {
  if (type !== 'line' && type !== 'area') return false
  return substrate === 'number' || substrate === 'time' || substrate === 'list' || substrate === 'dataset'
}

/** Which window that lane is drawn in: a short range is a week, anything else a year. */
export function timelineZoom(rangeDays) {
  const n = Number(rangeDays) || 0
  return n > 0 && n <= 31 ? 'week' : 'year'
}

/**
 * An unlogged day's worth for a NUMBER track: a count reads zero, a measure
 * reads as a gap so one missed day cannot drag the whole domain to the floor.
 * (The same split `NumberDetail` makes — kept here so the Charts screen owns
 * no import of another screen.)
 */
export function emptyDayValue(tracker) {
  const input = tracker?.value?.inputMethod
  return input === 'counter' || input === 'toggle' ? 0 : null
}

/** Does a filled series actually carry a reading, or is it all gap? */
export const hasReading = (points) => points.some((p) => !p.empty)

/**
 * Project a track's raw entries into the numeric series every chart consumes.
 * Returns `{ entries, scale, unit }` in the standard `[{ value:{date,value} }]`
 * shape, so one projection feeds the figure, the chart and the share text.
 *
 *   number  raw entries at the track's scale
 *   time    summed seconds per local day (real whole seconds, scale 0)
 *   list    items written per day
 *   dataset `cfg.basis` picks row count | a field | a rollup
 */
export function projectSeries(substrate, rawEntries, tracker, cfg = NO_CONFIG) {
  const v = tracker?.value || {}
  if (substrate === 'time') return { entries: dailyDurationTotals(rawEntries), scale: 0, unit: '' }
  if (substrate === 'list') return { entries: dailyItemCounts(rawEntries), scale: 0, unit: 'entries' }
  if (substrate === 'dataset') {
    const basis = cfg.basis || 'count'
    if (basis === 'field' && cfg.fieldKey) {
      const f = (v.fields || []).find((x) => x.key === cfg.fieldKey)
      return { entries: fieldSeries(rawEntries, cfg.fieldKey, f?.scale || 0), scale: 0, unit: f?.unit || '' }
    }
    if (basis === 'rollup' && cfg.fieldKey) {
      const r = (v.rollups || []).find((x) => x.key === cfg.fieldKey)
      const fieldScales = {}
      for (const f of v.fields || []) fieldScales[f.key] = f.scale || 0
      return { entries: r ? rollupSeries(rawEntries, r, fieldScales) : NO_ENTRIES, scale: 0, unit: r?.unit || '' }
    }
    return { entries: dailyItemCounts(rawEntries), scale: 0, unit: 'rows' }
  }
  return { entries: rawEntries, scale: v.scale || 0, unit: v.unit || '' }
}

/**
 * A stat widget's headline `{ value, unit, sublabel }`.
 *
 * `fmt` renders the value-bearing stats (total/average/current/best) —
 * `formatDuration` for a time track's seconds, `formatNum` otherwise; counts
 * and percentages stay `formatNum`. `streakEntries` is the series streak and
 * rate count over: a time track's streak counts SESSIONS PER DAY, not summed
 * seconds, which is what `goals.js` does too.
 */
export function computeStat(stat, entries, scale, unit, tracker, fmt = formatNum, streakEntries = entries) {
  const pts = series(entries, { scale })
  const vals = pts.map((p) => p.value)
  const sum = vals.reduce((s, v) => s + v, 0)
  switch (stat) {
    case 'average':
      return { value: fmt(vals.length ? sum / vals.length : 0), unit, sublabel: `over ${vals.length} days` }
    case 'current':
      return {
        value: fmt(vals.length ? vals[vals.length - 1] : 0),
        unit,
        sublabel: pts.length ? pts[pts.length - 1].key : '',
      }
    case 'best':
      return { value: fmt(vals.length ? Math.max(...vals) : 0), unit, sublabel: 'best single day' }
    case 'days':
      return { value: formatNum(new Set(pts.map((p) => p.key)).size), unit: '', sublabel: 'days logged' }
    case 'streak': {
      const s = habitStreak(streakEntries, habitPeriod(tracker), habitTarget(tracker))
      return { value: formatNum(s), unit: '', sublabel: `${habitPeriod(tracker)} streak` }
    }
    case 'rate': {
      const period = habitPeriod(tracker)
      const target = habitTarget(tracker)
      const done = successCount(streakEntries, period, target)
      const logged = loggedPeriodCount(streakEntries, period)
      return {
        value: logged ? Math.round((100 * done) / logged) : 0,
        unit: '%',
        sublabel: `${done}/${logged} ${period}s met`,
      }
    }
    default:
      return { value: fmt(sum), unit, sublabel: `over ${new Set(pts.map((p) => p.key)).size} days` }
  }
}

/**
 * The bars a flat-bar chart draws, newest last, capped so a year of days does
 * not become 365 rows. Returns `{ rows, of }` — `of` is how many there were
 * before the cap, so the head can say the scope honestly.
 */
export function capBars(bars, cap = 12) {
  const list = bars || []
  if (list.length <= cap) return { rows: list, of: list.length }
  return { rows: list.slice(list.length - cap), of: list.length }
}

/** The tint a heatmap cell takes: four steps of the track's own label. */
export const CELL_TINTS = [1, 0.66, 0.42, 0.24]

/**
 * Which tint a value sits at, against the window's top value. Zero and null
 * are not tints — they are empty paper, and the caller draws them as such.
 */
export function cellTint(value, top) {
  if (!(Number(value) > 0)) return null
  if (!(Number(top) > 0)) return CELL_TINTS[0]
  const r = Number(value) / Number(top)
  if (r > 0.75) return CELL_TINTS[0]
  if (r > 0.5) return CELL_TINTS[1]
  if (r > 0.25) return CELL_TINTS[2]
  return CELL_TINTS[3]
}

/** A widget's goal line, in REAL units, or null. Pass a derived goal status. */
export function goalLineOf(status) {
  if (!status || status.type === 'none' || status.indeterminate) return null
  return status.target != null ? status.target : null
}

export { formatNum, formatDuration }

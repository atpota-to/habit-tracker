// Custom boards on Trackers (plan P6.8, decision D-4; data-map §2.21, §4.1):
// the pure models behind the Board Select, a board's chart tiles, the chart
// sheet and Arrange. The numbers come from the salvaged `charts.js`
// (`widgetModel`, `computeStat`, `projectSeries`), `analytics.js` and
// `goals.js`; this file picks the words and the drawing for each tile.
//
// A board is an `app.ethogram.dashboard` record (`title`, an ordered
// `widgets` list of at-uris); each chart is a `…dashboard.widget` record
// (`dashboard`, `tracker`, `type` heatmap | line | area | bar | stat,
// `title?`, `config`), both in one repo: the public one, or your private
// space (D-50). A public chart never names a tracker in a space (the sameRepo
// rule), so charting one moves its board there.
//
// A measured amount or column (D-24, P8.1) prints its figures in its reader's
// units through the figures adapter (utils/figures.js); a chart's values, its
// bounds and its goal stay record numbers (the base unit), so only the words
// change with the Units setting. A shared board's words are its sharer's.
// A workout's moving time (D-28, P8.5) prints as a duration ("10h 02m"), as
// its metric tiles do, never as seconds.

import { CHARTABLE, NO_ENTRIES, capBars, cellTint, computeStat, datasetSources, projectSeries, sourceOf, widgetConfig, widgetModel } from './charts.js'
import { dailyItemCounts, localKey, maxValue, withinRange } from './analytics.js'
import { goalOf, inputMethodOf, substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus } from './goals.js'
import { loggedPeriodCount, successCount } from './metrics.js'
import { sameRepo } from './spaceUri.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { measuredFigure } from './figures.js'
import { fieldVisibility, goalReadsPrivate, rollupVisibility } from './fieldPrivacy.js'
import { isMovingField, movingUnitSeconds } from './workout.js'

/** The default board's value in the Board Select: every tracker, as built (P4.2). */
export const DEFAULT_BOARD = ''
export const DEFAULT_BOARD_NAME = 'Your trackers'
/** The lexicon's limit for a board's title (maxGraphemes 200). */
export const BOARD_NAME_MAX = 200
/** The lexicon's limit for a chart's own title. */
export const CHART_TITLE_MAX = 200
/** A board holds at most 100 charts (`widgets` maxLength 100). */
export const BOARD_MAX_CHARTS = 100

const nameOf = (t) => t?.value?.name || 'Untitled'
const created = (r) => String(r?.value?.createdAt || '')

/* ==========================================================================
   Boards
   ========================================================================== */

/** The boards to offer: not archived, oldest first (the order they were made). */
export function liveBoards(dashboards = []) {
  return (dashboards || [])
    .filter((d) => d && !d.value?.archivedAt)
    .sort((a, b) => created(a).localeCompare(created(b)) || String(a.rkey || '').localeCompare(String(b.rkey || '')))
}

/** A board's name, never blank. */
export function boardName(dashboard) {
  return String(dashboard?.value?.title || '').trim() || 'Untitled board'
}

/** The Board Select's options: "Your trackers", then each board. Values are board uris ('' is the default). */
export function boardOptions(dashboards = []) {
  return [{ value: DEFAULT_BOARD, label: DEFAULT_BOARD_NAME }, ...liveBoards(dashboards).map((d) => ({ value: d.uri, label: boardName(d) }))]
}

/** The board a `?board=<rkey>` names, or null (the default board, or one that is gone). */
export function boardForKey(dashboards = [], key) {
  if (!key) return null
  return liveBoards(dashboards).find((d) => d.rkey === key || d.uri === key) || null
}

/**
 * What is wrong with a board's name, or '': blank, too long, or the name of
 * another board (two boards with one name can't be told apart in the Select).
 */
export function boardNameError(name, dashboards = [], selfUri = null) {
  const n = String(name || '').trim()
  if (!n) return 'Give the board a name.'
  if ([...n].length > BOARD_NAME_MAX) return `Keep it to ${BOARD_NAME_MAX} characters.`
  if (n.toLowerCase() === DEFAULT_BOARD_NAME.toLowerCase()) return `“${DEFAULT_BOARD_NAME}” is the board every tracker is on. Pick another name.`
  const taken = liveBoards(dashboards).some((d) => d.uri !== selfUri && boardName(d).toLowerCase() === n.toLowerCase())
  return taken ? `You have a board called “${n}” already.` : ''
}

/**
 * A board's charts in its order: the `widgets` list first, then any chart
 * that names the board but is missing from the list (written by another
 * device mid-sync), oldest first. Charts the list names that no longer exist
 * are dropped.
 */
export function boardCharts(dashboard, widgets = []) {
  if (!dashboard) return []
  const mine = (widgets || []).filter((w) => w?.value?.dashboard === dashboard.uri || (dashboard.value?.widgets || []).includes(w?.uri))
  const byUri = new Map(mine.map((w) => [w.uri, w]))
  const listed = (dashboard.value?.widgets || []).map((u) => byUri.get(u)).filter(Boolean)
  const seen = new Set(listed.map((w) => w.uri))
  const rest = mine.filter((w) => !seen.has(w.uri)).sort((a, b) => created(a).localeCompare(created(b)))
  return [...listed, ...rest]
}

/** The words a delete asks with: "Its 5 charts go with it." */
export function deleteBoardWords(dashboard, count) {
  const n = Number(count) || 0
  const charts = n === 0 ? 'It has no charts.' : n === 1 ? 'Its chart goes with it.' : `Its ${n} charts go with it.`
  return { title: `Delete ${boardName(dashboard)}?`, text: `${charts} Your trackers and everything you have logged stay as they are.` }
}

/** A chart's new place: the order with `uri` moved one step (`dir` -1 up, 1 down); the same order at an end. */
export function moveChart(order = [], uri, dir) {
  const list = [...(order || [])]
  const i = list.indexOf(uri)
  const j = i + (dir < 0 ? -1 : 1)
  if (i < 0 || j < 0 || j >= list.length) return list
  ;[list[i], list[j]] = [list[j], list[i]]
  return list
}

/**
 * The phone's widths for a board's charts, in order, from whether each one
 * takes the whole width (a line, bars, a calendar): those span 2; figures
 * pair up, and one left alone between wide charts takes the whole row
 * rather than half of it beside a gap.
 */
export function phoneSpans(wides = []) {
  const out = (wides || []).map((w) => (w ? 2 : 1))
  let run = []
  const close = () => {
    if (run.length % 2) out[run[run.length - 1]] = 2
    run = []
  }
  out.forEach((span, i) => {
    if (span === 1) run.push(i)
    else close()
  })
  close()
  return out
}

/** Put a chart back at `index` (Undo after Remove re-creates it at the end). */
export function placeChart(order = [], uri, index) {
  const list = (order || []).filter((u) => u !== uri)
  const at = Math.max(0, Math.min(list.length, Number(index) || 0))
  list.splice(at, 0, uri)
  return list
}

/* ==========================================================================
   Which trackers can be charted, and on which board
   ========================================================================== */

/** The trackers the chart sheet lists: live ones of a chartable kind, by name. One in a space is listed too: the sheet says what charting it does, or why it can't go on this board. */
export function chartPickList(trackers = []) {
  return (trackers || [])
    .filter((t) => t && !t.value?.archivedAt && CHARTABLE.includes(substrateOf(t)))
    .sort((a, b) => nameOf(a).localeCompare(nameOf(b)))
}

/** Archived trackers that could be charted once unarchived (the sheet's words when it can chart none). */
export function archivedChartable(trackers = []) {
  return (trackers || []).filter((t) => t && t.value?.archivedAt && CHARTABLE.includes(substrateOf(t))).length
}

/**
 * Why `tracker` can't be charted on `dashboard`, or '' when it can. The
 * sameRepo rule: a chart is a record that names its tracker, so one in your
 * private space goes only on a board kept there too (D-50), and one in a
 * group's on none. `takes` is trackerStore.js#boardTakes' answer, which
 * knows when the board can move there. The sheet puts the not-encrypted
 * sentence after the words.
 */
export function chartRefusal(tracker, dashboard, takes = sameRepo(dashboard || {}, tracker || {}) ? 'yes' : 'no') {
  if (!tracker) return 'Pick a tracker to chart.'
  const name = nameOf(tracker)
  if (tracker.value?.archivedAt) return `${name} is archived. Unarchive it to chart it.`
  const substrate = substrateOf(tracker)
  if (substrate === 'project') return `${name} is a project. Its steps show on its page, not in a chart.`
  if (!CHARTABLE.includes(substrate)) return `${name} can't be charted yet.`
  if (takes === 'no') return `${name} is in a private space, so it can’t go on this board.`
  return ''
}

/** What adding a private tracker's chart does to a public board (boardTakes: 'moves'). */
export const BOARD_MOVES = 'This moves the board to your private space.'

/** The one line under a new board's name: where it will be kept (D-50). The sheet ends a space's with the not-encrypted sentence. */
export const newBoardNote = (inSpace) =>
  inSpace
    ? { kind: 'space', text: 'Kept in your private space.' }
    : { kind: 'off-profile', text: 'Boards are kept off your profile. Like everything you log, they can still be looked up.' }

/* ==========================================================================
   The chart sheet's choices
   ========================================================================== */

/** What a chart draws, in plain words. `area` and `distribution` are offered only to a chart that already has them. */
export function chartKinds(current) {
  const out = [
    { value: 'line', label: 'Line' },
    { value: 'bar', label: 'Bars' },
    { value: 'heatmap', label: 'Calendar' },
    { value: 'stat', label: 'Figure' },
  ]
  if (current === 'area') out.splice(1, 0, { value: 'area', label: 'Area' })
  return out
}

export const RANGES = [
  { value: 30, label: '30 days' },
  { value: 90, label: '90 days' },
  { value: 180, label: '6 months' },
  { value: 365, label: '1 year' },
  { value: 0, label: 'All time' },
]

export const PERIODS = [
  { value: 'day', label: 'Day' },
  { value: 'week', label: 'Week' },
  { value: 'month', label: 'Month' },
  { value: 'year', label: 'Year' },
]

export const AGGREGATIONS = [
  { value: 'sum', label: 'Total' },
  { value: 'mean', label: 'Average' },
  { value: 'max', label: 'Highest' },
  { value: 'min', label: 'Lowest' },
  { value: 'last', label: 'Latest' },
  { value: 'count', label: 'Days logged' },
]

export const STATS = [
  { value: 'total', label: 'Total' },
  { value: 'average', label: 'Average' },
  { value: 'current', label: 'Latest' },
  { value: 'streak', label: 'Streak' },
  { value: 'best', label: 'Best day' },
  { value: 'days', label: 'Days logged' },
  { value: 'rate', label: 'Days the goal was met' },
]

/* ==========================================================================
   How often the goal was met (the "rate" figure)
   ========================================================================== */

const FREQ_PERIOD = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }
const PERIOD_FREQ = { day: 'daily', week: 'weekly', month: 'monthly', year: 'yearly' }
const PERIOD_PLURAL = { day: 'days', week: 'weeks', month: 'months', year: 'years' }
const cap = (w) => w.charAt(0).toUpperCase() + w.slice(1)

/**
 * The period a tracker's goal is met in, or null when "how often was it met"
 * has no answer: a streak or a limit by its cadence; a reach narrowed to a
 * period ("20 km a week") by that period; a latest reading ("8 glasses") or
 * a range by the day. A running total or an all-time average is met once,
 * not every period, and a tracker with no goal has nothing to meet.
 */
export function ratePeriod(tracker) {
  const g = goalOf(tracker)
  if (!tracker || !g || g.type == null) return null
  if (g.type === 'streak' || g.type === 'limit') return FREQ_PERIOD[g.cadence?.frequency || 'daily'] || 'day'
  if (g.type === 'range') return 'day'
  if (g.type === 'reach') {
    if (g.scope === 'current' && ['day', 'week', 'month'].includes(g.period)) return g.period
    const substrate = substrateOf(tracker)
    // A count (a list, a dataset's rows) always adds up, whatever the goal stores.
    const counts = substrate === 'list' || substrate === 'game' || (substrate === 'dataset' && (g.basis || 'count') === 'count')
    const agg = counts ? 'sum' : g.aggregation || 'latest'
    return agg === 'latest' ? 'day' : null
  }
  return null
}

/** The figures a chart of `tracker` offers: "Days the goal was met" only with a goal met per period, named for that period. */
export function statOptions(tracker) {
  const period = ratePeriod(tracker)
  return STATS.filter((o) => o.value !== 'rate' || period).map((o) => (o.value === 'rate' ? { ...o, label: `${cap(PERIOD_PLURAL[period])} the goal was met` } : o))
}

// The first day of the period `date` (YYYY-MM-DD) is in, and its last, as day keys.
function periodSpan(date, period) {
  const [y, m, d] = String(date).split('-').map(Number)
  const day = new Date(y, m - 1, d)
  if (period === 'week') {
    const start = new Date(y, m - 1, d - ((day.getDay() + 6) % 7))
    return { start: localKey(start), end: localKey(new Date(start.getFullYear(), start.getMonth(), start.getDate() + 6)) }
  }
  if (period === 'month') return { start: localKey(new Date(y, m - 1, 1)), end: localKey(new Date(y, m, 0)) }
  if (period === 'year') return { start: localKey(new Date(y, 0, 1)), end: localKey(new Date(y, 11, 31)) }
  return { start: date, end: date }
}

/**
 * How often the goal was met: `{ met, of, period }`, over the periods with
 * an entry. The period still under way counts only once it is met (it can't
 * be missed yet). Judged as the goal engine judges it: a streak by its
 * per-period count (metrics.successCount, the series goals.js counts); every
 * other goal by goals.js#deriveGoalStatus at the end of each period, given
 * only the entries up to then. null when ratePeriod is.
 */
export function goalRate(tracker, entries = NO_ENTRIES, now = new Date()) {
  const period = ratePeriod(tracker)
  if (!period) return null
  const g = goalOf(tracker)
  const list = [...(entries || [])].filter((e) => e?.value?.date).sort((a, b) => String(a.value.date).localeCompare(String(b.value.date)))
  const today = localKey(now)
  if (g.type === 'streak') {
    const freq = PERIOD_FREQ[period]
    const times = Math.max(1, Math.floor(Number(g.cadence?.timesPerPeriod)) || 1)
    // A number tracker counts what it logged; any other counts its entries a day (goals.js deriveStreak).
    const series = substrateOf(tracker) === 'number' ? list : dailyItemCounts(list)
    const current = periodSpan(today, period)
    const past = series.filter((e) => e.value.date < current.start)
    const running = series.filter((e) => e.value.date >= current.start && e.value.date <= current.end)
    const nowMet = running.length > 0 && successCount(running, freq, times) > 0
    const met = successCount(past, freq, times) + (nowMet ? 1 : 0)
    const of = loggedPeriodCount(past, freq) + (nowMet ? 1 : 0)
    return { met, of, period }
  }
  // Every period with an entry, judged with the entries up to its end.
  const spans = []
  const seen = new Set()
  for (const e of list) {
    const sp = periodSpan(e.value.date, period)
    if (seen.has(sp.start)) continue
    seen.add(sp.start)
    spans.push(sp)
  }
  let met = 0
  let of = 0
  let upto = 0
  for (const sp of spans) {
    while (upto < list.length && list[upto].value.date <= sp.end) upto++
    const running = sp.end >= today
    const [y, m, d] = (running ? today : sp.end).split('-').map(Number)
    const at = running ? now : new Date(y, m - 1, d, 12)
    const ok = deriveGoalStatus(tracker, list.slice(0, upto), { now: at }).met === true
    if (running && !ok) continue
    of++
    if (ok) met++
  }
  return { met, of, period }
}

/** The rate figure for a tile: `{ value, unit, sublabel }`, value '' with nothing to judge. */
export function rateFigure(tracker, entries = NO_ENTRIES, now = new Date()) {
  const r = goalRate(tracker, entries, now)
  if (!r) {
    const why = goalOf(tracker)?.type ? `${nameOf(tracker)}’s goal is met once, not each day or week.` : `${nameOf(tracker)} has no goal.`
    return { value: '', unit: '', sublabel: `${why} Edit the chart to pick another figure.` }
  }
  if (!r.of) return { value: '', unit: '', sublabel: 'Nothing logged yet.' }
  const word = r.of === 1 ? r.period : PERIOD_PLURAL[r.period]
  return { value: String(Math.round((100 * r.met) / r.of)), unit: '%', sublabel: `${r.met} of ${r.of} ${word} met` }
}

/** Does the tracker have a goal a chart can draw as a line (a target to reach or keep under)? */
export function hasGoalLine(tracker, entries = NO_ENTRIES, now = new Date()) {
  const g = goalOf(tracker)
  if (!g || !['reach', 'limit'].includes(g.type)) return false
  const st = deriveGoalStatus(tracker, entries || [], { now })
  return !!st && st.type !== 'none' && st.target != null
}

/** What fits a tracker best when a chart is first made for it. */
export function defaultDraft(tracker) {
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  const g = goalOf(tracker)
  const base = { trackerUri: tracker?.uri || '', title: '', rangeDays: 90, period: 'week', aggregation: 'sum', stat: 'total', showGoal: false, source: 'count' }
  if (!tracker) return { ...base, type: 'bar' }
  if (substrate === 'number') {
    if (input === 'rating') return { ...base, type: 'line', rangeDays: 30 }
    if (input === 'toggle' || input === 'counter') return { ...base, type: 'heatmap' }
    const sums = g?.type === 'reach' && g.aggregation === 'sum'
    return sums ? { ...base, type: 'bar', showGoal: true } : { ...base, type: 'line', rangeDays: 30, aggregation: 'mean' }
  }
  if (substrate === 'time') return { ...base, type: 'bar' }
  if (substrate === 'list') return { ...base, type: 'heatmap' }
  if (substrate === 'dataset') {
    const rollup = (tracker.value?.rollups || [])[0]
    return { ...base, type: 'bar', source: rollup ? `rollup:${rollup.key}` : 'count' }
  }
  return { ...base, type: 'bar' }
}

/** A stored chart back as the sheet's draft. */
export function draftFromWidget(widget, tracker) {
  const v = widget?.value || {}
  const c = v.config || {}
  const d = defaultDraft(tracker)
  return {
    ...d,
    trackerUri: v.tracker || d.trackerUri,
    type: v.type || d.type,
    title: v.title || '',
    rangeDays: c.rangeDays == null ? 0 : Number(c.rangeDays) || 0,
    period: c.period || d.period,
    aggregation: c.aggregation || d.aggregation,
    // A rate whose tracker no longer has a goal met per period is offered as the total.
    stat: c.stat === 'rate' && !ratePeriod(tracker) ? 'total' : c.stat || d.stat,
    showGoal: !!c.showGoal,
    source: sourceOf(c),
  }
}

/** The draft as a widget record's fields (`createWidget(dashboardUri, fields)`, `updateWidget(w, fields)`). */
export function draftFields(draft, tracker) {
  const isDataset = substrateOf(tracker) === 'dataset'
  const type = draft.type || 'line'
  const config = widgetConfig({
    type,
    rangeDays: Number(draft.rangeDays) || 0,
    period: draft.period,
    aggregation: draft.aggregation,
    stat: draft.stat,
    showGoal: !!draft.showGoal && hasGoalLine(tracker),
    isDataset,
    source: draft.source,
  })
  for (const k of Object.keys(config)) if (config[k] === undefined) delete config[k]
  const title = String(draft.title || '').trim()
  return { tracker: tracker?.uri || draft.trackerUri, type, title: title || undefined, config }
}

/** The dataset sources a chart can read ("Rows", a field, a rollup), as Select options. */
export function sourceOptions(tracker) {
  return datasetSources(tracker).map((o) => ({ value: o.id, label: o.label }))
}

/* ==========================================================================
   A chart as a tile
   ========================================================================== */

const RANGE_WORD = (n) => {
  const d = Number(n) || 0
  if (!d) return 'all time'
  if (d === 365) return 'the last year'
  if (d === 180) return 'the last 6 months'
  return `the last ${d} days`
}

const EACH = { day: 'Each day', week: 'Each week', month: 'Each month', year: 'Each year' }
const KIND_WORD = { line: 'Line, each day', area: 'Line, each day', heatmap: 'Calendar', stat: 'Figure', distribution: 'Split', bar: 'Bars' }

const NOTE = {
  total: 'total',
  average: 'average',
  current: 'latest',
  best: 'best day',
  days: 'days logged',
}

/** The figure a non-figure chart leads with: a streak for a streak goal, an average for a rating or a measure, else the total. */
/**
 * Does a chart's figure read a value a row keeps in its private part (D-26,
 * P8.3)? Its source (a form's `config.basis` and `fieldKey`,
 * charts.js#projectSeries) is a private column or a total over one, or it
 * leads with how often the goal was met (`leadStat` 'rate') while the goal
 * reads one. A count of rows, and the goal's line (its target is in the
 * tracker record), read none. false for a missing widget or tracker.
 */
export function widgetReadsPrivate(widget, tracker) {
  if (!widget || !tracker) return false
  const type = widget.value?.type || 'line'
  const cfg = widget.value?.config || {}
  const basis = cfg.basis || 'count'
  if (basis === 'field' && cfg.fieldKey && fieldVisibility(tracker, cfg.fieldKey) === 'private') return true
  if (basis === 'rollup' && cfg.fieldKey && rollupVisibility(tracker, cfg.fieldKey).visibility === 'private') return true
  return leadStat(tracker, type, cfg) === 'rate' && goalReadsPrivate(tracker)
}

export function leadStat(tracker, type, cfg = {}) {
  if (type === 'stat') return cfg.stat || 'total'
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  // A chart of a dataset's field or rollup leads with how much, whatever the goal counts.
  if (substrate === 'dataset' && (cfg.basis || 'count') !== 'count') return 'total'
  if (goalOf(tracker)?.type === 'streak') return 'streak'
  if (substrate === 'number' && input === 'rating') return 'average'
  if (substrate === 'number' && input === 'value') {
    const g = goalOf(tracker)
    if (g?.type === 'reach' && g.aggregation === 'sum') return 'total'
    return 'current'
  }
  return 'total'
}

// Seconds per charted unit when a chart reads a workout's moving time
// (workout.js#isMovingField: whole seconds, or another client's minutes or
// hours, workout.js#movingUnitSeconds), else null.
function movingSeconds(tracker, cfg = {}) {
  if (substrateOf(tracker) !== 'dataset' || (cfg.basis || 'count') !== 'field' || !cfg.fieldKey) return null
  const field = (tracker?.value?.fields || []).find((f) => f?.key === cfg.fieldKey)
  return isMovingField(tracker, field) ? movingUnitSeconds(field) : null
}

// TrendLine draws its points 10% in from the top and bottom (ui/charts/TrendLine).
const LINE_PAD = 10

/** Where a goal sits on a TrendLine drawn from `lo` to `hi`, as a top offset in %. */
export function lineGoalTop(goal, lo, hi) {
  if (goal == null || !Number.isFinite(goal)) return null
  if (hi === lo) return 50
  const f = (goal - lo) / (hi - lo)
  return LINE_PAD + (1 - Math.max(0, Math.min(1, f))) * (100 - 2 * LINE_PAD)
}

/** Where a goal sits on MiniBars topped at `top`, as a top offset in %. */
export function barGoalTop(goal, top) {
  if (goal == null || !(top > 0)) return null
  return (1 - Math.max(0, Math.min(1, goal / top))) * 100
}

// cellTint's quarters (busiest first) as the calendar's steps, 4 the busiest.
// The steps are drawn soft, mid, mid-to-mark and mark (Boards.module.css):
// that ramp darkens on the light tint and brightens on the dark one for
// every label, where the solid would not (it equals the mark in light, and
// sits below it in dark).
const HEAT_STEP = { solid: 4, mark: 3, mid: 2, soft: 1 }

/** Calendar cells into week columns (Monday first), each cell `{ key, step, value, today, future }` (step 1 to 4, null for nothing). */
export function heatmapColumns(cells = []) {
  const top = maxValue(cells.filter((c) => !c.future))
  const cols = []
  for (const c of cells) {
    if (!cols.length || c.weekday === 0) cols.push([])
    const role = c.future ? null : cellTint(c.value, top)
    cols[cols.length - 1].push({ key: c.key, value: c.value, today: !!c.today, future: !!c.future, step: role ? HEAT_STEP[role] : null })
  }
  return { cols, top }
}

/**
 * One chart as a board tile:
 *
 *   { missing, heading, meta, kindWord, value, unit, note, chart, alt, wide, deskWide }
 *
 * `chart` is what to draw:
 *   { kind: 'line', values, min, max, goalTop }
 *   { kind: 'bars', values, max, goalTop, labels }
 *   { kind: 'heatmap', cols, weeks }
 *   { kind: 'split', segments }
 *   null (a figure, or nothing logged yet: `note` says so)
 * `alt` is the chart's text alternative; `wide` takes the phone's whole
 * width, `deskWide` two desktop columns (a long calendar). `meta` is what
 * helps read the picture ("Each week"; none on a calendar, whose scope the
 * note carries); `kindWord` names the chart where there is no picture
 * (Arrange: "Bars, each week", "Calendar", "Figure").
 */
export function widgetTile(widget, tracker, entries = NO_ENTRIES, now = new Date()) {
  const m = widgetModel(widget, tracker, entries, now)
  const type = widget?.value?.type || 'line'
  const cfg = widget?.value?.config || {}
  if (m.missing) {
    return {
      missing: true,
      heading: m.heading,
      meta: '',
      kindWord: KIND_WORD[type] || '',
      value: '',
      unit: '',
      note: 'Its tracker was deleted. Edit the chart to pick another, or remove it.',
      chart: null,
      alt: '',
      wide: false,
      deskWide: false,
    }
  }
  const substrate = substrateOf(tracker)
  const isTime = substrate === 'time'
  // A workout's moving time (D-28, P8.5) reads as a duration, as a time
  // tracker's and its metric tiles do ("10h 02m"), never as seconds.
  const perSecond = movingSeconds(tracker, cfg)
  const asDuration = perSecond != null ? (v) => formatDurationPadded(Math.round(v * perSecond)) : null
  const unitOf = (u) => (isTime || asDuration ? '' : u || '')

  // The lead figure, over the chart's own range (a figure chart reads all time).
  const raw = entries || NO_ENTRIES
  const projected = projectSeries(substrate, raw, tracker, cfg)
  // A measured series reads in its reader's units at its unit's places ("5.23"); its `unit` is theirs ("km").
  const measure = projected.measure
  const fmt = measure ? (v) => measuredFigure(tracker, v, { ...measure, bare: true }) : isTime ? formatDurationPadded : asDuration || formatNum
  const range = type === 'stat' || type === 'distribution' ? 0 : Number(cfg.rangeDays) || 0
  const pts = withinRange(projected.entries, range, now)
  const streakEntries = isTime ? dailyItemCounts(raw) : projected.entries
  const stat = leadStat(tracker, type, cfg)
  // An average reads to one decimal ("3.3"), a total as logged; a measured one at its unit's places.
  const statFmt = stat === 'average' && !isTime && !measure && !asDuration ? (v) => formatNum(Math.round(v * 10) / 10) : fmt
  // How often the goal was met is the goal engine's, per period, never a count of days with anything logged.
  const head = stat === 'rate' ? rateFigure(tracker, raw, now) : computeStat(stat, pts, projected.scale, unitOf(projected.unit), tracker, statFmt, streakEntries, now)
  const scope = RANGE_WORD(range)
  let note
  if (stat === 'streak') note = head.sublabel
  else if (stat === 'rate') note = head.sublabel
  else if (stat === 'current') note = 'latest'
  else note = `${NOTE[stat] || 'total'}, ${scope}`

  const b = m.body
  // A rate is a percentage on any tracker, a time one too.
  const unit = stat === 'rate' ? head.unit : unitOf(head.unit)
  // A chart's figure in words; a measured one always with its reader's unit ("5.23 km"), whatever the lead.
  const withUnit = measure ? (v) => measuredFigure(tracker, v, measure) : (v) => `${fmt(v)}${unit ? ` ${unit}` : ''}`
  let chart = null
  let alt = ''
  let meta = ''
  let wide = false
  let deskWide = false
  if (type === 'stat') {
    meta = ''
  } else if (b?.kind === 'days') {
    const values = b.points.map((p) => (p.value == null ? null : p.value))
    const real = values.filter((v) => v != null)
    const rating = tracker?.value?.rating
    let lo = real.length ? Math.min(...real) : 0
    let hi = real.length ? Math.max(...real) : 1
    if (substrate === 'number' && inputMethodOf(tracker) === 'rating') {
      lo = Number.isFinite(Number(rating?.min)) ? Number(rating.min) : 1
      hi = Number.isFinite(Number(rating?.max)) ? Number(rating.max) : 5
    } else if (stat === 'total') lo = Math.min(0, lo)
    if (b.goal != null) {
      lo = Math.min(lo, b.goal)
      hi = Math.max(hi, b.goal)
    }
    chart = { kind: 'line', values, min: lo, max: hi, goalTop: b.goal != null ? lineGoalTop(b.goal, lo, hi) : null }
    const first = real[0]
    const last = real[real.length - 1]
    alt = real.length
      ? `Line of each day over ${scope}: from ${withUnit(first)} to ${withUnit(last)}${b.goal != null ? `, goal ${withUnit(b.goal)}` : ''}`
      : 'Nothing logged yet'
    meta = 'Each day'
    wide = true
  } else if (b?.kind === 'bars') {
    const { rows } = capBars(b.bars, 12)
    const values = rows.map((x) => (x.empty || !(x.value > 0) ? null : x.value))
    const top = Math.max(b.goal || 0, ...values.map((v) => v || 0), 1e-9)
    chart = { kind: 'bars', values, max: top, goalTop: b.goal != null ? barGoalTop(b.goal, top) : null, labels: rows.map((x) => x.label) }
    // A count of entries is a count, never a measured figure.
    const barWords = (measure || asDuration) && cfg.aggregation === 'count' ? (v) => formatNum(v) : withUnit
    alt = `${EACH[b.period] || 'Each week'}, ${AGGREGATIONS.find((a) => a.value === (cfg.aggregation || 'sum'))?.label.toLowerCase() || 'total'}: ${rows
      .map((x, i) => `${x.label} ${values[i] == null ? 'nothing' : barWords(values[i])}`)
      .join(', ')}${b.goal != null ? `. Goal ${withUnit(b.goal)}` : ''}`
    meta = EACH[b.period] || 'Each week'
    wide = true
  } else if (b?.kind === 'heatmap') {
    const { cols, top } = heatmapColumns(b.cells)
    chart = { kind: 'heatmap', cols, weeks: cols.length }
    const past = b.cells.filter((c) => !c.future)
    const logged = past.filter((c) => Number(c.value) > 0).length
    // Not "the most 1 entries in a day": one a day at most says nothing "days logged" doesn't.
    alt = `Calendar of ${cols.length} weeks: ${logged} of ${past.length} days logged${logged && top !== 1 ? `, the most ${withUnit(top)} in a day` : ''}`
    // The picture says it is a calendar and the note says how long; nothing to add.
    meta = ''
    wide = true
    deskWide = cols.length > 14
  } else if (b?.kind === 'distribution') {
    chart = {
      kind: 'split',
      segments: b.data.slice(0, 3).map((d) => ({ label: d.label || 'Other', value: d[b.valueKey] || 0, display: b.format(d[b.valueKey] || 0) })),
    }
    alt = ''
    meta = isTime ? 'Categories' : 'Choices'
  } else if (b?.kind === 'empty') {
    note = 'Nothing logged yet.'
    meta = type === 'bar' ? EACH[cfg.period || 'week'] : type === 'heatmap' ? '' : 'Each day'
  }
  const empty = !pts.length && type !== 'stat'
  const kindWord = type === 'bar' ? `Bars, ${(EACH[cfg.period || 'week'] || 'Each week').toLowerCase()}` : KIND_WORD[type] || 'Line, each day'
  return {
    missing: false,
    heading: m.heading,
    meta,
    kindWord,
    value: empty ? '' : String(head.value),
    unit: empty ? '' : unit,
    note,
    chart: b?.kind === 'empty' ? null : chart,
    alt,
    wide,
    deskWide,
  }
}

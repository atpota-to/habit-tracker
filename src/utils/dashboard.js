// Custom boards on Trackers (plan P6.8, decision D-4; data-map §2.21, §4.1):
// the pure models behind the Board Select, a board's chart tiles, the chart
// sheet and Arrange. The numbers come from the salvaged `charts.js`
// (`widgetModel`, `computeStat`, `projectSeries`), `analytics.js` and
// `goals.js`; this file picks the words and the drawing for each tile.
//
// A board is a `to.atpota.tracker.dashboard` record (`title`, an ordered
// `widgets` list of at-uris); each chart is a `…dashboard.widget` record
// (`dashboard`, `tracker`, `type` heatmap | line | area | bar | stat,
// `title?`, `config`). Both live in the public repo, so a chart naming a
// tracker in a private space would publish it (the sameRepo rule): refused,
// with the reason.

import { CHARTABLE, NO_ENTRIES, capBars, cellTint, computeStat, datasetSources, projectSeries, sourceOf, widgetConfig, widgetModel } from './charts.js'
import { dailyItemCounts, maxValue, withinRange } from './analytics.js'
import { goalOf, inputMethodOf, substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus } from './goals.js'
import { sameRepo } from './spaceUri.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'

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

/** The trackers the chart sheet lists: live ones of a chartable kind, by name. A tracker in a space is listed so the sheet can say why it can't go on this board. */
export function chartPickList(trackers = []) {
  return (trackers || [])
    .filter((t) => t && !t.value?.archivedAt && CHARTABLE.includes(substrateOf(t)))
    .sort((a, b) => nameOf(a).localeCompare(nameOf(b)))
}

/**
 * Why `tracker` can't be charted on `dashboard`, or '' when it can. The
 * sameRepo rule: a chart is a record that names its tracker, so a tracker in
 * a private space goes only on a board in that same space (and boards live
 * in the public repo today, so not yet).
 */
export function chartRefusal(tracker, dashboard) {
  if (!tracker) return 'Pick a tracker to chart.'
  const name = nameOf(tracker)
  if (tracker.value?.archivedAt) return `${name} is archived. Unarchive it to chart it.`
  const substrate = substrateOf(tracker)
  if (substrate === 'project') return `${name} is a project. Its steps show on its page, not in a chart.`
  if (!CHARTABLE.includes(substrate)) return `${name} can't be charted yet.`
  if (!sameRepo(dashboard || {}, tracker)) {
    return `${name} is in a private space and this board is not. A chart names its tracker, so it can only go on a board kept in the same space.`
  }
  return ''
}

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

/** Does the tracker have a goal a chart can draw as a line (a target to reach or keep under)? */
export function hasGoalLine(tracker, entries = NO_ENTRIES) {
  const g = goalOf(tracker)
  if (!g || !['reach', 'limit'].includes(g.type)) return false
  const st = deriveGoalStatus(tracker, entries || [])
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
    stat: c.stat || d.stat,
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

const NOTE = {
  total: 'total',
  average: 'average',
  current: 'latest',
  best: 'best day',
  days: 'days logged',
}

/** The figure a non-figure chart leads with: a streak for a streak goal, an average for a rating or a measure, else the total. */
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

/** Calendar cells into week columns (Monday first), each cell `{ key, role, value, today, future }`. */
export function heatmapColumns(cells = []) {
  const top = maxValue(cells.filter((c) => !c.future))
  const cols = []
  for (const c of cells) {
    if (!cols.length || c.weekday === 0) cols.push([])
    cols[cols.length - 1].push({ key: c.key, value: c.value, today: !!c.today, future: !!c.future, role: c.future ? null : cellTint(c.value, top) })
  }
  return { cols, top }
}

/**
 * One chart as a board tile:
 *
 *   { missing, heading, meta, value, unit, note, chart, alt, wide, deskWide }
 *
 * `chart` is what to draw:
 *   { kind: 'line', values, min, max, goalTop }
 *   { kind: 'bars', values, max, goalTop, labels }
 *   { kind: 'heatmap', cols, weeks }
 *   { kind: 'split', segments }
 *   null (a figure, or nothing logged yet: `note` says so)
 * `alt` is the chart's text alternative; `wide` takes the phone's whole
 * width, `deskWide` two desktop columns (a long calendar).
 */
export function widgetTile(widget, tracker, entries = NO_ENTRIES) {
  const m = widgetModel(widget, tracker, entries)
  const type = widget?.value?.type || 'line'
  const cfg = widget?.value?.config || {}
  if (m.missing) {
    return {
      missing: true,
      heading: m.heading,
      meta: '',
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
  const fmt = isTime ? formatDurationPadded : formatNum
  const unitOf = (u) => (isTime ? '' : u || '')

  // The lead figure, over the chart's own range (a figure chart reads all time).
  const raw = entries || NO_ENTRIES
  const projected = projectSeries(substrate, raw, tracker, cfg)
  const range = type === 'stat' || type === 'distribution' ? 0 : Number(cfg.rangeDays) || 0
  const pts = withinRange(projected.entries, range)
  const streakEntries = isTime ? dailyItemCounts(raw) : projected.entries
  const stat = leadStat(tracker, type, cfg)
  // An average reads to one decimal ("3.3"), a total as logged.
  const statFmt = stat === 'average' && !isTime ? (v) => formatNum(Math.round(v * 10) / 10) : fmt
  const head = computeStat(stat, pts, projected.scale, unitOf(projected.unit), tracker, statFmt, streakEntries)
  const scope = RANGE_WORD(range)
  let note
  if (stat === 'streak') note = head.sublabel
  else if (stat === 'rate') note = head.sublabel
  else if (stat === 'current') note = 'latest'
  else note = `${NOTE[stat] || 'total'}, ${scope}`

  const b = m.body
  const unit = unitOf(head.unit)
  const withUnit = (v) => `${fmt(v)}${unit ? ` ${unit}` : ''}`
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
    alt = `${EACH[b.period] || 'Each week'}, ${AGGREGATIONS.find((a) => a.value === (cfg.aggregation || 'sum'))?.label.toLowerCase() || 'total'}: ${rows
      .map((x, i) => `${x.label} ${values[i] == null ? 'nothing' : withUnit(values[i])}`)
      .join(', ')}${b.goal != null ? `. Goal ${withUnit(b.goal)}` : ''}`
    meta = EACH[b.period] || 'Each week'
    wide = true
  } else if (b?.kind === 'heatmap') {
    const { cols, top } = heatmapColumns(b.cells)
    chart = { kind: 'heatmap', cols, weeks: cols.length }
    const past = b.cells.filter((c) => !c.future)
    const logged = past.filter((c) => Number(c.value) > 0).length
    alt = `Calendar of ${cols.length} weeks: ${logged} of ${past.length} days logged${logged ? `, the most ${withUnit(top)} in a day` : ''}`
    meta = 'Calendar'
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
    meta = type === 'bar' ? EACH[cfg.period || 'week'] : type === 'heatmap' ? 'Calendar' : 'Each day'
  }
  const empty = !pts.length && type !== 'stat'
  return {
    missing: false,
    heading: m.heading,
    meta,
    value: empty ? '' : String(head.value),
    unit: empty ? '' : unit,
    note,
    chart: b?.kind === 'empty' ? null : chart,
    alt,
    wide,
    deskWide,
  }
}

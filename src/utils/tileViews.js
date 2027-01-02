// How a tracker's tile on the board is drawn, when its owner has picked (pure;
// D-58; spec §6 "Trackers, board", §10.65).
//
// A tile starts as the drawing that fits what it tracks (boardTiles.js). Its
// owner may pick another for it on the board, kept as the tracker's own
// `tile` field and nowhere else: a word about a drawing, never about a
// figure. A pick this app doesn't know, or one the tracker can't draw (its
// goal is gone, a private column isn't read here), draws the tile it starts
// with, never a picture of nothing.
//
//   progress  the goal: how far along it is
//   week      this week, day by day
//   calendar  the last twelve weeks, a square a day
//   year      this year: a bar a month, or a reading's line
//   figure    the figure, with no picture
//
//   tileViewOf(t)                  what the owner picked, or ''
//   drawnTile(t, entries, opts)    the tile as the board draws it
//   tileViewOptions(t, entries, o) what the sheet offers, each with its tile
//
// The headline is the tile's own, whatever picture is under it: a picture is
// chosen, not a figure. Only Progress brings its own, the goal's, since a bar
// toward a target needs the target beside it. Last week (the board's Show) is
// always the week's days: it asks about that week, which no other picture
// answers.
//
// The days come from trend.js, the reading a tracker's own page charts, so
// the board and the page count the same things. Pure: `now` is an argument
// (scripts/check-tile-views.mjs).

import { substrateOf } from '../constants/kinds.js'
import { dayKey, parseDayKey } from './dates.js'
import { yearlyLibraryOf } from './library.js'
import { privatePartsHold } from './fieldPrivacy.js'
import { heatmapColumns } from './dashboard.js'
import { dayTotals, dayValue, trendBasis, trendFigure, trendReadsPrivate } from './trend.js'
import { EMPTY_TILE, baseTile, boardWeek, changeText, dressTile, goalTile, tileModel, weekAxis } from './boardTiles.js'
import { listWords } from './trackerPage.js'
import { isWorkout, sportOf } from './workout.js'

/** What `tile` may say, in the order the sheet offers them. */
export const TILE_VIEWS = Object.freeze(['progress', 'week', 'calendar', 'year', 'figure'])

const LABELS = Object.freeze({
  progress: 'Progress',
  week: 'This week',
  calendar: 'Last 12 weeks',
  year: 'This year',
  figure: 'Just the figure',
})

/** How many weeks the calendar holds: columns a phone's tile can still draw as squares. */
export const CALENDAR_WEEKS = 12
// A year of readings is drawn reading by reading until they fill this many weeks, then a week at a time.
const WEEKLY_FROM = 8

const MONTH_LETTERS = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D']
const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']

const ROWS = Object.freeze({ kind: 'count', mode: 'sum', noun: Object.freeze({ one: 'row', many: 'rows' }) })

/** The picture the owner picked for a tracker's tile, or '' for the one it starts with. */
export function tileViewOf(tracker) {
  const id = tracker?.value?.tile
  return TILE_VIEWS.includes(id) ? id : ''
}

// The pick a tile's own drawing already is, so it is never offered twice.
const VIEW_OF_KIND = { __proto__: null, progress: 'progress', times: 'progress', bars: 'week', boxes: 'week', line: 'week' }

/** The drawing a tile starts with, in words: "The last note", "Today", "Progress". */
function startLabel(tracker, model) {
  const substrate = substrateOf(tracker)
  if (substrate === 'project') return 'Every step'
  if (substrate === 'list') return `The last ${listWords(tracker).one}`
  if (isWorkout(tracker)) return `The last ${sportOf(tracker).noun}`
  if (substrate === 'dataset') return 'The last session'
  if (model.kind === 'split') return 'By category'
  if (model.kind === 'ring') return 'Today'
  if (VIEW_OF_KIND[model.kind]) return LABELS[VIEW_OF_KIND[model.kind]]
  // A reading: its month, drawn once there are two of them.
  if (substrate === 'number' && !yearlyLibraryOf(tracker)) return 'This month'
  return LABELS.figure
}

/* ==========================================================================
   What a picture counts
   ========================================================================== */

/**
 * What the week's, the calendar's and the year's pictures count: what the
 * tracker's page charts (trend.js#trendBasis), but a form whose goal reads
 * an average counts its rows, since an average has no bar to stand in. Null
 * with nothing to count (a project), or while the count would read a private
 * column whose values aren't read here.
 */
function pictureBasis(tracker, entries, ctx) {
  const basis = trendBasis(tracker)
  if (!basis) return null
  if (substrateOf(tracker) === 'dataset' && basis.mode === 'mean') return ROWS
  if (trendReadsPrivate(tracker, basis) && privatePartsHold(tracker, entries, ctx?.partsState)) return null
  return basis
}

// A tracker of readings (a weight, a resting pulse): days don't add up, so it
// has a line and no bars, and no squares to shade.
const isReading = (basis) => basis.mode === 'mean' && !basis.rating

/* ==========================================================================
   The pictures
   ========================================================================== */

// The headline a tile's own drawing leaves for any other: boardTiles' `figure`
// where the words need their scope, a form's short ones, else what it prints.
function headline(model) {
  const f = model.figure || model.compact || model
  return { value: f.value || '', unit: f.unit || '', note: f.note || '', caption: f.caption || '', action: model.action, summary: model.summary }
}

const under = (model, kind, chart) => ({ ...EMPTY_TILE, ...headline(model), kind, chart })

// This week's days, for a tile that doesn't draw them: the days as the
// tracker's page counts them, over the board's own axis.
function weekPicture(tracker, entries, model, basis, { now, ctx, liveSeconds }) {
  const substrate = substrateOf(tracker)
  if (isReading(basis)) return null
  if ((substrate === 'number' && !yearlyLibraryOf(tracker)) || substrate === 'time') {
    const own = baseTile(tracker, entries, { now, ctx, liveSeconds, days: true })
    return VIEW_OF_KIND[own.kind] === 'week' ? own : null
  }
  const win = boardWeek(now)
  const ax = weekAxis(win)
  const days = dayTotals(tracker, entries, basis)
  const fig = trendFigure(tracker, basis)
  const values = win.cols.map((c) => (c.future || !days.has(c.key) ? null : dayValue(days.get(c.key), basis)))
  const said = values.map((v, i) => (v == null ? null : `${ax.longLabels[i]} ${fig.short(v)}`)).filter(Boolean)
  return under(model, 'bars', { values, ...ax, pending: false, format: fig.short, label: `${nameOf(tracker)} this week: ${said.join(', ') || 'nothing yet'}` })
}

const nameOf = (tracker) => tracker?.value?.name || 'Untitled'

function withLive(days, basis, now, liveSeconds) {
  if (basis.kind !== 'seconds' || !(liveSeconds > 0)) return days
  const key = dayKey(now)
  const today = days.get(key)
  return new Map(days).set(key, { total: (today?.total || 0) + liveSeconds, n: (today?.n || 0) + 1, note: '' })
}

// The last twelve weeks, a square a day, shaded against the busiest.
function calendarPicture(tracker, entries, model, basis, { now, liveSeconds }) {
  if (isReading(basis)) return null
  const days = withLive(dayTotals(tracker, entries, basis), basis, now, liveSeconds)
  const today = dayKey(now)
  const monday = parseDayKey(boardWeek(now).cols[0].key)
  const cells = []
  let held = 0
  for (let i = 0; i < CALENDAR_WEEKS * 7; i += 1) {
    const d = new Date(monday)
    d.setDate(d.getDate() - (CALENDAR_WEEKS - 1) * 7 + i)
    const key = dayKey(d)
    const future = key > today
    const day = future ? null : days.get(key)
    if (day) held += 1
    cells.push({ key, weekday: i % 7, value: day ? dayValue(day, basis) : null, today: key === today, future })
  }
  const label = `${nameOf(tracker)}, the last ${CALENDAR_WEEKS} weeks: ${held ? `${held} ${held === 1 ? 'day' : 'days'} with something logged` : 'nothing logged'}`
  return under(model, 'heat', { cols: heatmapColumns(cells).cols, label })
}

// This year: a bar a month for what adds up, a line for readings.
function yearPicture(tracker, entries, model, basis, { now, liveSeconds }) {
  const year = now.getFullYear()
  const today = dayKey(now)
  const fig = trendFigure(tracker, basis)
  const days = [...withLive(dayTotals(tracker, entries, basis), basis, now, liveSeconds)]
    .filter(([key]) => key.slice(0, 4) === String(year) && key <= today)
    .sort(([a], [b]) => (a < b ? -1 : 1))
  if (basis.mode === 'mean') {
    const readings = days.map(([key, d]) => ({ key, value: dayValue(d, basis) }))
    const out = under(model, readings.length >= 2 ? 'trend' : 'text', null)
    if (readings.length < 2) return out
    const [first, last] = [readings[0].value, readings[readings.length - 1].value]
    const values = readingsLine(readings)
    const scale = basis.rating ? ratingEnds(tracker) : {}
    // A reading's own note is how far it moved this month; over its year, the year.
    if (!basis.rating) out.note = changeText(tracker, first, last, 'this year')
    return { ...out, chart: { values, ...scale, format: fig.text, label: `${nameOf(tracker)} in ${year}, from ${fig.text(first)} to ${fig.text(last)}` } }
  }
  const values = MONTHS.map(() => null)
  for (const [key, d] of days) values[Number(key.slice(5, 7)) - 1] = (values[Number(key.slice(5, 7)) - 1] || 0) + dayValue(d, basis)
  const said = values.map((v, i) => (v ? `${MONTHS[i]} ${fig.short(v)}` : null)).filter(Boolean)
  return under(model, 'bars', {
    values,
    labels: MONTH_LETTERS,
    longLabels: MONTHS,
    todayIndex: now.getMonth(),
    pending: false,
    format: fig.short,
    // The letters are the picture's only word for a month, so every size keeps them.
    lettered: true,
    label: `${nameOf(tracker)} by month in ${year}: ${said.join(', ') || 'nothing yet'}`,
  })
}

// A year's readings as points: each of them, or each week's average once they
// run over WEEKLY_FROM weeks (a daily rating's year is a scribble otherwise).
function readingsLine(days) {
  const weeks = new Map()
  for (const { key, value } of days) {
    const d = parseDayKey(key)
    d.setDate(d.getDate() - ((d.getDay() + 6) % 7))
    const k = dayKey(d)
    const w = weeks.get(k) || { sum: 0, n: 0 }
    weeks.set(k, { sum: w.sum + value, n: w.n + 1 })
  }
  if (weeks.size < WEEKLY_FROM) return days.map((d) => d.value)
  return [...weeks.values()].map((w) => Math.round((w.sum / w.n) * 1e6) / 1e6)
}

function ratingEnds(tracker) {
  const r = tracker?.value?.rating || {}
  const end = (x, or) => (Number.isFinite(Number(r[x])) ? Number(r[x]) : or)
  return { min: end('min', 1), max: end('max', 5) }
}

/** The tile drawn as `view`, or null where the tracker has no such picture. */
function picture(tracker, entries, model, view, opts) {
  if (view === 'progress') {
    const t = goalTile(tracker, entries, opts)
    // A project's steps already say what is next, in the same words.
    return t && { ...t, action: model.action, ...(t.caption ? { caption: model.caption } : {}) }
  }
  // Nothing to take away from a tile that is only its figure.
  if (view === 'figure') return model.chart ? under(model, 'text', null) : null
  const basis = pictureBasis(tracker, entries, opts.ctx)
  if (!basis) return null
  if (view === 'week') return weekPicture(tracker, entries, model, basis, opts)
  if (view === 'calendar') return calendarPicture(tracker, entries, model, basis, opts)
  if (view === 'year') return yearPicture(tracker, entries, model, basis, opts)
  return null
}

/* ==========================================================================
   The board and its sheet
   ========================================================================== */

const settle = ({ now = new Date(), ctx, liveSeconds = 0 } = {}) => ({ now, ctx, liveSeconds })

/**
 * The tile as the board draws it: its owner's pick, or the drawing it starts
 * with. The same answer as tileModel (boardTiles.js), with two kinds of its
 * own: 'heat' (`chart.cols`, week columns for the calendar) and a year's
 * 'bars' (`chart.lettered`: its month letters stay at every size).
 *
 * @param {{ now?: Date, weekOffset?: number, ctx?: object, liveSeconds?: number }} [opts]
 */
export function drawnTile(tracker, entries = [], opts = {}) {
  const view = tileViewOf(tracker)
  if (!view || (opts.weekOffset || 0) !== 0) return tileModel(tracker, entries, opts)
  const own = baseTile(tracker, entries, opts)
  const drawn = VIEW_OF_KIND[own.kind] === view ? own : picture(tracker, entries, own, view, settle(opts)) || own
  return dressTile(tracker, entries, drawn, opts)
}

/**
 * What a tracker's tile can be, the drawing it starts with first:
 * `[{ id, label, model }]`, `id` '' for that first one (picking it clears the
 * pick). `model` is the tile itself, drawn from the tracker's own days.
 */
export function tileViewOptions(tracker, entries = [], opts = {}) {
  const o = settle(opts)
  const own = baseTile(tracker, entries, o)
  const dress = (model) => dressTile(tracker, entries, model, o)
  const list = [{ id: '', label: startLabel(tracker, own), model: dress(own) }]
  for (const id of TILE_VIEWS) {
    if (VIEW_OF_KIND[own.kind] === id) continue
    const drawn = picture(tracker, entries, own, id, o)
    if (drawn) list.push({ id, label: LABELS[id], model: dress(drawn) })
  }
  return list
}

/** Which of the options is the one drawn now: the owner's pick where it is offered, else the first. */
export function pickedView(tracker, options) {
  const id = tileViewOf(tracker)
  return options.some((x) => x.id === id) ? id : ''
}

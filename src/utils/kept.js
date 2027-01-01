// "Kept" (pure): a tracker's per-day benchmark, whether its goal was met on a
// given day, how many goal-carrying trackers were, and the week as one row
// per tracker for the desktop ledger (spec §5 Ledger, artboard DD1).
//
// Salvaged from the legacy timeline engine (`utils/timeline.js`). One fix
// (data-map §7.1): a project's day reads its steps through
// `project.js#projectSteps` instead of `m.done`, which a linked step never
// carries, so a project whose linked goals are met now reads as kept. The
// ledger is transposed (one row per tracker), keeps the legacy per-day kept
// count (`ledgerDays`), adds the "This week" column (`weekSummary`) and says
// its cells in the spec's voice ("1h 06m", "Nothing", "Still to come tonight").
//
// A measured amount (D-24, P8.1) prints in its reader's units through the
// figures adapter (utils/figures.js); what is kept, the pace and the sums stay
// record numbers in the base unit. A free-text unit prints as it always has.
// A workout (P8.5, D-28) is a form whose rows are counted in its sport's
// nouns ("Done, 2 runs", "3 runs": utils/workout.js#countWords).

import { fromStored } from './scale.js'
import { habitTarget } from './metrics.js'
import { substrateOf, inputMethodOf, goalOf, hasActiveGoal } from '../constants/kinds.js'
import { dayBefore, dayKey, dayName, parseDayKey } from './dates.js'
import { formatFixed, formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { unitFor } from './connection.js'
import { projectSteps } from './project.js'
import { isMeasured, measuredFigure } from './figures.js'
import { measuredChange, measuredOf } from './figureHelpers.js'
import { countWords, isWorkout, sportOf } from './workout.js'
import { isReadOnly } from './limits.js'

const scaleOf = (t) => t?.value?.scale || 0

function realOf(entry, scale) {
  const v = Number(entry?.value?.value)
  return Number.isFinite(v) ? fromStored(v, scale) : null
}

function onDay(entries, key) {
  return (entries || []).filter((e) => e?.value?.date === key)
}

/**
 * The per-day benchmark a tracker's goal sets, in REAL units (seconds for
 * time): a reach target spread over its cadence (else its period) when it
 * sums, a streak's times per period, a limit's cap, a range's ceiling. null
 * without a goal, and for a total or a count in all, which builds over
 * time (D-30).
 */
export function paceFor(tracker) {
  const g = goalOf(tracker)
  if (!g || g.type == null) return null
  const substrate = substrateOf(tracker)
  const tScale = substrate === 'number' ? scaleOf(tracker) : 0
  const per = { daily: 1, weekly: 7, monthly: 30, yearly: 365 }[g.cadence?.frequency || 'daily'] || 1
  if (g.type === 'reach' && g.targetValue != null) {
    const target = fromStored(Number(g.targetValue) || 0, tScale)
    // A count (entries, rows, matches) sums, as the engine reads it
    // (goalPace.js#reachAggOf): spread over its cadence or period, and a
    // count in all ("30 notes by 31 Jan") sets no day's.
    const counted = g.basis === 'count' || substrate === 'list' || substrate === 'game'
    if (!counted && g.aggregation !== 'sum') return target
    // A total spreads over its cadence, else over its period; a total in
    // all ("3,000 push-ups", "24 books by 31 Dec") sets no day's benchmark:
    // it builds over time (D-30), so no day's figure is measured by it.
    if (g.cadence?.frequency) return target / per
    const days = { day: 1, week: 7, month: 30, year: 365 }[g.period]
    return days ? target / days : null
  }
  if (g.type === 'limit' && g.targetValue != null) return fromStored(Number(g.targetValue) || 0, tScale)
  if (g.type === 'range' && g.max != null) return fromStored(Number(g.max) || 0, tScale)
  if (g.type === 'streak') return habitTarget(tracker)
  return null
}

/**
 * Was a tracker's goal met ON one local day? null when it has no goal.
 *
 * @param {object} tracker @param {Array} entries  its entries
 * @param {string|Date} date  a day key or a Date
 * @param {Date} [now]
 * @param {{ trackers: Array, entriesByTracker: object }} [ctx]  lets a
 *   project resolve its linked steps; without it a linked step reads not done
 *   (and `project.missingLinkCtx` warns)
 */
export function keptOnDate(tracker, entries, date, now = new Date(), ctx = undefined) {
  if (!hasActiveGoal(tracker)) return null
  const substrate = substrateOf(tracker)
  const key = typeof date === 'string' ? date : dayKey(date)
  const g = goalOf(tracker)
  const pace = paceFor(tracker)
  const day = onDay(entries, key)

  if (substrate === 'project') {
    const { done, total } = projectSteps(tracker, ctx, 'kept.keptOnDate')
    return total > 0 && done === total
  }
  if (substrate === 'time') {
    const secs = day.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    if (g.type === 'limit') return secs <= (pace ?? Infinity)
    return pace ? secs >= pace : secs > 0
  }
  if (substrate === 'list' || substrate === 'dataset' || substrate === 'game') {
    const n = day.length
    if (g.type === 'limit') return n <= (pace ?? Infinity)
    return pace ? n >= pace : n > 0
  }
  const scale = scaleOf(tracker)
  const v = day.length ? realOf(day[day.length - 1], scale) : null
  if (g.type === 'limit') return (v ?? 0) <= (pace ?? Infinity)
  if (v == null) return false
  if (g.type === 'range') {
    const min = g.min != null ? fromStored(Number(g.min) || 0, scale) : -Infinity
    const max = g.max != null ? fromStored(Number(g.max) || 0, scale) : Infinity
    return v >= min && v <= max
  }
  if (inputMethodOf(tracker) === 'toggle') return v > 0
  return pace ? v >= pace : v > 0
}

/** `{ kept, total }` over the live, goal-carrying trackers on one day. */
export function keptOn(trackers, entriesByTracker, date, now = new Date()) {
  let kept = 0
  let total = 0
  const ctx = { trackers, entriesByTracker }
  for (const t of trackers || []) {
    if (isReadOnly(t)) continue
    if (!hasActiveGoal(t)) continue
    total += 1
    if (keptOnDate(t, entriesByTracker?.[t.uri] || [], date, now, ctx)) kept += 1
  }
  return { kept, total }
}

/* ---- the ledger ----------------------------------------------------------- */

const STILL_TO_COME = 'Still to come tonight'
const NOTHING = 'Nothing'
const NOT_YET = 'Not yet'
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`

function fmtFigure(n, scale = 0) {
  if (n == null || !Number.isFinite(n)) return ''
  if (scale > 0) return formatFixed(n, Math.min(scale, 3))
  return formatNum(n)
}

// A target as short as it is true: "20", not "20.0".
function fmtShort(n, scale = 0) {
  return scale > 0 && Number.isFinite(n) ? formatFixed(n, Math.min(scale, 3), { trim: true }) : fmtFigure(n, scale)
}

const withUnit = (s, unit) => `${s}${unit ? ` ${unit}` : ''}`

function ratingWordOf(tracker, real) {
  const r = tracker.value?.rating || {}
  const labels = Array.isArray(r.labels) ? r.labels : []
  const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
  return labels[Math.round(real) - min] || ''
}

/**
 * One day's cell: `mark` says what to draw ('figure' prints `figure` on the
 * tint; 'done' a check; 'not-done' a logged no; 'note' a note icon), `text`
 * is the day in words with its unit, and `sr` the hidden words an icon cell
 * carries. Empty when nothing was logged.
 */
function cellFor(tracker, list) {
  if (!list.length) return null
  const substrate = substrateOf(tracker)
  if (substrate === 'time') {
    const d = formatDurationPadded(list.reduce((n, e) => n + (Number(e.value?.value) || 0), 0))
    return { mark: 'figure', figure: d, text: d }
  }
  const n = list.length
  if (substrate === 'list') return { mark: 'note', figure: '', text: n === 1 ? 'A note' : plural(n, 'note', 'notes') }
  if (substrate === 'dataset') {
    // A workout's rows are its sport's ("Done, 2 runs").
    const rows = isWorkout(tracker) ? countWords(n, sportOf(tracker)) : plural(n, 'row', 'rows')
    return { mark: 'done', figure: '', text: n === 1 ? 'Done' : `Done, ${rows}` }
  }
  if (substrate !== 'number') return { mark: 'figure', figure: `${n}`, text: `${n} played` }
  const scale = scaleOf(tracker)
  const real = fromStored(Number(list[list.length - 1].value?.value) || 0, scale)
  const input = inputMethodOf(tracker) || 'value'
  if (input === 'toggle') return real > 0 ? { mark: 'done', figure: '', text: 'Done' } : { mark: 'not-done', figure: '', text: 'Not done' }
  const figure = fmtFigure(real, scale)
  if (input === 'rating') {
    const word = ratingWordOf(tracker, real)
    return { mark: 'figure', figure, text: `${word ? `${word} · ` : ''}${figure}` }
  }
  // A measured amount: the figure on the tint in its reader's units ("8.76"), its words with the unit.
  const m = measuredFigure(tracker, real)
  if (m != null) return { mark: 'figure', figure: measuredFigure(tracker, real, { bare: true }), text: m }
  return { mark: 'figure', figure, text: withUnit(figure, unitFor(tracker, real)) }
}

// The day keys of a `{ start, end }` window, oldest first.
function windowKeys(window) {
  const keys = []
  if (!window?.start || !window?.end) return keys
  for (let d = new Date(window.start); d < window.end; d.setDate(d.getDate() + 1)) keys.push(dayKey(d))
  return keys
}

// The current run of kept days ending today (or yesterday while today is
// still open), as the goal engine counts a daily streak but from `now`.
function dailyRun(tracker, entries, now, ctx) {
  // The entries by their day, gone through once: a day's answer reads its own
  // entries and no others, and a run asks about every day it has lasted.
  const byDate = new Map()
  for (const e of entries || []) {
    const date = e?.value?.date
    if (byDate.has(date)) byDate.get(date).push(e)
    else byDate.set(date, [e])
  }
  const kept = (d) => keptOnDate(tracker, byDate.get(dayKey(d)) || [], dayKey(d), now, ctx)
  let d = new Date(now)
  if (!kept(d)) d = dayBefore(d)
  const first = [...byDate.keys()].reduce((m, date) => (date && date < m ? date : m), dayKey(d))
  let n = 0
  while (dayKey(d) >= first && kept(d)) {
    n += 1
    d = dayBefore(d)
  }
  return n
}

/**
 * A tracker's "This week" figure: what its row adds up to over the window's
 * days up to today, in the spec's voice (artboard DD1). '' when there is
 * nothing to say.
 *
 *   a daily streak goal            "5-day streak"
 *   a weekly sum (number or time)  "14.1 of 20 km", "2h 06m of 3h"
 *   a daily target                 "4 days at 8", "No days at 30m"
 *   a dataset row count per week   "2 of 3"
 *   a rating                       "Average 3.3"
 *   a measurement, no goal         "−0.4 kg" (first to last), "71.2 kg", "No change"
 *   an amount or a time, no goal   the total: "21 glasses", "4h 31m"
 *   a list                         "2 notes", "No notes"
 *   a dataset, no count goal       "2 sessions"
 *   a workout, no count goal       "3 runs" (its rows, in its sport's nouns)
 *   a game                         "3 played · 1 won"
 *   a project                      "2 of 4 steps" (linked steps from `ctx`)
 *   any other goal                 "4 of 6 days"
 *
 * @param {object} tracker @param {Array} entries  its entries
 * @param {{ window: { start: Date, end: Date }, now?: Date, ctx?: object }} opts
 */
export function weekSummary(tracker, entries, { window, now = new Date(), ctx } = {}) {
  if (!tracker) return ''
  const todayKey = dayKey(now)
  const keys = windowKeys(window).filter((k) => k <= todayKey)
  const inWin = new Set(keys)
  const within = (entries || []).filter((e) => inWin.has(e?.value?.date))
  const substrate = substrateOf(tracker)
  const g = hasActiveGoal(tracker) ? goalOf(tracker) : null
  const freq = g?.cadence?.frequency || 'daily'
  const keptDays = () => keys.filter((k) => keptOnDate(tracker, entries, k, now, ctx)).length

  if (substrate === 'project') {
    const { done, total } = projectSteps(tracker, ctx, 'kept.weekSummary')
    return total ? `${done} of ${total} steps` : ''
  }
  if (g?.type === 'streak' && freq === 'daily') {
    const n = dailyRun(tracker, entries, now, ctx)
    if (n > 0) return `${n}-day streak`
  }
  if (substrate === 'list') return within.length ? plural(within.length, 'note', 'notes') : 'No notes'
  if (substrate === 'game') {
    const won = within.filter((e) => e.value?.result === 'win').length
    return within.length ? `${within.length} played · ${won} won` : ''
  }
  if (substrate === 'dataset') {
    if (g?.type === 'reach' && g.basis === 'count' && freq === 'weekly' && g.targetValue != null) {
      return `${within.length} of ${fmtShort(Number(g.targetValue) || 0)}`
    }
    // A workout counts its rows in its sport's nouns ("3 runs"), as its row does.
    if (isWorkout(tracker)) return within.length ? countWords(within.length, sportOf(tracker)) : ''
    const sessions = new Set(within.map((e) => e.value?.date)).size
    return sessions ? plural(sessions, 'session', 'sessions') : ''
  }

  const isTime = substrate === 'time'
  const scale = isTime ? 0 : scaleOf(tracker)
  const input = isTime ? 'clock' : inputMethodOf(tracker) || 'value'
  const values = within.map((e) => realOf(e, scale)).filter((v) => v != null)
  // A measured amount reads in its reader's units; the sums stay record numbers.
  const measured = !isTime && isMeasured(tracker)
  const fmt = (n) => (isTime ? formatDurationPadded(n) : measured ? measuredFigure(tracker, n, { trim: true }) : withUnit(fmtShort(n, scale), unitFor(tracker, n)))
  const sum = values.reduce((a, b) => a + b, 0)

  if (input === 'rating') {
    if (!values.length) return ''
    return `Average ${fmtShort(Math.round((sum / values.length) * 10) / 10, 1)}`
  }
  if (g?.type === 'reach' && g.targetValue != null && input !== 'toggle') {
    const target = fromStored(Number(g.targetValue) || 0, scale)
    if (freq === 'weekly' && g.aggregation === 'sum') {
      if (measured) return measuredOf(tracker, sum, target)
      return isTime ? `${formatDurationPadded(sum)} of ${formatDurationPadded(target)}` : withUnit(`${fmtFigure(sum, scale)} of ${fmtShort(target, scale)}`, unitFor(tracker, target))
    }
    if (freq === 'daily') {
      const n = keptDays()
      return `${n ? plural(n, 'day', 'days') : 'No days'} at ${fmt(target)}`
    }
  }
  if (g) return `${keptDays()} of ${plural(keys.length, 'day', 'days')}`
  if (input === 'toggle') {
    const done = values.filter((v) => v > 0).length
    return values.length ? `${done} of ${plural(keys.length, 'day', 'days')}` : ''
  }
  if (!values.length) return ''
  if (input === 'value' && !isTime) {
    if (measured) {
      if (values.length === 1) return measuredFigure(tracker, values[0])
      // The change its reader reads: nothing when it prints as nothing (20 g is "0.0 kg").
      const ch = measuredChange(tracker, values[0], values[values.length - 1])
      return ch.zero ? 'No change' : `${ch.sign}${ch.text}`
    }
    if (values.length === 1) return withUnit(fmtFigure(values[0], scale), unitFor(tracker, values[0]))
    const diff = Math.round((values[values.length - 1] - values[0]) * 10 ** scale) / 10 ** scale
    if (diff === 0) return 'No change'
    return withUnit(`${diff > 0 ? '+' : '−'}${fmtFigure(Math.abs(diff), scale)}`, unitFor(tracker, Math.abs(diff)))
  }
  if (measured) return measuredFigure(tracker, sum)
  return isTime ? formatDurationPadded(sum) : withUnit(fmtFigure(sum, scale), unitFor(tracker, sum))
}

/**
 * The ledger's day columns with the legacy per-day kept count: how many of
 * the live, goal-carrying trackers met their goal that day ("2 of 6"), "so
 * far" on today ("2 so far"), nothing on a day to come.
 *
 * @returns {Array<{ key, label, today, future, kept, total, text }>}
 */
export function ledgerDays(trackers, entriesByTracker, { window, now = new Date() } = {}) {
  const todayKey = dayKey(now)
  return windowKeys(window).map((key) => {
    const today = key === todayKey
    const future = key > todayKey
    const { kept, total } = future ? { kept: 0, total: 0 } : keptOn(trackers, entriesByTracker, key, now)
    return {
      key,
      label: dayName(parseDayKey(key)),
      today,
      future,
      kept,
      total,
      text: total ? (today ? `${kept} so far` : `${kept} of ${total}`) : '',
    }
  })
}

/**
 * The ledger as ONE ROW PER TRACKER, a cell per day of the window (the legacy
 * engine drew one row per day; this is that table transposed), plus the row's
 * "This week" figure (`week`, see `weekSummary`). The per-day kept count is
 * `ledgerDays`.
 *
 * A cell holds the day as it stands: `mark` ('figure' | 'done' | 'not-done'
 * | 'note' | 'nothing' | 'pending' | 'future'), the `figure` it prints on the
 * tint (no unit, "8.0", "1h 06m"), its words with the unit (`text`), the
 * hidden words a cell without a visible figure carries (`sr`: "Done",
 * "Nothing", "Still to come tonight", ", so far" after today's figure), and
 * the whole cell as one label (`aria`: "Wed 16, Run: Nothing"). `blank` marks
 * today with nothing logged yet, `future` a day still to come.
 *
 * @param {Array} trackers  the rows, in order
 * @param {object} entriesByTracker
 * @param {{ window: { start: Date, end: Date }, now?: Date, ctx?: object }} opts
 *   `window` is any `{ start, end }` span (e.g. `dates.weekWindow`); `ctx`
 *   (`{ trackers, entriesByTracker }`, default these rows) resolves a
 *   project's linked steps
 * @returns {Array<{ id, trackerUri, name, label, week, cells: Array<{ id, date, mark, figure, text, sr, blank, future, today, aria }> }>}
 */
export function ledgerRows(trackers, entriesByTracker, { window, now = new Date(), ctx } = {}) {
  if (!window) return []
  const todayKey = dayKey(now)
  const days = windowKeys(window)
  const links = ctx || { trackers: trackers || [], entriesByTracker: entriesByTracker || {} }
  return (trackers || []).map((t) => {
    const name = t.value?.name || 'Untitled'
    const entries = entriesByTracker?.[t.uri] || []
    const cells = days.map((key) => {
      const future = key > todayKey
      const today = key === todayKey
      const c = future ? null : cellFor(t, onDay(entries, key))
      const mark = c ? c.mark : future ? 'future' : today ? 'pending' : 'nothing'
      const text = c ? c.text : ''
      const sr = c ? (c.mark === 'figure' ? (today ? ', so far' : '') : c.text) : future ? '' : today ? STILL_TO_COME : NOTHING
      const said = text || (future ? NOT_YET : today ? STILL_TO_COME : NOTHING)
      return {
        id: `${t.uri}:${key}`,
        date: key,
        mark,
        figure: c ? c.figure : '',
        text,
        sr,
        blank: !text && today,
        future,
        today,
        aria: `${dayName(parseDayKey(key))}, ${name}: ${said}${c?.mark === 'figure' && today ? ', so far' : ''}`,
      }
    })
    const week = weekSummary(t, entries, { window, now, ctx: links })
    return { id: t.uri, trackerUri: t.uri, name, label: t.value?.color || null, week, cells }
  })
}

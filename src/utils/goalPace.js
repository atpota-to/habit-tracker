// Pace toward a goal (D-30, P9.2): a reach goal that builds over time, its
// date to reach it by (`deadline`), its checkpoints, and where you stand on
// the line from its start to that date. Pure and derived, never stored: the
// same tracker and entries give the same plan on any device, offline, as
// utils/goals.js#deriveGoalStatus does (whose `current` and `target` this
// reads, so the two never disagree).
//
//   - A goal that builds over time is a reach whose figure no period resets:
//     a total with no period ("in all"), a count of entries, rows or
//     matches, or a latest reading that is not a per-day benchmark. A mean,
//     a total or a count over a day, week or month, and a workout's moving
//     time take neither a date nor checkpoints (`buildsOverTime`).
//   - The plan runs from the goal's `startDate` (else the tracker's
//     `createdAt`) to the date, from the figure the goal stood at on its
//     start day (`baseline`: the total before it, none when the goal counts
//     from its start; the last reading on or before it, or `startValue`
//     when the goal names one), bent through each checkpoint dated between
//     the two, never turning back. With no date, a checkpoint's date ends
//     the line: the pace runs to the last dated checkpoint, so "10 by
//     March" paces before the goal's own date is known.
//   - Days are LOCAL day keys; a goal's stored dates are day stamps (noon
//     UTC, dates.js#dayStamp), read by their date part. A dated point is
//     reached by the END of its day; today is compared at its START, so the
//     day the goal starts reads on pace.
//   - A count compares whole numbers (the line's figure rounded toward the
//     start), anything else within a thousandth of the plan's span.
//
// The words take the reader's figure formatter (`fig(real, { places })`:
// "3 books", "2.4 km"; `fig.amount(real)` the number it prints, in the
// reader's unit, so a rate's period is picked by what the reader reads),
// built where the tracker's nouns live (trackerPage.js#goalFigureWords; a
// challenge's in challengeView.js), so this file imports no page code.

import { goalOf, substrateOf } from '../constants/kinds.js'
import { countFromDay, deriveGoalStatus, goalSeriesDays } from './goals.js'
import { dayKey, dayStamp, parseDayKey, stampDay } from './dates.js'
import { dateInWords } from './format.js'
import { fromStored } from './scale.js'
import { goalFigureOpts } from './figureHelpers.js'
import { isMovingField } from './workout.js'

/** The most checkpoints a goal holds (the lexicon's `maxLength`). */
export const MAX_CHECKPOINTS = 12

const MS_DAY = 86400000

// A day key that names no day ('junk', '2026-13-45') has no place on a line.
const readable = (day) => !Number.isNaN(parseDayKey(day).getTime())

/** Whole days from day key `a` to day key `b` (negative when b is earlier). */
export function daysFrom(a, b) {
  return Math.round((parseDayKey(b) - parseDayKey(a)) / MS_DAY)
}

/** The day key `n` days after day key `day`. */
export function addDays(day, n) {
  const d = parseDayKey(day)
  d.setDate(d.getDate() + n)
  return dayKey(d)
}

/**
 * How a reach goal adds up, as the goal engine reads it (goals.js#deriveReach):
 * a count (basis count, a journal's, a game's) sums; else its aggregation,
 * latest when there is none.
 */
export function reachAggOf(tracker, goal = goalOf(tracker)) {
  const sub = substrateOf(tracker)
  if (goal?.basis === 'count' || sub === 'list' || sub === 'game') return 'sum'
  return goal?.aggregation || 'latest'
}

/**
 * Is the goal's figure a whole number: a count (entries, rows, matches), or
 * an amount or a column stored at scale 0 that measures nothing ("books",
 * "reps"), whose every logged figure is whole? A total worked out from
 * columns never is; nor is a time tracker's (seconds, read as a duration).
 */
export function countsWhole(tracker, goal = goalOf(tracker)) {
  const sub = substrateOf(tracker)
  if (goal?.basis === 'count' || sub === 'list' || sub === 'game') return true
  if (sub === 'time') return false
  if (goalFigureOpts(tracker, goal)) return false
  const v = tracker?.value || {}
  if (sub === 'number') return !(Number(v.scale) > 0)
  if (sub === 'dataset' && goal?.basis === 'field') {
    const f = (v.fields || []).find((x) => x && x.key === goal.key)
    return !!f && !(Number(f.scale) > 0)
  }
  return false
}

/**
 * Is a reach goal's latest reading a per-day benchmark ("8 glasses a day":
 * a daily cadence, a day period, or a counter's, the day's own count),
 * which starts again each day? Coming down, a reading is never per day.
 */
export function readsPerDay(tracker, goal = goalOf(tracker)) {
  if (!goal || (goal.aggregation || 'latest') !== 'latest' || goal.direction === 'decrease') return false
  return goal.cadence?.frequency === 'daily' || goal.period === 'day' || tracker?.value?.inputMethod === 'counter'
}

/**
 * Does this goal build over time (D-30 §1), so it may take a date and
 * checkpoints? A reach (never a project's) whose figure no period resets:
 * a total in all (a time tracker's hours too), a count, a latest reading
 * that isn't a per-day benchmark.
 */
export function buildsOverTime(tracker, goal = goalOf(tracker)) {
  // A workout's moving time is typed in hours and minutes and stored in
  // seconds as a column; its pace would read in seconds, so it takes neither.
  if (goal?.basis === 'field' && isMovingField(tracker, (tracker?.value?.fields || []).find((f) => f?.key === goal.key))) return false
  return isReachedOnce(tracker, goal)
}

/**
 * Is a goal reached once and for good, rather than kept each day or week? Every
 * one that builds over time, and a workout's moving time (utils/reached.js).
 */
export function isReachedOnce(tracker, goal = goalOf(tracker)) {
  if (!tracker || !goal || goal.type !== 'reach') return false
  if (substrateOf(tracker) === 'project') return false
  const agg = reachAggOf(tracker, goal)
  if (agg === 'mean') return false
  if (agg === 'latest') return !readsPerDay(tracker, goal)
  // A sum or a count over a period starts again each period.
  return goal.scope !== 'current'
}

/** The goal figures stored on its own keys (the checkpoints hold theirs). */
export const GOAL_FIGURE_KEYS = ['targetValue', 'min', 'max', 'startValue']

/**
 * The goal with every stored figure (target, bounds, start and each
 * checkpoint's) re-written by `fn(stored)`; one `fn` answers null or not a
 * number for leaves as it is. The same goal when nothing moves, so whatever
 * moves a goal's figures (a measure dropped, a scale changed) moves its
 * checkpoints with them.
 */
export function mapGoalFigures(goal, fn) {
  if (!goal || typeof fn !== 'function') return goal
  let out = goal
  const put = (k, v) => {
    if (out === goal) out = { ...goal }
    out[k] = v
  }
  for (const k of GOAL_FIGURE_KEYS) {
    if (goal[k] == null || !Number.isFinite(Number(goal[k]))) continue
    const next = fn(Number(goal[k]))
    if (next == null || !Number.isFinite(next) || next === Number(goal[k])) continue
    put(k, next)
  }
  if (Array.isArray(goal.checkpoints) && goal.checkpoints.length) {
    let moved = false
    const cps = goal.checkpoints.map((c) => {
      if (!c || !Number.isFinite(Number(c.value))) return c
      const next = fn(Number(c.value))
      if (next == null || !Number.isFinite(next) || next === Number(c.value)) return c
      moved = true
      return { ...c, value: next }
    })
    if (moved) put('checkpoints', cps)
  }
  return out
}

/** The goal's checkpoints as stored (an array, possibly empty). */
export function checkpointsOf(goal) {
  return Array.isArray(goal?.checkpoints) ? goal.checkpoints.filter((c) => c && Number.isFinite(Number(c.value))) : []
}

/**
 * What is wrong with each of a goal's checkpoints, in the order given
 * (`[{ value: number|null, date: dayKey|'' }]`): 'past' (at or past the
 * target: it has to come on the way), 'late' (dated after the goal's date),
 * 'early' (dated before the plan's start: it would shape nothing), 'order'
 * (not past one dated before it: the line would turn back), or ''. `prior`
 * is, for an 'order', the figure it has to pass.
 *
 * @returns {Array<{ issue: ''|'past'|'late'|'early'|'order', prior?: number }>}
 */
export function checkpointIssuesFor(list, { target, down = false, deadline = '', startDay = '' } = {}) {
  const t = Number(target)
  const rows = (list || []).map((c) => ({ v: c?.value == null || c.value === '' ? NaN : Number(c.value), date: c?.date || '' }))
  return rows.map((c, i) => {
    if (!Number.isFinite(c.v)) return { issue: '' }
    if (Number.isFinite(t) && (down ? c.v <= t : c.v >= t)) return { issue: 'past' }
    if (!c.date) return { issue: '' }
    if (deadline && c.date > deadline) return { issue: 'late' }
    if (startDay && c.date < startDay) return { issue: 'early' }
    // Every checkpoint dated before this one has to come before it on the way.
    let prior = null
    rows.forEach((o, j) => {
      if (j === i || !o.date || o.date >= c.date || !Number.isFinite(o.v)) return
      if (prior == null || (down ? o.v < prior : o.v > prior)) prior = o.v
    })
    if (prior != null && (down ? c.v >= prior : c.v <= prior)) return { issue: 'order', prior }
    return { issue: '' }
  })
}

/**
 * What is wrong with a stored goal's checkpoints, as Save says it ('' when
 * nothing is): the first of `checkpointIssuesFor`'s issues. `startDay` is
 * the plan's start when the caller knows it better than the goal does.
 */
export function checkpointProblem(goal, { startDay } = {}) {
  if (!goal || goal.type !== 'reach') return ''
  const list = checkpointsOf(goal).map((c) => ({ value: Number(c.value), date: stampDay(c.date) }))
  const found = checkpointIssuesFor(list, {
    target: goal.targetValue,
    down: goal.basis !== 'count' && goal.direction === 'decrease',
    deadline: stampDay(goal.deadline),
    startDay: startDay ?? stampDay(goal.startDate),
  }).find((x) => x.issue)
  return found ? found.issue : ''
}

/** How many of a stored goal's checkpoints are marked (Save's blocker counts them). */
export function checkpointProblemCount(goal, { startDay } = {}) {
  if (!goal || goal.type !== 'reach') return 0
  const list = checkpointsOf(goal).map((c) => ({ value: Number(c.value), date: stampDay(c.date) }))
  return checkpointIssuesFor(list, {
    target: goal.targetValue,
    down: goal.basis !== 'count' && goal.direction === 'decrease',
    deadline: stampDay(goal.deadline),
    startDay: startDay ?? stampDay(goal.startDate),
  }).filter((x) => x.issue).length
}

/** Does the tracker's goal carry a plan: a date or checkpoints on a goal that builds? */
export function hasPlan(tracker, goal = goalOf(tracker)) {
  if (!buildsOverTime(tracker, goal)) return false
  return !!stampDay(goal.deadline) || checkpointsOf(goal).length > 0
}

/**
 * The plan's start day: the goal's `startDate`, else the tracker's
 * `createdAt`, else the first day logged, else today (never after today).
 */
export function planStartDay(tracker, days = [], now = new Date()) {
  const today = dayKey(now)
  const g = goalOf(tracker) || {}
  const day = stampDay(g.startDate) || stampDay(tracker?.value?.createdAt) || days[0]?.date || today
  return day > today ? today : day
}

/**
 * Checkpoints in the order they come on the way (smallest first; largest
 * first for a goal coming down), then by date, as a save stores them.
 */
export function orderCheckpoints(list, direction = 'increase') {
  const down = direction === 'decrease'
  return [...(list || [])].sort((a, b) => {
    const d = (Number(a.value) - Number(b.value)) * (down ? -1 : 1)
    if (d) return d
    return String(a.date || '9999').localeCompare(String(b.date || '9999'))
  })
}

/**
 * Where the line stands `t` days after the start (piecewise linear through
 * `points`, each `{ x, y }` in days from the start's beginning, ascending).
 * Before the first point it is the first; past the last, the last.
 */
export function lineAt(points, t) {
  if (!points.length) return null
  if (t <= points[0].x) return points[0].y
  for (let i = 1; i < points.length; i++) {
    const a = points[i - 1]
    const b = points[i]
    if (t <= b.x) return b.x === a.x ? b.y : a.y + ((b.y - a.y) * (t - a.x)) / (b.x - a.x)
  }
  return points[points.length - 1].y
}

/**
 * The pace along a line (shared by a tracker's goal and a challenge): where
 * the line stands at the start of day `t` (days since the start), whether
 * `current` is at or past it, and the projection and what is left. `today`
 * (a day key, day `t`) dates the projection's `reachDay`.
 *
 * @param {{ points: Array<{x,y}>, t: number, current: number, baseline: number,
 *   target: number, direction?: 'increase'|'decrease', whole?: boolean, today?: string }} p
 *   `points` end at `{ x: span, y: target }`, span = the plan's days
 * @returns {{ state: 'on'|'behind', expected, shown, behindBy, remaining,
 *   daysLeft, elapsed, span, projected: number|null, reachDay: string|null }}
 *   `shown` is the figure the comparison used (a count's whole one), for a
 *   mark that agrees with the words; `projected` the figure at the end at
 *   the rate since the start, `reachDay` the day that rate reaches the
 *   target when it does by the end (both once a tenth of the plan, 3 to 14
 *   days, has gone)
 */
export function paceAlong({ points, t, current, baseline, target, direction = 'increase', whole = false, today = null }) {
  const down = direction === 'decrease'
  const span = points[points.length - 1].x
  const raw = lineAt(points, t)
  // A count compares whole numbers, the line's figure rounded toward the start.
  const expected = whole ? (down ? Math.ceil(raw - 1e-9) : Math.floor(raw + 1e-9)) : raw
  const tol = whole ? 0 : Math.max(1e-9, Math.abs(target - baseline) * 0.001)
  const ahead = down ? expected - current : current - expected
  const elapsed = Math.min(span, Math.max(1, t + 1))
  const daysLeft = Math.max(1, span - t)
  const remaining = Math.max(0, down ? current - target : target - current)
  // At this rate: the rate since the start carried on, once a tenth of the
  // plan (3 to 14 days) has gone; never before. Never below nothing.
  const minDays = Math.min(14, Math.max(3, Math.round(span / 10)))
  let projected = null
  let reachDay = null
  if (elapsed >= minDays && span > elapsed) {
    const rate = (current - baseline) / elapsed
    projected = Math.max(0, current + rate * (span - elapsed))
    if (whole) projected = down ? Math.ceil(projected - 1e-9) : Math.floor(projected + 1e-9)
    const toward = down ? -rate : rate
    if (toward > 0 && remaining > 0) {
      const need = Math.ceil(remaining / toward - 1e-9)
      if (need <= span - elapsed && today) reachDay = addDays(today, need)
    }
  }
  return {
    state: ahead >= -tol ? 'on' : 'behind',
    expected: raw,
    shown: expected,
    behindBy: ahead >= -tol ? 0 : whole ? Math.round(-ahead) : -ahead,
    remaining,
    daysLeft,
    elapsed,
    span,
    projected,
    reachDay,
  }
}

// The goal's figure as of the END of each day: a running total, or the
// latest reading. `days` are `{ date, value }` (REAL), ascending.
function figureAsOf(days, agg) {
  return (day) => {
    let out = null
    for (const d of days) {
      if (d.date > day) break
      out = agg === 'sum' ? (out || 0) + d.value : d.value
    }
    return agg === 'sum' ? out || 0 : out
  }
}

// The first day from `from` on where the figure is at or past `value`.
function firstAt(days, agg, value, down, from) {
  let run = 0
  let fig = null
  for (const d of days) {
    if (agg === 'sum') run += d.value
    fig = agg === 'sum' ? run : d.value
    if (from && d.date < from) continue
    if (down ? fig <= value : fig >= value) return d.date
  }
  return null
}

// The day the figure last came to the target and has stayed there since.
export function reachedSince(days, agg, value, down) {
  let run = 0
  let since = null
  for (const d of days) {
    if (agg === 'sum') run += d.value
    const fig = agg === 'sum' ? run : d.value
    const at = down ? fig <= value : fig >= value
    if (at && since == null) since = d.date
    else if (!at) since = null
  }
  return since
}

/**
 * A tracker's goal plan (D-30), or null when its goal takes none (no date
 * and no checkpoints, or a goal that doesn't build) or its entries aren't
 * loaded (`entries` null) or can't be read (a column gone).
 *
 * The line ends at the goal's date (its `end.value` the target), or with no
 * date at the last dated checkpoint inside the plan (`end.checkpoint`);
 * `pace` is null once that point is reached or gone by (a checkpoint's own
 * row says how it went), and while a reading goal has no reading at all
 * (`noReading`: nothing to measure the pace or a checkpoint by).
 *
 * @returns {null | {
 *   agg: 'sum'|'latest', whole: boolean, direction: 'increase'|'decrease',
 *   current: number|null, target: number, met: boolean, noReading: boolean,
 *   startDay: string, originDay: string|null, baseline: number|null,
 *   countFrom: string|null, deadlineDay: string|null, reachedOn: string|null,
 *   end: null | { day: string, value: number, checkpoint: object|null },
 *   pace: null | { state: 'on'|'behind'|'past'|'met', ... },
 *   points: Array<{x,y}>, t: number,
 *   checkpoints: Array<{ value, date, name, state: 'reached'|'missed'|'next'|'later', reachedOn, toGo, short }>
 * }}
 */
export function goalPlan(tracker, entries, { now = new Date() } = {}) {
  const goal = goalOf(tracker)
  if (!hasPlan(tracker, goal) || entries == null) return null
  const status = deriveGoalStatus(tracker, entries, { now })
  if (!status || status.indeterminate || status.type !== 'reach') return null
  const series = goalSeriesDays(tracker, entries, goal)
  if (!series) return null
  const { agg, days, targetScale } = series
  const whole = countsWhole(tracker, goal)
  const direction = status.direction === 'decrease' ? 'decrease' : 'increase'
  const down = direction === 'decrease'
  const today = dayKey(now)
  const countFrom = countFromDay(goal, agg, tracker) || null
  const startDay = countFrom && countFrom <= today ? countFrom : planStartDay(tracker, days, now)
  const deadlineDay = stampDay(goal.deadline) || null
  const asOf = figureAsOf(days, agg)
  const hasStartValue = goal.startValue != null && Number.isFinite(Number(goal.startValue))
  // A reading goal with no reading yet stands nowhere: no pace, no checkpoint met.
  const noReading = agg === 'latest' && !days.length && !hasStartValue
  const current = noReading ? null : Number(status.current) || 0
  const target = Number(status.target) || 0
  const met = !noReading && !!status.met

  // Where the plan starts: the figure on the start day's eve (a total; none
  // when it counts from that day), or the reading the goal starts from.
  let baseline = null
  let originDay = startDay
  if (agg === 'sum') baseline = countFrom ? 0 : asOf(addDays(startDay, -1))
  else if (hasStartValue) baseline = fromStored(Number(goal.startValue), targetScale)
  else {
    const before = asOf(startDay)
    if (before != null) baseline = before
    else {
      const first = days.find((d) => d.date > startDay)
      if (first) {
        baseline = first.value
        originDay = first.date
      }
    }
  }
  if (baseline == null) originDay = null

  const reachedOn = met ? reachedSince(agg === 'sum' ? days : days.filter((d) => !originDay || d.date >= originDay), agg, target, down) : null

  // The checkpoints: real figures, short of the target, in their order.
  const short = (v) => (down ? v > target : v < target)
  const cps = orderCheckpoints(checkpointsOf(goal), direction)
    .map((c) => ({ value: fromStored(Number(c.value), targetScale), date: stampDay(c.date) || null, name: String(c.name || '').trim() }))
    .filter((c) => short(c.value))
  // A checkpoint dated before the plan began shapes nothing and can't have
  // been missed (a copy's, a plan started again): it reads as undated.
  const inPlan = (c) => !!c.date && !!originDay && c.date >= originDay

  // The end of the line: the goal's date, else the last dated checkpoint.
  let end = null
  if (deadlineDay && originDay && deadlineDay >= originDay) end = { day: deadlineDay, value: target, checkpoint: null }
  else if (!deadlineDay) {
    const last = cps.filter(inPlan).sort((a, b) => a.date.localeCompare(b.date) || (down ? b.value - a.value : a.value - b.value)).pop()
    if (last) end = { day: last.date, value: last.value, checkpoint: last }
  }

  // The line: the start, each checkpoint dated inside the plan (never
  // turning back: a running best from the start, the stricter of two on one
  // day), the end.
  let points = []
  let t = 0
  // A day that can't be read draws no line, and nothing is told of its pace.
  const broken = !!end && !!originDay && ![originDay, end.day, today].every(readable)
  if (end && originDay && !broken) {
    const x = (day) => daysFrom(originDay, day) + 1
    points = [{ x: 0, y: baseline }]
    let best = baseline
    const better = (a, b) => (down ? Math.min(a, b) : Math.max(a, b))
    const inside = cps.filter((c) => inPlan(c) && c.date < end.day && c !== end.checkpoint).sort((a, b) => a.date.localeCompare(b.date))
    for (const c of inside) {
      const px = x(c.date)
      // A checkpoint gone by short of its figure bends the line through
      // where the goal stood that day, so the pace from then on is judged
      // from there, not still behind by what that checkpoint missed.
      const then = c.date < today ? asOf(c.date) : null
      const y = then != null && (down ? then > c.value : then < c.value) ? then : c.value
      best = better(best, y)
      const last = points[points.length - 1]
      if (px > last.x) points.push({ x: px, y: best })
      else last.y = better(last.y, best)
    }
    points.push({ x: x(end.day), y: better(best, end.value) })
    t = daysFrom(originDay, today)
  }

  let pace = null
  if (end && !noReading && !broken) {
    const endReached = end.checkpoint ? (down ? current <= end.value : current >= end.value) : met
    if (end.checkpoint && (met || endReached || today > end.day)) pace = null
    else if (met) pace = { state: 'met' }
    else if (today > end.day) pace = { state: 'past', short: Math.max(0, down ? current - target : target - current) }
    else if (points.length >= 2) pace = paceAlong({ points, t, current, baseline, target: end.value, direction, whole, today })
  }

  let nextGiven = false
  const checkpoints = cps.map((c) => {
    const out = { ...c, state: 'later', reachedOn: null, toGo: null, short: null }
    if (noReading) return out
    let reached = firstAt(days, agg, c.value, down, agg === 'latest' ? originDay : null)
    // A reading already at or past it when the plan began: reached then.
    if (!reached && agg === 'latest' && baseline != null && (down ? baseline <= c.value : baseline >= c.value)) reached = originDay || startDay
    if (reached) return { ...out, state: 'reached', reachedOn: reached }
    if (inPlan(c) && c.date < today) {
      const then = asOf(c.date)
      return { ...out, state: 'missed', short: then == null ? null : Math.max(0, down ? then - c.value : c.value - then) }
    }
    if (!nextGiven) {
      nextGiven = true
      return { ...out, state: 'next', toGo: Math.max(0, down ? current - c.value : c.value - current) }
    }
    return out
  })

  return { agg, whole, direction, current, target, met, noReading, startDay, originDay, baseline, countFrom, deadlineDay, reachedOn, end, pace, points, t, checkpoints }
}

// The day key `n` calendar months after day key `day`, its day of the
// month kept where the month has it, else the month's last day.
function addMonths(day, n) {
  const d = parseDayKey(day)
  const want = d.getDate()
  const out = new Date(d.getFullYear(), d.getMonth() + n, 1)
  const last = new Date(out.getFullYear(), out.getMonth() + 1, 0).getDate()
  out.setDate(Math.min(want, last))
  return dayKey(out)
}

// How many whole months after `from` the day `day` ends (the day before
// `from` plus k months: 31 Dec is 12 months after 1 Jan), or null.
function wholeMonthsTo(from, day) {
  const span = daysFrom(from, day)
  if (span < 27) return null
  for (let k = 1; k <= 120; k++) {
    const end = addDays(addMonths(from, k), -1)
    if (end === day) return k
    if (end > day) return null
  }
  return null
}

/**
 * The goal started again (D-30: Start again, and a copy's plan): the same
 * plan, moved to begin on its new start. It begins today, or the day after
 * its date when that went by in the last month, so "24 books by 31 Dec"
 * renewed on 3 Jan runs 1 Jan to 31 Dec. Its date and each checkpoint's
 * move with it: a date a whole number of months on from the old start
 * (the year's 31 Dec, the month's last day) stays that many months on from
 * the new one; any other moves by as many days, never past the date. A
 * total or a count counts
 * from the new start when `countFrom` says so ('start'), else keeps how it
 * counted. A goal with no plan comes back as it is.
 */
export function restartedGoal(tracker, { now = new Date(), countFrom } = {}) {
  const goal = goalOf(tracker)
  if (!goal || !hasPlan(tracker, goal)) return goal
  const today = dayKey(now)
  const from = stampDay(goal.startDate) || stampDay(tracker?.value?.createdAt) || today
  const deadline = stampDay(goal.deadline)
  let start = today
  if (deadline && deadline < today) {
    const after = addDays(deadline, 1)
    if (after > from && daysFrom(after, today) <= 31) start = after
  }
  const moved = (begin) => {
    const move = (iso) => {
      const d = stampDay(iso)
      if (!d) return iso
      const months = wholeMonthsTo(from, d)
      return dayStamp(months != null ? addDays(addMonths(begin, months), -1) : addDays(d, daysFrom(from, begin)))
    }
    const out = { ...goal, startDate: dayStamp(begin) }
    if (goal.deadline) out.deadline = move(goal.deadline)
    // A checkpoint moved by days never lands after a date moved by months
    // (30 Jan in a January plan, renewed for February: 28 Feb, not 2 Mar).
    const end = stampDay(out.deadline)
    const at = (iso) => {
      const d = move(iso)
      return end && stampDay(d) > end ? out.deadline : d
    }
    if (Array.isArray(goal.checkpoints)) out.checkpoints = goal.checkpoints.map((c) => (c?.date ? { ...c, date: at(c.date) } : c))
    if (countFrom && reachAggOf(tracker, goal) === 'sum') out.countFrom = countFrom
    return out
  }
  const out = moved(start)
  // Begun on a day already gone, its date must still lie ahead: else today.
  return start !== today && out.deadline && stampDay(out.deadline) < today ? moved(today) : out
}

/**
 * The goal as Start again writes it: restartedGoal from `now`, a total or a
 * count counting from its new start (so a renewed "24 books" doesn't read
 * as met by last year's), a reading as it was.
 */
export function startAgainGoal(tracker, now = new Date()) {
  return restartedGoal(tracker, { now, countFrom: reachAggOf(tracker) === 'sum' ? 'start' : undefined })
}

/**
 * What Start again would do, in words beside it: "Started again, it would run
 * from 9 Oct to 7 Jan 2027."; '' when the goal has no plan to start again.
 */
export function startAgainWords(tracker, now = new Date()) {
  const next = startAgainGoal(tracker, now)
  if (!next || next === goalOf(tracker)) return ''
  const from = stampDay(next.startDate)
  const to = stampDay(next.deadline)
  return from && to ? `Started again, it would run from ${dayText(from, now)} to ${dayText(to, now)}.` : ''
}

/**
 * Can this plan be started again (D-30 §8)? A goal with a date that has
 * gone by, or a total or a count that is met with a date: the same plan,
 * from today. A reading met has nothing to start again.
 */
export function canStartAgain(plan) {
  if (!plan || !plan.deadlineDay) return false
  if (plan.pace?.state === 'past') return true
  return plan.agg === 'sum' && plan.met
}

/* ---- words ------------------------------------------------------------------ */

const PERIODS = [
  ['day', 1],
  ['week', 7],
  ['month', 30.4375],
]

/**
 * A day as a date for these lines: "31 Dec" in the reader's locale, with
 * its year when it isn't this one ("31 Dec 2027").
 */
export function dayText(day, now = new Date()) {
  if (!day) return ''
  const d = parseDayKey(day)
  if (Number.isNaN(d.getTime())) return ''
  const opts = { month: 'short', day: 'numeric' }
  if (d.getFullYear() !== now.getFullYear()) opts.year = 'numeric'
  return dateInWords(d, opts)
}

/** "today", "yesterday" or the date: when something was reached. */
export function whenText(day, now = new Date()) {
  const today = dayKey(now)
  if (day === today) return 'today'
  if (day === addDays(today, -1)) return 'yesterday'
  return dayText(day, now)
}

const cap = (t) => (t ? `${t[0].toUpperCase()}${t.slice(1)}` : t)

// The number a figure prints, in the reader's unit (fig.amount), else itself.
const amountOf = (fig, x) => (typeof fig?.amount === 'function' ? fig.amount(x) : x)

// The days left, as the lot's words say them: "15 days" under three weeks,
// "5 weeks" under two months, else "6 months" (the date itself is the head's).
function spanText(days) {
  if (days < 21) return `${days} days`
  if (days < 61) return `${Math.round(days / 7)} weeks`
  return `${Math.round(days / 30.44)} months`
}

/**
 * To get there: what is left over the days left, per day, week or month,
 * whichever first reads 1 or more in the reader's unit ("2.1 books a
 * month", "1.4 km a week"); a reading per week, per day in its last week
 * ("0.4 kg a week"); the lot over the time left when none does, or when
 * the figure would print as nothing ("1 book in 15 days", "0.2 kg in 7
 * weeks", "4 books in 6 months": spanText);
 * on the last day, the lot ("3 books today"). '' when nothing is left.
 */
export function rateWords(remaining, daysLeft, fig, { reading = false } = {}) {
  if (!(remaining > 0)) return ''
  if (daysLeft <= 1) return `${fig(remaining)} today`
  const per = remaining / daysLeft
  // What is left, to a tenth where its own places print it as nothing (D-54's whole kg).
  const lot = `${printsSomething(fig, remaining) ? fig(remaining) : fig(remaining, { places: 1 })} in ${spanText(daysLeft)}`
  if (reading) {
    const [word, len] = daysLeft > 7 ? PERIODS[1] : PERIODS[0]
    return Math.abs(amountOf(fig, per * len)) >= 0.05 ? `${fig(per * len, { places: 1 })} a ${word}` : lot
  }
  const first = PERIODS.filter(([, len]) => len <= daysLeft).find(([, len]) => amountOf(fig, per * len) >= 1)
  if (!first) return lot
  return `${fig(per * first[1], { places: 1 })} a ${first[0]}`
}

// Does a figure print as something other than none does ("0.0 km" is nothing)?
const printsSomething = (fig, x) => fig(x, { bare: true }) !== fig(0, { bare: true })

// Is the plan's behind enough to print (more than the figure shows as 0)?
function behindShows(plan, fig) {
  const p = plan?.pace
  if (!p || p.state !== 'behind') return false
  if (plan.whole) return p.behindBy >= 1
  return printsSomething(fig, p.behindBy)
}

/**
 * Where the pace runs to, in words: the goal's date ("31 Dec"), or with no
 * date the checkpoint that ends the line ("Halfway by 30 Jun", "12 books by
 * 30 Jun").
 */
export function endText(plan, fig, now = new Date()) {
  const e = plan?.end
  if (!e) return ''
  if (!e.checkpoint) return dayText(e.day, now)
  return `${e.checkpoint.name || fig(e.value, { trim: true })} by ${dayText(e.day, now)}`
}

/**
 * The plan's pace in a few words, lower case, for a line that names the
 * tracker and its figure elsewhere (Trackers' row, a board tile, Home, a
 * check-in's card and summary): "on pace", "3 books behind the pace",
 * "9 books to go, past 31 Dec" ("past 31 Dec" where the line already prints
 * the goal's figure, `carriesFigure`); '' when it says nothing: met, no
 * date or checkpoint ahead, no reading, and on the plan's first day, when
 * every plan is on pace.
 */
export function paceShort(plan, fig, now = new Date(), { carriesFigure = false } = {}) {
  const p = plan?.pace
  if (!p || p.state === 'met') return ''
  const end = endText(plan, fig, now)
  if (p.state === 'past') return carriesFigure ? `past ${end}` : `${fig(p.short)} ${plan.direction === 'decrease' ? 'to lose' : 'to go'}, past ${end}`
  if (plan.t < 1) return ''
  if (p.state === 'on' || !behindShows(plan, fig)) return 'on pace'
  return `${fig(p.behindBy)} behind the pace`
}

/**
 * The head's note for a number tracker with a dated goal (D-30 §3): the
 * "to go" clause it already prints (`toGo`, "17 books to go"), then the
 * pace; null when the plan says nothing the head doesn't (met, no date).
 *   "17 books to go, on pace for 31 Dec."
 *   "17 books to go, 3 books behind the pace for 31 Dec."
 *   "17 books to go, past 31 Dec." ("1.2 kg to lose, past 31 Dec." coming down)
 */
export function paceNote(plan, fig, toGo, now = new Date()) {
  const p = plan?.pace
  if (!p || p.state === 'met') return null
  const end = endText(plan, fig, now)
  if (p.state === 'past') return `${toGo}, past ${end}.`
  if (p.state === 'on' || !behindShows(plan, fig)) return `${toGo}, on pace for ${end}.`
  return `${toGo}, ${fig(p.behindBy)} behind the pace for ${end}.`
}

/**
 * The Pace section's line where the head doesn't carry the goal: "On pace
 * for 31 Dec.", "3 books behind the pace for 31 Dec.", "3 books to go,
 * past 31 Dec."; '' once met (its Reached row says so).
 */
export function paceLine(plan, fig, now = new Date()) {
  const p = plan?.pace
  if (!p || p.state === 'met') return ''
  const end = endText(plan, fig, now)
  if (p.state === 'past') return cap(`${fig(p.short)} ${plan.direction === 'decrease' ? 'to lose' : 'to go'}, past ${end}.`)
  if (p.state === 'on' || !behindShows(plan, fig)) return `On pace for ${end}.`
  return cap(`${fig(p.behindBy)} behind the pace for ${end}.`)
}

/**
 * The Pace section's rows: `[{ title, value }]`. At this rate (once there is
 * a projection, and only where it agrees with the pace's words: on pace, the
 * day the rate gets there by the end, "24 books by 2 Dec"; behind, where it
 * stands then, "20 books by 31 Dec"; never "on pace" beside a rate that
 * falls short, nor "behind" beside one that gets there), To get there
 * (while there is something left before the end), Reached (once met).
 */
export function paceRows(plan, fig, now = new Date()) {
  const p = plan?.pace
  if (!p) return []
  if (p.state === 'met') {
    if (!plan.reachedOn) return []
    const w = whenText(plan.reachedOn, now)
    if (!w) return []
    return [{ title: 'Reached', value: `${w[0].toUpperCase()}${w.slice(1)}` }]
  }
  if (p.state === 'past') return []
  const rows = []
  const behind = behindShows(plan, fig)
  if (!behind && p.reachDay) rows.push({ title: 'At this rate', value: `${fig(plan.end.value, { trim: true })} by ${dayText(p.reachDay, now)}` })
  else if (behind && !p.reachDay && p.projected != null) rows.push({ title: 'At this rate', value: `${fig(p.projected)} by ${dayText(plan.end.day, now)}` })
  const rate = rateWords(p.remaining, p.daysLeft, fig, { reading: plan.agg === 'latest' })
  if (rate) rows.push({ title: 'To get there', value: rate })
  return rows
}

/**
 * A checkpoint's row: `{ title, subtitle, value }`. Named, the name is the
 * title and its figure (and date) the subtitle; else the figure ("10 books
 * by 30 Apr"). The value is how it stands: "Reached 2 Apr", the next one's
 * "3 books to go" ("… to lose" coming down), a missed one's "Missed by 2
 * books", the rest nothing.
 */
export function checkpointRow(plan, c, fig, now = new Date()) {
  const figure = `${fig(c.value, { trim: true })}${c.date ? ` by ${dayText(c.date, now)}` : ''}`
  let value = ''
  if (c.state === 'reached') value = `Reached ${whenText(c.reachedOn, now)}`
  else if (c.state === 'missed') value = c.short == null ? 'Missed' : `Missed by ${fig(c.short)}`
  else if (c.state === 'next') value = `${fig(c.toGo)} ${plan.direction === 'decrease' ? 'to lose' : 'to go'}`
  return c.name ? { title: c.name, subtitle: figure, value } : { title: figure, subtitle: '', value }
}

/**
 * Where the pace line stands today as a share of the head's bar (0..1), for
 * its mark: the figure the words compared with (a count's whole one), so
 * the mark never stands ahead of a fill the note calls on pace; null when
 * there is no pace to mark (met, past, no date, a goal coming down, whose
 * head draws no bar).
 */
export function paceMark(plan) {
  const p = plan?.pace
  if (!p || (p.state !== 'on' && p.state !== 'behind')) return null
  if (plan.direction === 'decrease' || !(plan.target > 0)) return null
  return Math.max(0, Math.min(1, p.shown / plan.target))
}

/* ---- a challenge ------------------------------------------------------------ */

/**
 * A challenge's pace (D-30 §6) over its own days, from nothing at its start:
 * "On pace, 462 km at this rate." ("On pace." when the rate so far would
 * fall short), or "Behind the pace, 13.3 km a day gets you there." ("…
 * reaches 400 km." with `reaches`, the target in words);
 * on its last day what is left today ("On pace, 10 km today gets you
 * there."); '' when it says nothing (no target, not counting up, not
 * running, met, no reading, too early for a projection while on pace).
 *
 * @param {{ current, target, startDay, endDay, now, fig, whole?: boolean }} p
 *   `fig(real, { places })` the challenge's figure with its unit (and
 *   `fig.amount`, the number it prints); `alone` asks for the number by
 *   itself of the one figure whose words don't fit there, days done
 */
export function challengePaceWords({ current, target, startDay, endDay, now = new Date(), fig, whole = false, reaches = '' }) {
  const cur = Number(current)
  const tgt = Number(target)
  if (!Number.isFinite(cur) || !Number.isFinite(tgt) || tgt <= 0 || cur >= tgt) return ''
  if (!startDay || !endDay || endDay < startDay) return ''
  const today = dayKey(now)
  if (today < startDay || today > endDay || !readable(startDay) || !readable(endDay)) return ''
  const points = [
    { x: 0, y: 0 },
    { x: daysFrom(startDay, endDay) + 1, y: tgt },
  ]
  const p = paceAlong({ points, t: daysFrom(startDay, today), current: cur, baseline: 0, target: tgt, whole, today })
  const behind = p.state === 'behind' && (whole ? p.behindBy >= 1 : printsSomething(fig, p.behindBy))
  const there = reaches ? `reaches ${reaches}` : 'gets you there'
  // The last day: what is left today, on pace or not.
  if (p.daysLeft <= 1 && p.remaining > 0) return `${behind ? 'Behind the pace' : 'On pace'}, ${fig(p.remaining, { alone: true })} today ${there}.`
  // On pace: what the rate comes to only when it gets there (else the two
  // would disagree), and nothing before there is a rate to read.
  if (!behind) return p.projected == null ? '' : p.projected >= tgt ? `On pace, ${fig(p.projected)} at this rate.` : 'On pace.'
  const rate = rateWords(p.remaining, p.daysLeft, fig)
  return rate ? `Behind the pace, ${rate} ${there}.` : 'Behind the pace.'
}

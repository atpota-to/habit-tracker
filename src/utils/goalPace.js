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
//     start day (`baseline`: the total before it, the last reading on or
//     before it, or `startValue` when the goal names one), bent through each
//     checkpoint dated between the two. What the goal counts never changes.
//   - Days are LOCAL day keys. A dated point is reached by the END of its
//     day; today is compared at its START, so the day the goal starts reads
//     on pace, and the line stands at the target only after its last day.
//   - A count compares whole numbers (the line's figure rounded toward the
//     start), anything else within a thousandth of the plan's span.
//
// The words take the reader's figure formatter (`fig(real, { places })`:
// "3 books", "2.4 km"), built where the tracker's nouns live
// (trackerPage.js#goalFigureWords; a challenge's in challengeView.js), so
// this file imports no page code.

import { goalOf, substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus, goalSeriesDays } from './goals.js'
import { dayKey, isoToDate, parseDayKey } from './dates.js'
import { fromStored } from './scale.js'
import { goalFigureOpts } from './figureHelpers.js'
import { isMovingField } from './workout.js'

/** The most checkpoints a goal holds (the lexicon's `maxLength`). */
export const MAX_CHECKPOINTS = 12

const MS_DAY = 86400000

/** Whole days from day key `a` to day key `b` (negative when b is earlier). */
export function daysFrom(a, b) {
  return Math.round((parseDayKey(b) - parseDayKey(a)) / MS_DAY)
}

/** The day key `n` days after day key `day`. */
function addDays(day, n) {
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
 * columns never is.
 */
export function countsWhole(tracker, goal = goalOf(tracker)) {
  const sub = substrateOf(tracker)
  if (goal?.basis === 'count' || sub === 'list' || sub === 'game') return true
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
 * Does this goal build over time (D-30 §1), so it may take a date and
 * checkpoints? A reach (never a project's) whose figure no period resets.
 */
export function buildsOverTime(tracker, goal = goalOf(tracker)) {
  if (!tracker || !goal || goal.type !== 'reach') return false
  if (substrateOf(tracker) === 'project') return false
  // A workout's moving time is typed in hours and minutes and stored in
  // seconds; its pace would read in seconds, so it takes neither.
  if (goal.basis === 'field' && isMovingField(tracker, (tracker?.value?.fields || []).find((f) => f?.key === goal.key))) return false
  const agg = reachAggOf(tracker, goal)
  if (agg === 'mean') return false
  if (agg === 'latest') {
    // A per-day benchmark ("8 glasses a day") reads today, every day, as a
    // counter's reading always is (it starts again each day).
    const perDay = goal.cadence?.frequency === 'daily' || goal.period === 'day' || tracker.value?.inputMethod === 'counter'
    return !(perDay && goal.direction !== 'decrease')
  }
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
 * What is wrong with a stored goal's checkpoints, as Save says it ('' when
 * nothing is): one at or past the target ('past'), or dated after the
 * goal's date ('late'). A checkpoint has to come on the way.
 */
export function checkpointProblem(goal) {
  if (!goal || goal.type !== 'reach') return ''
  const down = goal.basis !== 'count' && goal.direction === 'decrease'
  const target = Number(goal.targetValue)
  const deadline = isoToDate(goal.deadline)
  for (const c of checkpointsOf(goal)) {
    const v = Number(c.value)
    if (Number.isFinite(target) && (down ? v <= target : v >= target)) return 'past'
    const day = isoToDate(c.date)
    if (deadline && day && day > deadline) return 'late'
  }
  return ''
}

/** Does the tracker's goal carry a plan: a date or checkpoints on a goal that builds? */
export function hasPlan(tracker, goal = goalOf(tracker)) {
  if (!buildsOverTime(tracker, goal)) return false
  return !!isoToDate(goal.deadline) || checkpointsOf(goal).length > 0
}

/**
 * The plan's start day: the goal's `startDate`, else the tracker's
 * `createdAt`, else the first day logged, else today (never after today).
 */
export function planStartDay(tracker, days = [], now = new Date()) {
  const today = dayKey(now)
  const g = goalOf(tracker) || {}
  const day = isoToDate(g.startDate) || isoToDate(tracker?.value?.createdAt) || days[0]?.date || today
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
 * `current` is at or past it, and the projection and what is left.
 *
 * @param {{ points: Array<{x,y}>, t: number, current: number, baseline: number,
 *   target: number, direction?: 'increase'|'decrease', whole?: boolean }} p
 *   `points` end at `{ x: span, y: target }`, span = the plan's days
 * @returns {{ state: 'on'|'behind', expected, behindBy, remaining, daysLeft,
 *   elapsed, span, projected: number|null }}
 */
export function paceAlong({ points, t, current, baseline, target, direction = 'increase', whole = false }) {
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
  // At this rate: the rate since the start carried to the date, once a
  // tenth of the plan (3 to 14 days) has gone; never before.
  const minDays = Math.min(14, Math.max(3, Math.round(span / 10)))
  let projected = null
  if (elapsed >= minDays && span > elapsed) {
    const rate = (current - baseline) / elapsed
    projected = current + rate * (span - elapsed)
    if (whole) projected = Math.max(0, Math.round(projected))
  }
  return {
    state: ahead >= -tol ? 'on' : 'behind',
    expected: raw,
    behindBy: ahead >= -tol ? 0 : whole ? Math.round(-ahead) : -ahead,
    remaining,
    daysLeft,
    elapsed,
    span,
    projected,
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
function reachedSince(days, agg, value, down) {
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
 * @returns {null | {
 *   agg: 'sum'|'latest', whole: boolean, direction: 'increase'|'decrease',
 *   current: number, target: number, met: boolean,
 *   startDay: string, originDay: string|null, baseline: number|null,
 *   deadlineDay: string|null, reachedOn: string|null,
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
  const current = Number(status.current) || 0
  const target = Number(status.target) || 0
  const met = !!status.met
  const today = dayKey(now)
  const startDay = planStartDay(tracker, days, now)
  const deadlineDay = isoToDate(goal.deadline) || null
  const asOf = figureAsOf(days, agg)

  // Where the plan starts: the figure on the start day's eve (a total), or
  // the reading the goal starts from.
  let baseline = null
  let originDay = startDay
  if (agg === 'sum') baseline = asOf(addDays(startDay, -1))
  else if (goal.startValue != null && Number.isFinite(Number(goal.startValue))) baseline = fromStored(Number(goal.startValue), targetScale)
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
    .map((c) => ({ value: fromStored(Number(c.value), targetScale), date: deadlineDay ? isoToDate(c.date) || null : null, name: String(c.name || '').trim() }))
    .filter((c) => short(c.value))

  // The line: the start, each checkpoint dated inside the plan, the date.
  let points = []
  let t = 0
  if (deadlineDay && originDay && deadlineDay >= originDay) {
    const x = (day) => daysFrom(originDay, day) + 1
    points = [{ x: 0, y: baseline }]
    const inside = cps.filter((c) => c.date && c.date >= originDay && c.date < deadlineDay).sort((a, b) => a.date.localeCompare(b.date))
    for (const c of inside) {
      const px = x(c.date)
      if (px > points[points.length - 1].x) points.push({ x: px, y: c.value })
    }
    points.push({ x: x(deadlineDay), y: target })
    t = daysFrom(originDay, today)
  }

  let pace = null
  if (deadlineDay) {
    if (met) pace = { state: 'met' }
    else if (today > deadlineDay) pace = { state: 'past', short: Math.max(0, down ? current - target : target - current) }
    else if (points.length >= 2) pace = paceAlong({ points, t, current, baseline, target, direction, whole })
  }

  let nextGiven = false
  const checkpoints = cps.map((c) => {
    const reached = firstAt(days, agg, c.value, down, agg === 'latest' ? originDay : null)
    const out = { ...c, state: 'later', reachedOn: reached, toGo: null, short: null }
    if (reached) out.state = 'reached'
    else if (c.date && c.date < today) {
      out.state = 'missed'
      const then = asOf(c.date)
      out.short = then == null ? null : Math.max(0, down ? then - c.value : c.value - then)
    } else if (!nextGiven) {
      nextGiven = true
      out.state = 'next'
      out.toGo = Math.max(0, down ? current - c.value : c.value - current)
    }
    return out
  })

  return { agg, whole, direction, current, target, met, startDay, originDay, baseline, deadlineDay, reachedOn, pace, points, t, checkpoints }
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
  return d.toLocaleDateString(undefined, opts)
}

/** "today", "yesterday" or the date: when something was reached. */
export function whenText(day, now = new Date()) {
  const today = dayKey(now)
  if (day === today) return 'today'
  if (day === addDays(today, -1)) return 'yesterday'
  return dayText(day, now)
}

/**
 * To get there: what is left over the days left, per day, week or month,
 * whichever first reads 1 or more ("2.1 books a month", "2.4 km a day"); a
 * reading per week ("0.4 kg a week"); the lot over the days when none does
 * ("1 book in 15 days"); on the last day, the lot ("3 books today"). ''
 * when nothing is left.
 */
export function rateWords(remaining, daysLeft, fig, { reading = false } = {}) {
  if (!(remaining > 0)) return ''
  if (daysLeft <= 1) return `${fig(remaining)} today`
  const per = remaining / daysLeft
  if (reading) {
    const [word, len] = daysLeft >= 7 ? PERIODS[1] : PERIODS[0]
    return `${fig(per * len, { places: 1 })} a ${word}`
  }
  const first = PERIODS.filter(([, len]) => len <= daysLeft).find(([, len]) => per * len >= 1)
  if (!first) return `${fig(remaining)} in ${daysLeft} days`
  return `${fig(per * first[1], { places: 1 })} a ${first[0]}`
}

/**
 * The head's note for a number tracker with a dated goal (D-30 §3): the
 * "to go" clause it already prints (`toGo`, "17 books to go"), then the
 * pace; null when the plan says nothing the head doesn't (met, no date).
 *   "17 books to go, on pace for 31 Dec."
 *   "17 books to go, 3 books behind the pace for 31 Dec."
 *   "Past 31 Dec, 3 books short." ("…, 1.2 kg to lose." coming down)
 */
export function paceNote(plan, fig, toGo, now = new Date()) {
  const p = plan?.pace
  if (!p || p.state === 'met') return null
  const date = dayText(plan.deadlineDay, now)
  if (p.state === 'past') return `Past ${date}, ${fig(p.short)} ${plan.direction === 'decrease' ? 'to lose' : 'short'}.`
  if (p.state === 'on') return `${toGo}, on pace for ${date}.`
  return `${toGo}, ${fig(p.behindBy)} behind the pace for ${date}.`
}

/**
 * The Pace section's line where the head doesn't carry the goal: "On pace
 * for 31 Dec.", "3 books behind the pace for 31 Dec.", "Past 31 Dec, 3
 * books short."; '' once met (its Reached row says so).
 */
export function paceLine(plan, fig, now = new Date()) {
  const p = plan?.pace
  if (!p || p.state === 'met') return ''
  const date = dayText(plan.deadlineDay, now)
  if (p.state === 'past') return `Past ${date}, ${fig(p.short)} ${plan.direction === 'decrease' ? 'to lose' : 'short'}.`
  if (p.state === 'on') return `On pace for ${date}.`
  const by = fig(p.behindBy)
  return `${by[0].toUpperCase()}${by.slice(1)} behind the pace for ${date}.`
}

/**
 * The Pace section's rows: `[{ title, value }]`. At this rate (once there is
 * a projection), To get there (while there is something left before the
 * date), Reached (once met).
 */
export function paceRows(plan, fig, now = new Date()) {
  const p = plan?.pace
  if (!p) return []
  if (p.state === 'met') {
    if (!plan.reachedOn) return []
    const w = whenText(plan.reachedOn, now)
    return [{ title: 'Reached', value: `${w[0].toUpperCase()}${w.slice(1)}` }]
  }
  if (p.state === 'past') return []
  const rows = []
  if (p.projected != null) rows.push({ title: 'At this rate', value: `${fig(p.projected)} by ${dayText(plan.deadlineDay, now)}` })
  const rate = rateWords(p.remaining, p.daysLeft, fig, { reading: plan.agg === 'latest' })
  if (rate) rows.push({ title: 'To get there', value: rate })
  return rows
}

/**
 * A checkpoint's row: `{ title, subtitle, value }`. Named, the name is the
 * title and its figure (and date) the subtitle; else the figure ("10 books
 * by 30 Apr"). The value is how it stands: "Reached 2 Apr", the next one's
 * "3 books to go" ("… to lose" coming down), a missed one's "Missed by 2",
 * the rest nothing.
 */
export function checkpointRow(plan, c, fig, now = new Date()) {
  const figure = `${fig(c.value)}${c.date ? ` by ${dayText(c.date, now)}` : ''}`
  let value = ''
  if (c.state === 'reached') value = `Reached ${whenText(c.reachedOn, now)}`
  else if (c.state === 'missed') value = c.short == null ? 'Missed' : `Missed by ${fig(c.short)}`
  else if (c.state === 'next') value = `${fig(c.toGo)} ${plan.direction === 'decrease' ? 'to lose' : 'to go'}`
  return c.name ? { title: c.name, subtitle: figure, value } : { title: figure, subtitle: '', value }
}

/**
 * Where the pace line stands today as a share of the head's bar (0..1), for
 * its mark; null when there is no pace to mark (met, past, no date, a goal
 * coming down, whose head draws no bar).
 */
export function paceMark(plan) {
  const p = plan?.pace
  if (!p || (p.state !== 'on' && p.state !== 'behind')) return null
  if (plan.direction === 'decrease' || !(plan.target > 0)) return null
  return Math.max(0, Math.min(1, p.expected / plan.target))
}

/* ---- a challenge ------------------------------------------------------------ */

/**
 * A challenge's pace (D-30 §6) over its own days, from nothing at its start:
 * "On pace, 462 km at this rate." ("On pace." before a projection), or
 * "Behind the pace, 13.3 km a day reaches 400 km."; '' when it says nothing
 * (no target, not counting up, not running, met, no reading).
 *
 * @param {{ current, target, startDay, endDay, now, fig, whole?: boolean }} p
 *   `fig(real, { places })` the challenge's figure with its unit
 */
export function challengePaceWords({ current, target, startDay, endDay, now = new Date(), fig, whole = false }) {
  const cur = Number(current)
  const tgt = Number(target)
  if (!Number.isFinite(cur) || !Number.isFinite(tgt) || tgt <= 0 || cur >= tgt) return ''
  if (!startDay || !endDay || endDay < startDay) return ''
  const today = dayKey(now)
  if (today < startDay || today > endDay) return ''
  const points = [
    { x: 0, y: 0 },
    { x: daysFrom(startDay, endDay) + 1, y: tgt },
  ]
  const p = paceAlong({ points, t: daysFrom(startDay, today), current: cur, baseline: 0, target: tgt, whole })
  if (p.state === 'on') return p.projected != null ? `On pace, ${fig(p.projected)} at this rate.` : 'On pace.'
  const rate = rateWords(p.remaining, p.daysLeft, fig)
  return rate ? `Behind the pace, ${rate} reaches ${fig(tgt)}.` : 'Behind the pace.'
}

// Pure metric helpers derived from a tracker's entries. Entries are
// { value: { date:'YYYY-MM-DD', value:<scaled int>, ... } }.
import { dayBefore } from './dates.js'

function localKey(d) {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

export function valuesByDate(entries) {
  const map = {}
  for (const e of entries || []) {
    if (e.value?.date != null) map[e.value.date] = e.value.value
  }
  return map
}

// ---- cadence-aware periods (streak cadence: daily/weekly/monthly/yearly) ----
// Source of truth is the embedded goal's `#cadence` def (`value.goal.cadence`):
// `frequency` (daily|weekly|monthly|yearly — the old PERIOD_LABEL keys, so the
// periodData/habitStreak math below is unchanged) and `timesPerPeriod` (how many
// completions per period). The old top-level `value.schedule` is gone.

// The cadence a streak is measured in; defaults to daily when no goal/cadence.
export function habitPeriod(tracker) {
  return tracker?.value?.goal?.cadence?.frequency || 'daily'
}

// Tables read with a record's own word: no prototype, so "constructor" is a word like any other it doesn't know.
export const PERIOD_LABEL = { __proto__: null, daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }
export const PERIOD_THIS = { __proto__: null, daily: 'today', weekly: 'this week', monthly: 'this month', yearly: 'this year' }

// How many completions a streak expects per period (default 1).
export function habitTarget(tracker) {
  const t = Math.floor(Number(tracker?.value?.goal?.cadence?.timesPerPeriod))
  return t >= 1 ? t : 1
}

// The forgiving-streak target rate (goal.cadence.rate), a percent 0..100; 0 when
// absent (strict streak).
export function habitRate(tracker) {
  const r = Number(tracker?.value?.goal?.cadence?.rate)
  return Number.isFinite(r) ? Math.max(0, Math.min(100, r)) : 0
}

// Whether more than one completion is expected in a single day — a daily cadence
// with timesPerPeriod > 1 (the R11 counter+streak "N×/day" shape). Non-daily
// cadences are never multi-per-day.
export function habitMultiPerDay(tracker) {
  return habitPeriod(tracker) === 'daily' && habitTarget(tracker) > 1
}

// Per-day completion cap. R11 retired the standalone `perDayMax`: for a daily
// cadence the cap is timesPerPeriod; non-daily cadences carry no per-day cap
// (0 = unlimited).
export function habitPerDayMax(tracker) {
  return habitPeriod(tracker) === 'daily' ? habitTarget(tracker) : 0
}

// First local day of the period containing `d`, as a Date.
function periodStart(d, period) {
  const x = startOfDay(d)
  if (period === 'weekly') return startOfWeek(x)
  if (period === 'monthly') return new Date(x.getFullYear(), x.getMonth(), 1)
  if (period === 'yearly') return new Date(x.getFullYear(), 0, 1)
  return x
}
// A stable key identifying a period (its start date, YYYY-MM-DD).
function periodKey(d, period) {
  return localKey(periodStart(d, period))
}
// Start of the period immediately before the one containing `d`.
function prevPeriodStart(d, period) {
  const s = periodStart(d, period)
  if (period === 'weekly') s.setDate(s.getDate() - 7)
  else if (period === 'monthly') s.setMonth(s.getMonth() - 1)
  else if (period === 'yearly') s.setFullYear(s.getFullYear() - 1)
  else return dayBefore(s)
  return s
}

// Roll a habit's daily entries up into per-period tallies. Each period key maps
// to { count, logged }: count is the total completions logged in the period
// (day values summed; multiple days or a single day above 1 both accumulate),
// logged is whether the period carries any entry at all (incl. an explicit 0).
//
// Kept for each entries array and period: a streak goal asks two to four times
// in one reading, and every screen that reads the goal asks again. Nothing else
// goes into it (no clock, no units), and the store replaces a tracker's entries
// with any change, never editing them. The answer is shared, so it is frozen.
const periodsOf = new WeakMap()
export function periodData(entries, period = 'daily') {
  if (!entries) return tally([], period)
  let byPeriod = periodsOf.get(entries)
  if (!byPeriod) periodsOf.set(entries, (byPeriod = new Map()))
  let map = byPeriod.get(period)
  if (!map) byPeriod.set(period, (map = tally(entries, period)))
  return map
}

function tally(entries, period) {
  const map = {}
  for (const e of entries) {
    const date = e.value?.date
    if (date == null) continue
    const k = periodKey(new Date(`${date}T00:00:00`), period)
    const cur = map[k] || (map[k] = { count: 0, logged: false })
    cur.logged = true
    const v = Number(e.value.value) || 0
    if (v > 0) cur.count += v
  }
  for (const k in map) Object.freeze(map[k])
  return Object.freeze(map)
}

// State of a period given its tally and the target:
// 'hit' (target met), 'partial' (some progress, short of target),
// 'miss' (logged but no completions), 'none' (unlogged).
function periodStateOf(d, target) {
  if (!d || !d.logged) return 'none'
  if (d.count >= target) return 'hit'
  if (d.count > 0) return 'partial'
  return 'miss'
}

// A copy of `now` to walk from: the clock when it is missing or not a date.
function momentOf(now) {
  const d = now == null ? new Date() : new Date(now)
  return Number.isFinite(d.getTime()) ? d : new Date()
}

// Habit: streak = consecutive met periods. The current period never breaks the
// streak (it's still in progress) — it only extends it once met; a past period
// short of target ends the run. `period` is the cadence, `target` the per-period
// completion goal. `now` (default the clock) is the moment it is read at.
export function habitStreak(entries, period = 'daily', target = 1, now = new Date()) {
  const map = periodData(entries, period)
  const met = (k) => (map[k]?.count || 0) >= target
  let d = momentOf(now)
  let key = periodKey(d, period)
  if (!met(key)) {
    // Current period not yet met — in progress, so start from the previous one.
    d = prevPeriodStart(d, period)
    key = periodKey(d, period)
  }
  let streak = 0
  while (met(key)) {
    streak++
    d = prevPeriodStart(d, period)
    key = periodKey(d, period)
  }
  return streak
}

// The longest run of met periods up to `now`, the one under way or any before
// it: what habitStreak has ever read. A break ends a run and takes nothing back.
export function longestStreak(entries, period = 'daily', target = 1, now = new Date()) {
  const map = periodData(entries, period)
  const today = periodKey(momentOf(now), period)
  const met = Object.keys(map).filter((k) => k <= today && map[k].count >= target).sort()
  let longest = 0
  let run = 0
  let last = null
  for (const k of met) {
    run = last !== null && periodKey(prevPeriodStart(new Date(`${k}T00:00:00`), period), period) === last ? run + 1 : 1
    longest = Math.max(longest, run)
    last = k
  }
  return longest
}

// Number of met periods (target reached).
export function successCount(entries, period = 'daily', target = 1) {
  const map = periodData(entries, period)
  let n = 0
  for (const k in map) if (map[k].count >= target) n++
  return n
}

// How many periods carry any entry — the denominator for a success rate.
export function loggedPeriodCount(entries, period = 'daily') {
  return Object.keys(periodData(entries, period)).length
}

// Forgiving-rate streak variant (used by goals.js). A strict `habitStreak`
// requires every period met; a forgiving streak instead holds as long as the
// running hit-rate stays at or above the target rate (`goal.cadence.rate`, a
// percent). Returns { streak, rate, target, met, hits, total }:
//  - rate   = overall met/logged fraction (successCount / loggedPeriodCount, 0..1)
//  - target = ratePct / 100
//  - met    = there is data and rate >= target
//  - streak = length of the trailing run of logged periods (newest→oldest, the
//             in-progress period never breaking it) whose cumulative hit-rate
//             never dropped below target — the forgiving streak length.
// With ratePct 100 this reduces to the strict all-or-nothing behavior.
export function forgivingStreak(entries, period = 'daily', target = 1, ratePct = 100) {
  const total = loggedPeriodCount(entries, period)
  const hits = successCount(entries, period, target)
  const rate = total > 0 ? hits / total : 0
  const threshold = Math.max(0, Math.min(100, Number(ratePct) || 0)) / 100

  const map = periodData(entries, period)
  const met = (k) => (map[k]?.count || 0) >= target
  let d = new Date()
  let key = periodKey(d, period)
  // The current period is still in progress; if unmet, start from the previous.
  if (!met(key)) {
    d = prevPeriodStart(d, period)
    key = periodKey(d, period)
  }
  let seen = 0
  let good = 0
  let streak = 0
  // Walk contiguous logged periods; an entirely unlogged past period ends the run.
  while (map[key]) {
    seen++
    if (met(key)) good++
    if (good / seen >= threshold) streak = seen
    else break
    d = prevPeriodStart(d, period)
    key = periodKey(d, period)
  }
  return { streak, rate, target: threshold, met: total > 0 && rate >= threshold, hits, total }
}

// Current period's progress toward target: { count, target, met }, at `now`
// (default the clock).
export function periodProgress(entries, period = 'daily', target = 1, now = new Date()) {
  const d = periodData(entries, period)[periodKey(momentOf(now), period)]
  const count = d?.count || 0
  return { count, target, met: count >= target }
}

// Last n periods (oldest→newest): { key, state, count, target, current }.
export function lastNPeriods(entries, period = 'daily', n = 7, target = 1) {
  const map = periodData(entries, period)
  const keys = []
  let d = periodStart(new Date(), period)
  for (let i = 0; i < n; i++) {
    keys.push(localKey(d))
    d = prevPeriodStart(d, period)
  }
  keys.reverse()
  return keys.map((key, i) => ({
    key,
    state: periodStateOf(map[key], target),
    count: map[key]?.count || 0,
    target,
    current: i === n - 1,
  }))
}

// Last n days (oldest→newest), each { date, state:'hit'|'miss'|'none', today }.
// Any positive value counts as a hit (a multi-per-day habit logs 2, 3, …).
export function lastNDays(entries, n = 7) {
  const map = valuesByDate(entries)
  const out = []
  for (let i = n - 1; i >= 0; i--) {
    const dd = new Date()
    dd.setDate(dd.getDate() - i)
    const k = localKey(dd)
    const v = map[k]
    out.push({ date: k, state: v >= 1 ? 'hit' : v === 0 ? 'miss' : 'none', today: i === 0 })
  }
  return out
}

// Heatmap cells for the last `weeks` weeks (column-major 7-row grid).
export function heatmapDays(entries, weeks = 14) {
  return lastNDays(entries, weeks * 7)
}

// State of the current period ('hit' | 'partial' | 'miss' | 'none'). 'hit' means
// the per-period target is met. For daily habits this reflects today; for
// weekly/monthly/yearly it reflects the whole period.
export function todayState(entries, period = 'daily', target = 1) {
  return periodStateOf(periodData(entries, period)[periodKey(new Date(), period)], target)
}

// Target current value (scaled int): latest entry, or sum, else startValue.
export function targetCurrentScaled(entries, aggregation, startValueScaled = 0) {
  const vals = (entries || []).map((e) => e.value?.value || 0)
  if (aggregation === 'sum') return vals.reduce((s, v) => s + v, 0)
  return vals.length ? vals[vals.length - 1] : startValueScaled
}

export function meanScaled(entries) {
  const vals = (entries || []).map((e) => e.value?.value || 0)
  return vals.length ? vals.reduce((s, v) => s + v, 0) / vals.length : 0
}

// Last n numeric values (scaled) for a sparkline, oldest→newest.
export function recentValues(entries, n = 14) {
  return (entries || []).slice(-n).map((e) => e.value?.value || 0)
}

// Today's logged value (scaled), or undefined if not logged.
export function todayValueScaled(entries) {
  return valuesByDate(entries)[localKey(new Date())]
}

function startOfDay(d) {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}
function startOfWeek(d) {
  const x = startOfDay(d)
  const diff = (x.getDay() + 6) % 7 // Monday-start
  x.setDate(x.getDate() - diff)
  return x
}

// ---- share-trigger helpers -------------------------------------------------
// Whether a numeric goal-style tracker has reached its goal. Direction-aware for
// targets (increase = climb to / decrease = bring down to); averages meet their
// `target`. Habits/logbooks/projects don't have a single numeric goal here.
// Whether a number tracker's REACH goal is met (substrate model): reads the
// embedded value.goal ({ aggregation, targetValue, direction, startValue }).
// Non-reach / goalless trackers never "reach".
export function goalReached(tracker, entries) {
  const goal = tracker?.value?.goal
  if (!goal || goal.type !== 'reach' || goal.targetValue == null) return false
  const cur =
    goal.aggregation === 'mean'
      ? meanScaled(entries)
      : targetCurrentScaled(entries, goal.aggregation, goal.startValue || 0)
  return goal.direction === 'decrease' ? cur <= goal.targetValue : cur >= goal.targetValue
}

// Highest single scaled value ever logged (0 if none).
export function allTimeMaxScaled(entries) {
  let m = 0
  for (const e of entries || []) {
    const x = Number(e.value?.value) || 0
    if (x > m) m = x
  }
  return m
}

// The streak length just reached IF it's a celebration milestone, else 0.
export const STREAK_MILESTONES = [3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000]
export function streakMilestone(streak) {
  return STREAK_MILESTONES.includes(streak) ? streak : 0
}

// Entries within the current period window (for average scope='current').
// `now` is the moment the reading is FOR — the caller's clock, never this
// module's: a reading asked about last Sunday must scope to last Sunday's
// period, or the landing sample and every historical reading drift with the
// real date.
export function entriesInScope(entries, { period, scope, rollingWindowDays } = {}, now = new Date()) {
  if (scope !== 'current') return entries || []
  now = now instanceof Date ? now : new Date(now)
  let start
  if (period === 'day') start = startOfDay(now)
  else if (period === 'week') start = startOfWeek(now)
  else if (period === 'month') start = new Date(now.getFullYear(), now.getMonth(), 1)
  else if (period === 'rolling') {
    start = startOfDay(now)
    start.setDate(start.getDate() - (Number(rollingWindowDays) || 7) + 1)
  } else return entries || []
  const startKey = localKey(start)
  return (entries || []).filter((e) => String(e.value?.date) >= startKey)
}

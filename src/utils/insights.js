// Insights, the Trackers place's third view (pure; plan P23.3, D-47; spec §6
// "Trends and Insights"): what changed against the period before, how the
// week usually goes, and two trackers seen together.
//
//   insightPeriod(kind, at, now)            the week, month or year looked at, and the one before
//   insightScopes({ areas, checkins, … })   what the view can be narrowed to
//   daysLoggedTile / goalsTile / checkinsTile   the three figures at the top
//   whatChanged(trackers, entries, period)  a row per tracker: this period against the last
//   weekGrid(trackers, entries, { now })    tracker by weekday: how often each day holds something
//   seenTogether(a, b, entriesA, entriesB)  one tracker on the days with another, and without
//
// Only ever the owner's own view: it reads whole rows (private parts
// joined), private-space trackers included, and nothing it works out is
// stored or sent (a chart is not a record). A tracker whose trend reads a
// private column waits while the parts load (`waits`), never read as
// nothing (architecture rule 9).
//
// Every figure is utils/trend.js's (one basis per tracker, the reader's
// units), so a tracker reads the same here as on its page. No React, no
// store, no clock without `now` (scripts/check-insights.mjs). Copy follows
// spec §7.

import { goalOf, substrateOf } from '../constants/kinds.js'
import { dayKey, parseDayKey } from './dates.js'
import { isSpaceUri } from './spaceUri.js'
import { formatNum } from './format.js'
import { deriveGoalStatus } from './goals.js'
import { goalPlan } from './goalPace.js'
import { normalizeSchedule, occurrenceStates, streak as checkinStreak } from './checkin.js'
import {
  WEEKDAY_NAMES,
  WEEKDAY_PLURALS,
  changeWords,
  dayInWords,
  dayTotals,
  dayValue,
  firstDayOf,
  trendBasis,
  trendFigure,
  weekdayOf,
  windowOf,
} from './trend.js'

const MONTH_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
const MONTH_LONG = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']

const startOfDay = (d) => {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}
const addDays = (d, n) => {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}
const mondayOf = (d) => addDays(startOfDay(d), -((d.getDay() + 6) % 7))
const daysBetween = (a, b) => Math.round((startOfDay(b) - startOfDay(a)) / 86400000)
const tidy = (n) => Math.round(n * 1e6) / 1e6
const nameOf = (t) => t?.value?.name || 'Untitled'
const ordinal = (n) => {
  const t = n % 100
  if (t >= 11 && t <= 13) return `${n}th`
  return `${n}${['th', 'st', 'nd', 'rd'][n % 10] || 'th'}`
}
/** "Run", "Run and Reading", "Run, Reading and Sleep". */
export function nameList(names) {
  if (names.length <= 1) return names[0] || ''
  return `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`
}

/* ==========================================================================
   The period
   ========================================================================== */

export const INSIGHT_PERIODS = Object.freeze([
  Object.freeze({ value: 'week', label: 'Week' }),
  Object.freeze({ value: 'month', label: 'Month' }),
  Object.freeze({ value: 'year', label: 'Year' }),
])
const KINDS = INSIGHT_PERIODS.map((p) => p.value)

function boundsOf(kind, anchor) {
  if (kind === 'week') {
    const from = mondayOf(anchor)
    return { from, to: addDays(from, 6) }
  }
  if (kind === 'year') return { from: new Date(anchor.getFullYear(), 0, 1), to: new Date(anchor.getFullYear(), 11, 31) }
  return { from: new Date(anchor.getFullYear(), anchor.getMonth(), 1), to: new Date(anchor.getFullYear(), anchor.getMonth() + 1, 0) }
}
const before = (kind, from) => (kind === 'week' ? addDays(from, -7) : kind === 'year' ? new Date(from.getFullYear() - 1, 0, 1) : new Date(from.getFullYear(), from.getMonth() - 1, 1))
const after = (kind, from) => (kind === 'week' ? addDays(from, 7) : kind === 'year' ? new Date(from.getFullYear() + 1, 0, 1) : new Date(from.getFullYear(), from.getMonth() + 1, 1))

const dayMonth = (d, now) => `${d.getDate()} ${MONTH_SHORT[d.getMonth()]}${d.getFullYear() !== now.getFullYear() ? ` ${d.getFullYear()}` : ''}`

// A week by its dates: "5 to 11 Oct", "28 Sep to 4 Oct".
function weekDates(from, to, now) {
  const year = to.getFullYear() !== now.getFullYear() ? ` ${to.getFullYear()}` : ''
  const head = from.getMonth() === to.getMonth() ? String(from.getDate()) : `${from.getDate()} ${MONTH_SHORT[from.getMonth()]}`
  return `${head} to ${to.getDate()} ${MONTH_SHORT[to.getMonth()]}${year}`
}

/**
 * The period Insights looks at and the one it is held against:
 *
 *   { kind, key, label, said, from, to, through, days, current, newWord,
 *     prev: { key, from, through, label, by, than, nothing } }
 *
 * `kind` is 'week' (Monday first), 'month' or 'year'; `at` any day inside
 * the period (a day key; '' or a day ahead of today is this period). `from`,
 * `to` and `through` are day keys: `through` is the last day counted, today
 * for a period still running. The period before is read over the same
 * stretch: 18 days into October, September to the 18th, so a month half gone
 * is never held against a whole one. `prev.label` names that stretch
 * ("September, to the 18th"), `prev.by` says it in a sentence ("by 18 Sep",
 * "in September"), `prev.than` after a change ("than by 18 Sep"),
 * `prev.nothing` when it held nothing ("Nothing logged by 18 Sep"), and `newWord`
 * is what a tracker begun inside the period is ("New this month"). `said`
 * is the label inside a sentence ("this week", "October").
 */
export function insightPeriod(kind = 'month', at = '', now = new Date()) {
  const k = KINDS.includes(kind) ? kind : 'month'
  const today = startOfDay(now)
  let anchor = /^\d{4}-\d{2}-\d{2}$/.test(String(at)) ? parseDayKey(String(at)) : today
  if (Number.isNaN(anchor.getTime()) || anchor > today) anchor = today
  const { from, to } = boundsOf(k, anchor)
  const current = from <= today && today <= to
  const through = current ? today : to
  const days = daysBetween(from, through) + 1
  const whole = daysBetween(from, to) + 1
  const partial = current && days < whole
  const pFrom = before(k, from)
  const pTo = addDays(from, -1)
  const pLen = daysBetween(pFrom, pTo) + 1
  const pThrough = partial ? addDays(pFrom, Math.min(days, pLen) - 1) : pTo
  const thisYear = from.getFullYear() === now.getFullYear()
  const lastWeek = k === 'week' && current

  let label
  let prevName
  let by
  let newWord
  if (k === 'week') {
    const ago = Math.round(daysBetween(from, mondayOf(today)) / 7)
    label = ago === 0 ? 'This week' : ago === 1 ? 'Last week' : weekDates(from, to, now)
    prevName = lastWeek ? 'Last week' : 'The week before'
    by = partial ? `by ${dayMonth(pThrough, now)}` : lastWeek ? 'last week' : 'the week before'
    newWord = current ? 'New this week' : 'New that week'
  } else if (k === 'year') {
    label = String(from.getFullYear())
    prevName = String(pFrom.getFullYear())
    by = partial ? `by ${pThrough.getDate()} ${MONTH_SHORT[pThrough.getMonth()]} ${pThrough.getFullYear()}` : `in ${pFrom.getFullYear()}`
    newWord = current ? 'New this year' : `New in ${from.getFullYear()}`
  } else {
    label = `${MONTH_LONG[from.getMonth()]}${thisYear ? '' : ` ${from.getFullYear()}`}`
    prevName = `${MONTH_LONG[pFrom.getMonth()]}${pFrom.getFullYear() === now.getFullYear() ? '' : ` ${pFrom.getFullYear()}`}`
    by = partial ? `by ${dayMonth(pThrough, now)}` : `in ${MONTH_LONG[pFrom.getMonth()]}`
    newWord = current ? 'New this month' : `New in ${MONTH_LONG[from.getMonth()]}`
  }
  let prevLabel = prevName
  if (partial) {
    if (k === 'week') prevLabel = `${prevName}, to ${WEEKDAY_NAMES[weekdayOf(pThrough)]}`
    else if (k === 'year') prevLabel = `${prevName}, to ${pThrough.getDate()} ${MONTH_SHORT[pThrough.getMonth()]}`
    else prevLabel = `${prevName}, to the ${ordinal(pThrough.getDate())}`
  }
  return {
    kind: k,
    key: dayKey(from),
    label,
    said: /^(This|Last) /.test(label) ? `${label[0].toLowerCase()}${label.slice(1)}` : label,
    from: dayKey(from),
    to: dayKey(to),
    through: dayKey(through),
    days,
    current,
    newWord,
    prev: {
      key: dayKey(pFrom),
      from: dayKey(pFrom),
      to: dayKey(pTo),
      through: dayKey(pThrough),
      label: prevLabel,
      by,
      than: `than ${by}`,
      nothing: `Nothing logged ${by}`,
    },
  }
}

/** The period after (`delta` 1) or before (-1) one, as the day key its `at` takes; '' for one ahead of today. */
export function shiftPeriod(period, delta, now = new Date()) {
  const from = parseDayKey(period.from)
  const next = delta > 0 ? after(period.kind, from) : before(period.kind, from)
  return next > startOfDay(now) ? '' : dayKey(next)
}

/* ==========================================================================
   Which trackers
   ========================================================================== */

/** The trackers Insights reads: live ones with days to chart (a project has steps, not days). */
export function insightTrackers(trackers) {
  return (trackers || []).filter((t) => t && !t.value?.archivedAt && !!trendBasis(t))
}

/**
 * What the view can be narrowed to: Everything, each area and each
 * check-in that holds a tracker Insights reads, and Just you (the trackers
 * kept in your own private space) where there are some.
 * `[{ value, label, kind: 'all' | 'area' | 'checkin' | 'private', uris }]`;
 * `uris` is null for Everything.
 *
 * @param {{ trackers: Array, areas?: Array<{ rkey, name, uris }>, checkins?: Array<{ id, name, uris }>, isPrivate?: (t) => boolean }} p
 */
export function insightScopes({ trackers, areas = [], checkins = [], isPrivate = () => false }) {
  const live = new Set(insightTrackers(trackers).map((t) => t.uri))
  const holds = (uris) => (uris || []).filter((u) => live.has(u))
  const out = [{ value: '', label: 'Everything', kind: 'all', uris: null }]
  for (const a of areas) {
    const uris = holds(a.uris)
    if (a.rkey && uris.length) out.push({ value: `area:${a.rkey}`, label: a.name || 'Area', kind: 'area', uris })
  }
  for (const c of checkins) {
    const uris = holds(c.uris)
    if (c.id && uris.length) out.push({ value: `checkin:${c.id}`, label: c.name || 'Check-in', kind: 'checkin', uris })
  }
  const own = insightTrackers(trackers)
    .filter((t) => isPrivate(t))
    .map((t) => t.uri)
  if (own.length) out.push({ value: 'private', label: 'Just you', kind: 'private', uris: own })
  return out
}

/** The trackers a scope holds, in the order given, narrowed by a search over their names. */
export function scopedTrackers(trackers, scope, query = '') {
  const q = String(query || '')
    .trim()
    .toLowerCase()
  const inScope = scope?.uris ? new Set(scope.uris) : null
  return insightTrackers(trackers).filter((t) => (!inScope || inScope.has(t.uri)) && (!q || nameOf(t).toLowerCase().includes(q)))
}

/* ==========================================================================
   The three figures
   ========================================================================== */

/**
 * Days you logged: how many days of the period hold something you logged
 * yourself (what an app counted for you isn't you logging), out of the days
 * so far since your first. `{ label, value, note }`, or null before
 * anything was logged.
 */
export function daysLoggedTile(trackers, entriesByTracker, period, now = new Date()) {
  const logged = new Set()
  let first = ''
  for (const t of trackers || []) {
    for (const e of entriesByTracker?.[t.uri] || []) {
      const v = e?.value
      if (!v || typeof v.date !== 'string' || v.auto) continue
      if (!first || v.date < first) first = v.date
      if (v.date >= period.from && v.date <= period.through) logged.add(v.date)
    }
  }
  if (!first || first > period.through) return null
  const start = first > period.from ? first : period.from
  const missed = []
  let total = 0
  for (let d = parseDayKey(start); dayKey(d) <= period.through; d = addDays(d, 1)) {
    total += 1
    if (!logged.has(dayKey(d))) missed.push(dayKey(d))
  }
  let note
  if (!missed.length) note = period.current ? 'Every day so far.' : 'Every day.'
  else if (missed.length === 1) note = `Nothing on ${dayInWords(missed[0], now)}.`
  else if (missed.length === 2) note = `Nothing on ${dayInWords(missed[0], now)} or ${dayInWords(missed[1], now)}.`
  else note = `${formatNum(missed.length)} days with nothing.`
  return { key: 'days', label: 'Days you logged', value: `${formatNum(total - missed.length)} of ${formatNum(total)}`, note }
}

const FREQ_BUCKET = { __proto__: null, daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

// How far through a week, month or year the start of today is: the share of
// it a steady pace would have done before today began.
function elapsedShare(bucket, now) {
  const today = startOfDay(now)
  const { from, to } = boundsOf(bucket, today)
  return daysBetween(from, today) / (daysBetween(from, to) + 1)
}

/**
 * Where a tracker's goal stands now: 'met', 'on' (on pace, or still open
 * today), 'behind', or null for no goal, a project, or one that can't be
 * read yet. A goal with a date goes by its plan (goalPace); one kept each
 * week, month or year is on pace while its progress keeps up with the days
 * gone by; a day's goal is open until the day ends; a limit gone over or a
 * range missed is behind.
 */
export function goalStanding(tracker, entries, now = new Date()) {
  const g = goalOf(tracker)
  if (!g || substrateOf(tracker) === 'project') return null
  const st = deriveGoalStatus(tracker, entries, { now })
  if (!st || st.type === 'none' || st.indeterminate || st.met == null) return null
  if (st.met) return 'met'
  const plan = goalPlan(tracker, entries, { now })
  if (plan) return plan.pace && (plan.pace.state === 'behind' || plan.pace.state === 'past') ? 'behind' : 'on'
  if (st.type === 'limit' || st.type === 'range') return 'behind'
  let bucket = null
  if (st.type === 'streak') {
    // A share of periods to hit ("80% of days") is met or it isn't.
    if ((Number(g.cadence?.rate) || 0) > 0) return 'behind'
    bucket = FREQ_BUCKET[g.cadence?.frequency] || 'day'
  } else if (g.scope === 'current' && g.period) bucket = g.period
  else if (g.cadence?.frequency) bucket = FREQ_BUCKET[g.cadence.frequency] || null
  if (!bucket || bucket === 'day') return 'on'
  return (st.progress ?? 0) >= elapsedShare(bucket, now) ? 'on' : 'behind'
}

/**
 * Goals on pace: of the trackers with a goal, how many are met or keeping
 * up now, and which are behind. `{ label, value, note, behind: [uri] }`, or
 * null with no goals to read. `waits(t)`: a goal over a private column
 * whose parts aren't read is left out, never counted as behind.
 */
export function goalsTile(trackers, entriesByTracker, { now = new Date(), waits = () => false } = {}) {
  let counted = 0
  const behind = []
  for (const t of trackers || []) {
    if (waits(t)) continue
    const s = goalStanding(t, entriesByTracker?.[t.uri] || [], now)
    if (!s) continue
    counted += 1
    if (s === 'behind') behind.push(t)
  }
  if (!counted) return null
  let note
  if (!behind.length) note = counted === 1 ? 'It is on pace.' : 'All of them.'
  else {
    const names = behind.slice(0, 2).map(nameOf)
    const more = behind.length - names.length
    note = more ? `${names.join(', ')} and ${formatNum(more)} more are behind.` : `${nameList(names)} ${behind.length === 1 ? 'is' : 'are'} behind.`
  }
  return { key: 'goals', label: 'Goals on pace', value: `${formatNum(counted - behind.length)} of ${formatNum(counted)}`, note, behind: behind.map((t) => t.uri) }
}

/**
 * Check-ins done: how many of the period's check-ins were finished out of
 * the ones that came due (one still open today isn't due yet; a paused one
 * never is; an anytime check-in has none to miss, so each one done counts
 * as one; a check-in counts from the day it was first opened), with the
 * best streak running while the period is the one running now. `{ label, value, note }`, or null
 * with no check-ins, or none due or done in the period.
 *
 * @param {{ list: Array, pausedUntil?, pauses? }} config  the check-ins (and the account's pauses)
 * @param {Array} records  the occurrence records
 * @param {{ deviceFor?: (id) => object|null, now?: Date }} [opts]
 */
export function checkinsTile(config, records, period, { deviceFor = () => null, now = new Date() } = {}) {
  const list = (config?.list || []).filter((c) => c && typeof c.id === 'string')
  if (!list.length) return null
  const opts = { pausedUntil: config.pausedUntil, pauses: config.pauses }
  let done = 0
  let due = 0
  let best = null
  for (const c of list) {
    // A check-in counts from the first time it was opened: the days before
    // it existed were never missed.
    let began = ''
    for (const r of records || []) {
      const v = r?.value
      if (v?.checkin === c.id && typeof v.date === 'string' && (!began || v.date < began)) began = v.date
    }
    if (!began || began > period.through) continue
    const s = normalizeSchedule(c.schedule)
    const weekly = s.kind === 'count' && s.period === 'week'
    const step = weekly ? 7 : 1
    const from = began > period.from ? began : period.from
    const first = weekly ? mondayOf(parseDayKey(from)) : parseDayKey(from)
    for (let d = first; dayKey(d) <= period.through; d = addDays(d, step)) {
      for (const o of occurrenceStates(c, deviceFor(c.id), records, dayKey(d), now, opts)) {
        if (o.state === 'done') {
          done += 1
          due += 1
        } else if (o.state === 'missed' && s.kind !== 'anytime') due += 1
      }
    }
    if (!period.current) continue
    const st = checkinStreak(c, records, now, { device: deviceFor(c.id), ...opts })
    if (st.length > 0 && (!best || st.length * (st.unit === 'week' ? 7 : 1) > best.length * (best.unit === 'week' ? 7 : 1))) best = st
  }
  if (!due) return null
  let note = ''
  if (best && best.length >= 2) note = `A ${formatNum(best.length)}-${best.unit} streak${best.length >= best.longest && best.length >= 3 ? ', your longest' : ''}.`
  return { key: 'checkins', label: 'Check-ins done', value: `${formatNum(done)} of ${formatNum(due)}`, note }
}

/* ==========================================================================
   What changed
   ========================================================================== */

// A tracker's days as a running line over a stretch: the total so far for
// what adds up, the average so far for readings (null until the first).
function runningLine(days, from, to, basis) {
  const out = []
  let total = 0
  let n = 0
  for (let d = parseDayKey(from); dayKey(d) <= to; d = addDays(d, 1)) {
    const day = days.get(dayKey(d))
    if (day) {
      total += dayValue(day, basis)
      n += 1
    }
    out.push(basis.mode === 'mean' ? (n ? tidy(total / n) : null) : tidy(total))
  }
  return out
}

const markOf = (t) => (t.space || isSpaceUri(t.uri) ? 'space' : t.value?.visibility === 'public' ? null : 'off-profile')

/**
 * What changed: a row per tracker with anything in the period or the one
 * before, the biggest changes first.
 *
 *   { uri, tracker, name, mark, pending, figure: { value, unit }, change,
 *     direction, spark: { now, before, lo, hi }, label }
 *
 * `figure` is the period's total (what adds up) or average (readings) in
 * the reader's units; `change` the words against the stretch before ("12.4
 * km more than by 18 Sep", "About the same", "New this month", "Nothing so
 * far, 12.4 km by 18 Sep", "Nothing logged by 18 Sep" for a reading with
 * none to compare); `direction` 'up' | 'down' | 'same' | 'new' |
 * 'gone'; `spark` two running lines on one scale, this period so far and
 * the whole of the one before; `label` the row's line for a screen reader
 * ("Mood, off your profile, October: 3.2 on average. 0.4 lower than by 18
 * Sep.").
 * `mark` is 'space' (a private space), 'off-profile' or null. A tracker
 * whose trend waits for its private parts is a `pending` row with no
 * figures.
 *
 * @param {{ basisOf?: (t) => object|null, waits?: (t) => boolean, now?: Date }} [opts]
 */
export function whatChanged(trackers, entriesByTracker, period, { basisOf = (t) => trendBasis(t), waits = () => false } = {}) {
  const rows = []
  for (const t of trackers || []) {
    const basis = basisOf(t)
    if (!basis) continue
    const base = { uri: t.uri, tracker: t, name: nameOf(t), mark: markOf(t) }
    const named = `${base.name}${base.mark === 'space' ? ', in a private space' : base.mark === 'off-profile' ? ', off your profile' : ''}`
    if (waits(t)) {
      rows.push({ ...base, pending: true, rel: -2, label: `${named}: still loading.` })
      continue
    }
    const days = dayTotals(t, entriesByTracker?.[t.uri] || [], basis)
    const cur = windowOf(days, period.from, period.through, basis)
    const prev = windowOf(days, period.prev.from, period.prev.through, basis)
    if (!cur.logged && !prev.logged) continue
    const fig = trendFigure(t, basis)
    const mean = basis.mode === 'mean'
    const a = mean ? cur.mean : cur.total
    const b = mean ? prev.mean : prev.total
    const said = (x) => fig.text(x, { mean })
    let change
    let direction
    let rel
    if (cur.logged && prev.logged) {
      const words = changeWords(basis, fig, a, b)
      if (words === 'About the same') {
        change = words
        direction = 'same'
        rel = 0
      } else {
        change = `${words} ${period.prev.than}`
        direction = a > b ? 'up' : 'down'
        rel = Math.abs(a - b) / Math.max(Math.abs(a), Math.abs(b), 1e-9)
      }
    } else if (cur.logged) {
      // Nothing in the stretch before: new when it began inside the period;
      // else what adds up is that much more than none, and a reading has
      // nothing to be higher or lower than.
      const began = firstDayOf(days) >= period.from
      const more = !began && !mean ? changeWords(basis, fig, a, 0) : ''
      change = began ? period.newWord : more && more !== 'About the same' ? `${more} ${period.prev.than}` : period.prev.nothing
      direction = began ? 'new' : 'up'
      rel = 1
    } else {
      change = `${period.current ? 'Nothing so far' : 'Nothing'}, ${said(b)} ${period.prev.by}`
      direction = 'gone'
      rel = 1
    }
    const now = runningLine(days, period.from, period.through, basis)
    const was = runningLine(days, period.prev.from, period.prev.to, basis)
    const all = [...now, ...was].filter((x) => x != null).map((x) => fig.axis(x))
    const hi = all.length ? Math.max(...all) : 1
    const lo = mean && all.length ? Math.min(...all) : 0
    const figure = cur.logged ? fig.parts(a, { mean }) : mean ? { value: '', unit: '' } : fig.parts(0)
    const reads = cur.logged ? `${figure.value}${figure.unit ? ` ${figure.unit}` : ''}${mean ? ' on average' : ''}` : ''
    rows.push({
      ...base,
      pending: false,
      figure,
      change,
      direction,
      rel,
      spark: { now: now.map((x) => (x == null ? null : fig.axis(x))), before: was.map((x) => (x == null ? null : fig.axis(x))), lo, hi: hi > lo ? hi : lo + 1 },
      label: `${named}, ${period.said}: ${[reads, change].filter(Boolean).join('. ')}.`,
    })
  }
  return rows.sort((x, y) => y.rel - x.rel || x.name.localeCompare(y.name))
}

/* ==========================================================================
   Your week
   ========================================================================== */

/** How many weeks back Your week reads. */
export const WEEK_GRID_WEEKS = 12
/** The days Your week needs behind it before it names a fullest and a thinnest weekday: three weeks. */
export const WEEK_GRID_MIN_DAYS = 21

const stepOf = (share) => (share <= 0 ? 0 : share <= 0.25 ? 1 : share <= 0.5 ? 2 : share <= 0.75 ? 3 : 4)

/**
 * Your week: each tracker against the days of the week, by how often that
 * day held something over the last 12 weeks (or since the tracker began).
 *
 *   { rows: [{ uri, tracker, name, cells: [{ step, share, text }] }],
 *     since, sentence, label }
 *
 * `cells` run Monday to Sunday: `step` 0 (never) to 4 (nearly always),
 * `text` "9 of 12 weeks" ("Not yet" for a weekday the tracker hasn't seen).
 * `since` names the stretch ("The last 12 weeks", "Since 3 Aug"); `sentence`
 * says which day is fullest and which thinnest across the rows, or that
 * they are about even ('' under WEEK_GRID_MIN_DAYS days; a day is named
 * only where some row shades the two differently). null with no tracker
 * that has anything in the stretch.
 */
export function weekGrid(trackers, entriesByTracker, { now = new Date(), weeks = WEEK_GRID_WEEKS, basisOf = (t) => trendBasis(t), waits = () => false } = {}) {
  const today = startOfDay(now)
  const todayKey = dayKey(today)
  const start = addDays(mondayOf(today), -7 * (weeks - 1))
  const rows = []
  let earliest = null
  for (const t of trackers || []) {
    const basis = basisOf(t)
    if (!basis || waits(t)) continue
    const days = dayTotals(t, entriesByTracker?.[t.uri] || [], basis)
    const first = firstDayOf(days)
    if (!first) continue
    const began = parseDayKey(first) > start ? parseDayKey(first) : start
    const hit = Array(7).fill(0)
    const possible = Array(7).fill(0)
    let any = false
    for (let d = new Date(began); dayKey(d) <= todayKey; d = addDays(d, 1)) {
      const wd = weekdayOf(d)
      possible[wd] += 1
      if (days.has(dayKey(d))) {
        hit[wd] += 1
        any = true
      }
    }
    if (!any) continue
    if (!earliest || began < earliest) earliest = began
    rows.push({
      uri: t.uri,
      tracker: t,
      name: nameOf(t),
      cells: hit.map((h, i) => {
        const share = possible[i] ? h / possible[i] : 0
        return { step: possible[i] ? stepOf(share) : 0, share, text: possible[i] ? `${formatNum(h)} of ${formatNum(possible[i])} ${possible[i] === 1 ? 'week' : 'weeks'}` : 'Not yet' }
      }),
    })
  }
  if (!rows.length) return null
  const col = Array.from({ length: 7 }, (_, i) => rows.reduce((n, r) => n + r.cells[i].share, 0) / rows.length)
  const top = Math.max(...col)
  const low = Math.min(...col)
  const best = col.indexOf(top)
  const worst = col.lastIndexOf(low)
  // A weekday is named only once there are weeks to go by: one week's Wednesday is a day, not a habit.
  const spanDays = earliest ? daysBetween(earliest, today) + 1 : 0
  // And only where the grid shows it: the two days named differ in some
  // row's shade, so the sentence never names a fullest day over squares
  // that all look the same (7 weeks of 8 and 8 of 8 are one step).
  const shown = rows.some((r) => r.cells[best].step !== r.cells[worst].step)
  const sentence =
    spanDays < WEEK_GRID_MIN_DAYS
      ? ''
      : top - low < 0.12 || !shown
        ? 'Your days are about even across the week.'
        : `${WEEKDAY_PLURALS[best]} are your fullest day. ${WEEKDAY_PLURALS[worst]} are the thinnest.`
  const since = daysBetween(start, earliest) <= 0 ? `The last ${weeks} weeks` : `Since ${dayMonth(earliest, now)}`
  return { rows, since, sentence, label: `How often each day of the week held something, ${since[0].toLowerCase()}${since.slice(1)}` }
}

/* ==========================================================================
   Seen together
   ========================================================================== */

/** How many days each side needs before two trackers are compared. */
export const TOGETHER_MIN_DAYS = 5

/**
 * The two trackers Seen together opens on when none are picked: the first
 * a rating (a mood) where there is one, else another reading (a weight),
 * else the tracker with the most days; the second the other tracker the
 * first differs most with, days with it against days without, weighed by
 * how many days the smaller side has (else the one whose days split most
 * evenly, while no pair has enough days yet). `[a, b]` (either may be null
 * with fewer than two trackers that have days).
 */
export function togetherDefaults(trackers, entriesByTracker, { now = new Date(), basisOf = (t) => trendBasis(t), waits = () => false } = {}) {
  const today = dayKey(now)
  const list = []
  for (const t of trackers || []) {
    const basis = basisOf(t)
    if (!basis || waits(t)) continue
    const days = dayTotals(t, entriesByTracker?.[t.uri] || [], basis)
    if (days.size >= TOGETHER_MIN_DAYS) list.push({ t, basis, days, first: firstDayOf(days) })
  }
  if (list.length < 2) return [list[0]?.t || null, null]
  const a = list.find((x) => x.basis.rating) || list.find((x) => x.basis.mode === 'mean') || [...list].sort((x, y) => y.days.size - x.days.size)[0]
  let b = null
  let score = -1
  let even = null
  let evenScore = -1
  for (const x of list) {
    if (x === a) continue
    const from = x.first > a.first ? x.first : a.first
    const span = daysBetween(parseDayKey(from), parseDayKey(today)) + 1
    let withB = 0
    for (const k of x.days.keys()) if (k >= from && k <= today) withB += 1
    const split = Math.min(withB, span - withB)
    if (split > evenScore) {
      evenScore = split
      even = x
    }
    const sides = togetherSides(a.days, x.days, a.basis, from, today)
    if (sides[0].n < TOGETHER_MIN_DAYS || sides[1].n < TOGETHER_MIN_DAYS) continue
    const m1 = sides[0].total / sides[0].n
    const m2 = sides[1].total / sides[1].n
    const rel = Math.abs(m1 - m2) / Math.max(Math.abs(m1), Math.abs(m2), 1e-9)
    const sc = rel * Math.sqrt(Math.min(sides[0].n, sides[1].n))
    if (sc > score) {
      score = sc
      b = x
    }
  }
  return [a.t, (b || even)?.t || null]
}

// A's days split by whether B's days hold them: [with, without], each
// `{ n, total }`. A reading counts only the days it was taken; what adds up
// counts every day, one without it as none.
function togetherSides(daysA, daysB, basisA, from, to) {
  const mean = basisA.mode === 'mean'
  const sides = [
    { n: 0, total: 0 },
    { n: 0, total: 0 },
  ]
  for (let d = parseDayKey(from); dayKey(d) <= to; d = addDays(d, 1)) {
    const k = dayKey(d)
    const side = sides[daysB.has(k) ? 0 : 1]
    const day = daysA.get(k)
    if (mean) {
      if (!day) continue
      side.n += 1
      side.total += dayValue(day, basisA)
    } else {
      side.n += 1
      if (day) side.total += dayValue(day, basisA)
    }
  }
  return sides
}

/**
 * One tracker on the days with another, and on the days without:
 *
 *   { ready, headline, rows: [{ label, value, text }], max, note, label }
 *
 * `a` is what is read, `b` what splits the days. A reading (a mood) is
 * averaged over the days it was taken; what adds up (kilometres, minutes,
 * entries) is averaged over every day, a day without it counting as none; a
 * yes/no reads as how often it was done. Counted since both trackers had
 * begun. Two sides within 5% of each other (5 points for how often, a
 * twentieth of a rating's scale) read as about the same. With fewer than TOGETHER_MIN_DAYS days on either side it isn't
 * `ready` and `headline` says what it needs. `note` always ends by saying
 * what this can't show: that one causes the other. null when either tracker
 * has nothing to read, or they are the same one.
 */
export function seenTogether(a, b, entriesA, entriesB, { now = new Date(), basisA = trendBasis(a), basisB = trendBasis(b) } = {}) {
  if (!a || !b || a.uri === b.uri || !basisA || !basisB) return null
  const daysA = dayTotals(a, entriesA, basisA)
  const daysB = dayTotals(b, entriesB, basisB)
  if (!daysA.size || !daysB.size) return null
  const first = [firstDayOf(daysA), firstDayOf(daysB)].sort()[1]
  const today = dayKey(now)
  const mean = basisA.mode === 'mean'
  const done = basisA.kind === 'done'
  const [withB, without] = togetherSides(daysA, daysB, basisA, first, today)
  const A = nameOf(a)
  const B = nameOf(b)
  const since = dayMonth(parseDayKey(first), now)
  if (withB.n < TOGETHER_MIN_DAYS || without.n < TOGETHER_MIN_DAYS) {
    const need = `It takes ${TOGETHER_MIN_DAYS} days with ${B} and ${TOGETHER_MIN_DAYS} without`
    return {
      ready: false,
      headline: 'Not enough days yet to compare.',
      rows: [],
      max: 0,
      note: mean ? `${need}, each with ${A} logged. So far: ${formatNum(withB.n)} and ${formatNum(without.n)}.` : `${need}. So far: ${formatNum(withB.n)} and ${formatNum(without.n)}.`,
      label: '',
    }
  }
  const fig = trendFigure(a, basisA)
  const m1 = tidy(withB.total / withB.n)
  const m2 = tidy(without.total / without.n)
  const pct = (x) => `${formatNum(Math.round(x * 100))}%`
  const text = (x) => (done ? pct(x) : fig.text(x, { mean: true }))
  const t1 = text(m1)
  const t2 = text(m2)
  // Close enough to call the same: within 5 points for how often, a
  // twentieth of a rating's scale, 5% otherwise.
  const r = a.value?.rating
  const scale = basisA.rating && Number(r?.max) > Number(r?.min) ? Number(r.max) - Number(r.min) : null
  const gap = Math.abs(m1 - m2)
  const close = done ? gap < 0.05 : scale ? gap < 0.05 * scale : gap <= 0.05 * Math.max(Math.abs(m1), Math.abs(m2))
  let headline
  if (t1 === t2 || close) headline = done ? `${A} is done about as often with ${B} as without.` : `${A} is about the same with ${B} as without.`
  else if (done) headline = `${A} is done ${m1 > m2 ? 'more' : 'less'} often on days with ${B}.`
  else headline = `${A} is ${m1 > m2 ? 'higher' : 'lower'} on days with ${B}.`
  const what = done ? `How often ${A} was done` : mean ? `Average ${A}` : `${A} a day`
  const v1 = done ? m1 * 100 : fig.axis(m1)
  const v2 = done ? m2 * 100 : fig.axis(m2)
  const rows = [
    { label: `Days with ${B}`, value: v1, text: t1 },
    { label: 'Other days', value: v2, text: t2 },
  ]
  return {
    ready: true,
    headline,
    rows,
    max: Math.max(v1, v2),
    note: `${what} over ${formatNum(withB.n)} days with ${B} and ${formatNum(without.n)} others, since ${since}. It shows they move together, not that one causes the other.`,
    label: `${what}: ${t1} on days with ${B}, ${t2} on other days.`,
  }
}

/** The line at the foot of the page: who sees it and where it is worked out. */
export function insightsFootLine({ anyPrivate = false } = {}) {
  return `Only you see this page. It is worked out on this device from what you’ve logged${anyPrivate ? ', private trackers included' : ''}, and none of it is saved or sent anywhere.`
}

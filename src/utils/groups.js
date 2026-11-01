// Groups and challenges (pure): the words and decisions behind D12 (Groups and
// challenges), D13 (a challenge), D14 (joining one) and starting one (plan
// P5.3, P5.4, P6.10).
//
// Nothing here derives a goal: `utils/goals.js` (through the store's
// `challengeSelfProgress` and `utils/challenge.js#challengeProgressFor`) owns
// that. This module turns a challenge record, a goal status and a board of
// statuses into what the screens print, and builds the record a new challenge
// writes:
//
//   - when it runs, in local days ("13 days left", "Ends Saturday 31 October");
//   - its rule in words ("Most km in October", "Reach 100 km between 1 and 30
//     November", "Every day in October");
//   - ranks, never names (spec 2.5): "3rd of 6", "4.4 km to 2nd";
//   - your standing when there is no board yet ("47.6 km", "17 of 18 days");
//   - joining (decision D-3): your compatible tracker by default, else a copy,
//     each with why, and the one public sentence;
//   - a group's combined total without a target (decision D-9);
//   - the two kinds of group (D-24): their order in a list, who a page lists
//     (joined, and added but not joined), what you hold in one, and what
//     Invite does in each;
//   - starting one: the kinds from scratch, how it is won, the dates, and the
//     `createChallenge` fields.
//
// Copy follows spec §7: sentence case, no em dashes, units after values,
// durations as "1h 06m", dates in the reader's locale.

import { APP_NAME } from '../constants/app.js'
import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { LABEL_IDS, labelOf } from './labels.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, parseDayKey } from './dates.js'
import { fromStored, toStored } from './scale.js'
import { CHALLENGE_SUBSTRATES, compatibleTrackers, goalAggregation, templateFromTracker } from './challenge.js'
import { groupKindOf, parseSpaceUri, spaceOfUri } from './spaceUri.js'

/* ==========================================================================
   Small words
   ========================================================================== */

/** 1 → "1st", 2 → "2nd", 11 → "11th", 23 → "23rd". */
export function ordinal(n) {
  const i = Math.trunc(Number(n))
  if (!Number.isFinite(i)) return ''
  const t = i % 100
  if (t >= 11 && t <= 13) return `${i}th`
  const last = i % 10
  return `${i}${last === 1 ? 'st' : last === 2 ? 'nd' : last === 3 ? 'rd' : 'th'}`
}

const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`

/** "6 people", "1 person". */
export const peopleWords = (n) => plural(n, 'person', 'people')

/** "3 members". */
export const memberWords = (n) => plural(n, 'member')

/** "1.2k" for a joined count on a card; exact below a thousand. */
export function joinedCount(n) {
  const x = Math.max(0, Math.trunc(Number(n) || 0))
  if (x < 1000) return String(x)
  const k = x / 1000
  return `${k >= 10 ? Math.round(k) : Math.round(k * 10) / 10}k`
}

/* ==========================================================================
   When it runs (local days)
   ========================================================================== */

/**
 * The day a challenge's datetime names, 'YYYY-MM-DD', or '': the date part as
 * written. A challenge's window is calendar days, the same for everyone ("1 to
 * 31 October"), and every reader takes the date part: the scoring
 * (utils/challenge.js#challengeProgressFor slices it) and the AppView's board
 * (sql/020 casts it with `::date`). Reading it as an instant in the viewer's
 * zone would move it a day in UTC+12 and beyond.
 */
export const dayOf = (iso) => {
  const m = /^(\d{4}-\d{2}-\d{2})/.exec(String(iso || ''))
  return m ? m[1] : ''
}

/** A day key as the datetime a challenge stores: noon UTC on that date, so its date part is the day in every reader and every zone. */
export function dayIso(key) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(key || ''))) return undefined
  const d = new Date(`${key}T12:00:00.000Z`)
  return Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== key ? undefined : d.toISOString()
}

/**
 * 'upcoming' | 'active' | 'ended', by local days: a challenge runs all of its
 * first and last day (utils/challenge.js#challengeLifecycle compares instants,
 * and a challenge stores local noon, so it would end at noon on its last day).
 */
export function phaseOf(v, now = new Date()) {
  const today = dayKey(now)
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  if (start && today < start) return 'upcoming'
  if (end && today > end) return 'ended'
  return 'active'
}

const MS_DAY = 86400000
const daysBetween = (a, b) => Math.round((parseDayKey(b) - parseDayKey(a)) / MS_DAY)

/**
 * The window in whole local days: `{ total, elapsed, left, startsIn }`. `left`
 * counts the days after today ("13 days left" on the 18th of a month ending
 * on the 31st); `elapsed` includes today, clamped to the window.
 */
export function windowDays(v, now = new Date()) {
  const today = dayKey(now)
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  const startsIn = start && today < start ? daysBetween(today, start) : null
  if (!start || !end || end < start) return { total: null, elapsed: null, left: end && today <= end ? daysBetween(today, end) : null, startsIn }
  const total = daysBetween(start, end) + 1
  const elapsed = Math.max(0, Math.min(total, daysBetween(start, today) + 1))
  const left = Math.max(0, daysBetween(today, end))
  return { total, elapsed, left, startsIn }
}

/** "13 days left", "Ends today", "Starts tomorrow", "Starts in 2 days", "Ended"; '' when the window can't say. */
export function whenWords(v, now = new Date()) {
  const phase = phaseOf(v, now)
  const w = windowDays(v, now)
  if (phase === 'upcoming') return w.startsIn === 1 ? 'Starts tomorrow' : w.startsIn != null ? `Starts in ${plural(w.startsIn, 'day')}` : 'Starts soon'
  if (phase === 'ended') return 'Ended'
  if (w.left == null) return ''
  return w.left === 0 ? 'Ends today' : `${plural(w.left, 'day')} left`
}

const fmtDay = (key, opts) => {
  if (!key) return ''
  try {
    return parseDayKey(key).toLocaleDateString(undefined, opts)
  } catch {
    return key
  }
}
/** "Saturday 31 October" (the reader's locale). */
export const longDay = (key) => fmtDay(key, { weekday: 'long', day: 'numeric', month: 'long' })
/** "31 October". */
export const dayMonth = (key) => fmtDay(key, { day: 'numeric', month: 'long' })
/** "October". */
export const monthOf = (key) => fmtDay(key, { month: 'long' })

/** Does the window cover exactly one calendar month (1 October to 31 October)? */
export function wholeMonth(v) {
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  if (!start || !end || start.slice(0, 7) !== end.slice(0, 7) || !start.endsWith('-01')) return false
  const d = parseDayKey(end)
  const next = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1)
  return next.getDate() === 1
}

/* ==========================================================================
   The rule in words
   ========================================================================== */

const clamp6 = (s) => Math.max(0, Math.min(6, Math.trunc(Number(s) || 0)))
const tpl = (v) => v?.template || {}
const unitOf = (v) => String(tpl(v).unit || '').trim()

/**
 * How a challenge's figures are written: time as a duration ("1h 06m"),
 * a number at its template's decimals ("52.0"), counts plainly. `kind` is the
 * status type the figure belongs to; a streak's figure is a count of days.
 */
export function fmtFor(v, kind) {
  const substrate = v?.substrate
  if (kind === 'streak' || kind === 'days') return (n) => formatNum(Math.round(Number(n) || 0))
  if (substrate === 'time') return (n) => formatDurationPadded(Number(n) || 0)
  if (substrate === 'number') {
    const scale = Math.min(3, clamp6(tpl(v).scale))
    return (n) => (Number.isFinite(Number(n)) ? Number(n).toLocaleString(undefined, { minimumFractionDigits: scale, maximumFractionDigits: scale }) : '')
  }
  return (n) => formatNum(Number(n) || 0)
}

const countsEntries = (v) => v?.substrate === 'list' || v?.substrate === 'dataset' || v?.goal?.basis === 'count'

// A stored target as words: "100 km", "10h", "30 entries".
function targetWords(v) {
  const g = v?.goal || {}
  const raw = Number(g.targetValue)
  if (!Number.isFinite(raw) || raw <= 0) return ''
  if (countsEntries(v)) return plural(Math.trunc(raw), v?.substrate === 'dataset' ? 'row' : 'entry', v?.substrate === 'dataset' ? 'rows' : 'entries')
  if (v?.substrate === 'time') return formatDurationPadded(raw)
  const real = fromStored(raw, clamp6(tpl(v).scale))
  const u = unitOf(v)
  return `${formatNum(real)}${u ? ` ${u}` : ''}`
}

/** Has the goal a real target (a reach or a limit with a figure above 0)? */
export const hasTarget = (v) => Number(v?.goal?.targetValue) > 0

function cadenceWords(cadence = {}) {
  const freq = cadence.frequency || 'daily'
  const times = Math.max(1, Math.trunc(Number(cadence.timesPerPeriod) || 1))
  const per = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }[freq] || 'day'
  if (times > 1) return `${times} times a ${per}`
  return per === 'day' ? 'Every day' : `Every ${per}`
}

/**
 * What wins, in words: "Most km", "Reach 100 km", "Every day", "Most time",
 * "Most entries", "Highest average", "Most steps done", "Track together".
 */
export function whatWords(v) {
  if (!v) return 'Track together'
  if (v.substrate === 'project') return 'Most steps done'
  const g = v.goal
  if (!g?.type) return 'Track together'
  const u = unitOf(v)
  if (g.type === 'streak') return cadenceWords(g.cadence)
  if (g.type === 'reach') {
    const down = g.direction === 'decrease'
    if (hasTarget(v)) return `${down ? 'Get down to' : 'Reach'} ${targetWords(v)}`
    if (g.aggregation === 'mean' && !countsEntries(v)) return down ? 'Lowest average' : 'Highest average'
    if (down) return u ? `Least ${u}` : 'Lowest total'
    if (countsEntries(v)) return v.substrate === 'dataset' ? 'Most rows' : 'Most entries'
    if (v.substrate === 'time') return 'Most time'
    if (tpl(v).inputMethod === 'toggle') return 'Most days'
    return u ? `Most ${u}` : 'Most in total'
  }
  if (g.type === 'limit') {
    if (!hasTarget(v)) return 'Most days without'
    const per = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }[g.cadence?.frequency] || 'day'
    return `Under ${targetWords(v)} a ${per}`
  }
  if (g.type === 'range') return 'Stay in range'
  return 'Track together'
}

/**
 * The rule with its window: "Most km in October", "Reach 100 km between 1 and
 * 30 November" (a target reads its bounds, as D14 draws it), "Every day from
 * 3 to 17 October", "Most km until 31 October".
 */
export function ruleLine(v) {
  const what = whatWords(v)
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  if (start && end) {
    if (wholeMonth(v) && !hasTarget(v)) return `${what} in ${monthOf(start)}`
    const sameMonth = start.slice(0, 7) === end.slice(0, 7)
    const from = sameMonth ? String(parseDayKey(start).getDate()) : dayMonth(start)
    return `${what} between ${from} and ${dayMonth(end)}`
  }
  if (end) return `${what} until ${dayMonth(end)}`
  if (start) return `${what} from ${dayMonth(start)}`
  return what
}

/**
 * D13's line under the name: "Most km in October. Ends Saturday 31 October."
 * Each date is said once (spec 7): the second sentence carries the day that
 * matters now (when it starts, ends or ended), so the rule names only the
 * other end: "Reach 400 km from 20 September. Ends Tuesday 20 October.",
 * "Reach 100 km in November. Starts Sunday 1 November."
 */
export function ruleSentence(v, now = new Date()) {
  const phase = phaseOf(v, now)
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  const what = whatWords(v)
  const month = start && end && wholeMonth(v) ? ` in ${monthOf(start)}` : ''
  if (phase === 'upcoming' && start) return `${what}${month || (end ? ` until ${dayMonth(end)}` : '')}. Starts ${longDay(start)}.`
  if (end) return `${what}${month || (start ? ` from ${dayMonth(start)}` : '')}. ${phase === 'ended' ? 'Ended' : 'Ends'} ${longDay(end)}.`
  return `${ruleLine(v)}.`
}

/**
 * D12's row subtitle, "Most km in October · 13 days left", in its two parts
 * (screens/groups/ChallengeLine.jsx keeps the time whole on its line):
 * `{ rule, when, words }`, `words` being the line as it reads.
 */
export function rowLine(v, now = new Date()) {
  const rule = ruleLine(v)
  const when = whenWords(v, now)
  return { rule, when, words: [rule, when].filter(Boolean).join(' · ') }
}

/* ==========================================================================
   Colour and icon
   ========================================================================== */

// A stable label for a challenge nobody's tracker colours: the same challenge
// always reads the same.
function hashLabel(key) {
  let h = 0
  for (const ch of String(key || '')) h = (h * 31 + ch.charCodeAt(0)) >>> 0
  return LABEL_IDS[h % LABEL_IDS.length]
}

/**
 * The label a challenge paints with: its own `color` (or its template's),
 * else the tracker you count it with (D12, D13: Autumn kilometres wears Run's
 * brick), else a stable pick from its address.
 */
export function challengeColor(challenge, tracker = null) {
  const v = challenge?.value || {}
  return labelOf(v.color) || labelOf(tpl(v).color) || (tracker ? labelOf(tracker) || 'grey' : hashLabel(challenge?.uri || v.name))
}

/**
 * The tracker a challenge takes its colour from: the one you count it with,
 * else the first of yours that could count (so it keeps its colour when you
 * leave), else none.
 */
export function colorTrackerFor(challenge, tracker, trackers, spaceOf) {
  if (tracker) return tracker
  if (!challenge?.value?.substrate) return null
  return compatibleTrackers(challenge, trackers, spaceOf)[0] || null
}

/** The glyph a challenge row leads with: a trophy for a race, the tracker's own for a streak (D12). */
export function challengeGlyph(v, trackerGlyph = null) {
  return v?.goal?.type === 'streak' && trackerGlyph ? trackerGlyph : 'trophy'
}

/* ==========================================================================
   Ranks, not names (spec 2.5)
   ========================================================================== */

/** How a board orders: 'desc' (most first), 'asc' (least first) or 'progress'. */
export function rankOrder(v) {
  const g = v?.goal
  if (!g?.type || v?.substrate === 'project') return 'desc'
  if (g.type === 'limit') return hasTarget(v) ? 'asc' : 'desc'
  if (g.type === 'reach' && g.direction === 'decrease') return 'asc'
  if (g.type === 'range') return 'progress'
  return 'desc'
}

const num = (x) => (Number.isFinite(Number(x)) && x !== null && x !== undefined && x !== '' ? Number(x) : null)

/**
 * A standing's figure as a number, or null when there is none: nothing
 * logged yet (goals.js gives `current: null`), '' or not a number. Never 0
 * for a missing reading (`Number(null)` is 0), so a reach goal with nothing
 * logged reads nothing, not "0 kg".
 */
export const readingOf = num

/**
 * The rows of a board that can be ranked out loud (useChallengeBoard's or
 * useGroupBoard's `{ ranked, partial }`): all of them on a whole board, none
 * on one some members' servers didn't answer for. A rank, a lead ("4.4 km
 * to 2nd") or a total over a partial board would be over the members heard
 * from only, so a screen states your own figure instead (architecture rule
 * 9: a partial read is never read as everyone).
 */
export function rankedBoard(board) {
  return board && !board.partial ? board.ranked || [] : []
}

/**
 * Rank a board: rows `[{ id, current, progress?, you? }]` (real numbers) →
 * a sorted copy, each with `rank` (ties share one, as "1, 2, 2, 4"). Rows
 * with nothing to read go last.
 */
export function rankRows(rows, v) {
  const order = rankOrder(v)
  const key = (r) => (order === 'progress' ? num(r.progress) : num(r.current))
  const sorted = (rows || [])
    .map((r, i) => ({ r, i }))
    .sort((a, b) => {
      const ka = key(a.r)
      const kb = key(b.r)
      if (ka == null && kb == null) return a.i - b.i
      if (ka == null) return 1
      if (kb == null) return -1
      if (ka === kb) return a.i - b.i
      return order === 'asc' ? ka - kb : kb - ka
    })
    .map((x) => x.r)
  let rank = 0
  let prev
  return sorted.map((r, i) => {
    const k = key(r)
    if (i === 0 || k !== prev || k == null) rank = i + 1
    prev = k
    return { ...r, rank }
  })
}

/**
 * The gap in ranks, never names: "4.4 km to 2nd", "6.3 km ahead of 2nd",
 * "Level with 2nd", "Level with 1st" when everyone shares 1st; '' alone or not
 * on the board.
 */
export function gapWords(ranked, v, fmt = fmtFor(v), unit = unitOf(v)) {
  const rows = ranked || []
  const i = rows.findIndex((r) => r.you)
  if (i < 0) return ''
  const mine = num(rows[i].current)
  if (mine == null) return ''
  const u = unit && v?.substrate !== 'time' ? ` ${unit}` : ''
  if (rows[i].rank === 1) {
    const next = rows.find((r, j) => j !== i && r.rank > 1) || rows.find((r, j) => j !== i)
    if (!next) return ''
    const gap = Math.abs(mine - (num(next.current) ?? 0))
    return gap > 0 && next.rank > 1 ? `${fmt(gap)}${u} ahead of ${ordinal(next.rank)}` : `Level with ${ordinal(next.rank)}`
  }
  const above = [...rows.slice(0, i)].reverse().find((r) => r.rank < rows[i].rank)
  if (!above) return ''
  const gap = Math.abs((num(above.current) ?? 0) - mine)
  return gap > 0 ? `${fmt(gap)}${u} to ${ordinal(above.rank)}` : `Level with ${ordinal(above.rank)}`
}

/* ==========================================================================
   Your standing without a board
   ========================================================================== */

/**
 * The days you logged inside the window, up to today, out of the days so far:
 * `{ done, of }`. A recorded miss (a 0) is not a day logged; a row, a note or
 * a session is.
 */
export function daysLogged(entries, v, now = new Date(), { misses = false } = {}) {
  const today = dayKey(now)
  const start = dayOf(v?.startDate) || '0000-00-00'
  const end = dayOf(v?.endDate) || '9999-12-31'
  const last = today < end ? today : end
  const days = new Set()
  for (const e of entries || []) {
    const d = e?.value?.date
    if (!d || d < start || d > last) continue
    const val = e.value.value
    // `misses`: count a day with any entry, as the AppView's board does (sql/020's days_logged).
    if (!misses && val != null && Number(val) <= 0) continue
    days.add(d)
  }
  const w = windowDays(v, now)
  return { done: days.size, of: w.elapsed ?? days.size }
}

/**
 * What a row and the hero read for you: `{ strong, rest }`.
 *   - on a board: your rank, "3rd" "of 6";
 *   - a streak challenge: the days you logged, "17" "of 18 days";
 *   - a target: "47.6" "of 100 km"; no target: "47.6" "km".
 * Null when there is nothing to read (not joined, nothing loaded).
 */
export function standingFor({ v, status = null, board = null, entries = null, now = new Date() } = {}) {
  const you = (board || []).find((r) => r.you)
  if (you && board.length > 1) return { strong: ordinal(you.rank), rest: `of ${board.length}`, kind: 'rank' }
  if (v?.goal?.type === 'streak' && entries) {
    const { done, of } = daysLogged(entries, v, now)
    return { strong: String(done), rest: `of ${plural(of, 'day')}`, kind: 'days' }
  }
  if (!status || status.indeterminate) return null
  if (v?.substrate === 'project') {
    if (!Number.isFinite(Number(status.current))) return null
    return { strong: String(status.current), rest: `of ${plural(Number(status.target) || 0, 'step')}`, kind: 'steps' }
  }
  const cur = num(status.current)
  if (cur == null) return null
  const fmt = fmtFor(v, status.type)
  const unit = v?.substrate === 'time' ? '' : unitOf(v) || (countsEntries(v) ? (v?.substrate === 'dataset' ? 'rows' : 'entries') : '')
  if (hasTarget(v) && status.type === 'reach') {
    // The target as the rule writes it ("of 400 km", not "of 400.0 km"): a
    // figure you reach shows its decimals, the round goal doesn't.
    const tgt = num(status.target) ?? 0
    return { strong: fmt(cur), rest: `of ${v?.substrate === 'number' ? formatNum(tgt) : fmt(tgt)}${unit ? ` ${unit}` : ''}`, kind: 'target' }
  }
  return { strong: fmt(cur), rest: unit, kind: 'total' }
}

/**
 * What the AppView's public board (sql/020) measures for a challenge, when it
 * measures what this app scores you by: 'total' (the window's sum: a reach
 * that adds up, a list's entries), 'days' (a streak, read as the days logged)
 * or null. Null (a mean, a latest value, a limit, a range, time, a dataset, a
 * project, no goal) means the view would rank a different figure than yours,
 * so the challenge shows your own figure until a later migration scores it.
 */
export function boardMeasure(v) {
  const g = v?.goal
  if (!g?.type || (v.substrate !== 'number' && v.substrate !== 'list')) return null
  if (g.type === 'streak') return 'days'
  if (g.type !== 'reach') return null
  if (v.substrate === 'list') return !g.aggregation || g.aggregation === 'sum' || g.basis === 'count' ? 'total' : null
  return g.aggregation === 'sum' && g.basis !== 'count' ? 'total' : null
}

/**
 * Your figure on the AppView's board, measured the way it measures everyone:
 * the window's total (your goal status's `current`), or the days you logged
 * in the window. Null when there is no board measure or nothing to read.
 */
export function boardSelfValue(v, { status = null, entries = null, now = new Date() } = {}) {
  const m = boardMeasure(v)
  if (m === 'days') return entries ? daysLogged(entries, v, now, { misses: true }).done : null
  if (m === 'total') return status && !status.indeterminate ? num(status.current) : null
  return null
}

/** A board row's figure ("47.6", "1h 06m", "12"), from its status. */
export function boardValue(v, status) {
  const cur = num(status?.current)
  if (cur == null) return ''
  return fmtFor(v, status?.type)(cur)
}

/**
 * D13's eyebrow: "Public challenge · 6 people", "Private group · 3 people";
 * a group host's group its admins opened to anyone (`open`) is a "Group".
 */
export function eyebrowFor({ space = false, open = false, visibility, count = null } = {}) {
  const what = space ? (open ? 'Group' : 'Private group') : visibility === 'unlisted' ? 'Challenge by link' : 'Public challenge'
  return count ? `${what} · ${peopleWords(count)}` : what
}

// What each person's figure on a board is, as the goal scores it: a reach
// goal's aggregation as goals.js reads it (challenge.js#goalAggregation: one
// with none is the latest reading, a list or game reach or a count always a
// sum), else the goal's own word.
const figureOf = (v) => (v?.goal?.type === 'reach' ? goalAggregation(v.goal, v.substrate) : v?.goal?.aggregation || null)

/**
 * The note under a board: "Totals in km, from each person's tracker for this
 * challenge." `days`: the board counts the days logged (the AppView's board
 * for a streak), not the current run. A figure that isn't a sum says what it
 * is ("Averages in km" for a goal on the mean of the days logged, "Latest
 * figures in kg" on the latest), never a total.
 */
export function boardNote(v, { days = false } = {}) {
  const g = v?.goal
  const u = unitOf(v)
  const agg = figureOf(v)
  const figures = agg === 'mean' ? 'Averages' : agg === 'latest' ? 'Latest figures' : 'Totals'
  const what =
    v?.substrate === 'project'
      ? 'Steps done'
      : g?.type === 'streak'
        ? days
          ? 'Days logged'
          : 'Streaks in days'
        : v?.substrate === 'time'
          ? `${figures} in hours and minutes`
          : countsEntries(v)
            ? 'Entries'
            : u
              ? `${figures} in ${u}`
              : figures
  return `${what}, from each person’s tracker for this challenge.`
}

/* ==========================================================================
   A group's combined total (decision D-9: no shared target)
   ========================================================================== */

/**
 * "361 km together", "12h 40m together", "48 entries together"; '' when it
 * can't be summed: a streak, a range, a project's steps, and a figure that
 * isn't a total (an average, or the latest weigh-in: two people's latest
 * weights added up are no figure of anything).
 */
export function togetherWords(rows, v) {
  const agg = figureOf(v)
  if (!v || v.goal?.type === 'streak' || v.goal?.type === 'range' || agg === 'mean' || agg === 'latest' || v.substrate === 'project') return ''
  const vals = (rows || []).map((r) => num(r.status?.current ?? r.current)).filter((n) => n != null)
  if (!vals.length) return ''
  const sum = vals.reduce((a, b) => a + b, 0)
  const fmt = fmtFor(v, 'reach')
  const u = v.substrate === 'time' ? '' : unitOf(v) || (countsEntries(v) ? 'entries' : '')
  const figure = v.substrate === 'number' ? formatNum(Math.round(sum)) : fmt(sum)
  return `${figure}${u ? ` ${u}` : ''} together`
}

/* ==========================================================================
   Naming a group to choose it
   ========================================================================== */

const TID_CHARS = '234567abcdefghijklmnopqrstuvwxyz'

/** When a TID record key was made (ms since 1970), or null for anything that isn't one. */
export function tidTime(key) {
  const k = String(key || '')
  if (!/^[2-7a-z]{13}$/.test(k)) return null
  let n = 0n
  for (const c of k) n = (n << 5n) | BigInt(TID_CHARS.indexOf(c))
  const ms = Number(n >> 10n) / 1000
  return Number.isFinite(ms) && ms > 0 ? Math.floor(ms) : null
}

/**
 * Your groups as choices, each named so no two read the same: its name, else
 * "A private group"; where two would read the same, the day each was made
 * ("Crew, made 3 October", from its TID key), else a number.
 *   groups: [{ uri, name, skey? }] → [{ value: uri, label }]
 */
export function groupChoices(groups = []) {
  const base = (g) => String(g?.name || '').trim() || 'A private group'
  const counts = new Map()
  for (const g of groups) counts.set(base(g), (counts.get(base(g)) || 0) + 1)
  const made = (g) => {
    const t = tidTime(g?.skey ?? String(g?.uri || '').split('/').pop())
    return t ? `made ${new Date(t).toLocaleDateString(undefined, { day: 'numeric', month: 'long' })}` : ''
  }
  const labels = groups.map((g) => (counts.get(base(g)) > 1 && made(g) ? `${base(g)}, ${made(g)}` : base(g)))
  // Still alike (made the same day, or no date): number them in order.
  const seen = new Map()
  const total = new Map()
  for (const l of labels) total.set(l, (total.get(l) || 0) + 1)
  return groups.map((g, i) => {
    const l = labels[i]
    if (total.get(l) < 2) return { value: g.uri, label: l }
    const n = (seen.get(l) || 0) + 1
    seen.set(l, n)
    return { value: g.uri, label: `${l} (${n})` }
  })
}

/**
 * A row on Your challenges for one you joined whose record isn't here, by
 * useChallengeList's `state`: `{ title, subtitle }`. 'missing': gone (open
 * it to take it off your list); 'confirm': in a group that isn't one of
 * yours yet, so nothing was read (its page asks Open it first,
 * spaceStore#spaceLinkState), never that a host didn't answer; else not
 * reachable just now (open it to try again, or offline, to remove it).
 */
export function unreadChallengeWords(state, { online = true } = {}) {
  if (state === 'missing') return { title: 'A challenge that’s gone', subtitle: 'It was deleted. Open it to take it off your list.' }
  if (state === 'confirm') return { title: 'A challenge you joined', subtitle: 'It’s in a group you haven’t opened here yet. Open it to see it.' }
  return {
    title: 'A challenge you joined',
    subtitle: online ? 'Its host didn’t answer. Open it to try again or remove it.' : 'It needs a connection to load. Open it to remove it.',
  }
}

/** D12's group row: "3 members · 361 km together". */
export function groupLine({ members = null, together = '', running = '' } = {}) {
  return [members ? memberWords(members) : '', together || running].filter(Boolean).join(' · ')
}

/* ==========================================================================
   The two kinds of group (decision D-24): one this app made, and one on a
   group host (Open Social) that has added this app
   ========================================================================== */

// The refusals that close a group to you: constants/spaces.js
// #CLOSED_SPACE_CODES, code for code, as the store, the spaces store and the
// locks read it. A copy, because that module reaches services/ and the pure
// modules that read this one (utils/challengeView) reach only utils and
// constants (data-map §7); scripts/check-groups.mjs asserts the two agree.
export const CLOSED_CODES = new Set(['not-member', 'closed-to-members', 'deleted', 'deactivated', 'unknown-host', 'app-refused', 'version'])

/**
 * Is a group closed to you, by its refusal's code (so what you wrote in it
 * can only be deleted)? Delete what I wrote works for every one of them: it
 * is com.atproto.space.clearRecords on your own PDS, under your own sign-in,
 * and asks nothing of the group's authority or its host, which is what
 * 'unknown-host' (no host this app knows), 'app-refused' (the authority
 * won't mint this app a credential) and 'version' (the two ends disagree on
 * the credential) are about.
 */
export const isClosedCode = (code) => CLOSED_CODES.has(code)

// Yours first, then the ones you joined, then a group host's that has added
// this app, then one that hasn't (or didn't finish), and one closed to you last:
// by its last read's refusal, or what its group host said (switched off, no
// longer listing you, or none of this app's hosts knows it), as its page reads it.
function rowRank(g) {
  if (!g) return 9
  if (isClosedCode(g.refused) || (g.kind === 'hosted' && (g.deactivated || g.vouched === false || isClosedCode(g.hostRefused)))) return 5
  if (g.kind === 'own') return g.mine ? 0 : 1
  return g.added ? 2 : 3
}

/** Group rows in the order the lists show them (stable within each kind of row). */
export function sortGroupRows(groups = []) {
  return (groups || []).map((g, i) => [g, i]).sort((a, b) => rowRank(a[0]) - rowRank(b[0]) || a[1] - b[1]).map(([g]) => g)
}

// Where something kept in a space is, by the space's kind (spec §7).
const PLACES = { personal: 'your private space', own: 'a private group', hosted: 'a group' }

/**
 * The same place before it is known (New tracker's who step, which may not
 * say yet which one is picked): true of your own space and of every group
 * New tracker offers (spaceStore#writableGroups keeps those private).
 */
export const SPACE_OR_GROUP = 'a private space or a private group'

/**
 * Where something of yours kept in a space is, in a sentence's words (spec
 * §7: a group is a group, never a space): a group this app made "a private
 * group", an Open Social group, whose admins decide who reads it (and can
 * open it to anyone), "a group", and any other space "your private space"
 * (as spacesView#spaceRowWord reads it: your trackers live in your own space
 * or a group). `where` is the space's URI (or a record's in it), or its kind
 * ('personal', 'own', 'hosted': New tracker's pick, before your own space is
 * made); '' outside a space.
 */
export function spacePlace(where) {
  if (typeof where === 'string' && Object.prototype.hasOwnProperty.call(PLACES, where)) return PLACES[where]
  if (!parseSpaceUri(where)) return ''
  return PLACES[groupKindOf(where) || 'personal']
}

/**
 * Where several things kept in spaces are, in one sentence's words: the
 * place they share (spacePlace), else both, "your private space or a
 * private group" ("… or a group" once an Open Social group is among them,
 * and "a group" for groups of both kinds: a private group is a group too).
 * `wheres` are space URIs or record URIs in one (anything else is skipped).
 * `me`: the viewer's DID, where a private space may be someone else's,
 * which is then "a private space"; without it every private space is yours,
 * as in spacePlace. '' when none is in a space.
 */
export function placesWords(wheres = [], { me = null } = {}) {
  let ownSpace = false
  let otherSpace = false
  let ownGroups = 0
  let hostedGroups = 0
  for (const w of Array.isArray(wheres) ? wheres : [wheres]) {
    const p = parseSpaceUri(w)
    if (!p) continue
    const kind = groupKindOf(p.spaceUri)
    if (kind === 'own') ownGroups++
    else if (kind === 'hosted') hostedGroups++
    else if (me && p.authority !== me) otherSpace = true
    else ownSpace = true
  }
  const space = otherSpace ? 'a private space' : ownSpace ? PLACES.personal : ''
  const group = hostedGroups ? PLACES.hosted : ownGroups ? PLACES.own : ''
  return [space, group].filter(Boolean).join(' or ')
}

/**
 * Why a new tracker (New tracker's, a copy, a challenge's clone) can't go
 * in a group on a group host, as a code: trackerStore#createTracker makes
 * one only in a group spaceStore#writableGroups offers. `row` is
 * spaceStore's row for it (groupRowFor), or null when it isn't known:
 * 'open' (its admins opened it to anyone), 'not-added' (it hasn't added
 * this app), 'spaces-off' (private spaces don't work on this account here:
 * `gate`, spacesView#spaceGate's answer, is off), 'not-covered' (this
 * sign-in doesn't cover its space type: `covered` false), else 'unknown'
 * (the host's word on it hasn't come in, so it isn't known to be private).
 * spaceStore#groupOfferWhy gives `gate` and `covered`.
 */
export function newTrackerGroupCode(row = null, { gate = null, covered = true } = {}) {
  if (row?.open) return 'open'
  if (row?.known && !row.added) return 'not-added'
  if (gate?.state === 'off') return 'spaces-off'
  if (covered === false) return 'not-covered'
  return 'unknown'
}

/**
 * The same, in the words the tracker store's refusal toasts and the join
 * sheet shows beside its choices ("This group is open to anyone, so a new
 * tracker can’t go in it."); `copy` true gives More's line beside
 * Duplicate, which makes its copy in the tracker's own group ("Its group is
 * open to anyone, so a copy can’t go in it."). Where spaces don't work
 * here, the reason is the spaces gate's, in a group's words: a sign-in that
 * doesn't cover them yet says to sign in again, as the gate does.
 */
export function newTrackerGroupWords(row = null, { gate = null, covered = true, copy = false } = {}) {
  const [group, what, there] = copy ? ['Its group', 'a copy', 'its group'] : ['This group', 'a new tracker', 'this one']
  switch (newTrackerGroupCode(row, { gate, covered })) {
    case 'open':
      return `${group} is open to anyone, so ${what} can’t go in it.`
    case 'not-added':
      return `${group} hasn’t added ${APP_NAME} yet, so ${what} can’t go in it.`
    case 'spaces-off':
      if (gate.reason === 'not-granted' || gate.reason === 'scope') return `Your sign-in doesn’t cover groups yet, so ${what} can’t go in ${there}. Sign out and back in to use them.`
      if (gate.reason == null) return `Couldn’t check whether groups work here, so ${what} can’t go in ${there}.`
      return `Groups aren’t available here yet, so ${what} can’t go in ${there}.`
    case 'not-covered':
      return `Your sign-in doesn’t cover groups on other servers, so ${what} can’t go in ${there}.`
    default:
      return `${group} hasn’t loaded, so ${what} can’t go in it.`
  }
}

/**
 * Who a group page lists, in two lists: the people in it (its owner first,
 * then each who joined, in order) and, for its owner only, the people added
 * who haven't joined yet. `list` is spaceStore's `membersBySpace[uri]`
 * (`{ did, joined, owner? }`); a group host's roster is everyone in it.
 */
export function splitMembers(list = [], authority = null) {
  const seen = new Set()
  const joined = []
  const pending = []
  for (const m of list || []) {
    if (!m?.did || seen.has(m.did)) continue
    seen.add(m.did)
    if (m.joined === false && m.did !== authority && !m.owner) pending.push(m)
    else joined.push(m)
  }
  const head = joined.findIndex((m) => m.did === authority || m.owner)
  if (head > 0) joined.unshift(...joined.splice(head, 1))
  return { joined, pending }
}

/**
 * People's profiles by DID (`hooks/useProfiles`' rows), for any list of
 * people a page draws: a group's members, someone's followers. Rows are
 * always looked up by DID, never by place: while a list that changed is
 * read afresh, the rows still hold the last list's people, in its order.
 */
export function profilesByDid(rows = []) {
  const out = new Map()
  for (const p of rows || []) if (p?.did && !out.has(p.did)) out.set(p.did, p)
  return out
}

/**
 * What you hold in a group, from the store's own records there (for Delete
 * what I wrote): `{ trackers, entries, other }`, `other` being challenges,
 * places in them and folders. `store` holds the store's lists.
 */
export function myRecordsIn(space, store = {}, spaceOf = () => null) {
  if (!space) return { trackers: 0, entries: 0, other: 0 }
  const here = (r) => !!r && spaceOf(r) === space
  const trackers = (store.trackers || []).filter(here)
  const entries = trackers.reduce((n, t) => n + (store.entriesByTracker?.[t.uri] || []).length, 0)
  const other = [store.challenges, store.participations, store.folders].reduce((n, list) => n + (list || []).filter(here).length, 0)
  return { trackers: trackers.length, entries, other }
}

/**
 * What Invite does on a challenge's page: 'public' (a public challenge: a
 * post that mentions them), 'add' (a group this app made, and you made it:
 * add them), 'link' (a group this app made that someone else did: only its
 * owner adds people, so you can pass its link on), or null (a group on a
 * group host: its admins decide who is in it, on its own site).
 */
export function inviteMode(space, myDid = null) {
  if (!space) return 'public'
  const kind = groupKindOf(space)
  if (kind === 'own') return !!myDid && parseSpaceUri(space)?.authority === myDid ? 'add' : 'link'
  return null
}

/**
 * What Start something together's Create needs a connection for, in a
 * group: 'group' (a new group is made now, on the server that hosts your
 * account, not queued), 'people' (the people picked are added to a group
 * you made, now), or null (an existing group and nobody to add: the
 * challenge, and your joining it, queue like any other write). A public
 * challenge needs none.
 */
export function createNeedsNet(draft = {}, myDid = null) {
  if (draft?.where !== 'group') return null
  if (!draft.group) return 'group'
  return inviteMode(draft.group, myDid) === 'add' && (draft.invitees || []).length > 0 ? 'people' : null
}

/** The line beside Create offline, by what needs the connection (createNeedsNet), or ''. */
export function createNetWords(need) {
  if (need === 'group') return 'You’re offline. Making a group needs a connection.'
  if (need === 'people') return 'You’re offline. Adding people to the group needs a connection.'
  return ''
}

/* ==========================================================================
   Joining (decision D-3)
   ========================================================================== */

const nameOf = (t) => t?.value?.name || 'this tracker'

/** Is the challenge open to join today (not over)? */
export const joinable = (v, now = new Date()) => !!v?.substrate && phaseOf(v, now) !== 'ended' && v.substrate !== 'game'

/**
 * Is a public challenge invite only, without you on its list? Its board
 * counts only the people on the allowlist (sql/020), so joining would put you
 * on no board. A group's challenge is its members (no allowlist check).
 */
export function notInvited(challenge, viewerDid) {
  if (spaceOfUri(challenge?.uri)) return false
  const allow = Array.isArray(challenge?.value?.allowlist) ? challenge.value.allowlist : []
  return allow.length > 0 && !(viewerDid && allow.includes(viewerDid))
}

/**
 * The main action's words on a challenge page, naming the tracker where the
 * tracker page's own words don't (its name is that page's title): "Start
 * Reading", "Stop Reading", "Add a note to Garden log", "Unarchive Run".
 * "Log Run" and "Mark Tiles done" already say what they act on.
 */
export function actionWords(main, name) {
  if (!main?.label) return ''
  const n = String(name || '').trim()
  if (!n || main.label.includes(n) || main.kind === 'milestone') return main.label
  if (main.kind === 'start' || main.kind === 'stop' || main.kind === 'unarchive') return `${main.label} ${n}`
  if (main.label === 'Add a note') return `Add a note to ${n}`
  if (main.label === 'Pick one') return `Pick one for ${n}`
  if (main.label === 'Write an entry') return `Write in ${n}`
  return `${main.label}: ${n}`
}

/**
 * Why your tracker can count (D14): "What you log in Run from 1 October
 * counts, so you log once. It’s public and uses km, so it qualifies."
 */
export function qualifyWords(challenge, tracker) {
  const v = challenge?.value || {}
  const start = dayOf(v.startDate)
  const u = unitOf(v)
  const where = spaceOfUri(challenge?.uri) ? 'It’s in this group' : 'It’s public'
  const how = u ? ` and uses ${u}` : ' and is set up the same way'
  return `What you log in ${nameOf(tracker)}${start ? ` from ${dayMonth(start)}` : ''} counts, so you log once. ${where}${how}, so it qualifies.`
}

/** "Starts empty, set up exactly like everyone else’s." plus the check-in it would join (D14). */
export function copyWords({ alsoAsks = '' } = {}) {
  const base = 'Starts empty, set up exactly like everyone else’s.'
  return alsoAsks ? `${base} Your check-in would ask for it as well as ${alsoAsks}.` : base
}

// What the board shows of you, in a few words: "October km", "your km".
function boardScope(v) {
  const u = unitOf(v)
  if (v?.goal?.type === 'streak') return 'your days'
  if (v?.substrate === 'time') return wholeMonth(v) ? `${monthOf(dayOf(v.startDate))} time` : 'your time'
  if (u) return wholeMonth(v) ? `${monthOf(dayOf(v.startDate))} ${u}` : `your ${u}`
  return 'your progress'
}

/**
 * The one privacy sentence of the join sheet: "Joining is public: your name
 * and November km show on the board. Leave any time; what you log stays
 * yours." In a group: the members see it (the screen adds the not-encrypted
 * sentence); in a group host's group (`hosted`), whoever its admins let read
 * it (spacesView.js#joinPrivacy leads with SPACE_COPY.hostedLead); in one
 * whose admins opened it to anyone (`open`), anyone does.
 */
export function joinSentence(challenge, { open = false, hosted = false } = {}) {
  const v = challenge?.value || {}
  const scope = boardScope(v)
  if (spaceOfUri(challenge?.uri)) {
    if (open) return `Anyone can read this group, so your name and ${scope} show to anyone who opens it. Leave any time; what you log stays yours.`
    if (hosted) return `Joining shows your name and ${scope} to everyone who can read the group. Leave any time; what you log stays yours.`
    return `Joining shows your name and ${scope} to the group’s members. Leave any time; what you log stays yours.`
  }
  return `Joining is public: your name and ${scope} show on the board. Leave any time; what you log stays yours.`
}

/**
 * The join sheet's model: the trackers that can count as they are (D-3:
 * `compatibleTrackers`), the default choice (the first of them, else a copy:
 * 'copy'), and the check-in a copy would join.
 *
 * `checkins` are the setup's check-ins `[{ id, name, trackers }]`. A copy of a
 * public challenge is offered to the check-in that already asks for a
 * compatible tracker (so the sheet can say it would ask twice), else the first
 * one. A copy inside a space never joins a check-in (check-ins are public).
 */
export function joinModel(challenge, trackers, { spaceOf, checkins = [] } = {}) {
  const compatible = compatibleTrackers(challenge, trackers, spaceOf)
  const options = compatible.map((t) => ({ value: t.uri, tracker: t, title: `Your ${nameOf(t)} tracker`, description: qualifyWords(challenge, t) }))
  const inSpace = !!spaceOfUri(challenge?.uri)
  let checkin = null
  let alsoAsks = ''
  if (!inSpace) {
    const list = (checkins || []).filter((c) => c && typeof c.id === 'string')
    const holding = list.find((c) => compatible.some((t) => (c.trackers || []).includes(t.uri)))
    const pick = holding || list[0] || null
    if (pick) {
      checkin = { id: pick.id, name: pick.name || 'your' }
      if (holding) alsoAsks = nameOf(compatible.find((t) => (holding.trackers || []).includes(t.uri)))
    }
  }
  return {
    options,
    defaultValue: options[0]?.value || 'copy',
    copy: { title: 'A new tracker for this', description: copyWords({ alsoAsks }) },
    checkin,
  }
}

/** "Add it to the Evening check-in". */
export function checkinWords(checkin) {
  const n = String(checkin?.name || '').trim()
  return n ? `Add it to the ${n} check-in` : 'Add it to a check-in'
}

/* ==========================================================================
   Starting one
   ========================================================================== */

/** What a challenge can count from scratch (the kinds a race or a streak makes sense for). */
export const SCRATCH_KINDS = [
  { id: 'amount', title: 'An amount', sub: 'Km run, pages read', icon: 'amount', substrate: 'number', inputMethod: 'value' },
  { id: 'count', title: 'A count', sub: 'Glasses, push-ups', icon: 'count', substrate: 'number', inputMethod: 'counter' },
  { id: 'yesno', title: 'Yes or no', sub: 'Meditated, no sugar', icon: 'yesNo', substrate: 'number', inputMethod: 'toggle' },
  { id: 'time', title: 'Time spent', sub: 'Reading, practice', icon: 'time', substrate: 'time', inputMethod: 'clock' },
  { id: 'notes', title: 'Entries', sub: 'Books finished, walks', icon: 'notes', substrate: 'list', inputMethod: 'note' },
]

const KIND_BY_ID = Object.fromEntries(SCRATCH_KINDS.map((k) => [k.id, k]))

/** Your trackers a challenge can be built from: live, a challenge substrate, not a game. */
export function sourceTrackers(trackers) {
  return (trackers || []).filter((t) => !t?.value?.archivedAt && CHALLENGE_SUBSTRATES.includes(substrateOf(t)) && !(substrateOf(t) === 'number' && t.value?.connection))
}

/**
 * The metric a draft counts: `{ substrate, inputMethod, unit, scale, rating }`,
 * from the tracker it is built from or the kind picked from scratch; null
 * until one is chosen.
 */
export function metricOf(draft, trackers = []) {
  const d = draft || {}
  if (d.source === 'tracker') {
    const t = (trackers || []).find((x) => x.uri === d.trackerUri)
    if (!t) return null
    const v = t.value || {}
    return { substrate: substrateOf(t), inputMethod: inputMethodOf(t) || null, unit: String(v.unit || '').trim(), scale: clamp6(v.scale), rating: v.rating || null }
  }
  if (d.source === 'scratch') {
    const k = KIND_BY_ID[d.kind]
    if (!k) return null
    const amount = k.inputMethod === 'value' || k.inputMethod === 'counter'
    return {
      substrate: k.substrate,
      inputMethod: k.inputMethod,
      unit: amount ? String(d.unit || '').trim() : '',
      scale: k.inputMethod === 'value' ? clamp6(d.scale) : 0,
      rating: null,
    }
  }
  return null
}

const countsMetric = (m) => m?.substrate === 'list' || m?.substrate === 'dataset'

/**
 * How it can be won, for a metric: `[{ id, title, description }]`. A project
 * ranks by steps done and has no choice ([]).
 */
export function winOptions(m) {
  if (!m || m.substrate === 'project') return []
  const daily = { id: 'daily', title: 'Every day', description: 'The longest run of days wins.' }
  if (m.substrate === 'number' && m.inputMethod === 'toggle') return [daily, { id: 'most', title: 'Most days', description: 'The most days done wins.' }]
  if (m.substrate === 'number' && m.inputMethod === 'rating') return [{ id: 'average', title: 'Highest average', description: 'The best average wins.' }, daily]
  const most =
    m.substrate === 'time'
      ? 'Most time'
      : countsMetric(m)
        ? m.substrate === 'dataset'
          ? 'Most rows'
          : 'Most entries'
        : m.unit
          ? `Most ${m.unit}`
          : 'Most in total'
  return [
    { id: 'most', title: most, description: 'The biggest total wins.' },
    { id: 'reach', title: 'Reach a target', description: 'Everyone aims for the same figure; the board shows who is closest.' },
    daily,
  ]
}

/** What a target is typed in: 'hours' for time, 'count' for entries, else 'amount'. */
export const targetKind = (m) => (m?.substrate === 'time' ? 'hours' : countsMetric(m) ? 'count' : 'amount')

/**
 * The challenge goal for a win (the shared #goal shape, scaled at the metric's
 * scale; time in seconds). `target` is a real number (hours for time).
 */
export function goalForWin(win, m, target = null) {
  if (!m || !win) return null
  if (win === 'daily') return { type: 'streak', cadence: { frequency: 'daily' } }
  const counts = countsMetric(m)
  if (win === 'average') return { type: 'reach', basis: 'value', aggregation: 'mean', direction: 'increase' }
  const g = counts ? { type: 'reach', basis: 'count' } : m.substrate === 'time' ? { type: 'reach', aggregation: 'sum', direction: 'increase' } : { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' }
  if (win === 'reach') {
    const t = Number(target)
    if (!Number.isFinite(t) || t <= 0) return { ...g, targetValue: 0 }
    g.targetValue = m.substrate === 'time' ? Math.round(t * 3600) : counts ? Math.trunc(t) : toStored(t, m.scale || 0)
  }
  return g
}

/** The template a challenge from scratch stores (what a joiner's copy is built from). */
export function scratchTemplate(m) {
  if (!m) return {}
  if (m.substrate === 'number') {
    const out = { inputMethod: m.inputMethod }
    if (m.unit) out.unit = m.unit
    if (m.scale) out.scale = m.scale
    return out
  }
  return { inputMethod: m.inputMethod }
}

/** A start and an end for a new challenge: today to 29 days on (30 days). */
export function defaultDates(now = new Date()) {
  const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 29)
  return { start: dayKey(now), end: dayKey(d) }
}

const graphemes = (s) => Array.from(String(s || ''))
export const NAME_MAX = 100

/** An empty draft for Start something together. */
export function emptyDraft(now = new Date()) {
  const { start, end } = defaultDates(now)
  return { source: null, trackerUri: null, kind: null, unit: '', scale: 0, win: null, target: '', name: '', start, end, where: 'public', group: null, groupName: '', invitees: [], takePart: true }
}

/**
 * The first thing stopping the draft, with the control it belongs to, so the
 * screen can mark and focus that control and say the same words in the foot:
 * `{ step, field, message }` (field: 'source' | 'tracker' | 'kind' | 'win' |
 * 'target' | 'name' | 'start' | 'end' | 'group'), or null.
 */
export function draftProblem(draft, { trackers = [], now = new Date(), step = 'all' } = {}) {
  const d = draft || {}
  const m = metricOf(d, trackers)
  const steps = step === 'all' ? ['what', 'rules', 'who'] : [step]
  const at = (st, field, message) => ({ step: st, field, message })
  if (steps.includes('what')) {
    if (!d.source) return at('what', 'source', 'Pick what it counts.')
    if (d.source === 'tracker' && !m) return at('what', 'tracker', 'Pick one of your trackers.')
    if (d.source === 'scratch' && !m) return at('what', 'kind', 'Pick what it counts.')
  }
  if (steps.includes('rules')) {
    const wins = winOptions(m)
    if (wins.length && !wins.some((w) => w.id === d.win)) return at('rules', 'win', 'Pick how it’s won.')
    if (d.win === 'reach' && !(Number(d.target) > 0)) return at('rules', 'target', 'Set a target above 0.')
    if (!String(d.name || '').trim()) return at('rules', 'name', 'Give it a name.')
    if (!/^\d{4}-\d{2}-\d{2}$/.test(d.start || '')) return at('rules', 'start', 'Pick a start and an end.')
    if (!/^\d{4}-\d{2}-\d{2}$/.test(d.end || '')) return at('rules', 'end', 'Pick a start and an end.')
    if (d.end < d.start) return at('rules', 'end', 'The end is before the start.')
    if (d.end < dayKey(now)) return at('rules', 'end', 'The end has already passed.')
  }
  if (steps.includes('who')) {
    if (d.where === 'group' && !d.group && !String(d.groupName || '').trim()) return at('who', 'group', 'Name the new group, or pick one.')
  }
  return null
}

/** Why the draft can't be made yet, in a sentence, or ''. */
export function draftBlocker(draft, opts = {}) {
  return draftProblem(draft, opts)?.message || ''
}

/**
 * Can the tracker it is built from count for it as it is? It has to live
 * where the challenge will (the leak rule: the same repo), and a public
 * challenge's board shows its totals, so it has to be public too (decision
 * D-3, as the join sheet's compatibleTrackers asks). Otherwise the maker
 * takes part with a new tracker set up the same way.
 */
export function bindsAsIs(tracker, draft, spaceOf) {
  if (!tracker) return false
  const at = (spaceOf && spaceOf(tracker)) || null
  if (draft?.where === 'group') return !!draft.group && at === draft.group
  return !at && tracker.value?.visibility === 'public'
}

/** Taking part as you make it: `{ label, description }` for the checkbox. */
export function takePartWords(tracker, draft, spaceOf) {
  const name = String(tracker?.value?.name || '').trim() || 'your tracker'
  if (bindsAsIs(tracker, draft, spaceOf)) return { label: `Take part, counting ${name}`, description: '' }
  const label = 'Take part with a tracker set up for it'
  if (!tracker) return { label, description: '' }
  const inSpace = !!(spaceOf && spaceOf(tracker))
  const group = draft?.where === 'group'
  if (inSpace) {
    // A group is never called a space: one in a group is where spacePlace
    // says ("a private group", an Open Social group "a group"), or, beside a
    // group challenge, "another group"; your own is "your private space".
    const at = spaceOf(tracker)
    const where = groupKindOf(at) && group ? 'another group' : spacePlace(at) || 'your private space'
    return { label, description: `${name} is in ${where}, so a new one set up the same way counts for you${group ? ' in the group' : ''}.` }
  }
  if (!group && tracker.value?.visibility !== 'public') return { label, description: `${name} is off your profile, so a new public one set up the same way counts for you.` }
  if (group) return { label, description: `${name} isn’t in the group, so a new one set up the same way counts for you there.` }
  return { label, description: '' }
}

/**
 * Does starting it copy a private tracker's setup somewhere it isn't? A
 * tracker in a space (its unit, choices, steps or fields and its icon become
 * the challenge's template) built into a public challenge, or a group other
 * than its own. The screen says so where the choice is made.
 */
export function setupLeaves(tracker, draft, spaceOf) {
  const at = (tracker && spaceOf && spaceOf(tracker)) || null
  if (!at) return false
  return !(draft?.where === 'group' && draft.group === at)
}

/**
 * The `createChallenge` fields for a draft: name, substrate, goal, template,
 * the window (local noon on each day), the invitees as the allowlist (a
 * public challenge only, with you on it; a group is its members), and the
 * icon of the tracker it was built from.
 */
export function challengeFields(draft, { trackers = [], myDid = null } = {}) {
  const d = draft || {}
  const m = metricOf(d, trackers)
  if (!m) return null
  const fields = {
    name: graphemes(String(d.name || '').trim()).slice(0, NAME_MAX).join(''),
    substrate: m.substrate,
    startDate: dayIso(d.start),
    endDate: dayIso(d.end),
  }
  const goal = m.substrate === 'project' ? null : goalForWin(d.win, m, d.target)
  if (goal) fields.goal = goal
  if (d.source === 'tracker') {
    const t = (trackers || []).find((x) => x.uri === d.trackerUri)
    fields.template = templateFromTracker(t)
    if (t?.value?.icon) fields.icon = t.value.icon
  } else fields.template = scratchTemplate(m)
  // An allowlist makes the board count only the people on it (the AppView
  // enforces it), so the one who made it is on it too.
  const dids = [...new Set((d.invitees || []).map((p) => p?.did).filter(Boolean))]
  if (d.where !== 'group' && dids.length) fields.allowlist = myDid && !dids.includes(myDid) ? [myDid, ...dids] : dids
  return fields
}

/** The rule a draft would print ("Most km in October"), for the summary as you set it up. */
export function draftRule(draft, { trackers = [] } = {}) {
  const f = challengeFields(draft, { trackers })
  if (!f) return ''
  return ruleLine(f)
}

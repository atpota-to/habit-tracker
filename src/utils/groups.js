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
//   - starting one: the kinds from scratch, how it is won, the dates, and the
//     `createChallenge` fields.
//
// Copy follows spec §7: sentence case, no em dashes, units after values,
// durations as "1h 06m", dates in the reader's locale.

import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { LABEL_IDS, labelOf } from './labels.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, isoToDate, parseDayKey } from './dates.js'
import { fromStored, toStored } from './scale.js'
import { CHALLENGE_SUBSTRATES, compatibleTrackers, templateFromTracker } from './challenge.js'
import { spaceOfUri } from './spaceUri.js'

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

/** A record's datetime as its local day, 'YYYY-MM-DD', or ''. */
export const dayOf = (iso) => (iso ? isoToDate(iso) : '')

/** A local day key as the datetime a challenge stores: local noon, so the date part reads the same in any zone. */
export function localNoonIso(key) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(key || ''))) return undefined
  const d = new Date(`${key}T12:00:00`)
  return Number.isNaN(d.getTime()) ? undefined : d.toISOString()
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

/** D13's line under the name: "Most km in October. Ends Saturday 31 October." */
export function ruleSentence(v, now = new Date()) {
  const phase = phaseOf(v, now)
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  const when =
    phase === 'upcoming' && start ? `Starts ${longDay(start)}.` : phase === 'ended' && end ? `Ended ${longDay(end)}.` : end ? `Ends ${longDay(end)}.` : ''
  return [`${ruleLine(v)}.`, when].filter(Boolean).join(' ')
}

/** D12's row subtitle: "Most km in October · 13 days left". */
export function rowSubtitle(v, now = new Date()) {
  return [ruleLine(v), whenWords(v, now)].filter(Boolean).join(' · ')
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

const num = (x) => (Number.isFinite(Number(x)) && x !== null && x !== '' ? Number(x) : null)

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
 * "Level with 2nd"; '' alone or not on the board.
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
    return gap > 0 && next.rank > 1 ? `${fmt(gap)}${u} ahead of ${ordinal(next.rank)}` : 'Level with 2nd'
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
export function daysLogged(entries, v, now = new Date()) {
  const today = dayKey(now)
  const start = dayOf(v?.startDate) || '0000-00-00'
  const end = dayOf(v?.endDate) || '9999-12-31'
  const last = today < end ? today : end
  const days = new Set()
  for (const e of entries || []) {
    const d = e?.value?.date
    if (!d || d < start || d > last) continue
    const val = e.value.value
    if (val != null && Number(val) <= 0) continue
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
    const tgt = num(status.target)
    return { strong: fmt(cur), rest: `of ${fmt(tgt ?? 0)}${unit ? ` ${unit}` : ''}`, kind: 'target' }
  }
  return { strong: fmt(cur), rest: unit, kind: 'total' }
}

/** A board row's figure ("47.6", "1h 06m", "12"), from its status. */
export function boardValue(v, status) {
  const cur = num(status?.current)
  if (cur == null) return ''
  return fmtFor(v, status?.type)(cur)
}

/** D13's eyebrow: "Public challenge · 6 people", "Private group · 3 people". */
export function eyebrowFor({ space = false, visibility, count = null } = {}) {
  const what = space ? 'Private group' : visibility === 'unlisted' ? 'Challenge by link' : 'Public challenge'
  return count ? `${what} · ${peopleWords(count)}` : what
}

/** The note under a board: "Totals in km, from each person's tracker for this challenge." */
export function boardNote(v) {
  const g = v?.goal
  const u = unitOf(v)
  const what =
    v?.substrate === 'project'
      ? 'Steps done'
      : g?.type === 'streak'
        ? 'Streaks in days'
        : v?.substrate === 'time'
          ? 'Totals in hours and minutes'
          : countsEntries(v)
            ? 'Entries'
            : u
              ? `Totals in ${u}`
              : 'Totals'
  return `${what}, from each person’s tracker for this challenge.`
}

/* ==========================================================================
   A group's combined total (decision D-9: no shared target)
   ========================================================================== */

/** "361 km together", "12h 40m together", "48 entries together"; '' when it can't be summed. */
export function togetherWords(rows, v) {
  if (!v || v.goal?.type === 'streak' || v.goal?.type === 'range' || v.goal?.aggregation === 'mean' || v.substrate === 'project') return ''
  const vals = (rows || []).map((r) => num(r.status?.current ?? r.current)).filter((n) => n != null)
  if (!vals.length) return ''
  const sum = vals.reduce((a, b) => a + b, 0)
  const fmt = fmtFor(v, 'reach')
  const u = v.substrate === 'time' ? '' : unitOf(v) || (countsEntries(v) ? 'entries' : '')
  const figure = v.substrate === 'number' ? formatNum(Math.round(sum)) : fmt(sum)
  return `${figure}${u ? ` ${u}` : ''} together`
}

/** D12's group row: "3 members · 361 km together". */
export function groupLine({ members = null, together = '', running = '' } = {}) {
  return [members ? memberWords(members) : '', together || running].filter(Boolean).join(' · ')
}

/* ==========================================================================
   Joining (decision D-3)
   ========================================================================== */

const nameOf = (t) => t?.value?.name || 'this tracker'

/** Is the challenge open to anyone to join today (not over)? */
export const joinable = (v, now = new Date()) => !!v?.substrate && phaseOf(v, now) !== 'ended' && v.substrate !== 'game'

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
 * sentence).
 */
export function joinSentence(challenge) {
  const v = challenge?.value || {}
  const scope = boardScope(v)
  if (spaceOfUri(challenge?.uri)) return `Joining shows your name and ${scope} to the group’s members. Leave any time; what you log stays yours.`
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
  { id: 'count', title: 'A count', sub: 'Glasses of water, push-ups', icon: 'count', substrate: 'number', inputMethod: 'counter' },
  { id: 'yesno', title: 'Yes or no', sub: 'Meditated, no sugar', icon: 'yesNo', substrate: 'number', inputMethod: 'toggle' },
  { id: 'time', title: 'Time spent', sub: 'Reading, practice', icon: 'time', substrate: 'time', inputMethod: 'clock' },
  { id: 'notes', title: 'Entries', sub: 'Books finished, walks', icon: 'notes', substrate: 'list', inputMethod: 'note' },
]

const KIND_BY_ID = Object.fromEntries(SCRATCH_KINDS.map((k) => [k.id, k]))

/** Precision for an amount from scratch ("How precise"). */
export const PRECISION = [
  { value: '0', label: 'Whole numbers' },
  { value: '1', label: 'One decimal' },
  { value: '2', label: 'Two decimals' },
]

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

/** Why the draft can't be made yet, in a sentence, or ''. */
export function draftBlocker(draft, { trackers = [], now = new Date(), step = 'all' } = {}) {
  const d = draft || {}
  const m = metricOf(d, trackers)
  const steps = step === 'all' ? ['what', 'rules', 'who'] : [step]
  if (steps.includes('what')) {
    if (!d.source) return 'Pick what it counts.'
    if (d.source === 'tracker' && !m) return 'Pick one of your trackers.'
    if (d.source === 'scratch' && !m) return 'Pick what it counts.'
  }
  if (steps.includes('rules')) {
    const wins = winOptions(m)
    if (wins.length && !wins.some((w) => w.id === d.win)) return 'Pick how it’s won.'
    if (d.win === 'reach' && !(Number(d.target) > 0)) return 'Set the target.'
    if (!String(d.name || '').trim()) return 'Give it a name.'
    if (!/^\d{4}-\d{2}-\d{2}$/.test(d.start || '') || !/^\d{4}-\d{2}-\d{2}$/.test(d.end || '')) return 'Pick a start and an end.'
    if (d.end < d.start) return 'The end is before the start.'
    if (d.end < dayKey(now)) return 'The end has already passed.'
  }
  if (steps.includes('who')) {
    if (d.where === 'group' && !d.group && !String(d.groupName || '').trim()) return 'Name the new group, or pick one.'
  }
  return ''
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
    startDate: localNoonIso(d.start),
    endDate: localNoonIso(d.end),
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

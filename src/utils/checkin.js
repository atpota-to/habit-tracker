// Check-ins: the pure model (plan P1.2; decisions D-1, D-2, D-11, D-18, D-19).
//
// A check-in is a named, ordered run of trackers asked one card at a time. The
// PDS keeps only its SHAPE (the app.ethogram.checkins singleton: id, name,
// trackers, schedule kind/count/period/days, paused); each device keeps the
// clock times, the random window and Later (state/checkinDevice.js). Every
// occurrence that is started becomes an app.ethogram.checkin record, rkey
// `<id>-<YYYY-MM-DD>-<n>`, listing what was answered and what got a real no.
//
// Everything below is derived from those three inputs plus `now`, which is
// always an argument: no Date.now(), no argument-less new Date(), no
// localStorage, no React, no store. It runs under plain Node
// (scripts/check-checkin.mjs asserts it), so every relative import carries .js.
//
// Days are local civil days ('YYYY-MM-DD'), the same convention as entry.date.
// Day arithmetic goes through the Date constructor's own overflow
// (new Date(y, m, d + n)), never through 86 400 000 ms steps, so a 23- or
// 25-hour day can't shift a date. Weeks start on Monday (D-18), matching
// utils/metrics.js.
//
// Shapes read here (store shapes, data-map §1):
//   checkin  { id, name, trackers: at-uri[], schedule: { kind, count?, period?, days? }, paused?, pauses? }
//   pause    { start, end? } (ISO strings; no end = still paused), on a check-in or the singleton
//   device   { times?: ['HH:MM'], window?: { start, end } | { from, to }, reminders? | remind? }
//   record   { uri, rkey, value: occurrence } or a bare occurrence value
//   occurrence { checkin, date, n, answered?, skipped?, entries?, startedAt, finishedAt? }

import { substrateOf, inputMethodOf, usesDayRkey } from '../constants/kinds.js'
import { mayAskAbout } from './privateCheckins.js'
import { hasConnection } from './connection.js'
import { isReadOnly } from './limits.js'

export const SCHEDULE_KINDS = ['anytime', 'times', 'random', 'count']

// What an occurrence is at a given moment. `waiting` is a random moment that
// has passed unanswered; `open` is a slot with no clock time (a `count` slot,
// or a `times` slot this device has no time for) that can be done any time in
// its period; `paused` is a planned slot of a paused check-in.
export const OCCURRENCE_STATES = ['upcoming', 'due', 'waiting', 'open', 'in-progress', 'done', 'missed', 'paused']

// A `times` check-in not finished by the end of its day stays open until this
// local time the next day (spec D1b), or until its next occurrence opens if
// that comes first.
export const CATCH_UP_UNTIL = '12:00'

// A `times` occurrence started but not finished closes when the next timed
// slot opens (a morning left half done doesn't stand in for the evening), but
// never sooner than this long after it was started, so one begun just before
// the next slot can still be finished as itself.
export const STARTED_GRACE_MINUTES = 60

// A `random` check-in with no window on this device draws inside this one
// (the D-11 example: Mood, 3 times between 10:00 and 20:00).
export const DEFAULT_RANDOM_WINDOW = { start: '10:00', end: '20:00' }

// The hero's "About 2 minutes" / "Under a minute": six cards is two minutes.
export const SECONDS_PER_CARD = 20

// Lexicon limits: schedule.count is 1..24, an occurrence's n is 1..99.
export const MAX_COUNT = 24
export const MAX_N = 99

// A check-in id is record-key safe and is the prefix of every occurrence rkey.
export const CHECKIN_ID_RE = /^[a-z0-9][a-z0-9-]{0,31}$/
const RKEY_RE = /^([a-z0-9][a-z0-9-]{0,31})-(\d{4}-\d{2}-\d{2})-([1-9]\d?)$/
const DAY_RE = /^(\d{4})-(\d{2})-(\d{2})$/
const CLOCK_RE = /^([01]?\d|2[0-3]):([0-5]\d)$/

// Hero ranking: what to show first among several check-ins (spec §5 CheckinHero).
const RANK = { 'in-progress': 0, due: 1, waiting: 2, catchUp: 3, upcoming: 4, open: 5, none: 6 }

/* ==========================================================================
   Local days and clock times
   ========================================================================== */

const pad = (n) => String(n).padStart(2, '0')
const validDate = (d) => d instanceof Date && !Number.isNaN(d.getTime())

// [year, monthIndex, day] for a real calendar day, else null ('2026-02-30' is null).
function ymd(day) {
  const m = typeof day === 'string' ? DAY_RE.exec(day) : null
  if (!m) return null
  const y = Number(m[1])
  const mo = Number(m[2]) - 1
  const d = Number(m[3])
  const probe = new Date(y, mo, d, 12)
  if (probe.getFullYear() !== y || probe.getMonth() !== mo || probe.getDate() !== d) return null
  return [y, mo, d]
}

/** The local day of a Date, 'YYYY-MM-DD'; null for anything else. */
export function dayKey(date) {
  if (!validDate(date)) return null
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

/** True for a real 'YYYY-MM-DD' calendar day. */
export function isDay(day) {
  return ymd(day) !== null
}

// A day key from a day key or a Date; null otherwise.
const toDay = (x) => (validDate(x) ? dayKey(x) : isDay(x) ? x : null)

/** The first local instant of a day (00:00, or 01:00 where midnight is skipped by DST); null if not a day. */
export function parseDay(day) {
  const p = ymd(toDay(day))
  return p ? new Date(p[0], p[1], p[2]) : null
}

/** The day `n` days after (negative: before) `day`; DST-safe. A Date is read as its local day. */
export function addDays(day, n) {
  const p = ymd(toDay(day))
  if (!p || !Number.isFinite(n)) return null
  return dayKey(new Date(p[0], p[1], p[2] + Math.trunc(n), 12))
}

/** ISO weekday of a day: 1 = Monday ... 7 = Sunday; null if not a day. */
export function isoWeekday(day) {
  const p = ymd(toDay(day))
  if (!p) return null
  return ((new Date(p[0], p[1], p[2], 12).getDay() + 6) % 7) + 1
}

/** The Monday that starts the week holding `day` (D-18). */
export function weekStart(day) {
  const w = isoWeekday(day)
  return w ? addDays(toDay(day), 1 - w) : null
}

/** The seven days, Monday first, of the week holding `day`; [] if not a day. */
export function weekDays(day) {
  const mon = weekStart(day)
  return mon ? Array.from({ length: 7 }, (_, i) => addDays(mon, i)) : []
}

/** Minutes after midnight for 'HH:MM' (or 'H:MM'), 0..1439, and '24:00' as 1440; null otherwise. */
export function parseClock(s) {
  if (typeof s !== 'string') return null
  const t = s.trim()
  if (t === '24:00') return 1440
  const m = CLOCK_RE.exec(t)
  return m ? Number(m[1]) * 60 + Number(m[2]) : null
}

/**
 * The local moment `clock` on `day`: `clock` is 'HH:MM' or minutes after
 * midnight (1440 and beyond roll into the next day). A wall time that DST
 * skips lands just after the gap (02:30 on a spring-forward night is 03:30).
 */
export function atClock(day, clock) {
  const p = ymd(toDay(day))
  const mins = typeof clock === 'number' ? clock : parseClock(clock)
  if (!p || !Number.isFinite(mins) || mins < 0) return null
  return new Date(p[0], p[1], p[2], 0, Math.trunc(mins))
}

/** 'HH:MM' (24-hour, local) for a Date, as the artboards print it ("It asks at 20:30"); null otherwise. */
export function hhmm(date) {
  return validDate(date) ? `${pad(date.getHours())}:${pad(date.getMinutes())}` : null
}

const CATCH_UP_MINUTES = parseClock(CATCH_UP_UNTIL)
const startOfNext = (day) => parseDay(addDays(day, 1))
const ms = (d) => (validDate(d) ? d.getTime() : null)
const maxDate = (a, b) => (a.getTime() >= b.getTime() ? a : b)
const minDate = (a, b) => (a.getTime() <= b.getTime() ? a : b)

/* ==========================================================================
   Schedules
   ========================================================================== */

/**
 * The device-local settings (state/checkinDevice.js) by the names they go by,
 * here and there. None of them may reach the public checkins record (D-1):
 * they would publish the user's routine.
 */
export const DEVICE_ONLY_KEYS = ['times', 'window', 'remind', 'reminders', 'later']

/** A shallow copy of a check-in (or a schedule) without DEVICE_ONLY_KEYS; anything but an object reads as {}. */
export function withoutDeviceFields(obj) {
  if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return {}
  const out = { ...obj }
  for (const k of DEVICE_ONLY_KEYS) delete out[k]
  return out
}

/** True for a record-key-safe check-in id (lowercase a-z, 0-9 and '-', starting with a letter or digit, at most 32). */
export function isValidCheckinId(id) {
  return typeof id === 'string' && CHECKIN_ID_RE.test(id)
}

/**
 * A schedule with every field read the way the lexicon says: an unknown kind
 * is 'anytime', count is an integer clamped to 1..24 (default 1), an unknown
 * period is 'day', days keeps the valid ISO weekdays sorted (empty = every day).
 * Returns { kind, count, period, days }.
 */
export function normalizeSchedule(schedule) {
  const s = schedule && typeof schedule === 'object' ? schedule : {}
  const kind = SCHEDULE_KINDS.includes(s.kind) ? s.kind : 'anytime'
  const count = Number.isInteger(s.count) ? Math.min(MAX_COUNT, Math.max(1, s.count)) : 1
  const period = s.period === 'week' ? 'week' : 'day'
  const days = Array.isArray(s.days)
    ? [...new Set(s.days.filter((d) => Number.isInteger(d) && d >= 1 && d <= 7))].sort((a, b) => a - b)
    : []
  return { kind, count, period, days }
}

const scheduleOf = (checkin) => normalizeSchedule(checkin?.schedule)
const isWeekly = (s) => s.kind === 'count' && s.period === 'week'

/** Does the check-in run on this day? Only `times` and `random` have weekdays; the other kinds run every day. */
export function runsOn(checkin, day) {
  const w = isoWeekday(day)
  if (!w) return false
  const s = scheduleOf(checkin)
  if (s.kind !== 'times' && s.kind !== 'random') return true
  return s.days.length === 0 || s.days.includes(w)
}

/**
 * Is the check-in paused at `now`? Either this one is (`checkin.paused`) or
 * the whole account is, until `pausedUntil` (the singleton's field, an ISO
 * string or a Date). Without a valid `now` only `checkin.paused` counts.
 */
export function isPaused(checkin, now, pausedUntil) {
  if (checkin?.paused === true) return true
  const until = validDate(pausedUntil) ? pausedUntil.getTime() : typeof pausedUntil === 'string' ? Date.parse(pausedUntil) : NaN
  return validDate(now) && Number.isFinite(until) && until > now.getTime()
}

const msOf = (x) => (validDate(x) ? x.getTime() : typeof x === 'string' ? Date.parse(x) : NaN)

// Recorded pause stretches (#pause: { start, end? }) as [start, end) in ms, an
// open one (no end: still paused) running to Infinity. Malformed or empty
// stretches are dropped.
function pauseSpans(list) {
  const out = []
  for (const p of Array.isArray(list) ? list : []) {
    const a = msOf(p?.start)
    const b = p?.end == null ? Infinity : msOf(p.end)
    if (Number.isFinite(a) && b > a) out.push([a, b])
  }
  return out
}
const overlaps = (spans, a, b) => a != null && b != null && spans.some(([s, e]) => s < b && e > a)

// This device's clock times as minutes, sorted, de-duplicated, malformed dropped.
function deviceTimes(device) {
  const list = Array.isArray(device?.times) ? device.times : []
  const mins = list.map(parseClock).filter((m) => m != null && m < 1440)
  return [...new Set(mins)].sort((a, b) => a - b)
}

// This device's random window as [start, end] minutes. A window past midnight
// (22:00 to 02:00) keeps its late moments on this day's occurrence, so `end`
// can run past 1440. Missing or malformed falls back to DEFAULT_RANDOM_WINDOW.
function windowMinutes(window) {
  let start = parseClock(window?.from ?? window?.start)
  let end = parseClock(window?.to ?? window?.end)
  if (start == null || end == null || start === end || start >= 1440) {
    start = parseClock(DEFAULT_RANDOM_WINDOW.start)
    end = parseClock(DEFAULT_RANDOM_WINDOW.end)
  }
  if (end <= start) end += 1440
  return [start, end]
}

/* ==========================================================================
   Seeded random moments
   ========================================================================== */

/** The 32-bit seed for a check-in's random moments on a day: FNV-1a of `${id}|${date}`. */
export function seedFor(id, date) {
  const s = `${id}|${date}`
  let h = 0x811c9dc5
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i)
    h = Math.imul(h, 0x01000193) >>> 0
  }
  return h >>> 0
}

/**
 * A small LCG (the Numerical Recipes constants, as in scripts/preview/fixture.mjs)
 * returning a function that yields numbers in [0, 1). Same seed, same sequence.
 */
export function lcg(seed) {
  let s = seed >>> 0
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0
    return s / 0x100000000
  }
}

/**
 * The `count` random moments of a check-in on a day, as minutes after that
 * day's midnight (past 1440 for a window that runs past midnight), ascending.
 * Stratified: the window is cut into `count` equal parts and one moment is
 * drawn inside the middle 80% of each, so moments never bunch up. Seeded by
 * id and date only, so a reload (or a second device with the same window)
 * draws the same moments.
 */
export function randomMinutes(id, date, count, window) {
  const n = Number.isInteger(count) ? Math.min(MAX_COUNT, Math.max(1, count)) : 1
  const [start, end] = windowMinutes(window)
  const rand = lcg(seedFor(id, date))
  rand() // warm up: the first step of an LCG still tracks its seed
  const width = (end - start) / n
  return Array.from({ length: n }, (_, i) => Math.floor(start + width * (i + 0.1 + 0.8 * rand())))
}

/* ==========================================================================
   Occurrence rkeys and records
   ========================================================================== */

const validN = (n) => Number.isInteger(n) && n >= 1 && n <= MAX_N

/** The occurrence rkey `<id>-<YYYY-MM-DD>-<n>`; null when any part is invalid (so a broken rkey is never written). */
export function occurrenceRkey(id, date, n) {
  if (!isValidCheckinId(id) || !isDay(date) || !validN(n)) return null
  return `${id}-${date}-${n}`
}

/**
 * Parse an occurrence rkey into { id, date, n }, or null. Anchored at the end:
 * an id may contain '-' (even digits that look like a date), and the date and
 * n are always the last two parts. No leading zeros on n, no impossible dates.
 */
export function parseOccurrenceRkey(rkey) {
  const m = typeof rkey === 'string' ? RKEY_RE.exec(rkey) : null
  if (!m || !isDay(m[2])) return null
  return { id: m[1], date: m[2], n: Number(m[3]) }
}

const uriList = (x) => Object.freeze(Array.isArray(x) ? [...new Set(x.filter((u) => typeof u === 'string' && u))] : [])
const isTime = (s) => typeof s === 'string' && Number.isFinite(Date.parse(s))

/**
 * Read a stored occurrence (a store Record `{ uri, rkey, value }` or a bare
 * value) into { checkin, date, n, rkey, answered, skipped, entries,
 * startedAt, finishedAt, finished, record }, or null when it can't be placed.
 * The value's fields win; the rkey is the fallback when they're incomplete.
 * `finished` needs a parseable finishedAt.
 *
 * Read once for each record: there is one occurrence a check-in a day for
 * years, and a screen reads them all several times a render. The record
 * object is the key, since the store replaces a record it changes and never
 * edits one; the answer is shared, so it is frozen.
 */
export function readOccurrence(record) {
  if (!record || typeof record !== 'object') return null
  let o = occurrenceOfRecord.get(record)
  if (o === undefined) {
    o = placeOccurrence(record)
    occurrenceOfRecord.set(record, o)
  }
  return o
}
const occurrenceOfRecord = new WeakMap()

function placeOccurrence(record) {
  const v = record.value && typeof record.value === 'object' ? record.value : record
  let { checkin, date, n } = v
  if (!(isValidCheckinId(checkin) && isDay(date) && validN(n))) {
    const fromKey = typeof record.uri === 'string' ? record.uri.split('/').pop() : null
    const p = parseOccurrenceRkey(record.rkey) || parseOccurrenceRkey(fromKey)
    if (!p) return null
    ;({ id: checkin, date, n } = p)
  }
  return Object.freeze({
    checkin,
    date,
    n,
    rkey: occurrenceRkey(checkin, date, n),
    answered: uriList(v.answered),
    skipped: uriList(v.skipped),
    entries: uriList(v.entries),
    startedAt: isTime(v.startedAt) ? v.startedAt : null,
    finishedAt: isTime(v.finishedAt) ? v.finishedAt : null,
    finished: isTime(v.finishedAt),
    record,
  })
}

// Could this record belong to check-in `id`? A cheap look before the full
// read, since the store holds every check-in's occurrences for years.
function mightBelong(r, id) {
  if (!r || typeof r !== 'object') return false
  const v = r.value && typeof r.value === 'object' ? r.value : r
  if (v.checkin === id) return true
  const k = typeof r.rkey === 'string' ? r.rkey : typeof r.uri === 'string' ? r.uri.slice(r.uri.lastIndexOf('/') + 1) : ''
  return k.startsWith(`${id}-`)
}

// One check-in's readable occurrences, oldest first (date, then n). Sorted
// once for each records array (the store replaces the array with any change),
// so what comes back is shared: frozen, for a caller to filter, never to sort.
const occurrencesByList = new WeakMap()
function occurrencesOf(records, id) {
  if (!Array.isArray(records) || !isValidCheckinId(id)) return []
  let byId = occurrencesByList.get(records)
  if (!byId) occurrencesByList.set(records, (byId = new Map()))
  let mine = byId.get(id)
  if (!mine) {
    mine = Object.freeze(
      records
        .filter((r) => mightBelong(r, id))
        .map((r) => readOccurrence(r))
        .filter((o) => o && o.checkin === id)
        .sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : a.n - b.n)),
    )
    byId.set(id, mine)
  }
  return mine
}

/** The n for a new occurrence of a check-in on a day: one more than that day's highest; null past 99. */
export function nextOccurrenceN(records, checkinId, date) {
  const day = toDay(date)
  if (!day) return null
  const top = occurrencesOf(records, checkinId)
    .filter((o) => o.date === day)
    .reduce((m, o) => Math.max(m, o.n), 0)
  return top + 1 <= MAX_N ? top + 1 : null
}

/* ==========================================================================
   Planned occurrences
   ========================================================================== */

function slotOf(id, kind, { slot, date, n, at, period, periodStart }) {
  return { checkin: id, kind, slot, date, n, rkey: n ? occurrenceRkey(id, date, n) : null, at, period, periodStart }
}

/**
 * The planned occurrences ("slots") of a check-in for one local day, before
 * any record or clock is looked at:
 *   times   one per device time (earliest first) on the scheduled weekdays,
 *           `count` of them; a slot this device has no time for has `at: null`
 *   random  `count` seeded moments inside the device window (randomMinutes)
 *   count   `count` unscheduled slots for the day, or for the Monday-start
 *           week holding `day` (period 'week': `date`, `n` and `rkey` are null
 *           until it happens, since it keys by the day it happened)
 *   anytime none: it is started by hand (startTarget)
 * Each slot: { checkin, kind, slot (1-based in its period), date, n, rkey,
 * at: Date | null, period: 'day' | 'week', periodStart }.
 */
export function occurrencesFor(checkin, device, day) {
  const id = checkin?.id
  const date = toDay(day)
  if (!isValidCheckinId(id) || !date) return []
  const s = scheduleOf(checkin)
  const range = Array.from({ length: s.count }, (_, i) => i + 1)
  if (s.kind === 'anytime') return []
  if (s.kind === 'count') {
    if (s.period === 'week') {
      const mon = weekStart(date)
      return range.map((k) => slotOf(id, s.kind, { slot: k, date: null, n: null, at: null, period: 'week', periodStart: mon }))
    }
    return range.map((k) => slotOf(id, s.kind, { slot: k, date, n: k, at: null, period: 'day', periodStart: date }))
  }
  if (!runsOn(checkin, date)) return []
  // Wall times become instants, sorted again: a time inside a DST gap moves
  // forward an hour and may pass the next one, and slot n follows real time.
  const instants = (mins) => mins.map((m) => atClock(date, m)).sort((a, b) => a - b)
  if (s.kind === 'times') {
    const ats = instants(deviceTimes(device).slice(0, s.count))
    return range.map((k) => slotOf(id, s.kind, { slot: k, date, n: k, at: ats[k - 1] || null, period: 'day', periodStart: date }))
  }
  return instants(randomMinutes(id, date, s.count, device?.window)).map((at, i) =>
    slotOf(id, s.kind, { slot: i + 1, date, n: i + 1, at, period: 'day', periodStart: date }),
  )
}

// When a day's occurrences stop being open (a started one stays open until
// here too, except an earlier `times` slot, which closes at the next):
//   times   the catch-up: CATCH_UP_UNTIL the next day, or that day's first
//           timed slot if it comes earlier, never before the day ends
//   random  the end of the day, or the window's end when it runs past midnight
//   count   the end of the day, or of the week
//   anytime the end of the day
function closeOf(checkin, device, date) {
  const s = scheduleOf(checkin)
  const next = addDays(date, 1)
  const endOfDay = parseDay(next)
  if (s.kind === 'times') {
    let close = atClock(next, CATCH_UP_MINUTES)
    const first = occurrencesFor(checkin, device, next).find((o) => o.at)
    if (first) close = minDate(close, first.at)
    return maxDate(close, endOfDay)
  }
  if (s.kind === 'random') return maxDate(endOfDay, atClock(date, windowMinutes(device?.window)[1]))
  if (isWeekly(s)) return parseDay(addDays(weekStart(date), 7))
  return endOfDay
}

/* ==========================================================================
   Occurrence state
   ========================================================================== */

function stateOf(o, t, paused, spans) {
  if (o.finished) return 'done'
  if (o.record) return t < ms(o.closesAt) ? 'in-progress' : 'missed'
  if (paused) return 'paused'
  if (o.opensAt && t < ms(o.opensAt)) return 'upcoming'
  // Closed unanswered: a pause that touched its window explains it.
  if (t >= ms(o.closesAt)) return overlaps(spans, ms(o.opensAt), ms(o.closesAt)) ? 'paused' : 'missed'
  if (!o.at) return 'open'
  return o.kind === 'random' ? 'waiting' : 'due'
}

const fromRecord = (o) => (o ? { n: o.n, rkey: o.rkey, record: o.record, finished: o.finished, occurrence: o } : { record: null, finished: false, occurrence: null })

/**
 * The occurrences of a check-in for one local day (the whole week for a
 * weekly `count`), merged with its stored records and given a state at `now`:
 *   upcoming     not open yet (before its time, or a later day or week)
 *   due          a `times` slot past its time, unanswered; the last slot of
 *                the day stays due through the catch-up (`catchUp: true`
 *                after midnight); an earlier slot closes when the next opens
 *   waiting      a `random` moment has passed unanswered; it waits until the
 *                next moment, the last one until the end of the day
 *   open         a slot with no clock time, inside its day or week
 *   in-progress  started (a record) but not finished; open until the day's
 *                close, except that a `times` slot closes when the next
 *                timed slot opens, or STARTED_GRACE_MINUTES after it was
 *                started if later (the last slot keeps the catch-up)
 *   done         the record has finishedAt
 *   missed       its window closed without it finishing
 *   paused       a planned slot of a paused check-in (never due), or a
 *                closed one a recorded pause touched (the check-in's
 *                `pauses`, or the account's in `opts.pauses`), not missed
 * `opts.pausedUntil` is the singleton's account-wide pause. Records beyond the
 * plan (started by hand, or a schedule that changed) come last with
 * `extra: true`. Each item is a slot (occurrencesFor) plus { record,
 * occurrence (readOccurrence), finished, state, opensAt, closesAt, catchUp,
 * extra }; a slot filled by a record takes the record's n, rkey and date.
 */
export function occurrenceStates(checkin, device, records, day, now, opts = {}) {
  const id = checkin?.id
  const date = toDay(day)
  const t = ms(now)
  if (!isValidCheckinId(id) || !date || t == null) return []
  const s = scheduleOf(checkin)
  const paused = isPaused(checkin, now, opts.pausedUntil)
  const spans = [...pauseSpans(checkin?.pauses), ...pauseSpans(opts.pauses)]
  const plan = occurrencesFor(checkin, device, date)
  const mine = occurrencesOf(records, id)
  const close = closeOf(checkin, device, date)
  const out = []

  if (s.kind === 'count' || s.kind === 'anytime') {
    // Unscheduled: records fill the slots in the order they happened.
    const weekly = isWeekly(s)
    const days = weekly ? weekDays(date) : [date]
    const inPeriod = mine.filter((o) => days.includes(o.date))
    const opensAt = parseDay(days[0])
    let nextN = nextOccurrenceN(records, id, date)
    plan.forEach((slot, i) => {
      const o = inPeriod[i]
      const item = { ...slot, ...fromRecord(o), opensAt, closesAt: close, extra: false }
      if (o) item.date = o.date
      else if (!weekly) {
        item.n = nextN
        item.rkey = nextN ? occurrenceRkey(id, date, nextN) : null
        nextN = nextN && nextN < MAX_N ? nextN + 1 : null
      }
      out.push(item)
    })
    for (const o of inPeriod.slice(plan.length)) {
      out.push({
        ...slotOf(id, s.kind, { slot: out.length + 1, date: o.date, n: o.n, at: null, period: weekly ? 'week' : 'day', periodStart: days[0] }),
        ...fromRecord(o),
        opensAt: null,
        closesAt: weekly ? close : closeOf(checkin, device, o.date),
        extra: true,
      })
    }
  } else {
    // times and random: slot n is record n.
    const dayRecs = mine.filter((o) => o.date === date)
    const startedClose = (o, natural) => {
      if (s.kind !== 'times' || natural === close) return close
      const began = Date.parse(o.startedAt)
      return Number.isFinite(began) ? minDate(close, maxDate(natural, new Date(began + STARTED_GRACE_MINUTES * 60000))) : natural
    }
    plan.forEach((slot, i) => {
      const o = dayRecs.find((r) => r.n === slot.n)
      const nextTimed = plan.slice(i + 1).find((p) => p.at)
      const natural = slot.at && nextTimed ? nextTimed.at : close
      out.push({
        ...slot,
        ...fromRecord(o),
        opensAt: slot.at || parseDay(date),
        closesAt: o && !o.finished ? startedClose(o, natural) : natural,
        extra: false,
      })
    })
    for (const o of dayRecs.filter((r) => !plan.some((p) => p.n === r.n))) {
      out.push({
        ...slotOf(id, s.kind, { slot: o.n, date, n: o.n, at: null, period: 'day', periodStart: date }),
        ...fromRecord(o),
        opensAt: null,
        closesAt: close,
        extra: true,
      })
    }
  }

  const nextDay = startOfNext(date)
  for (const o of out) {
    o.state = stateOf(o, t, paused, spans)
    o.catchUp = s.kind === 'times' && (o.state === 'due' || o.state === 'in-progress') && t >= ms(nextDay)
  }
  return out
}

const toUris = (x) => {
  const list = x instanceof Set ? [...x] : Array.isArray(x) ? x : []
  return [...new Set(list.filter((u) => typeof u === 'string' && u))]
}

/**
 * Last night's leftovers (spec D1b), for a `times` check-in at `now`:
 *   reason 'unfinished'  yesterday's occurrence wasn't finished and its
 *                        catch-up hasn't closed (resume or start it; its
 *                        answers are dated yesterday)
 *   reason 'later'       yesterday's occurrence was finished with cards put
 *                        off (`opts.later`: that day's Later list, laterFor(id,
 *                        yesterday)), open until the same close
 * Returns { occurrence, date, until: Date, reason, later: at-uri[] } or null.
 * Run queueFor on `occurrence.record` with `date` for the cards themselves.
 */
export function catchUpFor(checkin, device, records, now, opts = {}) {
  const t = ms(now)
  if (t == null || scheduleOf(checkin).kind !== 'times') return null
  const date = addDays(dayKey(now), -1)
  const occ = occurrenceStates(checkin, device, records, date, now, opts)
  const open = occ.filter((o) => o.catchUp).sort((a, b) => (a.state === 'in-progress' ? 0 : 1) - (b.state === 'in-progress' ? 0 : 1) || b.slot - a.slot)
  if (open.length) return { occurrence: open[0], date, until: open[0].closesAt, reason: 'unfinished', later: [] }
  const put = toUris(opts.later)
  const until = closeOf(checkin, device, date)
  const done = occ.filter((o) => o.state === 'done')
  if (put.length && done.length && t < ms(until)) {
    return { occurrence: done[done.length - 1], date, until, reason: 'later', later: put }
  }
  return null
}

const timeKey = (o) => ms(o?.at) ?? ms(o?.opensAt) ?? ms(o?.closesAt) ?? Infinity

/**
 * The occurrence a check-in's hero is about at `now`, or null: in priority
 * order the one in progress, a due one, a waiting random moment, last night's
 * unfinished catch-up, the next upcoming one (today, else the next 14 days),
 * then an open slot. A random window past midnight keeps last night's late
 * moments in the running (waiting or in progress, dated yesterday) until the
 * window ends. Its `at` is the hero's time ("It asks at 20:30":
 * hhmm(next.at)); `rank` is 0..5 in that order. Paused: only an occurrence
 * already in progress. anytime: only one in progress.
 */
export function nextOccurrence(checkin, device, records, now, opts = {}) {
  const today = dayKey(now)
  if (!today || !isValidCheckinId(checkin?.id)) return null
  // Only records from yesterday's week on can matter (last night, this week's
  // count, days ahead): read the years of history once, not once per day.
  const since = weekStart(addDays(today, -1))
  const recent = occurrencesOf(records, checkin.id).filter((o) => o.date >= since).map((o) => o.record)
  const cands = []
  const cu = catchUpFor(checkin, device, recent, now, opts)
  if (cu?.reason === 'unfinished') cands.push({ ...cu.occurrence, rank: RANK.catchUp })
  if (scheduleOf(checkin).kind === 'random') {
    for (const o of occurrenceStates(checkin, device, recent, addDays(today, -1), now, opts)) {
      if (o.state === 'waiting' || o.state === 'in-progress') cands.push({ ...o, rank: RANK[o.state] })
    }
  }
  for (const o of occurrenceStates(checkin, device, recent, today, now, opts)) {
    if (RANK[o.state] != null) cands.push({ ...o, rank: RANK[o.state] })
  }
  if (cands.length) {
    return cands.sort((a, b) => a.rank - b.rank || timeKey(a) - timeKey(b) || a.slot - b.slot)[0]
  }
  if (isPaused(checkin, now, opts.pausedUntil)) return null
  for (let i = 1; i <= 14; i++) {
    const up = occurrenceStates(checkin, device, recent, addDays(today, i), now, opts).find((o) => o.state === 'upcoming')
    if (up) return { ...up, rank: RANK.upcoming }
  }
  return null
}

// The check-ins array and account pause from a store Singleton, its value, or a plain array.
function checkinsOf(x) {
  if (Array.isArray(x)) return { list: x, pausedUntil: undefined, pauses: undefined }
  const v = x?.value && typeof x.value === 'object' ? x.value : x
  return { list: Array.isArray(v?.checkins) ? v.checkins : [], pausedUntil: v?.pausedUntil, pauses: v?.pauses }
}
const deviceOf = (devices, id) => (typeof devices === 'function' ? devices(id) : devices?.[id]) || null

/**
 * Several check-ins in hero order at `now`: [{ checkin, next, rank }], the one
 * due soonest first (rank as nextOccurrence; 6 for nothing to show), ties by
 * time then by the user's order. `checkins` is an array, the store Singleton
 * or its value (whose pausedUntil and pauses apply unless opts gives them);
 * `devices` maps a check-in id to its device settings (an object or a function).
 */
export function rankCheckins(checkins, devices, records, now, opts = {}) {
  const { list, pausedUntil, pauses } = checkinsOf(checkins)
  const o = { ...opts, pausedUntil: opts.pausedUntil ?? pausedUntil, pauses: opts.pauses ?? pauses }
  return list
    .filter((c) => isValidCheckinId(c?.id))
    .map((checkin, i) => {
      const next = nextOccurrence(checkin, deviceOf(devices, checkin.id), records, now, o)
      return { checkin, next, rank: next ? next.rank : RANK.none, i }
    })
    .sort((a, b) => a.rank - b.rank || timeKey(a.next) - timeKey(b.next) || a.i - b.i)
    .map(({ checkin, next, rank }) => ({ checkin, next, rank }))
}

/** The check-in that gets the hero (rankCheckins' first with something to show), or null. */
export function soonestCheckin(checkins, devices, records, now, opts = {}) {
  return rankCheckins(checkins, devices, records, now, opts).find((r) => r.next) || null
}

/**
 * What Start does at `now`: resume the occurrence in progress, start the
 * next one today (a due, waiting or open slot, last night's catch-up or late
 * random moment, or an upcoming one started early: "or start now"), or, for
 * `anytime` and `count`, start one more today. Returns { date, n, rkey, record, resume } or null
 * (paused with nothing to resume, or a `times`/`random` day with nothing left).
 */
export function startTarget(checkin, device, records, now, opts = {}) {
  const today = dayKey(now)
  const id = checkin?.id
  if (!today || !isValidCheckinId(id)) return null
  const next = nextOccurrence(checkin, device, records, now, opts)
  if (next?.record) return { date: next.date, n: next.n, rkey: next.rkey, record: next.record, resume: true }
  if (next && (next.state !== 'upcoming' || next.date === today) && next.date && next.n) {
    return { date: next.date, n: next.n, rkey: next.rkey, record: null, resume: false }
  }
  if (isPaused(checkin, now, opts.pausedUntil)) return null
  const kind = scheduleOf(checkin).kind
  if (kind !== 'anytime' && kind !== 'count') return null
  const n = nextOccurrenceN(records, id, today)
  return n ? { date: today, n, rkey: occurrenceRkey(id, today, n), record: null, resume: false } : null
}

/**
 * How a day's (or a weekly count's week's) slots stand at `now`, for
 * "2 of 3 today" and "One is waiting": { period: 'day' | 'week', periodStart,
 * total (planned slots), done (finished occurrences, extras included),
 * met (done >= total > 0), and a count per state: upcoming, due, waiting,
 * open, inProgress, missed, paused }.
 */
export function slotProgress(checkin, device, records, day, now, opts = {}) {
  const s = scheduleOf(checkin)
  const date = toDay(day)
  const occ = occurrenceStates(checkin, device, records, day, now, opts)
  const count = (st) => occ.filter((o) => o.state === st).length
  const total = occ.filter((o) => !o.extra).length
  const done = count('done')
  return {
    period: isWeekly(s) ? 'week' : 'day',
    periodStart: date ? (isWeekly(s) ? weekStart(date) : date) : null,
    total,
    done,
    met: total > 0 && done >= total,
    upcoming: count('upcoming'),
    due: count('due'),
    waiting: count('waiting'),
    open: count('open'),
    inProgress: count('in-progress'),
    missed: count('missed'),
    paused: count('paused'),
  }
}

/* ==========================================================================
   The queue
   ========================================================================== */

/**
 * Does a check-in still ask for this tracker after it was logged today outside
 * the check-in? Only a counter: its day is a running count ("5 of 8" glasses
 * at 20:20 is still a question). Every other number input is one value a day
 * on the per-day rkey, so asking again would overwrite it.
 */
export function asksAgainAfterLogging(tracker) {
  return substrateOf(tracker) === 'number' && inputMethodOf(tracker) === 'counter'
}

function trackerLookup(trackers) {
  if (trackers instanceof Map) return trackers
  const list = Array.isArray(trackers) ? trackers : trackers && typeof trackers === 'object' ? Object.values(trackers) : []
  return new Map(list.filter((t) => typeof t?.uri === 'string').map((t) => [t.uri, t]))
}

function entriesOf(entriesByTracker, uri) {
  const list = entriesByTracker instanceof Map ? entriesByTracker.get(uri) : entriesByTracker?.[uri]
  return Array.isArray(list) ? list : []
}

// Every tracker the check-in can ask, in its order, with where it stands in
// this occurrence: 'ask', 'answered', 'skipped' or 'logged' (outside it today).
// A real no stands until the day gets a value: a number tracker said no to
// and then logged on its page that day is 'logged' (a skip writes no entry,
// so the entry came from outside). Dropped: duplicates, trackers in a space it
// may not ask about (mayAskAbout), and missing (deleted), archived or
// connected (auto-tracked) trackers.
function classify(checkin, occurrenceRecord, trackers, entriesByTracker, day) {
  const occ = readOccurrence(occurrenceRecord)
  const date = occ?.date ?? toDay(day)
  const byUri = trackerLookup(trackers)
  const answered = new Set(occ?.answered)
  const skipped = new Set(occ?.skipped)
  const out = []
  for (const uri of toUris(checkin?.trackers)) {
    if (!mayAskAbout(checkin, uri)) continue
    const t = byUri.get(uri)
    if (!t || isReadOnly(t) || hasConnection(t)) continue
    const logged = !!date && usesDayRkey(t) && entriesOf(entriesByTracker, uri).some((e) => (e?.value?.date ?? e?.date) === date)
    let status = 'ask'
    if (answered.has(uri)) status = 'answered'
    else if (skipped.has(uri)) status = logged ? 'logged' : 'skipped'
    else if (logged && !asksAgainAfterLogging(t)) status = 'logged'
    out.push({ uri, tracker: t, status })
  }
  return out
}

function queueOf(items, laterSet) {
  const put = toUris(laterSet)
  const ask = items.filter((a) => a.status === 'ask')
  const first = ask.filter((a) => !put.includes(a.uri)).map(({ uri, tracker }) => ({ uri, tracker, later: false }))
  const last = put.map((u) => ask.find((a) => a.uri === u)).filter(Boolean).map(({ uri, tracker }) => ({ uri, tracker, later: true }))
  return [...first, ...last]
}

/**
 * The trackers still to ask in one occurrence, in the check-in's order, with
 * the ones put off (`laterSet`: a Set or array of tracker URIs, in the order
 * they were put off) at the end: [{ uri, tracker, later }]. Leaves out
 * duplicates, space trackers, deleted, archived and connected trackers, what
 * this occurrence already answered or skipped, and a number tracker already
 * logged on the occurrence's day outside it (except a counter,
 * asksAgainAfterLogging). The day is the record's own date when there is a
 * record (last night's catch-up is judged on last night), else `day`.
 * `occurrenceRecord` may be null (not started yet).
 */
export function queueFor(checkin, occurrenceRecord, trackers, entriesByTracker, laterSet, day) {
  return queueOf(classify(checkin, occurrenceRecord, trackers, entriesByTracker, day), laterSet)
}

/**
 * The numbers behind "6 to go", "Question 3 of 6" and "Five answered, one for
 * later", with queueFor's arguments: { toGo, done, total, answered, skipped,
 * logged (already logged today outside it), later (put off, still to go),
 * position (1-based card being asked; total when none is left), seconds
 * (toGo x SECONDS_PER_CARD) }. total = done + toGo and counts only trackers the
 * check-in can ask now.
 */
export function progressFor(checkin, occurrenceRecord, trackers, entriesByTracker, laterSet, day) {
  const items = classify(checkin, occurrenceRecord, trackers, entriesByTracker, day)
  const queue = queueOf(items, laterSet)
  const n = (st) => items.filter((a) => a.status === st).length
  const answered = n('answered')
  const skipped = n('skipped')
  const logged = n('logged')
  const done = answered + skipped + logged
  const toGo = queue.length
  const total = done + toGo
  return {
    toGo,
    done,
    total,
    answered,
    skipped,
    logged,
    later: queue.filter((q) => q.later).length,
    position: toGo ? done + 1 : total,
    seconds: toGo * SECONDS_PER_CARD,
  }
}

/* ==========================================================================
   Streaks
   ========================================================================== */

/**
 * A check-in's streak, read from its occurrence records alone (D-2), so
 * changing which trackers it asks never breaks it. `today` is a day key or a
 * Date (a Date is `now`, which also keeps last night's catch-up open; or pass
 * `opts.now`). `opts.device` sharpens the catch-up close (and the end of a
 * random window past midnight), `opts.pausedUntil` is the account-wide pause
 * and `opts.pauses` the account's recorded pauses (the singleton's fields).
 *
 * How a period is judged (a finished occurrence has finishedAt, and counts on
 * its own `date`, so a catch-up finished on Monday morning counts for Sunday):
 *   times, random  a day is kept with at least one finished occurrence; a
 *                  weekday the schedule skips is neutral
 *   count / day    a day is kept with `count` finished occurrences
 *   count / week   a Monday-start week is kept with `count` finished
 *   anytime        a day is kept with at least one finished occurrence
 * Today (this week) never breaks the streak while it isn't kept yet, nor does
 * yesterday while a `times` catch-up or a random window past midnight is
 * still open. The daily kinds (times, random, count per day) forgive one
 * missed day per Monday-start week ("one rest day a week"); anytime and weekly
 * counts forgive nothing. A rest day doesn't add to the length.
 *
 * Paused periods are neutral, during the pause and after it: a day (week)
 * that any pause touched never breaks the streak and doesn't add to it unless
 * it was kept anyway. The stretches come from the check-in's `pauses` and the
 * account's `opts.pauses`; a pause nothing records (a `paused` check-in with
 * no open stretch, or a pausedUntil no account stretch reaches) is read as
 * covering everything since the last period kept before it ended, so the
 * streak holds at that period.
 *
 * Returns { length, unit: 'day' | 'week', longest, thisPeriodMet, rested
 * (rest days forgiven inside the current run) }.
 */
export function streak(checkin, occurrenceRecords, today, opts = {}) {
  const s = scheduleOf(checkin)
  const weekly = isWeekly(s)
  const unit = weekly ? 'week' : 'day'
  const now = validDate(today) ? today : validDate(opts.now) ? opts.now : null
  const todayKey = toDay(today)
  const empty = { length: 0, unit, longest: 0, thisPeriodMet: false, rested: 0 }
  if (!isValidCheckinId(checkin?.id) || !todayKey) return empty

  const kept = new Map()
  for (const o of occurrencesOf(occurrenceRecords, checkin.id)) {
    if (!o.finished || o.date > todayKey) continue
    const k = weekly ? weekStart(o.date) : o.date
    kept.set(k, (kept.get(k) || 0) + 1)
  }
  if (!kept.size) return empty

  const need = s.kind === 'count' ? s.count : 1
  const restAllowed = !weekly && s.kind !== 'anytime'
  const step = weekly ? 7 : 1
  const current = weekly ? weekStart(todayKey) : todayKey
  const pending = new Set([current])
  if ((s.kind === 'times' || s.kind === 'random') && now) {
    const y = addDays(todayKey, -1)
    if (now.getTime() < ms(closeOf(checkin, opts.device, y))) pending.add(y)
  }
  const earliest = [...kept.keys()].sort()[0]
  const startOf = (k) => ms(parseDay(k))
  const endOf = (k) => ms(parseDay(addDays(k, step)))
  const periodOf = (t) => {
    const d = dayKey(new Date(t))
    return weekly ? weekStart(d) : d
  }
  const unpaused = (k) => {
    if ((kept.get(k) || 0) >= need) return 'met'
    if (pending.has(k)) return 'pending'
    if (!weekly && !runsOn(checkin, k)) return 'off'
    return 'miss'
  }

  // The paused stretches, recorded and inferred. An unrecorded pause ending at
  // `end` (Infinity: still paused) starts where the last period kept before
  // the one it ended in finishes.
  const own = pauseSpans(checkin.pauses)
  const account = pauseSpans(opts.pauses)
  const spans = [...own, ...account]
  const nowRef = (now || parseDay(todayKey)).getTime()
  const inferred = (end) => {
    let k = Number.isFinite(end) ? periodOf(end - 1) : current
    if (k > current) k = current
    for (k = addDays(k, -step); k && k >= earliest; k = addDays(k, -step)) if (unpaused(k) === 'met') break
    return [endOf(k), end]
  }
  if (checkin.paused === true && !own.some(([, e]) => e === Infinity)) spans.push(inferred(Infinity))
  const until = msOf(opts.pausedUntil)
  if (Number.isFinite(until) && !account.some(([a, e]) => a < until && e >= until)) {
    spans.push(inferred(until > nowRef ? Infinity : until))
  }

  const judge = (k) => {
    const j = unpaused(k)
    return j === 'miss' && overlaps(spans, startOf(k), endOf(k)) ? 'off' : j
  }
  // The longest run ending at `from`, walking back.
  const walk = (from) => {
    let length = 0
    let rested = 0
    let restsSinceKept = 0
    const used = new Set()
    for (let k = from; k && k >= earliest; k = addDays(k, -step)) {
      const j = judge(k)
      if (j === 'met') {
        length++
        rested += restsSinceKept
        restsSinceKept = 0
      } else if (j === 'miss') {
        const w = weekStart(k)
        if (!restAllowed || used.has(w)) break
        used.add(w)
        restsSinceKept++
      }
    }
    return { length, rested }
  }

  const cur = walk(current)

  // The longest run ending at any period, in one pass on from the first kept
  // (walking back from each run's end costs the square of a long history):
  // `fresh` is the run ending where the pass has got to, `spent` the same run
  // once its week's rest day has gone to a later day.
  let longest = 0
  let fresh = 0
  let spent = 0
  for (let k = earliest; k && k <= current; k = addDays(k, step)) {
    if (weekStart(k) === k) spent = fresh
    const j = judge(k)
    if (j === 'met') {
      fresh++
      spent++
      longest = Math.max(longest, fresh)
    } else if (j === 'miss') {
      fresh = restAllowed ? spent : 0
      spent = 0
    }
  }
  return { length: cur.length, unit, longest, thisPeriodMet: judge(current) === 'met', rested: cur.rested }
}

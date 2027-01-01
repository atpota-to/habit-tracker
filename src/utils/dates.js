// Local days, weeks and the small date readers the new UI shares (pure).
//
// Salvaged from the legacy timeline engine (`utils/timeline.js`) and the solo
// view models (`soloView.js`, `soloBodyView.js`) plus the date helpers the
// create flows carried inline, so the engine can be deleted without losing
// them. Its one import is format.js, for a day in the reader's locale.
//
// LOCAL DAYS. Every key is a LOCAL civil day 'YYYY-MM-DD', the same day
// `services/trackerService#todayLocalDate`, `analytics.localKey` and the
// per-day entry rkey use. Never `new Date('YYYY-MM-DD')` (that is UTC
// midnight): read a key back with `parseDayKey`.

import { dateInWords } from './format.js'

const DAY_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const DAY_LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
const MONTH_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

const two = (n) => String(n).padStart(2, '0')

function startOfDay(d) {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}

function addDays(d, n) {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}

function mondayOf(d) {
  const x = startOfDay(d)
  const dow = (x.getDay() + 6) % 7 // 0 = Monday
  return addDays(x, -dow)
}

/** 'YYYY-MM-DD' of a LOCAL civil day (identical to trackerService#todayLocalDate). */
export function dayKey(d = new Date()) {
  return `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`
}

/** 'YYYY-MM-DD' → a local Date at midnight. */
export function parseDayKey(key) {
  return new Date(`${key}T00:00:00`)
}

/** 'Wed 16': a day as its short weekday and date. Takes a Date or a day key. */
export function dayName(d) {
  const x = d instanceof Date ? d : parseDayKey(String(d))
  return `${DAY_SHORT[x.getDay()]} ${x.getDate()}`
}

/** The ISO week number of a date (Monday-start weeks). */
export function isoWeek(d) {
  const x = startOfDay(d)
  x.setDate(x.getDate() + 4 - (x.getDay() || 7))
  const jan1 = new Date(x.getFullYear(), 0, 1)
  return Math.ceil(((x - jan1) / 86400000 + 1) / 7)
}

/**
 * The Monday-to-Sunday week an anchor falls in, cut into seven day columns.
 * The week branch of the legacy `timeline.windowFor`, without its geometry.
 *
 * @param {Date} [anchor]  any moment inside the week
 * @param {Date} [now]     flags today's and the future columns
 * @returns {{ start: Date, end: Date, cols: Array<{ key, label, long, short, today, future }> }}
 *   `label` is "Mon 14" on the first column and on today, else the weekday
 *   alone; `long` always carries the date ("Wed 16"); `short` is the weekday.
 */
export function weekWindow(anchor = new Date(), now = new Date()) {
  const a = anchor instanceof Date ? anchor : new Date(anchor || Date.now())
  const start = mondayOf(a)
  const end = addDays(start, 7)
  const todayKey = dayKey(now)
  const cols = []
  for (let i = 0; i < 7; i++) {
    const cs = addDays(start, i)
    const key = dayKey(cs)
    const today = key === todayKey
    cols.push({
      key,
      label: i === 0 || today ? dayName(cs) : DAY_SHORT[cs.getDay()],
      long: dayName(cs),
      short: DAY_SHORT[cs.getDay()],
      today,
      future: key > todayKey,
    })
  }
  return { start, end, cols }
}

/** Move a week anchor by whole weeks (the week branch of `timeline.shiftAnchor`). */
export function shiftWeek(anchor = new Date(), delta = 0) {
  const a = anchor instanceof Date ? new Date(anchor.getTime()) : new Date(anchor || Date.now())
  return addDays(a, (Number(delta) || 0) * 7)
}

/**
 * The seven days ending today, oldest first and today last:
 * `[{ key, date, label, today }]`. A rolling week, not a calendar one.
 */
export function weekDays(now = new Date()) {
  const out = []
  for (let i = 6; i >= 0; i--) {
    const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i)
    out.push({ key: dayKey(d), date: d, label: dayName(d), today: i === 0 })
  }
  return out
}

/**
 * A typed 'YYYY-MM-DD' → the ISO instant of that day's LOCAL midnight, or
 * undefined when the text isn't written so (a day past its month's end is
 * the next month's). Only a goal's spec text reads a date this way
 * (spec.js): a goal's own days and a challenge's are noon UTC (dayStamp).
 */
export function dateToIso(d) {
  const s = String(d || '').trim()
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return undefined
  const t = new Date(`${s}T00:00:00`)
  return Number.isNaN(t.getTime()) ? undefined : t.toISOString()
}

/** An ISO instant → its LOCAL day 'YYYY-MM-DD' ('' when absent or invalid). */
export function isoToDate(iso) {
  if (!iso) return ''
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return ''
  return dayKey(d)
}

/**
 * A calendar day as a goal stores it (D-30: By when, a checkpoint's date,
 * the day a goal counts from): noon UTC of that date, so its date part is
 * the same day for every reader in every zone, as a challenge's dates are
 * (groups.js#dayIso). undefined for anything but a real 'YYYY-MM-DD'.
 */
export function dayStamp(key) {
  const s = String(key || '').trim()
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return undefined
  const d = new Date(`${s}T12:00:00.000Z`)
  return Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s ? undefined : d.toISOString()
}

/**
 * Is `iso` only the day `key` (its noon in UTC, in any form of ISO), and no
 * time anything happened? What an automatic figure carries (trackerStore.js),
 * and keeps when it is changed by hand since.
 */
export function isDayStamp(iso, key) {
  const noon = dayStamp(key)
  return !!noon && !!iso && Date.parse(iso) === Date.parse(noon)
}

/** The same for a feed item. What started at a time has one, at noon too. */
export function isDayOnly(item) {
  return !!item && !item.startedAt && isDayStamp(item.createdAt, item.date)
}

/**
 * When a feed item that is only its day (isDayOnly) was counted, in ms: when
 * the index last heard of it (`indexedAt`: it is written again each time its
 * count changes), as long as its day wasn't over by then, in the reader's
 * zone. null otherwise: a day counted to its end the morning after was not
 * logged that morning, and an item the index never gave has no such moment.
 */
export function countedAt(item) {
  if (!isDayOnly(item)) return null
  const heard = Date.parse(item.indexedAt || '')
  return Number.isFinite(heard) && heard <= dayEnd(item.date) ? heard : null
}

/** The last ms of the local day `key` ('YYYY-MM-DD'). */
export function dayEnd(key) {
  const [y, m, d] = String(key).split('-').map(Number)
  return new Date(y, m - 1, d + 1).getTime() - 1
}

/**
 * The day a goal's stored date names ('' when none): the date part of a
 * day stamp (noon UTC, `dayStamp`'s), else the reader's local day of an
 * older full instant (local midnight, as goals were written before; a
 * preset's "in 365 days"; a startDate stamped as the moment it was set).
 */
export function stampDay(iso) {
  if (!iso) return ''
  const s = String(iso)
  if (/^\d{4}-\d{2}-\d{2}T12:00:00(\.000)?Z$/.test(s)) return s.slice(0, 10)
  return isoToDate(s)
}

/**
 * The local day key `n` days after `from` (a Date or a day key; default now).
 * Negative `n` goes back.
 */
export function plusDays(n, from = new Date()) {
  const base = from instanceof Date ? new Date(from.getTime()) : parseDayKey(String(from))
  return dayKey(addDays(base, Number(n) || 0))
}

/**
 * The day before a moment's, at the same clock time. Where the calendar
 * skipped a day (Samoa had no 30 December 2011), a step back into it lands on
 * the day it left, so a walk goes on to the one before that.
 */
export function dayBefore(d) {
  const x = addDays(d, -1)
  return dayKey(x) === dayKey(d) ? addDays(d, -2) : x
}

/** 'HH:MM' local wall clock of a Date or an ISO stamp; '' when there is none. */
export function hhmm(x) {
  if (x == null || x === '') return ''
  const d = x instanceof Date ? x : new Date(x)
  if (Number.isNaN(d.getTime())) return ''
  return `${two(d.getHours())}:${two(d.getMinutes())}`
}

/**
 * 'Aug 20': a date in the user's locale. A bare 'YYYY-MM-DD' is read as a
 * LOCAL day, so it never slips a day west of Greenwich.
 */
export function shortDate(iso) {
  if (!iso) return ''
  const d = /^\d{4}-\d{2}-\d{2}$/.test(iso) ? parseDayKey(iso) : new Date(iso)
  if (Number.isNaN(d.getTime())) return ''
  return dateInWords(d, { month: 'short', day: 'numeric' })
}

/** 'Wednesday': a day key's weekday in full (English, like `dayName`). */
export function weekdayName(d) {
  const x = d instanceof Date ? d : parseDayKey(String(d))
  return DAY_LONG[x.getDay()]
}

/**
 * Group already-ordered entries into day blocks, in the order the days first
 * appear: `[{ date, label, sub, count, items }]`, `sub` is 'today' on today.
 */
export function groupByDay(entries = [], now = new Date()) {
  const today = dayKey(now)
  const out = []
  const byDate = {}
  for (const e of entries) {
    const d = e?.value?.date
    if (!d) continue
    if (!byDate[d]) {
      byDate[d] = { date: d, label: dayName(parseDayKey(d)), sub: d === today ? 'today' : '', count: 0, items: [] }
      out.push(byDate[d])
    }
    byDate[d].items.push(e)
    byDate[d].count += 1
  }
  return out
}

/**
 * A route's day as its name says it: "today", "yesterday", the weekday
 * within the week ("Saturday"), else the date ("12 Oct", with the year when
 * it differs). '' without a day. English, like `dayName`, never the locale's.
 */
export function routeDayWords(date, now = new Date()) {
  const ms = date ? Date.parse(`${date}T12:00:00`) : NaN
  if (!Number.isFinite(ms)) return ''
  const nowMs = now instanceof Date ? now.getTime() : Number(now)
  const back = Math.round((startOfDay(nowMs).getTime() - startOfDay(ms).getTime()) / 86400000)
  if (back === 0) return 'today'
  if (back === 1) return 'yesterday'
  const d = new Date(ms)
  if (back > 1 && back < 7) return DAY_LONG[d.getDay()]
  const year = d.getFullYear() !== new Date(nowMs).getFullYear() ? ` ${d.getFullYear()}` : ''
  return `${d.getDate()} ${MONTH_SHORT[d.getMonth()]}${year}`
}

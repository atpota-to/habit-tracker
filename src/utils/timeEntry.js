// A time session typed by hand (pure): minutes-since-midnight in and out,
// the form's seed, the past-midnight wrap and the instants it writes.
//
// Salvaged from the legacy `components/TimeEntrySheet.jsx`. Rules kept: the
// start and end are minutes since midnight; a session that ends before it
// starts ran past midnight and belongs wholly to the day it started (the
// store's rule); editing only the category or the note keeps the stored
// times and seconds exactly (`timeLocked`), so a sub-minute session survives
// a re-save.

import { dayKey, parseDayKey } from './dates.js'

const two = (n) => String(n).padStart(2, '0')

/** Minutes in a day. */
export const DAY_MIN = 24 * 60
/** The step a start or end picker moves in. */
export const MIN_STEP = 5

/** Minutes since midnight → 'HH:MM' (wrapping past a day). */
export function fmtMin(v) {
  const m = ((Math.round(Number(v)) % DAY_MIN) + DAY_MIN) % DAY_MIN
  return `${two(Math.floor(m / 60))}:${two(m % 60)}`
}

/** "7:30", "07:30", "730", "7h30" → minutes since midnight; null when it is not a time. */
export function parseMin(raw) {
  const s = String(raw ?? '').trim()
  const m = s.match(/^(\d{1,2})\s*[:.h]?\s*(\d{2})?$/i)
  if (!m) return null
  const h = Number(m[1])
  const mi = m[2] == null ? 0 : Number(m[2])
  if (!Number.isFinite(h) || !Number.isFinite(mi) || mi > 59) return null
  return Math.min(DAY_MIN, h * 60 + mi)
}

/** The local day before a day key. */
export function dayBefore(key) {
  const d = parseDayKey(key)
  d.setDate(d.getDate() - 1)
  return dayKey(d)
}

/**
 * The form's starting values: the session being edited, else the last half
 * hour ending now. `{ date, startMin, endMin, category, note }`.
 */
export function seedFor(entry, today, now = new Date()) {
  if (entry) {
    const v = entry.value || {}
    const started = v.startedAt || v.createdAt
    const d = started ? new Date(started) : new Date(now)
    const sm = d.getHours() * 60 + d.getMinutes()
    const secs = Number(v.value) || 0
    return { date: v.date || dayKey(d), startMin: sm, endMin: sm + Math.round(secs / 60), category: v.choice || '', note: v.note || '' }
  }
  const sm = now.getHours() * 60 + now.getMinutes()
  return { date: today, startMin: Math.max(0, sm - 30), endMin: sm, category: '', note: '' }
}

/** The minutes between a start and an end, wrapping past midnight (0..1439). */
export function spanMinutes(startMin, endMin) {
  return (((endMin - startMin) % DAY_MIN) + DAY_MIN) % DAY_MIN
}

/** Did this session run past midnight? */
export function crossesMidnight(startMin, endMin) {
  return endMin <= startMin && spanMinutes(startMin, endMin) > 0
}

/** Editing a session whose start, end and day were not touched keeps its stored times. */
export function timeLocked(editing, touched) {
  return !!editing && !touched
}

/** Can the form be saved? A day, not busy, and either locked times or a span over zero. */
export function canSaveSession({ hasTracker = true, date, busy = false, locked = false, startMin, endMin }) {
  return !!hasTracker && !!date && !busy && (locked || spanMinutes(startMin, endMin) > 0)
}

/**
 * The instants a typed session writes: `{ startedAt, endedAt, durationSeconds }`
 * as ISO strings (local wall time on `date`), or null when the date is not a day.
 */
export function sessionTimes(date, startMin, endMin) {
  const startedAt = new Date(`${date}T${fmtMin(startMin)}:00`)
  if (Number.isNaN(startedAt.getTime())) return null
  const durationSeconds = spanMinutes(startMin, endMin) * 60
  const endedAt = new Date(startedAt.getTime() + durationSeconds * 1000)
  return { startedAt: startedAt.toISOString(), endedAt: endedAt.toISOString(), durationSeconds }
}

/** The category choices: the tracker's own, with a removed one a session still carries kept first. */
export function categoryOptions(categories, current) {
  const list = categories || []
  return current && !list.includes(current) ? [current, ...list] : list
}

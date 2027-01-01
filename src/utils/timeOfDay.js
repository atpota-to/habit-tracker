// A time of day in words (D-64): "4:47 PM" or "16:47", as the reader picked.
//
// Twelve hours until the account says otherwise, wherever the device is: the
// Time format setting (`timeFormat`, kept with the other settings nobody else
// needs, utils/privateSettings.js). Always the wall clock of the time zone the
// device is in now, read from the moment itself, so a page opened after a
// flight says the new one. What is stored is never these words: a check-in's
// time stays 'HH:MM' and a moment an ISO stamp.
//
// Every screen prints a time through here (scripts/check-time-format.mjs fails one
// that builds its own). The figures are 0 to 9, as every clock's are (spec §7).
//
// Pure, except whose clock it is (`setTimeFormatViewer`), which the store keeps
// current before it redraws, as it does the units (utils/units.js
// #setUnitsViewer). Every function takes a format when a caller has one.

/** The two ways to write a time. */
export const TIME_FORMATS = ['12h', '24h']

/** How a time is written until the account picks. */
export const DEFAULT_TIME_FORMAT = '12h'

const clean = (format) => (TIME_FORMATS.includes(format) ? format : DEFAULT_TIME_FORMAT)

let reader = DEFAULT_TIME_FORMAT

/** Says how this reader has times written; anything but a format is the default. */
export function setTimeFormatViewer(format) {
  reader = clean(format)
}

/** How this reader has times written. */
export function timeFormat() {
  return reader
}

const DAY_MINUTES = 24 * 60
const CLOCK_RE = /^(\d{1,2}):(\d{2})$/

// Minutes after midnight for anything clockTime reads, or null.
function minutesOf(x) {
  if (typeof x === 'string') {
    const m = CLOCK_RE.exec(x.trim())
    if (m) return Number(m[1]) <= 24 && Number(m[2]) < 60 ? (Number(m[1]) * 60 + Number(m[2])) % DAY_MINUTES : null
  }
  if (x == null || x === '') return null
  const d = x instanceof Date ? x : new Date(x)
  return Number.isNaN(d.getTime()) ? null : d.getHours() * 60 + d.getMinutes()
}

const two = (n) => String(n).padStart(2, '0')
const half = (m) => (m < DAY_MINUTES / 2 ? 'AM' : 'PM')
const face = (m) => `${Math.floor(m / 60) % 12 || 12}:${two(m % 60)}`
// A space that never breaks, so "PM" is never alone on a line.
const write = (m, format) => (format === '24h' ? `${two(Math.floor(m / 60))}:${two(m % 60)}` : `${face(m)}\u00a0${half(m)}`)

/**
 * "4:47 PM" or "16:47"; '' for what is no time. `x` is a moment (a Date, an
 * ISO stamp or milliseconds, read on this device's clock) or a stored time
 * ('16:47').
 */
export function clockTime(x, format = reader) {
  const m = minutesOf(x)
  return m == null ? '' : write(m, clean(format))
}

/**
 * Two times said together, as { from, to } for the words between them: "9:05 to
 * 9:50 PM", "between 10:00 AM and 8:00 PM". The half of the day is said once,
 * with the later, where both are in it; never where the second comes round
 * again (11:00 PM to 10:00 PM).
 */
export function clockSpan(a, b, format = reader) {
  const from = minutesOf(a)
  const to = minutesOf(b)
  const f = clean(format)
  const once = f === '12h' && from != null && to != null && from < to && half(from) === half(to)
  return { from: once ? face(from) : clockTime(a, f), to: clockTime(b, f) }
}

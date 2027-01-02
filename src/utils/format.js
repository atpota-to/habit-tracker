// Display formatting helpers (dates, relative time, numbers).

function localKey(d) {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

export function relativeTime(iso) {
  if (!iso) return ''
  const t = new Date(iso).getTime()
  const s = Math.floor((Date.now() - t) / 1000)
  if (s < 45) return 'now'
  if (s < 3600) return `${Math.floor(s / 60)}m`
  if (s < 86400) return `${Math.floor(s / 3600)}h`
  const days = Math.floor(s / 86400)
  if (days < 7) return `${days}d`
  return new Date(iso).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
}

// "Today" / "Yesterday" / "Mon, Jun 30" for a YYYY-MM-DD string.
export function dayLabel(dateStr) {
  const today = localKey(new Date())
  const y = new Date()
  y.setDate(y.getDate() - 1)
  const yesterday = localKey(y)
  if (dateStr === today) return 'Today'
  if (dateStr === yesterday) return 'Yesterday'
  const d = new Date(`${dateStr}T00:00:00`)
  return d.toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' })
}

let ownLocale = null
let askedAt = 0
/**
 * The locale this device writes numbers in: formatNum's, and the one a typed
 * figure is read by (utils/scale.js#typedNumber). Asked for again at most
 * once a second (asking builds a formatter), so a language changed while the
 * app is open is followed, and a list of figures asks once.
 */
export function viewerLocale() {
  const at = Date.now()
  if (!ownLocale || Math.abs(at - askedAt) >= 1000) {
    ownLocale = new Intl.NumberFormat().resolvedOptions().locale
    askedAt = at
  }
  return ownLocale
}

// Building a formatter costs about forty times what using one does, and
// toLocaleString builds one a call, so each is kept: by its locale and every
// option it is built with.
const numberFormats = new Map()
function numberFormat(locale, min, max, grouped) {
  const key = `${locale}|${min}|${max}|${grouped}`
  let f = numberFormats.get(key)
  if (!f) {
    f = new Intl.NumberFormat(locale, { minimumFractionDigits: min, maximumFractionDigits: max, ...(grouped ? {} : { useGrouping: false }) })
    numberFormats.set(key, f)
  }
  return f
}

const dateFormats = new Map()
/**
 * A Date's local day in a locale's words, as `d.toLocaleDateString(locale,
 * options)` writes it, for `options` of weekday, year, month and day (at least
 * one of them). The formatter is kept in UTC and given the local day as a UTC
 * one, so a device that changes time zone is never read in the old one.
 */
export function dateInWords(d, options, locale) {
  const year = d.getFullYear()
  // No date, or a year Date.UTC would read as 19xx.
  if (!(year >= 100)) return d.toLocaleDateString(locale, options)
  const form = `${options.weekday}|${options.year}|${options.month}|${options.day}`
  let f = dateFormats.get(`${locale || viewerLocale()}|${form}`)
  if (!f) {
    f = new Intl.DateTimeFormat(locale, { weekday: options.weekday, year: options.year, month: options.month, day: options.day, timeZone: 'UTC' })
    // Kept under the language it was built in: viewerLocale's answer may be from just before the device changed it.
    dateFormats.set(`${f.resolvedOptions().locale}|${form}`, f)
  }
  return f.format(Date.UTC(year, d.getMonth(), d.getDate()))
}

export function formatNum(n) {
  if (n == null || Number.isNaN(n)) return '0'
  return numberFormat(once ? 'en-US' : viewerLocale(), 0, 3, true).format(Number(n))
}

/** "See all 7": the way to a whole list from a few of it, where nothing else on the screen says how many. */
export const seeAllLabel = (n) => `See all ${formatNum(n)}`

let once = false
/**
 * Runs `write`, whose text is written once for other people (a post, a card):
 * its figures are printed as American English does, since nobody knows where
 * it is read. `write` must finish before it returns.
 */
export function forOthers(write) {
  const was = once
  once = true
  try {
    return write()
  } finally {
    once = was
  }
}

/** A figure at `places` decimals in the reader's own signs ("1,650.50", "1.650,50"); `trim` drops the zeros at its end ("20", not "20.0"). */
export function formatPlaces(n, places, { trim = false, grouped = true } = {}) {
  // What rounds to nothing has no minus.
  const v = Math.abs(n) < 0.5 / 10 ** places ? 0 : Number(n)
  return numberFormat(once ? 'en-US' : viewerLocale(), trim ? 0 : places, places, grouped).format(v)
}

/** `toFixed` for a reader: the same digits, no thousands sign, the reader's decimal sign. */
export const formatFixed = (n, places, { trim = false } = {}) => formatPlaces(Number(n).toFixed(places), places, { trim, grouped: false })

// Compact number for tight spots (chart axes, chips) where a full grouped number
// overflows: 12,000 → "12k", 1,500 → "1.5k", 2,300,000 → "2.3M". Values under
// 1,000 keep their exact formatting. One decimal, trailing ".0" dropped.
export function formatCompact(n) {
  if (n == null || Number.isNaN(n)) return '0'
  const num = Number(n)
  const abs = Math.abs(num)
  if (abs < 1000) return formatNum(num)
  const units = [
    { v: 1e9, s: 'B' },
    { v: 1e6, s: 'M' },
    { v: 1e3, s: 'k' },
  ]
  for (const u of units) {
    if (abs >= u.v) return `${formatFixed(num / u.v, 1, { trim: true })}${u.s}`
  }
  return formatNum(num)
}

// A tracker READING — a measured value the user is trying to hit precisely.
// Full precision, thousands-separated, with its unit appended: (2000, 'ml') →
// "2,000 ml". NEVER compact a reading: "2k ml" throws away the digits the scrub
// mechanic exists to give, and a goal of 2 L that reads "2k ml" is worse than
// no reading at all. It must also read identically to the target it is measured
// against, so "1,250 / 2,000 ml" stays consistent.
//
// Pass a REAL (unscaled) number — run stored ints through utils/scale.js
// #fromStored first. Durations go through utils/duration.js#formatDuration and
// never come here; formatCompact stays for large UNITLESS counts (XP, followers).
export function formatReading(value, unit, dash = '—') {
  if (value == null || value === '' || Number.isNaN(Number(value))) return dash
  const n = formatNum(value)
  return unit ? `${n} ${unit}` : n
}

export function pluralize(n, one, many) {
  return `${n} ${n === 1 ? one : many || `${one}s`}`
}

/** Stars, 1 to 10 in halves of five: "4½ stars", "1 star", "½ star"; '' for none. */
export function starWords(n) {
  const v = Math.round(Number(n))
  if (!(v >= 1 && v <= 10)) return ''
  return `${Math.floor(v / 2) || ''}${v % 2 === 1 ? '½' : ''} ${v <= 2 ? 'star' : 'stars'}`
}

/** Names in a list: "Heart rate", "Heart rate and Power", "A, B and C", "A, B, C and 2 more". */
export function namesWords(names = []) {
  const list = (names || []).map((x) => String(x || '').trim()).filter(Boolean)
  if (list.length > 3) return `${list.slice(0, 3).join(', ')} and ${list.length - 3} more`
  return list.length > 1 ? `${list.slice(0, -1).join(', ')} and ${list[list.length - 1]}` : list[0] || ''
}

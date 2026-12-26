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

export function timeLabel(iso) {
  if (!iso) return ''
  return new Date(iso).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' })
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
/** The locale this device writes numbers in: formatNum's, and the one a typed figure is read by (utils/scale.js#typedNumber). */
export function viewerLocale() {
  if (!ownLocale) ownLocale = new Intl.NumberFormat().resolvedOptions().locale
  return ownLocale
}

export function formatNum(n) {
  if (n == null || Number.isNaN(n)) return '0'
  return Number(n).toLocaleString(undefined, { maximumFractionDigits: 3 })
}

let once = false
/**
 * Runs `write`, whose text is written once for other people (a post, a card):
 * the figures at a set number of places are printed as American English does,
 * since nobody knows where it is read. `write` must finish before it returns.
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
  return v.toLocaleString(once ? 'en-US' : viewerLocale(), { minimumFractionDigits: trim ? 0 : places, maximumFractionDigits: places, ...(grouped ? {} : { useGrouping: false }) })
}

/** `toFixed` for a reader: the same digits, no thousands sign, the reader's decimal sign. */
export const formatFixed = (n, places, { trim = false } = {}) => formatPlaces(Number(n).toFixed(places), places, { trim, grouped: false })

/** A clock's text ("52:10") in the reader's own digits, so it reads as the figures beside it do. */
export const readerDigits = (text) => (formatPlaces(9, 0) === '9' ? text : text.replace(/\d/g, (d) => formatPlaces(d, 0)))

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

// Scaled-integer conversion. ATProto records have no float type, so decimal
// values are stored as round(realValue * 10^scale) with `scale` on the tracker.

function clampScale(scale) {
  const s = Number.isFinite(scale) ? Math.trunc(scale) : 0
  return Math.max(0, Math.min(6, s))
}

// How a locale writes numbers: its thousands sign, its decimal sign, its own
// digits where they aren't 0 to 9, and what a figure grouped all through looks
// like. Read once for each locale; none, or one Intl doesn't know, groups nothing.
const NO_SIGNS = { group: '', decimal: '.', digits: null, groups: null, grouped: null }
const signs = new Map()
function signsOf(locale) {
  if (!locale) return NO_SIGNS
  if (!signs.has(locale)) {
    let made = NO_SIGNS
    try {
      const parts = new Intl.NumberFormat(locale).formatToParts(1234567.5)
      const sign = (type) => parts.find((p) => p.type === type)?.value || ''
      const digits = new Intl.NumberFormat(locale, { useGrouping: false }).format(9876543210)
      made = {
        group: sign('group'),
        decimal: sign('decimal') || '.',
        digits: digits === '9876543210' ? null : [...digits].reverse(),
        ...groupedAs(sign('group'), parts.filter((p) => p.type === 'integer').some((p, i) => i > 0 && [...p.value].length === 2)),
      }
    } catch {
      /* not a locale: read as with none */
    }
    signs.set(locale, made)
  }
  return signs.get(locale)
}

// `{ groups, grouped }`: every thousands sign in a text, as it is typed (any
// space for a space, either apostrophe for the Swiss one), and a figure
// grouped all through, in threes or, where the locale does (12,34,567), 3;2.
// Its decimals follow either sign but the one that groups.
function groupedAs(group, lakh) {
  if (!group) return { groups: null, grouped: null }
  const g = /\s/.test(group) ? '\\s' : /[’']/.test(group) ? "[’']" : `[${group}]`
  const d = group === '.' ? ',' : group === ',' ? '\\.' : '[.,]'
  const whole = `[1-9]\\d{0,2}(?:${g}\\d{3})+${lakh ? `|[1-9]\\d?(?:${g}\\d{2})+${g}\\d{3}` : ''}`
  return { groups: new RegExp(g, 'g'), grouped: new RegExp(`^[+-]?(?:${whole})(?:${d}\\d*)?$`) }
}

// The text with the locale's own digits as 0 to 9, a decimal sign that is
// neither a point nor a comma as a point, and any minus as "-".
function latin(text, { digits, decimal }) {
  let s = String(text)
    .replace(/[\u200e\u200f\u061c]/g, '')
    .replace(/\u2212/g, '-')
  if (digits) s = [...s].map((c) => (digits.includes(c) ? digits.indexOf(c) : c)).join('')
  return decimal === '.' || decimal === ',' ? s : s.replaceAll(decimal, '.')
}

/**
 * A figure as someone typed it, as the text Number() reads: a point for the
 * decimals and nothing between the thousands. Every number field is read here
 * (typedNumber), so one text means one thing all over the app.
 *
 * The app fills a field with the plain figure in every language: a point for
 * the decimals, at most the field's `places` of them, no grouping ("1500",
 * "71.4"; plainFigure). That always reads back as it was. Anything else was
 * typed, by someone who reads figures as the app writes them for their
 * `locale` (format.js#viewerLocale), and is read so:
 *
 * - Grouped all through as the locale groups, it is that number: "1,500" and
 *   "1,234.5" in English, "12,34,567" in Hindi, "1 500,5" in French, "1.234,5"
 *   in German. Groups of three will do in every locale, since a measured
 *   figure has them.
 * - Any other single comma is a decimal comma: "7,5", "10,25" and "0,500" in
 *   every locale, "1,500" where the comma is the decimal sign. A phone set to
 *   German has no point on its number pad.
 * - Any other text is what Number() makes of it.
 *
 * Only "1.500" where the point groups (German) could be two numbers: 1500 as
 * people there write it, or the app's own 1.5 in a field of three places. So
 * it is 1.5 where the field keeps three places or more, or doesn't say, and
 * 1500 where it keeps fewer, since the app never fills one of those with it.
 *
 * With no locale nothing is grouped. The caller passes the viewer's: this
 * file never asks the device.
 */
export function typedText(typed, { locale, places } = {}) {
  const known = signsOf(locale)
  const text = latin(typed, known).trim()
  const maybeOurs = known.group === '.' && !(places < 3) && /^[+-]?\d+\.\d{3}$/.test(text)
  const plain = known.grouped?.test(text) && !maybeOurs ? text.replace(known.groups, '') : text
  return plain.replace(',', '.')
}

/** A figure as someone typed it → a number, NaN where it is none (typedText has the rule). */
export const typedNumber = (typed, opts) => Number(typeof typed === 'string' ? typedText(typed, opts) : typed)

/** The text with the viewer's own digits as 0 to 9 ("٥٢:١٠" → "52:10"), for what isn't a plain figure. */
export const latinDigits = (text, locale) => latin(text ?? '', signsOf(locale))

/** What a stepper lets into its field: digits, with a point or a comma where the value has `places`. */
export const typedDigits = (text, { locale, places = 0 } = {}) => latin(text, signsOf(locale)).replace(places > 0 ? /[^0-9.,]/g : /[^0-9]/g, '')

/** A figure as a field is filled with it: a point for the decimals, at most `places`, and no grouping. */
export function plainFigure(n, places = 0) {
  const v = Number(n)
  return Number.isFinite(v) ? String(Number(v.toFixed(clampScale(places)))) : ''
}

export function toStored(value, scale = 0) {
  const s = clampScale(scale)
  return Math.round(Number(value) * 10 ** s)
}

export function fromStored(stored, scale = 0) {
  const s = clampScale(scale)
  return Number(stored) / 10 ** s
}

/**
 * The first number in a record that atproto can't hold, `{ path, value }`
 * ("goal.targetValue"), or null. It has integers alone, and a host takes only
 * the safe ones: a fraction, or a figure past 2^53, it refuses; NaN and
 * Infinity are null in JSON, which it takes, so nothing but this stops them.
 */
export function numberFault(record, path = '', depth = 0) {
  if (typeof record === 'number') return Number.isSafeInteger(record) ? null : { path, value: record }
  if (!record || typeof record !== 'object' || ArrayBuffer.isView(record) || depth > 16) return null
  for (const [key, v] of Object.entries(record)) {
    const found = numberFault(v, path ? `${path}.${key}` : key, depth + 1)
    if (found) return found
  }
  return null
}

/**
 * What a write refused for a `numberFault` says. Only a figure too large can
 * be typed (each field rounds to its own places); the other is a fault of ours.
 */
export function numberFaultWords(fault) {
  return Math.abs(fault?.value) > Number.MAX_SAFE_INTEGER ? 'That number is too large to save.' : 'That wasn’t saved: one of its numbers can’t be kept.'
}

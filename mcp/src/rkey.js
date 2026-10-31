// Pure helpers, ported 1:1 from the web app so MCP-written records land on the
// exact same rkeys / scaled integers the app uses (no duplicate days, values
// round-trip identically). See src/utils/{tid,scale}.js and trackerService.js.

import { createHash } from 'node:crypto'

export const NS = 'to.atpota.tracker'
export const COLLECTIONS = {
  number: `${NS}.number`,
  time: `${NS}.time`,
  list: `${NS}.list`,
  dataset: `${NS}.dataset`,
  project: `${NS}.project`,
  entry: `${NS}.entry`,
}
// The one substrate that keeps a numeric per-day entry (deterministic-rkey
// upsert): logging the same day again overwrites it.
export const NUMBER_SUBSTRATE = 'number'
// Substrates that keep entry records at all: number via `log` (deterministic
// day rkey), time via `log_session`, list via `log_note` and dataset via
// `log_row` (all three TID rkeys, many entries per day, append-only). Project
// is milestone-based (no entries).
export const LOGGABLE = ['number', 'time', 'list', 'dataset']
// Only the number substrate addresses entries by a deterministic per-day rkey.
export const usesDayRkey = (substrate) => substrate === NUMBER_SUBSTRATE

const B32_LOWER = 'abcdefghijklmnopqrstuvwxyz234567'

function base32FromBytes(bytes) {
  let bits = 0
  let value = 0
  let out = ''
  for (const b of bytes) {
    value = (value << 8) | b
    bits += 8
    while (bits >= 5) {
      out += B32_LOWER[(value >>> (bits - 5)) & 31]
      bits -= 5
    }
  }
  if (bits > 0) out += B32_LOWER[(value << (5 - bits)) & 31]
  return out
}

// Deterministic 13-char entry rkey: base32(sha256(`${trackerUri}|${date}`)).
export function deterministicEntryRkey(trackerUri, date) {
  const digest = createHash('sha256').update(`${trackerUri}|${date}`).digest()
  return base32FromBytes(new Uint8Array(digest)).slice(0, 13)
}

const B32_SORTABLE = '234567abcdefghijklmnopqrstuvwxyz'

let _lastMicros = 0
const _clockId = Math.floor(Math.random() * 1024)

// Monotonic TID (13-char base32-sortable), for list/dataset entry rkeys — many
// entries per day, so NOT the deterministic per-day rkey. Encodes
// (microsecond timestamp << 10 | clockId), same algorithm as src/utils/tid.js.
export function generateTid() {
  let micros = Date.now() * 1000
  if (micros <= _lastMicros) micros = _lastMicros + 1
  _lastMicros = micros
  let n = (BigInt(micros) << 10n) | BigInt(_clockId & 0x3ff)
  let s = ''
  for (let i = 0; i < 13; i++) {
    s = B32_SORTABLE[Number(n & 31n)] + s
    n >>= 5n
  }
  return s
}

function clampScale(scale) {
  const s = Number.isFinite(scale) ? Math.trunc(scale) : 0
  return Math.max(0, Math.min(6, s))
}

// realValue -> stored scaled integer, and back.
export function toStored(value, scale = 0) {
  return Math.round(Number(value) * 10 ** clampScale(scale))
}
export function fromStored(stored, scale = 0) {
  return Number(stored) / 10 ** clampScale(scale)
}

// Local civil date (YYYY-MM-DD) of an instant in a given IANA timezone. en-CA
// formats as YYYY-MM-DD. Falls back to the UTC date if the tz is invalid.
export function dayInTz(at, tz) {
  try {
    return new Intl.DateTimeFormat('en-CA', {
      timeZone: tz || 'UTC',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).format(at)
  } catch {
    return at.toISOString().slice(0, 10)
  }
}

// Today's local civil date (YYYY-MM-DD) in a given IANA timezone.
export function todayInTz(tz) {
  return dayInTz(new Date(), tz)
}

// The entry lexicon's string limits (lexicons/to.atpota.tracker.entry.json):
// each is a grapheme count and a UTF-8 byte count, and both must hold.
export const ENTRY_LIMITS = {
  note: { graphemes: 3000, bytes: 30000 },
  title: { graphemes: 200, bytes: 640 },
  choice: { graphemes: 100, bytes: 200 },
  text: { graphemes: 3000, bytes: 30000 }, // #fieldValue.text
}

const segmenter = typeof Intl !== 'undefined' && Intl.Segmenter ? new Intl.Segmenter(undefined, { granularity: 'grapheme' }) : null

// A string held to a lexicon string's two limits: at most `graphemes`
// graphemes AND at most `bytes` UTF-8 bytes, cut on a grapheme boundary (never
// mid-emoji). Same as the app's src/utils/trackerDraft.js#clampText.
export function clampText(s, { graphemes, bytes = Infinity }) {
  const t = String(s ?? '')
  const parts = segmenter ? Array.from(segmenter.segment(t), (x) => x.segment) : Array.from(t)
  const out = []
  let used = 0
  for (const g of parts) {
    if (out.length >= graphemes) break
    const b = Buffer.byteLength(g, 'utf8')
    if (used + b > bytes) break
    out.push(g)
    used += b
  }
  return out.join('')
}

// Loose YYYY-MM-DD validation.
export function isValidDate(d) {
  return typeof d === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(d)
}

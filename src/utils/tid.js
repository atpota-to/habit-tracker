// Record key helpers.
// - generateTid/generateRkey: a TID (13-char base32-sortable) for tracker rkeys
//   and for list/dataset entry rkeys (many-per-day, append-only — see below).
// - tidFrom: the same encoding from a given time and clock id (pure), for a
//   TID that must come out the same every time (an imported workout's rkey).
// - tidMillis: the moment a TID was made (pure), for a record known only by its
//   address (utils/linkSources.js).
// - deterministicEntryRkey: a stable rkey derived from (trackerUri, date) so
//   re-logging the same day upserts the same entry record instead of duplicating.
//
// Entry rkey model follows the tracker substrate:
// - number substrate: one datapoint per (tracker, date) → deterministicEntryRkey
//   (re-logging a day overwrites, never duplicates).
// - list / dataset substrates: many pages per day → fresh generateTid() rkeys,
//   appended (never the deterministic day rkey, which would overwrite same-day
//   pages).

const B32_SORTABLE = '234567abcdefghijklmnopqrstuvwxyz'

let _lastMicros = 0
const _clockId = Math.floor(Math.random() * 1024)

// A TID from its two parts (pure): (micros << 10 | clockId & 0x3ff) as 13
// base32-sortable chars. `micros` is a non-negative integer below 2^53, so
// the 64-bit value's top bit stays clear and the first char is one of
// 234567ab (inside a TID's 234567abcdefghij). null for anything else. TIDs
// sort by `micros`, then by the clock id. utils/route.js#importRkey builds an
// imported workout's rkey with it (the workout's start and a clock id from
// its source), so the same workout always gets the same, valid,
// start-ordered rkey.
export function tidFrom(micros, clockId = 0) {
  if (!Number.isSafeInteger(micros) || micros < 0) return null
  let n = (BigInt(micros) << 10n) | BigInt((Number(clockId) || 0) & 0x3ff)
  let s = ''
  for (let i = 0; i < 13; i++) {
    s = B32_SORTABLE[Number(n & 31n)] + s
    n >>= 5n
  }
  return s
}

const TID = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/

// When a TID was made, in milliseconds since 1970; null for a key that isn't
// one. Whoever wrote the record chose the key, so it says what they say.
export function tidMillis(rkey) {
  if (typeof rkey !== 'string' || !TID.test(rkey)) return null
  let n = 0n
  for (const c of rkey) n = (n << 5n) | BigInt(B32_SORTABLE.indexOf(c))
  return Number((n >> 10n) / 1000n)
}

// Monotonic TID. Encodes (microsecond timestamp << 10 | clockId) as 13 chars.
export function generateTid() {
  let micros = Date.now() * 1000
  if (micros <= _lastMicros) micros = _lastMicros + 1
  _lastMicros = micros
  return tidFrom(micros, _clockId)
}

// Alias matching anisota's helper name.
export const generateRkey = generateTid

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

// Deterministic 13-char rkey for an entry: base32(sha256(trackerUri|date)).
// One datapoint per (tracker, date) for the NUMBER substrate. List and dataset
// substrates are the exception: they append many pages per day, so they use
// generateTid() rkeys instead (see trackerStore.addListEntry / addRow) — never
// this helper.
export async function deterministicEntryRkey(trackerUri, date) {
  const data = new TextEncoder().encode(`${trackerUri}|${date}`)
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', data))
  return base32FromBytes(digest).slice(0, 13)
}

// Deterministic 13-char rkey from an arbitrary string (e.g. a challenge URI), so
// re-writing the same logical record (like a join) upserts instead of duplicating.
export async function deterministicRkey(input) {
  const data = new TextEncoder().encode(String(input))
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', data))
  return base32FromBytes(digest).slice(0, 13)
}

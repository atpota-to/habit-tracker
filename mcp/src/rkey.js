// Pure helpers, ported 1:1 from the web app so MCP-written records land on the
// exact same rkeys / scaled integers the app uses (no duplicate days, values
// round-trip identically). See src/utils/{tid,scale}.js and trackerService.js.

import { createHash } from 'node:crypto'

export const NS = 'to.atpota.tracker'
export const COLLECTIONS = {
  habit: `${NS}.habit`,
  target: `${NS}.target`,
  average: `${NS}.average`,
  project: `${NS}.project`,
  entry: `${NS}.entry`,
}
// Kinds that keep a per-day entry record (project is milestone-based).
export const LOGGABLE_KINDS = ['habit', 'target', 'average']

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

// Local civil date (YYYY-MM-DD) in a given IANA timezone. en-CA formats as
// YYYY-MM-DD. Falls back to UTC if the tz is invalid.
export function todayInTz(tz) {
  try {
    return new Intl.DateTimeFormat('en-CA', {
      timeZone: tz || 'UTC',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).format(new Date())
  } catch {
    return new Date().toISOString().slice(0, 10)
  }
}

// Loose YYYY-MM-DD validation.
export function isValidDate(d) {
  return typeof d === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(d)
}

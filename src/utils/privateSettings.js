// Settings kept in the owner's personal space (D-50): what moves there from
// the public preferences record, how the two read as one, whether this
// sign-in may write there, and how the times set for each check-in go between
// this device and the record. Pure: no store, no network, no DOM; asserted by
// scripts/check-private-space.mjs.
//
// What others read stays public: `units` (a link preview's figures are in the
// owner's), `showStreak`, `bskyGraph` (the index reads it) and `onboardedAt`
// (first run is decided before any space is read).

/** The preferences kept in app.ethogram.privateSettings where the account can. */
export const PRIVATE_KEYS = ['theme', 'timeFormat', 'haptics', 'bskyApp', 'defaultVisibility', 'defaultEngagement', 'autoShareEnabled']

/**
 * The public record's word that they are kept there: true once any is. A
 * device that can't read the private ones then knows their absence isn't a
 * choice, so nothing is posted by itself and a new tracker starts off the
 * profile until it can (trackerStore#settingsSettled).
 */
export const KEPT_PRIVATE = 'inPrivateSpace'

const obj = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : null)
const at = (v) => {
  const t = Date.parse(typeof v === 'string' ? v : '')
  return Number.isFinite(t) ? t : 0
}

/**
 * The two records as one (`state.settings`). The private one's value wins,
 * unless the public record still carries the field and was written later: a
 * build or a sign-in that can't write there changed it, and it is moved again.
 * `inPrivateSpace` is answered by holding the private one, so it is left out
 * then. Null where neither is held.
 */
export function joinSettings(pub, priv) {
  const a = obj(pub)
  const b = obj(priv)
  if (!a && !b) return null
  const out = { ...(a || {}) }
  const later = at(a?.updatedAt) > at(b?.updatedAt)
  for (const k of PRIVATE_KEYS) {
    if (b?.[k] === undefined || (later && a?.[k] !== undefined)) continue
    out[k] = b[k]
  }
  if (b) delete out[KEPT_PRIVATE]
  return out
}

/** `fields` cut in two: those the private record keeps, and the rest. */
export function splitSettings(fields = {}) {
  const mine = {}
  const rest = {}
  for (const [k, v] of Object.entries(fields)) (PRIVATE_KEYS.includes(k) ? mine : rest)[k] = v
  return { private: mine, public: rest }
}

/** The moved fields a public record still carries, or null for none. */
export function movedFieldsIn(pub) {
  const found = PRIVATE_KEYS.filter((k) => obj(pub)?.[k] !== undefined)
  return found.length ? Object.fromEntries(found.map((k) => [k, pub[k]])) : null
}

/**
 * Does a sign-in's scope let the app write `collection` into `authority`'s
 * spaces of `type`? The account's server writes a type's declared collections
 * into the grant when it issues a token, and again at each refresh, so one
 * from before the collection was published doesn't list it yet. A word that
 * lists none is no: only what is named is known to be allowed.
 */
export function spaceGrantCovers(scope, type, collection, authority) {
  return String(scope || '')
    .split(/\s+/)
    .some((word) => {
      const [head, query = ''] = word.split('?')
      if (head !== `space:${type}` && head !== 'space:*') return false
      const q = new URLSearchParams(query)
      const whose = q.get('authority') || 'self'
      if (whose !== '*' && whose !== 'self' && whose !== authority) return false
      const actions = q.getAll('action')
      if (actions.length && !['create', 'update', 'delete'].every((a) => actions.includes(a))) return false
      const named = q.getAll('collection')
      return named.includes('*') || named.includes(collection)
    })
}

/* ==========================================================================
   The times set for each check-in
   ========================================================================== */

const CLOCK_RE = /^([01]\d|2[0-3]):[0-5]\d$/
const clock = (v) => (typeof v === 'string' && CLOCK_RE.test(v) ? v : null)
const MAX_ITEMS = 64

/** A record's `checkinTimes`, read strictly: a Map of check-in id to { times, window, at }. */
export function timesIn(value) {
  const out = new Map()
  for (const it of Array.isArray(value?.checkinTimes) ? value.checkinTimes : []) {
    if (!obj(it) || typeof it.checkin !== 'string' || !it.checkin || !at(it.updatedAt)) continue
    const from = clock(it.from)
    const to = clock(it.to)
    const was = out.get(it.checkin)
    if (was && at(was.at) >= at(it.updatedAt)) continue
    out.set(it.checkin, {
      times: [...new Set((Array.isArray(it.times) ? it.times : []).filter(clock))].sort().slice(0, 24),
      window: from && to && from !== to ? { from, to } : null,
      at: it.updatedAt,
    })
  }
  return out
}

const sameTimes = (a, b) => JSON.stringify([a?.times || [], a?.window || null]) === JSON.stringify([b?.times || [], b?.window || null])
const itemOf = (id, s, updatedAt) => ({
  checkin: id,
  ...(s.times?.length ? { times: s.times } : {}),
  ...(s.window ? { from: s.window.from, to: s.window.to } : {}),
  updatedAt,
})

const STRAY_MS = 30 * 24 * 60 * 60 * 1000
/**
 * This device's times and the record's, brought together. For each check-in of
 * `ids` the later one wins. Times this device set before it kept a stamp give
 * way to the record's, and go up where it has none.
 *
 *   device   { [id]: { times, window, at } } as this device has them
 *   value    the private settings record's value (null for none)
 *   ids      every check-in there is; null while they aren't known whole
 *   gone     check-ins deleted here, whose times go. One merely not known here
 *            may be another device's, made a moment ago, so it is dropped only
 *            once it is a month old.
 *   → { toDevice: { [id]: { times, window, at } }, items } `items` is the
 *     record's new `checkinTimes`, or null when it stands as it is
 */
export function reconcileTimes({ device = {}, value = null, ids = null, gone = [], now = new Date().toISOString() } = {}) {
  const held = timesIn(value)
  const next = new Map(held)
  const toDevice = {}
  let changed = false
  for (const id of ids || Object.keys(device)) {
    const mine = device[id]
    const has = !!mine && ((mine.times || []).length > 0 || !!mine.window)
    const theirs = held.get(id) || null
    if (!theirs) {
      if (!has) continue
      next.set(id, { times: mine.times || [], window: mine.window || null, at: mine.at || now })
      changed = true
    } else if (mine?.at && at(mine.at) > at(theirs.at)) {
      next.set(id, { times: mine.times || [], window: mine.window || null, at: mine.at })
      changed = true
    } else if (!sameTimes(mine, theirs) || mine?.at !== theirs.at) {
      toDevice[id] = theirs
    }
  }
  for (const [id, s] of [...next]) {
    if (!gone.includes(id) && !(ids && !ids.includes(id) && at(now) - at(s.at) > STRAY_MS)) continue
    next.delete(id)
    delete toDevice[id]
    changed = true
  }
  return { toDevice, items: changed ? [...next].slice(-MAX_ITEMS).map(([id, s]) => itemOf(id, s, s.at)) : null }
}

// Auto-tracking: derive a tracker's datapoints from another AT Protocol
// collection in the user's own repo (e.g. app.bsky.feed.post → posts per day,
// fm.teal.alpha.feed.play → scrobbles / unique artists).
//
// These are PURE, network-free helpers. connectionService.js does the reads;
// here we only map raw record values onto synthetic entries shaped exactly like
// real to.atpota.tracker.entry records ({ value: { date, value } }) so every
// existing metric / heatmap / progress path (utils/metrics.js) renders them
// unchanged. Values are scaled to the tracker's `scale`, matching manual entries.

import { toStored, fromStored } from './scale.js'

// Does this tracker pull its data from a connected collection?
export function hasConnection(tracker) {
  return !!tracker?.value?.connection?.collection
}

/**
 * The apps we can name (spec §2.6: plain words; an NSID only for an app we
 * don't know). `one`/`many` are the record in words; `about` is the picker's
 * line; `dateField` is the date each record carries (teal.fm plays are dated
 * by when they played, not when they were written). utils/connectionForm.js
 * re-exports it; the tracker page and check-in setup name a source from it.
 */
export const KNOWN_SOURCES = [
  { collection: 'app.bsky.feed.post', name: 'Bluesky posts', one: 'post', many: 'posts', about: 'Each post you write', dateField: 'createdAt' },
  { collection: 'fm.teal.alpha.feed.play', name: 'teal.fm plays', one: 'play', many: 'plays', about: 'Each song you play', dateField: 'playedTime' },
  { collection: 'app.bsky.feed.like', name: 'Bluesky likes', one: 'like', many: 'likes', about: 'Each post you like', dateField: 'createdAt' },
  { collection: 'app.bsky.feed.repost', name: 'Bluesky reposts', one: 'repost', many: 'reposts', about: 'Each post you repost', dateField: 'createdAt' },
  { collection: 'app.bsky.graph.follow', name: 'Bluesky follows', one: 'follow', many: 'follows', about: 'Each account you follow', dateField: 'createdAt' },
]

const KNOWN_BY_ID = new Map(KNOWN_SOURCES.map((s) => [s.collection, s]))

/** A known app's entry in KNOWN_SOURCES, or null. */
export function knownSource(collection) {
  return KNOWN_BY_ID.get(String(collection || '').trim()) || null
}

/** The date a source's records are put on a day by when none is given: playedTime for teal.fm, else createdAt. */
export function usualDateField(collection) {
  return knownSource(collection)?.dateField || 'createdAt'
}

/** Does a connected tracker count records (how many, or how many new ones), rather than add up a number? */
export function countsRecords(tracker) {
  if (!hasConnection(tracker)) return false
  const m = tracker.value.connection.metric || 'count'
  return m === 'count' || m === 'distinct'
}

/**
 * A connected count's unit for one figure: "1 post", "2 posts". The unit
 * New tracker fills in is the source's plural, so one record reads singular.
 * Any other unit (or tracker) comes back as stored.
 */
export function unitFor(tracker, n) {
  const unit = tracker?.value?.unit || ''
  if (Number(n) !== 1 || !unit || !hasConnection(tracker) || (tracker.value.connection.metric || 'count') !== 'count') return unit
  const k = knownSource(tracker.value.connection.collection)
  if (k && unit === k.many) return k.one
  return unit === 'records' ? 'record' : unit
}

// Resolve a dot-path ("a.b.c") against a record; undefined if any hop is missing.
export function getByPath(obj, path) {
  if (!path) return undefined
  return String(path)
    .split('.')
    .reduce((o, k) => (o == null ? undefined : o[k]), obj)
}

// Local civil date (YYYY-MM-DD) from a record's timestamp field. Falls back to
// the record's own createdAt, then indexedAt. Returns null when unparseable.
export function recordLocalDate(rec, dateField = 'createdAt') {
  const raw = getByPath(rec, dateField) ?? rec?.createdAt ?? rec?.indexedAt
  if (!raw) return null
  const d = new Date(raw)
  if (Number.isNaN(d.getTime())) return null
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

// Local civil date (YYYY-MM-DD) for an ISO timestamp — e.g. connection.connectedAt
// → the window start used to decide backfill vs going-forward entries.
export function localDateOf(iso) {
  if (!iso) return null
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return null
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

// The time (ms) a TID record key was made, or null for a key that isn't a
// TID (a `self`, a hash, a name). A TID is 13 base32-sortable characters:
// microseconds since 1970, then a 10-bit clock id. A key that decodes to a
// time before 2023 or more than a day from now isn't taken for one.
const TID_RE = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/
const B32_SORTABLE = '234567abcdefghijklmnopqrstuvwxyz'
const TID_FLOOR_MS = Date.UTC(2023, 0, 1)
export function tidTime(rkey, now = Date.now()) {
  const s = String(rkey ?? '')
  if (!TID_RE.test(s)) return null
  let n = 0n
  for (const ch of s) n = (n << 5n) | BigInt(B32_SORTABLE.indexOf(ch))
  const ms = Number(n >> 10n) / 1000
  return ms >= TID_FLOOR_MS && ms <= now + 86400000 ? Math.floor(ms) : null
}

/** Local midnight (ms) at the start of a YYYY-MM-DD day, or null. */
export function startOfLocalDay(date) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(date || ''))
  return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])).getTime() : null
}

/**
 * Is a connection's day the day its records were written (the source's
 * usual date: createdAt, or teal.fm's playedTime), so a record's day falls
 * at or before its key's time? A "Day from" another field (an event's own
 * start, say) can fall on any day, after its key's time too.
 */
export function datedByKey(connection) {
  const dateField = connection?.dateField || 'createdAt'
  return dateField === 'createdAt' || dateField === usualDateField(connection?.collection)
}

/**
 * The last day a read that stopped at its page cap may have seen only part
 * of (YYYY-MM-DD), so a sync leaves it and every day before it as they are.
 * listRecords pages newest first by record key; when the last record read
 * has a TID key, every record made after it was read, so the cut is that
 * record's day, by its key's time or its own date, whichever is later.
 * That holds only while a record's day falls at or before its key's time
 * (datedByKey): with a "Day from" another field, a record not read can
 * fall on any day, so no day counts as whole ('9999-12-31'). Nor does any
 * when the last key isn't a TID (the order says nothing about time).
 * `oldest` is { at, value } from connectionService.listForeignRecords;
 * null (nothing read) is no cut.
 */
export function partialReadFloor(oldest, connection) {
  if (!oldest) return null
  if (oldest.at == null || !datedByKey(connection)) return '9999-12-31'
  const byKey = localDateOf(new Date(oldest.at).toISOString())
  const byDate = recordLocalDate(oldest.value, connection?.dateField || 'createdAt')
  return byDate && byDate > byKey ? byDate : byKey
}

// The condition operators a #connectionFilter can use.
export const FILTER_OPS = [
  { op: 'eq', label: 'is', needsValue: true },
  { op: 'neq', label: 'is not', needsValue: true },
  { op: 'contains', label: 'contains', needsValue: true },
  { op: 'exists', label: 'exists', needsValue: false },
  { op: 'absent', label: 'is empty', needsValue: false },
]
const opNeedsValue = (op) => FILTER_OPS.find((o) => o.op === op)?.needsValue ?? true

// Evaluate a single condition against a record (string comparison, like the
// value at `path` coerced to text). Arrays test element-wise for eq/contains.
function testFilter(rec, f) {
  const v = getByPath(rec, f.path)
  const op = f.op || 'eq'
  if (op === 'exists') return v != null && v !== ''
  if (op === 'absent') return v == null || v === '' || (Array.isArray(v) && v.length === 0)
  const target = String(f.equals ?? '')
  if (op === 'contains') {
    if (Array.isArray(v)) return v.some((x) => String(x ?? '').includes(target))
    return String(v ?? '').includes(target)
  }
  if (op === 'neq') {
    if (Array.isArray(v)) return !v.some((x) => String(x ?? '') === target)
    return String(v ?? '') !== target
  }
  // eq
  if (Array.isArray(v)) return v.some((x) => String(x ?? '') === target)
  return String(v ?? '') === target
}

// Every AND-ed condition must pass for a record to count.
export function matchesFilters(rec, filters) {
  if (!Array.isArray(filters) || !filters.length) return true
  return filters.every((f) => f && testFilter(rec, f))
}

// Flatten a record into leaf dot-paths with a short value preview, for the
// condition builder's "fields in a sample record" suggestions. Descends objects;
// treats arrays as leaves (records like facets/embed vary in length) but still
// surfaces the keys of an array's first object element, without an index, so
// paths like `embed.images` or `reply.parent.uri` are discoverable.
export function flattenPaths(obj, prefix = '', out = [], seen = 0) {
  if (seen > 4 || obj == null || typeof obj !== 'object') return out
  if (Array.isArray(obj)) {
    if (prefix) out.push({ path: prefix, preview: `[${obj.length}]`, array: true })
    if (obj.length && obj[0] && typeof obj[0] === 'object' && !Array.isArray(obj[0])) {
      flattenPaths(obj[0], prefix, out, seen + 1)
    }
    return out
  }
  for (const [k, v] of Object.entries(obj)) {
    const path = prefix ? `${prefix}.${k}` : k
    if (v != null && typeof v === 'object') {
      flattenPaths(v, path, out, seen + 1)
    } else {
      out.push({ path, preview: previewValue(v) })
    }
  }
  return out
}

function previewValue(v) {
  const s = v == null ? '' : String(v)
  return s.length > 40 ? `${s.slice(0, 39)}…` : s
}

function toEntries(perDay, scale) {
  return Object.keys(perDay)
    .sort()
    .map((date) => ({
      synthetic: true, // marker: derived, never written to the PDS
      rkey: `conn-${date}`,
      value: { date, value: toStored(perDay[date], scale) },
    }))
}

// Map foreign record VALUES → synthetic entries per the connection config.
// `records` are the raw `value` objects from listRecords rows.
//   count    → # matching records per day
//   distinct → # distinct `field` values first seen that day (sum-aggregate for a
//              cumulative unique total, e.g. "listen to 100 artists")
//   sum      → per-day total of the numeric `field`
// opts.since (YYYY-MM-DD) drops days before that local day — the going-forward
// window starts at connection.connectedAt; a backfill passes no `since` to include
// all history. Distinct first-seen is worked out over EVERY record read, and only
// then cut to the window: an artist played before connecting is not "new" after
// it, so the preview, an import and the forward sync give the same figures.
export function deriveEntries(records, connection, scale = 0, opts = {}) {
  if (!connection?.collection) return []
  const metric = connection.metric || 'count'
  const dateField = connection.dateField || 'createdAt'
  const since = opts.since || null
  const withDate = []
  for (const r of records || []) {
    if (!matchesFilters(r, connection.filters)) continue
    const date = recordLocalDate(r, dateField)
    if (!date) continue
    withDate.push({ r, date })
  }
  const perDay = {}

  if (metric === 'distinct') {
    const firstSeen = new Map() // field value → earliest local date seen (all records)
    for (const { r, date } of withDate) {
      const raw = getByPath(r, connection.field)
      // A list (a post's langs) is its values, element-wise like a condition;
      // each value is keyed by its text, so a new array is not a new value.
      for (const v of Array.isArray(raw) ? raw : [raw]) {
        if (v == null || v === '') continue
        const key = typeof v === 'object' ? JSON.stringify(v) : String(v)
        const prev = firstSeen.get(key)
        if (prev == null || date < prev) firstSeen.set(key, date)
      }
    }
    for (const date of firstSeen.values()) {
      if (since && date < since) continue
      perDay[date] = (perDay[date] || 0) + 1
    }
    return toEntries(perDay, scale)
  }

  for (const { r, date } of withDate) {
    if (since && date < since) continue
    if (metric === 'sum') {
      const raw = Number(getByPath(r, connection.field))
      if (!Number.isFinite(raw)) continue
      perDay[date] = (perDay[date] || 0) + raw
    } else {
      perDay[date] = (perDay[date] || 0) + 1
    }
  }
  return toEntries(perDay, scale)
}

// Normalize an editor draft into a storable connection (drop blanks). Returns
// null when there's no collection (i.e. nothing to connect).
export function cleanConnection(draft) {
  const collection = (draft?.collection || '').trim()
  if (!collection) return null
  const metric = draft.metric || 'count'
  const out = { collection, metric }
  if (metric !== 'count' && draft.field) out.field = draft.field.trim()
  // A date field left blank is the source's usual one (teal.fm's playedTime),
  // which is what the form shows as its placeholder.
  const dateField = (draft.dateField || '').trim() || usualDateField(collection)
  if (dateField && dateField !== 'createdAt') out.dateField = dateField
  const filters = []
  for (const f of draft.filters || []) {
    const path = (f?.path || '').trim()
    if (!path) continue
    const op = f.op || 'eq'
    const needsValue = opNeedsValue(op)
    if (needsValue && (f.equals === '' || f.equals == null)) continue // incomplete condition
    const cond = { path, op }
    if (needsValue) cond.equals = String(f.equals)
    filters.push(cond)
  }
  if (filters.length) out.filters = filters
  return out
}

// A short human summary of a derived series, for the connection editor preview.
export function summarizeEntries(entries, metric = 'count') {
  const days = entries.length
  const total = entries.reduce((s, e) => s + (Number(e.value?.value) || 0), 0)
  return { days, total, metric }
}

/**
 * Does this look like an NSID (at least three dot-separated segments, each a
 * letter then letters, digits or hyphens)? For accepting a typed collection.
 */
export function looksLikeNsid(s) {
  return /^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i.test(String(s ?? '').trim())
}

/**
 * The day a connection's "past" ends: its `connectedAt` local day for one
 * already connected, else today (`now`). The same boundary the sync tags
 * `backfill: true` at.
 */
export function previewWindowStart(connection, now = new Date()) {
  return localDateOf(connection?.connectedAt) || localDateOf(now.toISOString())
}

/**
 * A connection preview's figures. `res` is `previewConnection`'s result
 * (`{ entries, records, capped, ... }`, entries scaled to `scale`); returns it
 * with `days` (days that have a value), `total` (the real, unscaled sum) and
 * `past` (days before `previewWindowStart`, which arrive only through an
 * import). Null without a result.
 */
export function summarizePreview(res, connection, scale = 0, now = new Date()) {
  if (!res) return null
  const entries = res.entries || []
  const sum = summarizeEntries(entries, connection?.metric || 'count')
  const start = previewWindowStart(connection, now)
  const past = entries.filter((e) => (e.value?.date || '') < start).length
  return { ...res, days: sum.days, total: fromStored(sum.total, scale), past }
}

// Auto-tracking: derive a tracker's datapoints from another AT Protocol
// collection in the user's own repo (e.g. app.bsky.feed.post → posts per day,
// fm.teal.alpha.feed.play → scrobbles / unique artists).
//
// These are PURE, network-free helpers. connectionService.js does the reads;
// here we only map raw record values onto synthetic entries shaped exactly like
// real to.atpota.tracker.entry records ({ value: { date, value } }) so every
// existing metric / heatmap / progress path (utils/metrics.js) renders them
// unchanged. Values are scaled to the tracker's `scale`, matching manual entries.

import { toStored } from './scale.js'

// Does this tracker pull its data from a connected collection?
export function hasConnection(tracker) {
  return !!tracker?.value?.connection?.collection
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

// Every AND-ed equality filter must match (string comparison) for a record to count.
export function matchesFilters(rec, filters) {
  if (!Array.isArray(filters) || !filters.length) return true
  return filters.every((f) => f && String(getByPath(rec, f.path) ?? '') === String(f.equals ?? ''))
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
// opts.since (YYYY-MM-DD) drops records before that local day — the going-forward
// window starts at connection.connectedAt; a backfill passes no `since` to include
// all history. Distinct first-seen is computed within whatever window survives.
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
    if (since && date < since) continue
    withDate.push({ r, date })
  }
  const perDay = {}

  if (metric === 'distinct') {
    const firstSeen = new Map() // field value → earliest local date seen (in window)
    for (const { r, date } of withDate) {
      const key = getByPath(r, connection.field)
      if (key == null || key === '') continue
      const prev = firstSeen.get(key)
      if (prev == null || date < prev) firstSeen.set(key, date)
    }
    for (const date of firstSeen.values()) perDay[date] = (perDay[date] || 0) + 1
    return toEntries(perDay, scale)
  }

  for (const { r, date } of withDate) {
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
  const dateField = (draft.dateField || '').trim()
  if (dateField && dateField !== 'createdAt') out.dateField = dateField
  const filters = (draft.filters || []).filter((f) => f && f.path && f.path.trim() && f.equals !== '')
  if (filters.length) out.filters = filters.map((f) => ({ path: f.path.trim(), equals: String(f.equals) }))
  return out
}

// A short human summary of a derived series, for the connection editor preview.
export function summarizeEntries(entries, metric = 'count') {
  const days = entries.length
  const total = entries.reduce((s, e) => s + (Number(e.value?.value) || 0), 0)
  return { days, total, metric }
}

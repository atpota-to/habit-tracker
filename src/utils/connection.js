// Auto-tracking: derive a tracker's datapoints from another AT Protocol
// collection in the user's own repo (e.g. app.bsky.feed.post → posts per day,
// fm.teal.feed.play → scrobbles / unique artists), or from the records in
// other people's repos that name the user (a connection with a `linkPath`:
// app.bsky.graph.follow at .subject → new followers, D-69, utils/linkSources.js).
//
// These are PURE, network-free helpers. connectionService.js does the reads;
// here we only map raw record values onto synthetic entries shaped exactly like
// real app.ethogram.entry records ({ value: { date, value } }) so every
// existing metric / heatmap / progress path (utils/metrics.js) renders them
// unchanged. Values are scaled to the tracker's `scale`, matching manual entries.

import { LINK_FIELD, isLinkPath, isLinked, knownLink } from './linkSources.js'
import { toStored, fromStored } from './scale.js'

// Does this tracker pull its data from a connected collection?
export function hasConnection(tracker) {
  return !!tracker?.value?.connection?.collection
}

// The units of New artists and New albums, which count the names in a play (utils/appSuggestions.js).
const PLAY_NAMES = { artists: 'artist', albums: 'album' }

/**
 * The apps we can name (spec §2.6: plain words; an NSID only for an app we
 * don't know). `one`/`many` are the record in words; `about` is the picker's
 * line; `dateField` is the date each record carries (teal.fm plays are dated
 * by when they played, not when they were written). `units` are other units
 * the app writes on a tracker counting it, each with its singular (a Films
 * tracker's). utils/connectionForm.js re-exports it; the tracker page and check-in setup name a source from it.
 *
 * teal.fm keeps plays in two collections: `fm.teal.feed.play`, the one its
 * scrobblers write now, and the older `fm.teal.alpha.feed.play`, which some
 * still write (a few write both). Both are known under one name, the newer
 * first, and the older one's line says which it is, since an account can
 * hold both. Neither record carries a `createdAt`: a play has only its
 * `playedTime`, so a teal.fm source that isn't known here counts nothing
 * until its date field is changed by hand.
 */
export const KNOWN_SOURCES = [
  { collection: 'app.bsky.feed.post', name: 'Bluesky posts', one: 'post', many: 'posts', about: 'Each post you write', dateField: 'createdAt', units: { replies: 'reply' } },
  { collection: 'fm.teal.feed.play', name: 'teal.fm plays', one: 'play', many: 'plays', about: 'Each song you play', dateField: 'playedTime', units: PLAY_NAMES },
  { collection: 'fm.teal.alpha.feed.play', name: 'teal.fm plays', one: 'play', many: 'plays', about: 'Each song you play, in the older collection', dateField: 'playedTime', units: PLAY_NAMES },
  { collection: 'app.bsky.feed.like', name: 'Bluesky likes', one: 'like', many: 'likes', about: 'Each post you like', dateField: 'createdAt' },
  { collection: 'app.bsky.feed.repost', name: 'Bluesky reposts', one: 'repost', many: 'reposts', about: 'Each post you repost', dateField: 'createdAt' },
  { collection: 'app.bsky.graph.follow', name: 'Bluesky follows', one: 'follow', many: 'follows', about: 'Each account you follow', dateField: 'createdAt' },
  // The Books and Films trackers' apps (D-31, utils/library.js), by name here too.
  { collection: 'buzz.bookhive.book', name: 'Bookhive books', one: 'book', many: 'books', about: 'Each book on your Bookhive shelf', dateField: 'finishedAt' },
  { collection: 'social.popfeed.feed.log', name: 'Popfeed diary', one: 'entry', many: 'entries', about: 'Each film, show or book in your Popfeed diary', dateField: 'experiencedOn', units: { films: 'film', episodes: 'episode' } },
  // The Coffee tracker's (D-82).
  { collection: 'social.arabica.alpha.brew', name: 'Arabica brews', one: 'brew', many: 'brews', about: 'Each coffee you brew, kept in Arabica', dateField: 'createdAt' },
  // The other apps a tracker is suggested from (D-45, utils/appSuggestions.js), by name here too.
  // Not standard.site's documents: the landing's sample shows that one by its NSID, as the
  // source the form doesn't know (utils/landingFeatures.js, check-welcome).
  { collection: 'app.rocksky.scrobble', name: 'Rocksky scrobbles', one: 'scrobble', many: 'scrobbles', about: 'Each song Rocksky scrobbled', dateField: 'createdAt', units: { plays: 'play', ...PLAY_NAMES } },
  { collection: 'network.cosmik.card', name: 'Semble cards', one: 'card', many: 'cards', about: 'Each link or note you save in Semble', dateField: 'createdAt', units: { links: 'link' } },
]

const KNOWN_BY_ID = new Map(KNOWN_SOURCES.map((s) => [s.collection, s]))

// The units the app writes for a source it has no name for, above: a tracker
// suggested from standard.site's documents (utils/appSuggestions.js).
const UNNAMED_UNITS = { 'site.standard.document': { articles: 'article' } }

/**
 * A source we can name: its entry in KNOWN_SOURCES, or null. `source` is a
 * collection's name, or a connection, which may count records that name its
 * owner instead (D-69): then the entry in LINK_SOURCES. Pass the connection
 * wherever there is one: a follower is not an account you follow.
 */
export function knownSource(source) {
  if (isLinked(source)) return knownLink(source)
  const collection = source && typeof source === 'object' ? source.collection : source
  return KNOWN_BY_ID.get(String(collection || '').trim()) || null
}

/**
 * Where a connected tracker's numbers come from, in plain words (spec §2.6:
 * never an NSID): "your Bluesky posts" or "your Bluesky followers" for one we
 * know (knownSource, the names the connection form uses), else "another app",
 * or "records that name you" (D-69).
 */
export function sourceName(connection) {
  const k = knownSource(connection)
  return k ? `your ${k.name}` : isLinked(connection) ? 'records that name you' : 'another app'
}

/** The date a source's records are put on a day by when none is given: playedTime for teal.fm, else createdAt. */
export function usualDateField(source) {
  return knownSource(source)?.dateField || 'createdAt'
}

/** One thing counted, in words: `{ one, many }`, a follower, a post, a record, or a person where a link is counted by person. */
export function wordsOfCount(connection) {
  const k = knownSource(connection)
  if (k && (!isLinked(connection) || k.metric || (connection.metric || 'count') === 'count')) return { one: k.one, many: k.many }
  return isLinked(connection) && connection.metric === 'distinct' ? { one: 'person', many: 'people' } : { one: 'record', many: 'records' }
}

/**
 * The path a connection's stored field reads. A play has no `artistName` of
 * its own: its artists are a list (`artists: [{ artistName }]`). Until
 * 2026-12-31 the idea "Discover 100 new artists" and the field's placeholder
 * named `artistName`, so trackers were stored with it and counted nothing. On
 * either of teal.fm's collections that field is read as the path it meant,
 * and stored as it the next time the connection is saved (cleanConnection).
 * Any other field, and `artistName` on any other collection, is itself.
 */
const OLD_FIELDS = {
  'fm.teal.feed.play': { artistName: 'artists.artistName' },
  'fm.teal.alpha.feed.play': { artistName: 'artists.artistName' },
}
export function fieldPath(collection, field) {
  const old = OLD_FIELDS[String(collection ?? '').trim()]
  return old && typeof field === 'string' && Object.hasOwn(old, field) ? old[field] : field
}

/** Does a connected tracker count records (how many, or how many new ones), rather than add up a number? */
export function countsRecords(tracker) {
  if (!hasConnection(tracker)) return false
  const m = tracker.value.connection.metric || 'count'
  return m === 'count' || m === 'distinct'
}

/**
 * A connected count's unit for one figure: "1 post", "2 posts". The unit
 * New tracker fills in is the source's plural, so one record reads singular,
 * and so is any other unit the app writes on a tracker it suggests or offers
 * as an idea (a source's `units`), one counting new values among them
 * ("1 artist"). Any other unit (or tracker) comes back as stored.
 */
export function unitFor(tracker, n) {
  const unit = tracker?.value?.unit || ''
  if (Number(n) !== 1 || !unit || !hasConnection(tracker)) return unit
  const { connection } = tracker.value
  if (isLinked(connection)) {
    const w = wordsOfCount(connection)
    return unit === w.many ? w.one : unit
  }
  if (!countsRecords(tracker)) return unit
  const records = (connection.metric || 'count') === 'count'
  const collection = String(connection.collection || '').trim()
  const k = knownSource(collection)
  if (records && k && unit === k.many) return k.one
  const units = k ? k.units : Object.hasOwn(UNNAMED_UNITS, collection) ? UNNAMED_UNITS[collection] : null
  if (units && Object.hasOwn(units, unit)) return units[unit]
  return records && unit === 'records' ? 'record' : unit
}

// One hop of a dot-path. A list on the way is read through: a part that is
// not the list's own (an index, `length`) is read from each thing the list
// holds, so `artists.artistName` on `artists: [{ artistName }, …]` is every
// artist's name. Only objects and lists inside are read (a text in a list has
// no parts), nothing missing or null is kept, a list found inside joins the
// answer rather than nesting, and a list that gives nothing is a missing hop.
function hop(o, k) {
  if (o == null) return undefined
  if (!Array.isArray(o) || Object.hasOwn(o, k)) return o[k]
  const out = []
  for (const x of o) {
    if (x == null || typeof x !== 'object') continue
    const v = hop(x, k)
    if (v == null) continue
    if (Array.isArray(v)) for (const inner of v) out.push(inner)
    else out.push(v)
  }
  return out.length ? out : undefined
}

// Resolve a dot-path ("a.b.c") against a record; undefined if any hop is missing.
// Through a list it gives a list (`hop`), which every reader already takes
// value by value: new ones count each, a condition passes on any of them. A
// total and a date read one value, so a list of several is neither.
export function getByPath(obj, path) {
  if (!path) return undefined
  return String(path).split('.').reduce(hop, obj)
}

// Local civil date (YYYY-MM-DD) from a record's timestamp field. Falls back to
// the record's own createdAt, then indexedAt. Returns null when unparseable.
// A bare calendar date ("2026-08-15", Popfeed's `experiencedOn`) is already
// the day it names: `new Date` would read it as UTC midnight, a day early
// anywhere west of Greenwich.
const BARE_DATE = /^(\d{4})-(\d{2})-(\d{2})$/
export function recordLocalDate(rec, dateField = 'createdAt') {
  const raw = getByPath(rec, dateField) ?? rec?.createdAt ?? rec?.indexedAt
  if (!raw) return null
  const bare = typeof raw === 'string' ? BARE_DATE.exec(raw.trim()) : null
  if (bare) {
    const [, y, m, day] = bare
    const d = new Date(Number(y), Number(m) - 1, Number(day))
    return d.getFullYear() === Number(y) && d.getMonth() === Number(m) - 1 && d.getDate() === Number(day) ? `${y}-${m}-${day}` : null
  }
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

// The condition operators a #connectionFilter can use.
export const FILTER_OPS = [
  { op: 'eq', label: 'is', needsValue: true },
  { op: 'neq', label: 'is not', needsValue: true },
  { op: 'contains', label: 'contains', needsValue: true },
  { op: 'exists', label: 'exists', needsValue: false },
  { op: 'absent', label: 'is empty', needsValue: false },
]
const opNeedsValue = (op) => FILTER_OPS.find((o) => o.op === op)?.needsValue ?? true
// How many values may stand beside a condition's first (`orEquals`, the lexicons' maxLength).
const MOST_OR = 100

/**
 * The values a condition looks for: `equals`, and the ones that stand beside
 * it (`orEquals`), any of which will do: how a tracker counts two of your
 * publications and not a third (utils/publications.js).
 */
export const valuesOf = (f) => [String(f?.equals ?? ''), ...(Array.isArray(f?.orEquals) ? f.orEquals.map((x) => String(x ?? '')).filter(Boolean) : [])]

// Evaluate a single condition against a record (string comparison, like the
// value at `path` coerced to text). Arrays test element-wise for eq/contains.
function testFilter(rec, f) {
  const v = getByPath(rec, f.path)
  const op = f.op || 'eq'
  if (op === 'exists') return v != null && v !== ''
  if (op === 'absent') return v == null || v === '' || (Array.isArray(v) && v.length === 0)
  const wanted = valuesOf(f)
  const held = (Array.isArray(v) ? v : [v]).map((x) => String(x ?? ''))
  if (op === 'contains') return held.some((x) => wanted.some((w) => x.includes(w)))
  const is = held.some((x) => wanted.includes(x))
  return op === 'neq' ? !is : is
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
  // What the field reads: a tracker stored before a play's artists were read
  // as a list names `artistName` (fieldPath).
  const field = fieldPath(connection.collection, connection.field)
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
      const raw = getByPath(r, field)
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
      const raw = Number(getByPath(r, field))
      if (!Number.isFinite(raw)) continue
      perDay[date] = (perDay[date] || 0) + raw
    } else {
      perDay[date] = (perDay[date] || 0) + 1
    }
  }
  return toEntries(perDay, scale)
}

// Normalize an editor draft into a storable connection (drop blanks). Returns
// null when there's no collection (i.e. nothing to connect). One that counts
// records naming its owner (D-69) is known only by its records' addresses, so
// it has no condition, no date of its own and nothing to add up; and a place we
// can't read makes it nothing, never a count of the owner's own records.
export function cleanConnection(draft) {
  const collection = (draft?.collection || '').trim()
  if (!collection) return null
  const metric = draft.metric || 'count'
  if (isLinked(draft)) {
    if (!isLinkPath(draft.linkPath)) return null
    const link = { collection, metric: metric === 'distinct' ? metric : 'count', linkPath: draft.linkPath }
    return link.metric === 'distinct' ? { ...link, field: LINK_FIELD } : link
  }
  const out = { collection, metric }
  if (metric !== 'count' && draft.field) out.field = fieldPath(collection, draft.field.trim())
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
    if (needsValue) {
      cond.equals = String(f.equals)
      const more = [...new Set(valuesOf(f).slice(1))].filter((x) => x !== cond.equals).slice(0, MOST_OR)
      if (more.length) cond.orEquals = more
    }
    filters.push(cond)
  }
  if (filters.length) out.filters = filters
  return out
}

/** What a connection counts, for telling two apart: not when it started, nor that its past was brought in. '' for none. */
export function connectionDefinition(c) {
  const clean = c?.collection ? cleanConnection(c) : null
  return clean ? JSON.stringify(clean) : ''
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

/**
 * The local day a read that stopped at its cap got to: that day may be read
 * in part, and the ones before it weren't read. `records` come the newest
 * added first (as `listForeignRecords` returns them), but any one may be
 * dated back, so it is the latest day among the last few. Null when none of
 * those has a date.
 */
const LAST_FEW = 10
export function reachedDay(records, connection) {
  const days = (records || []).slice(-LAST_FEW).map((r) => recordLocalDate(r, connection?.dateField || 'createdAt'))
  return days.filter(Boolean).sort().pop() || null
}

// Private fields (pure, D-26, P8.3): who sees each column of a form (a
// dataset tracker), and the two records a row with private values becomes.
//
// A form column's `#field` may carry `visibility`: 'public' | 'unlisted' |
// 'private' (knownValues; ABSENT = public, the opposite of a tracker, whose
// absent visibility reads off your profile). Only form columns take it in
// P8.3: a number or time tracker has one figure, which the tracker's own
// visibility covers. The words are the tracker's: Public, Off your profile
// (unlisted), A private space (private).
//
//   EFFECTIVE   a column is never more visible than its tracker: on an
//               unlisted tracker a public column reads off your profile; on a
//               tracker in a space every column is private already (and the
//               control is not offered). `fieldVisibility` is the rule, the
//               only copy of it.
//   UNLISTED    the value stays in the PUBLIC entry, but off this app's
//               broadcast surfaces (the Friends feeds and their cards, public
//               profiles and their tiles, Bluesky posts, OG cards):
//               `broadcastFields`/`broadcastRows`. Hidden from nobody who
//               reads the record, and the settings say so.
//   PRIVATE     the value never enters a public record. A row with private
//               values is two records: the public `…entry` (its public and
//               unlisted values) and its PART, a `…entryPart` in the owner's
//               personal space (to.atpota.tracker.personal, skey self) with
//               the SAME rkey, { entry, tracker, fields, createdAt }. A
//               private record may name a public one, never the reverse (the
//               leak rule): the entry never names its part. `splitRow` splits
//               by the CURRENT visibility, `partFor` builds the part.
//
// JOINED ROWS. The owner's store joins each part to its entry by tracker and
// rkey (`joinEntryParts`, after the outbox overlay), so the owner's screens,
// metrics, goals, exports and History read whole rows. A joined row is
//
//   { ...entry, value: { ...entry.value, fields: <merged> }, part }
//
// where `part` is the part's row ({ uri?, cid?, rkey, space, value }) plus
// `entryFields`, the entry's own `fields` exactly as stored (null when it
// had none). The record itself is marked with nothing. `publicValueOf(row)`
// gives back the exact stored public record and `unjoinRow(row)` both
// records: EVERY write that re-puts a row, and every broadcast surface,
// starts from those, never from `row.value`, which holds private values. A
// row without a part has no `part` key at all, and every function here hands
// such a row back untouched (rule 1: a tracker with no private or unlisted
// column writes and draws exactly what it did).
//
// A column whose visibility changes applies to rows written from then on;
// rows already written keep where their values are, and an edit re-splits
// that row by the current visibility (`resplitRow`). Where the part can't be
// written (spaces off on this device, or the parts not read whole this
// session) an edit keeps every private value where it already was: an old
// public value stays in the entry, the part stays untouched, and the
// private inputs are locked with their reason (`privateInputLocks`).
//
// METRICS AND TOTALS are as private as their most private input (D-26: a
// metric can't be hidden on its own while its inputs are public, anyone can
// work it out): `rollupVisibility`, `metricVisibility`, `goalVisibility`, and
// the editor's reading line `metricVisibilityWords`. Someone else's view
// shows a metric only when it reads no private input (`metricShownToOthers`);
// a broadcast surface only when it reads nothing but public ones
// (`metricOnBroadcast`). Names, units, goals and metrics live in the tracker
// record and are never private. A challenge can't count a private column
// (`challengeCountProblem`), and a challenge's template never carries
// column visibility (`stripForTemplate`).
//
// ROUTES (P8.6, D-28). A workout whose routes are on keeps each workout's
// route by its tracker's setting, in effect `routeVisibility` (workout.js's
// routesOf, null in a space or a draft headed for one: routes aren't
// offered there). Public: in the public entry (`route`, trimmed by
// utils/route.js#storedRoute). Private: in the row's part (`route` beside
// its `fields`, which a part holding only a route writes as []), never in
// the entry. `splitRow`'s `route` option and `partFor`'s place it; an
// edit never moves a route (`resplitRow` keeps a part that holds one);
// joining puts NOTHING of the part's route into `row.value`:
// `row.value.route` is only ever the public entry's own, the owner reads
// `routeOf(row)` (the part's first), a broadcast surface `broadcastRoute`
// and someone else `viewerRoute`, both only while the tracker's routes are
// Public in effect, as a column made private later stays off them.
// `refusesEntryRoute` is the store's enqueue backstop.
//
// Pure (architecture rule 10): no state, hooks, ui or app; `now` is a
// parameter. Frozen after P8.3's core with units.js, figures.js and
// trackerMetrics.js, and again after P8.6's with route.js and workout.js.
// scripts/check-private-fields.mjs asserts it.

import { TRACKER_COLLECTIONS, buildAtUri } from '../services/trackerService.js'
import { SPACE_TYPES, PERSONAL_SKEY } from '../constants/spaces.js'
import { buildSpaceRecordUri, isSpaceUri, parseSpaceUri, rkeyOfUri, spaceOfUri } from './spaceUri.js'
import { astVars, fieldScalesOf, rollupAstsFor } from './dataset.js'
import { metricProblem, suggestedLabel } from './trackerMetrics.js'
import { substrateOf } from '../constants/kinds.js'
import { routesOf } from './workout.js'
import { isPublicRoute, isRouteShape } from './route.js'

// ---- the vocabulary ------------------------------------------------------------------

/** A column's three visibilities, least private first (the lexicon's knownValues). */
export const FIELD_VISIBILITIES = Object.freeze(['public', 'unlisted', 'private'])

/** The control's words, the tracker's own three (spec §7). */
export const FIELD_VISIBILITY_WORDS = Object.freeze({ public: 'Public', unlisted: 'Off your profile', private: 'A private space' })

/** The same inside a sentence ("which is private"). */
export const FIELD_VISIBILITY_READING = Object.freeze({ public: 'public', unlisted: 'off your profile', private: 'private' })

/**
 * The one line beside a column that isn't public: a private column's name
 * and goal stay public (shown with SPACE_COPY.notEncrypted wherever A private
 * space is offered); an off-your-profile column's values are still public.
 */
export const FIELD_PRIVACY_NOTES = Object.freeze({
  private: 'Its name and goal stay in the public record.',
  unlisted: 'Its values are still in the public record.',
})

/** Why a private column's input is locked (`privateInputLocks`). */
export const PRIVATE_LOCK_WORDS = Object.freeze({
  unavailable: 'Kept in your private space, which isn’t available here.',
  loading: 'Kept in your private space, which hasn’t loaded yet.',
})

/** Why a private route isn't saved, or can't be shown yet (`routeHold`, `splitRow`'s `routeDropped`). */
export const ROUTE_HOLD_WORDS = Object.freeze({
  unavailable: 'Routes are kept in your private space, which isn’t available here, so no route is saved.',
  loading: 'Routes are kept in your private space, which hasn’t loaded yet.',
})

/** The private part's collection (only ever in the owner's personal space). */
export const PART_COLLECTION = TRACKER_COLLECTIONS.entryPart

const RANK = Object.freeze({ public: 0, unlisted: 1, private: 2 })
const NO_KEYS = Object.freeze([])
const NO_LOCKS = Object.freeze({})

const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)
const hasText = (s) => typeof s === 'string' && s.trim() !== ''
const valueOf = (t) => (isObj(t?.value) ? t.value : {})
const mostOf = (list) => list.reduce((a, b) => (RANK[b] > RANK[a] ? b : a), 'public')
const joinWords = (xs) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`)
const labelOf = (f) => String(f?.label || f?.key || '').trim()

// A tracker kept in a space (its record, or a draft whose `space` is set).
function inSpace(tracker) {
  return !!tracker?.space || isSpaceUri(tracker?.uri)
}

// A form's columns. Column visibility is a form's alone: another substrate
// (or a holder that names one) has none. A holder without a substrate (a
// draft spec, a feed card's tracker) is read by its fields.
function columnsOf(tracker) {
  const s = substrateOf(tracker)
  if (s != null && s !== 'dataset') return NO_KEYS
  const fields = valueOf(tracker).fields
  return Array.isArray(fields) ? fields.filter(isObj) : NO_KEYS
}

function columnOf(tracker, field) {
  if (isObj(field)) return field
  if (!hasText(field)) return null
  return columnsOf(tracker).find((f) => f.key === field) || null
}

function rollupOf(tracker, rollup) {
  if (isObj(rollup)) return rollup
  if (!hasText(rollup)) return null
  const list = valueOf(tracker).rollups
  return (Array.isArray(list) ? list : []).find((r) => isObj(r) && r.key === rollup) || null
}

// ---- a tracker and a column ----------------------------------------------------------

/**
 * A tracker's visibility in the column's terms: 'private' in a space (a
 * draft's `visibility: 'space'` too), 'public' only when it says so, else
 * 'unlisted' (a tracker's absent visibility reads off your profile).
 */
export function trackerVisibility(tracker) {
  if (inSpace(tracker)) return 'private'
  const v = valueOf(tracker).visibility
  if (v === 'space') return 'private'
  return v === 'public' ? 'public' : 'unlisted'
}

/** A column's own visibility as stored: 'unlisted' or 'private' when it says so, else 'public' (absent or unknown). */
export function ownFieldVisibility(field) {
  const v = field?.visibility
  return v === 'unlisted' || v === 'private' ? v : 'public'
}

/**
 * A column's EFFECTIVE visibility (THE rule, one place): never more visible
 * than its tracker, so an unlisted tracker's public column reads 'unlisted'
 * and every column of a tracker in a space reads 'private'. `field` is a
 * column (a stored #field or an editor row) or a key; a key with no column
 * reads as the tracker.
 */
export function fieldVisibility(tracker, field) {
  if (inSpace(tracker)) return 'private'
  const own = ownFieldVisibility(columnOf(tracker, field))
  const t = trackerVisibility(tracker)
  return RANK[own] > RANK[t] ? own : t
}

/** Does any column of this form carry a visibility of its own (outside a space)? */
export function hasFieldVisibility(tracker) {
  if (inSpace(tracker)) return false
  return columnsOf(tracker).some((f) => ownFieldVisibility(f) !== 'public')
}

/** The keys of the columns whose values go in the private part ([] in a space: nothing splits there). */
export function privateFieldKeys(tracker) {
  if (inSpace(tracker)) return NO_KEYS
  const keys = columnsOf(tracker)
    .filter((f) => ownFieldVisibility(f) === 'private' && hasText(f.key))
    .map((f) => f.key)
  return keys.length ? keys : NO_KEYS
}

/** Does a form keep any column's values in the personal space? */
export function hasPrivateColumns(tracker) {
  return privateFieldKeys(tracker).length > 0
}

/**
 * Where a workout's routes go IN EFFECT: 'public' (the public entry, trimmed),
 * 'private' (the row's part) or null (off, not a workout, or a tracker in a
 * space or a draft headed for one, where routes aren't offered). Every route
 * decision reads this.
 */
export function routeVisibility(tracker) {
  if (trackerVisibility(tracker) === 'private') return null
  return routesOf(tracker)
}

/** Does a workout keep its routes in the personal space (its parts)? */
export function hasPrivateRoutes(tracker) {
  return routeVisibility(tracker) === 'private'
}

/**
 * May a row of this tracker have a part (a private column, or private
 * routes)? What a blind part delete and a cascade key on; hasPrivateColumns
 * stays the columns' alone (History, metric tiles and exports read it).
 */
export function writesParts(tracker) {
  return hasPrivateColumns(tracker) || hasPrivateRoutes(tracker)
}

/**
 * What a column's Who can see it offers, in order: `[{ id, word,
 * unavailable? }]`, the lexicon values with the tracker's words. Public only
 * on a public tracker; Off your profile always; A private space where spaces
 * work (`spacesWork`: spaceStore supported, as New tracker's Who can see it
 * decides). A column already private where they don't keeps its choice,
 * marked `unavailable`, so it never silently reads public. [] when the
 * control is not offered: a tracker in a space, or fewer than two choices
 * (an unlisted tracker where spaces don't work). The value it shows is
 * `fieldVisibility(tracker, field)`.
 */
export function visibilityChoicesFor(tracker, { spacesWork = false, field = null } = {}) {
  const t = trackerVisibility(tracker)
  if (t === 'private') return []
  const opt = (id, extra) => ({ id, word: FIELD_VISIBILITY_WORDS[id], ...extra })
  const out = []
  if (t === 'public') out.push(opt('public'))
  out.push(opt('unlisted'))
  if (spacesWork) out.push(opt('private'))
  else if (field && ownFieldVisibility(columnOf(tracker, field)) === 'private') out.push(opt('private', { unavailable: true }))
  return out.length >= 2 ? out : []
}

// ---- who reads a column ----------------------------------------------------------------

/**
 * Does someone else opening the tracker read this column's values? Yes
 * unless it is kept in the owner's personal part. A tracker in a (group)
 * space has no per-column privacy: its members read every column.
 */
export function fieldShownToOthers(tracker, field) {
  if (inSpace(tracker)) return true
  return ownFieldVisibility(columnOf(tracker, field)) !== 'private'
}

/**
 * May a broadcast surface (the feeds and their cards, public profiles, posts,
 * OG cards) print this column's values? Only a column of its own public, and
 * never anything of a tracker in a space. Whether the entry reaches the
 * surface at all is the surface's own visibility filter.
 */
export function fieldOnBroadcast(tracker, field) {
  if (inSpace(tracker)) return false
  return ownFieldVisibility(columnOf(tracker, field)) === 'public'
}

// ---- splitting a row -------------------------------------------------------------------

/**
 * A row's `#fieldValue[]` split by each column's CURRENT visibility:
 * `{ entryFields, partFields }`. The entry gets the public and unlisted
 * values, the part the private ones. A tracker in a space never splits, and a
 * form with no private column gives back its fields as they came (the same
 * array) and no part. `partKeys` (the keys the row's existing part holds)
 * keeps the value of a column that is gone from the schema in the part, so a
 * deleted private column's value never moves public. Order is kept within
 * each side.
 *
 * `route` (a NEW row's route, from utils/route.js#storedRoute; only when the
 * option is given, and not null, does the result gain a key) is placed by the
 * tracker's routes in effect: `entryRoute` when they are Public and the route
 * is trimmed (isPublicRoute), `partRoute` when they are private and the part
 * can be written (`partWritable`, the caller's: the personal space is known
 * here), else `routeDropped`: 'off', 'space', 'untrimmed' (a public setting
 * and a route that isn't trimmed: never written public), 'unavailable' (a
 * private setting where the part can't be written: no route anywhere,
 * ROUTE_HOLD_WORDS.unavailable says so) or 'invalid' (not a route's shape,
 * a full track's keys included). The route given is copied to exactly
 * { polyline, trimmed? }.
 */
export function splitRow(tracker, fields, { partKeys = null, route, partWritable = true } = {}) {
  const split = splitFields(tracker, fields, partKeys)
  if (route == null) return split
  return { ...split, ...routeSplit(tracker, route, partWritable) }
}

const routeCopy = (r) => (r.trimmed === undefined ? { polyline: r.polyline } : { polyline: r.polyline, trimmed: r.trimmed })

function routeSplit(tracker, route, partWritable) {
  if (!isRouteShape(route)) return { routeDropped: 'invalid' }
  if (trackerVisibility(tracker) === 'private') return { routeDropped: 'space' }
  const v = routeVisibility(tracker)
  if (v === 'public') return isPublicRoute(route) ? { entryRoute: routeCopy(route) } : { routeDropped: 'untrimmed' }
  if (v === 'private') return partWritable ? { partRoute: routeCopy(route) } : { routeDropped: 'unavailable' }
  return { routeDropped: 'off' }
}

function splitFields(tracker, fields, partKeys) {
  const list = Array.isArray(fields) ? fields : []
  const priv = new Set(privateFieldKeys(tracker))
  const held = new Set(inSpace(tracker) ? [] : partKeys || [])
  if (!priv.size && !held.size) return { entryFields: list, partFields: [] }
  const known = new Set(columnsOf(tracker).map((f) => f.key))
  const entryFields = []
  const partFields = []
  for (const fv of list) {
    const key = fv?.key
    if (priv.has(key) || (!known.has(key) && held.has(key))) partFields.push(fv)
    else entryFields.push(fv)
  }
  return { entryFields, partFields }
}

// Order `#fieldValue[]` by the schema's columns; keys it doesn't name keep
// their order at the end.
function bySchema(tracker, fields) {
  const order = new Map(columnsOf(tracker).map((f, i) => [f.key, i]))
  if (!order.size) return fields
  const at = (fv) => (order.has(fv?.key) ? order.get(fv.key) : order.size)
  return fields
    .map((fv, i) => [fv, i])
    .sort((a, b) => at(a[0]) - at(b[0]) || a[1] - b[1])
    .map(([fv]) => fv)
}

/** The keys a joined row's part holds ([] when it has none). */
export function partKeysOf(row) {
  const fields = row?.part?.value?.fields
  if (!Array.isArray(fields)) return NO_KEYS
  return fields.filter((fv) => isObj(fv) && typeof fv.key === 'string').map((fv) => fv.key)
}

/**
 * An edit's split, from the row as the store holds it (joined or not) and
 * the edited `fields` (undefined when only the note changes):
 * `{ entryFields, partFields, part }`, `part` one of 'put' (write
 * `partFields` as the part), 'delete' (the row had a part and keeps no
 * private value), 'keep' (leave the part as it is) or 'none' (no part either
 * way). `entryFields` is undefined only when `fields` is and the entry had none.
 *
 * `writable` says the part can be written: the personal space is known on
 * this device AND the parts were read whole this session. With it the row is
 * re-split by the current visibility. Without it nothing private moves:
 * every private column's value and every key the part holds stays exactly
 * where it was (an old public value stays in the entry, the part is kept),
 * and only the other columns take the edit.
 */
export function resplitRow(tracker, fields, row, { writable = false } = {}) {
  const prior = unjoinRow(row)
  const priorEntry = Array.isArray(prior.entry?.fields) ? prior.entry.fields : null
  const priorPart = prior.part && Array.isArray(prior.part.fields) ? prior.part.fields : null
  // A part holding a route is never deleted by an edit (routes never move):
  // with no private value left it is put with `fields: []` (partFor keeps
  // its route), or kept when that is what it already holds.
  const holdsRoute = !!prior.part && prior.part.route !== undefined
  const keep = priorPart ? 'keep' : 'none'
  if (fields === undefined) return { entryFields: priorEntry ?? undefined, partFields: priorPart || [], part: keep }
  const held = partKeysOf(row)
  if (writable) {
    const split = splitRow(tracker, fields, { partKeys: held })
    const part = split.partFields.length ? 'put' : !priorPart ? 'none' : !holdsRoute ? 'delete' : priorPart.length ? 'put' : 'keep'
    return { entryFields: split.entryFields, partFields: split.partFields, part }
  }
  const frozen = new Set([...privateFieldKeys(tracker), ...held])
  const list = Array.isArray(fields) ? fields : []
  if (!frozen.size) return { entryFields: list, partFields: priorPart || [], part: keep }
  const entryFields = bySchema(tracker, [...list.filter((fv) => !frozen.has(fv?.key)), ...(priorEntry || []).filter((fv) => frozen.has(fv?.key))])
  return { entryFields, partFields: priorPart || [], part: keep }
}

// ---- the part record ---------------------------------------------------------------------

/** Is `uri` (a space or a record in one) the personal space of `did` (any account when `did` is omitted)? */
export function isPersonalSpaceUri(uri, did = null) {
  const p = parseSpaceUri(uri)
  if (!p || p.type !== SPACE_TYPES.personal || p.skey !== PERSONAL_SKEY) return false
  return !did || p.authority === did
}

/** A part's own URI in the personal space (null unless `personal` is `did`'s personal space). */
export function partRecordUri(personal, did, rkey) {
  if (!isPersonalSpaceUri(personal, did) || !hasText(rkey)) return null
  return buildSpaceRecordUri(spaceOfUri(personal) || personal, did, PART_COLLECTION, rkey)
}

/**
 * The part record for a row: `{ $type, entry, tracker, fields, route?,
 * createdAt, updatedAt? }`, or null when there is nothing private to keep
 * (no `partFields` and no route) or it can't name its PUBLIC entry and
 * tracker (a part only ever names public records). `entry` is the row ({
 * uri?, rkey, value }); its URI is `entry.uri`, else built from `did` and
 * its rkey. `prior` is the part record being replaced (an edit keeps its
 * createdAt and stamps updatedAt). `route`: a private route (splitRow's
 * `partRoute`) for a new row; left out, an edit keeps `prior`'s route (it
 * never moves); null drops it. A part holding only a route has `fields: []`
 * (the lexicon requires the key).
 */
export function partFor(entry, partFields, { did = null, trackerUri = null, now = new Date(), prior = null, route } = {}) {
  const fields = (Array.isArray(partFields) ? partFields : []).filter((fv) => isObj(fv) && hasText(fv.key))
  const r = route === undefined ? (isRouteShape(prior?.route) ? prior.route : null) : isRouteShape(route) ? route : null
  if (!fields.length && !r) return null
  const rkey = entry?.rkey || rkeyOfUri(entry?.uri)
  const entryUri = hasText(entry?.uri) ? entry.uri : did && rkey ? buildAtUri(did, TRACKER_COLLECTIONS.entry, rkey) : null
  const tracker = trackerUri || entry?.value?.tracker || null
  if (!hasText(entryUri) || !hasText(tracker) || isSpaceUri(entryUri) || isSpaceUri(tracker)) return null
  const at = (now instanceof Date ? now : new Date(now)).toISOString()
  const record = { $type: PART_COLLECTION, entry: entryUri, tracker, fields }
  if (r) record.route = routeCopy(r)
  record.createdAt = prior?.createdAt || at
  if (prior) record.updatedAt = at
  return record
}

/**
 * Is `part` (a row { uri?, rkey?, space?, value }) a well-formed part of
 * `did`'s: kept in a personal space, naming a public entry with its own rkey
 * and a public tracker, with a `fields` array. Anything else is ignored.
 */
export function isPartRow(part, { did = null } = {}) {
  const v = part?.value
  if (!isObj(v) || !Array.isArray(v.fields)) return false
  if (!hasText(v.tracker) || !hasText(v.entry) || isSpaceUri(v.tracker) || isSpaceUri(v.entry)) return false
  const rkey = part.rkey || rkeyOfUri(part.uri)
  if (!hasText(rkey) || rkeyOfUri(v.entry) !== rkey) return false
  if (did && v.entry !== buildAtUri(did, TRACKER_COLLECTIONS.entry, rkey)) return false
  const own = parseSpaceUri(part.uri)
  if (own?.collection && own.collection !== PART_COLLECTION) return false
  return isPersonalSpaceUri(part.space || own?.spaceUri, did)
}

// ---- joining -------------------------------------------------------------------------------

/**
 * The exact public record a row was stored as: its `value` for a row with no
 * part, else that value with the entry's own `fields` back in place of the
 * merged ones. Every write that re-puts a row starts here.
 */
export function publicValueOf(row) {
  const v = row?.value
  if (!row?.part || !isObj(v)) return v
  const own = row.part.entryFields
  if (Array.isArray(own)) return { ...v, fields: own }
  const { fields: _merged, ...rest } = v
  return rest
}

/** A row as its public entry alone: no `part`, the stored public value (the row itself when it has no part). */
export function publicRow(row) {
  if (!row?.part) return row
  const { part: _part, ...rest } = row
  return { ...rest, value: publicValueOf(row) }
}

/** A row's two records: `{ entry: <the stored public record>, part: <the part record> | null }`. */
export function unjoinRow(row) {
  return { entry: publicValueOf(row), part: isObj(row?.part?.value) ? row.part.value : null }
}

/**
 * One entry joined with its part: a new row whose `value.fields` merges the
 * two by key (the part's value wins for a key the part holds), in the
 * schema's column order when `tracker` is given, and whose `part` carries the
 * part's row and the entry's own fields (`entryFields`). The record is marked
 * with nothing, and NOTHING of the part's route goes into `value`: the
 * owner reads it through `routeOf`. A malformed part (no `fields` array)
 * gives back the entry as its public row. Joining a joined row again starts
 * from its public value.
 */
export function joinPart(entry, part, tracker = null) {
  const base = publicRow(entry)
  const pv = part?.value
  if (!base || !isObj(pv) || !Array.isArray(pv.fields)) return base
  const own = Array.isArray(base.value?.fields) ? base.value.fields : null
  const partVals = pv.fields.filter((fv) => isObj(fv) && typeof fv.key === 'string')
  const { entryFields: _stale, ...partRow } = part
  // A part with no values (one holding only a route): nothing to merge, so
  // the value is the entry's as it is; its route stays on `part` (routeOf).
  if (!partVals.length) return { ...base, part: { ...partRow, entryFields: own } }
  const held = new Set(partVals.map((fv) => fv.key))
  const merged = [...(own || []).filter((fv) => !held.has(fv?.key)), ...partVals]
  return {
    ...base,
    value: { ...base.value, fields: tracker ? bySchema(tracker, merged) : merged },
    part: { ...partRow, entryFields: own },
  }
}

/**
 * The owner's entries joined with their parts: `entriesByTracker` (uri →
 * rows) with each row whose tracker and rkey a part names joined
 * (`joinPart`), and each row that carried a stale part (one `parts` no
 * longer holds) back to its public row. `parts` is the WHOLE list the owner
 * holds (a held or failed read must pass the last good list, never []).
 * Malformed parts and orphans (no entry with that tracker and rkey) are
 * ignored; a tracker in a space never joins. `trackers` (optional) orders
 * merged fields by their schema. Lists, and the map, that nothing touches
 * come back as the same objects.
 */
export function joinEntryParts(entriesByTracker, parts, { did = null, trackers = null } = {}) {
  const source = entriesByTracker || {}
  const byTracker = new Map()
  for (const p of Array.isArray(parts) ? parts : []) {
    if (!isPartRow(p, { did })) continue
    const t = p.value.tracker
    if (!byTracker.has(t)) byTracker.set(t, new Map())
    byTracker.get(t).set(p.rkey || rkeyOfUri(p.uri), p)
  }
  const trackerOf = new Map((Array.isArray(trackers) ? trackers : []).filter((t) => t?.uri).map((t) => [t.uri, t]))
  let changed = false
  const out = {}
  for (const [uri, list] of Object.entries(source)) {
    const rows = Array.isArray(list) ? list : []
    const mine = isSpaceUri(uri) || inSpace(trackerOf.get(uri)) ? null : byTracker.get(uri)
    if (!mine && !rows.some((r) => r?.part)) {
      out[uri] = list
      continue
    }
    const t = trackerOf.get(uri) || null
    let touched = false
    const next = rows.map((r) => {
      const p = mine?.get(r?.rkey)
      const joined = p ? joinPart(r, p, t) : r?.part ? publicRow(r) : r
      if (joined !== r) touched = true
      return joined
    })
    out[uri] = touched ? next : list
    if (touched) changed = true
  }
  return changed ? out : source
}

// ---- what each audience reads ------------------------------------------------------------

/**
 * A row's values for a broadcast surface (the feeds and their cards, public
 * profiles and their tiles, Bluesky posts, OG cards): only the columns whose
 * own visibility is public, so unlisted and private values are dropped;
 * nothing of a tracker in a space. Keys the schema doesn't name stay
 * (absent = public). The same array when nothing drops.
 */
export function broadcastFields(tracker, fields) {
  const list = Array.isArray(fields) ? fields : []
  if (inSpace(tracker)) return list.length ? [] : list
  const hidden = new Set(columnsOf(tracker).filter((f) => ownFieldVisibility(f) !== 'public').map((f) => f.key))
  if (!hidden.size || !list.some((fv) => hidden.has(fv?.key))) return list
  return list.filter((fv) => !hidden.has(fv?.key))
}

/**
 * A row's record for a broadcast surface: its PUBLIC value (never the joined
 * one) with `broadcastFields` applied, and its `route` only while the
 * tracker's routes are Public in effect and it is a trimmed route (an old
 * public route stays off the surfaces after routes went private or off, as
 * a column made private does). A row that was written before a column
 * changed keeps old values where they were, so both steps are needed. The
 * row's own value when nothing changes.
 */
export function broadcastValue(tracker, row) {
  const v = publicValueOf(row)
  if (!isObj(v)) return v
  const f = Array.isArray(v.fields) ? broadcastFields(tracker, v.fields) : v.fields
  const dropRoute = v.route !== undefined && !routeOnBroadcast(tracker, v.route)
  if (f === v.fields && !dropRoute) return v
  const out = f === v.fields ? { ...v } : { ...v, fields: f }
  if (dropRoute) delete out.route
  return out
}

// May a public entry's route be drawn for anyone but the owner?
const routeOnBroadcast = (tracker, route) => routeVisibility(tracker) === 'public' && isPublicRoute(route)

/** `broadcastValue` over a list of rows: rows without a `part`, broadcast values; the same list when nothing changes. */
export function broadcastRows(tracker, rows) {
  const list = Array.isArray(rows) ? rows : []
  let changed = false
  const next = list.map((r) => {
    const v = broadcastValue(tracker, r)
    if (!r?.part && v === r?.value) return r
    changed = true
    const { part: _part, ...rest } = r
    return { ...rest, value: v }
  })
  return changed ? next : list
}

/**
 * A row's values as a viewer reads them on the tracker's page: the owner
 * reads everything (their joined rows); anyone else reads public and
 * unlisted columns, never a private column's values (a column made private
 * after rows were written may still have old values in the public entry).
 * A tracker in a space has no per-column privacy. The same array when
 * nothing drops.
 */
export function viewerFields(tracker, fields, { owner = false } = {}) {
  const list = Array.isArray(fields) ? fields : []
  if (owner || inSpace(tracker)) return list
  const priv = new Set(privateFieldKeys(tracker))
  if (!priv.size || !list.some((fv) => priv.has(fv?.key))) return list
  return list.filter((fv) => !priv.has(fv?.key))
}

/** `viewerFields` over rows (someone else's: their public value); the same list when nothing changes. */
export function viewerRows(tracker, rows, { owner = false } = {}) {
  const list = Array.isArray(rows) ? rows : []
  if (owner) return list
  let changed = false
  const next = list.map((r) => {
    const v = publicValueOf(r)
    const f = isObj(v) && Array.isArray(v.fields) ? viewerFields(tracker, v.fields) : null
    const dropRoute = isObj(v) && v.route !== undefined && !routeOnBroadcast(tracker, v.route)
    if (!r?.part && (f == null || f === v.fields) && !dropRoute) return r
    changed = true
    const { part: _part, ...rest } = r
    const value = f == null || f === v.fields ? (dropRoute ? { ...v } : v) : { ...v, fields: f }
    if (dropRoute) delete value.route
    return { ...rest, value }
  })
  return changed ? next : list
}

// ---- routes: who reads one ----------------------------------------------------------------

/**
 * The owner's route for a row (their own page, History, the check-in
 * summary): the part's (a private route, whole) first, else the public
 * entry's; null when it has none. Never for a broadcast surface or another
 * viewer (broadcastRoute, viewerRoute).
 */
export function routeOf(row) {
  const pr = row?.part?.value?.route
  if (isRouteShape(pr)) return pr
  const er = row?.value?.route
  return isRouteShape(er) ? er : null
}

/** Is the owner's route for this row the private one (kept in its part)? */
export function routeIsPrivate(row) {
  return isRouteShape(row?.part?.value?.route)
}

/**
 * A row's route for a broadcast surface (the Friends feeds and cards,
 * Activity, public profiles, posts, OG cards): its PUBLIC entry's route
 * (never the joined row's part), only while the tracker's routes are Public
 * in effect and the route is trimmed; else null.
 */
export function broadcastRoute(tracker, row) {
  const route = publicValueOf(row)?.route
  return routeOnBroadcast(tracker, route) ? route : null
}

/** A row's route as a viewer reads it on the tracker's page: the owner's (routeOf), anyone else's as a broadcast surface's. */
export function viewerRoute(tracker, row, { owner = false } = {}) {
  return owner ? routeOf(row) : broadcastRoute(tracker, row)
}

/**
 * The store's backstop at enqueue (beside the private-value one): does this
 * PUBLIC entry record carry a route it may not? Refused when it has a
 * `route` that isn't exactly the one its stored entry already carried
 * (`prior`, the stored entry's route: an old public route kept where it was
 * on an edit) and either the tracker's routes aren't Public in effect (off,
 * private, not a workout, in a space, or the tracker unknown) or the route
 * isn't a trimmed public route of the lexicon's shape.
 */
export function refusesEntryRoute(tracker, record, { prior = null } = {}) {
  if (!isObj(record) || record.route === undefined) return false
  if (prior != null && JSON.stringify(prior) === JSON.stringify(record.route)) return false
  return !routeOnBroadcast(tracker, record.route)
}

// ---- what a total, a metric and a goal read --------------------------------------------

/** The columns a total (a #rollup or its key) reads, in its expression's order ([] when it is gone or doesn't parse). */
export function rollupInputs(tracker, rollup) {
  const r = rollupOf(tracker, rollup)
  if (!r) return []
  const cols = columnsOf(tracker)
  const [{ ast } = {}] = rollupAstsFor([r], Object.keys(fieldScalesOf(cols)))
  return ast ? astVars(ast).map((k) => columnOf(tracker, k)).filter(Boolean) : []
}

// The columns a reading ({ basis, key }, with `over` for a ratio) reads, once
// each, in the schema's column order.
function inputsFor(tracker, basis, key, over) {
  let cols = []
  if (basis === 'field') cols = [columnOf(tracker, key)]
  else if (basis === 'rollup') cols = rollupInputs(tracker, key)
  else if (basis === 'ratio') cols = [columnOf(tracker, key), columnOf(tracker, over)]
  const seen = new Set()
  const once = cols.filter((f) => f && !seen.has(f.key) && seen.add(f.key))
  const order = new Map(columnsOf(tracker).map((f, i) => [f.key, i]))
  const at = (f) => (order.has(f.key) ? order.get(f.key) : order.size)
  return once.map((f, i) => [f, i]).sort((a, b) => at(a[0]) - at(b[0]) || a[1] - b[1]).map(([f]) => f)
}

/** The columns a metric reads (its column, a total's columns, a ratio's two) in column order; [] for a count or the value. */
export function metricInputs(tracker, metric) {
  return isObj(metric) ? inputsFor(tracker, metric.basis, metric.field, metric.over) : []
}

/** The columns a goal (#goal: basis field or rollup with `key`) reads; [] for a count or the value. */
export function goalInputs(tracker, goal = valueOf(tracker).goal) {
  return isObj(goal) ? inputsFor(tracker, goal.basis, goal.key) : []
}

// { visibility, inputs: [{ key, label, visibility }] }: the most private
// input, each effective (capped by the tracker); the tracker's own when
// nothing is read but rows.
function readingOf(tracker, inputs) {
  const read = inputs.map((f) => ({ key: f.key, label: labelOf(f), visibility: fieldVisibility(tracker, f) }))
  const visibility = read.length ? mostOf(read.map((x) => x.visibility)) : trackerVisibility(tracker)
  return { visibility, inputs: read }
}

/** A total's visibility: its most private input's. `{ visibility, inputs }`. */
export function rollupVisibility(tracker, rollup) {
  return readingOf(tracker, rollupInputs(tracker, rollup))
}

/** A metric's visibility: its most private input's (a count reads as the tracker). `{ visibility, inputs }`. */
export function metricVisibility(tracker, metric) {
  return readingOf(tracker, metricInputs(tracker, metric))
}

/** A goal's visibility, the same way (the tracker's main goal by default). `{ visibility, inputs }`. */
export function goalVisibility(tracker, goal = valueOf(tracker).goal) {
  return readingOf(tracker, goalInputs(tracker, goal))
}

const readsOwnPrivate = (tracker, inputs) => !inSpace(tracker) && inputs.some((f) => ownFieldVisibility(f) === 'private')
const readsOnlyPublic = (tracker, inputs) => !inSpace(tracker) && inputs.every((f) => ownFieldVisibility(f) === 'public')

/** Does a metric read a value kept in the owner's personal part? (Never on a tracker in a space.) */
export function metricReadsPrivate(tracker, metric) {
  return readsOwnPrivate(tracker, metricInputs(tracker, metric))
}

/** Does a goal read a value kept in the owner's personal part? */
export function goalReadsPrivate(tracker, goal = valueOf(tracker).goal) {
  return readsOwnPrivate(tracker, goalInputs(tracker, goal))
}

/** May someone else's view (their tracker page, the public page) show this metric? Only when it reads no private input. */
export function metricShownToOthers(tracker, metric) {
  return !metricReadsPrivate(tracker, metric)
}

/** May a broadcast surface print this metric? Only when every input is a public column (never in a space). */
export function metricOnBroadcast(tracker, metric) {
  return readsOnlyPublic(tracker, metricInputs(tracker, metric))
}

/**
 * May a broadcast surface print the goal's figure, or fire a share trigger
 * on it (a goal met, a record, a streak)? Only when it reads nothing but
 * public columns (a count or a value reads none).
 */
export function goalOnBroadcast(tracker, goal = valueOf(tracker).goal) {
  return readsOnlyPublic(tracker, goalInputs(tracker, goal))
}

/**
 * The metric editor's one reading line (D-26): what makes the metric public
 * or private, in the effective words ("Pace uses Distance and Moving time,
 * and both are public"; "Average heart rate uses Heart rate, which is
 * private"; "Pace uses Distance and Moving time, and Moving time is private,
 * so it is too"; "Rows this week counts rows, which are public"). `name` is
 * the metric's name (default: its label, else its suggested one). '' for a
 * tracker in a space or that isn't a form, and for a metric that is broken.
 * It only describes: nothing here changes a metric.
 */
export function metricVisibilityWords(tracker, metric, name = null) {
  if (!isObj(metric) || inSpace(tracker) || substrateOf(tracker) !== 'dataset') return ''
  if (metricProblem(tracker, metric)) return ''
  const who = String(name || metric.label || suggestedLabel(tracker, metric) || '').trim()
  if (!who) return ''
  const { visibility, inputs } = metricVisibility(tracker, metric)
  if (!inputs.length) return `${who} counts rows, which are ${FIELD_VISIBILITY_READING[visibility]}`
  const names = joinWords(inputs.map((x) => x.label))
  if (inputs.length === 1) return `${who} uses ${names}, which is ${FIELD_VISIBILITY_READING[visibility]}`
  if (inputs.every((x) => x.visibility === visibility)) {
    const all = inputs.length === 2 ? 'both' : inputs.length === 3 ? 'all three' : 'all'
    return `${who} uses ${names}, and ${all} are ${FIELD_VISIBILITY_READING[visibility]}`
  }
  const most = inputs.filter((x) => x.visibility === visibility).map((x) => x.label)
  return `${who} uses ${names}, and ${joinWords(most)} ${most.length === 1 ? 'is' : 'are'} ${FIELD_VISIBILITY_READING[visibility]}, so it is too`
}

// ---- challenges --------------------------------------------------------------------------

/**
 * Why this tracker can't count for a challenge whose goal is `goal`, or null
 * when it can (D-26: a challenge can't count a private column):
 * `{ code: 'private', key, label }` when the goal is bound (basis field or
 * rollup) to a private column or to a total that reads one. A tracker in a
 * space has no per-column privacy (a group challenge reads its members'
 * space); a count or a value goal reads no column.
 */
export function challengeCountProblem(tracker, goal) {
  if (!isObj(goal) || inSpace(tracker)) return null
  const { basis, key } = goal
  if (basis !== 'field' && basis !== 'rollup') return null
  if (!readsOwnPrivate(tracker, goalInputs(tracker, goal))) return null
  const label = basis === 'field' ? labelOf(columnOf(tracker, key)) : String(rollupOf(tracker, key)?.label || key || '').trim()
  return { code: 'private', key, label: label || String(key || '') }
}

/** Can this tracker count for a challenge whose goal is `goal`? (`challengeCountProblem` is null.) */
export function canCountForChallenge(tracker, goal) {
  return !challengeCountProblem(tracker, goal)
}

// ---- writing a record ------------------------------------------------------------------------

/**
 * Columns for a challenge's cloneable template: without `visibility` (the
 * challenge lexicon's #field never carries it; a joiner's columns start at
 * their own defaults). The same array, and the same columns, when none
 * carries it.
 */
export function stripForTemplate(fields) {
  if (!Array.isArray(fields) || !fields.some((f) => isObj(f) && f.visibility !== undefined)) return fields
  return fields.map((f) => {
    if (!isObj(f) || f.visibility === undefined) return f
    const { visibility: _v, ...rest } = f
    return rest
  })
}

/**
 * A tracker record's column visibility made fit to write (DELETES ONLY, never
 * adds): a form outside a space keeps 'unlisted' and 'private' and drops a
 * 'public' or unknown value (absent means public); a form in a space, and
 * every other substrate (its `fields` or `roundFields`), drops it entirely.
 * The same record when there is nothing to drop.
 */
export function cleanFieldPrivacy(substrate, record, { inSpace: spaced = false } = {}) {
  if (!isObj(record)) return record
  const keepsOwn = substrate === 'dataset' && !spaced
  const drop = (f) => isObj(f) && f.visibility !== undefined && !(keepsOwn && (f.visibility === 'unlisted' || f.visibility === 'private'))
  let out = record
  for (const k of ['fields', 'roundFields']) {
    const list = record[k]
    if (!Array.isArray(list) || !list.some(drop)) continue
    if (out === record) out = { ...record }
    out[k] = list.map((f) => {
      if (!drop(f)) return f
      const { visibility: _v, ...rest } = f
      return rest
    })
  }
  return out
}

// ---- inputs --------------------------------------------------------------------------------------

/**
 * The private columns whose input is locked in a row's form, with the
 * reason: `{ [key]: words }` (one frozen {} when none). `writable` is false
 * where the part can't be written (spaces off on this device, or no
 * personal space yet): every private column, and every key the row's part
 * holds, reads PRIVATE_LOCK_WORDS.unavailable. With it, an edit of an
 * existing row whose parts aren't read whole yet (`loaded` false) reads
 * `.loading`; a new row (no `row`) needs only `writable`. Never locks a
 * column of a tracker in a space, or of a form with no private column and
 * no part. Skip the locked keys in the required check.
 */
export function privateInputLocks(tracker, { writable = false, loaded = true, row = null } = {}) {
  if (inSpace(tracker)) return NO_LOCKS
  const keys = [...new Set([...privateFieldKeys(tracker), ...partKeysOf(row)])]
  if (!keys.length) return NO_LOCKS
  const words = !writable ? PRIVATE_LOCK_WORDS.unavailable : row && !loaded ? PRIVATE_LOCK_WORDS.loading : null
  if (!words) return NO_LOCKS
  return Object.fromEntries(keys.map((k) => [k, words]))
}

/**
 * Whether the owner's figures over a form's private columns can be worked
 * out yet (architecture rule 9: a part not read is never read as none):
 * null when there is nothing to wait for (no private column, a tracker in a
 * space, the parts read whole this session (`read`), or a row already
 * carrying its part, as the snapshot's do); 'loading' while they may still
 * be read; 'unavailable' where they can't be read on this device
 * (`reachable` false: spaces known not to work here, or no personal space),
 * so a figure reading a private column says so (PRIVATE_LOCK_WORDS.unavailable)
 * rather than waiting for ever.
 */
export function privatePartsHold(tracker, entries, { read = false, reachable = true } = {}) {
  if (inSpace(tracker) || !hasPrivateColumns(tracker)) return null
  if (read || (Array.isArray(entries) && entries.some((e) => e?.part))) return null
  return reachable ? 'loading' : 'unavailable'
}

/**
 * The same for a workout whose routes are private (its routes are in the
 * parts): null when there is nothing to wait for (routes not private in
 * effect, the parts read whole this session, or a row already carrying its
 * part); 'loading' while they may still be read; 'unavailable' where they
 * can't be (ROUTE_HOLD_WORDS). privatePartsHold stays the columns' alone, so
 * a metric tile never waits on a route.
 */
export function routeHold(tracker, entries, { read = false, reachable = true } = {}) {
  if (!hasPrivateRoutes(tracker)) return null
  if (read || (Array.isArray(entries) && entries.some((e) => e?.part))) return null
  return reachable ? 'loading' : 'unavailable'
}

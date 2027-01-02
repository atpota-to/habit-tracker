// Feed items: the one row shape every social surface reads (data-map §3.15),
// and the words a row prints.
//
// PURE. Salvaged from the legacy `feedTimeline.js`, `profileView.js`,
// `homeView.js`, `soloBodyView.js`, `ActivityDetailSheet.jsx` and
// `FeedView.jsx` (data-map §7.1) with their behaviour unchanged, except:
//
// - `myFeedItems` leaves out what the public feed would never show (an
//   entry or a tracker that isn't public, a tracker in a space), unless the
//   caller asks for everything (your own thread page reads your unlisted
//   entries too);
// - the copy follows spec §7 and reads one record one way everywhere (the
//   ledger, `readings.entryText`, `entryActions.readingOf`): durations read
//   "1h 06m" (duration.js's `formatDurationPadded`, was "1:06"), a yes/no
//   reads Done or Not done, a match reads Won, Lost or Drew
//   (`game.RESULT_WORD`), a row with no words reads "A row", likes are likes
//   (the legacy word was "noted"), no em dashes.
//
// Private fields (P8.3, D-26): every item here is for a broadcast surface
// (the Friends feeds and their cards, Activity, public profiles and their
// tiles), so a form's `fields` are only its PUBLIC columns' values, read from
// the public entry: `broadcastItemFields` over a record read off the AppView
// or a PDS, `fieldPrivacy.broadcastValue` over your own store row (which is
// joined with its private part, so `row.value` holds private values). Both
// also drop a column whose current visibility isn't public, so a column made
// private after rows were written prints nothing from the old public entries,
// and one made public prints nothing from the parts. Your own item keeps the
// store's `entry` (joined) for Edit, Delete and Undo; nothing prints from it.
// A schema with no column visibility gives back the same fields (rule 1).
//
// A workout (P8.5, D-28) is a form whose item carries `entryMode` and `sport`
// (only a workout's does), so its row reads in the sport's words over its
// public columns (utils/workout.js#rowFigure: "10.2 km · 52:10 · 5:07 /km";
// a pace only when distance and moving time are both public).
//
// Routes (P8.6, D-28): an item carries `route` (the encoded polyline) only
// for a PUBLIC route, read through fieldPrivacy.js#broadcastRoute: the
// public entry's own route (never the joined row's part), only while its
// tracker's routes are Public in effect (a workout outside any space) and
// the route says it was trimmed. A private route, a tracker in a space, or a
// tracker whose routes went private or off since gives no `route` key at all,
// so every other item is exactly as before.
//
// Nothing here reads a store, a service or the DOM, and nothing knows a pixel.

import { fromStored } from './scale.js'
import { formatReading } from './format.js'
import { formatDurationPadded } from './duration.js'
import { buildFeed } from './feed.js'
import { spaceOfUri } from './spaceUri.js'
import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { RESULT_WORD } from './game.js'
import { measuredFigureStored } from './figures.js'
import { itemTracker } from './figureHelpers.js'
import { unitFor } from './connection.js'
import { broadcastFields, broadcastRoute, broadcastValue } from './fieldPrivacy.js'
import { isWorkout, rowFigure, sportOf } from './workout.js'

const pad2 = (n) => String(n).padStart(2, '0')
const dayKeyOf = (d) => `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`

function timeOf(iso) {
  const t = Date.parse(iso)
  return Number.isFinite(t) ? new Date(t) : null
}

function words(s, max = 22) {
  const t = String(s || '').replace(/\s+/g, ' ').trim()
  if (t.length <= max) return t
  return `${t.slice(0, max - 1).trimEnd()}…`
}

/* ==========================================================================
   Reading an item
   ========================================================================== */

/** List and dataset entries carry words as their payload, never a figure. */
export const isTextPayload = (item) => item?.substrate === 'list' || item?.substrate === 'dataset'

/**
 * Words rather than a result: a note, a dataset row, a match, a project step.
 * The legacy feed's Results/Notes split, salvaged from `FeedView`.
 */
export const isNotes = (item) =>
  item?.substrate === 'list' || item?.substrate === 'dataset' || item?.substrate === 'game' || item?.type === 'milestone'

/**
 * A form's row values for a broadcast surface (P8.3): `fields` (a record's
 * `#fieldValue[]`) without the columns `schema` (the tracker's `#field[]`)
 * keeps off them, an unlisted or a private column
 * (fieldPrivacy.js#broadcastFields). Anything that isn't an array comes back
 * as it came, and so does the same array when nothing drops (a schema with no
 * column visibility, or none at all).
 */
export function broadcastItemFields(schema, fields) {
  if (!Array.isArray(fields)) return fields
  return broadcastFields({ value: { fields: Array.isArray(schema) ? schema : undefined } }, fields)
}

// An item's row values as a broadcast surface may print them: its schema's
// public columns only (the item's `fieldSchema`, else its tracker's), and
// nothing of a tracker in a space. Defence in depth: the items are built that
// way already.
function shownFields(item) {
  const list = Array.isArray(item?.fields) ? item.fields : []
  if (!list.length) return list
  const holder = itemTracker(item)
  const schema = Array.isArray(item?.fieldSchema) ? item.fieldSchema : holder?.value?.fields
  return broadcastFields({ uri: holder?.uri || null, space: holder?.space || null, value: { fields: schema } }, list)
}

// A workout item's row in its sport's words, over its public columns only
// ("10.2 km · 52:10 · 5:07 /km"); '' when none of them reads; null for an
// item that isn't a workout's.
function workoutItemFigure(item) {
  const holder = itemTracker(item)
  if (item?.substrate !== 'dataset' || !isWorkout(holder)) return null
  return rowFigure(holder, { value: { fields: shownFields(item) } }) || ''
}

/**
 * What was logged, as a figure with its unit ("8.4 km") or the first words of
 * the note; a workout's row in its sport's words ("10.2 km · 52:10 · 5:07
 * /km"), else "A run". Readings are never compacted.
 */
export function feedEntryText(item) {
  if (!item) return ''
  if (item.type === 'milestone') return words(item.title || 'Step done', 26)
  if (item.substrate === 'time') return formatDurationPadded(item.value || 0)
  if (item.substrate === 'list') return words(item.choice || item.title || item.note || 'A note', 26)
  const workout = workoutItemFigure(item)
  if (workout != null) return workout || `A ${sportOf(itemTracker(item)).noun}`
  if (item.substrate === 'dataset') {
    const f = shownFields(item).find((x) => x && (x.text || x.choice))
    return words(f?.text || f?.choice || 'A row', 24)
  }
  if (item.substrate === 'game') return words(item.result ? RESULT_WORD[item.result] || item.result : 'A match', 20)
  if (item.substrate === 'project') return words(item.title || 'A step', 24)
  if (item.inputMethod === 'toggle') return (item.value || 0) >= 1 ? 'Done' : 'Not done'
  // A measured amount reads in the reader's units ("3.25 mi", D-25).
  const holder = itemTracker(item)
  const m = measuredFigureStored(holder, item.value || 0)
  if (m != null) return m
  const real = Math.round(fromStored(item.value || 0, item.scale || 0) * 1000) / 1000
  return formatReading(real, unitFor(holder, real))
}

/** "@tomas.dev", their name, a shortened DID, or "you" for your own row. */
export function whoOf(item, myDid) {
  if (myDid && item?.actorDid === myDid) return 'you'
  if (item?.actorHandle) return `@${item.actorHandle}`
  if (item?.actorName) return item.actorName
  return item?.actorDid ? `${String(item.actorDid).slice(0, 18)}…` : 'someone'
}

/** "Garden log", or "Reading · Papers" for a timed session's category. */
export function trackOf(item) {
  const cat = item?.substrate === 'time' ? item.choice : ''
  return `${item?.name || 'a tracker'}${cat ? ` · ${cat}` : ''}`
}

/** "2 likes · 1 reply": an item's engagement, or '' when nobody answered. */
export function engagementWord(item) {
  const likes = Number(item?.likeCount) || 0
  const replies = Number(item?.commentCount) || 0
  const parts = []
  if (likes > 0) parts.push(`${likes} ${likes === 1 ? 'like' : 'likes'}`)
  if (replies > 0) parts.push(`${replies} ${replies === 1 ? 'reply' : 'replies'}`)
  return parts.join(' · ')
}

/* ==========================================================================
   Building items
   ========================================================================== */

/**
 * One of your entries as the row `utils/feed.js#buildFeed` would have made
 * (keyed by rkey, so many-per-day substrates don't collide), or null without
 * both records. Was `homeView.feedItemFor` and its twin `soloBodyView.logItemFor`.
 */
export function feedItemFor(tracker, entry) {
  if (!tracker || !entry) return null
  const ev = entry.value || {}
  return {
    id: `${tracker.uri}-${entry.rkey || ev.date}`,
    type: 'entry',
    uri: tracker.uri,
    rkey: entry.rkey,
    substrate: substrateOf(tracker),
    inputMethod: inputMethodOf(tracker),
    icon: tracker.value?.icon || '',
    name: tracker.value?.name || 'Untitled',
    date: ev.date,
    createdAt: ev.createdAt || `${ev.date}T12:00:00`,
    value: ev.value,
    title: ev.title || '',
    note: ev.note || '',
    choice: ev.choice || '',
    images: ev.images || [],
    scale: tracker.value?.scale || 0,
    unit: tracker.value?.unit || '',
    ...measureKeys(tracker.value),
  }
}

/**
 * A measured tracker's `dimension`, `unitOverride` and `precision` for an item, only the
 * ones it has (D-24); none for a connected tracker, which never measures
 * (utils/units.js#measureOf).
 */
function measureKeys(v) {
  if (!v || v.connection) return {}
  return {
    ...(v.dimension ? { dimension: v.dimension } : {}),
    ...(v.unitOverride ? { unitOverride: v.unitOverride } : {}),
    ...(v.precision ? { precision: v.precision } : {}),
  }
}

function rkeyOfUri(uri) {
  const parts = String(uri || '').split('/')
  return parts.length >= 5 ? parts[parts.length - 1] : null
}
function didOfUri(uri) {
  const s = String(uri || '')
  return s.startsWith('at://') ? s.slice(5).split('/')[0] || null : null
}

/**
 * Someone's entry read cold off their PDS, as a feed item: the entry record
 * `{ uri, value }`, its tracker record `{ value }` (or null), and their
 * Bluesky profile `{ handle, displayName, avatar }` (or null). `did` and
 * `rkey` default to the entry URI's. Salvaged from `ActivityDetailSheet`.
 */
export function feedItemFromRecords(entry, tracker, profile, { did = null, rkey = null } = {}) {
  if (!entry) return null
  const ev = entry.value || {}
  const tv = tracker?.value || {}
  const p = profile || {}
  const owner = did || didOfUri(entry.uri)
  return {
    id: entry.uri,
    uri: entry.uri,
    actorDid: owner,
    actorHandle: p.handle || null,
    actorName: p.displayName || p.handle || null,
    actorAvatar: p.avatar || '',
    trackerUri: ev.tracker || null,
    // As enrichEntries carries it: what its chip's sheet says and copies.
    trackerRecord: tracker?.value || null,
    engagement: tv.engagement || null,
    substrate: ev.trackerKind || 'number',
    inputMethod: inputMethodOf({ value: tv }),
    name: tv.name || 'a tracker',
    icon: tv.icon || '',
    color: tv.color || '',
    unit: tv.unit || '',
    scale: tv.scale || 0,
    ...measureKeys(tv),
    goal: tv.goal || null,
    rating: tv.rating || null,
    fieldSchema: Array.isArray(tv.fields) ? tv.fields : null,
    // A workout's mode and sport (P8.5), as feedService.enrichEntries carries them.
    ...(tv.entryMode === 'workout' ? { entryMode: 'workout', ...(tv.sport ? { sport: tv.sport } : {}) } : {}),
    date: ev.date,
    value: ev.value,
    title: ev.title || '',
    note: ev.note || '',
    choice: ev.choice || '',
    // Only the public columns' values (P8.3): this is Activity's head.
    fields: broadcastItemFields(tv.fields, ev.fields) || null,
    startedAt: ev.startedAt || null,
    endedAt: ev.endedAt || null,
    images: ev.images || [],
    createdAt: ev.createdAt || null,
    type: 'entry',
    rkey: rkey || rkeyOfUri(entry.uri),
    // Off its owner's profile, it or its tracker: its link has no card of its own (utils/recordShare.js).
    ...(entryOnProfile({ uri: tracker?.uri || ev.tracker || null, space: tracker?.space, value: tv }, entry) ? {} : { offProfile: true }),
    // A public route only (P8.6): this is Activity's head, a broadcast surface.
    ...routeKey({ uri: tracker?.uri || ev.tracker || null, ...(tracker?.space ? { space: tracker.space } : {}), value: tv }, entry),
  }
}

/**
 * `{ route: <polyline> }` for an item whose row carries a PUBLIC route a
 * broadcast surface may draw (fieldPrivacy.js#broadcastRoute over the public
 * entry), else `{}`. Never a part's route, never one in a space (the entry's
 * own URI in a space says so too).
 */
function routeKey(tracker, entry) {
  if (!entry || spaceOfUri(entry.uri)) return {}
  const r = broadcastRoute(tracker, entry)
  return r ? { route: r.polyline } : {}
}

const isPublic = (v) => v?.visibility === 'public'
const inSpace = (t) => !!(t?.space || spaceOfUri(t?.uri))

/**
 * Whether one of a tracker's entries shows on its owner's profile and in the
 * feeds: the tracker is public now, and so is the entry (its own visibility,
 * else the tracker's). As sql/033's trackerapp_feed_entries has it (D-38).
 */
export function entryOnProfile(tracker, entry) {
  if (!isPublic(tracker?.value) || inSpace(tracker)) return false
  return !entry?.value?.visibility || isPublic(entry.value)
}

/**
 * Is one of the index's rows an entry of your own that this device knows is
 * no longer in the feeds? The index hears of a delete, or of an entry or its
 * tracker taken off your profile, a moment after the store does, and a feed
 * read before then still carries the row; your own items ask the store (D-38).
 *
 * - The store holds the entry: it says (`entryOnProfile`), whatever was
 *   deleted before (an Undo put it back).
 * - It doesn't, and this device deleted the entry or its tracker this session
 *   (`gone`, state/deletedHere.js): gone.
 * - It doesn't, and its tracker is here and off your profile: gone with it.
 * - Anything else stays: an entry the store has yet to read (logged on
 *   another device since) is not one that was deleted.
 *
 * Never true of someone else's row, or of one with no address.
 *
 * @param {object} item  a feed row (`feedService.enrichEntries`)
 * @param {{ did, trackers: Map|Array, entriesByTracker: object, gone: Set }} own
 *   your DID, the store's trackers (by URI) and entries, and what was deleted here
 */
export function ownRowGone(item, { did = null, trackers = null, entriesByTracker = null, gone = null } = {}) {
  if (!did || !item?.uri || item.actorDid !== did) return false
  const tracker = item.trackerUri ? (trackers instanceof Map ? trackers.get(item.trackerUri) : (trackers || []).find((t) => t.uri === item.trackerUri)) || null : null
  const rkey = rkeyOfUri(item.uri)
  const entry = tracker ? (entriesByTracker?.[tracker.uri] || []).find((e) => e.uri === item.uri || e.rkey === rkey) || null : null
  if (entry) return !entryOnProfile(tracker, entry)
  if (gone && (gone.has(item.uri) || (item.trackerUri && gone.has(item.trackerUri)))) return true
  return !!tracker && !entryOnProfile(tracker, null)
}

/**
 * Your own entries (and finished project steps) as feed items, newest first,
 * shaped exactly like `feedService.enrichEntries` rows plus `type`, `rkey`,
 * `result`, `total`, `mine: true` and the `tracker` / `entry` records. Imports
 * (`backfill`) never appear.
 *
 * By default only what the public feed could show: a public tracker outside
 * any space, and an entry whose own visibility (else its tracker's) is
 * public. `includeUnlisted: true` keeps everything: unlisted ENTRIES and
 * trackers, never an unlisted COLUMN. An item's `fields` are the row's
 * public values (fieldPrivacy.js#broadcastValue: the stored public entry,
 * without the columns that aren't public now), never the joined row's;
 * `entry` stays the store's row for Edit, Delete and Undo.
 *
 * `totalOf(tracker, entries, date, now)` returns the running-total words for
 * an item's day (e.g. `readings.runningTotal(...).text`); without it `total`
 * is ''.
 *
 * @param {Array} trackers          the store's trackers
 * @param {object} entriesByTracker the store's entries by tracker URI
 * @param {object} opts             { did, handle, from, to, now, totalOf, includeUnlisted }
 */
export function myFeedItems(
  trackers = [],
  entriesByTracker = {},
  { did = null, handle = null, from = null, to = null, now = new Date(), totalOf = null, includeUnlisted = false } = {},
) {
  const all = trackers || []
  const shown = includeUnlisted ? all : all.filter((t) => isPublic(t?.value) && !inSpace(t))
  const byUri = Object.fromEntries(shown.map((t) => [t.uri, t]))
  const out = []
  for (const g of buildFeed(shown, entriesByTracker || {})) {
    if (from && g.date < from) continue
    if (to && g.date > to) continue
    for (const it of g.items) {
      const t = byUri[it.uri]
      if (!t) continue
      const entry = it.rkey ? (entriesByTracker[it.uri] || []).find((e) => e.rkey === it.rkey) : null
      const ev = entry?.value || {}
      // A form's row as anyone else may read it here: its public values only.
      const rowFields = entry ? broadcastValue(t, entry)?.fields : undefined
      if (!includeUnlisted && entry && !entryOnProfile(t, entry)) continue
      out.push({
        id: it.id,
        uri: entry?.uri || it.uri,
        actorDid: did,
        actorHandle: handle,
        actorName: null,
        actorAvatar: '',
        trackerUri: it.uri,
        substrate: it.substrate,
        inputMethod: it.inputMethod || null,
        name: it.name,
        icon: it.icon || '',
        unit: it.unit || '',
        scale: it.scale || 0,
        ...measureKeys(it),
        color: t.value?.color || null,
        date: it.date,
        createdAt: it.createdAt,
        startedAt: ev.startedAt || null,
        endedAt: ev.endedAt || null,
        value: it.value,
        title: it.title || '',
        note: it.note || '',
        choice: it.choice || '',
        fields: rowFields || null,
        result: ev.result || '',
        images: it.images || [],
        type: it.type,
        rkey: it.rkey || null,
        total: totalOf ? totalOf(t, entriesByTracker[it.uri] || [], it.date, now) || '' : '',
        mine: true,
        tracker: t,
        entry: entry || null,
        // The row's PUBLIC route (P8.6): broadcastRoute reads the stored public
        // entry (publicValueOf), never the joined row's part.
        ...routeKey(t, entry),
      })
    }
  }
  return out
}

/**
 * The running clock as one live item (`id: '<uri>:live'`, `live: true`). It
 * is not a record yet: no entry URI, nothing to like or reply to until the
 * clock stops and files it. Null without a running clock on a known tracker.
 */
export function runningItem(runningTimer, trackers = [], now = new Date(), did = null) {
  if (!runningTimer?.trackerUri) return null
  const t = (trackers || []).find((x) => x.uri === runningTimer.trackerUri)
  if (!t) return null
  const start = timeOf(runningTimer.startedAt)
  if (!start) return null
  const secs = Math.max(0, Math.round((now - start) / 1000))
  return {
    id: `${t.uri}:live`,
    uri: t.uri,
    trackerUri: t.uri,
    actorDid: did,
    substrate: 'time',
    name: t.value?.name || 'Untitled',
    color: t.value?.color || null,
    choice: runningTimer.category || '',
    date: dayKeyOf(start),
    createdAt: now.toISOString(),
    startedAt: runningTimer.startedAt,
    endedAt: now.toISOString(),
    value: secs,
    live: true,
    mine: true,
    total: `${formatDurationPadded(secs)} today`,
  }
}

/* ==========================================================================
   AppView items back into records (someone else's public trackers)
   ========================================================================== */

/**
 * Feed items regrouped as `{ [trackerUri]: entry[] }` in the store's entry
 * shape (`{ rkey, value: { date, value, createdAt, note, title, choice,
 * fields } }`), so the kept derivations (`goals`, `metrics`, readings) can run
 * over someone else's public entries. Items without a tracker are skipped.
 * Salvaged from `profileView.publicTracks`.
 */
export function entriesFromItems(items) {
  const out = {}
  for (const it of items || []) {
    if (!it?.trackerUri) continue
    const list = out[it.trackerUri] || (out[it.trackerUri] = [])
    list.push({
      rkey: String(it.uri || it.id || '')
        .split('/')
        .pop(),
      value: {
        date: it.date,
        value: it.value,
        createdAt: it.createdAt,
        note: it.note || '',
        title: it.title || '',
        choice: it.choice || '',
        fields: it.fields || undefined,
      },
    })
  }
  return out
}

/**
 * A discovery row (`feedService.loadPublicTrackers`, data-map §3.15) as a
 * tracker record `{ uri, substrate, value }`, or null without a URI.
 */
export function trackerFromRow(row) {
  if (!row?.uri) return null
  return { uri: row.uri, substrate: row.kind, value: row.record || {} }
}

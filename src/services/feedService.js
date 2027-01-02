// AppView reads for the social Feed tab. The jetstream consumer indexes every
// user's entries, follows, likes, and comments into the trackerapp schema; this
// module reads them with the anon key to build the global/following activity
// feeds, engagement counts, and follow graph. Everything degrades gracefully:
// returns empty results when Supabase isn't configured or the consumer hasn't
// been deployed yet (the tables are simply empty), mirroring notificationService.
//
// A feed item is one tracker ENTRY (a logged datapoint) — "Alice logged 5 km on
// Running". The entry's at-uri is the subject that likes and comments hang off.

import { supabase } from './supabase.js'
import { onView } from './views.js'
import { getProfiles } from './bskyService.js'
import { TRACKER_COLLECTIONS } from './trackerService.js'
import { blockMemory } from '../utils/blockMemory.js'
import { broadcastItemFields } from '../utils/feedItem.js'
import { broadcastRoute } from '../utils/fieldPrivacy.js'
import { headStart, pickUp } from '../utils/headStart.js'
import { isSpaceUri } from '../utils/spaceUri.js'

// The check-ins the feeds and profiles may show: public ones, of a tracker that
// is public now (sql/033, D-38), so a tracker taken off its owner's profile takes
// its old check-ins with it. Never the entry table: it can't say that.
const FEED_VIEW = 'trackerapp_feed_entries'
// One account's check-ins, for their profile: the same, but an account a
// moderator keeps off the feeds is still here (sql/038, D-66). On an index
// without it, the feed view (services/views.js).
const PROFILE_VIEW = 'trackerapp_profile_entries'
// Their public trackers, likewise: Discover's view leaves such an account out.
const PROFILE_TRACKERS = 'trackerapp_profile_trackers'
const DISCOVERY_VIEW = 'trackerapp_tracker_discovery'
const TRACKER_TABLE = 'trackerapp_tracker_records'
const LIKE_TABLE = 'trackerapp_like_records'
const COMMENT_TABLE = 'trackerapp_comment_records'
const SUPPORTER_TABLE = 'trackerapp_supporters'
// Who follows, and who blocks, whom: this app's own records, and the Bluesky
// ones of everyone who counts theirs here (D-36), one row a pair. Views of
// sql/032; on an AppView without it, the tables of this app's records alone.
const EDGES = {
  follow: { view: 'trackerapp_follow_edges', table: 'trackerapp_follow_records' },
  block: { view: 'trackerapp_block_edges', table: 'trackerapp_block_records' },
}
const noView = new Set()
// A view that isn't there answers with one of these codes, or, asked for a
// count alone (HEAD, so with no body to say so), with no count and no error.
const isMissing = (res) => ['PGRST205', '42P01'].includes(res.error?.code) || (!res.error && !res.data && res.count == null)

/** `ask(from)` over the edges of `kind`, `from` a supabase table to query. */
async function onEdges(kind, ask) {
  const { view, table } = EDGES[kind]
  if (!noView.has(kind)) {
    const res = await ask(supabase.from(view))
    if (!isMissing(res)) return res
    noView.add(kind)
  }
  return ask(supabase.from(table))
}

// A list longer than one answer (PostgREST gives 1,000 rows at most), in pages.
const ROWS = 1000
const MOST_PAGES = 10
async function allEdges(kind, ask) {
  const data = []
  for (let page = 0; page < MOST_PAGES; page++) {
    const res = await onEdges(kind, (from) => ask(from).range(page * ROWS, (page + 1) * ROWS - 1))
    if (res.error) return { data, error: res.error }
    data.push(...(res.data || []))
    if ((res.data || []).length < ROWS) break
  }
  return { data, error: null }
}

// ---- moderation: block exclusion --------------------------------------------

// One half of the AppView's block rows about `viewer`, asked once in two
// minutes (utils/blockMemory.js): who blocked them ('incoming'), or who they
// blocked ('outgoing'). Read apart, so a long list of yours never crowds out
// who blocked you. Rejects when the read failed.
async function askBlocks(half, viewer) {
  if (!supabase) return new Set()
  const { data, error } =
    half === 'incoming'
      ? await allEdges('block', (from) => from.select('did').eq('subject_did', viewer).order('did'))
      : await allEdges('block', (from) => from.select('subject_did').eq('did', viewer).order('subject_did'))
  if (error) throw error
  return new Set(data.map((r) => (half === 'incoming' ? r.did : r.subject_did)).filter((d) => d && d !== viewer))
}

/** What this page knows of who blocked whom. */
export const blocks = blockMemory(askBlocks)

// The first page of Following as it was last read, in memory, so Home has the
// people it showed the moment it opens again (hooks/useFeed's `strip`).
let lastPage = null // { key, items, at }

/** That page, while it answers for the same viewer, follows and blocks: `{ items, at }`, or null. */
export const keptFollowing = (key) => (lastPage?.key === key ? lastPage : null)
export function keepFollowing(key, items) {
  lastPage = { key, items, at: Date.now() }
}

/** Forget what was read of other people: a sign-out, and an account leaving this device. */
export function forgetPeople() {
  blocks.forget()
  lastPage = null
}

// The set of DIDs to hide from `viewerDid` on social surfaces: the union of the
// viewer's OUTGOING blocks (accounts they blocked) and INCOMING blocks (accounts
// that blocked them): a blocked pair must not see each other in EITHER
// direction. `extra` seeds the set with the viewer's own blocks from the store
// (trackerStore#blockedDids), so a just-tapped Block hides content before the
// record is indexed. With `localOutgoing`, `extra` IS the outgoing half and
// only the incoming half counts: the store is authoritative for your own
// blocks once it has loaded them, and an AppView row you wrote can be stale
// after an Unblock (offline, or before the consumer indexes the delete),
// which would keep hiding someone you just unblocked. Until the store has
// loaded them (a failed first load holds none) the AppView's outgoing rows
// count too: hooks/useOwnRecords#ownBlockRead says which.
//
// `leftOut` answers with `{ known, whole }`: `known` is who can be named now,
// so a read begun beside the question already leaves them out, and `whole` a
// promise of everyone, which rejects when that couldn't be read. Nothing of
// anyone's may be shown, or asked about further, until `whole` has answered.
// Both are in this order: who blocked the viewer, then `extra` as it came
// (those who use this app first), since a read can name only the first of a
// long list (excludeAuthors). Just `extra` when the AppView is dark. `again`
// (a Try again, a pull to refresh) asks whatever is held.
function leftOut(viewerDid, extra = [], { localOutgoing = false, again = false } = {}) {
  const mine = (extra || []).filter(Boolean)
  if (!supabase || !viewerDid) return { known: new Set(mine), whole: Promise.resolve(new Set(mine)) }
  const all = (incoming, outgoing) => new Set([...(incoming || []), ...mine, ...(outgoing || [])])
  const known = all(blocks.now('incoming', viewerDid), localOutgoing ? null : blocks.now('outgoing', viewerDid))
  const whole = Promise.all([blocks.read('incoming', viewerDid, { again }), localOutgoing ? null : blocks.read('outgoing', viewerDid, { again })]).then(([incoming, outgoing]) => all(incoming, outgoing))
  whole.catch(() => {}) // whoever waits for it hears it; nothing is left unheard
  return { known, whole }
}

// The same as a plain Set. `onError` (optional) hears a read that failed,
// which still answers with `extra` alone, so a caller can tell "nobody" from
// "couldn't say" (and show nothing).
export async function loadBlockExclusion(viewerDid, extra = [], { localOutgoing = false, onError = null, again = false } = {}) {
  const { known, whole } = leftOut(viewerDid, extra, { localOutgoing, again })
  try {
    return await whole
  } catch (e) {
    onError?.(e)
    return known
  }
}

// The follow relationship between a viewer and a tracker owner, for engagement
// gates: { viewerFollowsOwner, ownerFollowsViewer }. Each is null when unknown
// (AppView dark, or its read failed) — canEngage() treats null as "deny" for following/mutuals gates.
// The client should still trust its LOCAL follow store for viewerFollowsOwner.
export async function loadRelationship(viewerDid, ownerDid) {
  const rel = { viewerFollowsOwner: null, ownerFollowsViewer: null }
  if (!supabase || !viewerDid || !ownerDid || viewerDid === ownerDid) return rel
  try {
    const [a, b] = await Promise.all([
      onEdges('follow', (from) => from.select('*', { count: 'exact', head: true }).eq('did', viewerDid).eq('subject_did', ownerDid)),
      onEdges('follow', (from) => from.select('*', { count: 'exact', head: true }).eq('did', ownerDid).eq('subject_did', viewerDid)),
    ])
    // A read that failed counts nobody, which is not a no.
    if (!a.error) rel.viewerFollowsOwner = (a.count || 0) > 0
    if (!b.error) rel.ownerFollowsViewer = (b.count || 0) > 0
    return rel
  } catch {
    return rel
  }
}

// The most DIDs one read names: they go in its URL.
const IN_URL = 150

// Add a `did NOT IN (...)` clause for the block-exclusion set (no-op when
// empty). A list too long for a URL names its first; feedRows drops the rest.
function excludeAuthors(query, excludeSet) {
  if (excludeSet && excludeSet.size) query = query.not('did', 'in', `(${[...excludeSet].slice(0, IN_URL).join(',')})`)
  return query
}

// What a card reads of an entry, and no more: its record repeats most of these
// columns, so only the two things that are nowhere else come out of it. No
// column sql/026 or later added may be named (a read that names one fails where
// that isn't applied): the whole route, its `trimmed` with it, is the record's.
const ENTRY_COLS =
  'uri,did,handle,tracker_uri,tracker_kind,entry_date,value,title,note,choice,fields,started_at,ended_at,created_at,indexed_at,images:record->images,recordRoute:record->route'

// The same for a tile, which draws no name, like or picture (loadRecentEntries).
const TILE_COLS = 'uri,did,tracker_uri,tracker_kind,entry_date,value,title,note,choice,fields,created_at,indexed_at'

const quoted = (v) => `"${String(v).replace(/["\\]/g, '\\$&')}"`
// Everything after the entry `at` in the feeds' order: several can have been
// indexed in the same moment, and then the address says which came first.
const after = (q, { indexedAt, uri }) => q.lte('indexed_at', indexedAt).or(`indexed_at.lt.${quoted(indexedAt)},uri.lt.${quoted(uri)}`)

// One page of public activity, newest first, from the entry after `before`
// (`{ indexedAt, uri }`, the last item of the page before): `{ rows, error }`.
// `narrow(query, out)` says whose. `exclude` is leftOut's: the first rows are
// asked for beside the blocks, leaving out who can be named already, and none
// is given back before they have answered. A row by someone in them is dropped
// and more are read in its place, so a page is short only when there is no
// more (hooks/useFeed reads that as the end). Rejects when the blocks couldn't
// be read.
//
// The order and `backfill` are written as the index `feed_page` has them
// (visibility public and backfill false, by indexed_at then uri, newest
// first): asked any other way, a page reads past every imported row.
const MOST_ROUNDS = 8
async function feedRows({ narrow, exclude, limit, before = null, cols = ENTRY_COLS, profile = false }) {
  const rows = []
  let cursor = before
  for (let round = 0; round < MOST_ROUNDS; round++) {
    const named = round ? await exclude.whole : exclude.known
    const ask = (from) => {
      let q = from
        .select(cols)
        .eq('visibility', 'public')
        .eq('backfill', false) // keep imported history out of the feed
        .order('indexed_at', { ascending: false })
        .order('uri', { ascending: false })
        .limit(limit)
      q = narrow(q, named)
      return cursor ? after(q, cursor) : q
    }
    // A profile reads its own view, which keeps someone a moderator keeps off
    // the feeds (sql/038, D-66); on an index without it, the feeds' view.
    const [{ data, error }, out] = await Promise.all([profile ? onView(PROFILE_VIEW, FEED_VIEW, ask) : ask(supabase.from(FEED_VIEW)), exclude.whole])
    if (error) return { rows: [], error }
    const got = data || []
    rows.push(...got.filter((r) => !out.has(r.did)))
    if (got.length < limit || rows.length >= limit) break
    const last = got[got.length - 1]
    cursor = { indexedAt: last.indexed_at, uri: last.uri }
  }
  return { rows: rows.slice(0, limit), error: null }
}

// ---- feeds ----------------------------------------------------------------

// Global feed: everyone's public activity, newest first. `before` is the last
// item of the page before, for older ones. `onError` (optional) hears a read
// that failed, which still answers empty, so a screen can tell "couldn't load"
// from "nothing yet"; a block read that failed fails the page too (it can't
// say who to leave out). `blockedDids` and `localOutgoing` are
// loadBlockExclusion's (hooks/useOwnRecords#ownBlockRead), and `again` asks who
// blocked whom even when this page knows.
export async function loadGlobalFeed({ viewerDid = null, blockedDids = [], localOutgoing = false, limit = 40, before = null, again = false, onError = null } = {}) {
  if (!supabase) return []
  try {
    const exclude = leftOut(viewerDid, blockedDids, { localOutgoing, again })
    const { rows, error } = await feedRows({ narrow: excludeAuthors, exclude, limit, before })
    if (error) {
      onError?.(error)
      return []
    }
    return await enrichEntries(rows, viewerDid, await exclude.whole)
  } catch (e) {
    onError?.(e)
    return []
  }
}

// Following feed: public activity from the accounts `did` follows, newest first.
// Prefers the caller's local follow set (`followees`) so a just-tapped Follow
// counts immediately, instead of waiting for the follow record to be indexed;
// falls back to the AppView graph. Returns { items, followingCount } so the
// caller can tell "you follow nobody" from "your follows haven't logged yet".
// `onError` as for loadGlobalFeed. `strip`: for Home, which says who logged what
// and no more, so likes, replies and supporters aren't asked for.
export async function loadFollowingFeed({ did, followees = null, blockedDids = [], localOutgoing = false, limit = 40, before = null, again = false, strip = false, onError = null } = {}) {
  if (!supabase) return { items: [], followingCount: (followees || []).filter(Boolean).length }
  // Never surface a blocked account, even if followed.
  let targets = [...new Set((followees || []).filter(Boolean))]
  try {
    const exclude = leftOut(did, blockedDids, { localOutgoing, again })
    if (!targets.length) {
      let unread = null
      targets = await loadFollowingDids(did, { onError: (e) => (unread = e) })
      if (unread) throw unread
    }
    const asked = targets.filter((d) => !exclude.known.has(d))
    // More people than fit a URL are read in several, a page of each, and the
    // newest of all of them are the page.
    const groups = []
    for (let i = 0; i < asked.length; i += IN_URL) groups.push(asked.slice(i, i + IN_URL))
    const pages = await Promise.all(groups.map((g) => feedRows({ narrow: (q) => q.in('did', g), exclude, limit, before })))
    const out = await exclude.whole
    const followingCount = targets.filter((d) => !out.has(d)).length
    const error = pages.find((p) => p.error)?.error
    if (error) {
      onError?.(error)
      return { items: [], followingCount }
    }
    const items = await enrichEntries(newestOf(pages, limit), did, out, { strip })
    return { items, followingCount }
  } catch (e) {
    onError?.(e)
    return { items: [], followingCount: targets.length }
  }
}

// The newest `limit` rows of several pages. Two of different pages indexed in
// the same moment have no order here (the index's for addresses is its own), so
// the page then ends after all of that moment rather than in the middle of it.
function newestOf(pages, limit) {
  const rows = pages.flatMap((p) => p.rows)
  if (pages.length < 2) return rows
  rows.sort((a, b) => (a.indexed_at < b.indexed_at ? 1 : a.indexed_at > b.indexed_at ? -1 : 0))
  let end = limit
  while (end < rows.length && rows[end].indexed_at === rows[limit - 1].indexed_at) end++
  return rows.slice(0, end)
}

// One user's public activity, newest first: a profile's Check-ins tab. Same
// query shape as the global feed, scoped to a single actor DID. `onError` as
// for loadGlobalFeed.
export async function loadUserFeed({ did, viewerDid = null, blockedDids = [], localOutgoing = false, limit = 30, before = null, again = false, onError = null } = {}) {
  if (!supabase || !did) return []
  try {
    const exclude = leftOut(viewerDid, blockedDids, { localOutgoing, again })
    // If the profile being viewed is on either side of a block, show nothing.
    if (exclude.known.has(did)) {
      await exclude.whole
      return []
    }
    const { rows, error } = await feedRows({ narrow: (q) => q.eq('did', did), exclude, limit, before, profile: true })
    if (error) {
      onError?.(error)
      return []
    }
    return await enrichEntries(rows, viewerDid, await exclude.whole)
  } catch (e) {
    onError?.(e)
    return []
  }
}

// Someone's public check-ins for the tiles on their profile, newest first, from
// now back past `since` (a time in ms; a page more where one doesn't reach it):
// `{ items, partial }`, each item what entriesFromItems reads and no more.
// `partial` when they stop short of it, at the last page or because one failed.
// Their forms' columns are read beside the first page, so a row carries only its
// public values, as on a card. `onError` hears a read that
// failed with nothing to show.
export const RECENT_PAGE = 100
const RECENT_PAGES = 8
export async function loadRecentEntries({ did, since, viewerDid = null, blockedDids = [], localOutgoing = false, onError = null }) {
  if (!supabase || !did) return { items: [], partial: false }
  const rows = []
  let columns = new Map() // a form → its columns, as enrichEntries finds them
  let partial = true
  try {
    const exclude = leftOut(viewerDid, blockedDids, { localOutgoing })
    // Their profile's view, as loadUserFeed: someone kept off the feeds still has their tiles (sql/038, D-66).
    const page = (before) => feedRows({ narrow: (q) => q.eq('did', did), exclude, limit: RECENT_PAGE, before, cols: TILE_COLS, profile: true })
    const [first, forms] = await Promise.all([page(null), supabase.from(TRACKER_TABLE).select('uri,fields,own:record->fields').eq('did', did).eq('kind', 'dataset')])
    if (forms.error) throw forms.error
    columns = new Map((forms.data || []).map((t) => [t.uri, t.fields || t.own]).filter(([, f]) => Array.isArray(f)))
    let got = first
    for (let n = 1; partial; n++) {
      if (got.error) throw got.error
      rows.push(...got.rows)
      const last = got.rows[got.rows.length - 1]
      if (got.rows.length < RECENT_PAGE || Date.parse(last.indexed_at) < since) partial = false
      else if (n === RECENT_PAGES) break
      else got = await page({ indexedAt: last.indexed_at, uri: last.uri })
    }
  } catch (e) {
    if (!rows.length) onError?.(e)
  }
  return {
    partial: partial && rows.length > 0,
    items: rows.map((e) => ({
      uri: e.uri,
      trackerUri: e.tracker_uri,
      date: e.entry_date,
      value: e.value,
      createdAt: e.created_at || e.indexed_at,
      note: e.note || '',
      title: e.title || '',
      choice: e.choice || '',
      // A row whose form isn't there to say which columns are public shows none.
      fields: (columns.has(e.tracker_uri) && broadcastItemFields(columns.get(e.tracker_uri), e.fields)) || null,
    })),
  }
}

// ---- supporters (public badge) ---------------------------------------------

// Which of `dids` actively support the app. The public trackerapp_supporters
// view (did and status only, sql/027; current supporters alone) is
// public-read by design: it's a badge, not a secret. Returns a Set of DIDs.
export async function loadSupporterSet(dids = []) {
  const unique = [...new Set((dids || []).filter(Boolean))]
  if (!supabase || !unique.length) return new Set()
  try {
    const { data, error } = await supabase.from(SUPPORTER_TABLE).select('did').eq('status', 'active').in('did', unique)
    if (error) return new Set()
    return new Set((data || []).map((r) => r.did))
  } catch {
    return new Set()
  }
}

// Turn raw entry rows into feed items: attach the parent tracker's name/icon/
// unit/scale, the actor's profile (avatar/name), engagement counts, and the
// actor's supporter badge. A form's row carries only its PUBLIC columns'
// values (P8.3, D-26): an off-your-profile value is in the public entry but
// never on a broadcast surface, and a column made private after rows were
// written drops its old public values too (feedItem.js#broadcastItemFields
// over the tracker's #field[], which the AppView's row carries whole,
// visibility included). These items feed Friends, Activity and a profile's
// Check-ins tab; its tiles have a lighter read (loadRecentEntries). A workout's
// row carries `route` (its encoded polyline) only for a PUBLIC route, read
// from the entry's record through fieldPrivacy.js#broadcastRoute (P8.6,
// D-28): only while the tracker's routes are Public in effect and the route
// says it was trimmed. The AppView's `route` column (sql/026) is the
// polyline's SQL copy; no query here names it, so a feed read never fails
// (42703) on an AppView where 026 isn't applied yet. `strip` leaves the likes,
// the replies and the badge unasked, so such an item never goes on a card.
async function enrichEntries(entries, viewerDid, excludeDids = new Set(), { strip = false } = {}) {
  // Defense in depth: the feed queries already exclude blocked authors, but drop
  // any that slipped through (e.g. a stale cursor page) before enriching.
  const rows = excludeDids && excludeDids.size ? entries.filter((e) => !excludeDids.has(e.did)) : entries
  if (!rows.length) return []
  const trackerUris = [...new Set(rows.map((e) => e.tracker_uri).filter(Boolean))]
  const entryUris = rows.map((e) => e.uri)
  const actorDids = [...new Set(rows.map((e) => e.did).filter(Boolean))]
  const none = { data: [] }

  const [trackersRes, likesRes, commentsRes, profiles, supporters] = await Promise.all([
    trackerUris.length
      ? supabase.from(TRACKER_TABLE).select('uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record').in('uri', trackerUris)
      : none,
    strip ? none : supabase.from(LIKE_TABLE).select('subject,did').in('subject', entryUris),
    strip ? none : supabase.from(COMMENT_TABLE).select('subject,did').eq('visibility', 'public').in('subject', entryUris),
    getProfiles(actorDids),
    strip ? new Set() : loadSupporterSet(actorDids),
  ])

  const trackerByUri = Object.fromEntries((trackersRes.data || []).map((t) => [t.uri, t]))
  const hidden = (d) => excludeDids && excludeDids.size && excludeDids.has(d) // a blocked actor's engagement
  const likeCount = {}
  const likedByMe = {}
  const commentCount = {}
  for (const l of likesRes.data || []) {
    if (hidden(l.did)) continue // don't count a blocked user's like
    likeCount[l.subject] = (likeCount[l.subject] || 0) + 1
    if (viewerDid && l.did === viewerDid) likedByMe[l.subject] = true
  }
  for (const c of commentsRes.data || []) {
    if (hidden(c.did)) continue // don't count a blocked user's comment
    commentCount[c.subject] = (commentCount[c.subject] || 0) + 1
  }

  return rows.map((e) => {
    const t = trackerByUri[e.tracker_uri] || {}
    // The consumer no longer promotes unit or scale (sql/019 left those
    // columns null for the recut lexicons), so they come from the record;
    // so do the goal and the rating scale a card's words need.
    const tr = t.record || {}
    const p = profiles.get(e.did) || {}
    return {
      id: e.uri,
      uri: e.uri, // the entry at-uri = like/comment subject
      actorDid: e.did,
      actorHandle: p.handle || e.handle || null,
      actorName: p.displayName || p.handle || e.handle || null,
      actorAvatar: p.avatar || '',
      actorSupporter: supporters.has(e.did),
      trackerUri: e.tracker_uri,
      // The tracker's public record, whole: what a press on its chip says about
      // it and what Track this too copies (friendsFeed.js#cardLog).
      trackerRecord: t.record || null,
      // The parent tracker's engagement gate (who may like/comment); null = the
      // owner's account default (treated as 'everyone' by other viewers).
      engagement: t.engagement || null,
      // `tracker_kind` on the entry row now carries the substrate (number|list|
      // dataset); the tracker row's `kind` column likewise. Fall back to number.
      substrate: e.tracker_kind || t.kind || 'number',
      inputMethod: t.input_method || null,
      fieldSchema: t.fields || null, // dataset field definitions (labels/scale)
      // This row's dataset field values, its public columns' only (P8.3).
      fields: broadcastItemFields(t.fields || tr.fields, e.fields) || null,
      name: t.name || 'a tracker',
      icon: t.icon || '',
      // The tracker's colour (its label id, utils/labels.js). The column is
      // already selected above; without it every feed card's chips and notes
      // draw grey.
      color: t.color || tr.color || '',
      unit: t.unit || tr.unit || '',
      scale: t.scale || tr.scale || 0,
      // A measured amount converts for each reader (D-24, D-25), read from the
      // record: a select naming a column sql/025 adds would fail (42703) until
      // it deploys, and every card would lose its tracker's name and colour.
      // A connected tracker never measures (utils/units.js#measureOf).
      ...(tr.dimension && !tr.connection ? { dimension: tr.dimension } : {}),
      ...(tr.unitOverride && !tr.connection ? { unitOverride: tr.unitOverride } : {}),
      ...(tr.precision && !tr.connection ? { precision: tr.precision } : {}),
      // A workout's mode and sport (P8.5, D-28), off the record (no column
      // of their own): its row reads as the sport's ("10.2 km · 52:10 · 5:07
      // /km", a swim's metres or yards). Nothing for any other tracker.
      ...(tr.entryMode === 'workout' ? { entryMode: 'workout', ...(tr.sport ? { sport: tr.sport } : {}) } : {}),
      goal: tr.goal || null, // a counter's daily target ("Water 8 of 8")
      rating: tr.rating || null, // the rating's own words
      date: e.entry_date,
      value: e.value,
      title: e.title || '',
      note: e.note || '',
      choice: e.choice || '',
      // A time session's real bounds (sql/022). The Friends feed orders by
      // `createdAt` and reads these only as a fallback
      // (utils/friendsFeed.js#itemTime).
      startedAt: e.started_at || null,
      endedAt: e.ended_at || null,
      images: e.images || [], // attached image blob refs, out of the record
      createdAt: e.created_at || e.indexed_at,
      indexedAt: e.indexed_at, // the pages' cursor, and when an automatic figure was counted (utils/dates.js#countedAt)
      likeCount: likeCount[e.uri] || 0,
      likedByMe: !!likedByMe[e.uri],
      commentCount: commentCount[e.uri] || 0,
      // A public route only (P8.6): the record's (its `trimmed` with it),
      // never a part's, which no AppView row can hold.
      ...routeOfRow(t, tr, e),
    }
  })
}

// `{ route: <polyline> }` for an entry row whose record carries a public
// route its tracker still shows, else `{}`.
function routeOfRow(t, tr, e) {
  if (!t?.uri || !e?.recordRoute) return {}
  const r = broadcastRoute({ uri: t.uri, value: tr }, { value: { route: e.recordRoute } })
  return r ? { route: r.polyline } : {}
}

// ---- follow graph ---------------------------------------------------------

// The profile reads below take `{ onError }` (optional), as the feeds do: a
// read that failed still answers empty, and onError hears it, so a screen can
// tell "couldn't load" from "nothing yet".

// DIDs that `did` follows (the followee set behind the following feed).
export async function loadFollowingDids(did, { onError = null } = {}) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await onEdges('follow', (from) => from.select('subject_did').eq('did', did).order('indexed_at', { ascending: false }))
    if (error) {
      onError?.(error)
      return []
    }
    return [...new Set((data || []).map((r) => r.subject_did).filter(Boolean))]
  } catch (e) {
    onError?.(e)
    return []
  }
}

// DIDs that follow `did`, newest first (the profile sheet's Followers list).
export async function loadFollowerDids(did, limit = 200, { onError = null } = {}) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await onEdges('follow', (from) => from.select('did').eq('subject_did', did).order('indexed_at', { ascending: false }).limit(limit))
    if (error) {
      onError?.(error)
      return []
    }
    return [...new Set((data || []).map((r) => r.did).filter(Boolean))]
  } catch (e) {
    onError?.(e)
    return []
  }
}

// Public trackers a user shares, for the profile sheet's Trackers tab. Reads the
// profile's view (already filtered to visibility='public' AND not archived) so
// the rows carry the full `record` needed by the save/copy card.
export async function loadPublicTrackers(did, limit = 30, { onError = null } = {}) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await onView(PROFILE_TRACKERS, DISCOVERY_VIEW, (from) =>
      from.select('uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record').eq('did', did).order('created_at', { ascending: false }).limit(limit),
    )
    if (error) {
      onError?.(error)
      return []
    }
    return data || []
  } catch (e) {
    onError?.(e)
    return []
  }
}

// { followers, following } counts for a profile. Nobody in `without` (DIDs: the
// accounts either side of a block with the viewer) is counted, as the list each
// figure opens names none; `any` says whether there was anybody before that.
// Those are counted by name. Someone who counts their Bluesky blocks here can
// have thousands, a request for every 150, so past one address's worth who
// follows is read instead, where that takes fewer.
export async function loadFollowCounts(did, { without = [], onError = null } = {}) {
  if (!supabase || !did) return { followers: 0, following: 0, any: false }
  try {
    const groups = []
    for (let i = 0; i < without.length; i += IN_URL) groups.push(without.slice(i, i + IN_URL))
    const count = async (whose, who) => {
      const ask = async (read) => {
        const res = await onEdges('follow', read)
        if (res.error) throw res.error
        return res
      }
      const one = async (names) => {
        const all = (from) => from.select('*', { count: 'exact', head: true }).eq(whose, did)
        return (await ask(names ? (from) => all(from).in(who, names) : all)).count || 0
      }
      const named = async () => (await Promise.all(groups.map(one))).reduce((n, c) => n + c, 0)
      const left = (all, less) => ({ all, left: Math.max(0, all - less) })
      if (groups.length < 2) return left(...(await Promise.all([one(null), named()])))
      const page = (n) => ask((from) => from.select(who, { count: 'exact' }).eq(whose, did).order(who).range(n * ROWS, (n + 1) * ROWS - 1))
      const first = await page(0)
      const all = first.count || 0
      const more = Math.ceil(all / ROWS) - 1
      if (more >= groups.length) return left(all, await named())
      const pages = [first, ...(await Promise.all(Array.from({ length: more }, (_, n) => page(n + 1))))]
      const out = new Set(without)
      return left(all, pages.flatMap((p) => p.data || []).filter((r) => out.has(r[who])).length)
    }
    const [followers, following] = await Promise.all([count('subject_did', 'did'), count('did', 'subject_did')])
    return { followers: followers.left, following: following.left, any: followers.all + following.all > 0 }
  } catch (e) {
    onError?.(e)
    return { followers: 0, following: 0, any: false }
  }
}

// ---- engagement (single subject, for the activity thread) -----------------

// Likes + public comments on one subject at-uri, for the activity detail sheet.
// Blocked accounts (either direction) are excluded from counts and the thread
// (`localOutgoing` as for loadBlockExclusion). `onError` (optional) hears a
// read that failed (the likes, the comments or the blocks), which still
// answers empty, so a thread can say it couldn't load instead of reading as
// nobody having answered. `again` as for the feeds.
export async function loadEngagement(subjectUri, viewerDid = null, blockedDids = [], { localOutgoing = false, again = false, onError = null } = {}) {
  if (!supabase || !subjectUri) return { likeCount: 0, likedByMe: false, comments: [] }
  let failed = null
  const heard = (e) => {
    if (!failed) failed = e || new Error('read failed')
  }
  try {
    const [exclude, [likesRes, commentsRes]] = await Promise.all([
      loadBlockExclusion(viewerDid, blockedDids, { localOutgoing, again, onError: heard }),
      Promise.all([
        supabase.from(LIKE_TABLE).select('did').eq('subject', subjectUri),
        supabase
          .from(COMMENT_TABLE)
          .select('uri,did,handle,text,created_at,indexed_at')
          .eq('visibility', 'public')
          .eq('subject', subjectUri)
          .order('indexed_at', { ascending: true }),
      ]),
    ])
    if (likesRes.error) heard(likesRes.error)
    if (commentsRes.error) heard(commentsRes.error)
    if (failed) {
      onError?.(failed)
      return { likeCount: 0, likedByMe: false, comments: [] }
    }
    const hidden = (d) => exclude.size && exclude.has(d)
    const likes = (likesRes.data || []).filter((l) => !hidden(l.did))
    return {
      likeCount: likes.length,
      likedByMe: !!viewerDid && likes.some((l) => l.did === viewerDid),
      comments: (commentsRes.data || [])
        .filter((c) => !hidden(c.did))
        .map((c) => ({
          uri: c.uri,
          did: c.did,
          handle: c.handle,
          text: c.text,
          createdAt: c.created_at || c.indexed_at,
        })),
    }
  } catch (e) {
    onError?.(e)
    return { likeCount: 0, likedByMe: false, comments: [] }
  }
}

// How many likes and public comments each of `uris` has, asked for together:
// `Map(uri → { likeCount, likedByMe, commentCount })`, blocked accounts left out
// as above. Null, and `onError` told, when any of it couldn't be read: a figure
// is every one of them or it isn't said.
const SUBJECTS_IN_URL = 50
export async function loadEngagementCounts(uris, viewerDid = null, blockedDids = [], { localOutgoing = false, onError = null } = {}) {
  const counts = new Map((uris || []).map((u) => [u, { likeCount: 0, likedByMe: false, commentCount: 0 }]))
  if (!supabase || !counts.size) return counts
  const asked = [...counts.keys()]
  const groups = []
  for (let i = 0; i < asked.length; i += SUBJECTS_IN_URL) groups.push(asked.slice(i, i + SUBJECTS_IN_URL))
  // Every row, past the 1,000 one answer holds.
  const whole = async (ask, g) => {
    const rows = []
    for (;;) {
      const { data, error } = await ask(g).order('uri').range(rows.length, rows.length + ROWS - 1)
      if (error) throw error
      rows.push(...(data || []))
      if ((data || []).length < ROWS) return rows
    }
  }
  const all = async (ask) => (await Promise.all(groups.map((g) => whole(ask, g)))).flat()
  try {
    const [out, likes, comments] = await Promise.all([
      leftOut(viewerDid, blockedDids, { localOutgoing }).whole,
      all((g) => supabase.from(LIKE_TABLE).select('subject,did').in('subject', g)),
      all((g) => supabase.from(COMMENT_TABLE).select('subject,did').eq('visibility', 'public').in('subject', g)),
    ])
    for (const l of likes) {
      const c = counts.get(l.subject)
      if (!c || out.has(l.did)) continue
      c.likeCount++
      if (viewerDid && l.did === viewerDid) c.likedByMe = true
    }
    for (const r of comments) if (!out.has(r.did) && counts.has(r.subject)) counts.get(r.subject).commentCount++
    return counts
  } catch (e) {
    onError?.(e)
    return null
  }
}

// loadEngagement for a page that opens one subject by its address, which begins
// it while the record is still being read (utils/headStart.js). `blocks` is
// who the viewer blocked, as hooks/useOwnRecords.js#ownBlockRead says. Whoever
// is asking and everyone they have blocked are in the name, so an answer from
// before a block or for another account is never picked up. Answers as
// loadEngagement does, with `failed`. `again` (a Try again) always asks.
const engagementKey = (uri, viewerDid, { blockedDids = [], localOutgoing = false } = {}) => ['engagement', uri, viewerDid || '', localOutgoing ? 'whole' : '', ...[...blockedDids].sort()].join(' ')

async function askEngagement(uri, viewerDid, { blockedDids = [], localOutgoing = false } = {}, again = false) {
  let failed = false
  const e = await loadEngagement(uri, viewerDid, blockedDids, {
    localOutgoing,
    again,
    onError: () => {
      failed = true
    },
  })
  return { ...e, failed }
}

export function beginEngagement(uri, viewerDid, blocks) {
  if (!supabase || !uri || isSpaceUri(uri)) return () => {}
  return headStart(engagementKey(uri, viewerDid, blocks), () => askEngagement(uri, viewerDid, blocks))
}

export function readEngagement(uri, viewerDid, blocks, { again = false } = {}) {
  const ask = () => askEngagement(uri, viewerDid, blocks, again)
  return again ? ask() : pickUp(engagementKey(uri, viewerDid, blocks), ask)
}

export const FEED_SUBJECT_COLLECTION = TRACKER_COLLECTIONS.entry

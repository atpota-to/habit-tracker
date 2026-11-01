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
import { getProfiles } from './bskyService.js'
import { loadLevels } from './levelingService.js'
import { primeUserLevels } from '../hooks/useUserLevel.js'
import { TRACKER_COLLECTIONS } from './trackerService.js'

// The entries a feed may show (sql/025): public entries of trackers that are
// still public. An entry is stamped with its tracker's visibility when it is
// written, so a tracker switched to "Off your profile" would otherwise keep
// every earlier entry on the feeds.
const FEED_VIEW = 'trackerapp_feed_entries'
const TRACKER_TABLE = 'trackerapp_tracker_records'
const FOLLOW_TABLE = 'trackerapp_follow_records'
const LIKE_TABLE = 'trackerapp_like_records'
const COMMENT_TABLE = 'trackerapp_comment_records'
const SUPPORTER_TABLE = 'trackerapp_supporters'
const BLOCK_TABLE = 'trackerapp_block_records'

// ---- moderation: block exclusion --------------------------------------------

// The AppView's block rows on either side of `viewerDid`: `{ outgoing,
// incoming }`, Sets of DIDs (accounts the viewer blocked, accounts that
// blocked the viewer). Both are empty while the AppView is dark. `onError`
// (optional) hears a read that failed, which still answers empty, so a
// caller can tell "nobody" from "couldn't say" (and not keep the answer).
export async function loadBlockEdges(viewerDid, { onError = null } = {}) {
  const edges = { outgoing: new Set(), incoming: new Set() }
  if (!supabase || !viewerDid) return edges
  try {
    const { data, error } = await supabase.from(BLOCK_TABLE).select('did,subject_did').or(`did.eq.${viewerDid},subject_did.eq.${viewerDid}`)
    if (error) {
      onError?.(error)
      return edges
    }
    for (const r of data || []) {
      if (r.did === viewerDid && r.subject_did) edges.outgoing.add(r.subject_did) // I blocked them
      else if (r.subject_did === viewerDid && r.did) edges.incoming.add(r.did) // they blocked me
    }
    return edges
  } catch (e) {
    onError?.(e)
    return edges
  }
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
// count too: hooks/useOwnRecords#ownBlockRead says which. `onError` as for
// loadBlockEdges. Degrades to just `extra` when the AppView is dark.
export async function loadBlockExclusion(viewerDid, extra = [], { localOutgoing = false, onError = null } = {}) {
  const set = new Set((extra || []).filter(Boolean))
  if (!supabase || !viewerDid) return set
  const { outgoing, incoming } = await loadBlockEdges(viewerDid, { onError })
  if (!localOutgoing) for (const d of outgoing) set.add(d)
  for (const d of incoming) set.add(d)
  return set
}

// The follow relationship between a viewer and a tracker owner, for engagement
// gates: { viewerFollowsOwner, ownerFollowsViewer }. Each is null when unknown
// (AppView dark) — canEngage() treats null as "deny" for following/mutuals gates.
// The client should still trust its LOCAL follow store for viewerFollowsOwner.
export async function loadRelationship(viewerDid, ownerDid) {
  const rel = { viewerFollowsOwner: null, ownerFollowsViewer: null }
  if (!supabase || !viewerDid || !ownerDid || viewerDid === ownerDid) return rel
  try {
    const [a, b] = await Promise.all([
      supabase.from(FOLLOW_TABLE).select('*', { count: 'exact', head: true }).eq('did', viewerDid).eq('subject_did', ownerDid),
      supabase.from(FOLLOW_TABLE).select('*', { count: 'exact', head: true }).eq('did', ownerDid).eq('subject_did', viewerDid),
    ])
    rel.viewerFollowsOwner = (a.count || 0) > 0
    rel.ownerFollowsViewer = (b.count || 0) > 0
    return rel
  } catch {
    return rel
  }
}

// Add a `did NOT IN (...)` clause for the block-exclusion set (no-op when empty).
function excludeAuthors(query, excludeSet) {
  if (excludeSet && excludeSet.size) query = query.not('did', 'in', `(${[...excludeSet].join(',')})`)
  return query
}

// ---- paging -----------------------------------------------------------------

// The feeds are ordered newest first by (indexed_at, uri) and paged on that
// pair. indexed_at alone ties: the consumer stamps a whole batch in one
// transaction, so a page boundary inside a tie would skip the rest of it.
// Each item carries `cursor` ("<indexed_at>|<uri>"); pass the last one as
// `before`. A bare indexed_at (an older caller) still pages, strictly older.
export function feedCursor(row) {
  return row?.indexed_at && row?.uri ? `${row.indexed_at}|${row.uri}` : null
}

// A cursor value goes into a PostgREST logic tree, where `,` `(` `)` and `"`
// are syntax; the consumer's timestamps and at:// URIs never hold one.
const plain = (v) => typeof v === 'string' && v !== '' && !/[,()"\\]/.test(v)

function parseCursor(before) {
  if (typeof before !== 'string' || !before) return null
  const bar = before.indexOf('|')
  const at = bar < 0 ? before : before.slice(0, bar)
  const uri = bar < 0 ? '' : before.slice(bar + 1)
  if (!plain(at)) return null
  return plain(uri) ? { at, uri } : { at }
}

/** Newest first, ties by uri, then only the rows older than `before`. */
function newestFirst(q, before) {
  q = q.order('indexed_at', { ascending: false }).order('uri', { ascending: false })
  const c = parseCursor(before)
  if (!c) return q
  if (!c.uri) return q.lt('indexed_at', c.at)
  // The lte bounds the index scan; the or() breaks the tie on uri.
  return q.lte('indexed_at', c.at).or(`indexed_at.lt.${c.at},and(indexed_at.eq.${c.at},uri.lt.${c.uri})`)
}

/** The same order in memory (merging the Following feed's parts). */
function compareNewestFirst(a, b) {
  const x = Date.parse(a.indexed_at) || 0
  const y = Date.parse(b.indexed_at) || 0
  if (x !== y) return y - x
  if (a.indexed_at !== b.indexed_at) return a.indexed_at < b.indexed_at ? 1 : -1
  return a.uri === b.uri ? 0 : a.uri < b.uri ? 1 : -1
}

/** A follow list is read this many DIDs at a time (each goes in the URL). */
export const FOLLOW_CHUNK = 100
/** A page's rows are read whole this many URIs at a time (each goes in the URL). */
export const URI_CHUNK = 50

const inParts = (list, size) => {
  const parts = []
  for (let i = 0; i < list.length; i += size) parts.push(list.slice(i, i + size))
  return parts
}

// The rows of one Following page: the newest `limit` entries of `targets`
// before `before`, newest first, or `{ error }`. Up to FOLLOW_CHUNK accounts
// are one read. A longer list goes in the URL in parts, so each part first
// answers only the keys (uri, indexed_at) of its newest `limit`, the keys are
// merged, and then only the page's own rows are read whole. A whole row
// carries its record, so reading every part's newest `limit` whole would
// fetch up to parts × limit rows to show `limit`.
async function followingRows(targets, limit, before) {
  if (targets.length <= FOLLOW_CHUNK) {
    const { data, error } = await newestFirst(supabase.from(FEED_VIEW).select('*').eq('backfill', false).in('did', targets).limit(limit), before)
    return error ? { error } : { rows: data || [], more: (data || []).length >= limit }
  }
  const answers = await Promise.all(
    inParts(targets, FOLLOW_CHUNK).map((part) =>
      newestFirst(supabase.from(FEED_VIEW).select('uri,indexed_at').eq('backfill', false).in('did', part).limit(limit), before),
    ),
  )
  const failed = answers.find((a) => a.error)
  if (failed) return { error: failed.error }
  const keys = answers.flatMap((a) => a.data || []).sort(compareNewestFirst)
  // A part that answered `limit` keys may hold older ones it didn't send, so
  // the merged order is whole only down to the newest of those parts' last
  // keys. The first `limit` always are; past them only those keys may fill
  // in for a row that left the feed between the two reads (deleted, or its
  // tracker taken off the profile), or the next page would skip what lies
  // between.
  let whole = keys.length
  for (const a of answers) {
    const got = a.data || []
    if (got.length < limit) continue
    const last = got.reduce((x, y) => (compareNewestFirst(x, y) > 0 ? x : y))
    whole = Math.min(whole, keys.filter((k) => compareNewestFirst(k, last) <= 0).length)
  }
  const rows = []
  let next = 0
  for (let pass = 0; pass < 2 && rows.length < limit && next < whole; pass++) {
    const want = keys.slice(next, Math.min(whole, next + limit - rows.length)).map((k) => k.uri)
    next += want.length
    const got = await Promise.all(inParts(want, URI_CHUNK).map((uris) => supabase.from(FEED_VIEW).select('*').eq('backfill', false).in('uri', uris)))
    const bad = got.find((a) => a.error)
    if (bad) return { error: bad.error }
    for (const a of got) rows.push(...(a.data || []))
  }
  // Older ones may follow when a part sent all it was asked for (it may
  // hold more), or when keys are left that this page didn't take. Never
  // from how many rows came back: one that left the feed between the two
  // reads makes the page short without being its last.
  const more = answers.some((a) => (a.data || []).length >= limit) || next < keys.length
  return { rows: rows.sort(compareNewestFirst).slice(0, limit), more }
}

// ---- feeds ----------------------------------------------------------------

// Global feed: everyone's public activity, newest first. `before` is the
// last item's `cursor` (see feedCursor) for older pages.
// `onError` (optional) hears a read that failed, which still answers empty,
// so a screen can tell "couldn't load" from "nothing yet"; a block read that
// failed fails the page too (it can't say who to leave out). `blockedDids`
// and `localOutgoing` are loadBlockExclusion's (hooks/useOwnRecords
// #ownBlockRead).
export async function loadGlobalFeed({ viewerDid = null, blockedDids = [], localOutgoing = false, limit = 40, before = null, onError = null } = {}) {
  if (!supabase) return []
  try {
    let blockFailed = null
    const exclude = await loadBlockExclusion(viewerDid, blockedDids, { localOutgoing, onError: (e) => (blockFailed = e) })
    if (blockFailed) {
      onError?.(blockFailed)
      return []
    }
    let q = supabase
      .from(FEED_VIEW)
      .select('*')
      .eq('backfill', false) // keep imported history out of the feed
      .limit(limit)
    q = excludeAuthors(newestFirst(q, before), exclude)
    const { data, error } = await q
    if (error) {
      onError?.(error)
      return []
    }
    return enrichEntries(data || [], viewerDid, exclude)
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
// `followingCount` is null when it can't say: no local follows and the
// AppView's follow list (or the block read before it) didn't come back,
// which is a failed read, never "nobody" (architecture rule 9). `hasMore`
// says whether an older page may follow, from the feed's own reads
// (followingRows), so a page made short by a row that left the feed between
// its two reads still offers the next one; false with nothing read.
// `onError` as for loadGlobalFeed. The feed's entries are read in parts for
// a long follow list (followingRows).
export async function loadFollowingFeed({ did, followees = null, blockedDids = [], localOutgoing = false, limit = 40, before = null, onError = null } = {}) {
  const local = [...new Set((followees || []).filter(Boolean))]
  if (!supabase) return { items: [], followingCount: local.length, hasMore: false }
  // What the count is when a read fails: the local list's, else unknown.
  const known = local.length ? local.length : null
  try {
    let blockFailed = null
    const exclude = await loadBlockExclusion(did, blockedDids, { localOutgoing, onError: (e) => (blockFailed = e) })
    if (blockFailed) {
      onError?.(blockFailed)
      return { items: [], followingCount: known, hasMore: false }
    }
    let listFailed = null
    const list = local.length ? local : await loadFollowingDids(did, { onError: (e) => (listFailed = e || new Error('read failed')) })
    if (listFailed) {
      onError?.(listFailed)
      return { items: [], followingCount: null, hasMore: false }
    }
    const targets = list.filter((d) => !exclude.has(d)) // never surface a blocked account, even if followed
    if (!targets.length) return { items: [], followingCount: targets.length, hasMore: false }
    const { rows, more, error } = await followingRows(targets, limit, before)
    if (error) {
      onError?.(error)
      return { items: [], followingCount: targets.length, hasMore: false }
    }
    const items = await enrichEntries(rows, did, exclude)
    return { items, followingCount: targets.length, hasMore: !!more }
  } catch (e) {
    onError?.(e)
    return { items: [], followingCount: known, hasMore: false }
  }
}

// One user's public activity, newest first — the profile sheet's Activity tab.
// Same query shape as the global feed, scoped to a single actor DID.
// `onError` as for loadGlobalFeed.
export async function loadUserFeed({ did, viewerDid = null, blockedDids = [], localOutgoing = false, limit = 30, before = null, onError = null } = {}) {
  if (!supabase || !did) return []
  try {
    let blockFailed = null
    const exclude = await loadBlockExclusion(viewerDid, blockedDids, { localOutgoing, onError: (e) => (blockFailed = e) })
    if (blockFailed) {
      onError?.(blockFailed)
      return []
    }
    // If the profile being viewed is on either side of a block, show nothing.
    if (exclude.has(did)) return []
    const q = newestFirst(supabase.from(FEED_VIEW).select('*').eq('did', did).eq('backfill', false).limit(limit), before)
    const { data, error } = await q
    if (error) {
      onError?.(error)
      return []
    }
    return enrichEntries(data || [], viewerDid, exclude)
  } catch (e) {
    onError?.(e)
    return []
  }
}

// One user's public entries dated `from` (YYYY-MM-DD) or later, for the
// week's figures on their profile's tiles (hooks/usePeopleWeek). Only the
// entry columns those figures read, one request, filtered by the entry's
// day rather than paged by when it was indexed; none of the enrichment the
// feeds do (likes, replies, profiles, levels, supporters). Answers
// `{ items, partial }`: `items` in the feed item shape
// utils/feedItem.js#entriesFromItems reads, `partial` when `limit` rows came
// back (there may be more). Blocks and `onError` as for loadUserFeed.
export const WEEK_ROWS = 1000
export async function loadUserWeek({ did, from, viewerDid = null, blockedDids = [], localOutgoing = false, limit = WEEK_ROWS, onError = null } = {}) {
  const none = { items: [], partial: false }
  if (!supabase || !did || !from) return none
  try {
    let blockFailed = null
    const exclude = await loadBlockExclusion(viewerDid, blockedDids, { localOutgoing, onError: (e) => (blockFailed = e) })
    if (blockFailed) {
      onError?.(blockFailed)
      return none
    }
    if (exclude.has(did)) return none
    const { data, error } = await supabase
      .from(FEED_VIEW)
      .select('uri,tracker_uri,entry_date,value,note,title,choice,fields,created_at,indexed_at')
      .eq('did', did)
      .eq('backfill', false)
      .gte('entry_date', from)
      .order('entry_date', { ascending: false })
      .order('uri', { ascending: false })
      .limit(limit)
    if (error) {
      onError?.(error)
      return none
    }
    const rows = data || []
    const items = rows.map((e) => ({
      id: e.uri,
      uri: e.uri,
      trackerUri: e.tracker_uri,
      date: e.entry_date,
      value: e.value,
      note: e.note || '',
      title: e.title || '',
      choice: e.choice || '',
      fields: e.fields || null,
      createdAt: e.created_at || e.indexed_at,
      indexedAt: e.indexed_at,
    }))
    return { items, partial: rows.length >= limit }
  } catch (e) {
    onError?.(e)
    return none
  }
}

// ---- supporters (public badge) ---------------------------------------------

// Which of `dids` actively support the app. The badge is public by design
// (sql/016), but only `did` and `status` of the active rows are (sql/025): the
// Stripe ids and the lapsed history stay with the backend. Returns a Set of DIDs.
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
// actor's supporter badge.
async function enrichEntries(entries, viewerDid, excludeDids = new Set()) {
  // Defense in depth: the feed queries already exclude blocked authors, but drop
  // any that slipped through (e.g. a stale cursor page) before enriching.
  const rows = excludeDids && excludeDids.size ? entries.filter((e) => !excludeDids.has(e.did)) : entries
  if (!rows.length) return []
  const trackerUris = [...new Set(rows.map((e) => e.tracker_uri).filter(Boolean))]
  const entryUris = rows.map((e) => e.uri)
  const actorDids = [...new Set(rows.map((e) => e.did).filter(Boolean))]

  const [trackersRes, likesRes, commentsRes, profiles, levels, supporters] = await Promise.all([
    trackerUris.length
      ? supabase.from(TRACKER_TABLE).select('uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record').in('uri', trackerUris)
      : Promise.resolve({ data: [] }),
    supabase.from(LIKE_TABLE).select('subject,did').in('subject', entryUris),
    supabase.from(COMMENT_TABLE).select('subject,did').eq('visibility', 'public').in('subject', entryUris),
    getProfiles(actorDids),
    loadLevels(actorDids), // author levels for the level badge on each card
    loadSupporterSet(actorDids),
  ])
  // Cache so per-DID chips elsewhere (e.g. reply threads) don't re-fetch.
  primeUserLevels(levels)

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
    const lvl = levels.get(e.did) || null
    return {
      id: e.uri,
      uri: e.uri, // the entry at-uri = like/comment subject
      actorDid: e.did,
      actorHandle: p.handle || e.handle || null,
      actorName: p.displayName || p.handle || e.handle || null,
      actorAvatar: p.avatar || '',
      actorXp: lvl ? lvl.xp : null, // null → no badge (undeployed / no activity)
      actorFlair: lvl ? lvl.equippedBadge : '',
      actorSupporter: supporters.has(e.did),
      trackerUri: e.tracker_uri,
      // The parent tracker's engagement gate (who may like/comment); null = the
      // owner's account default (treated as 'everyone' by other viewers).
      engagement: t.engagement || null,
      // `tracker_kind` on the entry row now carries the substrate (number|list|
      // dataset); the tracker row's `kind` column likewise. Fall back to number.
      substrate: e.tracker_kind || t.kind || 'number',
      inputMethod: t.input_method || null,
      fieldSchema: t.fields || null, // dataset field definitions (labels/scale)
      fields: e.fields || e.record?.fields || null, // this row's dataset field values
      name: t.name || 'a tracker',
      icon: t.icon || '',
      // The tracker's colour (its label id, utils/labels.js). The column is
      // already selected above; without it every feed card's chips and notes
      // draw grey.
      color: t.color || tr.color || '',
      unit: t.unit || tr.unit || '',
      scale: t.scale || tr.scale || 0,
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
      startedAt: e.started_at || e.record?.startedAt || null,
      endedAt: e.ended_at || e.record?.endedAt || null,
      images: e.record?.images || [], // attached image blob refs (full record rides the jsonb column)
      createdAt: e.created_at || e.indexed_at,
      indexedAt: e.indexed_at,
      cursor: feedCursor(e), // pass the last item's as `before` for the next page
      likeCount: likeCount[e.uri] || 0,
      likedByMe: !!likedByMe[e.uri],
      commentCount: commentCount[e.uri] || 0,
    }
  })
}

// ---- follow graph ---------------------------------------------------------

// The profile reads below take `{ onError }` (optional), as the feeds do: a
// read that failed still answers empty, and onError hears it, so a screen can
// tell "couldn't load" from "nothing yet".

// DIDs that `did` follows (the followee set behind the following feed).
export async function loadFollowingDids(did, { onError = null } = {}) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await supabase.from(FOLLOW_TABLE).select('subject_did').eq('did', did)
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
    const { data, error } = await supabase
      .from(FOLLOW_TABLE)
      .select('did')
      .eq('subject_did', did)
      .order('indexed_at', { ascending: false })
      .limit(limit)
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
// discovery view (already filtered to visibility='public' AND not archived) so
// the rows carry the full `record` needed by the save/copy card.
export async function loadPublicTrackers(did, limit = 30, { onError = null } = {}) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await supabase
      .from('trackerapp_tracker_discovery')
      .select('uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record')
      .eq('did', did)
      .order('created_at', { ascending: false })
      .limit(limit)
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

// { followers, following } counts for a profile.
export async function loadFollowCounts(did, { onError = null } = {}) {
  if (!supabase || !did) return { followers: 0, following: 0 }
  try {
    const [followers, following] = await Promise.all([
      supabase.from(FOLLOW_TABLE).select('*', { count: 'exact', head: true }).eq('subject_did', did),
      supabase.from(FOLLOW_TABLE).select('*', { count: 'exact', head: true }).eq('did', did),
    ])
    if (followers.error || following.error) onError?.(followers.error || following.error)
    return { followers: followers.count || 0, following: following.count || 0 }
  } catch (e) {
    onError?.(e)
    return { followers: 0, following: 0 }
  }
}

// ---- engagement (single subject, for the activity thread) -----------------

// Likes + public comments on one subject at-uri, for the activity detail sheet.
// Blocked accounts (either direction) are excluded from counts and the thread
// (`localOutgoing` as for loadBlockExclusion). `onError` (optional) hears a
// read that failed (the likes, the comments or the blocks), which still
// answers empty, so a thread can say it couldn't load instead of reading as
// nobody having answered.
export async function loadEngagement(subjectUri, viewerDid = null, blockedDids = [], { localOutgoing = false, onError = null } = {}) {
  if (!supabase || !subjectUri) return { likeCount: 0, likedByMe: false, comments: [] }
  let failed = null
  const heard = (e) => {
    if (!failed) failed = e || new Error('read failed')
  }
  try {
    const [exclude, [likesRes, commentsRes]] = await Promise.all([
      loadBlockExclusion(viewerDid, blockedDids, { localOutgoing, onError: heard }),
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

export const FEED_SUBJECT_COLLECTION = TRACKER_COLLECTIONS.entry

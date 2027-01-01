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
import { loadLevels } from './levelingService.js'
import { primeUserLevels } from '../hooks/useUserLevel.js'
import { TRACKER_COLLECTIONS } from './trackerService.js'
import { broadcastItemFields } from '../utils/feedItem.js'
import { broadcastRoute } from '../utils/fieldPrivacy.js'
import { headStart, pickUp } from '../utils/headStart.js'
import { isSpaceUri } from '../utils/spaceUri.js'

// The check-ins the feeds and profiles may show: public ones, of a tracker that
// is public now (sql/033, D-38), so a tracker taken off its owner's profile takes
// its old check-ins with it. Never the entry table: it can't say that.
const FEED_VIEW = 'trackerapp_feed_entries'
// One account's check-ins, for their profile: the same, but an account a
// moderator keeps off the feeds is still here (sql/038, D-61). On an index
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

// The AppView's block rows on either side of `viewerDid`: `{ outgoing,
// incoming }`, Sets of DIDs (accounts the viewer blocked, accounts that
// blocked the viewer), read apart so a long list of yours never crowds out
// who blocked you. `outgoing: false` leaves yours unread. Both are empty while
// the AppView is dark. `onError` (optional) hears a read that failed, which
// still answers empty, so a caller can tell "nobody" from "couldn't say" (and
// not keep the answer).
export async function loadBlockEdges(viewerDid, { onError = null, outgoing = true } = {}) {
  const edges = { outgoing: new Set(), incoming: new Set() }
  if (!supabase || !viewerDid) return edges
  try {
    const [theirs, mine] = await Promise.all([
      allEdges('block', (from) => from.select('did').eq('subject_did', viewerDid).order('did')), // they blocked me
      outgoing ? allEdges('block', (from) => from.select('subject_did').eq('did', viewerDid).order('subject_did')) : { data: [], error: null }, // I blocked them
    ])
    if (theirs.error || mine.error) {
      onError?.(theirs.error || mine.error)
      return edges
    }
    for (const r of theirs.data) if (r.did && r.did !== viewerDid) edges.incoming.add(r.did)
    for (const r of mine.data) if (r.subject_did) edges.outgoing.add(r.subject_did)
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
// loadBlockEdges. Degrades to just `extra` when the AppView is dark. In order:
// who blocked the viewer, then `extra` as it came (those who use this app
// first), since a read can name only the first of a long list (excludeAuthors).
export async function loadBlockExclusion(viewerDid, extra = [], { localOutgoing = false, onError = null } = {}) {
  const mine = (extra || []).filter(Boolean)
  if (!supabase || !viewerDid) return new Set(mine)
  const { outgoing, incoming } = await loadBlockEdges(viewerDid, { onError, outgoing: !localOutgoing })
  return new Set([...incoming, ...mine, ...outgoing])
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

// One page of public activity, newest first, before `before`: `{ rows, error }`.
// `narrow(query)` says whose. A row by someone in `exclude` is dropped, and
// more are read in its place, so a page is short only when there is no more
// (hooks/useFeed reads that as the end).
const MOST_ROUNDS = 8
async function feedRows({ narrow, exclude = new Set(), limit, before = null, profile = false }) {
  const rows = []
  let cursor = before
  for (let round = 0; round < MOST_ROUNDS; round++) {
    const ask = (from) => {
      let q = from
        .select('*')
        .eq('visibility', 'public')
        .or('backfill.is.null,backfill.eq.false') // keep imported history out of the feed
        .order('indexed_at', { ascending: false })
        .limit(limit)
      q = narrow(q)
      return cursor ? q.lt('indexed_at', cursor) : q
    }
    const { data, error } = await (profile ? onView(PROFILE_VIEW, FEED_VIEW, ask) : ask(supabase.from(FEED_VIEW)))
    if (error) return { rows: [], error }
    const got = data || []
    rows.push(...got.filter((r) => !exclude.has(r.did)))
    if (got.length < limit || rows.length >= limit) break
    cursor = got[got.length - 1].indexed_at
  }
  return { rows: rows.slice(0, limit), error: null }
}

// ---- feeds ----------------------------------------------------------------

// Global feed: everyone's public activity, newest first. `before` is an
// indexed_at cursor (the last item of the previous page) for older pages.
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
    const { rows, error } = await feedRows({ narrow: (q) => excludeAuthors(q, exclude), exclude, limit, before })
    if (error) {
      onError?.(error)
      return []
    }
    return enrichEntries(rows, viewerDid, exclude)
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
// `onError` as for loadGlobalFeed.
export async function loadFollowingFeed({ did, followees = null, blockedDids = [], localOutgoing = false, limit = 40, before = null, onError = null } = {}) {
  if (!supabase) return { items: [], followingCount: (followees || []).filter(Boolean).length }
  try {
    let blockFailed = null
    const exclude = await loadBlockExclusion(did, blockedDids, { localOutgoing, onError: (e) => (blockFailed = e) })
    if (blockFailed) {
      onError?.(blockFailed)
      return { items: [], followingCount: (followees || []).filter(Boolean).length }
    }
    const targets = (
      followees && followees.length
        ? [...new Set(followees.filter(Boolean))]
        : await loadFollowingDids(did)
    ).filter((d) => !exclude.has(d)) // never surface a blocked account, even if followed
    if (!targets.length) return { items: [], followingCount: targets.length }
    // More people than fit a URL are read in several, a page of each, and the
    // newest of all of them are the page.
    const groups = []
    for (let i = 0; i < targets.length; i += IN_URL) groups.push(targets.slice(i, i + IN_URL))
    const pages = await Promise.all(groups.map((g) => feedRows({ narrow: (q) => q.in('did', g), limit, before })))
    const error = pages.find((p) => p.error)?.error
    if (error) {
      onError?.(error)
      return { items: [], followingCount: targets.length }
    }
    const rows = pages.flatMap((p) => p.rows)
    if (pages.length > 1) rows.sort((a, b) => (a.indexed_at < b.indexed_at ? 1 : a.indexed_at > b.indexed_at ? -1 : 0))
    const items = await enrichEntries(rows.slice(0, limit), did, exclude)
    return { items, followingCount: targets.length }
  } catch (e) {
    onError?.(e)
    return { items: [], followingCount: 0 }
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
    const { rows, error } = await feedRows({ narrow: (q) => q.eq('did', did), limit, before, profile: true })
    if (error) {
      onError?.(error)
      return []
    }
    return enrichEntries(rows, viewerDid, exclude)
  } catch (e) {
    onError?.(e)
    return []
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
// visibility included). These items feed Friends, Activity, a profile's
// Check-ins tab and its tiles (feedItem.js#entriesFromItems). A workout's
// row carries `route` (its encoded polyline) only for a PUBLIC route, read
// from the entry's record through fieldPrivacy.js#broadcastRoute (P8.6,
// D-28): only while the tracker's routes are Public in effect and the route
// says it was trimmed. The AppView's `route` column (sql/026) is the
// polyline's SQL copy; no query here names it, so a feed read never fails
// (42703) on an AppView where 026 isn't applied yet.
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
      // This row's dataset field values, its public columns' only (P8.3).
      fields: broadcastItemFields(t.fields || tr.fields, e.fields || e.record?.fields) || null,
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
      startedAt: e.started_at || e.record?.startedAt || null,
      endedAt: e.ended_at || e.record?.endedAt || null,
      images: e.record?.images || [], // attached image blob refs (full record rides the jsonb column)
      createdAt: e.created_at || e.indexed_at,
      indexedAt: e.indexed_at,
      likeCount: likeCount[e.uri] || 0,
      likedByMe: !!likedByMe[e.uri],
      commentCount: commentCount[e.uri] || 0,
      // A public route only (P8.6): from the whole record (its `trimmed`
      // with it), never a part, which no AppView row can hold.
      ...routeOfRow(t, tr, e),
    }
  })
}

// `{ route: <polyline> }` for an entry row whose record carries a public
// route its tracker still shows, else `{}`.
function routeOfRow(t, tr, e) {
  if (!t?.uri || !e?.record?.route) return {}
  const r = broadcastRoute({ uri: t.uri, value: tr }, { value: e.record })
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

// { followers, following } counts for a profile.
export async function loadFollowCounts(did, { onError = null } = {}) {
  if (!supabase || !did) return { followers: 0, following: 0 }
  try {
    const [followers, following] = await Promise.all([
      onEdges('follow', (from) => from.select('*', { count: 'exact', head: true }).eq('subject_did', did)),
      onEdges('follow', (from) => from.select('*', { count: 'exact', head: true }).eq('did', did)),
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

// The same read for a page that opens one subject by its address, which begins
// it while the record is still being read (utils/headStart.js). `blocks` is
// who the viewer blocked, as hooks/useOwnRecords.js#ownBlockRead says. Whoever
// is asking and everyone they have blocked are in the name, so an answer from
// before a block or for another account is never picked up. Answers as
// loadEngagement does, with `failed`. `again` (a Try again) always asks.
const engagementKey = (uri, viewerDid, { blockedDids = [], localOutgoing = false } = {}) => ['engagement', uri, viewerDid || '', localOutgoing ? 'whole' : '', ...[...blockedDids].sort()].join(' ')

async function askEngagement(uri, viewerDid, { blockedDids = [], localOutgoing = false } = {}) {
  let failed = false
  const e = await loadEngagement(uri, viewerDid, blockedDids, {
    localOutgoing,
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
  const ask = () => askEngagement(uri, viewerDid, blocks)
  return again ? ask() : pickUp(engagementKey(uri, viewerDid, blocks), ask)
}

export const FEED_SUBJECT_COLLECTION = TRACKER_COLLECTIONS.entry

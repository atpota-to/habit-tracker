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

const ENTRY_TABLE = 'trackerapp_entry_records'
const TRACKER_TABLE = 'trackerapp_tracker_records'
const FOLLOW_TABLE = 'trackerapp_follow_records'
const LIKE_TABLE = 'trackerapp_like_records'
const COMMENT_TABLE = 'trackerapp_comment_records'
const SUPPORTER_TABLE = 'trackerapp_supporters'

// ---- feeds ----------------------------------------------------------------

// Global feed: everyone's public activity, newest first. `before` is an
// indexed_at cursor (the last item of the previous page) for older pages.
export async function loadGlobalFeed({ viewerDid = null, limit = 40, before = null } = {}) {
  if (!supabase) return []
  try {
    let q = supabase
      .from(ENTRY_TABLE)
      .select('*')
      .eq('visibility', 'public')
      .or('backfill.is.null,backfill.eq.false') // keep imported history out of the feed
      .order('indexed_at', { ascending: false })
      .limit(limit)
    if (before) q = q.lt('indexed_at', before)
    const { data, error } = await q
    if (error) return []
    return enrichEntries(data || [], viewerDid)
  } catch {
    return []
  }
}

// Following feed: public activity from the accounts `did` follows, newest first.
// Prefers the caller's local follow set (`followees`) so a just-tapped Follow
// counts immediately, instead of waiting for the follow record to be indexed;
// falls back to the AppView graph. Returns { items, followingCount } so the
// caller can tell "you follow nobody" from "your follows haven't logged yet".
export async function loadFollowingFeed({ did, followees = null, limit = 40, before = null } = {}) {
  if (!supabase) return { items: [], followingCount: (followees || []).filter(Boolean).length }
  try {
    const targets =
      followees && followees.length
        ? [...new Set(followees.filter(Boolean))]
        : await loadFollowingDids(did)
    if (!targets.length) return { items: [], followingCount: 0 }
    let q = supabase
      .from(ENTRY_TABLE)
      .select('*')
      .eq('visibility', 'public')
      .or('backfill.is.null,backfill.eq.false') // keep imported history out of the feed
      .in('did', targets)
      .order('indexed_at', { ascending: false })
      .limit(limit)
    if (before) q = q.lt('indexed_at', before)
    const { data, error } = await q
    if (error) return { items: [], followingCount: targets.length }
    const items = await enrichEntries(data || [], did)
    return { items, followingCount: targets.length }
  } catch {
    return { items: [], followingCount: 0 }
  }
}

// One user's public activity, newest first — the profile sheet's Activity tab.
// Same query shape as the global feed, scoped to a single actor DID.
export async function loadUserFeed({ did, viewerDid = null, limit = 30, before = null } = {}) {
  if (!supabase || !did) return []
  try {
    let q = supabase
      .from(ENTRY_TABLE)
      .select('*')
      .eq('did', did)
      .eq('visibility', 'public')
      .or('backfill.is.null,backfill.eq.false')
      .order('indexed_at', { ascending: false })
      .limit(limit)
    if (before) q = q.lt('indexed_at', before)
    const { data, error } = await q
    if (error) return []
    return enrichEntries(data || [], viewerDid)
  } catch {
    return []
  }
}

// ---- supporters (public badge) ---------------------------------------------

// Which of `dids` actively support the app. The supporters table is public-read
// by design (sql/016 — it's a badge, not a secret). Returns a Set of DIDs.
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
async function enrichEntries(entries, viewerDid) {
  if (!entries.length) return []
  const trackerUris = [...new Set(entries.map((e) => e.tracker_uri).filter(Boolean))]
  const entryUris = entries.map((e) => e.uri)
  const actorDids = [...new Set(entries.map((e) => e.did).filter(Boolean))]

  const [trackersRes, likesRes, commentsRes, profiles, levels, supporters] = await Promise.all([
    trackerUris.length
      ? supabase.from(TRACKER_TABLE).select('uri,name,icon,kind,input_method,unit,scale,color,fields').in('uri', trackerUris)
      : Promise.resolve({ data: [] }),
    supabase.from(LIKE_TABLE).select('subject,did').in('subject', entryUris),
    supabase.from(COMMENT_TABLE).select('subject').eq('visibility', 'public').in('subject', entryUris),
    getProfiles(actorDids),
    loadLevels(actorDids), // author levels for the level badge on each card
    loadSupporterSet(actorDids),
  ])
  // Cache so per-DID chips elsewhere (e.g. reply threads) don't re-fetch.
  primeUserLevels(levels)

  const trackerByUri = Object.fromEntries((trackersRes.data || []).map((t) => [t.uri, t]))
  const likeCount = {}
  const likedByMe = {}
  const commentCount = {}
  for (const l of likesRes.data || []) {
    likeCount[l.subject] = (likeCount[l.subject] || 0) + 1
    if (viewerDid && l.did === viewerDid) likedByMe[l.subject] = true
  }
  for (const c of commentsRes.data || []) commentCount[c.subject] = (commentCount[c.subject] || 0) + 1

  return entries.map((e) => {
    const t = trackerByUri[e.tracker_uri] || {}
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
      // `tracker_kind` on the entry row now carries the substrate (number|list|
      // dataset); the tracker row's `kind` column likewise. Fall back to number.
      substrate: e.tracker_kind || t.kind || 'number',
      inputMethod: t.input_method || null,
      fieldSchema: t.fields || null, // dataset field definitions (labels/scale)
      fields: e.fields || e.record?.fields || null, // this row's dataset field values
      name: t.name || 'a tracker',
      icon: t.icon || '',
      unit: t.unit || '',
      scale: t.scale || 0,
      date: e.entry_date,
      value: e.value,
      title: e.title || '',
      note: e.note || '',
      choice: e.choice || '',
      images: e.record?.images || [], // attached image blob refs (full record rides the jsonb column)
      createdAt: e.created_at || e.indexed_at,
      indexedAt: e.indexed_at,
      likeCount: likeCount[e.uri] || 0,
      likedByMe: !!likedByMe[e.uri],
      commentCount: commentCount[e.uri] || 0,
    }
  })
}

// ---- follow graph ---------------------------------------------------------

// DIDs that `did` follows (the followee set behind the following feed).
export async function loadFollowingDids(did) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await supabase.from(FOLLOW_TABLE).select('subject_did').eq('did', did)
    if (error) return []
    return [...new Set((data || []).map((r) => r.subject_did).filter(Boolean))]
  } catch {
    return []
  }
}

// DIDs that follow `did`, newest first (the profile sheet's Followers list).
export async function loadFollowerDids(did, limit = 200) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await supabase
      .from(FOLLOW_TABLE)
      .select('did')
      .eq('subject_did', did)
      .order('indexed_at', { ascending: false })
      .limit(limit)
    if (error) return []
    return [...new Set((data || []).map((r) => r.did).filter(Boolean))]
  } catch {
    return []
  }
}

// Public trackers a user shares, for the profile sheet's Trackers tab. Reads the
// discovery view (already filtered to visibility='public' AND not archived) so
// the rows carry the full `record` needed by the save/copy card.
export async function loadPublicTrackers(did, limit = 30) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await supabase
      .from('trackerapp_tracker_discovery')
      .select('uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record')
      .eq('did', did)
      .order('created_at', { ascending: false })
      .limit(limit)
    if (error) return []
    return data || []
  } catch {
    return []
  }
}

// { followers, following } counts for a profile.
export async function loadFollowCounts(did) {
  if (!supabase || !did) return { followers: 0, following: 0 }
  try {
    const [followers, following] = await Promise.all([
      supabase.from(FOLLOW_TABLE).select('*', { count: 'exact', head: true }).eq('subject_did', did),
      supabase.from(FOLLOW_TABLE).select('*', { count: 'exact', head: true }).eq('did', did),
    ])
    return { followers: followers.count || 0, following: following.count || 0 }
  } catch {
    return { followers: 0, following: 0 }
  }
}

// ---- engagement (single subject, for the activity thread) -----------------

// Likes + public comments on one subject at-uri, for the activity detail sheet.
export async function loadEngagement(subjectUri, viewerDid = null) {
  if (!supabase || !subjectUri) return { likeCount: 0, likedByMe: false, comments: [] }
  try {
    const [likesRes, commentsRes] = await Promise.all([
      supabase.from(LIKE_TABLE).select('did').eq('subject', subjectUri),
      supabase
        .from(COMMENT_TABLE)
        .select('uri,did,handle,text,created_at,indexed_at')
        .eq('visibility', 'public')
        .eq('subject', subjectUri)
        .order('indexed_at', { ascending: true }),
    ])
    const likes = likesRes.data || []
    return {
      likeCount: likes.length,
      likedByMe: !!viewerDid && likes.some((l) => l.did === viewerDid),
      comments: (commentsRes.data || []).map((c) => ({
        uri: c.uri,
        did: c.did,
        handle: c.handle,
        text: c.text,
        createdAt: c.created_at || c.indexed_at,
      })),
    }
  } catch {
    return { likeCount: 0, likedByMe: false, comments: [] }
  }
}

export const FEED_SUBJECT_COLLECTION = TRACKER_COLLECTIONS.entry

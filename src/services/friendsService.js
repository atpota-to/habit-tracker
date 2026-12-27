// Reads for DD5's "You follow them on Bluesky" card (data-map §3.1, §6.9):
// the people you follow on Bluesky (the public Bluesky AppView, PDS-tagged:
// it needs no sign-in) and which of them use this app, from their public
// trackers in the AppView (AV).
//
//   loadBskyFollows(did)          → { follows: [{ did, handle, displayName, avatar }], answered }
//   loadPublicTrackerNames(dids)  → { byDid: Map<did, [{ name, createdAt }]>, answered }
//
// Like feedService, nothing here throws: no answer is an empty one, and
// `answered` says whether the host actually replied, so the card can stay
// hidden rather than claim nobody you follow is here. The Bluesky AppView is
// whatever utils/appViewService.js names (never hardcoded); the app's
// AppView is the Supabase client, null while it is dark.

import { supabase } from './supabase.js'
import { buildXrpcUrl } from '../utils/appViewService.js'
import { foreign } from '../utils/foreign.js'

const DISCOVERY = 'trackerapp_tracker_discovery'
/** DIDs per AppView query (they go in the query string). */
const IN_CHUNK = 50

/**
 * The accounts `did` follows on Bluesky, newest follow first, at most `max`
 * (paged by getFollows' cursor, 100 at a time).
 */
export async function loadBskyFollows(did, { max = 200 } = {}) {
  if (!did) return { follows: [], answered: false }
  const out = []
  // A cursor seen before would ask for the same pages for ever.
  const seen = new Set()
  let cursor
  let answered = false
  try {
    while (out.length < max) {
      const res = await fetch(buildXrpcUrl('app.bsky.graph.getFollows', { actor: did, limit: Math.min(100, max - out.length), cursor }))
      if (!res.ok) break
      const data = foreign(await res.json())
      answered = true
      for (const p of data?.follows || []) {
        if (p?.did) out.push({ did: p.did, handle: p.handle || '', displayName: p.displayName || '', avatar: p.avatar || '' })
      }
      cursor = data?.cursor && String(data.cursor)
      if (!cursor || seen.has(cursor) || !(data?.follows || []).length) break
      seen.add(cursor)
    }
  } catch {
    // What came back so far stands.
  }
  return { follows: out, answered }
}

/**
 * The public trackers (name and when it was made) of each of `dids`, from
 * the AppView's discovery view (public, not archived): someone with one uses
 * the app. A DID with none is simply not in the map.
 */
export async function loadPublicTrackerNames(dids = []) {
  const byDid = new Map()
  const unique = [...new Set((dids || []).filter((d) => typeof d === 'string' && d.startsWith('did:')))]
  if (!supabase || !unique.length) return { byDid, answered: false }
  let answered = false
  for (let i = 0; i < unique.length; i += IN_CHUNK) {
    const chunk = unique.slice(i, i + IN_CHUNK)
    try {
      const { data, error } = await supabase.from(DISCOVERY).select('did,name,created_at').in('did', chunk).order('created_at', { ascending: true }).limit(chunk.length * 8)
      if (error || !Array.isArray(data)) continue
      answered = true
      for (const r of data) {
        if (!r?.did || !r.name) continue
        const list = byDid.get(r.did) || []
        list.push({ name: String(r.name), createdAt: r.created_at || null })
        byDid.set(r.did, list)
      }
    } catch {
      // This chunk reads as nobody; the rest still count.
    }
  }
  return { byDid, answered }
}

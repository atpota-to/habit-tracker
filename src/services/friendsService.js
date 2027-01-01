// Reads for Friends' "You follow them on Bluesky" (data-map §3.1, §6.9) and
// for a profile that has nothing of this app's (D-56):
//
//   loadPublicTrackerNames(dids)  → { byDid: Map<did, [{ name, createdAt }]>, answered }
//   loadAccountHere(did)          → true | false | null
//
// Who you follow on Bluesky, and which of them are here, is
// bskyGraphService's (D-36). Like feedService, nothing here throws: no
// answer is an empty one, and `answered` (or null) says the host didn't
// reply, so a screen stays quiet rather than claim nobody is here. The
// app's AppView is the Supabase client, null while it is dark.

import { supabase } from './supabase.js'
import { NS } from './trackerService.js'
import { fromTheirHost } from '../utils/didResolver.js'

const DISCOVERY = 'trackerapp_tracker_discovery'
/** DIDs per AppView query (they go in the query string). */
const IN_CHUNK = 50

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

/**
 * What the app's records were called until 2026-12-27. An account that kept
 * some then has used the app, so it is never told it hasn't.
 */
const NS_BEFORE = 'to.atpota.tracker'

/**
 * Whether an account has ever kept anything of this app's: its own host's
 * list of the collections in its repo (`com.atproto.repo.describeRepo`,
 * public, no sign-in) names one of ours. The host is the one place that
 * knows, whatever the index has read so far. True or false is its answer;
 * null is no answer (no such account, a host that is down or says something
 * else), which is never read as not here (architecture rule 9).
 */
export async function loadAccountHere(did) {
  if (typeof did !== 'string' || !did.startsWith('did:')) return null
  try {
    const collections = await fromTheirHost(did, async (pdsEndpoint) => {
      const res = await fetch(`${pdsEndpoint}/xrpc/com.atproto.repo.describeRepo?repo=${encodeURIComponent(did)}`)
      if (!res.ok) {
        const err = new Error(`describeRepo ${res.status} for ${did}`)
        err.status = res.status
        throw err
      }
      const said = await res.json()
      if (!Array.isArray(said?.collections)) throw new Error(`describeRepo for ${did} lists no collections`)
      return said.collections
    })
    return collections.some((c) => typeof c === 'string' && (c.startsWith(`${NS}.`) || c.startsWith(`${NS_BEFORE}.`)))
  } catch {
    return null
  }
}

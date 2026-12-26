// Public Bluesky actor lookups, used to allowlist challenge invitees. These are
// unauthenticated reads against the configured public AppView (no BFF needed),
// mirroring how didResolver.js resolves profiles.

import { buildXrpcUrl, getAppViewUrl } from '../utils/appViewService.js'
import { foreign } from '../utils/foreign.js'

// Typeahead search as the user types a handle/name. Returns a small list of
// { did, handle, displayName, avatar }. Never throws — returns [] on any error;
// `onError` (optional) hears it, so a picker can tell "nobody matches" from
// "the search didn't answer".
export async function searchActorsTypeahead(query, limit = 8, { onError = null } = {}) {
  const q = (query || '').trim()
  if (!q) return []
  try {
    const res = await fetch(buildXrpcUrl('app.bsky.actor.searchActorsTypeahead', { q, limit }))
    if (!res.ok) {
      onError?.(new Error(`HTTP ${res.status}`))
      return []
    }
    const data = foreign(await res.json())
    return (data?.actors || []).map((a) => ({
      did: a.did,
      handle: a.handle,
      displayName: a.displayName || '',
      avatar: a.avatar || '',
    }))
  } catch (e) {
    onError?.(e)
    return []
  }
}

// Batch-resolve profiles (handle/displayName/avatar) for a set of DIDs so the
// feed can show real avatars/names without one request per row. app.bsky.actor
// .getProfiles takes up to 25 actors per call. Returns a Map did -> profile;
// never throws (callers fall back to the AppView's denormalized handle).
export async function getProfiles(dids = []) {
  const unique = [...new Set((dids || []).filter(Boolean))]
  const out = new Map()
  if (!unique.length) return out
  const base = getAppViewUrl()
  for (let i = 0; i < unique.length; i += 25) {
    const chunk = unique.slice(i, i + 25)
    const qs = chunk.map((d) => `actors=${encodeURIComponent(d)}`).join('&')
    try {
      const res = await fetch(`${base}/xrpc/app.bsky.actor.getProfiles?${qs}`)
      if (!res.ok) continue
      const data = foreign(await res.json())
      for (const p of data?.profiles || []) {
        // `description` is the Bluesky bio: a profile with no custom record
        // of the app's own falls back to it (utils/profile.js#effectiveProfile).
        out.set(p.did, { did: p.did, handle: p.handle, displayName: p.displayName || '', avatar: p.avatar || '', description: p.description || '' })
      }
    } catch {
      // ignore — the row falls back to its denormalized handle
    }
  }
  return out
}

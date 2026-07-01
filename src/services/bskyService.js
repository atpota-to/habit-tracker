// Public Bluesky actor lookups, used to allowlist challenge invitees. These are
// unauthenticated reads against the configured public AppView (no BFF needed),
// mirroring how didResolver.js resolves profiles.

import { buildXrpcUrl } from '../utils/appViewService.js'

// Typeahead search as the user types a handle/name. Returns a small list of
// { did, handle, displayName, avatar }. Never throws — returns [] on any error.
export async function searchActorsTypeahead(query, limit = 8) {
  const q = (query || '').trim()
  if (!q) return []
  try {
    const res = await fetch(buildXrpcUrl('app.bsky.actor.searchActorsTypeahead', { q, limit }))
    if (!res.ok) return []
    const data = await res.json()
    return (data?.actors || []).map((a) => ({
      did: a.did,
      handle: a.handle,
      displayName: a.displayName || '',
      avatar: a.avatar || '',
    }))
  } catch {
    return []
  }
}

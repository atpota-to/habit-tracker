// Public Bluesky actor lookups, used to allowlist challenge invitees. These are
// unauthenticated reads against the configured public AppView (no BFF needed),
// mirroring how didResolver.js resolves profiles.

import { buildXrpcUrl, getAppViewUrl } from '../utils/appViewService.js'
import { briefMemory } from '../utils/briefMemory.js'
import { earlyFetch } from '../utils/earlyFetch.js'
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

const profiles = briefMemory() // `${AppView} ${did}` → profile
const asking = new Map() // the same key → the answer it will be in, on its way

/** One question: up to 25 people. A Map did -> profile of those it knows, empty when it doesn't come back. */
async function askProfiles(base, dids) {
  const out = new Map()
  const qs = dids.map((d) => `actors=${encodeURIComponent(d)}`).join('&')
  try {
    const res = await earlyFetch(`${base}/xrpc/app.bsky.actor.getProfiles?${qs}`)
    if (!res.ok) return out
    const data = foreign(await res.json())
    for (const p of data?.profiles || []) {
      // `description` is the Bluesky bio: a profile with no custom record
      // of the app's own falls back to it (utils/profile.js#effectiveProfile).
      const profile = { did: p.did, handle: p.handle, displayName: p.displayName || '', avatar: p.avatar || '', description: p.description || '' }
      out.set(p.did, profile)
      profiles.set(`${base} ${p.did}`, profile)
    }
  } catch {
    // ignore — the row falls back to its denormalized handle
  }
  return out
}

// Batch-resolve profiles (handle/displayName/avatar) for a set of DIDs so the
// feed can show real avatars/names without one request per row. app.bsky.actor
// .getProfiles takes up to 25 actors per call; more are asked side by side.
// Returns a Map did -> profile; never throws (callers fall back to the
// AppView's denormalized handle). An answer is remembered for a few minutes
// (briefMemory.js) and a question on its way is shared, since one page asks
// about the same person from several places. Someone it doesn't know, and a
// question that failed, are asked again next time; `fresh` (a Try again) asks
// whatever is remembered.
export async function getProfiles(dids = [], { fresh = false } = {}) {
  const unique = [...new Set((dids || []).filter(Boolean))]
  const base = getAppViewUrl()
  const out = new Map()
  const ask = []
  const answers = new Set()
  for (const did of unique) {
    const key = `${base} ${did}`
    const held = fresh ? undefined : profiles.get(key)
    if (held) out.set(did, held)
    else if (asking.has(key)) answers.add(asking.get(key))
    else ask.push(did)
  }
  for (let i = 0; i < ask.length; i += 25) {
    const chunk = ask.slice(i, i + 25)
    const answer = askProfiles(base, chunk).finally(() => chunk.forEach((did) => asking.delete(`${base} ${did}`)))
    chunk.forEach((did) => asking.set(`${base} ${did}`, answer))
    answers.add(answer)
  }
  const wanted = new Set(unique)
  for (const answer of await Promise.all(answers)) for (const [did, p] of answer) if (wanted.has(did)) out.set(did, p)
  // A copy each: what is remembered is nobody's to change.
  return new Map([...out].map(([did, p]) => [did, { ...p }]))
}

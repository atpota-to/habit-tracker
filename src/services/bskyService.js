// Public account lookups: finding people by name or handle, and their Bluesky
// profiles. These are unauthenticated reads (no BFF needed) against the hosts
// utils/appViewService.js names, mirroring how didResolver.js resolves profiles.

import { buildXrpcUrl, getAppViewUrl, peopleSearchHosts } from '../utils/appViewService.js'
import { briefMemory, onTheWay } from '../utils/briefMemory.js'
import { earlyFetch } from '../utils/earlyFetch.js'
import { foreign } from '../utils/foreign.js'

// How long the first host has to answer before the next is asked, and how long
// it is left alone once it hasn't: someone is typing, and the next letter must
// not wait as long again.
const SEARCH_WAIT_MS = 2000
const SEARCH_REST_MS = 60_000
const resting = briefMemory({ life: SEARCH_REST_MS }) // host → true while it is left alone

async function searchAt(base, q, limit, signal) {
  const res = await fetch(buildXrpcUrl('app.bsky.actor.searchActorsTypeahead', { q, limit }, base), signal ? { signal } : undefined)
  if (!res.ok) throw new Error(`HTTP ${res.status}`)
  const data = foreign(await res.json())
  return (data?.actors || []).map((a) => ({
    did: a.did,
    handle: a.handle,
    displayName: a.displayName || '',
    avatar: a.avatar || '',
  }))
}

/** `searchAt` for a host with another behind it: in time, or a failure that rests it. */
async function searchInTime(base, q, limit) {
  const late = new AbortController()
  const timer = setTimeout(() => late.abort(), SEARCH_WAIT_MS)
  try {
    return await searchAt(base, q, limit, late.signal)
  } catch (e) {
    resting.set(base, true)
    throw e
  } finally {
    clearTimeout(timer)
  }
}

// Typeahead search as the user types a handle/name. Returns a small list of
// { did, handle, displayName, avatar }. The hosts are asked in turn
// (appViewService.js#peopleSearchHosts): Bluesky only where the index before it
// doesn't answer, or finds nobody, since it can lack an account Bluesky has.
// Never throws — returns [] on any error; `onError` (optional) hears it when no
// host answered, so a picker can tell "nobody matches" from "the search didn't
// answer".
export async function searchActorsTypeahead(query, limit = 8, { onError = null } = {}) {
  const q = (query || '').trim()
  if (!q) return []
  const hosts = peopleSearchHosts()
  const last = hosts.at(-1)
  let answered = false
  let error = null
  for (const base of hosts) {
    if (base !== last && resting.get(base)) continue
    try {
      const people = await (base === last ? searchAt(base, q, limit) : searchInTime(base, q, limit))
      if (people.length) return people
      answered = true
    } catch (e) {
      error = e
    }
  }
  if (!answered) onError?.(error)
  return []
}

const profiles = briefMemory() // `${AppView} ${did}` → profile
const asking = onTheWay() // the same key → the answer it will be in, on its way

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
// whatever is remembered or on its way.
export async function getProfiles(dids = [], { fresh = false } = {}) {
  const unique = [...new Set((dids || []).filter(Boolean))]
  const base = getAppViewUrl()
  const out = new Map()
  const ask = []
  const answers = new Set()
  for (const did of unique) {
    const key = `${base} ${did}`
    const held = fresh ? undefined : profiles.get(key)
    const coming = held || fresh ? undefined : asking.get(key)
    if (held) out.set(did, held)
    else if (coming) answers.add(coming)
    else ask.push(did)
  }
  for (let i = 0; i < ask.length; i += 25) {
    const chunk = ask.slice(i, i + 25)
    const answer = askProfiles(base, chunk)
    chunk.forEach((did) => asking.set(`${base} ${did}`, answer))
    answers.add(answer)
  }
  const wanted = new Set(unique)
  for (const answer of await Promise.all(answers)) for (const [did, p] of answer) if (wanted.has(did)) out.set(did, p)
  // A copy each: what is remembered is nobody's to change.
  return new Map([...out].map(([did, p]) => [did, { ...p }]))
}

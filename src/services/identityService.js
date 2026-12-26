// The account behind a sign-in handle, looked up before the trip to its host
// (the sign-in page and the Accounts sheet; words in utils/signInIdentity.js).
// Public reads only, through the configured AppView and PLC directory
// (utils/appViewService.js, utils/plcDirectoryService.js), never a fixed host:
//
//   handle → app.bsky.actor.getProfile (face and name), else
//            com.atproto.identity.resolveHandle (an account the AppView
//            hasn't indexed still signs in)
//   DID    → DID document → PDS → its /.well-known/oauth-protected-resource,
//            whose first authorization server is the page the reader signs
//            in on (bsky.social for every Bluesky-hosted account)
//
// Every read is best-effort except the first: a handle nobody can resolve
// stops here (IdentityNotFoundError) instead of failing on the host's page,
// and a lookup that couldn't ask (offline, the AppView down) says so
// (IdentityLookupError) so the page can offer to go on anyway.

import { buildXrpcUrl } from '../utils/appViewService.js'
import { fetchFromPlcDirectory } from '../utils/plcDirectoryService.js'
import { extractPdsEndpoint } from '../utils/didResolver.js'
import { foreign } from '../utils/foreign.js'
import {
  IdentityLookupError,
  IdentityNotFoundError,
  hostFromResourceMeta,
  hostLabelForPds,
  identityFromProfile,
} from '../utils/signInIdentity.js'

const PROFILE_TIMEOUT_MS = 8000
const HOST_TIMEOUT_MS = 4000

const abortError = () => {
  try {
    return new DOMException('Aborted', 'AbortError')
  } catch {
    const e = new Error('Aborted')
    e.name = 'AbortError'
    return e
  }
}

// fetch with its own timeout, also ended by the caller's `signal`.
async function fetchWithin(url, ms, signal) {
  if (signal?.aborted) throw abortError()
  const ctrl = new AbortController()
  const stop = () => ctrl.abort()
  signal?.addEventListener?.('abort', stop, { once: true })
  const timer = setTimeout(stop, ms)
  try {
    return await fetch(url, { signal: ctrl.signal })
  } finally {
    clearTimeout(timer)
    signal?.removeEventListener?.('abort', stop)
  }
}

async function didDocumentOf(did, signal) {
  if (did.startsWith('did:plc:')) return fetchFromPlcDirectory(did, { signal })
  if (did.startsWith('did:web:')) {
    const domain = did.slice('did:web:'.length)
    const res = await fetchWithin(`https://${domain}/.well-known/did.json`, HOST_TIMEOUT_MS, signal)
    if (!res.ok) throw new Error(`did:web document fetch failed: HTTP ${res.status}`)
    return res.json()
  }
  throw new Error(`Unsupported DID method: ${did}`)
}

/**
 * The host a DID signs in at ('bsky.social', 'eurosky.social'), or null when
 * it can't be told. Rejects only when `signal` aborts.
 */
export async function resolveSignInHost(did, { signal } = {}) {
  let pds = null
  try {
    pds = extractPdsEndpoint(await didDocumentOf(did, signal))
  } catch (e) {
    if (signal?.aborted) throw abortError()
    return null
  }
  if (!pds) return null
  try {
    const res = await fetchWithin(new URL('/.well-known/oauth-protected-resource', pds).toString(), HOST_TIMEOUT_MS, signal)
    if (res.ok) {
      const host = hostFromResourceMeta(await res.json().catch(() => null))
      if (host) return host
    }
  } catch {
    if (signal?.aborted) throw abortError()
  }
  return hostLabelForPds(pds)
}

/**
 * The account behind a normalised handle or DID, with the host it signs in
 * at: `{ did, handle, displayName, avatar, host }`. Rejects with
 * IdentityNotFoundError (no account has it), IdentityLookupError (couldn't
 * ask) or an AbortError.
 */
export async function resolveSignInIdentity(input, { signal } = {}) {
  let identity = null
  try {
    const res = await fetchWithin(buildXrpcUrl('app.bsky.actor.getProfile', { actor: input }), PROFILE_TIMEOUT_MS, signal)
    if (res.ok) identity = identityFromProfile(foreign(await res.json().catch(() => null)), input)
  } catch {
    if (signal?.aborted) throw abortError()
  }

  if (!identity) {
    if (input.startsWith('did:')) {
      identity = { did: input, handle: null, displayName: null, avatar: null }
    } else {
      let res
      try {
        res = await fetchWithin(buildXrpcUrl('com.atproto.identity.resolveHandle', { handle: input }), PROFILE_TIMEOUT_MS, signal)
      } catch (e) {
        if (signal?.aborted) throw abortError()
        throw new IdentityLookupError(input, e)
      }
      // resolveHandle answers a handle no one has with a 400; a timeout, too
      // many requests (429) or a 5xx says nothing about the handle.
      if (res.status >= 400 && res.status < 500 && res.status !== 408 && res.status !== 429) throw new IdentityNotFoundError(input)
      const data = res.ok ? await res.json().catch(() => null) : null
      if (!data?.did) throw new IdentityLookupError(input, new Error(`resolveHandle ${res.status}`))
      identity = { did: data.did, handle: input, displayName: null, avatar: null }
    }
  }

  const host = await resolveSignInHost(identity.did, { signal })
  return { ...identity, host }
}

/**
 * Fresh public profiles for saved accounts (their faces and names change):
 * `{ [did]: { handle, displayName, avatar } }` for those the AppView has.
 * Never rejects (an empty object on any failure).
 */
export async function loadAccountProfiles(dids, { signal } = {}) {
  const list = [...new Set((dids || []).filter((d) => typeof d === 'string' && d.startsWith('did:')))].slice(0, 25)
  if (!list.length) return {}
  const params = new URLSearchParams()
  for (const d of list) params.append('actors', d)
  try {
    const base = buildXrpcUrl('app.bsky.actor.getProfiles')
    const res = await fetchWithin(`${base}?${params}`, PROFILE_TIMEOUT_MS, signal)
    if (!res.ok) return {}
    const data = foreign(await res.json().catch(() => null))
    const out = {}
    for (const p of data?.profiles || []) {
      const id = identityFromProfile(p, null)
      if (id) out[id.did] = { handle: id.handle, displayName: id.displayName, avatar: id.avatar }
    }
    return out
  } catch {
    return {}
  }
}

// DID resolution: handle -> DID -> DID document -> PDS endpoint, plus helpers to
// read records straight from a user's PDS (custom collections aren't indexed by
// the AppView). Adapted from anisota's didResolver, trimmed of logging/modals.

import { fetchFromPlcDirectory } from './plcDirectoryService.js'
import { buildXrpcUrl } from './appViewService.js'
import { foreign } from './foreign.js'
import { isRecordMissing, isRecordNotFound } from './recordNotFound.js'

const _handleCache = new Map()

// did -> handle (display label). Cached; null when unresolvable so callers can
// fall back to the raw DID.
export async function resolveDidToHandle(did) {
  if (!did || typeof did !== 'string') return null
  if (_handleCache.has(did)) return _handleCache.get(did)
  try {
    const res = await fetch(buildXrpcUrl('app.bsky.actor.getProfile', { actor: did }))
    if (!res.ok) {
      _handleCache.set(did, null)
      return null
    }
    const data = foreign(await res.json())
    const handle = data?.handle && data.handle !== 'handle.invalid' ? data.handle : null
    _handleCache.set(did, handle)
    return handle
  } catch {
    _handleCache.set(did, null)
    return null
  }
}

// handle -> DID (always via the public Bluesky identity host).
export async function resolveHandleToDid(handle) {
  const response = await fetch(buildXrpcUrl('com.atproto.identity.resolveHandle', { handle }))
  if (!response.ok) throw new Error(`Failed to resolve handle ${handle}: HTTP ${response.status}`)
  const data = await response.json()
  return data.did
}

// DID -> DID document (did:plc via the PLC directory; did:web via .well-known).
export async function fetchDidDocument(did) {
  if (did.startsWith('did:plc:')) {
    return fetchFromPlcDirectory(did)
  }
  if (did.startsWith('did:web:')) {
    const domain = did.replace('did:web:', '')
    const res = await fetch(`https://${domain}/.well-known/did.json`)
    if (!res.ok) throw new Error(`did:web document fetch failed: HTTP ${res.status}`)
    return res.json()
  }
  throw new Error(`Unsupported DID method: ${did}`)
}

// DID document -> PDS endpoint (#atproto_pds service entry).
export function extractPdsEndpoint(didDoc) {
  const pdsService = didDoc?.service?.find(
    (s) => s.id === '#atproto_pds' || s.type === 'AtprotoPersonalDataServer',
  )
  return pdsService?.serviceEndpoint || null
}

// handle|DID -> { did, pdsEndpoint, didDoc }.
export async function resolvePdsEndpoint(actorHandleOrDid) {
  let did = actorHandleOrDid
  if (!actorHandleOrDid.startsWith('did:')) {
    did = await resolveHandleToDid(actorHandleOrDid)
  }
  const didDoc = await fetchDidDocument(did)
  const pdsEndpoint = extractPdsEndpoint(didDoc)
  if (!pdsEndpoint) throw new Error(`No PDS endpoint found for ${actorHandleOrDid} (${did})`)
  return { did, pdsEndpoint, didDoc }
}

// What a refusal's body says: an XRPC error, or some hosts' plain text; never a web page.
function refusalWords(body) {
  try {
    const said = JSON.parse(body)
    if (said && typeof said === 'object' && !Array.isArray(said)) return said
  } catch {
    // Not JSON.
  }
  return /^\s*</.test(body) ? null : { message: body }
}

// Public, unauthenticated read of a single custom record from its owner's PDS,
// held to what a record can say (foreign.js). `own`: it is the signed-in
// account's, which an edit writes back, so it comes whole. A refusal carries
// its `status`, and `code: 'RecordNotFound'` when there is no such record, as
// the host says or as its list shows (recordNotFound.js): a 404 without it is
// no answer (it is what a server in front of the host says).
export async function getRecordFromPds(handleOrDid, collection, rkey, { own = false } = {}) {
  const { did, pdsEndpoint } = await resolvePdsEndpoint(handleOrDid)
  const url = `${pdsEndpoint}/xrpc/com.atproto.repo.getRecord?repo=${encodeURIComponent(
    did,
  )}&collection=${encodeURIComponent(collection)}&rkey=${encodeURIComponent(rkey)}`
  const res = await fetch(url)
  if (!res.ok) {
    const err = new Error(`getRecord ${res.status} for ${did}/${collection}/${rkey}`)
    err.status = res.status
    const said = isRecordNotFound(refusalWords(await res.text().catch(() => '')))
    if (said || (await isRecordMissing(err, rkey, () => listRecordsFromPds(pdsEndpoint, did, collection)))) err.code = 'RecordNotFound'
    throw err
  }
  const data = await res.json()
  return {
    did,
    pdsEndpoint,
    uri: data?.uri || `at://${did}/${collection}/${rkey}`,
    cid: data?.cid || null,
    value: (own ? data?.value : foreign(data?.value)) || {},
  }
}

// Public, unauthenticated list of a collection from an owner's PDS (one page),
// its records held to what one can say (foreign.js).
export async function listRecordsFromPds(pdsEndpoint, did, collection, { cursor, limit = 100 } = {}) {
  const params = new URLSearchParams({ repo: did, collection, limit: String(limit) })
  if (cursor) params.set('cursor', cursor)
  const res = await fetch(`${pdsEndpoint}/xrpc/com.atproto.repo.listRecords?${params}`)
  if (!res.ok) {
    const err = new Error(`listRecords ${res.status} for ${did}/${collection}`)
    err.status = res.status
    throw err
  }
  const page = await res.json()
  return page?.records ? { ...page, records: foreign(page.records) } : page
}

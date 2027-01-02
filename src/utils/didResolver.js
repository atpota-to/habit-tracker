// DID resolution: handle -> DID -> DID document -> PDS endpoint, plus helpers to
// read records straight from a user's PDS (custom collections aren't indexed by
// the AppView). Adapted from anisota's didResolver, trimmed of logging/modals.
//
// Where someone's records are is remembered for a few minutes
// (briefMemory.js), for reads that go through `fromTheirHost`: most pages
// about a person ask their host several things, and the directory lets no
// browser keep its answer. An account can move, and the host it left may
// answer for a while that there is no such record, so nothing a remembered
// host refuses is believed until the directory has been asked again.
// `resolvePdsEndpoint` always asks the directory.

import { buildPlcDirectoryUrl, fetchFromPlcDirectory } from './plcDirectoryService.js'
import { buildXrpcUrl } from './appViewService.js'
import { briefMemory, onTheWay } from './briefMemory.js'
import { earlyFetch } from './earlyFetch.js'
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
  const response = await earlyFetch(buildXrpcUrl('com.atproto.identity.resolveHandle', { handle }))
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

const hosts = briefMemory() // hostKey → { did, pdsEndpoint, didDoc }
const asking = onTheWay() // hostKey → that, on its way
// By the address asked, so another directory (plcDirectoryService.js) starts with none.
const hostKey = (did) => (did.startsWith('did:plc:') ? buildPlcDirectoryUrl(did) : did)

/** Ask where a DID's records are. Asked together, it is one question; a failure is kept by nobody. */
function askHost(did, asked = did) {
  const key = hostKey(did)
  const out = asking.get(key)
  if (out) return out
  const answer = fetchDidDocument(did).then((didDoc) => {
    const pdsEndpoint = extractPdsEndpoint(didDoc)
    if (!pdsEndpoint) throw new Error(`No PDS endpoint found for ${asked} (${did})`)
    const found = { did, pdsEndpoint, didDoc }
    hosts.set(key, found)
    return found
  })
  asking.set(key, answer)
  return answer
}

const didOf = async (handleOrDid) => (handleOrDid.startsWith('did:') ? handleOrDid : resolveHandleToDid(handleOrDid))

// handle|DID -> { did, pdsEndpoint, didDoc }.
export async function resolvePdsEndpoint(actorHandleOrDid) {
  return askHost(await didOf(actorHandleOrDid), actorHandleOrDid)
}

/**
 * Read something off someone's host: `read(pdsEndpoint)`, which throws
 * whatever the host refuses. Their host is the one remembered, or the
 * directory's word. When a remembered one refuses (a record it doesn't have
 * included) the directory is asked again: where the account has moved, `read`
 * runs at its new host, and where it hasn't, the refusal stands. A host that
 * failed is forgotten, so trying again asks the directory too; one that says
 * there is no such record has answered. `fresh` asks the directory first.
 */
export async function fromTheirHost(did, read, { fresh = false } = {}) {
  const key = hostKey(did)
  const held = fresh ? null : hosts.get(key)
  let refused = null
  if (held) {
    try {
      return await read(held.pdsEndpoint)
    } catch (e) {
      refused = e
      hosts.drop(key, held)
    }
  }
  const found = await askHost(did)
  try {
    if (refused && found.pdsEndpoint === held.pdsEndpoint) throw refused
    return await read(found.pdsEndpoint)
  } catch (e) {
    if (e?.code !== 'RecordNotFound') hosts.drop(key, found)
    throw e
  }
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
// account's, which an edit writes back, so it comes whole and from the host
// the directory names now. A refusal carries its `status`, and `code:
// 'RecordNotFound'` when there is no such record, as the host says or as its
// list shows (recordNotFound.js): a 404 without it is no answer (it is what a
// server in front of the host says). `whole`: uncut, with nothing else of
// `own` (the app's own news, D-68: services/newsService.js).
export async function getRecordFromPds(handleOrDid, collection, rkey, { own = false, whole = own } = {}) {
  const did = await didOf(handleOrDid)
  return fromTheirHost(did, (pdsEndpoint) => recordAt(pdsEndpoint, did, collection, rkey, own, whole), { fresh: own })
}

async function recordAt(pdsEndpoint, did, collection, rkey, own, whole) {
  const url = `${pdsEndpoint}/xrpc/com.atproto.repo.getRecord?repo=${encodeURIComponent(
    did,
  )}&collection=${encodeURIComponent(collection)}&rkey=${encodeURIComponent(rkey)}`
  const res = await (own ? fetch(url) : earlyFetch(url))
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
    value: (whole ? data?.value : foreign(data?.value)) || {},
  }
}

// Public, unauthenticated list of a collection from an owner's PDS (one page),
// its records held to what one can say (foreign.js), or as they are (`whole`,
// as getRecordFromPds's).
export async function listRecordsFromPds(pdsEndpoint, did, collection, { cursor, limit = 100, whole = false } = {}) {
  const params = new URLSearchParams({ repo: did, collection, limit: String(limit) })
  if (cursor) params.set('cursor', cursor)
  const res = await fetch(`${pdsEndpoint}/xrpc/com.atproto.repo.listRecords?${params}`)
  if (!res.ok) {
    const err = new Error(`listRecords ${res.status} for ${did}/${collection}`)
    err.status = res.status
    throw err
  }
  const page = await res.json()
  return page?.records && !whole ? { ...page, records: foreign(page.records) } : page
}

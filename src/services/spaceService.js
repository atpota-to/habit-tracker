// atproto Spaces (permissioned data, proposal 0016; the October 29 2026 alpha)
// client.
//
// Everything here goes through the same BFF agent the public repo calls use, so
// auth stays swappable: `agent.com.atproto.space.*` for records in your own
// repo in a space and for the spaces themselves, and
// `agent.com.atproto.memberspace.*` for a group's member list. Two reads go
// through the backend instead, since they need what the browser never holds:
// `readAcrossMembers` (another member's repo needs a space credential:
// oauthClient.readSpace, POST /spaces/read) and the group host calls (an Open
// Social group's own server, with service auth the backend mints:
// oauthClient.groupHost, POST /groups/host).
//
// Spaces are ALPHA and most PDSes don't serve them yet, so nothing in the app
// may assume support: call `probeSupport` first and degrade to the public
// network. Read docs/SPACES.md.

import { SPACE_TYPES, PERSONAL_SKEY, POLICY, MEMBER_COLLECTION, CLOSED_SPACE_CODES, isAppSpaceType } from '../constants/spaces.js'
import { buildSpaceUri, groupKindOf, hostedSpaceUri, parseSpaceUri, recordKeyToDid } from '../utils/spaceUri.js'
import { generateTid } from '../utils/tid.js'
import { TRACKER_COLLECTIONS, TRACKER_SUBSTRATES, byEntryTime, entryForStore } from './trackerService.js'

const SUPPORT_PREFIX = 'tracker-spaces-support-'

// What a PDS says when it simply doesn't implement Spaces (the Oct 29
// methods), as opposed to implementing them and refusing this request.
// InvalidRequest is NOT one: it's XRPC's generic 400, and a malformed
// request is no proof a host lacks spaces.
const UNSUPPORTED_CODES = new Set(['MethodNotImplemented', 'XRPCNotSupported', 'NotImplemented'])

/** Does this error mean the host doesn't serve spaces at all? */
export function looksUnsupported(err) {
  if (!err) return false
  if (err.status === 404 || err.status === 501) return true
  return UNSUPPORTED_CODES.has(err.code)
}

/**
 * Does this error mean the session's grant doesn't cover the call (the PDS's
 * ScopeMissingError, a 403 "Missing required scope …")? Signing out and back
 * in gets a grant that does, unless the sign-in server refuses the grant.
 */
export function looksScopeMissing(err) {
  if (!err) return false
  if (err.code === 'ScopeMissingError' || err.code === 'InsufficientScope') return true
  return err.status === 403 && /missing required scope|insufficient.?scope/i.test(String(err.message || ''))
}

// ---- capability detection ----

// Per DID: a "yes" is kept (a host that served listSpaces once isn't going to
// stop, and if it does the calls fail and the UI degrades); a "no" from the
// host expires after a day and is asked again, since Spaces are rolling out
// right now. A scope refusal is kept for this session only (in memory): a
// new sign-in may well have the grant.
const NO_TTL_MS = 24 * 60 * 60 * 1000
const _support = new Map() // did -> { v: true } | { v: false, reason, at }

function readCachedSupport(did) {
  if (_support.has(did)) {
    const c = _support.get(did)
    if (c.v === true || c.reason === 'scope' || Date.now() - (c.at || 0) < NO_TTL_MS) return c
    _support.delete(did)
  }
  try {
    const raw = JSON.parse(localStorage.getItem(SUPPORT_PREFIX + did) || 'null')
    if (raw?.v === true) return _support.set(did, { v: true }).get(did)
    if (raw?.v === false && raw.reason === 'pds' && Date.now() - (raw.at || 0) < NO_TTL_MS) return _support.set(did, raw).get(did)
  } catch {}
  return null
}

function cacheSupport(did, value) {
  _support.set(did, value)
  if (value.reason === 'scope') return
  try {
    localStorage.setItem(SUPPORT_PREFIX + did, JSON.stringify(value))
  } catch {}
}

/** Forget the cached probe (after sign-out, or when the user asks to re-check). */
export function resetSupportCache(did = null) {
  if (did) _support.delete(did)
  else _support.clear()
  try {
    if (did) localStorage.removeItem(SUPPORT_PREFIX + did)
    // The old, browser-wide key (before the probe was cached per account).
    localStorage.removeItem('tracker-spaces-support')
  } catch {}
}

/**
 * Why this session can't use spaces before any call is made, from the
 * backend's /oauth/session capabilities (oauth-client-backend.js
 * #normalizeCapabilities), or null when it can try:
 *   'refused'      the sign-in server refused the space grant (this session
 *                  came from the fallback): signing in again won't help
 *   'env-off'      this app's server hasn't turned spaces on
 *   'not-granted'  it has, but this session's grant predates that: sign out
 *                  and back in
 * Null too when the backend couldn't read the granted scope
 * (`scopeUnknown`): that is no reason, only nothing known (probeSupport then
 * says so, rather than 'not-granted').
 */
export function capabilityReason(caps = {}) {
  if (caps.scopeUnknown === true) return null
  if (caps.spacesRefused) return 'refused'
  if (caps.spaces === true) return null
  return caps.spacesEnv === true ? 'not-granted' : 'env-off'
}

/**
 * Does this account's PDS actually serve Spaces?
 *
 * Two gates, both of which must pass: the session's grant has to hold the
 * `space:` scopes (capabilityReason), and the PDS has to answer `listSpaces`
 * for a type the grant covers (personal, with `did` = you, since that grant's
 * authority is you; else a group type, whose grant is `authority=*`). An
 * unfiltered listSpaces is never sent: under typed grants it is refused.
 *
 * Returns { supported, reason }: `reason` is capabilityReason's, or 'pds'
 * (404, 501, MethodNotImplemented: the host doesn't serve them; asked again
 * after a day), 'scope' (the PDS said the grant doesn't cover it: sign out
 * and back in), or null (no answer: offline, a 5xx; never cached).
 *
 * A session whose granted scope the backend couldn't read
 * (`capabilities.scopeUnknown`, with nothing known before it) knows no
 * types to probe: it answers what this device last learned (the cached
 * answer), else null, nothing known, and probes and caches nothing.
 */
export async function probeSupport(oauthClient, { force = false, did = null } = {}) {
  const me = did || oauthClient?.session?.did || oauthClient?.userDid || null
  if (!oauthClient?.agent || !me) return { supported: false, reason: null }
  const caps = oauthClient.capabilities || {}
  const gate = capabilityReason(caps)
  if (gate) return { supported: false, reason: gate }

  if (!force) {
    const cached = readCachedSupport(me)
    if (cached) return { supported: cached.v === true, reason: cached.v === true ? null : cached.reason }
  }
  if (caps.scopeUnknown === true) return { supported: false, reason: null }

  const types = caps.spaceTypes || {}
  const probe =
    types.personal !== false
      ? { spaceType: SPACE_TYPES.personal, did: me }
      : types.group
        ? { spaceType: SPACE_TYPES.group }
        : types.hostedGroup
          ? { spaceType: SPACE_TYPES.hostedGroup }
          : null
  if (!probe) return { supported: false, reason: 'not-granted' }
  try {
    await oauthClient.agent.com.atproto.space.listSpaces({ ...probe, limit: 1 })
    cacheSupport(me, { v: true })
    return { supported: true, reason: null }
  } catch (err) {
    if (looksUnsupported(err)) {
      cacheSupport(me, { v: false, reason: 'pds', at: Date.now() })
      return { supported: false, reason: 'pds' }
    }
    if (looksScopeMissing(err)) {
      cacheSupport(me, { v: false, reason: 'scope', at: Date.now() })
      return { supported: false, reason: 'scope', error: err }
    }
    // Anything else (offline, a 5xx, an expired session) is not evidence
    // either way: don't poison the cache with it.
    return { supported: false, reason: null, error: err }
  }
}

// ---- spaces ----

const LIST_PAGES = 20 // 100 a page: 2000 spaces of one type is a lot of groups

/**
 * Every space of one type this account holds a repo in or is the authority
 * of (a member's PDS lists a group once they have written anything into it,
 * and for good). `spaceType` is required: an unfiltered call needs a
 * wildcard grant and is refused under the typed ones. `did` filters by
 * authority (the personal type's grant needs it: `did` = you).
 */
export async function listSpaces(agent, { spaceType, did = null } = {}) {
  if (!spaceType) throw new Error('listSpaces needs a spaceType')
  const out = []
  const seen = new Set()
  let cursor
  for (let page = 0; page < LIST_PAGES; page++) {
    const res = await agent.com.atproto.space.listSpaces({ spaceType, ...(did ? { did } : {}), limit: 100, ...(cursor ? { cursor } : {}) })
    for (const s of res?.data?.spaces || []) {
      if (typeof s?.uri === 'string' && !seen.has(s.uri)) {
        seen.add(s.uri)
        out.push(s.uri)
      }
    }
    const next = res?.data?.cursor
    if (!next || next === cursor || !(res?.data?.spaces || []).length) break
    cursor = next
  }
  return out
}

/** Describe a space you own: { uri, policy }. (The owner's alone on the alpha.) */
export async function getSpace(agent, space) {
  const res = await agent.com.atproto.space.getSpace({ space })
  return res?.data || null
}

/**
 * Create a space of `spaceType` under this account, with one policy
 * (constants/spaces.js#POLICY). Resolves its URI. The authority is always
 * the caller; `skey` defaults to a TID on the PDS.
 */
export async function createSpace(agent, spaceType, { skey, policy } = {}) {
  if (!spaceType || !policy?.$type) throw new Error('createSpace needs a spaceType and a policy')
  const res = await agent.com.atproto.space.createSpace({ spaceType, ...(skey ? { skey } : {}), policy })
  return res?.data?.uri || null
}

/** Replace a space's policy, whole (a different $type drops its member list). */
export async function updateSpace(agent, space, policy) {
  if (!policy?.$type) throw new Error('updateSpace needs a policy')
  await agent.com.atproto.space.updateSpace({ space, policy })
}

export async function deleteSpace(agent, space) {
  await agent.com.atproto.space.deleteSpace({ space })
}

/** Delete every record of yours in a space (your own repo there). */
export async function clearMySpaceRecords(agent, space, did) {
  await agent.com.atproto.space.clearRecords({ space, repo: did })
}

/**
 * The account's single private space, created on first use.
 *
 * `createSpace` rejects a duplicate rather than upserting, so a
 * SpaceAlreadyExists is the success path on every run after the first: the URI
 * is fully determined by (authority, type, skey), so we can name it ourselves.
 * Its authority reads and writes it by being its authority: nobody is added.
 */
export async function ensurePersonalSpace(agent, did) {
  const uri = buildSpaceUri(did, SPACE_TYPES.personal, PERSONAL_SKEY)
  try {
    return (await createSpace(agent, SPACE_TYPES.personal, { skey: PERSONAL_SKEY, policy: POLICY.personal })) || uri
  } catch (err) {
    if (err?.code === 'SpaceAlreadyExists') return uri
    throw err
  }
}

/** A new app-made group's space under this account (a TID skey on the PDS). */
export async function createGroupSpace(agent, did, { skey = null } = {}) {
  const uri = await createSpace(agent, SPACE_TYPES.group, { ...(skey ? { skey } : {}), policy: POLICY.group })
  return uri || (skey ? buildSpaceUri(did, SPACE_TYPES.group, skey) : null)
}

/** Write (or replace) the folder record that names a group space. */
export async function writeSpaceDescriptor(agent, did, space, { name, description, rkey } = {}) {
  const collection = TRACKER_COLLECTIONS.folder
  const key = rkey || generateTid()
  const now = new Date().toISOString()
  const record = {
    $type: collection,
    name: String(name || '').slice(0, 200),
    ...(description ? { description: String(description).slice(0, 3000) } : {}),
    members: [],
    visibility: 'unlisted',
    createdAt: now,
    updatedAt: now,
  }
  await putSpaceRecord(agent, space, did, collection, key, record)
  return { rkey: key, value: record }
}

/**
 * The human name of a group.
 *
 * An app-made group: a group space has no name of its own, so its name is a
 * DESCRIPTOR record its owner writes into it, a `folder` (docs/SPACES.md).
 * Only the AUTHORITY's records count (a member could write a folder too, and
 * would rename the group for everyone): its named folder, else one of its
 * challenges' names, for a space made for one challenge and never named. One
 * read through the backend, of the authority's repo only.
 *
 * A group on a group host: its own name on the host (`displayName`, else its
 * handle), from `group` (the host's view, when the caller has it).
 *
 * Resolves the name, or null when there is none yet; throws when the read
 * fails (a refusal too: see readAcrossMembers), so a miss is never cached as
 * "no name".
 */
export async function loadSpaceLabel(oauthClient, space, { group = null } = {}) {
  const kind = groupKindOf(space)
  if (kind === 'hosted') return group ? String(group.displayName || group.handle || '').trim() || null : null
  const authority = parseSpaceUri(space)?.authority
  if (!authority) return null
  const out = await readAcrossMembers(oauthClient, space, [TRACKER_COLLECTIONS.folder, TRACKER_COLLECTIONS.challenge], { dids: [authority] })
  const records = (out?.records || []).filter((r) => r?.did === authority)
  const folder = records.find((r) => r.collection === TRACKER_COLLECTIONS.folder && String(r.value?.name || '').trim())
  if (folder) return String(folder.value.name).trim()
  const challenge = records.find((r) => r.collection === TRACKER_COLLECTIONS.challenge && String(r.value?.name || '').trim())
  return challenge ? String(challenge.value.name).trim() : null
}

// ---- membership (an app-made group you own) ----

// The member list is the owner's alone to change or list, and the owner is
// never on it (an authority reads and writes its own space by being it).
function assertOwnGroup(space, me) {
  const p = parseSpaceUri(space)
  if (!p || groupKindOf(space) !== 'own' || !me || p.authority !== me) {
    throw Object.assign(new Error('Only the person who made this group can change who’s in it.'), { code: 'NotSpaceOwner' })
  }
  return p
}

/** The member list, as its owner reads it: [{ did, read, write }]. */
export async function listMembers(agent, space, { me = null } = {}) {
  if (me) assertOwnGroup(space, me)
  const out = []
  const seen = new Set()
  let cursor
  for (let page = 0; page < LIST_PAGES; page++) {
    const res = await agent.com.atproto.memberspace.listMembers({ space, limit: 100, ...(cursor ? { cursor } : {}) })
    for (const m of res?.data?.members || []) {
      if (!m?.did || seen.has(m.did)) continue
      seen.add(m.did)
      out.push({ did: m.did, read: !!m.read, write: !!m.write })
    }
    const next = res?.data?.cursor
    if (!next || next === cursor || !(res?.data?.members || []).length) break
    cursor = next
  }
  return out
}

/**
 * Add a member (read and write, the only access the app gives) to a group
 * you made. Adding someone tells them nothing: they find it from the link
 * you send them. Never the owner (a no-op).
 */
export async function putMember(agent, space, did, { me, read = true, write = true } = {}) {
  const p = assertOwnGroup(space, me)
  if (did === p.authority) return
  await agent.com.atproto.memberspace.putMember({ space, did, read, write })
}

/**
 * Remove a member from a group you made.
 *
 * This closes the door going forward: the authority stops minting credentials
 * for them, and their repo leaves the writer set. It does NOT retract data
 * they already read, and it cannot: the records were handed to their app in
 * the clear. Say so in the UI.
 */
export async function removeMember(agent, space, did, { me } = {}) {
  const p = assertOwnGroup(space, me)
  if (did === p.authority) return
  await agent.com.atproto.memberspace.removeMember({ space, did })
}

/**
 * Who is in an app-made group: its authority first, then its members.
 *
 * The owner reads the member list itself (listMembers); anyone else reads
 * the list the owner publishes, the `com.atproto.memberspace.member` records
 * in the authority's repo there (rkey = the member's DID, mapped back with
 * recordKeyToDid). Either way the writer set says who has joined (written
 * anything there, the Join's membership record included): someone added who
 * hasn't joined is shown to the owner alone.
 *
 * Resolves `{ members: [{ did, joined, owner }], partial }`. `joined` is
 * true (in the writer set), false (the whole writer set was read and they
 * aren't in it: added, hasn't joined) or null: not known, because the writer
 * set couldn't be read (the owner's own list) or was cut short before them
 * (`writersTruncated`). The group page (utils/groups.js#splitMembers) puts
 * only `false` under "Added, hasn’t joined yet" and lists null with the
 * people in it; the read is then partial, so the page says someone may be
 * missing. A member who isn't the owner sees only `true`. Throws when
 * nothing could be read.
 */
export async function loadGroupMembers(oauthClient, space, { me = null } = {}) {
  const p = parseSpaceUri(space)
  if (!p || groupKindOf(space) !== 'own') throw new Error('Not a group this app made')
  const authority = p.authority
  const owner = !!me && authority === me
  let read = null
  let readError = null
  try {
    read = await readAcrossMembers(oauthClient, space, [MEMBER_COLLECTION], { dids: [authority] })
  } catch (e) {
    readError = e
  }
  let dids
  if (owner) {
    dids = (await listMembers(oauthClient.agent, space)).map((m) => m.did)
  } else {
    if (readError) throw readError
    dids = (read?.records || []).filter((r) => r?.collection === MEMBER_COLLECTION && r.did === authority && r.rkey).map((r) => recordKeyToDid(r.rkey))
  }
  const writers = read ? new Set(read.writers || []) : null
  const members = [{ did: authority, joined: true, owner: true }]
  const seen = new Set([authority])
  for (const did of dids) {
    if (!did || !String(did).startsWith('did:') || seen.has(did)) continue
    seen.add(did)
    // Past a writer list cut short, nobody can say they haven't joined.
    const joined = writers ? (writers.has(did) ? true : read?.writersTruncated ? null : false) : null
    if (!owner && joined !== true) continue
    members.push({ did, joined, owner: false })
  }
  return { members, partial: !!read?.partial || (owner && !!readError) }
}

// ---- records (the caller's own repo in a space) ----

export async function putSpaceRecord(agent, space, did, collection, rkey, record) {
  const res = await agent.com.atproto.space.putRecord({ space, repo: did, collection, rkey, record })
  return res?.data || null
}

export async function deleteSpaceRecord(agent, space, did, collection, rkey) {
  await agent.com.atproto.space.deleteRecord({ space, repo: did, collection, rkey })
}

// listRecords' largest page (the alpha's lexicon allows 1 to 1000; its PDS
// sends a cursor only with a full page), and the smallest a page is cut to
// when one was too large for the backend to pass back (a page of long notes
// over its response limit).
export const SPACE_LIST_LIMIT = 1000
const SPACE_LIST_MIN = 100
// A safety stop far past any real account (250 pages of up to 1000). A read
// that reaches it says so (`truncated`): it never passes for the whole.
export const SPACE_LIST_MAX_PAGES = 250

// A page the backend couldn't hand back whole: a 413, or a server error that
// isn't the backend's own answer (no JSON body: the platform's response cap).
function pageTooLarge(err) {
  if (!err) return false
  if (err.status === 413) return true
  return err.status >= 500 && err.status <= 504 && !err.code && err.bodyless === true
}

/**
 * One collection from one repo in a space, as { uri, cid, rkey, value }: the
 * same shape loadTrackersOfKind returns for the public repo, so callers can
 * treat the two interchangeably. Your own repo only (by OAuth); another
 * member's needs a credential (readAcrossMembers).
 *
 * Pages until the host's cursor runs out, as the public loaders do. If it
 * stops before that (SPACE_LIST_MAX_PAGES, or a host handing back the cursor
 * it was given), the array it returns carries `truncated: true`: what it
 * holds is what was read, not all there is. A failed page throws.
 */
export async function listSpaceRecords(agent, space, did, collection) {
  const out = []
  let cursor
  let limit = SPACE_LIST_LIMIT
  let pages = 0
  for (;;) {
    if (pages >= SPACE_LIST_MAX_PAGES) {
      out.truncated = true
      break
    }
    let res
    try {
      res = await agent.com.atproto.space.listRecords({ space, repo: did, collection, limit, ...(cursor ? { cursor } : {}) })
    } catch (e) {
      // The same page again, half as long.
      if (pageTooLarge(e) && limit > SPACE_LIST_MIN) {
        limit = Math.max(SPACE_LIST_MIN, Math.floor(limit / 2))
        continue
      }
      throw e
    }
    pages++
    for (const r of res?.data?.records || []) {
      out.push({
        uri: `${space}/${did}/${r.collection || collection}/${r.rkey}`,
        cid: r.cid,
        rkey: r.rkey,
        did,
        space,
        collection: r.collection || collection,
        value: r.value ?? null,
      })
    }
    const next = res?.data?.cursor
    if (!next) break
    if (next === cursor) {
      out.truncated = true
      break
    }
    cursor = next
  }
  return out
}

// The alpha's own answers that close a space to you, as this app's closed
// codes (the backend's credentialRefusal maps them the same way):
// SpaceDeleted, a tombstoned space; AppNotAuthorized and
// InvalidClientAttestation, a space that admits only certain apps. Its
// SpaceNotFound names no code: the alpha tells a refused reader that too, so
// it may be "not a member" or "not there".
const ALPHA_CLOSED_CODES = { SpaceDeleted: 'deleted', AppNotAuthorized: 'app-refused', InvalidClientAttestation: 'app-refused' }

/**
 * The closed code (constants/spaces.js#CLOSED_SPACE_CODES) a failed read of
 * your own records in a space names, or null: a refusal's own code, or the
 * alpha's answer for it (ALPHA_CLOSED_CODES). Null for SpaceNotFound, which
 * doesn't say which, and for every failure for now.
 */
export function spaceReadClosedCode(err) {
  if (!err) return null
  const raw = err.code === 'SpaceRefused' ? err.refused : err.refused || err.code || err.error
  const code = ALPHA_CLOSED_CODES[raw] || ALPHA_CLOSED_CODES[err.error] || raw
  return code && CLOSED_SPACE_CODES.has(code) ? code : null
}

/**
 * How sure a failed read of your own records in a space is (loadSpaceBundle's
 * `failedWhy`): 'definite' when the space itself said no for good, a refusal
 * that closes it to you (spaceReadClosedCode: one of
 * constants/spaces.js#CLOSED_SPACE_CODES, or the alpha's SpaceDeleted or
 * AppNotAuthorized) or the alpha's SpaceNotFound; 'transient' for everything
 * else (a 5xx, a 408 or 429, no network, a timeout, a sign-in that doesn't
 * cover it, a host that doesn't serve spaces right now, a refusal code this
 * build doesn't know). A 'transient' failure says nothing about what is
 * there.
 */
export function spaceReadFailureKind(err) {
  if (!err) return 'transient'
  if (spaceReadClosedCode(err)) return 'definite'
  if (err.code === 'SpaceNotFound' || err.error === 'SpaceNotFound') return 'definite'
  if (err.status === 404 && /space not found/i.test(String(err.message || ''))) return 'definite'
  return 'transient'
}

// ---- reads across members ----

// Who hears how each read through the backend went: state/spaceStore.js
// keeps `refusedBySpace` from it (a group that refused you isn't offered for
// new data). One listener at a time; it is told (space, code | null): null
// for a read that came back, the refusal's code for a refusal, nothing for a
// failure that said neither (offline, a 5xx).
let _onRead = null
export function onSpaceRead(fn) {
  _onRead = typeof fn === 'function' ? fn : null
}
function noteRead(space, code) {
  try {
    _onRead?.(space, code)
  } catch {}
}

/**
 * Every writer's records for the given collections in a space.
 *
 * Runs in the backend, which does the space credential exchange
 * (oauth-client-backend.js#readSpace). Resolves `{ records, writers,
 * partial, truncated, failures }`: `partial` is true when a writer's host
 * couldn't be read, and the caller must surface that rather than present a
 * short list as the whole group. A refusal throws (`code: 'SpaceRefused'`,
 * `refused`), as does anything that isn't one of this app's space types.
 *
 * `failures` ([{ did, code, collections? }]) say why a writer's records are
 * missing or cut short. Whatever their codes (a newer backend may send codes
 * this build doesn't know, 'refused' among them: a writer's own host
 * refusing), a failure there is a partial read, never a refusal of the
 * space: `partial` is set whenever any is named, or `truncated` is.
 */
export async function readAcrossMembers(oauthClient, space, collections, opts = {}) {
  if (!oauthClient?.readSpace) throw new Error('Space reads are not available')
  if (!isAppSpaceType(parseSpaceUri(space)?.type)) {
    throw Object.assign(new Error('Not one of this app’s spaces'), { code: 'SpaceRefused', refused: 'app-refused', status: 200 })
  }
  try {
    const out = readAnswer(await oauthClient.readSpace(space, collections, opts))
    noteRead(space, null)
    return out
  } catch (e) {
    if (e?.code === 'SpaceRefused') noteRead(space, e.refused || null)
    throw e
  }
}

// The backend's answer with `partial` made to agree with what it names.
function readAnswer(out) {
  const failures = Array.isArray(out?.failures) ? out.failures.filter((f) => f && typeof f === 'object') : []
  const truncated = !!out?.truncated
  return { ...out, failures, truncated, partial: !!out?.partial || truncated || failures.length > 0 }
}

/**
 * Did this read stop short of `did`'s records of `collection` for a reason
 * reading again won't change (the backend's 'truncated': that writer holds
 * more than one read brings back)? False for a failure that may pass (a
 * timeout, an unreachable host, the call budget, a code this build doesn't
 * know).
 */
export function readCutShort(out, did, collection) {
  const failures = Array.isArray(out?.failures) ? out.failures : []
  return failures.some((f) => f?.did === did && f.code === 'truncated' && (!Array.isArray(f.collections) || f.collections.includes(collection)))
}

/** Convenience: is this URI a group this app made, and is this account its owner? */
export function isOwnSpace(spaceUri, did) {
  return groupKindOf(spaceUri) === 'own' && !!did && parseSpaceUri(spaceUri)?.authority === did
}

// ---- groups on a group host (Open Social) ----

// Only an https: address, so a group's site link can't run script.
function safeSite(url) {
  try {
    const u = new URL(String(url))
    return u.protocol === 'https:' ? u.toString() : null
  } catch {
    return null
  }
}

/**
 * The group row's hosted part from a group host's getGroup answer
 * (state/spaceStore.js's row, design §6.4), plus its roster. `basic` is the
 * same group as getActorGroups listed it (memberCount, url), when it did.
 * The app's space is found by its exact URI, never by type: an admin could
 * make another space of the same type under another key.
 */
export function hostedPartFrom(view, { host = null, basic = null } = {}) {
  const g = view?.group || {}
  const did = g.did || basic?.did || null
  const uri = hostedSpaceUri(did)
  const spaces = Array.isArray(view?.spaces) ? view.spaces : []
  const space = uri ? spaces.find((s) => s?.uri === uri) || null : null
  const readableBy = Array.isArray(space?.readableBy) ? space.readableBy.map(String) : null
  const viewer = g.viewer && typeof g.viewer === 'object' ? g.viewer : null
  const roster = (Array.isArray(view?.members) ? view.members : [])
    .map((m) => ({
      did: m?.actor?.did || null,
      handle: m?.actor?.handle || null,
      name: String(m?.actor?.displayName || '').trim() || null,
      roles: Array.isArray(m?.roles) ? m.roles.map(String) : [],
      joined: true,
    }))
    .filter((m) => typeof m.did === 'string' && m.did.startsWith('did:'))
  const handle = g.handle || basic?.handle || null
  const count = Number.isFinite(basic?.memberCount) ? basic.memberCount : roster.length || null
  return {
    did,
    uri,
    handle,
    name: String(g.displayName || basic?.displayName || handle || '').trim(),
    url: safeSite(g.url || basic?.url) || (handle ? `https://${handle}` : null),
    host: host || (typeof view?.host === 'string' ? view.host : null) || basic?.host || null,
    canAdd: !!viewer && Array.isArray(viewer.actions) && viewer.actions.includes('space.create'),
    added: !!space,
    // Private only while the host says who reads it and that isn't anyone.
    private: !!space && !!readableBy && !readableBy.includes('public'),
    open: !!readableBy && readableBy.includes('public'),
    access: space ? { readableBy, writableBy: Array.isArray(space.writableBy) ? space.writableBy : null, credentialScopes: Array.isArray(space.credentialScopes) ? space.credentialScopes : null } : null,
    memberCount: count,
    deactivated: !!g.deactivated,
    // The host listed you as a member (null: it didn't say).
    vouched: viewer ? !!viewer.member : null,
    roster,
  }
}

/** A group host's roster for one group: [{ did, handle, name, roles, joined }]. */
export async function loadHostedRoster(oauthClient, groupDid) {
  if (!oauthClient?.groupHost) throw new Error('Group hosts are not available')
  const view = await oauthClient.groupHost('getGroup', { group: groupDid })
  return hostedPartFrom(view).roster
}

// At most this many group host calls at a time.
const HOST_CONCURRENCY = 4
async function mapLimit(items, n, fn) {
  const out = new Array(items.length)
  let next = 0
  const run = async () => {
    while (next < items.length) {
      const i = next++
      out[i] = await fn(items[i], i)
    }
  }
  await Promise.all(Array.from({ length: Math.min(n, items.length) }, run))
  return out
}

/**
 * The Open Social groups you're in, as group rows' hosted parts: every group
 * the configured hosts list for you (getActorGroups), then each one's detail
 * (getGroup, at most four at a time). `also` names groups to read the detail
 * of even if the host doesn't list them (a hosted space your own PDS lists,
 * whose group you may have left on its site, or that was switched off).
 * `all: false` reads only those, without asking which groups you're in
 * (the lookup is off, but you hold data in a group of theirs).
 *
 * Resolves `{ rows, truncated, partial }`. `partial`: a configured host
 * didn't answer, so groups of yours on it may be missing from `rows` (not
 * an answer that you left them). A row whose detail failed keeps what the
 * list said and carries `detail: 'error'`; one the host refused carries
 * `refused` (unknown-host: the group isn't on a host this app knows). The
 * list itself failing throws.
 */
export async function loadHostedGroups(oauthClient, { also = [], all = true } = {}) {
  if (!oauthClient?.groupHost) throw new Error('Group hosts are not available')
  const listed = all ? await oauthClient.groupHost('getActorGroups', {}) : { groups: [], truncated: false }
  const basics = new Map()
  for (const g of Array.isArray(listed?.groups) ? listed.groups : []) {
    if (typeof g?.did === 'string' && g.did.startsWith('did:') && !basics.has(g.did)) basics.set(g.did, g)
  }
  const dids = [...basics.keys()]
  for (const d of also || []) if (typeof d === 'string' && d.startsWith('did:') && !basics.has(d) && !dids.includes(d)) dids.push(d)
  const rows = await mapLimit(dids, HOST_CONCURRENCY, async (did) => {
    const basic = basics.get(did) || null
    try {
      const view = await oauthClient.groupHost('getGroup', { group: did })
      return { ...hostedPartFrom(view, { basic }), listed: !!basic, detail: 'ready' }
    } catch (e) {
      const part = hostedPartFrom({ group: { did } }, { basic })
      return { ...part, listed: !!basic, detail: e?.code === 'GroupRefused' ? 'refused' : 'error', refused: e?.code === 'GroupRefused' ? e.refused || null : null }
    }
  })
  return { rows, truncated: !!listed?.truncated, partial: !!listed?.partial || (Array.isArray(listed?.failures) && listed.failures.length > 0) }
}

/** One group's hosted part, read afresh (a group page opened from a link). */
export async function loadHostedGroup(oauthClient, groupDid) {
  if (!oauthClient?.groupHost) throw new Error('Group hosts are not available')
  const view = await oauthClient.groupHost('getGroup', { group: groupDid })
  return { ...hostedPartFrom(view), listed: false, detail: 'ready' }
}

/**
 * Add this app's space to an Open Social group (a member holding the group's
 * space.create action; the host decides). Resolves `{ uri }`; throws a
 * `GroupRefused` with `refused: 'stuck'` when the host says it exists but the
 * group doesn't list it (half made, or removed on the group's site).
 */
export async function addAppToGroup(oauthClient, groupDid) {
  if (!oauthClient?.groupHost) throw new Error('Group hosts are not available')
  const out = await oauthClient.groupHost('createSpace', { group: groupDid })
  return { uri: out?.uri || hostedSpaceUri(groupDid) }
}

// ---- loading the app's own data out of a space ----
//
// These mirror trackerService's public-repo loaders exactly (same object shape,
// same sort), so the store can concatenate the two and every downstream screen
// stays oblivious to where a tracker actually lives.

// listSpaceRecords' rows as the store holds them.
const trackersOf = (rows, substrate, space) => rows.map((r) => ({ substrate, uri: r.uri, cid: r.cid, rkey: r.rkey, space, value: r.value }))
const plainOf = (rows, space) => rows.map((r) => ({ uri: r.uri, cid: r.cid, rkey: r.rkey, space, value: r.value }))
function entriesOf(rows, space) {
  const byTracker = {}
  for (const r of rows) {
    // As the public loader reads it (trackerService#entryForStore).
    const got = entryForStore({ uri: r.uri, cid: r.cid, rkey: r.rkey, value: r.value }, { space })
    if (!got) continue
    ;(byTracker[got.tracker] ||= []).push(got.entry)
  }
  for (const t of Object.keys(byTracker)) byTracker[t].sort(byEntryTime)
  return byTracker
}

/**
 * Every tracker the user holds in one space, across all six substrates. A
 * substrate whose read fails reads as empty, unless `onError(substrate, error)`
 * says what to use instead (the same contract as trackerService#loadAllTrackers).
 */
export async function loadSpaceTrackers(agent, did, space, { onError } = {}) {
  const lists = await Promise.all(
    TRACKER_SUBSTRATES.map(async (substrate) => {
      let rows
      try {
        rows = await listSpaceRecords(agent, space, did, TRACKER_COLLECTIONS[substrate])
      } catch (e) {
        return onError ? onError(substrate, e) : []
      }
      return trackersOf(rows, substrate, space)
    }),
  )
  return lists.flat()
}

/** The user's entries in one space, grouped by tracker URI (space-form). Throws on a failed read. */
export async function loadSpaceEntriesByTracker(agent, did, space) {
  return entriesOf(await listSpaceRecords(agent, space, did, TRACKER_COLLECTIONS.entry), space)
}

/** The user's folders in one space. Throws on a failed read. */
export async function loadSpaceFolders(agent, did, space) {
  return plainOf(await listSpaceRecords(agent, space, did, TRACKER_COLLECTIONS.folder), space)
}

/**
 * Everything the app needs out of one space in one pass. Never throws.
 *
 * A failed read degrades to empty, so a space that's gone, or a PDS that
 * dropped support mid-session, can't take the public-repo load down with it.
 * But empty is not the same as absent: every collection whose read failed is
 * named in `failed` (NSIDs), with how sure that failure is in `failedWhy`
 * ({ [collection]: 'definite' | 'transient' }, spaceReadFailureKind), so the
 * caller can keep what it already holds for it and never read a blip as
 * "this record was deleted". A 'definite' failure that named the code
 * closing the space to you (spaceReadClosedCode: 'deleted', 'app-refused',
 * a refusal's own) has it in `failedCode` ({ [collection]: code }), so the
 * caller needn't ask the backend which it was; one that didn't (the alpha's
 * SpaceNotFound) isn't there. A collection whose listing stopped before its
 * end (listSpaceRecords' `truncated`) is named in `truncated`: its records
 * here are what was read, not all there are. A personal space holds no
 * challenges or participants (its type doesn't declare them), so those
 * aren't read there.
 */
export async function loadSpaceBundle(agent, did, space) {
  const C = TRACKER_COLLECTIONS
  const group = !!groupKindOf(space)
  const asked = [...TRACKER_SUBSTRATES.map((s) => C[s]), C.entry, C.folder, ...(group ? [C.challenge, C.challengeParticipant] : [])]
  const why = {}
  const codes = {}
  const cut = new Set()
  const rowsOf = async (collection) => {
    try {
      const rows = await listSpaceRecords(agent, space, did, collection)
      if (rows.truncated) cut.add(collection)
      return rows
    } catch (e) {
      why[collection] = spaceReadFailureKind(e)
      const code = spaceReadClosedCode(e)
      if (code) codes[collection] = code
      return []
    }
  }
  const [trackerLists, entryRows, folderRows, challengeRows, participantRows] = await Promise.all([
    Promise.all(TRACKER_SUBSTRATES.map(async (substrate) => trackersOf(await rowsOf(C[substrate]), substrate, space))),
    rowsOf(C.entry),
    rowsOf(C.folder),
    group ? rowsOf(C.challenge) : [],
    group ? rowsOf(C.challengeParticipant) : [],
  ])
  const failed = asked.filter((c) => why[c])
  return {
    space,
    trackers: trackerLists.flat(),
    entriesByTracker: entriesOf(entryRows, space),
    folders: plainOf(folderRows, space),
    challenges: plainOf(challengeRows, space),
    participations: plainOf(participantRows, space),
    failed,
    failedWhy: Object.fromEntries(failed.map((c) => [c, why[c]])),
    failedCode: Object.fromEntries(failed.filter((c) => codes[c]).map((c) => [c, codes[c]])),
    truncated: asked.filter((c) => cut.has(c)),
  }
}

// The most DIDs one /spaces/read may name (the backend's MAX_DIDS, in
// backend/lib/spaces.js#validateReadRequest; it refuses a longer list).
export const SPACE_READ_MAX_DIDS = 500

// A group's participant records, one read for every board that asks at
// once: a group page draws a board per challenge, and boards of different
// substrates (hooks/useSpaceField shares only the same one) need the same
// first read. Joined within PART_SHARE_MS of the first and while it is out,
// as useSpaceField's window, so no board is handed a read from before a
// change on this device.
const PART_SHARE_MS = 400
const _partReads = new Map() // space -> { at, client, promise }
function readParticipants(oauthClient, space) {
  const now = Date.now()
  const hit = _partReads.get(space)
  if (hit && hit.client === oauthClient && now - hit.at < PART_SHARE_MS) return hit.promise
  const promise = readAcrossMembers(oauthClient, space, [TRACKER_COLLECTIONS.challengeParticipant])
  const entry = { at: now, client: oauthClient, promise }
  _partReads.set(space, entry)
  const drop = () => {
    if (_partReads.get(space) === entry) _partReads.delete(space)
  }
  promise.then(drop, drop)
  return promise
}

/**
 * A group challenge's whole field: every writer's participant record, the
 * trackers they bound, and their entries.
 *
 * This is the private leaderboard's data source. It exists because permissioned
 * repos never reach the firehose, so the Supabase AppView that powers public
 * leaderboards has nothing to index: the standings have to be assembled from
 * the member repos directly, which is what the backend credential path does.
 *
 * Two reads through the backend (FE5), so a big group's board doesn't pull
 * every member's every entry: the participant records first (one collection,
 * every member: one round trip, shared by the boards of every substrate
 * that read at once, readParticipants), then the entries and trackers of
 * that substrate only from the members who count with a tracker of it (the
 * participants' DIDs, `dids`: a second round trip, and only when anyone
 * does). In the backend that is one listing per member, then two per
 * participant, where one read of the three collections was three per
 * member. More than SPACE_READ_MAX_DIDS participants: the second read asks
 * for every member, as before. Either read partial or cut short makes the
 * field so; a refusal or a failure of either throws.
 *
 * An entry counts only for a tracker in its own writer's repo (the record's
 * `did` is the tracker URI's author), as the public board's SQL has
 * `e.did = p.did`: a member can't log onto someone else's tracker. The
 * participant-to-tracker check is useSpaceLeaderboard's.
 */
export async function loadSpaceChallengeField(oauthClient, space, substrate) {
  const trackerCollection = TRACKER_COLLECTIONS[substrate]
  const PART = TRACKER_COLLECTIONS.challengeParticipant
  const ENTRY = TRACKER_COLLECTIONS.entry
  const real = (r) => r && typeof r.did === 'string' && r.value
  const first = await readParticipants(oauthClient, space)
  const participants = (first?.records || []).filter((r) => real(r) && r.collection === PART)
  // Who counts with a tracker of this substrate of their own in this space:
  // only their entries and trackers can score (utils/spacesView.js#fieldPlaces).
  const counted = new Set()
  for (const p of participants) {
    const at = typeof p.value?.tracker === 'string' ? parseSpaceUri(p.value.tracker) : null
    if (trackerCollection && at && at.spaceUri === space && at.did === p.did && at.collection === trackerCollection) counted.add(p.did)
  }
  const dids = [...counted].sort()
  const second = dids.length
    ? await readAcrossMembers(oauthClient, space, [ENTRY, trackerCollection], dids.length <= SPACE_READ_MAX_DIDS ? { dids } : {})
    : null
  const records = (second?.records || []).filter((r) => real(r) && counted.has(r.did))

  // A tracker only under its own author's URI (the backend builds the URI
  // from the writer's DID; a mismatch is a record that isn't what it says).
  const trackers = records.filter((r) => r.collection === trackerCollection && parseSpaceUri(r.uri)?.did === r.did)
  const entriesByTracker = {}
  for (const r of records) {
    if (r.collection !== ENTRY) continue
    const t = r.value?.tracker
    if (typeof t !== 'string') continue
    const owner = parseSpaceUri(t)
    if (!owner || owner.spaceUri !== space || owner.did !== r.did) continue
    ;(entriesByTracker[t] ||= []).push(r)
  }
  for (const t of Object.keys(entriesByTracker)) entriesByTracker[t].sort(byEntryTime)

  return {
    participants,
    trackers,
    entriesByTracker,
    partial: !!first?.partial || !!second?.partial,
    truncated: !!first?.truncated || !!second?.truncated,
    writers: first?.writers || [],
  }
}

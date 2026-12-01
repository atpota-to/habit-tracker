// atproto Spaces (permissioned data, proposal 0016) client.
//
// Everything here goes through the same BFF agent the public repo calls use, so
// auth stays swappable: `agent.com.atproto.space.*` for records in a space and
// for the spaces themselves (create, update, delete, describe), and
// `agent.com.atproto.memberspace.*` for a member-list space's members. The one
// exception is `readAcrossMembers`, which needs a space credential and therefore
// runs in the backend (see oauth-client-backend.js#readSpace).
//
// Spaces are in BETA and many PDSes don't serve them yet, so nothing in the app
// may assume support: call `probeSupport` first and degrade to the public
// network. Read docs/SPACES.md.

import { SPACE_TYPES, PERSONAL_SKEY, POLICY, PUBLISHED } from '../constants/spaces.js'
import { buildSpaceUri, buildSpaceRecordUri, parseSpaceUri } from '../utils/spaceUri.js'
import { generateTid } from '../utils/tid.js'
import { TRACKER_COLLECTIONS, TRACKER_SUBSTRATES, byEntryTime } from './trackerService.js'

const SUPPORT_KEY = 'tracker-spaces-support'

// Error codes a PDS returns when it simply doesn't implement Spaces, as opposed
// to implementing them and refusing this particular request.
const UNSUPPORTED_CODES = new Set([
  'MethodNotImplemented',
  'InvalidRequest',
  'XRPCNotSupported',
  'NotImplemented',
])

function looksUnsupported(err) {
  if (!err) return false
  if (err.status === 404 || err.status === 501) return true
  if (UNSUPPORTED_CODES.has(err.code)) return true
  return /unknown (xrpc )?method|not implemented|unsupported/i.test(err.message || '')
}

// ---- capability detection ----

let _supportCache = null

// A "no" is only true until the host ships support, and Spaces are rolling out
// right now — so a negative answer expires and we ask again. A "yes" doesn't
// need one: a host that served listSpaces once isn't going to stop, and if it
// does the call simply fails and the UI degrades.
const NO_TTL_MS = 24 * 60 * 60 * 1000

function readCachedSupport() {
  if (_supportCache !== null) return _supportCache
  try {
    const raw = JSON.parse(localStorage.getItem(SUPPORT_KEY) || 'null')
    if (raw?.v === true) return (_supportCache = true)
    if (raw?.v === false && Date.now() - (raw.at || 0) < NO_TTL_MS) return (_supportCache = false)
  } catch {}
  return null
}

function cacheSupport(value) {
  _supportCache = value
  try {
    localStorage.setItem(SUPPORT_KEY, JSON.stringify({ v: value, at: Date.now() }))
  } catch {}
}

/** Forget the cached probe (after sign-out, or when the user asks to re-check). */
export function resetSupportCache() {
  _supportCache = null
  try {
    localStorage.removeItem(SUPPORT_KEY)
  } catch {}
}

/**
 * Does this account's PDS actually serve Spaces?
 *
 * Two gates, both of which must pass: the backend has to have requested the
 * `space:` OAuth grants (otherwise every call fails on scope no matter what the
 * PDS supports), and the PDS has to answer `listSpaces`. The probe result is
 * cached in localStorage so the app doesn't pay a round-trip on every paint.
 *
 * Returns { supported, reason } — `reason` is 'backend' | 'pds' | null.
 */
export async function probeSupport(oauthClient, { force = false } = {}) {
  if (!oauthClient?.agent) return { supported: false, reason: 'backend' }
  if (oauthClient.capabilities?.spaces !== true) return { supported: false, reason: 'backend' }

  if (!force) {
    const cached = readCachedSupport()
    if (cached !== null) return { supported: cached, reason: cached ? null : 'pds' }
  }

  try {
    await oauthClient.agent.com.atproto.space.listSpaces({ limit: 1 })
    cacheSupport(true)
    return { supported: true, reason: null }
  } catch (err) {
    if (looksUnsupported(err)) {
      cacheSupport(false)
      return { supported: false, reason: 'pds' }
    }
    // Anything else (offline, a 5xx, an expired session) is not evidence either
    // way — don't poison the cache with it.
    return { supported: false, reason: null, error: err }
  }
}

// ---- spaces ----

/** Every space this account holds a repo in or is the authority of. `type` narrows to one space type. */
export async function listSpaces(agent, { type, authority } = {}) {
  const out = []
  let cursor
  do {
    const res = await agent.com.atproto.space.listSpaces({
      limit: 100,
      cursor,
      ...(type ? { spaceType: type } : {}),
      ...(authority ? { spaceDid: authority } : {}),
    })
    for (const s of res?.data?.spaces || []) if (s?.space) out.push(s.space)
    cursor = res?.data?.cursor
  } while (cursor)
  return out
}

/** Describe a space you are the authority of: { space, policy }. */
export async function getSpace(agent, space) {
  const res = await agent.com.atproto.space.getSpace({ space })
  return res?.data || null
}

/**
 * Create a space under this account. `policy` is one of the POLICY builders'
 * objects; the default is a member list that publishes its policy and members
 * to readers, with any app allowed (no `allowedApps`), which keeps public
 * clients, this one included, working without a client attestation.
 */
export async function createSpace(agent, type, { skey, policy } = {}) {
  const res = await agent.com.atproto.space.createSpace({
    spaceType: type,
    ...(skey ? { skey } : {}),
    policy: policy || POLICY.member(),
  })
  return res?.data?.space || null
}

/** Replace a space's policy wholesale (a different $type discards the old policy's state, its member list included). */
export async function updateSpace(agent, space, policy) {
  await agent.com.atproto.space.updateSpace({ space, policy })
}

export async function deleteSpace(agent, space) {
  await agent.com.atproto.space.deleteSpace({ space })
}

/**
 * The account's single private space, created on first use.
 *
 * `createSpace` rejects a duplicate rather than upserting, so a
 * SpaceAlreadyExists is the success path on every run after the first: the URI
 * is fully determined by (authority, type, skey), so we can name it ourselves.
 * A personalspace has no member list: the authority is its only reader.
 */
export async function ensurePersonalSpace(agent, did) {
  const uri = buildSpaceUri(did, SPACE_TYPES.personal, PERSONAL_SKEY)
  try {
    const created = await createSpace(agent, SPACE_TYPES.personal, { skey: PERSONAL_SKEY, policy: POLICY.personal() })
    return created || uri
  } catch (err) {
    if (err?.code === 'SpaceAlreadyExists') return uri
    throw err
  }
}

/**
 * A fresh friends group under this account, keyed by TID: a memberspace whose
 * member list is published into the space, so every member (not only you) can
 * see who is in it.
 *
 * A space has no name of its own (it's just authority, type and skey), so the
 * group's identity is a DESCRIPTOR record the creator writes into it: a
 * `folder`, which already means "a named collection of trackers" and is in the
 * group space type's declared collections. Members read it to learn what the
 * group is called. (An Atmosphere Group has a real name, in its `about`
 * record: see services/groupService.js.)
 */
export async function createGroupSpace(agent, did, { name, description, members = [] } = {}) {
  const skey = generateTid()
  const uri = (await createSpace(agent, SPACE_TYPES.group, { skey, policy: POLICY.member() })) || buildSpaceUri(did, SPACE_TYPES.group, skey)
  // The authority is always a reader and writer of its own space, under every
  // policy, so the list names everyone else.
  const others = [...new Set(members.filter((m) => m && m !== did))]
  if (others.length) await putMembers(agent, uri, others.map((m) => ({ did: m, read: true, write: true })))
  if (name) await writeSpaceDescriptor(agent, did, uri, { name, description })
  return uri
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
 * The human name of a space, read from its descriptor.
 *
 * For a space you created the descriptor is in your own repo, so it arrives
 * with the ordinary load. For one you were invited to it's in the AUTHORITY's
 * repo, which needs a space credential, hence the backend round-trip.
 *
 * A space has no name field, so the name is a DESCRIPTOR record written into
 * it: a `folder`, which already means "a named collection of trackers"
 * (docs/SPACES.md). That record is the deliberate answer, so it wins. A
 * challenge name is the fallback, for a space created for one challenge and
 * never given a descriptor; otherwise a group that runs a league would
 * silently rename itself after the league.
 */
export async function loadSpaceLabel(oauthClient, space) {
  const out = await readAcrossMembers(oauthClient, space, [
    TRACKER_COLLECTIONS.challenge,
    TRACKER_COLLECTIONS.folder,
  ])
  const records = out?.records || []
  const folder = records.find((r) => r.collection === TRACKER_COLLECTIONS.folder && r.value?.name)
  if (folder) return folder.value.name
  const challenge = records.find((r) => r.collection === TRACKER_COLLECTIONS.challenge && r.value?.name)
  return challenge?.value?.name || null
}

// ---- membership (a memberspace you are the authority of) ----

export async function listMembers(agent, space) {
  const out = []
  let cursor
  do {
    const res = await agent.com.atproto.memberspace.listMembers({ space, limit: 100, cursor })
    for (const m of res?.data?.members || []) out.push({ did: m.did, read: !!m.read, write: !!m.write })
    cursor = res?.data?.cursor
  } while (cursor)
  return out
}

/** Add members or change their access, in one commit. Each entry's `read` and `write` are replaced together. */
export async function putMembers(agent, space, members) {
  const list = (members || []).filter((m) => m?.did).map((m) => ({ did: m.did, read: m.read !== false, write: m.write !== false }))
  if (!list.length) return
  await agent.com.atproto.memberspace.putMembers({ space, members: list })
}

/** Add one member or change their access. */
export async function putMember(agent, space, did, { read = true, write = true } = {}) {
  await putMembers(agent, space, [{ did, read, write }])
}

/**
 * Remove a member.
 *
 * This closes the door going forward: the authority stops minting credentials
 * for them and drops them from the writer set. It does NOT retract data they
 * already synced, and it cannot: the records were handed to their app in the
 * clear. Say so in the UI.
 */
export async function removeMember(agent, space, did) {
  await agent.com.atproto.memberspace.removeMembers({ space, dids: [did] })
}

/**
 * The member list a memberspace publishes into the authority's repo
 * (`publishMembers`), read like any other record in the space, so a member who
 * isn't the authority can see who is in it. Only the authority's copy counts.
 * Resolves [{ did, read, write }], or null when the read failed.
 */
export async function readPublishedMembers(oauthClient, space) {
  const p = parseSpaceUri(space)
  if (!p) return null
  const out = await readAcrossMembers(oauthClient, p.spaceUri, [PUBLISHED.member], { dids: [p.authority] })
  return (out?.records || [])
    .filter((r) => r.did === p.authority && r.collection === PUBLISHED.member && r.rkey?.startsWith('did:'))
    .map((r) => ({ did: r.rkey, read: r.value?.read !== false, write: r.value?.write !== false }))
}

// ---- records (the caller's own repo in a space) ----

export async function putSpaceRecord(agent, space, did, collection, rkey, record) {
  const res = await agent.com.atproto.space.putRecord({ space, repo: did, collection, rkey, record })
  return res?.data || null
}

export async function deleteSpaceRecord(agent, space, did, collection, rkey) {
  await agent.com.atproto.space.deleteRecord({ space, repo: did, collection, rkey })
}

export async function getSpaceRecord(agent, space, did, collection, rkey) {
  const res = await agent.com.atproto.space.getRecord({ space, repo: did, collection, rkey })
  return res?.data || null
}

/**
 * One collection from one repo in a space, as { uri, cid, rkey, value } — the
 * same shape loadTrackersOfKind returns for the public repo, so callers can
 * treat the two interchangeably.
 */
export async function listSpaceRecords(agent, space, did, collection) {
  const out = []
  let cursor
  do {
    const res = await agent.com.atproto.space.listRecords({ space, repo: did, collection, limit: 100, cursor })
    for (const r of res?.data?.records || []) {
      out.push({
        uri: buildSpaceRecordUri(space, did, r.collection || collection, r.rkey),
        cid: r.cid,
        rkey: r.rkey,
        did,
        space,
        collection: r.collection || collection,
        value: r.value ?? null,
      })
    }
    cursor = res?.data?.cursor
  } while (cursor)
  return out
}

// ---- reads across members ----

/**
 * Every member's records for the given collections in a space.
 *
 * Runs in the backend, which holds the key the space credential is bound to
 * (each request carries an HTTP message signature made with it). Returns { records, members, partial, failures }; `partial` is true when a
 * member's host couldn't be read, and the caller must surface that rather than
 * present a short list as the whole group.
 */
export async function readAcrossMembers(oauthClient, space, collections, opts = {}) {
  if (!oauthClient?.readSpace) throw new Error('Space reads are not available')
  return oauthClient.readSpace(space, collections, opts)
}

/** Convenience: is this URI a space this account is the authority for? */
export function isOwnSpace(spaceUri, did) {
  return parseSpaceUri(spaceUri)?.authority === did
}

// ---- loading the app's own data out of a space ----
//
// These mirror trackerService's public-repo loaders exactly (same object shape,
// same sort), so the store can concatenate the two and every downstream screen
// stays oblivious to where a tracker actually lives.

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
      return rows.map((r) => ({ substrate, uri: r.uri, cid: r.cid, rkey: r.rkey, space, value: r.value }))
    }),
  )
  return lists.flat()
}

/** The user's entries in one space, grouped by tracker URI (space-form). Throws on a failed read. */
export async function loadSpaceEntriesByTracker(agent, did, space) {
  const rows = await listSpaceRecords(agent, space, did, TRACKER_COLLECTIONS.entry)
  const byTracker = {}
  for (const r of rows) {
    const t = r.value?.tracker
    if (!t) continue
    ;(byTracker[t] ||= []).push({ uri: r.uri, cid: r.cid, rkey: r.rkey, space, value: r.value })
  }
  for (const t of Object.keys(byTracker)) byTracker[t].sort(byEntryTime)
  return byTracker
}

/** The user's folders in one space. Throws on a failed read. */
export async function loadSpaceFolders(agent, did, space) {
  const rows = await listSpaceRecords(agent, space, did, TRACKER_COLLECTIONS.folder)
  return rows.map((r) => ({ uri: r.uri, cid: r.cid, rkey: r.rkey, space, value: r.value }))
}

/** One simple collection out of the user's own repo in a space. Throws on a failed read. */
async function loadOwnSpaceCollection(agent, did, space, collection) {
  const rows = await listSpaceRecords(agent, space, did, collection)
  return rows.map((r) => ({ uri: r.uri, cid: r.cid, rkey: r.rkey, space, value: r.value }))
}

/**
 * Everything the app needs out of one space in one pass. Never throws.
 *
 * A failed read degrades to empty, so a space that's gone, or a PDS that
 * dropped support mid-session, can't take the public-repo load down with it.
 * But empty is not the same as absent: every collection whose read failed is
 * named in `failed` (NSIDs), so the caller can keep what it already holds for
 * it and never read a blip as "this record was deleted".
 */
export async function loadSpaceBundle(agent, did, space) {
  const failed = []
  const read = (collection, p, empty) =>
    p.catch(() => {
      failed.push(collection)
      return empty
    })
  const [trackers, entriesByTracker, folders, challenges, participations] = await Promise.all([
    loadSpaceTrackers(agent, did, space, {
      onError: (substrate) => {
        failed.push(TRACKER_COLLECTIONS[substrate])
        return []
      },
    }).catch(() => {
      failed.push(...TRACKER_SUBSTRATES.map((s) => TRACKER_COLLECTIONS[s]))
      return []
    }),
    read(TRACKER_COLLECTIONS.entry, loadSpaceEntriesByTracker(agent, did, space), {}),
    read(TRACKER_COLLECTIONS.folder, loadSpaceFolders(agent, did, space), []),
    read(TRACKER_COLLECTIONS.challenge, loadOwnSpaceCollection(agent, did, space, TRACKER_COLLECTIONS.challenge), []),
    read(TRACKER_COLLECTIONS.challengeParticipant, loadOwnSpaceCollection(agent, did, space, TRACKER_COLLECTIONS.challengeParticipant), []),
  ])
  return { space, trackers, entriesByTracker, folders, challenges, participations, failed: [...new Set(failed)] }
}

/**
 * A group challenge's whole field: every member's participant record, the
 * trackers they bound, and their entries.
 *
 * This is the private leaderboard's data source. It exists because permissioned
 * repos never reach the firehose, so the Supabase AppView that powers public
 * leaderboards has nothing to index — the standings have to be assembled from
 * the member repos directly, which is what the backend credential path does.
 */
export async function loadSpaceChallengeField(oauthClient, space, substrate) {
  const trackerCollection = TRACKER_COLLECTIONS[substrate]
  const collections = [
    TRACKER_COLLECTIONS.challengeParticipant,
    TRACKER_COLLECTIONS.entry,
    ...(trackerCollection ? [trackerCollection] : []),
  ]
  const out = await readAcrossMembers(oauthClient, space, collections)
  const records = out?.records || []

  const participants = records.filter((r) => r.collection === TRACKER_COLLECTIONS.challengeParticipant)
  const trackers = records.filter((r) => r.collection === trackerCollection)
  const entriesByTracker = {}
  for (const r of records) {
    if (r.collection !== TRACKER_COLLECTIONS.entry) continue
    const t = r.value?.tracker
    if (!t) continue
    ;(entriesByTracker[t] ||= []).push(r)
  }
  for (const t of Object.keys(entriesByTracker)) entriesByTracker[t].sort(byEntryTime)

  return { participants, trackers, entriesByTracker, partial: !!out?.partial, members: out?.members || [] }
}

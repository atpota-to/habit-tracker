// atproto Spaces state: which permissioned spaces this account can reach, the
// groups it is in (both kinds: the ones this app made, and Open Social groups
// on a group host), and their members.
//
// Deliberately NOT part of trackerStore. Spaces are a capability that most PDSes
// don't have yet, so every surface has to be able to ask "can I even?" and fall
// back to the public network. Keeping that question in its own store means the
// tracker store never has to care: it takes a `space` argument or it doesn't.
//
// This store is one-directional: it reads spaceService and nothing from
// trackerStore, so trackerStore can import it without a cycle.
//
// Where the groups come from (design §6.3, docs/SPACES.md):
//   - your own PDS's listings, one per space type (listSpaces with its
//     `spaceType`: personal with `did` = you, then the two group types). A PDS
//     lists a space you are the authority of, and one you have written
//     anything into, for good. These decide which spaces the tracker store
//     reads your own records from (`allSpaceUris`), so a group host that
//     doesn't answer can never drop your own records from the store;
//   - the group host (getActorGroups, getGroup), only once you've asked the
//     app to look your groups up on this device (`lookUpHostedGroups`) or your
//     PDS already lists a group of theirs: the host's name, handle, site, who
//     may add the app, whether it's added and who can read it.
//
// The group row (one shape for both kinds, `groups` and `useGroup`):
//   { uri, kind: 'own' | 'hosted', authority, skey,
//     mine,        own: you made it; hosted: false
//     joined,      own: mine, or your PDS lists it; hosted: you hold data in it
//     name,        labelsBySpace, or the host's displayName || handle
//     // hosted only:
//     did, handle, url, host, canAdd, added, stuck, private, open, access,
//     memberCount, deactivated, vouched, known (the host has answered for
//     it), hostRefused (the host's refusal for it, as unknown-host) }

import { useSyncExternalStore } from 'react'
import * as spaces from '../services/spaceService.js'
import { CLOSED_SPACE_CODES, REFUSAL_CODES, SPACE_TYPES } from '../constants/spaces.js'
import { normalizeCapabilities } from '../../oauth-client-backend.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { groupKindOf, hostedSpaceUri, parseSpaceUri } from '../utils/spaceUri.js'
import { runGroupSteps } from '../utils/spacesCreate.js'
import { addAppRefusedWords, spaceGate } from '../utils/spacesView.js'
import { generateTid } from '../utils/tid.js'
import { pushToast } from './toastStore.js'
import { getSync } from './syncStore.js'

const CACHE_PREFIX = 'tracker-spaces-'
const LOOKUP_PREFIX = 'tracker-hosted-lookup-'
// A name that wasn't found is asked for again, but not on every render.
const LABEL_RETRY_MS = 60 * 1000

let agent = null
let did = null
let oauthClient = null
let loadedFor = null
// Bumped on reset (sign-out), so a probe or listing still in flight for the
// previous account can't land in the next one's state.
let gen = 0

// What your own PDS listed, per type (cached): the source of `allSpaceUris`.
let listed = { personal: [], group: [], hostedGroup: [] }
// The group host's word on each group, by its DID (cached).
let hostedByDid = {}
// Hosted spaces whose add didn't finish (createSpace said it exists, the
// group doesn't list it), this session and cached.
let stuck = new Set()
// Group pages opened from a link that aren't in your list: what reading them
// found (useGroup's confirm, invitee and refused states).
let visits = {}
// Group links you said to open this session (the confirm is asked once).
const confirmed = new Set()
const labelTried = new Map() // uri -> when a name was last looked for and not found
const labelInflight = new Set()
// Spaces a write of yours named (noteSpaceWrite), by when: a listing that
// was already on its way keeps them, since it may predate the write.
const writtenAt = new Map() // uri -> ms
// The group DIDs whose host answered for them this session (refreshHosted,
// a group's own read): what it said of them is this session's word, not
// the cache's.
const hostedNow = new Set()
// A read of a space to see whether a write into it would reach the group
// (confirmSpace), by URI, while it is out.
const confirming = new Map()

const NO_CAPS = { spaces: false, spaceTypes: { personal: false, group: false, hostedGroup: false }, spacesEnv: false, spacesRefused: false, groups: false, spacesWildcard: false, groupHosts: [] }

let state = {
  // 'idle' | 'checking' | 'ready' | 'unsupported'
  status: 'idle',
  supported: false,
  // why not supported (services/spaceService.js#probeSupport): 'env-off' |
  // 'not-granted' | 'refused' | 'pds' | 'scope' | null (unknown: offline,
  // or a transient error)
  reason: null,
  // What this session's sign-in covers (oauth-client-backend.js
  // #normalizeCapabilities): spaceTypes, groups, spacesWildcard, …
  capabilities: NO_CAPS,
  personal: null, // the account's own private space URI, once created
  groups: [], // group rows (see above), both kinds
  membersBySpace: {}, // uri -> [{ did, joined, owner?, handle?, name?, roles? }]
  membersStateBySpace: {}, // uri -> 'loading' | 'ready' | 'error'
  // uri -> true when the last read of who is in it came back in part (a
  // member's server didn't answer, or the owner's list of who has joined
  // couldn't be read): `membersBySpace` then holds who was found, and
  // someone may be missing. Absent when that read was whole, or none was.
  membersPartialBySpace: {},
  labelsBySpace: {}, // uri -> the group's human name (found names only)
  // uri -> the code the last read of that space was refused with
  // (constants/spaces.js#REFUSAL_CODES); a read that came back clears it.
  refusedBySpace: {},
  // uri -> how the reads of that space went THIS session: 'open' (one came
  // back) or the last refusal's code. Unlike refusedBySpace (which a cold
  // launch takes from the cache), nothing here is older than the session: a
  // space not read yet has no entry.
  spaceReads: {},
  // The listing of your own groups (the group and hosted group listings of
  // your own PDS): 'idle' (not asked, or spaces don't work here), 'loading',
  // 'ready' (both came back whole this session; it stays ready when a later
  // one fails, the list then keeps what that one listed), 'error'. An empty
  // list of groups reads as none only when 'ready'.
  ownListing: 'idle',
  // The group host read: 'off' (not available to this session), 'idle' (not
  // asked for on this device), 'loading', 'ready', 'error'; `truncated`
  // when the host listed more groups than were read.
  hosted: { status: 'off', truncated: false },
  // This device looks your groups up on the group host for this account.
  lookup: false,
  // Visits to group links not in your list (see `visits`), for re-renders.
  visits: {},
  // Bumped when your own records in a space were deleted here, so the
  // tracker store reads that space again (deleteMyData).
  dataEpoch: 0,
  // uri -> when (ms) your own records in that space were deleted here this
  // session (deleteMyData's clear came back): the tracker store drops what
  // it still holds or has queued for that space (interface item 3).
  cleared: {},
  // uri -> when (ms) a clear of your own records there went out, while it is
  // out (deleteMyData): the tracker store sends nothing into that space
  // meanwhile, and deletes again what a put it had in flight wrote.
  clearing: {},
  // uri -> true for each group link you said to open this session (useGroup's
  // confirm, or a record's link in a group: confirmSpaceLink).
  opened: {},
  busy: false,
  error: null,
  // The HTTP status of the last failed probe or listing, when it had one: a
  // 401/403 there is a refusal (a lapsed session, a grant the host turned
  // down), which signing out and back in can fix.
  errorStatus: null,
}

const listeners = new Set()
const snapshot = () => state
function set(patch) {
  state = { ...state, ...patch }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

/** Subscribe to space-state changes (used by trackerStore to fold spaces in). */
export function subscribeSpaces(l) {
  return subscribe(l)
}

export function getSpaceState() {
  return state
}
export function useSpaces() {
  return useSyncExternalStore(subscribe, snapshot, snapshot)
}

// Every read through the backend says how it went (spaceService
// #readAcrossMembers): a refusal is kept per space, a read that came back
// clears it.
spaces.onSpaceRead((space, code) => noteSpaceRead(space, code))

/**
 * What the last read of a space found: its refusal's code, or null for a
 * read that came back. Hooks may call it too; every read through
 * spaceService#readAcrossMembers already does.
 */
export function noteSpaceRead(space, code = null) {
  if (!space || !did) return
  const read = code || 'open'
  const cur = state.refusedBySpace[space] || null
  const same = cur === (code || null)
  if (same && state.spaceReads[space] === read) return
  const patch = state.spaceReads[space] === read ? {} : { spaceReads: { ...state.spaceReads, [space]: read } }
  if (!same) {
    const next = { ...state.refusedBySpace }
    if (code) next[space] = code
    else delete next[space]
    patch.refusedBySpace = next
  }
  set(patch)
  if (!same) writeCache()
}

// ---- the cache ----

// A tiny cache so a cold paint knows whether to render the Spaces surfaces at
// all, and which spaces to read your own records from, before the probe
// round-trips.
function readCache(d) {
  try {
    return JSON.parse(localStorage.getItem(CACHE_PREFIX + d) || 'null')
  } catch {
    return null
  }
}
function writeCache() {
  if (!did) return
  try {
    localStorage.setItem(
      CACHE_PREFIX + did,
      JSON.stringify({ v: 2, supported: state.supported, personal: state.personal, listed, hostedByDid, stuck: [...stuck], labelsBySpace: state.labelsBySpace, refusedBySpace: cachedRefusals() }),
    )
  } catch {}
}
// The last refusal of each space you hold records in (the cache's copy of
// refusedBySpace): a cold launch knows a group was closed to you before any
// read this session (isSpaceClosed).
function cachedRefusals() {
  const keep = new Set(allSpaceUris())
  return Object.fromEntries(Object.entries(state.refusedBySpace).filter(([uri, code]) => keep.has(uri) && REFUSAL_CODES.includes(code)))
}
function refusalsFromCache(c) {
  const raw = c?.refusedBySpace && typeof c.refusedBySpace === 'object' ? c.refusedBySpace : {}
  return Object.fromEntries(Object.entries(raw).filter(([uri, code]) => typeof uri === 'string' && groupKindOf(uri) && REFUSAL_CODES.includes(code)))
}
function readLookup(d) {
  try {
    return localStorage.getItem(LOOKUP_PREFIX + d) === 'on'
  } catch {
    return false
  }
}
function writeLookup(d, on) {
  try {
    if (on) localStorage.setItem(LOOKUP_PREFIX + d, 'on')
    else localStorage.removeItem(LOOKUP_PREFIX + d)
  } catch {}
}

// An older cache (v1) kept `groups: [{ uri, authority, skey, mine }]`, all of
// the app-made type.
function listedFromCache(c) {
  if (c?.v === 2 && c.listed && typeof c.listed === 'object') {
    return {
      personal: Array.isArray(c.listed.personal) ? c.listed.personal : [],
      group: Array.isArray(c.listed.group) ? c.listed.group : [],
      hostedGroup: Array.isArray(c.listed.hostedGroup) ? c.listed.hostedGroup : [],
    }
  }
  const group = (Array.isArray(c?.groups) ? c.groups : []).map((g) => g?.uri).filter((u) => groupKindOf(u) === 'own')
  return { personal: c?.personal ? [c.personal] : [], group, hostedGroup: [] }
}

// ---- the rows ----

const uniq = (list) => [...new Set(list.filter(Boolean))]

function ownRow(uri) {
  const p = parseSpaceUri(uri)
  return { uri, kind: 'own', authority: p.authority, skey: p.skey, mine: p.authority === did, joined: true, name: state.labelsBySpace[uri] || '' }
}

// A hosted group's row, from your listing (`joined`) and the host's word.
function hostedRow(uri, joined) {
  const p = parseSpaceUri(uri)
  const h = hostedByDid[p.authority] || null
  return {
    uri,
    kind: 'hosted',
    authority: p.authority,
    skey: p.skey,
    mine: false,
    joined,
    name: h?.name || state.labelsBySpace[uri] || h?.handle || '',
    did: p.authority,
    handle: h?.handle || null,
    url: h?.url || null,
    host: h?.host || null,
    canAdd: !!h?.canAdd,
    added: !!h?.added,
    stuck: stuck.has(uri) && !h?.added,
    private: !!h?.private,
    open: !!h?.open,
    access: h?.access || null,
    memberCount: h?.memberCount ?? null,
    deactivated: !!h?.deactivated,
    vouched: h ? (h.vouched ?? null) : null,
    known: !!h && h.detail === 'ready',
    // The host's refusal for it (unknown-host: it isn't on a host this app knows).
    hostRefused: h?.refused || null,
  }
}

function buildGroups() {
  const own = uniq(listed.group).filter((u) => groupKindOf(u) === 'own').map(ownRow)
  const held = uniq(listed.hostedGroup).filter((u) => groupKindOf(u) === 'hosted')
  const heldSet = new Set(held)
  const hosted = held.map((u) => hostedRow(u, true))
  // Groups the host lists for you where you hold nothing yet (added or not).
  for (const h of Object.values(hostedByDid)) {
    const uri = hostedSpaceUri(h?.did)
    if (!uri || heldSet.has(uri) || !h.listed) continue
    hosted.push(hostedRow(uri, false))
  }
  return [...own, ...hosted]
}

function setGroups(patch = {}) {
  set({ ...patch, groups: buildGroups() })
}

/** Every space URI the app currently knows to read your own records from (personal first). Never depends on the group host. */
export function allSpaceUris() {
  return uniq([state.personal, ...listed.group.filter((u) => groupKindOf(u) === 'own'), ...listed.hostedGroup.filter((u) => groupKindOf(u) === 'hosted')])
}

/**
 * Does this session's sign-in cover this space type? Unknown (no account
 * here yet, a backend that names no types, or one that couldn't read the
 * granted scope: `scopeUnknown`): yes, and the PDS says. The tracker
 * store's drain asks before this store has the session, at boot, and must
 * not hold a write for a grant it simply hasn't read yet.
 */
export function spaceTypeCovered(type) {
  if (!did || state.status === 'idle') return true
  if (state.capabilities?.scopeUnknown === true) return true
  const t = state.capabilities?.spaceTypes
  if (!t) return true
  if (type === SPACE_TYPES.personal) return t.personal !== false
  if (type === SPACE_TYPES.group) return t.group !== false
  if (type === SPACE_TYPES.hostedGroup) return t.hostedGroup === true
  return false
}

/**
 * The group row for a space URI: one in your list, else one you opened from
 * a link (useGroup's invitee and not-yet-listed states), with what the group
 * host said of it; null for anything else.
 */
export function groupRowFor(uri, s = state) {
  const listedRow = (s.groups || []).find((g) => g.uri === uri)
  if (listedRow) return listedRow
  const v = visits[uri]
  if (!v || (v.status !== 'invitee' && v.status !== 'ready')) return null
  const kind = groupKindOf(uri)
  if (kind === 'own') return { ...ownRow(uri), joined: false }
  if (kind === 'hosted') return hostedRow(uri, false)
  return null
}

// The refusals that close a group to you (constants/spaces.js#CLOSED_SPACE_CODES).
const CLOSED_CODES = CLOSED_SPACE_CODES

// Why a group is closed to you, as useGroup words it (hooks/useGroups.js):
// the last read's refusal (this session's, else the one this device cached),
// else the group host's refusal of it; a hosted group whose host no longer
// lists you is 'not-member', one whose host lists you but refused the read
// 'closed-to-members', one switched off 'deactivated'. A read this session
// that came back open clears a cached refusal (noteSpaceRead), and outweighs
// what the cache last had from the host, though not what the host said this
// session.
function closedCodeOf(uri, s = state) {
  const kind = groupKindOf(uri)
  if (!kind) return null
  let code = s.refusedBySpace?.[uri] || null
  if (kind === 'hosted') {
    const groupDid = parseSpaceUri(uri)?.authority
    const h = hostedNow.has(groupDid) || s.spaceReads?.[uri] !== 'open' ? hostedByDid[groupDid] || null : null
    if (h) {
      code = code || h.refused || null
      if (!code && h.vouched === false) code = 'not-member'
      if (code === 'not-member' && h.vouched === true) code = 'closed-to-members'
      if (h.deactivated) code = 'deactivated'
    }
  }
  return code && CLOSED_CODES.has(code) ? code : null
}

/**
 * Is a group closed to you? The refusal's code ('not-member',
 * 'closed-to-members', 'deleted', 'deactivated', 'unknown-host',
 * 'app-refused', 'version') when a read this session, or the last one this
 * device cached, said so, or the group host's last answer did (it no longer
 * lists you, it is switched off, it doesn't know the group); else null.
 * The tracker store writes nothing new into such a group.
 */
export function isSpaceClosed(uri) {
  return closedCodeOf(uri, state)
}

/** isSpaceClosed as a yes or no (the older name). */
export function isGroupClosed(uri) {
  return !!isSpaceClosed(uri)
}

/**
 * What a record of yours in this space carries as `held` (interface items 1
 * and 4): the code isSpaceClosed gives (a read this session, the refusal
 * this device cached, the group host's word), so a cold launch marks a
 * closed group's records at once, as writes there are refused at once; or
 * 'scope' / 'unsupported' when this session's read of it was refused for the
 * sign-in or the host (those are never taken from the cache: a new sign-in
 * may well cover it); null for a space that isn't closed. A read this
 * session that comes back open clears it. (The tracker store adds the
 * capability codes itself.)
 */
export function spaceHeldCode(uri) {
  const closed = closedCodeOf(uri, state)
  if (closed) return closed
  const read = state.spaceReads[uri]
  return read === 'scope' || read === 'unsupported' ? read : null
}

/**
 * What a write into this space would meet now, for the tracker store's
 * drain: 'open' (your private space, a group you made, or one whose read
 * came back this session), 'closed' (isSpaceClosed), 'held' (this
 * session's read was refused for the sign-in or the host) or 'unread' (a
 * group someone else runs that nothing has read yet this session: a write
 * waits until one does, see confirmSpace).
 */
export function spaceWriteState(uri) {
  if (isSpaceClosed(uri)) return 'closed'
  const kind = groupKindOf(uri)
  if (!kind) return 'open'
  if (kind === 'own' && !!did && parseSpaceUri(uri)?.authority === did) return 'open'
  const read = state.spaceReads[uri]
  if (read === 'open') return 'open'
  if (read === 'scope' || read === 'unsupported') return 'held'
  return 'unread'
}

/**
 * Read a group space once (one small read through the backend, of your own
 * records there) so this session knows whether a write into it would reach
 * the group: spaceReads and refusedBySpace take the answer. Single-flight
 * per space. Resolves 'open', the refusal's code, or null when nothing
 * answered (offline, a server error: ask again later).
 */
export function confirmSpace(uri) {
  if (!groupKindOf(uri) || !agent || !did || typeof oauthClient?.readSpace !== 'function') return Promise.resolve(null)
  if (confirming.has(uri)) return confirming.get(uri)
  const g = gen
  const me = did
  const client = oauthClient
  const p = (async () => {
    if (!(await sessionAnswered()) || g !== gen) return null
    try {
      await spaces.readAcrossMembers(client, uri, [TRACKER_COLLECTIONS.folder], { dids: [me] })
      if (g !== gen) return null
      // readAcrossMembers notes it already; said again so no answer is ever
      // left unnoted (a drain waiting on it would ask again and again).
      noteSpaceRead(uri, null)
      return 'open'
    } catch (e) {
      if (g !== gen || e?.code !== 'SpaceRefused') return null
      const code = e.refused || 'not-member'
      // A refusal this build doesn't know (a newer backend) says neither open
      // nor closed: no answer, so the write waits and it is asked again
      // later (the drain's growing wait), never at once.
      if (!REFUSAL_CODES.includes(code)) return null
      noteSpaceRead(uri, code)
      return code
    }
  })().finally(() => {
    if (confirming.get(uri) === p) confirming.delete(uri)
  })
  confirming.set(uri, p)
  return p
}

// After a listing: read each group someone else runs that you hold records
// in and nothing has read yet this session (closed by the cache's last
// refusal included: it may have opened again, and its records carry the
// code only once this session says so), two at a time, so a closed one is
// known before anything is written into it.
const CONFIRM_CONCURRENCY = 2
const othersGroup = (u) => !!groupKindOf(u) && !(groupKindOf(u) === 'own' && parseSpaceUri(u)?.authority === did)
function confirmListedGroups() {
  // Not a type this sign-in doesn't cover: the read would be refused for it.
  const queue = allSpaceUris().filter((u) => othersGroup(u) && state.spaceReads[u] === undefined && spaceTypeCovered(parseSpaceUri(u)?.type))
  if (!queue.length) return
  const run = async () => {
    while (queue.length) await confirmSpace(queue.shift())
  }
  for (let i = 0; i < Math.min(CONFIRM_CONCURRENCY, queue.length); i++) run().catch(() => {})
}

/**
 * The groups you can put data in, for New challenge's Who step, New
 * tracker's Which space and Settings: one this app made that you made or
 * joined, or a group host's that has added this app and keeps it private;
 * never one that is closed to you (isSpaceClosed), or one your sign-in
 * doesn't cover. A listed group nothing has read yet this session is
 * offered: a write into it waits until a read says it is open
 * (spaceWriteState 'unread').
 */
export function writableGroups(s = state) {
  if (!s.supported) return []
  return (s.groups || []).filter((g) => {
    if (!g || closedCodeOf(g.uri, s)) return false
    if (g.kind === 'own') return (g.mine || g.joined) && spaceTypeCovered(SPACE_TYPES.group)
    if (g.kind === 'hosted') return g.added && g.private && !g.deactivated && g.vouched !== false && spaceTypeCovered(SPACE_TYPES.hostedGroup)
    return false
  })
}

/**
 * What, beyond its own row, keeps the group at `uri` out of writableGroups,
 * for groups.js#newTrackerGroupWords and #newTrackerGroupCode: `gate`
 * (spacesView#spaceGate's answer for this account, off where private spaces
 * don't work here) and `covered` (whether this sign-in covers its space
 * type, spaceTypeCovered). The tracker store's refusal, the join sheet and
 * More's Duplicate all ask it, so the three say the same.
 */
export function groupOfferWhy(uri, s = state) {
  return { gate: spaceGate(s), covered: spaceTypeCovered(parseSpaceUri(uri)?.type) }
}

/** writableGroups as a hook. */
export function useWritableGroups() {
  const s = useSpaces()
  return writableGroups(s)
}

// ---- lifecycle ----

function capabilitiesOf(client) {
  return client?.capabilities && typeof client.capabilities === 'object' ? normalizeCapabilities(client.capabilities) : NO_CAPS
}
function hostedStatus() {
  if (!state.supported || !state.capabilities.groups || typeof oauthClient?.groupHost !== 'function') return 'off'
  return state.hosted.status === 'off' ? 'idle' : state.hosted.status
}

// ---- waiting on the session's word (boot) ----
// A device signed in before paints before the backend has said the session
// still stands (hooks/useAuth.js#signInEarly; trackerStore#holdLoadsUntil
// passes its hold on here). Until it answers nothing is asked of the
// account's PDS, the backend's space reads or a group host: the cache
// paints, then the probe and the listings go (true) or nothing does
// (false: the session is over, and useAuth resets this store).
let _hold = null
export function holdSpacesUntil(answered) {
  const hold = Promise.resolve(answered).then(
    (ok) => ok !== false,
    () => false,
  )
  _hold = hold
  hold.then(() => {
    if (_hold === hold) _hold = null
  })
}
// Resolves true once the session stands (at once without a hold).
function sessionAnswered() {
  return _hold ? _hold : Promise.resolve(true)
}

export async function initSpaces(client, didArg) {
  if (!client?.agent || !didArg) return
  oauthClient = client
  agent = client.agent
  did = didArg
  if (loadedFor === did) return
  loadedFor = did

  const cached = readCache(did)
  const lookup = readLookup(did)
  if (cached) {
    listed = listedFromCache(cached)
    hostedByDid = cached.hostedByDid && typeof cached.hostedByDid === 'object' ? cached.hostedByDid : {}
    stuck = new Set(Array.isArray(cached.stuck) ? cached.stuck : [])
    set({
      supported: !!cached.supported,
      capabilities: capabilitiesOf(client),
      personal: cached.personal || null,
      labelsBySpace: cached.labelsBySpace && typeof cached.labelsBySpace === 'object' ? Object.fromEntries(Object.entries(cached.labelsBySpace).filter(([, v]) => typeof v === 'string' && v)) : {},
      refusedBySpace: refusalsFromCache(cached),
      lookup,
      status: cached.supported ? 'ready' : 'unsupported',
    })
    setGroups()
  } else {
    set({ status: 'checking', capabilities: capabilitiesOf(client), lookup })
  }
  await refreshSpaces()
}

// Sign-out: forget the account. Anything still in flight for it is dropped
// when it lands (see `gen`). `forgetCache: true` also deletes this device's
// cache of the account's spaces: their URIs, the group host's word on its
// groups, and group names read from inside them.
export function resetSpaces({ forgetCache = false } = {}) {
  if (forgetCache && did) {
    try {
      localStorage.removeItem(CACHE_PREFIX + did)
    } catch {}
  }
  const was = did
  gen++
  loadedFor = null
  agent = null
  did = null
  oauthClient = null
  listed = { personal: [], group: [], hostedGroup: [] }
  hostedByDid = {}
  stuck = new Set()
  visits = {}
  confirmed.clear()
  labelTried.clear()
  labelInflight.clear()
  writtenAt.clear()
  hostedNow.clear()
  confirming.clear()
  membersInflight.clear()
  spaces.resetSupportCache(was)
  set({
    status: 'idle',
    supported: false,
    reason: null,
    capabilities: NO_CAPS,
    personal: null,
    groups: [],
    membersBySpace: {},
    membersStateBySpace: {},
    membersPartialBySpace: {},
    labelsBySpace: {},
    refusedBySpace: {},
    spaceReads: {},
    ownListing: 'idle',
    hosted: { status: 'off', truncated: false },
    lookup: false,
    visits: {},
    cleared: {},
    clearing: {},
    opened: {},
    busy: false,
    error: null,
    errorStatus: null,
  })
}

// The three listings: the type key, its NSID, and the authority filter its
// grant needs (the personal grant's authority is you; a group's is any).
const LISTINGS = [
  ['personal', SPACE_TYPES.personal, true],
  ['group', SPACE_TYPES.group, false],
  ['hostedGroup', SPACE_TYPES.hostedGroup, false],
]

/**
 * Re-probe support and re-list the account's spaces (three filtered
 * listings, never an unfiltered one). Resolves to what it found:
 * `{ answered, listed }`. `answered` is false when the probe got no answer
 * (offline, a server error, a refusal), which is not a "no"; `listed` is
 * true only when the groups you made were listed afresh, so a caller can
 * tell "it isn't there" from "couldn't look" (New group after a failed
 * create). A listing that fails keeps that type's previous spaces rather
 * than blanking them. Then, in the background, the group host is read when
 * this device looks groups up there (see refreshHosted).
 */
export async function refreshSpaces({ force = false } = {}) {
  if (!agent || !did) return { answered: false, listed: false }
  const g = gen
  if (!(await sessionAnswered()) || g !== gen) return { answered: false, listed: false }
  const me = did
  const startedAt = Date.now()
  // Whether your own groups were listed whole this session (ownListing):
  // once they were, a later refresh doesn't take it back.
  const wasReady = state.ownListing === 'ready'
  set({ capabilities: capabilitiesOf(oauthClient), ...(wasReady ? {} : { ownListing: 'loading' }) })
  const probe = await spaces.probeSupport(oauthClient, { force, did: me })
  if (g !== gen) return { answered: false, listed: false }
  if (!probe.supported) {
    const errorStatus = probe.error?.status ?? null
    // No answer (offline, a 5xx, an expired session) isn't a "no". If spaces
    // were known to work, keep saying so: flipping to unsupported here would
    // make the next load drop every space record from the store and the
    // snapshot until a later probe happened to succeed.
    if (probe.reason == null && state.supported) {
      set({ error: probe.error?.message || null, errorStatus, ownListing: wasReady || state.ownListing === 'ready' ? 'ready' : 'error' })
      return { answered: false, listed: false }
    }
    // A definite no has nothing to list; no answer is a listing that failed.
    set({ status: 'unsupported', supported: false, reason: probe.reason, error: probe.reason == null ? probe.error?.message || null : null, errorStatus: probe.reason == null ? errorStatus : null, hosted: { status: 'off', truncated: false }, ownListing: probe.reason != null ? 'idle' : 'error' })
    writeCache()
    return { answered: probe.reason != null, listed: false }
  }

  const results = await Promise.all(
    LISTINGS.map(async ([key, spaceType, byMe]) => {
      // A type the sign-in doesn't cover would be refused: there is nothing
      // this sign-in can list, which says nothing about what is there, so
      // the spaces last listed for it stay (your records in them are out of
      // reach for now, not gone; the tracker store marks them held).
      if (!spaceTypeCovered(spaceType)) return { key, ok: true, uncovered: true }
      try {
        return { key, ok: true, uris: await spaces.listSpaces(agent, { spaceType, did: byMe ? me : null }) }
      } catch (error) {
        return { key, ok: false, error }
      }
    }),
  )
  if (g !== gen) return { answered: false, listed: false }
  let failure = null
  const ok = {}
  for (const r of results) {
    ok[r.key] = r.ok
    if (!r.ok) {
      failure = failure || r.error
      continue
    }
    if (r.uncovered) continue
    const type = LISTINGS.find(([k]) => k === r.key)[1]
    // A listing only names spaces of its own type; the personal one is yours.
    const fresh = r.uris.filter((u) => parseSpaceUri(u)?.type === type && (r.key !== 'personal' || parseSpaceUri(u).authority === me))
    // A space a write named while this listing was out may not be in it yet.
    const since = listed[r.key].filter((u) => (writtenAt.get(u) || 0) >= startedAt)
    listed[r.key] = uniq([...fresh, ...since])
  }
  const personal = ok.personal ? listed.personal.find((u) => parseSpaceUri(u)?.skey === 'self') || null : state.personal
  // Your own groups are the two group listings; the personal one isn't a group.
  // Ready as it is now, not as it was when this refresh began: another one
  // may have listed them whole meanwhile.
  const whole = !!ok.group && !!ok.hostedGroup
  set({ status: 'ready', supported: true, reason: null, personal, error: failure?.message || null, errorStatus: failure?.status ?? null, ownListing: whole || wasReady || state.ownListing === 'ready' ? 'ready' : 'error' })
  setGroups({ hosted: { ...state.hosted, status: hostedStatus() } })
  writeCache()
  refreshHosted().catch(() => {})
  confirmListedGroups()
  return { answered: true, listed: !!ok.group }
}

// ---- the group host (Open Social groups) ----

let hostedInflight = null

/**
 * Read the groups you're in from the group host, when this device looks them
 * up there (or your PDS already lists a group of theirs: you've used one
 * before). Keeps what it had when the host doesn't answer. Resolves the new
 * `hosted` state.
 */
export function refreshHosted({ force = false } = {}) {
  if (!agent || !did) return Promise.resolve(state.hosted)
  const status = hostedStatus()
  if (status === 'off') {
    if (state.hosted.status !== 'off') set({ hosted: { status: 'off', truncated: false } })
    return Promise.resolve(state.hosted)
  }
  const heldDids = uniq(listed.hostedGroup.map((u) => parseSpaceUri(u)?.authority))
  if (!state.lookup && !heldDids.length) {
    if (state.hosted.status !== 'idle') set({ hosted: { status: 'idle', truncated: false } })
    return Promise.resolve(state.hosted)
  }
  if (hostedInflight && !force) return hostedInflight
  const g = gen
  set({ hosted: { ...state.hosted, status: 'loading' } })
  const p = (async () => {
    try {
      if (!(await sessionAnswered()) || g !== gen) return state.hosted
      // Lookup off: only the groups you hold data in, never "which groups am I in".
      const { rows, truncated, partial } = await spaces.loadHostedGroups(oauthClient, { also: heldDids, all: state.lookup })
      if (g !== gen) return state.hosted
      const next = {}
      const members = { ...state.membersBySpace }
      const memberStates = { ...state.membersStateBySpace }
      let partials = state.membersPartialBySpace
      const labels = { ...state.labelsBySpace }
      for (const r of rows) {
        if (!r?.did) continue
        // A group whose detail didn't read keeps what was known of it.
        const prev = hostedByDid[r.did]
        const { roster, ...part } = r
        // `listed`: the host lists you in it (or you said to open it).
        const listedNow = part.listed || (!state.lookup && !!prev?.listed && heldDids.includes(r.did))
        next[r.did] = r.detail === 'ready' || !prev ? keepNames({ ...part, listed: listedNow }, prev) : { ...prev, listed: listedNow, detail: r.detail, refused: r.refused || null }
        if (r.added) stuck.delete(r.uri)
        if (r.detail === 'ready') hostedNow.add(r.did)
        if (r.detail === 'ready') {
          members[r.uri] = roster
          memberStates[r.uri] = 'ready'
          partials = partialMembers(r.uri, false, partials)
          if (part.name) labels[r.uri] = part.name
        }
      }
      // What the host didn't say this time isn't an answer: a host that
      // didn't answer, or groups past the read's cap, keep what was known,
      // and so does a group link you opened.
      for (const [d, prev] of Object.entries(hostedByDid)) {
        if (next[d]) continue
        if (partial || truncated || confirmed.has(hostedSpaceUri(d))) next[d] = prev
      }
      hostedByDid = next
      setGroups({ hosted: { status: 'ready', truncated }, membersBySpace: members, membersStateBySpace: memberStates, membersPartialBySpace: partials, labelsBySpace: labels })
      writeCache()
    } catch {
      if (g === gen) set({ hosted: { ...state.hosted, status: 'error' } })
    }
    return state.hosted
  })().finally(() => {
    if (hostedInflight === p) hostedInflight = null
  })
  hostedInflight = p
  return p
}

// One group's fresh word from its host (spaceService#loadHostedGroup) into
// the store: its row's hosted part, its roster and its name. `listed` (the
// host lists you in it) is kept as it was, or set when the host vouches for
// you.
// A group host's answer that leaves the name or handle out (a switched-off
// group is answered with `deactivated` alone) keeps the last ones known, so
// its row still names it, and the cache keeps them for a launch while the
// host is held up or down.
function keepNames(part, prev) {
  if (!prev) return part
  return { ...part, name: part.name || prev.name || '', handle: part.handle || prev.handle || null, url: part.url || prev.url || null }
}

function mergeHostedView(groupDid, r) {
  const { roster, ...part } = r
  const uri = hostedSpaceUri(groupDid)
  const prev = hostedByDid[groupDid]
  hostedNow.add(groupDid)
  hostedByDid = { ...hostedByDid, [groupDid]: keepNames({ ...part, listed: !!prev?.listed || part.vouched === true }, prev) }
  if (part.added) stuck.delete(uri)
  setGroups({
    membersBySpace: { ...state.membersBySpace, [uri]: roster },
    membersStateBySpace: { ...state.membersStateBySpace, [uri]: 'ready' },
    membersPartialBySpace: partialMembers(uri, false),
    labelsBySpace: part.name ? { ...state.labelsBySpace, [uri]: part.name } : state.labelsBySpace,
  })
  writeCache()
  return part
}

/**
 * Read one group on a group host again (its page was opened): whether this
 * app is added, who can read it, who is in it. Asked only where the host
 * may be asked (the lookup is on, you hold data in it, or you said to open
 * its link). Keeps what was known when the host doesn't answer. Resolves
 * its hosted part, or null.
 */
export async function refreshHostedGroup(uri) {
  if (groupKindOf(uri) !== 'hosted' || !agent || !did || hostedStatus() === 'off') return null
  if (!state.lookup && !listed.hostedGroup.includes(uri) && !confirmed.has(uri)) return null
  const g = gen
  const groupDid = parseSpaceUri(uri).authority
  try {
    if (!(await sessionAnswered()) || g !== gen) return null
    const r = await spaces.loadHostedGroup(oauthClient, groupDid)
    if (g !== gen || !r?.did) return null
    return mergeHostedView(groupDid, r)
  } catch {
    return null
  }
}

/**
 * Look your groups up on the group host, from now on, for this account on
 * this device, and do it now. Telling the host who you are is the reason it
 * is asked for (SPACE_COPY.hostedLookUp says so beside the action).
 */
export function lookUpHostedGroups() {
  return setHostedLookup(true)
}

/** Turn the group host lookup on or off (per device). Off forgets what the host said of groups you hold nothing in. */
export async function setHostedLookup(on) {
  if (!did) return state.hosted
  writeLookup(did, !!on)
  if (!on) {
    const held = new Set(listed.hostedGroup.map((u) => parseSpaceUri(u)?.authority))
    hostedByDid = Object.fromEntries(Object.entries(hostedByDid).filter(([d]) => held.has(d)))
    setGroups({ lookup: false })
    writeCache()
    return refreshHosted()
  }
  set({ lookup: true })
  return refreshHosted({ force: true })
}

/**
 * Add this app to an Open Social group (you hold the group's space.create
 * action). NET. Resolves `{ ok, uri?, stuck?, refused? }`: `stuck` when the
 * host says the space exists but the group doesn't list it (half made, or
 * an admin removed it on the group's site), which nothing here can fix;
 * `refused` the host's other no ('forbidden': you may not add it after all,
 * the row's canAdd turns off; 'deactivated': the group is switched off;
 * 'unknown-host'), each said in a toast.
 */
export async function addAppToGroup(groupDid) {
  if (!agent || !did || !groupDid) return { ok: false }
  if (getSync().online === false) {
    pushToast(addAppRefusedWords('offline'), 'error')
    return { ok: false, offline: true }
  }
  const g = gen
  const uri = hostedSpaceUri(groupDid)
  try {
    await spaces.addAppToGroup(oauthClient, groupDid)
    if (g !== gen) return { ok: false }
    stuck.delete(uri)
    const prev = hostedByDid[groupDid] || { did: groupDid, uri, listed: true }
    hostedByDid = { ...hostedByDid, [groupDid]: { ...prev, added: true, private: true, open: false, access: { readableBy: ['member'], writableBy: null, credentialScopes: null } } }
    setGroups()
    writeCache()
    // The host's own word on it, in the background.
    spaces
      .loadHostedGroup(oauthClient, groupDid)
      .then((r) => {
        if (g !== gen || !r?.did) return
        mergeHostedView(groupDid, r)
      })
      .catch(() => {})
    return { ok: true, uri }
  } catch (e) {
    if (g !== gen) return { ok: false }
    const refused = e?.code === 'GroupRefused' ? e.refused || null : null
    if (refused === 'stuck') {
      stuck.add(uri)
      setGroups()
      writeCache()
      return { ok: false, stuck: true }
    }
    // The host's no, as the row shows it: you may not add it after all, or
    // the group is switched off. Neither is fixed by trying again.
    const prev = hostedByDid[groupDid]
    if (refused === 'forbidden' && prev) {
      hostedByDid = { ...hostedByDid, [groupDid]: { ...prev, canAdd: false } }
      setGroups()
      writeCache()
      pushToast(addAppRefusedWords('forbidden'), 'error')
      return { ok: false, refused }
    }
    if (refused === 'deactivated' && prev) {
      hostedByDid = { ...hostedByDid, [groupDid]: { ...prev, deactivated: true } }
      setGroups()
      writeCache()
      pushToast(addAppRefusedWords('deactivated'), 'error')
      return { ok: false, refused }
    }
    pushToast(addAppRefusedWords(refused || 'error'), 'error')
    return { ok: false, refused, error: e }
  }
}

// ---- the personal space ----

/**
 * The account's private space, created on first use. Returns its URI, or null
 * when spaces aren't available (the caller should stay on the public network).
 */
export async function ensurePersonalSpace() {
  if (!agent || !did || !state.supported) return null
  if (state.personal) return state.personal
  const g = gen
  set({ busy: true })
  try {
    const uri = await spaces.ensurePersonalSpace(agent, did)
    if (g !== gen) return null
    listed.personal = uniq([...listed.personal, uri])
    set({ personal: uri, busy: false })
    writeCache()
    return uri
  } catch (e) {
    set({ busy: false, error: e.message })
    pushToast('Couldn’t create your private space.', 'error')
    return null
  }
}

// ---- writing into a space you weren't listed in ----

/**
 * The tracker store tells this store each space it queues a write into: your
 * PDS lists a space once you've written there, so the space joins
 * `allSpaceUris` now (the tracker store reads your records from it) rather
 * than after the next listing.
 */
export function noteSpaceWrite(space) {
  if (!did || !space) return
  const kind = groupKindOf(space)
  const key = kind === 'own' ? 'group' : kind === 'hosted' ? 'hostedGroup' : null
  if (!key) return
  writtenAt.set(space, Date.now())
  if (listed[key].includes(space)) return
  listed[key] = [...listed[key], space]
  const { [space]: _visit, ...rest } = visits
  visits = rest
  setGroups({ visits })
  writeCache()
}

// ---- group spaces you made ----

/**
 * Make a group, step by step, saying where it stopped (utils/spacesCreate.js
 * #runGroupSteps, in the order space → name → people): `{ uri, failed: null |
 * 'space' | 'name' | 'members', pending, named, error }`. Pass an earlier
 * result as `resume` to carry on with the steps that are left (the same
 * draft: its name, its people). You are never added (the space is yours).
 *
 * It never toasts (the caller says what happened, and a "Couldn't create"
 * toast over a group that exists would be wrong), and a space that was made
 * is put in the list at once, finished or not, so it can be opened. Its
 * name is cached once written.
 */
export async function createGroupSteps({ name, description, members = [] } = {}, resume = null) {
  if (!agent || !did || !state.supported) return { uri: resume?.uri || null, failed: 'space', pending: resume?.pending || [], named: !!resume?.named, error: null, unsupported: true }
  const g = gen
  const me = did
  const a = agent
  set({ busy: true })
  const r = await runGroupSteps({ owner: me, members, name }, resume, {
    createSpace: () => spaces.createGroupSpace(a, me, { skey: generateTid() }),
    writeName: (uri) => spaces.writeSpaceDescriptor(a, me, uri, { name, description }),
    putMember: (uri, m) => spaces.putMember(a, uri, m, { me }),
  })
  if (g !== gen) return { ...r, stale: true }
  if (r.uri && groupKindOf(r.uri) === 'own') listed.group = uniq([r.uri, ...listed.group])
  const labels = r.uri && r.named && name ? { ...state.labelsBySpace, [r.uri]: String(name).trim() } : state.labelsBySpace
  const members2 = r.uri ? { ...state.membersBySpace, [r.uri]: groupMembersAfter(me, members, r.pending) } : state.membersBySpace
  set({ labelsBySpace: labels, membersBySpace: members2, membersPartialBySpace: r.uri ? partialMembers(r.uri, false) : state.membersPartialBySpace, busy: false, error: r.error ? r.error.message || null : null })
  setGroups()
  writeCache()
  return r
}

// Who a group you just made holds: you, then each person added (none has
// joined yet).
function groupMembersAfter(me, picked, pending) {
  const left = new Set(pending || [])
  const out = [{ did: me, joined: true, owner: true }]
  for (const d of uniq(picked || [])) if (d !== me && !left.has(d)) out.push({ did: d, joined: false, owner: false })
  return out
}

/**
 * Name a group of yours that has no name (its descriptor record was never
 * written: a create that stopped part way). True once it's written; a
 * failure toasts, as the other membership writers do.
 */
export async function nameGroup(space, { name, description } = {}) {
  const clean = String(name || '').trim()
  if (!agent || !did || !space || !clean) return false
  if (!isMine(space)) return false
  const g = gen
  try {
    await spaces.writeSpaceDescriptor(agent, did, space, { name: clean, description })
    if (g !== gen) return false
    setGroups({ labelsBySpace: { ...state.labelsBySpace, [space]: clean } })
    writeCache()
    return true
  } catch (e) {
    pushToast('Couldn’t name the group.', 'error')
    return false
  }
}

const isMine = (space) => groupKindOf(space) === 'own' && parseSpaceUri(space)?.authority === did

/**
 * A group's name: an app-made group's from its owner's descriptor record
 * (one backend read), a group host's from the host (the lookup's read, never
 * a call of its own). Cached once found; a miss (no name yet, or a read that
 * failed) is asked again after a minute, never cached as "no name".
 */
export async function loadSpaceLabel(space) {
  if (!space || !oauthClient) return null
  if (state.labelsBySpace[space]) return state.labelsBySpace[space]
  const kind = groupKindOf(space)
  if (kind === 'hosted') {
    const h = hostedByDid[parseSpaceUri(space)?.authority]
    return h?.name || null
  }
  if (kind !== 'own') return null
  if (labelInflight.has(space)) return null
  if (Date.now() - (labelTried.get(space) || 0) < LABEL_RETRY_MS) return null
  labelInflight.add(space)
  const g = gen
  try {
    if (!(await sessionAnswered()) || g !== gen) return null
    const name = await spaces.loadSpaceLabel(oauthClient, space)
    if (g !== gen) return null
    if (name) {
      labelTried.delete(space)
      setGroups({ labelsBySpace: { ...state.labelsBySpace, [space]: name } })
      writeCache()
    } else labelTried.set(space, Date.now())
    return name || null
  } catch {
    if (g === gen) labelTried.set(space, Date.now())
    return null
  } finally {
    labelInflight.delete(space)
  }
}

// membersPartialBySpace with one group's entry set (a read in part) or gone.
function partialMembers(space, partial, from = state.membersPartialBySpace) {
  const { [space]: _was, ...rest } = from || {}
  return partial ? { ...rest, [space]: true } : rest
}

// The members reads out now (space -> promise): a group's page asks from
// several places as it opens (its rows, the page, Friends' strip), and one
// read answers them all.
const membersInflight = new Map()
/**
 * Who is in a group, into `membersBySpace`: an app-made group's authority
 * first, then its members (services/spaceService.js#loadGroupMembers: the
 * owner sees who was added and hasn't joined; anyone else only who joined);
 * a group host's roster. A failed read keeps what was known
 * (`membersStateBySpace` says 'error'), never an empty list. A read that
 * came back in part (`partial`: a member's server didn't answer, or the
 * owner's list of who has joined couldn't be read) is 'ready' with
 * `membersPartialBySpace[space]` true: who was found, and someone may be
 * missing.
 */
export function loadMembers(space) {
  if (!agent || !space) return Promise.resolve(state.membersBySpace[space] || [])
  const kind = groupKindOf(space)
  if (!kind) return Promise.resolve([])
  if (membersInflight.has(space)) return membersInflight.get(space)
  const p = readMembers(space, kind).finally(() => {
    if (membersInflight.get(space) === p) membersInflight.delete(space)
  })
  membersInflight.set(space, p)
  return p
}
async function readMembers(space, kind) {
  const g = gen
  set({ membersStateBySpace: { ...state.membersStateBySpace, [space]: 'loading' } })
  try {
    if (!(await sessionAnswered()) || g !== gen) throw new Error('Signed out')
    let members
    let partial = false
    if (kind === 'own') {
      const read = await spaces.loadGroupMembers(oauthClient, space, { me: did })
      members = read.members
      partial = !!read.partial
    } else {
      // A group host is asked only when this device looks groups up there,
      // or you hold data in it (the lookup's own rule).
      const groupDid = parseSpaceUri(space)?.authority
      if (!state.lookup && !listed.hostedGroup.includes(space) && !confirmed.has(space)) throw new Error('Not looked up')
      members = await spaces.loadHostedRoster(oauthClient, groupDid)
    }
    if (g !== gen) return []
    set({ membersBySpace: { ...state.membersBySpace, [space]: members }, membersStateBySpace: { ...state.membersStateBySpace, [space]: 'ready' }, membersPartialBySpace: partialMembers(space, partial) })
    return members
  } catch {
    if (g !== gen) return []
    set({ membersStateBySpace: { ...state.membersStateBySpace, [space]: 'error' } })
    return state.membersBySpace[space] || []
  }
}

/** Add someone to a group you made (read and write). NET; it tells them nothing. */
export async function addMember(space, memberDid) {
  if (!agent || !space || !memberDid) return false
  if (!isMine(space)) {
    pushToast('Only the person who made this group can add people.', 'error')
    return false
  }
  try {
    await spaces.putMember(agent, space, memberDid, { me: did })
    const cur = state.membersBySpace[space] || [{ did, joined: true, owner: true }]
    const next = cur.some((m) => m.did === memberDid) ? cur : [...cur, { did: memberDid, joined: false, owner: false }]
    set({ membersBySpace: { ...state.membersBySpace, [space]: next } })
    return true
  } catch (e) {
    pushToast('Couldn’t add them. Try again.', 'error')
    return false
  }
}

/** Take someone out of a group you made. NET. */
export async function removeMember(space, memberDid) {
  if (!agent || !space || !memberDid) return false
  if (!isMine(space) || memberDid === did) return false
  try {
    await spaces.removeMember(agent, space, memberDid, { me: did })
    set({
      membersBySpace: {
        ...state.membersBySpace,
        [space]: (state.membersBySpace[space] || []).filter((m) => m.did !== memberDid),
      },
    })
    return true
  } catch (e) {
    pushToast('Couldn’t take them out. Try again.', 'error')
    return false
  }
}

/**
 * Delete a group you made. Its members' repos for it stop being readable
 * (nobody can get a credential), and registered syncers are told to drop
 * their copies. Records someone else's app already read are beyond anyone's
 * reach: say so at the call site.
 */
export async function deleteGroup(space) {
  if (!agent || !space || !isMine(space)) return false
  set({ busy: true })
  try {
    await spaces.deleteSpace(agent, space)
    listed.group = listed.group.filter((u) => u !== space)
    const { [space]: _drop, ...members } = state.membersBySpace
    setGroups({ membersBySpace: members, membersPartialBySpace: partialMembers(space, false), busy: false })
    writeCache()
    return true
  } catch (e) {
    set({ busy: false, error: e.message })
    pushToast('Couldn’t delete the group.', 'error')
    return false
  }
}

/**
 * Delete everything of yours in a group that's no longer open to you (your
 * own repo there: com.atproto.space.clearRecords). NET. The caller says how
 * much goes first, from the tracker store's own records there. While the
 * clear is out, `clearing[space]` says since when (the tracker store holds
 * its writes into the space, and undoes a put that may land after the
 * clear). Once the clear comes back, `cleared[space]` says when (interface
 * item 3: the tracker store drops what it holds and has queued for that
 * space, so no queued write puts a deleted record back) and the space is
 * read again (`dataEpoch`), in the same set. Your PDS still lists the group
 * afterwards (it lists a space you've written to for good).
 */
export async function deleteMyData(space) {
  if (!agent || !did || !space || !groupKindOf(space)) return false
  if (getSync().online === false) {
    pushToast('Deleting it needs a connection.', 'error')
    return false
  }
  const g = gen
  // While the clear is out (`clearing`), nothing new goes into the space.
  const notClearing = () => {
    const { [space]: _gone, ...rest } = state.clearing
    return rest
  }
  set({ clearing: { ...state.clearing, [space]: Date.now() } })
  try {
    await spaces.clearMySpaceRecords(agent, space, did)
    if (g !== gen) return false
    set({ cleared: { ...state.cleared, [space]: Date.now() }, clearing: notClearing(), dataEpoch: state.dataEpoch + 1 })
    return true
  } catch {
    if (g === gen) {
      set({ clearing: notClearing() })
      pushToast('Couldn’t delete it. Try again.', 'error')
    }
    return false
  }
}

// ---- joining a group someone added you to ----

/**
 * Join an app-made group you were added to: a write of your own into it (the
 * membership record), so your PDS lists the group from now on. NET, not
 * queued (as New group and Add people are): offline it refuses. Resolves
 * `{ ok }`.
 */
export async function joinGroup(space) {
  if (!agent || !did || groupKindOf(space) !== 'own') return { ok: false }
  if (getSync().online === false) {
    pushToast('Joining needs a connection.', 'error')
    return { ok: false, offline: true }
  }
  const g = gen
  try {
    const collection = TRACKER_COLLECTIONS.membership
    await spaces.putSpaceRecord(agent, space, did, collection, 'self', { $type: collection, createdAt: new Date().toISOString() })
    if (g !== gen) return { ok: false }
    noteSpaceWrite(space)
    return { ok: true }
  } catch (e) {
    if (g === gen) pushToast('Couldn’t join the group. Try again.', 'error')
    return { ok: false, error: e }
  }
}

// ---- a group link that isn't one of yours ----

/** Has the person said to open this group link this session (useGroup's confirm)? */
export function groupConfirmed(uri) {
  return confirmed.has(uri)
}

/**
 * May a record in this space be read now (a tracker, an entry or a challenge
 * opened from a link)? Reading a group tells whoever runs it who you are, so
 * a group that isn't one of yours asks first, as its page does (useGroup's
 * 'confirm', SPACE_COPY.openUnknown):
 *   'open'     read it: not a group (a private space is read, or not, by
 *              its own rule), one you made, one your PDS lists or the group
 *              host lists you in, or one you said to open this session
 *   'confirm'  a group that is none of those: nothing is read until the
 *              person says to (confirmSpaceLink)
 *   'wait'     this store doesn't know the account's groups yet (before the
 *              first listing, or its cache, lands): ask again when it does
 *              (whenSpacesKnown)
 */
export function spaceLinkState(uri, s = state) {
  const kind = groupKindOf(uri)
  if (!kind) return 'open'
  if (!did || (s.status !== 'ready' && s.status !== 'unsupported')) return 'wait'
  if (kind === 'own' && parseSpaceUri(uri)?.authority === did) return 'open'
  if (confirmed.has(uri) || allSpaceUris().includes(uri)) return 'open'
  return (s.groups || []).some((g) => g.uri === uri) ? 'open' : 'confirm'
}

/**
 * The person said to open a record's link in this group (spaceLinkState's
 * 'confirm'): reads of it go ahead this session, and its page won't ask
 * again. Reads nothing itself.
 */
export function confirmSpaceLink(uri) {
  if (!groupKindOf(uri) || !did || confirmed.has(uri)) return
  confirmed.add(uri)
  set({ opened: { ...state.opened, [uri]: true } })
}

/**
 * Resolves once this store knows the account's groups (spaceLinkState
 * isn't 'wait'), or after `ms` whatever it knows: true when it does.
 */
export function whenSpacesKnown(ms = 10000) {
  const known = () => !!did && (state.status === 'ready' || state.status === 'unsupported')
  if (known()) return Promise.resolve(true)
  return new Promise((resolve) => {
    let stop = () => {}
    const timer = setTimeout(() => {
      stop()
      resolve(known())
    }, ms)
    stop = subscribe(() => {
      if (!known()) return
      clearTimeout(timer)
      stop()
      resolve(true)
    })
  })
}

/**
 * Open a group link that isn't in your list, once the person said to
 * (opening it tells whoever runs the group who you are). An app-made group:
 * its name is read through the backend; if that works, you can read it and
 * haven't joined (useGroup's 'invitee'). A group on a group host: the host's
 * word on it, as a row. Resolves the visit `{ status: 'loading' | 'invitee'
 * | 'ready' | 'refused' | 'error', refused? }`.
 */
export async function openGroup(uri) {
  const kind = groupKindOf(uri)
  if (!kind || !agent || !did) return null
  confirmed.add(uri)
  if (!state.opened[uri]) state = { ...state, opened: { ...state.opened, [uri]: true } }
  const g = gen
  const visit = (v) => {
    visits = { ...visits, [uri]: v }
    set({ visits })
    return v
  }
  visit({ status: 'loading' })
  if (kind === 'own') {
    try {
      const name = await spaces.loadSpaceLabel(oauthClient, uri)
      if (g !== gen) return null
      if (name) setGroups({ labelsBySpace: { ...state.labelsBySpace, [uri]: name } })
      return visit({ status: isMine(uri) ? 'ready' : 'invitee' })
    } catch (e) {
      if (g !== gen) return null
      return visit(e?.code === 'SpaceRefused' ? { status: 'refused', refused: e.refused || 'not-member' } : { status: 'error' })
    }
  }
  if (!state.capabilities.groups || typeof oauthClient?.groupHost !== 'function') return visit({ status: 'refused', refused: 'unsupported' })
  try {
    const groupDid = parseSpaceUri(uri).authority
    const r = await spaces.loadHostedGroup(oauthClient, groupDid)
    if (g !== gen) return null
    const part = mergeHostedView(groupDid, r)
    return visit(part.deactivated ? { status: 'refused', refused: 'deactivated' } : part.vouched === false ? { status: 'refused', refused: 'not-member' } : { status: 'ready' })
  } catch (e) {
    if (g !== gen) return null
    return visit(e?.code === 'GroupRefused' ? { status: 'refused', refused: e.refused || 'unknown-host' } : { status: 'error' })
  }
}

/** What opening a group link found, or undefined (not opened). */
export function visitOf(uri) {
  return visits[uri]
}

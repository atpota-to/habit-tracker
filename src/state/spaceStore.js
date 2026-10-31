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
import { APP_NAME } from '../constants/app.js'
import { GONE_REFUSALS, SPACE_TYPES } from '../constants/spaces.js'
import { normalizeCapabilities } from '../../oauth-client-backend.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { groupKindOf, hostedSpaceUri, parseSpaceUri } from '../utils/spaceUri.js'
import { runGroupSteps } from '../utils/spacesCreate.js'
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
  labelsBySpace: {}, // uri -> the group's human name (found names only)
  // uri -> the code the last read of that space was refused with
  // (constants/spaces.js#REFUSAL_CODES); a read that came back clears it.
  refusedBySpace: {},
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
  const cur = state.refusedBySpace[space] || null
  if (cur === (code || null)) return
  const next = { ...state.refusedBySpace }
  if (code) next[space] = code
  else delete next[space]
  set({ refusedBySpace: next })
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
      JSON.stringify({ v: 2, supported: state.supported, personal: state.personal, listed, hostedByDid, stuck: [...stuck], labelsBySpace: state.labelsBySpace }),
    )
  } catch {}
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
    name: h?.name || state.labelsBySpace[uri] || '',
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
 * here yet, or a backend that names no types): yes, and the PDS says. The
 * tracker store's drain asks before this store has the session, at boot,
 * and must not hold a write for a grant it simply hasn't read yet.
 */
export function spaceTypeCovered(type) {
  if (!did || state.status === 'idle') return true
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

/**
 * Is a group closed to you (its last read was refused as not a member,
 * deleted or switched off, or its group host's last answer said you aren't
 * a member or it is switched off)? The tracker store refuses new writes
 * into it.
 */
export function isGroupClosed(uri) {
  if (GONE_REFUSALS.has(state.refusedBySpace[uri])) return true
  if (groupKindOf(uri) !== 'hosted') return false
  const h = hostedByDid[parseSpaceUri(uri)?.authority]
  return !!h && h.detail === 'ready' && (h.vouched === false || !!h.deactivated)
}

/**
 * The groups you can put data in, for New challenge's Who step, New
 * tracker's Which space and Settings: one this app made that you made or
 * joined, or a group host's that has added this app and keeps it private;
 * never one whose last read said it's closed to you, or one your sign-in
 * doesn't cover.
 */
export function writableGroups(s = state) {
  if (!s.supported) return []
  return (s.groups || []).filter((g) => {
    if (!g || GONE_REFUSALS.has(s.refusedBySpace?.[g.uri])) return false
    if (g.kind === 'own') return (g.mine || g.joined) && spaceTypeCovered(SPACE_TYPES.group)
    if (g.kind === 'hosted') return g.added && g.private && !g.deactivated && g.vouched !== false && spaceTypeCovered(SPACE_TYPES.hostedGroup)
    return false
  })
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
    labelsBySpace: {},
    refusedBySpace: {},
    hosted: { status: 'off', truncated: false },
    lookup: false,
    visits: {},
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
  const me = did
  const startedAt = Date.now()
  set({ capabilities: capabilitiesOf(oauthClient) })
  const probe = await spaces.probeSupport(oauthClient, { force, did: me })
  if (g !== gen) return { answered: false, listed: false }
  if (!probe.supported) {
    const errorStatus = probe.error?.status ?? null
    // No answer (offline, a 5xx, an expired session) isn't a "no". If spaces
    // were known to work, keep saying so: flipping to unsupported here would
    // make the next load drop every space record from the store and the
    // snapshot until a later probe happened to succeed.
    if (probe.reason == null && state.supported) {
      set({ error: probe.error?.message || null, errorStatus })
      return { answered: false, listed: false }
    }
    set({ status: 'unsupported', supported: false, reason: probe.reason, error: probe.reason == null ? probe.error?.message || null : null, errorStatus: probe.reason == null ? errorStatus : null, hosted: { status: 'off', truncated: false } })
    writeCache()
    return { answered: probe.reason != null, listed: false }
  }

  const results = await Promise.all(
    LISTINGS.map(async ([key, spaceType, byMe]) => {
      // A type the sign-in doesn't cover is refused: nothing to list.
      if (!spaceTypeCovered(spaceType)) return { key, ok: true, uris: [] }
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
    const type = LISTINGS.find(([k]) => k === r.key)[1]
    // A listing only names spaces of its own type; the personal one is yours.
    const fresh = r.uris.filter((u) => parseSpaceUri(u)?.type === type && (r.key !== 'personal' || parseSpaceUri(u).authority === me))
    // A space a write named while this listing was out may not be in it yet.
    const since = listed[r.key].filter((u) => (writtenAt.get(u) || 0) >= startedAt)
    listed[r.key] = uniq([...fresh, ...since])
  }
  const personal = ok.personal ? listed.personal.find((u) => parseSpaceUri(u)?.skey === 'self') || null : state.personal
  set({ status: 'ready', supported: true, reason: null, personal, error: failure?.message || null, errorStatus: failure?.status ?? null })
  setGroups({ hosted: { ...state.hosted, status: hostedStatus() } })
  writeCache()
  refreshHosted().catch(() => {})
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
      // Lookup off: only the groups you hold data in, never "which groups am I in".
      const { rows, truncated, partial } = await spaces.loadHostedGroups(oauthClient, { also: heldDids, all: state.lookup })
      if (g !== gen) return state.hosted
      const next = {}
      const members = { ...state.membersBySpace }
      const memberStates = { ...state.membersStateBySpace }
      const labels = { ...state.labelsBySpace }
      for (const r of rows) {
        if (!r?.did) continue
        // A group whose detail didn't read keeps what was known of it.
        const prev = hostedByDid[r.did]
        const { roster, ...part } = r
        // `listed`: the host lists you in it (or you said to open it).
        const listedNow = part.listed || (!state.lookup && !!prev?.listed && heldDids.includes(r.did))
        next[r.did] = r.detail === 'ready' || !prev ? { ...part, listed: listedNow } : { ...prev, listed: listedNow, detail: r.detail, refused: r.refused || null }
        if (r.added) stuck.delete(r.uri)
        if (r.detail === 'ready') {
          members[r.uri] = roster
          memberStates[r.uri] = 'ready'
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
      setGroups({ hosted: { status: 'ready', truncated }, membersBySpace: members, membersStateBySpace: memberStates, labelsBySpace: labels })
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
function mergeHostedView(groupDid, r) {
  const { roster, ...part } = r
  const uri = hostedSpaceUri(groupDid)
  const prev = hostedByDid[groupDid]
  hostedByDid = { ...hostedByDid, [groupDid]: { ...part, listed: !!prev?.listed || part.vouched === true } }
  if (part.added) stuck.delete(uri)
  setGroups({
    membersBySpace: { ...state.membersBySpace, [uri]: roster },
    membersStateBySpace: { ...state.membersStateBySpace, [uri]: 'ready' },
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
    pushToast('Adding it needs a connection.', 'error')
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
      pushToast(`An admin of the group can add ${APP_NAME}.`, 'error')
      return { ok: false, refused }
    }
    if (refused === 'deactivated' && prev) {
      hostedByDid = { ...hostedByDid, [groupDid]: { ...prev, deactivated: true } }
      setGroups()
      writeCache()
      pushToast('This group is switched off.', 'error')
      return { ok: false, refused }
    }
    pushToast(refused ? 'Couldn’t add it to the group.' : 'Couldn’t add it to the group. Try again.', 'error')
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
  set({ labelsBySpace: labels, membersBySpace: members2, busy: false, error: r.error ? r.error.message || null : null })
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
 * @deprecated New challenge's own new group: createGroupSteps in one go,
 * resolving the group's URI (made, even part way) or null. The path New
 * group takes, so a half-made group is listed and can be finished from its
 * page; it toasts what didn't finish. Remove once NewChallenge calls
 * createGroupSteps itself.
 */
export async function createGroup(draft = {}) {
  const r = await createGroupSteps(draft)
  if (r.stale || r.unsupported) return null
  if (!r.uri) {
    pushToast('Couldn’t make the group.', 'error')
    return null
  }
  if (r.failed === 'name') pushToast('The group was made, but its name didn’t save. Name it from its page.', 'error')
  else if (r.failed === 'members') pushToast('The group was made, but not everyone was added. Add them from its page.', 'error')
  return r.uri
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

/**
 * Who is in a group, into `membersBySpace`: an app-made group's authority
 * first, then its members (services/spaceService.js#loadGroupMembers: the
 * owner sees who was added and hasn't joined; anyone else only who joined);
 * a group host's roster. A failed read keeps what was known
 * (`membersStateBySpace` says 'error'), never an empty list.
 */
export async function loadMembers(space) {
  if (!agent || !space) return state.membersBySpace[space] || []
  const kind = groupKindOf(space)
  if (!kind) return []
  const g = gen
  set({ membersStateBySpace: { ...state.membersStateBySpace, [space]: 'loading' } })
  try {
    let members
    if (kind === 'own') {
      members = (await spaces.loadGroupMembers(oauthClient, space, { me: did })).members
    } else {
      // A group host is asked only when this device looks groups up there,
      // or you hold data in it (the lookup's own rule).
      const groupDid = parseSpaceUri(space)?.authority
      if (!state.lookup && !listed.hostedGroup.includes(space) && !confirmed.has(space)) throw new Error('Not looked up')
      members = await spaces.loadHostedRoster(oauthClient, groupDid)
    }
    if (g !== gen) return []
    set({ membersBySpace: { ...state.membersBySpace, [space]: members }, membersStateBySpace: { ...state.membersStateBySpace, [space]: 'ready' } })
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
    setGroups({ membersBySpace: members, busy: false })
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
 * much goes first, from the tracker store's own records there; the tracker
 * store reads the space again after (`dataEpoch`). Your PDS still lists the
 * group afterwards (it lists a space you've written to for good).
 */
export async function deleteMyData(space) {
  if (!agent || !did || !space || !groupKindOf(space)) return false
  if (getSync().online === false) {
    pushToast('Deleting it needs a connection.', 'error')
    return false
  }
  try {
    await spaces.clearMySpaceRecords(agent, space, did)
    set({ dataEpoch: state.dataEpoch + 1 })
    return true
  } catch {
    pushToast('Couldn’t delete it. Try again.', 'error')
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

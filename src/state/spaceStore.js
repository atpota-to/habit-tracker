// atproto Spaces state: which permissioned spaces this account can reach, and
// the membership of the ones it owns.
//
// Deliberately NOT part of trackerStore. Spaces are a capability that most PDSes
// don't have yet, so every surface has to be able to ask "can I even?" and fall
// back to the public network. Keeping that question in its own store means the
// tracker store never has to care: it takes a `space` argument or it doesn't.
//
// This store is one-directional — it reads spaceService and nothing from
// trackerStore, so trackerStore can import it without a cycle.

import { useSyncExternalStore } from 'react'
import * as spaces from '../services/spaceService.js'
import { SPACE_TYPES } from '../constants/spaces.js'
import { parseSpaceUri } from '../utils/spaceUri.js'
import { pushToast } from './toastStore.js'

const CACHE_PREFIX = 'tracker-spaces-'

let agent = null
let did = null
let oauthClient = null
let loadedFor = null
// Bumped on reset (sign-out), so a probe or listing still in flight for the
// previous account can't land in the next one's state.
let gen = 0

let state = {
  // 'idle' | 'checking' | 'ready' | 'unsupported'
  status: 'idle',
  supported: false,
  // why not supported: 'backend' (no space: grant) | 'pds' (host doesn't serve
  // spaces) | null (unknown — offline, or a transient error)
  reason: null,
  personal: null, // the account's own private space URI, once created
  groups: [], // [{ uri, authority, skey, mine }]
  membersBySpace: {}, // uri -> [{ did, read, write }]
  labelsBySpace: {}, // uri -> the group's human name, from its descriptor record
  busy: false,
  error: null,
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

// A tiny cache so a cold paint knows whether to render the Spaces surfaces at
// all, before the probe round-trips.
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
      JSON.stringify({ supported: state.supported, personal: state.personal, groups: state.groups, labelsBySpace: state.labelsBySpace }),
    )
  } catch {}
}

/** Every space URI the app currently knows about (personal first). */
export function allSpaceUris() {
  return [state.personal, ...state.groups.map((g) => g.uri)].filter(Boolean)
}

// ---- lifecycle ----

export async function initSpaces(client, didArg) {
  if (!client?.agent || !didArg) return
  oauthClient = client
  agent = client.agent
  did = didArg
  if (loadedFor === did) return
  loadedFor = did

  const cached = readCache(did)
  if (cached) {
    set({
      supported: !!cached.supported,
      personal: cached.personal || null,
      groups: cached.groups || [],
      labelsBySpace: cached.labelsBySpace || {},
      status: cached.supported ? 'ready' : 'unsupported',
    })
  } else {
    set({ status: 'checking' })
  }
  await refreshSpaces()
}

// Sign-out: forget the account. Anything still in flight for it is dropped
// when it lands (see `gen`). `forgetCache: true` also deletes this device's
// cache of the account's spaces: their URIs, and group names read from inside
// them.
export function resetSpaces({ forgetCache = false } = {}) {
  if (forgetCache && did) {
    try {
      localStorage.removeItem(CACHE_PREFIX + did)
    } catch {}
  }
  gen++
  loadedFor = null
  agent = null
  did = null
  oauthClient = null
  spaces.resetSupportCache()
  set({ status: 'idle', supported: false, reason: null, personal: null, groups: [], membersBySpace: {}, labelsBySpace: {}, busy: false, error: null })
}

/** Re-probe support and re-list the account's spaces. */
export async function refreshSpaces({ force = false } = {}) {
  if (!agent || !did) return
  const g = gen
  const probe = await spaces.probeSupport(oauthClient, { force })
  if (g !== gen) return
  if (!probe.supported) {
    // No answer (offline, a 5xx, an expired session) isn't a "no". If spaces
    // were known to work, keep saying so: flipping to unsupported here would
    // make the next load drop every space record from the store and the
    // snapshot until a later probe happened to succeed.
    if (probe.reason == null && state.supported) {
      set({ error: probe.error?.message || null })
      return
    }
    set({ status: 'unsupported', supported: false, reason: probe.reason, error: null })
    writeCache()
    return
  }

  try {
    const uris = await spaces.listSpaces(agent)
    if (g !== gen) return
    let personal = null
    const groups = []
    for (const uri of uris) {
      const p = parseSpaceUri(uri)
      if (!p) continue
      if (p.type === SPACE_TYPES.personal && p.authority === did) personal = uri
      else if (p.type === SPACE_TYPES.group) groups.push({ uri, authority: p.authority, skey: p.skey, mine: p.authority === did })
    }
    set({ status: 'ready', supported: true, reason: null, personal, groups, error: null })
    writeCache()
  } catch (e) {
    if (g !== gen) return
    // Support is real but the listing failed — keep what we had rather than
    // blanking the UI on one bad round-trip.
    set({ status: 'ready', supported: true, error: e.message })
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
    set({ personal: uri, busy: false })
    writeCache()
    return uri
  } catch (e) {
    set({ busy: false, error: e.message })
    pushToast('Couldn’t create your private space.', 'error')
    return null
  }
}

// ---- group spaces ----

/** A new group space under this account, with `members` (DIDs) invited. */
export async function createGroup({ name, description, members = [] } = {}) {
  if (!agent || !did || !state.supported) return null
  const g = gen
  set({ busy: true })
  try {
    const uri = await spaces.createGroupSpace(agent, did, { name, description, members })
    if (g !== gen) return null
    const p = parseSpaceUri(uri)
    set({
      groups: [{ uri, authority: p.authority, skey: p.skey, mine: true }, ...state.groups],
      labelsBySpace: { ...state.labelsBySpace, ...(name ? { [uri]: name } : {}) },
      busy: false,
    })
    writeCache()
    return uri
  } catch (e) {
    set({ busy: false, error: e.message })
    pushToast('Couldn’t create the group space.', 'error')
    return null
  }
}

/**
 * Resolve a group's name from its descriptor record.
 *
 * Cheap and cached: a group you created already has its name locally, and one
 * you joined costs a single backend read the first time its row is rendered.
 * A null result is normal (no descriptor yet) — callers fall back to the skey.
 */
export async function loadSpaceLabel(space) {
  if (!space || !oauthClient || state.labelsBySpace[space] !== undefined) return state.labelsBySpace[space] || null
  // Mark it in flight so concurrent rows don't all fire the same read.
  set({ labelsBySpace: { ...state.labelsBySpace, [space]: null } })
  const g = gen
  try {
    const name = await spaces.loadSpaceLabel(oauthClient, space)
    if (g !== gen) return null
    set({ labelsBySpace: { ...state.labelsBySpace, [space]: name || null } })
    writeCache()
    return name
  } catch {
    return null
  }
}

export async function loadMembers(space) {
  if (!agent || !space) return []
  const g = gen
  try {
    const members = await spaces.listMembers(agent, space)
    if (g !== gen) return []
    set({ membersBySpace: { ...state.membersBySpace, [space]: members } })
    return members
  } catch (e) {
    if (g !== gen) return []
    // listMembers needs read access; a member who isn't the authority may well
    // be refused. An empty list is the honest answer, not an error banner.
    set({ membersBySpace: { ...state.membersBySpace, [space]: [] } })
    return []
  }
}

export async function addMember(space, memberDid, access = { read: true, write: true }) {
  if (!agent || !space || !memberDid) return false
  try {
    await spaces.putMember(agent, space, memberDid, access)
    const cur = state.membersBySpace[space] || []
    const next = cur.some((m) => m.did === memberDid)
      ? cur.map((m) => (m.did === memberDid ? { ...m, ...access } : m))
      : [...cur, { did: memberDid, ...access }]
    set({ membersBySpace: { ...state.membersBySpace, [space]: next } })
    return true
  } catch (e) {
    pushToast(e.message || 'Couldn’t add that member.', 'error')
    return false
  }
}

export async function removeMember(space, memberDid) {
  if (!agent || !space || !memberDid) return false
  try {
    await spaces.removeMember(agent, space, memberDid)
    set({
      membersBySpace: {
        ...state.membersBySpace,
        [space]: (state.membersBySpace[space] || []).filter((m) => m.did !== memberDid),
      },
    })
    return true
  } catch (e) {
    pushToast(e.message || 'Couldn’t remove that member.', 'error')
    return false
  }
}

/**
 * Delete a space. Its members' permissioned repos for it stop being reachable;
 * the authority also notifies registered syncers to drop their copies. Records
 * already synced by someone else's app are beyond anyone's reach — say so at
 * the call site.
 */
export async function deleteGroup(space) {
  if (!agent || !space) return false
  set({ busy: true })
  try {
    await spaces.deleteSpace(agent, space)
    const { [space]: _drop, ...members } = state.membersBySpace
    set({ groups: state.groups.filter((g) => g.uri !== space), membersBySpace: members, busy: false })
    writeCache()
    return true
  } catch (e) {
    set({ busy: false, error: e.message })
    pushToast('Couldn’t delete the space.', 'error')
    return false
  }
}

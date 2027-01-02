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
import { buildSpaceUri, isSpaceUri, parseSpaceUri } from '../utils/spaceUri.js'
import { spaceGrantCovers } from '../utils/privateSettings.js'
import { runGroupSteps } from '../utils/spacesCreate.js'
import { generateTid } from '../utils/tid.js'
import { mayWrite } from './deletionStore.js'
import { pushToast } from './toastStore.js'

const CACHE_PREFIX = 'tracker-spaces-'

let agent = null
let did = null
let oauthClient = null
let loadedFor = null
// Bumped on reset (sign-out), so a probe or listing still in flight for the
// previous account can't land in the next one's state.
let gen = 0
const nameReads = new Map() // space URI → the read of its name under way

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
  membersRead: {}, // uri -> true once its members were read: an empty list alone may be a failed read
  labelsBySpace: {}, // uri -> the group's human name, from its descriptor record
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
  // Not for an account another tab has signed out of or erased: this page is
  // about to go, and may still hear the end of something it asked.
  if (!did || !mayWrite(did)) return
  try {
    localStorage.setItem(
      CACHE_PREFIX + did,
      JSON.stringify({ supported: state.supported, personal: state.personal, groups: state.groups, labelsBySpace: namesIn(state.labelsBySpace) }),
    )
  } catch {}
}
// The groups that have a name: one without may be given one, so it is asked
// again on the next launch.
const namesIn = (labels) => Object.fromEntries(Object.entries(labels || {}).filter(([, name]) => name))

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
      // Not one an earlier build kept in the spaces alpha's form.
      personal: isSpaceUri(cached.personal) ? cached.personal : null,
      groups: (cached.groups || []).filter((x) => isSpaceUri(x?.uri)),
      labelsBySpace: namesIn(cached.labelsBySpace),
      // A "no" is asked about again each time, so until then nothing is known:
      // a page that said one would say it for as long as the answer takes.
      status: cached.supported ? 'ready' : 'checking',
      reason: null,
    })
  } else {
    set({ status: 'checking', reason: null })
  }
  await refreshSpaces()
}

/** Is this the account the store is bound to? */
export const spacesAreOf = (didArg) => !!didArg && didArg === did

/** The spaces this device last knew an account to have, whoever is in: `[{ uri, name }]`. */
export function spacesKnownOf(didArg) {
  const kept = didArg === did ? state : readCache(didArg)
  const uris = [kept?.personal, ...(Array.isArray(kept?.groups) ? kept.groups : []).map((g) => g?.uri)]
  return uris.filter((uri) => parseSpaceUri(uri)).map((uri) => ({ uri, name: kept.labelsBySpace?.[uri] || null }))
}

/** Another account signed out on this device: forget its spaces cache, and what its host serves. */
export function forgetSpacesCacheOf(didArg) {
  if (!didArg || didArg === did) return
  try {
    localStorage.removeItem(CACHE_PREFIX + didArg)
  } catch {}
  spaces.resetSupportCache(didArg)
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
  spaces.resetSupportCache(did)
  gen++
  nameReads.clear()
  loadedFor = null
  agent = null
  did = null
  oauthClient = null
  set({ status: 'idle', supported: false, reason: null, personal: null, groups: [], membersBySpace: {}, membersRead: {}, labelsBySpace: {}, busy: false, error: null, errorStatus: null })
}

/**
 * Re-probe support and re-list the account's spaces. Resolves to what it
 * found: `{ answered, listed }`. `answered` is false when the probe got no
 * answer (offline, a server error, a refusal), which is not a "no";
 * `listed` is true only when the spaces were listed afresh, so a caller can
 * tell "it isn't there" from "couldn't look" (New group after a failed create).
 */
export async function refreshSpaces({ force = false } = {}) {
  if (!agent || !did) return { answered: false, listed: false }
  const g = gen
  // Whether this server offers spaces is in the session's answer, which a
  // launch may still be waiting for: what was cached of it isn't a "no".
  await oauthClient?.settled?.()
  if (g !== gen) return { answered: false, listed: false }
  const probe = await spaces.probeSupport(oauthClient, did, { force })
  if (g !== gen) return { answered: false, listed: false }
  if (!probe.supported) {
    const errorStatus = probe.error?.status ?? null
    // No answer (offline, a 5xx, an expired session) isn't a "no". If spaces
    // were known to work, keep saying so: flipping to unsupported here would
    // make the next load drop every space record from the store and the
    // snapshot until a later probe happened to succeed. A "no" the host gave
    // stands too.
    if (probe.reason == null && (state.supported || state.reason === 'pds')) {
      set({ error: probe.error?.message || null, errorStatus })
      return { answered: false, listed: false }
    }
    set({ status: 'unsupported', supported: false, reason: probe.reason, error: probe.reason == null ? probe.error?.message || null : null, errorStatus: probe.reason == null ? errorStatus : null })
    writeCache()
    return { answered: probe.reason != null, listed: false }
  }

  try {
    const uris = (
      await Promise.all([
        spaces.listSpaces(agent, { type: SPACE_TYPES.personal, authority: did }),
        spaces.listSpaces(agent, { type: SPACE_TYPES.group }),
      ])
    ).flat()
    if (g !== gen) return { answered: false, listed: false }
    let personal = null
    const groups = []
    for (const uri of uris) {
      const p = parseSpaceUri(uri)
      if (!p) continue
      if (p.type === SPACE_TYPES.personal && p.authority === did) personal = uri
      else if (p.type === SPACE_TYPES.group) groups.push({ uri, authority: p.authority, skey: p.skey, mine: p.authority === did })
    }
    set({ status: 'ready', supported: true, reason: null, personal, groups, error: null, errorStatus: null })
    writeCache()
    return { answered: true, listed: true }
  } catch (e) {
    if (g !== gen) return { answered: false, listed: false }
    // Support is real but the listing failed — keep what we had rather than
    // blanking the UI on one bad round-trip.
    set({ status: 'ready', supported: true, error: e.message, errorStatus: e?.status ?? null })
    return { answered: true, listed: false }
  }
}

// ---- the personal space ----

/**
 * May this sign-in write all of `collections` into the personal space (D-50)?
 * The account's server lists in the grant what the space's published type
 * declares, so a collection new to it is allowed some time after it was
 * published, and until then nothing of it is written there. Whether the space
 * has been made yet is another question (`personal`).
 */
export function personalKeeps(...collections) {
  return !!did && state.supported && collections.every((c) => spaceGrantCovers(oauthClient?.grants?.scope, SPACE_TYPES.personal, c, did))
}

/**
 * The account's private space, created on first use. Returns its URI, or null
 * when spaces aren't available (the caller should stay on the public network).
 * `quiet`: nobody asked for it just now, so a failure says nothing.
 */
export async function ensurePersonalSpace({ quiet = false } = {}) {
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
    if (!quiet) pushToast('Couldn’t create your private space.', 'error')
    return null
  }
}

// ---- group spaces ----

/**
 * A new group space under this account, step by step, saying where it stopped
 * (utils/spacesCreate.js#runGroupSteps): `{ uri, failed: null | 'space' |
 * 'members' | 'name', pending, named, error }`. Pass an earlier result as
 * `resume` to carry on with the steps that are left. The screens call it
 * through utils/groupMaking.js, which keeps what was made between presses.
 *
 * It never toasts (the caller says what happened, and a "Couldn't create"
 * toast over a group that exists would be wrong), and a space that was made is
 * put in the list at once, finished or not, so it can be opened. Its name is
 * cached once written.
 */
export async function createGroupSteps({ name, description, members = [] } = {}, resume = null) {
  if (!agent || !did || !state.supported) return { uri: resume?.uri || null, failed: 'space', pending: resume?.pending || [], named: !!resume?.named, error: null, unsupported: true }
  const g = gen
  const me = did
  const a = agent
  set({ busy: true })
  const r = await runGroupSteps({ owner: me, members, name }, resume, {
    createSpace: async () => {
      const skey = generateTid()
      return (await spaces.createSpace(a, SPACE_TYPES.group, { skey })) || buildSpaceUri(me, SPACE_TYPES.group, skey)
    },
    putMember: (uri, m) => spaces.putMember(a, uri, m, { read: true, write: true }),
    writeName: (uri) => spaces.writeSpaceDescriptor(a, me, uri, { name, description }),
  })
  if (g !== gen) return { ...r, stale: true }
  const p = r.uri ? parseSpaceUri(r.uri) : null
  set({
    groups: p && !state.groups.some((x) => x.uri === r.uri) ? [{ uri: r.uri, authority: p.authority, skey: p.skey, mine: true }, ...state.groups] : state.groups,
    labelsBySpace: r.uri && r.named && name ? { ...state.labelsBySpace, [r.uri]: name } : state.labelsBySpace,
    busy: false,
    error: r.error ? r.error.message || null : null,
  })
  writeCache()
  return r
}

/**
 * Name a group of yours that has no name (its descriptor record was never
 * written: a create that stopped part way). True once it's written; a
 * failure toasts, as the other membership writers do.
 */
export async function nameGroup(space, { name, description } = {}) {
  const clean = String(name || '').trim()
  if (!agent || !did || !space || !clean) return false
  const g = gen
  try {
    await spaces.writeSpaceDescriptor(agent, did, space, { name: clean, description })
    if (g !== gen) return false
    set({ labelsBySpace: { ...state.labelsBySpace, [space]: clean } })
    writeCache()
    return true
  } catch (e) {
    pushToast('Couldn’t name the circle.', 'error')
    return false
  }
}

/**
 * Resolve a group's name from its descriptor record.
 *
 * Cheap and cached: a group you created already has its name locally, and one
 * you joined costs a single backend read the first time its row is rendered.
 * A null result is normal (no descriptor yet) — callers fall back to the skey;
 * it stands until the next launch. A read that failed says nothing: the next
 * screen to show the group asks again.
 */
export function loadSpaceLabel(space) {
  if (!space || !oauthClient || state.labelsBySpace[space] !== undefined) return Promise.resolve(state.labelsBySpace[space] || null)
  // Concurrent rows share one read.
  if (nameReads.has(space)) return nameReads.get(space)
  const g = gen
  const p = spaces
    .loadSpaceLabel(oauthClient, space)
    .then((name) => {
      if (g !== gen) return null
      set({ labelsBySpace: { ...state.labelsBySpace, [space]: name || null } })
      writeCache()
      return name
    })
    .catch(() => null)
    .finally(() => {
      if (nameReads.get(space) === p) nameReads.delete(space)
    })
  nameReads.set(space, p)
  return p
}

export async function loadMembers(space) {
  if (!agent || !space) return []
  const g = gen
  const mine = parseSpaceUri(space)?.authority === did
  try {
    // The authority asks its PDS for the list itself. Anyone else reads the
    // copy a memberspace publishes into the authority's repo in the space
    // (`publishMembers`), which is what lets a member see who else is in it.
    const members = mine ? await spaces.listMembers(agent, space) : await spaces.readPublishedMembers(oauthClient, space)
    if (g !== gen) return []
    // `null` is no copy published: nobody's list, not an empty one.
    set({ membersBySpace: { ...state.membersBySpace, [space]: members || [] }, membersRead: { ...state.membersRead, [space]: !!members } })
    return members || []
  } catch (e) {
    if (g !== gen) return []
    // A space made before members were published, or a read the host refused:
    // an empty list is the honest answer, not an error banner; `membersRead`
    // says it was never read, for whoever must know (Delete account names a
    // group whose members it couldn't see).
    set({ membersBySpace: { ...state.membersBySpace, [space]: [] }, membersRead: { ...state.membersRead, [space]: false } })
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

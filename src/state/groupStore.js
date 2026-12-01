// Atmosphere Groups state (docs/GROUPS.md): the groups you're in, the invites
// in your inbox, each group's profile and roster as last read, your own group
// sessions (per person, per group), and the requests to join you sent from
// this device.
//
// Like spaceStore it stands apart from trackerStore: groups need both the
// backend's group grants and a PDS that serves spaces, so every surface asks
// "can I?" first and the rest of the app never has to care. The app's own
// records in a group (trackers, entries, challenges) live in the group's
// tracker space and reach trackerStore the way any space's do.
//
// Reads and writes are NET. A failed read keeps what was there and says so
// (`*State: 'error'`); a failed write toasts its reason, in the host's words
// where it gave a code (utils/atgroups.js#groupErrorWords).

import { useSyncExternalStore } from 'react'
import * as svc from '../services/groupService.js'
import { getSpaceState, subscribeSpaces } from './spaceStore.js'
import { pushToast } from './toastStore.js'
import { groupErrorWords, joinOutcome, memberOf, trackerSpaceOf } from '../utils/atgroups.js'

const CACHE_PREFIX = 'tracker-groups-'
const DID_RE = /^did:[a-z]+:[A-Za-z0-9._:%-]+$/

let client = null
let agent = null
let did = null
let loadedFor = null
let inboxMade = false
// Bumped on reset (sign-out), so a read still in flight for the previous
// account can't land in the next one's state.
let gen = 0

const blank = () => ({
  // 'idle' | 'off' | 'waiting' | 'loading' | 'ready' | 'error'
  status: 'idle',
  // why off: 'backend' (groups off on this server) | 'pds' (no spaces here) | null
  reason: null,
  // false: this sign-in predates groups being on, and lacks their grants
  grant: true,
  mine: [], // group DIDs you're in
  invites: [], // [{ group, uri, message, createdAt, expiresAt }]
  invitesState: 'idle',
  groups: {}, // did -> GroupEntry (below)
  handles: {}, // a handle typed or followed -> its DID
  asked: {}, // did -> when you asked to join, from this device
  host: undefined, // { url, host, domains } | null, once read
})

// GroupEntry: { did, handle, profile: { about, config } | null, profileState,
//   roster: { roles, members, spaces, rules } | null, rosterState
//   ('idle' | 'loading' | 'ready' | 'closed' | 'error'), partial,
//   session: { signedIn, scope } | null, requests: [...] | null, requestsState }
let state = blank()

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
export function useGroupStore() {
  return useSyncExternalStore(subscribe, snapshot, snapshot)
}
export function getGroupState() {
  return state
}

function patchGroup(groupDid, patch) {
  const prev = state.groups[groupDid] || { did: groupDid, handle: null, profile: null, profileState: 'idle', roster: null, rosterState: 'idle', partial: false, session: null, requests: null, requestsState: 'idle' }
  set({ groups: { ...state.groups, [groupDid]: { ...prev, ...patch } } })
}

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
    const groups = {}
    for (const g of state.mine) {
      const e = state.groups[g]
      if (e) groups[g] = { did: g, handle: e.handle || null, profile: e.profile || null, trackerSpace: e.roster ? trackerSpaceOf(e.roster) : e.trackerSpace || null }
    }
    localStorage.setItem(CACHE_PREFIX + did, JSON.stringify({ mine: state.mine, groups, asked: state.asked }))
  } catch {}
}

/** The groups the app knows by DID: yours, and any opened this session. */
export function knownGroupDids() {
  return new Set([...state.mine, ...Object.keys(state.groups)])
}

// ---- lifecycle ----

function spacesSettled() {
  const s = getSpaceState()
  return s.status === 'ready' || s.status === 'unsupported'
}

/** Start once signed in. Waits for the Spaces probe: groups need a PDS that serves spaces. */
export async function initGroups(oauthClient, myDid) {
  if (!oauthClient?.agent || !myDid) return
  client = oauthClient
  agent = oauthClient.agent
  did = myDid
  // The capabilities can arrive after a boot from the cached profile, so a
  // change in them starts again.
  const key = `${did}|${svc.groupsCapable(client)}`
  if (loadedFor === key) return
  loadedFor = key
  if (!svc.groupsCapable(client)) {
    set({ ...blank(), status: 'off', reason: 'backend' })
    return
  }
  const cached = readCache(did)
  if (cached) {
    const groups = {}
    for (const [g, e] of Object.entries(cached.groups || {})) {
      groups[g] = { did: g, handle: e.handle || null, profile: e.profile || null, profileState: e.profile ? 'ready' : 'idle', roster: null, rosterState: 'idle', partial: false, session: null, requests: null, requestsState: 'idle', trackerSpace: e.trackerSpace || null }
    }
    set({ mine: cached.mine || [], groups, asked: cached.asked || {} })
  }
  set({ status: 'waiting', grant: svc.groupGrantHeld(client) })
  const g = gen
  if (!spacesSettled()) {
    await new Promise((resolve) => {
      const off = subscribeSpaces(() => {
        if (spacesSettled()) {
          off()
          resolve()
        }
      })
    })
  }
  if (g !== gen) return
  if (!getSpaceState().supported) {
    set({ status: 'off', reason: 'pds' })
    return
  }
  await refreshGroups()
}

export function resetGroups({ forgetCache = false } = {}) {
  if (forgetCache && did) {
    try {
      localStorage.removeItem(CACHE_PREFIX + did)
    } catch {}
  }
  gen++
  client = null
  agent = null
  did = null
  loadedFor = null
  inboxMade = false
  state = blank()
  listeners.forEach((l) => l())
}

/** Read again: your groups (and their profiles) and your invites. Makes your inbox the first time. */
export async function refreshGroups() {
  if (!client || !did || state.status === 'off') return
  const g = gen
  set({ status: state.mine.length ? 'ready' : 'loading', invitesState: 'loading' })
  if (!inboxMade) {
    // Best effort: without an inbox, invites wait at the group's host (which
    // still admits someone it invited when they ask to join).
    inboxMade = await svc.ensureInbox(agent, did).then(
      () => true,
      () => false,
    )
  }
  const [mine, invites] = await Promise.all([
    svc.myGroupDids(agent).catch(() => null),
    svc.loadInvites(client, did).catch(() => null),
  ])
  if (g !== gen) return
  set({
    status: mine ? 'ready' : state.mine.length ? 'ready' : 'error',
    mine: mine || state.mine,
    invites: invites ? invites.invites : state.invites,
    invitesState: invites ? 'ready' : 'error',
  })
  writeCache()
  for (const groupDid of [...(mine || []), ...(invites?.invites || []).map((i) => i.group)]) {
    if (!state.groups[groupDid]?.profile || state.groups[groupDid]?.profileState !== 'ready') loadProfile(groupDid)
    if ((mine || []).includes(groupDid) && state.groups[groupDid]?.rosterState !== 'ready') loadRoster(groupDid)
  }
}

// ---- one group ----

/** A group named by handle or DID, as its DID (resolving a handle through the backend once). */
export async function resolveGroupRef(ref) {
  const v = String(ref || '').trim().replace(/^@/, '')
  if (DID_RE.test(v)) return v
  if (state.handles[v.toLowerCase()]) return state.handles[v.toLowerCase()]
  if (!client) return null
  const out = await client.resolveGroup(v)
  if (!out?.did) return null
  set({ handles: { ...state.handles, [v.toLowerCase()]: out.did } })
  patchGroup(out.did, { handle: out.handle || v.toLowerCase() })
  return out.did
}

export async function loadProfile(groupDid) {
  if (!client || !groupDid) return null
  const g = gen
  patchGroup(groupDid, { profileState: state.groups[groupDid]?.profile ? 'ready' : 'loading' })
  try {
    const profile = await svc.loadProfile(client, groupDid)
    if (g !== gen) return null
    patchGroup(groupDid, { profile, profileState: 'ready' })
    if (state.mine.includes(groupDid)) writeCache()
    return profile
  } catch (e) {
    if (g !== gen) return null
    // A meta space only its members read answers a stranger as if it weren't there.
    const closed = e?.code === 'SpaceNotFound' || e?.code === 'NotAuthorized' || e?.status === 403
    patchGroup(groupDid, { profileState: closed ? 'closed' : 'error' })
    return null
  }
}

export async function loadRoster(groupDid) {
  if (!client || !groupDid) return null
  const g = gen
  patchGroup(groupDid, { rosterState: state.groups[groupDid]?.roster ? 'ready' : 'loading' })
  try {
    const roster = await svc.loadRoster(client, groupDid)
    if (g !== gen) return null
    patchGroup(groupDid, { roster, rosterState: 'ready', partial: roster.partial, trackerSpace: trackerSpaceOf(roster) })
    if (state.mine.includes(groupDid)) writeCache()
    return roster
  } catch (e) {
    if (g !== gen) return null
    // Only members read the members space.
    const closed = e?.code === 'SpaceNotFound' || e?.code === 'NotAuthorized' || e?.code === 'AccountNotAuthorized' || e?.status === 403
    patchGroup(groupDid, { rosterState: closed ? 'closed' : 'error' })
    return null
  }
}

/** Everything a group's page reads: profile, roster, and (for an outsider) a waiting request. */
export async function loadGroup(groupDid, { force = false } = {}) {
  if (!groupDid) return
  const e = state.groups[groupDid]
  const jobs = []
  if (force || !e?.profile || e.profileState === 'error') jobs.push(loadProfile(groupDid))
  if (force || !e?.roster || e.rosterState === 'error') jobs.push(loadRoster(groupDid))
  await Promise.all(jobs)
  const after = state.groups[groupDid]
  if (did && !memberOf(after?.roster, did) && state.asked[groupDid]) {
    // Ask the host whether the request still waits (it may have been let in or turned down).
    const req = await svc.myJoinRequest(client, groupDid)
    if (req === null) forgetAsked(groupDid)
  }
}

/** This person's group session: { signedIn, scope }. */
export async function loadSession(groupDid) {
  if (!client || !groupDid) return null
  try {
    const session = await svc.groupSession(client, groupDid)
    patchGroup(groupDid, { session })
    return session
  } catch {
    return null
  }
}

function markAsked(groupDid) {
  set({ asked: { ...state.asked, [groupDid]: new Date().toISOString() } })
  writeCache()
}
function forgetAsked(groupDid) {
  if (!state.asked[groupDid]) return
  const { [groupDid]: _drop, ...rest } = state.asked
  set({ asked: rest })
  writeCache()
}

function fail(e, fallback) {
  if (e?.code === 'GROUP_SESSION_MISSING') {
    pushToast('Sign in as the group first.', 'info')
    return false
  }
  pushToast(groupErrorWords(e, fallback), 'error')
  return false
}

// ---- as the person ----

/**
 * Ask to join (or redeem an invite). Admitted: your confirmation is written and
 * the group is yours. Waiting: noted on this device. Resolves 'admitted' |
 * 'pending' | false.
 */
export async function joinGroup(groupDid, { message, invite } = {}) {
  if (!client || !did) return false
  try {
    const out = await svc.requestJoin(client, groupDid, { message, invite })
    const outcome = joinOutcome(out)
    if (outcome === 'admitted') {
      await svc.confirmMembership(agent, did, groupDid)
      forgetAsked(groupDid)
      set({ mine: [...new Set([...state.mine, groupDid])], invites: state.invites.filter((i) => i.group !== groupDid) })
      writeCache()
      loadRoster(groupDid)
      return 'admitted'
    }
    if (outcome === 'pending') {
      markAsked(groupDid)
      return 'pending'
    }
    return false
  } catch (e) {
    return fail(e, 'Couldn’t ask to join.')
  }
}

export async function withdrawRequest(groupDid) {
  if (!client) return false
  try {
    await svc.cancelJoinRequest(client, groupDid)
    forgetAsked(groupDid)
    return true
  } catch (e) {
    if (e?.code === 'JoinRequestNotFound') {
      forgetAsked(groupDid)
      return true
    }
    return fail(e, 'Couldn’t withdraw the request.')
  }
}

/** Write your side of a membership the group already granted. */
export async function confirmGroup(groupDid) {
  if (!agent || !did) return false
  try {
    await svc.confirmMembership(agent, did, groupDid)
    set({ mine: [...new Set([...state.mine, groupDid])] })
    writeCache()
    loadRoster(groupDid)
    return true
  } catch (e) {
    return fail(e, 'Couldn’t confirm it.')
  }
}

export async function leaveGroup(groupDid) {
  if (!client || !did) return false
  try {
    await svc.leaveGroup(client, agent, did, groupDid)
    set({ mine: state.mine.filter((x) => x !== groupDid) })
    writeCache()
    loadRoster(groupDid)
    return true
  } catch (e) {
    return fail(e, 'Couldn’t leave the group.')
  }
}

/** The group host New group uses ({ url, host, domains }, or null with none), read once. */
export async function loadHost() {
  if (state.host !== undefined || !client) return state.host
  try {
    const host = await client.groupHost()
    set({ host: host?.url ? host : null })
  } catch {
    set({ host: null })
  }
  return state.host
}

/**
 * Start a group on the app's host, with you as founder and admin, and confirm
 * your place in it. Resolves its DID, or { error } with the host's reason.
 */
export async function startGroup({ address, domain, name, description, joinPolicy, metaPublicRead = true }) {
  if (!client || !did) return { error: 'Not signed in.' }
  try {
    const out = await svc.createGroup(client, { handle: `${address}.${domain}`, displayName: name, description, joinPolicy, metaPublicRead })
    if (!out?.did) return { error: 'The host didn’t say what it made.' }
    await svc.confirmMembership(agent, did, out.did).catch(() => {})
    patchGroup(out.did, { handle: `${address}.${domain}`, profile: { about: { displayName: name, description: description || '', website: '', avatar: null }, config: { joinPolicy: joinPolicy || 'approval' } }, profileState: 'ready' })
    set({ mine: [...new Set([out.did, ...state.mine])] })
    writeCache()
    return { did: out.did }
  } catch (e) {
    return { error: groupErrorWords(e, 'Couldn’t start the group.'), code: e?.code || null }
  }
}

// ---- as the group (this person's own group session) ----

/** Off to the group host to sign the app in as the group; back to `returnTo`. */
export async function signInAsGroup(groupDid, returnTo) {
  if (!client) return false
  try {
    await svc.signInAsGroup(client, groupDid, returnTo)
    return true
  } catch (e) {
    return fail(e, 'Couldn’t reach the group’s host.')
  }
}

export async function signOutOfGroup(groupDid) {
  if (!client) return false
  try {
    await svc.signOutOfGroup(client, groupDid)
    patchGroup(groupDid, { session: { signedIn: false, scope: null }, requests: null })
    return true
  } catch (e) {
    return fail(e, 'Couldn’t sign out of the group.')
  }
}

async function asGroup(groupDid, fn, fallback) {
  try {
    return await fn()
  } catch (e) {
    if (e?.code === 'GROUP_SESSION_MISSING') patchGroup(groupDid, { session: { signedIn: false, scope: null } })
    fail(e, fallback)
    return null
  }
}

/** Save the group's name, description, website and (a picked file) picture. */
export async function saveGroupProfile(groupDid, patch, file = null) {
  const prev = state.groups[groupDid]?.profile?.about || null
  return asGroup(
    groupDid,
    async () => {
      const avatar = file ? await svc.uploadGroupAvatar(client, groupDid, file) : undefined
      const record = await svc.saveAbout(client, groupDid, prev, { ...patch, ...(avatar ? { avatar } : {}) })
      const profile = state.groups[groupDid]?.profile || { about: null, config: null }
      patchGroup(groupDid, { profile: { ...profile, about: { displayName: record.displayName, description: record.description || '', website: record.website || '', avatar: record.avatar || null } } })
      writeCache()
      return true
    },
    'Couldn’t save the group’s details.',
  )
}

export async function setJoinPolicy(groupDid, joinPolicy) {
  return asGroup(
    groupDid,
    async () => {
      await svc.saveJoinPolicy(client, groupDid, joinPolicy)
      const profile = state.groups[groupDid]?.profile || { about: null, config: null }
      patchGroup(groupDid, { profile: { ...profile, config: { joinPolicy } } })
      writeCache()
      return true
    },
    'Couldn’t change who can join.',
  )
}

export async function loadRequests(groupDid) {
  patchGroup(groupDid, { requestsState: 'loading' })
  try {
    const requests = await svc.listJoinRequests(client, groupDid)
    patchGroup(groupDid, { requests, requestsState: 'ready' })
    return requests
  } catch (e) {
    if (e?.code === 'GROUP_SESSION_MISSING') patchGroup(groupDid, { session: { signedIn: false, scope: null } })
    const refused = ['Forbidden', 'ScopeMissing', 'ScopeMissingError', 'NotAuthorized'].includes(e?.code)
    patchGroup(groupDid, { requestsState: refused ? 'refused' : 'error' })
    return null
  }
}

function setRosterMember(groupDid, member, roles) {
  const e = state.groups[groupDid]
  if (!e?.roster) return
  const has = e.roster.members.some((m) => m.did === member)
  const members = roles
    ? has
      ? e.roster.members.map((m) => (m.did === member ? { ...m, roles } : m))
      : [...e.roster.members, { did: member, roles, confirmed: false }]
    : e.roster.members.filter((m) => m.did !== member)
  patchGroup(groupDid, { roster: { ...e.roster, members } })
}

/** Let someone who asked in: writing their membership approves the request. */
export async function admit(groupDid, member, roles = ['member']) {
  return asGroup(
    groupDid,
    async () => {
      const record = await svc.putMembership(client, groupDid, member, roles)
      setRosterMember(groupDid, member, record.roles)
      const e = state.groups[groupDid]
      if (e?.requests) patchGroup(groupDid, { requests: e.requests.filter((r) => r.member !== member) })
      return true
    },
    'Couldn’t let them in.',
  )
}

export async function deny(groupDid, member) {
  return asGroup(
    groupDid,
    async () => {
      await svc.denyJoinRequest(client, groupDid, member)
      const e = state.groups[groupDid]
      if (e?.requests) patchGroup(groupDid, { requests: e.requests.filter((r) => r.member !== member) })
      return true
    },
    'Couldn’t turn the request down.',
  )
}

/** Change a member's roles (the whole list; `member` always stays). */
export async function setRoles(groupDid, member, roles) {
  const current = memberOf(state.groups[groupDid]?.roster, member)
  return asGroup(
    groupDid,
    async () => {
      const record = await svc.putMembership(client, groupDid, member, roles, current?.createdAt)
      setRosterMember(groupDid, member, record.roles)
      return true
    },
    'Couldn’t change their roles.',
  )
}

/** Put someone out of the group. */
export async function removeFromGroup(groupDid, member) {
  return asGroup(
    groupDid,
    async () => {
      await svc.removeMembership(client, groupDid, member)
      setRosterMember(groupDid, member, null)
      return true
    },
    'Couldn’t remove them.',
  )
}

/** Invite people (DIDs). Resolves how many invites were written. */
export async function invitePeople(groupDid, dids, { message } = {}) {
  let sent = 0
  for (const d of dids) {
    const ok = await asGroup(
      groupDid,
      async () => {
        await svc.sendInvite(client, groupDid, d, { message })
        return true
      },
      'Couldn’t send an invite.',
    )
    if (!ok) break
    sent++
  }
  return sent
}

/** Make the group's tracker space, as the group, if the index has none. Resolves its URI. */
export async function setUpTracking(groupDid) {
  const existing = trackerSpaceOf(state.groups[groupDid]?.roster) || state.groups[groupDid]?.trackerSpace
  if (existing) return existing
  return asGroup(
    groupDid,
    async () => {
      const space = await svc.createTrackerSpace(client, groupDid)
      const e = state.groups[groupDid]
      if (space && e?.roster) patchGroup(groupDid, { roster: { ...e.roster, spaces: [...e.roster.spaces, { space, type: 'to.atpota.tracker.group', createdAt: new Date().toISOString() }] }, trackerSpace: space })
      else if (space) patchGroup(groupDid, { trackerSpace: space })
      writeCache()
      return space
    },
    'Couldn’t set up tracking in the group.',
  )
}

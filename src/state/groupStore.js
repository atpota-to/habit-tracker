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
import { mayWrite } from './deletionStore.js'
import { pushToast } from './toastStore.js'
import {
  abilitiesOf,
  groupErrorWords,
  joinOutcome,
  memberOf,
  orderRules,
  rulesInOrder,
  trackerSpaceOf,
  withPublicRead,
  withRolesTakingPart,
  metaSpaceOf,
  membersSpaceOf,
} from '../utils/atgroups.js'
import { ATGRP } from '../constants/groups.js'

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
  // What happened that the person should hear about, newest first, kept on
  // this device: [{ type: 'group_admitted', group, at }]. Notifications
  // reads these beside the invites and waiting requests.
  events: [],
  declined: {}, // group did -> when you turned its invite down, so it stays gone
  // Groups that published a declaration (Find a group): state 'idle' |
  // 'loading' | 'ready' | 'error' | 'off' (no AppView here), newest first.
  discover: { state: 'idle', list: [] },
})

// GroupEntry: { did, handle, profile: { about, config } | null, profileState,
//   roster: { roles, members, spaces, rules } | null, rosterState
//   ('idle' | 'loading' | 'ready' | 'closed' | 'error'), partial,
//   session: { signedIn, scope } | null, requests: [...] | null, requestsState,
//   detail: { grantable, actions } | null (the host's getGroup viewer),
//   policies: { [space]: org.atgrp.policy }, sent: [...] | null (invites out),
//   sentState }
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
/** Hear every change (state/notificationStore.js lists the group rows). */
export function subscribeGroups(l) {
  return subscribe(l)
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
  if (!did || !mayWrite(did)) return // as spaceStore's
  try {
    const groups = {}
    for (const g of state.mine) {
      const e = state.groups[g]
      if (e) groups[g] = { did: g, handle: e.handle || null, profile: e.profile || null, trackerSpace: e.roster ? trackerSpaceOf(e.roster) : e.trackerSpace || null }
    }
    localStorage.setItem(CACHE_PREFIX + did, JSON.stringify({ mine: state.mine, groups, asked: state.asked, events: state.events.slice(0, 20), declined: state.declined }))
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
  // change in them starts again. A launch that didn't wait for the session's
  // answer hears of one as it comes.
  const key = `${did}|${svc.groupsCapable(client)}|${svc.groupGrantHeld(client)}`
  if (loadedFor === key) return
  loadedFor = key
  const g = gen
  client.settled?.()?.then(() => g === gen && initGroups(oauthClient, myDid))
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
    set({ mine: cached.mine || [], groups, asked: cached.asked || {}, events: Array.isArray(cached.events) ? cached.events : [], declined: cached.declined || {} })
  }
  set({ status: 'waiting', grant: svc.groupGrantHeld(client) })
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
  if (g !== gen || state.status === 'off') return
  if (!getSpaceState().supported) {
    set({ status: 'off', reason: 'pds' })
    return
  }
  await refreshGroups()
}

/** Forget what this device kept of an account's groups: one signed out of here that isn't the one in use. */
export function forgetGroupsCacheOf(didArg) {
  if (!didArg) return
  try {
    localStorage.removeItem(CACHE_PREFIX + didArg)
  } catch {}
}

export function resetGroups({ forgetCache = false } = {}) {
  if (forgetCache) forgetGroupsCacheOf(did)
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
    // Then, once a session, where the backend can: an invite written to it
    // arrives as a push too (the backend skips a registration made lately).
    if (inboxMade) svc.registerInviteNotify(client).catch(() => {})
  }
  const [mine, inbox, hosted] = await Promise.all([
    svc.myGroupDids(agent).catch(() => null),
    svc.loadInvites(client, did).catch(() => null),
    // The app's own group host keeps a list too (an invite sent before your
    // inbox existed is only there); group-host's own method, null elsewhere.
    state.host === null ? Promise.resolve(null) : svc.hostInvites(client),
  ])
  if (g !== gen || state.status === 'off') return
  const inGroups = new Set(mine || state.mine)
  const byGroup = new Map()
  for (const i of [...(hosted || []), ...(inbox?.invites || [])]) {
    if (inGroups.has(i.group) || state.declined[i.group]) continue
    byGroup.set(i.group, { ...(byGroup.get(i.group) || {}), ...i, uri: i.uri || byGroup.get(i.group)?.uri || null })
    if (i.handle && !state.groups[i.group]?.handle) patchGroup(i.group, { handle: i.handle })
  }
  const invites = inbox || hosted ? [...byGroup.values()].sort((a, b) => String(b.createdAt || '').localeCompare(String(a.createdAt || ''))) : null
  set({
    status: mine ? 'ready' : state.mine.length ? 'ready' : 'error',
    mine: mine || state.mine,
    invites: invites || state.invites,
    invitesState: invites ? 'ready' : 'error',
  })
  writeCache()
  const rosters = []
  for (const groupDid of [...(mine || []), ...(invites || []).map((i) => i.group)]) {
    if (!state.groups[groupDid]?.profile || state.groups[groupDid]?.profileState !== 'ready') loadProfile(groupDid)
    if ((mine || []).includes(groupDid) && state.groups[groupDid]?.rosterState !== 'ready') rosters.push(loadRoster(groupDid))
  }
  // Who may let people in is read off the rosters, so the requests wait for them.
  await Promise.all([checkAsked(g), Promise.all(rosters).then(() => g === gen && checkRequests(g))])
}

/**
 * Requests you sent from this device: once the group's roster shows you in
 * it, the group let you in, so your side of it is written (you asked to be
 * in) and you hear about it. A roster you still can't read is still waiting.
 */
async function checkAsked(g) {
  for (const groupDid of Object.keys(state.asked)) {
    const roster = await loadRoster(groupDid)
    if (g !== gen) return
    if (!roster || !memberOf(roster, did)) continue
    try {
      await svc.confirmMembership(agent, did, groupDid)
    } catch {
      continue
    }
    if (g !== gen) return
    forgetAsked(groupDid)
    loadRoster(groupDid)
    set({ mine: [...new Set([...state.mine, groupDid])], events: [{ type: 'group_admitted', group: groupDid, at: new Date().toISOString() }, ...state.events].slice(0, 20) })
    writeCache()
  }
}

/** Waiting requests, for groups where your roles let people in and you're signed in as the group. */
async function checkRequests(g) {
  const can = state.mine.filter((d) => abilitiesOf(state.groups[d]?.roster, did, d).admit).slice(0, 5)
  for (const groupDid of can) {
    const session = state.groups[groupDid]?.session || (await loadSession(groupDid))
    if (g !== gen) return
    if (session?.signedIn) await loadRequests(groupDid)
  }
}

/** Forget a notification-worthy event (it was read, or acted on). */
export function dismissEvent(event) {
  set({ events: state.events.filter((e) => !(e.type === event.type && e.group === event.group && e.at === event.at)) })
  writeCache()
}

// ---- finding groups ----

/**
 * Read the groups that asked to be found (the AppView's index of
 * declarations), then each one's profile from its meta space. A group whose
 * meta space only its members read never gets a profile, so it stays out of
 * the list (hooks/useAtGroups.js#useFindGroups).
 */
export async function loadDiscover() {
  if (!client || !did || state.status === 'off' || state.discover.state === 'loading') return
  const g = gen
  set({ discover: { ...state.discover, state: 'loading' } })
  try {
    const rows = await svc.loadDeclaredGroups()
    if (g !== gen) return
    if (rows === null) return set({ discover: { state: 'off', list: [] } })
    const list = rows.filter((r) => r.did !== did)
    for (const r of list) if (r.handle && !state.groups[r.did]?.handle) patchGroup(r.did, { handle: r.handle })
    set({ discover: { state: 'ready', list: list.map((r) => r.did) } })
    for (const r of list.slice(0, 20)) {
      const e = state.groups[r.did]
      if (e?.profileState !== 'ready' && e?.profileState !== 'closed') loadProfile(r.did)
    }
  } catch {
    if (g === gen) set({ discover: { ...state.discover, state: 'error' } })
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
      if (space && e?.roster) patchGroup(groupDid, { roster: { ...e.roster, spaces: [...e.roster.spaces, { space, type: 'app.ethogram.group', createdAt: new Date().toISOString() }] }, trackerSpace: space })
      else if (space) patchGroup(groupDid, { trackerSpace: space })
      writeCache()
      return space
    },
    'Couldn’t set up tracking in the group.',
  )
}

// ---- the host's view of you in the group ----

/** What the host says you may do and give (group-host's getGroup). Kept as `detail`; null where it doesn't say. */
export async function loadDetail(groupDid) {
  if (!client) return null
  const detail = await svc.groupDetail(client, groupDid)
  patchGroup(groupDid, { detail })
  return detail
}

// ---- roles, as the group ----

function patchRoster(groupDid, fn) {
  const e = state.groups[groupDid]
  if (!e?.roster) return
  patchGroup(groupDid, { roster: fn(e.roster) })
}

/** Make or change a role. `draft` as utils/atgroups.js#roleRecord takes it. */
export async function saveRole(groupDid, roleId, draft) {
  return asGroup(
    groupDid,
    async () => {
      const record = await svc.putRole(client, groupDid, roleId, draft)
      const role = {
        id: roleId,
        displayName: record.displayName || '',
        description: record.description || '',
        permissions: record.permissions,
        canAssign: record.canAssign,
        default: record.default === true,
      }
      patchRoster(groupDid, (r) => ({ ...r, roles: r.roles.some((x) => x.id === roleId) ? r.roles.map((x) => (x.id === roleId ? role : x)) : [...r.roles, role] }))
      return true
    },
    'Couldn’t save the role.',
  )
}

export async function removeRole(groupDid, roleId) {
  return asGroup(
    groupDid,
    async () => {
      await svc.deleteRole(client, groupDid, roleId)
      patchRoster(groupDid, (r) => ({ ...r, roles: r.roles.filter((x) => x.id !== roleId) }))
      return true
    },
    'Couldn’t remove the role.',
  )
}

// ---- rules, as the group ----

/** Make (no rkey) or change a rule. */
export async function saveRule(groupDid, draft, rkey = null) {
  return asGroup(
    groupDid,
    async () => {
      const rules = state.groups[groupDid]?.roster?.rules || []
      const order = rkey ? rules.find((r) => r.rkey === rkey)?.order ?? null : rules.length
      const out = await svc.putRule(client, groupDid, { ...draft, order: draft.order ?? order }, rkey)
      const uri = `${membersSpaceOf(groupDid)}/${groupDid}/${ATGRP.rule}/${out.rkey}`
      const rule = { uri, rkey: out.rkey, title: out.record.title, text: out.record.text, order: out.record.order ?? null }
      patchRoster(groupDid, (r) => {
        const has = r.rules.some((x) => x.rkey === out.rkey)
        const next = has ? r.rules.map((x) => (x.rkey === out.rkey ? { ...x, ...rule } : x)) : [...r.rules, rule]
        return { ...r, rules: next.sort((a, b) => (a.order ?? Infinity) - (b.order ?? Infinity)) }
      })
      return true
    },
    'Couldn’t save the rule.',
  )
}

export async function removeRule(groupDid, rkey) {
  return asGroup(
    groupDid,
    async () => {
      await svc.deleteRule(client, groupDid, rkey)
      patchRoster(groupDid, (r) => ({ ...r, rules: r.rules.filter((x) => x.rkey !== rkey) }))
      return true
    },
    'Couldn’t remove the rule.',
  )
}

/**
 * Put the rules in the order of `rkeys` (utils/atgroups.js#rulesInOrder), in
 * one save: each rule whose number changes is written again, one at a time. An
 * order they are already in sends nothing. Stopped half way, the host holds
 * some of the new numbers, so the ones that landed are kept here and the
 * roster is read again: the list says what members see, not what was asked.
 * That can leave two rules one number, which only their keys put in order
 * here, so the same order asked again is written, not taken as done.
 */
export async function setRuleOrder(groupDid, rkeys) {
  const rules = state.groups[groupDid]?.roster?.rules || []
  const tied = (r, i) => i > 0 && r.order != null && r.order === rules[i - 1].order
  if (rulesInOrder(rules, rkeys).every((r, i) => r === rules[i] && !tied(r, i))) return true
  const landed = new Map()
  const saved = await asGroup(
    groupDid,
    async () => {
      for (const { rule, order } of orderRules(rules, rkeys)) {
        await svc.putRule(client, groupDid, { title: rule.title, text: rule.text, order }, rule.rkey)
        landed.set(rule.rkey, order)
      }
      return true
    },
    'Couldn’t save the order.',
  )
  if (landed.size) {
    patchRoster(groupDid, (r) => ({
      ...r,
      rules: r.rules.map((x) => (landed.has(x.rkey) ? { ...x, order: landed.get(x.rkey) } : x)).sort((a, b) => (a.order ?? Infinity) - (b.order ?? Infinity)),
    }))
    if (!saved) await loadRoster(groupDid)
  }
  return saved
}

// ---- space policies, as the group ----

/** A space's policy, read as the group (kept in `policies`). */
export async function loadPolicy(groupDid, space, { quiet = false } = {}) {
  const read = async () => {
    const policy = await svc.getSpacePolicy(client, groupDid, space)
    patchGroup(groupDid, { policies: { ...(state.groups[groupDid]?.policies || {}), [space]: policy } })
    return policy
  }
  // Quiet: a row's value read in passing (Who can see it), which says nothing when it fails.
  if (quiet) return read().catch(() => null)
  return asGroup(groupDid, read, 'Couldn’t read the space’s settings.')
}

/** Whether the group is listed for finding (its declaration), as `declared` on its entry. Quiet: a row's value. */
export async function loadDeclared(groupDid) {
  try {
    const declared = await svc.getDeclaration(client, groupDid)
    patchGroup(groupDid, { declared })
    return declared
  } catch (e) {
    if (e?.code === 'GROUP_SESSION_MISSING') patchGroup(groupDid, { session: { signedIn: false, scope: null } })
    return null
  }
}

/** List the group where apps find groups, or stop. */
export async function setListed(groupDid, listed) {
  return asGroup(
    groupDid,
    async () => {
      await svc.setDeclaration(client, groupDid, listed)
      patchGroup(groupDid, { declared: !!listed })
      return true
    },
    'Couldn’t change whether the group can be found.',
  )
}

async function changePolicy(groupDid, space, fn, fallback) {
  return asGroup(
    groupDid,
    async () => {
      const current = state.groups[groupDid]?.policies?.[space] || (await svc.getSpacePolicy(client, groupDid, space))
      const next = fn(current)
      await svc.setSpacePolicy(client, groupDid, space, next)
      patchGroup(groupDid, { policies: { ...(state.groups[groupDid]?.policies || {}), [space]: next } })
      return true
    },
    fallback,
  )
}

/** Who can read the group's profile (its meta space): anyone, or only its members. */
export async function setProfilePublic(groupDid, publicRead) {
  return changePolicy(groupDid, metaSpaceOf(groupDid), (p) => withPublicRead(p, publicRead), 'Couldn’t change who can see the group.')
}

/** Which roles take part in the group's tracking (read and write its tracker space). */
export async function setTrackingRoles(groupDid, space, roles) {
  return changePolicy(groupDid, space, (p) => withRolesTakingPart(p, roles), 'Couldn’t change who takes part.')
}

// ---- invites out, invites in, and ending the group (group-host's own) ----

export async function loadInvitesSent(groupDid) {
  patchGroup(groupDid, { sentState: 'loading' })
  try {
    const sent = await svc.invitesSent(client, groupDid)
    patchGroup(groupDid, { sent, sentState: 'ready' })
    return sent
  } catch (e) {
    const refused = ['Forbidden', 'NotAuthorized', 'MethodNotImplemented'].includes(e?.code) || e?.status === 501
    patchGroup(groupDid, { sentState: refused ? 'refused' : 'error' })
    return null
  }
}

/** Take an invite back, as the group (deleting the invite record revokes it). */
export async function revokeInviteSent(groupDid, uri) {
  return asGroup(
    groupDid,
    async () => {
      await svc.revokeInvite(client, groupDid, uri)
      patchGroup(groupDid, { sent: (state.groups[groupDid]?.sent || []).filter((i) => i.uri !== uri) })
      return true
    },
    'Couldn’t take the invite back.',
  )
}

/**
 * Turn an invite down. The host takes it out of your inbox and its list
 * where it can (group-host); either way it stays gone on this device.
 */
export async function declineGroupInvite(groupDid) {
  try {
    await svc.declineInvite(client, groupDid)
  } catch (e) {
    if (e?.code !== 'InviteNotFound' && e?.code !== 'MethodNotImplemented' && e?.status !== 501) {
      return fail(e, 'Couldn’t turn the invite down.')
    }
  }
  set({ invites: state.invites.filter((i) => i.group !== groupDid), declined: { ...state.declined, [groupDid]: new Date().toISOString() } })
  writeCache()
  return true
}

/** End the group for good, on its host. Resolves true once the host has. */
export async function deleteWholeGroup(groupDid) {
  if (!client) return false
  try {
    await svc.deleteGroup(client, groupDid)
  } catch (e) {
    return fail(e, 'Couldn’t delete the group.')
  }
  const { [groupDid]: _gone, ...groups } = state.groups
  set({ mine: state.mine.filter((d) => d !== groupDid), groups })
  writeCache()
  return true
}

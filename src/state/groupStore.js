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
// A group is read in two parts. What the group itself wrote (its roles, who it
// let in, its spaces and rules) is in one repo, and read at launch: who may
// let people in, and whether you were let in, come from it, and so do the
// notifications. Who confirmed is in every member's own repo, so those are
// read only for a screen that shows them: Groups, for its counts, and a
// group's page.
//
// Reads and writes are NET. A failed read keeps what was there and says so
// (`*State: 'error'`); a failed write toasts its reason, in the host's words
// where it gave a code (utils/atgroups.js#groupErrorWords).
//
// Several people may run a group, and its records are written whole. So a
// write as the group reads the record it goes over again first, and puts only
// what was changed here since it was shown over it: what someone else changed
// or took away meanwhile isn't put back. That read asks the group's own host
// alone, never every member's, and whatever else a write waits for (a picture
// going up) comes before it, so what it stands on is as new as it can be.

import { useSyncExternalStore } from 'react'
import { onTheWay } from '../utils/briefMemory.js'
import * as svc from '../services/groupService.js'
import { mayWrite } from './deletionStore.js'
import { getSpaceState, subscribeSpaces } from './spaceStore.js'
import { pushToast } from './toastStore.js'
import {
  FOUND_SHOWN,
  REFUSALS,
  abilitiesOf,
  aboutOf,
  buildRoster,
  cleanAddressAnswer,
  configOf,
  confirmedOf,
  findGroupRows,
  groupErrorWords,
  joinOutcome,
  memberCount,
  memberOf,
  mergedList,
  mergedRole,
  mergedRule,
  membersRead,
  orderRules,
  profileToKeep,
  roleDeleteProblem,
  roleOf,
  rolesTakingPart,
  ruleAtTheEnd,
  ruleOf,
  rulesStand,
  sortedRules,
  trackerSpaceOf,
  withConfirmations,
  withConfirmed,
  withNewcomers,
  withPublicRead,
  withRolesTakingPart,
  metaSpaceOf,
  membersSpaceOf,
} from '../utils/atgroups.js'
import { cleanRoom } from '../utils/groupRoom.js'
import { ATGRP, TRACKER_SPACE_TYPE } from '../constants/groups.js'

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
// How many times something the group keeps was changed from here, per group
// DID (fresh).
let changes = new Map()
// The tracker spaces being made: group DID -> that call (setUpTracking).
let settingUp = new Map()
// Two reads of a group can land out of order, and after something they were
// asked before: each read takes a number as it is asked. `landed` is the
// newest of each part that came back, and `confirmedAt` when you last confirmed
// from here, which no read asked before that knows of.
let asks = 0
const landed = new Map() // `${group} roster` | `${group} members` -> its number
const confirmedAt = new Map() // group -> the number then
let counting = false // loadMemberCounts is at it
let finding = false // and loadFound
// The newest read of all your groups: { g, at, whole }, `whole` a promise of
// whether your groups and your invites both came.
let lastRead = null
const JUST_NOW_MS = 5000
// Your session in each group, where it is being asked about: a launch asks, and
// so does the group's page, where that launch opens on it.
const sessions = onTheWay()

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
  // Whether you may start a group there (utils/groupRoom.js#cleanRoom): null
  // where the server didn't say, undefined until New group has asked
  room: undefined,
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
//   ('idle' | 'loading' | 'ready' | 'closed' | 'error'),
//   confirmations (utils/atgroups.js#withConfirmations) | null, membersState
//   (the same five: the read of everyone's), partial (one of those whose host
//   didn't answer), lastCount (how many members it had, as last read),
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
  const prev = state.groups[groupDid] || { did: groupDid, handle: null, profile: null, profileState: 'idle', roster: null, rosterState: 'idle', confirmations: null, membersState: 'idle', partial: false, lastCount: null, session: null, requests: null, requestsState: 'idle' }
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
      if (e) groups[g] = { did: g, handle: e.handle || null, profile: profileToKeep(e.profile), trackerSpace: e.roster ? trackerSpaceOf(e.roster) : e.trackerSpace || null, lastCount: memberCount(e) }
    }
    localStorage.setItem(CACHE_PREFIX + did, JSON.stringify({ mine: state.mine, groups, asked: state.asked, events: state.events.slice(0, 20), declined: state.declined }))
  } catch {}
}

/** The groups the app knows by DID: yours, and any opened this session. */
export function knownGroupDids() {
  return new Set([...state.mine, ...Object.keys(state.groups)])
}

// ---- whose call it is ----

/** The account a call is for; null with none signed in, or one whose data is being deleted here. */
const bound = () => (client && did && mayWrite(did) ? { gen, did, client, agent } : null)
/** Is that still the account in use? Asked after every wait, before anything is shown or sent. */
const holds = (at) => at.gen === gen && mayWrite(at.did)
/** Stops a write whose account has gone while something was read for it; asGroup says nothing of it. */
function mayGoOn(at) {
  if (!holds(at)) throw new Error('The account changed.')
}

const changed = (groupDid) => changes.set(groupDid, (changes.get(groupDid) || 0) + 1)

/**
 * What `read` answers of a group. One that was out while something was changed
 * there would put back what it was, so it is asked again.
 */
async function fresh(at, groupDid, read) {
  for (let i = 0; i < 2; i++) {
    const before = changes.get(groupDid)
    const answer = await read()
    if (changes.get(groupDid) === before) return answer
    mayGoOn(at)
  }
  return read()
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
  const key = `${did}|${svc.groupsCapable(client)}|${svc.groupGrantHeld(client)}`
  if (loadedFor === key) return
  loadedFor = key
  const g = gen
  // A launch that didn't wait for the session's answer goes by the saved ones
  // until it comes, and then by its own. Nothing is read before it.
  const answer = client.settled?.()?.then(() => g === gen && initGroups(oauthClient, myDid))
  if (!svc.groupsCapable(client)) {
    set({ ...blank(), status: 'off', reason: 'backend' })
    return
  }
  const cached = readCache(did)
  if (cached) {
    const groups = {}
    for (const [g, e] of Object.entries(cached.groups || {})) {
      groups[g] = { did: g, handle: e.handle || null, profile: e.profile || null, profileState: e.profile ? 'ready' : 'idle', roster: null, rosterState: 'idle', confirmations: null, membersState: 'idle', partial: false, lastCount: Number.isInteger(e.lastCount) ? e.lastCount : null, session: null, requests: null, requestsState: 'idle', trackerSpace: e.trackerSpace || null }
    }
    set({ mine: cached.mine || [], groups, asked: cached.asked || {}, events: Array.isArray(cached.events) ? cached.events : [], declined: cached.declined || {} })
  }
  set({ status: 'waiting', grant: svc.groupGrantHeld(client) })
  await answer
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
  // Begun again meanwhile, by an answer that said more: that one goes on alone.
  if (g !== gen || loadedFor !== key || state.status === 'off') return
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
  changes = new Map()
  settingUp = new Map()
  landed.clear()
  confirmedAt.clear()
  counting = false
  finding = false
  state = blank()
  listeners.forEach((l) => l())
}

/** Read again: your groups (and their profiles) and your invites. Makes your inbox the first time. */
export async function refreshGroups() {
  if (!client || !did || state.status === 'off') return
  const g = gen
  let came
  lastRead = { g, at: Date.now(), whole: new Promise((done) => (came = done)) }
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
  came(!!mine && !!inbox)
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
 * Opening Groups reads them again, so an invite or a join from another app
 * shows. Not where that was asked a moment ago and came back, as it is when a
 * launch opens there; one that failed, or is still out after that moment, is
 * asked again.
 */
export async function rereadGroups() {
  const last = lastRead
  const age = last?.g === gen ? Date.now() - last.at : -1
  if (age >= 0 && age < JUST_NOW_MS) {
    const came = await Promise.race([last.whole, new Promise((done) => setTimeout(done, JUST_NOW_MS - age))])
    if (came || last !== lastRead || last.g !== gen) return
  }
  await refreshGroups()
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
    const at = bound()
    if (at && roster && memberOf(roster, did)) await letIn(at, groupDid)
    if (g !== gen) return
  }
}

/** The group let this account in, which had asked it to. */
async function letIn(at, groupDid) {
  try {
    await svc.confirmMembership(at.agent, at.did, groupDid)
  } catch {
    return
  }
  // Said already, or confirmed by hand meanwhile.
  if (!holds(at) || !state.asked[groupDid]) return
  justConfirmed(groupDid)
  forgetAsked(groupDid)
  loadRoster(groupDid)
  set({ mine: [...new Set([...state.mine, groupDid])], events: [{ type: 'group_admitted', group: groupDid, at: new Date().toISOString() }, ...state.events].slice(0, 20) })
  writeCache()
}

/** Waiting requests, for groups where your roles let people in and you're signed in as the group. */
async function checkRequests(g) {
  const can = state.mine.filter((d) => abilitiesOf(state.groups[d]?.roster, did, d).admit).slice(0, 5)
  for (const groupDid of can) {
    const session = state.groups[groupDid]?.session || (await loadSession(groupDid))
    if (g !== gen) return
    // Its page may be asking already.
    if (session?.signedIn && state.groups[groupDid]?.requestsState !== 'loading') await loadRequests(groupDid)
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
  } catch {
    if (g === gen) set({ discover: { ...state.discover, state: 'error' } })
  }
}

/**
 * The declared groups' profiles, newest group first and four at a time, until
 * Find a group has as many rows as it draws. Called again when it has fewer
 * (you joined one of them), it reads on. `blocked()`: whose groups never show.
 */
export async function loadFound(blocked) {
  if (finding || !client || state.discover.state !== 'ready') return
  finding = true
  const g = gen
  const list = state.discover.list.slice(0, 20)
  const short = () => findGroupRows({ list, groups: state.groups, mine: state.mine, invites: state.invites, blocked: blocked() }).length < FOUND_SHOWN
  const next = async () => {
    while (g === gen && list.length > at && short()) {
      const d = list[at++]
      if (!['ready', 'closed'].includes(state.groups[d]?.profileState)) await loadProfile(d)
    }
  }
  let at = 0
  await Promise.all([next(), next(), next(), next()])
  if (g === gen) finding = false
}

/**
 * The names and pictures of these groups, four at a time, for a list of groups
 * that are mostly nobody's here (Groups we host, D-70). What is held, being
 * read or was refused isn't asked again. Each is read as this person, so a
 * group that lets only its members read it stays closed.
 */
export async function loadProfiles(dids) {
  const at = bound()
  if (!at) return
  const list = [...dids]
  const next = async () => {
    while (holds(at) && list.length) {
      const d = list.shift()
      if (!['ready', 'closed', 'loading', 'error'].includes(state.groups[d]?.profileState)) await loadProfile(d)
    }
  }
  await Promise.all([next(), next(), next(), next()])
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
  const at = bound()
  if (!at || !groupDid) return null
  patchGroup(groupDid, { profileState: state.groups[groupDid]?.profile ? 'ready' : 'loading' })
  try {
    const profile = await fresh(at, groupDid, () => svc.loadProfile(at.client, groupDid))
    if (!holds(at)) return null
    patchGroup(groupDid, { profile, profileState: 'ready' })
    if (state.mine.includes(groupDid)) writeCache()
    return profile
  } catch (e) {
    if (!holds(at)) return null
    // A meta space only its members read answers a stranger as if it weren't there.
    const closed = e?.code === 'SpaceNotFound' || e?.code === 'NotAuthorized' || e?.status === 403
    patchGroup(groupDid, { profileState: closed ? 'closed' : 'error' })
    return null
  }
}

/** Only members read the members space: a stranger is answered as if it weren't there. */
const closedTo = (e) => e?.code === 'SpaceNotFound' || e?.code === 'NotAuthorized' || e?.code === 'AccountNotAuthorized' || e?.status === 403

// Is this read's answer older than one that is already in?
function overtaken(part, ask) {
  if (landed.get(part) > ask) return true
  landed.set(part, ask)
  return false
}

// Who is in this roster and wasn't in the one before it.
const since = (roster, before) => (roster?.members || []).map((m) => m.did).filter((d) => !memberOf(before, d))

// Who confirmed, with what `out` says of these people (null: of everyone, but
// for the `missed`, let in after it was asked).
function takeConfirmations(groupDid, out, dids, ask, patch = {}, missed = []) {
  const e = { ...state.groups[groupDid], ...patch }
  const known = withNewcomers(withConfirmations(e.confirmations, out, dids), missed)
  // Your own word is what your repo says when it is asked by name. Everyone's
  // is asked of those the group's host has heard from, and it may not have
  // heard from you yet.
  const mine = confirmedOf(e.confirmations, did)
  if (confirmedAt.get(groupDid) > ask || (!dids && mine !== null && known.said[did] == null)) known.said[did] = mine
  const roster = withConfirmed(e.roster, known)
  patchGroup(groupDid, { ...patch, confirmations: known, roster, lastCount: memberCount({ roster, confirmations: known, lastCount: e.lastCount }) })
  if (state.mine.includes(groupDid)) writeCache()
}

// The roster as the group's own repo has it, unless a newer one is in. `out`
// also asked whether you confirmed; without one (a write's own read), everyone's
// word stays as it was last heard.
function takeRoster(groupDid, roster, ask, out = null) {
  if (overtaken(`${groupDid} roster`, ask)) return
  if (landed.get(`${groupDid} members`) < ask) {
    const e = state.groups[groupDid]
    patchGroup(groupDid, { confirmations: withNewcomers(e.confirmations, since(roster, e.roster)) })
  }
  takeConfirmations(groupDid, out || {}, out ? [did] : [], ask, { roster, rosterState: 'ready', trackerSpace: trackerSpaceOf(roster) })
}

// Your confirmation is written: known here at once.
function justConfirmed(groupDid) {
  confirmedAt.set(groupDid, ++asks)
  const e = state.groups[groupDid]
  const known = withConfirmations(e?.confirmations, { records: [{ did, collection: ATGRP.confirmation, rkey: 'self' }] }, [did])
  patchGroup(groupDid, { confirmations: known, roster: withConfirmed(e?.roster || null, known) })
}

/** What the group wrote, and whether you confirmed: enough for your roles, for letting people in and for hearing that you were let in. */
export async function loadRoster(groupDid) {
  const at = bound()
  if (!at || !groupDid) return null
  const ask = ++asks
  patchGroup(groupDid, { rosterState: state.groups[groupDid]?.roster ? 'ready' : 'loading' })
  try {
    const out = await fresh(at, groupDid, () => svc.loadRoster(at.client, groupDid, at.did))
    if (!holds(at)) return null
    takeRoster(groupDid, buildRoster(out?.records, groupDid), ask, out)
    // You were let in since its page asked for the members.
    if (state.groups[groupDid].membersState === 'closed') loadMembers(groupDid)
    return state.groups[groupDid].roster
  } catch (e) {
    if (!holds(at)) return null
    if (!closedTo(e)) patchGroup(groupDid, { rosterState: 'error' })
    else if (!overtaken(`${groupDid} roster`, ask)) {
      // This account isn't a member, or was put out: what is held of the
      // members space isn't theirs to go by any more.
      const { membersState } = state.groups[groupDid]
      patchGroup(groupDid, { rosterState: 'closed', roster: null, confirmations: null, membersState: membersState === 'idle' ? 'idle' : 'closed', partial: false, lastCount: null, trackerSpace: null })
      if (state.mine.includes(groupDid)) writeCache()
    }
    return null
  }
}

/** Who confirmed, out of everyone in the group: for a screen that shows its members, or how many they are. */
export async function loadMembers(groupDid) {
  const at = bound()
  if (!at || !groupDid) return
  const ask = ++asks
  const before = state.groups[groupDid]?.roster
  patchGroup(groupDid, { membersState: membersRead(state.groups[groupDid]) ? 'ready' : 'loading' })
  try {
    const out = await svc.loadConfirmations(at.client, groupDid)
    if (!holds(at) || overtaken(`${groupDid} members`, ask)) return
    const missed = landed.get(`${groupDid} roster`) > ask ? since(state.groups[groupDid].roster, before) : []
    takeConfirmations(groupDid, out, null, ask, { membersState: 'ready', partial: !!out?.partial }, missed)
  } catch (e) {
    if (holds(at)) patchGroup(groupDid, { membersState: closedTo(e) ? 'closed' : 'error' })
  }
}

/** The members of each of your groups not read yet, two groups at a time: for Groups, which says how many they have. */
export async function loadMemberCounts() {
  if (counting) return
  counting = true
  const g = gen
  const asked = new Set()
  const due = (d) => !asked.has(d) && !membersRead(state.groups[d]) && state.groups[d]?.membersState !== 'loading' && state.groups[d]?.rosterState !== 'closed'
  const next = async () => {
    for (let d; g === gen && (d = state.mine.find(due)); ) {
      asked.add(d)
      await loadMembers(d)
    }
  }
  await Promise.all([next(), next()])
  if (g === gen) counting = false
}

/** Everything a group's page reads: profile, roster, members, and (for an outsider) a waiting request. */
export async function loadGroup(groupDid, { force = false } = {}) {
  const at = bound()
  if (!at || !groupDid) return
  const e = state.groups[groupDid]
  const jobs = []
  if (force || !e?.profile || e.profileState === 'error') jobs.push(loadProfile(groupDid))
  if (force || !e?.roster || e.rosterState === 'error') jobs.push(loadRoster(groupDid))
  if (force || !membersRead(e) || e.membersState === 'error') jobs.push(loadMembers(groupDid))
  await Promise.all(jobs)
  if (!holds(at) || !state.asked[groupDid] || memberOf(state.groups[groupDid]?.roster, at.did)) return
  // A roster that couldn't be read may have them in it by now.
  const settled = () => ['ready', 'closed'].includes(state.groups[groupDid]?.rosterState)
  if (!settled()) return
  // Ask the host whether the request still waits (they may have been let in or turned down).
  const request = await svc.myJoinRequest(at.client, groupDid)
  if (request !== null || !holds(at)) return
  // Let in between the two reads, their request is gone as well: the roster says which it was.
  const roster = await loadRoster(groupDid)
  if (!holds(at) || !settled()) return
  if (memberOf(roster, at.did)) await letIn(at, groupDid)
  else forgetAsked(groupDid)
}

/** This person's group session: { signedIn, scope }. */
export async function loadSession(groupDid) {
  if (!client || !groupDid) return null
  const key = `${gen} ${groupDid}`
  const out = sessions.get(key)
  if (out) return out
  const answer = readSession(groupDid)
  sessions.set(key, answer)
  return answer
}

async function readSession(groupDid) {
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
      changed(groupDid)
      justConfirmed(groupDid)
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
    justConfirmed(groupDid)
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
    changed(groupDid)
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

/** Whether you may start a group there now (D-73): asked each time New group opens, since a day or a deleted group changes it. */
export async function loadRoom() {
  const at = bound()
  if (!at) return
  let room = null
  try {
    room = cleanRoom(await at.client.groupRoom())
  } catch {}
  if (holds(at)) set({ room })
}

/** Whether a new group there could have `handle` (utils/atgroups.js#cleanAddressAnswer), or null where nobody said. Kept nowhere. */
export async function askAddress(handle) {
  const at = bound()
  if (!at) return null
  try {
    return cleanAddressAnswer(await at.client.groupAddress(handle))
  } catch {
    return null
  }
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
    // Another group of theirs took the place meanwhile, in the console or on another device.
    if (e?.code === 'NoGroupRoom') loadRoom()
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

/** Stops a write that can't be meant any more, with nothing sent: `words` are what is said. */
function refuse(words) {
  throw Object.assign(new Error(words), { refusal: words })
}

/**
 * One change as the group. `work` does it, for the account it began with, and
 * `then` shows it, once it is done and still that account's. Resolves what
 * `then` says (true when that is nothing), or null when it didn't happen,
 * which is said, but for an account that has gone meanwhile.
 */
async function asGroup(groupDid, fallback, work, then = () => {}) {
  const at = bound()
  if (!at || !groupDid) return null
  try {
    const out = await work(at)
    if (!holds(at)) return null
    changed(groupDid)
    return then(out) ?? true
  } catch (e) {
    if (!holds(at)) return null
    if (e?.code === 'GROUP_SESSION_MISSING') patchGroup(groupDid, { session: { signedIn: false, scope: null } })
    if (e?.refusal) pushToast(e.refusal, 'error')
    else fail(e, fallback)
    return null
  }
}

// ---- over what someone else changed ----

/** The group's own records in its members space, as they are now. */
async function ownRoster(at, groupDid) {
  const roster = await fresh(at, groupDid, () => svc.loadOwnRoster(at.client, groupDid))
  mayGoOn(at)
  return roster
}

/**
 * The roster as it is now, for a write over a record in it. Who has confirmed
 * is each member's to say, and their hosts may take their time, so that stays
 * as it was last heard, and is asked meanwhile of anyone new.
 */
async function rosterAgain(at, groupDid) {
  const ask = ++asks
  const own = await ownRoster(at, groupDid)
  const held = state.groups[groupDid]?.roster || null
  takeRoster(groupDid, own, ask)
  if (!held) loadRoster(groupDid)
  else if (since(own, held).length) loadMembers(groupDid)
  return own
}

/** Its details and how people join, as they are now. */
async function profileAgain(at, groupDid) {
  const profile = await fresh(at, groupDid, () => svc.loadProfile(at.client, groupDid))
  mayGoOn(at)
  patchGroup(groupDid, { profile, profileState: 'ready' })
  return profile
}

/**
 * Save what `patch` changes of the group's name, description and website
 * (utils/atgroups.js#aboutPatch), and (a picked file) its picture. The picture
 * goes up first: that may take a while, and the details are read after it.
 */
export async function saveGroupProfile(groupDid, patch, file = null) {
  return asGroup(
    groupDid,
    'Couldn’t save the group’s details.',
    async (at) => {
      const avatar = file ? await svc.uploadGroupAvatar(at.client, groupDid, file) : null
      mayGoOn(at)
      const { about } = await profileAgain(at, groupDid)
      // A group with a description and no name is worse than none.
      if (!about && !patch.displayName) refuse(REFUSALS.details)
      return svc.saveAbout(at.client, groupDid, about, { ...patch, ...(avatar ? { avatar } : {}) })
    },
    (record) => {
      patchGroup(groupDid, { profile: { ...state.groups[groupDid]?.profile, about: aboutOf(record) } })
      writeCache()
    },
  )
}

export async function setJoinPolicy(groupDid, joinPolicy) {
  return asGroup(
    groupDid,
    'Couldn’t change who can join.',
    async (at) => {
      const { config } = await profileAgain(at, groupDid)
      return svc.saveJoinPolicy(at.client, groupDid, joinPolicy, config?.others)
    },
    (record) => {
      patchGroup(groupDid, { profile: { ...state.groups[groupDid]?.profile, config: configOf(record) } })
      writeCache()
    },
  )
}

export async function loadRequests(groupDid) {
  const at = bound()
  if (!at || !groupDid) return null
  patchGroup(groupDid, { requestsState: 'loading' })
  try {
    const requests = await fresh(at, groupDid, () => svc.listJoinRequests(at.client, groupDid))
    if (!holds(at)) return null
    patchGroup(groupDid, { requests, requestsState: 'ready' })
    return requests
  } catch (e) {
    if (!holds(at)) return null
    if (e?.code === 'GROUP_SESSION_MISSING') patchGroup(groupDid, { session: { signedIn: false, scope: null } })
    const refused = ['Forbidden', 'ScopeMissing', 'ScopeMissingError', 'NotAuthorized'].includes(e?.code)
    patchGroup(groupDid, { requestsState: refused ? 'refused' : 'error' })
    return null
  }
}

/** Shows a membership just written (its record), or one that is gone (null). */
function setRosterMember(groupDid, member, record) {
  const known = state.groups[groupDid]?.confirmations
  patchRoster(groupDid, (r) => {
    if (!record) return { ...r, members: r.members.filter((m) => m.did !== member) }
    const { roles, createdAt } = record
    return memberOf(r, member)
      ? { ...r, members: r.members.map((m) => (m.did === member ? { ...m, roles, createdAt } : m)) }
      : { ...r, members: [...r.members, { did: member, roles, createdAt, confirmed: confirmedOf(known, member) }] }
  })
  writeCache()
}

function dropRequest(groupDid, member) {
  const requests = state.groups[groupDid]?.requests
  if (requests) patchGroup(groupDid, { requests: requests.filter((r) => r.member !== member) })
}

/**
 * Let someone who asked in: writing their membership approves the request.
 * Someone let in by another admin meanwhile keeps the roles they were given;
 * one who took their request back, or was turned down, isn't let in.
 */
export async function admit(groupDid, member, roles = ['member']) {
  return asGroup(
    groupDid,
    'Couldn’t let them in.',
    async (at) => {
      const now = memberOf(await rosterAgain(at, groupDid), member)
      if (!now) {
        const requests = await fresh(at, groupDid, () => svc.listJoinRequests(at.client, groupDid))
        mayGoOn(at)
        patchGroup(groupDid, { requests, requestsState: 'ready' })
        if (!requests.some((r) => r.member === member)) refuse(REFUSALS.request)
      }
      return svc.putMembership(at.client, groupDid, member, mergedList(now?.roles, [], roles), now?.createdAt, now?.others)
    },
    (record) => {
      setRosterMember(groupDid, member, record)
      dropRequest(groupDid, member)
    },
  )
}

export async function deny(groupDid, member) {
  return asGroup(
    groupDid,
    'Couldn’t turn the request down.',
    (at) => svc.denyJoinRequest(at.client, groupDid, member),
    () => dropRequest(groupDid, member),
  )
}

/** Change a member's roles to `roles`, from `before`, the ones they were shown with (`member` always stays). */
export async function setRoles(groupDid, member, roles, before) {
  return asGroup(
    groupDid,
    'Couldn’t change their roles.',
    async (at) => {
      const now = memberOf(await rosterAgain(at, groupDid), member)
      if (!now) refuse(REFUSALS.member)
      return svc.putMembership(at.client, groupDid, member, mergedList(now.roles, before, roles), now.createdAt, now.others)
    },
    (record) => setRosterMember(groupDid, member, record),
  )
}

/** Put someone out of the group. */
export async function removeFromGroup(groupDid, member) {
  return asGroup(
    groupDid,
    'Couldn’t remove them.',
    (at) => svc.removeMembership(at.client, groupDid, member),
    () => setRosterMember(groupDid, member, null),
  )
}

/** Invite people (DIDs). Resolves how many invites were written. */
export async function invitePeople(groupDid, dids, { message } = {}) {
  let sent = 0
  for (const d of dids) {
    const ok = await asGroup(groupDid, 'Couldn’t send an invite.', async (at) => {
      await svc.sendInvite(at.client, groupDid, d, { message })
    })
    if (!ok) break
    sent++
  }
  return sent
}

/**
 * Make the group's tracker space, as the group, if the index has none.
 * Resolves its URI. The index is read first: someone else may have made one
 * since, and a second would split the group's challenges in two. Asked for
 * twice at once, both get the one that is made.
 */
export async function setUpTracking(groupDid) {
  const existing = trackerSpaceOf(state.groups[groupDid]?.roster) || state.groups[groupDid]?.trackerSpace
  if (existing) return existing
  if (settingUp.has(groupDid)) return settingUp.get(groupDid)
  const making = asGroup(
    groupDid,
    'Couldn’t set up tracking in the group.',
    async (at) => {
      const there = trackerSpaceOf(await rosterAgain(at, groupDid))
      if (there) return there
      const made = await svc.createTrackerSpace(at.client, groupDid)
      if (!made) throw new Error('The host didn’t say what it made.')
      return made
    },
    (space) => {
      patchRoster(groupDid, (r) => (trackerSpaceOf(r) ? r : { ...r, spaces: [...r.spaces, { space, type: TRACKER_SPACE_TYPE, createdAt: new Date().toISOString() }] }))
      patchGroup(groupDid, { trackerSpace: trackerSpaceOf(state.groups[groupDid]?.roster) || space })
      writeCache()
      return space
    },
  )
  const calls = settingUp
  calls.set(groupDid, making)
  try {
    return await making
  } finally {
    calls.delete(groupDid)
  }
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

/**
 * Make a role (`opened` null), or change one: `opened` is the draft its editor
 * started from (utils/atgroups.js#roleDraftOf), `draft` the same as it was left.
 */
export async function saveRole(groupDid, roleId, draft, opened = null) {
  return asGroup(
    groupDid,
    'Couldn’t save the role.',
    async (at) => {
      const role = (await rosterAgain(at, groupDid)).roles.find((r) => r.id === roleId)
      if (!opened && role) refuse(REFUSALS.roleTaken)
      if (opened && !role) refuse(REFUSALS.role)
      return svc.putRole(at.client, groupDid, roleId, role ? mergedRole(draft, role, opened) : draft, role?.others)
    },
    (record) => {
      const role = roleOf(roleId, record)
      patchRoster(groupDid, (r) => ({ ...r, roles: r.roles.some((x) => x.id === roleId) ? r.roles.map((x) => (x.id === roleId ? role : x)) : [...r.roles, role] }))
    },
  )
}

/**
 * Take a role away, unless someone has it. They may have been given it since
 * its sheet opened: they would be left with a role that is gone, and with
 * whatever is made under its name later.
 */
export async function removeRole(groupDid, roleId) {
  return asGroup(
    groupDid,
    'Couldn’t remove the role.',
    async (at) => {
      const problem = roleDeleteProblem(await rosterAgain(at, groupDid), roleId)
      if (problem) refuse(problem)
      await svc.deleteRole(at.client, groupDid, roleId)
    },
    () => patchRoster(groupDid, (r) => ({ ...r, roles: r.roles.filter((x) => x.id !== roleId) })),
  )
}

// ---- rules, as the group ----

/**
 * Make a rule (no rkey), after the others, or change one where it is: `opened`
 * is the draft its editor started from.
 */
export async function saveRule(groupDid, draft, rkey = null, opened = null) {
  return asGroup(
    groupDid,
    'Couldn’t save the rule.',
    async (at) => {
      const { rules } = await rosterAgain(at, groupDid)
      if (!rkey) return svc.putRule(at.client, groupDid, ruleAtTheEnd(draft, rules))
      const rule = rules.find((r) => r.rkey === rkey)
      if (!rule) refuse(REFUSALS.rule)
      return svc.putRule(at.client, groupDid, mergedRule(draft, rule, opened), rkey, rule.others)
    },
    (out) => {
      const rule = ruleOf(`${membersSpaceOf(groupDid)}/${groupDid}/${ATGRP.rule}/${out.rkey}`, out.rkey, out.record)
      patchRoster(groupDid, (r) => ({ ...r, rules: sortedRules([...r.rules.filter((x) => x.rkey !== out.rkey), rule]) }))
    },
  )
}

export async function removeRule(groupDid, rkey) {
  return asGroup(
    groupDid,
    'Couldn’t remove the rule.',
    (at) => svc.deleteRule(at.client, groupDid, rkey),
    () => patchRoster(groupDid, (r) => ({ ...r, rules: r.rules.filter((x) => x.rkey !== rkey) })),
  )
}

/**
 * Put the rules in the order of `rkeys` (utils/atgroups.js#rulesInOrder), in
 * one save: each rule whose number changes is written again, one at a time,
 * with its words as they are by its turn. One that has gone by then isn't put
 * back, and one made meanwhile goes after the others. An order they are
 * already in sends nothing, and none is shown before the last of it is
 * written. Stopped half way, the host holds some of the new numbers, so the
 * ones that landed are kept here and the roster is read again: the list says
 * what members see, not what was asked. That can leave two rules one number,
 * which only their keys put in order here, so the same order asked again is
 * written, not taken as done.
 */
export async function setRuleOrder(groupDid, rkeys) {
  const g = gen
  let rules = []
  let written = 0
  const show = () => patchRoster(groupDid, (r) => ({ ...r, rules: sortedRules(rules) }))
  const saved = await asGroup(
    groupDid,
    'Couldn’t save the order.',
    async (at) => {
      rules = (await rosterAgain(at, groupDid)).rules
      if (rulesStand(rules, rkeys)) return
      for (const { rule, order } of orderRules(rules, rkeys)) {
        if (written) {
          mayGoOn(at)
          rules = (await ownRoster(at, groupDid)).rules
        }
        const now = rules.find((r) => r.rkey === rule.rkey)
        if (!now) continue
        await svc.putRule(at.client, groupDid, { title: now.title, text: now.text, order }, now.rkey, now.others)
        rules = rules.map((r) => (r === now ? { ...now, order } : r))
        written++
      }
    },
    show,
  )
  if (!saved && written && g === gen) {
    changed(groupDid)
    show()
    await loadRoster(groupDid)
  }
  return saved
}

// ---- space policies, as the group ----

/**
 * A space's policy as it is now. One the host doesn't say is a failure, not a
 * space with none: the next change would write every grant away.
 */
async function policyAgain(at, groupDid, space) {
  const policy = await fresh(at, groupDid, () => svc.getSpacePolicy(at.client, groupDid, space))
  if (!policy) throw new Error('The host didn’t say who can use the space.')
  mayGoOn(at)
  return policy
}

const holdPolicy = (groupDid, space, policy) => patchGroup(groupDid, { policies: { ...(state.groups[groupDid]?.policies || {}), [space]: policy } })

/** A space's policy, read as the group (kept in `policies`). */
export async function loadPolicy(groupDid, space, { quiet = false } = {}) {
  const at = bound()
  if (!at || !groupDid) return null
  try {
    const policy = await policyAgain(at, groupDid, space)
    holdPolicy(groupDid, space, policy)
    return policy
  } catch (e) {
    // Quiet: a row's value read in passing (Who can see it), which says nothing when it fails.
    if (quiet || !holds(at)) return null
    if (e?.code === 'GROUP_SESSION_MISSING') patchGroup(groupDid, { session: { signedIn: false, scope: null } })
    fail(e, 'Couldn’t read the space’s settings.')
    return null
  }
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
    'Couldn’t change whether the group can be found.',
    (at) => svc.setDeclaration(at.client, groupDid, listed),
    () => patchGroup(groupDid, { declared: !!listed }),
  )
}

/** Change a space's policy, as `fn` makes the one it has now (read again, whatever is held of it). */
async function changePolicy(groupDid, space, fn, fallback) {
  return asGroup(
    groupDid,
    fallback,
    async (at) => {
      const now = await policyAgain(at, groupDid, space)
      // A sheet that has it open shows what someone else made of it.
      if (state.groups[groupDid]?.policies?.[space]) holdPolicy(groupDid, space, now)
      const next = fn(now)
      await svc.setSpacePolicy(at.client, groupDid, space, next)
      return next
    },
    (next) => holdPolicy(groupDid, space, next),
  )
}

/** Who can read the group's profile (its meta space): anyone, or only its members. */
export async function setProfilePublic(groupDid, publicRead) {
  return changePolicy(groupDid, metaSpaceOf(groupDid), (p) => withPublicRead(p, publicRead), 'Couldn’t change who can see the group.')
}

/**
 * Which roles take part in the group's tracking (read and write its tracker
 * space), from `before`, those shown as doing so. One of the group's own
 * stays: two people may each have taken out the other's.
 */
export async function setTrackingRoles(groupDid, space, roles, before) {
  const ids = state.groups[groupDid]?.roster?.roles.map((r) => r.id)
  const change = (policy) => {
    const next = withRolesTakingPart(policy, roles, before)
    if (!rolesTakingPart(next).some((r) => !ids || ids.includes(r))) refuse(REFUSALS.nobodyTakesPart)
    return next
  }
  return changePolicy(groupDid, space, change, 'Couldn’t change who takes part.')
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
    'Couldn’t take the invite back.',
    (at) => svc.revokeInvite(at.client, groupDid, uri),
    () => patchGroup(groupDid, { sent: (state.groups[groupDid]?.sent || []).filter((i) => i.uri !== uri) }),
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

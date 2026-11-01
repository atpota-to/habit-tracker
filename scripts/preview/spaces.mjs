// The harness's permissioned side (--spaces): the October 29 2026 alpha of
// atproto Spaces on the account's own PDS, the backend's two space endpoints,
// and an Open Social group host, all in memory over
// fixture.mjs#buildSpaceFixture. shoot.mjs routes the fake BFF here;
// check-preview-social.mjs drives the app's own spaceService and spaceStore
// against it.
//
// Where the real backend has a pure function for a decision, this file calls
// that function instead of copying it (loadBackend): the proxy's allow-list
// (backend/api/oauth/proxy.js#checkProxyCall), /spaces/read's request check
// (backend/lib/spaces.js#validateReadRequest), the session's capabilities
// (backend/api/oauth/session.js#buildCapabilities over the typed scope
// lib/config.js#buildOAuthScope asks for), the alpha's grant matching as the
// backend reads it (lib/spaces.js#parseSpaceGrants, grantMatches), and the
// whole group host client (backend/lib/groupHost.js#createGroupHostClient,
// given this file's fake host as its fetch). So a call the real BFF would
// refuse is refused here too, and is a failure of the run.
//
//   /oauth/proxy    every call goes through checkProxyCall first (a
//                   com.atproto.simplespace.* call, gone in the alpha, gets
//                   the real proxy's refusal and is a failure). The space
//                   methods are then answered as the alpha PDS answers them:
//                   com.atproto.space.{createSpace, getSpace, updateSpace,
//                   deleteSpace, listSpaces, putRecord, createRecord,
//                   deleteRecord, getRecord, listRecords, clearRecords} and
//                   com.atproto.memberspace.{putMember, removeMember,
//                   listMembers}, each checked against the space: grants the
//                   session holds (403 ScopeMissingError, as the alpha's
//                   handlers assert them; with grants held, a call they don't
//                   cover is a failure: an unfiltered listSpaces, the personal
//                   type without did = you). Spaces off (no --spaces), every
//                   space method answers 501 MethodNotImplemented, as the real
//                   proxy does.
//   /spaces/read    who may read a space and whose records come back, in the
//                   as-built shape: { space, records, writers, partial,
//                   truncated, writersTruncated, failures: [{ did, code,
//                   collections }] }, or a 200 { space, refused }. With
//                   `record` ({ did, collection, rkey }), that one record
//                   only (getRecord on that writer's host): it, none (a
//                   definite no), or that writer named with a failure. The
//                   codes are the backend's (fixture.mjs#READ_FAILURE_CODES):
//                   a word gives a member one (partial, unheard: unreachable;
//                   timeout; budget), and `cut` stops a space's writer list
//                   before one (writersTruncated; one record of theirs is
//                   'truncated').
//   /groups/host    getActorGroups, getGroup, createSpace, through the real
//                   group host client against the fake host (--groups error
//                   makes the host answer 503; hold and slow are shoot.mjs's,
//                   through groupsDelayMs).
//
// And what the app itself must never do on the wire, each a failure of the
// run (they are the rules the screens and the store keep, checked where the
// data actually goes):
//   - a public record naming a record in a space (the leak rule,
//     utils/spaceUri.js#sameRepo), or a record in one space naming one in
//     another;
//   - making something new (a tracker or a challenge) in an Open Social
//     group its admins opened to anyone, which is never offered as a place
//     for new data (spaceStore#writableGroups leaves it out). Logging to,
//     editing or deleting what you already keep there is no failure: the
//     host lets a member write in their own name whoever may read
//     (`writableBy` decides, not `readableBy`), as the alpha does a
//     memberspace with publicRead (a member with write is still a writer),
//     and the tracker's page says anyone can read it;
//   - an owner-only call (getSpace, updateSpace, deleteSpace, the member
//     calls) on a group someone else made;
//   - a Join (the membership record) into a group you made, or into one that
//     hasn't added you;
//   - a write into a group that is closed to you (deleted, switched off, or
//     not letting you write): the alpha takes it locally and its authority
//     drops it, so nobody would ever see it.

import { createRequire } from 'node:module'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

import { APP_NAME } from '../../src/constants/app.js'
import { GROUP_HOST, HOST_ROLE_ACTIONS, MEMBER_NSID, NS, SPACES_GATES, SPACES_SHUT_GATES, SPACES_VARIANTS, SPACE_NS, buildSpaceFixture, seedWords, spacesWords } from './fixture.mjs'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '../..')

// ---------------------------------------------------------------- the flags

/**
 * `--spaces [words]`, read with lookahead as `--clock` is: the next argument
 * is taken when it is a comma-separated list of words (a target starts with
 * '/' or holds a ':', so the two never meet). Resolves `{ value, take }`:
 * `value` the string the scenario carries ('on' for a bare --spaces, else
 * the words in order, 'refused,lookup-off'), `take` whether the next
 * argument was used. An unknown word, or two gates, is refused.
 *
 * The fixture's words (fixture.mjs#SPACES_VARIANTS): invitee, refused,
 * lookup-off. The gates (SPACES_GATES), what the sign-in or the PDS says,
 * at most one:
 *   not-granted     spaces are on on the server, this session's grant has
 *                   no space: grant (sign out and back in)
 *   signin-refused  the account's sign-in server refused the space grants
 *                   (the session came from the scope fallback)
 *   wildcard        the development grant, space:*?authority=*, which lets
 *                   the app manage every space you own
 *   pds-off         the PDS doesn't serve spaces (every space method 501)
 *   scope           the PDS says the grant doesn't cover the call (403
 *                   ScopeMissingError)
 */
export function parseSpacesArg(next) {
  if (typeof next !== 'string' || !/^[a-z][a-z-]*(,[a-z][a-z-]*)*$/.test(next)) return { value: 'on', take: false }
  const words = spacesWords(next)
  return { value: words.length ? words.join(',') : 'on', take: true }
}

// --groups <mode>[,<mode>]: the group host read misbehaving (with --spaces).
//   error  the host answers 503 to every method (the backend says
//          host-unreachable: the hosted part of Groups fails, Try again;
//          a hosted group's read fails too, its roster unread)
//   hold   no /groups/host answer before the shot (its loading state), and
//          no answer to a hosted group's read (it asks the host first)
//   truncated  the backend reads its page cap of your groups: getActorGroups
//          answers truncated: true (the groups it read, and that there are
//          more than it shows)
//   slow   every /groups/host answer, and a hosted group's read, comes
//          GROUPS_SLOW_MS late (with error: late, then failed), so a Try
//          again's busy state can be shot mid-step (--motion)
// `hold` goes alone (nothing answers, so nothing is late or fails); the
// others combine (error,slow).
export const GROUPS_MODES = ['error', 'hold', 'truncated', 'slow']
export const GROUPS_SLOW_MS = 1500
/** The --groups modes in a value ('error,slow' or a list), as a list. */
export const groupsModes = (groups) => (Array.isArray(groups) ? groups : String(groups || '').split(',')).map((m) => m.trim()).filter(Boolean)
const groupsHas = (groups, mode) => groupsModes(groups).includes(mode)
/** Is this /spaces/read body a read of a hosted group's space (one the backend asks the group host about first)? */
export function readsHostedGroup(postData) {
  try {
    return String(JSON.parse(postData || 'null')?.space || '').split('/')[4] === SPACE_NS.hostedGroup
  } catch {
    return false
  }
}
export function parseGroups(spec) {
  const modes = groupsModes(spec)
  if (!modes.length || modes.some((m) => !GROUPS_MODES.includes(m))) throw new Error(`--groups ${spec}: want ${GROUPS_MODES.join(' | ')}, or a comma-separated few (error,slow)`)
  if (modes.includes('hold') && modes.length > 1) throw new Error(`--groups ${spec}: hold goes alone (nothing answers, so nothing is late or fails)`)
  // In the order GROUPS_MODES lists them, once each, so the file names agree.
  return GROUPS_MODES.filter((m) => modes.includes(m)).join(',')
}

/**
 * How long shoot.mjs holds this BFF request back before answering it, in ms:
 * GROUPS_SLOW_MS for a /groups/host call and a read of a hosted group (the
 * backend asks its host for the roster first) under --groups slow, else 0.
 * `route` is the BFF path ('/groups/host', '/spaces/read'), `postData` the
 * request body.
 */
export function groupsDelayMs(groups, route, postData) {
  if (!groupsHas(groups, 'slow')) return 0
  return route === '/groups/host' || (route === '/spaces/read' && readsHostedGroup(postData)) ? GROUPS_SLOW_MS : 0
}

/**
 * Is this /spaces/read body a read of a group someone else runs (an Open
 * Social group, or an app-made group whose authority isn't `did`)? Those are
 * the reads that tell the app whether a group is open to you
 * (spaceStore#confirmSpace), which --spaces unconfirmed holds until the shot.
 */
export function readsOthersGroup(postData, did) {
  let space = ''
  try {
    space = String(JSON.parse(postData || 'null')?.space || '')
  } catch {
    return false
  }
  const p = parseUri(space)
  if (!p) return false
  return p.type === SPACE_NS.hostedGroup || (p.type === SPACE_NS.group && p.authority !== did)
}

// ------------------------------------------------------- the real backend

let backend = null

/**
 * The backend's pure parts this file calls (it's CommonJS and a Vercel
 * project of its own; nothing it requires at load needs its npm packages).
 * Its config prints a few lines as it loads: kept off the run's output.
 */
export function loadBackend() {
  if (backend) return backend
  const req = createRequire(join(ROOT, 'backend', 'package.json'))
  const keys = ['log', 'info', 'warn']
  const saved = keys.map((k) => console[k])
  for (const k of keys) console[k] = () => {}
  try {
    const config = req('./lib/config.js')
    const spaces = req('./lib/spaces.js')
    const groupHost = req('./lib/groupHost.js')
    const proxy = req('./api/oauth/proxy.js')
    const session = req('./api/oauth/session.js')
    backend = {
      BASE_OAUTH_SCOPE: config.BASE_OAUTH_SCOPE,
      SPACE_COLLECTIONS: config.SPACE_COLLECTIONS,
      buildOAuthScope: config.buildOAuthScope,
      checkProxyCall: proxy.checkProxyCall,
      buildCapabilities: session.buildCapabilities,
      isSpaceNsid: spaces.isSpaceNsid,
      parseSpaceGrants: spaces.parseSpaceGrants,
      grantMatches: spaces.grantMatches,
      validateReadRequest: spaces.validateReadRequest,
      READ_FAILURE_CODES: spaces.READ_FAILURE_CODES,
      validateGroupHostRequest: groupHost.validateGroupHostRequest,
      encodeCursor: groupHost.encodeCursor,
      createGroupHostClient: groupHost.createGroupHostClient,
      GroupHostError: groupHost.GroupHostError,
    }
  } finally {
    keys.forEach((k, i) => (console[k] = saved[i]))
  }
  return backend
}

/**
 * The scope an authorization server grants for the one the backend asks for
 * (lib/config.js#buildOAuthScope, typed): each `space:<type>` grant comes
 * back with its declaration's collections filled in (no `collection=` is
 * asked for) and `self` as the account's DID.
 */
export function grantedScope(did, { groupHosts = [GROUP_HOST.origin] } = {}) {
  const B = loadBackend()
  const requested = B.buildOAuthScope({ spacesEnabled: true, mode: 'typed', groupHosts })
  return requested
    .split(' ')
    .map((v) => {
      const m = /^space:([^?]+)\?(.*)$/.exec(v)
      if (!m) return v
      const q = new URLSearchParams(m[2])
      if (!q.has('authority')) q.set('authority', did)
      for (const c of B.SPACE_COLLECTIONS[m[1]] || []) q.append('collection', c)
      return `space:${m[1]}?${q.toString()}`
    })
    .join(' ')
}

/**
 * The scope this session was granted (what /oauth/session reads with
 * getTokenInfo, and what the fake PDS checks each space call against). With
 * --spaces: the typed space: grants as issued (personal, group, and
 * hostedGroup since a group host is configured), unless a gate word says
 * otherwise: no space: grant at all for not-granted and signin-refused, the
 * space:* grant for wildcard. Without: the base scope (transition:generic,
 * which grants no space access). `spaces` is the scenario's --spaces value.
 */
export function sessionScope(did, { spaces = false } = {}) {
  const B = loadBackend()
  if (!spaces) return B.BASE_OAUTH_SCOPE
  const gate = gateOf(spaces)
  // No space: grant at all: an old session, or the sign-in server's refusal.
  if (gate === 'not-granted' || gate === 'signin-refused') return B.BASE_OAUTH_SCOPE
  const groupHosts = [GROUP_HOST.origin]
  // The wildcard grant names its collections itself, so it comes back as asked.
  return gate === 'wildcard' ? B.buildOAuthScope({ spacesEnabled: true, mode: 'wildcard', groupHosts }) : grantedScope(did, { groupHosts })
}

/**
 * What /oauth/session says this session can do: the backend's own
 * buildCapabilities over sessionScope, with GROUP_HOSTS = opensocial.fyi;
 * without --spaces, spaces off on the server (every capability false).
 */
export function sessionCapabilities(did, { spaces = false } = {}) {
  const B = loadBackend()
  if (!spaces) return B.buildCapabilities({ spacesEnabled: false, grantedScope: B.BASE_OAUTH_SCOPE, userDid: did, groupHosts: [] })
  return B.buildCapabilities({
    spacesEnabled: true,
    grantedScope: sessionScope(did, { spaces }),
    userDid: did,
    groupHosts: [GROUP_HOST.origin],
    spacesRefused: gateOf(spaces) === 'signin-refused',
  })
}

/** The --spaces gate word in a scenario's value, or null. */
export function gateOf(spaces) {
  return spaces && spaces !== true ? spacesWords(spaces).find((w) => SPACES_GATES.includes(w)) || null : null
}

// ----------------------------------------------------------- this device

const LOOKUP_KEY = (did) => `tracker-hosted-lookup-${did}` // state/spaceStore.js#LOOKUP_PREFIX
const CACHE_KEY = (did) => `tracker-spaces-${did}` // state/spaceStore.js#CACHE_PREFIX

/** The spaces this account's PDS lists: the ones it made, and every one it holds a repo in. */
function heldSpaces(sf) {
  const out = new Set(sf.spaces.filter((s) => s.authority === sf.did).map((s) => s.uri))
  for (const [space, byRepo] of Object.entries(sf.repos)) if (byRepo[sf.did]) out.add(space)
  return [...out]
}
const typeOf = (uri) => String(uri).slice(5).split('/')[2] || null

/**
 * The device keys --spaces seeds before the app runs: `{ set: { key: value },
 * remove: [key] }`. The group host lookup is on (`lookup-off`: not set), and
 * the spaces cache (spaceStore's `tracker-spaces-<did>`) is what a returning
 * device holds: the spaces its PDS lists, what the group host last said of
 * its groups and the groups' names, the last refusal of each group closed to
 * you (`refusedBySpace`: a launch knows it before any read), from `cache`
 * (returningDeviceCache; left out, none of that is known yet), and that
 * adding the app to Quarry climbers didn't finish. `cold`: a new device, no
 * cache. `unlisted`: none either (a device that never listed your groups),
 * unless it is a returning one: it kept what it listed before.
 * Under a gate that shuts spaces, none either (they never worked here),
 * unless the device is a returning one (`returning`): it kept what it knew
 * from before.
 */
export function spacesDeviceStorage(sf, { cold = false, cache = null } = {}) {
  const set = {}
  const remove = []
  if (!sf) return { set, remove }
  if (sf.device.lookup) set[LOOKUP_KEY(sf.did)] = 'on'
  else remove.push(LOOKUP_KEY(sf.did))
  const gate = sf.variant.find((w) => SPACES_SHUT_GATES.includes(w))
  // `unlisted`: a device that never listed your groups, so nothing tells it
  // which are yours when this launch's listing fails; a returning one
  // (`returning`, or a word that needs it) kept its cache, as under a gate,
  // and only this launch's listing fails.
  if (cold || (sf.listingFails?.length && !sf.device.returning) || (gate && !sf.device.returning)) remove.push(CACHE_KEY(sf.did))
  else {
    const held = heldSpaces(sf)
    set[CACHE_KEY(sf.did)] = JSON.stringify({
      v: 2,
      supported: true,
      personal: sf.personalUri,
      listed: {
        personal: held.filter((u) => typeOf(u) === SPACE_NS.personal),
        group: held.filter((u) => typeOf(u) === SPACE_NS.group),
        hostedGroup: held.filter((u) => typeOf(u) === SPACE_NS.hostedGroup),
      },
      hostedByDid: cache?.hostedByDid || {},
      stuck: [...new Set([...(cache?.stuck || []), ...sf.device.stuck])],
      labelsBySpace: cache?.labelsBySpace || {},
      refusedBySpace: cache?.refusedBySpace || {},
    })
  }
  return { set, remove }
}

/**
 * The fixture a returning device's seeds are made over: this one less the
 * words for what this launch's reads meet and a gate that shuts spaces
 * (fixture.mjs#seedWords). The device last saw everything answer.
 */
function seedFixtureOf(sf) {
  const words = seedWords(sf.variant.join(','))
  if (words.join(',') === sf.variant.join(',')) return sf
  return buildSpaceFixture(sf.did, sf.now ? new Date(sf.now) : new Date(), { variant: words.join(',') })
}

// One seed at a time: it borrows the process's fetch and localStorage and
// the app's spaceStore, a module singleton.
let seeding = Promise.resolve()
const seeds = new Map()
function seedOnce(key, run) {
  if (!seeds.has(key)) {
    const p = seeding.then(run)
    seeding = p.catch(() => {})
    seeds.set(key, p)
  }
  return seeds.get(key)
}

/**
 * What a device that last saw everything answer has cached (the store's own
 * `tracker-spaces-<did>`, parsed): the app's own spaceStore, run once in
 * this process against a world of its own over the seed fixture, boots and
 * asks the group host, as a visit before this one did. Kept per seed
 * fixture. Null when the store wrote nothing.
 */
export function returningDeviceCache(sf, self) {
  const seed = seedFixtureOf(sf)
  return seedOnce(`cache:${seed.variant.join(',')}`, () => seedCache(seed, self))
}

/**
 * What a returning device's store snapshot holds of your records in your
 * spaces (`returning`, and each word in fixture.mjs#SPACES_RETURNING):
 * `{ trackers, entriesByTracker, folders, challenges, participations }`,
 * every space your PDS lists read with the app's own
 * spaceService#loadSpaceBundle against a world of its own over the seed
 * fixture, as the store's merge folds them in (trackerStore#mergeSpaceData).
 * Null for a device that isn't a returning one, or when nothing was read.
 */
export function returningDeviceRecords(sf, self) {
  if (!sf?.device?.returning) return Promise.resolve(null)
  const seed = seedFixtureOf(sf)
  return seedOnce(`records:${seed.variant.join(',')}`, () => seedRecords(seed, self))
}

/**
 * The store snapshot (`tracker-cache-v2-<did>`, before JSON) with this
 * device's space side laid in: the clock it has running on a space tracker
 * (`clock`: the snapshot's runningTimer, as trackerStore#isLocalClock keeps
 * it, the one clock), and `records` (returningDeviceRecords) folded in, the
 * trackers newest first as the store sorts them. The snapshot as it was
 * when there is nothing to add.
 */
export function spacesSnapshot(snapshot, sf, records = null) {
  if (!snapshot || !sf) return snapshot
  const clock = sf.device?.clock || null
  if (!clock && !records) return snapshot
  const out = { ...snapshot }
  if (clock) out.runningTimer = { ...clock }
  if (records) {
    out.trackers = [...(snapshot.trackers || []), ...records.trackers].sort(byNewest)
    out.entriesByTracker = { ...(snapshot.entriesByTracker || {}), ...records.entriesByTracker }
    out.folders = [...(snapshot.folders || []), ...records.folders]
    out.challenges = [...(snapshot.challenges || []), ...records.challenges]
    out.participations = [...(snapshot.participations || []), ...records.participations]
  }
  return out
}
// trackerStore#byNewest.
const byNewest = (a, b) => String(b.value?.updatedAt || b.value?.createdAt || '').localeCompare(String(a.value?.updatedAt || a.value?.createdAt || ''))

/**
 * Run `fn({ client, store, svc, mem })` with the process's fetch answered by
 * a world over `sf` (as the browser reaches the fake BFF) and its
 * localStorage an in-memory map, then give both back. `client` is the app's
 * BackendOAuthClient for the account, `store` its spaceStore (reset before
 * and after), `svc` its spaceService.
 */
async function withSeedWorld(sf, self, fn) {
  const [{ BackendOAuthClient, normalizeCapabilities }, store, svc] = await Promise.all([
    import(pathToFileURL(join(ROOT, 'oauth-client-backend.js')).href),
    import(pathToFileURL(join(ROOT, 'src', 'state', 'spaceStore.js')).href),
    import(pathToFileURL(join(ROOT, 'src', 'services', 'spaceService.js')).href),
  ])
  const did = sf.did
  const world = makeSpacesWorld(sf, { self })
  const mem = new Map(sf.device.lookup ? [[LOOKUP_KEY(did), 'on']] : [])
  const saved = { fetch: globalThis.fetch, storage: Object.getOwnPropertyDescriptor(globalThis, 'localStorage') }
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true,
    writable: true,
    value: { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k), clear: () => mem.clear() },
  })
  // The fake BFF's three routes, as the browser reaches them.
  globalThis.fetch = async (url, init = {}) => {
    const u = new URL(url)
    const route = u.pathname.slice(BFF_ROUTE.length)
    let r
    if (route === '/oauth/proxy') {
      let body = {}
      try {
        body = JSON.parse(init.body || '{}')
      } catch {}
      const headers = init.headers || {}
      r = world.proxy(headers['X-XRPC-Method'] || headers['x-xrpc-method'], { http: init.method || 'GET', params: Object.fromEntries(u.searchParams.entries()), body }) || ok({})
    } else if (route === '/spaces/read') r = world.read(init.body)
    else if (route === '/groups/host') r = await world.groupHost(init.body)
    else r = ok({})
    return new Response(r.body, { status: r.status, headers: { 'content-type': 'application/json' } })
  }
  try {
    const client = Object.assign(Object.create(BackendOAuthClient.prototype), {
      backendUrl: `https://seed.preview.test${BFF_ROUTE}`,
      sessionToken: 'preview-seed',
      userDid: did,
      session: { did },
      capabilities: normalizeCapabilities(sessionCapabilities(did, { spaces: sf.variant.join(',') || 'on' })),
      offline: false,
      needsSignIn: false,
      signInReason: null,
      _listeners: new Set(),
    })
    client.agent = client._buildAgent()
    store.resetSpaces()
    return await fn({ client, store, svc, mem })
  } catch {
    return null
  } finally {
    store.resetSpaces()
    globalThis.fetch = saved.fetch
    if (saved.storage) Object.defineProperty(globalThis, 'localStorage', saved.storage)
    else delete globalThis.localStorage
  }
}

function seedCache(sf, self) {
  return withSeedWorld(sf, self, async ({ client, store, mem }) => {
    await store.initSpaces(client, sf.did)
    await store.refreshHosted()
    // The groups' names, read from inside them as Groups would.
    await Promise.all(store.getSpaceState().groups.filter((g) => g.kind === 'own').map((g) => store.loadSpaceLabel(g.uri).catch(() => null)))
    // Each group someone else runs that you hold records in was read once
    // (spaceStore#confirmSpace), as a visit before this one did: a closed
    // one's refusal is in the cache.
    await Promise.all(store.allSpaceUris().map((uri) => store.confirmSpace(uri).catch(() => null)))
    const raw = mem.get(CACHE_KEY(sf.did))
    return raw ? JSON.parse(raw) : null
  })
}

function seedRecords(sf, self) {
  return withSeedWorld(sf, self, async ({ client, svc }) => {
    const out = { trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [] }
    for (const uri of heldSpaces(sf)) {
      const b = await svc.loadSpaceBundle(client.agent, sf.did, uri)
      out.trackers.push(...b.trackers)
      Object.assign(out.entriesByTracker, b.entriesByTracker)
      out.folders.push(...b.folders)
      out.challenges.push(...b.challenges)
      out.participations.push(...b.participations)
    }
    out.trackers.sort(byNewest)
    return out.trackers.length || out.folders.length ? out : null
  })
}
const BFF_ROUTE = '/__bff'

// ------------------------------------------------------------- the world

const json = (body, status = 200) => ({
  status,
  contentType: 'application/json',
  headers: { 'cache-control': 'no-store' },
  body: JSON.stringify(body),
})
const ok = (data) => json({ success: true, data })
// The BFF relays a PDS's XRPC error as { success: false, error, code } with
// the PDS's status (backend/api/oauth/proxy.js#sendXrpcError).
const xerr = (status, code, error) => json({ success: false, error, code }, status)

const POLICY_TYPES = ['com.atproto.personalspace.policy', 'com.atproto.memberspace.policy', 'com.atproto.managedspace.policy']
const MEMBER_POLICY = 'com.atproto.memberspace.policy'
const B32 = '234567abcdefghijklmnopqrstuvwxyz'
const tidOf = (n) => {
  let v = (BigInt(1_790_000_000_000_000 + n) << 10n) | 512n
  let s = ''
  for (let i = 0; i < 13; i++) {
    s = B32[Number(v & 31n)] + s
    v >>= 5n
  }
  return s
}
const toRkey = (d) => String(d).replace('%3A', ':') // utils/spaceUri.js#didToRecordKey
const parseUri = (uri) => {
  const [authority, marker, type, skey] = String(uri || '').slice(5).split('/')
  return marker === 'space' ? { authority, type, skey } : null
}
const MEMBERSHIP_NSID = 'to.atpota.tracker.membership'
// The records that take a space as a place for new data: a tracker of any
// substrate, and a challenge (what New tracker, Duplicate, joining by copy
// and Start something together make).
const PLACE_COLLECTIONS = new Set(['number', 'time', 'list', 'dataset', 'game', 'project', 'challenge'].map((c) => `${NS}.${c}`))

// Every space a value names, each as its space,
// at://<authority>/space/<type>/<skey>: as an at:// URI, URL-encoded in a
// link (a group's page, ?group=at%3A%2F%2F…), or as a record's permalink in
// a link (/space/<authority>/<type>/<skey>/…, utils/permalinks.js).
const SPACE_URI_RE = /at:\/\/([A-Za-z0-9:._%-]+)\/space\/([A-Za-z0-9.-]+)\/([A-Za-z0-9._:~-]+)/g
const SPACE_PATH_RE = /\/space\/(did:[a-z]+:[A-Za-z0-9._:%-]+)\/([A-Za-z][A-Za-z0-9-]*(?:\.[A-Za-z0-9-]+)+)\/([A-Za-z0-9._:~-]+)/g
export function spacesNamed(value) {
  let text = ''
  try {
    text = JSON.stringify(value) ?? ''
  } catch {}
  const plain = text.replace(/at%3A%2F%2F[^"&\s\\]*/gi, (m) => {
    try {
      return decodeURIComponent(m)
    } catch {
      return m
    }
  })
  const out = new Set()
  for (const m of plain.matchAll(SPACE_URI_RE)) out.add(`at://${m[1]}/space/${m[2]}/${m[3]}`)
  for (const m of plain.matchAll(SPACE_PATH_RE)) out.add(`at://${m[1].replace(/%3A/gi, ':')}/space/${m[2]}/${m[3]}`)
  return [...out]
}

// A group host's read gate, as the reference host decides it
// (packages/lexicon/src/access.ts#canRead): `public` is anyone, else a role
// the reader holds.
const canRead = (readableBy, roles) => Array.isArray(readableBy) && (readableBy.includes('public') || roles.some((r) => readableBy.includes(r)))
// And who may write in their own name (#canWriteOwn): absent is any member.
const canWriteOwn = (writableBy, roles) => (!Array.isArray(writableBy) || writableBy.length === 0 ? roles.length > 0 : writableBy.includes('public') || roles.some((r) => writableBy.includes(r)))

/**
 * The permissioned side for one browser context: `{ on, proxy, read,
 * groupHost, profiles, inspect }`.
 *
 *   proxy(xrpc, { http, params, body })   /oauth/proxy: a response, or null
 *                                         for a method that isn't a space one
 *                                         (the caller's own PDS answers it)
 *   read(postData)                        /spaces/read: a response
 *   groupHost(postData)                   /groups/host: a promise of a response
 *   profiles                              [{ did, handle, displayName }] for
 *                                         getProfiles
 *
 * `sf` null is a server with spaces off. `self` is the signed-in account
 * ({ did, handle, displayName }); `groups` the --groups mode; `onProblem(m)`
 * hears every call the real backend would refuse, every call the alpha
 * doesn't have, and every one the header's rules forbid. Writes land and
 * read back, per context.
 */
export function makeSpacesWorld(sf, { self, groups = null, onProblem = () => {} } = {}) {
  const B = loadBackend()
  const did = self?.did || sf?.did
  const on = !!sf
  // pds-off, scope: the PDS's answer to every space method.
  const gate = sf ? sf.variant.find((w) => SPACES_GATES.includes(w)) || null : null
  // The space: grants the session holds (none under not-granted and
  // signin-refused: transition:generic grants no space access).
  const grants = sf ? B.parseSpaceGrants(sessionScope(did, { spaces: sf.variant.join(',') || 'on' })) : []
  const granted = grants.length > 0
  // --spaces partial, unheard, timeout, budget: the members a read across
  // members brings nothing of, and the code it names each with.
  const readFails = new Map(Object.entries(sf?.readFails || {}))
  // --spaces cut: the writers a space's listing stops before.
  const writersCut = (space) => new Set(sf?.writersCut?.[space] || [])
  let seq = 0
  // --spaces unreachable, unreachable-entries, capped: what your PDS answers
  // a read of your own records in your private space (fixture ownReads).
  const own = sf?.ownReads || null
  const ownReadFails = (space, collection) => {
    if (!own || space !== own.space) return null
    if (own.failing === 'all') return 'unreachable'
    return Array.isArray(own.failing) && own.failing.includes(collection) ? 'unreachable-entries' : null
  }
  const ownReadEndless = (space, collection) => !!own && space === own.space && Array.isArray(own.endless) && own.endless.includes(collection)
  // How many pages of an endless listing were asked for, per collection.
  const endlessPages = new Map()
  // --spaces unlisted: the space types whose listSpaces your PDS answers 502.
  const listingFails = new Set(sf?.listingFails || [])

  // space → repo → collection → Map(rkey → row); `repos` says who holds a
  // repo in a space (one stays after clearRecords, as a PDS keeps listing it).
  const data = new Map()
  const repos = new Map()
  const K = (s, d, c) => `${s}\u0000${d}\u0000${c}`
  const col = (s, d, c) => {
    const k = K(s, d, c)
    if (!data.has(k)) data.set(k, new Map())
    if (!repos.has(s)) repos.set(s, new Set())
    repos.get(s).add(d)
    return data.get(k)
  }
  // A read or a delete holds no repo: it never makes anyone a writer.
  const peek = (s, d, c) => data.get(K(s, d, c)) || new Map()
  const rowsOf = (s, d, c = null) => {
    const out = []
    for (const [k, m] of data) {
      const [sp, rd, cc] = k.split('\u0000')
      if (sp === s && rd === d && (!c || cc === c)) out.push(...m.values())
    }
    return out
  }
  // The spaces made on a PDS (any authority) and the app-made groups' member lists.
  const registry = new Map()
  const members = new Map()
  // The spaces this account's PDS lists: made here, or written into.
  const held = new Set()
  if (sf) {
    for (const [space, byRepo] of Object.entries(sf.repos)) {
      for (const [repoDid, byCol] of Object.entries(byRepo)) {
        for (const [c, rows] of Object.entries(byCol)) for (const r of rows) col(space, repoDid, c).set(r.rkey, { ...r })
      }
    }
    for (const s of sf.spaces) registry.set(s.uri, { ...s, deleted: !!s.deleted })
    for (const [u, list] of Object.entries(sf.members)) members.set(u, list.map((m) => ({ ...m })))
    for (const u of heldSpaces(sf)) held.add(u)
  }
  const host = makeGroupHost(sf, { self, groups })

  const write = (s, d, c, rkey, value) => {
    const row = { rkey, cid: `bafyreipreviewspace${(++seq).toString(36)}`, collection: c, value }
    col(s, d, c).set(rkey, row)
    if (d === did) held.add(s)
    return row
  }
  const publishOf = (uri) => registry.get(uri)?.policy?.$type === MEMBER_POLICY && registry.get(uri)?.policy?.publishMembers === true
  const existing = (space) => {
    const s = registry.get(space)
    return s && !s.deleted ? s : null
  }

  // The alpha's grant check (auth.credentials.permissions.assertSpace*): a
  // refusal, or null. With grants held, a call they don't cover is the app's
  // (or the scope it asks for) and fails the run.
  function scopeRefusal(nsid, target) {
    if (grants.some((g) => B.grantMatches(g, target, did))) return null
    const want = target.manage ? `manage=${target.manage}` : `action=${target.action}${target.collection ? `&collection=${target.collection}` : ''}`
    const scope = `space:${target.type}?authority=${target.authority}&skey=${target.skey}&${want}`
    if (granted) onProblem(`${nsid}: the sign-in's space: grants don't cover ${scope} (the alpha answers 403 ScopeMissingError)`)
    return xerr(403, 'ScopeMissingError', `Missing required scope "${scope}"`)
  }
  // assertSpaceOwner: the space's authority is the caller, on the caller's
  // own PDS (someone else's space isn't even held there).
  function ownerRefusal(nsid, space) {
    if (parseUri(space)?.authority === did) return null
    onProblem(`${nsid} on ${space}: only whoever made a group may do that, and the app offered it to someone else (the alpha answers NotSpaceOwner)`)
    return xerr(400, 'NotSpaceOwner', 'Not the space owner')
  }

  // Would the space's authority take this write from you? A write into
  // someone else's space is accepted locally whatever the answer (the
  // alpha), so a refused one is a write nobody will ever see.
  function writeGoesNowhere(space, collection) {
    const ref = parseUri(space)
    if (!ref || ref.authority === did) return null
    if (ref.type === SPACE_NS.hostedGroup) {
      const g = host.byDid.get(ref.authority)
      if (!g) return 'its group is on no host the app knows'
      if (g.deactivated) return 'the group is switched off'
      if (!host.isMember(g, did)) return "the group's host doesn't list you as a member"
      const entry = g.spaces.find((x) => x.uri === space)
      if (!entry) return "the app isn't added to that group"
      if (!canWriteOwn(entry.writableBy, host.rolesOf(g, did))) return "the group doesn't let your roles write there"
      return null
    }
    const s = registry.get(space)
    if (!s) return 'no such group'
    if (s.deleted) return 'its owner deleted it'
    if (s.refuse) return `its server refuses this app (${s.refuse})`
    const me = (members.get(space) || []).find((m) => m.did === did)
    if (!me) return collection === MEMBERSHIP_NSID ? "its owner hasn't added you" : "its owner hasn't added you, or took you off"
    if (me.write === false) return "its owner doesn't let you write"
    return null
  }

  // What the app must never write into a space (the header's rules).
  function checkSpaceWrite(nsid, a) {
    const ref = parseUri(a.space)
    if (!ref) return
    const where = `${nsid} ${a.collection}/${a.rkey || '(new)'} into ${a.space}`
    // The leak rule, between spaces: a record names only its own space.
    for (const other of spacesNamed(a.record)) {
      if (other !== a.space) onProblem(`${where} names ${other}: a record in one space must never name one in another (utils/spaceUri.js#sameRepo)`)
    }
    // An open group is never offered as a place for new data: a new tracker
    // or challenge there is the app's mistake. A log, an edit or a delete on
    // what you already keep there isn't (the host takes a member's write
    // whoever may read it, and the page says anyone can).
    if (ref.type === SPACE_NS.hostedGroup && !a.exists && PLACE_COLLECTIONS.has(a.collection)) {
      const entry = host.byDid.get(ref.authority)?.spaces.find((x) => x.uri === a.space)
      if (entry?.readableBy?.includes('public')) onProblem(`${where}: its admins opened that group to anyone, so it's never offered as a place for new data`)
    }
    if (a.collection === MEMBERSHIP_NSID && ref.authority === did) onProblem(`${where}: a Join into a group you made (its owner is always in it)`)
    const why = writeGoesNowhere(a.space, a.collection)
    if (why) onProblem(`${where}: ${why}, so its authority drops the write and nobody sees it`)
  }

  const page = (list, { limit, cursor }, max, dflt) => {
    const n = Math.max(1, Math.min(max, Number(limit) || dflt))
    const start = cursor ? Number(cursor) || 0 : 0
    const items = list.slice(start, start + n)
    return { items, cursor: start + n < list.length ? String(start + n) : undefined }
  }

  // The alpha PDS, as the signed-in account (OAuth): its own repos only.
  function pds(nsid, a) {
    if (gate === 'pds-off') return xerr(501, 'MethodNotImplemented', `${nsid} is not implemented`)
    if (gate === 'scope') return xerr(403, 'ScopeMissingError', `Missing required scope for ${nsid}`)
    const ref = parseUri(a.space)
    switch (nsid) {
      case 'com.atproto.space.listSpaces': {
        // No one space to check against, so the filters are the target: an
        // unfiltered listing, or one wider than a grant's authority, needs
        // space:*?authority=* (the alpha's listSpaces.js).
        const refusal = scopeRefusal(nsid, { type: a.spaceType ?? '*', authority: a.did ?? '*', skey: '*', action: 'read_self' })
        if (refusal) return refusal
        // --spaces unlisted: the listing of your groups doesn't answer (a
        // 502, as the BFF relays one: transient, so spaceStore's ownListing
        // is 'error' and nothing it never listed is called gone).
        if (listingFails.has(a.spaceType)) return xerr(502, 'UpstreamFailure', `preview --spaces unlisted: the PDS didn't answer listSpaces for ${a.spaceType}`)
        const list = [...held].filter((u) => {
          const p = parseUri(u)
          const r = registry.get(u)
          return p && p.type === a.spaceType && (!a.did || p.authority === a.did) && !(r?.deleted && r.authority === did)
        })
        const { items, cursor } = page(list, a, 100, 50)
        return ok({ spaces: items.map((uri) => ({ uri })), ...(cursor ? { cursor } : {}) })
      }
      case 'com.atproto.space.getSpace': {
        const refusal = scopeRefusal(nsid, { ...ref, action: 'read_self' }) || ownerRefusal(nsid, a.space)
        if (refusal) return refusal
        const s = existing(a.space)
        return s ? ok({ uri: s.uri, policy: s.policy }) : xerr(400, 'SpaceNotFound', 'Space not found')
      }
      case 'com.atproto.space.createSpace': {
        const skey = a.skey || tidOf(++seq)
        const refusal = scopeRefusal(nsid, { type: a.spaceType, authority: did, skey, manage: 'create' })
        if (refusal) return refusal
        const uri = `at://${did}/space/${a.spaceType}/${skey}`
        // A deleted space has no policy left, so it can be made again.
        if (existing(uri)) return xerr(400, 'SpaceAlreadyExists', 'Space already exists')
        if (!POLICY_TYPES.includes(a.policy?.$type)) return xerr(400, 'UnsupportedPolicy', 'Unsupported space policy')
        registry.set(uri, { uri, type: a.spaceType, skey, authority: did, policy: { ...a.policy }, deleted: false })
        if (a.policy.$type === MEMBER_POLICY) members.set(uri, [])
        held.add(uri)
        return ok({ uri })
      }
      case 'com.atproto.space.updateSpace': {
        const refusal = scopeRefusal(nsid, { ...ref, manage: 'update' }) || ownerRefusal(nsid, a.space)
        if (refusal) return refusal
        const space = existing(a.space)
        if (!space) return xerr(400, 'SpaceNotFound', 'Space not found')
        if (!POLICY_TYPES.includes(a.policy?.$type)) return xerr(400, 'UnsupportedPolicy', 'Unsupported space policy')
        // Another kind of policy drops the member list (and its records).
        if (a.policy.$type !== space.policy.$type) {
          members.delete(space.uri)
          peek(space.uri, did, MEMBER_NSID).clear()
        }
        space.policy = { ...a.policy }
        return ok({})
      }
      case 'com.atproto.space.deleteSpace': {
        const refusal = scopeRefusal(nsid, { ...ref, manage: 'delete' }) || ownerRefusal(nsid, a.space)
        if (refusal) return refusal
        const space = registry.get(a.space)
        if (!space) return xerr(400, 'SpaceNotFound', 'Space not found')
        if (space.deleted) return ok({})
        // Tombstoned; the owner's own repo in it and its member list go,
        // members' repos stay (unreadable: nobody gets a credential).
        space.deleted = true
        for (const k of [...data.keys()]) if (k.startsWith(`${space.uri}\u0000${did}\u0000`)) data.delete(k)
        repos.get(space.uri)?.delete(did)
        members.set(space.uri, [])
        return ok({})
      }
      case 'com.atproto.space.clearRecords': {
        // Every record of yours there (delete on each collection present);
        // the published policy and member records stay in an authority's
        // own repo.
        const mine = ref?.authority === did
        const kept = (c) => mine && (c === MEMBER_NSID || c === 'com.atproto.space.policy')
        const present = []
        for (const [k, m] of data) {
          const [sp, rd, c] = k.split('\u0000')
          if (sp === a.space && rd === did && m.size && !kept(c)) present.push([c, m])
        }
        for (const [c] of present) {
          const refusal = scopeRefusal(nsid, { ...ref, action: 'delete', collection: c })
          if (refusal) return refusal
        }
        for (const [, m] of present) m.clear()
        return ok({})
      }
      case 'com.atproto.space.createRecord':
      case 'com.atproto.space.putRecord': {
        // Written by the PDS (publishPolicy, publishMembers), never directly.
        if (a.collection === MEMBER_NSID || a.collection === 'com.atproto.space.policy') return xerr(400, 'InvalidRequest', `${a.collection} is written by the PDS`)
        const rkey = a.rkey || tidOf(++seq)
        const exists = peek(a.space, did, a.collection).has(rkey)
        const refusal = scopeRefusal(nsid, { ...ref, action: nsid.endsWith('putRecord') && exists ? 'update' : 'create', collection: a.collection })
        if (refusal) return refusal
        // Your own space has to be made first; someone else's is written
        // locally (the authority decides whether it counts).
        if (ref?.authority === did && !existing(a.space)) return xerr(400, 'SpaceNotFound', 'Space not found')
        if (nsid.endsWith('createRecord') && exists) return xerr(400, 'RecordAlreadyExists', 'Record already exists')
        checkSpaceWrite(nsid, { ...a, rkey, exists })
        const row = write(a.space, did, a.collection, rkey, a.record)
        return ok({ uri: `${a.space}/${did}/${a.collection}/${rkey}`, cid: row.cid, validationStatus: 'unknown' })
      }
      case 'com.atproto.space.deleteRecord': {
        const refusal = scopeRefusal(nsid, { ...ref, action: 'delete', collection: a.collection })
        if (refusal) return refusal
        // Idempotent: a record that isn't there changes nothing.
        peek(a.space, did, a.collection).delete(a.rkey)
        return ok({})
      }
      case 'com.atproto.space.getRecord': {
        if (a.repo !== did) return xerr(400, 'RepoNotFound', `Could not find repo for DID: ${a.repo}`)
        const refusal = scopeRefusal(nsid, { ...ref, action: 'read_self' })
        if (refusal) return refusal
        const row = peek(a.space, did, a.collection).get(a.rkey)
        if (!row) return xerr(400, 'RecordNotFound', `Could not locate record: ${a.space}/${did}/${a.collection}/${a.rkey}`)
        return ok({ uri: `${a.space}/${did}/${a.collection}/${row.rkey}`, cid: row.cid, value: row.value })
      }
      case 'com.atproto.space.listRecords': {
        if (a.repo !== did) return xerr(400, 'RepoNotFound', `Could not find repo for DID: ${a.repo}`)
        const refusal = scopeRefusal(nsid, { ...ref, action: 'read_self' })
        if (refusal) return refusal
        // --spaces unreachable, unreachable-entries: your PDS doesn't answer
        // a read of your records in your private space (a 503, as the BFF
        // relays one: transient, so the store keeps what it held).
        const failing = ownReadFails(a.space, a.collection)
        if (failing) return xerr(503, 'UpstreamFailure', `preview --spaces ${failing}: the PDS didn't answer`)
        // The alpha's answer carries no `uri`: the caller builds it.
        const rows = rowsOf(a.space, did, a.collection || null)
        if (a.reverse === 'true' || a.reverse === true) rows.reverse()
        const { items, cursor } = page(rows, a, 1000, 50)
        // --spaces capped: the listing never ends. Each answer hands back a
        // fresh cursor, past the records too (empty pages), so a reader
        // stops only at its own page cap (spaceService#SPACE_LIST_MAX_PAGES).
        const endless = ownReadEndless(a.space, a.collection)
        const next = endless ? String((Number(a.cursor) || 0) + Math.max(1, Math.min(1000, Number(a.limit) || 50))) : cursor
        if (endless) endlessPages.set(a.collection, (endlessPages.get(a.collection) || 0) + 1)
        return ok({ records: items.map((r) => ({ collection: r.collection, rkey: r.rkey, cid: r.cid, value: r.value })), ...(next ? { cursor: next } : {}) })
      }
      case 'com.atproto.memberspace.putMember':
      case 'com.atproto.memberspace.removeMember':
      case 'com.atproto.memberspace.listMembers': {
        const list = nsid.endsWith('listMembers')
        const refusal = scopeRefusal(nsid, { ...ref, ...(list ? { action: 'read_self' } : { manage: 'update' }) }) || ownerRefusal(nsid, a.space)
        if (refusal) return refusal
        const space = existing(a.space)
        if (!space) return xerr(400, 'SpaceNotFound', 'Space not found')
        if (space.policy?.$type !== MEMBER_POLICY) return xerr(400, 'PolicyMismatch', 'The space is not a memberspace')
        const current = members.get(space.uri) || []
        if (list) {
          const { items, cursor } = page(current, a, 1000, 100)
          return ok({ members: items.map((m) => ({ did: m.did, read: m.read, write: m.write })), ...(cursor ? { cursor } : {}) })
        }
        if (nsid.endsWith('putMember')) {
          const m = { did: a.did, read: a.read !== false, write: a.write !== false }
          members.set(space.uri, [...current.filter((x) => x.did !== a.did), m])
          if (publishOf(space.uri)) write(space.uri, did, MEMBER_NSID, toRkey(a.did), { $type: MEMBER_NSID, read: m.read, write: m.write })
        } else {
          members.set(space.uri, current.filter((x) => x.did !== a.did))
          peek(space.uri, did, MEMBER_NSID).delete(toRkey(a.did))
        }
        return ok({})
      }
      default:
        onProblem(`${nsid}: the fake PDS has no answer for it`)
        return xerr(501, 'MethodNotImplemented', `${nsid} is not implemented`)
    }
  }

  // A public record (the account's own repo) never names a space: the leak
  // rule. A link to a group's page counts (its address is the space's).
  function checkPublicWrite(xrpc, body) {
    if (!/^com\.atproto\.repo\.(createRecord|putRecord)$/.test(xrpc) || !body?.record) return
    const named = spacesNamed(body.record)
    if (named.length) onProblem(`${xrpc} ${body.collection}/${body.rkey || '(new)'} is public and names ${named.join(', ')}: a public record must never name a space (utils/spaceUri.js#sameRepo)`)
  }

  function proxy(xrpc, { http = 'GET', params = {}, body = {} } = {}) {
    const verb = String(http || 'GET').toUpperCase()
    const verdict = B.checkProxyCall({ nsid: xrpc, httpMethod: verb, query: verb === 'GET' ? params : {}, body: verb === 'GET' ? null : body, userDid: did, spacesEnabled: on })
    // Gone in the October 29 alpha: a failure whatever the proxy says to it.
    if (/^com\.atproto\.simplespace\./.test(xrpc)) {
      onProblem(`called ${xrpc}, which the October 29 alpha doesn't have (the real proxy answers ${verdict.status} ${verdict.code})`)
      return xerr(verdict.status, verdict.code, verdict.error)
    }
    if (!verdict.ok) {
      // Spaces off on the server: what the real proxy answers a space
      // method (a queued private write is held, not dropped). Not a failure.
      if (!(verdict.code === 'MethodNotImplemented' && !on)) onProblem(`${verb} ${xrpc}: the real BFF refuses it (${verdict.status} ${verdict.code}: ${verdict.error})`)
      return xerr(verdict.status, verdict.code, verdict.error)
    }
    if (verdict.kind !== 'space') {
      if (verb === 'POST') checkPublicWrite(xrpc, body)
      return null
    }
    return pds(xrpc, verb === 'GET' ? params : body)
  }

  // ---- /spaces/read (backend/api/spaces/read.js, lib/spaces.js#readSpace) ----
  const refused = (space, code) => ok({ space, refused: code })
  // The delegation token from your own PDS comes first in every read
  // (getDelegationToken needs a `read` grant on the space): its refusal.
  function delegationRefusal(req) {
    if (gate === 'pds-off') return 'unsupported'
    if (gate === 'scope') return 'scope'
    const target = { ...parseUri(req.space), action: 'read' }
    if (grants.some((g) => B.grantMatches(g, target, did))) return null
    if (granted) onProblem(`/spaces/read ${req.space}: the sign-in's space: grants don't cover reading it (the backend says scope)`)
    return 'scope'
  }
  function read(postData) {
    if (!on) return json({ success: false, code: 'not_configured', error: 'Spaces are off on this server' }, 404)
    let body = null
    try {
      body = JSON.parse(postData || 'null')
    } catch {}
    const req = B.validateReadRequest(body)
    if (!req.ok) {
      onProblem(`/spaces/read: the real backend refuses the request (400 bad-request: ${req.error})`)
      return json({ success: false, code: 'bad-request', error: req.error }, 400)
    }
    let writers
    let alsoRead = []
    // A hosted group's current roster filters its writers (the backend's
    // allowWriter); an app-made group has none.
    let onRoster = () => true
    if (req.type === SPACE_NS.hostedGroup) {
      // The group's roster from its host first (lib/groupHost.js#rosterFor),
      // before any token goes out: never "everyone" when it can't be read,
      // and a host that fails is an error, not "unknown".
      if (groupsHas(groups, 'error')) return json({ success: false, code: 'host-unreachable' }, 502)
      const g = host.byDid.get(req.authority)
      if (!g) return refused(req.space, 'unknown-host')
      if (g.deactivated) return refused(req.space, 'deactivated')
      if (!host.isMember(g, did)) return refused(req.space, 'not-member')
      const token = delegationRefusal(req)
      if (token) return refused(req.space, token)
      // The credential: the host refuses one (SpaceNotFound) for a space it
      // has no access record for, or whose readers don't include you.
      const entry = g.spaces.find((s) => s.uri === req.space)
      if (!entry || !canRead(entry.readableBy, host.rolesOf(g, did))) return refused(req.space, 'not-member')
      const roster = new Set(g.members.map((m) => m.did))
      onRoster = (d) => roster.has(d)
      writers = [...(repos.get(req.space) || [])].filter(onRoster)
    } else {
      const token = delegationRefusal(req)
      if (token) return refused(req.space, token)
      const s = registry.get(req.space)
      if (!s) return refused(req.space, 'not-member')
      if (s.deleted) return refused(req.space, 'deleted')
      // --spaces unopenable: a group this app can't open (its server's own refusal).
      if (s.refuse) return refused(req.space, s.refuse)
      const list = members.get(req.space) || []
      const me = list.find((m) => m.did === did)
      if (s.authority !== did && !(me && me.read !== false)) return refused(req.space, 'not-member')
      // A writer is the authority or a member who may write (removeMember
      // takes the writer entry too).
      const may = (d) => d === s.authority || list.some((m) => m.did === d && m.write !== false)
      writers = [...(repos.get(req.space) || [])].filter(may)
      alsoRead = [s.authority]
    }
    // --spaces cut: the authority's writer listing stops before these (as
    // when it lists more than the backend reads, lib/spaces.js#MAX_WRITERS):
    // `writersTruncated`, and they are neither read nor named.
    const cut = writersCut(req.space)
    const writersTruncated = writers.some((d) => cut.has(d))
    writers = writers.filter((d) => !cut.has(d)).sort()
    const writerSet = new Set(writers)
    const extra = new Set(alsoRead.filter((d) => !cut.has(d)))
    const asRecord = (d, c, r) => ({ uri: `${req.space}/${d}/${c}/${r.rkey}`, did: d, collection: c, rkey: r.rkey, cid: r.cid, value: r.value })
    // A failure only counts the read short when it says the read ran out
    // (lib/spaces.js#readSpace: 'truncated' and 'budget').
    const cutShort = (failures) => failures.some((f) => f.code === 'truncated' || f.code === 'budget')

    // One record (`record`, lib/spaces.js#readRecordAnswer): only from a
    // writer the listing names (or the app group's owner), through getRecord
    // on their host. Not there is records [] with no failure, a definite no;
    // their host failing names them; a listing cut short before them can't
    // say, so they are named 'truncated'.
    if (req.record) {
      const { did: d, collection: c, rkey } = req.record
      const records = []
      const failures = []
      const asked = !req.dids || req.dids.includes(d)
      const allowed = asked && (writerSet.has(d) || extra.has(d))
      if (allowed) {
        const failing = readFails.get(d)
        if (failing) failures.push({ did: d, code: failing, collections: [c] })
        else {
          const row = peek(req.space, d, c).get(rkey)
          if (row) records.push(asRecord(d, c, row))
        }
      } else if (asked && writersTruncated && onRoster(d)) failures.push({ did: d, code: 'truncated', collections: [c] })
      return ok({ space: req.space, records, writers, partial: failures.length > 0, truncated: cutShort(failures), writersTruncated, failures })
    }

    const readDids = req.dids ? req.dids.filter((d) => writerSet.has(d) || extra.has(d)) : writers
    const records = []
    const failures = []
    for (const d of readDids) {
      // --spaces partial, unheard, timeout, budget: nothing of theirs comes
      // back, and they are named with every collection asked for.
      const failing = readFails.get(d)
      if (failing) {
        failures.push({ did: d, code: failing, collections: [...req.collections] })
        continue
      }
      for (const c of req.collections) for (const r of rowsOf(req.space, d, c)) records.push(asRecord(d, c, r))
    }
    const truncated = writersTruncated || cutShort(failures)
    return ok({ space: req.space, records, writers, partial: failures.length > 0 || truncated, truncated, writersTruncated, failures })
  }

  // ---- /groups/host (backend/api/groups/host.js) ----
  async function groupHost(postData) {
    if (!on) return json({ success: false, code: 'not_configured', error: 'Open Social groups are off on this server' }, 404)
    let body = null
    try {
      body = JSON.parse(postData || 'null')
    } catch {}
    const request = B.validateGroupHostRequest(body)
    if (!request.ok) {
      onProblem(`/groups/host: the real backend refuses the request (400 bad-request: ${request.error})`)
      return json({ success: false, code: 'bad-request', error: request.error }, 400)
    }
    try {
      const answer = await host.client.dispatch(host.session, did, request.method, request.params)
      // --groups truncated: as if the host listed more groups than the
      // backend's page cap reads (with the cursor it gives then: one more
      // page from there would be empty).
      if (groupsHas(groups, 'truncated') && request.method === 'getActorGroups' && answer && typeof answer === 'object' && !request.params.cursor) {
        const last = answer.groups?.at(-1)?.did
        return ok({ ...answer, truncated: true, ...(last ? { cursor: B.encodeCursor({ [GROUP_HOST.origin]: last }) } : {}) })
      }
      return ok(answer)
    } catch (e) {
      if (e instanceof B.GroupHostError) {
        if (e.code === 'session') return json({ success: false, code: 'OAUTH_SESSION_MISSING' }, 401)
        return json({ success: false, code: e.code }, e.status || 502)
      }
      onProblem(`/groups/host: ${e?.message || e}`)
      return json({ success: false, code: 'internal' }, 500)
    }
  }

  const profiles = [self, ...(sf?.people || [])].filter(Boolean).map((p) => ({ did: p.did, handle: p.handle, displayName: p.displayName }))

  return {
    on,
    // The --spaces value it serves ('on', or its words), for /oauth/session.
    spaces: sf ? sf.variant.join(',') || 'on' : false,
    proxy,
    read,
    groupHost,
    profiles,
    // For check-preview-social: what the fakes hold now.
    inspect: {
      held: () => [...held],
      rows: (space, repo, collection = null) => rowsOf(space, repo, collection).map((r) => ({ ...r })),
      writers: (space) => [...(repos.get(space) || [])].sort(),
      members: (space) => (members.get(space) || []).map((m) => ({ ...m })),
      space: (uri) => (registry.get(uri) ? { ...registry.get(uri) } : null),
      hostGroup: (groupDid) => (host.byDid.get(groupDid) ? JSON.parse(JSON.stringify(host.byDid.get(groupDid))) : null),
      // --spaces capped: the pages of the endless listing asked for, per collection.
      endlessPages: (collection) => endlessPages.get(collection) || 0,
    },
  }
}

// ---------------------------------------------------------- the group host

/**
 * The fake opensocial.fyi and the backend's real client over it: `{ client,
 * session, byDid, isMember, rolesOf, fetch }`. The host answers
 * /.well-known/did.json and fyi.opensocial.{getActorGroups, getGroup,
 * createSpace} as the reference host does: groups listed by DID for a
 * member, deactivated ones left out; a group's roster and space index only
 * to its members, and a space's access only to those it lets read it;
 * createSpace for a holder of space.create (Forbidden otherwise),
 * SpaceAlreadyExists for a space it already has (Quarry climbers' half-made
 * one included). Each call must carry a Bearer token
 * (the service auth the session's PDS mints). `groups: 'error'` makes every
 * method answer 503.
 */
export function makeGroupHost(sf, { self, groups = null } = {}) {
  const B = loadBackend()
  const me = self?.did || sf?.did
  const byDid = new Map((sf?.host?.groups || []).map((g) => [g.did, JSON.parse(JSON.stringify(g))]))
  const people = new Map([self, ...(sf?.people || [])].filter(Boolean).map((p) => [p.did, p]))
  const isMember = (g, d) => g.members.some((m) => m.did === d)
  const rolesOf = (g, d) => g.members.find((m) => m.did === d)?.roles || []
  const actionsOf = (g, d) => [...new Set(rolesOf(g, d).flatMap((r) => HOST_ROLE_ACTIONS[r] || []))]
  const res = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
  const PAGE = 100

  async function hostFetch(url, init = {}) {
    const u = new URL(url)
    if (u.origin !== GROUP_HOST.origin) throw new TypeError('fetch failed')
    if (u.pathname === '/.well-known/did.json') {
      return res(200, {
        '@context': ['https://www.w3.org/ns/did/v1'],
        id: GROUP_HOST.did,
        service: [{ id: '#opensocial', type: 'OpenSocialHost', serviceEndpoint: GROUP_HOST.origin }],
      })
    }
    if (!u.pathname.startsWith('/xrpc/')) return res(404, { error: 'NotFound' })
    const headers = init.headers || {}
    if (!/^Bearer \S+$/.test(String(headers.authorization || headers.Authorization || ''))) return res(401, { error: 'AuthMissing', message: 'Authentication required' })
    if (groupsHas(groups, 'error')) return res(503, { error: 'InternalServerError', message: 'preview --groups error' })
    const method = u.pathname.slice('/xrpc/'.length)
    const q = u.searchParams
    if (method === 'fyi.opensocial.getActorGroups') {
      const actor = q.get('actor')
      const limit = Math.max(1, Math.min(PAGE, Number(q.get('limit')) || 50))
      const after = q.get('cursor') || ''
      const list = [...byDid.values()].filter((g) => !g.deactivated && isMember(g, actor) && g.did > after).sort((a, b) => (a.did < b.did ? -1 : 1))
      const items = list.slice(0, limit)
      return res(200, {
        groups: items.map((g) => ({ did: g.did, handle: g.handle, ...(g.displayName ? { displayName: g.displayName } : {}), ...(g.url ? { url: g.url } : {}), memberCount: g.members.length })),
        ...(list.length > limit ? { cursor: items.at(-1).did } : {}),
      })
    }
    if (method === 'fyi.opensocial.getGroup') {
      const g = byDid.get(q.get('group'))
      if (!g) return res(400, { error: 'GroupNotFound', message: 'Group not found' })
      if (g.deactivated) return res(200, { group: { did: g.did, handle: g.handle, deactivated: true } })
      const member = isMember(g, me)
      const group = {
        did: g.did,
        handle: g.handle,
        ...(g.displayName ? { displayName: g.displayName } : {}),
        ...(g.description ? { description: g.description } : {}),
        ...(g.url ? { url: g.url } : {}),
        viewer: { member, roles: member ? rolesOf(g, me) : [], actions: member ? actionsOf(g, me) : [], ...(member ? { accepted: true } : {}) },
      }
      // The roster, the roles and the space index: members only. A space's
      // access (who reads it, who writes) only to whoever it lets read it,
      // as a credential would (methods/groups.ts#getGroup).
      if (!member) return res(200, { group })
      const roles = rolesOf(g, me)
      return res(200, {
        group,
        members: g.members.map((m) => {
          const p = people.get(m.did)
          return { actor: { did: m.did, ...(p?.handle ? { handle: p.handle } : {}), ...(p?.displayName ? { displayName: p.displayName } : {}) }, roles: m.roles }
        }),
        roles: [
          { key: 'admin', name: 'Admin' },
          { key: 'member', name: 'Member' },
        ],
        spaces: g.spaces.map((x) => ({
          uri: x.uri,
          type: x.type,
          ...(x.name ? { name: x.name } : {}),
          ...(canRead(x.readableBy, roles) ? { readableBy: x.readableBy, ...(x.writableBy ? { writableBy: x.writableBy } : {}), ...(x.credentialScopes ? { credentialScopes: x.credentialScopes } : {}) } : {}),
        })),
      })
    }
    if (method === 'fyi.opensocial.createSpace') {
      let b = {}
      try {
        b = JSON.parse(init.body || '{}')
      } catch {}
      const g = byDid.get(b.group)
      if (!g) return res(400, { error: 'InvalidRequest', message: 'unknown group' })
      if (!actionsOf(g, me).includes('space.create')) return res(403, { error: 'Forbidden', message: 'missing space.create' })
      const uri = `at://${g.did}/space/${b.type}/${b.skey}`
      const ours = uri === `at://${g.did}/space/${SPACE_NS.hostedGroup}/self`
      if ((ours && g.made) || g.spaces.some((s) => s.uri === uri)) return res(400, { error: 'SpaceAlreadyExists', message: 'Space already exists' })
      if (ours) g.made = true
      g.spaces.push({ uri, type: b.type, ...(b.name ? { name: b.name } : {}), readableBy: Array.isArray(b.readableBy) ? b.readableBy : ['member'], ...(Array.isArray(b.writableBy) ? { writableBy: b.writableBy } : {}) })
      return res(200, { uri })
    }
    return res(501, { error: 'MethodNotImplemented', message: `${method} is not implemented` })
  }

  // The OAuth session's PDS: it mints the service auth for each call.
  const session = {
    async fetchHandler(path) {
      const u = new URL(path, 'https://pds.preview.test')
      if (u.pathname !== '/xrpc/com.atproto.server.getServiceAuth') return res(400, { error: 'InvalidRequest' })
      return res(200, { token: `preview.service-auth.${u.searchParams.get('lxm')}` })
    },
  }
  // The backend's client: no DNS (nothing here resolves), no wait before
  // its second look at a half-made space.
  const client = B.createGroupHostClient({ fetch: hostFetch, lookup: null, hosts: [GROUP_HOST.origin], sleep: () => Promise.resolve(), allowInsecure: false, appName: APP_NAME })
  return { client, session, byDid, isMember, rolesOf, fetch: hostFetch }
}

export { SPACES_GATES, SPACES_VARIANTS }

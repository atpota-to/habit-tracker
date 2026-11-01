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
// lib/config.js#buildOAuthScope asks for), and the whole group host client
// (backend/lib/groupHost.js#createGroupHostClient, given this file's fake host
// as its fetch). So a call the real BFF would refuse is refused here too, and
// is a failure of the run.
//
//   /oauth/proxy    every call goes through checkProxyCall first. The space
//                   methods are then answered as the alpha PDS answers them:
//                   com.atproto.space.{createSpace, getSpace, updateSpace,
//                   deleteSpace, listSpaces, putRecord, createRecord,
//                   deleteRecord, getRecord, listRecords, clearRecords} and
//                   com.atproto.memberspace.{putMember, removeMember,
//                   listMembers}. listSpaces needs a spaceType (and `did` = you
//                   for the personal type), as typed grants do; an unfiltered
//                   one is refused 403 ScopeMissingError and is a failure. Any
//                   com.atproto.simplespace.* call (gone in the alpha) answers
//                   501 MethodNotImplemented and is a failure. Spaces off (no
//                   --spaces), every space method answers 501
//                   MethodNotImplemented, as the real proxy does.
//   /spaces/read    who may read a space and whose records come back, in the
//                   as-built shape: { space, records, writers, partial,
//                   truncated, failures }, or a 200 { space, refused }.
//   /groups/host    getActorGroups, getGroup, createSpace, through the real
//                   group host client against the fake host (--groups error
//                   makes the host answer 503; hold is shoot.mjs's).

import { createRequire } from 'node:module'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

import { APP_NAME } from '../../src/constants/app.js'
import { GROUP_HOST, HOST_ROLE_ACTIONS, MEMBER_NSID, SPACES_GATES, SPACES_VARIANTS, SPACE_NS, spacesWords } from './fixture.mjs'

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

// --groups <mode>: the group host read misbehaving (with --spaces).
//   error  the host answers 503 to every method (the backend says
//          host-unreachable: the hosted part of Groups fails, Try again)
//   hold   no /groups/host answer before the shot (its loading state)
//   truncated  the backend reads its page cap of your groups: getActorGroups
//          answers truncated: true (the groups it read, and that there are
//          more than it shows)
export const GROUPS_MODES = ['error', 'hold', 'truncated']
export function parseGroups(spec) {
  const v = String(spec || '').trim()
  if (!GROUPS_MODES.includes(v)) throw new Error(`--groups ${spec}: want ${GROUPS_MODES.join(' | ')}`)
  return v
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
      validateReadRequest: spaces.validateReadRequest,
      validateGroupHostRequest: groupHost.validateGroupHostRequest,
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
 * What /oauth/session says this session can do: the backend's own
 * buildCapabilities over the scope the sign-in was granted. With --spaces,
 * the typed space: grants (personal, group, and hostedGroup since a group
 * host is configured) and GROUP_HOSTS = opensocial.fyi, unless a gate word
 * says otherwise (no space: grant for not-granted and signin-refused, the
 * space:* grant for wildcard); without, spaces off on the server (every
 * capability false). `spaces` is the scenario's --spaces value.
 */
export function sessionCapabilities(did, { spaces = false } = {}) {
  const B = loadBackend()
  if (!spaces) return B.buildCapabilities({ spacesEnabled: false, grantedScope: B.BASE_OAUTH_SCOPE, userDid: did, groupHosts: [] })
  const groupHosts = [GROUP_HOST.origin]
  const gate = gateOf(spaces)
  // No space: grant at all: an old session, or the sign-in server's refusal.
  if (gate === 'not-granted' || gate === 'signin-refused') {
    return B.buildCapabilities({ spacesEnabled: true, grantedScope: B.BASE_OAUTH_SCOPE, userDid: did, groupHosts, spacesRefused: gate === 'signin-refused' })
  }
  // The wildcard grant names its collections itself, so it comes back as asked.
  const scope = gate === 'wildcard' ? B.buildOAuthScope({ spacesEnabled: true, mode: 'wildcard', groupHosts }) : grantedScope(did, { groupHosts })
  return B.buildCapabilities({ spacesEnabled: true, grantedScope: scope, userDid: did, groupHosts, spacesRefused: false })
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
 * device holds: the spaces its PDS lists and that adding the app to Quarry
 * climbers didn't finish. `cold`: a new device, no cache.
 */
export function spacesDeviceStorage(sf, { cold = false } = {}) {
  const set = {}
  const remove = []
  if (!sf) return { set, remove }
  if (sf.device.lookup) set[LOOKUP_KEY(sf.did)] = 'on'
  else remove.push(LOOKUP_KEY(sf.did))
  // A gate that shuts spaces: a device that never had them working.
  const gate = sf.variant.find((w) => SPACES_GATES.includes(w))
  if (cold || (gate && gate !== 'wildcard')) remove.push(CACHE_KEY(sf.did))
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
      hostedByDid: {},
      stuck: sf.device.stuck,
      labelsBySpace: {},
    })
  }
  return { set, remove }
}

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
 * hears every call the real backend would refuse, and every call the alpha
 * doesn't have. Writes land and read back, per context.
 */
export function makeSpacesWorld(sf, { self, groups = null, onProblem = () => {} } = {}) {
  const B = loadBackend()
  const did = self?.did || sf?.did
  const on = !!sf
  // pds-off, scope: the PDS's answer to every space method.
  const gate = sf ? sf.variant.find((w) => SPACES_GATES.includes(w)) || null : null
  let seq = 0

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
    for (const s of sf.spaces) registry.set(s.uri, { ...s, deleted: false })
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

  // One of your spaces, for an owner-only method: the space, or a refusal.
  function owned(space) {
    const s = registry.get(space)
    if (!s || s.deleted) return { refusal: xerr(400, 'SpaceNotFound', 'Space not found') }
    if (s.authority !== did) return { refusal: xerr(400, 'NotSpaceOwner', 'Only the space owner may do that') }
    return { space: s }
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
    switch (nsid) {
      case 'com.atproto.space.listSpaces': {
        if (!a.spaceType) {
          onProblem('com.atproto.space.listSpaces without a spaceType: typed grants refuse it (the alpha answers 403 ScopeMissingError)')
          return xerr(403, 'ScopeMissingError', 'Missing required scope "space:*?authority=*&action=read_self"')
        }
        if (a.spaceType === SPACE_NS.personal && a.did !== did) {
          onProblem("com.atproto.space.listSpaces of the personal type without did = you: the personal grant's authority is you (403 ScopeMissingError)")
          return xerr(403, 'ScopeMissingError', `Missing required scope "space:${SPACE_NS.personal}?authority=*&action=read_self"`)
        }
        const list = [...held].filter((u) => {
          const p = parseUri(u)
          const r = registry.get(u)
          return p && p.type === a.spaceType && (!a.did || p.authority === a.did) && !(r?.deleted && r.authority === did)
        })
        const { items, cursor } = page(list, a, 100, 50)
        return ok({ spaces: items.map((uri) => ({ uri })), ...(cursor ? { cursor } : {}) })
      }
      case 'com.atproto.space.getSpace': {
        const { space, refusal } = owned(a.space)
        return refusal || ok({ uri: space.uri, policy: space.policy })
      }
      case 'com.atproto.space.createSpace': {
        const skey = a.skey || tidOf(++seq)
        const uri = `at://${did}/space/${a.spaceType}/${skey}`
        if (registry.has(uri)) return xerr(400, 'SpaceAlreadyExists', 'Space already exists')
        if (!POLICY_TYPES.includes(a.policy?.$type)) return xerr(400, 'UnsupportedPolicy', 'Unsupported space policy')
        registry.set(uri, { uri, type: a.spaceType, skey, authority: did, policy: { ...a.policy }, deleted: false })
        if (a.policy.$type === MEMBER_POLICY) members.set(uri, [])
        held.add(uri)
        return ok({ uri })
      }
      case 'com.atproto.space.updateSpace': {
        const { space, refusal } = owned(a.space)
        if (refusal) return refusal
        if (!POLICY_TYPES.includes(a.policy?.$type)) return xerr(400, 'UnsupportedPolicy', 'Unsupported space policy')
        // Another kind of policy drops the member list (and its records).
        if (a.policy.$type !== space.policy.$type) {
          members.delete(space.uri)
          col(space.uri, did, MEMBER_NSID).clear()
        }
        space.policy = { ...a.policy }
        return ok({})
      }
      case 'com.atproto.space.deleteSpace': {
        const s = registry.get(a.space)
        if (s?.deleted) return ok({})
        const { space, refusal } = owned(a.space)
        if (refusal) return refusal
        // Tombstoned; the owner's own repo in it goes, members' repos stay
        // (unreadable: nobody gets a credential).
        space.deleted = true
        for (const k of [...data.keys()]) if (k.startsWith(`${space.uri}\u0000${did}\u0000`)) data.delete(k)
        repos.get(space.uri)?.delete(did)
        return ok({})
      }
      case 'com.atproto.space.clearRecords': {
        // Every record of yours there; the published policy and member
        // records stay in an authority's own repo.
        const mine = registry.get(a.space)?.authority === did
        for (const [k, m] of data) {
          const [sp, rd, c] = k.split('\u0000')
          if (sp !== a.space || rd !== did) continue
          if (mine && (c === MEMBER_NSID || c === 'com.atproto.space.policy')) continue
          m.clear()
        }
        return ok({})
      }
      case 'com.atproto.space.createRecord':
      case 'com.atproto.space.putRecord': {
        const r = registry.get(a.space)
        // Your own space has to be made first; someone else's is written
        // locally (the authority decides whether it counts).
        if (parseUri(a.space)?.authority === did && (!r || r.deleted)) return xerr(400, 'SpaceNotFound', 'Space not found')
        if (a.collection === MEMBER_NSID || a.collection === 'com.atproto.space.policy') return xerr(400, 'InvalidRequest', `${a.collection} is written by the PDS`)
        const rkey = a.rkey || tidOf(++seq)
        if (nsid.endsWith('createRecord') && col(a.space, did, a.collection).has(rkey)) return xerr(400, 'RecordAlreadyExists', 'Record already exists')
        const row = write(a.space, did, a.collection, rkey, a.record)
        return ok({ uri: `${a.space}/${did}/${a.collection}/${rkey}`, cid: row.cid, validationStatus: 'unknown' })
      }
      case 'com.atproto.space.deleteRecord':
        col(a.space, did, a.collection).delete(a.rkey)
        return ok({})
      case 'com.atproto.space.getRecord': {
        if (a.repo !== did) return xerr(400, 'RepoNotFound', 'Could not find repo')
        const row = col(a.space, did, a.collection).get(a.rkey)
        if (!row) return xerr(400, 'RecordNotFound', `Could not locate record: ${a.collection}/${a.rkey}`)
        return ok({ uri: `${a.space}/${did}/${a.collection}/${row.rkey}`, cid: row.cid, value: row.value })
      }
      case 'com.atproto.space.listRecords': {
        if (a.repo !== did) return xerr(400, 'RepoNotFound', 'Could not find repo')
        // The alpha's answer carries no `uri`: the caller builds it.
        const rows = rowsOf(a.space, did, a.collection || null)
        if (a.reverse === 'true') rows.reverse()
        const { items, cursor } = page(rows, a, 1000, 50)
        return ok({ records: items.map((r) => ({ collection: r.collection, rkey: r.rkey, cid: r.cid, value: r.value })), ...(cursor ? { cursor } : {}) })
      }
      case 'com.atproto.memberspace.putMember':
      case 'com.atproto.memberspace.removeMember':
      case 'com.atproto.memberspace.listMembers': {
        const { space, refusal } = owned(a.space)
        if (refusal) return refusal
        if (space.policy?.$type !== MEMBER_POLICY) return xerr(400, 'PolicyMismatch', 'The space is not a memberspace')
        const list = members.get(space.uri) || []
        if (nsid.endsWith('listMembers')) {
          const { items, cursor } = page(list, a, 1000, 100)
          return ok({ members: items.map((m) => ({ did: m.did, read: m.read, write: m.write })), ...(cursor ? { cursor } : {}) })
        }
        if (nsid.endsWith('putMember')) {
          const m = { did: a.did, read: a.read !== false, write: a.write !== false }
          members.set(space.uri, [...list.filter((x) => x.did !== a.did), m])
          if (publishOf(space.uri)) write(space.uri, did, MEMBER_NSID, toRkey(a.did), { $type: MEMBER_NSID, read: m.read, write: m.write })
        } else {
          members.set(space.uri, list.filter((x) => x.did !== a.did))
          col(space.uri, did, MEMBER_NSID).delete(toRkey(a.did))
        }
        return ok({})
      }
      default:
        onProblem(`${nsid}: the fake PDS has no answer for it`)
        return xerr(501, 'MethodNotImplemented', `${nsid} is not implemented`)
    }
  }

  function proxy(xrpc, { http = 'GET', params = {}, body = {} } = {}) {
    if (/^com\.atproto\.simplespace\./.test(xrpc)) {
      onProblem(`called ${xrpc}, which the October 29 alpha doesn't have (answered 501 MethodNotImplemented)`)
      return xerr(501, 'MethodNotImplemented', `${xrpc} is not implemented`)
    }
    const verb = String(http || 'GET').toUpperCase()
    const verdict = B.checkProxyCall({ nsid: xrpc, httpMethod: verb, query: verb === 'GET' ? params : {}, body: verb === 'GET' ? null : body, userDid: did, spacesEnabled: on })
    if (!verdict.ok) {
      // Spaces off on the server: what the real proxy answers a space
      // method (a queued private write is held, not dropped). Not a failure.
      if (!(verdict.code === 'MethodNotImplemented' && !on)) onProblem(`${verb} ${xrpc}: the real BFF refuses it (${verdict.status} ${verdict.code}: ${verdict.error})`)
      return xerr(verdict.status, verdict.code, verdict.error)
    }
    if (verdict.kind !== 'space') return null
    return pds(xrpc, verb === 'GET' ? params : body)
  }

  // ---- /spaces/read (backend/api/spaces/read.js) ----
  const refused = (space, code) => ok({ space, refused: code })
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
    if (req.type === SPACE_NS.hostedGroup) {
      // The group's roster from its host first (lib/groupHost.js#rosterFor):
      // never "everyone" when it can't be read.
      const g = host.byDid.get(req.authority)
      if (!g) return refused(req.space, 'unknown-host')
      if (groups === 'error') return json({ success: false, code: 'host-unreachable' }, 502)
      if (g.deactivated) return refused(req.space, 'deactivated')
      if (!host.isMember(g, did)) return refused(req.space, 'not-member')
      // The credential: the host refuses one for a space it has no access
      // record for, or that its readers don't include you in (SpaceNotFound).
      const entry = g.spaces.find((s) => s.uri === req.space)
      const readers = entry?.readableBy || []
      const roles = host.rolesOf(g, did)
      if (!entry || !(readers.includes('public') || readers.includes('member') || roles.some((r) => readers.includes(r)))) return refused(req.space, 'not-member')
      const roster = new Set(g.members.map((m) => m.did))
      writers = [...(repos.get(req.space) || [])].filter((d) => roster.has(d))
    } else {
      const s = registry.get(req.space)
      if (!s) return refused(req.space, 'not-member')
      if (s.deleted) return refused(req.space, 'deleted')
      const list = members.get(req.space) || []
      const me = list.find((m) => m.did === did)
      if (s.authority !== did && !(me && me.read !== false)) return refused(req.space, 'not-member')
      // A writer is the authority or a member who may write (removeMember
      // takes the writer entry too).
      const may = (d) => d === s.authority || list.some((m) => m.did === d && m.write !== false)
      writers = [...(repos.get(req.space) || [])].filter(may)
      alsoRead = [s.authority]
    }
    writers.sort()
    const writerSet = new Set(writers)
    const extra = new Set(alsoRead)
    const readDids = req.dids ? req.dids.filter((d) => writerSet.has(d) || extra.has(d)) : writers
    const records = []
    for (const d of readDids) {
      for (const c of req.collections) {
        for (const r of rowsOf(req.space, d, c)) records.push({ uri: `${req.space}/${d}/${c}/${r.rkey}`, did: d, collection: c, rkey: r.rkey, cid: r.cid, value: r.value })
      }
    }
    return ok({ space: req.space, records, writers, partial: false, truncated: false, failures: [] })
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
      // --groups truncated: as if the host listed more groups than the backend's page cap reads.
      if (groups === 'truncated' && request.method === 'getActorGroups' && answer && typeof answer === 'object') return ok({ ...answer, truncated: true })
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
      members: (space) => (members.get(space) || []).map((m) => ({ ...m })),
      space: (uri) => (registry.get(uri) ? { ...registry.get(uri) } : null),
      hostGroup: (groupDid) => (host.byDid.get(groupDid) ? JSON.parse(JSON.stringify(host.byDid.get(groupDid))) : null),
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
 * to its members; createSpace for a holder of space.create (Forbidden
 * otherwise), SpaceAlreadyExists for a space it already has (Quarry
 * climbers' half-made one included). Each call must carry a Bearer token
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
    if (groups === 'error') return res(503, { error: 'InternalServerError', message: 'preview --groups error' })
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
      // The roster, the roles and the space index: members only.
      if (!member) return res(200, { group })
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
        spaces: g.spaces,
      })
    }
    if (method === 'fyi.opensocial.createSpace') {
      let b = {}
      try {
        b = JSON.parse(init.body || '{}')
      } catch {}
      const g = byDid.get(b.group)
      if (!g) return res(400, { error: 'GroupNotFound', message: 'Group not found' })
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

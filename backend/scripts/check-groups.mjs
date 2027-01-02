// Checks the backend's Atmosphere Groups guards with no network: what the app
// may do as a group (api/groups/[action].js), which calls it makes for a person,
// where group sessions are kept, the scopes it asks for, and where signing in as
// a group comes back to (the real OAuth library against a group host in memory).
//
//   cd backend && npm install && node scripts/check-groups.mjs

import { createRequire } from 'node:module'
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { inspect } from 'node:util'

process.env.ENABLE_SPACES = 'true'
process.env.ENABLE_GROUPS = 'true'
// A public origin, so the OAuth client the endpoint module builds at load
// starts quietly while the async checks below run (a loopback client_id is refused).
process.env.BASE_URL = process.env.BASE_URL || 'https://app.example'
process.env.VERCEL_URL = process.env.VERCEL_URL || 'app.example'
// How long a repeated return waits for the first: here one look more.
process.env.OAUTH_CALLBACK_REPLAY_WAIT_MS = '1200'
const require = createRequire(import.meta.url)
// Every line the modules log is kept too, for the check of what they say.
const logs = []
for (const level of ['log', 'info', 'warn', 'error']) {
  const say = console[level].bind(console)
  console[level] = (...args) => {
    logs.push(args.map((a) => (typeof a === 'string' ? a : inspect(a, { depth: 6 }))).join(' '))
    say(...args)
  }
}
const groups = require('../api/groups/[action].js')
const groupOAuth = require('../lib/group-oauth.js')
const spaceNotify = require('../lib/space-notify.js')

let passed = 0
let failed = 0
function check(name, fn) {
  try {
    fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
const ok = (v, msg = 'expected true') => {
  if (!v) throw new Error(msg)
}
async function checkAsync(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
const rejects = async (p, code, msg) => {
  try {
    await p
  } catch (e) {
    if (code && e.error !== code) throw new Error(`${msg || 'refused'}: expected ${code}, got ${e.error}`)
    return
  }
  throw new Error(msg || 'expected a refusal')
}
const throws = (fn, msg) => {
  try {
    fn()
  } catch {
    return
  }
  throw new Error(msg || 'expected a refusal')
}

const G = 'did:plc:group'
const ME = 'did:plc:me'
const members = `at:space/${G}/org.atgrp.members/self`

check('as the group: its own spaces, and invites into someone’s inbox, nothing else', () => {
  groups.checkActTarget(G, 'com.atproto.space.putRecord', {}, { space: members, collection: 'org.atgrp.membership' })
  groups.checkActTarget(G, 'com.atproto.space.createSpace', {}, { spaceType: 'app.ethogram.group' })
  groups.checkActTarget(G, 'com.atproto.space.createRecord', {}, { space: `at:space/${ME}/org.atgrp.inbox/self`, collection: 'org.atgrp.invite' })
  groups.checkActTarget(G, 'org.atgrp.listJoinRequests', {}, {})
  throws(() => groups.checkActTarget(G, 'com.atproto.space.putRecord', {}, { space: `at:space/did:plc:other/org.atgrp.members/self`, collection: 'org.atgrp.membership' }), 'another group')
  throws(() => groups.checkActTarget(G, 'com.atproto.space.createRecord', {}, { space: `at:space/${ME}/org.atgrp.inbox/self`, collection: 'app.ethogram.entry' }), 'only invites in an inbox')
  throws(() => groups.checkActTarget(G, 'com.atproto.space.putRecord', {}, { space: `at://${G}/org.atgrp.about/self` }), 'not a space URI')
  throws(() => groups.checkActTarget(G, 'com.atproto.space.putRecord', {}, {}), 'a space is required')
})

check('the app is no general proxy: listed methods only, each with its HTTP method', () => {
  ok(groups.ACT_METHODS['com.atproto.space.createSpace'] === 'POST')
  ok(groups.ACT_METHODS['org.atgrp.listJoinRequests'] === 'GET')
  // The public repo only for the declaration (spec §8), and only the group's own.
  groups.checkActTarget(G, 'com.atproto.repo.putRecord', {}, { repo: G, collection: 'org.atgrp.declaration', rkey: 'self', record: {} })
  groups.checkActTarget(G, 'com.atproto.repo.getRecord', { repo: G, collection: 'org.atgrp.declaration', rkey: 'self' }, {})
  throws(() => groups.checkActTarget(G, 'com.atproto.repo.putRecord', {}, { repo: G, collection: 'app.bsky.feed.post', rkey: 'x' }), 'no other public-repo writes as the group')
  throws(() => groups.checkActTarget(G, 'com.atproto.repo.deleteRecord', {}, { repo: ME, collection: 'org.atgrp.declaration', rkey: 'self' }), 'only the group’s own repo')
  ok(!groups.ACT_METHODS['com.atproto.repo.createRecord'] && !groups.ACT_METHODS['com.atproto.repo.applyWrites'], 'no other public-repo methods')
  ok(!groups.ACT_METHODS['com.atproto.server.getServiceAuth'], 'no service auth as the group')
  ok(groups.RPC_METHODS['org.atgrp.requestJoin'] === 'POST' && groups.RPC_METHODS['org.atgrp.leaveGroup'] === 'POST')
  ok(!groups.RPC_METHODS['org.atgrp.mod.updateSubject'], 'moderation is not in this app (owner decision)')
})

check('a group session is kept per person, never under the bare group DID', () => {
  const a = groupOAuth.sessionKey('did:plc:alice', G)
  const b = groupOAuth.sessionKey('did:plc:bob', G)
  ok(a !== b, 'two admins of one group keep two sessions')
  ok(a.startsWith('group:') && !a.startsWith('did:'), 'cannot collide with a person’s own session row')
})

check('the scopes: member-side ones only with groups on, the group set declared but not asked of a PDS', () => {
  const out = (env) =>
    JSON.parse(
      execFileSync(process.execPath, ['-e', 'const c=require("./lib/config");console.log(JSON.stringify({ask:c.OAUTH_SCOPE,declared:c.clientMetadata.scope,redirects:c.clientMetadata.redirect_uris}))'], {
        cwd: new URL('..', import.meta.url).pathname,
        env: { PATH: process.env.PATH, ...env },
        encoding: 'utf8',
      })
        .split('\n')
        .find((l) => l.startsWith('{')),
    )
  const off = out({ ENABLE_SPACES: 'true' })
  ok(!/org\.atgrp/.test(off.declared), 'spaces alone: no group scopes')
  ok(off.redirects.length === 1, 'one redirect without groups')
  const noSpaces = out({ ENABLE_GROUPS: 'true' })
  ok(!/org\.atgrp/.test(noSpaces.declared), 'groups need spaces')
  const on = out({ ENABLE_SPACES: 'true', ENABLE_GROUPS: 'true' })
  const asked = on.ask.split(' ')
  const declared = on.declared.split(' ')
  ok(asked.includes('include:org.atgrp.authParticipate'), 'the spec’s own set, for taking part')
  ok(asked.includes('space:org.atgrp.members?authority=*&action=read_self'), 'and the word that lists your groups, which the set’s skey=self can’t')
  for (const [word, why] of [
    ['space:org.atgrp.meta?authority=*&skey=self&action=read', 'read any group’s profile'],
    ['space:org.atgrp.members?authority=*&skey=self&collection=org.atgrp.confirmation', 'confirm in any group'],
    ['space:org.atgrp.inbox?skey=self&action=read&manage=create', 'make and read your inbox'],
  ]) {
    ok(!asked.includes(word), `${why}: in the set, not beside it`)
    ok(declared.includes(word), `${why}: declared, for a host that can’t look the set up`)
  }
  ok(asked.every((w) => declared.includes(w)), 'every word asked for is declared, word for word')
  ok(!on.ask.includes('include:org.atgrp.authManageAdmin'), 'a PDS is never asked for the group admin set')
  ok(on.declared.includes('include:org.atgrp.authManageAdmin'), 'but the metadata declares it for the group host')
  ok(on.declared.includes('repo:org.atgrp.declaration') && !on.ask.includes('repo:org.atgrp.declaration'), 'the declaration grant is the group’s, never asked of a person')
  ok(on.redirects.some((r) => r.endsWith('/groups/callback')), 'the group sign-in has its own redirect')
})

// ---- group invites by push (lib/space-notify.js) ----

function fakeNotify() {
  const rows = new Map()
  let id = 0
  const store = {
    async byDidSpace(did, space) {
      return [...rows.values()].find((r) => r.did === did && r.space === space) || null
    },
    async byToken(token) {
      return [...rows.values()].find((r) => r.token === token) || null
    },
    async insert(row) {
      const r = { id: ++id, ...row }
      rows.set(r.id, r)
      return r
    },
    async patch(rid, patch) {
      Object.assign(rows.get(rid), patch)
    },
    async remove(rid) {
      rows.delete(rid)
    },
  }
  const pushes = []
  const asks = []
  return {
    rows,
    pushes,
    asks,
    deps: {
      store,
      config: { enabled: true },
      endpoint: 'https://app.example',
      sendToDid: async (did, payload) => pushes.push({ did, payload }),
      handleOf: async (did) => (did === G ? 'walkers.groups.test' : null),
      reregister: async (did) => asks.push(did),
      getSpaceCredential: async (session, did, space, opts) => {
        asks.push({ did, space, notify: opts?.notify })
        // The PDS checks the endpoint before it registers it.
        const row = await store.byDidSpace(did, space)
        const out = await spaceNotify.handleXrpc('com.atproto.space.confirmRegistration', { space, token: opts.notify.token, challenge: 'c-1' }, { store })
        if (out.challenge !== 'c-1' || row.token !== opts.notify.token) throw Object.assign(new Error('no'), { error: 'RegistrationNotConfirmed' })
        return { credential: 'x' }
      },
    },
  }
}

await checkAsync('invites by push: registering names this deployment and a token the PDS can confirm', async () => {
  const f = fakeNotify()
  const out = await spaceNotify.registerInbox({}, ME, { deps: f.deps })
  ok(out.registered, 'registered')
  ok(f.asks[0].space === `at:space/${ME}/org.atgrp.inbox/self`, 'the person’s own inbox')
  ok(f.asks[0].notify.endpoint === 'https://app.example' && f.asks[0].notify.token.length >= 32, 'endpoint and a long token')
  const again = await spaceNotify.registerInbox({}, ME, { deps: f.deps })
  ok(again.reason === 'fresh' && f.asks.length === 1, 'not again within the day')
  const forced = await spaceNotify.registerInbox({}, ME, { force: true, deps: f.deps })
  ok(forced.registered && f.asks[1].notify.token === f.asks[0].notify.token, 'the same token across registrations')
  const off = await spaceNotify.registerInbox({}, ME, { deps: { ...f.deps, config: { enabled: false, reason: 'no_push' } } })
  ok(!off.registered && off.reason === 'no_push', 'nothing when the deployment can’t push')
})

await checkAsync('invites by push: a token only answers for its own space', async () => {
  const f = fakeNotify()
  await spaceNotify.registerInbox({}, ME, { deps: f.deps })
  const { token } = [...f.rows.values()][0]
  const inbox = `at:space/${ME}/org.atgrp.inbox/self`
  await rejects(spaceNotify.handleXrpc('com.atproto.space.confirmRegistration', { space: inbox, token: 'guess', challenge: 'c' }, f.deps), 'InvalidToken', 'an unknown token')
  await rejects(spaceNotify.handleXrpc('com.atproto.space.confirmRegistration', { space: `at:space/did:plc:other/org.atgrp.inbox/self`, token, challenge: 'c' }, f.deps), 'InvalidToken', 'another space')
  await rejects(spaceNotify.handleXrpc('com.atproto.space.notifySpaceUpdate', { space: inbox, token: 'guess', update: { $type: 'com.atproto.space.defs#repoWrite', repo: G } }, f.deps), 'InvalidToken', 'no push for a guess')
  await rejects(spaceNotify.handleXrpc('com.atproto.space.getRecord', {}, f.deps), 'MethodNotImplemented')
  ok(!f.pushes.length, 'nothing pushed')
})

await checkAsync('invites by push: a group’s write pushes, your own doesn’t, expiry pushes and registers again, deletion forgets', async () => {
  const f = fakeNotify()
  await spaceNotify.registerInbox({}, ME, { deps: f.deps })
  const { token } = [...f.rows.values()][0]
  const space = `at:space/${ME}/org.atgrp.inbox/self`
  const write = (repo) => ({ $type: 'com.atproto.space.defs#repoWrite', repo, repoRev: '3l', data: '', spaceRev: '3m' })
  await spaceNotify.handleXrpc('com.atproto.space.notifySpaceUpdate', { space, token, update: write(G) }, f.deps)
  ok(f.pushes.length === 1 && f.pushes[0].did === ME, 'pushed to the inbox’s owner')
  ok(f.pushes[0].payload.url === '/friends/groups' && f.pushes[0].payload.body === '@walkers.groups.test', 'names the group, opens Groups')
  await spaceNotify.handleXrpc('com.atproto.space.notifySpaceUpdate', { space, token, update: write(ME) }, f.deps)
  ok(f.pushes.length === 1, 'your own write is no news')
  await spaceNotify.handleXrpc('com.atproto.space.notifySpaceUpdate', { space, token, update: { $type: 'com.atproto.space.notifySpaceUpdate#registrationExpired', spaceRev: '3n' } }, f.deps)
  ok(f.pushes.length === 2 && f.asks.includes(ME), 'expired: still a push, and registered again')
  await spaceNotify.handleXrpc('com.atproto.space.notifySpaceUpdate', { space, token, update: { $type: 'com.atproto.space.notifySpaceUpdate#spaceDeleted' } }, f.deps)
  ok(!f.rows.size, 'the inbox went: so does the registration')
})

// ---- signing in as a group, and where it comes back to ----

const WEB = 'https://app.example'
const PAGE = `${WEB}/friends/groups?group=walkers.groups.test`
const SCHEME = 'app.ethogram://oauth/callback'
const HTTPS = 'https://login.example/oauth/native'
const HOST = 'https://groups.example'
// The library takes only a DID that could be one.
const WALKERS = 'did:plc:walkerswalkerswalkers234'
const WALKERS_Q = encodeURIComponent(WALKERS)
const TOKEN = 'frontend-token-of-me'
const SECRETS = [TOKEN, 'code-from-the-host', 'access-of-the-group', 'refresh-of-the-group']
const NATIVE = { NATIVE_REDIRECT_URIS: SCHEME, NATIVE_HTTPS_REDIRECTS: HTTPS }
const NOT_YOU = 'Someone+else+approved+this+sign-in.+Sign+in+at+the+group+host+as+yourself.'
const NOBODY = 'The+group%E2%80%99s+host+doesn%E2%80%99t+say+who+approved+this+sign-in%2C+so+it+can%E2%80%99t+be+used+here.'
const EXPIRED = 'This+sign-in+has+expired.+Try+again.'
const answers = [] // every Location the callback gave

const eq = (got, want, msg) => {
  if (JSON.stringify(got) !== JSON.stringify(want)) throw new Error(`${msg}: expected ${JSON.stringify(want)}, got ${JSON.stringify(got)}`)
}

/** A group host as the OAuth library asks it: whose word it is, a pushed request, a token. */
function groupHost() {
  const host = { asked: [], requests: [], revoked: [], member: ME, token: null }
  const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
  host.doc = {
    '@context': ['https://www.w3.org/ns/did/v1'],
    id: WALKERS,
    service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: HOST }],
  }
  host.fetch = async (input, init) => {
    const req = new Request(input, init)
    const { pathname } = new URL(req.url)
    host.asked.push(req.url)
    const form = req.method === 'POST' ? Object.fromEntries(new URLSearchParams(await req.text())) : null
    if (req.url === `https://plc.directory/${WALKERS_Q}` || req.url === `https://plc.directory/${WALKERS}`) return json(host.doc)
    if (!req.url.startsWith(`${HOST}/`)) throw new Error(`no such host: ${req.url}`)
    if (pathname === '/.well-known/oauth-protected-resource') return json({ resource: HOST, authorization_servers: [HOST] })
    if (pathname === '/.well-known/oauth-authorization-server') {
      return json({
        issuer: HOST,
        authorization_endpoint: `${HOST}/oauth/authorize`,
        token_endpoint: `${HOST}/oauth/token`,
        revocation_endpoint: `${HOST}/oauth/revoke`,
        pushed_authorization_request_endpoint: `${HOST}/oauth/par`,
        require_pushed_authorization_requests: true,
        client_id_metadata_document_supported: true,
        authorization_response_iss_parameter_supported: true,
        token_endpoint_auth_methods_supported: ['none', 'private_key_jwt'],
        token_endpoint_auth_signing_alg_values_supported: ['ES256'],
        dpop_signing_alg_values_supported: ['ES256'],
        prompt_values_supported: ['none', 'login', 'consent', 'select_account'],
      })
    }
    if (pathname === '/oauth/par') {
      host.requests.push(form)
      return json({ request_uri: `urn:ietf:params:oauth:request_uri:req-${host.requests.length}`, expires_in: 300 }, 201)
    }
    if (pathname === '/oauth/revoke') {
      host.revoked.push(form.token)
      return json({})
    }
    if (pathname === '/oauth/token') {
      await host.waits
      if (host.token) return json(host.token, 400)
      // As a host does: a code is good only for the request it answers.
      const challenge = createHash('sha256').update(form.code_verifier).digest('base64url')
      const request = host.requests.find((r) => r.code_challenge === challenge)
      if (request?.redirect_uri !== form.redirect_uri) return json({ error: 'invalid_grant', error_description: 'Not where the code was sent' }, 400)
      return json({ access_token: 'access-of-the-group', refresh_token: 'refresh-of-the-group', token_type: 'DPoP', expires_in: 3600, sub: WALKERS, scope: 'atproto', member: host.member })
    }
    return json({ error: 'NotFound' }, 404)
  }
  return host
}

/**
 * The backend loaded afresh under `native`'s two lists, over a group host and
 * tables in memory: another load's state table and host, for a sign-in begun there.
 */
function loadGroups(native, { rows = new Map(), host = groupHost() } = {}) {
  const backend = join(dirname(fileURLToPath(import.meta.url)), '..')
  for (const id of Object.keys(require.cache)) {
    if (id.startsWith(join(backend, 'lib')) || id.startsWith(join(backend, 'api'))) delete require.cache[id]
  }
  for (const key of ['NATIVE_REDIRECT_URIS', 'NATIVE_HTTPS_REDIRECTS']) delete process.env[key]
  Object.assign(process.env, { FRONTEND_URL: WEB }, native)
  // Before anything takes them out of the module.
  Object.assign(require('../lib/hosts.js'), { publicFetch: host.fetch, ownHostFetch: host.fetch, didDocument: async (did) => (did === WALKERS ? host.doc : null) })
  const storage = require('../lib/oauth-storage.js')
  const table = (map) => ({
    get: async (key) => structuredClone(map.get(key)),
    set: async (key, value) => void map.set(key, structuredClone(value)),
    del: async (key) => void map.delete(key),
  })
  Object.assign(storage.stateStore, table(rows))
  const sessions = new Map()
  Object.assign(storage.sessionStore, table(sessions), { forceDelete: async (key) => void sessions.delete(key) })
  storage.requestLock = (key, fn) => fn()
  storage.frontendSessionStore.validateWithDetails = async (token) => ({ userDid: token === TOKEN ? ME : null, error: null })
  const handler = require('../api/groups/[action].js')
  const { OWNER_PREFIX } = require('../lib/group-oauth.js')

  const ask = async (action, params, headers = {}, to = handler) => {
    const res = { statusCode: 200, headers: {} }
    res.setHeader = (k, v) => void (res.headers[k.toLowerCase()] = v)
    res.status = (code) => Object.assign(res, { statusCode: code })
    res.json = (body) => Object.assign(res, { body })
    res.redirect = (url) => Object.assign(res, { statusCode: 307, location: url })
    const search = new URLSearchParams(params)
    await to({ method: 'GET', url: `/groups/${action}?${search}`, query: { action, ...Object.fromEntries(search) }, headers }, res)
    return res
  }
  const h = {
    ask,
    host,
    rows,
    sessions,
    owner: (key) => rows.get(`${OWNER_PREFIX}${key}`),
    login: (redirect, { token = TOKEN, ...more } = {}) =>
      ask('login', { group: WALKERS, ...(redirect === undefined ? {} : { redirect_uri: redirect }), ...more }, token ? { authorization: `Bearer ${token}` } : {}),
    /** Start one through the real endpoint: the key of the state the library stored. */
    start: async (redirect) => {
      const res = await h.login(redirect)
      if (res.statusCode !== 200) throw new Error(`login for ${redirect} answered ${res.statusCode}: ${res.body?.error}`)
      return [...rows.keys()].filter((k) => !k.startsWith(OWNER_PREFIX)).at(-1)
    },
    /** What the library kept for it, ours to read or to change. */
    asked: (key) => JSON.parse(rows.get(key).appState).redirect_uri,
    rewrite: (key, appState) => void (rows.get(key).appState = appState),
    /** The host sends the browser back: approved, unless `params` say otherwise. */
    back: async (key, params = { code: 'code-from-the-host' }) => {
      const res = await ask('callback', { ...params, ...(key ? { state: key } : {}), iss: HOST })
      answers.push(res.location)
      return res.location
    },
    /** The same answer, taken to the app's own sign-in's callback instead. */
    backToMain: async (key) => {
      storage.callbackReplayStore.recall = async () => null
      storage.frontendSessionStore.create = async (did) => {
        throw new Error(`a session of this app was made for ${did}`)
      }
      return (await ask('callback', { code: 'code-from-the-host', state: key, iss: HOST }, {}, require('../api/oauth/callback.js'))).location
    },
  }
  return h
}

const DENIED = { error: 'access_denied', error_description: 'The request was denied' }
const denied = (base) => `${base}${base.includes('?') ? '&' : '?'}group-signin=failed&error=The+request+was+denied`

const app = loadGroups(NATIVE)

await checkAsync('signing in as a group: login keeps the native addresses and a page of the frontend, word for word, and says which', async () => {
  for (const redirect of [SCHEME, HTTPS, PAGE, `${WEB}/friends/groups?group=a&x=%62#top`]) {
    const res = await app.login(redirect)
    eq(Object.keys(res.body.data), ['authUrl', 'group', 'redirect_uri'], 'the answer')
    eq([res.body.data.redirect_uri, res.body.data.group], [redirect, WALKERS], 'where it will end, and whose')
    ok(res.body.data.authUrl.startsWith(`${HOST}/oauth/authorize?`), `the host’s own page: ${res.body.data.authUrl}`)
    eq(app.asked(await app.start(redirect)), redirect, 'and in the state')
  }
  const { groupRedirectUri } = require('../lib/config.js')
  ok(app.host.requests.length && app.host.requests.every((r) => r.redirect_uri === groupRedirectUri), 'the host itself only ever sends the browser to this server')
})

await checkAsync('signing in as a group: nothing that only looks like a native address is one', async () => {
  for (const near of [
    `${SCHEME}?x=1`,
    `${SCHEME}?`,
    `${SCHEME}#f`,
    `${SCHEME}/`,
    ` ${SCHEME}`,
    `${SCHEME}\n`,
    'APP.ETHOGRAM://oauth/callback',
    'app.ethogram://OAUTH/callback',
    'app.ethogram://oauth/call%62ack',
    'app.ethogram://oauth/./callback',
    'app.ethogram://evil/callback',
    'app.ethogram://oauth/other',
    'app.ethogram.evil://oauth/callback',
    'evil.app://oauth/callback',
    `${HTTPS}?x=1`,
    `${HTTPS}/`,
    'https://login.example/',
    'https://LOGIN.example/oauth/native',
    'http://login.example/oauth/native',
    'https://evil.example/oauth/native',
    'https://app.example.evil.example/friends/groups',
    'https://app.example@evil.example/',
    'javascript:alert(1)',
    'data:text/html,x',
    undefined,
    '',
  ]) {
    const res = await app.login(near)
    eq(res.body.data?.redirect_uri, WEB, `${JSON.stringify(near)} is answered with the frontend`)
    eq(app.asked(await app.start(near)), WEB, `${JSON.stringify(near)} is the frontend in the state`)
  }
})

/** POSTs `body` to an endpoint of a fresh load, as ME. */
async function postAs(handler, action, body) {
  const res = { statusCode: 200, setHeader() {} }
  res.status = (code) => Object.assign(res, { statusCode: code })
  res.json = (said) => Object.assign(res, { body: said })
  await handler({ method: 'POST', url: `/groups/${action}`, query: { action }, headers: { authorization: `Bearer ${TOKEN}` }, body }, res)
  return [res.statusCode, res.body.code ?? res.body.data]
}

/** The table of D-55 as lib/access.js asks it whether ME is an admin; an Error is a read that failed. */
function adminList(admin, onAsked = () => {}) {
  const list = {
    select: () => list,
    eq: () => list,
    limit: async () => {
      onAsked()
      return admin instanceof Error ? { data: null, error: admin } : { data: admin ? [{ did: ME }] : [], error: null }
    },
  }
  return list
}

/**
 * The endpoint over the app's own host, for someone who may start a group there:
 * `admin` is whether the list of D-55 has them (an Error where it can't be read),
 * `host` what the host answers a method with, `start` what a start gets.
 */
function namesApp({ admin = false, host: says = {}, start = [200, { did: WALKERS }] } = {}) {
  const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
  const host = groupHost()
  host.fetch = async (input) => {
    const url = new URL(input)
    const method = url.pathname.slice('/xrpc/'.length)
    if (method === 'com.atproto.server.describeServer') return json(200, { did: 'did:web:groups.example' })
    host.asked.push(`${method}?${decodeURIComponent(url.search.slice(1))}`)
    if (!says[method]) throw new Error('no answer')
    return json(...says[method])
  }
  const h = loadGroups(NATIVE, { host })
  const asked = { host: host.asked, started: [], admins: 0 }
  require('../lib/oauth-client.js').restoreSession = async () => ({
    fetchHandler: async (path, init) => (asked.started.push(JSON.parse(init.body).handle), json(...start)),
  })
  const handler = require('../api/groups/[action].js')
  require('../lib/config.js').groupHostUrl = HOST
  // Who may start one is check-group-room.mjs's.
  const list = adminList(admin, () => asked.admins++)
  require('../lib/supabase.js').getSupabaseClient = () => ({
    rpc: async () => ({ data: { days: 7, groups: [], stopped: false }, error: null }),
    from: (table) => (table === 'trackerapp_supporter_entitlements' ? list : { upsert: async () => ({ error: null }), insert: async () => ({ error: null }) }),
  })
  require('../lib/supporters.js').readSupport = async () => ({ rows: [], supporter: null })
  return {
    asked,
    create: (label, displayName = 'Crew') => postAs(handler, 'rpc', { method: 'org.atgrp.internal.createGroup', input: { handle: `${label}.groups.example`, displayName } }),
    address: async (label, token = TOKEN) => {
      const res = await h.ask('address', { handle: `${label}.groups.example` }, token ? { authorization: `Bearer ${token}` } : {})
      return res.statusCode === 200 ? res.body.data : [res.statusCode, res.body.code ?? null]
    },
  }
}

await checkAsync('names under our domain: refused before the host or the person’s server is asked, with a code for which', async () => {
  const a = namesApp()
  eq(await a.create('paypal-login'), [400, 'InvalidHandle'])
  eq(await a.create('crew', 'Ethogram Support'), [400, 'NameNotAllowed'])
  eq([a.asked.started, a.asked.host], [[], []], 'nobody asked')
  eq((await a.create('crew'))[0], 200)
  eq(a.asked.started, ['crew.groups.example'], 'one the rules allow goes on')
})

await checkAsync('names kept for us: an admin of ours may start a group with one, and with nothing else that is refused (D-83)', async () => {
  const a = namesApp({ admin: true })
  eq((await a.create('crew'))[0], 200)
  eq(a.asked.admins, 0, 'the list is asked about only for a name that is kept')
  eq([(await a.create('community'))[0], (await a.create('support', 'Ethogram Support'))[0]], [200, 200])
  eq(a.asked.started, ['crew.groups.example', 'community.groups.example', 'support.groups.example'])
  eq(await a.create('api'), [400, 'InvalidHandle'], 'somewhere of ours already')
  eq(await a.create('xn--pypal-4ve'), [400, 'InvalidHandle'], 'another alphabet')
  eq(await a.create('ethogram-nazis'), [400, 'InvalidHandle'])
  eq(await a.create('community', 'Ethogram Nazis'), [400, 'NameNotAllowed'])
  eq(a.asked.started.length, 3, 'none of those goes on')
  const unread = namesApp({ admin: new Error('the database is away') })
  eq(await unread.create('community'), [503, 'GROUP_ROOM_READ_FAILED'], 'not knowing is neither yes nor no')
  eq(unread.asked.started, [])
})

await checkAsync('names kept for us: an admin of ours the host doesn’t know is told whose list to be on', async () => {
  const refuses = (error, message) => [400, { error, message }]
  const at = namesApp({ admin: true, start: refuses('InvalidHandle', 'That address can’t be used here.') })
  eq(await at.create('community'), [403, 'NotOperator'])
  eq((await at.create('crew'))[1], 'InvalidHandle', 'of a name anyone may use, the host’s own word')
  const { message } = require('../lib/group-names.js').checkName('Ethogram Support')
  eq(await namesApp({ admin: true, start: refuses('InvalidRequest', message) }).create('crew', 'Ethogram Support'), [403, 'NotOperator'])
  eq((await namesApp({ admin: true, start: refuses('HandleTaken', 'Taken') }).create('community'))[1], 'HandleTaken', 'any other refusal as it is')
})

await checkAsync('GET /groups/address: free, taken or refused, and an address kept for us only for an admin of ours (D-83)', async () => {
  const free = { 'org.atgrp.internal.checkAddress': [200, { available: true }], 'com.atproto.identity.resolveHandle': [400, { error: 'HandleNotFound' }] }
  const taken = { 'org.atgrp.internal.checkAddress': [200, { available: false }], 'com.atproto.identity.resolveHandle': [200, { did: WALKERS }] }
  const one = namesApp({ host: free })
  eq(await one.address('crew'), { state: 'free' })
  eq(one.asked.host, ['org.atgrp.internal.checkAddress?address=crew.groups.example'])
  eq(await namesApp({ host: taken }).address('crew'), { state: 'taken' })
  // Refused is said without the host, which nobody else is told has one of ours.
  for (const label of ['community', 'api', 'ethogram-nazis']) eq(await one.address(label), { state: 'refused' }, label)
  eq(one.asked.host.length, 1, 'the host isn’t asked')

  const ours = namesApp({ admin: true, host: free })
  eq(await ours.address('community'), { state: 'free', kept: true })
  // The gate calls a kept address taken whoever asks, so that isn't who is asked.
  eq(ours.asked.host, ['com.atproto.identity.resolveHandle?handle=community.groups.example'])
  eq(await ours.address('crew'), { state: 'free' })
  eq([await ours.address('api'), await ours.address('ethogram-nazis')], [{ state: 'refused' }, { state: 'refused' }])
  eq(await namesApp({ admin: true, host: taken }).address('community'), { state: 'taken', kept: true })
})

await checkAsync('GET /groups/address: no answer is never a no, and only someone signed in may ask', async () => {
  const silent = namesApp({ admin: true })
  eq((await silent.address('crew'))[0] >= 500, true, 'the host said nothing')
  eq((await silent.address('community'))[0] >= 500, true)
  eq((await namesApp({ host: { 'org.atgrp.internal.checkAddress': [200, {}] } }).address('crew'))[0], 502, 'nor anything we can read')
  eq(await namesApp({ admin: new Error('the database is away') }).address('community'), [503, 'GROUP_ROOM_READ_FAILED'])
  eq(await silent.address('crew', null), [401, null])
  eq(await silent.address('a b'), [400, 'InvalidHandle'])
})

await checkAsync('names under our domain: a group on our host is named again by the same rules, one elsewhere by its own host’s', async () => {
  loadGroups(NATIVE)
  const sent = []
  const session = (issuer) => ({ serverMetadata: { issuer }, fetchHandler: async (path) => (sent.push(path), new Response('{"uri":"x"}', { headers: { 'content-type': 'application/json' } })) })
  let at = HOST
  require('../lib/group-oauth.js').restoreGroupSession = async () => session(at)
  // An admin of ours (D-83) is held to them like anyone: the gate can't see who is asking here.
  require('../lib/supabase.js').getSupabaseClient = () => ({ from: () => adminList(true) })
  const handler = require('../api/groups/[action].js')
  require('../lib/config.js').groupHostUrl = HOST
  const name = (displayName) =>
    postAs(handler, 'act', {
      group: WALKERS,
      method: 'com.atproto.space.putRecord',
      input: { space: `at:space/${WALKERS}/org.atgrp.meta/self`, collection: 'org.atgrp.about', rkey: 'self', record: { displayName } },
    })
  eq(await name('Support Team'), [400, 'NameNotAllowed'])
  eq(sent, [], 'the host isn’t asked')
  eq(await name('Walkers'), [200, { uri: 'x' }])
  at = 'https://canopy.example'
  eq(await name('Support Team'), [200, { uri: 'x' }])
})

await checkAsync('signing in as a group: without a session of this app nothing is started', async () => {
  const h = loadGroups(NATIVE)
  for (const token of [null, 'someone-elses']) {
    const res = await h.login(SCHEME, { token })
    eq([res.statusCode, res.body.success, res.body.data], [401, false, undefined], `token ${token}`)
  }
  eq([h.rows.size, h.host.asked.length], [0, 0], 'no state kept, no host asked')
})

await checkAsync('signing in as a group: approved, it comes back to the native address with whose it is and nothing else', async () => {
  for (const base of [SCHEME, HTTPS]) {
    const key = await app.start(base)
    eq(await app.back(key), `${base}?group-signin=done&group=${WALKERS_Q}`, base)
    ok(app.sessions.get(`group:${ME}::${WALKERS}`)?.tokenSet.access_token === 'access-of-the-group', 'the session stays here, under the person who asked')
    ok(!app.rows.has(key) && !app.owner(key), 'the state is spent')
    app.sessions.clear()
  }
})

await checkAsync('signing in as a group: approved by someone else, the native address hears so and no session is kept', async () => {
  app.host.member = 'did:plc:other'
  try {
    for (const base of [SCHEME, HTTPS]) {
      app.host.revoked.length = 0
      eq(await app.back(await app.start(base)), `${base}?group-signin=failed&error=${NOT_YOU}`, base)
      ok(!app.sessions.size && app.host.revoked.includes('access-of-the-group'), 'given back at once')
    }
  } finally {
    app.host.member = ME
  }
})

await checkAsync('signing in as a group: a host that names nobody is not believed, and no session is kept', async () => {
  try {
    for (const member of [undefined, null, '', 7]) {
      app.host.member = member
      for (const base of [SCHEME, HTTPS]) {
        app.host.revoked.length = 0
        eq(await app.back(await app.start(base)), `${base}?group-signin=failed&error=${NOBODY}`, `${base}, member ${member}`)
        ok(!app.sessions.size && app.host.revoked.includes('access-of-the-group'), 'given back at once')
      }
    }
  } finally {
    app.host.member = ME
  }
})

await checkAsync('signing in as a group: the same return twice ends the same way twice', async () => {
  for (const base of [SCHEME, HTTPS, PAGE]) {
    const want = `${base === PAGE ? `${WEB}/friends/groups?group=${WALKERS_Q}&group-signin=done` : `${base}?group-signin=done&group=${WALKERS_Q}`}`
    let key = await app.start(base)
    eq([await app.back(key), await app.back(key)], [want, want], `${base}, one after the other`)
    const kept = app.rows.get(`group-return:${key}`)
    eq(kept, { redirect: base, group: WALKERS }, 'what is kept of it: no session, and nobody’s name')
    // While the first still asks the host for its session.
    key = await app.start(base)
    let answer
    app.host.waits = new Promise((resolve) => { answer = resolve })
    const both = [app.back(key), new Promise((resolve) => setTimeout(resolve, 20)).then(() => app.back(key))]
    setTimeout(answer, 100)
    eq(await Promise.all(both), [want, want], `${base}, both at once`)
    app.host.waits = null
    app.sessions.clear()
  }
  // One that failed isn't a sign-in the second time either, and says so at once.
  app.host.member = 'did:plc:other'
  const key = await app.start(SCHEME)
  eq(await app.back(key), `${SCHEME}?group-signin=failed&error=${NOT_YOU}`, 'someone else’s')
  app.host.member = ME
  const from = Date.now()
  eq(await app.back(key), `${WEB}/?group-signin=failed&error=${EXPIRED}`, 'and again')
  ok(Date.now() - from < 400, 'with nothing to wait for')
  // An address off the list since is not gone back to.
  const again = await app.start(SCHEME)
  await app.back(again)
  eq(await loadGroups({}, app).back(again), `${WEB}/?group-signin=done&group=${WALKERS_Q}`, 'the scheme unlisted')
})

await checkAsync('signing in as a group: a denial goes back to where it was asked for, once', async () => {
  for (const base of [SCHEME, HTTPS]) {
    const key = await app.start(base)
    ok(app.rows.has(key) && app.owner(key)?.personDid === ME, 'the state, and whose it is')
    const asked = app.host.asked.length
    eq(await app.back(key, DENIED), denied(base), base)
    ok(!app.rows.has(key) && !app.owner(key), 'both rows are spent')
    eq(await app.back(key, DENIED), denied(`${WEB}/`), 'the same address again: the frontend')
    eq(app.host.asked.length, asked, 'the host is asked nothing')
  }
  eq(await app.back(await app.start(SCHEME), { error: 'access_denied' }), `${SCHEME}?group-signin=failed&error=access_denied`, 'with no description, the error’s name')
})

await checkAsync('signing in as a group: a failure after the state was read goes back to the native address', async () => {
  app.host.token = { error: 'invalid_grant', error_description: 'That code has expired' }
  try {
    for (const base of [SCHEME, HTTPS]) {
      const to = new URL(await app.back(await app.start(base)))
      eq(to.href.split('?')[0], base, 'the code refused')
      eq([...to.searchParams.keys()], ['group-signin', 'error'], 'what it carries')
      ok(to.searchParams.get('group-signin') === 'failed' && /That code has expired/.test(to.searchParams.get('error')), 'the host’s words')
    }
  } finally {
    app.host.token = null
  }
  eq(await app.back(await app.start(SCHEME), {}), `${SCHEME}?group-signin=failed&error=Missing+%22code%22+query+param`, 'no code')
  // Our state, unreadable: nothing says where it came from.
  for (const odd of ['not json', '', 'null', '5', '"app.ethogram://oauth/callback"', undefined]) {
    let key = await app.start(SCHEME)
    app.rewrite(key, odd)
    eq(await app.back(key, DENIED), denied(`${WEB}/`), `state ${JSON.stringify(odd)}, denied`)
    key = await app.start(SCHEME)
    app.rewrite(key, odd)
    eq(await app.back(key), `${WEB}/?group-signin=done&group=${WALKERS_Q}`, `state ${JSON.stringify(odd)}, approved`)
  }
})

await checkAsync('signing in as a group: a state nobody holds lands on the frontend', async () => {
  for (const key of ['never-made', null]) eq(await app.back(key), `${WEB}/?group-signin=failed&error=${EXPIRED}`, `state ${key}`)
  const key = await app.start(SCHEME)
  app.rows.delete(key)
  ok((await app.back(key)).startsWith(`${WEB}/?group-signin=failed&error=Unknown+authorization+session`), 'whose it was, but not its row')
})

await checkAsync('signing in as a group: an address is asked about again on the way back', async () => {
  for (const no of [
    'evil.app://oauth/callback',
    `${SCHEME}?x=1`,
    'https://evil.example/oauth/native',
    'javascript:alert(1)',
    [SCHEME],
    { href: SCHEME },
    7,
  ]) {
    const kept = JSON.stringify({ redirect_uri: no, personDid: ME })
    let key = await app.start(SCHEME)
    app.rewrite(key, kept)
    eq(await app.back(key), `${WEB}/?group-signin=done&group=${WALKERS_Q}`, `${JSON.stringify(no)}, approved`)
    key = await app.start(SCHEME)
    app.rewrite(key, kept)
    eq(await app.back(key, DENIED), denied(`${WEB}/`), `${JSON.stringify(no)}, denied`)
  }
  // Taken off the list between the two: the rows are still there.
  const before = loadGroups(NATIVE)
  const keys = []
  for (const redirect of [SCHEME, SCHEME, HTTPS]) keys.push(await before.start(redirect))
  const after = loadGroups({ NATIVE_HTTPS_REDIRECTS: HTTPS }, before)
  eq(await after.back(keys[0]), `${WEB}/?group-signin=done&group=${WALKERS_Q}`, 'the scheme unlisted, approved')
  eq(await after.back(keys[1], DENIED), denied(`${WEB}/`), 'the scheme unlisted, denied')
  eq(await after.back(keys[2], DENIED), denied(HTTPS), 'the one still listed')
})

await checkAsync('signing in as a group: its answer, taken to the main callback, signs nobody in', async () => {
  // No consent page was forced for it, so a session must never follow from it.
  const h = loadGroups(NATIVE)
  eq(await h.backToMain(await h.start(SCHEME)), `${SCHEME}?error=Authentication+failed%3A+OAuth+%22invalid_grant%22+error%3A+Not+where+the+code+was+sent`, 'the code was for /groups/callback')
  ok(!h.sessions.size, 'no session is kept')
})

// The web's own, as they were before the native app: only a denial moved,
// from the frontend's root to the page that asked (AtGroupPage.jsx says it).
async function webReturns(h) {
  eq(await h.back(await h.start(PAGE)), `${WEB}/friends/groups?group=${WALKERS_Q}&group-signin=done`, 'approved')
  h.host.member = 'did:plc:other'
  eq(await h.back(await h.start(PAGE)), `${PAGE}&group-signin=failed&error=${NOT_YOU}`, 'approved by someone else')
  h.host.member = ME
  eq(await h.back(await h.start(PAGE), DENIED), denied(PAGE), 'denied')
  eq(await h.back(await h.start(PAGE), {}), `${WEB}/?group-signin=failed&error=Missing+%22code%22+query+param`, 'failed otherwise: the root')
  eq(await h.back('never-made'), `${WEB}/?group-signin=failed&error=${EXPIRED}`, 'expired')
  eq(await h.back('never-made', DENIED), denied(`${WEB}/`), 'denied, and expired')
  eq(await h.back(await h.start('https://evil.example/')), `${WEB}/?group-signin=done&group=${WALKERS_Q}`, 'a page elsewhere')
}

await checkAsync('signing in as a group: the web’s returns are as they were, and a denial comes back to the page', async () => {
  await webReturns(app)
})

await checkAsync('signing in as a group: with no native address listed there is none, and the web is the same', async () => {
  const h = loadGroups({})
  for (const redirect of [SCHEME, HTTPS]) {
    eq((await h.login(redirect)).body.data.redirect_uri, WEB, `${redirect}: the frontend`)
    eq(await h.back(await h.start(redirect)), `${WEB}/?group-signin=done&group=${WALKERS_Q}`, `${redirect}, approved`)
    eq(await h.back(await h.start(redirect), DENIED), denied(`${WEB}/`), `${redirect}, denied`)
  }
  await webReturns(h)
})

await checkAsync('signing in as a group: the host is asked for no consent page, and for nothing a caller adds', async () => {
  const h = loadGroups(NATIVE)
  for (const redirect of [SCHEME, HTTPS, PAGE]) {
    await h.login(redirect)
    await h.login(redirect, { prompt: 'none', scope: 'transition:generic', state: 'x', login_hint: 'evil.test' })
  }
  const { GROUP_SESSION_SCOPE } = require('../lib/config.js')
  eq(h.host.requests.length, 6, 'pushed requests')
  for (const r of h.host.requests) {
    ok(!('prompt' in r), `prompt=${r.prompt}`)
    eq([r.scope, r.login_hint], [GROUP_SESSION_SCOPE, WALKERS], 'the group’s scope, and whose')
    ok(r.state !== 'x', 'a state of the library’s own')
  }
})

await checkAsync('signing in as a group: no address and no log line holds a session, a token or the code', async () => {
  ok(answers.length && logs.some((l) => l.includes('sign-in callback failed')), `${answers.length} answers, and failures logged`)
  for (const text of [...answers, ...logs]) {
    const held = ['session=', 'did=', ...SECRETS].find((word) => text.includes(word))
    ok(!held, `${held} in ${text}`)
  }
  for (const to of answers) {
    const said = [...new URL(to).searchParams.keys()].filter((k) => k !== 'group')
    ok(said[0] === 'group-signin' && said.length <= 2 && (said[1] || 'error') === 'error', `only how it went: ${to}`)
  }
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

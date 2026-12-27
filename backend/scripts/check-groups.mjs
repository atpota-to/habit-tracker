// Checks the backend's Atmosphere Groups guards with no network: what the app
// may do as a group (api/groups/[action].js), which calls it makes for a person,
// where group sessions are kept, and the scopes it asks for.
//
//   cd backend && npm install && node scripts/check-groups.mjs

import { createRequire } from 'node:module'
import { execFileSync } from 'node:child_process'

process.env.ENABLE_SPACES = 'true'
process.env.ENABLE_GROUPS = 'true'
// A public origin, so the OAuth client the endpoint module builds at load
// starts quietly while the async checks below run (a loopback client_id is refused).
process.env.BASE_URL = process.env.BASE_URL || 'https://app.example'
process.env.VERCEL_URL = process.env.VERCEL_URL || 'app.example'
const require = createRequire(import.meta.url)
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

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

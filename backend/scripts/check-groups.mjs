// Checks the backend's Atmosphere Groups guards with no network: what the app
// may do as a group (api/groups/[action].js), which calls it makes for a person,
// where group sessions are kept, and the scopes it asks for.
//
//   cd backend && npm install && node scripts/check-groups.mjs

import { createRequire } from 'node:module'
import { execFileSync } from 'node:child_process'

process.env.ENABLE_SPACES = 'true'
process.env.ENABLE_GROUPS = 'true'
const require = createRequire(import.meta.url)
const groups = require('../api/groups/[action].js')
const groupOAuth = require('../lib/group-oauth.js')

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
  groups.checkActTarget(G, 'com.atproto.space.createSpace', {}, { spaceType: 'to.atpota.tracker.group' })
  groups.checkActTarget(G, 'com.atproto.space.createRecord', {}, { space: `at:space/${ME}/org.atgrp.inbox/self`, collection: 'org.atgrp.invite' })
  groups.checkActTarget(G, 'org.atgrp.listJoinRequests', {}, {})
  throws(() => groups.checkActTarget(G, 'com.atproto.space.putRecord', {}, { space: `at:space/did:plc:other/org.atgrp.members/self`, collection: 'org.atgrp.membership' }), 'another group')
  throws(() => groups.checkActTarget(G, 'com.atproto.space.createRecord', {}, { space: `at:space/${ME}/org.atgrp.inbox/self`, collection: 'to.atpota.tracker.entry' }), 'only invites in an inbox')
  throws(() => groups.checkActTarget(G, 'com.atproto.space.putRecord', {}, { space: `at://${G}/org.atgrp.about/self` }), 'not a space URI')
  throws(() => groups.checkActTarget(G, 'com.atproto.space.putRecord', {}, {}), 'a space is required')
})

check('the app is no general proxy: listed methods only, each with its HTTP method', () => {
  ok(groups.ACT_METHODS['com.atproto.space.createSpace'] === 'POST')
  ok(groups.ACT_METHODS['org.atgrp.listJoinRequests'] === 'GET')
  ok(!groups.ACT_METHODS['com.atproto.repo.putRecord'], 'no public-repo writes as the group')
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
  ok(on.ask.includes('space:org.atgrp.meta?authority=*&skey=self&action=read'), 'read any group’s profile')
  ok(on.ask.includes('space:org.atgrp.members?authority=*&skey=self&collection=org.atgrp.confirmation'), 'confirm in any group')
  ok(on.ask.includes('space:org.atgrp.inbox?skey=self&action=read&manage=create'), 'make and read your inbox')
  ok(!on.ask.includes('include:org.atgrp.authManageAdmin'), 'a PDS is never asked for the group admin set')
  ok(on.declared.includes('include:org.atgrp.authManageAdmin'), 'but the metadata declares it for the group host')
  ok(on.redirects.some((r) => r.endsWith('/groups/callback')), 'the group sign-in has its own redirect')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

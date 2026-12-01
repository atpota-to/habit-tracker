// Atmosphere Groups, the pure model (src/utils/atgroups.js) and the shapes the
// service sends (src/services/groupService.js, against a fake BFF client):
// where a group's spaces are, its profile and roster out of a space read, what
// someone's roles let them do, how they stand with a group, invites, and the
// records written as the person and as the group.
//
//   node scripts/check-atgroups.mjs

import * as A from '../src/utils/atgroups.js'
import { ATGRP } from '../src/constants/groups.js'

let passed = 0
let failed = 0
async function check(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
const eq = (a, b, msg = '') => {
  const x = JSON.stringify(a)
  const y = JSON.stringify(b)
  if (x !== y) throw new Error(`${msg}${msg ? ': ' : ''}expected ${y}, got ${x}`)
}
const ok = (v, msg = 'expected true') => {
  if (!v) throw new Error(msg)
}

const G = 'did:plc:crew'
const ME = 'did:plc:me'
const MIRA = 'did:plc:mira'
const JONAS = 'did:plc:jonas'
const MEMBERS = `at:space/${G}/org.atgrp.members/self`
const rec = (did, collection, rkey, value, space = MEMBERS) => ({ did, collection, rkey, uri: `${space}/${did}/${collection}/${rkey}`, value })

await check('a group’s spaces are at:space/<group>/org.atgrp.{meta,members}/self; your inbox under you', () => {
  eq(A.metaSpaceOf(G), `at:space/${G}/org.atgrp.meta/self`)
  eq(A.membersSpaceOf(G), MEMBERS)
  eq(A.inboxOf(ME), `at:space/${ME}/org.atgrp.inbox/self`)
  eq(A.metaSpaceOf('crew.groups.test'), null, 'a handle is no space authority')
  eq(A.groupDidOfSpace(`${MEMBERS}/${ME}/${ATGRP.confirmation}/self`), G)
})

await check('naming a group: a DID or a handle, @ and a pasted group link tidied', () => {
  ok(A.isGroupRef(G) && A.isGroupRef('@crew.groups.test') && !A.isGroupRef('crew') && !A.isGroupRef(''))
  eq(A.cleanGroupRef('  @Crew.Groups.Test '), 'crew.groups.test')
  eq(A.cleanGroupRef('https://app.test/friends/groups?group=did%3Aplc%3Acrew'), G)
})

await check('the profile counts only the group’s own about and config', () => {
  const meta = `at:space/${G}/org.atgrp.meta/self`
  const p = A.profileOf(
    [
      rec(G, ATGRP.about, 'self', { displayName: ' Morning Run Crew ', description: 'Early miles.', website: 'javascript:alert(1)' }, meta),
      rec(G, ATGRP.config, 'self', { joinPolicy: 'approval' }, meta),
      rec(MIRA, ATGRP.about, 'self', { displayName: 'Not the group' }, meta),
    ],
    G,
  )
  eq(p.about.displayName, 'Morning Run Crew')
  eq(p.about.website, '', 'only an http(s) website')
  eq(p.config.joinPolicy, 'approval')
  eq(A.groupName(p, 'crew.groups.test'), 'Morning Run Crew')
  eq(A.groupName({ about: null }, 'crew.groups.test'), '@crew.groups.test')
  eq(A.groupName(null, null), 'A group')
})

const ROLES = [
  rec(G, ATGRP.role, 'admin', { permissions: ['include:org.atgrp.authManageAdmin', 'space:*?manage=create&manage=delete'], canAssign: ['*'] }),
  rec(G, ATGRP.role, 'member', { default: true, permissions: [] }),
  rec(G, ATGRP.role, 'pacer', { displayName: 'Pace setter', permissions: ['space:org.atgrp.members?skey=self&collection=org.atgrp.membership&action=create', 'space:org.atgrp.inbox?authority=*&skey=self&collection=org.atgrp.invite&action=read_self&action=create'], canAssign: ['member'] }),
  rec(G, ATGRP.role, 'x', { permissions: ['include:org.atgrp.authManageAdmin'] }),
]
const roster = A.buildRoster(
  [
    ...ROLES,
    rec(G, ATGRP.membership, ME, { roles: ['member', 'admin'], createdAt: '2026-11-01T00:00:00Z' }),
    rec(G, ATGRP.membership, MIRA, { roles: ['member', 'pacer'], createdAt: '2026-11-02T00:00:00Z' }),
    rec(G, ATGRP.membership, JONAS, { roles: ['member'], createdAt: '2026-11-03T00:00:00Z' }),
    rec(MIRA, ATGRP.membership, 'did:plc:sneaky', { roles: ['admin'] }),
    rec(ME, ATGRP.confirmation, 'self', { createdAt: '2026-11-01T00:00:00Z' }),
    rec(MIRA, ATGRP.confirmation, 'self', { createdAt: '2026-11-02T00:00:00Z' }),
    rec('did:plc:gone', ATGRP.confirmation, 'self', { createdAt: '2026-10-01T00:00:00Z' }),
    rec(G, ATGRP.space, '3k1', { space: `at:space/${G}/to.atpota.tracker.group/3k1`, createdAt: '2026-11-01T00:00:00Z' }),
    rec(G, ATGRP.space, '3k0', { space: `at:space/${G}/com.example.forum/general`, createdAt: '2026-10-01T00:00:00Z' }),
    rec(G, ATGRP.space, '3k2', { space: `at:space/did:plc:other/to.atpota.tracker.group/3k2`, createdAt: '2026-09-01T00:00:00Z' }),
    rec(G, ATGRP.rule, 'r2', { title: 'Log honestly', text: 'Only miles you ran.', order: 2 }),
    rec(G, ATGRP.rule, 'r1', { title: 'Be kind', text: '', order: 1 }),
    rec(G, ATGRP.rule, 'r3', { title: '  ', text: 'no title' }),
  ],
  G,
)

await check('the roster: roles admin first, memberships only from the group, confirmations only beside one', () => {
  eq(roster.roles.map((r) => r.id), ['admin', 'pacer', 'member'], 'a role id under 3 letters is no role')
  eq(roster.members.map((m) => [m.did, m.confirmed]), [[ME, true], [MIRA, true], [JONAS, false]])
  ok(!roster.members.some((m) => m.did === 'did:plc:sneaky'), 'a member’s own membership record is ignored')
  ok(!roster.members.some((m) => m.did === 'did:plc:gone'), 'a confirmation without a membership is ignored')
  eq(A.memberOf(roster, MIRA).createdAt, '2026-11-02T00:00:00Z')
})

await check('the tracker space is the oldest of its type the group’s own index lists', () => {
  eq(A.trackerSpaceOf(roster), `at:space/${G}/to.atpota.tracker.group/3k1`)
  eq(roster.spaces.length, 2, 'an index entry under another authority is dropped')
  eq(A.trackerSpaceOf({ spaces: [] }), null)
})

await check('rules in their order; one without a title is left out', () => {
  eq(roster.rules.map((r) => r.title), ['Be kind', 'Log honestly'])
})

await check('role names: displayName, else the id made readable; `member` says nothing on its own', () => {
  eq(A.roleName({ id: 'admin' }), 'Admin')
  eq(A.roleName({ id: 'pace-setter' }), 'Pace setter')
  eq(A.roleName({ id: 'pacer', displayName: 'Pace setter' }), 'Pace setter')
  eq(A.rolesWords(roster, A.memberOf(roster, MIRA)), 'Pace setter')
  eq(A.rolesWords(roster, A.memberOf(roster, JONAS)), '')
})

await check('abilities: the admin set covers it all; a narrow role only what it names', () => {
  const me = A.abilitiesOf(roster, ME, G)
  eq([me.admin, me.editProfile, me.editJoinPolicy, me.admit, me.invite, me.assignRoles, me.remove, me.createSpace, me.assignable], [true, true, true, true, true, true, true, true, '*'])
  const mira = A.abilitiesOf(roster, MIRA, G)
  eq([mira.admin, mira.editProfile, mira.editJoinPolicy, mira.admit, mira.invite, mira.assignRoles, mira.remove, mira.createSpace], [false, false, false, true, true, false, false, false])
  const jonas = A.abilitiesOf(roster, JONAS, G)
  ok(!A.managesAnything(jonas), 'a plain member manages nothing')
  ok(A.managesAnything(mira), 'a pace setter can let people in')
  ok(A.abilitiesOf(roster, G, G).admin, 'the group account itself may do everything')
  ok(!A.managesAnything(A.abilitiesOf(roster, 'did:plc:stranger', G)), 'a stranger nothing')
})

await check('role changes: only roles you may assign, and `member` never comes off', () => {
  ok(A.canChangeRoles('*', ['member'], ['member', 'admin']))
  ok(!A.canChangeRoles(['member'], ['member'], ['member', 'admin']), 'pacer may not give admin')
  ok(!A.canChangeRoles('*', ['member', 'admin'], ['admin']), 'member stays')
  ok(A.canChangeRoles(['pacer'], ['member'], ['member', 'pacer']))
  const me = A.abilitiesOf(roster, ME, G)
  ok(A.canRemove(me, A.memberOf(roster, MIRA)))
  ok(!A.canRemove({ remove: true, assignable: ['member'] }, A.memberOf(roster, MIRA)), 'removing a pacer needs pacer in canAssign')
})

await check('how someone stands: member, confirm, pending, invited, then the policy', () => {
  eq(A.joinState({ member: true, confirmed: true }), 'member')
  eq(A.joinState({ member: true, confirmed: false }), 'confirm')
  eq(A.joinState({ pending: true, joinPolicy: 'open' }), 'pending')
  eq(A.joinState({ invited: true, joinPolicy: 'invite' }), 'invited', 'an invite admits under any policy')
  eq(['open', 'approval', 'invite', null].map((joinPolicy) => A.joinState({ joinPolicy })), ['open', 'approval', 'closed', 'unknown'])
  eq(A.joinWords('closed').action, null, 'invite only: nothing to press')
  eq(A.joinWords('approval').action, 'Ask to join')
  eq(A.joinWords('open').action, 'Join')
  eq(A.joinOutcome({ status: 'admitted', membership: {} }), 'admitted')
  eq(A.joinOutcome({ status: 'pending' }), 'pending')
})

await check('invites: each group’s newest unexpired one, only from the group that wrote it', () => {
  const inbox = `at:space/${ME}/org.atgrp.inbox/self`
  const list = A.invitesFrom(
    [
      rec(G, ATGRP.invite, 'a', { createdAt: '2026-11-01T00:00:00Z', message: 'Run with us' }, inbox),
      rec(G, ATGRP.invite, 'b', { createdAt: '2026-11-20T00:00:00Z', message: ' Sunday? ' }, inbox),
      rec('did:plc:old', ATGRP.invite, 'c', { createdAt: '2026-10-01T00:00:00Z', expiresAt: '2026-11-01T00:00:00Z' }, inbox),
      rec('did:plc:other', 'to.atpota.tracker.entry', 'd', {}, inbox),
    ],
    new Date('2026-12-01T00:00:00Z'),
  )
  eq(list.map((i) => [i.group, i.message]), [[G, 'Sunday?']])
})

await check('records: a confirmation, a membership that keeps `member`, an invite, an about that drops blanks', () => {
  eq(A.confirmationRecord(new Date('2026-12-01T00:00:00Z')), { $type: ATGRP.confirmation, createdAt: '2026-12-01T00:00:00.000Z' })
  eq(A.membershipRecord(['admin', 'Bad Role'], '2026-12-01T00:00:00Z'), { $type: ATGRP.membership, roles: ['member', 'admin'], createdAt: '2026-12-01T00:00:00Z' })
  eq(A.inviteRecord({ message: '  ' }, new Date('2026-12-01T00:00:00Z')), { $type: ATGRP.invite, createdAt: '2026-12-01T00:00:00.000Z' })
  eq(A.aboutRecord({ displayName: 'Crew', avatar: { ref: { $link: 'bafy' } }, website: 'https://x.test' }, { description: '', website: '' }), { $type: ATGRP.about, displayName: 'Crew', avatar: { ref: { $link: 'bafy' } } })
  eq(A.configRecord('open'), { $type: ATGRP.config, joinPolicy: 'open' })
  eq(A.trackerSpacePolicy(), { $type: 'org.atgrp.policy', grants: [{ role: 'member', read: true, write: true }] })
})

await check('words: a group’s row, the join policy, the address New group asks for', () => {
  eq(A.groupRowLine({ roles: 'Admin', count: 12 }), 'Admin · 12 members')
  eq(A.groupRowLine({ roles: '', count: 1 }), '1 member')
  eq(A.groupRowLine({ state: 'pending' }), 'Asked to join')
  eq(A.joinPolicyWords('approval'), 'People ask, and an admin lets them in')
  eq(A.addressProblem(''), 'Give the group an address.')
  eq(A.addressProblem('ab'), 'At least 3 letters or numbers.')
  eq(A.addressProblem('-crew'), 'Lowercase letters, numbers and hyphens only, not at either end.')
  eq(A.addressProblem('morning-crew'), null)
  eq(A.suggestAddress('Morning Run Crew! (Café)'), 'morning-run-crew-cafe')
  eq(A.groupErrorWords({ code: 'HandleTaken' }), 'That address is taken. Try another.')
  eq(A.groupErrorWords({ code: 'Whatever' }, 'Couldn’t.'), 'Couldn’t.')
})

// ---- the service, against a fake BFF client ----

const svc = await import('../src/services/groupService.js')
const calls = []
const client = {
  capabilities: { spaces: true, groups: true, groupGrant: true },
  readSpace: async (space, collections, opts = {}) => {
    calls.push(['read', space, collections, opts.dids || null])
    return { records: [], members: [], partial: false }
  },
  groupRpc: async (method, body) => {
    calls.push(['rpc', method, body])
    return { status: 'pending' }
  },
  asGroup: async (group, method, body) => {
    calls.push(['act', group, method, body])
    return { uri: 'at:space/x/y/z/a/b/c', space: `at:space/${G}/to.atpota.tracker.group/new` }
  },
}
const agentCalls = []
const agent = {
  com: {
    atproto: {
      space: {
        createSpace: async (p) => {
          agentCalls.push(['createSpace', p])
          throw Object.assign(new Error('exists'), { code: 'SpaceAlreadyExists' })
        },
        putRecord: async (p) => agentCalls.push(['putRecord', p]),
        deleteRecord: async (p) => agentCalls.push(['deleteRecord', p]),
      },
    },
  },
}

await check('as the person: the inbox is a publicWrite memberspace; an existing one is fine', async () => {
  eq(await svc.ensureInbox(agent, ME), `at:space/${ME}/org.atgrp.inbox/self`)
  const p = agentCalls.find((c) => c[0] === 'createSpace')[1]
  eq([p.spaceType, p.skey, p.policy.$type, p.policy.publicWrite, p.policy.publicRead], ['org.atgrp.inbox', 'self', 'com.atproto.memberspace.policy', true, false])
})

await check('as the person: the roster is two reads, the group’s records from its repo, confirmations from everyone', async () => {
  calls.length = 0
  await svc.loadRoster(client, G)
  const reads = calls.filter((c) => c[0] === 'read')
  eq(reads.map((r) => [r[1], r[2], r[3]]), [
    [MEMBERS, [ATGRP.role, ATGRP.membership, ATGRP.space, ATGRP.rule], [G]],
    [MEMBERS, [ATGRP.confirmation], null],
  ])
})

await check('as the person: join, leave and confirm go where they should', async () => {
  calls.length = 0
  agentCalls.length = 0
  await svc.requestJoin(client, G, { message: '  hi  ' })
  eq(calls[0], ['rpc', ATGRP.requestJoin, { group: G, input: { group: G, message: 'hi' } }])
  await svc.confirmMembership(agent, ME, G)
  eq(agentCalls[0][1], { space: MEMBERS, repo: ME, collection: ATGRP.confirmation, rkey: 'self', record: agentCalls[0][1].record })
  await svc.leaveGroup(client, agent, ME, G)
  eq(calls[1][1], ATGRP.leaveGroup)
  eq(agentCalls[1][0], 'deleteRecord', 'and the confirmation goes')
})

await check('as the group: about, memberships and invites in the right spaces and repos', async () => {
  calls.length = 0
  await svc.saveAbout(client, G, { displayName: 'Crew' }, { description: 'Early' })
  await svc.putMembership(client, G, MIRA, ['admin'])
  await svc.sendInvite(client, G, JONAS, { message: 'Come run' })
  await svc.createTrackerSpace(client, G)
  const [about, membership, invite, space] = calls
  eq([about[2], about[3].input.space, about[3].input.repo, about[3].input.collection, about[3].input.rkey], ['com.atproto.space.putRecord', `at:space/${G}/org.atgrp.meta/self`, G, ATGRP.about, 'self'])
  eq([membership[3].input.space, membership[3].input.rkey, membership[3].input.record.roles], [MEMBERS, MIRA, ['member', 'admin']])
  eq([invite[2], invite[3].input.space, invite[3].input.repo, invite[3].input.collection], ['com.atproto.space.createRecord', `at:space/${JONAS}/org.atgrp.inbox/self`, G, ATGRP.invite])
  eq([space[2], space[3].input.spaceType, space[3].input.policy.$type], ['com.atproto.space.createSpace', 'to.atpota.tracker.group', 'org.atgrp.policy'])
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

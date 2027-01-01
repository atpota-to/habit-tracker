// Atmosphere Groups, the pure model (src/utils/atgroups.js) and the shapes the
// service sends (src/services/groupService.js, against a fake BFF client):
// where a group's spaces are, its profile and roster out of a space read, what
// someone's roles let them do, how they stand with a group, invites, and the
// records written as the person and as the group. Then the store
// (src/state/groupStore.js) over made-up groups: what a launch reads and what
// waits for a screen, and what it says of somebody who couldn't be read.
//
//   node scripts/check-atgroups.mjs

import path from 'node:path'
import { fileURLToPath } from 'node:url'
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
const MEMBERS_SPACE = [
  ...ROLES,
  rec(G, ATGRP.membership, ME, { roles: ['member', 'admin'], createdAt: '2026-11-01T00:00:00Z' }),
  rec(G, ATGRP.membership, MIRA, { roles: ['member', 'pacer'], createdAt: '2026-11-02T00:00:00Z' }),
  rec(G, ATGRP.membership, JONAS, { roles: ['member'], createdAt: '2026-11-03T00:00:00Z' }),
  rec(MIRA, ATGRP.membership, 'did:plc:sneaky', { roles: ['admin'] }),
  rec(ME, ATGRP.confirmation, 'self', { createdAt: '2026-11-01T00:00:00Z' }),
  rec(MIRA, ATGRP.confirmation, 'self', { createdAt: '2026-11-02T00:00:00Z' }),
  rec('did:plc:gone', ATGRP.confirmation, 'self', { createdAt: '2026-10-01T00:00:00Z' }),
  rec(G, ATGRP.space, '3k1', { space: `at:space/${G}/app.ethogram.group/3k1`, createdAt: '2026-11-01T00:00:00Z' }),
  rec(G, ATGRP.space, '3k0', { space: `at:space/${G}/com.example.forum/general`, createdAt: '2026-10-01T00:00:00Z' }),
  rec(G, ATGRP.space, '3k2', { space: `at:space/did:plc:other/app.ethogram.group/3k2`, createdAt: '2026-09-01T00:00:00Z' }),
  rec(G, ATGRP.rule, 'r2', { title: 'Log honestly', text: 'Only miles you ran.', order: 2 }),
  rec(G, ATGRP.rule, 'r1', { title: 'Be kind', text: '', order: 1 }),
  rec(G, ATGRP.rule, 'r3', { title: '  ', text: 'no title' }),
]
const roster = A.buildRoster(MEMBERS_SPACE, G, A.withConfirmations(null, { records: MEMBERS_SPACE }))

await check('the roster: roles admin first, memberships only from the group, confirmations only beside one', () => {
  eq(roster.roles.map((r) => r.id), ['admin', 'pacer', 'member'], 'a role id under 3 letters is no role')
  eq(roster.members.map((m) => [m.did, m.confirmed]), [[ME, true], [MIRA, true], [JONAS, false]])
  ok(!roster.members.some((m) => m.did === 'did:plc:sneaky'), 'a member’s own membership record is ignored')
  ok(!roster.members.some((m) => m.did === 'did:plc:gone'), 'a confirmation without a membership is ignored')
  eq(A.memberOf(roster, MIRA).createdAt, '2026-11-02T00:00:00Z')
})

await check('who confirmed is yes, no or not known: only an answer makes it no, and one host’s silence changes nobody', () => {
  const said = (known) => [ME, MIRA, JONAS].map((d) => A.confirmedOf(known, d))
  const wrote = (...dids) => dids.map((d) => rec(d, ATGRP.confirmation, 'self', {}))
  const quiet = (...dids) => dids.map((did) => ({ did, collection: ATGRP.confirmation, error: 'timed out' }))
  eq(A.buildRoster(MEMBERS_SPACE, G).members.map((m) => m.confirmed), [null, null, null], 'nobody asked')
  eq(said(A.withConfirmations(null, { records: [], failures: quiet(ME) }, [ME])), [null, null, null], 'asked, and no answer')
  const mine = A.withConfirmations(null, { records: wrote(ME) }, [ME])
  eq(said(mine), [true, null, null], 'the others are still not known')
  const all = A.withConfirmations(mine, { records: wrote(ME, MIRA), failures: quiet(JONAS) })
  eq(said(all), [true, true, null], 'everyone asked: one didn’t answer')
  eq(said(A.withConfirmations(all, { records: wrote(JONAS), failures: quiet(ME, MIRA) })), [true, true, true], 'as they were known')
  eq(said(A.withConfirmations(all, { records: wrote(MIRA) })), [false, true, false], 'asked, and they never wrote one')
  eq(said(A.withConfirmations(all, { records: [] }, [ME])), [false, true, null], 'by name: only them')
  eq(A.withConfirmations(all, { records: [] }, [ME]).rest, false)
  const none = A.withConfirmations(null, { records: [] })
  eq([said(none), said(A.withConfirmations(none, { records: wrote(MIRA), failures: quiet(JONAS) }))], [[false, false, false], [false, true, null]], 'one who has written since, and whose host is silent')
  eq(A.withConfirmed(roster, all).members.map((m) => m.confirmed), [true, true, null])
  eq(A.withConfirmed(null, all), null)
})

await check('how many are in a group: everyone who confirmed, else the last count as far as it can still hold, else no count', () => {
  const entry = (confirmed, lastCount = null, rest = false) => ({ roster: { members: confirmed.map((c) => ({ confirmed: c })) }, confirmations: { said: {}, rest }, lastCount })
  eq(A.memberCount(null), null)
  eq(A.memberCount({ roster: null, lastCount: 12 }), 12)
  eq(A.memberCount(entry([true, null, null], null, null)), null, 'only you were asked')
  eq(A.memberCount(entry([true, null, null], 3, null)), 3)
  eq(A.memberCount(entry([true, null, null], 9, null)), 3, 'six have gone')
  eq(A.memberCount(entry([true, true, null], 1, null)), 2)
  eq(A.memberCount(entry([true, true, false], 9)), 2, 'all known')
  eq(A.memberCount(entry([true, true, null], null)), 2, 'everyone asked, one didn’t answer')
  eq(A.memberCount(entry([true, true, null], 3)), 3)
})

await check('the tracker space is the oldest of its type the group’s own index lists', () => {
  eq(A.trackerSpaceOf(roster), `at:space/${G}/app.ethogram.group/3k1`)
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
  eq(A.joinState({ member: true, confirmed: null }), 'member', 'never told to confirm because nobody could say')
  eq(A.joinState({ pending: true, joinPolicy: 'open' }), 'pending')
  eq(A.joinState({ invited: true, joinPolicy: 'invite' }), 'invited', 'an invite admits under any policy')
  eq(['open', 'approval', 'invite', null].map((joinPolicy) => A.joinState({ joinPolicy })), ['open', 'approval', 'closed', 'unknown'])
  const roster = { members: [] }
  eq(A.countsAsMember({ mine: true }), true, 'one of your groups, its member list still to come: never offered Join')
  eq(A.countsAsMember({ mine: true, rosterState: 'loading' }), true)
  eq(A.countsAsMember({ mine: true, rosterState: 'error' }), true, 'nor when the list could not be read')
  eq(A.countsAsMember({ mine: true, rosterState: 'closed' }), false, 'its list is not yours to read any more')
  eq(A.countsAsMember({ mine: true, roster, rosterState: 'ready' }), false, 'the list, once read, says')
  eq(A.countsAsMember({ member: { did: 'did:plc:me' }, roster, rosterState: 'ready' }), true)
  eq(A.countsAsMember({ rosterState: 'loading' }), false, 'somebody else’s group')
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
      rec('did:plc:other', 'app.ethogram.entry', 'd', {}, inbox),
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
  eq(A.groupErrorWords({ code: 'InvalidHandle' }), 'That address can’t be used here. Try another.')
  eq(A.groupErrorWords({ code: 'NameNotAllowed' }), 'That name can’t be used here. Try another.')
  eq(A.groupErrorWords({ code: 'RateLimitExceeded' }), 'That’s too many for now. Try again later.')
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
    return { uri: 'at:space/x/y/z/a/b/c', space: `at:space/${G}/app.ethogram.group/new` }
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

await check('as the person: the roster is one read of the group’s repo and yours; everyone’s confirmations another', async () => {
  calls.length = 0
  await svc.loadRoster(client, G, ME)
  await svc.loadRoster(client, G, G)
  await svc.loadConfirmations(client, G)
  const all = [ATGRP.role, ATGRP.membership, ATGRP.space, ATGRP.rule, ATGRP.confirmation]
  eq(calls, [
    ['read', MEMBERS, all, [G, ME]],
    ['read', MEMBERS, all, [G]],
    ['read', MEMBERS, [ATGRP.confirmation], null],
  ])
  const failing = (...failures) => ({ readSpace: async () => ({ records: [], partial: true, failures }) })
  const no = await svc.loadRoster(failing({ did: G, collection: ATGRP.rule, error: 'timed out' }), G, ME).catch((e) => e.message)
  eq(no, 'timed out', 'a group read in part isn’t a group with no rules')
  ok(await svc.loadRoster(failing({ did: ME, collection: ATGRP.role, error: 'x' }, { did: ME, collection: ATGRP.confirmation, error: 'x' }), G, ME), 'your own host not answering is no matter')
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
  eq([space[2], space[3].input.spaceType, space[3].input.policy.$type], ['com.atproto.space.createSpace', 'app.ethogram.group', 'org.atgrp.policy'])
})

// ---- running a group: roles, rules, policies ----

await check('a role’s capabilities: the permission sets and narrow grants the app names, the rest kept as they are', () => {
  const role = { permissions: ['include:org.atgrp.authManageBasic', 'space:org.atgrp.members?action=create&collection=org.atgrp.membership&skey=self', 'rpc:com.example.thing'] }
  const { ids, other } = A.capabilitiesOf(role.permissions)
  eq(ids, ['basic', 'admit'], 'params in any order still name the grant')
  eq(other, ['rpc:com.example.thing'])
  eq(A.roleSummary(role), 'Edit its profile and rules, let people in and one more permission')
  eq(A.roleSummary({ permissions: ['include:org.atgrp.authManageAdmin'] }), 'Runs the group')
  eq(A.roleSummary({ permissions: [] }), 'Takes part')
  const rec = A.roleRecord({ displayName: ' Pace setter ', capabilities: ['admit', 'invite'], other, canAssign: ['member', 'Bad Id'] })
  eq(rec.displayName, 'Pace setter')
  ok(rec.permissions.includes('rpc:com.example.thing'), 'a permission the app doesn’t name survives an edit')
  eq(rec.canAssign, ['member'], 'only valid role ids')
  eq(A.roleRecord({ canAssign: ['member', '*'] }).canAssign, ['*'])
})

await check('a role’s name, id and whether it can go', () => {
  const roster = { roles: [{ id: 'admin' }, { id: 'member' }, { id: 'pace-setter' }], members: [{ did: MIRA, roles: ['member', 'pace-setter'] }] }
  eq(A.roleIdFrom('Pace setter'), 'pace-setter')
  eq(A.roleIdFrom('Café crew!'), 'cafe-crew')
  eq(A.roleProblem({ displayName: 'Pace setter' }, roster, { isNew: true })?.message, 'There’s a role with that name already.')
  eq(A.roleProblem({ displayName: 'Ok' }, roster, { isNew: true })?.field, 'name', 'too short for an id')
  eq(A.roleProblem({ displayName: 'Lead' }, roster, { isNew: true }), null)
  ok(A.roleDeleteProblem(roster, 'member'), 'member stays')
  eq(A.roleDeleteProblem(roster, 'pace-setter'), 'One person has this role. Take it off them first.')
  eq(A.roleDeleteProblem(roster, 'admin'), null)
  ok(A.canEditRole({ editRoles: true, assignable: '*' }, 'admin'))
  ok(!A.canEditRole({ editRoles: true, assignable: ['member'] }, 'admin'), 'only roles you can give')
  ok(!A.canEditRole({ editRoles: false, assignable: '*' }, 'admin'))
})

await check('what you can give: the host’s word where it says, else what your own roles hold', () => {
  const roster = { roles: [{ id: 'admin', permissions: ['include:org.atgrp.authManageAdmin'] }, { id: 'member', permissions: [] }], members: [{ did: ME, roles: ['member', 'admin'] }] }
  const mine = A.grantableCapabilities(roster, ME)
  ok(mine.includes('admin') && mine.includes('invite') && !mine.includes('spaces'), 'the admin set covers what is inside it, not space management')
  eq(A.grantableCapabilities(roster, ME, ['include:org.atgrp.authManageBasic', { scope: 'space:*?manage=update' }]), ['basic', 'configure'])
  eq(A.grantableCapabilities(roster, MIRA), [], 'not a member: nothing')
})

await check('rules: a title is needed; an order renumbers only what changes, whatever the rules became meanwhile', () => {
  eq(A.ruleProblem({ title: ' ' })?.field, 'title')
  eq(A.ruleRecord({ title: 'Be kind', text: '', order: 2 }), { $type: ATGRP.rule, title: 'Be kind', text: '', order: 2 })
  const rules = [{ rkey: 'a', order: 0 }, { rkey: 'b', order: 1 }, { rkey: 'c', order: 2 }]
  const writes = (list, rkeys) => A.orderRules(list, rkeys).map((w) => [w.rule.rkey, w.order])
  eq(writes(rules, ['c', 'a', 'b']), [['c', 0], ['a', 1], ['b', 2]])
  eq(writes(rules, ['a', 'c', 'b']), [['c', 1], ['b', 2]], 'the first stays as it is')
  eq(writes(rules, ['a', 'b', 'c']), [], 'already so')
  eq(writes(rules, ['c', 'c', 'gone', 'a', 'c']), [['c', 0], ['a', 1], ['b', 2]], 'repeats and a rule that has gone passed over, one not named last')
  eq(A.rulesInOrder(rules, ['b']).map((r) => r.rkey), ['b', 'a', 'c'], 'those not named keep their own order')
  eq([writes(rules, null), writes(null, ['a'])], [[], []])
  eq(writes([{ rkey: 'a', order: null }, { rkey: 'b', order: null }], ['b', 'a']), [['b', 0], ['a', 1]], 'rules without an order get one')
})

await check('policies: who can see it, and who takes part in tracking, keeping what else a grant does', () => {
  const meta = A.withPublicRead({ $type: ATGRP.policy, grants: [{ role: 'member', read: true }] }, false)
  eq([meta.publicRead, meta.grants.length], [false, 1])
  const tracker = { $type: ATGRP.policy, grants: [{ role: 'member', read: true, write: true }, { role: 'admin', read: true, write: true, permissions: ['space:*?manage=update'] }] }
  eq(A.rolesTakingPart(tracker), ['member', 'admin'])
  const next = A.withRolesTakingPart(tracker, ['pacer'])
  eq(next.grants, [{ role: 'admin', read: false, write: false, permissions: ['space:*?manage=update'] }, { role: 'pacer', read: true, write: true }], 'member drops; admin keeps its permissions')
  eq(A.rolesTakingPart(next), ['pacer'])
})

// ---- notifications and finding groups ----

await check('group notifications: an invite, being let in, people waiting; newest first, named by the group', () => {
  const groups = {
    [G]: { handle: 'crew.groups.test', profile: { about: { displayName: 'Crew' } }, requests: [{ member: MIRA, createdAt: '2026-10-17T09:00:00Z' }, { member: JONAS, createdAt: '2026-10-18T09:00:00Z' }] },
    'did:plc:walk': { handle: 'walk.groups.test', profile: null },
  }
  const rows = A.groupNotifications({
    invites: [{ group: 'did:plc:walk', message: 'Come along', createdAt: '2026-10-16T12:00:00Z' }],
    events: [{ type: 'group_admitted', group: G, at: '2026-10-15T08:00:00Z' }],
    groups,
    mine: [G],
  })
  eq(rows.map((r) => r.type), ['group_requests', 'group_invite', 'group_admitted'])
  eq([rows[0].record.count, rows[0].created_at, rows[0].group_name], [2, '2026-10-18T09:00:00Z', 'Crew'])
  eq([rows[1].group_name, rows[1].record.message, rows[1].actor_did], ['@walk.groups.test', 'Come along', 'did:plc:walk'])
  ok(new Set(rows.map((r) => r.key)).size === 3, 'distinct keys')
  eq(A.groupNotifications({ mine: [G], groups: { [G]: { requests: [] } } }), [], 'nobody waiting: no row')
})

// ---- the store's one save of the rules' order, over the same service ----

await check('setRuleOrder: one put a rule whose number changes, none for the order they are in; stopped half way, it reads what the host has, and can be asked again', async () => {
  const store = await import('../src/state/groupStore.js')
  const row = (rkey, title, order) => rec(G, ATGRP.rule, rkey, { $type: ATGRP.rule, title, text: '', order })
  let host = [row('a', 'Log it', 1), row('b', 'Be kind', 2), row('c', 'Be early', 3)]
  let puts = []
  let reads = 0
  let landing = Infinity
  // Never awaited: with no spaces read here, the store waits for them before it reads anything itself.
  store.initGroups(
    {
      ...client,
      agent,
      readSpace: async (space, collections) => {
        if (collections.includes(ATGRP.rule)) reads++
        return { records: collections.includes(ATGRP.rule) ? host : [], partial: false }
      },
      asGroup: async (group, method, { input }) => {
        puts.push([method, input.rkey, input.record.title, input.record.order])
        if (puts.length > landing) throw Object.assign(new Error('Not allowed'), { code: 'Forbidden' })
        host = host.map((r) => (r.rkey === input.rkey ? { ...r, value: input.record } : r))
        return {}
      },
    },
    ME,
  )
  const held = () => store.getGroupState().groups[G].roster.rules.map((r) => [r.rkey, r.order])
  await store.loadRoster(G)
  eq(await store.setRuleOrder(G, ['a', 'b', 'c']), true)
  eq(puts, [], 'the order they are in, whatever their numbers')
  eq(await store.setRuleOrder(G, ['c', 'a', 'b']), true)
  eq(puts, [['com.atproto.space.putRecord', 'c', 'Be early', 0]], 'a and b keep the numbers they have')
  eq([held(), reads], [[['c', 0], ['a', 1], ['b', 2]], 1], 'kept, with nothing read again')
  // The second of three is refused, and another admin has renamed a rule since.
  puts = []
  landing = 1
  host = host.map((r) => (r.rkey === 'a' ? { ...r, value: { ...r.value, title: 'Log real miles' } } : r))
  eq(await store.setRuleOrder(G, ['b', 'c', 'a']), null)
  eq([puts.length, reads], [2, 2], 'stopped at the refusal, then read again')
  eq(store.getGroupState().groups[G].roster.rules.map((r) => r.title), ['Be kind', 'Be early', 'Log real miles'])
  eq(held(), [['b', 0], ['c', 0], ['a', 1]], 'the one that landed, as the host has it')
  // The first refused: nothing changed there, so nothing is read.
  puts = []
  landing = 0
  eq([await store.setRuleOrder(G, ['a', 'b', 'c']), puts.length, reads], [null, 1, 2])
  // The last refused: a and b share a number, so only their keys put them as asked. Asked again, the one still out is sent.
  host = [row('a', 'Log it', 0), row('b', 'Be kind', 1), row('c', 'Be early', 2)]
  await store.loadRoster(G)
  puts = []
  landing = 2
  eq([await store.setRuleOrder(G, ['c', 'a', 'b']), held()], [null, [['c', 0], ['a', 1], ['b', 1]]])
  puts = []
  landing = Infinity
  eq([await store.setRuleOrder(G, ['c', 'a', 'b']), puts.map((p) => [p[1], p[3]]), held()], [true, [['b', 2]], [['c', 0], ['a', 1], ['b', 2]]])
  store.resetGroups()
})

await check('find a group: declared groups with a readable profile, less yours, invites and blocks', () => {
  const profile = (name, policy, description = '') => ({ profileState: 'ready', profile: { about: { displayName: name, description }, config: { joinPolicy: policy } } })
  const long = 'Cold water at 7, coffee at 8. Any pace, any stroke, all year round at the lido on the common by the bandstand.'
  const groups = {
    'did:plc:swim': { handle: 'swim.groups.test', ...profile('Swimmers', 'open', long) },
    'did:plc:closed': { profileState: 'closed' },
    [G]: profile('Crew', 'approval'),
    'did:plc:walk': profile('Walkers', 'open'),
    'did:plc:bad': profile('Spam', 'open'),
    'did:plc:loading': { profileState: 'loading' },
  }
  const rows = A.findGroupRows({ list: ['did:plc:swim', 'did:plc:closed', G, 'did:plc:walk', 'did:plc:bad', 'did:plc:loading'], groups, mine: [G], invites: [{ group: 'did:plc:walk' }], blocked: ['did:plc:bad'] })
  eq(rows.map((r) => r.name), ['Swimmers'])
  ok(rows[0].line.startsWith('Open to join · Cold water'), rows[0].line)
  ok(rows[0].line.endsWith('…') && !/\s…$/.test(rows[0].line) && rows[0].line.length < 110, `cut at a word: ${rows[0].line}`)
})

// ---- the store, over made-up groups ----

const esbuild = await import('esbuild').catch(() => null)
const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')

// A page of its own: the store with its spaces, `declared` the groups the index lists.
async function page(declared = []) {
  const out = await esbuild.build({
    stdin: { contents: `export * as groups from './src/state/groupStore.js'\nexport * as spaces from './src/state/spaceStore.js'`, resolveDir: ROOT, loader: 'js' },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'index',
        setup(build) {
          build.onLoad({ filter: /services[\\/]supabase\.js$/ }, () => ({
            contents: `const q = { select: () => q, order: () => q, limit: async () => ({ data: ${JSON.stringify(declared.map((did) => ({ did })))} }) }\nexport const supabase = { from: () => q }`,
          }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(`${out.outputFiles[0].text}\n//${Math.random()}`).toString('base64')}`)
}

// The groups' hosts and their members'. `groups[did]` is { members: { [did]:
// roles }, confirmed: [did], requests, closed (its profile too), name }. `down`:
// the DIDs whose hosts don't answer; `unheard`: writers the group's host hasn't
// heard from yet; `hold()` may keep a read on its way.
function world(groups) {
  const w = { groups, down: new Set(), unheard: new Set(), reads: [], out: 0, most: 0, hold: null }
  const mineOf = (did) => Object.keys(groups).filter((g) => groups[g].confirmed.includes(did))
  w.client = {
    capabilities: { spaces: true, groups: true, groupGrant: true },
    agent: {
      com: {
        atproto: {
          space: {
            listSpaces: async ({ spaceType }) => ({ data: { spaces: spaceType === ATGRP.members ? mineOf(ME).map((g) => ({ space: A.membersSpaceOf(g) })) : [] } }),
            createSpace: async () => ({ data: {} }),
            putRecord: async ({ space, repo }) => void groups[A.groupDidOfSpace(space)].confirmed.push(repo),
            deleteRecord: async ({ space, repo }) => {
              const g = groups[A.groupDidOfSpace(space)]
              g.confirmed = g.confirmed.filter((d) => d !== repo)
            },
          },
        },
      },
    },
    readSpace: async (space, collections, { dids } = {}) => {
      const did = A.groupDidOfSpace(space)
      const kind = space.includes(ATGRP.meta) ? 'profile' : space.includes(ATGRP.inbox) ? 'inbox' : dids ? 'roster' : 'members'
      const answer = () => {
        const g = groups[did]
        if (kind === 'inbox') return { records: [], partial: false, failures: [] }
        if (kind === 'profile' ? g.closed : !g.members[ME]) throw Object.assign(new Error('Not found'), { code: 'SpaceNotFound' })
        const all = [
          rec(did, ATGRP.about, 'self', { displayName: g.name || did }, space),
          ...ROLES.map((r) => ({ ...r, did })),
          ...Object.entries(g.members).map(([m, roles]) => rec(did, ATGRP.membership, m, { roles }, space)),
          ...g.confirmed.map((m) => rec(m, ATGRP.confirmation, 'self', {}, space)),
        ]
        const from = dids || [did, ...g.confirmed.filter((d) => !w.unheard.has(d))]
        const failures = from.filter((d) => w.down.has(d)).flatMap((d) => collections.map((collection) => ({ did: d, collection, error: 'timed out' })))
        return { records: all.filter((r) => collections.includes(r.collection) && from.includes(r.did) && !w.down.has(r.did)), partial: !!failures.length, failures }
      }
      w.reads.push([kind, did])
      w.out++
      w.most = Math.max(w.most, w.out)
      // What they hold as they are asked, whenever it lands.
      const said = (async () => answer())().catch((e) => e)
      await (w.hold?.() || new Promise((r) => setTimeout(r, 2)))
      w.out--
      const out = await said
      if (out instanceof Error) throw out
      return out
    },
    groupRpc: async (method) => (method === ATGRP.requestJoin ? { status: 'admitted', membership: {} } : {}),
    groupSession: async () => ({ signedIn: true }),
    asGroup: async (did) => ({ requests: groups[did].requests || [] }),
  }
  w.read = (kind) => w.reads.filter((r) => r[0] === kind).map((r) => r[1])
  w.clear = () => {
    w.reads = []
    w.most = 0
  }
  return w
}

const kept = new Map()
globalThis.localStorage = { getItem: (k) => kept.get(k) ?? null, setItem: (k, v) => void kept.set(k, String(v)), removeItem: (k) => void kept.delete(k) }
const settle = async (w) => {
  for (let quiet = 0; quiet < 8; quiet = w.out ? 0 : quiet + 1) await new Promise((r) => setTimeout(r, 2))
}
async function launch(w, declared) {
  const p = await page(declared)
  await p.spaces.initSpaces(w.client, ME)
  await p.groups.initGroups(w.client, ME)
  await settle(w)
  return { S: p.groups, of: (did) => p.groups.getGroupState().groups[did], me: (did) => A.memberOf(p.groups.getGroupState().groups[did]?.roster, ME) }
}
const people = (n, tag = 'p') => Array.from({ length: n }, (_, i) => `did:plc:${tag}${i}`)
const group = (others, mine = ['member'], more = {}) => ({ members: { [ME]: mine, ...Object.fromEntries(others.map((d) => [d, ['member']])) }, confirmed: [ME, ...others], ...more })

if (!esbuild) console.log('skip  the store over made-up groups (esbuild is not installed)')
else {
  await check('a launch reads each group’s own repo and your confirmation; everyone’s wait for Groups, two groups at a time', async () => {
    kept.clear()
    const five = Object.fromEntries(['a', 'b', 'c', 'd', 'e'].map((k, i) => [`did:plc:group${k}`, group(people(40, k), i ? ['member'] : ['member', 'admin'])]))
    five['did:plc:groupa'].requests = [{ member: MIRA, createdAt: '2026-10-18T09:00:00Z' }]
    five['did:plc:groupa'].members[MIRA] = ['member'] // let in, and hasn’t confirmed
    const w = world(five)
    const d = await launch(w)
    const five_ = Object.keys(five)
    eq([w.read('profile').sort(), w.read('roster').sort(), w.read('members')], [five_, five_, []])
    eq(d.S.getGroupState().groups['did:plc:groupa'].requests?.length, 1, 'people are waiting, heard at the same launch')
    eq(five_.map((g) => [d.me(g).confirmed, A.memberCount(d.of(g))]), five_.map(() => [true, null]), 'you are in; how many others isn’t said')
    w.clear()
    await d.S.loadMemberCounts()
    eq([w.read('members').sort(), w.read('roster'), w.most], [five_, [], 2])
    eq(five_.map((g) => A.memberCount(d.of(g))), five_.map(() => 41))
    eq(d.of('did:plc:groupa').roster.members.filter((m) => m.confirmed === false).map((m) => m.did), [MIRA])
    w.clear()
    await d.S.loadMemberCounts()
    eq(w.reads, [], 'once a launch')

    const again = await launch(w)
    eq([w.read('members'), five_.map((g) => A.memberCount(again.of(g)))], [[], five_.map(() => 41)], 'the next launch says the last count, and asks nobody')
  })

  await check('a host that doesn’t answer: nobody is told to confirm, the group and its count stay, and the page says so', async () => {
    kept.clear()
    const w = world({ [G]: group([MIRA, JONAS]) })
    w.down.add(ME)
    const d = await launch(w)
    eq([d.of(G).rosterState, d.me(G).confirmed], ['ready', null], 'your own host')
    w.down.clear()
    await d.S.loadGroup(G, { force: true })
    eq([d.me(G).confirmed, A.memberCount(d.of(G)), d.of(G).partial], [true, 3, false])
    w.down.add(JONAS)
    w.groups[G].members['did:plc:new'] = ['member']
    await d.S.loadGroup(G, { force: true })
    eq([d.of(G).roster.members.map((m) => m.confirmed), A.memberCount(d.of(G)), d.of(G).partial], [[true, true, true, false], 3, true], 'Jonas was known to be in it')
    w.down.add(G)
    await d.S.loadGroup(G, { force: true })
    eq([d.of(G).rosterState, d.me(G).roles, d.of(G).roster.members.length], ['error', ['member'], 4], 'the group’s own host: what was there stays')
    const cold = await launch(w)
    eq([cold.of(G).roster, cold.of(G).rosterState, A.memberCount(cold.of(G))], [null, 'error', 3])
  })

  await check('confirming is known at once, whatever a read from before says, or a list that hasn’t heard of you', async () => {
    kept.clear()
    const w = world({ [G]: group([MIRA]) })
    w.groups[G].confirmed = [MIRA]
    const d = await launch(w)
    await d.S.loadGroup(G, { force: true })
    eq(d.me(G).confirmed, false, 'let in, not confirmed')
    let go = []
    w.hold = () => new Promise((r) => go.push(r))
    const old = [d.S.loadRoster(G), d.S.loadMembers(G)]
    await d.S.confirmGroup(G)
    eq([d.me(G).confirmed, d.S.getGroupState().mine], [true, [G]])
    go.splice(0, 2).forEach((r) => r())
    await Promise.all(old)
    eq(d.me(G).confirmed, true, 'two reads asked before it')
    w.hold = null
    go.forEach((r) => r())
    await settle(w)
    w.unheard.add(ME)
    w.clear()
    await d.S.loadMembers(G)
    eq([w.read('members'), d.me(G).confirmed, A.memberCount(d.of(G))], [[G], true, 2], 'the group’s host lists its writers a moment later')
    w.groups[G].confirmed = [MIRA]
    await d.S.loadRoster(G)
    eq(d.me(G).confirmed, false, 'taken back on another device: your own repo says so')
  })

  await check('somebody let in since everyone was asked isn’t said not to have confirmed', async () => {
    kept.clear()
    const w = world({ [G]: group([MIRA]) })
    w.groups[G].members['did:plc:late'] = ['member']
    const d = await launch(w)
    await d.S.loadMemberCounts()
    const said = () => d.of(G).roster.members.map((m) => [m.did.slice(8), m.confirmed])
    eq(said(), [['me', true], ['mira', true], ['late', false]])
    w.groups[G].members[JONAS] = ['member']
    w.groups[G].confirmed.push(JONAS)
    await d.S.loadRoster(G)
    eq([said(), A.memberCount(d.of(G))], [[['me', true], ['mira', true], ['late', false], ['jonas', null]], 2])
    await d.S.loadMembers(G)
    eq([said()[3], A.memberCount(d.of(G))], [['jonas', true], 3])
    await d.S.admit(G, 'did:plc:new')
    eq(said()[4], ['new', false], 'let in from here')
    // Let in while everyone was being asked, and seen by then.
    let go
    w.hold = () => new Promise((r) => (go = r))
    const all = d.S.loadMembers(G)
    w.hold = null
    w.groups[G].members['did:plc:quick'] = ['member']
    w.groups[G].confirmed.push('did:plc:quick')
    await d.S.loadRoster(G)
    go()
    await all
    eq([said().at(-1), said()[2]], [['quick', null], ['late', false]])
  })

  await check('of two reads, the one asked last stands, whichever lands last', async () => {
    kept.clear()
    const w = world({ [G]: group([MIRA]) })
    const d = await launch(w)
    const go = []
    w.hold = () => new Promise((r) => go.push(r))
    const first = d.S.loadRoster(G)
    w.groups[G].members[JONAS] = ['member']
    const second = d.S.loadRoster(G)
    go[1]()
    await second
    go[0]()
    await first
    eq(d.of(G).roster.members.length, 3)
  })

  await check('you were let in: heard at the launch, confirmed, and an open page reads the members it couldn’t', async () => {
    kept.clear()
    const w = world({ [G]: { members: {}, confirmed: [] } })
    const ask = w.client.groupRpc
    w.client.groupRpc = async (method) => (method === ATGRP.requestJoin ? { status: 'pending' } : ask(method))
    let d = await launch(w)
    await d.S.loadGroup(G, { force: true })
    eq([d.of(G).rosterState, d.of(G).membersState], ['closed', 'closed'], 'a stranger reads neither')
    await d.S.joinGroup(G)
    w.groups[G].members = { [ME]: ['member'], [MIRA]: ['member'] }
    w.groups[G].confirmed.push(MIRA)
    await d.S.refreshGroups()
    await settle(w)
    eq([d.S.getGroupState().events.map((e) => e.type), d.S.getGroupState().mine, d.me(G).confirmed], [['group_admitted'], [G], true])
    eq([d.of(G).membersState, A.memberCount(d.of(G))], ['ready', 2])

    w.groups[G] = { members: {}, confirmed: [] }
    await d.S.leaveGroup(G)
    await d.S.joinGroup(G)
    w.groups[G].members = { [ME]: ['member'] }
    w.clear()
    d = await launch(w)
    eq([d.S.getGroupState().events.length, d.me(G).confirmed, w.read('members')], [2, true, []], 'at a launch, with nobody else asked')
  })

  await check('Find a group reads the newest first, four at a time, until its rows are full; joining one reads on', async () => {
    kept.clear()
    const found = Array.from({ length: 30 }, (_, i) => `did:plc:found${i}`)
    const w = world(Object.fromEntries(found.map((g, i) => [g, { members: {}, confirmed: [], closed: i % 3 === 1, name: `Found ${i}` }])))
    const d = await launch(w, found)
    const rows = (blocked = []) => A.findGroupRows({ list: d.S.getGroupState().discover.list, groups: d.S.getGroupState().groups, mine: d.S.getGroupState().mine, blocked }).map((r) => r.did)
    await d.S.loadDiscover()
    eq(w.read('profile'), [], 'the list alone')
    const blocked = () => [found[0]]
    w.clear()
    await Promise.all([d.S.loadFound(blocked), d.S.loadFound(blocked)])
    const read = w.read('profile')
    ok(w.most === 4 && read.length >= 12 && read.length <= 16 && read.every((g, i) => g === found[i]), `in order, each once: ${read}`)
    const first = [2, 3, 5, 6, 8, 9, 11, 12].map((i) => found[i])
    eq(rows(blocked()).slice(0, A.FOUND_SHOWN), first)
    w.clear()
    await d.S.loadFound(blocked)
    eq(w.reads, [], 'full')
    for (const g of first.slice(0, 4)) {
      w.groups[g].members[ME] = ['member']
      await d.S.joinGroup(g)
    }
    await d.S.loadFound(blocked)
    eq(rows(blocked()).length, 20 - 7 - 1 - 4, 'the rest of the twenty newest')
    ok(!w.read('profile').some((g) => found.indexOf(g) > 19 || read.includes(g)), 'and no more than those, none twice')
  })
}

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

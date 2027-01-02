// Atmosphere Groups, the pure model (src/utils/atgroups.js) and the shapes the
// service sends (src/services/groupService.js, against a fake BFF client):
// where a group's spaces are, its profile and roster out of a space read, what
// someone's roles let them do, how they stand with a group, invites, and the
// records written as the person and as the group. Then the store
// (src/state/groupStore.js) over made-up groups: what a launch reads and what
// waits for a screen, and what it says of somebody who couldn't be read. And
// over a made-up host two people run a group on: one of them read a record,
// the other changed it, and the first saves. And the members a group's page
// shows, the people waiting to join it, and a search over all of either
// (src/utils/groupMembers.js). And who may start a group, as New group says it
// (src/utils/groupRoom.js, D-73).
//
//   node scripts/check-atgroups.mjs

import path from 'node:path'
import { fileURLToPath } from 'node:url'
import * as A from '../src/utils/atgroups.js'
import * as M from '../src/utils/groupMembers.js'
import { cleanRoom, roomView, supporterGroups } from '../src/utils/groupRoom.js'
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

const room = (over) => cleanRoom({ may: false, reason: 'days', days: 4, daysNeeded: 7, groups: 0, most: 1, supporter: false, supporterMost: 5, ...over })

await check('who may start a group: the form, or what stands in the way and what would help', () => {
  eq(roomView(room({ may: true })), null, 'they may: the form')
  for (const nothing of [undefined, null, 'x', {}, { may: 'yes' }]) eq([cleanRoom(nothing), roomView(cleanRoom(nothing))], [null, null], 'no answer is never a no')
  eq(roomView(room()), {
    line: 'You can start a group once you’ve logged on 7 different days.',
    notes: ['Supporters don’t wait, and can have 5 groups at a time.'],
    progress: { value: 4, max: 7, words: '4 of 7 days' },
    support: true,
  })
  eq(roomView(room(), { hasPrivate: true }).notes[0], 'Logs in a private space don’t count toward it.', 'only to who has one')
  const unpaid = roomView(room({ supporterMost: null }))
  eq([unpaid.notes, unpaid.support], [[], false], 'support that can’t be had isn’t offered')
  eq(roomView(room({ days: 0, daysNeeded: 1 })).line, 'You can start a group once you’ve logged on a day.')
  eq(roomView(room({ days: 0, daysNeeded: 1 })).progress.words, '0 of 1 day')
  eq(roomView(room({ reason: 'full', groups: 1 })), { line: 'You’ve started a group, and one is the most you can have at a time. Deleting it makes room.', notes: ['Supporters can have 5.'], progress: null, support: true })
  eq(roomView(room({ reason: 'full', groups: 5, most: 5, supporter: true })), { line: 'You’ve started 5 groups, and 5 is the most you can have at a time. Deleting one makes room.', notes: [], progress: null, support: false })
  eq(roomView(room({ reason: 'full', groups: 3 })).line, 'You’ve started 3 groups, and one is the most you can have at a time. Deleting one makes room.', 'support that ended')
  eq(roomView(room({ reason: 'full', most: 0 })).line, 'Starting a group here is for supporters.')
  eq(roomView(room({ reason: 'stopped' })), { line: 'You can’t start a group here.', notes: [], progress: null, support: false })
  eq(roomView(room({ reason: 'something new' })).line, 'You can’t start a group here.', 'a reason from a newer server')
  eq([supporterGroups({ free: 1, supporters: 5 }), supporterGroups({ free: 5, supporters: 5 }), supporterGroups(null), supporterGroups({})], [5, null, null, null], 'the Support sheet’s figure')
})

await check('naming a group: a DID or a handle, @ and a pasted group link tidied', () => {
  ok(A.isGroupRef(G) && A.isGroupRef('@crew.groups.test') && !A.isGroupRef('crew') && !A.isGroupRef(''))
  eq(A.cleanGroupRef('  @Crew.Groups.Test '), 'crew.groups.test')
  eq(A.cleanGroupRef('https://app.test/friends/groups?group=did%3Aplc%3Acrew'), G)
})

{
  const role = (id, permissions = []) => ({ id, displayName: id === 'mod' ? 'Moderator' : '', permissions, canAssign: [], default: false })
  const roster = {
    roles: [role('admin', ['include:org.atgrp.authManageAdmin']), role('early', []), role('mod', ['include:org.atgrp.authManageMembers']), role('member')],
    members: [
      { did: 'did:plc:a', roles: ['member'], createdAt: '2026-03-01T00:00:00Z', confirmed: true },
      { did: 'did:plc:b', roles: ['member'], createdAt: null, confirmed: true },
      { did: 'did:plc:c', roles: ['member', 'early'], createdAt: '2026-01-01T00:00:00Z', confirmed: true },
      { did: 'did:plc:d', roles: ['member', 'mod'], createdAt: '2026-06-01T00:00:00Z', confirmed: true },
      { did: 'did:plc:e', roles: ['member', 'admin'], createdAt: '2026-07-01T00:00:00Z', confirmed: true },
      { did: 'did:plc:f', roles: ['member'], createdAt: '2026-02-01T00:00:00Z', confirmed: true },
      { did: 'did:plc:g', roles: ['member', 'admin'], createdAt: '2026-01-01T00:00:00Z', confirmed: false },
      { did: 'did:plc:h', roles: ['member', 'admin'], createdAt: '2026-01-01T00:00:00Z', confirmed: null },
    ],
  }
  const last = (l) => l.map((m) => m.did.at(-1)).join('')

  await check('a group’s members: admins, whoever runs something, a role that is only a name, then by how long; only who confirmed', () => {
    eq(last(M.groupMembers(roster)), 'edcfab')
    eq(M.groupMembers(roster).map((m) => m.roles), ['Admin', 'Moderator', 'Early', '', '', ''])
    eq(M.groupMembers(roster)[1].member.roles, ['member', 'mod'], 'the roster’s own member, for its roles')
    eq(M.groupMembers(null), [])
    eq(last(roster.members), 'abcdefgh', 'the roster is left as it was')
  })

  await check('a private group’s: its owner first, the others as its list has them', () => {
    const list = ['a', 'b', 'c'].map((x) => ({ did: `did:plc:${x}`, read: true, write: true }))
    eq(last(M.privateMembers(list, 'did:plc:b')), 'bac')
    eq(M.privateMembers(list, 'did:plc:b').map((m) => m.owner), [true, false, false])
    eq(M.privateMembers(null, 'did:plc:b'), [])
  })

  await check('a member’s row: their roles, else their handle; yours says You; one not known yet, A member', () => {
    const row = (m, p, me = null) => {
      const r = M.memberRow({ did: 'did:plc:a', ...m }, p, me)
      return [r.name, r.sub]
    }
    eq(row({}, { displayName: 'Ana', handle: 'ana.test' }), ['Ana', '@ana.test'])
    eq(row({ roles: 'Admin' }, { displayName: 'Ana', handle: 'ana.test' }), ['Ana', 'Admin'])
    eq(row({}, { displayName: '', handle: 'ana.test' }), ['@ana.test', ''], 'never the handle twice')
    eq(row({}, { displayName: 'Ana', handle: 'ana.test' }, 'did:plc:a'), ['You', ''])
    eq(row({}, undefined), ['A member', ''])
  })

  await check('a search over them: name, handle, role or you, every word of it, names beginning with it first', () => {
    const rows = [
      M.memberRow({ did: 'did:plc:a', roles: 'Admin' }, { displayName: 'Susan Ortega', handle: 'sortega.bsky.social' }, 'did:plc:x'),
      M.memberRow({ did: 'did:plc:b', roles: '' }, { displayName: 'José Dufour', handle: 'runs.example.com' }, 'did:plc:x'),
      M.memberRow({ did: 'did:plc:c', roles: 'Pace setter' }, { displayName: 'Ana Prado', handle: 'prado.bsky.social' }, 'did:plc:x'),
      M.memberRow({ did: 'did:plc:x', roles: '' }, { displayName: 'Alex', handle: 'alexr.bsky.social' }, 'did:plc:x'),
      M.memberRow({ did: 'did:plc:o', owner: true }, { displayName: '', handle: 'quiet.bsky.social' }, 'did:plc:x'),
    ]
    const find = (q) => last(M.findMembers(rows, q))
    eq(find('  '), 'abcxo', 'nothing typed is everyone')
    eq(find('jose'), 'b', 'accents and case')
    eq(find('an'), 'ca', 'Ana before Susan')
    eq(find('ana pra'), 'c', 'every word')
    eq(find('ana ortega'), '')
    eq(find('so'), 'a', 'not everyone at .bsky.social')
    eq(find('.bsky'), 'acxo', 'once a dot is typed')
    eq(find('@prado'), 'c')
    eq(find('@ana'), '', 'an @ is a handle')
    eq(find('@'), 'abcxo')
    eq(find('pace'), 'c')
    eq(find('owner'), 'o')
    eq(find('you'), 'x')
    eq(find('alex'), 'x', 'your own name too')
    eq([M.membersLine(168, false), M.membersLine(1, false), M.membersLine(2, true), M.membersLine(1, true)], ['168 members', '1 member', '2 matches', '1 match'])
    eq(M.nobodyWords(' zed '), 'Nobody here matches “zed”')
  })

  await check('someone waiting to join: their message whole, else their handle; one not known yet is Someone, never a member', () => {
    const row = (message, p) => {
      const r = M.requestRow({ member: 'did:plc:a', ...(message === undefined ? {} : { message }) }, p)
      return [r.did, r.name, r.sub]
    }
    const ana = { displayName: 'Ana', handle: 'ana.test' }
    eq(row('Hello there', ana), ['did:plc:a', 'Ana', 'Hello there'])
    eq(row(undefined, ana), ['did:plc:a', 'Ana', '@ana.test'])
    eq(row('  \n ', ana), ['did:plc:a', 'Ana', '@ana.test'], 'blank is no message')
    eq(row(undefined, { displayName: '', handle: 'ana.test' }), ['did:plc:a', '@ana.test', ''], 'never the handle twice')
    eq(row(undefined, undefined), ['did:plc:a', 'Someone', ''])
    const long = 'word '.repeat(300).trim()
    eq(row(long, ana)[2], long, 'the page of everyone waiting has all of it')
  })

  await check('the few a group’s page shows: three, a long message cut, and more only where there is something to read', () => {
    const waiting = (...messages) => messages.map((message, i) => M.requestRow({ member: `did:plc:${'abcdefgh'[i]}`, message }, { displayName: `P${i}`, handle: `p${i}.test` }))
    const few = (rows, total) => {
      const f = M.fewRequests(rows, total)
      return [last(f.rows), f.more]
    }
    eq(few([]), ['', false])
    eq(few(waiting('a', 'b', 'c')), ['abc', false], 'three are all of them')
    eq(few(waiting('a', 'b', 'c', 'd')), ['abc', true])
    eq(few(waiting('a', 'b', 'c'), 24), ['abc', true], 'only the nearest have rows yet')
    const long = 'I run most Saturdays '.repeat(20).trim()
    const cut = M.fewRequests(waiting(long))
    eq(cut.more, true, 'one person, but more of their message')
    ok(cut.rows[0].sub.endsWith('…') && cut.rows[0].sub.length <= M.MESSAGE_SHOWN && long.startsWith(cut.rows[0].sub.slice(0, -1)))
    eq(few(waiting('Coming back slowly…')), ['a', false], 'an ellipsis of their own is not a cut')
    eq(few(waiting('Two\n\nlines')), ['a', false], 'nor are their line breaks')
    eq(last(M.findMembers(waiting('marathon', 'x'), 'p1')), 'b', 'the same search')
    eq(M.findMembers(waiting('marathon', 'x'), 'marathon'), [], 'over who they are, not what they wrote')
    eq([M.waitingLine(24, false), M.waitingLine(1, false), M.waitingLine(2, true), M.waitingLine(1, true)], ['24 people', '1 person', '2 matches', '1 match'])
  })
}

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

await check('the address field: a check, a cross, or nothing where nobody said (D-83)', () => {
  const view = (label, answer, more) => {
    const { status, words } = A.addressView(label, 'groups.test', answer, more)
    return [status, words]
  }
  const free = { state: 'free', kept: false }
  // Nothing to say yet: empty, too short to be one, or a hyphen on the way to the next word.
  eq(view('', undefined), [null, 'Its handle: name.groups.test'])
  eq([view('ru', undefined), view('ru', null)], [[null, 'Its handle: ru.groups.test'], [null, 'Its handle: ru.groups.test']])
  eq(view('run-', undefined), [null, 'Its handle: run-.groups.test'])
  eq(view('run-', null), ['no', 'Lowercase letters, numbers and hyphens only, not at either end.'], 'left like that')
  eq(view('crew', undefined), ['checking', 'Its handle: crew.groups.test'])
  eq(view('crew', undefined, { online: false }), [null, 'Its handle: crew.groups.test'], 'offline nobody is asked')
  eq(view('crew', free), ['yes', 'crew.groups.test is available.'])
  eq(view('support', { state: 'free', kept: true }), ['yes', 'support.groups.test is reserved. You can use it as an admin.'])
  eq(view('crew', { state: 'taken', kept: false }), ['no', 'crew.groups.test is taken. Try another.'])
  eq(view('support', { state: 'refused', kept: false }), ['no', 'That address can’t be used here. Try another.'])
  eq(view('crew', null), [null, 'Its handle: crew.groups.test'], 'no answer is never a no')
  eq(A.addressView('crew', '', free), { status: null, words: '' }, 'the host’s domain isn’t known yet')
  // What the server answers, and what it refused a start with.
  eq([A.cleanAddressAnswer({ state: 'free' }), A.cleanAddressAnswer({ state: 'free', kept: true }), A.cleanAddressAnswer({ state: 'x' }), A.cleanAddressAnswer(null)], [free, { state: 'free', kept: true }, null, null])
  eq(['HandleTaken', 'InvalidHandle', 'NameNotAllowed', 'NotOperator', undefined].map((code) => A.addressAnswerOf(code)?.state ?? null), ['taken', 'refused', null, null, null])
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
  // An admin of ours the group host doesn't know: the server says what to do there (D-83).
  eq(A.groupErrorWords({ code: 'NotOperator', message: 'Add this account.' }), 'Add this account.')
  eq(A.groupErrorWords({ code: 'NameNotAllowed' }), 'That name can’t be used here. Try another.')
  // Who may start one is the server's rule, so its words say where they stand (D-73).
  eq(A.groupErrorWords({ code: 'NoGroupRoom', message: 'So far that’s 4.' }), 'So far that’s 4.')
  eq(A.groupErrorWords({ code: 'NoGroupRoom' }, 'Couldn’t.'), 'You can’t start a group here.')
  eq(A.groupErrorWords({ code: 'GROUP_ROOM_READ_FAILED', message: 'Supabase unavailable' }), 'Couldn’t check whether you can start a group. Try again in a minute.')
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
  // Another app's: a role that only reads takes no part, and is nobody's here to change.
  const theirs = { $type: ATGRP.policy, publicRead: false, later: 1, grants: [{ role: 'member', read: true, write: true }, { role: 'viewer', read: true }, { role: 'bot', permissions: ['space:*?manage=update'], later: 2 }] }
  eq(A.rolesTakingPart(theirs), ['member'])
  eq(A.withRolesTakingPart(theirs, ['member', 'pacer']), { ...theirs, grants: [...theirs.grants, { role: 'pacer', read: true, write: true }] }, 'every other grant as it is, and the rest of the policy')
  eq(A.withRolesTakingPart(theirs, ['viewer']).grants, [{ role: 'viewer', read: true, write: true }, theirs.grants[2]], 'a reader put in writes too')
  // Shown with member alone; an admin put pacer in since.
  const since = A.withRolesTakingPart(theirs, ['member', 'pacer'])
  eq(A.rolesTakingPart(A.withRolesTakingPart(since, ['member', 'coach'], ['member'])), ['member', 'pacer', 'coach'], 'who they put in stays in')
  eq(A.rolesTakingPart(A.withRolesTakingPart(since, ['coach'], ['member'])), ['pacer', 'coach'])
})

// ---- over what someone else changed ----

await check('a list, the details, a role and a rule: only what was changed here goes over what they are now', () => {
  eq(A.mergedList(['member', 'captain'], ['member', 'pacer'], ['member', 'coach']), ['member', 'captain', 'coach'], 'pacer went there, captain came there, coach here')
  eq(A.mergedList(['a', 'b'], ['a', 'b'], ['b']), ['b'])
  eq(A.mergedList(undefined, [], ['member']), ['member'])
  const opened = { displayName: 'Crew', description: '', website: 'https://x.test' }
  eq(A.aboutPatch({ ...opened, displayName: ' Crew ', description: 'Early ' }, opened), { description: 'Early' }, 'what differs, trimmed')
  eq(A.aboutPatch({ ...opened, website: '' }, opened), { website: '' }, 'a blank one is a change')
  eq(A.aboutPatch(opened, null), { displayName: 'Crew', website: 'https://x.test' }, 'over nothing, all there is')

  const pacer = roster.roles.find((r) => r.id === 'pacer')
  const draft = A.roleDraftOf(pacer)
  eq(draft, { displayName: 'Pace setter', description: '', isDefault: false, capabilities: ['admit'], canAssign: ['member'] })
  eq(A.roleDraftOf(null), { displayName: '', description: '', isDefault: false, capabilities: [], canAssign: [] })
  const now = { ...pacer, description: 'Runs up front', permissions: [...pacer.permissions, 'rpc:com.example.thing'], canAssign: ['member', 'captain'], default: true }
  eq(
    A.mergedRole({ ...draft, displayName: 'Front runner', capabilities: ['configure'] }, now, draft),
    { displayName: 'Front runner', description: 'Runs up front', isDefault: true, capabilities: ['configure'], other: [pacer.permissions[1], 'rpc:com.example.thing'], canAssign: ['member', 'captain'] },
  )
  const captain = { id: 'captain', displayName: '', description: '', permissions: [], canAssign: [], default: false }
  eq(A.mergedRole({ ...A.roleDraftOf(captain), description: 'Leads' }, captain, A.roleDraftOf(captain)).displayName, '', 'shown as Captain, and given no name')

  const rule = { rkey: 'a', title: 'Be kind', text: 'Always', order: 4 }
  eq(A.mergedRule({ title: 'Be kinder', text: '' }, rule, { title: 'Be kind', text: '' }), { title: 'Be kinder', text: 'Always', order: 4 })
  eq(A.mergedRule({ title: 'Be kind', text: 'Sometimes' }, rule, null), { title: 'Be kind', text: 'Sometimes', order: 4 })
  eq(A.ruleAtTheEnd({ title: 'New' }, [{ order: 0 }, { order: 7 }]).order, 8, 'after the last, past a gap')
  eq(A.ruleAtTheEnd({ title: 'New' }, [{ order: null }, { order: null }]).order, 2)
  eq(A.ruleAtTheEnd({ title: 'New' }, []).order, 0)
  const rules = (...orders) => orders.map((order, i) => ({ rkey: 'abc'[i], order }))
  eq([A.rulesStand(rules(1, 4, 9), ['a', 'b', 'c']), A.rulesStand(rules(0, 1, 2), ['a', 'c', 'b']), A.rulesStand(rules(0, 1, 1), ['a', 'b', 'c']), A.rulesStand([], [])], [true, false, false, true], 'two with one number don’t')
})

await check('a field this app doesn’t know stays in the record it was in, and out of what the device keeps', () => {
  const later = { by: 'another app' }
  const about = A.aboutOf({ $type: ATGRP.about, displayName: 'Crew', website: 'gemini://crew.test', later })
  eq([about.website, A.aboutRecord(about, { description: 'Early' })], ['', { later, $type: ATGRP.about, displayName: 'Crew', description: 'Early', website: 'gemini://crew.test' }], 'a website it doesn’t show too')
  eq(A.aboutRecord(about, { website: '' }).website, undefined, 'until it is taken out')
  eq(A.profileToKeep({ about, config: A.configOf({ joinPolicy: 'open', later }) }), { about: { displayName: 'Crew', description: '', website: '', avatar: null }, config: { joinPolicy: 'open' } })
  eq(A.profileToKeep(null), null)
  eq(A.configRecord('open', { later }), { later, $type: ATGRP.config, joinPolicy: 'open' })
  eq(A.membershipRecord(['member'], '2026-12-01T00:00:00Z', { later }), { later, $type: ATGRP.membership, roles: ['member'], createdAt: '2026-12-01T00:00:00Z' })
  eq(A.ruleRecord({ title: 'Be kind', text: '', order: 0 }, { later, title: 'no' }).title, 'Be kind', 'what it does know wins')
  eq(A.roleRecord({}, { later }).later, later)
})

// ---- who is offered what ----

await check('Report the group: for whoever doesn’t run it, once it is known that they don’t', () => {
  const outsider = { did: G, loading: false, mine: false, entry: { roster: null, rosterState: 'loading' }, manages: false }
  ok(A.canReportGroup(outsider), 'not a member of it')
  ok(!A.canReportGroup({ ...outsider, loading: true }) && !A.canReportGroup({ ...outsider, did: null }), 'nothing to report yet')
  ok(!A.canReportGroup({ ...outsider, mine: true }), 'one of yours: its roster says what you do there')
  ok(A.canReportGroup({ ...outsider, mine: true, entry: { roster, rosterState: 'ready' } }), 'a member')
  ok(A.canReportGroup({ ...outsider, mine: true, entry: { roster: null, rosterState: 'closed' } }), 'put out of it')
  ok(!A.canReportGroup({ ...outsider, mine: true, entry: { roster, rosterState: 'ready' }, manages: true }), 'whoever runs it has its host’s tools')
  ok(!A.canReportGroup(), 'and nobody without a group')
})

await check('Invite on a challenge: a public one until it ends, a private group’s by who made both, never an Atmosphere Group’s', () => {
  const public_ = { myDid: ME, owner: false, joined: true, ended: false }
  ok(A.canInviteToChallenge(public_) && A.canInviteToChallenge({ ...public_, owner: true, joined: false }))
  ok(!A.canInviteToChallenge({ ...public_, ended: true }) && !A.canInviteToChallenge({ ...public_, joined: false }))
  const mine = { ...public_, owner: true, space: `at:space/${ME}/app.ethogram.group/3kpals` }
  ok(A.canInviteToChallenge(mine), 'the space is on your account, so its member list is yours')
  ok(A.canInviteToChallenge({ ...mine, ended: true }), 'the list is the group’s, whatever became of the challenge')
  ok(!A.canInviteToChallenge({ ...mine, online: false }) && !A.canInviteToChallenge({ ...mine, owner: false }))
  ok(!A.canInviteToChallenge({ ...mine, space: `at:space/${MIRA}/app.ethogram.group/3kpals` }), 'yours, in a space of Mira’s')
  ok(!A.canInviteToChallenge({ ...mine, space: `at:space/${G}/app.ethogram.group/3k1` }), 'yours, in an Atmosphere Group: its list isn’t')
  ok(!A.canInviteToChallenge({ ...public_, myDid: null }))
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
  // On its own, with no host behind it: `reads` counts those of the group's own repo.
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
  eq([puts, reads], [[], 2], 'read again, and in that order, whatever their numbers')
  eq(await store.setRuleOrder(G, ['c', 'a', 'b']), true)
  eq(puts, [['com.atproto.space.putRecord', 'c', 'Be early', 0]], 'a and b keep the numbers they have')
  eq([held(), reads], [[['c', 0], ['a', 1], ['b', 2]], 3], 'kept, read once before it and not after')
  // The second of three is refused, and another admin has renamed a rule since.
  puts = []
  landing = 1
  host = host.map((r) => (r.rkey === 'a' ? { ...r, value: { ...r.value, title: 'Log real miles' } } : r))
  eq(await store.setRuleOrder(G, ['b', 'c', 'a']), null)
  eq([puts.length, reads], [2, 6], 'read before each, stopped at the refusal, then read again')
  eq(store.getGroupState().groups[G].roster.rules.map((r) => r.title), ['Be kind', 'Be early', 'Log real miles'])
  eq(held(), [['b', 0], ['c', 0], ['a', 1]], 'the one that landed, as the host has it')
  // The first refused: nothing changed there, so nothing is read after it.
  puts = []
  landing = 0
  eq([await store.setRuleOrder(G, ['a', 'b', 'c']), puts.length, reads], [null, 1, 7])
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

// ---- two people running one group ----
//
// The store, bundled once and evaluated afresh for each case, over a host made
// here. ME has the group's page open; `host.put` and the like are what the
// other admin does, from their own app, before ME saves.

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')
const META = `at:space/${G}/org.atgrp.meta/self`
const TRACKING = `at:space/${G}/app.ethogram.group/3ktrack`
const PICTURE = { $type: 'blob', ref: { $link: 'bafypicture' }, mimeType: 'image/png', size: 3 }
const esbuild = await import('esbuild').catch(() => null)
const STUBS = {
  'toastStore.js': 'export function pushToast(message, type = "info") { globalThis.__toasts.push(`${type} ${message}`); return 1 }\nexport function dismissToast() {}\nexport function toastShowing() { return false }\nexport const useToasts = () => []',
  'images.js': 'export const AVATAR = {}\nexport const prepareImage = async (file) => file',
}
const storeCode = esbuild
  ? (
      await esbuild.build({
        entryPoints: [path.join(ROOT, 'src/state/groupStore.js')],
        bundle: true,
        write: false,
        format: 'esm',
        platform: 'node',
        logLevel: 'silent',
        define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
        plugins: [
          {
            name: 'stubs',
            setup(build) {
              build.onResolve({ filter: /(toastStore|images)\.js$/ }, (a) => ({ path: path.basename(a.path), namespace: 'stub' }))
              build.onLoad({ filter: /.*/, namespace: 'stub' }, (a) => ({ contents: STUBS[a.path], loader: 'js' }))
            },
          },
        ],
      })
    ).outputFiles[0].text
  : null

/** The group's host, and the members' (their confirmations). */
function makeHost() {
  const rows = new Map()
  const key = (space, did, collection, rkey) => [space, did, collection, rkey].join('|')
  const gates = new Map()
  const host = {
    calls: [], // [method, collection, rkey] of every write
    policies: { [META]: { $type: ATGRP.policy, publicRead: true, grants: [{ role: 'member', read: true }] } },
    requests: [{ member: JONAS, createdAt: '2026-12-30T09:00:00Z' }],
    myRequest: undefined, // undefined: this host doesn't say
    quiet: [], // accounts whose host doesn't answer
    closed: false, // the members space, to ME
    put(collection, rkey, value, { did = G, space = MEMBERS } = {}) {
      rows.set(key(space, did, collection, rkey), { space, did, collection, rkey, uri: `${space}/${did}/${collection}/${rkey}`, value: { $type: collection, ...value } })
    },
    drop: (collection, rkey, { did = G, space = MEMBERS } = {}) => rows.delete(key(space, did, collection, rkey)),
    at: (collection, rkey, { did = G, space = MEMBERS } = {}) => rows.get(key(space, did, collection, rkey))?.value,
    all: (collection) => [...rows.values()].filter((r) => r.collection === collection),
    rolesOf: (did) => host.at(ATGRP.membership, did)?.roles,
    about: () => host.at(ATGRP.about, 'self', { space: META }),
    /** Everything that reaches `name` waits until the gate opens. */
    hold(name) {
      let open
      const gate = { waiting: 0, passed: new Promise((r) => (open = r)), open: () => (gates.delete(name), open()) }
      gates.set(name, gate)
      return gate
    },
    async reach(name) {
      const gate = gates.get(name)
      if (!gate) return
      gate.waiting++
      await gate.passed
    },
  }
  const NO = { code: 'NotAuthorized', status: 403 }
  host.client = {
    capabilities: { spaces: true, groups: true, groupGrant: true },
    session: { did: ME },
    agent: {
      com: {
        atproto: {
          space: {
            putRecord: async ({ space, repo, collection, rkey, record }) => host.put(collection, rkey, record, { did: repo, space }),
            deleteRecord: async ({ space, repo, collection, rkey }) => host.drop(collection, rkey, { did: repo, space }),
          },
        },
      },
    },
    readSpace: async (space, collections, { dids } = {}) => {
      if (space === MEMBERS && host.closed) throw Object.assign(new Error('no'), NO)
      const found = [...rows.values()].filter((r) => r.space === space && collections.includes(r.collection) && (!dids || dids.includes(r.did)))
      const writers = [...new Set([...rows.values()].filter((r) => r.space === space && (!dids || dids.includes(r.did))).map((r) => r.did))]
      // What is answered is what was there when it was asked.
      const failures = writers.filter((d) => host.quiet.includes(d)).flatMap((did) => collections.map((collection) => ({ did, collection, error: 'timed out' })))
      const out = structuredClone({ records: found.filter((r) => !host.quiet.includes(r.did)), partial: !!failures.length, failures })
      await host.reach(!collections.includes(ATGRP.confirmation) ? 'own' : dids ? 'roster' : 'confirmations')
      return out
    },
    groupRpc: async (method) => {
      if (method !== ATGRP.getJoinRequest) return {}
      await host.reach('myRequest')
      if (host.myRequest === null) throw Object.assign(new Error('none'), { code: 'JoinRequestNotFound' })
      if (host.myRequest === undefined) throw Object.assign(new Error('no such method'), { status: 501 })
      return { request: host.myRequest }
    },
    uploadGroupBlob: async () => {
      await host.reach('upload')
      return { blob: PICTURE }
    },
    asGroup: async (group, method, { input = {}, params = {} } = {}) => {
      const name = method.split('.').pop()
      if (method === ATGRP.listJoinRequests) return { requests: structuredClone(host.requests) }
      if (name === 'getSpace') return { policy: structuredClone(host.policies[params.space]) }
      host.calls.push([name, input.collection?.split('.').pop() || null, input.rkey || input.member || null])
      await host.reach(name)
      if (host.refuses) throw Object.assign(new Error('no'), host.refuses)
      if (name === 'putRecord') host.put(input.collection, input.rkey, structuredClone(input.record), { did: input.repo, space: input.space })
      if (name === 'deleteRecord') host.drop(input.collection, input.rkey, { did: input.repo, space: input.space })
      if (name === 'updateSpace') host.policies[input.space] = structuredClone(input.policy)
      if (name === 'createSpace') {
        const space = `at:space/${G}/${input.spaceType}/${input.skey}`
        host.policies[space] = input.policy
        host.put(ATGRP.space, input.skey, { space, createdAt: new Date().toISOString() })
        return { space }
      }
      return {}
    },
  }
  host.put(ATGRP.about, 'self', { displayName: 'Morning Crew', description: 'Early miles.' }, { space: META })
  host.put(ATGRP.config, 'self', { joinPolicy: 'approval' }, { space: META })
  host.put(ATGRP.role, 'admin', { permissions: ['include:org.atgrp.authManageAdmin'], canAssign: ['*'] })
  host.put(ATGRP.role, 'member', { default: true, permissions: [], canAssign: [] })
  for (const id of ['pacer', 'captain', 'coach']) host.put(ATGRP.role, id, { permissions: [], canAssign: [] })
  host.put(ATGRP.membership, ME, { roles: ['member', 'admin'], createdAt: '2026-11-01T00:00:00Z' })
  host.put(ATGRP.membership, MIRA, { roles: ['member', 'pacer'], createdAt: '2026-11-02T00:00:00Z' })
  for (const did of [ME, MIRA]) host.put(ATGRP.confirmation, 'self', { createdAt: '2026-11-02T00:00:00Z' }, { did })
  ;['Be kind', 'Be on time', 'Log it'].forEach((title, order) => host.put(ATGRP.rule, `r${order}`, { title, text: '', order }))
  return host
}

const settled = async (fn = null, ms = 2000) => {
  const t0 = Date.now()
  do await new Promise((r) => setTimeout(r, 1))
  while (fn && !fn() && Date.now() - t0 < ms)
  if (fn && !fn()) throw new Error('never settled')
  for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r))
}

let copy = 0
/** ME, signed in with the group's page open. `kept`: what this device already holds of it. */
async function opened(host = makeHost(), { mine = true, asked = false } = {}) {
  const mem = new Map([[`tracker-groups-${ME}`, JSON.stringify({ mine: mine ? [G] : [], groups: {}, asked: asked ? { [G]: '2026-12-30T09:00:00Z' } : {}, events: [], declined: {} })]])
  const storage = { getItem: (k) => mem.get(k) ?? null, setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k), key: (i) => [...mem.keys()][i] ?? null }
  Object.defineProperty(storage, 'length', { get: () => mem.size })
  Object.defineProperty(globalThis, 'localStorage', { value: storage, configurable: true, writable: true })
  const toasts = (globalThis.__toasts = [])
  const store = await import(`data:text/javascript;base64,${Buffer.from(`${storeCode}\n//${++copy}`).toString('base64')}`)
  // Never awaited: with no spaces read here, it waits for them before it reads anything itself.
  store.initGroups(host.client, ME)
  await store.loadGroup(G)
  host.calls.length = 0
  return {
    host,
    store,
    toasts,
    entry: () => store.getGroupState().groups[G],
    member: (did) => A.memberOf(store.getGroupState().groups[G].roster, did),
    kept: () => JSON.parse(mem.get(`tracker-groups-${ME}`)),
  }
}

if (!storeCode) console.log('skip  two people running one group (esbuild is not installed)')
else {
  await check('two admins: the roles of someone, over the ones they have now; one who has gone isn’t put back', async () => {
    const { host, store, toasts, member } = await opened()
    host.put(ATGRP.membership, MIRA, { roles: ['member', 'captain'], createdAt: '2026-11-02T00:00:00Z' })
    eq(await store.setRoles(G, MIRA, ['member', 'pacer', 'coach'], ['member', 'pacer']), true)
    eq([host.rolesOf(MIRA), member(MIRA).roles], [['member', 'captain', 'coach'], ['member', 'captain', 'coach']], 'captain given there and pacer taken off there, coach given here')
    eq([host.at(ATGRP.membership, MIRA).createdAt, member(MIRA).confirmed], ['2026-11-02T00:00:00Z', true])
    host.drop(ATGRP.membership, MIRA)
    host.calls.length = 0
    eq(await store.setRoles(G, MIRA, ['member', 'captain'], ['member', 'captain', 'coach']), null)
    eq([host.calls, host.rolesOf(MIRA), member(MIRA), toasts], [[], undefined, null, ['error They aren’t in the group any more.']])
  })

  await check('two admins: letting in who is already in keeps the roles they were given; a request that went lets nobody in', async () => {
    const { host, store, toasts, member, entry } = await opened()
    await store.loadRequests(G)
    host.put(ATGRP.membership, JONAS, { roles: ['member', 'captain'], createdAt: '2026-12-31T00:00:00Z' })
    eq(await store.admit(G, JONAS), true)
    eq([host.at(ATGRP.membership, JONAS), member(JONAS).roles, entry().requests], [{ $type: ATGRP.membership, roles: ['member', 'captain'], createdAt: '2026-12-31T00:00:00Z' }, ['member', 'captain'], []])

    const two = await opened()
    await two.store.loadRequests(G)
    two.host.requests = []
    eq(await two.store.admit(G, JONAS), null)
    eq([two.host.calls, two.host.rolesOf(JONAS), two.entry().requests, two.toasts], [[], undefined, [], ['error That request is gone.']])
    two.host.requests = [{ member: JONAS, createdAt: '2027-01-01T00:00:00Z' }]
    eq([await two.store.admit(G, JONAS), two.host.rolesOf(JONAS)], [true, ['member']], 'asked again, they are let in')
    eq(toasts, [])
  })

  await check('two admins: the details, over what they are once the picture is up; details that are gone aren’t half made', async () => {
    const { host, store, toasts, entry } = await opened()
    const gate = host.hold('upload')
    const saving = store.saveGroupProfile(G, { description: 'Runs' }, new Blob(['png'], { type: 'image/png' }))
    await settled(() => gate.waiting)
    host.put(ATGRP.about, 'self', { displayName: 'The Early Crew', description: 'Early miles.', website: 'https://crew.test' }, { space: META })
    host.put(ATGRP.config, 'self', { joinPolicy: 'open' }, { space: META })
    gate.open()
    eq(await saving, true)
    eq(host.about(), { $type: ATGRP.about, displayName: 'The Early Crew', description: 'Runs', website: 'https://crew.test', avatar: PICTURE })
    eq([entry().profile.about.displayName, entry().profile.about.description, entry().profile.config.joinPolicy], ['The Early Crew', 'Runs', 'open'])
    host.drop(ATGRP.about, 'self', { space: META })
    host.calls.length = 0
    eq(await store.saveGroupProfile(G, { description: 'Slowly' }), null)
    eq([host.calls, host.about(), toasts], [[], undefined, ['error The group’s details are gone. Save again to write them anew.']])
    eq(await store.saveGroupProfile(G, { displayName: 'Crew', description: 'Slowly' }), true)
    eq(host.about(), { $type: ATGRP.about, displayName: 'Crew', description: 'Slowly' })
  })

  await check('two admins: a role, over what it is now; a name taken by now, and one that has gone, are refused', async () => {
    const { host, store, toasts, entry } = await opened()
    const before = A.roleDraftOf(entry().roster.roles.find((r) => r.id === 'captain'))
    host.put(ATGRP.role, 'captain', { description: 'Leads', permissions: ['include:org.atgrp.authManageBasic', 'rpc:com.example.thing'], canAssign: ['pacer'] })
    const capability = A.capabilitiesOf([A.ROLE_CAPABILITIES.find((c) => c.id === 'invite').permission]).ids
    eq(await store.saveRole(G, 'captain', { ...before, capabilities: capability, canAssign: ['coach'] }, before), true)
    const now = host.at(ATGRP.role, 'captain')
    eq([now.displayName, now.description, now.canAssign, A.capabilitiesOf(now.permissions)], [undefined, 'Leads', ['pacer', 'coach'], { ids: ['basic', 'invite'], other: ['rpc:com.example.thing'] }])
    eq(entry().roster.roles.find((r) => r.id === 'captain').description, 'Leads')
    host.calls.length = 0
    host.put(ATGRP.role, 'scout', { displayName: 'Scout', permissions: ['include:org.atgrp.authManageAdmin'], canAssign: ['*'] })
    eq(await store.saveRole(G, 'scout', { ...A.roleDraftOf(null), displayName: 'Scout' }), null, 'made there since')
    host.drop(ATGRP.role, 'coach')
    eq(await store.saveRole(G, 'coach', { ...before, displayName: 'Trainer' }, before), null)
    eq([host.calls, host.at(ATGRP.role, 'scout').canAssign, host.at(ATGRP.role, 'coach')], [[], ['*'], undefined])
    eq(toasts, ['error There’s a role with that name already.', 'error That role is gone.'])
    ok(entry().roster.roles.some((r) => r.id === 'scout') && !entry().roster.roles.some((r) => r.id === 'coach'), 'the sheets show both')
  })

  await check('two admins: a role someone was given since stays', async () => {
    const { host, store, toasts, member } = await opened()
    host.put(ATGRP.membership, MIRA, { roles: ['member', 'captain'], createdAt: '2026-11-02T00:00:00Z' })
    eq(await store.removeRole(G, 'captain'), null)
    eq([host.calls, member(MIRA).roles, toasts], [[], ['member', 'captain'], ['error One person has this role. Take it off them first.']])
    eq([await store.removeRole(G, 'coach'), host.at(ATGRP.role, 'coach')], [true, undefined])
  })

  await check('two admins: a rule, over what it is now and where it is now; a new one goes last; one that has gone isn’t made again', async () => {
    const { host, store, toasts, entry } = await opened()
    host.put(ATGRP.rule, 'r0', { title: 'Be kind', text: 'Always', order: 7 })
    eq(await store.saveRule(G, { title: 'Be kinder', text: '' }, 'r0', { title: 'Be kind', text: '' }), true)
    eq(host.at(ATGRP.rule, 'r0'), { $type: ATGRP.rule, title: 'Be kinder', text: 'Always', order: 7 })
    eq(await store.saveRule(G, { title: 'Lights', text: '' }), true)
    eq(entry().roster.rules.map((r) => [r.title, r.order]), [['Be on time', 1], ['Log it', 2], ['Be kinder', 7], ['Lights', 8]])
    host.drop(ATGRP.rule, 'r1')
    host.calls.length = 0
    eq(await store.saveRule(G, { title: 'Be early', text: '' }, 'r1', { title: 'Be on time', text: '' }), null)
    eq([host.calls, host.at(ATGRP.rule, 'r1'), toasts], [[], undefined, ['error That rule is gone.']])
  })

  await check('two admins: rules changed while their order is saved, one at a time', async () => {
    const { host, store, toasts, entry } = await opened()
    const gate = host.hold('putRecord')
    const saving = store.setRuleOrder(G, ['r1', 'r2', 'r0'])
    await settled(() => gate.waiting)
    host.put(ATGRP.rule, 'r0', { title: 'Be kinder', text: 'Always', order: 0 })
    host.drop(ATGRP.rule, 'r2')
    host.put(ATGRP.rule, 'r3', { title: 'Lights', text: '', order: 3 })
    gate.open()
    eq(await saving, true)
    eq([host.at(ATGRP.rule, 'r2'), host.at(ATGRP.rule, 'r0')], [undefined, { $type: ATGRP.rule, title: 'Be kinder', text: 'Always', order: 2 }], 'one that went stays gone, one that was reworded keeps its words')
    eq([entry().roster.rules.map((r) => r.title), toasts], [['Be on time', 'Be kinder', 'Lights'], []])
  })

  await check('two admins: who can see it and who takes part, over the policy as it is now', async () => {
    const { host, store, toasts, entry } = await opened()
    await store.loadPolicy(G, META)
    host.policies[META] = { ...host.policies[META], later: 1, grants: [{ role: 'member', read: true }, { role: 'captain', read: true, write: true }] }
    eq(await store.setProfilePublic(G, false), true)
    eq(host.policies[META], { $type: ATGRP.policy, publicRead: false, grants: [{ role: 'member', read: true }, { role: 'captain', read: true, write: true }], later: 1 })

    host.put(ATGRP.space, '3ktrack', { space: TRACKING, createdAt: '2026-12-01T00:00:00Z' })
    host.policies[TRACKING] = { $type: ATGRP.policy, grants: [{ role: 'member', read: true, write: true }, { role: 'coach', read: true }] }
    await store.loadPolicy(G, TRACKING)
    host.policies[TRACKING] = { $type: ATGRP.policy, grants: [...host.policies[TRACKING].grants, { role: 'pacer', read: true, write: true }] }
    eq(await store.setTrackingRoles(G, TRACKING, ['member', 'captain'], ['member']), true)
    eq(host.policies[TRACKING].grants, [{ role: 'member', read: true, write: true }, { role: 'coach', read: true }, { role: 'pacer', read: true, write: true }, { role: 'captain', read: true, write: true }], 'pacer put in there stays, and coach only reads')

    // Each took out the other's: nobody would be left.
    host.policies[TRACKING] = { $type: ATGRP.policy, grants: [{ role: 'captain', read: true, write: true }] }
    host.calls.length = 0
    eq(await store.setTrackingRoles(G, TRACKING, ['member'], ['member', 'captain']), null)
    eq([host.calls, A.rolesTakingPart(host.policies[TRACKING]), A.rolesTakingPart(entry().policies[TRACKING])], [[], ['captain'], ['captain']], 'nothing sent, and the sheet shows who does now')
    // One the host doesn't say isn't an empty one.
    delete host.policies[TRACKING]
    eq(await store.setTrackingRoles(G, TRACKING, ['member', 'captain'], ['captain']), null)
    eq([host.calls, toasts], [[], ['error Pick at least one role, or nobody can take part.', 'error Couldn’t change who takes part.']])
  })

  await check('two admins: one tracker space, whoever sets it up, however often it is asked', async () => {
    const { host, store, entry, kept } = await opened()
    const [a, b] = await Promise.all([store.setUpTracking(G), store.setUpTracking(G)])
    eq([host.calls.filter((c) => c[0] === 'createSpace').length, a, b], [1, entry().trackerSpace, a], 'pressed twice')
    eq(kept().groups[G].trackerSpace, a)

    const two = await opened()
    two.host.put(ATGRP.space, '3ktrack', { space: TRACKING, createdAt: '2026-12-01T00:00:00Z' })
    eq([await two.store.setUpTracking(G), two.host.calls, two.entry().trackerSpace], [TRACKING, [], TRACKING], 'set up there since')
  })

  await check('a field another app keeps stays in every record this one writes, and off the device', async () => {
    const host = makeHost()
    const later = { by: 'another app' }
    const where = { [ATGRP.about]: META, [ATGRP.config]: META }
    const marked = [[ATGRP.about, 'self'], [ATGRP.config, 'self'], [ATGRP.role, 'captain'], [ATGRP.membership, MIRA], [ATGRP.rule, 'r0'], [ATGRP.rule, 'r1'], [ATGRP.rule, 'r2']]
    const space = (c) => ({ space: where[c] || MEMBERS })
    for (const [c, k] of marked) host.put(c, k, { ...host.at(c, k, space(c)), later }, space(c))
    const { store, toasts, entry, kept } = await opened(host)
    const before = A.roleDraftOf(entry().roster.roles.find((r) => r.id === 'captain'))
    eq(await store.saveGroupProfile(G, { description: '' }), true)
    eq(await store.setJoinPolicy(G, 'open'), true)
    eq(await store.saveRole(G, 'captain', { ...before, displayName: 'Skipper' }, before), true)
    eq(await store.setRoles(G, MIRA, ['member', 'captain'], ['member', 'pacer']), true)
    eq(await store.admit(G, MIRA), true)
    eq(await store.setRuleOrder(G, ['r1', 'r2', 'r0']), true)
    eq(await store.saveRule(G, { title: 'Be kinder', text: '' }, 'r0', { title: 'Be kind', text: '' }), true)
    for (const [c, k] of marked) eq(host.at(c, k, space(c)).later, later, `${c} ${k}`)
    eq(['about', 'config', 'role', 'membership', 'rule'].filter((c) => !host.calls.some((w) => w[0] === 'putRecord' && w[1] === c)), [], 'each was written')
    eq([host.at(ATGRP.config, 'self', { space: META }).joinPolicy, host.rolesOf(MIRA), host.at(ATGRP.role, 'captain').displayName, 'description' in host.about()], ['open', ['member', 'captain'], 'Skipper', false])
    eq([kept().groups[G].profile, toasts], [{ about: { displayName: 'Morning Crew', description: '', website: '', avatar: null }, config: { joinPolicy: 'open' } }, []])
  })

  await check('a change waits for the group’s own host, never a member’s; who has confirmed stays as it was heard', async () => {
    const { host, store, member, entry } = await opened()
    const gate = host.hold('confirmations')
    eq([await store.setRoles(G, MIRA, ['member', 'coach'], ['member', 'pacer']), gate.waiting], [true, 0], 'nobody new, so nobody is asked')
    eq([member(MIRA).confirmed, entry().partial], [true, false])
    host.put(ATGRP.membership, JONAS, { roles: ['member'], createdAt: '2027-01-01T00:00:00Z' })
    host.put(ATGRP.confirmation, 'self', { createdAt: '2027-01-01T00:00:00Z' }, { did: JONAS })
    eq(await store.saveRule(G, { title: 'Lights', text: '' }), true)
    eq([member(JONAS).confirmed, gate.waiting], [null, 1], 'someone new: not known yet, and asked')
    gate.open()
    await settled(() => member(JONAS).confirmed !== null)
    eq([member(JONAS).confirmed, entry().roster.rules.at(-1).title], [true, 'Lights'])
  })

  await check('a read that was out while something changed here doesn’t put back what it was', async () => {
    const { host, store, member } = await opened()
    const gate = host.hold('roster')
    const reading = store.loadRoster(G)
    await settled(() => gate.waiting)
    eq(await store.setRoles(G, MIRA, ['member', 'coach'], ['member', 'pacer']), true)
    gate.open()
    await reading
    eq(member(MIRA).roles, ['member', 'coach'])
  })

  await check('the account gone while a record was read again: nothing is sent, and nothing said', async () => {
    const { host, store, toasts } = await opened()
    const before = A.roleDraftOf({ id: 'captain', permissions: [], canAssign: [] })
    const deeds = [
      () => store.setRoles(G, MIRA, ['member'], ['member', 'pacer']),
      () => store.saveRole(G, 'captain', { ...before, displayName: 'Skipper' }, before),
      () => store.saveRule(G, { title: 'Lights', text: '' }),
      () => store.setRuleOrder(G, ['r2', 'r1', 'r0']),
      () => store.saveGroupProfile(G, { description: 'Runs' }),
      () => store.setJoinPolicy(G, 'open'),
      () => store.setUpTracking(G),
      () => store.admit(G, JONAS),
    ]
    for (const deed of deeds) {
      store.initGroups(host.client, ME)
      await store.loadGroup(G)
      const gate = host.hold('own')
      const doing = deed()
      await settled(() => gate.waiting)
      store.resetGroups()
      gate.open()
      eq([await doing, host.calls, store.getGroupState().groups], [null, [], {}], String(deed))
    }
    eq(toasts, [])
  })

  await check('a group’s host that doesn’t answer: its page keeps what it had, and nothing is written over it', async () => {
    const { host, store, entry, toasts } = await opened()
    host.quiet = [G]
    await store.loadGroup(G, { force: true })
    eq([entry().profile.about.displayName, entry().roster.members.length, entry().rosterState], ['Morning Crew', 2, 'error'], 'not a group with no name and nobody in it')
    eq([await store.setRoles(G, MIRA, ['member'], ['member', 'pacer']), await store.saveGroupProfile(G, { description: 'Runs' }), await store.setUpTracking(G), host.calls], [null, null, null, []])
    eq(toasts, ['error Couldn’t change their roles.', 'error Couldn’t save the group’s details.', 'error Couldn’t set up tracking in the group.'])
    host.quiet = [MIRA]
    await store.loadGroup(G, { force: true })
    eq([entry().rosterState, entry().partial, A.memberOf(entry().roster, MIRA)], ['ready', true, { did: MIRA, roles: ['member', 'pacer'], createdAt: '2026-11-02T00:00:00Z', confirmed: true }], 'a member’s only leaves who confirmed as it was heard')
  })

  await check('put out of a group: its people and its tracker space go with it, here and on the device', async () => {
    const host = makeHost()
    host.put(ATGRP.space, '3ktrack', { space: TRACKING, createdAt: '2026-12-01T00:00:00Z' })
    const { store, entry, kept } = await opened(host)
    eq([entry().trackerSpace, kept().groups[G].trackerSpace], [TRACKING, TRACKING])
    host.closed = true
    await store.loadRoster(G)
    eq([entry().rosterState, entry().roster, entry().trackerSpace, kept().groups[G].trackerSpace, kept().groups[G].lastCount], ['closed', null, null, null, null])
    host.closed = false
    await store.loadRoster(G)
    await settled(() => A.membersRead(entry()))
    eq([entry().roster.members.map((m) => m.confirmed), entry().trackerSpace], [[true, true], TRACKING], 'let in again: its people too')
  })

  await check('asked to join: let in between the two reads is in, not turned down; a roster that didn’t come says neither', async () => {
    const host = makeHost()
    host.put(ATGRP.membership, 'did:plc:else', { roles: ['admin'], createdAt: '2026-11-01T00:00:00Z' })
    host.drop(ATGRP.membership, ME)
    host.drop(ATGRP.confirmation, 'self', { did: ME })
    host.myRequest = { status: 'pending' }
    const { store, entry, toasts } = await opened(host, { mine: false, asked: true })
    const state = () => store.getGroupState()
    ok(state().asked[G], 'still waiting')
    // Their roster is read, then an admin lets them in, which ends the request.
    const gate = host.hold('myRequest')
    const reading = store.loadGroup(G, { force: true })
    await settled(() => gate.waiting)
    host.put(ATGRP.membership, ME, { roles: ['member'], createdAt: '2027-01-01T00:00:00Z' })
    host.myRequest = null
    gate.open()
    await reading
    await settled()
    eq([Object.keys(state().asked), state().mine, state().events.map((e) => [e.type, e.group]), !!host.at(ATGRP.confirmation, 'self', { did: ME })], [[], [G], [['group_admitted', G]], true])
    eq(A.memberOf(entry().roster, ME).confirmed, true)

    const away = makeHost()
    away.drop(ATGRP.membership, ME)
    away.quiet = [G]
    away.myRequest = null
    const two = await opened(away, { mine: false, asked: true })
    ok(two.store.getGroupState().asked[G], 'its host didn’t say who is in it, so nothing is forgotten')
    away.quiet = []
    await two.store.loadGroup(G, { force: true })
    eq([two.store.getGroupState().asked, two.store.getGroupState().events], [{}, []], 'turned down: the request is gone and they aren’t in it')
    eq([toasts, two.toasts], [[], []])
  })
}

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

  await check('whether you may start a group is asked when New group opens, and again when the server says no', async () => {
    kept.clear()
    const w = world({})
    let may = true
    let asked = 0
    w.client.groupRoom = async () => {
      asked++
      if (may === null) throw Object.assign(new Error('no'), { status: 503 })
      return { may, ...(may ? {} : { reason: 'full', days: 7, daysNeeded: 7, groups: 1, most: 1, supporter: false, supporterMost: 5 }) }
    }
    const d = await launch(w)
    eq([asked, d.S.getGroupState().room], [0, undefined], 'not at a launch')
    await d.S.loadRoom()
    eq(d.S.getGroupState().room, { may: true })
    may = false
    w.client.groupRpc = async () => {
      throw Object.assign(new Error('You’ve started a group here.'), { code: 'NoGroupRoom', status: 403 })
    }
    eq(await d.S.startGroup({ address: 'crew', domain: 'groups.test', name: 'Crew' }), { error: 'You’ve started a group here.', code: 'NoGroupRoom' })
    await settle(w)
    eq([asked, roomView(d.S.getGroupState().room).line.slice(0, 20)], [2, 'You’ve started a gro'], 'so the page says so in place of the form')
    may = null
    await d.S.loadRoom()
    eq(d.S.getGroupState().room, null, 'no answer is not a no')
  })

  await check('an address is asked about whole, and an answer nobody gave is none', async () => {
    kept.clear()
    const w = world({})
    const asked = []
    let said = { state: 'free' }
    w.client.groupAddress = async (handle) => {
      asked.push(handle)
      if (!said) throw Object.assign(new Error('no'), { status: 502 })
      return said
    }
    const d = await launch(w)
    eq(asked, [], 'not at a launch')
    eq(await d.S.askAddress('crew.groups.test'), { state: 'free', kept: false })
    said = { state: 'free', kept: true }
    eq(await d.S.askAddress('support.groups.test'), { state: 'free', kept: true })
    for (said of [null, {}, { state: 'maybe' }]) eq(await d.S.askAddress('crew.groups.test'), null)
    eq(asked.slice(0, 2), ['crew.groups.test', 'support.groups.test'])
  })

  await check('a launch that opens on Groups, or on a group’s page, asks for nothing twice; opened later, or after a read that failed, it asks', async () => {
    kept.clear()
    const clock = Date.now
    let now = clock()
    Date.now = () => now
    try {
      const w = world({ [G]: group([MIRA], ['member', 'admin']) })
      let sessions = 0
      let waiting = 0
      const { groupSession, asGroup } = w.client
      Object.assign(w.client, { groupSession: async (...a) => (sessions++, await new Promise((r) => setTimeout(r, 5)), groupSession(...a)), asGroup: (...a) => (waiting++, asGroup(...a)) })
      const inbox = () => w.read('inbox').length
      const p = await page()
      await p.spaces.initSpaces(w.client, ME)
      // Groups opens, and a group's page, with the launch's read still out.
      const begun = p.groups.initGroups(w.client, ME)
      for (let i = 0; i < 50 && !inbox(); i++) await new Promise((r) => setTimeout(r, 1))
      const opened = [p.groups.rereadGroups(), p.groups.loadSession(G), p.groups.loadSession(G)]
      await Promise.all([begun, ...opened])
      await settle(w)
      eq([inbox(), sessions, waiting, p.groups.getGroupState().groups[G].session], [1, 1, 1, { signedIn: true }])
      await p.groups.rereadGroups()
      await settle(w)
      eq(inbox(), 1, 'the launch’s came a moment ago')
      now += 6000
      await p.groups.rereadGroups()
      await settle(w)
      eq(inbox(), 2, 'later it is read again')
      // One that failed is asked again at once, and Try again always asks.
      const { readSpace } = w.client
      now += 6000
      w.client.readSpace = async (space, ...rest) => (space.includes(ATGRP.inbox) ? (w.reads.push(['inbox', ME]), Promise.reject(new Error('503'))) : readSpace(space, ...rest))
      await p.groups.refreshGroups()
      w.client.readSpace = readSpace
      await p.groups.rereadGroups()
      await p.groups.refreshGroups()
      await settle(w)
      eq([inbox(), p.groups.getGroupState().invitesState], [5, 'ready'])
    } finally {
      Date.now = clock
    }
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
    w.groups[G].requests = [{ member: 'did:plc:new', createdAt: '2026-10-18T09:00:00Z' }]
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

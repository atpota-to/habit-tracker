// The harness's fake Atmosphere Groups (--groups, which implies --spaces):
// groups on a fake group host (groups.test), their spaces put into the
// --spaces store, and /groups/* answered as backend/api/groups/[action].js
// would. docs/GROUPS.md has the real flows. The iOS app's preview has the
// same groups, written from here (ios/Tools/preview-fixtures.mjs).
//
//   Saturday Long Run (longrun.groups.test)  you're an admin; asks to join
//     (approval); roles admin, Pace setter, member; Rowan and Imani confirmed,
//     Sam let in but not confirmed yet, Jo waiting to join; a tracker space
//     with "Long runs this month" (Rowan's), you, Rowan and Imani in it.
//   Riverside Walkers (walkers.groups.test)  open to join; its invite waits
//     in your inbox.
//   Lido Early Swimmers (swim.groups.test) and Members Only Rowing
//     (closed.groups.test)  found by their declarations, with --social.
//   Tuesday Track Club (track.groups.test)  asks people in; no tie to you and
//     no declaration, so nothing lists it: open it by its handle.
//
// --group-members <n> adds made-up people until Saturday Long Run has n
// members (addCrowd), for its page and the page of everyone in it;
// --group-requests <n> leaves n people waiting to join it (requestCrowd).
//
// --group-session starts you signed in as Saturday Long Run; without it,
// Sign in as the group "round-trips" at once (the fake host approves).
//
// A new group's address and name are held to the backend's own rules
// (backend/lib/group-names.js); with --access list|alone the account is an
// admin, who may use one kept for us (D-83).

import { createRequire } from 'node:module'
import { C, NS, SPACE_MEMBERS, at, dateKey, dayOf, deterministicEntryRkey, tidAt } from './fixture.mjs'

const { checkAddress, checkCall } = createRequire(import.meta.url)('../../backend/lib/group-names.js')

export const GROUP_HOST = { url: 'https://groups.test', host: 'groups.test', did: 'did:web:groups.test', domains: ['.groups.test'] }
export const LONGRUN = { did: 'did:plc:preview7group7longrun', handle: 'longrun.groups.test', name: 'Saturday Long Run' }
export const WALKERS = { did: 'did:plc:preview7group7walkers', handle: 'walkers.groups.test', name: 'Riverside Walkers' }
// A group you have no tie to, which published a declaration so anyone can
// find it (Find a group, with --social lighting the AppView).
export const SWIMMERS = { did: 'did:plc:preview7group7swimmers', handle: 'swim.groups.test', name: 'Lido Early Swimmers' }
// One more that declared itself but keeps its meta space to its members: it
// never gets a profile, so Find a group leaves it out.
export const CLOSED = { did: 'did:plc:preview7group7closed', handle: 'closed.groups.test', name: 'Members Only Rowing' }
// One that asks people in and that you're not in: someone to ask. Only its
// handle leads there.
export const TRACK = { did: 'did:plc:preview7group7track', handle: 'track.groups.test', name: 'Tuesday Track Club' }
// Two more people: one let in but not confirmed, one waiting to join.
export const GROUP_PEOPLE = [
  { did: 'did:plc:preview7member7sam', handle: 'sam.tracker.test', displayName: 'Sam' },
  { did: 'did:plc:preview7member7jo', handle: 'jo.tracker.test', displayName: 'Jo' },
  { did: 'did:plc:preview7member7kai', handle: 'kai.tracker.test', displayName: 'Kai' },
]

const ATGRP = {
  meta: 'org.atgrp.meta',
  members: 'org.atgrp.members',
  inbox: 'org.atgrp.inbox',
  about: 'org.atgrp.about',
  config: 'org.atgrp.config',
  role: 'org.atgrp.role',
  membership: 'org.atgrp.membership',
  confirmation: 'org.atgrp.confirmation',
  space: 'org.atgrp.space',
  rule: 'org.atgrp.rule',
  invite: 'org.atgrp.invite',
  declaration: 'org.atgrp.declaration',
}
const TRACKER_SPACE = `${NS}.group`
const space = (did, type, skey = 'self') => `at:space/${did}/${type}/${skey}`

const FIRST = ['Ada', 'Bea', 'Caspar', 'Dilys', 'Edo', 'Farah', 'Gil', 'Hana', 'Ivo', 'José', 'Kit', 'Lena', 'Milo', 'Noor', 'Otis', 'Priya', 'Quinn', 'Rosa', 'Soren', 'Tomasz', 'Uma', 'Vera', 'Wren', 'Xavi', 'Yara', 'Zoë']
const LAST = ['Abara', 'Brandt', 'Castell', 'Dufour', 'Eriksen', 'Fontana', 'Gunnar', 'Haddad', 'Ikeda', 'Jansen', 'Kowalski']
/** The nth made-up person. Every ninth has no name, only a handle. */
function someone(i) {
  const name = `${FIRST[i % FIRST.length]} ${LAST[i % LAST.length]}`
  const handle = `${name.normalize('NFD').replace(/[^a-z]/gi, '').toLowerCase()}${i >= FIRST.length * LAST.length ? i : ''}.tracker.test`
  return { did: `did:plc:previewcrowd${String(i).padStart(4, '0')}`, handle, displayName: i % 9 === 8 ? '' : name }
}

/**
 * --group-members <n>: people added until Saturday Long Run, and the private
 * Morning run crew, have `n` members each. Returns them, for their profiles.
 * In Long Run one of them is an admin too and two are pace setters, joined
 * late, so who runs it is never who joined first.
 */
export function addCrowd(sf, n, now) {
  const people = Array.from({ length: Math.max(0, n - 3) }, (_, i) => someone(i))
  const members = space(LONGRUN.did, ATGRP.members)
  const bySpace = sf.repos[members]
  const byGroup = bySpace?.[LONGRUN.did]
  const roles = { 20: ['member', 'admin'], 30: ['member', 'pacer'], 31: ['member', 'pacer'] }
  if (byGroup) {
    people.forEach((p, i) => {
      const createdAt = new Date(at(now, 57 - (i % 56), 7 + (i % 12))).toISOString()
      byGroup[ATGRP.membership].push({ rkey: p.did, cid: `bafyreipreviewcrowd${i}`, collection: ATGRP.membership, value: { $type: ATGRP.membership, roles: roles[i] || ['member'], createdAt } })
      bySpace[p.did] = { [ATGRP.confirmation]: [{ rkey: 'self', cid: `bafyreipreviewcrowdself${i}`, collection: ATGRP.confirmation, value: { $type: ATGRP.confirmation, createdAt } }] }
    })
  }
  const crew = sf.members[sf.groupUri]
  for (const p of people) if (crew && crew.length < n) crew.push({ did: p.did, read: true, write: true })
  return people
}

const ASKED = [
  'I run most Saturdays anyway, usually 15 to 20 km along the river.',
  '',
  'Rowan sent me the link!',
  '',
  'Coming back from a knee injury, so I would be slow for a while. I ran two marathons before it and would like company while I build up again, if that is all right with everyone. I can do Saturdays from the second week of the month, and I can bring coffee.',
]
/** --group-requests <n>: who is waiting to join Saturday Long Run, newest first: Jo, then made-up people, some with a message. */
export function requestCrowd(n, now) {
  return Array.from({ length: Math.max(0, n - 1) }, (_, i) => {
    const message = ASKED[i % ASKED.length]
    return { person: someone(2000 + i), message, createdAt: new Date(now.getTime() - (30 + i * 7) * 3600e3).toISOString() }
  })
}

/** Put the groups into a --spaces fixture (its `repos` and `spaces`), as they'd stand. */
export function addGroupFixture(sf, now) {
  const me = sf.did
  const iso = (d) => new Date(d).toISOString()
  const put = (sp, repo, collection, rkey, value) => {
    const bySpace = (sf.repos[sp] ||= {})
    const byRepo = (bySpace[repo] ||= {})
    ;(byRepo[collection] ||= []).push({ rkey, cid: `bafyreipreviewgroup${(rkey + collection).length}`, collection, value })
    return `${sp}/${repo}/${collection}/${rkey}`
  }
  const [rowan, imani] = SPACE_MEMBERS
  const [sam] = GROUP_PEOPLE

  // ---- Saturday Long Run
  const G = LONGRUN.did
  const meta = space(G, ATGRP.meta)
  const members = space(G, ATGRP.members)
  put(meta, G, ATGRP.about, 'self', {
    $type: ATGRP.about,
    displayName: LONGRUN.name,
    description: 'One long run a week, together or apart. Log it here and see who went furthest.',
    website: 'https://longrun.example',
  })
  put(meta, G, ATGRP.config, 'self', { $type: ATGRP.config, joinPolicy: 'approval' })
  put(members, G, ATGRP.role, 'admin', { $type: ATGRP.role, permissions: ['include:org.atgrp.authManageAdmin', 'space:*?collection=com.atproto.label.record', 'space:*?manage=update', 'space:*?manage=create&manage=delete'], canAssign: ['*'] })
  put(members, G, ATGRP.role, 'member', { $type: ATGRP.role, default: true, permissions: [] })
  put(members, G, ATGRP.role, 'pacer', {
    $type: ATGRP.role,
    displayName: 'Pace setter',
    description: 'Lets new runners in and invites people.',
    permissions: ['space:org.atgrp.members?skey=self&collection=org.atgrp.membership&action=create', 'space:org.atgrp.inbox?authority=*&skey=self&collection=org.atgrp.invite&action=read_self&action=create&action=update&action=delete'],
    canAssign: ['member'],
  })
  const joined = (off) => iso(at(now, off, 9))
  for (const [did, roles, off] of [
    [me, ['member', 'admin'], 60],
    [rowan.did, ['member', 'pacer'], 58],
    [imani.did, ['member'], 40],
    [sam.did, ['member'], 2],
  ]) {
    put(members, G, ATGRP.membership, did, { $type: ATGRP.membership, roles, createdAt: joined(off) })
  }
  for (const [did, off] of [
    [me, 60],
    [rowan.did, 58],
    [imani.did, 40],
  ]) {
    put(members, did, ATGRP.confirmation, 'self', { $type: ATGRP.confirmation, createdAt: joined(off) })
  }
  put(members, G, ATGRP.rule, tidAt(at(now, 60, 10).getTime()), { $type: ATGRP.rule, title: 'Log real miles', text: 'Only what you ran or walked.', order: 1 })
  put(members, G, ATGRP.rule, tidAt(at(now, 60, 11).getTime()), { $type: ATGRP.rule, title: 'Be kind on the board', text: 'Everyone’s long run is long.', order: 2 })

  const trackerSkey = tidAt(at(now, 59, 9).getTime())
  const tracker = space(G, TRACKER_SPACE, trackerSkey)
  put(members, G, ATGRP.space, trackerSkey, { $type: ATGRP.space, space: tracker, createdAt: iso(at(now, 59, 9)) })

  // The month's challenge, made by Rowan, and each runner's own tracker in it.
  const challengeUri = put(tracker, rowan.did, C.challenge, tidAt(at(now, 6, 8).getTime()), {
    $type: C.challenge,
    name: 'Long runs this month',
    description: 'Add up your long runs. Furthest by the end of the month wins nothing but respect.',
    substrate: 'number',
    startDate: iso(at(now, 6, 0)),
    endDate: iso(at(now, -24, 0)),
    visibility: 'unlisted',
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1200 },
    template: { inputMethod: 'value', unit: 'km', scale: 1, color: 'brick' },
    createdAt: iso(at(now, 6, 8)),
    updatedAt: iso(at(now, 6, 8)),
  })
  const RUNNERS = [
    { repo: me, name: null, off: 0, days: [[6, 182], [1, 214]] },
    { repo: rowan.did, name: rowan.displayName, off: 0.1, days: [[6, 221], [3, 105], [1, 240]] },
    { repo: imani.did, name: imani.displayName, off: 0.2, days: [[5, 160], [1, 170]] },
  ]
  for (const r of RUNNERS) {
    const trackUri = put(tracker, r.repo, C.number, tidAt(at(now, 6, 9 + r.off).getTime()), {
      $type: C.number,
      name: 'Long run',
      inputMethod: 'value',
      unit: 'km',
      scale: 1,
      color: 'brick',
      visibility: 'unlisted',
      createdAt: iso(at(now, 6, 9)),
      updatedAt: iso(at(now, 1, 9)),
    })
    put(tracker, r.repo, C.challengeParticipant, tidAt(at(now, 6, 10 + r.off).getTime()), {
      $type: C.challengeParticipant,
      challenge: challengeUri,
      tracker: trackUri,
      trackerKind: 'number',
      joinedVia: 'clone',
      ...(r.name ? { displayName: r.name } : {}),
      createdAt: iso(at(now, 6, 10)),
    })
    for (const [off, value] of r.days) {
      const date = dateKey(dayOf(now, off))
      put(tracker, r.repo, C.entry, deterministicEntryRkey(trackUri, date), {
        $type: C.entry,
        tracker: trackUri,
        trackerKind: 'number',
        date,
        value,
        createdAt: iso(at(now, off, 8)),
        updatedAt: iso(at(now, off, 8)),
      })
    }
  }

  // Long Run's invite to Kai, still waiting (Invites waiting lists it).
  const kai = GROUP_PEOPLE[2]
  put(space(kai.did, ATGRP.inbox), G, ATGRP.invite, tidAt(at(now, 2, 18).getTime()), { $type: ATGRP.invite, message: 'Saturday 7am at the bridge.', createdAt: iso(at(now, 2, 18)) })

  // ---- Riverside Walkers: open to join, and its invite in your inbox
  const W = WALKERS.did
  const wmeta = space(W, ATGRP.meta)
  put(wmeta, W, ATGRP.about, 'self', { $type: ATGRP.about, displayName: WALKERS.name, description: 'Weekday lunchtime walks by the river.' })
  put(wmeta, W, ATGRP.config, 'self', { $type: ATGRP.config, joinPolicy: 'open' })
  const wmembers = space(W, ATGRP.members)
  put(wmembers, W, ATGRP.role, 'admin', { $type: ATGRP.role, permissions: ['include:org.atgrp.authManageAdmin'], canAssign: ['*'] })
  put(wmembers, W, ATGRP.role, 'member', { $type: ATGRP.role, default: true, permissions: [] })
  put(wmembers, W, ATGRP.membership, imani.did, { $type: ATGRP.membership, roles: ['member', 'admin'], createdAt: iso(at(now, 90, 9)) })
  put(wmembers, imani.did, ATGRP.confirmation, 'self', { $type: ATGRP.confirmation, createdAt: iso(at(now, 90, 9)) })
  const inbox = space(me, ATGRP.inbox)
  put(inbox, W, ATGRP.invite, tidAt(at(now, 1, 12).getTime()), { $type: ATGRP.invite, message: 'We walk at noon. Come along.', createdAt: iso(at(now, 1, 12)) })

  // ---- Lido Early Swimmers: open, found through its declaration
  const S = SWIMMERS.did
  const smeta = space(S, ATGRP.meta)
  put(smeta, S, ATGRP.about, 'self', { $type: ATGRP.about, displayName: SWIMMERS.name, description: 'Cold water at 7, coffee at 8. Any pace, any stroke, all year round at the lido on the common.' })
  put(smeta, S, ATGRP.config, 'self', { $type: ATGRP.config, joinPolicy: 'open' })
  const smembers = space(S, ATGRP.members)
  put(smembers, S, ATGRP.role, 'admin', { $type: ATGRP.role, permissions: ['include:org.atgrp.authManageAdmin'], canAssign: ['*'] })
  put(smembers, S, ATGRP.role, 'member', { $type: ATGRP.role, default: true, permissions: [] })
  put(smembers, S, ATGRP.membership, sam.did, { $type: ATGRP.membership, roles: ['member', 'admin'], createdAt: iso(at(now, 40, 9)) })
  put(smembers, sam.did, ATGRP.confirmation, 'self', { $type: ATGRP.confirmation, createdAt: iso(at(now, 40, 9)) })
  // Members Only Rowing: its about is in a meta space strangers can't read.
  put(space(CLOSED.did, ATGRP.meta), CLOSED.did, ATGRP.about, 'self', { $type: ATGRP.about, displayName: CLOSED.name })

  // ---- Tuesday Track Club: it asks people in, and Kai runs it
  const T = TRACK.did
  const tmeta = space(T, ATGRP.meta)
  put(tmeta, T, ATGRP.about, 'self', { $type: ATGRP.about, displayName: TRACK.name, description: 'Intervals on Tuesday evenings. Bring spikes if you have them.' })
  put(tmeta, T, ATGRP.config, 'self', { $type: ATGRP.config, joinPolicy: 'approval' })
  const tmembers = space(T, ATGRP.members)
  put(tmembers, T, ATGRP.role, 'admin', { $type: ATGRP.role, permissions: ['include:org.atgrp.authManageAdmin'], canAssign: ['*'] })
  put(tmembers, T, ATGRP.role, 'member', { $type: ATGRP.role, default: true, permissions: [] })
  put(tmembers, T, ATGRP.membership, kai.did, { $type: ATGRP.membership, roles: ['member', 'admin'], createdAt: iso(at(now, 75, 9)) })
  put(tmembers, kai.did, ATGRP.confirmation, 'self', { $type: ATGRP.confirmation, createdAt: iso(at(now, 75, 9)) })

  // What com.atproto.space.listSpaces answers: the spaces you hold a repo in
  // (your confirmation, your records in the tracker space) or are the authority of.
  sf.spaces.push(
    { uri: members, type: ATGRP.members, skey: 'self' },
    { uri: tracker, type: TRACKER_SPACE, skey: trackerSkey },
    { uri: inbox, type: ATGRP.inbox, skey: 'self' },
  )
  return { trackerSpace: tracker, challengeUri }
}

/**
 * With --social: the declarations Swimmers, Walkers and Members Only Rowing
 * published in their public repos (org.atgrp.declaration/self), which the fake
 * AppView indexes as the consumer would (sql/030), and their handles in the
 * directory. The record is empty in the lexicon; the createdAt here only
 * dates it for the fixture's index lag.
 */
export function addGroupDeclarations(social, now) {
  const iso = (d) => new Date(d).toISOString()
  const groups = [
    [SWIMMERS, 3],
    [WALKERS, 30],
    [CLOSED, 6],
  ]
  for (const [g, daysAgo] of groups) {
    const records = (social.repos[g.did] ||= {})
    records[ATGRP.declaration] = [{ uri: `at://${g.did}/${ATGRP.declaration}/self`, cid: `bafyreipreviewdecl${g.handle.length}`, value: { $type: ATGRP.declaration, createdAt: iso(at(now, daysAgo, 10)) } }]
    if (!social.directory.has(g.did)) social.directory.set(g.did, { key: g.handle.split('.')[0], did: g.did, handle: g.handle, displayName: '' })
  }
}

const json = (body, status = 200) => ({ status, contentType: 'application/json', headers: { 'cache-control': 'no-store' }, body: JSON.stringify(body) })
const ok = (data) => json({ success: true, data })
const err = (status, error, code) => json({ success: false, error, code }, status)
/** A 2x2 PNG in the brick label's red, for a group's picture. */
export const GROUP_PICTURE = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGO4ZsoIQUwMDDAWAwMDAA8qAa0HvVXqAAAAAElFTkSuQmCC', 'base64')

/** What an admin of the fixture holds enough of to give (getGroup's viewer.grantable). */
export const ADMIN_GRANTABLE = [
  'include:org.atgrp.authManageAdmin',
  'include:org.atgrp.authManageBasic',
  'include:org.atgrp.authManageMembers',
  'include:org.atgrp.authModerate',
  'space:org.atgrp.members?skey=self&collection=org.atgrp.membership&action=create',
  'space:org.atgrp.inbox?authority=*&skey=self&collection=org.atgrp.invite&action=read_self&action=create&action=update&action=delete',
  'space:*?manage=create&manage=delete',
  'space:*?manage=update',
]

/**
 * What the host keeps of each group beside its records, as a run starts: how
 * it lets people in, who waits, whether it is declared (Who can find it), and
 * its meta space's policy where that isn't the usual public one.
 */
export function groupStates(now) {
  return [
    { ...LONGRUN, policy: 'approval', declared: false, requests: [{ member: GROUP_PEOPLE[1].did, message: 'Training for my first half marathon.', createdAt: new Date(now.getTime() - 26 * 3600e3).toISOString() }] },
    { ...WALKERS, policy: 'open', declared: true, requests: [] },
    { ...SWIMMERS, policy: 'open', declared: true, requests: [] },
    // Members Only Rowing keeps even its profile to its members.
    { ...CLOSED, policy: 'invite', declared: true, requests: [], metaPolicy: { $type: 'org.atgrp.policy', grants: [{ role: 'member', read: true }] } },
    { ...TRACK, policy: 'approval', declared: false, requests: [] },
  ]
}

/**
 * The fake group host's state and its /groups/* answers. `spaces` is the
 * --spaces store (makeSpaceRepo); writes as a group land there.
 */
/** --group-room's modes: what the real rule (backend/lib/group-room.js) would answer, by hand. */
export function roomOf(mode) {
  const base = { may: false, days: 7, daysNeeded: 7, groups: 0, most: 1, supporter: false, supporterMost: 5 }
  if (mode === 'full') return { ...base, reason: 'full', groups: 1 }
  if (mode === 'supporter-full') return { ...base, reason: 'full', groups: 5, most: 5, supporter: true }
  if (mode === 'stopped') return { ...base, reason: 'stopped' }
  if (/^[0-6]$/.test(mode)) return { ...base, reason: 'days', days: Number(mode) }
  return { ...base, may: true, reason: null }
}

export function makeGroupHost({ spaces, me, signedIn = false, now = new Date(), waiting = null, room = null, admin = false }) {
  const states = groupStates(now)
  if (waiting) {
    const long = states.find((g) => g.did === LONGRUN.did)
    long.requests = waiting.count ? [...long.requests, ...waiting.crowd.map(({ person, message, createdAt }) => ({ member: person.did, ...(message ? { message } : {}), createdAt }))] : []
  }
  const groups = Object.fromEntries(states.map(({ did, handle, name, policy, requests }) => [did, { did, handle, name, policy, signedIn: !!signedIn && did === LONGRUN.did, requests }]))
  const byHandle = Object.fromEntries(Object.values(groups).map((g) => [g.handle, g.did]))
  // Each space's org.atgrp.policy, as the host keeps it (a group's own spaces).
  const policies = new Map(states.filter((s) => s.metaPolicy).map((s) => [space(s.did, ATGRP.meta), s.metaPolicy]))
  const policyOf = (sp) => {
    if (policies.has(sp)) return policies.get(sp)
    const type = sp.split('/')[2]
    const base =
      type === ATGRP.meta
        ? { publicRead: true, grants: [{ role: 'member', read: true }] }
        : type === ATGRP.members
          ? { grants: [{ role: 'member', read: true, write: true }] }
          : { grants: [{ role: 'member', read: true, write: true }] }
    return { $type: 'org.atgrp.policy', ...base }
  }
  const declared = new Set(states.filter((s) => s.declared).map((s) => s.did))
  let made = 0
  let seq = 0
  const tid = () => `3pv${(Date.now() + ++seq).toString(36)}`

  const find = (ref) => {
    const v = String(ref || '').replace(/^@/, '').toLowerCase()
    return groups[v] || groups[byHandle[v]] || null
  }

  function act(g, method, b) {
    const input = b.input || {}
    const params = b.params || {}
    switch (method) {
      case 'com.atproto.space.putRecord':
      case 'com.atproto.space.createRecord': {
        const rkey = input.rkey || tid()
        const row = spaces.put(input.space, g.did, input.collection, rkey, input.record)
        if (input.collection === ATGRP.config) g.policy = input.record?.joinPolicy || g.policy
        // A membership written is that person's request approved.
        if (input.collection === ATGRP.membership) g.requests = g.requests.filter((r) => r.member !== rkey)
        return ok({ uri: `${input.space}/${g.did}/${input.collection}/${rkey}`, cid: row.cid, validationStatus: 'valid' })
      }
      case 'com.atproto.space.deleteRecord':
        spaces.del(input.space, g.did, input.collection, input.rkey)
        return ok({})
      case 'com.atproto.space.createSpace': {
        const sp = space(g.did, input.spaceType, input.skey || tid())
        spaces.addSpace(sp, input.spaceType, sp.split('/').pop(), input.policy)
        spaces.put(space(g.did, ATGRP.members), g.did, ATGRP.space, tid(), { $type: ATGRP.space, space: sp, createdAt: new Date().toISOString() })
        return ok({ space: sp })
      }
      case 'com.atproto.space.getSpace':
        return ok({ space: params.space, policy: policyOf(params.space) })
      // The group's declaration in its public repo (Who can find it). Walkers
      // and Swimmers published one; Long Run hasn't.
      case 'com.atproto.repo.getRecord':
        if (params.collection !== ATGRP.declaration) return err(400, 'Not served here', 'InvalidRequest')
        return declared.has(g.did) ? ok({ uri: `at://${g.did}/${ATGRP.declaration}/self`, value: { $type: ATGRP.declaration } }) : err(400, 'Could not locate record', 'RecordNotFound')
      case 'com.atproto.repo.putRecord':
        declared.add(g.did)
        return ok({ uri: `at://${g.did}/${ATGRP.declaration}/self`, cid: 'bafyreipreviewdecl' })
      case 'com.atproto.repo.deleteRecord':
        declared.delete(g.did)
        return ok({})
      case 'com.atproto.space.updateSpace':
        if (input.policy?.$type !== 'org.atgrp.policy') return err(400, 'Unsupported policy', 'UnsupportedPolicy')
        policies.set(input.space, input.policy)
        return ok({})
      case 'org.atgrp.listJoinRequests':
        return ok({ requests: g.requests })
      case 'org.atgrp.denyJoinRequest':
        g.requests = g.requests.filter((r) => r.member !== input.member)
        return ok({})
      case 'com.atproto.server.getSession':
        return ok({ did: g.did, handle: g.handle, active: true })
      default:
        return err(400, `Not a method the app calls as a group: ${method}`, 'InvalidRequest')
    }
    // eslint-disable-next-line no-unreachable
    void params
  }

  function rpc(b) {
    const method = b.method
    if (method === 'org.atgrp.internal.createGroup') {
      const input = b.input || {}
      const handle = String(input.handle || '')
      if (room === 'fail') return err(503, 'Supabase unavailable', 'GROUP_ROOM_READ_FAILED')
      if (!roomOf(room).may) return err(403, 'You can’t start a group here.', 'NoGroupRoom')
      const why = checkCall(method, input, { ours: admin })
      if (why) return err(400, why.message, why.field === 'name' ? 'NameNotAllowed' : 'InvalidHandle')
      if (byHandle[handle]) return err(400, 'Handle taken', 'HandleTaken')
      const did = `did:plc:preview7group7made${++made}`
      const g = (groups[did] = { did, handle, name: input.displayName, policy: input.joinPolicy || 'approval', signedIn: false, requests: [] })
      byHandle[handle] = did
      spaces.put(space(did, ATGRP.meta), did, ATGRP.about, 'self', { $type: ATGRP.about, displayName: input.displayName, ...(input.description ? { description: input.description } : {}) })
      spaces.put(space(did, ATGRP.meta), did, ATGRP.config, 'self', { $type: ATGRP.config, joinPolicy: g.policy })
      spaces.put(space(did, ATGRP.members), did, ATGRP.role, 'admin', { $type: ATGRP.role, permissions: ['include:org.atgrp.authManageAdmin', 'space:*?manage=create&manage=delete'], canAssign: ['*'] })
      spaces.put(space(did, ATGRP.members), did, ATGRP.role, 'member', { $type: ATGRP.role, default: true, permissions: [] })
      spaces.put(space(did, ATGRP.members), did, ATGRP.membership, me, { $type: ATGRP.membership, roles: ['member', 'admin'], createdAt: new Date().toISOString() })
      return ok({ did, meta: space(did, ATGRP.meta), members: space(did, ATGRP.members) })
    }
    if (method === 'org.atgrp.internal.getActorInvites') {
      const inbox = space(me, ATGRP.inbox)
      return ok({
        invites: Object.values(groups).flatMap((g) =>
          spaces.list(inbox, g.did, ATGRP.invite).map((r) => ({ group: { did: g.did, handle: g.handle, displayName: g.name }, message: r.value?.message, createdAt: r.value?.createdAt })),
        ),
      })
    }
    const g = find(b.group || b.input?.group || b.params?.group)
    if (!g) return err(404, 'That group could not be found', 'GroupNotFound')
    const members = space(g.did, ATGRP.members)
    switch (method) {
      case 'org.atgrp.requestJoin': {
        const invited = spaces.list(space(me, ATGRP.inbox), g.did, ATGRP.invite).length > 0
        if (g.policy === 'open' || invited) {
          spaces.put(members, g.did, ATGRP.membership, me, { $type: ATGRP.membership, roles: ['member'], createdAt: new Date().toISOString() })
          for (const r of spaces.list(space(me, ATGRP.inbox), g.did, ATGRP.invite)) spaces.del(space(me, ATGRP.inbox), g.did, ATGRP.invite, r.rkey)
          return ok({ status: 'admitted', membership: { uri: `${members}/${g.did}/${ATGRP.membership}/${me}`, cid: 'bafyreipreviewmembership' } })
        }
        if (g.policy === 'invite') return err(400, 'The group is invite-only.', 'JoinClosed')
        const request = { member: me, ...(b.input?.message ? { message: b.input.message } : {}), createdAt: new Date().toISOString() }
        g.requests = [...g.requests.filter((r) => r.member !== me), request]
        return ok({ status: 'pending', request })
      }
      case 'org.atgrp.cancelJoinRequest':
        if (!g.requests.some((r) => r.member === me)) return err(400, 'No request', 'JoinRequestNotFound')
        g.requests = g.requests.filter((r) => r.member !== me)
        return ok({})
      case 'org.atgrp.internal.getJoinRequest': {
        const r = g.requests.find((x) => x.member === me)
        return r ? ok({ request: r }) : err(404, 'No request', 'JoinRequestNotFound')
      }
      case 'org.atgrp.leaveGroup':
        spaces.del(members, g.did, ATGRP.membership, me)
        return ok({})
      case 'org.atgrp.internal.getGroup': {
        const mine = spaces.list(members, g.did, ATGRP.membership).find((r) => r.rkey === me)
        const admin = (mine?.value?.roles || []).includes('admin')
        return ok({ group: { did: g.did, handle: g.handle, viewer: { member: !!mine, grantable: admin ? ADMIN_GRANTABLE.map((scope) => ({ scope })) : [] } } })
      }
      case 'org.atgrp.internal.listInvites':
        return ok({
          invites: spaces
            .byRepo(g.did, ATGRP.invite)
            .map((r) => ({ uri: `${r.space}/${g.did}/${ATGRP.invite}/${r.rkey}`, invitee: r.space.split('/')[1], message: r.value?.message, createdAt: r.value?.createdAt }))
            .sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt))),
        })
      case 'org.atgrp.internal.declineInvite': {
        const inbox = space(me, ATGRP.inbox)
        const rows = spaces.list(inbox, g.did, ATGRP.invite)
        if (!rows.length) return err(404, 'No invite', 'InviteNotFound')
        for (const r of rows) spaces.del(inbox, g.did, ATGRP.invite, r.rkey)
        return ok({})
      }
      case 'org.atgrp.internal.deleteGroup':
        delete groups[g.did]
        return ok({ tombstoned: true })
      default:
        return err(400, `Not a group method the app calls for you: ${method}`, 'InvalidRequest')
    }
  }

  return {
    profiles: GROUP_PEOPLE,
    /**
     * Would a real host refuse this read? A group's members space is for its
     * members (a stranger gets NotAuthorized), as on group-host.
     */
    refuses(sp) {
      const m = /^at:space\/([^/]+)\/(org\.atgrp\.(?:members|meta))\/self$/.exec(String(sp || ''))
      if (!m || !groups[m[1]]) return false
      const member = spaces.list(space(m[1], ATGRP.members), m[1], ATGRP.membership).some((r) => r.rkey === me)
      if (member) return false
      // A members space is for members; a meta space for anyone, unless its policy says otherwise.
      return m[2] === ATGRP.members || policyOf(sp).publicRead !== true
    },
    /** /groups/<action>, or null for a route that isn't one. */
    handle(route, { http, postData, query }) {
      if (!route.startsWith('/groups/')) return null
      const action = route.slice('/groups/'.length)
      let b = {}
      try {
        b = JSON.parse(postData || '{}')
      } catch {}
      switch (action) {
        case 'host':
          return ok(GROUP_HOST)
        case 'room':
          return room === 'fail' ? err(503, 'Supabase unavailable', 'GROUP_ROOM_READ_FAILED') : ok(roomOf(room))
        case 'address': {
          const handle = String(query.get('handle') || '').toLowerCase()
          const label = handle.split('.')[0]
          if (checkAddress(label, { ours: admin })) return ok({ state: 'refused' })
          return ok({ state: byHandle[handle] ? 'taken' : 'free', ...(checkAddress(label) ? { kept: true } : {}) })
        }
        case 'resolve': {
          const g = find(query.get('group'))
          return g ? ok({ did: g.did, handle: g.handle, host: GROUP_HOST.url, hostDid: GROUP_HOST.did }) : err(404, 'That group could not be found', 'GroupNotFound')
        }
        case 'login': {
          // The fake host approves at once: back to where the app asked, signed in.
          const g = find(query.get('group'))
          if (!g) return err(404, 'That group could not be found', 'GroupNotFound')
          g.signedIn = true
          const back = new URL(query.get('redirect_uri') || 'http://localhost/')
          back.searchParams.set('group-signin', 'done')
          return ok({ authUrl: back.toString(), group: g.did })
        }
        case 'session': {
          const g = find(query.get('group'))
          return ok({ signedIn: !!g?.signedIn, scope: g?.signedIn ? 'atproto include:org.atgrp.authManageAdmin' : null })
        }
        case 'logout': {
          const g = find(b.group)
          if (g) g.signedIn = false
          return ok({ signedIn: false })
        }
        case 'act': {
          const g = find(b.group)
          if (!g) return err(404, 'That group could not be found', 'GroupNotFound')
          if (!g.signedIn) return err(401, 'Sign in as the group to do this', 'GROUP_SESSION_MISSING')
          return act(g, b.method, b)
        }
        case 'upload':
          return ok({ blob: { $type: 'blob', ref: { $link: `bafkreipreviewgroup${++seq}` }, mimeType: b.encoding || 'image/jpeg', size: 1 } })
        case 'rpc':
          return rpc(b)
        case 'blob':
          return { status: 200, contentType: 'image/png', headers: { 'cache-control': 'no-store' }, body: GROUP_PICTURE }
        default:
          return err(404, 'Not found')
      }
    },
  }
}

/**
 * --hosted-groups <mode>: what /api/admin/groups answers about the groups on
 * the host we run (D-70; backend/api/admin/groups.js), the fake host's own
 * five among them.
 *   list     counted: nine groups, one each switched off, taken down and
 *            moving here, and two that keep their profile to their members
 *   crowd    the same with 150 more
 *   stale    counted five hours ago, and not since
 *   unset    the host's count has no key yet: only which groups there are
 *   nocount  the count didn't come: the same, with Try again
 *   none     no groups yet
 *   denied   neither a moderator nor an admin, by the server's word
 *   fail     nothing came
 */
export const HOSTED_MODES = ['list', 'crowd', 'stale', 'unset', 'nocount', 'none', 'denied', 'fail']
export function hostedGroupsAnswer(route, { mode, now }) {
  if (route !== '/api/admin/groups' || !mode) return null
  const say = (body, status = 200) => ({ status, contentType: 'application/json', body: JSON.stringify(body) })
  if (mode === 'denied') return say({ success: false, error: 'NOT_STAFF' }, 403)
  if (mode === 'fail') return say({ success: false, error: 'UNAVAILABLE' }, 503)
  const day = (ago) => new Date(now.getTime() - ago * 86400000).toISOString().slice(0, 10)
  const one = (did, address, ago, members, open, state = 'on') => ({ did, address, since: day(ago), members, state, public: open })
  const made = (key) => `did:plc:previewhosted${key}`
  const groups = [
    one(LONGRUN.did, LONGRUN.handle, 3, 14, true),
    one(WALKERS.did, WALKERS.handle, 9, 58, true),
    one(SWIMMERS.did, SWIMMERS.handle, 21, 7, true),
    one(CLOSED.did, CLOSED.handle, 22, 1, false),
    one(TRACK.did, TRACK.handle, 47, 1204, true),
    one(made('quiet'), 'quiet-mornings-before-anyone-else-is-up.groups.test', 48, 2, false),
    one(made('off'), 'sketchbook.groups.test', 60, 5, true, 'off'),
    one(made('down'), 'free-prizes.groups.test', 2, 31, true, 'down'),
    one(made('arriving'), 'choir.groups.test', 0, 0, false, 'arriving'),
    ...(mode === 'crowd' ? Array.from({ length: 150 }, (_, i) => one(made(`crowd${i}`), `crowd-${i}.groups.test`, 61 + i, 2 + ((i * 37) % 90), false)) : []),
  ]
  if (mode === 'none') return say({ success: true, host: GROUP_HOST.host, counts: 'ready', at: now.getTime(), people: 0, groups: [] })
  if (mode === 'unset' || mode === 'nocount') {
    const listed = groups.map((g) => ({ ...g, address: g.state === 'on' ? g.address : null, since: null, members: null, state: g.state === 'arriving' ? 'off' : g.state, public: null }))
    return say({ success: true, host: GROUP_HOST.host, counts: mode === 'unset' ? 'unset' : 'failed', at: null, people: null, groups: listed })
  }
  const at = now.getTime() - (mode === 'stale' ? 5 * 3600 + 120 : 4 * 60) * 1000
  return say({ success: true, host: GROUP_HOST.host, counts: 'ready', at, people: mode === 'crowd' ? 6410 : 1268, groups })
}

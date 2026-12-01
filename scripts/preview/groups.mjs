// The harness's fake Atmosphere Groups (--groups, which implies --spaces):
// two groups on a fake group host (groups.test), their spaces put into the
// --spaces store, and /groups/* answered as backend/api/groups/[action].js
// would. docs/GROUPS.md has the real flows.
//
//   Saturday Long Run (longrun.groups.test)  you're an admin; asks to join
//     (approval); roles admin, Pace setter, member; Rowan and Imani confirmed,
//     Sam let in but not confirmed yet, Jo waiting to join; a tracker space
//     with "Long runs this month" (Rowan's), you, Rowan and Imani in it.
//   Riverside Walkers (walkers.groups.test)  open to join; its invite waits
//     in your inbox.
//
// --group-session starts you signed in as Saturday Long Run; without it,
// Sign in as the group "round-trips" at once (the fake host approves).

import { C, NS, SPACE_MEMBERS, at, dateKey, dayOf, deterministicEntryRkey, tidAt } from './fixture.mjs'

export const GROUP_HOST = { url: 'https://groups.test', host: 'groups.test', did: 'did:web:groups.test', domains: ['.groups.test'] }
export const LONGRUN = { did: 'did:plc:preview7group7longrun', handle: 'longrun.groups.test', name: 'Saturday Long Run' }
export const WALKERS = { did: 'did:plc:preview7group7walkers', handle: 'walkers.groups.test', name: 'Riverside Walkers' }
// Two more people: one let in but not confirmed, one waiting to join.
export const GROUP_PEOPLE = [
  { did: 'did:plc:preview7member7sam', handle: 'sam.tracker.test', displayName: 'Sam' },
  { did: 'did:plc:preview7member7jo', handle: 'jo.tracker.test', displayName: 'Jo' },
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
}
const TRACKER_SPACE = `${NS}.group`
const space = (did, type, skey = 'self') => `at:space/${did}/${type}/${skey}`

/** Put both groups into a --spaces fixture (its `repos` and `spaces`), as they'd stand. */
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

  // What com.atproto.space.listSpaces answers: the spaces you hold a repo in
  // (your confirmation, your records in the tracker space) or are the authority of.
  sf.spaces.push(
    { uri: members, type: ATGRP.members, skey: 'self' },
    { uri: tracker, type: TRACKER_SPACE, skey: trackerSkey },
    { uri: inbox, type: ATGRP.inbox, skey: 'self' },
  )
  return { trackerSpace: tracker, challengeUri }
}

const json = (body, status = 200) => ({ status, contentType: 'application/json', headers: { 'cache-control': 'no-store' }, body: JSON.stringify(body) })
const ok = (data) => json({ success: true, data })
const err = (status, error, code) => json({ success: false, error, code }, status)
// A 2x2 PNG in the brick label's red, for a group's picture.
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGO4ZsoIQUwMDDAWAwMDAA8qAa0HvVXqAAAAAElFTkSuQmCC', 'base64')

/**
 * The fake group host's state and its /groups/* answers. `spaces` is the
 * --spaces store (makeSpaceRepo); writes as a group land there.
 */
export function makeGroupHost({ spaces, me, signedIn = false, now = new Date() }) {
  const groups = {
    [LONGRUN.did]: { ...LONGRUN, policy: 'approval', signedIn: !!signedIn, requests: [{ member: GROUP_PEOPLE[1].did, message: 'Training for my first half marathon.', createdAt: new Date(now.getTime() - 26 * 3600e3).toISOString() }] },
    [WALKERS.did]: { ...WALKERS, policy: 'open', signedIn: false, requests: [] },
  }
  const byHandle = Object.fromEntries(Object.values(groups).map((g) => [g.handle, g.did]))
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
      const m = /^at:space\/([^/]+)\/org\.atgrp\.members\/self$/.exec(String(sp || ''))
      if (!m || !groups[m[1]]) return false
      return spaces.list(sp, m[1], ATGRP.membership).every((r) => r.rkey !== me)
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
          return { status: 200, contentType: 'image/png', headers: { 'cache-control': 'no-store' }, body: PNG }
        default:
          return err(404, 'Not found')
      }
    },
  }
}

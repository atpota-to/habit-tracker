// Groups we host (D-70): how many people are in each group on the group host
// we run, for a moderator or an admin. Every step of it, each as it runs:
//
//   the count      group-host/census.sql over the host's own tables
//                  (scripts/fixtures/group-host/, from the release pinned)
//   the gate       group-host/gate.cjs answering it to whoever holds the key
//   the server     backend/lib/group-census.js and api/admin/groups.js, over fakes
//   the page       src/utils/hostedGroups.js, and who is shown its row
//
// What it is there to hold: nothing at any step says who is in a group, who
// runs it or what is in it, and a count that didn't come is never a zero.
//
//   node scripts/check-group-census.mjs      (Node 22.5 or later, for node:sqlite)

import { createRequire } from 'node:module'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { HOSTED_EMPTY, HOSTED_NOTE, countedWords, hostedFigures, hostedRow, hostedRowShown, readHosted, sortHosted, startedLately, uncountedWords } from '../src/utils/hostedGroups.js'
import { clockTime } from '../src/utils/timeOfDay.js'
import { dateInWords } from '../src/utils/format.js'
import { HOSTED_MODES, hostedGroupsAnswer } from './preview/groups.mjs'

process.removeAllListeners('warning') // node:sqlite says it is experimental
process.on('warning', () => {})
const { DatabaseSync } = await import('node:sqlite')

const require = createRequire(import.meta.url)
// The backend says how it is set up as it loads.
const said = { log: console.log, warn: console.warn }
console.log = console.warn = () => {}
const { createGate } = require('../group-host/gate.cjs')
const { isOurHost, cleanCount, hostedGroups, KEY_LEAST } = require('../backend/lib/group-census.js')
const { handleHostedGroups } = require('../backend/api/admin/groups.js')
Object.assign(console, said)
const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8')
/** A file with its comments gone, so what it says about itself isn't read as what it does. */
const code = (path) => read(path).replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/.*$/gm, '').replace(/\s\/\/ .*$/gm, '')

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

// ---- the count ----

const env = read('group-host/env.example')
const VERSION = /^GROUP_HOST_VERSION=(\S+)$/m.exec(env)?.[1]
const schemaOf = (v) => read(`scripts/fixtures/group-host/schema-${v}.sql`)
const SQL = read('group-host/census.sql')

/** A host's database, with what `fill` puts in it. */
function host(fill = () => {}) {
  const db = new DatabaseSync(':memory:')
  db.exec(schemaOf(VERSION))
  const add = (table, row) => {
    const cols = Object.keys(row)
    db.prepare(`INSERT INTO ${table} (${cols.join(', ')}) VALUES (${cols.map(() => '?').join(', ')})`).run(...Object.values(row))
  }
  const key = Buffer.from('k')
  const made = {
    db,
    add,
    group: (did, handle, day, { open } = {}) => {
      add('account', { did, handle, signing_key: key, kem_key: key, created_at: Date.parse(`${day}T13:45:00Z`) / 1000 })
      if (open !== undefined) add('space', { uri: `at:space/${did}/org.atgrp.meta/self`, authority: did, public_read: open ? 1 : 0, created_at: 1 })
    },
    record: (did, path, { space = `at:space/${did}/org.atgrp.members/self`, repo = did, value = '{}' } = {}) => add('space_record', { did: repo, space, path, cid: 'c', value: Buffer.from(value), rev: 'r' }),
    count: () => JSON.parse(Object.values(db.prepare(SQL).get())[0]),
  }
  fill(made)
  return made
}

const A = 'did:plc:aaaa'
const B = 'did:plc:bbbb'
const SECRETS = ['did:plc:member1', 'did:plc:member2', 'did:plc:member3', 'did:plc:asker', 'did:plc:steward', 'Quiet grief circle', 'pace-setter', 'the signing key']
const full = () =>
  host((h) => {
    h.group(A, 'longrun.ethogram.app', '2027-01-01', { open: true })
    h.group(B, 'quiet.ethogram.app', '2026-12-31', { open: false })
    h.record(A, 'org.atgrp.membership/did:plc:member1', { value: '{"roles":["pace-setter"]}' })
    h.record(A, 'org.atgrp.membership/did:plc:member2')
    h.record(B, 'org.atgrp.membership/did:plc:member2')
    h.record(B, 'org.atgrp.membership/did:plc:member3')
    h.record(B, 'org.atgrp.membership/did:plc:steward')
    // None of these is a member, each beside where one is looked for.
    h.record(A, 'org.atgrp.role/pace-setter')
    h.record(A, 'org.atgrp.space/did:plc:asker')
    h.record(A, 'org.atgrp.membershipRequest/did:plc:asker')
    h.record(A, 'org.atgrp.confirmation/self', { repo: 'did:plc:member1' })
    h.record(B, 'org.atgrp.about/self', { space: `at:space/${B}/org.atgrp.meta/self`, value: '{"displayName":"Quiet grief circle"}' })
    h.record(B, 'org.atgrp.membership/did:plc:asker', { space: `at:space/${B}/org.atgrp.other/self` })
  })

await check('the tables it reads are the release the host is pinned to', () => {
  ok(VERSION, 'no GROUP_HOST_VERSION in env.example')
  ok(schemaOf(VERSION).includes(`group-host ${VERSION} `), 'the fixture says another release')
  const tables = new Set([...SQL.matchAll(/(?:FROM|JOIN)\s+([a-z_]+)\s/g)].map((m) => m[1]))
  for (const t of tables) ok(schemaOf(VERSION).includes(`CREATE TABLE ${t} (`), `${t} isn't in the fixture`)
})

await check('each group, how many are in it, and everyone once', () => {
  const out = full().count()
  eq(out.v, 1)
  ok(Math.abs(out.at - Date.now()) < 5000, 'made now, in milliseconds')
  eq(out.people, 4, 'four people in five places')
  eq(out.groups, [
    { did: A, address: 'longrun.ethogram.app', since: '2027-01-01', members: 2, state: 'on', public: true },
    { did: B, address: 'quiet.ethogram.app', since: '2026-12-31', members: 3, state: 'on', public: false },
  ])
})

await check('it holds nobody, and nothing of theirs', () => {
  const text = JSON.stringify(full().count())
  for (const s of SECRETS) ok(!text.includes(s), `it says ${s}`)
  eq(Object.keys(full().count()).sort(), ['at', 'groups', 'people', 'v'])
  for (const g of full().count().groups) eq(Object.keys(g).sort(), ['address', 'did', 'members', 'public', 'since', 'state'])
})

await check('a group switched off, taken down or still on its way', () => {
  const day = '2027-01-01'
  const h = host((x) => {
    for (const k of ['on', 'off', 'down', 'both', 'coming', 'importing']) x.group(`did:plc:${k}`, `${k}.ethogram.app`, day)
    x.add('deactivation', { did: 'did:plc:off', at: 1, by: 'x', stewards: '[]' })
    x.add('host_takedown', { did: 'did:plc:down', at: 1, by: 'x' })
    x.add('deactivation', { did: 'did:plc:both', at: 1, by: 'x', stewards: '[]' })
    x.add('host_takedown', { did: 'did:plc:both', at: 1, by: 'x' })
    const fill = (table, did) => {
      const cols = x.db.prepare(`PRAGMA table_info(${table})`).all().filter((c) => c.notnull || c.pk)
      x.add(table, Object.fromEntries(cols.map((c) => [c.name, c.name === 'did' ? did : /INT/.test(c.type) ? 1 : 'x'])))
    }
    fill('group_receive', 'did:plc:coming')
    fill('account_import', 'did:plc:importing')
  })
  eq(Object.fromEntries(h.count().groups.map((g) => [g.did.slice(8), g.state])), { both: 'down', coming: 'arriving', down: 'down', importing: 'arriving', off: 'off', on: 'on' })
})

await check('a host with no groups counts none', () => {
  const out = host().count()
  eq([out.people, out.groups], [0, []])
})

// ---- the gate ----

const KEY = 'k'.repeat(KEY_LEAST)
const dir = mkdtempSync(join(tmpdir(), 'census-'))
const file = join(dir, 'census.json')
const gates = []
async function gate(census) {
  const server = createGate({ host: 'http://127.0.0.1:1', patience: 1, census })
  await new Promise((done) => server.listen(0, '127.0.0.1', done))
  gates.push(server)
  const at = `http://127.0.0.1:${server.address().port}`
  return async (key, init = {}) => {
    const res = await fetch(`${at}/gate/census`, { ...init, headers: key ? { authorization: key } : {} })
    return { status: res.status, body: await res.json().catch(() => null), cache: res.headers.get('cache-control') }
  }
}

await check('the gate gives the count to whoever holds the key, and nobody else', async () => {
  const counted = full().count()
  writeFileSync(file, JSON.stringify(counted))
  const ask = await gate({ key: KEY, file })
  eq(await ask(`Bearer ${KEY}`), { status: 200, body: counted, cache: 'no-store' })
  for (const k of [null, 'Bearer ', `Bearer ${KEY}x`, `Bearer ${KEY.slice(1)}`, KEY, `Basic ${KEY}`]) {
    const got = await ask(k)
    eq(got.status, 401, `with ${k}`)
    ok(!JSON.stringify(got.body).includes('did:'), 'and says nothing of them')
  }
  eq((await ask(`Bearer ${KEY}`, { method: 'POST' })).status, 405)
})

await check('with no key, or one too short, there is nothing to ask', async () => {
  for (const key of ['', undefined, 'short', 'k'.repeat(KEY_LEAST - 1)]) eq((await (await gate({ key, file }))(`Bearer ${key}`)).status, 404, String(key))
})

await check('a count not made yet, or half a file, is no count', async () => {
  const ask = await gate({ key: KEY, file: join(dir, 'none.json') })
  eq((await ask(`Bearer ${KEY}`)).status, 503)
  writeFileSync(join(dir, 'half.json'), '{"v":1,"at":17')
  eq((await (await gate({ key: KEY, file: join(dir, 'half.json') }))(`Bearer ${KEY}`)).status, 503)
})

// ---- the server ----

const HOST = 'https://groups.ethogram.app'
const json = (body, status = 200) => ({ ok: status < 400, status, json: async () => body })
/** The host over a fake network: `count`, and the public list of `repos`. Says what was asked. */
function network({ count = null, repos = [], handles = {}, page = 500 } = {}) {
  const asked = []
  return {
    asked,
    fetchOf: async (url, init) => {
      const u = new URL(url)
      asked.push({ path: u.pathname, auth: init.headers.Authorization || null, redirect: init.redirect })
      if (u.pathname === '/gate/census') {
        if (count instanceof Error) throw count
        return typeof count === 'number' ? json({ error: 'x' }, count) : json(count)
      }
      if (u.pathname.endsWith('sync.listRepos')) {
        if (repos instanceof Error) throw repos
        const from = Number(u.searchParams.get('cursor') || 0)
        return json({ repos: repos.slice(from, from + page), ...(from + page < repos.length ? { cursor: String(from + page) } : {}) })
      }
      const handle = handles[u.searchParams.get('repo')]
      return handle ? json({ handle }) : json({ error: 'RepoDeactivated' }, 400)
    },
  }
}
const quiet = () => {}

await check('the count is asked with the key and passed on as it is', async () => {
  const counted = full().count()
  const net = network({ count: counted })
  const out = await hostedGroups({ groupHostUrl: HOST, key: KEY, fetchOf: net.fetchOf, log: quiet })
  eq(out, { host: 'groups.ethogram.app', counts: 'ready', at: counted.at, people: 4, groups: counted.groups })
  eq(net.asked, [{ path: '/gate/census', auth: `Bearer ${KEY}`, redirect: 'error' }], 'once, and nothing else')
})

await check('whatever else an answer holds goes no further', () => {
  const out = cleanCount({ v: 1, at: 5, people: 1, members: ['did:plc:member1'], groups: [{ did: A, address: 'A.ethogram.app', since: '2027-01-01', members: 1, state: 'on', public: 1, name: 'Quiet grief circle', admins: ['did:plc:member1'], usedAt: 9 }, { did: 'not one', members: 4 }, null] })
  eq(out, { at: 5, people: 1, groups: [{ did: A, address: 'a.ethogram.app', since: '2027-01-01', members: 1, state: 'on', public: false }] })
  for (const bad of [null, {}, [], { v: 2, at: 1, groups: [] }, { v: 1, at: 'x', groups: [] }, { v: 1, at: 1 }, { success: true }]) eq(cleanCount(bad), null, JSON.stringify(bad))
  const odd = cleanCount({ v: 1, at: 5, people: -1, groups: [{ did: A, address: '<b>', since: 'yesterday', members: 1.5, state: 'odd' }] })
  eq(odd, { at: 5, people: null, groups: [{ did: A, address: null, since: null, members: null, state: 'on', public: false }] }, 'a figure that isn’t one is none, never a zero')
})

await check('with no count, which groups there are is still said, and no figure', async () => {
  const repos = [{ did: A, active: true }, { did: B, active: false, status: 'deactivated' }, { did: 'did:plc:cccc', active: false, status: 'takendown' }, { did: 'did:web:x.test' }, { did: 7 }]
  const handles = { [A]: 'longrun.ethogram.app', 'did:web:x.test': 'x.ethogram.app' }
  const groups = [
    { did: A, address: 'longrun.ethogram.app', since: null, members: null, state: 'on', public: null },
    { did: B, address: null, since: null, members: null, state: 'off', public: null },
    { did: 'did:plc:cccc', address: null, since: null, members: null, state: 'down', public: null },
    { did: 'did:web:x.test', address: 'x.ethogram.app', since: null, members: null, state: 'on', public: null },
  ]
  const none = network({ repos, handles, page: 2 })
  eq(await hostedGroups({ groupHostUrl: HOST, key: '', fetchOf: none.fetchOf, log: quiet }), { host: 'groups.ethogram.app', counts: 'unset', at: null, people: null, groups })
  ok(none.asked.every((a) => a.auth === null) && !none.asked.some((a) => a.path === '/gate/census'), 'no key, so nothing is asked with one')
  const said = []
  for (const count of [401, 404, 503, new Error('reset'), { v: 9 }]) {
    const net = network({ count, repos, handles })
    const out = await hostedGroups({ groupHostUrl: HOST, key: KEY, fetchOf: net.fetchOf, log: (l) => said.push(l) })
    eq([out.counts, out.at, out.people, out.groups], ['failed', null, null, groups], String(count))
    ok(net.asked.slice(1).every((a) => a.auth === null), 'the key goes with the count alone')
  }
  ok(said.length === 5 && !said.some((l) => l.includes('did:') || l.includes(KEY)), 'the log names no group and never the key')
  eq((await hostedGroups({ groupHostUrl: HOST, key: 'short', fetchOf: network({ repos, handles }).fetchOf, log: quiet })).counts, 'failed', 'a key too short is never sent')
})

await check('neither to be had is a failure, never no groups', async () => {
  for (const key of ['', KEY]) {
    let threw = false
    await hostedGroups({ groupHostUrl: HOST, key, fetchOf: network({ count: 503, repos: new Error('down') }).fetchOf, log: quiet }).catch(() => (threw = true))
    ok(threw, `with key ${!!key}`)
  }
})

await check('a list that never ends is left', async () => {
  let n = 0
  const fetchOf = async (url) => (url.includes('listRepos') ? (n++, json({ repos: [{ did: A, active: false }], cursor: 'same' })) : json({}, 400))
  eq((await hostedGroups({ groupHostUrl: HOST, key: '', fetchOf, log: quiet })).groups.length, 2)
  eq(n, 2)
})

await check('which host is ours', () => {
  const at = (groupHostUrl, key = '', frontendUrl = 'https://ethogram.app') => isOurHost({ groupHostUrl, frontendUrl, key })
  ok(at(HOST) && at(HOST, '', 'https://www.ethogram.app'), 'one under the app’s own name')
  ok(!at('https://canopy.site') && !at('https://ethogram.app.evil.test') && !at('https://notethogram.app') && !at(''), 'nobody else’s')
  ok(at('https://host.elsewhere.test', KEY), 'or one that gave us its key')
  ok(!at('', KEY) && !at('http://groups.localhost', '', 'http://localhost:3000'), 'never with no host, or a development one')
})

/** The endpoint, as `who` with a session, over fakes. */
async function endpoint({ method = 'GET', auth = 'Bearer t', session = { userDid: 'did:plc:me' }, moderator = false, admin = false, settings = { groupHostUrl: HOST, frontendUrl: 'https://ethogram.app', key: KEY }, groups = async () => ({ counts: 'ready', groups: [] }) } = {}) {
  const out = { headers: {}, asked: 0 }
  const res = { setHeader: (k, v) => (out.headers[k] = v), status: (s) => ((out.status = s), res), json: (b) => ((out.body = b), res), end: () => res }
  const was = console.error
  console.error = quiet
  await handleHostedGroups({ method, headers: { authorization: auth } }, res, { validateSession: async () => session, isModerator: () => moderator, isAdmin: async () => (admin instanceof Error ? Promise.reject(admin) : admin), settings: () => settings, hostedGroups: async (s) => (out.asked++, groups(s)) })
  console.error = was
  return out
}

await check('the server answers a moderator or an admin, and nobody else', async () => {
  for (const who of [{ moderator: true }, { admin: true }, { moderator: true, admin: true }]) {
    const out = await endpoint(who)
    eq([out.status, out.body, out.headers['Cache-Control']], [200, { success: true, counts: 'ready', groups: [] }, 'no-store'])
  }
  const refused = async (opts, status, error) => {
    const out = await endpoint(opts)
    eq([out.status, out.body.error, out.asked], [status, error, 0], JSON.stringify(opts))
  }
  await refused({}, 403, 'NOT_STAFF')
  await refused({ auth: undefined, moderator: true, session: { userDid: null } }, 401, 'FRONTEND_SESSION_INVALID')
  await refused({ session: { userDid: null }, moderator: true }, 401, 'FRONTEND_SESSION_INVALID')
  await refused({ session: { userDid: null, error: 'x' }, moderator: true }, 503, 'UNAVAILABLE')
  await refused({ admin: new Error('database') }, 503, 'UNAVAILABLE')
  await refused({ admin: true, settings: { groupHostUrl: 'https://canopy.site', frontendUrl: 'https://ethogram.app', key: '' } }, 404, 'NO_HOST')
  for (const method of ['POST', 'PUT', 'DELETE']) await refused({ method, admin: true }, 405, 'METHOD_NOT_ALLOWED')
  const down = await endpoint({ admin: true, groups: async () => Promise.reject(new Error('down')) })
  eq([down.status, down.body], [503, { success: false, error: 'UNAVAILABLE' }], 'a failed read says so')
})

await check('the session says it beside moderator, and asks nothing for it', () => {
  const src = code('backend/api/oauth/session.js')
  ok(/hostsGroups: isOurHost\(\{/.test(src) && /require\('\.\.\/\.\.\/lib\/group-census'\)/.test(src))
  ok(/hostsGroups: client\.capabilities\?\.hostsGroups === true/.test(code('src/hooks/useAuth.js')))
})

// ---- the page ----

const now = new Date(2027, 0, 20, 12, 0)
const g = (over = {}) => ({ did: A, address: 'longrun.ethogram.app', since: '2027-01-01', members: 12, state: 'on', public: true, ...over })
const answer = (groups, over = {}) => ({ success: true, counts: 'ready', at: now.getTime() - 5 * 60000, people: 30, groups, ...over })
const day = (k, year) => dateInWords(new Date(`${k}T12:00:00`), { year, month: 'short', day: 'numeric' })

await check('an answer is read, and anything else is no list', () => {
  for (const bad of [null, {}, { success: false, groups: [] }, { success: true }, { success: true, groups: 'x' }, 'x']) eq(readHosted(bad), null, JSON.stringify(bad))
  const v = readHosted(answer([g(), g({ did: B, public: false, members: -2, since: 'x', state: 'odd' }), { did: 5 }, null]))
  eq(v.groups, [
    { did: A, address: 'longrun.ethogram.app', since: '2027-01-01', members: 12, state: 'on', named: true },
    { did: B, address: 'longrun.ethogram.app', since: null, members: null, state: 'on', named: false },
  ])
  const un = readHosted(answer([g({ members: 4, public: null })], { counts: 'unset' }))
  eq([un.at, un.people, un.groups[0].members, un.groups[0].named], [null, null, null, true], 'no figure where nothing was counted')
  eq(readHosted(answer([], { counts: 'odd' })).counts, 'failed')
})

await check('a row: the name where there is one to read, else the address', () => {
  const [open] = readHosted(answer([g()])).groups
  eq(hostedRow(open, 'Saturday Long Run', now), { title: 'Saturday Long Run', subtitle: `@longrun.ethogram.app · Here since ${day('2027-01-01')}`, value: '12 members', opens: true })
  eq(hostedRow(open, '', now), { title: '@longrun.ethogram.app', subtitle: `Here since ${day('2027-01-01')}`, value: '12 members', opens: true })
  const row = (over, name) => hostedRow(readHosted(answer([g(over)])).groups[0], name, now)
  eq(row({ members: 1 }).value, '1 member')
  eq(row({ members: 0 }).value, '0 members')
  eq(row({ members: null }).value, '', 'an unknown figure is left out')
  eq(row({ since: '2026-12-31' }).subtitle, `Here since ${day('2026-12-31', 'numeric')}`, 'another year is said')
  eq([row({ state: 'off' }), row({ state: 'down' })].map((r) => [r.subtitle.split(' · ')[0], r.opens]), [['Switched off', false], ['Taken down', false]])
  eq(row({ state: 'arriving' }), { title: '@longrun.ethogram.app', subtitle: 'Moving here', value: '12 members', opens: false })
  eq(row({ address: null, state: 'off', since: null, members: null }), { title: 'Address not given', subtitle: `Switched off · ${A}`, value: '', opens: false })
})

await check('the order, and the figures over it', () => {
  const v = readHosted(answer([g({ address: 'b.x', members: 3, since: '2026-12-22' }), g({ did: B, address: 'a.x', members: 9, since: '2026-12-21' }), g({ did: 'did:plc:c', address: 'c.x', members: 3, since: '2027-01-19' }), g({ did: 'did:plc:d', address: null, members: null, since: null })]))
  const names = (o) => sortHosted(v.groups, o).map((x) => x.address)
  eq(names('newest'), ['c.x', 'b.x', 'a.x', null])
  eq(names('largest'), ['a.x', 'c.x', 'b.x', null])
  eq(v.groups.map((x) => x.address), ['b.x', 'a.x', 'c.x', null], 'what it was given is left alone')
  eq(startedLately(v.groups, new Date('2027-01-20T12:00:00Z')), 2, '30 days, today the last of them')
  eq(hostedFigures(v, now).map((f) => [f.label, f.value]), [['Groups', '4'], ['People in them', '30'], ['New in the last 30 days', '2']])
  eq(hostedFigures(readHosted(answer([g()], { counts: 'failed' })), now).map((f) => f.key), ['groups'], 'with no count, no figure of people')
  const many = readHosted(answer([g({ did: B, address: null }), g({ did: A, address: null }), g({ did: 'did:plc:z', address: 'z.x' })], { counts: 'unset' })).groups.map((x) => ({ ...x, since: null }))
  eq(sortHosted(many).map((x) => x.did), ['did:plc:z', A, B], 'one whose address isn’t known goes last')
})

await check('when it was counted, and when that has stopped', () => {
  const at = (minutes) => countedWords(readHosted(answer([g()], { at: now.getTime() - minutes * 60000 })), now)
  eq(at(4), `Counted at ${clockTime(new Date(2027, 0, 20, 11, 56))}.`)
  eq(at(59).startsWith('Counted at '), true)
  const stopped = ' The host counts every 15 minutes, so something there has stopped.'
  eq([at(60), at(150), at(60 * 24), at(60 * 72)], [`Counted 1 hour ago.${stopped}`, `Counted 2 hours ago.${stopped}`, `Counted 1 day ago.${stopped}`, `Counted 3 days ago.${stopped}`])
  eq(countedWords(readHosted(answer([g()], { counts: 'unset' })), now), '')
  ok(uncountedWords('unset') && uncountedWords('failed') && uncountedWords('unset') !== uncountedWords('failed') && uncountedWords('ready') === '')
  ok(/OnCalendar=\*:0\/15/.test(read('group-host/group-host-census.timer')), 'the 15 minutes are the timer’s')
})

await check('who has the row, and where it is', () => {
  eq([{ moderator: true, hosts: true }, { admin: true, hosts: true }, { hosts: true }, { moderator: true }, { admin: true, moderator: true }, {}, { admin: 'x', hosts: true }].map((o) => hostedRowShown(o)), [true, true, false, false, false, false, false])
  ok(/hostedRowShown\(\{ moderator: staff\.moderator, admin, hosts: hostsGroups \}\) && \{ id: 'hostedGroups', title: HOSTED_ROW, href: HOSTED_GROUPS_PATH \}/.test(code('src/screens/settings/Admin.jsx')), 'on Admin (D-71)')
  ok(/useYouBack\('admin'\)/.test(code('src/screens/settings/HostedGroups.jsx')), 'which its page goes back to')
  ok(/HOSTED_GROUPS_PATH = '\/settings\/groups'/.test(read('src/app/nav.js')) && /path: 'settings\/groups', element: page\(S\.HostedGroups\)/.test(read('src/app/routes.jsx')))
  for (const f of ['src/screens/settings/SettingsRows.jsx', 'src/screens/you/You.jsx', 'src/utils/palette.js', 'src/screens/groups/Groups.jsx']) ok(!/HOSTED|hostedGroups/.test(code(f)), `${f} doesn't offer it`)
})

await check('a name is asked only of a group that lets anyone read it, and nothing is kept or changed', () => {
  const page = code('src/screens/settings/HostedGroups.jsx')
  ok(/loadProfiles\(shown\.filter\(\(g\) => g\.named && g\.state === 'on'\)/.test(page), 'names are for the ones that are on and open')
  ok(!/roster|loadGroup\b|loadRoster|loadConfirmations|requests/.test(page), 'nothing of who is in one is read')
  for (const f of ['src/screens/settings/HostedGroups.jsx', 'src/hooks/useHostedGroups.js', 'src/services/hostedGroupsService.js', 'src/utils/hostedGroups.js']) ok(!/localStorage|sessionStorage|indexedDB|enqueue|console\.|method: 'POST'/.test(code(f)), f)
  ok((code('src/hooks/useHostedGroups.js').match(/mayWrite\(did\)/g) || []).length === 2, 'an account on its way out is asked about before and after')
  ok(!/supabase|getSupabaseClient|\.insert\(|\.upsert\(/.test(code('backend/lib/group-census.js')), 'and the server keeps none of it')
  ok(HOSTED_NOTE.includes('never says who is in a group'))
  for (const k of ['denied', 'elsewhere', 'none', 'failed']) ok(HOSTED_EMPTY[k].title && HOSTED_EMPTY[k].body, k)
})

// ---- what has to agree ----

await check('the settings name the same things everywhere', () => {
  ok(/^GROUP_HOST_CENSUS_KEY=$/m.test(env), 'the droplet’s, empty until it is made')
  const compose = read('group-host/docker-compose.override.yml')
  ok(/CENSUS_KEY: \$\{GROUP_HOST_CENSUS_KEY:-\}/.test(compose) && /\/var\/lib\/group-host-census:\/census:ro/.test(compose), 'the gate’s, read only')
  ok(/^CENSUS=\/var\/lib\/group-host-census$/m.test(read('group-host/common.sh')))
  ok(/process\.env\.GROUP_HOST_CENSUS_KEY/.test(code('backend/lib/config.js')) && /^GROUP_HOST_CENSUS_KEY=$/m.test(read('backend/env.example')), 'the backend’s')
  ok(/reverse_proxy \/gate\/census 127\.0\.0\.1:2602/.test(read('group-host/Caddyfile')), 'Caddy sends it to the gate')
  ok(read('group-host/gate.cjs').includes(`KEY_LEAST = ${KEY_LEAST}`) && read('group-host/setup.sh').includes(`-ge ${KEY_LEAST} `), 'a key is as long')
  ok(/sqlite3 -readonly /.test(read('group-host/census.sh')), 'the host’s database is only read')
})

await check('the privacy policy says what is counted and who sees it', () => {
  const legal = read('src/constants/legal.js')
  const line = legal.split('\n').find((l) => l.includes('**Groups we host:**')) || ''
  ok(/how many people are in it/.test(line) && /moderators and admins/.test(line) && /never says who is in a group/.test(line), 'on the line about the groups we host')
})

await check('the preview’s fake answers as the server does', () => {
  const keys = (o) => Object.keys(o).sort()
  const counted = cleanCount(full().count())
  const real = { success: true, host: '', counts: '', ...counted }
  for (const mode of HOSTED_MODES) {
    const res = hostedGroupsAnswer('/api/admin/groups', { mode, now })
    const body = JSON.parse(res.body)
    if (mode === 'denied' || mode === 'fail') {
      ok(res.status >= 400 && body.error)
      continue
    }
    eq(keys(body), keys(real), mode)
    for (const x of body.groups) eq(keys(x), keys(real.groups[0]), mode)
    ok(readHosted(body), mode)
  }
})

for (const s of gates) s.close()
rmSync(dir, { recursive: true, force: true })
console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

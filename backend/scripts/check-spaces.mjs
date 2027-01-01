// Checks the backend's side of atproto Spaces (lib/spaces.js) against the
// Spaces beta, with no network: a fake space host and fake writers' PDSes
// answer in place of lib/hosts.js's fetches, and every credentialed request they get is
// verified with @atproto/space's own verifier (the reference implementation),
// so a signature the real hosts would refuse fails here.
//
//   cd backend && npm install && node scripts/check-spaces.mjs
//
// @atproto/space is a devDependency for this script alone; the backend signs
// with Node's crypto and doesn't load it at runtime.

import { createRequire } from 'node:module'
import { isP256DidKey, verifyCredentialSig, parseSpaceToken } from '@atproto/space'

const require = createRequire(import.meta.url)
// Every host is asked through these two (check-hosts.mjs has them): here, by the fake below.
const hosts = require('../lib/hosts.js')
let answer = null
hosts.publicFetch = (input, init) => answer(input, init)
hosts.ownHostFetch = hosts.publicFetch
let directory = null
hosts.didDocument = (did, init) => directory(did, init)
globalThis.fetch = async (input) => { throw new Error(`a fetch that hosts.js doesn't guard: ${input}`) }
const spaces = require('../lib/spaces.js')
const blobs = require('../lib/space-blob.js')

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

// ---- addressing ----

await check('a space URI is at:space/, only at the two lengths, DIDs only', () => {
  const p = spaces.parseSpaceUri('at:space/did:plc:grp/app.ethogram.group/3kx/did:plc:a/app.ethogram.entry/3ky')
  eq([p.authority, p.type, p.skey, p.did, p.collection, p.rkey, p.spaceUri], ['did:plc:grp', 'app.ethogram.group', '3kx', 'did:plc:a', 'app.ethogram.entry', '3ky', 'at:space/did:plc:grp/app.ethogram.group/3kx'])
  eq(spaces.parseSpaceUri('at:space/did:plc:grp/org.atgrp.meta/self').rkey, null, 'a bare space')
  eq(spaces.parseSpaceUri('at://did:plc:grp/space/app.ethogram.group/3kx'), null, 'the alpha form is gone')
  eq(spaces.parseSpaceUri('at:space/did:plc:grp/org.atgrp.meta'), null, 'too short')
  eq(spaces.parseSpaceUri('at:space/alice.test/org.atgrp.meta/self'), null, 'a handle is no authority')
  eq(spaces.parseSpaceUri('at:space/did:plc:grp/org.atgrp.meta/self/did:plc:a/org.atgrp.confirmation'), null, 'a record needs all three')
})

await check('the space methods pass through raw, nothing else does', () => {
  for (const m of ['com.atproto.space.authorizeSpaceSync', 'com.atproto.space.createSpace', 'com.atproto.memberspace.putMembers']) ok(spaces.isSpaceNsid(m), m)
  for (const m of ['com.atproto.simplespace.createSpace', 'com.atproto.repo.putRecord', 'org.atgrp.requestJoin']) ok(!spaces.isSpaceNsid(m), m)
})

// ---- the credential key and its signature ----

await check('the credential key is a P-256 did:key (zDna…)', () => {
  const k = spaces.newCredentialKey()
  ok(k.did.startsWith('did:key:zDn'), k.did)
  ok(isP256DidKey(k.did), 'the reference reads it as P-256')
})

await check('signed headers verify with the reference verifier, for the audience they name', async () => {
  const key = spaces.newCredentialKey()
  const entry = { credential: 'header.payload.sig', key, headersByAudience: new Map() }
  const h = spaces.credentialHeaders(entry, 'did:plc:alice')
  eq(h.authorization, 'Atproto-Space-Credential header.payload.sig')
  eq(h['atproto-space-audience'], 'did:plc:alice')
  eq(h['signature-input'], 'sig=("authorization" "atproto-space-audience");tag="atproto-space-credential"')
  await verifyCredentialSig(h, key.did)
  // The same entry for another audience signs again; a swapped audience fails.
  const other = spaces.credentialHeaders(entry, 'did:plc:bob')
  await verifyCredentialSig(other, key.did)
  let refused = false
  await verifyCredentialSig({ ...h, 'atproto-space-audience': 'did:plc:bob' }, key.did).catch(() => (refused = true))
  ok(refused, 'a signature for alice does not present to bob')
  ok(spaces.credentialHeaders(entry, 'did:plc:alice') === h, 'headers for one audience are made once')
})

// ---- the whole read, against fake hosts ----

const AUTH = 'did:plc:grp'
const ALICE = 'did:plc:alice'
const BOB = 'did:plc:bob'
const CAROL = 'did:plc:carol'
const DAN = 'did:plc:dan'
const SPACE = `at:space/${AUTH}/app.ethogram.group/3kgrp`
const NS = 'app.ethogram'
spaces.__seedHost(AUTH, 'https://host.test')
spaces.__seedHost(ALICE, 'https://alice-pds.test')
spaces.__seedHost(BOB, 'https://bob-pds.test')
spaces.__seedHost(DAN, 'https://down.test')

const b64u = (o) => Buffer.from(JSON.stringify(o)).toString('base64url')
const fakeCredential = (kid) =>
  `${b64u({ typ: 'atproto-space-credential+jwt', alg: 'ES256', kid: '#atproto' })}.${b64u({ iss: AUTH, sub: SPACE, cnf: { kid }, iat: Math.floor(Date.now() / 1000), exp: Math.floor(Date.now() / 1000) + 600, jti: 'j1' })}.c2ln`

const seen = { authorize: [], audiences: [], calls: [], badSigs: 0 }
let boundKid = null
const repos = {
  [AUTH]: {
    [`${NS}.folder`]: [{ rkey: 'd1', value: { name: 'Crew' } }],
    'com.atproto.label.record': [
      { rkey: 'l1', value: { uri: `${SPACE}/${BOB}/${NS}.entry/e2`, val: '!takedown', cts: '2026-11-30T00:00:00Z' } },
      { rkey: 'l2', value: { uri: `${SPACE}/${ALICE}/${NS}.entry/e1`, val: '!takedown', cts: '2026-11-01T00:00:00Z', exp: '2026-11-02T00:00:00Z' } },
      { rkey: 'l3', value: { uri: `at:space/${AUTH}/app.ethogram.group/other/${ALICE}/${NS}.entry/e1`, val: '!takedown', cts: '2026-11-30T00:00:00Z' } },
    ],
  },
  [ALICE]: { [`${NS}.entry`]: [{ rkey: 'e1', value: { tracker: 't', value: 10 } }] },
  [BOB]: { [`${NS}.entry`]: [{ rkey: 'e2', value: { tracker: 't', value: 20 } }, { rkey: 'e3', value: { tracker: 't', value: 30 } }] },
}
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })

answer = async (input, init = {}) => {
  const url = new URL(String(input))
  const nsid = url.pathname.replace('/xrpc/', '')
  const headers = Object.fromEntries(Object.entries(init.headers || {}).map(([k, v]) => [k.toLowerCase(), v]))
  if (nsid === 'com.atproto.space.authorizeSpaceSync') {
    const body = JSON.parse(init.body)
    seen.authorize.push(body)
    if (url.origin !== 'https://host.test') return json({ error: 'InvalidRequest' }, 400)
    if (!isP256DidKey(body.credentialKey)) return json({ error: 'InvalidRequest', message: 'credentialKey' }, 400)
    if (body.space !== SPACE) return json({ error: 'SpaceNotFound' }, 404)
    if (!body.delegationToken) return json({ error: 'NotAuthorized' }, 401)
    boundKid = body.credentialKey
    return json({ credential: fakeCredential(body.credentialKey), spaceRev: '3kzz' })
  }
  // Every other request presents the credential: check it as a host would.
  const audience = headers['atproto-space-audience']
  try {
    await verifyCredentialSig(headers, boundKid)
    const token = headers.authorization.replace(/^Atproto-Space-Credential /i, '')
    const { payload } = parseSpaceToken('credential', token)
    if (payload.cnf.kid !== boundKid) throw new Error('cnf')
  } catch {
    seen.badSigs++
    return json({ error: 'BadSpaceSignature' }, 401)
  }
  seen.audiences.push(`${url.origin} ${audience}`)
  seen.calls.push(nsid)
  if (nsid === 'com.atproto.space.listWriters') {
    if (audience !== AUTH) return json({ error: 'BadSpaceAudience' }, 401)
    return json({
      repos: [
        { $type: 'com.atproto.space.defs#repoWrite', repo: ALICE, repoRev: '1', data: 'x', spaceRev: '1' },
        { $type: 'com.atproto.space.defs#repoWrite', repo: CAROL, repoRev: '1', data: 'x', spaceRev: '2' },
        { $type: 'com.atproto.space.defs#repoWrite', repo: BOB, repoRev: '1', data: 'x', spaceRev: '3' },
        { $type: 'com.atproto.space.defs#repoRemoved', repo: CAROL, spaceRev: '4' },
        { $type: 'com.atproto.space.defs#repoWrite', repo: DAN, repoRev: '1', data: 'x', spaceRev: '5' },
      ],
    })
  }
  if (nsid === 'com.atproto.space.listRecords') {
    const repo = url.searchParams.get('repo')
    if (audience !== repo) return json({ error: 'BadSpaceAudience' }, 401)
    if (slow && url.origin === 'https://down.test') return new Promise((_, no) => init.signal.addEventListener('abort', () => no(init.signal.reason)))
    if (url.origin === 'https://down.test') return json({ error: 'InternalServerError' }, 502)
    const rows = repos[repo]?.[url.searchParams.get('collection')]
    if (!rows) return json({ error: 'RepoNotFound' }, 404)
    return json({ records: rows.map((r) => ({ collection: url.searchParams.get('collection'), rkey: r.rkey, cid: `bafy${r.rkey}`, value: r.value })) })
  }
  if (nsid === 'com.atproto.space.getBlob') {
    if (audience !== url.searchParams.get('repo')) return json({ error: 'BadSpaceAudience' }, 401)
    return photo(url)
  }
  return json({ error: 'MethodNotImplemented' }, 501)
}

const CIDS = { jpeg: `bafk${'a'.repeat(30)}`, html: `bafk${'b'.repeat(30)}`, big: `bafk${'c'.repeat(30)}` }
function photo(url) {
  const cid = url.searchParams.get('cid')
  const is = (type, size) => new Response(Buffer.alloc(size, 7), { headers: { 'content-type': type } })
  if (cid === CIDS.jpeg) return is('image/jpeg', 12)
  if (cid === CIDS.html) return is('text/html; charset=utf-8', 12)
  if (cid === CIDS.big) return is('image/png', blobs.MAX_BLOB_BYTES + 1)
  return json({ error: 'BlobNotFound', message: 'no such blob' }, 400)
}

let slow = false
let tokens = 0
const session = {
  fetchHandler: async (path) => {
    ok(path.startsWith('/xrpc/com.atproto.space.getDelegationToken?space='), path)
    tokens++
    return json({ token: `delegation-${tokens}` })
  },
}

const first = await spaces.readSpace(session, 'did:plc:reader', SPACE, [`${NS}.entry`, `${NS}.folder`])
const second = await spaces.readSpace(session, 'did:plc:reader', SPACE, [`${NS}.entry`])

await check('one credential, from authorizeSpaceSync, with the delegation token and a did:key in the body', () => {
  eq(seen.authorize.length, 1, 'reused for the second read')
  eq(Object.keys(seen.authorize[0]).sort(), ['credentialKey', 'delegationToken', 'space'])
  eq(seen.authorize[0].delegationToken, 'delegation-1')
  eq(tokens, 1)
})

await check('every credentialed request verified: the authority for listWriters, each writer for its repo', () => {
  eq(seen.badSigs, 0)
  ok(seen.audiences.includes(`https://host.test ${AUTH}`), 'listWriters at the space host, to the authority')
  ok(seen.audiences.includes(`https://alice-pds.test ${ALICE}`), 'alice at her PDS')
  ok(seen.audiences.includes(`https://bob-pds.test ${BOB}`), 'bob at his')
})

await check('the writer set: removed writers out, the authority in and first', () => {
  eq(first.members, [AUTH, ALICE, BOB, DAN])
})

await check('records from every writer, the authority included; an empty repo is no failure', () => {
  const uris = first.records.map((r) => r.uri).sort()
  ok(uris.includes(`${SPACE}/${AUTH}/${NS}.folder/d1`), 'the descriptor in the authority repo')
  ok(uris.includes(`${SPACE}/${ALICE}/${NS}.entry/e1`), 'alice')
  ok(uris.includes(`${SPACE}/${BOB}/${NS}.entry/e3`), 'bob')
  ok(!first.failures.some((f) => f.did === AUTH || f.did === ALICE || f.did === BOB), JSON.stringify(first.failures))
})

await check('a writer whose host failed: partial, and named', () => {
  eq(first.partial, true)
  ok(first.failures.some((f) => f.did === DAN), JSON.stringify(first.failures))
})

await check('the authority’s live !takedown hides the record; a lapsed one or one in another space does not', () => {
  const uris = first.records.map((r) => r.uri)
  ok(!uris.includes(`${SPACE}/${BOB}/${NS}.entry/e2`), 'taken down')
  ok(uris.includes(`${SPACE}/${ALICE}/${NS}.entry/e1`), 'expired label and another space label ignored')
  eq(second.records.filter((r) => r.did === BOB).map((r) => r.rkey), ['e3'])
})

await check('dids skips the writer set and reads just those repos', async () => {
  const writersCalls = () => seen.calls.filter((c) => c === 'com.atproto.space.listWriters').length
  const before = writersCalls()
  const out = await spaces.readSpace(session, 'did:plc:reader', SPACE, [`${NS}.folder`], { dids: [AUTH] })
  eq(out.members, [AUTH])
  eq(out.records.map((r) => r.rkey), ['d1'])
  eq(writersCalls(), before, 'no listWriters')
})

await check('a host that never answers costs that one writer, and only the time given', async () => {
  slow = true
  const at = Date.now()
  const awake = setInterval(() => {}, 1000) // AbortSignal.timeout keeps no process up
  const out = await spaces.readSpace(session, 'did:plc:reader', SPACE, [`${NS}.entry`], { until: Date.now() + 400 })
  clearInterval(awake)
  slow = false
  ok(Date.now() - at < 3000, 'in time')
  eq(out.partial, true)
  eq(out.failures.map((f) => f.did), [DAN])
  ok(out.records.some((r) => r.did === ALICE), 'the others are read')
})

await check('a photo on an entry in a space: your own through your session, a member’s with the credential; images only, no bigger than the most', async () => {
  const asked = []
  const own = { fetchHandler: async (path, init) => (path.includes('getBlob') ? (asked.push(path), photo(new URL(path, 'https://own.test'))) : session.fetchHandler(path, init)) }
  const read = (repo, cid, space = SPACE) => blobs.readSpaceImage(own, 'did:plc:reader', { space, repo, cid })
  const no = async (p) => p.then(() => 'read', (e) => e.status)
  const calls = () => seen.calls.filter((c) => c === 'com.atproto.space.getBlob').length
  const mine = await read('did:plc:reader', CIDS.jpeg)
  eq([mine.type, mine.bytes.length, asked.length, calls()], ['image/jpeg', 12, 1, 0], 'yours: your own host, no credential')
  const theirs = await read(ALICE, CIDS.jpeg)
  eq([theirs.type, asked.length, calls(), seen.badSigs], ['image/jpeg', 1, 1, 0], 'theirs: their host, signed')
  for (const repo of ['did:plc:reader', ALICE]) eq([await no(read(repo, CIDS.html)), await no(read(repo, CIDS.big)), await no(read(repo, `bafk${'d'.repeat(30)}`))], [415, 413, 400], repo)
  eq([await no(read('alice.test', CIDS.jpeg)), await no(read(ALICE, '../x')), await no(read(ALICE, CIDS.jpeg, 'at://did:plc:a/b/c'))], [400, 400, 400], 'nothing is asked for what isn’t one')
  eq([asked.length, calls()], [4, 4], 'and nothing was')
})

// ---- a large space: many at once, few at one host ----

/** An answer that never comes: what asked is ended by its own limit. */
const silence = (signal) =>
  new Promise((_, no) => (signal.aborted ? no(signal.reason) : signal.addEventListener('abort', () => no(signal.reason))))

// `hostsOf` is { origin: how many writers are on it }. What is asked is kept as
// it comes: how many at once, and at which host. `host(origin, url, n)` may
// answer its nth request instead.
async function large(hostsOf, { collections = [`${NS}.entry`], until = Date.now() + 20000, host = () => null, lookup = () => null, did: named = () => null, dids, rows = () => 1 } = {}) {
  const writers = []
  const homes = new Map([[AUTH, 'https://host.test']])
  const counts = Object.entries(hostsOf)
  for (let i = 0; counts.some(([, n]) => i < n); i++) {
    for (const [origin, n] of counts) {
      if (i >= n) continue
      const did = named(origin) || `did:plc:${new URL(origin).hostname.split('.')[0]}${i}`
      writers.push(did)
      homes.set(did, origin)
    }
  }
  const w = { writers, lookups: [], asked: [], out: {}, most: {}, limits: new Set() }
  const during = async (at, work) => {
    for (const k of [at, at === 'directory' ? null : 'all'].filter(Boolean)) {
      w.out[k] = (w.out[k] || 0) + 1
      w.most[k] = Math.max(w.most[k] || 0, w.out[k])
    }
    try {
      return await work()
    } finally {
      for (const k of [at, at === 'directory' ? null : 'all'].filter(Boolean)) w.out[k]--
    }
  }
  const wait = (ms) => new Promise((r) => setTimeout(r, ms))
  directory = (did, { signal } = {}) => {
    w.lookups.push(did)
    return during(did.startsWith('did:web:') ? did : 'directory', async () => {
      await wait(2)
      return (await lookup(did, signal)) || { id: did, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: homes.get(did) }] }
    })
  }
  const small = answer
  const times = {}
  answer = (input, init = {}) => {
    const url = new URL(String(input))
    if (url.pathname.endsWith('.authorizeSpaceSync')) return small(input, init)
    if (url.pathname.endsWith('.listWriters')) return json({ repos: writers.map((repo) => ({ repo })) })
    const [repo, collection, limit, from] = ['repo', 'collection', 'limit', 'cursor'].map((k) => url.searchParams.get(k))
    w.asked.push({ at: url.origin, repo, collection, when: Date.now() })
    w.limits.add(Number(limit))
    times[url.origin] = (times[url.origin] || 0) + 1
    return during(url.origin, async () => {
      const instead = host(url.origin, url, times[url.origin])
      if (instead === 'silence') return silence(init.signal)
      await wait(4)
      if (instead) return instead
      const all = Array.from({ length: collection === LABEL ? 0 : rows(repo) }, (_, i) => ({ collection, rkey: `${i}`, cid: 'c', value: {} }))
      const next = Number(from || 0) + Number(limit)
      return json({ records: all.slice(Number(from || 0), next), ...(next < all.length ? { cursor: String(next) } : {}) })
    })
  }
  const awake = setInterval(() => {}, 1000)
  try {
    w.at = Date.now()
    w.read = await spaces.readSpace(session, 'did:plc:reader', SPACE, collections, { until, dids })
    w.took = Date.now() - w.at
  } finally {
    clearInterval(awake)
    answer = small
  }
  w.unread = [...new Set(w.read.failures.map((f) => f.did))]
  w.on = (origin) => writers.filter((d) => homes.get(d) === origin)
  return w
}
const LABEL = 'com.atproto.label.record'
const tooOften = (headers = {}) => new Response(JSON.stringify({ error: 'RateLimitExceeded', message: 'Rate Limit Exceeded' }), { status: 429, headers: { 'content-type': 'application/json', ...headers } })
const [BIG, MID, LOW] = ['https://big.test', 'https://mid.test', 'https://low.test']

await check('a large space: many requests at once and at most six at one host, each DID looked up once and kept', async () => {
  const collections = [`${NS}.challengeParticipant`, `${NS}.entry`]
  const many = Object.fromEntries(Array.from({ length: 8 }, (_, i) => [`https://many${i}.test`, 12]))
  const w = await large({ [BIG]: 60, ...many }, { collections })
  eq([w.read.partial, w.read.records.length, w.lookups.length], [false, (60 + 96 + 1) * 2, 60 + 96])
  eq([new Set(w.lookups).size, w.most.directory], [156, 6], 'the directory is a host too')
  ok(Object.entries(w.most).every(([at, n]) => at === 'all' || n <= 6), JSON.stringify(w.most))
  ok(w.most.all > 20 && w.most.all <= 28, `${w.most.all} in all`)
  eq(w.read.records.slice(2, 6).map((r) => [r.did, r.collection]), ['big0', 'many00'].flatMap((d) => collections.map((c) => [`did:plc:${d}`, c])), 'in the writers’ order, whoever answered first')
  eq((await large({ [BIG]: 60, ...many }, { collections })).lookups.length, 0)
})

await check('a DID that couldn’t be looked up is unread for each collection, and looked up again the next time', async () => {
  const collections = [`${NS}.challengeParticipant`, `${NS}.entry`]
  const gone = (did) => (did === 'did:plc:mid3' ? Promise.reject(new Error('The DID directory answered 503')) : null)
  const w = await large({ [MID]: 5 }, { collections, lookup: gone })
  eq([w.read.partial, w.read.failures], [true, collections.map((collection) => ({ did: 'did:plc:mid3', collection, error: 'The DID directory answered 503' }))])
  const again = await large({ [MID]: 5 }, { collections })
  eq([again.lookups, again.read.partial], [['did:plc:mid3'], false])
})

await check('pages of a thousand, and of a hundred at a host that gives no more; the labels are asked for first', async () => {
  const w = await large({ [LOW]: 2 }, { rows: (did) => (did === 'did:plc:low0' ? 2300 : 1) })
  eq([[...w.limits], w.asked.filter((a) => a.repo === 'did:plc:low0').length], [[1000], 3])
  eq(w.read.records.filter((r) => r.did === 'did:plc:low0').length, 2300)
  eq([w.asked[0].repo, w.asked[0].collection], [AUTH, LABEL])
  const refusing = (at, url) => (at === LOW && Number(url.searchParams.get('limit')) > 100 ? json({ error: 'InvalidRequest', message: 'limit can not be greater than 100' }, 400) : null)
  const old = await large({ [LOW]: 2 }, { rows: () => 250, host: refusing })
  eq([old.read.partial, old.read.records.length], [false, 3 * 250])
})

await check('a host that isn’t answering: its own writers unread, every other read, and no more sent to it', async () => {
  const w = await large({ [BIG]: 40, [MID]: 20, [LOW]: 20 }, { until: Date.now() + 1500, host: (at) => (at === BIG ? 'silence' : null) })
  eq([w.read.partial, w.unread, w.read.records.length], [true, w.on(BIG), 41])
  ok(w.asked.filter((a) => a.at === BIG).length <= 6, 'six, not forty')
  ok(w.took < 2500, `${w.took} ms`)
})

await check('…but one that answers for some and leaves others waiting costs those alone', async () => {
  const { timeout } = AbortSignal
  AbortSignal.timeout = (ms) => timeout.call(AbortSignal, Math.round(ms / 6)) // 8 s is 1.3
  try {
    const stuck = (url) => Number(url.searchParams.get('repo').slice('did:plc:big'.length)) % 5 === 1
    const w = await large({ [BIG]: 40, [MID]: 20 }, { host: (at, url) => (at === BIG && stuck(url) ? 'silence' : null) })
    eq([w.read.partial, w.unread], [true, [1, 6, 11, 16, 21, 26, 31, 36].map((n) => `did:plc:big${n}`)])
    // And one that stops for good after a few is asked once more, not for each.
    const dead = await large({ [BIG]: 40, [MID]: 20 }, { host: (at, _, n) => (at === BIG && n > 10 ? 'silence' : null) })
    eq([dead.read.records.length, dead.unread.length], [31, 30])
    ok(dead.asked.filter((a) => a.at === BIG).length <= 10 + 2 * 6, `asked ${dead.asked.filter((a) => a.at === BIG).length} times`)
  } finally {
    AbortSignal.timeout = timeout
  }
})

await check('…nor do writers whose DIDs are at domains that don’t answer hold up those who were found', async () => {
  const silent = Object.fromEntries(Array.from({ length: 120 }, (_, i) => [`https://w${i}.test`, 1]))
  const w = await large({ ...silent, [BIG]: 20, [MID]: 20 }, { until: Date.now() + 1500, did: (origin) => (silent[origin] ? `did:web:${new URL(origin).hostname}` : null), lookup: (did, signal) => (did.startsWith('did:web:') ? silence(signal) : null) })
  eq([w.read.partial, w.read.records.length, w.unread.length], [true, 41, 120])
  const last = Math.max(...w.asked.map((a) => a.when)) - w.at
  ok(last < 1000, `the last of those found was asked for after ${last} ms`)
  // One whose host is known already (the authority's always is) waits for none of them.
  const web = (origin) => `did:web:${new URL(origin).hostname}`
  const known = (did, signal) => (did === web(LOW) ? null : silence(signal))
  await large({ [LOW]: 1 }, { did: web })
  const again = await large({ ...silent, [LOW]: 1 }, { until: Date.now() + 1200, did: web, lookup: known })
  const at = again.asked.find((a) => a.repo === web(LOW)).when - again.at
  ok(at < 1000, `asked after ${at} ms`)
})

await check('a host asked too often is left alone as long as it says, then asked by fewer at once, and nobody is unread', async () => {
  let refused = 0
  const w = await large({ [BIG]: 40, [MID]: 20 }, { host: (at, _, n) => (at === BIG && n >= 10 && n <= 12 ? ((refused ||= Date.now()), tooOften({ 'retry-after': '1' })) : null) })
  eq([w.read.partial, w.read.records.length], [false, 61])
  const after = w.asked.filter((a) => a.at === BIG && a.when > refused + 20)
  ok(after[0].when - refused >= 950, `asked again after ${after[0].when - refused} ms`)
  eq(new Set(w.asked.filter((a) => a.at === BIG).map((a) => a.repo)).size, 40)
})

await check('…for a second at least, where it counts the one it is in as none', async () => {
  const now = () => ({ 'retry-after': '0' })
  const reset = () => ({ 'ratelimit-limit': '30', 'ratelimit-remaining': '0', 'ratelimit-reset': String(Math.floor(Date.now() / 1000)), date: new Date().toUTCString() })
  for (const headers of [now, reset]) {
    let first = 0
    const w = await large({ [BIG]: 40 }, { host: (at, _, n) => (at === BIG && n >= 10 && Date.now() - (first ||= Date.now()) < 700 ? tooOften(headers()) : null) })
    eq([w.read.partial, w.unread.length, w.read.records.length], [false, 0, 41], headers.name)
  }
})

await check('a host that won’t have us back in time is given up on: who was read there stays read, the rest are named', async () => {
  const says = await large({ [BIG]: 40, [MID]: 20 }, { host: (at, _, n) => (at === BIG && n > 10 ? tooOften({ 'retry-after': '200' }) : null) })
  eq([says.read.partial, says.unread.length, says.unread.every((d) => says.on(BIG).includes(d)), says.read.records.length], [true, 30, true, 31])
  ok(says.asked.filter((a) => a.at === BIG).length <= 16, 'not asked for each of them')
  ok(says.took < 1000, `${says.took} ms`)
  // Most of its writers are only looked up after that.
  const slowly = () => new Promise((r) => setTimeout(r, 20))
  const first = await large({ [LOW]: 40, [BIG]: 40 }, { lookup: slowly, host: (at) => (at === BIG ? tooOften({ 'retry-after': '200' }) : null) })
  eq([first.read.partial, first.unread, first.read.records.length], [true, first.on(BIG), 41])
  ok(first.asked.filter((a) => a.at === BIG).length <= 6, `asked ${first.asked.filter((a) => a.at === BIG).length} times`)
  const never = await large({ [BIG]: 40, [MID]: 20 }, { host: (at) => (at === BIG ? tooOften() : null) })
  eq([never.unread, never.read.records.length], [never.on(BIG), 21])
  ok(never.took > 1900 && never.took < 4000, `asked twice more: ${never.took} ms`)
})

await check('labels only count from the authority', () => {
  const t = spaces.takedownsOf(
    [
      { did: ALICE, value: { uri: `${SPACE}/${BOB}/x/1`, val: '!takedown' } },
      { did: AUTH, value: { uri: BOB, val: '!takedown' } },
      { did: AUTH, value: { uri: `${SPACE}/${ALICE}/x/2`, val: 'spoiler' } },
    ],
    SPACE,
    AUTH,
  )
  eq([...t], [BOB])
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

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

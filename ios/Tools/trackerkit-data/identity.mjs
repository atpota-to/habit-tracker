// F-identity (03 §5.1, §5.13; unit 3c of K3.1): what the web's public-host
// and identity modules do, so the Swift port (Net/Public/HostSettings.swift,
// PublicAppView.swift, IdentityResolver.swift) is checked against them:
// src/utils/appViewService.js, plcDirectoryService.js and didResolver.js,
// run against a fake localStorage and a fake fetch. Zone-free; nothing in it
// depends on the clock.
//
//   js-identity.json
//     defaults   appView, plc: the hosts with nothing stored; proxyHeader: getAppViewProxyHeader()
//     reads      `stored` (the text under both keys, absent for none): getAppViewUrl() and
//                getPlcDirectoryUrl() then
//     writes     `before` (stored first, absent for none) and `set` (what setAppViewUrl and
//                setPlcDirectoryUrl were handed; absent: undefined, which null answers the same):
//                `stored`, what each key holds afterwards (absent: removed), and `appView`, read back
//     xrpc       `stored` (the AppView override), `method`, `params` as [name, value] pairs (a
//                null value is dropped as undefined is: the exporter checks both): `text`, the string
//                buildXrpcUrl answered, and `href`, `new URL(text).href`: the address fetch requests
//                (absent where the URL parser refuses the text and fetch throws a TypeError)
//     plc        `stored` (the PLC override), `did`, `subPath`: buildPlcDirectoryUrl's `text`, `href`
//     extract    `doc` and extractPdsEndpoint(doc): `result` (absent for null), or `threw` (the
//                error's name) where the JS throws reading the document
//     profiles   `actors` and the query bskyService.js#getProfiles sends for that chunk
//     scenarios  one module instance each (so one handle cache): `storage` (`appView`, `plc`: the
//                overrides, absent for none) and `steps`
//
// A step is one call, with everything it did:
//     do        handle   resolveDidToHandle(did); `did` absent: null
//               did      resolveHandleToDid(handle)
//               doc      fetchDidDocument(did)
//               plc      fetchFromPlcDirectory(did, { subPath })
//               pds      resolvePdsEndpoint(actor)
//               record   getRecordFromPds(actor, collection, rkey)
//               list     listRecordsFromPds(pdsEndpoint, did, collection, { cursor, limit })
//     answers   what fetch answered, in the order the requests took them: `{ status, body }` (the
//               body as text), or `{ throws: true }` for a request with no answer (the fake's
//               TypeError, Node's words "fetch failed")
//     requests  the address of each request, as the module handed it to fetch (every one a GET
//               with no options). A text the URL parser refuses is no request: fetch throws a
//               TypeError before sending
//     result    what the call answered (absent for undefined), or
//     threw     `{ name, message, status, failure }`: the error's name (Error, TypeError,
//               SyntaxError), its message, its own `status` where it has one, and what
//               utils/trackerPage.js#remoteReadFailure makes of it ('missing' | 'failed')
//
// Every scenario is on a list or drawn from a seeded generator (mulberry32),
// so a second run writes the same bytes.
//
// Left out on purpose, and the exporter stops if one slips into a scenario:
// what the port reads as a typed value where the JS hands on whatever it
// found (a PDS endpoint that is not text, a record's `uri` that is truthy
// and not text, a `cid` that is truthy and not text, a `value` that is
// truthy and not an object), and a request address the URL parser
// respells (the port's URL and the web's are then spelled two ways). A DID
// document the JS throws a TypeError reading (a `service` that is there
// and is not a list, a null in it before the PDS's entry) is in: the port
// throws a URLError there too, from resolvePdsEndpoint (its
// extractPdsEndpoint answers nil, which `extract` holds). The Swift suite
// that reads this is IdentityTests.

import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const APPVIEW_KEY = 'tracker-appview-url'
const PLC_KEY = 'tracker-plc-directory-url'

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  return { next, int, pick, chance: (p) => next() < p }
}

/* ---- the browser ----------------------------------------------------------- */

// localStorage over a Map: strings in, strings out, as the browser's.
function fakeStorage(initial = {}) {
  const held = new Map(Object.entries(initial))
  return {
    getItem: (k) => (held.has(k) ? held.get(k) : null),
    setItem: (k, v) => held.set(k, String(v)),
    removeItem: (k) => held.delete(k),
    snapshot: () => Object.fromEntries(held),
  }
}

const storageFor = (overrides = {}) =>
  fakeStorage({
    ...(overrides.appView !== undefined ? { [APPVIEW_KEY]: overrides.appView } : {}),
    ...(overrides.plc !== undefined ? { [PLC_KEY]: overrides.plc } : {}),
  })

// What fetch requests for `text`: the WHATWG parser's spelling, or undefined
// where it refuses the text.
function hrefOf(text) {
  try {
    return new URL(text).href
  } catch {
    return undefined
  }
}

// A URL every parser spells as it is written: the WHATWG parser leaves it as
// it is.
const canonical = (text) => hrefOf(text) === text

const loadIdentity = (n) => import(`${pathToFileURL(path.join(ROOT, 'src/utils/didResolver.js')).href}?scenario=${n}`)

/* ---- answers ------------------------------------------------------------------- */

const J = (status, json) => ({ status, body: JSON.stringify(json) })
const T = (status, body) => ({ status, body })
const X = { throws: true }
const HTML = '<html><body>502 Bad Gateway</body></html>'

const PDS = 'https://pds.example'
const ALICE = 'did:plc:alice'
const BOB = 'did:plc:bob'
const WEB = 'did:web:example.com'
const ENTRY = 'to.atpota.tracker.entry'
const PROFILE = 'to.atpota.tracker.profile'
const CHECKIN = 'to.atpota.tracker.checkin'

const docFor = (did, service) => ({ '@context': ['https://www.w3.org/ns/did/v1'], id: did, alsoKnownAs: ['at://alice.test'], service })
const pdsService = (endpoint = PDS) => ({ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: endpoint })
const DOC = (did = ALICE, endpoint = PDS) => J(200, docFor(did, [pdsService(endpoint)]))
const RECORD = (did = ALICE, collection = PROFILE, rkey = 'self') =>
  J(200, { uri: `at://${did}/${collection}/${rkey}`, cid: 'bafyreib2', value: { $type: collection, displayName: 'Alice' } })
// As scripts/preview/socialNet.mjs answers them.
const NO_PROFILE = J(400, { error: 'InvalidRequest', message: 'Profile not found' })
const NO_HANDLE = J(400, { error: 'InvalidRequest', message: 'Unable to resolve handle' })
const NOT_REGISTERED = (did) => J(404, { message: `DID not registered: ${did}` })
const NOT_FOUND = (did, collection, rkey) => J(400, { error: 'RecordNotFound', message: `Could not locate record: at://${did}/${collection}/${rkey}` })

const handle = (did, ...answers) => ({ do: 'handle', ...(did !== null ? { did } : {}), answers })
const didOf = (h, ...answers) => ({ do: 'did', handle: h, answers })
const doc = (did, ...answers) => ({ do: 'doc', did, answers })
const plc = (did, subPath, ...answers) => ({ do: 'plc', did, subPath, answers })
const pds = (actor, ...answers) => ({ do: 'pds', actor, answers })
const record = (actor, collection, rkey, ...answers) => ({ do: 'record', actor, collection, rkey, answers })
const list = (pdsEndpoint, did, collection, cursor, limit, ...answers) => ({ do: 'list', pdsEndpoint, did, collection, ...(cursor !== undefined ? { cursor } : {}), limit, answers })

// 03 §5.13's vectors first, then each answer of each host (03 §2.7) and the
// ways a read ends.
const SCENARIOS = [
  // §5.13: the DID document.
  { name: 'a did:plc document', steps: [doc(ALICE, DOC())] },
  { name: 'a did:web document', steps: [doc(WEB, DOC(WEB))] },
  { name: 'an unsupported DID method', steps: [doc('did:key:z'), doc(''), doc('DID:PLC:alice'), pds('did:key:z')] },
  { name: 'the PLC directory has no such DID', steps: [doc('did:plc:nobody', NOT_REGISTERED('did:plc:nobody'))] },
  { name: 'a tombstone', steps: [doc(ALICE, J(410, { message: 'DID not available: did:plc:alice' })), pds(ALICE, J(410, { message: 'gone' }))] },
  { name: 'the PLC directory fails', steps: [doc(ALICE, T(503, HTML)), doc(ALICE, X), doc(ALICE, T(200, HTML)), doc(ALICE, T(200, ''))] },
  { name: 'a did:web host has no document', steps: [doc(WEB, J(404, { error: 'NotFound' })), doc(WEB, T(500, ''))] },
  { name: 'a did:web DID whose host is no host', steps: [doc('did:web:exa mple.com'), pds('did:web:exa mple.com')] },
  { name: 'the PLC directory with a sub-path', steps: [plc(ALICE, '/log', J(200, [{ type: 'plc_operation' }])), plc(ALICE, 'log/audit', J(200, [])), plc(ALICE, '//data', J(200, { did: ALICE })), plc(ALICE, '', DOC())] },
  { name: 'a document that is not an object', steps: [doc(ALICE, J(200, [1, 2])), doc(ALICE, T(200, 'null')), doc(WEB, J(200, 'text')), pds(ALICE, J(200, []))] },
  { name: 'a document with a byte order mark', steps: [doc(ALICE, T(200, `﻿${JSON.stringify(docFor(ALICE, [pdsService()]))}`))] },

  // §5.13: the handle cache.
  { name: 'handle.invalid is no handle, and is kept', steps: [handle(ALICE, J(200, { did: ALICE, handle: 'handle.invalid' })), handle(ALICE)] },
  { name: 'a 404 is kept as no handle', steps: [handle(ALICE, J(404, { error: 'NotFound' })), handle(ALICE)] },
  { name: 'no answer is kept as no handle', steps: [handle(ALICE, X), handle(ALICE), handle(BOB, J(200, { handle: 'bob.test' }))] },
  { name: 'a handle is kept', steps: [handle(ALICE, J(200, { did: ALICE, handle: 'alice.test' })), handle(ALICE), handle(BOB, NO_PROFILE), handle(BOB), handle(ALICE)] },
  { name: 'a body that is not JSON is kept as no handle', steps: [handle(ALICE, T(200, HTML)), handle(ALICE), handle(WEB, T(200, ''))] },
  { name: 'no DID asks nothing and keeps nothing', steps: [handle(null), handle(''), handle(ALICE, J(200, { handle: 'alice.test' }))] },
  { name: 'odd handles', steps: [handle(ALICE, J(200, { handle: '' })), handle(BOB, J(200, {})), handle(WEB, T(200, 'null')), handle('did:plc:list', J(200, [])), handle('did:plc:num', J(200, { handle: 5 })), handle('did:plc:num'), handle('did:plc:case', J(200, { handle: 'HANDLE.INVALID' }))] },
  { name: 'the handle of a DID with odd characters', steps: [handle('did:plc:a b+c', J(200, { handle: 'odd.test' })), handle('did:plc:a b+c'), handle('did:plc:é', J(200, { handle: 'e.test' }))] },
  { name: 'the handle from another AppView', storage: { appView: 'https://appview.test///' }, steps: [handle(ALICE, J(200, { handle: 'alice.test' }))] },
  { name: 'an AppView that is no address', storage: { appView: 'https://bad host' }, steps: [handle(ALICE), handle(ALICE), didOf('alice.test'), pds('alice.test')] },

  // §5.13: handle to DID.
  { name: 'a handle no one has', steps: [didOf('nobody.test', NO_HANDLE)] },
  { name: 'a handle resolves', steps: [didOf('alice.test', J(200, { did: ALICE })), didOf('alice.test', J(200, { did: ALICE }))] },
  { name: 'odd resolveHandle answers', steps: [didOf('a.test', J(200, {})), didOf('a.test', J(200, { did: '' })), didOf('a.test', J(200, { did: 5 })), didOf('a.test', T(200, 'null')), didOf('a.test', J(200, [])), didOf('a.test', T(200, HTML)), didOf('a.test', X), didOf('a.test', T(502, HTML)), didOf('a.test', J(429, {}))] },
  { name: 'odd handles to resolve', steps: [didOf('', NO_HANDLE), didOf('a b+c', J(200, { did: ALICE })), didOf('ünï.test', J(200, { did: BOB }))] },

  // resolvePdsEndpoint.
  { name: 'a DID to its PDS', steps: [pds(ALICE, DOC()), pds(WEB, DOC(WEB, 'https://web-pds.example'))] },
  { name: 'a handle to its PDS', steps: [pds('alice.test', J(200, { did: ALICE }), DOC())] },
  { name: 'a handle that resolves to no DID', steps: [pds('alice.test', J(200, {})), pds('alice.test', T(200, 'null')), pds('alice.test', J(200, { did: 7 })), pds('alice.test', J(200, { did: '' })), pds('alice.test', J(200, { did: 'did:key:z' }))] },
  { name: 'a handle no one has, to its PDS', steps: [pds('nobody.test', NO_HANDLE)] },
  {
    name: 'documents with no PDS',
    steps: [
      pds(ALICE, J(200, docFor(ALICE, []))),
      pds(ALICE, J(200, { id: ALICE })),
      pds(ALICE, J(200, docFor(ALICE, null))),
      pds(ALICE, J(200, docFor(ALICE, [{ id: '#atproto_pds' }]))),
      pds(ALICE, J(200, docFor(ALICE, [{ id: '#x', type: 'Y', serviceEndpoint: PDS }]))),
      pds(ALICE, J(200, docFor(ALICE, [{ ...pdsService(), serviceEndpoint: '' }, pdsService('https://second.example')]))),
      pds('alice.test', J(200, { did: ALICE }), J(200, docFor(ALICE, []))),
    ],
  },
  {
    name: 'documents with a PDS',
    steps: [
      pds(ALICE, J(200, docFor(ALICE, [{ id: 'did:plc:alice#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://p' }]))),
      pds(ALICE, J(200, docFor(ALICE, [{ id: '#atproto_pds', serviceEndpoint: 'https://by-id.example' }]))),
      pds(ALICE, J(200, docFor(ALICE, [{ type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://by-type.example' }]))),
      pds(ALICE, J(200, docFor(ALICE, [{ id: '#atproto_labeler', type: 'AtprotoLabeler', serviceEndpoint: 'https://labeler.example' }, 5, 'x', pdsService('https://second.example/')]))),
      pds(ALICE, J(200, docFor(ALICE, [pdsService('not a url')]))),
    ],
  },

  // getRecordFromPds.
  { name: 'a record', steps: [record(ALICE, PROFILE, 'self', DOC(), RECORD())] },
  { name: 'a record that is not there', steps: [record(ALICE, PROFILE, 'self', DOC(), NOT_FOUND(ALICE, PROFILE, 'self'))] },
  {
    name: 'a record answer without its keys',
    steps: [
      record(ALICE, ENTRY, '3k2abc', DOC(), J(200, { value: { value: 5 } })),
      record(ALICE, ENTRY, '3k2abc', DOC(), J(200, {})),
      record(ALICE, ENTRY, '3k2abc', DOC(), J(200, { uri: '', cid: '', value: null })),
      record(ALICE, ENTRY, '3k2abc', DOC(), T(200, 'null')),
      record(ALICE, ENTRY, '3k2abc', DOC(), J(200, [])),
      record(ALICE, ENTRY, '3k2abc', DOC(), J(200, { uri: 'at://did:plc:other/a.b/c', cid: 'bafy', value: { a: [1, { b: null }] } })),
      record(ALICE, ENTRY, '3k2abc', DOC(), J(200, { cid: 0, value: 0 })),
    ],
  },
  { name: 'a record by handle', steps: [record('alice.test', PROFILE, 'self', J(200, { did: ALICE }), DOC(), RECORD())] },
  { name: 'a record on a did:web PDS', steps: [record(WEB, CHECKIN, 'morning-2026-10-18-1', DOC(WEB, 'http://localhost:2583'), RECORD(WEB, CHECKIN, 'morning-2026-10-18-1'))] },
  { name: 'a record whose PDS fails', steps: [record(ALICE, PROFILE, 'self', DOC(), T(502, HTML)), record(ALICE, PROFILE, 'self', DOC(), X), record(ALICE, PROFILE, 'self', DOC(), T(200, HTML)), record(ALICE, PROFILE, 'self', X)] },
  { name: 'a record with odd parts', steps: [record('did:plc:a b', 'x.y/z', 'k!*()~ +é', DOC('did:plc:a b'), J(200, { value: {} }))] },
  { name: 'a record with a PDS that ends in a slash', steps: [record(ALICE, PROFILE, 'self', DOC(ALICE, 'https://pds.example/'), RECORD())] },
  { name: 'a record is resolved again each time', steps: [record(ALICE, PROFILE, 'self', DOC(), RECORD()), record(ALICE, PROFILE, 'self', DOC(ALICE, 'https://moved.example'), RECORD())] },
  { name: 'a record off another PLC directory', storage: { plc: 'https://plc.test/dir//' }, steps: [record(ALICE, PROFILE, 'self', DOC(), RECORD())] },

  // listRecordsFromPds.
  {
    name: 'a page of records',
    steps: [
      list(PDS, ALICE, CHECKIN, undefined, 100, J(200, { records: [{ uri: `at://${ALICE}/${CHECKIN}/3k1`, cid: 'bafy1', value: { answered: 2 } }], cursor: '3k1' })),
      list(PDS, ALICE, CHECKIN, '3k1', 100, J(200, { records: [] })),
      list(PDS, ALICE, 'to.atpota.tracker.checkins', '', 1, J(200, { records: [] })),
      list(PDS, ALICE, CHECKIN, 'morning-2026-10-18-9', 50, J(200, { records: [] })),
    ],
  },
  { name: 'a page with odd parts', steps: [list('https://pds.example/', 'did:plc:a b', 'a.b', 'c+d:e', 0, J(200, { records: [] }))] },
  { name: 'a page that fails', steps: [list(PDS, ALICE, CHECKIN, undefined, 100, J(400, { error: 'InvalidRequest', message: 'Could not find repo: did:plc:alice' })), list(PDS, ALICE, CHECKIN, undefined, 100, T(500, '')), list(PDS, ALICE, CHECKIN, undefined, 100, X), list(PDS, ALICE, CHECKIN, undefined, 100, T(200, HTML)), list(PDS, ALICE, CHECKIN, undefined, 100, T(200, 'null'))] },

  // A document the JS throws a TypeError reading: a document that did not
  // load ('failed'), never one that names no PDS ('missing').
  {
    name: 'documents the JS cannot read',
    steps: [
      pds(ALICE, J(200, docFor(ALICE, 'x'))),
      pds(ALICE, J(200, docFor(ALICE, {}))),
      pds(ALICE, J(200, docFor(ALICE, 5))),
      pds(ALICE, J(200, docFor(ALICE, false))),
      pds(ALICE, J(200, docFor(ALICE, 0))),
      pds(ALICE, J(200, docFor(ALICE, ''))),
      pds(ALICE, J(200, docFor(ALICE, true))),
      pds(ALICE, J(200, docFor(ALICE, { 0: pdsService(), length: 1 }))),
      pds(ALICE, J(200, docFor(ALICE, [null, pdsService()]))),
      pds(ALICE, J(200, docFor(ALICE, [5, null, pdsService()]))),
      pds(ALICE, J(200, docFor(ALICE, [{ id: '#atproto_labeler', type: 'AtprotoLabeler', serviceEndpoint: 'https://labeler.example' }, null]))),
      pds(ALICE, J(200, docFor(ALICE, [null]))),
      pds(WEB, J(200, docFor(WEB, 'x'))),
      pds('alice.test', J(200, { did: ALICE }), J(200, docFor(ALICE, {}))),
      record(ALICE, PROFILE, 'self', J(200, docFor(ALICE, [null, pdsService()]))),
      record(WEB, PROFILE, 'self', J(200, docFor(WEB, 'x'))),
      doc(ALICE, J(200, docFor(ALICE, 'x'))),
    ],
  },
  // A null after the PDS's entry is never reached.
  { name: 'a document with a null after its PDS', steps: [pds(ALICE, J(200, docFor(ALICE, [pdsService(), null]))), record(ALICE, PROFILE, 'self', J(200, docFor(ALICE, [pdsService(), null])), RECORD())] },
]

// One entry of each kind of document the generator draws. The last two the
// JS throws a TypeError reading (in resolvePdsEndpoint, not in
// fetchDidDocument).
const DOC_SHAPES = [
  (did, endpoint) => docFor(did, [pdsService(endpoint)]),
  (did, endpoint) => docFor(did, [{ id: `${did}#atproto_pds`, type: 'AtprotoPersonalDataServer', serviceEndpoint: endpoint }]),
  (did, endpoint) => docFor(did, [{ id: '#atproto_labeler', type: 'AtprotoLabeler', serviceEndpoint: 'https://labeler.example' }, pdsService(endpoint)]),
  (did) => docFor(did, []),
  (did) => ({ id: did }),
  (did) => docFor(did, [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer' }]),
  (did) => docFor(did, null),
  (did, endpoint) => docFor(did, { 0: pdsService(endpoint), length: 1 }),
  (did, endpoint) => docFor(did, [null, pdsService(endpoint)]),
]

const GEN_DIDS = [ALICE, BOB, WEB, 'did:web:pds.example', 'did:key:z', 'did:plc:é', '']
const GEN_HANDLES = ['alice.test', 'bob.example', 'nobody.test', 'a b+c', 'did:plc:alice']
const GEN_PDS = [PDS, 'https://pds.example/', 'http://localhost:2583', 'https://other.example']
const GEN_COLLECTIONS = [PROFILE, ENTRY, CHECKIN, 'app.bsky.feed.post']
const GEN_RKEYS = ['self', '3k2abc', 'morning-2026-10-18-1', 'a b']
const GEN_CURSORS = [undefined, '', '3k1', 'a b+c', 'morning-2026-10-18-9']
const GEN_STORAGE = [{}, {}, {}, { appView: 'https://appview.test/' }, { plc: 'https://plc.test' }, { appView: '', plc: '' }]

// A body for a request to `url`, drawn by what it asks.
function drawAnswer(r, url) {
  if (r.chance(0.06)) return X
  const failing = r.chance(0.12)
  if (failing) return r.pick([J(400, { error: 'InvalidRequest' }), J(404, { message: 'nope' }), T(500, ''), T(502, HTML), J(503, {}), J(429, {}), J(410, {}), T(300, '')])
  if (r.chance(0.05)) return T(r.pick([200, 201, 299]), r.pick([HTML, '', 'null', '[]', '5', '"text"']))
  if (url.includes('/xrpc/app.bsky.actor.getProfile?')) {
    return J(200, r.pick([{ handle: 'alice.test' }, { handle: 'handle.invalid' }, { handle: '' }, {}, { handle: 'b.example', did: BOB }]))
  }
  if (url.includes('/xrpc/com.atproto.identity.resolveHandle?')) {
    return J(200, r.pick([{ did: ALICE }, { did: BOB }, { did: WEB }, { did: 'did:key:z' }, {}, { did: '' }]))
  }
  if (url.includes('/xrpc/com.atproto.repo.getRecord?')) {
    return J(200, r.pick([{ uri: `at://${ALICE}/${PROFILE}/self`, cid: 'bafy1', value: { displayName: 'A' } }, { value: { value: 3 } }, {}, { uri: '', cid: '', value: null }]))
  }
  if (url.includes('/xrpc/com.atproto.repo.listRecords?')) {
    return J(200, r.pick([{ records: [{ uri: `at://${ALICE}/${CHECKIN}/3k1`, cid: 'bafy1', value: {} }], cursor: '3k1' }, { records: [] }, {}]))
  }
  // A DID document, from the PLC directory or a did:web host.
  const did = r.pick([ALICE, BOB, WEB])
  return J(200, r.pick(DOC_SHAPES)(did, r.pick(GEN_PDS)))
}

function drawStep(r) {
  switch (r.pick(['handle', 'handle', 'did', 'doc', 'plc', 'pds', 'pds', 'record', 'record', 'list'])) {
    case 'handle':
      return { do: 'handle', ...(r.chance(0.1) ? {} : { did: r.pick(GEN_DIDS) }) }
    case 'did':
      return { do: 'did', handle: r.pick(GEN_HANDLES) }
    case 'doc':
      return { do: 'doc', did: r.pick(GEN_DIDS) }
    case 'plc':
      return { do: 'plc', did: r.pick(GEN_DIDS), subPath: r.pick(['', '/log', 'log/audit', '//data']) }
    case 'pds':
      return { do: 'pds', actor: r.pick([...GEN_DIDS, ...GEN_HANDLES]) }
    case 'record':
      return { do: 'record', actor: r.pick([...GEN_DIDS, ...GEN_HANDLES]), collection: r.pick(GEN_COLLECTIONS), rkey: r.pick(GEN_RKEYS) }
    default: {
      const cursor = r.pick(GEN_CURSORS)
      return { do: 'list', pdsEndpoint: r.pick(GEN_PDS), did: r.pick(GEN_DIDS), collection: r.pick(GEN_COLLECTIONS), ...(cursor !== undefined ? { cursor } : {}), limit: r.pick([100, 1, 50]) }
    }
  }
}

/* ---- running a scenario ------------------------------------------------------- */

// The TypeErrors the port throws a URLError for: fetch's own (no answer, an
// address the parser refuses), reading a DID the handle did not resolve to,
// and reading a document's `service` that is no list or holds a null.
const EXPECTED_TYPE_ERRORS = [
  /^fetch failed$/,
  /^Failed to parse URL from /,
  /^Cannot read properties of null \(reading 'did'\)$/,
  /^Cannot read properties of undefined \(reading 'startsWith'\)$/,
  /^did\.startsWith is not a function$/,
  /^didDoc\?\.service\?\.find is not a function$/,
  /^Cannot read properties of null \(reading 'id'\)$/,
]

async function runScenario(n, scenario, draw, { remoteReadFailure }, fail) {
  const storage = storageFor(scenario.storage)
  globalThis.localStorage = storage
  const mod = await loadIdentity(n)
  let script = null
  let answers = null
  let requests = null
  globalThis.fetch = async (url, init) => {
    if (init !== undefined) fail(`${scenario.name}: fetch was handed options (${JSON.stringify(init)})`)
    if (typeof url !== 'string') fail(`${scenario.name}: fetch was handed a ${typeof url}`)
    try {
      new URL(url)
    } catch {
      throw new TypeError(`Failed to parse URL from ${url}`)
    }
    if (!canonical(url)) fail(`${scenario.name}: ${JSON.stringify(url)} is an address the URL parser respells; take it off the list`)
    requests.push(url)
    const answer = script ? script.shift() : draw(url)
    if (!answer) fail(`${scenario.name}: no answer scripted for ${url}`)
    answers.push(answer)
    if (answer.throws) throw new TypeError('fetch failed')
    return new Response(answer.body, { status: answer.status, headers: { 'content-type': 'application/json' } })
  }

  const steps = []
  for (const given of scenario.steps) {
    const step = { ...given }
    script = given.answers ? [...given.answers] : null
    answers = []
    requests = []
    let result
    let threw = null
    try {
      switch (step.do) {
        case 'handle':
          result = await mod.resolveDidToHandle(step.did === undefined ? null : step.did)
          break
        case 'did':
          result = await mod.resolveHandleToDid(step.handle)
          break
        case 'doc':
          result = await mod.fetchDidDocument(step.did)
          break
        case 'plc': {
          const { fetchFromPlcDirectory } = await import(pathToFileURL(path.join(ROOT, 'src/utils/plcDirectoryService.js')).href)
          result = await fetchFromPlcDirectory(step.did, { subPath: step.subPath })
          break
        }
        case 'pds':
          result = await mod.resolvePdsEndpoint(step.actor)
          if (typeof result.pdsEndpoint !== 'string') fail(`${scenario.name}: a PDS endpoint that is not text`)
          break
        case 'record':
          result = await mod.getRecordFromPds(step.actor, step.collection, step.rkey)
          if (typeof result.pdsEndpoint !== 'string') fail(`${scenario.name}: a PDS endpoint that is not text`)
          if (typeof result.uri !== 'string' || (result.cid !== null && typeof result.cid !== 'string')) fail(`${scenario.name}: a uri or cid that is not text`)
          if (typeof result.value !== 'object' || result.value === null || Array.isArray(result.value)) fail(`${scenario.name}: a value that is not an object`)
          break
        case 'list':
          result = await mod.listRecordsFromPds(step.pdsEndpoint, step.did, step.collection, { cursor: step.cursor, limit: step.limit })
          break
        default:
          fail(`${scenario.name}: no step called ${step.do}`)
      }
    } catch (e) {
      if (e?.constructor?.name === 'ExportError') throw e
      if (e?.name === 'TypeError' && !EXPECTED_TYPE_ERRORS.some((re) => re.test(e.message))) {
        fail(`${scenario.name}: a TypeError the port reads another way (${e.message}); take it off the list`)
      }
      threw = { name: e.name, message: e.message, ...(e.status !== undefined ? { status: e.status } : {}), failure: remoteReadFailure(e) }
    }
    if (script && script.length) fail(`${scenario.name}: ${script.length} answers left over after ${step.do}`)
    step.answers = answers
    step.requests = requests
    if (threw) step.threw = threw
    else if (result !== undefined) step.result = result
    steps.push(step)
  }
  return { name: scenario.name, ...(scenario.storage && Object.keys(scenario.storage).length ? { storage: scenario.storage } : {}), steps }
}

/* ---- the fixture ------------------------------------------------------------------ */

async function identityFixture(load, fail, { times = 1, seed = 0 } = {}) {
  const realFetch = globalThis.fetch
  const realStorage = globalThis.localStorage
  try {
    const av = await load('src/utils/appViewService.js')
    const plcs = await load('src/utils/plcDirectoryService.js')
    const pages = await load('src/utils/trackerPage.js')
    const resolver = await load('src/utils/didResolver.js')

    // The hosts.
    globalThis.localStorage = fakeStorage()
    const defaults = { appView: av.getAppViewUrl(), plc: plcs.getPlcDirectoryUrl(), proxyHeader: av.getAppViewProxyHeader() }

    const STORED = [undefined, '', 'https://x.example', 'https://x.example/', 'https://x.example///', '///', '/', 'https://x.example/path//', 'https://x.example/\n', ' https://x.example/ ', 'https://é.example//', 'http://localhost:2583/', 'x', '/x/']
    const reads = STORED.map((stored) => {
      globalThis.localStorage = storageFor({ appView: stored, plc: stored })
      return { ...(stored !== undefined ? { stored } : {}), appView: av.getAppViewUrl(), plc: plcs.getPlcDirectoryUrl() }
    })

    const SET = [undefined, null, '', 'https://y.example', 'https://y.example//', '///', '/', 'https://y.example/a/', 'https://y.example/\n', 'é/']
    const writes = []
    for (const before of [undefined, 'https://old.example']) {
      for (const set of SET) {
        const storage = storageFor({ appView: before, plc: before })
        globalThis.localStorage = storage
        av.setAppViewUrl(set)
        plcs.setPlcDirectoryUrl(set)
        const held = storage.snapshot()
        if (held[APPVIEW_KEY] !== held[PLC_KEY]) fail('the two setters stored different things')
        if (set === null) {
          const asUndefined = writes.find((w) => w.before === before && !('set' in w))
          if (!asUndefined || 'stored' in asUndefined || held[APPVIEW_KEY] !== undefined) fail('undefined and null are set differently')
          continue
        }
        writes.push({
          ...(before !== undefined ? { before } : {}),
          ...(set !== undefined ? { set } : {}),
          ...(held[APPVIEW_KEY] !== undefined ? { stored: held[APPVIEW_KEY] } : {}),
          appView: av.getAppViewUrl(),
        })
      }
    }

    const XRPC_PARAMS = [
      [],
      [['a', 1], ['b', null], ['d', 'x y'], ['e', false], ['f', ''], ['g', ['p', 'q']]],
      [['q', 'mira ok'], ['limit', 8]],
      [['actor', 'did:plc:abc']],
      [['handle', 'alice.bsky.social']],
      [['q', 'c++ a&b=c'], ['cursor', '2026-10-18T19:20:00.123456+00:00']],
      [['x', null]],
      [['x', null], ['y', 0]],
      [['t', true], ['n', -5], ['z', 0]],
      [['emoji', '😀 é ñ'], ['tilde', "~!*'()"], ['slash', 'a/b?c#d']],
      [['list', []], ['one', ['a,b', 'c']], ['spaced', ['a b', '+']]],
      [['', '']],
      [['a b', 'c'], ['é', 'ü']],
      [['actor', 'did:plc:a'], ['limit', 100], ['cursor', null]],
    ]
    const METHODS = ['m', 'app.bsky.actor.getProfile', 'com.atproto.identity.resolveHandle', 'app.bsky.actor.searchActorsTypeahead', 'app.bsky.graph.getFollows']
    const xrpc = []
    for (const stored of [undefined, 'https://appview.test///', '///', 'x']) {
      for (const [i, pairs] of XRPC_PARAMS.entries()) {
        const method = METHODS[i % METHODS.length]
        for (const [k] of pairs) if (/^(0|[1-9][0-9]*)$/.test(k)) fail(`xrpc: "${k}" is a name JS puts first in an object`)
        if (new Set(pairs.map(([k]) => k)).size !== pairs.length) fail('xrpc: a name twice')
        globalThis.localStorage = storageFor({ appView: stored })
        const text = av.buildXrpcUrl(method, Object.fromEntries(pairs))
        const undef = av.buildXrpcUrl(method, Object.fromEntries(pairs.map(([k, v]) => [k, v === null ? undefined : v])))
        if (undef !== text) fail('xrpc: undefined and null are dropped differently')
        xrpc.push({ ...(stored !== undefined ? { stored } : {}), method, params: pairs, text, href: hrefOf(text) })
      }
    }

    const PLC_DIDS = ['did:plc:abc', "did:plc:abc!*'()~ +", 'did:web:ex.com', '', 'did:plc:é', 'did:plc:a/b', 'did:plc:a?b#c']
    const SUBPATHS = ['', '/log', 'log', '//log/audit', '/', 'a b', 'data?x=1']
    const plc = []
    for (const stored of [undefined, 'https://plc.test/dir//', '/']) {
      for (const did of PLC_DIDS) {
        for (const subPath of SUBPATHS) {
          if (did !== PLC_DIDS[0] && subPath !== '' && subPath !== '/log') continue
          globalThis.localStorage = storageFor({ plc: stored })
          const text = plcs.buildPlcDirectoryUrl(did, subPath)
          plc.push({ ...(stored !== undefined ? { stored } : {}), did, subPath, text, href: hrefOf(text) })
        }
      }
    }

    // extractPdsEndpoint, the documents the JS throws reading included.
    const DOCS = [
      { service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://pds.example' }] },
      { service: [{ id: 'did:plc:x#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://p' }] },
      { service: [{ id: '#atproto_pds' }] },
      { service: [{ id: '#x', type: 'Y' }] },
      null,
      {},
      { service: [] },
      { service: null },
      { service: [{ id: '#atproto_pds', serviceEndpoint: 'https://a' }, { type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://b' }] },
      { service: [{ type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://by-type' }] },
      { service: [{ id: '#atproto_pds', serviceEndpoint: '' }, { id: '#atproto_pds', serviceEndpoint: 'https://second' }] },
      { service: [{ id: '#atproto_labeler', type: 'AtprotoLabeler', serviceEndpoint: 'https://l' }, { id: '#atproto_pds', serviceEndpoint: 'https://pds/' }] },
      { service: [5, 'x', true, [], { id: '#atproto_pds', serviceEndpoint: 'https://after' }] },
      { service: [{ id: '#ATPROTO_PDS', serviceEndpoint: 'https://case' }] },
      { service: [{ id: ' #atproto_pds', serviceEndpoint: 'https://space' }] },
      { service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: { uri: 'https://object' } }] },
      { service: [{ id: '#atproto_pds', serviceEndpoint: ['https://list'] }] },
      { service: [{ id: '#atproto_pds', serviceEndpoint: 5 }] },
      { service: [{ id: 5, type: null, serviceEndpoint: 'https://typed' }] },
      { service: [null, { id: '#atproto_pds', serviceEndpoint: 'https://after-null' }] },
      { service: [{ id: '#atproto_pds', serviceEndpoint: 'https://before-null' }, null] },
      { service: {} },
      { service: 'x' },
      { service: 5 },
      { service: false },
      { service: true },
      { service: { 0: { id: '#atproto_pds', serviceEndpoint: 'https://object-list' }, length: 1 } },
      [],
      'text',
      5,
    ]
    const extract = DOCS.map((d) => {
      try {
        const result = resolver.extractPdsEndpoint(d)
        return { doc: d, ...(result !== null ? { result } : {}) }
      } catch (e) {
        return { doc: d, threw: e.name }
      }
    })

    // bskyService.js#getProfiles: one chunk's query.
    const CHUNKS = [['did:plc:a', 'did:web:ex.com'], ['did:plc:abc'], ["did:plc:abc!*'()~ +", 'did:plc:é', 'a&b=c'], []]
    const profiles = CHUNKS.map((actors) => ({ actors, query: actors.map((d) => `actors=${encodeURIComponent(d)}`).join('&') }))

    // The scenarios.
    const scenarios = []
    let n = 0
    for (const s of SCENARIOS) scenarios.push(await runScenario(n++, s, null, pages, fail))
    const r = random(4040 + seed)
    for (let i = 0; i < 90 * times; i++) {
      const steps = Array.from({ length: r.int(1, 4) }, () => drawStep(r))
      // A repeat of an earlier step now and then, for the handle cache.
      if (steps.length > 1 && r.chance(0.3)) steps.push({ ...steps[r.int(0, steps.length - 1)] })
      const storage = r.pick(GEN_STORAGE)
      scenarios.push(await runScenario(n++, { name: `drawn ${i + 1}`, storage, steps }, (url) => drawAnswer(r, url), pages, fail))
    }

    return {
      about:
        'src/utils/appViewService.js, plcDirectoryService.js and didResolver.js, run over a fake localStorage and fetch (ios/Tools/trackerkit-data/identity.mjs says what each key holds). A key is absent where the JS has undefined (and, for a result or a stored value, null).',
      defaults,
      reads,
      writes,
      xrpc,
      plc,
      extract,
      profiles,
      scenarios,
    }
  } finally {
    globalThis.fetch = realFetch
    if (realStorage === undefined) delete globalThis.localStorage
    else globalThis.localStorage = realStorage
  }
}

/* ---- registration ------------------------------------------------------------------------ */

const FIXTURES = {
  'js-identity': (load, fail, more) => identityFixture(load, fail, more),
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail), { zone: LONDON, depth: 3 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn scenarios from a seed moved on by `seed`. Nothing here
 * writes a file. A script outside the repo imports this, writes the answer
 * as `js-identity.json` into a scratch folder, and runs IdentityTests with
 * TRACKERKIT_IDENTITY_FIXTURES naming that folder:
 *
 *   fs.writeFileSync(`${dir}/js-identity.json`, JSON.stringify(await build('js-identity', { load, fail, times: 40, seed: 1000 })))
 *
 * `load` is import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}

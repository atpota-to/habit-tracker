// F-services-post (03 §2.8.3, §2.8.4, §5.7, §5.8; unit 3d of K3.2, its
// second part): what connectionService.js and postService.js do over the
// network, so Services/ConnectionService.swift and PostService.swift are
// checked against them. Each function is run as it is, against an agent
// that answers from a script and keeps every call it is made, and (for a
// post's card image) a `fetch` that answers from the row.
//
//   js-services-post-connection.json
//     did          the account every call names
//     lists        listForeignRecords(agent, did, collection, { maxPages }): `collection` (absent:
//                  undefined), `maxPages` (absent: the default), `script`, `calls`, and `result`
//                  ({ records, capped }; a record the JS pushed as undefined is written null) or `throws`
//     collections  listRepoCollections(agent, did): `script`, `calls`, `result` (a list, or null)
//     previews     previewConnection(agent, did, connection, scale): `connection` (absent: undefined),
//                  `scale`, `script`, `calls`, `result` ({ records, entries: [{ date, value }], capped })
//                  or `throws`
//     samples      fetchSampleFields(agent, did, collection): `collection`, `script`, `calls`,
//                  `result` ({ sample, fields: [{ path, preview, array? }], count? }), with every
//                  object's keys in the order the JS holds them (the reader keeps that order)
//   js-services-post.json
//     did, now     the account, and the moment the clock is pinned to
//     posts        sendComposedPost(agent, did, args): `did` (absent: the account's), `args`
//                  ({ message, mentions, embed, ogImageUrl, langs }), `image` (what fetching the OG
//                  image answers: { status, type, size }, { throws: true } or { slow: true }, absent:
//                  nothing is fetched), `script`, `tids`, `fetched` (the addresses fetched), `calls`,
//                  `result` ({ uri, cid, rkey }) or `throws`
//     creates      createBskyPost(agent, did, args): `did` (absent: the account's), `args`
//                  ({ text, facets, embed, langs }), `script`, `tids`, `calls`, `result` or `throws`
//
// A script is `{ "<nsid> <collection>": [answer, …] }` (`uploadBlob
// undefined` and `com.atproto.repo.describeRepo undefined` for the calls
// that name no collection): each answer is `{ data }` or `{ error: { status,
// code, message } }`, thrown as oauth-client-backend.js#_failure throws one.
// A call is `{ nsid, params }`, the object the service handed the agent; an
// upload is `{ nsid: "uploadBlob", size, encoding }`. `throws` is
// `{ status, code, message }` as the error had them, or `{ type: true }`
// where the JS throws a TypeError reading an answer (the port throws
// URLError(.badServerResponse) there).
//
// A post's TIDs are written as names (`tid001` …), which the Swift test's
// IDSource hands out in their place: a TID is the clock and the process's
// random clock id. The card image's five-second race is run with a
// `setTimeout` that fires at once for a `slow` image (whose fetch never
// answers) and never for any other, so the race is decided as it would be
// in real time without waiting for it.
//
// Left out on purpose, and the exporter stops if one slips in:
// - a cursor or a collection that is not text (the JS hands the number or
//   object on as it is; the port sends its text, so the calls would read
//   differently, not the reads);
// - an image type with whitespace at either end (fetch's Headers strip it;
//   a scripted HTTPResponse keeps what it is given);
// - a sample preview cut inside a surrogate pair (the JS keeps the first
//   half, which a Swift string cannot hold: 05's flattenPaths drops it);
// - two keys of one object that are one Swift string (`é` composed and
//   decomposed): every committed file is also read with JSONDecoder,
//   which refuses them (JSONValueTests). ConnectionServiceTests holds that
//   case, built in memory.
//
// Every scenario is on a list or drawn from a seeded generator (mulberry32),
// so a second run writes the same bytes. The Swift suites that read these
// are ConnectionServiceTests and PostServiceTests.

const DID = 'did:plc:svc'
const NOW = '2026-10-18T19:20:00.000Z'
const LIST = 'com.atproto.repo.listRecords'
const DESCRIBE = 'com.atproto.repo.describeRepo'
const PUT = 'com.atproto.repo.putRecord'
const UPLOAD = 'uploadBlob'
const POST = 'app.bsky.feed.post'
const OG = 'https://app.test/api/og?kind=log&title=Run'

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

const copy = (v) => (v === undefined ? undefined : structuredClone(v))

/* ---- the agent --------------------------------------------------------------- */

// An agent with the shape oauth-client-backend.js#_buildAgent gives one:
// each method resolves `{ data }` or throws. It answers from `script` and
// keeps each call's arguments as they were when it was made.
function scriptedAgent(script, fail) {
  const left = Object.fromEntries(Object.entries(script).map(([key, answers]) => [key, [...answers]]))
  const calls = []
  let unscripted = null
  const answer = (key) => {
    const next = left[key]?.shift()
    if (!next) {
      unscripted ||= key
      throw new Error(`unscripted ${key}`)
    }
    if (next.error) {
      const err = new Error(next.error.message)
      if ('code' in next.error) err.code = next.error.code
      if ('status' in next.error) err.status = next.error.status
      throw err
    }
    return { data: copy(next.data) }
  }
  const method = (nsid) => async (params) => {
    if (params?.collection !== undefined && typeof params.collection !== 'string') fail(`services-post: a collection that is not text: ${JSON.stringify(params.collection)}`)
    if (params?.cursor !== undefined && typeof params.cursor !== 'string') fail(`services-post: a cursor that is not text: ${JSON.stringify(params.cursor)}`)
    calls.push({ nsid, params: copy(params) })
    return answer(`${nsid} ${params?.collection}`)
  }
  const agent = {
    uploadBlob: async (bytes, opts) => {
      calls.push({ nsid: UPLOAD, size: bytes.length, encoding: opts?.encoding })
      return answer(`${UPLOAD} undefined`)
    },
    com: { atproto: { repo: { listRecords: method(LIST), describeRepo: method(DESCRIBE), putRecord: method(PUT) } } },
  }
  // `optional`: pairs whose answers may go unused (where a listing stops,
  // whether a post reaches the put or the upload, is what is being tested).
  // What no call took is taken out of `script`, so a row's script holds
  // only the answers its calls took.
  const finish = (optional = []) => {
    if (unscripted) fail(`services-post: a call had no answer scripted: ${unscripted}`)
    for (const key of optional) {
      const unused = left[key]?.length ?? 0
      if (!unused) continue
      script[key] = script[key].slice(0, script[key].length - unused)
      if (!script[key].length) delete script[key]
      delete left[key]
    }
    const spare = Object.entries(left).filter(([, answers]) => answers.length)
    if (spare.length) fail(`services-post: answers left unused: ${spare.map(([key]) => key).join(', ')}`)
    return calls
  }
  return { agent, finish }
}

function thrown(err) {
  if (err instanceof TypeError) return { type: true }
  const out = {}
  if (err.status !== undefined) out.status = err.status
  if (err.code !== undefined) out.code = err.code
  out.message = err.message
  return out
}

async function settle(run) {
  try {
    return { result: await run() }
  } catch (err) {
    if (String(err?.message).startsWith('unscripted')) throw err
    return { throws: thrown(err) }
  }
}

/* ---- foreign records ------------------------------------------------------------ */

// Other apps' records: what a host lists, and the odd rows a reader must survive.
const STAMPS = [
  '2026-10-18T10:00:00.000Z', '2026-10-17T23:30:00.000Z', '2026-10-24T23:30:00.000Z', '2026-10-25T00:30:00.000Z',
  '2026-10-25T01:30:00+01:00', '2026-03-29T00:30:00.000Z', '2026-10-18', 'not a date', '', 0,
]
const ARTISTS = ['Björk', 'Bjork', 'Autechre', '', null, 7, ['Low', 'Low'], { name: 'x' }]

function drawRecordValue(r) {
  if (r.chance(0.08)) return r.pick([null, 'text', 5, [1, 2], true])
  const value = { $type: r.pick(['app.bsky.feed.post', 'fm.teal.alpha.feed.play']) }
  if (r.chance(0.9)) value.createdAt = r.pick(STAMPS)
  if (r.chance(0.5)) value.playedTime = r.pick(STAMPS)
  if (r.chance(0.5)) value.artist = r.pick(ARTISTS)
  if (r.chance(0.4)) value.duration = r.pick([180, '240', 0, -5, 1.5, '', null, 'long'])
  if (r.chance(0.35)) value.embed = r.pick([{ $type: 'app.bsky.embed.external', external: { uri: 'https://x.test' } }, { $type: 'app.bsky.embed.images', images: [{ alt: 'a' }] }, null])
  if (r.chance(0.3)) value.langs = r.pick([['en'], ['en', 'fr'], []])
  return value
}

let serial = 0
function drawRow(r) {
  serial += 1
  if (r.chance(0.04)) return r.pick([5, 'row', true, [1]])
  const row = { uri: `at://${DID}/app.bsky.feed.post/3k${String(serial).padStart(4, '0')}`, cid: `bafy${serial}` }
  if (r.chance(0.92)) row.value = drawRecordValue(r)
  return row
}

const ERRORS = [
  { status: 500, message: 'Internal Server Error' },
  { status: 401, code: 'FRONTEND_SESSION_INVALID', message: 'Session expired' },
  { message: 'offline' },
  { status: 400, code: 'InvalidRequest', message: 'Could not find collection' },
]

// The pages of one listing: answers in turn, the last with no cursor (or an
// empty one), or failing part way; now and then a page a reader must survive.
function drawPages(r, collection, { most = 4, rows = 4, failing = 0.1, odd = 0.08 } = {}) {
  const pages = []
  const count = r.int(1, most)
  for (let n = 1; n <= count; n++) {
    if (r.chance(failing)) {
      pages.push({ error: r.pick(ERRORS) })
      return pages
    }
    const data = {}
    if (r.chance(odd)) {
      const records = r.pick([undefined, null, '', 0, false, [], 'ab', 'é😀', {}, 5, true, [null], [{ value: 1 }, null]])
      if (records !== undefined) data.records = records
    } else {
      data.records = Array.from({ length: r.int(0, rows) }, () => drawRow(r))
    }
    if (n < count) data.cursor = `c${n}`
    else if (r.chance(0.2)) data.cursor = ''
    pages.push(r.chance(0.03) ? { data: r.pick([null, undefined]) } : { data })
  }
  return pages.map((p) => ('data' in p && p.data === undefined ? {} : p))
}

const recordsOut = (res) => ({ records: res.records.map((v) => (v === undefined ? null : v)), capped: res.capped })

async function listRows(svc, fail, { times, seed }) {
  const r = random(401 + seed)
  const rows = []
  const run = async (collection, maxPages, pages) => {
    const script = pages.length ? { [`${LIST} ${collection}`]: pages } : {}
    const { agent, finish } = scriptedAgent(script, fail)
    const opts = maxPages === undefined ? undefined : { maxPages }
    const outcome = await settle(async () => recordsOut(await svc.listForeignRecords(agent, DID, collection, opts)))
    const row = { script, calls: finish([`${LIST} ${collection}`]), ...outcome }
    if (collection !== undefined) row.collection = collection
    if (maxPages !== undefined) row.maxPages = maxPages
    rows.push(row)
  }
  const page = (n, cursor) => ({ data: { records: [{ uri: `at://${DID}/app.bsky.feed.post/p${n}`, value: { n } }], ...(cursor ? { cursor } : {}) } })
  // 03 §5.7: more pages than the cap (the 40th still has a cursor) → 40 requests, capped; three → not capped.
  await run('app.bsky.feed.post', undefined, Array.from({ length: 40 }, (_, i) => page(i + 1, `c${i + 1}`)))
  await run('app.bsky.feed.post', undefined, [page(1, 'c1'), page(2, 'c2'), page(3)])
  // A cap of one, of none (one page is always read), and below none.
  await run('app.bsky.feed.post', 1, [page(1, 'c1')])
  await run('app.bsky.feed.post', 0, [page(1, 'c1')])
  await run('app.bsky.feed.post', -1, [page(1)])
  await run('app.bsky.feed.post', 2, [page(1, 'c1'), page(2)])
  // No collection: nothing read.
  await run('', undefined, [])
  await run(undefined, undefined, [])
  for (let n = 0; n < 50 * times; n++) {
    const collection = r.pick(['app.bsky.feed.post', 'fm.teal.alpha.feed.play'])
    const maxPages = r.chance(0.3) ? r.int(1, 3) : undefined
    await run(collection, maxPages, drawPages(r, collection, { most: maxPages ? maxPages + 1 : 4 }))
  }
  return rows
}

async function collectionRows(svc, fail) {
  const answers = [
    { data: { did: DID, handle: 'x.test', collections: ['app.bsky.feed.post', 'fm.teal.alpha.feed.play', 'to.atpota.tracker.number'] } },
    { data: { collections: [] } },
    { data: { handle: 'x.test' } },
    { data: { collections: null } },
    { data: null },
    {},
    { error: { status: 500, message: 'Internal Server Error' } },
    { error: { message: 'offline' } },
    { error: { status: 400, code: 'RepoNotFound', message: 'Could not find repo' } },
  ]
  const rows = []
  for (const answer of answers) {
    const script = { [`${DESCRIBE} undefined`]: [answer] }
    const { agent, finish } = scriptedAgent(script, fail)
    const result = await svc.listRepoCollections(agent, DID)
    rows.push({ script, calls: finish(), result })
  }
  return rows
}

const CONNECTIONS = [
  { collection: 'app.bsky.feed.post', metric: 'count' },
  { collection: 'app.bsky.feed.post' },
  { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }] },
  { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ path: 'langs', op: 'contains', equals: 'fr' }] },
  { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artist', dateField: 'playedTime' },
  { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artist' },
  { collection: 'fm.teal.alpha.feed.play', metric: 'sum', field: 'duration', dateField: 'playedTime' },
  { collection: 'fm.teal.alpha.feed.play', metric: 'sum', field: 'duration' },
  { collection: 'app.bsky.feed.post', metric: 'mystery' },
]

async function previewRows(svc, fail, { times, seed }) {
  const r = random(402 + seed)
  const rows = []
  const run = async (connection, scale, pages) => {
    const collection = connection?.collection
    const script = pages.length ? { [`${LIST} ${collection}`]: pages } : {}
    const { agent, finish } = scriptedAgent(script, fail)
    const outcome = await settle(async () => {
      const res = await svc.previewConnection(agent, DID, connection, scale)
      const entries = res.entries.map((e) => {
        if (e.rkey !== `conn-${e.value.date}`) fail(`services-post: an entry's rkey ${e.rkey}`)
        return { date: e.value.date, value: e.value.value }
      })
      return { records: res.records, entries, capped: res.capped }
    })
    const row = { scale, script, calls: finish([`${LIST} ${collection}`]), ...outcome }
    if (connection !== undefined) row.connection = connection
    rows.push(row)
  }
  // 03 §5.7: no collection → nothing read.
  await run(undefined, 0, [])
  await run(null, 0, [])
  await run({}, 0, [])
  await run({ collection: '', metric: 'count' }, 0, [])
  for (let n = 0; n < 30 * times; n++) {
    const connection = r.pick(CONNECTIONS)
    await run(connection, r.pick([0, 0, 1, 2]), drawPages(r, connection.collection, { most: 3, rows: 6, failing: 0.08, odd: 0.04 }))
  }
  return rows
}

// Records whose fields the condition builder lists: nested, listed, empty,
// long, and paths that localeCompare sorts unlike code units.
const SAMPLE_VALUES = [
  { $type: 'app.bsky.feed.post', text: 'Dry at last', createdAt: '2026-10-18T10:00:00.000Z', langs: ['en'] },
  { subjectURI: 'at://x', subjectid: 'a', track: { id: 1, name: '' }, track_id: 2, $type: 'x', Zebra: 'z', apple: 'a' },
  { text: '', reply: null, embed: { $type: 'app.bsky.embed.images', images: [{ alt: '', image: { size: 3 } }, { alt: 'b' }] } },
  { text: 'A long text that runs well past the forty units a preview keeps', 10: 'ten', 2: 'two', b: true, a: 0 },
  { '\u00e9': 'composed', e: 'plain', E: 'capital', 'e-': 'dash', 'e_': 'low', 'e\u0301x': 'decomposed' },
  { deep: { a: { b: { c: { d: { e: { f: 1 } } } } } }, list: [[1], 2], empty: {}, none: [] },
  { text: 'later wins', reply: { parent: { uri: 'at://p' } }, Text: 'case', '': 'empty key', 'a.b': 'dot' },
  { emoji: 'a' + '😀'.repeat(25), cjk: '日本語のテキスト'.repeat(4), n: 1.5, big: 12345678901234, neg: -0.25, t: false },
]

async function sampleRows(svc, fail, { times, seed }) {
  const r = random(403 + seed)
  const rows = []
  const run = async (collection, answer) => {
    const script = answer ? { [`${LIST} ${collection}`]: [answer] } : {}
    const { agent, finish } = scriptedAgent(script, fail)
    const result = await svc.fetchSampleFields(agent, DID, collection)
    // Two keys of one object that are one Swift string, which JSONDecoder refuses (the header).
    const clash = (v) => {
      if (!v || typeof v !== 'object') return false
      if (Array.isArray(v)) return v.some(clash)
      const own = Object.keys(v).map((k) => k.normalize('NFC'))
      return new Set(own).size !== own.length || Object.values(v).some(clash)
    }
    if (clash(answer)) fail('services-post: two keys of one object that are one Swift string')
    // A preview cut inside a surrogate pair keeps its first half, which a Swift string cannot hold (05 §2.0.1).
    if (result.fields.some((f) => /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/.test(f.preview))) fail('services-post: a preview cut inside a surrogate pair')
    rows.push({ collection, script, calls: finish(), result })
  }
  const page = (values) => ({ data: { records: values.map((value, i) => (value === undefined ? { uri: `at://${DID}/x/${i}` } : { uri: `at://${DID}/x/${i}`, value })) } })
  // 03 §5.7: the order of the paths, the throw.
  await run('app.bsky.feed.post', page([SAMPLE_VALUES[1]]))
  await run('app.bsky.feed.post', { error: { status: 500, message: 'Internal Server Error' } })
  // No collection: nothing read.
  await run('', null)
  // The first non-empty preview kept; the first record as the sample, or none.
  await run('app.bsky.feed.post', page([SAMPLE_VALUES[2], SAMPLE_VALUES[0], SAMPLE_VALUES[6]]))
  await run('app.bsky.feed.post', page([undefined, SAMPLE_VALUES[0]]))
  await run('app.bsky.feed.post', page([0, SAMPLE_VALUES[0]]))
  await run('app.bsky.feed.post', page([]))
  // Pages the JS cannot walk, and pages with nothing to walk.
  for (const records of [undefined, null, '', 'ab', {}, 5, true, [null], [{ value: 1 }, null], [5, 'x']]) {
    const data = records === undefined ? {} : { records }
    await run('app.bsky.feed.post', { data })
  }
  await run('app.bsky.feed.post', { data: null })
  await run('app.bsky.feed.post', {})
  for (let n = 0; n < 24 * times; n++) {
    const values = Array.from({ length: r.int(1, 4) }, () => (r.chance(0.7) ? r.pick(SAMPLE_VALUES) : drawRecordValue(r)))
    await run(r.pick(['app.bsky.feed.post', 'fm.teal.alpha.feed.play']), page(values))
  }
  return rows
}

/* ---- posts ----------------------------------------------------------------------- */

const MESSAGES = [
  'Hello world',
  '  Join me 🏃🏽‍♀️ go  ',
  '',
  '   ',
  ' Run done﻿\n',
  'Ran 5k',
  'x'.repeat(301),
  'word '.repeat(70),
  'y'.repeat(287),
  'z'.repeat(400),
  '🏃'.repeat(310),
  ('日本語 ' + '🏃🏽‍♀️ ').repeat(40),
  'a '.repeat(140) + 'b'.repeat(40),
  'Line one\n\nLine two',
]
const PEOPLE = [
  { did: 'did:plc:mira', handle: 'mira.test' },
  { did: 'did:plc:jonas', handle: 'jonas.test' },
  { did: 'did:plc:x', handle: '' },
  { did: '', handle: 'nodid.test' },
  { did: 'did:plc:long', handle: 'a-very-long-handle-for-the-budget.bsky.social' },
  { did: 'did:plc:wide', handle: 'émoji😀.test' },
]
const CARD = { uri: 'https://app.test/s?kind=challenge', title: 'Autumn kilometres', description: 'Join in' }
const EMBEDS = [
  undefined,
  { $type: 'app.bsky.embed.external', external: CARD },
  { $type: 'app.bsky.embed.external', external: { ...CARD, thumb: { $type: 'blob', ref: { $link: 'had' }, mimeType: 'image/png', size: 9 } } },
  { $type: 'app.bsky.embed.external', external: { ...CARD, thumb: null } },
  { $type: 'app.bsky.embed.external', external: { ...CARD, thumb: '' } },
  { $type: 'app.bsky.embed.external' },
  { $type: 'app.bsky.embed.external', external: 'ab' },
  { $type: 'app.bsky.embed.external', external: ['x', { y: 1 }] },
  { $type: 'app.bsky.embed.external', external: 5 },
  { $type: 'app.bsky.embed.external', external: 0 },
  {},
]
const IMAGES = [
  { status: 200, type: 'image/png', size: 10 * 1024 },
  { status: 200, type: 'image/jpeg', size: 1 },
  { status: 200, type: 'image/webp; q=1', size: 976 * 1024 },
  { status: 200, type: 'image/png', size: 976 * 1024 + 1 },
  { status: 200, type: 'image/png', size: 2 * 1024 * 1024 },
  { status: 200, type: 'image/png', size: 0 },
  { status: 200, size: 300 },
  { status: 200, type: '', size: 300 },
  { status: 200, type: 'text/html', size: 13 },
  { status: 200, type: 'IMAGE/PNG', size: 300 },
  { status: 200, type: 'image/', size: 300 },
  { status: 201, type: 'image/png', size: 300 },
  { status: 299, type: 'image/png', size: 300 },
  { status: 404, type: 'image/png', size: 300 },
  { status: 500, type: 'text/plain', size: 5 },
  { throws: true },
  { slow: true },
]
const BLOBS = [
  { data: { blob: { $type: 'blob', ref: { $link: 'bafkthumb' }, mimeType: 'image/png', size: 10240 } } },
  { data: {} },
  { data: { blob: null } },
  { data: null },
  { error: { status: 413, code: 'PayloadTooLarge', message: 'Too large' } },
  { error: { message: 'offline' } },
]
const PUTS = (rkeyLess) => [
  { data: { uri: `at://${DID}/${POST}/${rkeyLess}`, cid: 'bafypost' } },
  { data: { cid: 'bafyonly' } },
  { data: { uri: '', cid: '' } },
  { data: {} },
  { data: null },
  {},
  { error: { status: 400, code: 'InvalidRecord', message: 'Record does not match' } },
  { error: { status: 503, message: 'later' } },
  { error: { message: 'offline' } },
]

// A post's run: fetch answers from `image`, and setTimeout fires at once
// only for a `slow` image, whose fetch never answers.
async function withImage(image, fail, fn) {
  const realFetch = globalThis.fetch
  const realTimeout = globalThis.setTimeout
  const fetched = []
  globalThis.fetch = async (url) => {
    fetched.push(String(url))
    if (!image) fail(`services-post: ${url} was fetched where the row has no image`)
    if (image.throws) throw new TypeError('Failed to fetch')
    if (image.slow) return new Promise(() => {})
    if (image.type !== undefined && image.type !== image.type.trim()) fail(`services-post: an image type with spaces: ${JSON.stringify(image.type)}`)
    const headers = image.type === undefined ? {} : { 'content-type': image.type }
    return new Response(new Uint8Array(image.size), { status: image.status, headers })
  }
  globalThis.setTimeout = (fn, ms) => {
    if (ms !== 5000) fail(`services-post: a timer of ${ms} ms`)
    if (image?.slow) queueMicrotask(fn)
    return 0
  }
  try {
    return { fetched, outcome: await fn() }
  } finally {
    globalThis.fetch = realFetch
    globalThis.setTimeout = realTimeout
  }
}

// TIDs written as names (the header).
function namedTids(row, calls, tidSerial) {
  let text = JSON.stringify(row)
  const tids = []
  for (const call of calls) {
    if (call.nsid !== PUT) continue
    const tid = call.params.rkey
    if (!/^[2-7a-z]{13}$/.test(tid)) throw new Error(`services-post: ${tid} is not a TID`)
    tidSerial.n += 1
    const name = `tid${String(tidSerial.n).padStart(3, '0')}`
    text = text.split(tid).join(name)
    tids.push(name)
  }
  return { ...JSON.parse(text), tids }
}

async function postRows(svc, atClock, fail, fixtures, { times, seed }) {
  const r = random(404 + seed)
  const rows = []
  const tidSerial = { n: 0 }
  const run = async ({ did = DID, args, image, blob = BLOBS[0], put = PUTS('made')[0] }) => {
    const script = { [`${UPLOAD} undefined`]: [blob], [`${PUT} ${POST}`]: [put] }
    const { agent, finish } = scriptedAgent(script, fail)
    const { fetched, outcome } = await withImage(image, fail, () => atClock(NOW, () => settle(() => svc.sendComposedPost(agent, did, args))))
    const calls = finish([`${UPLOAD} undefined`, `${PUT} ${POST}`])
    const row = { args, script, fetched, calls, ...outcome }
    if (did !== DID) row.did = did
    if (fetched.length) row.image = image
    rows.push(namedTids(row, calls, tidSerial))
  }
  const tidy = (args) => JSON.parse(JSON.stringify(args))
  // 03 §5.8: the mention line and its facets (one mention dropped), the bare post, the budget.
  await run({ args: tidy({ message: '  Join me 🏃🏽‍♀️ go  ', mentions: [PEOPLE[0], PEOPLE[1], PEOPLE[2]] }) })
  await run({ args: tidy({ message: 'Hello world' }) })
  await run({ args: tidy({ message: 'x'.repeat(400), mentions: [PEOPLE[0], PEOPLE[1]] }) })
  await run({ args: tidy({ message: 'y'.repeat(287), mentions: [PEOPLE[0]] }) })
  await run({ args: tidy({ message: 'z'.repeat(400) }) })
  // scripts/check-sharing.mjs: a challenge's invite with an emoji added, whose OG image is a page.
  await run({ args: tidy(fixtures.invite), image: IMAGES[8] })
  // 03 §5.8: the OG thumb. Not an image, too large, uploaded, slow; then 03 §2.8.4's other
  // branches: an answer that is not ok (404, 500), a fetch that throws, an empty type (a PNG).
  for (const image of [IMAGES[8], IMAGES[4], IMAGES[0], IMAGES[16], IMAGES[13], IMAGES[14], IMAGES[15], IMAGES[7]]) {
    await run({ args: tidy({ message: 'Ran 5k', embed: EMBEDS[1], ogImageUrl: OG }), image })
  }
  // The thumb spread into a card's external that is a string, a list or a number, as JS spreads one.
  for (const embed of [EMBEDS[6], EMBEDS[7], EMBEDS[8]]) await run({ args: tidy({ message: 'Ran 5k', embed, ogImageUrl: OG }), image: IMAGES[0] })
  // Mentions that would leave less than 60: the message keeps 60.
  await run({ args: tidy({ message: 'm'.repeat(100), mentions: Array(6).fill(PEOPLE[4]) }) })
  // Nothing to post; no account (the image is still fetched first).
  await run({ args: tidy({ message: '   ' }) })
  await run({ args: tidy({ message: '', mentions: [PEOPLE[2], PEOPLE[3]] }) })
  await run({ did: '', args: tidy({ message: 'Ran 5k', embed: EMBEDS[1], ogImageUrl: OG }), image: IMAGES[0] })
  for (let n = 0; n < 60 * times; n++) {
    const mentions = r.chance(0.5) ? Array.from({ length: r.int(1, 4) }, () => r.pick(PEOPLE)) : undefined
    const embed = r.chance(0.7) ? r.pick(EMBEDS) : undefined
    const args = { message: r.pick(MESSAGES) }
    if (mentions) args.mentions = mentions
    if (embed) args.embed = embed
    if (r.chance(0.6)) args.ogImageUrl = OG
    if (r.chance(0.3)) args.langs = r.pick([[], ['en'], ['en', 'fr']])
    const did = r.chance(0.04) ? '' : DID
    await run({ did, args: tidy(args), image: r.pick(IMAGES), blob: r.pick(BLOBS), put: r.pick(PUTS(r.pick(['made', 'other']))) })
  }
  return rows
}

async function createRows(svc, richtext, atClock, fail) {
  const rows = []
  const tidSerial = { n: 500 }
  const { facets } = richtext.buildRichText([{ text: 'Hi ' }, { text: '@mira.test', mention: 'did:plc:mira' }, ' ', { text: '#run', tag: '#run' }, { text: ' x', link: 'https://x.test' }])
  const cases = [
    { args: { text: 'Hello' } },
    { args: { text: '  Hello\n' } },
    { args: { text: '   ' } },
    { args: { text: '' } },
    { did: '', args: { text: 'Hello' } },
    { args: { text: 'Hi @mira.test #run x', facets, langs: ['en', 'fr'] } },
    { args: { text: 'Hello', facets: [], langs: [] } },
    { args: { text: 'Hello', embed: {} } },
    { args: { text: 'Hello', embed: { $type: 'app.bsky.embed.external', external: CARD } } },
  ]
  for (const [n, c] of cases.entries()) {
    for (const answer of n === 0 ? PUTS('made') : [PUTS('made')[0]]) {
      const did = c.did ?? DID
      const script = { [`${PUT} ${POST}`]: [answer] }
      const { agent, finish } = scriptedAgent(script, fail)
      const outcome = await atClock(NOW, () => settle(() => svc.createBskyPost(agent, did, c.args)))
      const calls = finish([`${PUT} ${POST}`])
      const row = { args: c.args, script, calls, ...outcome }
      if (did !== DID) row.did = did
      rows.push(namedTids(row, calls, tidSerial))
    }
  }
  return rows
}

/* ---- the fixtures ------------------------------------------------------------------ */

async function buildConnection(load, fail, opts) {
  const svc = await load('src/services/connectionService.js')
  serial = 0
  return {
    about:
      'connectionService.js over an agent that answers from a script (ios/Tools/trackerkit-data/services-post.mjs has the whole shape). A script maps "<nsid> <collection>" to the answers that pair gives in turn: { data } or { error: { status, code, message } }. A call is the object the service handed the agent. A record the JS read as undefined is written null. throws is the error\'s status, code and message, or { type: true } where the JS throws a TypeError reading the answer. Key order is the JS\'s throughout.',
    did: DID,
    lists: await listRows(svc, fail, opts),
    collections: await collectionRows(svc, fail),
    previews: await previewRows(svc, fail, opts),
    samples: await sampleRows(svc, fail, opts),
  }
}

async function inviteArgs(load) {
  const { buildFixture, ARTBOARD_NOW, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
  const T = await load('src/utils/shareText.js')
  const fx = buildFixture(PREVIEW_DID, new Date(ARTBOARD_NOW), { variant: 'dashboards' })
  const autumn = fx.snapshot.challenges.find((c) => c.value.name === 'Autumn kilometres')
  const session = { did: PREVIEW_DID, handle: 'alexrivera.bsky.social' }
  const p = T.challengeInvitePayload({ challenge: autumn, mentions: [{ did: 'did:plc:mira7okafor7fixturez', handle: 'mira.test' }, { did: 'did:plc:jonas', handle: 'jonas.test' }], session })
  const absolute = (url) => (url.startsWith('/') ? `https://app.test${url}` : url)
  return { message: `${p.message} 🏃🏽‍♀️ go`, mentions: p.mentions, embed: p.embed, ogImageUrl: absolute(p.ogImageUrl) }
}

async function buildPost(load, atClock, fail, opts) {
  const svc = await load('src/services/postService.js')
  const richtext = await load('src/utils/richtext.js')
  const fixtures = { invite: await inviteArgs(load) }
  return {
    about:
      'postService.js over an agent that answers from a script and a fetch that answers from the row (ios/Tools/trackerkit-data/services-post.mjs has the whole shape). A call is { nsid, params } (an upload { nsid: "uploadBlob", size, encoding }); image is what fetching the OG image answers ({ status, type, size }, { throws }, or { slow }: no answer within the five seconds); tids are the TIDs drawn, by name; throws is the error\'s status, code and message.',
    did: DID,
    now: NOW,
    posts: await postRows(svc, atClock, fail, fixtures, opts),
    creates: await createRows(svc, richtext, atClock, fail),
  }
}

export default function register({ fixture, load, atClock, fail, LONDON }) {
  fixture('js-services-post-connection', () => buildConnection(load, fail, { times: 1, seed: 0 }), { zone: LONDON, depth: 2 })
  fixture('js-services-post', () => buildPost(load, atClock, fail, { times: 1, seed: 0 }), { zone: LONDON, depth: 2 })
}

/**
 * A larger comparison than the committed ones: the same lists, with `times`
 * as many drawn reads and posts, from seeds moved on by `seed`. Nothing here
 * writes a file. A script outside the repo imports this with `load` (an
 * import by repo path) and `atClock`, writes the answers as
 * `js-services-post-connection.json` and `js-services-post.json` into a
 * scratch folder, and runs ConnectionServiceTests and PostServiceTests with
 * TRACKERKIT_SERVICES_POST_FIXTURES naming that folder.
 */
export async function build({ load, atClock, fail, times = 1, seed = 0 }) {
  return {
    connection: await buildConnection(load, fail, { times, seed }),
    post: await buildPost(load, atClock, fail, { times, seed }),
  }
}

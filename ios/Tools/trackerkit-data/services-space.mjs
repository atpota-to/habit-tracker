// F-services-space (03 §2.8.2, §5.6; unit 3e of K3.2): what spaceService.js
// does over the network, so Services/SpaceService.swift is checked against
// it. Each function is run as it is, against an agent that answers from a
// script and keeps every call it is made, a backend client whose readSpace
// answers from the row, and a localStorage kept in a Map.
//
//   js-services-space.json
//     did, now     the account every call names, and the moment the clock is pinned to
//     probes       probeSupport(oauthClient, { force }) in sequences, each starting from a reset
//                  cache: `storage` (the text of tracker-spaces-support before the first step; absent:
//                  none) and `steps`. A step is `{ do: "probe", at, agent, capabilities, force, script,
//                  calls, result, storage }` (agent false: oauthClient has no agent; capabilities
//                  absent: undefined; result `{ supported, reason, error }`, reason and error absent
//                  where the JS has null or none; storage the text afterwards, absent: none),
//                  `{ do: "store", text }` (the text written behind the service's back; absent: removed)
//                  or `{ do: "reset" }` (resetSupportCache)
//     lists        listSpaces, listMembers, listSpaceRecords, getSpace, getSpaceRecord: `call`, `args`,
//                  `script`, `calls`, `result` or `throws`
//     writes       createSpace, updateSpace, deleteSpace, putMember, removeMember, putSpaceRecord,
//                  deleteSpaceRecord, ensurePersonalSpace, createGroupSpace, writeSpaceDescriptor:
//                  `call`, `args`, `script`, `tids` (the TIDs it drew, in order), `calls`, `result`
//                  or `throws`
//     loads        loadSpaceTrackers (`held`: absent, no onError; else what onError answers for
//                  each substrate, [] for one it does not name; `errored`, each onError call),
//                  loadSpaceEntriesByTracker, loadSpaceFolders, loadSpaceBundle: `call`, `script`,
//                  `calls`, `result` or `throws`
//     reads        loadSpaceLabel(oauthClient, space), loadSpaceChallengeField(oauthClient, space,
//                  substrate): `call`, `substrate` (absent: undefined), `answer` (what readSpace
//                  resolved: `{ data }`, data absent where it resolved undefined; or `{ error }`),
//                  `read` (what readSpace was asked: `{ space, collections, dids? }`), `result` or
//                  `throws`
//     own          isOwnSpace(spaceUri, did): `uri`, `did`, `result`
//
// A script is `{ "<nsid> <collection>": [answer, …] }` (`… undefined` for a
// call that names no collection): each answer is `{ data }` (absent: the
// proxy sent none) or `{ error: { status, code, message } }`, thrown as
// oauth-client-backend.js#_failure throws one. A call is `{ nsid, params }`,
// the object the service handed the agent. `throws` is `{ status, code,
// message }` as the error had them.
//
// A record the loaders answer is written as the port holds it (`held`):
// `{ uri, rkey, cid, substrate, space, value }`, `cid` only when it is text
// and not empty, `value` `{}` where the JS has none or one that is no
// object. A listSpaceRecords row is `{ uri, cid, rkey, did, space,
// collection, value }`, `value` absent where the JS has null. A record read
// across members is the backend's row as it came.
//
// A TID is the clock and the process's random clock id, so each one drawn
// is written as a name of its own (`tid001` …), which the Swift test's
// IDSource hands out in its place.
//
// Left out on purpose, and the exporter stops if one slips in (the port
// reads each as Net/BFF/AtprotoOutputs.swift or BFFModels.swift says, which
// no host or backend sends):
// - a listed row with no rkey or an rkey that is not text or empty, a row
//   collection, cid or space uri that is not text, a member with no did, and
//   a cursor that is not text (the JS builds a URI with "undefined" in it,
//   or pages on with a number);
// - an answer's data that is not an object where the service hands it back
//   (createSpace's uri, putSpaceRecord's and getSpace's data);
// - a row read across members with no did, collection, rkey or uri, members
//   that are not a list of text, and records that are not a list of objects;
// - a substrate that names a key every JS object has (`constructor`,
//   `__proto__`), and an entry whose tracker does (`byTracker[t] ||= []`
//   finds the inherited one);
// - a descriptor name or description cut inside a surrogate pair (the JS
//   keeps the first half, which a Swift string cannot hold:
//   JSText.utf16Prefix drops it; SpaceServiceTests holds that case).
//
// Every scenario is on a list or drawn from a seeded generator (mulberry32),
// so a second run writes the same bytes. The Swift suite that reads this is
// SpaceServiceTests (SpaceServiceTests+Differential.swift).

const DID = 'did:plc:svc'
const NOW = '2026-10-18T19:20:00.000Z'
const NOW_MS = Date.parse(NOW)
const HOUR = 60 * 60 * 1000
const NS = 'to.atpota.tracker'
const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const GROUP = `at://${DID}/space/${NS}.group/3kgrp`
const PERSONAL = `at://${DID}/space/${NS}.personal/self`
const MIRA = 'did:plc:mira'
const KEY = 'tracker-spaces-support'

const LIST_SPACES = 'com.atproto.space.listSpaces'
const S_PUT = 'com.atproto.space.putRecord'
const S_DELETE = 'com.atproto.space.deleteRecord'
const S_GET = 'com.atproto.space.getRecord'
const S_LIST = 'com.atproto.space.listRecords'
const CREATE = 'com.atproto.simplespace.createSpace'
const UPDATE = 'com.atproto.simplespace.updateSpace'
const DELETE_SPACE = 'com.atproto.simplespace.deleteSpace'
const GET_SPACE = 'com.atproto.simplespace.getSpace'
const PUT_MEMBER = 'com.atproto.simplespace.putMember'
const REMOVE_MEMBER = 'com.atproto.simplespace.removeMember'
const LIST_MEMBERS = 'com.atproto.simplespace.listMembers'

const C = (name) => `${NS}.${name}`
const ORDERED = [...SUBSTRATES, 'entry', 'folder', 'challenge', 'challengeParticipant'].map(C)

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
const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v)
const PROTO_KEYS = new Set(Object.getOwnPropertyNames(Object.prototype))

/* ---- the agent and the client ----------------------------------------------- */

function failure(answer) {
  const err = new Error(answer.error.message)
  if ('code' in answer.error) err.code = answer.error.code
  if ('status' in answer.error) err.status = answer.error.status
  return err
}

// An agent with the shape oauth-client-backend.js#_buildAgent gives one:
// each method resolves `{ data }` or throws. It answers from `script` and
// keeps each call's arguments as they were when it was made.
function scriptedAgent(script, fail, { lenient = false } = {}) {
  const left = Object.fromEntries(Object.entries(script).map(([key, answers]) => [key, [...answers]]))
  const calls = []
  let unscripted = null
  const method = (nsid) => async (params) => {
    calls.push({ nsid, params: copy(params) })
    const key = `${nsid} ${params?.collection}`
    const answer = left[key]?.shift()
    if (!answer) {
      unscripted ||= key
      throw new Error(`unscripted ${key}`)
    }
    if (answer.error) throw failure(answer)
    return { data: copy(answer.data) }
  }
  const agent = {
    com: {
      atproto: {
        space: {
          listSpaces: method(LIST_SPACES),
          putRecord: method(S_PUT),
          deleteRecord: method(S_DELETE),
          getRecord: method(S_GET),
          listRecords: method(S_LIST),
        },
        simplespace: {
          createSpace: method(CREATE),
          updateSpace: method(UPDATE),
          deleteSpace: method(DELETE_SPACE),
          getSpace: method(GET_SPACE),
          putMember: method(PUT_MEMBER),
          removeMember: method(REMOVE_MEMBER),
          listMembers: method(LIST_MEMBERS),
        },
      },
    },
  }
  const finish = () => {
    if (unscripted) fail(`services-space: a call had no answer scripted: ${unscripted}`)
    const spare = Object.entries(left).filter(([, answers]) => answers.length)
    if (spare.length && !lenient) fail(`services-space: answers left unused: ${spare.map(([key]) => key).join(', ')}`)
    return calls
  }
  return { agent, finish }
}

// A backend client whose readSpace answers `answer` once and keeps what it
// was asked (oauth-client-backend.js#readSpace resolves the reply's `data`).
function readingClient(answer) {
  const reads = []
  const client = {
    async readSpace(space, collections, opts = {}) {
      reads.push({ space, collections: copy(collections), ...(opts.dids ? { dids: copy(opts.dids) } : {}) })
      if (reads.length > 1) throw new Error('unscripted readSpace')
      if (answer.error) throw failure(answer)
      return copy(answer.data)
    },
  }
  return { client, reads }
}

/* ---- localStorage ------------------------------------------------------------ */

function storage() {
  const map = new Map()
  return {
    getItem: (k) => (map.has(k) ? map.get(k) : null),
    setItem: (k, v) => map.set(k, String(v)),
    removeItem: (k) => map.delete(k),
    clear: () => map.clear(),
  }
}

/* ---- what is written --------------------------------------------------------- */

function held(record) {
  if (typeof record?.uri !== 'string' || !record.uri) throw new Error(`services-space: a record has no uri: ${JSON.stringify(record)}`)
  const out = { uri: record.uri, rkey: record.rkey }
  if (typeof record.cid === 'string' && record.cid) out.cid = record.cid
  if (record.substrate !== undefined) out.substrate = record.substrate
  if (record.space !== undefined) out.space = record.space
  out.value = isObject(record.value) ? record.value : {}
  return out
}

function spaceRow(record) {
  const out = { uri: record.uri }
  if (typeof record.cid === 'string' && record.cid) out.cid = record.cid
  Object.assign(out, { rkey: record.rkey, did: record.did, space: record.space, collection: record.collection })
  if (record.value !== null) out.value = record.value
  return out
}

function thrown(err) {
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
    if (err instanceof TypeError) throw err
    return { throws: thrown(err) }
  }
}

// Each TID a run drew, as found in its calls, replaced everywhere in the
// row by a name of its own.
function named(row, drawn, fail, counter) {
  let text = JSON.stringify(row)
  const tids = drawn.map((tid) => {
    counter.n += 1
    const name = `tid${String(counter.n).padStart(3, '0')}`
    if (!/^[2-7a-z]{13}$/.test(tid)) fail(`services-space: ${tid} is not a TID`)
    text = text.split(tid).join(name)
    return name
  })
  return { ...JSON.parse(text), tids }
}

/* ---- the draws ------------------------------------------------------------------ */

const STAMPS = ['2026-10-18T10:00:00.000Z', '2026-10-18T09:00:00.000Z', '2026-10-17T23:59:59.999Z', '', null, 0, 5, '2026']
const DAYS = ['2026-10-18', '2026-10-17', '2026-10-19', '', null, 7]
const T_A = `${GROUP}/${DID}/${C('number')}/3kaaa`
const T_B = `${GROUP}/${DID}/${C('list')}/3kbbb`
const TRACKER_REFS = [T_A, T_A, T_B, `at://${DID}/${C('time')}/3kccc`, '', null, 5, 0, true, false, { a: 1 }, [1, 2], [], 'x', `${T_A} `]
const ERRORS = [
  { status: 500, code: 'InternalServerError', message: 'Internal Server Error' },
  { status: 400, code: 'InvalidRequest', message: 'Space not found' },
  { message: 'fetch failed' },
  { status: 401, code: 'OAUTH_SESSION_MISSING', message: 'OAuth session not found' },
]

function drawValue(r, collection) {
  if (r.chance(0.12)) return r.pick([undefined, null, 'text', [1, 2], 7, {}])
  const value = {}
  if (r.chance(0.6)) value.name = r.pick(['Run', 'Read', 'Café', '', null])
  if (r.chance(0.45)) value.updatedAt = r.pick(STAMPS)
  if (r.chance(0.7)) value.createdAt = r.pick(STAMPS)
  if (collection === C('entry') || collection === C('challengeParticipant')) {
    if (r.chance(0.85)) value.date = r.pick(DAYS)
    if (r.chance(0.9)) value.tracker = r.pick(TRACKER_REFS)
  }
  if (r.chance(0.1)) value.future = { nested: [1, { b: null }] }
  return value
}

let serial = 0
function drawRow(r, collection) {
  serial += 1
  const row = { rkey: `3k${String(serial).padStart(4, '0')}` }
  if (r.chance(0.8)) row.cid = r.pick(['bafyrow', `bafy${serial}`, '', 5, null])
  if (r.chance(0.15)) row.collection = r.pick(['', C('other'), collection])
  const value = drawValue(r, collection)
  if (value !== undefined || r.chance(0.5)) row.value = value
  return row
}

// A collection's pages: 1 to `most`, each 0 to `most` rows, every page but the last
// with a cursor. With `failAt` the page there (or the last one, when there
// are fewer) fails instead. The last page's cursor may be the empty string,
// which ends the paging as none does.
function drawPages(r, collection, failAt = null, most = 3) {
  const pages = []
  const count = failAt === null ? r.int(1, most) : Math.min(failAt, most - 1) + 1
  for (let i = 0; i < count; i++) {
    if (failAt !== null && i === count - 1) {
      pages.push({ error: r.pick(ERRORS) })
      break
    }
    const rows = Array.from({ length: r.int(0, most) }, () => drawRow(r, collection))
    const data = { records: rows }
    if (i < count - 1) data.cursor = `c${serial}-${i}`
    else if (r.chance(0.2)) data.cursor = ''
    pages.push(i === count - 1 && rows.length === 0 && r.chance(0.2) ? {} : { data })
  }
  return pages
}

function check(script, fail) {
  for (const [key, answers] of Object.entries(script)) {
    for (const answer of answers) {
      const data = answer.data
      if (!isObject(data)) continue
      if ('cursor' in data && typeof data.cursor !== 'string') fail(`services-space: ${key} has a cursor that is not text`)
      for (const row of data.records || []) {
        if (typeof row.rkey !== 'string' || !row.rkey) fail(`services-space: ${key} has a row with no rkey`)
        if ('collection' in row && typeof row.collection !== 'string') fail(`services-space: ${key} has a row collection that is not text`)
        const t = row.value?.tracker
        if (typeof t === 'string' && PROTO_KEYS.has(t)) fail(`services-space: ${key} has a tracker named ${t}`)
      }
      for (const m of data.members || []) if (typeof m?.did !== 'string' || !m.did) fail(`services-space: ${key} has a member with no did`)
      for (const s of data.spaces || []) if (s && 'uri' in s && s.uri && typeof s.uri !== 'string') fail(`services-space: ${key} has a uri that is not text`)
    }
  }
}

/* ---- probes ------------------------------------------------------------------ */

const AT = (hoursBefore) => new Date(NOW_MS - hoursBefore * HOUR).toISOString()
const OK_SPACES = { data: { spaces: [] } }
const ERR = (status, code, message) => ({ error: { ...(status === undefined ? {} : { status }), ...(code === undefined ? {} : { code }), message } })

const PROBE_ERRORS = [
  ERR(404, undefined, 'Not Found'),
  ERR(501, undefined, 'Not Implemented'),
  ERR(400, 'MethodNotImplemented', 'Method Not Implemented'),
  ERR(400, 'InvalidRequest', 'Bad request'),
  ERR(400, 'XRPCNotSupported', 'nope'),
  ERR(400, 'NotImplemented', 'nope'),
  ERR(400, 'SpaceNotFound', 'Unknown XRPC method: com.atproto.space.listSpaces'),
  ERR(400, undefined, 'Unknown method com.atproto.space.listSpaces'),
  ERR(502, undefined, 'unknown Xrpc METHOD here'),
  ERR(500, undefined, 'Spaces are UNSUPPORTED on this host'),
  ERR(400, undefined, 'unknown  method'),
  ERR(400, undefined, 'unknownmethod'),
  ERR(400, undefined, 'unſupported'),
  ERR(400, undefined, 'unKnown method'),
  ERR(400, undefined, 'not implemented'),
  ERR(503, undefined, 'Service Unavailable'),
  ERR(401, 'FRONTEND_SESSION_INVALID', 'Invalid or expired session'),
  ERR(undefined, undefined, 'fetch failed'),
  ERR(undefined, undefined, 'The network connection was lost.'),
  ERR(500, 'methodnotimplemented', 'Internal Server Error'),
  ERR(429, undefined, ''),
  ERR(403, 'Forbidden', 'Not implemented for this scope'),
]

const STORED = [
  undefined, '', 'null', 'garbage', '{"v":true}', '{"v":true,"at":0}', `{"v":false,"at":${NOW_MS - 23 * HOUR}}`,
  `{"v":false,"at":${NOW_MS - 25 * HOUR}}`, '{"v":false}', `{"v":false,"at":"${NOW_MS - HOUR}"}`, '{"v":false,"at":"abc"}',
  '{"v":false,"at":null}', `{"v":false,"at":[${NOW_MS - HOUR}]}`, '{"v":false,"at":true}', '{"v":"true"}', '{"v":1}', '[true]', 'true',
  `{"v":false,"at":${NOW_MS + 5 * HOUR}}`, `{"v":false,"at":${NOW_MS - 24 * HOUR}}`, `{"v":false,"at":${NOW_MS - 24 * HOUR + 1}}`,
  '{"v":false,"v":true}', '{"v":true,"v":false}', '{"v":false,"at":1e400}', '{"v":false,"at":-5}', `{"v":false,"at":" ${NOW_MS} "}`,
  '{"v":false,"at":"0x10"}', `{"v":false,"at":${NOW_MS - HOUR + 0.5}}`, '{"v":null}', '{"v":false,"at":{}}', '{"v":false,"at":0}',
]

const CAPS = [{ spaces: true }, { spaces: false }, { spaces: 'true' }, {}, undefined, { spaces: 1 }]

function probeSequences() {
  const seqs = []
  // The gates: no agent, or no spaces capability: no request, whatever is stored.
  for (const caps of CAPS) {
    for (const agent of [true, false]) {
      if (caps?.spaces === true && agent) continue
      seqs.push({ storage: '{"v":true}', steps: [{ do: 'probe', at: NOW, agent, capabilities: caps, force: false, script: {} }] })
    }
  }
  // Every stored text, read once and then probed with force.
  for (const text of STORED) {
    seqs.push({
      storage: text,
      steps: [
        { do: 'probe', at: NOW, agent: true, capabilities: { spaces: true }, force: false, script: { [`${LIST_SPACES} undefined`]: [OK_SPACES] } },
        { do: 'probe', at: NOW, agent: true, capabilities: { spaces: true }, force: true, script: { [`${LIST_SPACES} undefined`]: [ERR(503, undefined, 'later')] } },
      ],
    })
  }
  // Every probe error, with force and nothing stored.
  for (const answer of PROBE_ERRORS) {
    seqs.push({ steps: [{ do: 'probe', at: NOW, agent: true, capabilities: { spaces: true }, force: true, script: { [`${LIST_SPACES} undefined`]: [answer] } }] })
  }
  // Memory: once set it holds, whatever the device's text and the clock do,
  // until a reset.
  const probe = (at, force, answer) => ({
    do: 'probe', at, agent: true, capabilities: { spaces: true }, force, script: answer ? { [`${LIST_SPACES} undefined`]: [answer] } : {},
  })
  seqs.push({ steps: [probe(NOW, false, ERR(501, undefined, 'x')), probe(AT(-30), false), { do: 'store', text: '{"v":true}' }, probe(AT(-60), false),
    { do: 'reset' }, probe(AT(-61), false, OK_SPACES), { do: 'store' }, probe(AT(-500), false)] })
  seqs.push({ storage: `{"v":false,"at":${NOW_MS - 23 * HOUR}}`, steps: [probe(NOW, false), probe(AT(-2), false), { do: 'store' }, probe(AT(-3), false),
    { do: 'reset' }, probe(AT(-3), false, ERR(503, undefined, 'later')), probe(AT(-3), false, OK_SPACES)] })
  seqs.push({ storage: `{"v":false,"at":${NOW_MS - 23 * HOUR}}`, steps: [probe(AT(-2), false, ERR(404, undefined, 'gone')), probe(AT(-2), true, OK_SPACES),
    probe(AT(-2), false), { do: 'store', text: 'garbage' }, probe(AT(-2), false)] })
  seqs.push({ steps: [probe(NOW, false, ERR(undefined, undefined, 'fetch failed')), { do: 'store', text: '{"v":false}' },
    probe(NOW, false, OK_SPACES), { do: 'store', text: `{"v":false,"at":${NOW_MS}}` }, probe(NOW, false)] })
  return seqs
}

/* ---- lists and writes ---------------------------------------------------------- */

async function listRows(svc, fail, { times, seed }) {
  const rows = []
  const run = async (call, args, script, go) => {
    check(script, fail)
    const { agent, finish } = scriptedAgent(script, fail)
    const outcome = await settle(() => go(agent))
    rows.push({ call, args, script, calls: finish(), ...outcome })
  }
  // listSpaces: the type, rows with and without a uri, pages.
  for (const type of [undefined, '', `${NS}.group`]) {
    const pages = [
      { data: { spaces: [{ uri: GROUP }, { uri: '' }, {}, null, { uri: PERSONAL, extra: 1 }], cursor: 'c1' } },
      { data: { spaces: [{ uri: `at://${MIRA}/space/${NS}.group/3kmira` }], cursor: '' } },
    ]
    await run('listSpaces', type === undefined ? {} : { type }, { [`${LIST_SPACES} undefined`]: pages }, (a) => svc.listSpaces(a, type === undefined ? {} : { type }))
  }
  await run('listSpaces', {}, { [`${LIST_SPACES} undefined`]: [{}] }, (a) => svc.listSpaces(a))
  await run('listSpaces', {}, { [`${LIST_SPACES} undefined`]: [{ data: { spaces: [{ uri: GROUP }], cursor: 'c' } }, ERR(500, undefined, 'boom')] }, (a) => svc.listSpaces(a))
  // listMembers.
  const memberPages = [
    { data: { members: [{ did: DID, read: true, write: true }, { did: MIRA, read: 1, write: 0 }, { did: 'did:plc:b', read: 'yes' }], cursor: 'm1' } },
    { data: { members: [{ did: 'did:plc:c', read: null, write: false, extra: [1] }] } },
  ]
  await run('listMembers', { space: GROUP }, { [`${LIST_MEMBERS} undefined`]: memberPages }, (a) => svc.listMembers(a, GROUP))
  await run('listMembers', { space: GROUP }, { [`${LIST_MEMBERS} undefined`]: [{ data: { members: null } }] }, (a) => svc.listMembers(a, GROUP))
  await run('listMembers', { space: GROUP }, { [`${LIST_MEMBERS} undefined`]: [ERR(400, 'SpaceNotFound', 'no')] }, (a) => svc.listMembers(a, GROUP))
  // getSpace and getSpaceRecord.
  for (const answer of [{ data: { uri: GROUP, readPolicy: { $type: 'x' } } }, {}, { data: null }, ERR(400, 'SpaceNotFound', 'no')]) {
    await run('getSpace', { space: GROUP }, { [`${GET_SPACE} undefined`]: [answer] }, (a) => svc.getSpace(a, GROUP))
    await run('getSpaceRecord', { space: GROUP, did: DID, collection: C('folder'), rkey: '3k' }, { [`${S_GET} ${C('folder')}`]: [answer] },
      (a) => svc.getSpaceRecord(a, GROUP, DID, C('folder'), '3k'))
  }
  // listSpaceRecords: 03 §5.6's row, then drawn pages.
  const vector = { data: { records: [{ rkey: '3k', cid: 'c', value: { a: 1 } }, { rkey: '3l', cid: 'd' }] } }
  await run('listSpaceRecords', { space: GROUP, did: 'did:plc:b', collection: C('entry') }, { [`${S_LIST} ${C('entry')}`]: [vector] },
    (a) => svc.listSpaceRecords(a, GROUP, 'did:plc:b', C('entry')).then((list) => list.map(spaceRow)))
  const r = random(seed + 11)
  for (let i = 0; i < 10 * times; i++) {
    const collection = r.pick([C('entry'), C('number'), C('folder'), C('challenge')])
    const space = r.pick([GROUP, PERSONAL])
    const pages = drawPages(r, collection, r.chance(0.2) ? r.int(0, 2) : null)
    await run('listSpaceRecords', { space, did: DID, collection }, { [`${S_LIST} ${collection}`]: pages },
      (a) => svc.listSpaceRecords(a, space, DID, collection).then((list) => list.map(spaceRow)))
  }
  return rows
}

async function writeRows(svc, atClock, fail) {
  const rows = []
  const counter = { n: 0 }
  const run = async (call, args, script, go, drawnFrom) => {
    check(script, fail)
    const { agent, finish } = scriptedAgent(script, fail)
    const outcome = await atClock(NOW, () => settle(() => go(agent)))
    const calls = finish()
    const row = { call, args, script, calls, ...outcome }
    rows.push(named(row, drawnFrom(calls), fail, counter))
  }
  const none = () => []
  const ok = { data: {} }
  const created = (uri) => ({ data: { uri } })

  // createSpace: the body's defaults, the skey and the uri answered.
  const policy = { $type: 'com.atproto.simplespace.defs#publicPolicy' }
  const allow = { $type: 'com.atproto.simplespace.defs#allowList', allowed: ['did:web:app'] }
  for (const [opts, answer] of [
    [{}, created(GROUP)], [{ skey: '3kgrp' }, created(GROUP)], [{ skey: '' }, ok], [{ readPolicy: policy, appAccess: allow }, created('')],
    [{ writePolicy: {} }, { data: null }], [{ skey: 'self' }, ERR(400, 'SpaceAlreadyExists', 'Space already exists')],
  ]) {
    await run('createSpace', { type: `${NS}.group`, ...opts }, { [`${CREATE} undefined`]: [answer] }, (a) => svc.createSpace(a, `${NS}.group`, opts), none)
  }
  // updateSpace: only the policies given.
  for (const opts of [{}, { readPolicy: policy }, { writePolicy: {}, appAccess: allow }, { readPolicy: policy, writePolicy: policy, appAccess: allow }]) {
    await run('updateSpace', { space: GROUP, ...opts }, { [`${UPDATE} undefined`]: [ok] }, (a) => svc.updateSpace(a, GROUP, opts), none)
  }
  await run('updateSpace', { space: GROUP }, { [`${UPDATE} undefined`]: [ERR(403, 'Forbidden', 'not yours')] }, (a) => svc.updateSpace(a, GROUP, {}), none)
  await run('deleteSpace', { space: GROUP }, { [`${DELETE_SPACE} undefined`]: [ok] }, (a) => svc.deleteSpace(a, GROUP), none)
  await run('deleteSpace', { space: GROUP }, { [`${DELETE_SPACE} undefined`]: [ERR(400, 'SpaceNotFound', 'no')] }, (a) => svc.deleteSpace(a, GROUP), none)
  // Members.
  for (const opts of [undefined, {}, { read: true, write: false }, { read: false }]) {
    await run('putMember', { space: GROUP, did: MIRA, ...(opts === undefined ? {} : { opts }) }, { [`${PUT_MEMBER} undefined`]: [ok] },
      (a) => svc.putMember(a, GROUP, MIRA, opts), none)
  }
  await run('removeMember', { space: GROUP, did: MIRA }, { [`${REMOVE_MEMBER} undefined`]: [ok] }, (a) => svc.removeMember(a, GROUP, MIRA), none)
  await run('removeMember', { space: GROUP, did: MIRA }, { [`${REMOVE_MEMBER} undefined`]: [ERR(500, undefined, 'boom')] }, (a) => svc.removeMember(a, GROUP, MIRA), none)
  // The account's records.
  for (const answer of [{ data: { uri: `${GROUP}/${DID}/${C('folder')}/3k`, cid: 'bafy' } }, {}, { data: null }, ERR(400, 'InvalidRecord', 'bad')]) {
    await run('putSpaceRecord', { space: GROUP, did: DID, collection: C('folder'), rkey: '3k', record: { name: 'x' } }, { [`${S_PUT} ${C('folder')}`]: [answer] },
      (a) => svc.putSpaceRecord(a, GROUP, DID, C('folder'), '3k', { name: 'x' }), none)
  }
  await run('deleteSpaceRecord', { space: GROUP, did: DID, collection: C('entry'), rkey: '3k' }, { [`${S_DELETE} ${C('entry')}`]: [ok] },
    (a) => svc.deleteSpaceRecord(a, GROUP, DID, C('entry'), '3k'), none)

  // ensurePersonalSpace.
  for (const script of [
    { [`${CREATE} undefined`]: [created(PERSONAL)], [`${PUT_MEMBER} undefined`]: [ok] },
    { [`${CREATE} undefined`]: [ok], [`${PUT_MEMBER} undefined`]: [ok] },
    { [`${CREATE} undefined`]: [created('at://did:plc:other/space/x.y/self')], [`${PUT_MEMBER} undefined`]: [ERR(500, undefined, 'boom')] },
    { [`${CREATE} undefined`]: [ERR(400, 'SpaceAlreadyExists', 'Space already exists')] },
    { [`${CREATE} undefined`]: [ERR(500, 'SpaceAlreadyExists', 'odd')] },
    { [`${CREATE} undefined`]: [ERR(400, 'InvalidRequest', 'no')] },
    { [`${CREATE} undefined`]: [ERR(undefined, undefined, 'fetch failed')] },
  ]) {
    await run('ensurePersonalSpace', { did: DID }, script, (a) => svc.ensurePersonalSpace(a, DID), none)
  }

  // createGroupSpace: the skey, the members one after another, the descriptor.
  const groupDrawn = (calls) => {
    const out = calls.filter((c) => c.nsid === CREATE).map((c) => c.params.skey)
    return out.concat(calls.filter((c) => c.nsid === S_PUT).map((c) => c.params.rkey))
  }
  const members = [DID, 'did:plc:a', '', 'did:plc:a', 'did:plc:b']
  for (const [opts, script] of [
    [{}, { [`${CREATE} undefined`]: [created(`at://${DID}/space/${NS}.group/made`)], [`${PUT_MEMBER} undefined`]: [ok] }],
    [{ name: 'Family', members }, { [`${CREATE} undefined`]: [ok], [`${PUT_MEMBER} undefined`]: [ok, ok, ok, ok], [`${S_PUT} ${C('folder')}`]: [ok] }],
    [{ name: 'Family', description: 'Us', members: [MIRA] }, { [`${CREATE} undefined`]: [created(GROUP)], [`${PUT_MEMBER} undefined`]: [ok, ok], [`${S_PUT} ${C('folder')}`]: [ok] }],
    [{ name: '', description: 'ignored', members: [MIRA] }, { [`${CREATE} undefined`]: [ok], [`${PUT_MEMBER} undefined`]: [ok, ok] }],
    [{ name: 'Fails', members }, { [`${CREATE} undefined`]: [ok], [`${PUT_MEMBER} undefined`]: [ok, ERR(400, 'InvalidRequest', 'unknown did')] }],
    [{ name: 'Fails late', members: [MIRA] }, { [`${CREATE} undefined`]: [ok], [`${PUT_MEMBER} undefined`]: [ok, ok], [`${S_PUT} ${C('folder')}`]: [ERR(500, undefined, 'boom')] }],
    [{ name: 'No space' }, { [`${CREATE} undefined`]: [ERR(400, 'SpaceAlreadyExists', 'taken')] }],
  ]) {
    await run('createGroupSpace', { did: DID, ...opts }, script, (a) => svc.createGroupSpace(a, DID, opts), groupDrawn)
  }

  // writeSpaceDescriptor: the cuts, the description, the key.
  const descriptorDrawn = (args) => (calls) => (args.rkey ? [] : calls.filter((c) => c.nsid === S_PUT).map((c) => c.params.rkey))
  const long = 'a'.repeat(250)
  for (const args of [
    {}, { name: 'Family' }, { name: '' }, { name: long }, { name: `${'a'.repeat(198)}😀b` }, { name: 'Café', description: 'd'.repeat(3100) },
    { name: 'x', description: '' }, { name: 'x', rkey: '3kdesc' }, { name: 'x', rkey: '' }, { name: '   ' },
  ]) {
    const result = (a) => svc.writeSpaceDescriptor(a, DID, GROUP, args)
    const answer = args.name === 'x' && args.rkey === '' ? ERR(500, undefined, 'boom') : ok
    await run('writeSpaceDescriptor', { did: DID, space: GROUP, ...args }, { [`${S_PUT} ${C('folder')}`]: [answer] }, result, descriptorDrawn(args))
  }
  return rows
}

/* ---- loads ------------------------------------------------------------------------ */

async function loadRows(svc, fail, { times, seed }) {
  const rows = []
  const run = async (call, extra, script, go) => {
    check(script, fail)
    const { agent, finish } = scriptedAgent(script, fail)
    const outcome = await settle(() => go(agent))
    rows.push({ call, ...extra, script, calls: finish(), ...outcome })
  }
  const byTracker = (map) => Object.fromEntries(Object.entries(map).map(([t, list]) => [t, list.map(held)]))
  const bundleOut = (b) => ({
    space: b.space, trackers: b.trackers.map(held), entriesByTracker: byTracker(b.entriesByTracker), folders: b.folders.map(held),
    challenges: b.challenges.map(held), participations: b.participations.map(held), failed: b.failed,
  })

  // 03 §5.6's bundle: the entry read and the time tracker read fail.
  {
    const script = Object.fromEntries(ORDERED.map((c) => [`${S_LIST} ${c}`, [{ data: { records: [] } }]]))
    script[`${S_LIST} ${C('entry')}`] = [ERR(500, undefined, 'entries down')]
    script[`${S_LIST} ${C('time')}`] = [ERR(500, undefined, 'time down')]
    script[`${S_LIST} ${C('number')}`] = [{ data: { records: [{ rkey: '3kn', cid: 'bafyn', value: { name: 'Run', updatedAt: '2026-10-18T10:00:00.000Z' } }] } }]
    await run('loadSpaceBundle', { space: GROUP }, script, (a) => svc.loadSpaceBundle(a, DID, GROUP).then(bundleOut))
  }
  const r = random(seed + 23)
  const draw = (call, space) => {
    const script = {}
    const wanted = call === 'loadSpaceTrackers' ? SUBSTRATES.map(C)
      : call === 'loadSpaceEntriesByTracker' ? [C('entry')]
        : call === 'loadSpaceFolders' ? [C('folder')] : ORDERED
    for (const collection of wanted) {
      const failAt = r.chance(0.18) ? r.int(0, 2) : null
      script[`${S_LIST} ${collection}`] = drawPages(r, collection, failAt, wanted.length > 1 ? 2 : 3)
    }
    return { script, space }
  }
  for (let i = 0; i < 7 * times; i++) {
    const { script, space } = draw('loadSpaceBundle', r.pick([GROUP, PERSONAL]))
    await run('loadSpaceBundle', { space }, script, (a) => svc.loadSpaceBundle(a, DID, space).then(bundleOut))
  }
  for (let i = 0; i < 6 * times; i++) {
    const { script, space } = draw('loadSpaceTrackers', GROUP)
    const heldBy = r.chance(0.5) ? null : Object.fromEntries(SUBSTRATES.filter(() => r.chance(0.5)).map((s) => [s, [
      { substrate: s, uri: `${GROUP}/${DID}/${C(s)}/3kheld${s}`, rkey: `3kheld${s}`, cid: 'bafyheld', space: GROUP, value: { name: `held ${s}` } },
    ]]))
    const errored = []
    const onError = heldBy ? (substrate, e) => {
      errored.push({ substrate, error: thrown(e) })
      return heldBy[substrate] || []
    } : undefined
    await run('loadSpaceTrackers', { space, ...(heldBy ? { held: heldBy } : {}) }, script,
      (a) => svc.loadSpaceTrackers(a, DID, space, { onError }).then((list) => list.map(held)))
    if (heldBy) rows[rows.length - 1].errored = errored
  }
  for (let i = 0; i < 8 * times; i++) {
    const { script, space } = draw('loadSpaceEntriesByTracker', GROUP)
    await run('loadSpaceEntriesByTracker', { space }, script, (a) => svc.loadSpaceEntriesByTracker(a, DID, space).then(byTracker))
  }
  for (let i = 0; i < 4 * times; i++) {
    const { script, space } = draw('loadSpaceFolders', PERSONAL)
    await run('loadSpaceFolders', { space }, script, (a) => svc.loadSpaceFolders(a, DID, space).then((list) => list.map(held)))
  }
  return rows
}

/* ---- reads across members ------------------------------------------------------- */

const NAMES = ['Family', 'League', '', null, 0, 5, true, [], {}, 'Café', undefined]
const SUBSTRATE_KEYS = [...SUBSTRATES, 'entry', 'folder', 'dashboardWidget', 'dashboard.widget', 'habit', '', undefined, 'Number', 'challengeParticipant']

function readRecord(r, collection, did) {
  serial += 1
  const rkey = `3r${String(serial).padStart(4, '0')}`
  const value = r.chance(0.1) ? r.pick([null, 'text', [1], 7]) : (() => {
    const v = {}
    const name = r.pick(NAMES)
    if (name !== undefined) v.name = name
    if (collection === C('entry')) {
      if (r.chance(0.85)) v.date = r.pick(DAYS)
      if (r.chance(0.6)) v.createdAt = r.pick(STAMPS)
      if (r.chance(0.9)) v.tracker = r.pick(TRACKER_REFS)
    }
    return v
  })()
  const row = { did, collection, rkey, uri: `${GROUP}/${did}/${collection}/${rkey}` }
  if (r.chance(0.8)) row.cid = `bafy${serial}`
  row.value = value
  return row
}

async function readRows(svc, fail, { times, seed }) {
  const rows = []
  const run = async (call, extra, answer, go) => {
    const { client, reads } = readingClient(answer)
    const outcome = await settle(() => go(client))
    if (reads.length !== 1) fail(`services-space: ${call} read ${reads.length} times`)
    rows.push({ call, ...extra, answer, read: reads[0], ...outcome })
  }
  const label = (records) => ({ data: { space: GROUP, records, members: [DID], partial: false, failures: [] } })
  const rec = (collection, name, extra = {}) => ({
    did: DID, collection: C(collection), rkey: `3k${collection}`, uri: `${GROUP}/${DID}/${C(collection)}/3k${collection}`, value: { name, ...extra },
  })
  // 03 §5.6's three labels, then the edges.
  for (const records of [
    [rec('challenge', 'League'), rec('folder', ''), rec('folder', 'Family')],
    [rec('challenge', 'League')],
    [],
    [rec('folder', 0), rec('challenge', null), rec('challenge', 'Late')],
    [{ ...rec('folder', 'x'), value: 'Family' }, rec('challenge', 5)],
    [rec('folder', ['a']), rec('folder', 'Family')],
    [rec('challenge', 'League'), { ...rec('folder', 'Fam'), collection: C('Folder') }],
  ]) {
    await run('loadSpaceLabel', {}, label(records), (c) => svc.loadSpaceLabel(c, GROUP))
  }
  for (const answer of [{}, { data: null }, { data: { records: [] } }, ERR(500, undefined, 'Space read failed (500)'), ERR(401, 'OAUTH_SESSION_MISSING', 'gone')]) {
    await run('loadSpaceLabel', {}, answer, (c) => svc.loadSpaceLabel(c, GROUP))
  }

  const r = random(seed + 37)
  const field = (f) => ({
    participants: f.participants, trackers: f.trackers, entriesByTracker: f.entriesByTracker, partial: f.partial, members: f.members,
  })
  for (const substrate of SUBSTRATE_KEYS) {
    for (let i = 0; i < times; i++) {
      const records = []
      const collections = [C('challengeParticipant'), C('entry'), C(r.pick(SUBSTRATES)), C('folder')]
      for (const did of [DID, MIRA]) {
        for (const collection of collections) {
          for (let k = r.int(0, 2); k > 0; k--) records.push(readRecord(r, collection, did))
        }
      }
      const data = { space: GROUP, records, members: [DID, MIRA, 'did:plc:b'], partial: r.pick([true, false, 1, 'yes', 0, null]), failures: [] }
      if (r.chance(0.15)) delete data.members
      if (r.chance(0.1)) delete data.partial
      await run('loadSpaceChallengeField', substrate === undefined ? {} : { substrate }, { data },
        (c) => svc.loadSpaceChallengeField(c, GROUP, substrate).then(field))
    }
  }
  await run('loadSpaceChallengeField', { substrate: 'number' }, ERR(503, undefined, 'Space read failed (503)'), (c) => svc.loadSpaceChallengeField(c, GROUP, 'number'))
  await run('loadSpaceChallengeField', { substrate: 'number' }, {}, (c) => svc.loadSpaceChallengeField(c, GROUP, 'number').then(field))
  return rows
}

function ownRows(svc) {
  const cases = [
    [GROUP, DID], [GROUP, MIRA], [PERSONAL, DID], [`${GROUP}/${MIRA}/${C('entry')}/3k`, DID], [`at://${DID}/${C('number')}/3k`, DID],
    [`at://${DID}/space`, DID], [`at://${DID}/space/${NS}.group`, DID], [`at:///space/${NS}.group/3k`, ''], ['', ''], ['space', 'space'],
    [`at://${DID.toUpperCase()}/space/x/y`, DID], [`AT://${DID}/space/x/y`, DID], [`at://${DID}/Space/x/y`, DID], [`at://${DID}/space//y`, DID],
  ]
  return cases.map(([uri, did]) => ({ uri, did, result: svc.isOwnSpace(uri, did) }))
}

/* ---- the fixture ------------------------------------------------------------------ */

async function buildFixture(load, atClock, fail, opts) {
  const svc = await load('src/services/spaceService.js')
  serial = 0
  const realStorage = globalThis.localStorage
  try {
    // spaceService.js reads globalThis.localStorage at each call.
    globalThis.localStorage = storage()
    return {
      about:
        'spaceService.js over an agent that answers from a script, a backend client whose readSpace answers from the row, and a localStorage in a Map (ios/Tools/trackerkit-data/services-space.mjs has the whole shape). A script maps "<nsid> <collection>" to the answers that pair gives in turn: { data } (no data: the proxy sent none) or { error: { status, code, message } }. A call is the object the service handed the agent. A record is written as the port holds it: cid only when it is text and not empty, value {} where there is none or one that is no object. throws is the error\'s status, code and message.',
      did: DID,
      now: NOW,
      probes: await probeRowsOver(svc, atClock, fail),
      lists: await listRows(svc, fail, opts),
      writes: await writeRows(svc, atClock, fail),
      loads: await loadRows(svc, fail, opts),
      reads: await readRows(svc, fail, opts),
      own: ownRows(svc),
    }
  } finally {
    if (realStorage === undefined) delete globalThis.localStorage
    else globalThis.localStorage = realStorage
  }
}

// The probe sequences, each from a reset cache, over the module's
// localStorage (globalThis.localStorage), cleared between them.
async function probeRowsOver(svc, atClock, fail) {
  const out = []
  const local = globalThis.localStorage
  for (const seq of probeSequences()) {
    svc.resetSupportCache()
    local.clear()
    if (seq.storage !== undefined) local.setItem(KEY, seq.storage)
    const steps = []
    for (const step of seq.steps) {
      if (step.do === 'store') {
        if (step.text === undefined) local.removeItem(KEY)
        else local.setItem(KEY, step.text)
        steps.push(step)
        continue
      }
      if (step.do === 'reset') {
        svc.resetSupportCache()
        steps.push(step)
        continue
      }
      // A probe answered from the cache asks nothing: its row keeps only
      // the answers a call took.
      const { agent, finish } = scriptedAgent(step.script, fail, { lenient: true })
      const client = { capabilities: step.capabilities, ...(step.agent ? { agent } : {}) }
      const got = await atClock(step.at, () => svc.probeSupport(client, { force: step.force }))
      const result = { supported: got.supported }
      if (got.reason !== null) result.reason = got.reason
      if (got.error) result.error = thrown(got.error)
      const text = local.getItem(KEY)
      const calls = finish()
      steps.push({ ...step, script: calls.length ? step.script : {}, calls, result, ...(text === null ? {} : { storage: text }) })
    }
    out.push({ ...(seq.storage === undefined ? {} : { storage: seq.storage }), steps })
  }
  svc.resetSupportCache()
  local.clear()
  return out
}

export default function register({ fixture, load, atClock, fail, LONDON }) {
  fixture('js-services-space', () => buildFixture(load, atClock, fail, { times: 1, seed: 0 }), { zone: LONDON, depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn pages, bundles, loads and fields, from seeds moved on by
 * `seed`. Nothing here writes a file. A script outside the repo imports this
 * with `load` (an import by repo path) and `atClock`, writes the answer as
 * `js-services-space.json` into a scratch folder, and runs SpaceServiceTests
 * with TRACKERKIT_SERVICES_SPACE_FIXTURES naming that folder:
 *
 *   fs.writeFileSync(`${dir}/js-services-space.json`, JSON.stringify(await build({ load, atClock, fail, times: 30, seed: 1000 })))
 */
export function build({ load, atClock, fail, times = 1, seed = 0 }) {
  return buildFixture(load, atClock, fail, { times, seed })
}

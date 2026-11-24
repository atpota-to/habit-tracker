// F-services-repo (03 §2.8.1, §5.5; unit 3d of K3.2): what trackerService.js
// does over the network, so Services/TrackerService.swift is checked against
// it: each loader and writer run as it is, against an agent that answers
// from a script and keeps every call it is made. The record shapes the
// writers build are js-model-builders.json's (model.mjs); this is the rest:
// the calls, the paging, what is made of an odd answer, which failures read
// as "no record", and the order the project chain runs its writes in.
//
//   js-services-repo.json
//     did, now     the account every call names, and the moment the clock is pinned to
//     lists        a loader over scripted pages: `loader` (and `trackerUri` for loadEntries),
//                  `script`, `calls`, and `result` (a list of records, or for loadEntriesByTracker
//                  an object of lists by tracker) or `throws`
//     all          loadAllTrackers(agent, did, { onError }): `script`, `held` (null: no onError;
//                  else what onError answers for each substrate, [] for one it does not name),
//                  `calls`, `errored` (each onError call: the substrate and the error), `result`
//     singletons   loadPreferences … loadProfile and loadBskyProfileRecord over one getRecord
//                  answer: `loader`, `script`, `calls`, `result` (null, a record, or for
//                  loadBskyProfileRecord a value) or `throws`
//     writes       one writer: `call` (createTracker, updateTracker, deleteTracker, logNumber,
//                  appendEntry, deleteEntry, deleteEntryForDate), `args`, `script`, `tids` (the
//                  TIDs it drew, in order), `calls`, `result` or `throws`
//     projects     runs of mutateProject / toggleMilestone started in one tick: `runs` (each
//                  `rkey`, `space` when it has one, and `mutator`, or `toggle`: a milestone id),
//                  `script`, `calls` (in the order they were made), `results` (one per run:
//                  `result` or `throws`)
//
// A script is `{ "<nsid> <collection>": [answer, …] }`: the answers each
// (method, collection) gives, in turn. One collection's calls are made one
// after another, so the order is the JS's whichever way the six substrate
// reads of loadAllTrackers interleave. An answer is `{ data }` (`data`
// absent: the proxy answered no data) or `{ error: { status, code, message } }`,
// thrown as oauth-client-backend.js#_failure throws one (`err.code`,
// `err.status`). A call is `{ nsid, params }`: the object the service handed
// the agent.
//
// A record is `{ uri, rkey, cid, value }` (+ `substrate` on a tracker,
// `space` in a space), written as the port holds it: `cid` only when it is
// text and not empty (`cid || null`), `value` `{}` where the JS has none or
// one that is no object. Every reader looks at a record that way
// (`r.value?.x`, a truthy `cid`), and Net/BFF/AtprotoOutputs.swift reads
// every answer so. `throws` is `{ status, code, message }` as the error had
// them, or `{ type: true }` where the JS throws a TypeError reading the
// answer (TrackerService.swift throws URLError(.badServerResponse) there).
//
// Left out on purpose, and the exporter stops if one slips in (the port
// reads each as AtprotoOutputs.swift says, which no host sends):
// - a listed row with no `uri`, or one that is not text (the JS throws on
//   `r.uri.split`; the port leaves the row out), and a cursor that is not
//   text;
// - a getRecord value that is a string or a list (the JS spreads its
//   characters or items into the project it writes);
// - a tracker URI that names a key every JS object has (`constructor`,
//   `__proto__`), which loadEntriesByTracker's `byTracker[t] ||= []` finds.
//
// Every scenario is on a list or drawn from a seeded generator (mulberry32),
// so a second run writes the same bytes. The Swift suite that reads this is
// TrackerServiceTests (TrackerServiceTests+Differential.swift).

const DID = 'did:plc:svc'
const NOW = '2026-10-18T19:20:00.000Z'
const NS = 'to.atpota.tracker'
const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const SPACE = `at://${DID}/space/${NS}.group/3kgrp`

const GET = 'com.atproto.repo.getRecord'
const PUT = 'com.atproto.repo.putRecord'
const DELETE = 'com.atproto.repo.deleteRecord'
const LIST = 'com.atproto.repo.listRecords'
const SPACE_GET = 'com.atproto.space.getRecord'
const SPACE_PUT = 'com.atproto.space.putRecord'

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
  const method = (nsid) => async (params) => {
    calls.push({ nsid, params: copy(params) })
    const key = `${nsid} ${params?.collection}`
    const answer = left[key]?.shift()
    if (!answer) {
      unscripted ||= key
      throw new Error(`unscripted ${key}`)
    }
    if (answer.error) {
      const err = new Error(answer.error.message)
      if ('code' in answer.error) err.code = answer.error.code
      if ('status' in answer.error) err.status = answer.error.status
      throw err
    }
    return { data: copy(answer.data) }
  }
  const agent = {
    com: {
      atproto: {
        repo: { getRecord: method(GET), putRecord: method(PUT), deleteRecord: method(DELETE), listRecords: method(LIST) },
        space: { getRecord: method(SPACE_GET), putRecord: method(SPACE_PUT) },
      },
    },
  }
  const finish = () => {
    if (unscripted) fail(`services-repo: a call had no answer scripted: ${unscripted}`)
    const spare = Object.entries(left).filter(([, answers]) => answers.length)
    if (spare.length) fail(`services-repo: answers left unused: ${spare.map(([key]) => key).join(', ')}`)
    return calls
  }
  return { agent, finish }
}

/* ---- what is written --------------------------------------------------------- */

const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v)

// A record as the port holds it (the header).
function held(record) {
  if (typeof record?.uri !== 'string' || !record.uri) throw new Error(`services-repo: a record has no uri: ${JSON.stringify(record)}`)
  const out = { uri: record.uri, rkey: record.rkey }
  if (typeof record.cid === 'string' && record.cid) out.cid = record.cid
  if (record.substrate !== undefined) out.substrate = record.substrate
  if (record.space !== undefined) out.space = record.space
  out.value = isObject(record.value) ? record.value : {}
  return out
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

/* ---- the draws ------------------------------------------------------------------ */

const STAMPS = [
  '2026-10-18T10:00:00.000Z', '2026-10-18T09:00:00.000Z', '2026-10-19T00:00:00.000Z', '2026-10-17T23:59:59.999Z',
  '2026-10-18T10:00:00.000Z', '', null, 0, 5, true, '2026', 'later',
]
const DAYS = ['2026-10-18', '2026-10-17', '2026-10-19', '', null, 7]
const TRACKER_A = `at://${DID}/${NS}.number/3kaaa`
const TRACKER_B = `at://${DID}/${NS}.list/3kbbb`
const TRACKER_REFS = [TRACKER_A, TRACKER_A, TRACKER_B, `at://${DID}/${NS}.time/3kccc`, '', null, 5, 0, true, false, { a: 1 }, [1, 2], [], 'x', `${TRACKER_A} `, TRACKER_A.toUpperCase()]

function drawValue(r, collection) {
  if (r.chance(0.1)) return r.pick([undefined, null, 'text', [1, 2], 7, {}])
  const value = {}
  if (r.chance(0.6)) value.name = r.pick(['Run', 'Read', 'Café'])
  if (r.chance(0.45)) value.updatedAt = r.pick(STAMPS)
  if (r.chance(0.7)) value.createdAt = r.pick(STAMPS)
  if (collection === `${NS}.entry` || collection === `${NS}.checkin`) {
    if (r.chance(0.85)) value.date = r.pick(DAYS)
  }
  if (collection === `${NS}.checkin` && r.chance(0.7)) value.startedAt = r.pick(STAMPS)
  if (collection === `${NS}.entry` && r.chance(0.9)) value.tracker = r.pick(TRACKER_REFS)
  if (r.chance(0.1)) value.future = { nested: [1, { b: null }] }
  return value
}

let serial = 0
function drawRow(r, collection) {
  serial += 1
  const rkey = `3k${String(serial).padStart(4, '0')}`
  const base = `at://${DID}/${collection}`
  const uri = r.chance(0.85) ? `${base}/${rkey}` : r.pick([`${base}/`, `${base}/${rkey}/extra`, rkey, `${base}/café`])
  const row = { uri }
  const cid = r.chance(0.7) ? `bafy${serial}` : r.pick(['', undefined])
  if (cid !== undefined) row.cid = cid
  const value = drawValue(r, collection)
  if (value !== undefined || r.chance(0.5)) row.value = value
  return row
}

const ERRORS = [
  { status: 500, message: 'Internal Server Error' },
  { status: 401, code: 'FRONTEND_SESSION_INVALID', message: 'Session expired' },
  { message: 'offline' },
  { status: 400, code: 'InvalidRequest', message: 'Bad cursor' },
]

// The pages of one collection's listing: answers in turn, the last with no
// cursor (or an empty one), or failing part way.
function drawPages(r, collection, { most = 4, rows = 5, failing = 0.12 } = {}) {
  const pages = []
  const count = r.int(1, most)
  for (let n = 1; n <= count; n++) {
    if (r.chance(failing)) {
      pages.push({ error: r.pick(ERRORS) })
      return pages
    }
    const records = Array.from({ length: r.int(0, rows) }, () => drawRow(r, collection))
    const data = { records }
    if (n < count) data.cursor = r.chance(0.5) ? `c${n}` : records.at(-1)?.uri.split('/').pop() || `c${n}`
    else if (r.chance(0.2)) data.cursor = ''
    pages.push({ data })
  }
  return pages
}

/* ---- the loaders ------------------------------------------------------------------ */

const LOADERS = [
  ...SUBSTRATES.map((s) => ({ loader: 'loadTrackersOfKind', substrate: s, collection: `${NS}.${s}` })),
  { loader: 'loadFolders', collection: `${NS}.folder` },
  { loader: 'loadChallenges', collection: `${NS}.challenge` },
  { loader: 'loadParticipations', collection: `${NS}.challengeParticipant` },
  { loader: 'loadFollows', collection: `${NS}.follow` },
  { loader: 'loadLikes', collection: `${NS}.like` },
  { loader: 'loadBlocks', collection: `${NS}.block` },
  { loader: 'loadDashboards', collection: `${NS}.dashboard` },
  { loader: 'loadDashboardWidgets', collection: `${NS}.dashboard.widget` },
  { loader: 'loadCheckinRecords', collection: `${NS}.checkin` },
  { loader: 'loadEntries', trackerUri: TRACKER_A, collection: `${NS}.entry` },
  { loader: 'loadEntriesByTracker', collection: `${NS}.entry` },
]

async function listRows(svc, fail, { times, seed }) {
  const r = random(301 + seed)
  const rows = []
  // 03 §5.5: two pages, the second asked for with the first's cursor.
  const fixed = [
    { ...LOADERS[0], script: { [`${LIST} ${NS}.number`]: [
      { data: { records: [{ uri: `at://${DID}/${NS}.number/r1`, cid: 'c-r1', value: { name: 'One' } }, { uri: `at://${DID}/${NS}.number/r2`, value: {} }], cursor: 'c1' } },
      { data: { records: [{ uri: `at://${DID}/${NS}.number/r3`, cid: 'c-r3', value: { name: 'Three' } }] } },
    ] } },
    // The proxy answered no data at all: no records, no cursor.
    { ...LOADERS[6], script: { [`${LIST} ${NS}.folder`]: [{}] } },
  ]
  const draws = [...fixed]
  for (let n = 0; n < 3 * times; n++) for (const loader of LOADERS) draws.push({ ...loader, script: { [`${LIST} ${loader.collection}`]: drawPages(r, loader.collection, { rows: 4 }) } })
  for (const draw of draws) {
    const { agent, finish } = scriptedAgent(draw.script, fail)
    const run = {
      loadTrackersOfKind: () => svc.loadTrackersOfKind(agent, DID, draw.substrate),
      loadEntries: () => svc.loadEntries(agent, DID, draw.trackerUri),
    }[draw.loader] || (() => svc[draw.loader](agent, DID))
    const outcome = await settle(async () => {
      const got = await run()
      return Array.isArray(got) ? got.map(held) : Object.fromEntries(Object.entries(got).map(([k, list]) => [k, list.map(held)]))
    })
    const row = { loader: draw.loader }
    if (draw.substrate) row.substrate = draw.substrate
    if (draw.trackerUri) row.trackerUri = draw.trackerUri
    rows.push({ ...row, script: draw.script, calls: finish(), ...outcome })
  }
  return rows
}

async function allRows(svc, fail, { times, seed }) {
  const r = random(302 + seed)
  const rows = []
  const heldTracker = (s, n) => ({ substrate: s, uri: `at://${DID}/${NS}.${s}/held${n}`, cid: `held-c${n}`, rkey: `held${n}`, value: { name: `Held ${n}`, updatedAt: r.pick(STAMPS) } })
  // 03 §5.5: `list` fails; onError answers [X] for it, or there is none.
  const quiet = (s) => ({ data: { records: s === 'list' ? [] : [{ uri: `at://${DID}/${NS}.${s}/${s}1`, value: { name: s } }] } })
  const listFails = Object.fromEntries(SUBSTRATES.map((s) => [`${LIST} ${NS}.${s}`, [s === 'list' ? { error: { status: 503, message: 'later' } } : quiet(s)]]))
  const draws = [
    { script: listFails, held: { list: [{ substrate: 'list', uri: `at://${DID}/${NS}.list/X`, rkey: 'X', value: { name: 'X' } }] } },
    { script: listFails, held: null },
  ]
  for (let n = 0; n < 18 * times; n++) {
    const script = {}
    for (const s of SUBSTRATES) script[`${LIST} ${NS}.${s}`] = drawPages(r, `${NS}.${s}`, { most: 2, rows: 2, failing: 0.25 })
    let heldBy = null
    if (r.chance(0.6)) {
      heldBy = {}
      for (const s of SUBSTRATES) if (r.chance(0.7)) heldBy[s] = Array.from({ length: r.int(0, 2) }, (_, i) => heldTracker(s, `${n}${i}`))
    }
    draws.push({ script, held: heldBy })
  }
  for (const draw of draws) {
    const { agent, finish } = scriptedAgent(draw.script, fail)
    const errored = []
    const onError = draw.held
      ? (s, err) => {
          errored.push({ substrate: s, error: thrown(err) })
          return copy(draw.held[s] || [])
        }
      : undefined
    const got = await svc.loadAllTrackers(agent, DID, { onError })
    rows.push({ script: draw.script, held: draw.held, calls: finish(), errored, result: got.map(held) })
  }
  return rows
}

/* ---- the singletons ----------------------------------------------------------------- */

const SINGLETONS = [
  ['loadPreferences', 'preferences'], ['loadCheckins', 'checkins'], ['loadRunningTimer', 'timer'], ['loadProgress', 'progress'],
  ['loadReferral', 'referral'], ['loadProfile', 'profile'], ['loadBskyProfileRecord', null],
]

const SINGLETON_ANSWERS = (collection) => [
  { data: { uri: `at://${DID}/${collection}/self`, cid: 'bafyself', value: { theme: 'dark', $type: collection } } },
  { data: { uri: `at://${DID}/${collection}/self`, value: { a: 1 } } },
  { data: { cid: '', value: {} } },
  { data: { uri: '', cid: 'bafy2' } },
  { data: { value: null } },
  { data: {} },
  { data: null },
  {},
  { data: { uri: `at://${DID}/${collection}/self`, value: 'text' } },
  // 03 §5.5 and 01 §6.15: which failures are "no record".
  { error: { status: 400, code: 'RecordNotFound', message: `Could not locate record: at://${DID}/${collection}/self` } },
  { error: { status: 404, message: 'x' } },
  { error: { status: 500, message: 'Could not locate record' } },
  { error: { status: 400, message: `Could not locate record: at://${DID}/${collection}/self` } },
  { error: { status: 400, code: 'InvalidRequest', message: 'COULD NOT LOCATE RECORD here' } },
  { error: { message: 'offline' } },
  { error: { status: 500, message: 'Internal Server Error' } },
  { error: { status: 400, message: 'boom' } },
  { error: { status: 400, code: 'recordnotfound', message: 'x' } },
  { error: { status: 401, code: 'FRONTEND_SESSION_INVALID', message: 'Session expired' } },
  { error: { status: 404, code: 'NotFound', message: 'Not Found' } },
]

async function singletonRows(svc, fail) {
  const rows = []
  for (const [loader, name] of SINGLETONS) {
    const collection = name ? `${NS}.${name}` : 'app.bsky.actor.profile'
    // A Bluesky profile whose value is no object is left out: the JS hands
    // the text on, the port reads it as none (GetRecordOutput.value).
    for (const answer of SINGLETON_ANSWERS(collection).filter((a) => name || !('value' in (a.data || {})) || a.data.value === null || isObject(a.data.value))) {
      const script = { [`${GET} ${collection}`]: [answer] }
      const { agent, finish } = scriptedAgent(script, fail)
      const outcome = await settle(async () => {
        const got = await svc[loader](agent, DID)
        if (!name) return got === null ? null : isObject(got) ? got : fail(`services-repo: loadBskyProfileRecord answered ${JSON.stringify(got)}`)
        if (got === null) return null
        // The JS's `uri` is what the answer held: undefined when none.
        const out = { rkey: got.rkey }
        if (typeof got.uri === 'string' && got.uri) out.uri = got.uri
        if (got.cid) out.cid = got.cid
        out.value = isObject(got.value) ? got.value : {}
        return out
      })
      rows.push({ loader, script, calls: finish(), ...outcome })
    }
  }
  return rows
}

/* ---- the writers -------------------------------------------------------------------- */

const PUT_ANSWERS = (uri) => [
  { data: { uri, cid: 'bafyput' } },
  { data: { uri: `at://elsewhere/${NS}.x/y`, cid: 'bafyput2' } },
  { data: {} },
  { data: { cid: '' } },
  { data: { uri: '' } },
  { data: null },
  {},
  { error: { status: 400, code: 'InvalidRecord', message: 'Record does not match' } },
  { error: { status: 503, message: 'later' } },
  { error: { message: 'offline' } },
]

const FIELDS = [
  {}, { name: 'Run' }, { name: 'Run', visibility: 'public' }, { name: 'Read', visibility: null, inputMethod: 'note' },
  { name: 'Focus', categories: ['Deep work'], createdAt: 'then', updatedAt: 'then' }, { futureKey: { a: [1, null] }, engagement: 'nobody' },
]

async function writeRows(svc, atClock, fail) {
  const r = random(303)
  const rows = []
  const record = async (call, args, script, run) => {
    const { agent, finish } = scriptedAgent(script, fail)
    const outcome = await atClock(NOW, () => settle(async () => {
      const got = await run(agent)
      return got === undefined ? null : held(got)
    }))
    const calls = finish()
    const drawn = call === 'createTracker' || call === 'appendEntry' ? calls.filter((c) => c.nsid === PUT).map((c) => c.params.rkey) : []
    // A TID is the clock and the process's random clock id, and the clock
    // goes on from every TID the process drew before (other exporters draw
    // some): each is written as a name of its own, which the Swift test's
    // IDSource hands out in its place.
    let text = JSON.stringify({ calls, ...outcome })
    const tids = drawn.map((tid) => {
      tidSerial += 1
      const name = `tid${String(tidSerial).padStart(3, '0')}`
      if (!/^[2-7a-z]{13}$/.test(tid)) fail(`services-repo: ${tid} is not a TID`)
      text = text.split(tid).join(name)
      return name
    })
    rows.push({ call, args, script, tids, ...JSON.parse(text) })
  }
  let tidSerial = 0

  for (const [n, fields] of FIELDS.entries()) {
    for (const s of n === 0 ? SUBSTRATES : [r.pick(SUBSTRATES)]) {
      const answer = r.pick(PUT_ANSWERS(`at://${DID}/${NS}.${s}/made`))
      await record('createTracker', { substrate: s, fields }, { [`${PUT} ${NS}.${s}`]: [answer] }, (agent) => svc.createTracker(agent, DID, s, fields))
    }
  }

  const PATCHES = [
    { fields: { name: 'Renamed' }, removed: [] }, { fields: { goal: { type: 'streak' } }, removed: ['unit'] }, { fields: {}, removed: [] },
    { fields: { $type: 'wrong', updatedAt: 'then', visibility: 'public' }, removed: ['name'] },
  ]
  const STORED = [
    { data: { uri: `at://${DID}/${NS}.number/3kupd`, cid: 'bafyold', value: { $type: `${NS}.number`, name: 'Run', unit: 'km', createdAt: '2026-01-01T00:00:00.000Z', futureKey: [1] } } },
    { data: { value: { name: 'Bare' } } },
    { data: {} },
    { data: { value: null } },
    { data: null },
    { error: { status: 400, code: 'RecordNotFound', message: 'Could not locate record' } },
    { error: { message: 'offline' } },
  ]
  for (const [n, stored] of STORED.entries()) {
    for (const patch of n === 0 ? PATCHES : [r.pick(PATCHES)]) {
      const s = r.pick(SUBSTRATES)
      const script = { [`${GET} ${NS}.${s}`]: [stored] }
      if (!stored.error && stored.data !== null && 'data' in stored) script[`${PUT} ${NS}.${s}`] = [r.pick(PUT_ANSWERS(`at://${DID}/${NS}.${s}/3kupd`))]
      const fields = { ...patch.fields, ...Object.fromEntries(patch.removed.map((key) => [key, undefined])) }
      await record('updateTracker', { substrate: s, rkey: '3kupd', fields: patch.fields, removed: patch.removed }, script, (agent) => svc.updateTracker(agent, DID, s, '3kupd', fields))
    }
  }

  const DELETES = [{ data: {} }, {}, { error: { status: 500, message: 'Internal Server Error' } }]
  for (const answer of DELETES) {
    const s = r.pick(SUBSTRATES)
    await record('deleteTracker', { substrate: s, rkey: '3kdel' }, { [`${DELETE} ${NS}.${s}`]: [answer] }, (agent) => svc.deleteTracker(agent, DID, s, '3kdel'))
    await record('deleteEntry', { rkey: '3kent' }, { [`${DELETE} ${NS}.entry`]: [answer] }, (agent) => svc.deleteEntry(agent, DID, '3kent'))
    await record('deleteEntryForDate', { trackerUri: TRACKER_A, date: '2026-10-18' }, { [`${DELETE} ${NS}.entry`]: [answer] }, (agent) => svc.deleteEntryForDate(agent, DID, TRACKER_A, '2026-10-18'))
  }

  const LOGS = [
    { trackerUri: TRACKER_A, date: '2026-10-18', value: 3 },
    { trackerUri: TRACKER_A, date: '2026-10-18', value: 0, note: '', visibility: 'public' },
    { trackerUri: TRACKER_A, date: '2026-01-01', value: 1500, note: '  felt good  ' },
    { trackerUri: `at://${DID}/${NS}.number/3l2b3c4d5e6f7`, date: '2026-01-01', value: -2, visibility: 'unlisted' },
  ]
  for (const log of LOGS) {
    const answer = r.pick(PUT_ANSWERS(`at://${DID}/${NS}.entry/day`))
    await record('logNumber', log, { [`${PUT} ${NS}.entry`]: [answer] }, (agent) => svc.logNumber(agent, DID, log))
  }

  const IMAGE = { image: { $type: 'blob', ref: { $link: 'bafkimg' }, mimeType: 'image/jpeg', size: 1234 }, alt: 'A view' }
  const APPENDS = [
    { trackerUri: TRACKER_B, substrate: 'list', date: '2026-10-18' },
    { trackerUri: TRACKER_B, substrate: 'list', date: '2026-10-18', note: 'Dry at last', title: 'Day 3', choice: 'good', images: [IMAGE], visibility: 'public' },
    { trackerUri: TRACKER_B, substrate: 'list', date: '2026-10-18', note: '', title: '', choice: '', images: [], fields: [] },
    { trackerUri: `at://${DID}/${NS}.dataset/3kds`, substrate: 'dataset', date: '2026-10-17', fields: [{ key: 'reps', value: 10 }, { key: 'note', text: 'easy' }] },
    { trackerUri: `at://${DID}/${NS}.dataset/3kds`, substrate: 'dataset', date: '2026-10-17', fields: [], note: 'rest day' },
  ]
  for (const input of APPENDS) {
    const answer = r.pick(PUT_ANSWERS(`at://${DID}/${NS}.entry/tid`))
    await record('appendEntry', input, { [`${PUT} ${NS}.entry`]: [answer] }, (agent) => svc.appendEntry(agent, DID, input))
  }
  return rows
}

/* ---- the project chain ---------------------------------------------------------------- */

const LINK = `at://${DID}/${NS}.number/3klink`

// Each mutator by name, as TrackerServiceTests+Differential.swift has it.
const MUTATORS = {
  none: () => {},
  returnNull: () => null,
  rename: (p) => {
    p.name = 'Renamed'
  },
  tickAll: (p) => {
    if (Array.isArray(p.milestones)) p.milestones = p.milestones.map((m) => (isObject(m) ? { ...m, done: true, doneAt: 'T' } : m))
  },
  replace: () => ({ name: 'Fresh', milestones: [{ id: 'z', done: true }, { id: 'y', trackerUri: LINK, done: true, doneAt: 'T' }] }),
  oddSteps: (p) => {
    p.milestones = 'not a list'
  },
  dropSteps: (p) => {
    delete p.milestones
  },
  stamp: (p) => {
    p.$type = 'wrong'
    p.updatedAt = 'then'
  },
}

const STEPS = [
  { id: 'a', title: 'A', done: true, doneAt: '2026-10-01T08:00:00.000Z' },
  { id: 'b', title: 'B', trackerUri: LINK, done: true, doneAt: 'X' },
  { id: 'c', done: false },
  { id: 'd', trackerUri: LINK },
  { id: 'e', trackerUri: '', done: true },
  'junk',
  5,
  ['a'],
]

function drawProject(r) {
  const value = { $type: `${NS}.project`, name: r.pick(['Kitchen', 'Thesis']), createdAt: '2026-09-01T00:00:00.000Z' }
  if (r.chance(0.85)) value.milestones = Array.from({ length: r.int(0, 4) }, () => r.pick(STEPS))
  else value.milestones = r.pick(['', 0, null, 'a list', { a: 1 }])
  if (r.chance(0.3)) value.targetDate = '2026-12-01'
  return value
}

async function projectRows(svc, atClock, fail, { times, seed }) {
  const r = random(304 + seed)
  const rows = []
  // 03 §5.5 and 01 §6.15, then drawn ones.
  const fixed = [
    // A manual step ticked, an un-tick, a linked one untouched.
    { runs: [{ rkey: 'p1', toggle: 'm' }], gets: [{ data: { value: { milestones: [{ id: 'm', done: false }] } } }] },
    { runs: [{ rkey: 'p1', toggle: 'm' }], gets: [{ data: { value: { milestones: [{ id: 'm', done: true, doneAt: 't' }] } } }] },
    { runs: [{ rkey: 'p1', toggle: 'm' }], gets: [{ data: { value: { milestones: [{ id: 'm', trackerUri: 'u' }] } } }] },
    // A linked step's done stripped, whatever the mutator returned.
    { runs: [{ rkey: 'p1', mutator: 'replace' }], gets: [{ data: { value: { name: 'Old' } } }] },
    // A space's project, read and written there.
    { runs: [{ rkey: 'p1', space: SPACE, mutator: 'rename' }], gets: [{ data: { value: { name: 'Private' } } }] },
    // A failed first run does not hold up the second.
    { runs: [{ rkey: 'p1', mutator: 'rename' }, { rkey: 'p1', mutator: 'tickAll' }], gets: [{ error: { message: 'offline' } }, { data: { value: { milestones: [STEPS[0], STEPS[1]] } } }] },
    // A toggle over steps with a null among them throws reading its `id`, wherever it is, and
    // writes nothing; the next run goes on. A mutator that leaves the null is written with it.
    { runs: [{ rkey: 'p1', toggle: 'm' }], gets: [{ data: { value: { milestones: [null, { id: 'm', done: false }] } } }] },
    { runs: [{ rkey: 'p1', toggle: 'zz' }, { rkey: 'p1', toggle: 'm' }], gets: [{ data: { value: { milestones: [{ id: 'm', done: false }, null] } } }, { data: { value: { milestones: [{ id: 'm', done: false }] } } }] },
    { runs: [{ rkey: 'p1', mutator: 'tickAll' }], gets: [{ data: { value: { milestones: [null, STEPS[1], STEPS[2]] } } }] },
  ]
  const draws = [...fixed]
  const GET_ANSWERS = () => [
    { data: { uri: 'x', cid: 'c', value: drawProject(r) } }, { data: { value: drawProject(r) } }, { data: { value: drawProject(r) } },
    { data: {} }, { data: { value: null } }, { data: null }, {},
    { error: { status: 400, code: 'RecordNotFound', message: 'Could not locate record' } }, { error: { message: 'offline' } },
  ]
  for (let n = 0; n < 40 * times; n++) {
    const runs = Array.from({ length: r.int(1, 3) }, () => {
      const run = { rkey: r.pick(['p1', 'p2']) }
      if (r.chance(0.25)) run.space = r.pick([SPACE, ''])
      if (r.chance(0.3)) run.toggle = r.pick(['a', 'b', 'c', 'zz'])
      else run.mutator = r.pick(Object.keys(MUTATORS))
      return run
    })
    draws.push({ runs, gets: runs.map(() => (r.chance(0.6) ? { data: { value: drawProject(r) } } : r.pick(GET_ANSWERS()))) })
  }
  for (const draw of draws) {
    const script = {}
    const add = (key, answer) => (script[key] ||= []).push(answer)
    for (const [i, run] of draw.runs.entries()) {
      const inSpace = !!run.space
      const get = draw.gets[i]
      add(`${inSpace ? SPACE_GET : GET} ${NS}.project`, get)
      const steps = get.data?.value?.milestones
      // What the JS refuses to toggle: steps that are not a list and not falsy, or a list with a
      // null in it (`m.id` of null), throw before any put.
      const toggleThrows = run.toggle !== undefined && (Array.isArray(steps) ? steps.some((m) => m === null) : !!steps)
      if (!get.error && 'data' in get && get.data !== null && !toggleThrows) {
        add(`${inSpace ? SPACE_PUT : PUT} ${NS}.project`, r.pick([{ data: { uri: `at://${DID}/${NS}.project/${run.rkey}`, cid: 'bafyp' } }, { data: { cid: 'bafyq' } }, { data: {} }, { error: { status: 500, message: 'Internal Server Error' } }]))
      }
    }
    const { agent, finish } = scriptedAgent(script, fail)
    const results = await atClock(NOW, async () => {
      const started = draw.runs.map((run) => {
        const opts = run.space !== undefined ? { space: run.space } : {}
        return settle(() =>
          run.toggle !== undefined ? svc.toggleMilestone(agent, DID, run.rkey, run.toggle, opts) : svc.mutateProject(agent, DID, run.rkey, MUTATORS[run.mutator], opts),
        ).then((o) => (o.result ? { result: held(o.result) } : o))
      })
      return Promise.all(started)
    })
    rows.push({ runs: draw.runs, script, calls: finish(), results })
  }
  return rows
}

/* ---- the fixture ------------------------------------------------------------------ */

async function buildFixture(load, atClock, fail, opts) {
  const svc = await load('src/services/trackerService.js')
  serial = 0
  return {
    about:
      'trackerService.js over an agent that answers from a script (ios/Tools/trackerkit-data/services-repo.mjs has the whole shape). A script maps "<nsid> <collection>" to the answers that pair gives in turn: { data } (no data: the proxy sent none) or { error: { status, code, message } }. A call is the object the service handed the agent. A record is written as the port holds it: cid only when it is text and not empty, value {} where there is none or one that is no object. throws is the error\'s status, code and message, or { type: true } where the JS throws a TypeError reading the answer.',
    did: DID,
    now: NOW,
    lists: await listRows(svc, fail, opts),
    all: await allRows(svc, fail, opts),
    singletons: await singletonRows(svc, fail),
    writes: await writeRows(svc, atClock, fail),
    projects: await projectRows(svc, atClock, fail, opts),
  }
}

export default function register({ fixture, load, atClock, fail, LONDON }) {
  fixture('js-services-repo', () => buildFixture(load, atClock, fail, { times: 1, seed: 0 }), { zone: LONDON, depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn loads, six-substrate reads and project chains, from seeds
 * moved on by `seed`. Nothing here writes a file. A script outside the repo
 * imports this with `load` (an import by repo path) and `atClock` (the
 * driver's, or one like it), writes the answer as `js-services-repo.json`
 * into a scratch folder, and runs TrackerServiceTests with
 * TRACKERKIT_SERVICES_REPO_FIXTURES naming that folder:
 *
 *   fs.writeFileSync(`${dir}/js-services-repo.json`, JSON.stringify(await build({ load, atClock, fail, times: 40, seed: 1000 })))
 */
export function build({ load, atClock, fail, times = 1, seed = 0 }) {
  return buildFixture(load, atClock, fail, { times, seed })
}

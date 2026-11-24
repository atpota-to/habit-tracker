// F-store-pure (02 §1.5, §2.6, §2.8, §2.10, §2.11; unit 3j of K3.3): the
// store's pure load and leak logic, run as the web runs it, so the Swift
// ports (Store/Pure/LeakRule.swift, LocalOverlay.swift, ClockResolution.swift,
// SpaceMerge.swift and AutoEntryDiff.swift) are checked against the JS row by
// row.
//
//   js-store-pure-leak.json        canReference, namesSpace, inferSpace and spaceOf over awkward inputs
//   js-store-pure-overlay.json     overlayLocalWrites: slices and local writes, and the slices it leaves
//   js-store-pure-overlay-entries.json  the same over entry writes alone, many to a list, on lists that hold one key twice
//   js-store-pure-clock.json       resolveClock over the running clock, the read, the local write and the epoch
//   js-store-pure-spaces.json      mergeSpaceData: sequences of loads of one session, the fail streaks carried on
//   js-store-pure-connection.json  syncConnectedTracker: the ops it queued for a tracker's entries and a source
//
// Every case is either on a list of awkward ones or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes.
//
// How it is run: trackerStore.js is bundled (esbuild, as
// scripts/check-shell.mjs bundles it) with an export of its private names
// and of one setter added at the end, so a case can set the module's `did`,
// `agent`, `state`, `timerEpoch` and `_spaceFailStreak` before it calls in.
// Four modules are stand-ins: the outbox (in memory, every op it is handed
// noted), spaceStore.js (the space state and URIs a case gives),
// spaceService.js (`loadSpaceBundle` answers the case's bundle for a URI, or
// throws for one the case names) and connectionService.js
// (`listForeignRecords` answers the case's records and `capped`). While a
// connection case runs the browser is offline and the flush's timer is
// cleared after it, so nothing is drained.
//
// How values are spelled: a record is the object the store holds (`{ uri,
// cid, rkey, space?, value }`, `substrate` on a tracker), with no key for
// what it lacks. In the overlay's slices a list that is empty and a singleton
// that is null are left out, in and out. An op is the object the store
// queues.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'
const STORE_JS = 'src/state/trackerStore.js'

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
  const some = (list, lo = 0, hi = list.length) => list.filter(() => next() < 0.5).slice(0, int(lo, hi))
  return { next, int, pick, some, chance: (p) => next() < p }
}

const ONCE = { times: 1, seed: 0 }
const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))

/* ---- accounts, spaces and records ---------------------------------------------- */

const ME = 'did:plc:me'
const OTHER = 'did:plc:other'
const C = (name) => `${NS}.${name}`
const PERSONAL = `at://${ME}/space/${C('personal')}/self`
const GROUP = `at://${ME}/space/${C('group')}/3kgroup`
const GROUP2 = `at://${OTHER}/space/${C('group')}/3kother`
const FOREIGN = `at://${ME}/space/com.example.space/self`
const pubUri = (coll, rkey, who = ME) => `at://${who}/${coll}/${rkey}`
const spaceRecUri = (space, coll, rkey, who = ME) => `${space}/${who}/${coll}/${rkey}`

function record(coll, rkey, value, { space = null, cid, substrate, uriSpaceOnly = false } = {}) {
  const r = {}
  if (substrate) r.substrate = substrate
  r.uri = space ? spaceRecUri(space, coll, rkey) : pubUri(coll, rkey)
  if (cid !== undefined) r.cid = cid
  r.rkey = rkey
  if (space && !uriSpaceOnly) r.space = space
  r.value = value
  return r
}

const STAMPS = [
  '2026-10-18T08:00:00.000Z',
  '2026-10-18T09:00:00.000Z',
  '2026-10-18T09:30:00.000Z',
  '2026-10-18T10:00:00.000Z',
  '2026-10-18T12:00:00.000Z',
  '2026-10-18T10:00:00Z',
  '2026-10-17T23:59:59.999Z',
]

/* ---- the bundle ------------------------------------------------------------------ */

const OUTBOX_STAND_IN = `
const ops = new Map()
const noted = () => (globalThis.__storePure ||= { ops: [] }).ops
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op); noted().push(op) }
export async function addOps(list) { for (const op of list) { ops.set(op.key, op); noted().push(op) } }
export async function deleteOp(key) { ops.delete(key) }
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`
const SPACE_STORE_STAND_IN = `
const space = () => globalThis.__storePure.space
export function getSpaceState() { return space().state }
export function allSpaceUris() { return space().uris }
export function subscribeSpaces() { return () => {} }
`
const SPACE_SERVICE_STAND_IN = `
export async function loadSpaceBundle(agent, did, uri) {
  const s = globalThis.__storePure.space
  if ((s.throws || []).includes(uri)) throw new Error('the read was cut short')
  const b = s.bundles[uri] || { space: uri, trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [], failed: [] }
  return JSON.parse(JSON.stringify(b))
}
`
const CONNECTION_SERVICE_STAND_IN = `
export async function listForeignRecords() { const c = globalThis.__storePure.conn; return { records: JSON.parse(JSON.stringify(c.records)), capped: c.capped } }
export async function previewConnection() { return null }
export async function listRepoCollections() { return null }
export async function fetchSampleFields() { return { sample: null, fields: [] } }
`

const PRIVATE = ['overlayLocalWrites', 'resolveClock', 'clockFrom', 'sameClock', 'mergeSpaceData', 'withHeldSpaceRecords', 'namesSpace', 'inferSpace', 'PARENT_URI_FIELDS', 'SPACE_TRACKER_COLLECTIONS', 'SPACE_FAIL_LIMIT']
const PUBLIC = ['canReference', 'spaceOf', 'isLocalClock', 'syncConnectedTracker']
const HOOKS = `
export { ${PRIVATE.join(', ')} }
export function __storePureSet(o) {
  if ('did' in o) did = o.did
  if ('agent' in o) agent = o.agent
  if ('state' in o) state = { ...INITIAL_STATE, ...o.state }
  if ('timerEpoch' in o) timerEpoch = o.timerEpoch
  if ('streak' in o) _spaceFailStreak = new Map(o.streak)
}
export function __storePureStreak() { return [..._spaceFailStreak] }
export function __storePureQuiet() { clearTimeout(_flushTimer); _flushTimer = null }
`

let bundled = null
async function bundleStore(fail) {
  if (bundled) return bundled
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  const entry = path.join(ROOT, STORE_JS)
  const standIns = {
    [path.join(ROOT, 'src/state/outbox.js')]: OUTBOX_STAND_IN,
    [path.join(ROOT, 'src/state/spaceStore.js')]: SPACE_STORE_STAND_IN,
    [path.join(ROOT, 'src/services/spaceService.js')]: SPACE_SERVICE_STAND_IN,
    [path.join(ROOT, 'src/services/connectionService.js')]: CONNECTION_SERVICE_STAND_IN,
  }
  let out
  try {
    out = await esbuild.build({
      entryPoints: [entry],
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
      plugins: [
        {
          name: 'stand-ins',
          setup(build) {
            build.onResolve({ filter: /^\./ }, async (args) => {
              if (args.pluginData?.skip) return undefined
              const found = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
              return standIns[found.path] != null ? { path: found.path, namespace: 'stand-in' } : found
            })
            build.onLoad({ filter: /.*/, namespace: 'stand-in' }, (a) => ({ contents: standIns[a.path], loader: 'js' }))
            build.onLoad({ filter: /trackerStore\.js$/ }, (a) => (a.path === entry ? { contents: `${fs.readFileSync(entry, 'utf8')}\n${HOOKS}`, loader: 'js' } : null))
          },
        },
      ],
    })
  } catch (err) {
    fail(`${STORE_JS} did not bundle:\n${err.message}`)
  }
  globalThis.__storePure = { ops: [], space: { state: { status: 'idle', supported: false, reason: null }, uris: [], bundles: {}, throws: [] }, conn: { records: [], capped: false } }
  const store = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  for (const name of [...PRIVATE, ...PUBLIC]) if (store[name] === undefined) fail(`${STORE_JS} no longer has ${name}`)
  if (JSON.stringify(store.PARENT_URI_FIELDS) !== JSON.stringify(['tracker', 'challenge', 'subject'])) fail(`${STORE_JS}: PARENT_URI_FIELDS changed`)
  if (store.SPACE_FAIL_LIMIT !== 3) fail(`${STORE_JS}: SPACE_FAIL_LIMIT is no longer 3`)
  bundled = store
  return store
}

/* ---- js-store-pure-leak --------------------------------------------------------- */

const SP_REC = spaceRecUri(PERSONAL, C('time'), 's1')
const GROUP_REC = spaceRecUri(GROUP, C('challenge'), 'c1')
const GROUP2_REC = spaceRecUri(GROUP2, C('number'), 'n1', OTHER)
const FOREIGN_REC = spaceRecUri(FOREIGN, C('number'), 'f1')
const RUN = pubUri(C('time'), 't1')
const URIS = [
  undefined, null, '', RUN, pubUri(C('number'), 'n1', OTHER), SP_REC, GROUP_REC, GROUP2_REC, FOREIGN_REC, PERSONAL, GROUP,
  `at://${ME}/space`, `at://${ME}/space/${C('personal')}`, `at://${ME}/space/${C('personal')}/self/${ME}`,
  `at://${ME}/space/x/y`, `at:/${ME}/space/${C('personal')}/self`, `AT://${ME}/space/${C('personal')}/self`,
  `at://${ME}/Space/${C('personal')}/self`, `at:///space/${C('personal')}/self`, 'space', `${PERSONAL}/${ME}/${C('entry')}/e1/extra`,
]
const DESTS = [undefined, null, '', PERSONAL, GROUP, GROUP2, FOREIGN, `${PERSONAL}/`, `at://${ME}/space/${C('personal')}/self `, RUN]

// `depth` containers around `leaf`: objects, lists, or the two by turns.
function chain(depth, leaf, kind) {
  let v = leaf
  for (let d = 0; d < depth; d++) v = kind === 'lists' || (kind === 'mixed' && d % 2) ? [0, v] : { k: v }
  return v
}

const COLLECTIONS = ['number', 'time', 'list', 'dataset', 'game', 'project', 'entry', 'folder', 'challenge', 'challengeParticipant', 'comment', 'like', 'follow', 'block', 'dashboard', 'dashboard.widget', 'checkin', 'checkins', 'preferences', 'timer', 'personal', 'group']

async function jsLeak(load, fail) {
  const store = await bundleStore(fail)
  const canReference = []
  for (const dest of DESTS) {
    for (const uri of URIS) {
      const row = {}
      if (dest !== undefined) row.dest = dest
      if (uri !== undefined) row.uri = uri
      row.result = store.canReference(dest, uri)
      canReference.push(row)
    }
  }

  const values = [
    null, true, false, 0, 7, 1.5, '', 'at://', SP_REC, RUN, PERSONAL, `at://${ME}/space`, 'space', `x${SP_REC}`,
    [], {}, [RUN, SP_REC], { a: [{ b: SP_REC }] }, { a: RUN }, { a: [1, null, true, { b: [RUN, 'at://x/space/y'] }] },
    { tracker: RUN, deep: { list: [{ uri: GROUP_REC }] } }, [[[[]]]], { a: null, b: 0, c: '' },
  ]
  for (let depth = 0; depth <= 20; depth++) {
    values.push(chain(depth, SP_REC, 'objects'))
    values.push(chain(depth, SP_REC, 'lists'))
    values.push(chain(depth, SP_REC, 'mixed'))
    if (depth % 4 === 0) values.push(chain(depth, RUN, 'objects'))
  }
  const namesSpace = values.map((value) => ({ value, result: store.namesSpace(value) }))

  const records = [
    undefined, null, {}, { tracker: SP_REC }, { tracker: RUN }, { tracker: GROUP_REC }, { tracker: GROUP2_REC }, { tracker: FOREIGN_REC },
    { challenge: GROUP_REC }, { subject: SP_REC }, { subject: GROUP_REC }, { subject: RUN }, { tracker: 5, challenge: GROUP_REC },
    { tracker: RUN, subject: SP_REC }, { tracker: SP_REC, challenge: GROUP_REC }, { tracker: GROUP_REC, subject: SP_REC },
    { tracker: '', challenge: '', subject: GROUP2_REC }, { tracker: [SP_REC] }, { tracker: { uri: SP_REC } }, { tracker: null, subject: SP_REC },
    { tracker: PERSONAL }, { tracker: `at://${ME}/space` }, { tracker: `at://${ME}/space/${C('group')}` }, { other: SP_REC },
    { subject: `at://${ME}/space/${C('Group')}/3k/${ME}/${C('comment')}/c` },
  ]
  const inferSpace = []
  for (const name of COLLECTIONS) {
    for (const rec of records) {
      const row = { collection: C(name) }
      if (rec !== undefined) row.record = rec
      const result = store.inferSpace(C(name), rec)
      if (result !== null) row.result = result
      inferSpace.push(row)
    }
  }
  for (const rec of records.slice(0, 8)) {
    const row = { collection: 'app.bsky.feed.post' }
    if (rec !== undefined) row.record = rec
    const result = store.inferSpace('app.bsky.feed.post', rec)
    if (result !== null) row.result = result
    inferSpace.push(row)
  }

  const spaceOfRows = []
  for (const uri of URIS.filter((u) => typeof u === 'string')) {
    for (const space of [undefined, '', PERSONAL, GROUP2]) {
      const r = { uri }
      if (space !== undefined) r.space = space
      const result = store.spaceOf(r)
      const row = { record: r }
      if (result !== null) row.result = result
      spaceOfRows.push(row)
    }
  }

  return {
    about:
      'trackerStore.js, bundled. canReference(dest, uri): a missing key is undefined. namesSpace(value), nested lists and objects to depth 20. inferSpace(collection, record): `record` missing is undefined, `result` missing is null. spaceOf(record): `result` missing is null.',
    canReference,
    namesSpace,
    inferSpace,
    spaceOf: spaceOfRows,
  }
}

/* ---- js-store-pure-overlay -------------------------------------------------------- */

const LISTS = ['folders', 'challenges', 'participations', 'follows', 'likes', 'blocks', 'dashboards', 'widgets', 'checkinRecords']
const SINGLETONS = ['preferences', 'progress', 'referral', 'profile', 'checkins']
const LIST_COLLECTION = { folders: 'folder', challenges: 'challenge', participations: 'challengeParticipant', follows: 'follow', likes: 'like', blocks: 'block', dashboards: 'dashboard', widgets: 'dashboard.widget', checkinRecords: 'checkin' }

// The slices as the store holds them, with every key.
function fullSlices(s) {
  const out = { trackers: s.trackers || [], entriesByTracker: s.entriesByTracker || {} }
  for (const k of LISTS) out[k] = s[k] || []
  for (const k of SINGLETONS) out[k] = s[k] ?? null
  return out
}
// The slices as the fixture writes them: an empty list and a null singleton left out.
function compact(s) {
  const out = {}
  for (const [k, v] of Object.entries(s)) {
    if (v == null) continue
    if (Array.isArray(v) && !v.length) continue
    if (k === 'entriesByTracker' && !Object.keys(v).length) continue
    out[k] = v
  }
  return out
}

function op(type, coll, rkey, { record, space = null, ts, id, queued }) {
  const o = { key: space ? `${ME}::${space}::${coll}::${rkey}` : `${ME}::${coll}::${rkey}`, id, did: ME, type, collection: coll, rkey }
  if (type === 'put') o.record = record
  o.space = space
  o.ts = ts
  return { op: o, queued }
}

// 02 §5.5's computed case, as the spec writes it.
function specOverlayCase() {
  const T1 = pubUri(C('number'), 't1')
  const slices = {
    trackers: [
      record(C('number'), 't1', { name: 'Run', updatedAt: '2026-10-18T08:00:00.000Z' }, { cid: 'c1', substrate: 'number' }),
      record(C('list'), 't2', { name: 'Notes' }, { cid: 'c2', substrate: 'list' }),
    ],
    entriesByTracker: { [T1]: [record(C('entry'), 'old', { tracker: T1, date: '2026-10-17', value: 1 })] },
    folders: [{ uri: 'f', rkey: 'f1', value: { name: 'Remote newer', updatedAt: '2026-10-18T12:00:00.000Z' } }],
    preferences: { uri: 'p', cid: 'cp', rkey: 'self', value: { theme: 'dark', updatedAt: '2026-10-18T06:00:00.000Z' } },
  }
  const local = [
    op('put', C('number'), 't1', { record: { name: 'Run 2', updatedAt: '2026-10-18T09:00:00.000Z' }, ts: 1, id: 'o1', queued: true }),
    op('put', C('entry'), 'e1', { record: { tracker: T1, date: '2026-10-18', value: 3 }, ts: 2, id: 'o2', queued: true }),
    op('delete', C('entry'), 'old', { ts: 3, id: 'o3', queued: true }),
    op('put', C('folder'), 'f1', { record: { name: 'Mine older', updatedAt: '2026-10-18T10:00:00.000Z' }, ts: 4, id: 'o4', queued: false }),
    op('put', C('folder'), 'f2', { record: { name: 'New folder', updatedAt: '2026-10-18T10:00:00.000Z' }, ts: 5, id: 'o5', queued: true }),
    op('put', C('preferences'), 'self', { record: { theme: 'light', updatedAt: '2026-10-18T09:30:00.000Z' }, ts: 6, id: 'o6', queued: true }),
    op('delete', C('list'), 't2', { ts: 7, id: 'o7', queued: true }),
  ]
  return { name: '02 §5.5', slices, local }
}

function drawOverlayCase(r, n) {
  const spaces = [null, null, null, PERSONAL, GROUP]
  const stamp = () => (r.chance(0.2) ? undefined : r.chance(0.05) ? r.pick(['', 5, null, 'zzz']) : r.pick(STAMPS))
  const valueWith = (extra) => {
    const v = { ...extra }
    const u = stamp()
    if (u !== undefined) v.updatedAt = u
    if (r.chance(0.5)) v.createdAt = r.pick(STAMPS)
    return v
  }
  const trackers = []
  const spaceOfTracker = new Map()
  for (let i = 0; i < r.int(0, 4); i++) {
    const substrate = r.pick(['number', 'time', 'list'])
    const space = r.pick(spaces)
    spaceOfTracker.set(space ? spaceRecUri(space, C(substrate), `t${i}`) : pubUri(C(substrate), `t${i}`), space)
    trackers.push(record(C(substrate), `t${i}`, valueWith({ name: `T${i}` }), { space, cid: r.chance(0.8) ? `c${i}` : undefined, substrate, uriSpaceOnly: space != null && r.chance(0.3) }))
  }
  const trackerUris = trackers.map((t) => t.uri)
  if (!trackerUris.length || r.chance(0.3)) trackerUris.push(pubUri(C('number'), 'gone'))
  const entriesByTracker = {}
  for (const uri of trackerUris) {
    if (r.chance(0.3)) continue
    const space = spaceOfTracker.get(uri) ?? null
    const list = []
    for (let i = 0; i < r.int(0, 3); i++) {
      list.push(record(C('entry'), r.pick(['e1', 'e2', 'e3', 'e4']), { tracker: uri, date: r.pick(['2026-10-16', '2026-10-17', '2026-10-18']), createdAt: r.pick(STAMPS), value: r.int(0, 9) }, { space: space || null, cid: r.chance(0.5) ? 'ce' : undefined }))
    }
    entriesByTracker[uri] = list
  }
  const slices = { trackers, entriesByTracker }
  for (const k of r.some(LISTS, 0, 3)) {
    const coll = C(LIST_COLLECTION[k])
    slices[k] = []
    for (let i = 0; i < r.int(1, 3); i++) {
      const value = k === 'checkinRecords' ? { date: r.pick(['2026-10-17', '2026-10-18']), startedAt: r.pick(STAMPS) } : valueWith({ name: `${k}${i}` })
      const space = k === 'folders' || k === 'challenges' ? r.pick(spaces) : null
      slices[k].push(record(coll, k === 'checkinRecords' ? `m-2026-10-1${7 + (i % 2)}-${i}` : `r${i}`, value, { space, cid: r.chance(0.7) ? `c${k}${i}` : undefined }))
    }
  }
  for (const k of r.some(SINGLETONS, 0, 2)) slices[k] = record(C(k), 'self', valueWith({ n: k }), { cid: r.pick(['cs', '', undefined]) })

  const opColls = ['number', 'time', 'list', 'entry', 'entry', 'entry', 'folder', 'challenge', 'follow', 'checkin', 'checkins', 'preferences', 'profile', 'timer', 'comment', 'dashboard.widget']
  const local = []
  const keys = new Set()
  const count = r.int(0, 6)
  for (let i = 0; i < count; i++) {
    const coll = r.pick(opColls)
    const type = r.chance(0.7) ? 'put' : 'delete'
    let space = r.pick(spaces)
    let rkey
    if (['checkins', 'preferences', 'profile', 'timer'].includes(coll)) {
      rkey = r.chance(0.85) ? 'self' : 'other'
      if (r.chance(0.7)) space = null
    } else if (coll === 'entry') rkey = r.pick(['e1', 'e2', 'e3', 'e5'])
    else if (['number', 'time', 'list'].includes(coll)) rkey = r.pick(['t0', 't1', 't2', 't3', 'tn'])
    else if (coll === 'checkin') rkey = r.pick(['m-2026-10-17-0', 'm-2026-10-18-1', 'm-2026-10-18-2'])
    else rkey = r.pick(['r0', 'r1', 'r2', 'rn'])
    const key = space ? `${space}|${coll}|${rkey}` : `${coll}|${rkey}`
    if (keys.has(key)) continue
    keys.add(key)
    let rec
    if (type === 'put') {
      if (coll === 'entry') {
        rec = { date: r.pick(['2026-10-16', '2026-10-18']), createdAt: r.pick(STAMPS), value: r.int(0, 9) }
        const t = r.chance(0.1) ? r.pick(['', 0, 5]) : r.chance(0.1) ? undefined : r.pick(trackerUris)
        if (t !== undefined) rec.tracker = t
        if (r.chance(0.2)) rec.updatedAt = r.pick(STAMPS)
      } else if (coll === 'checkin') rec = { date: r.pick(['2026-10-17', '2026-10-18']), startedAt: r.pick(STAMPS) }
      else rec = valueWith({ name: `op${i}` })
      if (r.chance(0.3)) rec = { $type: C(coll), ...rec }
    }
    local.push(op(type, C(coll), rkey, { record: rec, space, ts: r.pick([1000, 1000, 2000, 3000, 3000, 4000]), id: `o${n}-${i}`, queued: r.chance(0.5) }))
  }
  return { name: `drawn ${n}`, slices, local }
}

async function jsOverlay(load, fail, { times, seed }) {
  const store = await bundleStore(fail)
  store.__storePureSet({ did: ME })
  const cases = [specOverlayCase()]
  // An entry delete that empties a list removes its key; a space op only finds
  // rows in its space; a singleton op in a space or under another key, a timer
  // op and a comment op are passed over.
  const T = pubUri(C('time'), 'tt')
  cases.push({
    name: 'edges',
    slices: {
      trackers: [record(C('time'), 'tt', { name: 'Clock' }, { substrate: 'time' })],
      entriesByTracker: { [T]: [record(C('entry'), 'e1', { tracker: T, date: '2026-10-18' })], [`${T}x`]: [] },
      preferences: record(C('preferences'), 'self', { theme: 'dark' }, { cid: 'cp' }),
    },
    local: [
      op('delete', C('entry'), 'e1', { space: PERSONAL, ts: 1, id: 'a', queued: true }),
      op('delete', C('entry'), 'e1', { ts: 2, id: 'b', queued: true }),
      op('put', C('preferences'), 'self', { record: { theme: 'light' }, space: PERSONAL, ts: 3, id: 'c', queued: true }),
      op('put', C('preferences'), 'mine', { record: { theme: 'light' }, ts: 4, id: 'd', queued: true }),
      op('put', C('timer'), 'self', { record: { tracker: T, startedAt: STAMPS[0] }, ts: 5, id: 'e', queued: true }),
      op('put', C('comment'), 'k1', { record: { text: 'hi' }, ts: 6, id: 'f', queued: true }),
      op('delete', C('checkins'), 'self', { ts: 7, id: 'g', queued: false }),
    ],
  })
  // Writes laid by `ts`, not in the Map's order (two new folders put first
  // in turn), and occurrences re-sorted after any write.
  cases.push({
    name: 'order',
    slices: {
      folders: [record(C('folder'), 'f0', { name: 'Old' })],
      checkinRecords: [record(C('checkin'), 'm-2026-10-18-2', { date: '2026-10-18', startedAt: STAMPS[3] }), record(C('checkin'), 'm-2026-10-17-1', { date: '2026-10-17' }), record(C('checkin'), 'm-2026-10-18-1', { date: '2026-10-18', startedAt: STAMPS[0] })],
    },
    local: [
      op('put', C('folder'), 'f2', { record: { name: 'Second' }, ts: 3000, id: 'a', queued: true }),
      op('put', C('folder'), 'f1', { record: { name: 'First' }, ts: 1000, id: 'b', queued: false }),
      op('put', C('folder'), 'f3', { record: { name: 'Tied' }, ts: 1000, id: 'c', queued: true }),
      op('put', C('comment'), 'k', { record: { text: 'x' }, ts: 500, id: 'd', queued: true }),
    ],
  })
  cases.push({ name: 'no writes', slices: { trackers: [record(C('number'), 'b', { updatedAt: STAMPS[0] }, { substrate: 'number' }), record(C('number'), 'a', { updatedAt: STAMPS[4] }, { substrate: 'number' })], checkinRecords: [record(C('checkin'), 'm-2026-10-18-1', { date: '2026-10-18' }), record(C('checkin'), 'm-2026-10-17-1', { date: '2026-10-17' })] }, local: [] })
  for (let t = 0; t < times; t++) {
    const r = random(0x3a11 + seed + t)
    for (let n = 0; n < 62; n++) cases.push(drawOverlayCase(r, t * 1000 + n))
  }
  const rows = cases.map(({ name, slices, local }) => {
    const input = fullSlices(clone(slices))
    const map = new Map(clone(local).map((w) => [w.op.key, w]))
    const out = store.overlayLocalWrites(input, map)
    return { name, slices: compact(fullSlices(slices)), local, result: compact(clone(out)) }
  })
  return {
    about:
      'trackerStore.js, bundled, with did = did:plc:me. overlayLocalWrites(slices, new Map(local by op.key)). slices and result: the store\'s slices, an empty list and a null singleton left out (all keys were passed). local: [{ op, queued }] in the Map\'s order. The first case is 02 §5.5\'s.',
    did: ME,
    cases: rows,
  }
}

/* ---- js-store-pure-overlay-entries ------------------------------------------------------ */

// Entry writes alone, many to a list: the lists come in unsorted, hold one
// rkey twice (so which record a put replaces, and whose cid it keeps,
// depends on the order the list is in at that write), tie on `date` and
// `createdAt`, and are put to, deleted from and emptied in turn. Every
// entry has its own cid, so the one a put keeps shows.
function drawEntryCase(r, n) {
  const spaces = [null, null, null, PERSONAL]
  const rkeys = ['e0', 'e1', 'e2', 'e3', 'e4']
  const trackers = []
  for (let i = 0; i < r.int(1, 2); i++) {
    const substrate = r.pick(['number', 'list'])
    trackers.push(record(C(substrate), `t${i}`, { name: `T${i}` }, { space: r.pick(spaces), substrate }))
  }
  const uris = trackers.map((t) => t.uri)
  const entryValue = (tracker) => {
    const v = { tracker }
    if (!r.chance(0.1)) v.date = r.pick(['2026-10-16', '2026-10-17', '2026-10-18'])
    if (!r.chance(0.15)) v.createdAt = r.pick(STAMPS.slice(0, 3))
    if (r.chance(0.3)) v.updatedAt = r.pick(STAMPS)
    v.value = r.int(0, 9)
    return v
  }
  const entriesByTracker = {}
  const held = []
  for (const uri of uris) {
    if (r.chance(0.15)) continue
    const list = []
    const drawn = []
    for (let i = 0; i < r.int(0, 9); i++) {
      // A record of a key the list already holds, more often than chance would draw one.
      const [rkey, space] = drawn.length && r.chance(0.5) ? r.pick(drawn) : [r.pick(rkeys), r.pick(spaces)]
      drawn.push([rkey, space])
      held.push([rkey, space])
      list.push(record(C('entry'), rkey, entryValue(uri), { space, cid: `c${n}-${i}`, uriSpaceOnly: r.chance(0.2) }))
    }
    entriesByTracker[uri] = list
  }
  const local = []
  const keys = new Set()
  for (let i = 0; i < r.int(2, 12); i++) {
    const type = r.chance(0.75) ? 'put' : 'delete'
    // Mostly a key some list holds.
    const [rkey, space] = held.length && r.chance(0.6) ? r.pick(held) : [r.pick(rkeys), r.pick(spaces)]
    const key = `${space}|${rkey}`
    if (keys.has(key)) continue
    keys.add(key)
    const rec = type === 'put' ? entryValue(r.chance(0.1) ? pubUri(C('number'), 'new') : r.pick(uris)) : undefined
    local.push(op(type, C('entry'), rkey, { record: rec, space, ts: r.pick([1, 2, 2, 3, 4]), id: `o${n}-${i}`, queued: r.chance(0.5) }))
  }
  return { name: `entries ${n}`, slices: { trackers, entriesByTracker }, local }
}

async function jsOverlayEntries(load, fail, { times, seed }) {
  const store = await bundleStore(fail)
  store.__storePureSet({ did: ME })
  const cases = []
  for (let t = 0; t < times; t++) {
    const r = random(0x3a12 + seed + t)
    for (let n = 0; n < 36; n++) cases.push(drawEntryCase(r, t * 1000 + n))
  }
  const rows = cases.map(({ name, slices, local }) => {
    const input = fullSlices(clone(slices))
    const map = new Map(clone(local).map((w) => [w.op.key, w]))
    const out = store.overlayLocalWrites(input, map)
    return { name, slices: compact(fullSlices(slices)), local, result: compact(clone(out)) }
  })
  return {
    about:
      "trackerStore.js, bundled, with did = did:plc:me. overlayLocalWrites(slices, new Map(local by op.key)) over entry writes alone, spelled as js-store-pure-overlay.json spells them: up to twelve writes over one or two trackers' lists, lists that come in unsorted and hold one rkey twice, ties on date and createdAt, every entry its own cid.",
    did: ME,
    cases: rows,
  }
}

/* ---- js-store-pure-clock ---------------------------------------------------------------- */

const T = (hm) => `2026-10-18T${hm}:00.000Z`
const READ_URI = pubUri(C('time'), 't2')
const SP = spaceRecUri(PERSONAL, C('time'), 's1')
const clock = (trackerUri, startedAt, category = null, note = null) => ({ trackerUri, startedAt, category, note })
const timerRec = (value) => ({ uri: pubUri(C('timer'), 'self'), cid: 'ct', rkey: 'self', value })
// A timer op as a case spells it: `type`, the put's `tracker` and
// `startedAt` (its record is `{ $type, tracker, startedAt, createdAt }`, the
// tracker left out where there is none), `ts`, `queued`. `timerWrite` makes
// the `{ op, queued }` the store's localWritesFor holds.
const timerOp = (type, { tracker, startedAt, ts, queued }) => ({ type, ...(tracker !== undefined ? { tracker } : {}), ...(startedAt !== undefined ? { startedAt } : {}), ts, queued })
function timerWrite(l) {
  if (!l) return undefined
  let record
  if (l.type === 'put') {
    record = { $type: C('timer') }
    if (l.tracker !== undefined) record.tracker = l.tracker
    record.startedAt = l.startedAt
    record.createdAt = l.startedAt
  }
  return op(l.type, C('timer'), 'self', { record, ts: l.ts, id: `timer-${l.ts}`, queued: l.queued })
}

function specClockCases() {
  const run10 = clock(RUN, T('10:00'))
  const sp10 = clock(SP, T('10:00'))
  const rec = (t, s, extra = {}) => ({ $type: C('timer'), tracker: t, startedAt: s, createdAt: s, ...extra })
  const put = (t, s, queued) => timerOp('put', { tracker: t, startedAt: s, ts: Date.parse(s), queued })
  const del = (hm, queued) => timerOp('delete', { ts: Date.parse(T(hm)), queued })
  return [
    { name: 'A', current: run10, read: rec(READ_URI, T('09:00')), epochMoved: true },
    { name: 'B', current: run10, read: 'failed' },
    { name: 'C', current: null, read: 'absent' },
    { name: 'D', current: null, read: rec(READ_URI, T('09:00'), { category: 'Deep' }) },
    { name: 'E', current: null, read: rec(READ_URI, T('11:00')), local: put(RUN, T('10:00'), true) },
    { name: 'F', current: null, read: rec(READ_URI, T('11:00')), local: del('10:30', true) },
    { name: 'G', current: null, read: rec(READ_URI, T('11:00')), local: put(RUN, T('10:00'), false) },
    { name: 'H', current: null, read: rec(READ_URI, T('09:00')), local: put(RUN, T('10:00'), false) },
    { name: 'I', current: null, read: rec(READ_URI, T('11:00')), local: del('10:30', false) },
    { name: 'J', current: null, read: rec(READ_URI, T('10:00')), local: del('10:30', false) },
    { name: 'K', current: null, read: rec(SP, T('09:00')) },
    { name: 'L', current: sp10, read: 'absent' },
    { name: 'M', current: sp10, read: rec(READ_URI, T('11:00')) },
    { name: 'N', current: sp10, read: rec(READ_URI, T('09:00')) },
    { name: 'O', current: sp10, read: rec(SP, T('10:00')) },
  ]
}

function drawnClockCases() {
  const currents = [null, clock(RUN, T('10:00')), clock(SP, T('10:00'), 'Deep', 'n'), clock(SP, 'not a date')]
  const reads = [
    'failed', 'absent',
    { tracker: READ_URI, startedAt: T('09:00') },
    { tracker: READ_URI, startedAt: T('11:00'), category: 'Deep', note: 'Note' },
    { tracker: RUN, startedAt: T('10:00') },
    { tracker: SP, startedAt: T('09:00') },
    { tracker: SP, startedAt: T('10:00'), category: '' },
    { tracker: READ_URI },
    { tracker: '', startedAt: T('09:00') },
    { startedAt: T('09:00') },
    { tracker: READ_URI, startedAt: '2026-10-18T10:00:00' },
  ]
  const locals = [
    undefined,
    { type: 'put', tracker: RUN, startedAt: T('10:00'), queued: true },
    { type: 'put', tracker: RUN, startedAt: T('10:00'), queued: false },
    { type: 'put', tracker: READ_URI, startedAt: T('11:00'), queued: false },
    { type: 'put', tracker: SP, startedAt: T('09:30'), queued: false },
    { type: 'put', tracker: undefined, startedAt: T('08:00'), queued: false },
    { type: 'delete', at: T('10:30'), queued: true },
    { type: 'delete', at: T('10:30'), queued: false },
    { type: 'delete', at: null, queued: false },
  ]
  const cases = []
  let n = 0
  for (const current of currents) {
    for (const read of reads) {
      for (const l of locals) {
        let local
        if (l?.type === 'put') local = timerOp('put', { tracker: l.tracker, startedAt: l.startedAt, ts: Date.parse(T('10:15')) + n, queued: l.queued })
        else if (l) local = timerOp('delete', { ts: l.at ? Date.parse(l.at) : 0, queued: l.queued })
        const c = { name: `drawn ${n}`, current, read: typeof read === 'string' ? read : { $type: C('timer'), ...read } }
        if (local) c.local = local
        if (n % 7 === 3) c.epochMoved = true
        cases.push(c)
        n += 1
      }
    }
  }
  return cases
}

async function jsClock(load, fail) {
  const store = await bundleStore(fail)
  const rows = [...specClockCases(), ...drawnClockCases()].map((c) => {
    store.__storePureSet({ did: ME, timerEpoch: 0, state: { runningTimer: clone(c.current) } })
    const rec = c.read === 'failed' ? undefined : c.read === 'absent' ? null : timerRec(clone(c.read))
    const result = store.resolveClock(rec, timerWrite(c.local), c.epochMoved ? 1 : 0)
    return { ...c, result: clone(result) }
  })
  return {
    about:
      'trackerStore.js, bundled. resolveClock(timerRec, timerLocal, epochAtStart) with state.runningTimer = current and timerEpoch 0. read: "failed" (timerRec undefined), "absent" (null) or the timer record\'s value. local: the write of timer/self the load keeps, missing for none, as `type`, the put\'s `tracker` and `startedAt` (its record { $type, tracker, startedAt, createdAt }, no `tracker` key where none is given), `ts` and `queued`; the op is `{ key, id: "timer-<ts>", did, type, collection, rkey: "self", record, space: null, ts }`. epochMoved: epochAtStart is 1. result: what it answered, a key it left out absent. The first fifteen are 02 §5.6\'s A to O.',
    cases: rows,
  }
}

/* ---- js-store-pure-spaces ---------------------------------------------------------------- */

const SPACE_COLLS = ['number', 'time', 'list', 'dataset', 'game', 'project', 'entry', 'folder', 'challenge', 'challengeParticipant']

function spaceRecords(r, space, tag) {
  const trackers = []
  const entriesByTracker = {}
  for (let i = 0; i < r.int(0, 2); i++) {
    const substrate = r.pick(['number', 'time', 'list', 'project'])
    const t = record(C(substrate), `${tag}t${i}`, { name: `${tag}${i}`, updatedAt: r.pick(STAMPS) }, { space, substrate, cid: 'c', uriSpaceOnly: space != null && r.chance(0.2) })
    trackers.push(t)
    if (r.chance(0.7)) entriesByTracker[t.uri] = [record(C('entry'), `${tag}e${i}`, { tracker: t.uri, date: '2026-10-18', value: r.int(1, 5) }, { space })]
  }
  const list = (coll, k) => (r.chance(0.6) ? [] : [record(C(coll), `${tag}${k}`, { name: `${tag}${k}`, updatedAt: r.pick(STAMPS) }, { space })])
  return { trackers, entriesByTracker, folders: list('folder', 'f'), challenges: list('challenge', 'c'), participations: list('challengeParticipant', 'p') }
}

function drawSpaceSequence(r, n) {
  const known = [PERSONAL, GROUP, GROUP2].filter(() => r.chance(0.6))
  if (!known.length) known.push(PERSONAL)
  // What the store holds when each load lands: public records and records in each space.
  const held = spaceRecords(r, null, `s${n}p`)
  for (const [i, space] of known.entries()) {
    const sr = spaceRecords(r, space, `s${n}h${i}`)
    held.trackers.push(...sr.trackers)
    Object.assign(held.entriesByTracker, sr.entriesByTracker)
    held.folders.push(...sr.folders)
    held.challenges.push(...sr.challenges)
    held.participations.push(...sr.participations)
  }
  // A space tracker listed under an entry key the store holds without its tracker.
  if (r.chance(0.3)) held.entriesByTracker[`at://${ME}/space`] = [record(C('entry'), 'odd', { tracker: `at://${ME}/space`, date: '2026-10-18' })]
  const steps = []
  const flaky = r.pick(known)
  for (let s = 0; s < r.int(1, 5); s++) {
    let st
    const roll = r.next()
    if (roll < 0.08) st = { status: r.pick(['idle', 'checking']), supported: r.chance(0.5), reason: null }
    else if (roll < 0.14) st = { status: 'unsupported', supported: false, reason: null }
    else if (roll < 0.2) st = { status: 'unsupported', supported: false, reason: r.pick(['backend', 'pds']) }
    else st = { status: r.chance(0.9) ? 'ready' : 'checking', supported: true, reason: null }
    const uris = r.chance(0.1) ? [] : known
    const base = spaceRecords(r, null, `s${n}b${s}`)
    const bundles = []
    for (const [i, space] of uris.entries()) {
      const b = { space, ...spaceRecords(r, space, `s${n}x${s}${i}`), failed: [] }
      const failing = space === flaky ? 0.7 : 0.2
      if (r.chance(failing)) b.failed = r.some(SPACE_COLLS.map(C), 1, 4)
      if (r.chance(0.1)) b.failed = [...SPACE_COLLS.slice(0, 6).map(C), ...b.failed.filter((c) => !SPACE_COLLS.slice(0, 6).map(C).includes(c))]
      bundles.push(b)
    }
    const step = { space: { state: st, uris }, base, bundles }
    if (uris.length && r.chance(0.08)) step.throws = [r.pick(uris)]
    steps.push(step)
  }
  return { name: `drawn ${n}`, held, steps }
}

async function jsSpaces(load, fail, { times, seed }) {
  const store = await bundleStore(fail)
  const sequences = []
  for (let t = 0; t < times; t++) {
    const r = random(0x5bace + seed + t)
    for (let n = 0; n < 18; n++) sequences.push(drawSpaceSequence(r, t * 1000 + n))
  }
  // Three throws in a row, then a whole read: the '*' streak.
  const p = spaceRecords(random(7), PERSONAL, 'w')
  sequences.unshift({
    name: 'the reads throw three times',
    held: { trackers: p.trackers, entriesByTracker: p.entriesByTracker, folders: p.folders, challenges: [], participations: [] },
    steps: [0, 1, 2, 3].map((s) => ({
      space: { state: { status: 'ready', supported: true, reason: null }, uris: [PERSONAL] },
      base: { trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [] },
      bundles: [{ space: PERSONAL, trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [], failed: [] }],
      ...(s < 3 ? { throws: [PERSONAL] } : {}),
    })),
  })
  const rows = []
  for (const seq of sequences) {
    store.__storePureSet({ did: ME, agent: {}, streak: [], state: clone(seq.held) })
    const steps = []
    for (const step of seq.steps) {
      globalThis.__storePure.space = { state: step.space.state, uris: step.space.uris, bundles: Object.fromEntries(step.bundles.map((b) => [b.space, b])), throws: step.throws || [] }
      const read = new Map()
      const out = await store.mergeSpaceData(clone(step.base), read)
      steps.push({ ...step, result: clone(out), reads: [...read].map(([k, v]) => [k, [...v]]), streak: store.__storePureStreak() })
    }
    rows.push({ name: seq.name, held: seq.held, steps })
  }
  return {
    about:
      'trackerStore.js, bundled, with spaceStore.js and spaceService.js stand-ins. Each sequence is one session: _spaceFailStreak starts empty and state holds `held` (the store\'s trackers, entriesByTracker, folders, challenges, participations) for every step. A step: getSpaceState() is space.state and allSpaceUris() space.uris; loadSpaceBundle answers the bundle of that space (an empty one for a space with none) or throws for a space in `throws`; result = mergeSpaceData(base, read) (no `partial` key where it gave none); reads: the read Map as [space, collections]; streak: _spaceFailStreak after the step as [key, count].',
    sequences: rows,
  }
}

/* ---- js-store-pure-connection -------------------------------------------------------------- */

const DAYS = ['2026-10-10', '2026-10-11', '2026-10-12', '2026-10-13', '2026-10-14', '2026-10-15', '2026-10-16', '2026-10-17', '2026-10-18']

async function connectionRow(load, r, n, given) {
  const { deterministicEntryRkey } = await load('src/utils/tid.js')
  const space = given ? given.space : r.chance(0.2) ? PERSONAL : null
  const rkey = `conn${n}`
  const uri = space ? spaceRecUri(space, C('number'), rkey) : pubUri(C('number'), rkey)
  const scale = given ? given.scale : r.chance(0.2) ? 1 : 0
  const connectedAt = given ? given.connectedAt : `${r.pick(DAYS.slice(2, 8))}T${r.pick(['00:30', '10:00', '23:30'])}:00.000Z`
  const value = { $type: C('number'), name: `Posts ${n}`, inputMethod: 'value', scale, connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt } }
  const vis = given ? given.visibility : r.pick([undefined, 'public', 'unlisted', ''])
  if (vis !== undefined) value.visibility = vis
  const tracker = { substrate: 'number', uri, cid: 'ct', rkey, ...(space ? { space } : {}), value }
  let existing
  if (given) existing = given.existing
  else {
    existing = []
    for (const date of DAYS) {
      const roll = r.next()
      if (roll < 0.45) continue
      const e = { tracker: uri, trackerKind: 'number', date, createdAt: `${date}T12:00:00.000Z` }
      if (roll < 0.62) {
        e.value = r.int(1, 4) * (scale ? 10 : 1)
        if (r.chance(0.3)) e.auto = false
        if (r.chance(0.2)) e.backfill = true
      } else {
        e.auto = r.chance(0.9) ? true : 1
        const v = r.int(0, 4) * (scale ? 10 : 1)
        if (r.chance(0.1)) {
          // a value the JS reads with Number(): text, or none
        } else e.value = r.chance(0.1) ? String(v) : v
        if (r.chance(0.3)) e.backfill = true
      }
      existing.push(e)
    }
  }
  const entries = []
  for (const e of existing) entries.push({ uri: (space ? `${space}/${ME}/${C('entry')}/` : `at://${ME}/${C('entry')}/`) + (await deterministicEntryRkey(uri, e.date)), rkey: await deterministicEntryRkey(uri, e.date), ...(space ? { space } : {}), value: { $type: C('entry'), ...e } })
  let records
  if (given) records = given.records
  else {
    records = []
    for (let i = 0; i < r.int(0, 14); i++) {
      const day = r.pick(DAYS)
      records.push(r.chance(0.05) ? { text: 'no date' } : { createdAt: `${day}T${r.pick(['00:10', '09:00', '22:59', '23:30'])}:00.000Z` })
    }
  }
  const history = given ? given.history : r.chance(0.4)
  const capped = given ? given.capped : r.chance(0.4)
  return { name: given?.name ?? `drawn ${n}`, tracker, existing: entries, records, history, capped }
}

function specConnectionRows() {
  const at = (date, v, auto) => ({ tracker: '', trackerKind: 'number', date, value: v, createdAt: `${date}T12:00:00.000Z`, ...(auto ? { auto: true } : {}) })
  const existing = [at('2026-10-14', 1, true), at('2026-10-15', 2, true), at('2026-10-16', 5, false), at('2026-10-17', 3, true)]
  const post = (date, n) => Array.from({ length: n }, () => ({ createdAt: `${date}T09:00:00.000Z` }))
  const forward = [...post('2026-10-15', 2), ...post('2026-10-16', 4), ...post('2026-10-17', 7), ...post('2026-10-18', 1)]
  const history = [...post('2026-10-13', 1), ...post('2026-10-15', 2), ...post('2026-10-17', 7)]
  const base = { space: null, scale: 0, connectedAt: '2026-10-15T10:00:00.000Z', visibility: undefined, existing }
  return [
    { ...base, name: '02 §5.20 forward', records: forward, history: false, capped: false },
    { ...base, name: '02 §5.20 history, not capped', records: history, history: true, capped: false },
    { ...base, name: '02 §5.20 history, capped', records: history, history: true, capped: true },
  ]
}

async function jsConnection(load, fail, { times, seed }) {
  const store = await bundleStore(fail)
  const { deriveEntries, localDateOf } = await load('src/utils/connection.js')
  const plans = []
  for (const [i, given] of specConnectionRows().entries()) plans.push(await connectionRow(load, null, `s${i}`, given))
  for (const p of plans) for (const e of p.existing) e.value.tracker = p.tracker.uri
  for (let t = 0; t < times; t++) {
    const r = random(0xc0ec + seed + t)
    for (let n = 0; n < 70; n++) plans.push(await connectionRow(load, r, t * 1000 + n))
  }
  const nav0 = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: false }, configurable: true, writable: true })
  const rows = []
  try {
    for (const p of plans) {
      store.__storePureSet({ did: ME, agent: {}, state: { status: 'ready', trackers: [clone(p.tracker)], entriesByTracker: { [p.tracker.uri]: clone(p.existing) } } })
      globalThis.__storePure.ops = []
      globalThis.__storePure.conn = { records: p.records, capped: p.capped }
      const result = await store.syncConnectedTracker(clone(p.tracker), { history: p.history })
      store.__storePureQuiet()
      const conn = p.tracker.value.connection
      const since = p.history ? null : localDateOf(conn.connectedAt)
      const derived = deriveEntries(p.records, conn, p.tracker.value.scale || 0, { since }).map((e) => [e.value.date, e.value.value])
      const ops = globalThis.__storePure.ops.map((o) => ({ type: o.type, rkey: o.rkey, ...(o.space ? { space: o.space } : {}), ...(o.type === 'put' ? { record: o.record } : {}) }))
      rows.push({ ...p, derived, result, ops })
    }
  } finally {
    if (nav0) Object.defineProperty(globalThis, 'navigator', nav0)
    else delete globalThis.navigator
  }
  return {
    about:
      'trackerStore.js, bundled, with connectionService.js a stand-in. For each row: state.trackers is [tracker] and its entries `existing`; listForeignRecords answers `records` and `capped`; result = syncConnectedTracker(tracker, { history }); ops: every op it queued, in order (`space` absent for the public repo, `record` for a put). derived: utils/connection.js#deriveEntries of the same records with the sync\'s `since` (connectedAt\'s local day, none for history) as [date, value]. The first three are 02 §5.20\'s. London.',
    rows,
  }
}

/* ---- registration ------------------------------------------------------------------ */

const FIXTURES = {
  'js-store-pure-leak': (load, fail) => jsLeak(load, fail),
  'js-store-pure-overlay': (load, fail, opts) => jsOverlay(load, fail, opts),
  'js-store-pure-overlay-entries': (load, fail, opts) => jsOverlayEntries(load, fail, opts),
  'js-store-pure-clock': (load, fail) => jsClock(load, fail),
  'js-store-pure-spaces': (load, fail, opts) => jsSpaces(load, fail, opts),
  'js-store-pure-connection': (load, fail, opts) => jsConnection(load, fail, opts),
}
const DEPTH = { 'js-store-pure-leak': 2, 'js-store-pure-overlay': 2, 'js-store-pure-overlay-entries': 2, 'js-store-pure-clock': 2, 'js-store-pure-spaces': 2, 'js-store-pure-connection': 2 }

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, ONCE), { zone: LONDON, depth: DEPTH[name] })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn cases from seeds moved on by `seed`. Nothing here writes a
 * file. A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_STORE_PURE_FIXTURES naming that folder (JSStorePureFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * `load` is import() of a path from the repo root and `fail` throws. Run it
 * with TZ=Europe/London.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}

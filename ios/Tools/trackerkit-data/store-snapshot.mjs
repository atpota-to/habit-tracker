// F-store-snapshot (02 §1.2, §2.7, §3.6, §5.21; unit 3i of K3.3): the store's
// cold-paint snapshot, read and written by the web's own code, so the Swift
// port (Store/Persistence/StoreSnapshot.swift, SnapshotCache.swift) is checked
// against what trackerStore.js paints and writes back.
//
//   js-store-snapshot.json  for each cached text: whether initTrackers paints
//                           from it, and what persist() writes straight after
//                           the paint; and the same for the preview account's
//                           snapshots (scripts/preview/fixture.mjs)
//
// How it is run: trackerStore.js is bundled (esbuild, as scripts/check-shell.mjs
// bundles it) with its outbox in memory and an export of `persist` and `known`
// added at the end. localStorage is a Map of this file's and the device is
// offline, so initTrackers paints and its resync reads nothing. For each case
// the text is set under `tracker-cache-v2-<did>`, the store is reset, and
// initTrackers runs; then persist() writes the painted state back under the
// same key, and that text, parsed, is the answer.
//
// The cases: a list of awkward ones (what is no JSON, a value that is no
// object, each slice falsy, truthy but no list, a list of rows of every
// shape; `known` of every kind), then snapshots drawn from a seeded generator
// (mulberry32) out of the same pools, so a second run writes the same bytes.
// The preview account's six variants at 20:20 in London are the files
// preview-london-2026-10-18T2020.json holds (the same buildFixture call);
// they are not written again here. Each is painted with a `known` added, and
// the exporter stops unless what persist() writes is the snapshot itself with
// that `known` filtered, which is what the Swift test then holds its own
// re-encoding to.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'
const STORE_JS = 'src/state/trackerStore.js'
const ME = 'did:plc:me'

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

const ONCE = { times: 1, seed: 0 }

/* ---- the bundled store --------------------------------------------------------- */

const OUTBOX_IN_MEMORY = `
const ops = new Map()
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export async function deleteOp(key) { ops.delete(key) }
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`

const PRIVATE = ['persist', 'known', 'cacheKey']

async function bundleStore(fail) {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  const entry = path.join(ROOT, STORE_JS)
  const standIns = { [path.join(ROOT, 'src/state/outbox.js')]: OUTBOX_IN_MEMORY }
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
            build.onLoad({ filter: /trackerStore\.js$/ }, (a) => (a.path === entry ? { contents: `${fs.readFileSync(entry, 'utf8')}\nexport { ${PRIVATE.join(', ')} }\n`, loader: 'js' } : null))
          },
        },
      ],
    })
  } catch (err) {
    fail(`${STORE_JS} did not bundle:\n${err.message}`)
  }
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

// localStorage and an offline navigator, for as long as `fn` runs.
async function withDevice(fn) {
  const items = new Map()
  const storage = {
    getItem: (k) => (items.has(String(k)) ? items.get(String(k)) : null),
    setItem: (k, v) => void items.set(String(k), String(v)),
    removeItem: (k) => void items.delete(String(k)),
    clear: () => items.clear(),
    key: (i) => [...items.keys()][i] ?? null,
    get length() {
      return items.size
    },
  }
  const saved = ['localStorage', 'navigator'].map((name) => [name, Object.getOwnPropertyDescriptor(globalThis, name)])
  Object.defineProperty(globalThis, 'localStorage', { value: storage, configurable: true, writable: true })
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: false }, configurable: true, writable: true })
  try {
    return await fn(items)
  } finally {
    for (const [name, d] of saved) {
      if (d) Object.defineProperty(globalThis, name, d)
      else delete globalThis[name]
    }
  }
}

// What the store paints from `text` and writes back: { status, persisted,
// known }, or { threw } when initTrackers throws (its findSessionConflicts
// walks every entry list, and a list that is no list, or a null entry, is
// a TypeError there: nothing is painted and the error reaches the caller).
async function paintAndPersist(store, items, did, text, fail) {
  store.resetTrackers()
  // Let what resetTrackers and the last case started settle first.
  await new Promise((r) => setTimeout(r, 0))
  items.clear()
  const key = store.cacheKey(did)
  if (text != null) items.set(key, text)
  try {
    store.initTrackers({ fake: true }, did)
  } catch (err) {
    if (!(err instanceof TypeError)) fail(`initTrackers threw something else than a TypeError: ${err}`)
    if (store.getTrackerState().status !== 'idle') fail('initTrackers painted and then threw')
    await new Promise((r) => setTimeout(r, 0))
    return { status: 'idle', threw: String(err.message) }
  }
  const state = store.getTrackerState()
  if (state.status !== 'ready' && state.status !== 'loading') fail(`initTrackers left the status ${state.status}`)
  if (state.loadedAt !== null || state.settledAt !== null || state.error !== null) fail('initTrackers painted a load fact')
  const answer = { status: state.status }
  if (state.status === 'ready') {
    items.delete(key)
    store.persist()
    const written = items.get(key)
    if (written == null) fail('persist() wrote nothing')
    answer.persisted = JSON.parse(written)
    answer.known = [...store.known]
    if (JSON.stringify(answer.known) !== JSON.stringify(answer.persisted.known)) fail('persist() wrote another known than the store holds')
  }
  await new Promise((r) => setTimeout(r, 0))
  return answer
}

/* ---- the pools ------------------------------------------------------------------ */

const TRACKER = (substrate, rkey) => `at://${ME}/${NS}.${substrate}/${rkey}`
const PERSONAL = `at://${ME}/space/${NS}.personal/self`
const SPACE_TRACKER = `${PERSONAL}/${ME}/${NS}.time/3kspace`

// Values a slice can hold that are not what the store writes.
const ODD = [null, false, 0, '', 'x', 5, true, {}, { a: 1 }, ['x']]

const trackerRows = [
  { substrate: 'number', uri: TRACKER('number', '3krun'), cid: 'bafyrun', rkey: '3krun', value: { $type: `${NS}.number`, name: 'Run' } },
  { substrate: 'time', uri: SPACE_TRACKER, cid: 'bafytime', rkey: '3kspace', space: PERSONAL, value: { $type: `${NS}.time`, name: 'Read' } },
  { kind: 'list', uri: TRACKER('list', '3kjournal'), cid: null, rkey: '3kjournal', value: { name: 'Journal' } },
  { rkey: '3knotype', value: { $type: `${NS}.dataset`, name: 'Lifts' } },
  { uri: TRACKER('game', '3kdarts'), value: { name: 'Darts' } },
  { rkey: '3knothing', value: { name: 'Nothing says' } },
  { substrate: 'habit', rkey: '3khabit', value: { $type: `${NS}.project`, name: 'Retired kind' } },
  { value: { $type: `${NS}.number` } },
  { substrate: 'number', uri: TRACKER('number', '3kextra'), cid: 'bafyx', rkey: '3kextra', value: { $type: `${NS}.number` }, extra: 'kept by the JS', kind: 'number' },
  null,
  5,
  'row',
  [],
]

const entryRows = (trackerUri) => [
  { uri: `at://${ME}/${NS}.entry/2026-10-18-aa`, cid: 'bafye', rkey: '2026-10-18-aa', value: { $type: `${NS}.entry`, tracker: trackerUri, date: '2026-10-18', value: 1 } },
  { rkey: '3kopt', value: { $type: `${NS}.entry`, tracker: trackerUri, date: '2026-10-18' } },
  { rkey: '3kbare', value: { date: '2026-10-17' } },
  { rkey: '', value: {} },
  { cid: 'bafyonly' },
  { rkey: '3kspaced', space: PERSONAL, value: { $type: `${NS}.entry` } },
  null,
  'entry',
]

const listRows = (collection) => [
  { uri: `at://${ME}/${collection}/3krow`, cid: 'bafyrow', rkey: '3krow', value: { $type: collection, n: 1 } },
  { uri: `at://${ME}/${collection}/3krow2`, cid: null, rkey: '3krow2', value: { n: 2 } },
  { rkey: '3kopt', value: { n: 3 } },
  { uri: `${PERSONAL}/${ME}/${collection}/3kinspace`, rkey: '3kinspace', space: PERSONAL, value: { $type: collection } },
  { rkey: '3kspaceonly', space: PERSONAL, value: {} },
  { uri: `at://${ME}/${collection}/3kfromuri` },
  { value: { n: 4 } },
  {},
  null,
  7,
]

const LISTS = {
  folders: `${NS}.folder`,
  challenges: `${NS}.challenge`,
  participations: `${NS}.challengeParticipant`,
  follows: `${NS}.follow`,
  likes: `${NS}.like`,
  blocks: `${NS}.block`,
  dashboards: `${NS}.dashboard`,
  widgets: `${NS}.dashboard.widget`,
  checkinRecords: `${NS}.checkin`,
}
const SINGLETONS = { preferences: `${NS}.preferences`, progress: `${NS}.progress`, referral: `${NS}.referral`, profile: `${NS}.profile`, checkins: `${NS}.checkins` }

const singletonRows = (collection) => [
  { uri: `at://${ME}/${collection}/self`, cid: 'bafyself', rkey: 'self', value: { $type: collection, createdAt: '2026-10-01T09:00:00.000Z' } },
  { uri: `at://${ME}/${collection}/self`, cid: null, rkey: 'self', value: { $type: collection } },
  { rkey: 'self', value: {} },
  { value: { $type: collection } },
  { uri: `at://${ME}/${collection}/self` },
]

const clocks = [
  { trackerUri: TRACKER('time', '3kread'), startedAt: '2026-10-18T19:00:00.000Z', category: 'Novel', note: null },
  { trackerUri: TRACKER('time', '3kread'), startedAt: '2026-10-18T19:00:00.000Z', category: null, note: 'Chapter 4' },
  { trackerUri: TRACKER('time', '3kread'), startedAt: '2026-10-18T19:00:00.000Z' },
  { trackerUri: SPACE_TRACKER, startedAt: '2026-10-18T19:00:00.000Z', category: 3, note: { a: 1 } },
  { startedAt: '2026-10-18T19:00:00.000Z', category: 'Novel', note: null },
  { trackerUri: TRACKER('time', '3kread'), startedAt: 5 },
  { trackerUri: '', startedAt: '', category: '', note: '' },
]

const knowns = [
  ['preferences', 'bogus'],
  ['checkins', 'preferences', 'checkins', 'profile', 'progress', 'referral'],
  ['toString', 'constructor', '__proto__', 'hasOwnProperty', 'valueOf', 'profile'],
  [5, null, true, ['profile'], { preferences: 1 }, 'Preferences', 'profile ', ' progress', 'referral'],
  [],
  'preferences',
  { preferences: true },
  5,
  null,
]

/* ---- the cases ------------------------------------------------------------------- */

function awkwardCases() {
  const cases = []
  const add = (name, value) => cases.push({ name, text: JSON.stringify(value) })
  // What readCache gives null for, and values that are no object.
  cases.push({ name: 'no snapshot', text: null })
  cases.push({ name: 'text: empty', text: '' })
  cases.push({ name: 'text: not JSON', text: '{"trackers": [' })
  cases.push({ name: 'text: a trailing comma', text: '{"trackers": [],}' })
  for (const value of [null, 5, 'x', true, [], [{ trackers: [] }]]) add(`not an object: ${JSON.stringify(value)}`, value)
  // The paint rule: an empty list paints; no key or a falsy value does not; a
  // truthy value that is no list does.
  add('02 §5.21: an empty trackers paints', { trackers: [] })
  add('no trackers key', { folders: [], known: ['preferences'] })
  for (const value of ODD) add(`trackers ${JSON.stringify(value)}`, { trackers: value })
  // 02 §5.21's known row, then known of every kind.
  for (const known of knowns) add(`known ${JSON.stringify(known)}`, { trackers: [], known })
  // Each slice odd, and each holding every row shape.
  add('tracker rows of every shape', { trackers: trackerRows })
  for (const value of [null, 5, 'x', [], [[]], { [TRACKER('number', '3krun')]: null }, { a: 'x', b: 5, c: {} }]) {
    add(`entriesByTracker ${JSON.stringify(value)}`, { trackers: [], entriesByTracker: value })
  }
  add('entry rows of every shape, public and in a space', {
    trackers: [],
    entriesByTracker: { [TRACKER('number', '3krun')]: entryRows(TRACKER('number', '3krun')), [SPACE_TRACKER]: entryRows(SPACE_TRACKER), [TRACKER('list', 'none')]: [] },
  })
  for (const [slice, collection] of Object.entries(LISTS)) {
    add(`${slice}: rows of every shape`, { trackers: [], [slice]: listRows(collection) })
    add(`${slice}: no list`, { trackers: [], [slice]: { 0: listRows(collection)[0] } })
  }
  for (const [slice, collection] of Object.entries(SINGLETONS)) {
    singletonRows(collection).forEach((row, i) => add(`${slice}: row ${i + 1}`, { trackers: [], [slice]: row }))
    for (const value of ODD) add(`${slice} ${JSON.stringify(value)}`, { trackers: [], [slice]: value })
  }
  clocks.forEach((clock, i) => add(`runningTimer: clock ${i + 1}`, { trackers: [], runningTimer: clock }))
  for (const value of ODD) add(`runningTimer ${JSON.stringify(value)}`, { trackers: [], runningTimer: value })
  // A key the store does not write, and every key the store writes.
  add('a key persist() does not write', { trackers: [], timerConflicts: [{ trackerUri: 'x' }], status: 'error', loadedAt: 5, refused: ['x'] })
  return cases
}

function drawnCases(rand, count) {
  const cases = []
  const maybe = (p, value) => (rand.chance(p) ? value() : undefined)
  const some = (rows) => {
    const out = []
    for (let k = rand.int(0, 4); k > 0; k--) out.push(rand.pick(rows))
    return out
  }
  for (let s = 0; s < count; s++) {
    const snap = {}
    snap.trackers = rand.chance(0.8) ? some(trackerRows) : rand.pick(ODD)
    const entries = maybe(0.7, () => {
      if (rand.chance(0.15)) return rand.pick(ODD)
      const byTracker = {}
      for (const t of [TRACKER('number', '3krun'), SPACE_TRACKER, TRACKER('list', '3kjournal')]) {
        // A null entry, or a list that is no list, makes the JS's paint throw
        // (findSessionConflicts), so most draws leave both out.
        if (rand.chance(0.6)) byTracker[t] = rand.chance(0.9) ? some(entryRows(t).filter((r) => r !== null || rand.chance(0.1))) : rand.pick(ODD)
      }
      return byTracker
    })
    if (entries !== undefined) snap.entriesByTracker = entries
    for (const [slice, collection] of Object.entries(LISTS)) {
      const value = maybe(0.4, () => (rand.chance(0.85) ? some(listRows(collection)) : rand.pick(ODD)))
      if (value !== undefined) snap[slice] = value
    }
    for (const [slice, collection] of Object.entries(SINGLETONS)) {
      const value = maybe(0.5, () => (rand.chance(0.7) ? rand.pick(singletonRows(collection)) : rand.pick(ODD)))
      if (value !== undefined) snap[slice] = value
    }
    const clock = maybe(0.4, () => (rand.chance(0.8) ? rand.pick(clocks) : rand.pick(ODD)))
    if (clock !== undefined) snap.runningTimer = clock
    const known = maybe(0.6, () => (rand.chance(0.8) ? rand.pick(knowns) : rand.pick(ODD)))
    if (known !== undefined) snap.known = known
    cases.push({ name: `drawn ${s + 1}`, text: JSON.stringify(snap) })
  }
  return cases
}

/* ---- the preview account ------------------------------------------------------------ */

const PREVIEW_BUILT = '2026-10-18T20:20'
const PREVIEW_VARIANTS = ['artboard', 'evening:2', 'random-due', 'count', 'no-checkins', 'dashboards']
const PREVIEW_KNOWN = ['profile', 'bogus', 'preferences', 'profile', 'checkins']

async function previews(store, items, load, fail) {
  const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
  const out = []
  for (const variant of PREVIEW_VARIANTS) {
    const { snapshot } = buildFixture(PREVIEW_DID, new Date(PREVIEW_BUILT), { variant })
    const text = JSON.stringify({ ...snapshot, known: PREVIEW_KNOWN })
    const answer = await paintAndPersist(store, items, PREVIEW_DID, text, fail)
    if (answer.status !== 'ready') fail(`the preview account's ${variant} snapshot did not paint`)
    const want = JSON.stringify({ ...snapshot, known: answer.known })
    if (JSON.stringify(answer.persisted) !== want) fail(`persist() after painting the preview account's ${variant} snapshot wrote something else than the snapshot`)
    const entries = Object.values(snapshot.entriesByTracker).reduce((n, list) => n + list.length, 0)
    out.push({ variant, did: PREVIEW_DID, known: PREVIEW_KNOWN, knownAfter: answer.known, trackers: snapshot.trackers.length, entries, checkinRecords: snapshot.checkinRecords.length })
  }
  return out
}

/* ---- js-store-snapshot ---------------------------------------------------------------- */

async function jsSnapshot(load, fail, { times, seed }) {
  const store = await bundleStore(fail)
  for (const name of [...PRIVATE, 'initTrackers', 'resetTrackers', 'getTrackerState']) if (store[name] === undefined) fail(`${STORE_JS} no longer has ${name}`)
  return withDevice(async (items) => {
    const cases = [...awkwardCases(), ...drawnCases(random(0x5a95 + seed), 60 * times)]
    for (const c of cases) {
      const answer = await paintAndPersist(store, items, ME, c.text, fail)
      c.paints = answer.status === 'ready'
      if (answer.threw) c.threw = answer.threw
      if (c.paints) {
        c.persisted = answer.persisted
        c.known = answer.known
      }
    }
    const preview = await previews(store, items, load, fail)
    store.resetTrackers()
    return {
      about:
        'trackerStore.js, bundled with persist and known exported, offline, with a localStorage of the exporter\'s. Each case: `text` is set under tracker-cache-v2-<did> (`null`: no key), initTrackers(agent, did) runs, and `paints` says whether it painted (status ready; else loading). `threw` is the message when initTrackers threw instead (a TypeError in findSessionConflicts: an entry list that is no list, a null entry), which paints nothing. When it painted, persist() wrote the painted state back: `persisted` is that text parsed, and `known` is the store\'s [...known] after the paint. did is the account of every case. preview: the preview account\'s snapshots at ' +
        `${PREVIEW_BUILT} in London (preview-london-2026-10-18T2020.json's variants), each painted with \`known\` added; persist() wrote the snapshot itself back, with known as \`knownAfter\` (the exporter stops otherwise), and the counts say which snapshot it was.`,
      did: ME,
      cases,
      preview,
    }
  })
}

/* ---- registration ------------------------------------------------------------------------ */

const FIXTURES = {
  'js-store-snapshot': (load, fail, opts) => jsSnapshot(load, fail, opts),
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, ONCE), { zone: LONDON, depth: 3 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn snapshots from a seed moved on by `seed`. Nothing here writes
 * a file. A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs SnapshotTests with
 * TRACKERKIT_STORE_SNAPSHOT_FIXTURES naming that folder:
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * `load` is import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}

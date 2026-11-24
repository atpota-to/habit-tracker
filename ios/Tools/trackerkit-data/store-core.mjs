// F-store-core (02 §1.3, §1.18, §2.4, §2.21; unit 3k of K3.4): trackerStore.js's
// queue and drain run as they are, step by step, so the Swift store's core
// (Store/TrackerStore+Drain.swift, +Lifecycle.swift) is checked against the
// JS after every step.
//
//   js-store-core-drain.json   sequences of steps: writes queued (enqueuePut,
//                              enqueueDelete, enqueueDeletes), drains (flush, the
//                              debounce running out) with the answer each write
//                              gets, claims and deletions of refused trackers,
//                              toasts closed, the device going offline, time
//                              passing, sign-out and sign-in again; after each,
//                              what the store did and holds
//
// How it is run: trackerStore.js is bundled (esbuild, as
// scripts/check-shell.mjs#bundleStore does) with its outbox in memory and its
// toasts recorded, and an export of the private names the steps call added at
// the end (enqueuePut, enqueueDelete, enqueueDeletes, forgetRefused, the flush
// timer, setSync and getSync). The outbox stand-in orders ops as IndexedDB
// does (ts, then the key by UTF-16 code unit), which is the order the Swift
// outbox gives. The account is signed in with a fake agent whose reads answer
// empty and whose writes take the step's answers in order (past the end, a
// write lands). `setTimeout` is the exporter's own while a sequence runs: a
// timer fires only at a `tick` step, and only the flush's (200 ms); the sync
// words' wait never does, as the Swift rig's never moves. `Date.now()` is
// pinned and moves only at a `wait` step. Toasts stay up until a `close`
// step, as the Swift rig's do.
//
// Every sequence is either on a list of awkward ones (02 §5.18 and §5.23's
// rows and check-shell's "refused writes") or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes.
//
// How a step is spelled: `do` is what is done, with its arguments; `answers`
// (on `flush` and `tick`) is what each write is answered, in order: "ok", or
// `{ status, code }` (a key left out is one the error lacks; `{}` is an error
// with no status, a request that got no answer). After the step, `calls` is
// the writes made (`kind` put or delete, `collection`, `rkey`, `space` when it
// has one, `record` for a put), `toasts` the toasts up (`message`, `kind`),
// `refused` the store's list, `queued` the outbox's ops for the account in the
// drain's order (`key`, `type`), `sync` `{ online, pending, syncing }`, `timer`
// whether a flush is set to come, `loads` how many loads the step started
// (the reads of the entries collection), and `result` what `claim` or
// `wasRefused` answered.

import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'
const STORE_JS = 'src/state/trackerStore.js'
const ME = 'did:plc:me'
const START = Date.UTC(2026, 9, 18, 19, 20) // 2026-10-18T19:20:00.000Z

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

/* ---- the records ------------------------------------------------------------ */

const C = (name) => `${NS}.${name}`
const PERSONAL = `at://${ME}/space/${NS}.personal/self`
const GROUP = `at://${ME}/space/${NS}.group/3kgroupaaa22`
const publicUri = (collection, rkey) => `at://${ME}/${collection}/${rkey}`
const spaceUri = (space, collection, rkey) => `${space}/${ME}/${collection}/${rkey}`

const tracker = (substrate, name) => ({ $type: C(substrate), name })
const entry = (trackerUri, date, value) => ({ $type: C('entry'), tracker: trackerUri, date, value })
const folder = (name, members = []) => ({ $type: C('folder'), name, members })

// Tracker keys a generated sequence draws from. Some differ only by case or
// by a letter past ASCII, so the outbox's order by code unit matters.
const TRACKER_KEYS = ['3kruntrack22a', '3kruntrack22b', '3kRuntrack22c', '3kjournal22a', '3kspacetrk22', '3kspácetrk22']
const ENTRY_KEYS = ['3kentryaaa22', '3kentrybbb22', '3kEntryccc22']
const FOLDER_KEYS = ['3kfolderaaa22', '3kfolderbbb22']

const ANSWERS = [
  'ok',
  { status: 400 },
  { status: 403 },
  { status: 404 },
  { status: 409 },
  { status: 401 },
  { status: 401, code: 'FRONTEND_SESSION_INVALID' },
  { status: 401, code: 'OAUTH_SESSION_MISSING' },
  { status: 400, code: 'VALIDATION_TRANSIENT_ERROR' },
  { status: 400, code: 'InvalidRecord' },
  { status: 500 },
  { status: 503 },
  { status: 408 },
  { status: 429 },
  {},
]

/** One generated put, delete or batch of deletes. */
function writeStep(r) {
  const roll = r.next()
  if (roll < 0.3) {
    // A tracker, public or in a space (its destination given, as createTracker does).
    const rkey = r.pick(TRACKER_KEYS)
    const substrate = r.pick(['number', 'list'])
    const space = r.chance(0.3) ? r.pick([PERSONAL, GROUP]) : null
    return { do: 'put', collection: C(substrate), rkey, record: tracker(substrate, `T ${rkey}`), ...(space ? { space } : {}) }
  }
  if (roll < 0.55) {
    // An entry: its space inferred from the tracker it names.
    const space = r.chance(0.3) ? r.pick([PERSONAL, GROUP]) : null
    const trackerKey = r.pick(TRACKER_KEYS)
    const trackerUri = space ? spaceUri(space, C('number'), trackerKey) : publicUri(C('number'), trackerKey)
    return { do: 'put', collection: C('entry'), rkey: r.pick(ENTRY_KEYS), record: entry(trackerUri, '2026-10-18', r.int(0, 9)) }
  }
  if (roll < 0.7) {
    // A folder; now and then one that names a space (the leak backstop's).
    const members = r.chance(0.25) ? [spaceUri(PERSONAL, C('number'), r.pick(TRACKER_KEYS))] : [publicUri(C('number'), r.pick(TRACKER_KEYS))]
    return { do: 'put', collection: C('folder'), rkey: r.pick(FOLDER_KEYS), record: folder('F', members) }
  }
  if (roll < 0.78) {
    // The running clock's singleton.
    return r.chance(0.5)
      ? { do: 'put', collection: C('timer'), rkey: 'self', record: { $type: C('timer'), tracker: publicUri(C('time'), '3ktimetrk22'), startedAt: '2026-10-18T19:00:00.000Z' } }
      : { do: 'delete', collection: C('timer'), rkey: 'self' }
  }
  if (roll < 0.9) {
    const space = r.chance(0.25) ? PERSONAL : null
    return { do: 'delete', collection: r.pick([C('entry'), C('number'), C('folder')]), rkey: r.pick([...ENTRY_KEYS, ...TRACKER_KEYS]), ...(space ? { space } : {}) }
  }
  const rkeys = Array.from({ length: r.int(0, 3) }, () => r.pick(ENTRY_KEYS))
  return { do: 'deletes', collection: C('entry'), rkeys }
}

const trackerUris = () =>
  TRACKER_KEYS.flatMap((rkey) => [publicUri(C('number'), rkey), publicUri(C('list'), rkey), spaceUri(PERSONAL, C('number'), rkey), spaceUri(GROUP, C('list'), rkey)])

function drawSequence(r, n) {
  const steps = []
  const length = r.int(4, 14)
  const answers = () => Array.from({ length: r.int(0, 4) }, () => r.pick(ANSWERS))
  for (let i = 0; i < length; i++) {
    const roll = r.next()
    if (roll < 0.4) steps.push(writeStep(r))
    else if (roll < 0.6) steps.push({ do: 'flush', answers: answers() })
    else if (roll < 0.68) steps.push({ do: 'tick', answers: answers() })
    else if (roll < 0.75) steps.push({ do: 'claim', uri: r.chance(0.9) ? r.pick(trackerUris()) : null })
    else if (roll < 0.79) steps.push({ do: 'wasRefused', uri: r.pick(trackerUris()) })
    else if (roll < 0.83) steps.push({ do: 'forget', uri: r.chance(0.9) ? r.pick(trackerUris()) : '' })
    else if (roll < 0.88) steps.push({ do: 'close' })
    else if (roll < 0.92) steps.push({ do: r.chance(0.6) ? 'offline' : 'online' })
    else if (roll < 0.97) steps.push({ do: 'wait', ms: r.pick([1, 2, 1000]) })
    else steps.push({ do: 'reset' }, { do: 'init' })
  }
  return { name: `drawn ${n}`, steps }
}

/* ---- the awkward ones ------------------------------------------------------- */

const T = (rkey, substrate = 'number') => ({ do: 'put', collection: C(substrate), rkey, record: tracker(substrate, rkey) })
const R = (rkey, substrate = 'number') => publicUri(C(substrate), rkey)
const N400 = { status: 400 }

const AWKWARD = [
  {
    name: '02 §5.18 row 2: a folder put and a delete refused for good',
    steps: [
      { do: 'put', collection: C('folder'), rkey: '3kfolderaaa22', record: folder('Mornings') },
      { do: 'flush', answers: [N400] },
      { do: 'close' },
      { do: 'delete', collection: C('folder'), rkey: '3kfolderbbb22' },
      { do: 'flush', answers: [N400] },
    ],
  },
  {
    name: '02 §5.18 rows 3 and 4: a 503 and a session 401 stop the pass',
    steps: [
      { do: 'put', collection: C('folder'), rkey: '3kfolderaaa22', record: folder('A') },
      { do: 'put', collection: C('folder'), rkey: '3kfolderbbb22', record: folder('B') },
      { do: 'flush', answers: [{ status: 503 }] },
      { do: 'flush', answers: [{ status: 401, code: 'FRONTEND_SESSION_INVALID' }] },
      { do: 'tick', answers: [] },
    ],
  },
  {
    name: '02 §5.18 row 5: the leak backstop, after a drop',
    steps: [
      { do: 'put', collection: C('folder'), rkey: '3kfolderaaa22', record: folder('Plain') },
      { do: 'put', collection: C('folder'), rkey: '3kfolderbbb22', record: folder('Leaky', [spaceUri(PERSONAL, C('number'), '3kspacetrk22')]) },
      { do: 'flush', answers: [N400] },
    ],
  },
  {
    name: '02 §5.23: refused writes, one toast, claims',
    steps: [
      T('3kruntrack22a'),
      { do: 'flush', answers: [N400] },
      { do: 'wasRefused', uri: R('3kruntrack22a') },
      { do: 'claim', uri: R('3kruntrack22a') },
      { do: 'claim', uri: R('3kruntrack22a') },
      { do: 'claim', uri: R('nope') },
      T('3kruntrack22b'),
      { do: 'put', collection: C('folder'), rkey: '3kfolderaaa22', record: folder('Mornings') },
      { do: 'flush', answers: [N400, N400] },
      T('3kjournal22a', 'list'),
      { do: 'flush', answers: [N400] },
      { do: 'claim', uri: R('3kruntrack22b') },
      { do: 'claim', uri: R('3kjournal22a', 'list') },
      T('3kRuntrack22c'),
      { do: 'flush', answers: [N400] },
      { do: 'close' },
      { do: 'claim', uri: R('3kRuntrack22c') },
      T('3kRuntrack22c'),
      { do: 'flush', answers: ['ok'] },
      { do: 'wait', ms: 1 },
      T('3kruntrack22a'),
      { do: 'wait', ms: 1 },
      T('3kruntrack22b'),
      { do: 'flush', answers: [N400, { status: 503 }] },
      { do: 'flush', answers: [] },
      { do: 'forget', uri: R('3kruntrack22a') },
      { do: 'reset' },
    ],
  },
  {
    name: 'check-shell: a refusal claimed, then refused again needs a new claim',
    steps: [
      T('3kruntrack22a'),
      { do: 'flush', answers: [N400] },
      { do: 'claim', uri: R('3kruntrack22a') },
      T('3kruntrack22a'),
      { do: 'flush', answers: [N400] },
      { do: 'forget', uri: R('3kruntrack22a') },
      T('3kruntrack22a'),
      { do: 'flush', answers: [N400] },
    ],
  },
  {
    name: 'a space tracker refused by its space URI; an entry follows it',
    steps: [
      { do: 'put', collection: C('number'), rkey: '3kspacetrk22', record: tracker('number', 'Private'), space: PERSONAL },
      { do: 'put', collection: C('entry'), rkey: '3kentryaaa22', record: entry(spaceUri(PERSONAL, C('number'), '3kspacetrk22'), '2026-10-18', 2) },
      { do: 'put', collection: C('dashboard.widget'), rkey: '3kwidgetaa22', record: { $type: C('dashboard.widget'), tracker: spaceUri(PERSONAL, C('number'), '3kspacetrk22') } },
      { do: 'flush', answers: [{ status: 403 }, 'ok'] },
      { do: 'claim', uri: spaceUri(PERSONAL, C('number'), '3kspacetrk22') },
    ],
  },
  {
    name: 'offline: nothing written; the debounce; a sign-out keeps the queue',
    steps: [
      { do: 'offline' },
      T('3kruntrack22a'),
      { do: 'flush', answers: [] },
      { do: 'tick', answers: [] },
      { do: 'online' },
      { do: 'deletes', collection: C('entry'), rkeys: ['3kentryaaa22', '3kentrybbb22'] },
      { do: 'reset' },
      { do: 'flush', answers: [] },
      { do: 'init' },
      { do: 'tick', answers: [] },
    ],
  },
]

/* ---- the run ------------------------------------------------------------------ */

const OUTBOX_IN_MEMORY = `
const ops = (globalThis.__storeCoreOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export async function deleteOp(key) { ops.delete(key) }
export async function deleteOpIf(key, op) { const cur = ops.get(key); if (!cur) return; const same = op?.id != null || cur.id != null ? cur.id === op?.id : cur.ts === op?.ts; if (same) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0)) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`
const TOASTS = `
const T = (globalThis.__storeCoreToasts = [])
let n = 0
export const ACTION_TTL = 8000
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export function holdToast() {}
export const useToasts = () => T
`
const PRIVATE = ['enqueuePut', 'enqueueDelete', 'enqueueDeletes', 'forgetRefused', '_flushTimer', 'setSync', 'getSync']

async function bundleStore(fail) {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  const fs = await import('node:fs')
  const entry = path.join(ROOT, STORE_JS)
  const standIns = { [path.join(ROOT, 'src/state/outbox.js')]: OUTBOX_IN_MEMORY, [path.join(ROOT, 'src/state/toastStore.js')]: TOASTS }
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

// Lets every promise the steps started settle: nothing they wait for is a
// timer, so a few turns of the event loop are enough.
async function settle() {
  for (let i = 0; i < 40; i++) await new Promise((r) => setImmediate(r))
}

async function runAll(store, sequences, fail) {
  const ops = globalThis.__storeCoreOps
  const toasts = globalThis.__storeCoreToasts
  for (const name of PRIVATE) if (store[name] === undefined && name !== '_flushTimer') fail(`${STORE_JS} no longer has ${name}`)

  // The writes' answers for the step running, the writes made and the loads.
  let answers = []
  let calls = []
  let loads = 0
  const write = async (kind, a, space) => {
    calls.push({ kind, collection: a.collection, rkey: a.rkey, ...(space ? { space } : {}), ...(kind === 'put' ? { record: a.record } : {}) })
    const answer = answers.length ? answers.shift() : 'ok'
    if (answer === 'ok') return { data: { uri: `at://${ME}/${a.collection}/${a.rkey}`, cid: 'bafyok' } }
    throw Object.assign(new Error('refused'), answer)
  }
  const empty = async (a) => {
    if (a?.collection === C('entry')) loads += 1
    return { data: { records: [], collections: [] } }
  }
  const none = async () => {
    throw Object.assign(new Error('Could not locate record'), { status: 400, error: 'RecordNotFound' })
  }
  const repo = { listRecords: empty, describeRepo: empty, getRecord: none, putRecord: (a) => write('put', a), deleteRecord: (a) => write('delete', a), createRecord: (a) => write('put', a) }
  const agent = { com: { atproto: { repo, space: { putRecord: (a) => write('put', a, a.space), deleteRecord: (a) => write('delete', a, a.space) } } } }

  // The clock and the timers, the exporter's while the sequences run.
  const RealDate = Date
  const realSetTimeout = globalThis.setTimeout
  const realClearTimeout = globalThis.clearTimeout
  let now = START
  class Pinned extends RealDate {
    constructor(...a) {
      super(...(a.length ? a : [now]))
    }
    static now() {
      return now
    }
  }
  let timers = []
  let timerSeq = 0
  const nav0 = Object.getOwnPropertyDescriptor(globalThis, 'navigator')

  const observe = (result) => {
    const state = store.getTrackerState()
    const sync = store.getSync()
    const queued = [...ops.values()]
      .filter((o) => o.did === ME)
      .sort((a, b) => a.ts - b.ts || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0))
      .map((o) => ({ key: o.key, type: o.type }))
    return {
      calls,
      toasts: toasts.map((t) => ({ message: t.message, kind: t.type })),
      refused: [...state.refused],
      queued,
      sync: { online: sync.online, pending: sync.pending, syncing: sync.syncing },
      timer: store._flushTimer != null,
      loads,
      ...(result === undefined ? {} : { result }),
    }
  }

  const out = []
  try {
    globalThis.Date = Pinned
    globalThis.setTimeout = (fn, ms) => {
      const id = ++timerSeq
      timers.push({ id, fn, ms })
      return { id }
    }
    globalThis.clearTimeout = (t) => {
      timers = timers.filter((x) => x.id !== t?.id)
    }
    for (const seq of sequences) {
      store.resetTrackers()
      await settle()
      ops.clear()
      toasts.length = 0
      timers = []
      now = START
      Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true, writable: true })
      store.setSync({ online: true, pending: 0, syncing: false })
      answers = []
      store.initTrackers(agent, ME, 'me.test')
      await settle()
      const steps = []
      for (const step of seq.steps) {
        calls = []
        loads = 0
        answers = [...(step.answers || [])]
        let result
        switch (step.do) {
          case 'put':
            store.enqueuePut(step.collection, step.rkey, step.record, step.space || null)
            break
          case 'delete':
            store.enqueueDelete(step.collection, step.rkey, step.space || null)
            break
          case 'deletes':
            store.enqueueDeletes(step.collection, step.rkeys, step.space || null)
            break
          case 'flush':
            await store.flush()
            break
          case 'tick': {
            const due = timers.filter((t) => t.ms === 200)
            timers = timers.filter((t) => t.ms !== 200)
            for (const t of due) t.fn()
            break
          }
          case 'claim':
            result = store.claimRefused(step.uri)
            break
          case 'wasRefused':
            result = store.wasRefused(step.uri)
            break
          case 'forget':
            store.forgetRefused(step.uri)
            break
          case 'close':
            toasts.length = 0
            break
          case 'offline':
            globalThis.navigator.onLine = false
            break
          case 'online':
            globalThis.navigator.onLine = true
            break
          case 'wait':
            now += step.ms
            break
          case 'reset':
            store.resetTrackers()
            break
          case 'init':
            store.initTrackers(agent, ME, 'me.test')
            break
          default:
            fail(`unknown step ${step.do}`)
        }
        await settle()
        steps.push({ ...step, ...observe(result) })
      }
      out.push({ name: seq.name, steps })
    }
  } finally {
    store.resetTrackers()
    globalThis.Date = RealDate
    globalThis.setTimeout = realSetTimeout
    globalThis.clearTimeout = realClearTimeout
    if (nav0) Object.defineProperty(globalThis, 'navigator', nav0)
    else delete globalThis.navigator
  }
  return out
}

async function drain(load, fail, { times, seed }) {
  const store = await bundleStore(fail)
  const sequences = [...AWKWARD]
  for (let t = 0; t < times; t++) {
    const r = random(0x3c0e + seed + t)
    for (let i = 0; i < 40; i++) sequences.push(drawSequence(r, sequences.length - AWKWARD.length))
  }
  return {
    about:
      'trackerStore.js bundled (its outbox in memory in IndexedDB order, its toasts recorded, setTimeout and Date.now the exporter\'s), signed in as did:plc:me with a fake agent; each sequence starts from resetTrackers, online, and initTrackers. Steps and what each records: see ios/Tools/trackerkit-data/store-core.mjs.',
    did: ME,
    start: new Date(START).toISOString(),
    flushDebounceMs: 200,
    sequences: await runAll(store, sequences, fail),
  }
}

const FIXTURES = { 'js-store-core-drain': drain }

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, ONCE), { zone: LONDON, depth: 4 })
}

/**
 * A larger comparison than the committed one: `times` as many drawn
 * sequences, from seeds moved on by `seed`. Nothing here writes a file. A
 * script outside the repo imports this, writes the answer as
 * `js-store-core-drain.json` into a scratch folder, and runs the Swift suite
 * with TRACKERKIT_STORE_CORE_FIXTURES naming that folder
 * (JSStoreCoreFixture.swift):
 *
 *   fs.writeFileSync(`${dir}/js-store-core-drain.json`, JSON.stringify(await build('js-store-core-drain', { load, fail, times: 50, seed: 1000 })))
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}

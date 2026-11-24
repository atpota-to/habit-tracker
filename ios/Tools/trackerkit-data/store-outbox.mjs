// F-store-outbox (02 §1.1, §1.17, §2.3, §2.4, §2.6; unit 3i of K3.3): the web's
// outbox, its journal and the store's small tables, run as they are, so the
// Swift ports (Store/Outbox/*.swift, Store/Pure/LoadJournal.swift,
// Store/Pure/Retryable.swift, Store/Core/StoreTypes.swift and
// StoreCollections.swift) are checked against the JS step by step.
//
//   js-store-outbox.json          state/outbox.js over an IndexedDB of this file's: opKey, and sequences of
//                                 addOp, addOps, deleteOp, deleteOpIf, getOp, getOps and countOps
//   js-store-outbox-journal.json  trackerStore.js's journal: sequences of journalWrite, journalFlushed,
//                                 journalForget, beginLoad, endLoad, localWritesFor and the reset
//   js-store-outbox-store.json    trackerStore.js#retryable over statuses, codes and the online flag; the slice
//                                 maps; LEAK_REFUSED, NOT_LOADED, droppedWords, every toast the store words
//                                 itself; the constants
//
// Every sequence is either on a list of awkward ones or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes.
//
// How each part is run:
// - outbox.js is imported as it is, with `indexedDB` a small one of this
//   file's: one database, object stores keyed by `keyPath`, requests that
//   answer in the order they were made, a transaction that completes once
//   its last request (those made in another's onsuccess too) has answered,
//   and `getAll` in key order, strings by UTF-16 code unit as IndexedDB
//   orders them. Values are stored as they are given (no structured
//   clone), so an answer names the op it is by its place in `pool`.
// - The journal is module state of trackerStore.js with no export. Its
//   source, from `let writeClock = 0` to the end of `localWritesFor`, is
//   read out of the file and run as it is, a fresh copy for each sequence;
//   the reset step is what resetTrackers does to it (`journal.clear()`,
//   `activeLoads.clear()`). The exporter stops if the section has moved.
// - trackerStore.js is bundled (esbuild, as scripts/check-shell.mjs bundles
//   it) with its outbox in memory and an export of its private names added
//   at the end. `navigator.onLine` is set for each retryable row.
//
// How values are spelled: an op is the object the JS holds, with no key for
// what it lacks (a legacy op has no `id`, a delete no `record`); a journal
// entry's `done` of Infinity (queued) is null; an error is `{ status, code }`
// with no key for what it lacks, and `null` for no error at all.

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
  return { next, int, pick, chance: (p) => next() < p }
}

// How much is drawn. The committed files are one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

/* ---- the records an op is about ------------------------------------------------ */

const ME = 'did:plc:me'
const OTHER = 'did:plc:other'
const PERSONAL = `at://${ME}/space/${NS}.personal/self`
const GROUP = `at://${ME}/space/${NS}.group/3kgroup`
const COLLECTIONS = [`${NS}.entry`, `${NS}.number`, `${NS}.timer`, `${NS}.checkin`, `${NS}.folder`]
// Keys whose order by code unit is not their order by anything else: a
// capital before a small letter, a letter past ASCII, and an emoji (two
// UTF-16 units, below U+FF5A in UTF-16 and above it as a code point).
const RKEYS = ['e1', 'e2', 'self', '3kabc', 'Zed', 'zed', 'ü', 'ｚ', '\u{1F600}']
const SPACES = [null, null, null, PERSONAL, GROUP]

/* ---- an IndexedDB of this file's ----------------------------------------------- */

const byCodeUnit = (a, b) => (a < b ? -1 : a > b ? 1 : 0)

function fakeIndexedDB() {
  const stores = new Map()
  const later = (fn) => Promise.resolve().then(fn)
  function transaction(rows, mode) {
    const queue = []
    const tx = {}
    const request = (run) => {
      const req = {}
      queue.push(() => {
        req.result = run()
        req.onsuccess?.({ target: req })
      })
      return req
    }
    const writable = () => {
      if (mode !== 'readwrite') throw new Error('a write in a readonly transaction')
    }
    const store = {
      put: (value) => (writable(), request(() => (rows.set(value[rows.keyPath], value), value[rows.keyPath]))),
      delete: (key) => (writable(), request(() => void rows.delete(key))),
      get: (key) => request(() => rows.get(key)),
      getAll: () => request(() => [...rows.keys()].sort(byCodeUnit).map((k) => rows.get(k))),
    }
    tx.objectStore = () => store
    later(() => {
      while (queue.length) queue.shift()()
      tx.oncomplete?.()
    })
    return tx
  }
  const db = {
    objectStoreNames: { contains: (name) => stores.has(name) },
    createObjectStore: (name, { keyPath }) => {
      const rows = new Map()
      rows.keyPath = keyPath
      stores.set(name, rows)
      return {}
    },
    transaction: (name, mode) => transaction(stores.get(name), mode),
  }
  return {
    stores,
    open() {
      const req = {}
      later(() => {
        req.result = db
        if (!stores.size) req.onupgradeneeded?.()
        req.onsuccess?.()
      })
      return req
    },
  }
}

/* ---- js-store-outbox ------------------------------------------------------------ */

// opKey(did, collection, rkey, space): the spec's two rows, a space of each
// kind, and the empty and missing ones (no space form).
const KEY_ROWS = [
  [ME, `${NS}.entry`, 'abc'],
  [ME, `${NS}.entry`, 'abc', PERSONAL],
  [ME, `${NS}.timer`, 'self', null],
  [ME, `${NS}.folder`, '3kabc', GROUP],
  [ME, `${NS}.entry`, 'abc', ''],
  [OTHER, `${NS}.checkin`, 'evening-2026-10-18-1'],
  ['', '', ''],
  [ME, `${NS}.entry`, '\u{1F600}', PERSONAL],
]

function outboxSequences(rand, pool, count) {
  let made = 0
  const keyOf = (did, collection, rkey, space) => (space ? `${did}::${space}::${collection}::${rkey}` : `${did}::${collection}::${rkey}`)
  const add = (op) => {
    pool.push(op)
    return pool.length - 1
  }
  const fresh = (over = {}) => {
    made += 1
    const did = over.did ?? (rand.chance(0.8) ? ME : OTHER)
    const collection = over.collection ?? rand.pick(COLLECTIONS)
    const rkey = over.rkey ?? rand.pick(RKEYS)
    const space = over.space !== undefined ? over.space : rand.pick(SPACES)
    const type = over.type ?? (rand.chance(0.75) ? 'put' : 'delete')
    const op = { key: keyOf(did, collection, rkey, space), did, type, collection, rkey }
    if (!(over.legacy ?? rand.chance(0.15))) op.id = over.id ?? `op-${made}`
    if (type === 'put') op.record = { $type: collection, n: made }
    op.space = space
    op.ts = over.ts ?? (rand.chance(0.7) ? rand.int(1, 6) : 1760815200000 + rand.int(0, 3))
    if (type === 'put' && collection === `${NS}.checkin` && !space && rand.chance(0.5)) op.base = { $type: collection, answered: [], seen: made }
    return op
  }
  // A probe for deleteOpIf: an op with the key of one stored, its id and ts
  // the same or not.
  const probe = (stored) => {
    const kind = rand.int(0, 5)
    const over = { did: stored.did, collection: stored.collection, rkey: stored.rkey, space: stored.space, type: stored.type }
    if (kind === 0) return null // the stored op itself
    if (kind === 1) return fresh({ ...over, id: stored.id ?? `op-x${made}`, ts: stored.ts + 1, legacy: stored.id == null })
    if (kind === 2) return fresh({ ...over, ts: stored.ts })
    if (kind === 3) return fresh({ ...over, legacy: true, ts: stored.ts })
    if (kind === 4) return fresh({ ...over, legacy: true, ts: stored.ts + 1 })
    return fresh({ ...over, legacy: false, ts: stored.ts })
  }
  const sequences = []
  for (let s = 0; s < count; s++) {
    const steps = []
    const added = []
    const n = rand.int(4, 16)
    for (let i = 0; i < n; i++) {
      const r = rand.next()
      if (r < 0.35 || !added.length) {
        const at = add(fresh())
        added.push(at)
        steps.push({ do: 'add', op: at })
      } else if (r < 0.45) {
        const ops = []
        for (let k = rand.int(0, 4); k > 0; k--) {
          // Now and then the key of one before, so a batch holds a key twice.
          const at = add(rand.chance(0.3) && added.length ? fresh(sameRecord(pool[rand.pick(added)])) : fresh())
          added.push(at)
          ops.push(at)
        }
        steps.push({ do: 'adds', ops })
      } else if (r < 0.55) {
        steps.push({ do: 'delete', key: rand.chance(0.85) ? pool[rand.pick(added)].key : keyOf(ME, `${NS}.entry`, 'never') })
      } else if (r < 0.75) {
        const stored = pool[rand.pick(added)]
        const other = probe(stored)
        steps.push({ do: 'deleteIf', key: stored.key, op: other ? add(other) : pool.indexOf(stored) })
      } else if (r < 0.83) {
        steps.push({ do: 'get', key: rand.chance(0.85) ? pool[rand.pick(added)].key : keyOf(OTHER, `${NS}.like`, 'none') })
      } else if (r < 0.95) {
        steps.push({ do: 'ops', did: rand.chance(0.8) ? ME : OTHER })
      } else {
        steps.push({ do: 'count', did: rand.chance(0.8) ? ME : OTHER })
      }
    }
    sequences.push({ name: `drawn ${s + 1}`, steps })
  }
  return sequences

  function sameRecord(op) {
    return { did: op.did, collection: op.collection, rkey: op.rkey, space: op.space }
  }
}

// 02 §5.3's cases 1 to 5, and the coalescing rules of 02 §2.3, as sequences
// of their own. Each names its ops by their place in the pool.
function awkwardOutbox(pool) {
  const add = (op) => (pool.push(op), pool.length - 1)
  const K = `${ME}::${NS}.entry::abc`
  const entry = (id, ts, n) => ({ key: K, id, did: ME, type: 'put', collection: `${NS}.entry`, rkey: 'abc', record: { $type: `${NS}.entry`, n }, space: null, ts })
  const a = add(entry('A', 1, 1))
  const b = add(entry('B', 2, 2))
  const legacy5 = add({ key: K, did: ME, type: 'put', collection: `${NS}.entry`, rkey: 'abc', record: { $type: `${NS}.entry`, n: 5 }, space: null, ts: 5 })
  const probe5 = add({ key: K, did: ME, type: 'delete', collection: `${NS}.entry`, rkey: 'abc', space: null, ts: 5 })
  const probe6 = add({ key: K, did: ME, type: 'delete', collection: `${NS}.entry`, rkey: 'abc', space: null, ts: 6 })
  const withId5 = add({ key: K, did: ME, type: 'delete', collection: `${NS}.entry`, rkey: 'abc', space: null, ts: 5, id: 'Z' })
  const T = `${ME}::${NS}.timer::self`
  const start = add({ key: T, id: 't1', did: ME, type: 'put', collection: `${NS}.timer`, rkey: 'self', record: { $type: `${NS}.timer`, tracker: `at://${ME}/${NS}.time/t`, startedAt: '2026-10-18T19:20:00.000Z' }, space: null, ts: 10 })
  const stop = add({ key: T, id: 't2', did: ME, type: 'delete', collection: `${NS}.timer`, rkey: 'self', space: null, ts: 11 })
  const mine = (rkey, ts, id) => add({ key: `${ME}::${NS}.entry::${rkey}`, id, did: ME, type: 'put', collection: `${NS}.entry`, rkey, record: { $type: `${NS}.entry`, rkey }, space: null, ts })
  const theirs = add({ key: `${OTHER}::${NS}.entry::x`, id: 'o1', did: OTHER, type: 'put', collection: `${NS}.entry`, rkey: 'x', record: { $type: `${NS}.entry` }, space: null, ts: 1 })
  const m1 = mine('m2', 3, 'm1')
  const m2 = mine('m1', 3, 'm2')
  const m3 = mine('Zm', 3, 'm3')
  const m4 = mine('m0', 1, 'm4')
  const spaced = add({ key: `${ME}::${PERSONAL}::${NS}.entry::abc`, id: 'S', did: ME, type: 'put', collection: `${NS}.entry`, rkey: 'abc', record: { $type: `${NS}.entry` }, space: PERSONAL, ts: 4 })
  return [
    { name: '02 §5.3 case 1: a newer op on one key replaces the older', steps: [{ do: 'add', op: a }, { do: 'add', op: b }, { do: 'ops', did: ME }, { do: 'count', did: ME }] },
    { name: '02 §5.3 case 2: deleteIf of the replaced op leaves the newer', steps: [{ do: 'add', op: a }, { do: 'add', op: b }, { do: 'deleteIf', key: K, op: a }, { do: 'get', key: K }, { do: 'deleteIf', key: K, op: b }, { do: 'ops', did: ME }] },
    { name: '02 §5.3 case 3: legacy ops match on ts', steps: [{ do: 'add', op: legacy5 }, { do: 'deleteIf', key: K, op: probe6 }, { do: 'get', key: K }, { do: 'deleteIf', key: K, op: withId5 }, { do: 'get', key: K }, { do: 'deleteIf', key: K, op: probe5 }, { do: 'get', key: K }] },
    { name: '02 §5.3 case 3: an id on the stored side is compared', steps: [{ do: 'add', op: a }, { do: 'deleteIf', key: K, op: probe5 }, { do: 'get', key: K }] },
    { name: '02 §5.3 case 4: another account left out, ties by key', steps: [{ do: 'add', op: theirs }, { do: 'add', op: m1 }, { do: 'add', op: m2 }, { do: 'add', op: m3 }, { do: 'add', op: m4 }, { do: 'add', op: spaced }, { do: 'ops', did: ME }, { do: 'ops', did: OTHER }, { do: 'count', did: ME }] },
    { name: '02 §5.3 case 5: a start and a stop of the clock net to a delete', steps: [{ do: 'add', op: start }, { do: 'add', op: stop }, { do: 'ops', did: ME }, { do: 'get', key: T }] },
    { name: '02 §2.3: a put after a delete nets to the put', steps: [{ do: 'add', op: stop }, { do: 'add', op: start }, { do: 'get', key: T }] },
    { name: '02 §2.3: one batch, a key twice, the later wins', steps: [{ do: 'adds', ops: [a, m1, b] }, { do: 'ops', did: ME }, { do: 'adds', ops: [] }, { do: 'count', did: ME }] },
    { name: 'a delete of nothing, and of a space copy only', steps: [{ do: 'add', op: a }, { do: 'add', op: spaced }, { do: 'delete', key: `${ME}::${NS}.entry::none` }, { do: 'delete', key: `${ME}::${PERSONAL}::${NS}.entry::abc` }, { do: 'ops', did: ME }] },
  ]
}

async function jsOutbox(load, fail, { times, seed }) {
  const idb = fakeIndexedDB()
  globalThis.indexedDB = idb
  const outbox = await load('src/state/outbox.js')
  for (const name of ['opKey', 'addOp', 'addOps', 'deleteOp', 'deleteOpIf', 'getOps', 'getOp', 'countOps']) {
    if (typeof outbox[name] !== 'function') fail(`outbox.js no longer exports ${name}`)
  }
  const keys = KEY_ROWS.map((args) => ({ args, key: outbox.opKey(...args) }))
  const pool = []
  const sequences = [...awkwardOutbox(pool)]
  const rand = random(0x0b0c + seed)
  sequences.push(...outboxSequences(rand, pool, 90 * times))
  const placeOf = (op) => {
    if (op === undefined) return null
    const at = pool.indexOf(op)
    if (at < 0) fail('the outbox answered an op that is not in the pool')
    return at
  }
  for (const sequence of sequences) {
    for (const rows of idb.stores.values()) rows.clear()
    for (const step of sequence.steps) {
      switch (step.do) {
        case 'add':
          await outbox.addOp(pool[step.op])
          break
        case 'adds':
          await outbox.addOps(step.ops.map((i) => pool[i]))
          break
        case 'delete':
          await outbox.deleteOp(step.key)
          break
        case 'deleteIf':
          await outbox.deleteOpIf(step.key, pool[step.op])
          break
        case 'get':
          step.answer = placeOf(await outbox.getOp(step.key))
          break
        case 'ops':
          step.answer = (await outbox.getOps(step.did)).map(placeOf)
          break
        case 'count':
          step.answer = await outbox.countOps(step.did)
          break
        default:
          fail(`a step this exporter does not know: ${step.do}`)
      }
    }
    sequence.end = { [ME]: (await outbox.getOps(ME)).map(placeOf), [OTHER]: (await outbox.getOps(OTHER)).map(placeOf) }
  }
  delete globalThis.indexedDB
  return {
    about:
      'state/outbox.js over an IndexedDB of the exporter\'s (getAll in key order by UTF-16 code unit). keys: opKey(...args). pool: the ops the steps name by their place, each the object the JS holds (no `id` on a legacy op, no `record` on a delete, `base` on some occurrence puts). sequences: from an empty outbox, steps of do: add (addOp(pool[op])), adds (addOps), delete (deleteOp(key)), deleteIf (deleteOpIf(key, pool[op])), get (getOp(key); answer: the op\'s place or null), ops (getOps(did); answer: the places), count (countOps(did)); end: getOps of each account after the last step.',
    keys,
    pool,
    sequences,
  }
}

/* ---- js-store-outbox-journal ----------------------------------------------------- */

const JOURNAL_FROM = 'let writeClock = 0'
const JOURNAL_TO = "// Where each collection's records live in the store."

// The journal's source, run as it is: a fresh copy for each sequence.
function journalFactory(fail) {
  const source = fs.readFileSync(path.join(ROOT, STORE_JS), 'utf8')
  const from = source.indexOf(JOURNAL_FROM)
  const to = source.indexOf(JOURNAL_TO, from)
  if (from < 0 || to < 0) fail(`${STORE_JS}: the journal is no longer between "${JOURNAL_FROM}" and "${JOURNAL_TO}"`)
  const text = source.slice(from, to)
  for (const name of ['function journalWrite(op)', 'function journalFlushed(op, dropped = false)', 'function journalForget(op)', 'function beginLoad()', 'function endLoad(token)', 'function localWritesFor(token, queuedOps)']) {
    if (!text.includes(name)) fail(`${STORE_JS}: the journal no longer has ${name}`)
  }
  // resetTrackers does this to it, and nothing else.
  if (!/journal\.clear\(\)\s*\n\s*activeLoads\.clear\(\)/.test(source)) fail(`${STORE_JS}: resetTrackers no longer clears the journal and activeLoads together`)
  // eslint-disable-next-line no-new-func
  const make = new Function(`${text}
return {
  journalWrite, journalFlushed, journalForget, beginLoad, endLoad, localWritesFor,
  reset: () => { journal.clear(); activeLoads.clear() },
  journal: () => [...journal].map(([key, j]) => ({ key, op: j.op, done: j.done })),
  clock: () => writeClock,
}`)
  return make
}

function journalSequences(rand, pool, count) {
  let made = 0
  const KEYS = [
    [ME, `${NS}.entry`, 'e1', null],
    [ME, `${NS}.entry`, 'e2', null],
    [ME, `${NS}.entry`, 'e1', PERSONAL],
    [ME, `${NS}.checkin`, 'evening-2026-10-18-1', null],
    [ME, `${NS}.timer`, 'self', null],
    [ME, `${NS}.folder`, 'Zed', null],
  ]
  const fresh = () => {
    made += 1
    const [did, collection, rkey, space] = rand.pick(KEYS)
    const type = rand.chance(0.8) ? 'put' : 'delete'
    const op = { key: space ? `${did}::${space}::${collection}::${rkey}` : `${did}::${collection}::${rkey}`, did, type, collection, rkey }
    if (rand.chance(0.9)) op.id = `j-${made}`
    if (type === 'put') op.record = { $type: collection, n: made }
    op.space = space
    op.ts = rand.chance(0.6) ? rand.int(100, 104) : 1760815200000 + rand.int(0, 2)
    pool.push(op)
    return pool.length - 1
  }
  const sequences = []
  for (let s = 0; s < count; s++) {
    const steps = []
    const written = []
    const n = rand.int(5, 18)
    for (let i = 0; i < n; i++) {
      const r = rand.next()
      if (r < 0.3 || !written.length) {
        const at = fresh()
        written.push(at)
        steps.push({ do: 'write', op: at })
      } else if (r < 0.5) {
        // The op last written, an older one of the journal, or one never written.
        const at = rand.chance(0.7) ? written[written.length - 1 - rand.int(0, Math.min(2, written.length - 1))] : fresh()
        steps.push({ do: 'flushed', op: at, dropped: rand.chance(0.25) })
      } else if (r < 0.57) {
        steps.push({ do: 'forget', op: rand.chance(0.8) ? rand.pick(written) : fresh() })
      } else if (r < 0.7) {
        steps.push({ do: 'begin' })
      } else if (r < 0.8) {
        steps.push({ do: 'end', token: 'token' })
      } else if (r < 0.97) {
        const queued = []
        const keys = new Set()
        for (let k = rand.int(0, 3); k > 0; k--) {
          const at = rand.chance(0.6) ? rand.pick(written) : fresh()
          // Now and then a key twice, which getOps never gives.
          if (keys.has(pool[at].key) && !rand.chance(0.15)) continue
          keys.add(pool[at].key)
          queued.push(at)
        }
        // As getOps gives them: oldest first, ties by key.
        if (rand.chance(0.9)) queued.sort((a, b) => pool[a].ts - pool[b].ts || byCodeUnit(pool[a].key, pool[b].key))
        steps.push({ do: 'local', token: 'token', queued })
      } else {
        steps.push({ do: 'reset' })
      }
    }
    sequences.push({ name: `drawn ${s + 1}`, steps })
  }
  return sequences
}

// 02 §5.4's computed case and its three "Also" lines.
function awkwardJournal(pool) {
  const add = (op) => (pool.push(op), pool.length - 1)
  const K = `${ME}::${NS}.entry::e1`
  const op = (id, ts, n) => ({ key: K, id, did: ME, type: 'put', collection: `${NS}.entry`, rkey: 'e1', record: { $type: `${NS}.entry`, n }, space: null, ts })
  const a = add(op('A', 100, 1))
  const old = add(op('Q', 90, 2))
  const queuedNewer = add(op('Q2', 120, 3))
  const newer = add(op('N', 130, 4))
  return [
    {
      name: '02 §5.4: flushed during a load is kept, then pruned',
      steps: [{ do: 'begin' }, { do: 'write', op: a }, { do: 'flushed', op: a }, { do: 'local', token: 1, queued: [] }, { do: 'end', token: 1 }, { do: 'begin' }, { do: 'local', token: 2, queued: [] }],
    },
    { name: '02 §5.4: a queued op is kept though the journal copy is older', steps: [{ do: 'write', op: old }, { do: 'begin' }, { do: 'local', token: 1, queued: [queuedNewer] }] },
    { name: '02 §5.4: a newer journal op replaces the queued one, queued', steps: [{ do: 'begin' }, { do: 'write', op: newer }, { do: 'flushed', op: newer }, { do: 'local', token: 1, queued: [queuedNewer] }] },
    { name: '02 §5.4: a dropped op is forgotten during a load', steps: [{ do: 'begin' }, { do: 'write', op: a }, { do: 'flushed', op: a, dropped: true }, { do: 'local', token: 1, queued: [] }] },
    { name: 'a flush with no load forgets it', steps: [{ do: 'write', op: a }, { do: 'flushed', op: a }, { do: 'begin' }, { do: 'local', token: 1, queued: [] }] },
    { name: 'a stale flush does nothing', steps: [{ do: 'begin' }, { do: 'write', op: a }, { do: 'write', op: newer }, { do: 'flushed', op: a }, { do: 'forget', op: a }, { do: 'local', token: 1, queued: [] }] },
    { name: 'two loads: the older mark keeps it', steps: [{ do: 'begin' }, { do: 'write', op: a }, { do: 'flushed', op: a }, { do: 'begin' }, { do: 'end', token: 2 }, { do: 'local', token: 1, queued: [] }, { do: 'end', token: 1 }] },
    { name: 'reset keeps the clock', steps: [{ do: 'begin' }, { do: 'write', op: a }, { do: 'flushed', op: a }, { do: 'reset' }, { do: 'begin' }, { do: 'local', token: 2, queued: [] }] },
  ]
}

async function jsJournal(load, fail, { times, seed }) {
  const make = journalFactory(fail)
  const pool = []
  const sequences = [...awkwardJournal(pool)]
  const rand = random(0x10ad + seed)
  sequences.push(...journalSequences(rand, pool, 90 * times))
  const placeOf = (op) => {
    const at = pool.indexOf(op)
    if (at < 0) fail('the journal answered an op that is not in the pool')
    return at
  }
  for (const sequence of sequences) {
    const j = make()
    const tokens = []
    for (const step of sequence.steps) {
      // A drawn step names "a token": the last begun, or now and then one
      // that was never given.
      const token = () => {
        if (step.token !== 'token') return step.token
        const r = rand.next()
        if (!tokens.length || r < 0.1) return 99
        return tokens[tokens.length - 1 - Math.floor(rand.next() * Math.min(2, tokens.length))]
      }
      switch (step.do) {
        case 'write':
          j.journalWrite(pool[step.op])
          break
        case 'flushed':
          j.journalFlushed(pool[step.op], step.dropped)
          if (!step.dropped) delete step.dropped
          break
        case 'forget':
          j.journalForget(pool[step.op])
          break
        case 'begin':
          step.answer = j.beginLoad()
          tokens.push(step.answer)
          break
        case 'end':
          step.token = token()
          j.endLoad(step.token)
          break
        case 'local':
          step.token = token()
          step.answer = [...j.localWritesFor(step.token, step.queued.map((i) => pool[i])).values()].map((w) => [placeOf(w.op), w.queued])
          break
        case 'reset':
          j.reset()
          break
        default:
          fail(`a step this exporter does not know: ${step.do}`)
      }
      step.journal = j.journal().map((e) => {
        if (e.key !== e.op.key) fail('a journal entry under a key not its op\'s')
        return [placeOf(e.op), e.done === Infinity ? null : e.done]
      })
      step.clock = j.clock()
    }
  }
  return {
    about:
      'trackerStore.js\'s journal (`let writeClock = 0` to the end of localWritesFor), run as it is, a fresh copy for each sequence. pool: the ops the steps name by their place. Steps of do: write (journalWrite(pool[op])), flushed (journalFlushed(pool[op], dropped); no `dropped` key is false), forget (journalForget), begin (beginLoad(); answer: the token), end (endLoad(token)), local (localWritesFor(token, queued ops); answer: the Map\'s values in order, each [op, queued]), reset (resetTrackers\' journal.clear() and activeLoads.clear()). After each step: journal, the entries in the Map\'s order as [op, done] (done null while queued, the JS Infinity), and clock (writeClock). A token of 99 was never given.',
    pool,
    sequences,
  }
}

/* ---- js-store-outbox-store -------------------------------------------------------- */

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

const PRIVATE = [
  'retryable',
  'LIST_SLICE',
  'SINGLETON_SLICE',
  'SUBSTRATE_OF',
  'LEAK_REFUSED',
  'NOT_LOADED',
  'droppedWords',
  'FOREGROUND_RESYNC_MIN_MS',
  'SPACE_FAIL_LIMIT',
  'MAX_CHECKINS',
  'MAX_CHECKIN_TRACKERS',
  'MAX_OCCURRENCE_ENTRIES',
  'MAX_PAUSES',
  'CHECKIN_NAME_MAX',
]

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

const STATUSES = [undefined, null, 0, 200, 204, 301, 399, 400, 401, 403, 404, 407, 408, 409, 410, 413, 422, 428, 429, 430, 499, 500, 501, 502, 503, 504, 599, 600]
const CODES = [undefined, null, '', 'FRONTEND_SESSION_INVALID', 'OAUTH_SESSION_MISSING', 'VALIDATION_TRANSIENT_ERROR', 'RecordNotFound', 'SESSION_EXPIRED', 'InvalidRequest', 'frontend_session_invalid', 'FRONTEND_SESSION_INVALID ']

async function jsStore(load, fail) {
  const store = await bundleStore(fail)
  for (const name of [...PRIVATE, 'PROMPT_MAX']) if (store[name] === undefined) fail(`${STORE_JS} no longer has ${name}`)
  const nav0 = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
  const rows = []
  try {
    for (const online of [true, false]) {
      Object.defineProperty(globalThis, 'navigator', { value: { onLine: online }, configurable: true, writable: true })
      rows.push({ online, error: null, retry: store.retryable(null) })
      for (const status of STATUSES) {
        for (const code of CODES) {
          const e = Object.assign(new Error('x'), status === undefined ? {} : { status }, code === undefined ? {} : { code })
          const error = {}
          if (status !== undefined) error.status = status
          if (code !== undefined) error.code = code
          rows.push({ online, error, retry: store.retryable(e) })
        }
      }
    }
  } finally {
    if (nav0) Object.defineProperty(globalThis, 'navigator', nav0)
    else delete globalThis.navigator
  }

  // Every toast the store words itself: a string or a template whose only
  // placeholders are the constants.
  const source = fs.readFileSync(path.join(ROOT, STORE_JS), 'utf8')
  const toasts = []
  // eslint-disable-next-line no-new-func
  for (const m of source.matchAll(/pushToast\(\s*'((?:[^'\\\n]|\\.)*)'/g)) toasts.push(new Function(`return '${m[1]}'`)())
  for (const m of source.matchAll(/pushToast\(\s*`([^`]*)`/g)) {
    // eslint-disable-next-line no-new-func
    try {
      toasts.push(new Function('MAX_CHECKINS', `return \`${m[1]}\``)(store.MAX_CHECKINS))
    } catch {
      fail(`${STORE_JS}: a toast template this exporter cannot fill: \`${m[1]}\``)
    }
  }
  const flush = /function scheduleFlush\(\) \{[\s\S]*?\n\s*\}, (\d+)\)/.exec(source)
  if (!flush) fail(`${STORE_JS}: scheduleFlush's debounce is no longer \`}, <ms>)\``)

  return {
    about:
      'trackerStore.js, bundled with its private names exported. retryable: for each online flag, no error (`error: null`) and an error with each status and code (a missing key is one the JS error lacks), and `retry`, what retryable answered. slices: LIST_SLICE, SINGLETON_SLICE and SUBSTRATE_OF as [key, value] pairs in the objects\' order. words: LEAK_REFUSED and NOT_LOADED as pairs too, droppedWords(n) for each `dropped` n, and `toasts`, the first argument of every pushToast the store words itself (a string literal, or a template filled with the constants), in source order. constants: the numbers at the top of the file, PROMPT_MAX and scheduleFlush\'s debounce (ms).',
    retryable: rows,
    slices: { list: Object.entries(store.LIST_SLICE), singleton: Object.entries(store.SINGLETON_SLICE), substrate: Object.entries(store.SUBSTRATE_OF) },
    words: {
      leak: Object.entries(store.LEAK_REFUSED),
      notLoaded: Object.entries(store.NOT_LOADED),
      dropped: [1, 2, 3, 17, 100].map((n) => ({ n, words: store.droppedWords(n) })),
      toasts,
    },
    constants: {
      foregroundResyncMinMs: store.FOREGROUND_RESYNC_MIN_MS,
      flushDebounceMs: Number(flush[1]),
      spaceFailLimit: store.SPACE_FAIL_LIMIT,
      maxCheckins: store.MAX_CHECKINS,
      maxCheckinTrackers: store.MAX_CHECKIN_TRACKERS,
      maxOccurrenceEntries: store.MAX_OCCURRENCE_ENTRIES,
      maxPauses: store.MAX_PAUSES,
      checkinNameMax: store.CHECKIN_NAME_MAX,
      promptMax: store.PROMPT_MAX,
    },
  }
}

/* ---- registration ------------------------------------------------------------------ */

const FIXTURES = {
  'js-store-outbox': (load, fail, opts) => jsOutbox(load, fail, opts),
  'js-store-outbox-journal': (load, fail, opts) => jsJournal(load, fail, opts),
  'js-store-outbox-store': (load, fail) => jsStore(load, fail),
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, ONCE), { zone: LONDON, depth: name === 'js-store-outbox-store' ? 3 : 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn sequences from seeds moved on by `seed`. Nothing here writes
 * a file. A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_STORE_OUTBOX_FIXTURES naming that folder (JSStoreOutboxFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * `load` is import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}

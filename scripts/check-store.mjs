#!/usr/bin/env node
/**
 * check-store: the offline-first tracker store (src/state/trackerStore.js)
 * and its outbox (src/state/outbox.js), run whole against a fake PDS, an
 * in-memory IndexedDB and localStorage, the way the app runs them:
 *
 *   - a connected tracker's forward sync past the read cap deletes no day
 *     it couldn't see and rewrites none with a partial count; a distinct
 *     count is never worked out from a cut read; the forward read stops
 *     at connectedAt, unless a record's day comes from another field
 *     (conn-1)
 *   - deleting a connected tracker while its history comes in doesn't
 *     bring it back (conn-2)
 *   - the running-clock singleton is never put or deleted blind: a stale
 *     Stop leaves another device's clock, a clock this device never saw is
 *     committed where the new one began, a later clock elsewhere wins over
 *     an offline start, a cancel elsewhere stays a cancel, another tab's
 *     clock written by this tab's drain is committed, not replaced (clock-1)
 *   - IndexedDB that won't open: the PDS loads, writes go out, and the app
 *     says changes can't be kept offline; an open that never answers holds
 *     nothing up (idb-1)
 *   - the snapshot: written once after a burst, held to a size, the queue
 *     laid over an older one at an offline launch, never left stale past
 *     the quota, a clock on a space tracker written at once (snap-1,
 *     persist-1)
 *   - a resync reads nothing when the repo's head hasn't moved, and reads
 *     again once anything moved, a refused write included, another tab's
 *     too (load-1)
 *   - two tabs never write an older edit over a newer one; a cascade reads
 *     the outbox a bounded number of times; a 503 is tried again on its
 *     own; a tab whose edit another tab wrote stops laying it over later
 *     reads (outbox-1, outbox-2, outbox-3)
 *   - auto-share posts on the trigger in effect; a milestone reached
 *     offline waits and goes out once, latched when sent, once with two
 *     tabs open (share-1, share-2)
 *   - replies and participant names held to their lexicon limits (lex-3)
 *   - useClock and useTimerConflicts select only what they read (derive-1)
 *   - a sign-in without the space grant keeps this device's space records,
 *     each marked held (mergeSpaceData)
 *   - a device signed in before paints its snapshot before /oauth/session
 *     answers and reads nothing until then; a session that is over undoes
 *     it (boot-1)
 *
 *   node scripts/check-store.mjs     → exits 0, prints a line per group
 */
import { spawnSync } from 'node:child_process'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

if (process.env.CHECK_STORE_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], { stdio: 'inherit', env: { ...process.env, CHECK_STORE_CHILD: '1', TZ: 'UTC' } })
  process.exit(r.status ?? 1)
}

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')
let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('check-store: skipped (esbuild is not installed)')
  process.exit(0)
}

// ---- a browser, in memory ---------------------------------------------------
const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
const store = new Map()
put('localStorage', {
  _m: store,
  getItem: (k) => (store.has(k) ? store.get(k) : null),
  setItem: (k, v) => store.set(k, String(v)),
  removeItem: (k) => store.delete(k),
  key: (i) => [...store.keys()][i],
  get length() {
    return store.size
  },
})
put('navigator', { onLine: true })
put('window', { location: { href: 'https://app.test/', search: '', pathname: '/', hash: '' }, history: { replaceState() {} }, addEventListener() {}, removeEventListener() {} })
put('IDBKeyRange', { bound: (lower, upper) => ({ lower, upper }) })
globalThis.__metaEnv = {}
const IDB_STATS = { cloned: 0 }
let idbBlocked = false
function fakeIndexedDB() {
  const dbs = new Map()
  const req = () => ({ onsuccess: null, onerror: null, result: undefined })
  const inRange = (range, k) => !range || (k >= range.lower && k <= range.upper)
  return {
    open(name) {
      const r = req()
      queueMicrotask(() => {
        if (idbBlocked) {
          r.error = Object.assign(new Error('The operation is insecure.'), { name: 'SecurityError' })
          return r.onerror && r.onerror()
        }
        let d = dbs.get(name)
        const isNew = !d
        if (!d) {
          const stores = new Map()
          d = {
            objectStoreNames: { contains: (n) => stores.has(n) },
            createObjectStore: (n, o) => stores.set(n, { keyPath: o.keyPath, data: new Map() }),
            close() {},
            transaction(n) {
              const st = stores.get(n)
              const tx = { oncomplete: null, onerror: null, onabort: null, pending: 1 }
              const done = () => {
                if (--tx.pending === 0) setTimeout(() => tx.oncomplete && tx.oncomplete(), 0)
              }
              const wrap =
                (fn) =>
                (...a) => {
                  tx.pending++
                  const rr = req()
                  queueMicrotask(() => {
                    rr.result = fn(...a)
                    rr.onsuccess && rr.onsuccess()
                    done()
                  })
                  return rr
                }
              const clone = (x) => {
                IDB_STATS.cloned++
                return structuredClone(x)
              }
              tx.objectStore = () => ({
                put: wrap((v) => st.data.set(v[st.keyPath], structuredClone(v))),
                get: wrap((k) => (st.data.has(k) ? clone(st.data.get(k)) : undefined)),
                getAll: wrap((range) => [...st.data.entries()].filter(([k]) => inRange(range, k)).map(([, x]) => clone(x))),
                count: wrap((range) => [...st.data.keys()].filter((k) => inRange(range, k)).length),
                delete: wrap((k) => st.data.delete(k)),
              })
              setTimeout(done, 0)
              return tx
            },
          }
          dbs.set(name, d)
        }
        r.result = d
        if (isNew && r.onupgradeneeded) r.onupgradeneeded()
        r.onsuccess && r.onsuccess()
      })
      return r
    },
  }
}
put('indexedDB', fakeIndexedDB())
// The Web Locks API, shared by every store instance (tabs) in this process.
{
  const held = new Set()
  navigator.locks = {
    async request(name, opts, cb) {
      if (held.has(name)) return cb(null)
      held.add(name)
      try {
        return await cb({ name })
      } finally {
        held.delete(name)
      }
    },
  }
}
// No network but what a group sets up.
let network = async () => {
  throw new TypeError('no network in this check')
}
put('fetch', (...a) => network(...a))

// ---- the store, bundled with stubs for React and the toasts ----------------
const TOAST_STUB = `
const T = (globalThis.__toasts = globalThis.__toasts || [])
let n = 0
export const ACTION_TTL = 8000
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type, up: true }); return id }
export function dismissToast(id) { const t = T.find((x) => x.id === id); if (t) t.up = false }
export function holdToast() {}
export function toastShowing(id) { return T.some((t) => t.id === id && t.up) }
export const useToasts = () => T.filter((t) => t.up)
`
const REACT_STUB = `
const sel = (globalThis.__selectors = globalThis.__selectors || [])
export function useSyncExternalStore(sub, get) { sel.push(get); return get() }
export function useEffect(f) { f() }
export function useState(v) { return [typeof v === 'function' ? v() : v, () => {}] }
export function useRef(v) { return { current: v } }
export function useMemo(f) { return f() }
export function useCallback(f) { return f }
export default { useSyncExternalStore, useEffect, useState, useRef, useMemo, useCallback }
`
async function bundle(entry, resolveDir) {
  const custom = { [path.join(ROOT, 'src/state/toastStore.js')]: TOAST_STUB }
  const out = await esbuild.build({
    stdin: { contents: entry, loader: 'js', resolveDir, sourcefile: 'check-store-entry.js' },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': 'globalThis.__metaEnv', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'check-store-stubs',
        setup(build) {
          build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'stub' }))
          build.onLoad({ filter: /^react$/, namespace: 'stub' }, () => ({ contents: REACT_STUB, loader: 'js' }))
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return custom[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: custom[a.path], loader: 'js' }))
        },
      },
    ],
  })
  return out.outputFiles[0].text
}
const STORE_CODE = await bundle("export * from './trackerStore.js'; export * as spaces from './spaceStore.js'; export * as outbox from './outbox.js'", path.join(ROOT, 'src/state'))
const AUTH_CODE = await bundle("export * from './useAuth.js'; export * as store from '../state/trackerStore.js'", path.join(ROOT, 'src/hooks'))
let runs = 0
// A fresh instance of the store (a tab, or a relaunch), with its own outbox
// module over the one IndexedDB.
const freshStore = () => import(`data:text/javascript;base64,${Buffer.from(`${STORE_CODE}\n//${++runs}`).toString('base64')}`)
const freshAuth = () => import(`data:text/javascript;base64,${Buffer.from(`${AUTH_CODE}\n//${++runs}`).toString('base64')}`)
const { TRACKER_COLLECTIONS: C } = await import('../src/services/trackerService.js')
const { deterministicEntryRkey } = await import('../src/utils/tid.js')
const { SPACE_TYPES } = await import('../src/constants/spaces.js')
const { buildSpaceRecordUri } = await import('../src/utils/spaceUri.js')

// ---- a PDS, in memory --------------------------------------------------------
const DID = 'did:plc:me'
function makePds() {
  const repo = new Map()
  const log = []
  const col = (c) => {
    if (!repo.has(c)) repo.set(c, new Map())
    return repo.get(c)
  }
  const notFound = () => Object.assign(new Error('Could not locate record'), { status: 400, code: 'RecordNotFound' })
  let hooks = {}
  const agent = {
    com: {
      atproto: {
        repo: {
          async listRecords({ collection, limit = 50, cursor }) {
            if (hooks.listRecords) await hooks.listRecords(collection)
            const keys = [...col(collection).keys()].sort().reverse()
            const start = cursor ? keys.findIndex((k) => k < cursor) : 0
            const page = start < 0 ? [] : keys.slice(start, start + limit)
            const next = start >= 0 && start + limit < keys.length ? page[page.length - 1] : undefined
            return { data: { records: page.map((k) => ({ uri: `at://${DID}/${collection}/${k}`, cid: 'c', value: col(collection).get(k) })), cursor: next } }
          },
          async getRecord({ collection, rkey }) {
            if (!col(collection).has(rkey)) throw notFound()
            return { data: { uri: `at://${DID}/${collection}/${rkey}`, cid: 'c', value: col(collection).get(rkey) } }
          },
          async putRecord({ collection, rkey, record }) {
            if (hooks.putRecord) await hooks.putRecord(collection, rkey, record)
            log.push(['put', collection, rkey, record])
            col(collection).set(rkey, structuredClone(record))
            return { data: {} }
          },
          async deleteRecord({ collection, rkey }) {
            if (hooks.deleteRecord) await hooks.deleteRecord(collection, rkey)
            log.push(['del', collection, rkey])
            col(collection).delete(rkey)
            return { data: {} }
          },
          async describeRepo() {
            return { data: { collections: [...repo.keys()] } }
          },
        },
      },
    },
  }
  return { agent, col, log, setHooks: (h) => (hooks = h) }
}
const B32 = '234567abcdefghijklmnopqrstuvwxyz'
function tidAt(ms, clock = 0) {
  let n = ((BigInt(ms) * 1000n) << 10n) | BigInt(clock & 0x3ff)
  let s = ''
  for (let i = 0; i < 13; i++) {
    s = B32[Number(n & 31n)] + s
    n >>= 5n
  }
  return s
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
const T0 = '2026-01-01T00:00:00.000Z'
const today = new Date().toISOString().slice(0, 10)
const ago = (s) => new Date(Date.now() - s * 1000).toISOString()
const said = () => (globalThis.__toasts || []).map((t) => t.message)
// Between groups: a clean device.
function freshDevice() {
  store.clear()
  put('indexedDB', fakeIndexedDB())
  navigator.onLine = true
  idbBlocked = false
  globalThis.__toasts = []
  network = async () => {
    throw new TypeError('no network in this check')
  }
}

let failed = 0
let passed = 0
const copy = []
function ok(cond, what) {
  if (cond) passed++
  else {
    failed++
    console.error(`  ✗ ${what}`)
  }
}
async function group(name, fn) {
  const before = failed
  freshDevice()
  try {
    await fn()
  } catch (e) {
    failed++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  copy.push(...said())
  console.log(`${failed === before ? '✓' : '✗'} ${name}`)
}

// ---- conn-1 ----------------------------------------------------------------
async function connectedScenario({ connectedAt, metric = 'count', field, text = () => 'x', dropDay = null, autoDays, autoValue }) {
  const S = await freshStore()
  const pds = makePds()
  const connection = { collection: 'app.bsky.feed.post', metric, connectedAt }
  if (field) connection.field = field
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Posts', inputMethod: 'counter', visibility: 'unlisted', connection, createdAt: T0, updatedAt: T0 })
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  const day0 = Date.parse('2026-06-01T12:00:00Z')
  let n = 0
  for (let d = 0; d < 152; d++) {
    if (new Date(day0 + d * 86400000).toISOString().slice(0, 10) === dropDay) continue
    for (let i = 0; i < 30; i++) {
      const t = day0 + d * 86400000 + i * 60000
      pds.col('app.bsky.feed.post').set(tidAt(t, n % 1024), { text: text(n), createdAt: new Date(t).toISOString() })
      n++
    }
  }
  for (const date of autoDays) {
    pds.col(C.entry).set(await deterministicEntryRkey(uri, date), { $type: C.entry, tracker: uri, trackerKind: 'number', date, value: autoValue(date), visibility: 'unlisted', auto: true, createdAt: `${date}T12:00:00.000Z` })
  }
  let pages = 0
  pds.setHooks({ listRecords: async (c) => c === 'app.bsky.feed.post' && pages++ })
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(1500)
  await S.flush()
  await sleep(300)
  S.resetTrackers()
  return {
    dels: pds.log.filter((x) => x[0] === 'del' && x[1] === C.entry).length,
    puts: pds.log.filter((x) => x[0] === 'put' && x[1] === C.entry).map((x) => [x[3].date, x[3].value]),
    pages,
  }
}
const daysFrom = (from) => Array.from({ length: 152 }, (_, d) => new Date(Date.parse('2026-06-01T12:00:00Z') + d * 86400000).toISOString().slice(0, 10)).filter((d) => d >= from)

await group('conn-1: a forward sync past the read cap never deletes a day it couldn’t see', async () => {
  const r = await connectedScenario({ connectedAt: '2026-06-01T12:00:00.000Z', autoDays: daysFrom('2026-06-01'), autoValue: () => 30 })
  ok(r.dels === 0, `no auto day is deleted (${r.dels})`)
  ok(!r.puts.some(([, v]) => v < 30), `no day is rewritten with a partial count (${JSON.stringify(r.puts.slice(0, 3))})`)
  const w = await connectedScenario({ connectedAt: '2026-10-20T12:00:00.000Z', dropDay: '2026-10-26', autoDays: daysFrom('2026-10-20'), autoValue: (d) => (d === '2026-10-25' ? 99 : 30) })
  ok(w.pages <= 6, `the forward read stops at connectedAt (${w.pages} pages)`)
  ok(w.dels === 1 && w.puts.length === 1 && w.puts[0][0] === '2026-10-25' && w.puts[0][1] === 30, `a window read whole is reconciled whole (${w.dels} deleted, ${JSON.stringify(w.puts)})`)
  const d = await connectedScenario({ connectedAt: '2026-06-01T12:00:00.000Z', metric: 'distinct', field: 'text', text: (i) => `a${i % 50}`, autoDays: ['2026-06-01'], autoValue: () => 50 })
  ok(d.dels === 0 && d.puts.length === 0, `a distinct count over a cut read writes nothing (${JSON.stringify(d.puts)}, ${d.dels} deleted)`)
  {
    // A day from another field ("Day from": an event's own date): records
    // written long before connecting can fall after it, so the forward read
    // doesn't stop at connectedAt by key, and no day is rewritten lower.
    const S = await freshStore()
    const pds = makePds()
    const NSID = 'community.lexicon.calendar.event'
    const uri = `at://${DID}/${C.number}/3lbtrk000001a`
    pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Events', inputMethod: 'counter', visibility: 'unlisted', connection: { collection: NSID, metric: 'count', dateField: 'startsAt', connectedAt: '2026-10-15T12:00:00.000Z' }, createdAt: T0, updatedAt: T0 })
    for (let i = 0; i < 150; i++) {
      const t = Date.parse('2026-06-01T12:00:00Z') + i * 3600000
      pds.col(NSID).set(tidAt(t, i), { name: `e${i}`, startsAt: `2026-10-${20 + (i % 10)}T18:00:00.000Z`, createdAt: new Date(t).toISOString() })
    }
    for (let day = 20; day < 30; day++) {
      const date = `2026-10-${day}`
      pds.col(C.entry).set(await deterministicEntryRkey(uri, date), { $type: C.entry, tracker: uri, trackerKind: 'number', date, value: 15, visibility: 'unlisted', auto: true, createdAt: `${date}T12:00:00.000Z` })
    }
    S.initTrackers(pds.agent, DID, 'me.test')
    await sleep(1200)
    await S.flush()
    await sleep(300)
    const writes = pds.log.filter((x) => x[1] === C.entry)
    ok(writes.length === 0, `a day from another field: every record is read, and the whole counts stay (${writes.length} writes)`)
    S.resetTrackers()
  }
})

// ---- conn-2 ----------------------------------------------------------------
await group('conn-2: deleting a connected tracker while its history comes in keeps it deleted', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Posts', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-10-30T12:00:00.000Z' }, createdAt: T0, updatedAt: T0 })
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  for (let d = 0; d < 300; d++) {
    const t = Date.UTC(2025, 11, 1) + d * 86400000
    pds.col('app.bsky.feed.post').set(tidAt(t, d % 1024), { text: 'x', createdAt: new Date(t).toISOString() })
  }
  S.initTrackers(pds.agent, DID, 'me')
  await sleep(600)
  const p = S.backfillConnectedTracker(S.trackerByUri(uri))
  await sleep(40)
  await S.deleteTracker(S.trackerByUri(uri))
  await p
  await sleep(200)
  await S.flush()
  await sleep(300)
  ok(!pds.col(C.number).has('3lbtrk000001a'), 'the tracker stays deleted')
  ok(![...pds.col(C.entry).values()].some((e) => e.tracker === uri) && !S.entriesFor(uri).length, 'and no entry of it is left, here or on the PDS')
  S.resetTrackers()
})

// ---- clock-1 ---------------------------------------------------------------
const X = `at://${DID}/${C.time}/3lbtimeaaaaa1`
const Y = `at://${DID}/${C.time}/3lbtimeaaaaa2`
function clockPds() {
  const pds = makePds()
  pds.col(C.time).set('3lbtimeaaaaa1', { $type: C.time, name: 'Reading', inputMethod: 'clock', createdAt: T0, updatedAt: T0 })
  pds.col(C.time).set('3lbtimeaaaaa2', { $type: C.time, name: 'Work', inputMethod: 'clock', createdAt: T0, updatedAt: T0 })
  return pds
}
const sessions = (pds, S, uri) => {
  const all = [...[...pds.col(C.entry).values()], ...(S.entriesFor(uri) || []).map((e) => e.value)].filter((e) => e.tracker === uri)
  return [...new Map(all.map((e) => [`${e.startedAt}|${e.endedAt}`, e])).values()]
}
await group('clock-1: the running clock is never put or deleted blind', async () => {
  {
    // A stale Stop leaves the clock another device started.
    const S = await freshStore()
    const pds = clockPds()
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(400)
    await S.startClock(S.trackerByUri(X))
    await sleep(800)
    const startedX = pds.col(C.timer).get('self').startedAt
    pds.col(C.entry).set('3lbsessbbbbb1', { $type: C.entry, tracker: X, trackerKind: 'time', date: today, value: 1, startedAt: startedX, endedAt: new Date().toISOString(), createdAt: new Date().toISOString() })
    const yStart = new Date().toISOString()
    pds.col(C.timer).set('self', { $type: C.timer, tracker: Y, startedAt: yStart, createdAt: yStart })
    await sleep(1100)
    await S.stopClock()
    await sleep(600)
    ok(pds.col(C.timer).get('self')?.tracker === Y, 'a stale Stop leaves the other device’s clock on the PDS')
    ok(S.getTrackerState().runningTimer?.trackerUri === Y, 'and this device shows it running')
    S.resetTrackers()
  }
  {
    // A cancel elsewhere stays a cancel.
    freshDevice()
    const S = await freshStore()
    const pds = clockPds()
    pds.col(C.timer).set('self', { $type: C.timer, tracker: X, startedAt: ago(600), createdAt: ago(600) })
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(500)
    pds.col(C.timer).set('self', { $type: C.timer, tracker: Y, startedAt: ago(60), createdAt: ago(60) })
    await S.refresh()
    await sleep(400)
    ok(S.getTrackerState().runningTimer?.trackerUri === Y && sessions(pds, S, X).length === 0, 'a clock another device replaced knowingly is not committed here')
    S.resetTrackers()
  }
  {
    // This device never saw X: starting Y commits X where Y began.
    freshDevice()
    const S = await freshStore()
    const pds = clockPds()
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(400)
    const xStart = ago(600)
    pds.col(C.timer).set('self', { $type: C.timer, tracker: X, startedAt: xStart, createdAt: xStart })
    await S.startClock(S.trackerByUri(Y))
    await sleep(900)
    await S.flush()
    await sleep(300)
    const yStart = S.getTrackerState().runningTimer?.startedAt
    const xs = sessions(pds, S, X)
    ok(pds.col(C.timer).get('self')?.tracker === Y, 'the new clock goes up')
    ok(xs.length === 1 && xs[0].startedAt === xStart && xs[0].endedAt === yStart, `the clock it never saw is committed, ending where the new one began (${xs.length})`)
    S.resetTrackers()
  }
  {
    // Started offline here; a later one started elsewhere wins.
    freshDevice()
    const S = await freshStore()
    const pds = clockPds()
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(400)
    navigator.onLine = false
    await S.startClock(S.trackerByUri(Y))
    const yStart = S.getTrackerState().runningTimer.startedAt
    await sleep(1200)
    const xStart = new Date().toISOString()
    pds.col(C.timer).set('self', { $type: C.timer, tracker: X, startedAt: xStart, createdAt: xStart })
    navigator.onLine = true
    await S.flush()
    await sleep(500)
    await S.flush()
    await sleep(300)
    const ys = sessions(pds, S, Y)
    ok(pds.col(C.timer).get('self')?.tracker === X, 'the later clock stays on the PDS')
    ok(ys.length === 1 && ys[0].startedAt === yStart && ys[0].endedAt === xStart, `this device’s earlier clock is committed, ending where the later began (${ys.length})`)
    ok(S.getTrackerState().runningTimer?.trackerUri === X, 'and the later one runs here')
    S.resetTrackers()
  }
  {
    // Two tabs: B's clock goes up through A's drain (A held it). A never
    // showed it, so A's own start commits it rather than overwrite it.
    freshDevice()
    const A = await freshStore()
    const B = await freshStore()
    const pds = clockPds()
    pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
    A.initTrackers(pds.agent, DID, 'me')
    B.initTrackers(pds.agent, DID, 'me')
    await sleep(600)
    pds.setHooks({ putRecord: async (c, rk, r) => r.name === 'Run (slow)' && (await sleep(1200)) })
    await A.updateTracker(A.trackerByUri(`at://${DID}/${C.number}/3lbtrk000001a`), { name: 'Run (slow)' })
    await sleep(400)
    await B.startClock(B.trackerByUri(X))
    const xStart = B.getTrackerState().runningTimer.startedAt
    await sleep(2000)
    const upFirst = pds.col(C.timer).get('self')?.tracker
    await A.startClock(A.trackerByUri(Y))
    await sleep(1500)
    await A.flush()
    await sleep(400)
    const xs = [...pds.col(C.entry).values()].filter((e) => e.tracker === X && e.startedAt === xStart)
    ok(upFirst === X && pds.col(C.timer).get('self')?.tracker === Y && xs.length === 1, `two tabs: a clock written by the other tab's drain is committed, not overwritten blind (${xs.length})`)
    A.resetTrackers()
    B.resetTrackers()
  }
})

// ---- idb-1 -----------------------------------------------------------------
await group('idb-1: IndexedDB that won’t open: the PDS loads, writes go out, and it says so', async () => {
  idbBlocked = true
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  let unhandled = 0
  const onUnhandled = () => unhandled++
  process.on('unhandledRejection', onUnhandled)
  S.initTrackers(pds.agent, DID, 'me')
  await sleep(800)
  ok(S.getTrackerState().status === 'ready' && S.getTrackerState().trackers.length === 1, `the PDS loads (${S.getTrackerState().status})`)
  let rejected = null
  await S.refresh().catch((e) => (rejected = e))
  ok(!rejected, 'a refresh resolves')
  await S.logNumber(S.trackerByUri(uri), 5)
  await sleep(600)
  ok([...pds.col(C.entry).values()].some((e) => e.tracker === uri && e.value === 5), 'a log still goes out')
  ok(said().some((w) => /keep changes offline/.test(w)), 'it says changes can’t be kept offline here')
  ok(unhandled === 0, 'nothing rejects unhandled')
  process.off('unhandledRejection', onUnhandled)
  S.resetTrackers()
  {
    // An open that never answers (WebKit has had them) holds nothing up.
    freshDevice()
    put('indexedDB', { open: () => ({}) })
    const S2 = await freshStore()
    const pds2 = makePds()
    pds2.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
    S2.initTrackers(pds2.agent, DID, 'me')
    await sleep(6500)
    ok(S2.getTrackerState().status === 'ready' && S2.getTrackerState().trackers.length === 1, `an open that never answers: the PDS still loads (${S2.getTrackerState().status})`)
    await S2.logNumber(S2.trackerByUri(uri), 4)
    await sleep(600)
    ok([...pds2.col(C.entry).values()].some((e) => e.tracker === uri && e.value === 4), 'and a log still goes out')
    S2.resetTrackers()
  }
})

// ---- snap-1, persist-1 -----------------------------------------------------
await group('snap-1, persist-1: the snapshot is written once after a burst, bounded, and never stale', async () => {
  const KEY = `tracker-cache-v2-${DID}`
  let sets = 0
  let limit = Infinity
  const setItem = localStorage.setItem
  localStorage.setItem = (k, v) => {
    if (k === KEY) sets++
    const total = [...store.entries()].reduce((n, [kk, vv]) => n + (kk === k ? 0 : kk.length + vv.length), 0) + k.length + String(v).length
    if (total > limit) throw Object.assign(new Error('QuotaExceededError'), { name: 'QuotaExceededError' })
    setItem(k, v)
  }
  try {
    {
      const S = await freshStore()
      const pds = makePds()
      for (let t = 0; t < 12; t++) {
        const rk = `3lbtrk0000${String(t).padStart(2, '0')}a`
        pds.col(C.number).set(rk, { $type: C.number, name: `T${t}`, inputMethod: 'value', createdAt: T0, updatedAt: T0 })
        const uri = `at://${DID}/${C.number}/${rk}`
        for (let d = 0; d < 560; d++) {
          const date = new Date(Date.now() - d * 86400000).toISOString().slice(0, 10)
          pds.col(C.entry).set(await deterministicEntryRkey(uri, date), { $type: C.entry, tracker: uri, trackerKind: 'number', date, value: d, visibility: 'unlisted', note: 'a few words about this day, to give the record a realistic size', createdAt: `${date}T08:00:00.000Z` })
        }
      }
      S.initTrackers(pds.agent, DID, 'me')
      await sleep(3500)
      const t0 = S.trackerByUri(`at://${DID}/${C.number}/3lbtrk000000a`)
      sets = 0
      for (let i = 0; i < 30; i++) await S.logNumber(t0, i, { date: today })
      await sleep(800)
      const snap = localStorage.getItem(KEY) || ''
      ok(sets <= 2, `30 changes write the snapshot at most twice (${sets})`)
      ok(snap.length > 0 && snap.length <= 2500000 && JSON.parse(snap).trimmedBefore, `a big account's snapshot is cut to fit (${snap.length} characters)`)
      ok(JSON.parse(snap || '{}').entriesByTracker?.[t0.uri]?.some((e) => e.value?.date === today && e.value?.value === 29), 'and holds the latest change')
      S.resetTrackers()
    }
    {
      freshDevice()
      const S = await freshStore()
      const pds = makePds()
      pds.col(C.number).set('3lbtrkw00001a', { $type: C.number, name: 'Water', inputMethod: 'counter', createdAt: T0, updatedAt: T0 })
      const uri = `at://${DID}/${C.number}/3lbtrkw00001a`
      S.initTrackers(pds.agent, DID, 'me')
      await sleep(600)
      const older = localStorage.getItem(KEY)
      navigator.onLine = false
      for (let i = 0; i < 5; i++) await S.stepCounter(S.trackerByUri(uri), 1)
      await sleep(600)
      S.resetTrackers()
      setItem(KEY, older)
      const S2 = await freshStore()
      S2.initTrackers(pds.agent, DID, 'me')
      await sleep(200)
      const shown = S2.entriesFor(uri).find((e) => e.value?.date === today)?.value?.value ?? 0
      ok(shown === 5, `an offline launch over an older snapshot shows the queued 5 (${shown})`)
      await S2.stepCounter(S2.trackerByUri(uri), 1)
      await sleep(200)
      const op = (await S2.outbox.getOps(DID)).find((o) => o.collection === C.entry)
      ok(op?.record?.value === 6, `and the next tap queues 6 (${op?.record?.value})`)
      S2.resetTrackers()
    }
    {
      freshDevice()
      const S = await freshStore()
      const pds = makePds()
      pds.col(C.number).set('3lbtrkr00001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
      const uri = `at://${DID}/${C.number}/3lbtrkr00001a`
      S.initTrackers(pds.agent, DID, 'me')
      await sleep(600)
      limit = [...store.entries()].reduce((n, [k, v]) => n + k.length + v.length, 0) + 50
      await S.updateTracker(S.trackerByUri(uri), { name: 'Run '.repeat(60) })
      await sleep(700)
      const snap = localStorage.getItem(KEY)
      ok(!snap || snap.includes('Run Run Run'), `past the quota no stale snapshot is left to paint (${snap ? 'current' : 'none'})`)
      limit = Infinity
      S.resetTrackers()
    }
    {
      // A clock on a space tracker lives only in the snapshot: written at
      // once when it starts and when it stops, not a moment later.
      freshDevice()
      const S = await freshStore()
      const pds = makePds()
      const SPACE = `at://${DID}/space/${SPACE_TYPES.personal}/self`
      const uri = buildSpaceRecordUri(SPACE, DID, C.time, '3lbpriv00001a')
      const priv = { uri, cid: null, rkey: '3lbpriv00001a', space: SPACE, substrate: 'time', value: { $type: C.time, name: 'Therapy', inputMethod: 'clock', createdAt: T0, updatedAt: T0 } }
      setItem(KEY, JSON.stringify({ trackers: [priv], entriesByTracker: {}, folders: [], challenges: [], participations: [], known: [] }))
      navigator.onLine = false
      S.initTrackers(pds.agent, DID, 'me')
      await sleep(50)
      await S.startClock(S.trackerByUri(uri))
      const started = JSON.parse(localStorage.getItem(KEY) || 'null')?.runningTimer?.trackerUri
      await sleep(1200)
      await S.stopClock()
      const stopped = JSON.parse(localStorage.getItem(KEY) || 'null')?.runningTimer ?? null
      ok(started === uri && stopped === null, `a local clock is in the snapshot the moment it starts, and gone the moment it stops (${started ? 'in' : 'missing'}, ${stopped ? 'still running' : 'gone'})`)
      S.resetTrackers()
    }
  } finally {
    localStorage.setItem = setItem
  }
})

// ---- load-1 ----------------------------------------------------------------
await group('load-1: a resync reads nothing when the repo hasn’t moved, and everything once it has', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  let rev = 1
  let lists = 0
  let refuse = false
  pds.setHooks({
    listRecords: async () => lists++,
    putRecord: async () => {
      if (refuse) throw Object.assign(new Error('Invalid record'), { status: 400, code: 'InvalidRecord' })
      rev++
    },
    deleteRecord: async () => rev++,
  })
  pds.agent.com.atproto.repo.describeRepo = async () => ({ data: { did: DID, didDoc: { id: DID, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://pds.test' }] }, collections: [] } })
  network = async (url) => {
    if (String(url) === `https://pds.test/xrpc/com.atproto.sync.getLatestCommit?did=${encodeURIComponent(DID)}`) return { ok: true, json: async () => ({ cid: 'bafy', rev: `rev${rev}` }) }
    throw new TypeError('no network')
  }
  S.initTrackers(pds.agent, DID, 'me')
  await sleep(400)
  await S.refresh()
  lists = 0
  const before = S.getTrackerState().loadedAt
  await sleep(5)
  await S.refresh()
  ok(lists === 0 && S.getTrackerState().loadedAt > before, `nothing moved: nothing read, and it is still a whole load (${lists} reads)`)
  pds.col(C.entry).set('3lbentry0001a', { $type: C.entry, tracker: uri, trackerKind: 'number', date: '2026-10-31', value: 7, createdAt: T0 })
  rev++
  lists = 0
  await S.refresh()
  ok(lists > 0 && S.entriesFor(uri).some((e) => e.value?.value === 7), 'another device wrote: read again')
  await S.refresh()
  await S.logNumber(S.trackerByUri(uri), 3, { date: today })
  await S.flush()
  lists = 0
  await S.refresh()
  ok(lists > 0, 'this device wrote: read again')
  await S.refresh()
  refuse = true
  await S.updateTracker(S.trackerByUri(uri), { name: 'Refused name' })
  await S.flush()
  await sleep(300)
  refuse = false
  ok(S.trackerByUri(uri)?.value?.name === 'Run', 'a refused write is put back by a real read')
  {
    // Another tab's change, laid over here while queued, then refused: no
    // commit moves the head, and the next resync still shows what the
    // server kept (the reads it skips were never a read with it laid over).
    const B = await freshStore()
    B.initTrackers(pds.agent, DID, 'me')
    await sleep(500)
    await S.refresh()
    pds.setHooks({
      putRecord: async (c, rk, r) => {
        if (r.name !== 'Refused') return rev++
        await sleep(1500)
        throw Object.assign(new Error('Invalid record'), { status: 400, code: 'InvalidRecord' })
      },
    })
    await B.updateTracker(B.trackerByUri(uri), { name: 'Refused' })
    await sleep(400)
    await S.refresh()
    await sleep(2500)
    await S.refresh()
    ok(S.trackerByUri(uri)?.value?.name === 'Run', `another tab's refused change goes with the next resync (${S.trackerByUri(uri)?.value?.name})`)
    B.resetTrackers()
  }
  S.resetTrackers()
})

// ---- outbox-1, outbox-2, outbox-3 -----------------------------------------
await group('outbox-1: two tabs never write an older edit over a newer one', async () => {
  const A = await freshStore()
  const B = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', visibility: 'unlisted', createdAt: T0, updatedAt: T0 })
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  A.initTrackers(pds.agent, DID, 'me')
  B.initTrackers(pds.agent, DID, 'me')
  await sleep(500)
  pds.setHooks({ putRecord: async (c, rk, rec) => rec.name === 'Run v1' && (await sleep(800)) })
  await A.updateTracker(A.trackerByUri(uri), { name: 'Run v1' })
  await sleep(300)
  await B.updateTracker(B.trackerByUri(uri), { name: 'Run v2' })
  await sleep(4500)
  await B.refresh()
  ok(pds.col(C.number).get('3lbtrk000001a').name === 'Run v2', `the PDS ends on the newer edit (${pds.col(C.number).get('3lbtrk000001a').name})`)
  ok(B.trackerByUri(uri).value.name === 'Run v2', 'and the tab that made it still shows it after a reload')
  {
    // B's edit goes out through A's drain. B no longer lays it over every
    // read: an edit made elsewhere after it shows in B, and B's next edit
    // keeps it.
    const U = '3lbtrk000002a'
    const uriU = `at://${DID}/${C.number}/${U}`
    pds.col(C.number).set(U, { $type: C.number, name: 'Water', inputMethod: 'value', visibility: 'unlisted', createdAt: T0, updatedAt: T0 })
    await A.refresh()
    await B.refresh()
    pds.setHooks({ putRecord: async (c, rk, rec) => rec.name === 'Run (slow)' && (await sleep(1500)) })
    await A.updateTracker(A.trackerByUri(uri), { name: 'Run (slow)' })
    await sleep(400)
    await B.updateTracker(B.trackerByUri(uriU), { name: 'Water B' })
    await sleep(2500)
    const wrote = pds.col(C.number).get(U).name
    pds.col(C.number).set(U, { ...pds.col(C.number).get(U), name: 'Water elsewhere', updatedAt: new Date(Date.now() + 1000).toISOString() })
    await B.refresh()
    const shown = B.trackerByUri(uriU)?.value?.name
    await B.updateTracker(B.trackerByUri(uriU), { description: 'daily' })
    await sleep(3500)
    await B.flush()
    await sleep(300)
    const final = pds.col(C.number).get(U)
    ok(wrote === 'Water B' && shown === 'Water elsewhere', `a tab whose edit another tab wrote shows a later edit from elsewhere (${wrote}, then ${shown})`)
    ok(final.name === 'Water elsewhere' && final.description === 'daily', `and its next edit keeps it (${final.name})`)
  }
  A.resetTrackers()
  B.resetTrackers()
})
await group('outbox-2: a cascade reads the outbox a bounded number of times', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', visibility: 'unlisted', createdAt: T0, updatedAt: T0 })
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  const N = 600
  for (let d = 0; d < N; d++) {
    const date = new Date(Date.UTC(2024, 0, 1) + d * 86400000).toISOString().slice(0, 10)
    pds.col(C.entry).set(await deterministicEntryRkey(uri, date), { $type: C.entry, tracker: uri, trackerKind: 'number', date, value: 1, createdAt: `${date}T08:00:00Z` })
  }
  S.initTrackers(pds.agent, DID, 'me')
  await sleep(800)
  IDB_STATS.cloned = 0
  await S.deleteTracker(S.trackerByUri(uri))
  await sleep(100)
  await S.flush()
  await sleep(300)
  ok(pds.col(C.entry).size === 0, 'every entry goes')
  ok(IDB_STATS.cloned < 10 * N, `${IDB_STATS.cloned} records read for ${N + 1} ops, not one read of the whole queue per op`)
  S.resetTrackers()
})
await group('outbox-3: a write the server failed for now is tried again on its own', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  S.initTrackers(pds.agent, DID, 'me')
  await sleep(500)
  let fails = 1
  pds.setHooks({
    putRecord: async () => {
      if (fails-- > 0) throw Object.assign(new Error('Service Unavailable'), { status: 503 })
    },
  })
  await S.logNumber(S.trackerByUri(uri), 3)
  await sleep(6500)
  ok([...pds.col(C.entry).values()].filter((e) => e.tracker === uri).length === 1, 'after a 503, with nothing else happening, it goes out')
  S.resetTrackers()
})

// ---- share-1, share-2 ------------------------------------------------------
await group('share-1, share-2: posts on the trigger in effect; an offline milestone waits, then posts once', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', visibility: 'public', share: { enabled: true, every: 1, trigger: 'goal' }, createdAt: T0, updatedAt: T0 })
  pds.col(C.number).set('3lbtrk000002a', { $type: C.number, name: 'Read', inputMethod: 'value', visibility: 'public', goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'increase', targetValue: 10, cadence: { frequency: 'daily' } }, share: { enabled: true, every: 1, trigger: 'goal' }, createdAt: T0, updatedAt: T0 })
  const run = `at://${DID}/${C.number}/3lbtrk000001a`
  const read = `at://${DID}/${C.number}/3lbtrk000002a`
  localStorage.setItem(`tracker-share-${DID}`, JSON.stringify({ counts: {}, posted: { [run]: true, [read]: true } }))
  pds.setHooks({
    putRecord: async () => {
      if (!navigator.onLine) throw new TypeError('Failed to fetch')
    },
  })
  const posts = (re) => [...pds.col('app.bsky.feed.post').values()].filter((p) => re.test(p.text))
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(500)
  await S.logNumber(S.trackerByUri(run), 3)
  await sleep(300)
  ok(posts(/Run/).length === 1, 'its goal gone, Sharing says "As you log", and that is what posts')
  navigator.onLine = false
  await S.logNumber(S.trackerByUri(read), 10)
  await sleep(300)
  ok(posts(/Read/).length === 0 && said().some((w) => /offline, so the post to Bluesky will go out/.test(w)), 'offline: not posted, and it says it will go out')
  navigator.onLine = true
  await S.refresh()
  await sleep(500)
  ok(posts(/Read/).length === 1, 'back online, it goes out')
  await S.logNumber(S.trackerByUri(read), 12)
  await sleep(300)
  ok(posts(/Read/).length === 1, 'and the milestone was latched when sent: no second post')
  S.resetTrackers()
  {
    // A post that waited goes out once with two tabs open.
    localStorage.setItem(`tracker-share-pending-${DID}`, JSON.stringify([{ trackerUri: run, message: 'Run waited', embed: null, ogImageUrl: null, latch: null, at: T0 }]))
    pds.setHooks({ putRecord: async (c) => c === 'app.bsky.feed.post' && (await sleep(400)) })
    const A = await freshStore()
    const B = await freshStore()
    A.initTrackers(pds.agent, DID, 'me.test')
    B.initTrackers(pds.agent, DID, 'me.test')
    await sleep(2000)
    ok(posts(/Run waited/).length === 1, `two tabs: a post that waited goes out once (${posts(/Run waited/).length})`)
    A.resetTrackers()
    B.resetTrackers()
  }
})

// ---- lex-3 -----------------------------------------------------------------
await group('lex-3: a reply and a participant name fit their lexicons', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', visibility: 'public', createdAt: T0, updatedAt: T0 })
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(400)
  const bytes = (s) => new TextEncoder().encode(s).length
  await S.postComment({ subjectUri: 'at://did:plc:them/to.atpota.tracker.entry/3lbentry0001', subjectDid: 'did:plc:them', subjectCollection: C.entry, text: 'x'.repeat(1600) })
  await S.joinChallenge({ challengeUri: 'at://did:plc:them/to.atpota.tracker.challenge/3lbchal00001', trackerUri: `at://${DID}/${C.number}/3lbtrk000001a`, substrate: 'number', joinedVia: 'bind', displayName: '長い名前'.repeat(10) })
  await sleep(500)
  const comment = [...pds.col(C.comment).values()][0]
  const part = [...pds.col(C.challengeParticipant).values()][0]
  ok(comment && [...comment.text].length === 1500 && bytes(comment.text) <= 3000, `a long reply is cut to 1500 graphemes (${comment && [...comment.text].length})`)
  ok(part && bytes(part.displayName) <= 100 && part.displayName.startsWith('長い名前'), `a long name to 100 bytes, on a character boundary (${part && bytes(part.displayName)})`)
  S.resetTrackers()
})

// ---- derive-1 --------------------------------------------------------------
await group('derive-1: useClock and useTimerConflicts select only what they read', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(400)
  globalThis.__selectors.length = 0
  S.useClock()
  S.useTimerConflicts()
  const [clockOf, conflictsOf] = globalThis.__selectors
  const before = [clockOf(), conflictsOf()]
  await S.logNumber(S.trackerByUri(`at://${DID}/${C.number}/3lbtrk000001a`), 4)
  await S.refresh()
  ok(Object.is(before[0], clockOf()) && Object.is(before[1], conflictsOf()), 'a log and a load elsewhere leave both snapshots as they were')
  S.resetTrackers()
})

// ---- mergeSpaceData under a definite no ------------------------------------
await group('a sign-in without the space grant keeps this device’s space records, marked held', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const SPACE = `at://${DID}/space/${SPACE_TYPES.personal}/self`
  const privUri = buildSpaceRecordUri(SPACE, DID, C.number, '3lbpriv00001a')
  const priv = { uri: privUri, cid: null, rkey: '3lbpriv00001a', space: SPACE, substrate: 'number', value: { $type: C.number, name: 'Pulse', inputMethod: 'value', createdAt: T0, updatedAt: T0 } }
  const entry = { uri: buildSpaceRecordUri(SPACE, DID, C.entry, '3lbprive0001a'), rkey: '3lbprive0001a', space: SPACE, value: { $type: C.entry, tracker: privUri, trackerKind: 'number', date: '2026-10-31', value: 62, createdAt: T0 } }
  localStorage.setItem(`tracker-cache-v2-${DID}`, JSON.stringify({ trackers: [priv], entriesByTracker: { [privUri]: [entry] }, folders: [], challenges: [], participations: [], known: [] }))
  const client = { agent: pds.agent, session: { did: DID }, capabilities: { spaces: false, spacesEnv: true, spaceTypes: { personal: false, group: false, hostedGroup: false } } }
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(1200)
  const st = S.getTrackerState()
  const reason = S.spaces.getSpaceState().reason
  const kept = st.trackers.find((t) => t.uri === privUri)
  ok(reason != null && kept?.held === reason, `the private tracker stays on this device, marked held (${kept?.held})`)
  ok((st.entriesByTracker[privUri] || []).length === 1 && JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`)).trackers.some((t) => t.uri === privUri), 'its entries too, and the snapshot keeps them')
  ok(!!st.loadedAt && st.trackers.some((t) => t.uri === `at://${DID}/${C.number}/3lbtrk000001a` && !t.held), 'the public load is whole and current')
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// ---- boot-1 ----------------------------------------------------------------
await group('boot-1: the snapshot paints before /oauth/session answers; nothing is read until then', async () => {
  globalThis.__metaEnv = { VITE_BACKEND_URL: 'https://bff.test' }
  const NUMBER = C.number
  const seed = () => {
    localStorage.setItem('tracker-backend-did', DID)
    localStorage.setItem(`tracker-backend-session-${DID}`, 'tok')
    localStorage.setItem(`tracker-backend-profile-${DID}`, JSON.stringify({ session: { did: DID, sub: DID, handle: 'me.test' }, capabilities: {} }))
    localStorage.setItem(`tracker-cache-v2-${DID}`, JSON.stringify({ trackers: [{ uri: `at://${DID}/${NUMBER}/3lbtrk000001a`, rkey: '3lbtrk000001a', substrate: 'number', value: { $type: NUMBER, name: 'Run', inputMethod: 'value' } }], entriesByTracker: {}, known: [] }))
  }
  let answer = 'ok'
  const proxied = []
  const bff = async (url, init = {}) => {
    const u = String(url)
    if (u.startsWith('https://bff.test/oauth/session')) {
      await sleep(500)
      if (answer === 'dead') return { ok: false, status: 401, json: async () => ({ success: false, authenticated: false, code: 'FRONTEND_SESSION_INVALID' }) }
      return { ok: true, status: 200, json: async () => ({ success: true, authenticated: true, capabilities: {}, user: { did: DID, handle: 'me.test' } }) }
    }
    if (u.startsWith('https://bff.test/oauth/proxy')) {
      proxied.push(init.headers?.['X-XRPC-Method'])
      if (init.headers?.['X-XRPC-Method'] === 'com.atproto.repo.getRecord') return { ok: false, status: 400, json: async () => ({ success: false, error: 'RecordNotFound', code: 'RecordNotFound' }) }
      return { ok: true, status: 200, json: async () => ({ success: true, data: { records: [], collections: [] } }) }
    }
    throw new TypeError('no network')
  }
  try {
    for (const which of ['ok', 'dead']) {
      freshDevice()
      network = bff
      answer = which
      proxied.length = 0
      seed()
      const A = await freshAuth()
      // As useBoot does, once signed in with an agent and a DID.
      const boot = () => {
        const a = A.useAuth()
        if (a.isAuthenticated && a.oauthClient?.agent && a.session?.did) A.store.initTrackers(a.oauthClient.agent, a.session.did, a.session.handle)
        return a
      }
      boot()
      await sleep(150)
      const early = boot()
      const st = A.store.getTrackerState()
      if (which === 'ok') {
        ok(early.isAuthenticated && st.status === 'ready' && st.trackers.length === 1, `painted before the answer (signed in ${early.isAuthenticated}, store ${st.status})`)
        ok(!proxied.length, `nothing read or written before it (${proxied.length})`)
        await sleep(800)
        boot()
        await sleep(300)
        ok(proxied.includes('com.atproto.repo.listRecords'), 'the answer lets the loads go')
      } else {
        await sleep(800)
        const after = boot()
        const refused = await A.store.logNumber({ uri: `at://${DID}/${NUMBER}/3lbtrk000001a`, substrate: 'number', value: { inputMethod: 'value' } }, 1)
        ok(!after.isAuthenticated && A.store.getTrackerState().status === 'idle' && refused.ok === false, 'a session that is over: signed out, the store emptied, writes refused')
        ok(!proxied.length, `and nothing was read or written for it (${proxied.length})`)
      }
      A.store.resetTrackers()
    }
  } finally {
    globalThis.__metaEnv = {}
  }
})

await group('copy: no em dash in anything the store said', async () => {
  ok(!copy.some((w) => /—/.test(w)), `an em dash in: ${copy.filter((w) => /—/.test(w)).join(' | ')}`)
})

console.log(`\ncheck-store: ${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

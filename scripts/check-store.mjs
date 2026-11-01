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
 *   - a write into a group not read yet waits without a read loop, whatever
 *     the read answers (a refusal this build doesn't know, a server that
 *     keeps failing); a held closed-group change isn't told to sign in again;
 *     one held for a refused read goes once a read comes back; a listing
 *     that came back whole stays ready (wait-1, wait-2, held-1, held-2,
 *     listing-1)
 *   - a cut snapshot covers a space tracker it kept no entries of, and a
 *     sweep a later launch inherits waits for a whole read of its space
 *     (trim-2, trim-3)
 *   - wave 5b: a capped read whose day comes from another field writes
 *     nothing (conn-4); a space host failing for now never drops your
 *     records, which are marked 'unreachable' (spacefail-1); a listing cut
 *     at its cap is a read in part and cuts its days, and a refusal for
 *     good still empties after three loads (spacecut-1); Delete what I
 *     wrote leaves nothing queued or shown (clear-1); a cold launch marks a
 *     closed group's records as the spaces store does (coldmark-1); a clock
 *     on a tracker not loaded yet is committed once it loads, an archived
 *     one too (clock-3); a category change never puts back a clock stopped
 *     elsewhere (clock-4); a set change left to a load thrown away still
 *     lands (space-ahead-1); an unmoved head pages no connected source
 *     (load-2); held changes worded by why (held-3); the lanes' retry
 *     waits apart (retry-2)
 *   - wave 5c: a refusal for good never empties a space that is still
 *     yours, and a group's records take its closed code (spacecut-1,
 *     closedhold-1); a space type the sign-in doesn't cover is never read,
 *     and is read once it is (uncovered-1); Delete what I wrote isn't
 *     undone by a load that read the queue before it, or by a put already
 *     on its way (clear-2); a category change in one tab doesn't undo
 *     another tab's stop still queued (clock-5)
 *   - verifier (wave 5c): a load whose merge read a group before Delete
 *     what I wrote and that applies after it lays nothing back, and a put
 *     that landed while the clear was out but whose answer was lost is
 *     deleted again (clear-3); an Undo of a stop or a discard while its
 *     delete is on its way keeps the clock (clock-6)
 *   - wave 6: a group's closed code asked of the backend and not answered
 *     is asked again on a later load, once a load (closedask-1, D2); a
 *     listing refused with an answer that names its code (SpaceDeleted,
 *     AppNotAuthorized, a refusal's own) marks the group with it, asking the
 *     backend nothing (closedcode-1, D6); a public tracker missing after a
 *     whole public read is gone, however a space read went (clock-7, D3)
 *   - wave 6b: a refusal about a record in a group calls it a private
 *     group, never a space, and one in your private space still a space
 *     (spacewords-1, E2); a private project's link refusal names its own
 *     place (spacewords-2)
 *   - wave 6e: a new tracker goes in a group host's group only when it is
 *     offered for new data, and what you keep there still takes your logs
 *     (newgroup-1, L1); the refusals call an Open Social group "a group"
 *     and your own space "your private space" (spacewords-1, L11)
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
            transaction(n, mode = 'readonly') {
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
                  // globalThis.__idbReadDelay (ms): a read answers late, with
                  // what the store held when it was asked (a readonly
                  // transaction's snapshot), so a write can land meanwhile.
                  const late = mode !== 'readwrite' && globalThis.__idbReadDelay
                  if (late) {
                    rr.result = fn(...a)
                    setTimeout(() => {
                      rr.onsuccess && rr.onsuccess()
                      done()
                    }, late)
                    return rr
                  }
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
async function bundle(entry, resolveDir, extra = {}) {
  const custom = { [path.join(ROOT, 'src/state/toastStore.js')]: TOAST_STUB, ...extra }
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
          // A stub's way to the module it wraps (`real:<absolute path>`).
          build.onResolve({ filter: /^real:/ }, (args) => ({ path: args.path.slice(5) }))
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
const STORE_CODE = await bundle("export * from './trackerStore.js'; export * as spaces from './spaceStore.js'; export * as outbox from './outbox.js'; export * as sync from './syncStore.js'", path.join(ROOT, 'src/state'))
const AUTH_CODE = await bundle("export * from './useAuth.js'; export * as store from '../state/trackerStore.js'; export * as spaces from '../state/spaceStore.js'", path.join(ROOT, 'src/hooks'))
// The same store with each space bundle passed through
// globalThis.__bundleHook(bundle) when set: what a host's answer would make
// of it (a listing cut at its cap, a refusal), whatever the fake PDS holds.
const SPACE_SERVICE = path.join(ROOT, 'src/services/spaceService.js')
const BUNDLE_HOOK = `
import * as real from 'real:${SPACE_SERVICE}'
export * from 'real:${SPACE_SERVICE}'
export async function loadSpaceBundle(...a) {
  const b = await real.loadSpaceBundle(...a)
  return globalThis.__bundleHook ? globalThis.__bundleHook(b, ...a) : b
}
`
const STORE_HOOKED = await bundle("export * from './trackerStore.js'; export * as spaces from './spaceStore.js'; export * as outbox from './outbox.js'; export * as sync from './syncStore.js'", path.join(ROOT, 'src/state'), { [SPACE_SERVICE]: BUNDLE_HOOK })
let runs = 0
const hookedStore = () => import(`data:text/javascript;base64,${Buffer.from(`${STORE_HOOKED}\n//${++runs}`).toString('base64')}`)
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
  globalThis.__bundleHook = null
  globalThis.__idbReadDelay = 0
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
// CHECK_STORE_ONLY=<regex>: run only the groups whose name matches.
const ONLY = process.env.CHECK_STORE_ONLY ? new RegExp(process.env.CHECK_STORE_ONLY) : null
async function group(name, fn) {
  if (ONLY && !ONLY.test(name)) return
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
  // What the tracker's page would read (useConnectionNote), and whether the
  // snapshot carries it (it mustn't: it's this launch's word only).
  const note = S.useConnectionNote(uri)
  S.resetTrackers()
  const snap = JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`) || '{}')
  return {
    note,
    noteSaved: 'connectionNotes' in snap,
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
  // conn-3: and says so on the tracker (useConnectionNote), for this launch only.
  ok(d.note === 'uncounted' && !d.noteSaved, `the uncounted note is on the tracker (${d.note}), and not in the snapshot (${d.noteSaved})`)
  ok(r.note === null && w.note === null, `a sync that counted leaves no note (${r.note}, ${w.note})`)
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
await group('clock-2: two tabs, offline: a clock one tab queued is never replaced by the other’s without a session (D12)', async () => {
  const A = await freshStore()
  const B = await freshStore()
  const pds = clockPds()
  A.initTrackers(pds.agent, DID, 'me')
  B.initTrackers(pds.agent, DID, 'me')
  await sleep(600)
  navigator.onLine = false
  await A.startClock(A.trackerByUri(X))
  const xStart = A.getTrackerState().runningTimer.startedAt
  await sleep(1200)
  // B never showed A's clock: its start replaces A's queued op under the one key.
  await B.startClock(B.trackerByUri(Y))
  const yStart = B.getTrackerState().runningTimer.startedAt
  await sleep(200)
  navigator.onLine = true
  await B.flush()
  await sleep(500)
  await A.flush()
  await sleep(300)
  const xs = [...pds.col(C.entry).values()].filter((e) => e.tracker === X && e.startedAt === xStart)
  ok(pds.col(C.timer).get('self')?.tracker === Y, 'the later clock is the one on the PDS')
  ok(xs.length === 1 && xs[0].endedAt === yStart, `A’s clock is committed, ending where B’s began (${xs.length} session(s))`)
  // And a stop in one tab never takes down the other tab's clock still queued.
  navigator.onLine = false
  await B.stopClock()
  await sleep(1100)
  await A.startClock(A.trackerByUri(X))
  const x2 = A.getTrackerState().runningTimer.startedAt
  await sleep(1100)
  await B.startClock(B.trackerByUri(Y))
  await sleep(1100)
  await B.cancelClock()
  navigator.onLine = true
  await B.flush()
  await sleep(500)
  await A.flush()
  await sleep(300)
  const held = pds.col(C.timer).get('self')
  const x2s = [...pds.col(C.entry).values()].filter((e) => e.tracker === X && e.startedAt === x2)
  ok(x2s.length === 1 || (held?.tracker === X && held?.startedAt === x2), `a clock A queued survives B's start and cancel, as a session or still running (${x2s.length} session(s), PDS ${held?.tracker === X ? 'runs it' : 'not it'})`)
  A.resetTrackers()
  B.resetTrackers()
})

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
    localStorage.setItem(`tracker-backend-profile-${DID}`, JSON.stringify({ session: { did: DID, sub: DID, handle: 'me.test' }, capabilities: SPACE_CAPS }))
    localStorage.setItem(`tracker-cache-v2-${DID}`, JSON.stringify({ trackers: [{ uri: `at://${DID}/${NUMBER}/3lbtrk000001a`, rkey: '3lbtrk000001a', substrate: 'number', value: { $type: NUMBER, name: 'Run', inputMethod: 'value' } }], entriesByTracker: {}, known: [] }))
  }
  // A sign-in that covers spaces, so the spaces store would probe (D3).
  const SPACE_CAPS = { spaces: true, spacesEnv: true, spaceTypes: { personal: true, group: true, hostedGroup: false } }
  let answer = 'ok'
  const proxied = []
  const bff = async (url, init = {}) => {
    const u = String(url)
    if (u.startsWith('https://bff.test/oauth/session')) {
      await sleep(500)
      if (answer === 'dead') return { ok: false, status: 401, json: async () => ({ success: false, authenticated: false, code: 'FRONTEND_SESSION_INVALID' }) }
      return { ok: true, status: 200, json: async () => ({ success: true, authenticated: true, capabilities: SPACE_CAPS, user: { did: DID, handle: 'me.test' } }) }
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
        if (a.isAuthenticated && a.oauthClient?.agent && a.session?.did) {
          A.store.initTrackers(a.oauthClient.agent, a.session.did, a.session.handle)
          A.spaces.initSpaces(a.oauthClient, a.session.did)
        }
        return a
      }
      boot()
      await sleep(150)
      const early = boot()
      const st = A.store.getTrackerState()
      if (which === 'ok') {
        ok(early.isAuthenticated && st.status === 'ready' && st.trackers.length === 1, `painted before the answer (signed in ${early.isAuthenticated}, store ${st.status})`)
        ok(!proxied.length, `nothing read or written before it, the spaces probe included (${proxied.join(', ')})`)
        await sleep(800)
        boot()
        await sleep(300)
        ok(proxied.includes('com.atproto.repo.listRecords'), 'the answer lets the loads go')
        ok(proxied.includes('com.atproto.space.listSpaces'), 'and the spaces probe')
      } else {
        await sleep(800)
        const after = boot()
        const refused = await A.store.logNumber({ uri: `at://${DID}/${NUMBER}/3lbtrk000001a`, substrate: 'number', value: { inputMethod: 'value' } }, 1)
        ok(!after.isAuthenticated && A.store.getTrackerState().status === 'idle' && refused.ok === false, 'a session that is over: signed out, the store emptied, writes refused')
        ok(!proxied.length, `and nothing was read or written for it, nor the spaces probe (${proxied.join(', ')})`)
      }
      A.store.resetTrackers()
      A.spaces.resetSpaces()
    }
  } finally {
    globalThis.__metaEnv = {}
  }
})

// ---- closed-1 (D1) ---------------------------------------------------------
// A group someone else runs, as this device's PDS holds your records in it:
// your repo there (listRecords, putRecord, deleteRecord), its listing, and
// the backend's read of it (oauthClient.readSpace), which says whether it is
// still open to you.
function spacePds(pds, listedGroups) {
  const rows = new Map()
  const col = (sp, c) => {
    const k = `${sp}|${c}`
    if (!rows.has(k)) rows.set(k, new Map())
    return rows.get(k)
  }
  const writes = []
  pds.agent.com.atproto.space = {
    listRecords: async ({ space, collection }) => ({ data: { records: [...col(space, collection)].map(([rkey, value]) => ({ collection, rkey, cid: 'c', value })) } }),
    putRecord: async ({ space, collection, rkey, record }) => {
      writes.push(['put', space, collection, rkey])
      col(space, collection).set(rkey, structuredClone(record))
      return { data: {} }
    },
    deleteRecord: async ({ space, collection, rkey }) => {
      writes.push(['del', space, collection, rkey])
      col(space, collection).delete(rkey)
      return { data: {} }
    },
    listSpaces: async ({ spaceType }) => ({ data: { spaces: spaceType === SPACE_TYPES.group ? listedGroups.map((uri) => ({ uri })) : [] } }),
  }
  return { col, writes }
}
await group('closed-1: nothing is written into a group closed to you, or one not read yet this session', async () => {
  const S = await freshStore()
  const pds = makePds()
  const GONE = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3kgone`
  const OPEN = `at://did:plc:imani/space/${SPACE_TYPES.group}/3kopen`
  const sp = spacePds(pds, [GONE, OPEN])
  const counter = (name) => ({ $type: C.number, name, inputMethod: 'counter', unit: 'laps', visibility: 'unlisted', createdAt: T0, updatedAt: T0 })
  sp.col(GONE, C.number).set('3lbgone00001a', counter('Track laps'))
  sp.col(OPEN, C.number).set('3lbopen00001a', counter('Pool laps'))
  const goneUri = buildSpaceRecordUri(GONE, DID, C.number, '3lbgone00001a')
  const openUri = buildSpaceRecordUri(OPEN, DID, C.number, '3lbopen00001a')
  // The backend's read: Rowan deleted his group; Imani's is open. Held
  // until the test lets it answer, so the first tap lands before any read.
  const answers = { [GONE]: 'deleted', [OPEN]: null }
  let release
  let gate = new Promise((r) => (release = r))
  const read = []
  const client = {
    agent: pds.agent,
    session: { did: DID },
    capabilities: { spaces: true, spacesEnv: true, spaceTypes: { personal: true, group: true, hostedGroup: false } },
    readSpace: async (space) => {
      read.push(space)
      await gate
      if (answers[space]) throw Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: answers[space], status: 200 })
      return { space, records: [], writers: [], partial: false, truncated: false, failures: [] }
    },
  }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(600)
  const gone = S.trackerByUri(goneUri)
  ok(!!gone && !gone.held, `before any read this session the tracker carries no held code (${gone?.held})`)
  ok(S.spaces.spaceWriteState?.(GONE) === 'unread' && S.spaces.writableGroups().some((g) => g.uri === GONE), 'a listed group nothing has read yet is offered, its writes waiting')
  const first = await S.stepCounter(gone, 1)
  await S.flush()
  await sleep(300)
  ok(first?.ok === true && !sp.writes.length, `a tap before the read: kept here, nothing written into the group (${JSON.stringify(sp.writes)})`)
  const queued = (await S.outbox.getOps(DID)).filter((o) => o.space === GONE)
  ok(queued.length === 1, `it waits in the outbox (${queued.length})`)
  // The read lands: Rowan deleted it.
  release()
  await sleep(500)
  await S.flush()
  await sleep(300)
  ok(!sp.writes.some((w) => w[1] === GONE), `the read says deleted: still nothing written into it (${JSON.stringify(sp.writes)})`)
  ok((await S.outbox.getOps(DID)).filter((o) => o.space === GONE).length === 1, 'the change stays in the outbox, held, not dropped')
  ok(S.spaces.isSpaceClosed?.(GONE) === 'deleted' && S.trackerByUri(goneUri)?.held === 'deleted', `the group reads closed, its tracker held (${S.spaces.isSpaceClosed?.(GONE)}, ${S.trackerByUri(goneUri)?.held})`)
  ok(!S.spaces.writableGroups().some((g) => g.uri === GONE), 'and it is no longer offered as a place for data')
  globalThis.__toasts.length = 0
  const opsBefore = JSON.stringify((await S.outbox.getOps(DID)).map((o) => [o.key, o.record?.value]))
  const second = await S.stepCounter(S.trackerByUri(goneUri), 1)
  const edit = await S.updateTracker(S.trackerByUri(goneUri), { name: 'Laps' })
  const opsAfter = JSON.stringify((await S.outbox.getOps(DID)).map((o) => [o.key, o.record?.value]))
  ok(second?.ok === false && second?.refused === 'closed' && edit?.refused === 'closed', `a new write is refused (${JSON.stringify(second)}, ${JSON.stringify(edit)})`)
  ok(opsBefore === opsAfter && S.trackerByUri(goneUri)?.value?.name === 'Track laps', 'and writes nothing, here or in the outbox')
  ok(said().length === 1 && said()[0] === 'This group was deleted. That change wasn’t saved.', `said once: ${said().join(' | ')}`)
  // The open group: its read came back, so its write goes.
  await S.stepCounter(S.trackerByUri(openUri), 1)
  await S.flush()
  await sleep(300)
  ok(sp.writes.some((w) => w[0] === 'put' && w[1] === OPEN && w[2] === C.entry), 'a group whose read came back takes the write')
  // Re-added: a read that comes back lets the held change go.
  answers[GONE] = null
  await (S.spaces.confirmSpace?.(GONE) ?? S.spaces.noteSpaceRead(GONE, null))
  await sleep(400)
  await S.flush()
  await sleep(300)
  ok(sp.writes.some((w) => w[0] === 'put' && w[1] === GONE && w[2] === C.entry), 'a read that comes back open lets the held change go')
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// ---- trim-1 (D2) -----------------------------------------------------------
await group('trim-1: a cut snapshot never lets a write build on a day it left out', async () => {
  const KEY = `tracker-cache-v2-${DID}`
  const pds = makePds()
  const rk = '3lbtrkcnt001a'
  const uri = `at://${DID}/${C.number}/${rk}`
  const tracker = { uri, cid: 'c', rkey: rk, substrate: 'number', value: { $type: C.number, name: 'Push-ups', inputMethod: 'counter', createdAt: T0, updatedAt: T0 } }
  pds.col(C.number).set(rk, tracker.value)
  const day = (n) => new Date(Date.now() - n * 86400000).toISOString().slice(0, 10)
  const old = day(400)
  const cut = day(365)
  // On the PDS: 40 push-ups that day, and a day the snapshot left out.
  pds.col(C.entry).set(await deterministicEntryRkey(uri, old), { $type: C.entry, tracker: uri, trackerKind: 'number', date: old, value: 40, visibility: 'unlisted', createdAt: `${old}T08:00:00.000Z` })
  const recent = { rkey: await deterministicEntryRkey(uri, today), value: { $type: C.entry, tracker: uri, trackerKind: 'number', date: today, value: 3, visibility: 'unlisted', createdAt: `${today}T08:00:00.000Z` } }
  localStorage.setItem(KEY, JSON.stringify({ trackers: [tracker], entriesByTracker: { [uri]: [recent] }, folders: [], challenges: [], participations: [], known: [], trimmedBefore: cut }))
  // Offline: the snapshot paints, and no load lands.
  navigator.onLine = false
  const S = await freshStore()
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(100)
  const t = S.trackerByUri(uri)
  const step = await S.stepCounter(t, 1, { date: old })
  const set = await S.logNumber(t, 5, { date: old })
  const edit = await S.editDay(t, old, 7)
  const clear = await S.clearDay(t, old)
  const todays = await S.stepCounter(t, 1)
  await sleep(100)
  const ops = await S.outbox.getOps(DID)
  ok([step, set, edit, clear].every((r) => r?.ok === false && r?.refused === 'not-loaded'), `a step, a set, an edit and a clear on a day before the cut are refused (${JSON.stringify([step, set, edit, clear])})`)
  ok(todays?.ok === true && ops.length === 1 && ops[0].record?.date === today && ops[0].record?.value === 4, `today's still goes (${JSON.stringify(ops.map((o) => [o.record?.date, o.record?.value]))})`)
  ok(said().includes('That day hasn’t loaded yet. Try again in a moment.'), `and says why (${said().join(' | ')})`)
  // A write before the load keeps the snapshot marked cut.
  await sleep(600)
  ok(JSON.parse(localStorage.getItem(KEY) || '{}').trimmedBefore === cut, 'a snapshot written before the load still says it was cut')
  // Deleted before the load: its entries before the cut are deleted once one lands.
  await S.deleteTracker(t)
  ok(JSON.parse(localStorage.getItem(`tracker-orphans-v1-${DID}`) || '[]').some((o) => o.uri === uri), 'deleting it before the load remembers to sweep its older entries')
  navigator.onLine = true
  await S.refresh()
  await sleep(300)
  await S.flush()
  await sleep(300)
  ok(![...pds.col(C.entry).values()].some((e) => e.tracker === uri), `the load deletes the entries the snapshot left out (${[...pds.col(C.entry).values()].filter((e) => e.tracker === uri).map((e) => e.date).join(', ')})`)
  ok(!localStorage.getItem(`tracker-orphans-v1-${DID}`), 'and forgets the sweep')
  S.resetTrackers()
})

// ---- proxy-1 (D4) ----------------------------------------------------------
await group('proxy-1: a call the backend never answers times out, and its write stays queued', async () => {
  globalThis.__metaEnv = { VITE_BACKEND_URL: 'https://bff.test' }
  const realSetTimeout = globalThis.setTimeout
  // The client's waits, made short for the check (anything 30 s or longer).
  globalThis.setTimeout = (fn, ms, ...a) => realSetTimeout(fn, ms >= 30000 ? 40 : ms, ...a)
  try {
    network = (url, init = {}) =>
      new Promise((resolve, reject) => {
        init.signal?.addEventListener('abort', () => reject(Object.assign(new Error('The operation was aborted.'), { name: 'AbortError' })))
      })
    const { BackendOAuthClient } = await import(`data:text/javascript;base64,${Buffer.from(`${await bundle("export * from '../oauth-client-backend.js'", path.join(ROOT, 'src'))}\n//${++runs}`).toString('base64')}`)
    const client = new BackendOAuthClient()
    client.sessionToken = 'tok'
    const err = await Promise.race([client.proxyCall('POST', 'com.atproto.repo.putRecord', {}, { repo: DID }).then(() => 'answered', (e) => e), sleep(1500).then(() => 'still waiting')])
    ok(err?.code === 'TIMEOUT' && err?.status == null, `the call gives up, as no answer (${err?.code || err}, status ${err?.status})`)
    const read = await Promise.race([client.readSpace(`at://did:plc:x/space/${SPACE_TYPES.group}/3k`, [C.folder]).then(() => 'answered', (e) => e), sleep(1500).then(() => 'still waiting')])
    ok(read?.code === 'TIMEOUT', `so does a space read (${read?.code || read})`)
    // The store's drain: a timed-out write stays queued, the lock is let go.
    const S = await freshStore()
    const pds = makePds()
    pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
    S.initTrackers(pds.agent, DID, 'me.test')
    await sleep(400)
    pds.setHooks({ putRecord: async () => Promise.reject(err) })
    await S.logNumber(S.trackerByUri(`at://${DID}/${C.number}/3lbtrk000001a`), 3)
    await S.flush()
    ok((await countQueued()) === 1, 'the write stays queued for the next try')
    let free = false
    await navigator.locks.request(`tracker-outbox-${DID}`, { ifAvailable: true }, (lock) => (free = !!lock))
    ok(free, 'and the outbox lock is free again')
    S.resetTrackers()
  } finally {
    globalThis.setTimeout = realSetTimeout
    globalThis.__metaEnv = {}
  }
})
async function countQueued() {
  const O = await import(`data:text/javascript;base64,${Buffer.from(`${await bundle("export * from './outbox.js'", path.join(ROOT, 'src/state'))}\n//${++runs}`).toString('base64')}`)
  return (await O.getOps(DID)).length
}

// ---- slices (D5) and entry trackers (D13) ----------------------------------
await group('slice-1: useLoadSettled moves only when a load settles; useAppReminders reads it, not the whole store', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(400)
  globalThis.__selectors.length = 0
  S.useLoadSettled()
  const [settledOf] = globalThis.__selectors
  const before = settledOf()
  await S.logNumber(S.trackerByUri(`at://${DID}/${C.number}/3lbtrk000001a`), 4)
  await S.refresh()
  ok(before === true && Object.is(before, settledOf()), 'a log and a load leave it as it was')
  const src = (await import('node:fs')).readFileSync(path.join(ROOT, 'src/hooks/useReminders.js'), 'utf8')
  const body = src.slice(src.indexOf('export function useAppReminders'), src.indexOf('export function useCheckinReminder'))
  ok(/useLoadSettled\(\)/.test(body) && !/useTrackers\(\)/.test(body), 'useAppReminders subscribes to the slice')
  S.resetTrackers()
})

await group('entry-1: an entry naming its tracker as a strongRef is filed under its uri, as the consumer reads it', async () => {
  const pds = makePds()
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  pds.col(C.entry).set('3lbent000001a', { $type: C.entry, tracker: { uri, cid: 'bafy' }, trackerKind: 'number', date: today, value: 2, createdAt: T0 })
  pds.col(C.entry).set('3lbent000002a', { $type: C.entry, tracker: uri, trackerKind: 'number', date: '2026-01-02', value: 1, createdAt: T0 })
  pds.col(C.entry).set('3lbent000003a', { $type: C.entry, trackerKind: 'number', date: today, value: 9, createdAt: T0 })
  const { loadEntriesByTracker } = await import('../src/services/trackerService.js')
  const by = await loadEntriesByTracker(pds.agent, DID)
  ok(!('[object Object]' in by) && (by[uri] || []).length === 2, `both are under the tracker (${Object.keys(by).join(', ')})`)
  ok((by[uri] || []).every((e) => e.value.tracker === uri), 'each names it as a string, as the lexicon has it')
  ok(Object.keys(by).length === 1, 'and one that names no tracker is left out')
})

// ---- waiting on a group's read, and the cut snapshot's edges (verifier) ----
const GROUP_CAPS = { spaces: true, spacesEnv: true, spaceTypes: { personal: true, group: true, hostedGroup: false } }
const counterIn = (sp, space, rkey, name = 'Laps') => {
  sp.col(space, C.number).set(rkey, { $type: C.number, name, inputMethod: 'counter', visibility: 'unlisted', createdAt: T0, updatedAt: T0 })
  return buildSpaceRecordUri(space, DID, C.number, rkey)
}
await group('wait-1: a read refused with a code this build doesn’t know (a newer backend): the write waits, with no read loop', async () => {
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3knew`
  const sp = spacePds(pds, [G])
  const uri = counterIn(sp, G, '3lbnew00001a')
  let reads = 0
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => (reads++, Promise.reject(Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: 'rate-limited', status: 200 }))) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(800)
  await S.stepCounter(S.trackerByUri(uri), 1)
  await S.flush()
  const at = reads
  await sleep(2000)
  ok(reads - at <= 2, `asked again later, not at once (${reads - at} reads in 2 s)`)
  ok((await S.outbox.getOps(DID)).filter((o) => o.space === G).length === 1 && !sp.writes.length, 'the change waits in the outbox, nothing written into the group')
  S.resetTrackers()
  S.spaces.resetSpaces()
})
await group('wait-2: a group read that keeps failing for now is asked again with a growing wait', async () => {
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3kdown`
  const sp = spacePds(pds, [G])
  const uri = counterIn(sp, G, '3lbdwn00001a')
  const times = []
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => (times.push(Date.now()), Promise.reject(Object.assign(new Error('Space read failed (503)'), { status: 503 }))) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(800)
  await S.stepCounter(S.trackerByUri(uri), 1)
  // The store's waits of a second or more run 50 times faster (5 s is 100 ms).
  const real = globalThis.setTimeout
  globalThis.setTimeout = (fn, ms, ...a) => real(fn, ms >= 1000 ? ms / 50 : ms, ...a)
  const at = times.length
  try {
    await S.flush()
    await new Promise((r) => real(r, 2000))
  } finally {
    globalThis.setTimeout = real
  }
  ok(times.length - at <= 8, `the wait grows (${times.length - at} reads in a scaled 100 s, not one every 5 s)`)
  ok((await S.outbox.getOps(DID)).filter((o) => o.space === G).length === 1 && !sp.writes.length, 'the change is kept, nothing written')
  S.resetTrackers()
  S.spaces.resetSpaces()
})
await group('held-1: a change held because its group is closed to you isn’t told to sign in again', async () => {
  const S = await freshStore()
  const pds = makePds()
  const GONE = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3kgone`
  const sp = spacePds(pds, [GONE])
  const uri = counterIn(sp, GONE, '3lbgone00001a', 'Track laps')
  let release
  const gate = new Promise((r) => (release = r))
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => (await gate, Promise.reject(Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: 'deleted', status: 200 }))) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(600)
  await S.stepCounter(S.trackerByUri(uri), 1)
  await S.flush()
  release()
  await sleep(500)
  await S.flush()
  await sleep(300)
  const sync = S.sync.getSync()
  const words = S.sync.heldWords(sync.held)
  ok(sync.held === 1 && sync.heldClosed === 1, `held for a closed group (${sync.held}, ${sync.heldClosed})`)
  ok(words === '1 change can’t be saved: its group isn’t open to you.', `said as such (${words})`)
  ok(S.sync.heldWords(3, 0) === '3 private changes are waiting. Sign in again to save them.' && S.sync.heldWords(3, 1) === '2 private changes are waiting. Sign in again to save them. 1 change can’t be saved: its group isn’t open to you.', 'held for the sign-in: as before; both kinds: both said')
  S.resetTrackers()
  S.spaces.resetSpaces()
})
await group('held-2: a change held because a group’s read was refused for the host goes once a later read comes back', async () => {
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3kflaky`
  const sp = spacePds(pds, [G])
  const uri = counterIn(sp, G, '3lbflk00001a')
  let answer = 'unsupported'
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => (answer ? Promise.reject(Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: answer, status: 200 })) : { records: [] }) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(800)
  await S.stepCounter(S.trackerByUri(uri), 1)
  await S.flush()
  await sleep(500)
  await S.flush()
  ok(!sp.writes.length && S.sync.getSync().held === 1, `held while its read is refused (${S.sync.getSync().held} held)`)
  answer = null
  await S.spaces.confirmSpace(G)
  await sleep(400)
  await S.flush()
  await sleep(400)
  ok(sp.writes.some((w) => w[0] === 'put' && w[1] === G) && S.sync.getSync().held === 0, `a read that comes back lets it go (${JSON.stringify(sp.writes)})`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})
await group('listing-1: your groups listed whole stay ready, though an older refresh fails after it', async () => {
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3kopen`
  spacePds(pds, [G])
  let calls = 0
  pds.agent.com.atproto.space.listSpaces = async ({ spaceType }) => {
    if (spaceType !== SPACE_TYPES.group) return { data: { spaces: [] } }
    if (++calls === 1) {
      await sleep(400)
      throw Object.assign(new Error('Upstream failure'), { status: 502 })
    }
    return { data: { spaces: [{ uri: G }] } }
  }
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => ({ records: [] }) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  const first = S.spaces.initSpaces(client, DID)
  await sleep(50)
  await S.spaces.refreshSpaces({ force: true })
  const mid = S.spaces.getSpaceState().ownListing
  await first
  ok(mid === 'ready' && S.spaces.getSpaceState().ownListing === 'ready', `ready, and it stays (${mid}, then ${S.spaces.getSpaceState().ownListing})`)
  S.spaces.resetSpaces()
})
const PERSONAL_SPACE = `at://${DID}/space/${SPACE_TYPES.personal}/self`
function personalWorld(pds) {
  const sp = spacePds(pds, [])
  pds.agent.com.atproto.space.listSpaces = async ({ spaceType }) => ({ data: { spaces: spaceType === SPACE_TYPES.personal ? [{ uri: PERSONAL_SPACE }] : [] } })
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  localStorage.setItem(`tracker-spaces-${DID}`, JSON.stringify({ v: 2, supported: true, personal: PERSONAL_SPACE, listed: { personal: [PERSONAL_SPACE], group: [], hostedGroup: [] } }))
  return { sp, client: () => ({ agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => ({ records: [] }) }) }
}
const dayAgo = (n) => new Date(Date.now() - n * 86400000).toISOString().slice(0, 10)
await group('trim-2: a space tracker the cut snapshot kept no entries of is still under the cut', async () => {
  const pds = makePds()
  const { sp, client } = personalWorld(pds)
  const uri = counterIn(sp, PERSONAL_SPACE, '3lbspc000001a', 'Sit-ups')
  const old = dayAgo(400)
  const erk = await deterministicEntryRkey(uri, old)
  sp.col(PERSONAL_SPACE, C.entry).set(erk, { $type: C.entry, tracker: uri, trackerKind: 'number', date: old, value: 40, visibility: 'unlisted', createdAt: `${old}T08:00:00.000Z` })
  const value = sp.col(PERSONAL_SPACE, C.number).get('3lbspc000001a')
  localStorage.setItem(`tracker-cache-v2-${DID}`, JSON.stringify({ trackers: [{ uri, cid: 'c', rkey: '3lbspc000001a', substrate: 'number', space: PERSONAL_SPACE, value }], entriesByTracker: {}, folders: [], challenges: [], participations: [], known: [], trimmedBefore: dayAgo(365) }))
  navigator.onLine = false
  const S = await freshStore()
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client(), DID)
  await sleep(200)
  const step = await S.stepCounter(S.trackerByUri(uri), 1, { date: old })
  ok(step?.ok === false && step?.refused === 'not-loaded', `a step on a day before the cut is refused (${JSON.stringify(step)})`)
  navigator.onLine = true
  await S.refresh()
  await sleep(400)
  await S.flush()
  await sleep(400)
  ok(sp.col(PERSONAL_SPACE, C.entry).get(erk)?.value === 40, `that day keeps its 40 (${sp.col(PERSONAL_SPACE, C.entry).get(erk)?.value})`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})
await group('trim-3: a sweep the next launch inherits waits for a whole read of its space', async () => {
  const pds = makePds()
  const { sp, client } = personalWorld(pds)
  let failEntries = false
  const list = pds.agent.com.atproto.space.listRecords
  pds.agent.com.atproto.space.listRecords = async (a) => (failEntries && a.collection === C.entry ? Promise.reject(Object.assign(new Error('Upstream failure'), { status: 502 })) : list(a))
  const uri = counterIn(sp, PERSONAL_SPACE, '3lbspc000002a', 'Sit-ups')
  const old = dayAgo(400)
  sp.col(PERSONAL_SPACE, C.entry).set(await deterministicEntryRkey(uri, old), { $type: C.entry, tracker: uri, trackerKind: 'number', date: old, value: 40, visibility: 'unlisted', createdAt: `${old}T08:00:00.000Z` })
  const recRk = await deterministicEntryRkey(uri, today)
  const recent = { $type: C.entry, tracker: uri, trackerKind: 'number', date: today, value: 3, visibility: 'unlisted', createdAt: `${today}T08:00:00.000Z` }
  sp.col(PERSONAL_SPACE, C.entry).set(recRk, recent)
  const value = sp.col(PERSONAL_SPACE, C.number).get('3lbspc000002a')
  localStorage.setItem(`tracker-cache-v2-${DID}`, JSON.stringify({ trackers: [{ uri, cid: 'c', rkey: '3lbspc000002a', substrate: 'number', space: PERSONAL_SPACE, value }], entriesByTracker: { [uri]: [{ uri: buildSpaceRecordUri(PERSONAL_SPACE, DID, C.entry, recRk), rkey: recRk, space: PERSONAL_SPACE, value: recent }] }, folders: [], challenges: [], participations: [], known: [], trimmedBefore: dayAgo(365) }))
  // Deleted offline, then the app is closed before any load.
  navigator.onLine = false
  const A = await freshStore()
  A.initTrackers(pds.agent, DID, 'me.test')
  A.spaces.initSpaces(client(), DID)
  await sleep(200)
  await A.deleteTracker(A.trackerByUri(uri))
  await sleep(700)
  A.resetTrackers()
  A.spaces.resetSpaces()
  // The next launch's first read of the space's entries fails; a later load reads them.
  navigator.onLine = true
  failEntries = true
  const B = await freshStore()
  B.initTrackers(pds.agent, DID, 'me.test')
  B.spaces.initSpaces(client(), DID)
  await sleep(1200)
  await B.flush()
  await sleep(300)
  ok(JSON.parse(localStorage.getItem(`tracker-orphans-v1-${DID}`) || '[]').some((o) => o.uri === uri), 'a load that couldn’t read the space keeps the sweep')
  failEntries = false
  await B.refresh()
  await sleep(400)
  await B.flush()
  await sleep(400)
  const left = [...sp.col(PERSONAL_SPACE, C.entry).values()].filter((e) => e.tracker === uri).map((e) => e.date)
  ok(!left.length, `the load that reads it deletes the entries the snapshot left out (${left.join(', ')})`)
  B.resetTrackers()
  B.spaces.resetSpaces()
})

// ---- wave 5b: the store's review fixes -------------------------------------

// conn-4 (F1-1): a "Day from" another field over more records than one read
// takes. The 50 oldest-written events fall on 26 October and the next 50 on
// the 25th; the 4000 the read reaches are mostly in June, with 10 on the 25th.
async function undatedWorld() {
  const S = await freshStore()
  const pds = makePds()
  const NSID = 'community.lexicon.calendar.event'
  const uri = `at://${DID}/${C.number}/3lbtrk000001a`
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Events', inputMethod: 'counter', visibility: 'unlisted', connection: { collection: NSID, metric: 'count', dateField: 'startsAt', connectedAt: '2026-10-15T12:00:00.000Z' }, createdAt: T0, updatedAt: T0 })
  const base = Date.parse('2025-01-01T00:00:00Z')
  for (let i = 0; i < 4100; i++) {
    const t = base + i * 3600000
    const startsAt = i < 50 ? '2026-10-26T18:00:00.000Z' : i < 100 || i % 400 === 0 ? '2026-10-25T18:00:00.000Z' : '2026-06-01T18:00:00.000Z'
    pds.col(NSID).set(tidAt(t, i % 1024), { name: `e${i}`, startsAt, createdAt: new Date(t).toISOString() })
  }
  for (const [date, value] of [['2026-10-25', 110], ['2026-10-26', 50]]) {
    pds.col(C.entry).set(await deterministicEntryRkey(uri, date), { $type: C.entry, tracker: uri, trackerKind: 'number', date, value, visibility: 'unlisted', auto: true, createdAt: `${date}T12:00:00.000Z` })
  }
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(2500)
  await S.flush()
  await sleep(300)
  const day = async (date) => pds.col(C.entry).get(await deterministicEntryRkey(uri, date))?.value
  return { S, pds, uri, day }
}
await group('conn-4: a capped read whose day comes from another field rewrites and deletes nothing, forward or back (F1-1)', async () => {
  {
    const { S, pds, uri, day } = await undatedWorld()
    const writes = pds.log.filter((x) => x[1] === C.entry)
    ok(writes.length === 0, `forward: no day rewritten or deleted (${JSON.stringify(writes.map((w) => [w[0], w[3]?.date, w[3]?.value]))})`)
    ok((await day('2026-10-25')) === 110 && (await day('2026-10-26')) === 50, 'both whole counts stay on the PDS')
    ok(S.useConnectionNote(uri) === 'undated', `and the tracker says nothing was counted (${S.useConnectionNote(uri)})`)
    S.resetTrackers()
  }
  {
    freshDevice()
    const { S, pds, uri, day } = await undatedWorld()
    pds.log.length = 0
    const res = await S.backfillConnectedTracker(S.trackerByUri(uri))
    await S.flush()
    await sleep(300)
    const writes = pds.log.filter((x) => x[1] === C.entry || x[1] === C.number)
    ok(res?.ok && res.uncounted && res.undated, `history: nothing counted (${JSON.stringify(res)})`)
    ok(writes.length === 0 && (await day('2026-10-25')) === 110 && (await day('2026-10-26')) === 50, `history: nothing rewritten, deleted or stamped (${JSON.stringify(writes.map((w) => [w[0], w[1], w[3]?.date]))})`)
    globalThis.__toasts.length = 0
    await S.backfillWithFeedback(S.trackerByUri(uri))
    ok(said().includes('There are too many records to read them all, so nothing was brought in.'), `and says so (${said().join(' | ')})`)
    S.resetTrackers()
  }
})

// spacefail-1 (F1-2, F2-3, I2): a host outage over more loads than the old
// limit; the records stay, held 'unreachable', and the load stays partial.
const PERSONAL_HOME = `at://${DID}/space/${SPACE_TYPES.personal}/self`
function personalHost(pds, { trackers = {}, entries = {} } = {}) {
  const sp = spacePds(pds, [])
  pds.agent.com.atproto.space.listSpaces = async ({ spaceType }) => ({ data: { spaces: spaceType === SPACE_TYPES.personal ? [{ uri: PERSONAL_HOME }] : [] } })
  for (const [rk, v] of Object.entries(trackers)) sp.col(PERSONAL_HOME, C.number).set(rk, v)
  for (const [rk, v] of Object.entries(entries)) sp.col(PERSONAL_HOME, C.entry).set(rk, v)
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  return { sp, client: { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => ({ records: [] }) } }
}
await group('spacefail-1: a space host that keeps failing for now never drops your private records (F1-2, F2-3)', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const privUri = buildSpaceRecordUri(PERSONAL_HOME, DID, C.number, '3lbpriv00001a')
  const { sp, client } = personalHost(pds, {
    trackers: { '3lbpriv00001a': { $type: C.number, name: 'Pulse', inputMethod: 'counter', visibility: 'unlisted', createdAt: T0, updatedAt: T0 } },
    entries: { '3lbprive0001a': { $type: C.entry, tracker: privUri, trackerKind: 'number', date: today, value: 62, visibility: 'unlisted', createdAt: T0 } },
  })
  let down = false
  const list = pds.agent.com.atproto.space.listRecords
  pds.agent.com.atproto.space.listRecords = async (a) => (down ? Promise.reject(Object.assign(new Error('Upstream unavailable'), { status: 502, code: 'UpstreamFailure' })) : list(a))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(1200)
  const has = () => ({ tracker: S.trackerByUri(privUri), entries: (S.getTrackerState().entriesByTracker[privUri] || []).length })
  ok(!!has().tracker && has().entries === 1 && !has().tracker.held, 'read whole first: no mark')
  const loadedAt = S.getTrackerState().loadedAt
  down = true
  for (let i = 1; i <= 4; i++) {
    await S.refresh()
    await sleep(80)
  }
  await sleep(600)
  const snap = JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`) || '{}')
  ok(!!has().tracker && has().entries === 1, `four failed reads in a row: the tracker and its entry stay (${!!has().tracker}, ${has().entries})`)
  ok(has().tracker?.held === 'unreachable', `marked as this device last had it (${has().tracker?.held})`)
  ok(S.getTrackerState().loadedAt === loadedAt, 'the loads stay partial: loadedAt doesn’t move')
  ok((snap.trackers || []).some((t) => t.uri === privUri), 'and the snapshot keeps it')
  // A write still goes: only the reads fail.
  await S.stepCounter(has().tracker, 1)
  await S.flush()
  await sleep(300)
  ok(sp.writes.some((w) => w[0] === 'put' && w[1] === PERSONAL_HOME && w[2] === C.entry), 'a tap on it still saves')
  down = false
  await S.refresh()
  await sleep(300)
  ok(!has().tracker?.held && S.getTrackerState().loadedAt > loadedAt, `a read that comes back whole takes the mark off (${has().tracker?.held}) and moves loadedAt`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// spacecut-1 (I2): a listing cut at its page cap is a read in part, and a
// refusal for good still counts as empty after three loads, as before.
await group('spacecut-1: a cut listing keeps what the store held, cuts its days, and a refusal for good keeps them too (I2, wave 5c item 6)', async () => {
  const S = await hookedStore()
  const pds = makePds()
  const rk = '3lbcut000001a'
  const uri = buildSpaceRecordUri(PERSONAL_HOME, DID, C.number, rk)
  const d1 = dayAgo(1)
  const d2 = dayAgo(2)
  const d3 = dayAgo(3)
  const e = async (date, value) => [await deterministicEntryRkey(uri, date), { $type: C.entry, tracker: uri, trackerKind: 'number', date, value, visibility: 'unlisted', createdAt: `${date}T08:00:00.000Z` }]
  const { sp, client } = personalHost(pds, {
    trackers: { [rk]: { $type: C.number, name: 'Sit-ups', inputMethod: 'counter', visibility: 'unlisted', createdAt: T0, updatedAt: T0 } },
    entries: Object.fromEntries([await e(d1, 5), await e(d2, 7)]),
  })
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(1000)
  ok((S.entriesFor(uri) || []).length === 2, 'read whole first')
  const loadedAt = S.getTrackerState().loadedAt
  // The entries' listing stops at its cap, having read d1's only.
  globalThis.__bundleHook = (b) => (b.space === PERSONAL_HOME ? { ...b, entriesByTracker: { [uri]: (b.entriesByTracker[uri] || []).filter((x) => x.value.date === d1) }, truncated: [C.entry] } : b)
  await S.refresh()
  await sleep(300)
  const days = (S.entriesFor(uri) || []).map((x) => x.value.date).sort()
  ok(days.join() === [d2, d1].sort().join(), `the entry it didn't reach is kept (${days.join(', ')})`)
  ok(S.trackerByUri(uri)?.held === 'unreachable' && S.getTrackerState().loadedAt === loadedAt, `marked, and the load partial (${S.trackerByUri(uri)?.held})`)
  const snap = JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`) || '{}')
  await sleep(500)
  const snap2 = JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`) || '{}')
  ok((snap.cutScopes || snap2.cutScopes || []).includes(PERSONAL_HOME), 'the snapshot says the space is cut')
  globalThis.__toasts.length = 0
  const blind = await S.stepCounter(S.trackerByUri(uri), 1, { date: d3 })
  ok(blind?.ok === false && blind.refused === 'not-loaded', `a step on a day the store holds nothing for is refused (${JSON.stringify(blind)})`)
  const known = await S.stepCounter(S.trackerByUri(uri), 1, { date: d2 })
  await S.flush()
  await sleep(300)
  const d2rk = (await e(d2, 0))[0]
  ok(known?.ok === true && sp.col(PERSONAL_HOME, C.entry).get(d2rk)?.value === 8, `one on a day it holds builds on it (${sp.col(PERSONAL_HOME, C.entry).get(d2rk)?.value})`)
  // Read whole again: the cut goes.
  globalThis.__bundleHook = null
  await S.refresh()
  await sleep(300)
  const after = await S.stepCounter(S.trackerByUri(uri), 1, { date: d3 })
  ok(after?.ok === true && !S.trackerByUri(uri)?.held, `a whole read lifts the cut and the mark (${JSON.stringify(after)})`)
  // A refusal for good (the space isn't there): kept while the space is
  // yours (wave 5c item 6; it used to empty on the third load), and from the
  // third load on the load no longer waits on it.
  globalThis.__bundleHook = (b) => (b.space === PERSONAL_HOME ? { ...b, trackers: [], failed: [C.number], failedWhy: { [C.number]: 'definite' } } : b)
  const seen = []
  const moved = []
  for (let i = 0; i < 4; i++) {
    const at = S.getTrackerState().loadedAt
    await sleep(5)
    await S.refresh()
    await sleep(100)
    seen.push(!!S.trackerByUri(uri))
    moved.push(S.getTrackerState().loadedAt > at)
  }
  ok(seen.join() === 'true,true,true,true', `a refusal for good never empties a space that is still yours (${seen.join()})`)
  ok(S.trackerByUri(uri)?.held === 'unreachable', `your private space is never closed: kept as this device last had it (${S.trackerByUri(uri)?.held})`)
  ok(moved.join() === 'false,false,true,true', `the load is partial for two loads, then takes the refusal as its answer (${moved.join()})`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// clear-1 (I3): Delete what I wrote leaves nothing queued or shown.
await group('clear-1: after Delete what I wrote, nothing queued for that group goes out, and its records leave the store (I3)', async () => {
  {
    // outbox.discardSpace on its own.
    const O = await import(`data:text/javascript;base64,${Buffer.from(`${await bundle("export * from './outbox.js'", path.join(ROOT, 'src/state'))}\n//${++runs}`).toString('base64')}`)
    const G = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kclr`
    const H = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kother`
    const op = (rkey, space, ts) => ({ key: O.opKey(DID, C.entry, rkey, space), id: rkey, did: DID, type: 'put', collection: C.entry, rkey, record: { v: 1 }, space, ts })
    await O.addOps([op('a', G, 100), op('b', G, 300), op('c', H, 100), op('d', null, 100)])
    const first = await O.discardSpace(DID, G, { before: 200 })
    const second = await O.discardSpace(DID, G)
    const left = (await O.getOps(DID)).map((o) => o.rkey).sort()
    ok(first === 1 && second === 1 && left.join() === 'c,d', `only that space's ops go, up to \`before\` (${first}, ${second}, left ${left.join()})`)
  }
  freshDevice()
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kclr`
  const sp = spacePds(pds, [G])
  pds.agent.com.atproto.space.clearRecords = async ({ space }) => {
    for (const k of [...sp.col(space, C.number).keys()]) sp.col(space, C.number).delete(k)
    for (const k of [...sp.col(space, C.entry).keys()]) sp.col(space, C.entry).delete(k)
    return { data: {} }
  }
  const uri = counterIn(sp, G, '3lbclr00001a', 'Laps')
  let answer = null
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => (answer ? Promise.reject(Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: answer, status: 200 })) : { records: [] }) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(900)
  await S.spaces.confirmSpace(G)
  // A tap while the group's host fails for now: queued.
  const put = pds.agent.com.atproto.space.putRecord
  pds.agent.com.atproto.space.putRecord = async () => Promise.reject(Object.assign(new Error('Unavailable'), { status: 503 }))
  await S.stepCounter(S.trackerByUri(uri), 1)
  await S.flush()
  await sleep(200)
  ok((await S.outbox.getOps(DID)).some((o) => o.space === G), 'a change into the group waits in the outbox')
  // The group closes to you, and you delete what you wrote there.
  answer = 'not-member'
  await S.spaces.confirmSpace(G)
  const cleared = await S.spaces.deleteMyData(G)
  if (!S.spaces.getSpaceState().cleared?.[G]) await S.forgetSpaceRecords(G)
  await sleep(600)
  pds.agent.com.atproto.space.putRecord = put
  answer = null
  await S.spaces.confirmSpace(G)
  await S.flush()
  await sleep(400)
  const snap = JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`) || '{}')
  ok(cleared === true && typeof S.forgetSpaceRecords === 'function', `the clear went (${cleared})`)
  ok(!(await S.outbox.getOps(DID)).some((o) => o.space === G), 'nothing queued for the group is left')
  ok(!sp.writes.some((w) => w[0] === 'put' && w[1] === G), `and nothing is put back into it once it opens again (${JSON.stringify(sp.writes)})`)
  ok(!S.trackerByUri(uri) && !(snap.trackers || []).some((t) => t.uri === uri) && !Object.keys(S.getTrackerState().entriesByTracker).some((k) => k.startsWith(G)), 'its records are gone from the store and the snapshot')
  ok(S.sync.getSync().held === 0 && S.sync.heldWords(S.sync.getSync().held) === '', 'and the sync line says nothing of it')
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// coldmark-1 (I4): a cold launch marks a closed group's records at once.
await group('coldmark-1: a cold launch keeps a closed group’s mark, drops this-session-only marks, and agrees with the spaces store (I4)', async () => {
  const pds = makePds()
  const G = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kshut`
  spacePds(pds, [G])
  const gUri = buildSpaceRecordUri(G, DID, C.number, '3lbshut0001a')
  const pUri = buildSpaceRecordUri(PERSONAL_HOME, DID, C.number, '3lbpers0001a')
  const v = (name) => ({ $type: C.number, name, inputMethod: 'counter', visibility: 'unlisted', createdAt: T0, updatedAt: T0 })
  localStorage.setItem(
    `tracker-cache-v2-${DID}`,
    JSON.stringify({ trackers: [{ uri: gUri, cid: 'c', rkey: '3lbshut0001a', substrate: 'number', space: G, value: v('Laps'), held: 'deleted' }, { uri: pUri, cid: 'c', rkey: '3lbpers0001a', substrate: 'number', space: PERSONAL_HOME, value: v('Sit-ups'), held: 'unreachable' }], entriesByTracker: {}, folders: [], challenges: [], participations: [], known: [] }),
  )
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  localStorage.setItem(`tracker-spaces-${DID}`, JSON.stringify({ v: 2, supported: true, personal: PERSONAL_HOME, listed: { personal: [PERSONAL_HOME], group: [G], hostedGroup: [] }, refusedBySpace: { [G]: 'deleted' } }))
  navigator.onLine = false
  const S = await freshStore()
  S.initTrackers(pds.agent, DID, 'me.test')
  const atPaint = { g: S.trackerByUri(gUri)?.held || null, p: S.trackerByUri(pUri)?.held || null }
  ok(atPaint.g === 'deleted' && atPaint.p === null, `painted before the spaces store: the closed mark stands, the session's own goes (${JSON.stringify(atPaint)})`)
  S.spaces.initSpaces({ agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => Promise.reject(Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: 'deleted', status: 200 })) }, DID)
  const painted = S.trackerByUri(gUri)?.held || null
  ok(painted === 'deleted' && painted === (S.spaces.isSpaceClosed(G) || null), `as the spaces store paints its cache, the mark agrees with isSpaceClosed (${painted}, ${S.spaces.isSpaceClosed(G)})`)
  await sleep(150)
  const g = S.trackerByUri(gUri)?.held || null
  ok(g === (S.spaces.spaceHeldCode(G) || null) && g === (S.spaces.isSpaceClosed(G) || null), `and stays the spaces store's word (${g}, ${S.spaces.spaceHeldCode(G)}, ${S.spaces.isSpaceClosed(G)})`)
  ok(!S.trackerByUri(pUri)?.held, 'nothing marks the space not read yet this session')
  navigator.onLine = true
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// clock-3 (F1-3): a clock on a tracker made elsewhere since this device's
// last load is committed, not lost.
const P = `at://${DID}/${C.time}/3lbtimezzzzz9`
await group('clock-3: a clock this device replaces on a tracker it hasn’t loaded yet is committed once it loads (F1-3)', async () => {
  {
    const S = await freshStore()
    const pds = clockPds()
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(500)
    // Another device makes Piano (public) and starts its clock.
    pds.col(C.time).set('3lbtimezzzzz9', { $type: C.time, name: 'Piano', inputMethod: 'clock', visibility: 'public', createdAt: ago(1900), updatedAt: ago(1900) })
    const pStart = ago(1800)
    pds.col(C.timer).set('self', { $type: C.timer, tracker: P, startedAt: pStart, createdAt: pStart })
    // This device starts Reading before its next load.
    await S.startClock(S.trackerByUri(X))
    const rStart = S.getTrackerState().runningTimer.startedAt
    await sleep(800)
    await S.flush()
    await sleep(300)
    await S.refresh()
    await sleep(700)
    await S.flush()
    await sleep(400)
    const ps = [...pds.col(C.entry).values()].filter((e) => e.tracker === P)
    ok(ps.length === 1 && ps[0].startedAt === pStart && ps[0].endedAt === rStart, `Piano's clock is committed, ending where Reading began (${ps.length})`)
    ok(ps[0]?.visibility === 'public', `on its own tracker's terms (${ps[0]?.visibility})`)
    ok(pds.col(C.timer).get('self')?.tracker === X && S.getTrackerState().runningTimer?.trackerUri === X, 'and Reading runs')
    S.resetTrackers()
  }
  {
    // An archived tracker still takes the session of a clock replaced on it.
    freshDevice()
    const S = await freshStore()
    const pds = clockPds()
    pds.col(C.time).set('3lbtimeaaaaa2', { $type: C.time, name: 'Work', inputMethod: 'clock', archivedAt: T0, createdAt: T0, updatedAt: T0 })
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(400)
    const yStart = ago(600)
    pds.col(C.timer).set('self', { $type: C.timer, tracker: Y, startedAt: yStart, createdAt: yStart })
    await S.startClock(S.trackerByUri(X))
    await sleep(900)
    await S.flush()
    await sleep(300)
    ok(sessions(pds, S, Y).length === 1, `a clock on an archived tracker is committed when replaced (${sessions(pds, S, Y).length})`)
    S.resetTrackers()
  }
  {
    // A tracker that isn't there after a whole load: nothing committed for it,
    // and the new clock still goes up.
    freshDevice()
    const S = await freshStore()
    const pds = clockPds()
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(400)
    const gStart = ago(900)
    pds.col(C.timer).set('self', { $type: C.timer, tracker: P, startedAt: gStart, createdAt: gStart })
    await S.startClock(S.trackerByUri(X))
    await sleep(900)
    await S.flush()
    await sleep(900)
    await S.flush()
    await sleep(300)
    ok(pds.col(C.timer).get('self')?.tracker === X && ![...pds.col(C.entry).values()].some((e) => e.tracker === P), 'gone everywhere: the new clock goes up, and nothing is written for the old')
    S.resetTrackers()
  }
})

// clock-4 (F1-4): a category change never puts back a clock stopped elsewhere.
await group('clock-4: changing a running clock’s category doesn’t put back a clock another device stopped (F1-4)', async () => {
  {
    const S = await freshStore()
    const pds = clockPds()
    pds.col(C.time).set('3lbtimeaaaaa1', { $type: C.time, name: 'Reading', inputMethod: 'clock', categories: [{ id: 'focus', label: 'Focus' }], createdAt: T0, updatedAt: T0 })
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(400)
    await S.startClock(S.trackerByUri(X))
    await sleep(800)
    await S.refresh()
    await sleep(300)
    const xStart = pds.col(C.timer).get('self').startedAt
    pds.col(C.entry).set('3lbsessbbbbb1', { $type: C.entry, tracker: X, trackerKind: 'time', date: today, value: 60, startedAt: xStart, endedAt: new Date().toISOString(), createdAt: new Date().toISOString() })
    pds.col(C.timer).delete('self')
    globalThis.__toasts.length = 0
    S.setClockCategory('focus')
    await sleep(800)
    await S.flush()
    await sleep(300)
    ok(!pds.col(C.timer).get('self'), `a clock another device stopped stays stopped (${JSON.stringify(pds.col(C.timer).get('self') || null)})`)
    ok(!S.getTrackerState().runningTimer, 'it shows stopped here too')
    ok(said().includes('This clock was stopped on another device.'), `and says why (${said().join(' | ')})`)
    S.resetTrackers()
  }
  {
    // Started offline here, then given a category: it still goes up.
    freshDevice()
    const S = await freshStore()
    const pds = clockPds()
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(400)
    navigator.onLine = false
    await S.startClock(S.trackerByUri(X))
    S.setClockCategory('focus')
    await sleep(300)
    navigator.onLine = true
    await S.flush()
    await sleep(400)
    ok(pds.col(C.timer).get('self')?.tracker === X && pds.col(C.timer).get('self')?.category === 'focus', 'a clock never up yet goes up with its category')
    S.resetTrackers()
  }
})

// space-ahead-1 (F1-5): a set change left to a load that is then thrown away.
await group('space-ahead-1: a group the space set gains while a load ahead is thrown away still reaches the store (F1-5)', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const GROUP = `at://did:plc:owner/space/${SPACE_TYPES.group}/3lbgroup0001a`
  const gUri = buildSpaceRecordUri(GROUP, DID, C.number, '3lbgtrk00001a')
  const { sp, client } = personalHost(pds)
  sp.col(GROUP, C.number).set('3lbgtrk00001a', { $type: C.number, name: 'Group pushups', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  let slowNext = 0
  pds.setHooks({
    listRecords: async (c) => {
      if (slowNext > 0 && c === C.entry) {
        slowNext--
        await sleep(1500)
      }
    },
  })
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(1500)
  slowNext = 1
  const l1 = S.refresh()
  await sleep(100)
  await S.load()
  S.spaces.noteSpaceWrite(GROUP)
  await l1
  await sleep(900)
  ok(S.spaces.allSpaceUris().includes(GROUP) && !!S.trackerByUri(gUri), `the newly listed group's tracker is in the store (${!!S.trackerByUri(gUri)})`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// spaces-behind-1 (final sweep S6, rule 9): after a whole load, a group the
// space set gains is merged by a load of its own; meanwhile status stays
// 'ready' with the old loadedAt, so the lists that hold space records (your
// challenges and participations) wait rather than read as whole.
await group('spaces-behind-1: a group the space set gains after a whole load makes your challenges wait until the load merging it lands (S6)', async () => {
  const { ownRecordsState } = await import('../src/utils/ownRecords.js')
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const GROUP = `at://did:plc:owner/space/${SPACE_TYPES.group}/3lbgroup0001b`
  const chUri = buildSpaceRecordUri(GROUP, DID, C.challenge, '3lbgchal0001a')
  const { sp, client } = personalHost(pds)
  sp.col(GROUP, C.challenge).set('3lbgchal0001a', { $type: C.challenge, name: 'Crew km', substrate: 'number', createdAt: T0 })
  let slowNext = 0
  let failNext = 0
  pds.setHooks({
    listRecords: async (c) => {
      if (c !== C.entry) return
      if (failNext > 0) {
        failNext--
        throw new TypeError('network')
      }
      if (slowNext > 0) {
        slowNext--
        await sleep(1500)
      }
    },
  })
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(1500)
  const state = (spaces) => ownRecordsState(S.getTrackerState(), true, { spaces })
  ok(!!S.getTrackerState().loadedAt && state(true) === 'known' && !S.getTrackerState().spacesBehind, `a whole load: known (${state(true)})`)
  // The group's first listing names it: the load that merges it is slow.
  slowNext = 1
  S.spaces.noteSpaceWrite(GROUP)
  await sleep(100)
  const mid = S.getTrackerState()
  ok(mid.status === 'ready' && !!mid.loadedAt && mid.spacesBehind === 'wait', `the merge load is out: status ready, the old loadedAt, behind (${mid.status}, ${mid.spacesBehind})`)
  ok(state(true) === 'wait', `your challenges wait meanwhile, never "No challenges yet" (${state(true)})`)
  ok(state(false) === 'known', 'your follows and blocks, never in a space, stay known')
  ok(ownRecordsState(mid, false, { spaces: true }) === 'offline', 'offline meanwhile: offline')
  await sleep(2200)
  ok(state(true) === 'known' && S.getTrackerState().spacesBehind === null, `once it lands: known (${state(true)})`)
  ok((S.getTrackerState().challenges || []).some((c) => c.uri === chUri), 'with the group’s challenge in the store')
  // A load that merges a new set and fails: no load is left on its way, so it says it didn't load.
  const GROUP2 = `at://did:plc:owner/space/${SPACE_TYPES.group}/3lbgroup0002b`
  failNext = 1
  S.spaces.noteSpaceWrite(GROUP2)
  await sleep(600)
  ok(S.getTrackerState().spacesBehind === 'failed' && state(true) === 'failed', `a merge load that failed: failed, with Try again (${S.getTrackerState().spacesBehind})`)
  await S.refresh()
  await sleep(600)
  ok(state(true) === 'known' && S.getTrackerState().spacesBehind === null, `Try again merges it: known (${state(true)})`)
  S.resetTrackers()
  ok(S.getTrackerState().spacesBehind === null, 'signed out: nothing behind')
  S.spaces.resetSpaces()
})

// spaces-behind-2 (final sweep verify, S6): the load that merges a group the
// space set gains, but can't read that group's listings just now, holds none
// of your challenges or places in it, so the lists still don't stand for the
// new set: they say they didn't load (Try again) rather than "No challenges
// yet", and a challenge you joined there never offers Join again.
await group('spaces-behind-2: a group the space set gains whose read fails for now keeps your challenges waiting, then failed, until a read of it comes back (S6)', async () => {
  const { ownRecordsState } = await import('../src/utils/ownRecords.js')
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const GROUP = `at://did:plc:owner/space/${SPACE_TYPES.group}/3lbgroup0003b`
  const chUri = buildSpaceRecordUri(GROUP, DID, C.challenge, '3lbgchal0003a')
  const { sp, client } = personalHost(pds)
  sp.col(GROUP, C.challenge).set('3lbgchal0003a', { $type: C.challenge, name: 'Crew km', substrate: 'number', createdAt: T0 })
  let down = false
  const list = pds.agent.com.atproto.space.listRecords
  pds.agent.com.atproto.space.listRecords = async (a) => (down && JSON.stringify(a).includes('3lbgroup0003b') ? Promise.reject(Object.assign(new Error('Upstream unavailable'), { status: 502, code: 'UpstreamFailure' })) : list(a))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(1500)
  const state = (spaces) => ownRecordsState(S.getTrackerState(), true, { spaces })
  ok(!!S.getTrackerState().loadedAt && state(true) === 'known', `a whole load: known (${state(true)})`)
  down = true
  S.spaces.noteSpaceWrite(GROUP)
  await sleep(1500)
  const st = S.getTrackerState()
  ok(st.status === 'ready' && !(st.challenges || []).some((c) => c.uri === chUri), 'the merge load landed without the group’s challenge')
  ok(state(true) === 'failed' && st.spacesBehind === 'failed', `so your challenges say they didn’t load, never that you have none (${state(true)}, ${st.spacesBehind})`)
  ok(state(false) === 'known', 'your follows and blocks stay known')
  down = false
  await S.refresh()
  await sleep(600)
  ok(state(true) === 'known' && S.getTrackerState().spacesBehind === null, `a read of the group that comes back: known (${state(true)})`)
  ok((S.getTrackerState().challenges || []).some((c) => c.uri === chUri), 'with its challenge in the store')
  // A group refused for good (closed to you, or not there) is an answer for
  // these lists: its own page says why, and they don't wait on it.
  const GROUP4 = `at://did:plc:owner/space/${SPACE_TYPES.group}/3lbgroup0004b`
  const list2 = pds.agent.com.atproto.space.listRecords
  pds.agent.com.atproto.space.listRecords = async (a) => (JSON.stringify(a).includes('3lbgroup0004b') ? Promise.reject(Object.assign(new Error('Space not found'), { status: 400, code: 'SpaceNotFound' })) : list2(a))
  S.spaces.noteSpaceWrite(GROUP4)
  await sleep(1500)
  ok(state(true) === 'known' && S.getTrackerState().spacesBehind === null, `a group refused for good doesn’t hold them waiting (${state(true)}, ${S.getTrackerState().spacesBehind})`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// load-2 (F1-6): an unchanged head skips the connected sources too.
await group('load-2: a resync with the head unmoved pages no connected source; one after a write does (F1-6)', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Artists', inputMethod: 'counter', visibility: 'unlisted', connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artist', connectedAt: '2026-10-01T12:00:00.000Z' }, createdAt: T0, updatedAt: T0 })
  pds.col(C.number).set('3lbtrk000002a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  for (let i = 0; i < 2500; i++) {
    const t = Date.parse('2026-01-01T00:00:00Z') + i * 3600000
    pds.col('fm.teal.alpha.feed.play').set(tidAt(t, i % 1024), { artist: `a${i % 40}`, playedTime: new Date(t).toISOString(), createdAt: new Date(t).toISOString() })
  }
  let rev = 1
  let foreign = 0
  let own = 0
  pds.setHooks({ listRecords: async (c) => (c === 'fm.teal.alpha.feed.play' ? foreign++ : own++), putRecord: async () => rev++, deleteRecord: async () => rev++ })
  pds.agent.com.atproto.repo.describeRepo = async () => ({ data: { did: DID, didDoc: { id: DID, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://pds.test' }] }, collections: [] } })
  network = async (url) => {
    if (String(url).startsWith('https://pds.test/xrpc/com.atproto.sync.getLatestCommit')) return { ok: true, json: async () => ({ cid: 'bafy', rev: `rev${rev}` }) }
    throw new TypeError('no network')
  }
  S.initTrackers(pds.agent, DID, 'me')
  await sleep(1500)
  await S.refresh()
  await sleep(800)
  await S.refresh()
  await sleep(800)
  foreign = 0
  own = 0
  await S.refresh()
  await sleep(1200)
  ok(own === 0 && foreign === 0, `a resync with nothing moved reads nothing at all (${own} reads, ${foreign} source pages)`)
  await S.logNumber(S.trackerByUri(`at://${DID}/${C.number}/3lbtrk000002a`), 4)
  await S.flush()
  await sleep(200)
  foreign = 0
  await S.refresh()
  await sleep(1200)
  ok(foreign > 0, `once the head moved, the source is read again (${foreign} pages)`)
  S.resetTrackers()
})

// held-3 (F1-7, I6): held changes worded by why they're held.
await group('held-3: held private changes say to sign in again only when a new sign-in can help (F1-7)', async () => {
  const heldOne = async (caps, putErr) => {
    freshDevice()
    const S = await freshStore()
    const pds = makePds()
    const { client } = personalHost(pds)
    client.capabilities = caps
    if (putErr) pds.agent.com.atproto.space.putRecord = async () => Promise.reject(putErr)
    S.initTrackers(pds.agent, DID, 'me.test')
    S.spaces.initSpaces(client, DID)
    await sleep(700)
    await S.outbox.addOp({ key: S.outbox.opKey(DID, C.entry, '3lbheld00001a', PERSONAL_HOME), id: 'held-1', did: DID, type: 'put', collection: C.entry, rkey: '3lbheld00001a', record: { $type: C.entry, tracker: `${PERSONAL_HOME}/${DID}/${C.number}/3lbx`, trackerKind: 'number', date: today, value: 1, createdAt: T0 }, space: PERSONAL_HOME, ts: Date.now() })
    await S.flush()
    await sleep(300)
    const sync = S.sync.getSync()
    const out = { held: sync.held, why: sync.heldWhy, words: S.sync.heldWords(sync.held, sync.heldWhy), byDefault: S.sync.heldWords(sync.held) }
    S.resetTrackers()
    S.spaces.resetSpaces()
    return out
  }
  const off = await heldOne({ spaces: false, spacesEnv: false, spaceTypes: { personal: false, group: false, hostedGroup: false } })
  ok(off.held === 1 && off.why?.['env-off'] === 1, `this app's server has spaces off: held as such (${JSON.stringify(off.why)})`)
  ok(off.words === '1 private change is waiting: this app’s server hasn’t turned private spaces on.' && off.byDefault === off.words, `and not told to sign in (${off.words})`)
  const pdsNo = await heldOne(GROUP_CAPS, Object.assign(new Error('Not supported'), { status: 404, code: 'XRPCNotSupported' }))
  ok(pdsNo.why?.pds === 1 && pdsNo.words === '1 private change is waiting: your account’s server doesn’t offer private spaces yet.', `the host doesn't serve spaces (${pdsNo.words})`)
  const scope = await heldOne(GROUP_CAPS, Object.assign(new Error('Missing required scope'), { status: 403, code: 'ScopeMissingError' }))
  ok(scope.why?.scope === 1 && scope.words === '1 private change is waiting. Sign in again to save it.', `the sign-in doesn't cover it: sign in again (${scope.words})`)
  const S_words = (await freshStore()).sync.heldWords
  ok(S_words(2, { refused: 1, closed: 1 }) === '1 private change is waiting: your account’s sign-in server doesn’t allow private spaces yet. 1 change can’t be saved: its group isn’t open to you.', 'the sign-in server: waiting, never sign in')
  ok(S_words(3, { unsupported: 2, 'not-granted': 1 }) === '1 private change is waiting. Sign in again to save it. 2 private changes are waiting: the server they’re kept on can’t take them yet.', 'each said apart')
  ok(S_words(1, { unreachable: 1 }) === '1 private change is waiting: its server isn’t answering.' && S_words(2, { 'brand-new': 2 }) === '2 private changes are waiting to be saved.', 'and a reason this build doesn’t know never says sign in')
})

// retry-2 (wave 4a's verify_data): the space lane's long wait isn't the public lane's.
await group('retry-2: a public write that fails for now is tried again on its own wait, not a space read’s grown one', async () => {
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3kslow`
  const sp = spacePds(pds, [G])
  const gUri = counterIn(sp, G, '3lbslw00001a')
  pds.col(C.number).set('3lbtrk000002a', { $type: C.number, name: 'Run', inputMethod: 'value', createdAt: T0, updatedAt: T0 })
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => Promise.reject(Object.assign(new Error('Space read failed (503)'), { status: 503 })) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(800)
  await S.stepCounter(S.trackerByUri(gUri), 1)
  const real = globalThis.setTimeout
  // The store's waits of a second or more run 50 times faster (5 s is 100 ms).
  globalThis.setTimeout = (fn, ms, ...a) => real(fn, ms >= 1000 ? ms / 50 : ms, ...a)
  try {
    // Let the space read's wait grow for a while.
    await S.flush()
    await new Promise((r) => real(r, 3500))
    // Now a public write fails once for now.
    let fails = 1
    pds.setHooks({ putRecord: async (c) => c === C.entry && fails-- > 0 && Promise.reject(Object.assign(new Error('Unavailable'), { status: 503 })) })
    await S.logNumber(S.trackerByUri(`at://${DID}/${C.number}/3lbtrk000002a`), 3)
    await new Promise((r) => real(r, 400))
    ok(pds.log.some((x) => x[0] === 'put' && x[1] === C.entry && x[3]?.tracker === `at://${DID}/${C.number}/3lbtrk000002a`), 'the public write goes on the public lane’s short wait (a scaled 5 s), not the space’s grown one')
  } finally {
    globalThis.setTimeout = real
  }
  ok(!sp.writes.length, 'the group write still waits for its read')
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// ---- wave 5c: the store's follow-ups ----------------------------------------

// closedhold-1 (item 6): your own records' listing in a group refused for
// good (the alpha's SpaceNotFound) over more loads than SPACE_FAIL_LIMIT.
const spaceNotFound = () => Object.assign(new Error('Space not found'), { status: 400, code: 'SpaceNotFound', error: 'SpaceNotFound' })
const refusedRead = (code) => Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: code, status: 200 })
await group('closedhold-1: a group that refuses your own records for good keeps them, locked with its closed code, until it leaves your list (item 6)', async () => {
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:owner/space/${SPACE_TYPES.group}/3khold`
  const listedGroups = [G]
  const sp = spacePds(pds, listedGroups)
  const uri = counterIn(sp, G, '3lbhold0001a')
  sp.col(G, C.entry).set('3lbholde001a', { $type: C.entry, tracker: uri, trackerKind: 'number', date: today, value: 4, visibility: 'unlisted', createdAt: T0 })
  let closed = false
  const list = pds.agent.com.atproto.space.listRecords
  pds.agent.com.atproto.space.listRecords = async (a) => (closed && a.space === G ? Promise.reject(spaceNotFound()) : list(a))
  let reads = 0
  const client = {
    agent: pds.agent,
    session: { did: DID },
    capabilities: GROUP_CAPS,
    readSpace: async () => {
      reads++
      if (closed) throw refusedRead('not-member')
      return { records: [] }
    },
  }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(900)
  ok(!!S.trackerByUri(uri) && !S.trackerByUri(uri).held && S.spaces.spaceWriteState(G) === 'open', 'read whole and open first')
  // The group closes to you mid-session: this session's read of it said
  // open, so only the store's own read finds out.
  closed = true
  const readsAt = reads
  const seen = []
  const moved = []
  for (let i = 0; i < 4; i++) {
    const at = S.getTrackerState().loadedAt
    await sleep(5)
    await S.refresh()
    await sleep(200)
    seen.push(!!S.trackerByUri(uri) && (S.getTrackerState().entriesByTracker[uri] || []).length === 1)
    moved.push(S.getTrackerState().loadedAt > at)
  }
  const held = S.trackerByUri(uri)?.held || null
  const snap = JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`) || '{}')
  ok(seen.join() === 'true,true,true,true', `four refusals for good: the tracker and its entry stay (${seen.join()})`)
  ok(held === 'not-member' && held === S.spaces.isSpaceClosed(G), `marked with the group's own closed code, as the spaces store says (${held}, ${S.spaces.isSpaceClosed(G)})`)
  ok(reads - readsAt === 1, `the code was asked of the group once, not every load (${reads - readsAt})`)
  ok((snap.trackers || []).some((t) => t.uri === uri && t.held === 'not-member'), 'the snapshot keeps it, marked')
  ok(moved.join() === 'false,false,true,true', `partial for two loads, then the refusal is the answer (${moved.join()})`)
  globalThis.__toasts.length = 0
  const tap = await S.stepCounter(S.trackerByUri(uri), 1)
  ok(tap?.ok === false && tap.refused === 'closed', `a write into it is refused (${JSON.stringify(tap)})`)
  // Only a group that leaves your list takes your records with it.
  listedGroups.length = 0
  await S.spaces.refreshSpaces({ force: true })
  await sleep(600)
  ok(!S.spaces.allSpaceUris().includes(G) && !S.trackerByUri(uri) && !S.getTrackerState().entriesByTracker[uri], 'once the group leaves your list, its records go')
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// uncovered-1 (item 7): a space type this sign-in doesn't cover is never read.
await group('uncovered-1: a group this sign-in doesn’t cover is never asked for your records; they stay, held, and a sign-in that covers it reads them (item 7)', async () => {
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kunc`
  const sp = spacePds(pds, [G])
  const rk = '3lbunc00001a'
  const uri = counterIn(sp, G, rk)
  const caps = { spaces: true, spacesEnv: true, spaceTypes: { personal: true, group: false, hostedGroup: false } }
  const client = { agent: pds.agent, session: { did: DID }, capabilities: caps, readSpace: async () => ({ records: [] }) }
  let asked = 0
  const list = pds.agent.com.atproto.space.listRecords
  pds.agent.com.atproto.space.listRecords = async (a) => {
    if (a.space !== G) return list(a)
    asked++
    // The host refuses a type the sign-in doesn't cover.
    if (!client.capabilities.spaceTypes.group) throw Object.assign(new Error('Missing scope'), { status: 403, error: 'ScopeMissingError' })
    return list(a)
  }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  localStorage.setItem(`tracker-spaces-${DID}`, JSON.stringify({ v: 2, supported: true, personal: null, listed: { personal: [], group: [G], hostedGroup: [] }, refusedBySpace: {} }))
  localStorage.setItem(
    `tracker-cache-v2-${DID}`,
    JSON.stringify({ trackers: [{ uri, cid: 'c', rkey: rk, substrate: 'number', space: G, value: sp.col(G, C.number).get(rk) }], entriesByTracker: {}, folders: [], challenges: [], participations: [], known: [] }),
  )
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(900)
  await S.refresh()
  await sleep(300)
  ok(asked === 0, `two loads ask the group for nothing (${asked} refused reads)`)
  ok(S.trackerByUri(uri)?.held === 'not-granted', `your tracker there stays, held for the sign-in (${S.trackerByUri(uri)?.held})`)
  ok(!!S.getTrackerState().loadedAt, 'and the load is whole: a sign-in that doesn’t cover it is an answer, as with spaces off, not a read that failed')
  // A sign-in that covers groups: the space is read at once, and the mark goes.
  client.capabilities = GROUP_CAPS
  await S.spaces.refreshSpaces()
  await sleep(700)
  ok(asked > 0 && !!S.trackerByUri(uri) && !S.trackerByUri(uri).held, `a sign-in that covers it reads it, and the mark goes (${asked} reads, ${S.trackerByUri(uri)?.held})`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// clear-2 (item 8): Delete what I wrote against a load and a put in flight.
function clearWorld({ clearGate = null, putGate = null } = {}) {
  const pds = makePds()
  const G = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kclr2`
  const sp = spacePds(pds, [G])
  const wipe = (space) => {
    for (const c of [C.number, C.entry]) for (const k of [...sp.col(space, c).keys()]) sp.col(space, c).delete(k)
  }
  const hooks = { afterClear: null }
  pds.agent.com.atproto.space.clearRecords = async ({ space }) => {
    wipe(space)
    if (clearGate) await clearGate
    hooks.afterClear?.()
    return { data: {} }
  }
  const put = pds.agent.com.atproto.space.putRecord
  pds.agent.com.atproto.space.putRecord = async (a) => {
    if (hooks.failPut) throw Object.assign(new Error('Unavailable'), { status: 503 })
    if (putGate && hooks.gatePut) await putGate
    return put(a)
  }
  const uri = counterIn(sp, G, '3lbclr00002a')
  const state = { answer: null }
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => (state.answer ? Promise.reject(refusedRead(state.answer)) : { records: [] }) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  return { pds, sp, G, uri, client, hooks, state }
}
const inSpace = (S, G) => Object.keys(S.getTrackerState().entriesByTracker).filter((k) => k.startsWith(G))
await group('clear-2: Delete what I wrote isn’t undone by a load that read the queue before it, or by a put already on its way (item 8)', async () => {
  {
    // A load reads the queue just before the clear lands, and lands after
    // it; the connection drops with the clear, so no later load fixes it.
    const S = await freshStore()
    const w = clearWorld()
    S.initTrackers(w.pds.agent, DID, 'me.test')
    S.spaces.initSpaces(w.client, DID)
    await sleep(900)
    await S.spaces.confirmSpace(w.G)
    w.hooks.failPut = true
    await S.stepCounter(S.trackerByUri(w.uri), 1)
    await S.flush()
    await sleep(200)
    w.state.answer = 'not-member'
    await S.spaces.confirmSpace(w.G)
    ok((await S.outbox.getOps(DID)).some((o) => o.space === w.G), 'a change into the group waits, held')
    w.hooks.afterClear = () => (navigator.onLine = false)
    globalThis.__idbReadDelay = 300
    const loading = S.load()
    await sleep(120)
    const cleared = await S.spaces.deleteMyData(w.G)
    await loading
    await sleep(700)
    globalThis.__idbReadDelay = 0
    const snap = JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`) || '{}')
    ok(cleared === true, 'the clear went')
    ok(!inSpace(S, w.G).length, `the load that read the queue first lays nothing back (${inSpace(S, w.G).join(', ')})`)
    ok(!Object.keys(snap.entriesByTracker || {}).some((k) => k.startsWith(w.G)), 'nor does the snapshot')
    navigator.onLine = true
    S.resetTrackers()
    S.spaces.resetSpaces()
  }
  for (const during of [false, true]) {
    // A put already on its way when you delete what you wrote: it lands
    // after the clear came back, or while the clear is still out.
    freshDevice()
    let releasePut
    const putGate = new Promise((r) => (releasePut = r))
    let releaseClear
    const clearGate = during ? new Promise((r) => (releaseClear = r)) : null
    const S = await freshStore()
    const w = clearWorld({ putGate, clearGate })
    S.initTrackers(w.pds.agent, DID, 'me.test')
    S.spaces.initSpaces(w.client, DID)
    await sleep(900)
    await S.spaces.confirmSpace(w.G)
    w.hooks.gatePut = true
    await S.stepCounter(S.trackerByUri(w.uri), 1)
    await sleep(300)
    w.state.answer = 'not-member'
    await S.spaces.confirmSpace(w.G)
    const clearing = S.spaces.deleteMyData(w.G)
    await sleep(100)
    releasePut()
    await sleep(200)
    if (during) releaseClear()
    const cleared = await clearing
    await sleep(300)
    await S.flush()
    await sleep(500)
    const left = [...w.sp.col(w.G, C.entry).keys()]
    ok(cleared === true && !left.length, `${during ? 'during' : 'after'} the clear: what the put in flight wrote is deleted again (${left.length} left)`)
    ok(!inSpace(S, w.G).length && !S.trackerByUri(w.uri), 'and the store shows nothing there')
    ok(!(await S.outbox.getOps(DID)).length, 'and nothing is left queued')
    S.resetTrackers()
    S.spaces.resetSpaces()
  }
})

// clear-3 (verifier): around Delete what I wrote, a load whose merge read
// the group before the clear and that applies after it, and a put that
// landed during the clear but whose answer was lost.
await group('clear-3: a load that read the group before the clear lays nothing back; a put whose answer was lost is undone too (verifier)', async () => {
  for (const [lead, delay] of [[5, 300], [60, 900]]) {
    // The load's space read lands at once, its queue read late, and the
    // clear in between; the connection drops with the clear.
    freshDevice()
    const S = await freshStore()
    const w = clearWorld()
    S.initTrackers(w.pds.agent, DID, 'me.test')
    S.spaces.initSpaces(w.client, DID)
    await sleep(900)
    await S.spaces.confirmSpace(w.G)
    await S.stepCounter(S.trackerByUri(w.uri), 1)
    await S.flush()
    await sleep(300)
    w.state.answer = 'not-member'
    await S.spaces.confirmSpace(w.G)
    w.hooks.afterClear = () => (navigator.onLine = false)
    globalThis.__idbReadDelay = delay
    const loading = S.load()
    await sleep(lead)
    const cleared = await S.spaces.deleteMyData(w.G)
    await loading
    await sleep(delay + 400)
    globalThis.__idbReadDelay = 0
    const snap = JSON.parse(localStorage.getItem(`tracker-cache-v2-${DID}`) || '{}')
    ok(cleared === true && !S.trackerByUri(w.uri) && !inSpace(S, w.G).length, `a load that read the group ${lead} ms before the clear lays back nothing (tracker ${!!S.trackerByUri(w.uri)}, entries ${inSpace(S, w.G).length})`)
    ok(!(snap.trackers || []).some((t) => t.uri === w.uri), 'nor does the snapshot')
    navigator.onLine = true
    S.resetTrackers()
    S.spaces.resetSpaces()
  }
  for (const [lost, during] of [[504, true], [504, false], [0, true]]) {
    // The put lands on the PDS while the clear is out (or after it came
    // back), and its answer never arrives.
    freshDevice()
    let releasePut
    const putGate = new Promise((r) => (releasePut = r))
    let releaseClear
    const clearGate = during ? new Promise((r) => (releaseClear = r)) : null
    const S = await freshStore()
    const w = clearWorld({ putGate, clearGate })
    const put = w.pds.agent.com.atproto.space.putRecord
    w.pds.agent.com.atproto.space.putRecord = async (a) => {
      if (!w.hooks.gatePut) return put(a)
      await putGate
      w.sp.col(a.space, a.collection).set(a.rkey, structuredClone(a.record))
      throw lost ? Object.assign(new Error('Gateway timeout'), { status: lost }) : new TypeError('Failed to fetch')
    }
    S.initTrackers(w.pds.agent, DID, 'me.test')
    S.spaces.initSpaces(w.client, DID)
    await sleep(900)
    await S.spaces.confirmSpace(w.G)
    w.hooks.gatePut = true
    await S.stepCounter(S.trackerByUri(w.uri), 1)
    await sleep(300)
    w.state.answer = 'not-member'
    await S.spaces.confirmSpace(w.G)
    const clearing = S.spaces.deleteMyData(w.G)
    await sleep(100)
    if (!during) await clearing
    releasePut()
    await sleep(200)
    if (during) releaseClear()
    const cleared = await clearing
    w.hooks.gatePut = false
    await sleep(300)
    await S.flush()
    await sleep(800)
    const left = [...w.sp.col(w.G, C.entry).keys()]
    ok(cleared === true && !left.length, `a put that landed ${during ? 'during' : 'after'} the clear, its answer lost (${lost || 'the network'}), is deleted again (${left.length} left)`)
    ok(!(await S.outbox.getOps(DID)).length, 'and nothing is left queued')
    S.resetTrackers()
    S.spaces.resetSpaces()
  }
})

// clock-5 (item 9): two tabs; one stops the clock, the other changes its
// category before either drains.
await group('clock-5: a category change in one tab doesn’t undo another tab’s stop still queued (item 9)', async () => {
  const A = await freshStore()
  const B = await freshStore()
  const pds = clockPds()
  A.initTrackers(pds.agent, DID, 'me')
  B.initTrackers(pds.agent, DID, 'me')
  await sleep(600)
  await A.startClock(A.trackerByUri(X))
  await sleep(1200)
  await B.refresh()
  await sleep(300)
  const xStart = A.getTrackerState().runningTimer?.startedAt
  ok(!!xStart && B.getTrackerState().runningTimer?.startedAt === xStart, 'both tabs show the clock up')
  navigator.onLine = false
  await B.stopClock()
  await sleep(200)
  globalThis.__toasts.length = 0
  A.setClockCategory('focus')
  await sleep(300)
  navigator.onLine = true
  await A.flush()
  await sleep(500)
  await B.flush()
  await sleep(400)
  const up = pds.col(C.timer).get('self') || null
  const xs = [...pds.col(C.entry).values()].filter((e) => e.tracker === X && e.startedAt === xStart)
  ok(!up, `the stop stands: the clock isn't put back up (${JSON.stringify(up)})`)
  ok(xs.length === 1, `its session is saved once (${xs.length})`)
  ok(!A.getTrackerState().runningTimer, 'the tab that changed the category shows it stopped')
  ok(said().includes('This clock was stopped in another tab.'), `and says why (${said().join(' | ')})`)
  A.resetTrackers()
  B.resetTrackers()
})

// clock-6 (verifier, F1-4): an Undo of a discard or a stop while its delete
// is still on its way puts the clock back; its own delete landing first is
// no stop from another device.
await group('clock-6: an Undo while the stop’s delete is on its way keeps the clock (verifier, F1-4)', async () => {
  for (const how of ['cancel', 'stop']) {
    freshDevice()
    const S = await freshStore()
    const pds = clockPds()
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(500)
    await S.startClock(S.trackerByUri(X))
    await sleep(800)
    const kept = { ...S.getTrackerState().runningTimer }
    let release
    const gate = new Promise((r) => (release = r))
    pds.setHooks({ deleteRecord: async (c) => (c === C.timer ? gate : undefined) })
    if (how === 'cancel') await S.cancelClock()
    else await S.stopClock()
    // The drain has sent the delete; it hasn't answered.
    await sleep(400)
    await S.restoreClock(kept)
    await sleep(50)
    release()
    pds.setHooks({})
    await sleep(400)
    await S.flush()
    await sleep(600)
    const up = pds.col(C.timer).get('self') || null
    const running = S.getTrackerState().runningTimer
    ok(!!up && up.startedAt === kept.startedAt && running?.startedAt === kept.startedAt, `${how}, then Undo: the clock is back up and runs here (${!!up}, ${!!running})`)
    ok(!said().includes('This clock was stopped on another device.'), `${how}, then Undo: nothing says another device stopped it`)
    S.resetTrackers()
  }
})

// ---- wave 6: the data round's follow-ups ------------------------------------

// closedask-1 (D2): a group whose own-records listing is refused for good
// with no code (the alpha's SpaceNotFound), where the backend's word on it
// gets no answer: the next load asks again, once a load, until it answers.
await group('closedask-1: a closed-code read that got no answer is asked again on a later load, once a load (D2)', async () => {
  const S = await freshStore()
  const pds = makePds()
  const G = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kask`
  const sp = spacePds(pds, [G])
  const uri = counterIn(sp, G, '3lbask00001a')
  let closed = false
  let answer = 'open'
  const list = pds.agent.com.atproto.space.listRecords
  pds.agent.com.atproto.space.listRecords = async (a) => (closed && a.space === G ? Promise.reject(spaceNotFound()) : list(a))
  let reads = 0
  const client = {
    agent: pds.agent,
    session: { did: DID },
    capabilities: GROUP_CAPS,
    readSpace: async () => {
      reads++
      if (answer === 'down') throw Object.assign(new Error('Space read failed (503)'), { status: 503 })
      if (answer === 'not-member') throw refusedRead('not-member')
      return { records: [] }
    },
  }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(900)
  ok(!!S.trackerByUri(uri) && S.spaces.spaceWriteState(G) === 'open', 'read whole and open first')
  // It closes; the backend that would say which code is down.
  closed = true
  answer = 'down'
  const at = reads
  for (let i = 0; i < 3; i++) {
    await S.refresh()
    await sleep(200)
  }
  const asked = reads - at
  ok(asked >= 2, `no answer is let go: a later load asks again (${asked} asks in 3 loads)`)
  ok(asked <= 3, `at most once a load, never in a loop (${asked} asks in 3 loads)`)
  ok(S.trackerByUri(uri)?.held === 'unreachable', `meanwhile its records show as last had (${S.trackerByUri(uri)?.held})`)
  await sleep(1000)
  ok(reads - at === asked, `nothing asks between loads (${reads - at - asked} more in 1 s)`)
  // The backend answers: the group's own code, and writes stop.
  answer = 'not-member'
  await S.refresh()
  await sleep(400)
  ok(S.trackerByUri(uri)?.held === 'not-member' && S.spaces.isSpaceClosed(G) === 'not-member', `once it answers, its code marks them (${S.trackerByUri(uri)?.held}, ${S.spaces.isSpaceClosed(G)})`)
  const tap = await S.stepCounter(S.trackerByUri(uri), 1)
  ok(tap?.ok === false && tap.refused === 'closed', `and a write into it is refused (${JSON.stringify(tap)})`)
  const after = reads
  await S.refresh()
  await sleep(300)
  ok(reads === after, `answered: not asked again (${reads - after})`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// closedcode-1 (D6): a listing refused with an answer that names the code
// (the alpha's SpaceDeleted, AppNotAuthorized): noted from the read itself,
// with no read through the backend to learn it.
await group('closedcode-1: a listing that names its closed code marks the group with it, asking the backend nothing (D6)', async () => {
  const S = await freshStore()
  const pds = makePds()
  const GD = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kgdel`
  const GA = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kgapp`
  const GR = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kgref`
  const sp = spacePds(pds, [GD, GA, GR])
  const del = counterIn(sp, GD, '3lbgdel0001a')
  const app = counterIn(sp, GA, '3lbgapp0001a')
  const ref = counterIn(sp, GR, '3lbgref0001a')
  let closed = false
  const alphaNo = (status, code, message) => Object.assign(new Error(message), { status, code })
  const list = pds.agent.com.atproto.space.listRecords
  pds.agent.com.atproto.space.listRecords = async (a) => {
    if (closed && a.space === GD) throw alphaNo(400, 'SpaceDeleted', 'Space has been deleted')
    if (closed && a.space === GA) throw alphaNo(403, 'AppNotAuthorized', 'This app is not authorized for the space')
    // A refusal that carries this app's own code.
    if (closed && a.space === GR) throw refusedRead('not-member')
    return list(a)
  }
  let reads = 0
  const client = { agent: pds.agent, session: { did: DID }, capabilities: GROUP_CAPS, readSpace: async () => (reads++, { records: [] }) }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(900)
  ok(!S.trackerByUri(del)?.held && !S.trackerByUri(app)?.held && S.spaces.spaceWriteState(GD) === 'open', 'read whole and open first')
  closed = true
  const at = reads
  await S.refresh()
  await sleep(400)
  ok(reads === at, `the backend isn't asked which code it was (${reads - at} reads)`)
  ok(S.trackerByUri(del)?.held === 'deleted' && S.spaces.isSpaceClosed(GD) === 'deleted', `a deleted group's records say so (${S.trackerByUri(del)?.held}, ${S.spaces.isSpaceClosed(GD)})`)
  ok(S.trackerByUri(app)?.held === 'app-refused' && S.spaces.isSpaceClosed(GA) === 'app-refused', `one that doesn't admit the app says that (${S.trackerByUri(app)?.held})`)
  ok(S.trackerByUri(ref)?.held === 'not-member' && S.spaces.isSpaceClosed(GR) === 'not-member', `a refusal's own code is taken as it is (${S.trackerByUri(ref)?.held})`)
  ok(!!S.trackerByUri(del) && !!S.trackerByUri(app), 'their records stay, locked (item 6)')
  const tap = await S.stepCounter(S.trackerByUri(del), 1)
  ok(tap?.ok === false && tap.refused === 'closed', `a write into it is refused (${JSON.stringify(tap)})`)
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// clock-7 (D3): a clock committed after a load whose public read was whole
// and whose space read wasn't: a public tracker missing then is gone, so
// nothing is written for it; the space's failure says nothing about it.
await group('clock-7: a public tracker missing after a whole public read is gone, however a space read went (D3)', async () => {
  const S = await freshStore()
  const pds = clockPds()
  const { sp, client } = personalHost(pds, {
    trackers: { '3lbclk700001a': { $type: C.number, name: 'Pulse', inputMethod: 'counter', visibility: 'unlisted', createdAt: T0, updatedAt: T0 } },
  })
  // Your private space's host fails for now, every load.
  pds.agent.com.atproto.space.listRecords = async () => Promise.reject(Object.assign(new Error('Upstream unavailable'), { status: 502, code: 'UpstreamFailure' }))
  S.initTrackers(pds.agent, DID, 'me')
  S.spaces.initSpaces(client, DID)
  await sleep(700)
  // Another device's clock on a tracker that is gone everywhere.
  const gStart = ago(900)
  pds.col(C.timer).set('self', { $type: C.timer, tracker: P, startedAt: gStart, createdAt: gStart })
  await S.startClock(S.trackerByUri(X))
  await sleep(900)
  await S.flush()
  await sleep(900)
  await S.flush()
  await sleep(300)
  const forP = [...pds.col(C.entry).values()].filter((e) => e.tracker === P)
  ok(pds.col(C.timer).get('self')?.tracker === X, 'the new clock goes up')
  ok(forP.length === 0, `nothing is written for the gone tracker from the clock's fields (${forP.length}: ${forP.map((e) => e.visibility).join(',')})`)
  ok(!sp.writes.length, 'and nothing into the space')
  S.resetTrackers()
  S.spaces.resetSpaces()
})

// clock-8 (verify:data6, D3): a public tracker is judged by the public read
// of its own collection. Another public listing failing (follows) says
// nothing of it: missing after a whole time listing, it is gone. The time
// listing failing is no answer: the session is written from the clock's
// fields, as before.
await group('clock-8: a public tracker missing after its own collection read whole is gone, whatever another public listing did (verify:data6, D3)', async () => {
  for (const failing of [C.follow, C.time]) {
    freshDevice()
    const S = await freshStore()
    const pds = clockPds()
    S.initTrackers(pds.agent, DID, 'me')
    await sleep(500)
    pds.setHooks({
      listRecords: async (c) => {
        if (c === failing) throw Object.assign(new Error('Upstream unavailable'), { status: 502 })
      },
    })
    const gStart = ago(900)
    pds.col(C.timer).set('self', { $type: C.timer, tracker: P, startedAt: gStart, createdAt: gStart })
    await S.startClock(S.trackerByUri(X))
    await sleep(900)
    await S.flush()
    await sleep(900)
    await S.flush()
    await sleep(300)
    const forP = [...pds.col(C.entry).values()].filter((e) => e.tracker === P)
    ok(pds.col(C.timer).get('self')?.tracker === X, `${failing} failing: the new clock goes up`)
    if (failing === C.follow) ok(forP.length === 0, `the follows listing failing, the time listing whole: nothing written for the gone tracker (${forP.length})`)
    else ok(forP.length === 1 && forP[0].visibility === 'unlisted' && forP[0].startedAt === gStart, `the time listing failing: the session is written from the clock's fields, unlisted (${forP.length}, ${forP[0]?.visibility})`)
    S.resetTrackers()
  }
})

// spacewords-1 (E2, wave 6e L11): a refusal about a record in a group calls
// it a group, never a space (a private group for one this app made, a group
// for an Open Social one); one in your private space says your private space,
// and one in someone else's a private space.
await group('spacewords-1: the store’s refusals call a group a group, and a space a space (E2)', async () => {
  const S = await freshStore()
  const pds = makePds()
  pds.col(C.number).set('3lbtrk000001a', { $type: C.number, name: 'Run', inputMethod: 'value', visibility: 'public', createdAt: T0, updatedAt: T0 })
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(500)
  const G = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3kwords`
  const H = `at://did:plc:club/space/${SPACE_TYPES.hostedGroup}/self`
  const groupTracker = `${G}/did:plc:rowan/${C.number}/3lbgrp00001a`
  const hostedTracker = `${H}/did:plc:rowan/${C.number}/3lbhst00001a`
  const myTracker = `${PERSONAL_HOME}/${DID}/${C.number}/3lbmine0001a`
  const toast = async (fn) => {
    globalThis.__toasts.length = 0
    await fn()
    return said().join(' | ')
  }
  const got = {
    likeGroup: await toast(() => S.likeSubject({ subjectUri: `${G}/did:plc:rowan/${C.entry}/3lbent00001a`, subjectDid: 'did:plc:rowan', subjectCollection: C.entry })),
    likeHosted: await toast(() => S.likeSubject({ subjectUri: `${H}/did:plc:rowan/${C.entry}/3lbent00002a`, subjectDid: 'did:plc:rowan', subjectCollection: C.entry })),
    likeMine: await toast(() => S.likeSubject({ subjectUri: `${PERSONAL_HOME}/${DID}/${C.entry}/3lbent00003a`, subjectDid: DID, subjectCollection: C.entry })),
    commentMine: await toast(() => S.postComment({ subjectUri: `${PERSONAL_HOME}/${DID}/${C.entry}/3lbent00003a`, subjectDid: DID, subjectCollection: C.entry, text: 'Hi' })),
    widgetGroup: await toast(() => S.createWidget(`at://${DID}/${C.dashboard}/3lbdash0001a`, { tracker: groupTracker, type: 'stat' })),
    widgetMine: await toast(() => S.createWidget(`at://${DID}/${C.dashboard}/3lbdash0001a`, { tracker: myTracker, type: 'stat' })),
    folderGroup: await toast(() => S.createFolder({ name: 'Mixed', members: [`at://${DID}/${C.number}/3lbtrk000001a`, groupTracker] })),
    folderMine: await toast(() => S.createFolder({ name: 'Mine', members: [myTracker] })),
    checkinGroup: await toast(() => S.createCheckin({ name: 'Crew', trackers: [hostedTracker] })),
    checkinMine: await toast(() => S.createCheckin({ name: 'Me', trackers: [myTracker] })),
    checkinBoth: await toast(() => S.createCheckin({ name: 'Both', trackers: [myTracker, groupTracker] })),
    likeTheirs: await toast(() => S.likeSubject({ subjectUri: `at://did:plc:rowan/space/${SPACE_TYPES.personal}/self/did:plc:rowan/${C.entry}/3lbent00004a`, subjectDid: 'did:plc:rowan', subjectCollection: C.entry })),
    folderHosted: await toast(() => S.createFolder({ name: 'Club', members: [hostedTracker] })),
    checkinGroups: await toast(() => S.createCheckin({ name: 'Groups', trackers: [groupTracker, hostedTracker] })),
  }
  // A project linking to a tracker in a group it isn't in.
  pds.col(C.project).set('3lbprj000001a', { $type: C.project, name: 'Marathon', milestones: [], visibility: 'public', createdAt: T0, updatedAt: T0 })
  await S.refresh()
  await sleep(500)
  const project = S.trackerByUri(`at://${DID}/${C.project}/3lbprj000001a`)
  got.milestoneGroup = project ? await toast(() => S.addLinkedMilestone(project, { title: 'Crew km', trackerUri: groupTracker })) : 'no project'
  // The drain's backstop: a public put naming a group record, queued before a writer refused it.
  globalThis.__toasts.length = 0
  await S.outbox.addOp({ key: S.outbox.opKey(DID, C.folder, '3lbleak0001a'), id: 'leak-1', did: DID, type: 'put', collection: C.folder, rkey: '3lbleak0001a', record: { $type: C.folder, name: 'Old', members: [groupTracker], createdAt: T0 }, ts: Date.now() })
  await S.flush()
  await sleep(300)
  got.drained = said().join(' | ')
  // wave 6e L11: an Open Social group, whose admins decide who reads it, is
  // "a group"; your own space "your private space" (spec §7).
  const words = {
    likeGroup: 'Likes aren’t available in a private group yet.',
    likeHosted: 'Likes aren’t available in a group yet.',
    likeMine: 'Likes aren’t available in your private space yet.',
    commentMine: 'Replies aren’t available in your private space yet.',
    widgetGroup: 'Trackers in a private group can’t be added to a dashboard yet.',
    widgetMine: 'Trackers in your private space can’t be added to a dashboard yet.',
    folderGroup: 'A tracker in a private group can only be in a folder in the same group.',
    folderMine: 'A tracker in your private space can only be in a folder in the same space.',
    checkinGroup: 'Trackers in a group can’t be in a check-in.',
    checkinMine: 'Trackers in your private space can’t be in a check-in.',
    checkinBoth: 'Trackers in your private space or a private group can’t be in a check-in.',
    milestoneGroup: 'A project can only link to a private tracker kept in the same group.',
    drained: 'A change that would have made something in a private group public wasn’t saved.',
    likeTheirs: 'Likes aren’t available in a private space yet.',
    folderHosted: 'A tracker in a group can only be in a folder in the same group.',
    checkinGroups: 'Trackers in a group can’t be in a check-in.',
  }
  for (const [k, w] of Object.entries(words)) ok(got[k] === w, `${k}: “${w}” (said “${got[k]}”)`)
  ok(!pds.col(C.folder).has('3lbleak0001a'), 'the leaking put never went up')
  S.resetTrackers()
})

// spacewords-2 (verify:fe-data6b, E2): a private project's link refusal names
// the project's own place ("the same group" for a project in a group), never
// a group called a space because the tracker it pointed at was in a space.
await group('spacewords-2: a project in a group refusing a link says the same group, never the same space (E2)', async () => {
  const S = await freshStore()
  const pds = makePds()
  S.initTrackers(pds.agent, DID, 'me.test')
  await sleep(500)
  const G = `at://did:plc:rowan/space/${SPACE_TYPES.group}/3kwords2`
  const project = (home, rkey) => ({ uri: `${home}/${DID}/${C.project}/${rkey}`, space: home, value: { $type: C.project, name: 'Plan', milestones: [], createdAt: T0, updatedAt: T0 } })
  const inGroup = project(G, '3lbgprj0001a')
  const inMine = project(PERSONAL_HOME, '3lbpprj0001a')
  const myTracker = `${PERSONAL_HOME}/${DID}/${C.number}/3lbmine0002a`
  const groupTracker = `${G}/did:plc:rowan/${C.number}/3lbgrp00002a`
  const toast = async (fn) => {
    globalThis.__toasts.length = 0
    await fn()
    return said().join(' | ')
  }
  const got = {
    groupToMine: await toast(() => S.addLinkedMilestone(inGroup, { title: 'Mine', trackerUri: myTracker })),
    groupRelink: await toast(() => S.relinkMilestone(inGroup, 'm1', myTracker)),
    mineToGroup: await toast(() => S.addLinkedMilestone(inMine, { title: 'Crew', trackerUri: groupTracker })),
  }
  const words = {
    groupToMine: 'A project can only link to a private tracker kept in the same group.',
    groupRelink: 'A project can only link to a private tracker kept in the same group.',
    mineToGroup: 'A project can only link to a private tracker kept in the same space.',
  }
  for (const [k, w] of Object.entries(words)) ok(got[k] === w, `${k}: “${w}” (said “${got[k]}”)`)
  S.resetTrackers()
})

// newgroup-1 (wave 6e L1): a new tracker (New tracker's, a copy, a
// challenge's clone) goes in a group on a group host only when
// spaceStore#writableGroups offers it. One its admins opened to anyone, one
// that hasn't added this app, or one whose row isn't known yet is refused
// with a toast, resolving null and queueing nothing; a tracker you already
// keep there still takes your logs (a member may write, E9).
await group('newgroup-1: a new tracker goes only in a group host’s group offered for new data (wave 6e L1)', async () => {
  const S = await freshStore()
  const pds = makePds()
  const hosted = (d) => `at://${d}/space/${SPACE_TYPES.hostedGroup}/self`
  const PRIV = hosted('did:plc:grpa')
  const OPEN = hosted('did:plc:grpc')
  const NOTADDED = hosted('did:plc:grpb')
  const UNKNOWN = hosted('did:plc:grpz')
  const OWN = `at://${DID}/space/${SPACE_TYPES.group}/3kmine`
  const rows = new Map()
  const col = (sp, c) => {
    const k = `${sp}|${c}`
    if (!rows.has(k)) rows.set(k, new Map())
    return rows.get(k)
  }
  const writes = []
  pds.agent.com.atproto.space = {
    listRecords: async ({ space, collection }) => ({ data: { records: [...col(space, collection)].map(([rkey, value]) => ({ collection, rkey, cid: 'c', value })) } }),
    putRecord: async ({ space, collection, rkey, record }) => {
      writes.push(['put', space, collection, rkey])
      col(space, collection).set(rkey, structuredClone(record))
      return { data: {} }
    },
    deleteRecord: async ({ space, collection, rkey }) => {
      col(space, collection).delete(rkey)
      return { data: {} }
    },
    listSpaces: async ({ spaceType }) => ({ data: { spaces: (spaceType === SPACE_TYPES.hostedGroup ? [PRIV, OPEN, NOTADDED] : spaceType === SPACE_TYPES.group ? [OWN] : []).map((uri) => ({ uri })) } }),
  }
  // The group host: grpa has added the app and keeps it private, grpc's
  // admins opened it to anyone, grpb hasn't added it; grpz it doesn't know.
  const view = (d, { added = true, readableBy = ['member'] } = {}) => ({
    group: { did: d, handle: `${d.slice(8)}.opensocial.fyi`, displayName: d.slice(8), viewer: { member: true, roles: ['member'], actions: [] } },
    members: [{ actor: { did: DID, handle: 'me.test' }, roles: ['member'] }],
    spaces: added ? [{ uri: hosted(d), type: SPACE_TYPES.hostedGroup, readableBy }] : [],
  })
  const groupHost = async (method, params) => {
    if (method === 'getActorGroups') return { groups: [], truncated: false }
    if (method === 'getGroup' && params.group === 'did:plc:grpa') return view(params.group)
    if (method === 'getGroup' && params.group === 'did:plc:grpc') return view(params.group, { readableBy: ['public'] })
    if (method === 'getGroup' && params.group === 'did:plc:grpb') return view(params.group, { added: false })
    throw Object.assign(new Error('Group host refused'), { code: 'GroupRefused', refused: 'unknown-host', status: 200 })
  }
  const counter = (name) => ({ $type: C.number, name, inputMethod: 'counter', unit: 'laps', visibility: 'unlisted', createdAt: T0, updatedAt: T0 })
  col(OPEN, C.number).set('3lbopen00001a', counter('Pool laps'))
  const openUri = buildSpaceRecordUri(OPEN, DID, C.number, '3lbopen00001a')
  const client = {
    agent: pds.agent,
    session: { did: DID },
    capabilities: { spaces: true, spacesEnv: true, groups: true, spaceTypes: { personal: true, group: true, hostedGroup: true } },
    readSpace: async (space) => ({ space, records: [], writers: [], partial: false, truncated: false, failures: [] }),
    groupHost,
  }
  localStorage.setItem(`tracker-spaces-support-${DID}`, JSON.stringify({ v: true }))
  S.initTrackers(pds.agent, DID, 'me.test')
  S.spaces.initSpaces(client, DID)
  await sleep(1200)
  const offered = S.spaces.writableGroups().map((g) => g.uri)
  ok(offered.includes(PRIV) && !offered.includes(OPEN) && !offered.includes(NOTADDED) && !offered.includes(UNKNOWN), `writableGroups offers the private one only (${offered.join(', ')})`)
  const row = S.spaces.groupRowFor(OPEN)
  ok(row?.open === true && S.spaces.groupRowFor(NOTADDED)?.known === true && S.spaces.groupRowFor(NOTADDED)?.added === false && !S.spaces.groupRowFor(UNKNOWN), 'the rows as the host said')
  const opsIn = async (space) => (await S.outbox.getOps(DID)).filter((o) => o.space === space && o.collection === C.number)
  const tries = async (fn) => {
    globalThis.__toasts.length = 0
    const out = await fn()
    return { out, words: said().join(' | ') }
  }
  const fields = { name: 'Laps', inputMethod: 'counter', unit: 'laps' }
  const open = await tries(() => S.createTracker('number', fields, { space: OPEN }))
  const notAdded = await tries(() => S.createTracker('number', fields, { space: NOTADDED }))
  const unknown = await tries(() => S.createTracker('number', fields, { space: UNKNOWN }))
  ok(open.out === null && open.words === 'This group is open to anyone, so a new tracker can’t go in it.', `a group opened to anyone: refused (${open.out?.uri || null}; “${open.words}”)`)
  ok(notAdded.out === null && notAdded.words === 'This group hasn’t added [App name] yet, so a new tracker can’t go in it.', `one that hasn't added the app: refused (“${notAdded.words}”)`)
  ok(unknown.out === null && unknown.words === 'This group hasn’t loaded, so a new tracker can’t go in it.', `one whose row isn't known: refused (“${unknown.words}”)`)
  const copied = await tries(() => S.copyTracker('number', S.trackerByUri(openUri)?.value || counter('Pool laps'), null, { space: OPEN }))
  ok(copied.out === null && copied.words === open.words, `Duplicate makes no copy there (“${copied.words}”)`)
  const challenge = { uri: `${OPEN}/did:plc:owner/${C.challenge}/3lbch000001a`, space: OPEN, value: { $type: C.challenge, name: 'Lap club', substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 100 }, template: { inputMethod: 'counter', unit: 'laps' } } }
  const clone = await tries(() => S.joinChallengeByClone(challenge, 'Me'))
  ok(clone.out === null && clone.words === open.words, `nor a challenge's clone (“${clone.words}”)`)
  ok(!S.getTrackerState().trackers.some((t) => [OPEN, NOTADDED, UNKNOWN].includes(t.space) && t.uri !== openUri), 'nothing new shown in them')
  ok((await opsIn(OPEN)).length === 0 && (await opsIn(NOTADDED)).length === 0 && (await opsIn(UNKNOWN)).length === 0, 'and nothing queued for them')
  ok(!(await S.outbox.getOps(DID)).some((o) => o.collection === C.challengeParticipant), 'nor a participant record for the clone')
  // What you keep there stays writable (E9).
  const kept = S.trackerByUri(openUri)
  const tap = kept ? await S.stepCounter(kept, 1) : null
  ok(tap?.ok === true && (await S.outbox.getOps(DID)).some((o) => o.space === OPEN && o.collection === C.entry), `a tracker you keep in a group opened to anyone still takes your logs (${JSON.stringify(tap)})`)
  // The places New tracker offers still take one.
  const inPriv = await tries(() => S.createTracker('number', fields, { space: PRIV }))
  const inOwn = await tries(() => S.createTracker('number', fields, { space: OWN }))
  const pub = await tries(() => S.createTracker('number', fields))
  ok(inPriv.out?.space === PRIV && !inPriv.words && (await opsIn(PRIV)).length === 1, `an offered group host's group takes it (${inPriv.out?.uri}; “${inPriv.words}”)`)
  ok(inOwn.out?.space === OWN && !inOwn.words, 'a group this app made, as before')
  ok(!!pub.out && !pub.out.space && !pub.words, 'and the public repo')
  S.resetTrackers()
  S.spaces.resetSpaces()
})

await group('copy: no em dash in anything the store said', async () => {
  ok(!copy.some((w) => /—/.test(w)), `an em dash in: ${copy.filter((w) => /—/.test(w)).join(' | ')}`)
})

console.log(`\ncheck-store: ${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

#!/usr/bin/env node
/**
 * check-sync — the store and its outbox end to end, against a fake host that
 * applies what it is sent, a fake IndexedDB that can refuse to store or read,
 * several pages in turn on one device, and a clock the cases move:
 *
 *   connections   a read cut short at 40 pages deletes nothing and leaves the
 *                 day it stopped in alone; a distinct count doesn't grow as
 *                 old records leave the read; an import landing after
 *                 Disconnect, or after another source was connected; an
 *                 archived tracker; one suggested from another app in first
 *                 run starting with its last 30 days, or everything (D-45),
 *                 and what the account's other apps hold read a few pages
 *                 deep; one read for every tracker on a source, and none of a
 *                 long one in which nothing has changed, told by the repo's
 *                 tree, with everything that makes it be read again
 *                 Followers (D-69): records that name the account, counted
 *                 from the public index of links, apart from the account's
 *                 own follows; who unfollows comes off; an index that is down,
 *                 or has lost everything, takes nothing away; no more pages
 *                 asked for than the days wanted take
 *   the outbox    a write the browser won't store goes on in memory, is sent,
 *                 and holds an app update's reload; a long queue is read a
 *                 few times, not once an op; what the host couldn't take is
 *                 tried again by itself, less and less often, only on screen,
 *                 online and signed in; one sent while a load
 *                 is out stays on screen; a stamp is later than every one
 *                 waiting, whatever the clock says
 *   numbers       one a record can't hold (a fraction, one past the safe
 *                 integers, NaN) is refused before the screen shows it and
 *                 never queued, a row's two records together; a source whose
 *                 day adds up to one is not read over and over. The fake host
 *                 refuses them as a PDS does, in every case here
 *   nothing new   a load that brings what is held changes no slice, whatever
 *                 is in them; a part changed elsewhere, or an edit the host
 *                 refused (whose row has the host's cid), is taken
 *   your host     the repo read straight from it, the backend taking over when
 *                 it says anything odd; a load after the launch's asks whether
 *                 the session stands, and applies nothing when it doesn't;
 *                 a launch drawn before its session check was answered reads
 *                 and sends nothing until it is
 *   spaces        a space whose entries won't read keeps the ones held; a
 *                 launch reads the account once, its spaces with it, and a
 *                 set of spaces that changes after that is read too; each
 *                 space comes in one listing
 *   the copy      (state/deviceCopy.js) wherever the browser ends the page,
 *                 the next one paints what was last seen, the queue laid over
 *                 it in one go; a log writes its own row; nothing of it is
 *                 left after a sign-out; the old value is moved once; no room,
 *                 no database or one that never answers; two tabs. And after
 *                 every case it is what the store holds
 *   the clock     a tracker that didn't read is not one that is gone; a start
 *                 or a stop sent late meets another device's clock
 *   clearing      a number's day takes every record of it, whichever app wrote
 *                 it, and an Undo puts each back; taking back this app's own
 *                 leaves another's
 *   posting       a post with no connection waits out its day and goes once;
 *                 a refusal says so; a goal reading a private column is met
 *                 in silence; an unreadable ledger is an empty one
 *
 *   node scripts/check-sync.mjs [name…]     → exits 0, prints a line per check
 *
 * CHECK_SYNC_SRC names another copy of `src/state` to bundle in its place
 * (each case fails against a store with its fix taken out).
 *
 * The cases mostly wait on timers, and each is its own world, so a whole run
 * shares them out between PARTS processes.
 */
process.env.TZ = 'Europe/London'

import { spawn } from 'node:child_process'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { sameData } from '../src/utils/keepHeld.js'

const PARTS = 4
const part = process.env.CHECK_SYNC_PART
if (!part && process.argv.length < 3) {
  const runs = Array.from({ length: PARTS }, (_, n) => new Promise((done) => {
    let out = ''
    const child = spawn(process.execPath, [fileURLToPath(import.meta.url)], { env: { ...process.env, CHECK_SYNC_PART: String(n) } })
    child.stdout.on('data', (d) => (out += d))
    child.stderr.on('data', (d) => (out += d))
    child.on('close', (code) => {
      const [, passed = 0, failed = 0] = out.match(/^(\d+) passed, (\d+) failed$/m) || []
      console.log(out.replace(/\n\d+ passed, \d+ failed\n$/, '').trimEnd())
      done({ code, passed: Number(passed), failed: Number(failed) })
    })
  }))
  const all = await Promise.all(runs)
  const sum = (k) => all.reduce((n, r) => n + r[k], 0)
  console.log(`\n${sum('passed')} passed, ${sum('failed')} failed`)
  process.exit(all.some((r) => r.code) ? 1 : 0)
}

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const STATE = path.resolve(process.env.CHECK_SYNC_SRC || path.join(ROOT, 'src/state'))
const { TRACKER_COLLECTIONS: TC } = await import('../src/services/trackerService.js')
const { reachedDay } = await import('../src/utils/connection.js')
const { deterministicEntryRkey, tidFrom } = await import('../src/utils/tid.js')
const { LINK_INDEX_URL } = await import('../src/constants/links.js')
const { ownRepoReader } = await import('../src/services/ownRepo.js')
const { repoTree } = await import('./repo-tree.mjs')

let esbuild
try {
  esbuild = await import('esbuild')
} catch {
  console.log('check-sync: esbuild is not installed, skipped')
  process.exit(0)
}

// ---- the clock --------------------------------------------------------------
// `Date` runs `shift` ms off the real one, so a case can pass a day or set the
// device's clock back while the store's own timers keep their pace.
const RealDate = Date
let shift = 0
class ShiftedDate extends RealDate {
  constructor(...args) {
    if (args.length) super(...args)
    else super(RealDate.now() + shift)
  }
  static now() {
    return RealDate.now() + shift
  }
}
globalThis.Date = ShiftedDate
const at = (iso) => {
  shift = RealDate.parse(iso) - RealDate.now()
}
const pass = (ms) => {
  shift += ms
}
const MIN = 60 * 1000
const HOUR = 60 * MIN
const DAY = 24 * HOUR
const day = (n, from = '2026-10-18') => {
  const [y, m, d] = from.split('-').map(Number)
  const x = new RealDate(y, m - 1, d + n)
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`
}

// ---- a browser's storage ----------------------------------------------------
// One object store by `key` in each database; each transaction runs whole, in
// turn, and its writes are kept only if none of them fails.
globalThis.IDBKeyRange = { bound: (from, to) => ({ has: (k) => k >= from && k <= to }) }
const COPY = 'tracker-snapshot-v1'
class FakeIndexedDB {
  constructor() {
    this.rows = new Map() // the outbox
    this.copy = new Map() // the copy of the account (deviceCopy.js)
    this.made = new Set()
    this.read = 0 // how many of the outbox's rows were handed out
    this.saves = [] // the keys each transaction on the copy wrote or deleted
    this.full = false // a put fails (QuotaExceededError)
    this.shut = false // no transaction opens
    this.missing = false // the database won't open
    this.done = null // (name, keys written) => {}: a transaction has been kept, and nobody told yet
    this.bad = {} // the same three, and `mute` (never an answer), for the copy alone
    this.cut = 0 // so many writes to the copy are aborted, as by a browser putting the page to sleep
  }
  is(how, name) {
    return !!this[how] || (name === COPY && !!this.bad[how])
  }
  /** As one page has it: nothing it asks for happens once that page is gone. */
  for(page) {
    return { open: (name) => this.open(name, page) }
  }
  open(name, page = {}) {
    const req = {}
    setTimeout(() => {
      if (page.dead) return
      if (this.is('missing', name)) {
        req.error = new Error('can’t open')
        return req.onerror?.()
      }
      req.result = this.db(name, page)
      if (!this.made.has(name)) {
        this.made.add(name)
        req.onupgradeneeded?.()
      }
      req.onsuccess?.()
    })
    return req
  }
  db(name, page) {
    const at = name === COPY ? 'copy' : 'rows'
    return {
      objectStoreNames: { contains: () => false },
      createObjectStore: () => {},
      transaction: () => {
        if (this.is('shut', name)) throw Object.assign(new Error('The connection was lost'), { name: 'InvalidStateError' })
        const tx = { error: null }
        const work = []
        const queue = (fn) => {
          const req = {}
          work.push(() => {
            req.result = fn()
            req.onsuccess?.()
          })
          return req
        }
        const next = new Map()
        const wrote = []
        const keys = (k) => (k?.has ? [...next.keys()].filter((x) => k.has(x)) : [k])
        tx.objectStore = () => ({
          put: (v) =>
            queue(() => {
              if (this.is('full', name)) throw Object.assign(new Error('full'), { name: 'QuotaExceededError' })
              wrote.push(v.key)
              next.set(v.key, structuredClone(v))
            }),
          delete: (k) => queue(() => keys(k).forEach((x) => next.delete(x) && wrote.push(x))),
          get: (k) => queue(() => structuredClone(next.get(k))),
          getAll: (range) =>
            queue(() => {
              const all = (range ? keys(range) : [...next.keys()]).sort().map((k) => structuredClone(next.get(k)))
              if (at === 'rows') this.read += all.length
              return all
            }),
          count: (range) => queue(() => keys(range).length),
        })
        if (!this.is('mute', name))
          setTimeout(() => {
            if (page.dead) return
            next.clear()
            for (const [k, v] of this[at]) next.set(k, v)
            try {
              for (let i = 0; i < work.length; i++) work[i]()
              if (at === 'copy' && wrote.length && this.cut && this.cut--) throw Object.assign(new Error('aborted'), { name: 'AbortError' })
            } catch (e) {
              tx.error = e
              tx.onerror?.()
              return
            }
            this[at] = next
            if (at === 'copy' && wrote.length) this.saves.push(wrote)
            this.done?.(name, wrote)
            if (!page.dead) tx.oncomplete?.()
          })
        return tx
      },
    }
  }
}

// ---- a host -----------------------------------------------------------------
const xrpc = (status, message, code) => Object.assign(new Error(message), { status, code })
const lost = () => Object.assign(new TypeError('Failed to fetch'), {})
// The hosts whose address is known (`Host#home`), by that address.
const HOMES = new Map()
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
// The public index of links: what it answers, while a case has one.
let INDEX = null
globalThis.fetch = async (url) => (String(url).startsWith(`${LINK_INDEX_URL}/`) && INDEX && (await INDEX(new URL(url)))) || (await HOMES.get(String(url).split('/xrpc/')[0])?.answer(new URL(url))) || { ok: false, status: 404, headers: { get: () => null } }
const page = (all, limit, cursor) => {
  const from = Number(cursor) || 0
  const to = from + (limit || 50)
  return { data: { records: all.slice(from, to), cursor: to < all.length ? String(to) : undefined } }
}
const oddNumber = (v) => {
  if (typeof v === 'number') return Number.isSafeInteger(v) ? null : { value: v }
  for (const x of v && typeof v === 'object' ? Object.values(v) : []) {
    const odd = oddNumber(x)
    if (odd) return odd
  }
  return null
}
class Host {
  constructor(did) {
    this.did = did
    this.repo = new Map() // `${collection}/${rkey}` -> value
    this.cids = new Map() // the same -> its version's cid
    this.version = 0
    this.rev = 0 // the repo's revision: every write moves it, a space's doesn't
    this.spaces = new Map() // `${space}|${collection}/${rkey}` -> value
    this.writes = [] // [kind, collection, rkey, record?]
    this.before = null // async (kind, collection, rkey, record) => {}: may throw, nothing applied
    this.after = null // the same once it is applied: throws an answer lost
    this.together = [] // the requests of several writes: [kind, how many]
    this.taken = 0 // the writes those made
    this.limit = null // what it says of its limit beside one of those
    this.reads = null // async (collection) => {}: may throw
    this.lists = null // (row) => false: one a listing of a whole space leaves out
    this.listed = null // async (collection) => {}: once the listing is made up, before it is answered
    this.home = null // its address, once the session says it: reads then come straight here
    this.odd = null // (method, query) => a Response in place of the host's own answer to one of those, or null
    this.asked = [] // the public reads: 'straight listRecords number', 'proxied getRecord profile'…
    this.stands = null // async () => false: the session was refused. Asked beside a load's reads
    this.collections = undefined // what describeRepo lists: an array, none (undefined), or null for a repo that won't list
  }
  put(collection, rkey, value) {
    this.repo.set(`${collection}/${rkey}`, structuredClone(value))
    this.cids.set(`${collection}/${rkey}`, `c${++this.version}`)
    this.rev++
  }
  /** Taken out by another app. */
  remove(collection, rkey) {
    this.repo.delete(`${collection}/${rkey}`)
    this.rev++
  }
  get(collection, rkey) {
    return this.repo.get(`${collection}/${rkey}`)
  }
  all(collection) {
    return [...this.repo].filter(([k]) => k.startsWith(`${collection}/`)).map(([k, value]) => ({ rkey: k.slice(collection.length + 1), value }))
  }
  /** From now on a session answer names this host's address. */
  atHome() {
    this.home = `https://${this.did.replaceAll(':', '-')}.test`
    HOMES.set(this.home, this)
  }
  /** One plain GET, as the browser sends it. */
  async answer(url) {
    const q = Object.fromEntries(url.searchParams)
    const method = url.pathname.split('.').pop()
    if (url.pathname.endsWith('sync.getRecord')) {
      this.asked.push(`proof ${q.collection.split('.').pop()}`)
      if (this.proofless) return json({ error: 'MethodNotImplemented' }, 501)
      await this.proving?.()
      const tree = repoTree(this.did, `r${this.rev}`, [...this.repo.keys()].map((k) => [k, this.cids.get(k)]))
      return new Response(tree.proof(`${q.collection}/${q.rkey}`), { headers: { 'content-type': 'application/vnd.ipld.car' } })
    }
    const odd = await this.odd?.(method, q)
    if (odd) {
      this.asked.push(`straight ${method} ${q.collection.split('.').pop()}`)
      return odd
    }
    try {
      return json((await this.reading('straight')[method]({ ...q, limit: Number(q.limit) || undefined })).data)
    } catch (e) {
      return json({ error: e.code || 'InternalServerError', message: e.message }, e.status || 500)
    }
  }
  /** The reads of the public repo, `reach` first. */
  reading(way, reach = async () => {}) {
    const newestFirst = (a, b) => (a.rkey < b.rkey ? 1 : -1)
    const asked = (method, collection) => this.asked.push(`${way} ${method} ${collection.split('.').pop()}`)
    return {
      listRecords: async ({ collection, limit, cursor }) => {
        asked('listRecords', collection)
        await reach()
        await this.reads?.(collection)
        const all = this.all(collection)
          .sort(newestFirst)
          .map((r) => ({ uri: `at://${this.did}/${collection}/${r.rkey}`, cid: this.cids.get(`${collection}/${r.rkey}`), value: structuredClone(r.value) }))
        const res = page(all, limit, cursor)
        await this.listed?.(collection)
        return res
      },
      getRecord: async ({ collection, rkey }) => {
        asked('getRecord', collection)
        await reach()
        await this.reads?.(collection, null, rkey)
        const value = this.get(collection, rkey)
        if (!value) throw xrpc(400, 'Could not locate record', 'RecordNotFound')
        if (this.empty === collection) return { data: {} }
        return { data: { uri: `at://${this.did}/${collection}/${rkey}`, cid: this.cids.get(`${collection}/${rkey}`), value: structuredClone(value) } }
      },
    }
  }
  agent(device, from = {}) {
    const reach = async () => {
      await null
      if (from.dead) await new Promise(() => {})
      if (!device.online) throw lost()
    }
    const write = (kind) => async (a) => {
      await reach()
      const id = `${a.collection}/${a.rkey}`
      await this.before?.(kind, a.collection, a.rkey, a.record)
      // As a PDS answers a number that isn't a safe integer, wherever it is;
      // NaN and Infinity are null by the time they are in a request's JSON.
      const odd = kind === 'put' ? oddNumber(JSON.parse(JSON.stringify(a.record))) : null
      if (odd) throw xrpc(400, `Invalid number (got ${odd.value})`, 'InvalidRequest')
      const map = a.space ? this.spaces : this.repo
      const key = a.space ? `${a.space}|${id}` : id
      const held = map.has(key) ? this.cids.get(key) || 'c' : null
      if ('swapRecord' in a && a.swapRecord !== held) throw xrpc(400, `Record was at ${held}`, 'InvalidSwap')
      if (kind === 'put') map.set(key, structuredClone(a.record))
      else map.delete(key)
      if (kind === 'put') this.cids.set(key, `c${++this.version}`)
      if (!a.space) this.rev++
      this.writes.push([kind, a.collection, a.rkey, a.record ? structuredClone(a.record) : undefined])
      await this.after?.(kind, a.collection, a.rkey, a.record)
      return { data: { uri: `at://${this.did}/${id}`, cid: this.cids.get(key) || 'c' } }
    }
    const proxied = this.reading('proxied', reach)
    const agent = {
      // As the client builds it, the session's answer given by the case.
      ownReads: () =>
        this.home
          ? ownRepoReader({
              pds: this.home,
              did: this.did,
              proxied,
              signedIn: () => device.store?.getTrackerState() && !device.signedOut,
              sessionStands: async () => {
                this.asked.push('session')
                return (await this.stands?.()) ?? true
              },
            })
          : agent,
      settled: () => device.checkOut,
      uploadBlob: async () => ({ data: { blob: null } }),
      com: {
        atproto: {
          repo: {
            ...proxied,
            describeRepo: async () => {
              await reach()
              if (this.collections === null) throw xrpc(500, 'Internal Server Error')
              return { data: { collections: this.collections || [] } }
            },
            putRecord: write('put'),
            createRecord: write('put'),
            deleteRecord: write('delete'),
            // All of them or none, as a host does it: at most 200, 150 KB read,
            // and a delete of what isn't there or a create of what is refuses
            // the lot. `before` and `after` are asked once, as 'together'.
            applyWrites: async ({ writes }) => {
              await reach()
              const kinds = [...new Set(writes.map((x) => x.$type.split('#')[1]))]
              this.together.push([kinds.join('+'), writes.length])
              await this.before?.('together', writes[0].collection, writes[0].rkey, writes)
              if (writes.length > 200) throw xrpc(400, 'Too many writes. Max: 200')
              if (JSON.stringify(writes).length > 150 * 1024) throw xrpc(413, 'request entity too large')
              for (const x of writes) {
                if (!/^com\.atproto\.repo\.applyWrites#(create|delete)$/.test(x.$type)) throw xrpc(400, `Not one this app sends: ${x.$type}`)
                if (this.repo.has(`${x.collection}/${x.rkey}`) === x.$type.endsWith('#create')) throw xrpc(500, 'Internal Server Error', 'InternalServerError')
              }
              this.taken += writes.length
              for (const x of writes) {
                const made = x.$type.endsWith('#create')
                if (made) this.put(x.collection, x.rkey, x.value)
                else this.remove(x.collection, x.rkey)
                this.writes.push([made ? 'put' : 'delete', x.collection, x.rkey, made ? structuredClone(x.value) : undefined])
              }
              const said = (await this.after?.('together', writes[0].collection, writes[0].rkey, writes)) || writes
              return { data: { results: said.map(() => ({})) }, limit: this.limit }
            },
          },
          space: {
            // With no collection, everything of theirs there. A case that
            // fails or counts the reads of one (`reads`) is asked about each
            // it holds something of, and '*' first.
            listRecords: async ({ space, collection, limit, cursor }) => {
              await reach()
              const all = [...this.spaces]
                .filter(([k]) => k.startsWith(`${space}|${collection ? `${collection}/` : ''}`))
                .map(([k, value]) => {
                  const [of, rkey] = k.slice(space.length + 1).split('/')
                  return { rkey, cid: 'c', collection: of, value: structuredClone(value) }
                })
                .sort((a, b) => (a.collection < b.collection ? -1 : a.collection > b.collection ? 1 : 0))
              this.asked.push(`space ${collection?.split('.').pop() || 'whole'}`)
              for (const c of collection ? [collection] : ['*', ...new Set(all.map((r) => r.collection))]) await this.reads?.(c, space)
              return page(collection || !this.lists ? all : all.filter((r) => this.lists(r)), limit, cursor)
            },
            getRecord: async ({ space, collection, rkey }) => {
              await reach()
              this.asked.push(`space getRecord ${collection.split('.').pop()}`)
              await this.reads?.(collection, space, rkey)
              const value = this.spaces.get(`${space}|${collection}/${rkey}`)
              if (!value) throw xrpc(400, 'Could not locate record', 'RecordNotFound')
              return { data: { uri: `${space}/${this.did}/${collection}/${rkey}`, cid: 'c', value: structuredClone(value) } }
            },
            putRecord: write('put'),
            deleteRecord: write('delete'),
          },
        },
      },
    }
    return agent
  }
}

// ---- the store, one bundle a page --------------------------------------------
const TOASTS = `
const T = (globalThis.__toasts = [])
let n = 0
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export const useToasts = () => T
`
const SPACES = `
const st = () => globalThis.__spaces || { status: 'unsupported', supported: false, reason: 'backend', personal: null, groups: [] }
export function getSpaceState() { return st() }
export function allSpaceUris() { const s = st(); return [s.personal, ...(s.groups || []).map((g) => g.uri)].filter(Boolean) }
export function subscribeSpaces(l) { (globalThis.__spaceListeners ||= new Set()).add(l); return () => globalThis.__spaceListeners.delete(l) }
export const personalKeeps = () => !!getSpaceState().keeps
export const ensurePersonalSpace = async () => (globalThis.__makeSpace ? globalThis.__makeSpace() : null)
`
const COMPOSER = `export function openBskyCompose(p) { (globalThis.__composed ||= []).push(p) }`
const STUBS = { 'toastStore.js': TOASTS, 'spaceStore.js': SPACES, 'uiStore.js': COMPOSER }
const REAL_STATE = path.join(ROOT, 'src/state')
const bundled = await esbuild.build({
  stdin: { contents: `export * from ${JSON.stringify(path.join(STATE, 'trackerStore.js'))}\nexport { pageSignedIn } from ${JSON.stringify(path.join(STATE, 'deletionStore.js'))}\nexport { saveNow, sweepCopies, warmCopy } from ${JSON.stringify(path.join(STATE, 'deviceCopy.js'))}\nexport { setCheckinDevice, deviceTimes, forgetCheckinDevice } from ${JSON.stringify(path.join(STATE, 'checkinDevice.js'))}`, loader: 'js', resolveDir: REAL_STATE, sourcefile: 'check-sync-store.js' },
  bundle: true,
  write: false,
  format: 'esm',
  platform: 'node',
  logLevel: 'silent',
  define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
  plugins: [
    {
      name: 'stubs',
      setup(build) {
        build.onResolve({ filter: /.*/ }, async (args) => {
          if (args.pluginData?.skip) return undefined
          // Another copy of the state folder still reads the rest of `src/`,
          // and the packages.
          const from = args.resolveDir === STATE ? REAL_STATE : args.resolveDir
          const r = await build.resolve(args.path, { resolveDir: from, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
          const inState = path.dirname(r.path) === REAL_STATE || path.dirname(r.path) === STATE
          const name = path.basename(r.path)
          if (inState && STUBS[name]) return { path: name, namespace: 'stub' }
          return inState ? { path: path.join(STATE, name) } : r
        })
        build.onLoad({ filter: /.*/, namespace: 'stub' }, (a) => ({ contents: STUBS[a.path], loader: 'js', resolveDir: REAL_STATE }))
      },
    },
  ],
})
const CODE = bundled.outputFiles[0].text
// Each page has its own of what a browser gives one, so two devices can be
// open at once, one of them offline.
const PAGES = (globalThis.__pages = [])
const newPage = (globals) => {
  const n = PAGES.push(globals) - 1
  const own = `const { navigator, localStorage, indexedDB, caches, window, document, setTimeout, clearTimeout } = globalThis.__pages[${n}]\n`
  return import(`data:text/javascript;base64,${Buffer.from(own + CODE).toString('base64')}`)
}
globalThis.location = { origin: 'https://app.example', hostname: 'app.example', href: 'https://app.example/' }

// A browser goes on after a promise nobody caught.
process.on('unhandledRejection', () => {})

const wait = (ms) => new Promise((r) => setTimeout(r, ms))

/** The browser's locks, one set for every tab of a device: one holder a name, the rest in turn. */
class Locks {
  constructor() {
    this.held = new Map() // name -> { page, drop }
    this.line = new Map() // name -> [give]
  }
  /** navigator.locks, as `page` has it */
  of(page) {
    return {
      request: (...asked) => this.request(page, ...asked),
      query: async () => ({ held: [...this.held].map(([name, h]) => ({ name, clientId: h.page })) }),
    }
  }
  request(page, name, options, cb) {
    return new Promise((resolve, reject) => {
      const give = () => {
        const mine = { page, drop: () => reject(Object.assign(new Error('stolen'), { name: 'AbortError' })) }
        this.held.set(name, mine)
        Promise.resolve(cb({ name }))
          .then(resolve, reject)
          .finally(() => {
            if (this.held.get(name) !== mine) return
            this.held.delete(name)
            this.line.get(name)?.shift()?.()
          })
      }
      const holder = this.held.get(name)
      if (options.steal) {
        holder?.drop()
        return give()
      }
      if (!holder) return give()
      const line = this.line.get(name) || this.line.set(name, []).get(name)
      line.push(give)
      options.signal?.addEventListener('abort', () => {
        if (!line.includes(give)) return
        line.splice(line.indexOf(give), 1)
        reject(Object.assign(new Error('given up'), { name: 'AbortError' }))
      })
    })
  }
}

/** One device: its storage, and the pages open on it one after another. */
class Device {
  constructor(host, did) {
    this.host = host
    this.did = did
    this.idb = new FakeIndexedDB()
    this.local = new Map()
    this.online = true
    this.store = null
    this.room = Infinity // the longest value localStorage takes
    this.noDatabase = false // no IndexedDB at all
    this.pictures = false // the worker keeps some (utils/keptPictures.js), and there is room once they go
    this.beside = false // another tab is open on it, which saves what it has
    this.watched = false // the page has a `document`, and is on screen or not
    this.checkOut = null // the launch's session check, still out (oauth-client-backend.js#settled): a promise of whether it stands
    this.clock = 0
    this.timers = [] // a page's timers of half a second and over: they run in pass()
    this.locks = undefined // navigator.locks, where a case gives its tabs one (`Locks`)
  }
  async open({ settle = true, signedIn = false, before = null } = {}) {
    this.close()
    const listeners = {}
    this.events = {
      addEventListener: (type, fn) => void (listeners[type] ||= []).push(fn),
      removeEventListener: () => {},
      fire: (type) => (listeners[type] || []).forEach((fn) => fn({})),
    }
    const [device, mem, page] = [this, this.local, { dead: false }]
    this.page = page
    this.store = await newPage({
      navigator: {
        get onLine() {
          return device.online
        },
        locks: this.locks?.of(page),
      },
      localStorage: {
        getItem: (k) => (mem.has(k) ? mem.get(k) : null),
        setItem: (k, v) => {
          if (device.full || String(v).length > device.room) throw new Error('QuotaExceededError')
          if (!page.dead) mem.set(k, String(v))
        },
        removeItem: (k) => void (page.dead || mem.delete(k)),
        key: (i) => [...mem.keys()][i] ?? null,
        get length() {
          return mem.size
        },
      },
      indexedDB: this.noDatabase ? undefined : this.idb.for(page),
      caches: {
        has: async () => device.pictures,
        open: async () => ({ keys: async () => [] }),
        delete: async () => {
          if (!device.pictures) return false
          device.pictures = false
          device.idb.full = false
          device.idb.bad = {}
          return true
        },
      },
      window: this.events,
      document: this.watched ? (this.document = { visibilityState: 'visible', ...this.events }) : undefined,
      setTimeout: (fn, ms, ...rest) => {
        if (!(ms >= 500)) return setTimeout(() => page.dead || fn(...rest), ms)
        const t = { at: device.clock + ms, fn }
        device.timers.push(t)
        return t
      },
      clearTimeout: (t) => {
        const i = device.timers.indexOf(t)
        if (i >= 0) device.timers.splice(i, 1)
        else clearTimeout(t)
      },
    })
    this.toasts = globalThis.__toasts
    if (signedIn) this.store.pageSignedIn(this.did)
    await before?.(this.store)
    this.store.initTrackers(this.host.agent(this, page), this.did, 'me.example')
    if (settle) await this.settle()
    return this
  }
  /** The browser ends the page where it stands: what it asked for and wasn't done yet never is. */
  kill() {
    this.page.dead = true
    this.store = null
    this.timers = []
  }
  /** The page goes: nothing it had in memory is left. */
  close() {
    this.store?.resetTrackers()
    this.store = null
    this.timers = []
  }
  /** `ms` go by, nothing pressed: what the page set for then runs. */
  async pass(ms) {
    const end = this.clock + ms
    for (;;) {
      const due = this.timers.filter((t) => t.at <= end).sort((a, b) => a.at - b.at)[0]
      if (!due) break
      this.timers.splice(this.timers.indexOf(due), 1)
      this.clock = due.at
      due.fn()
      await wait(60)
    }
    this.clock = end
  }
  async look(visible) {
    this.document.visibilityState = visible ? 'visible' : 'hidden'
    this.events.fire('visibilitychange')
    await wait(60)
  }
  async settle() {
    // Long enough for the burst timer (200 ms) and what it sends.
    for (let quiet = 0, n = 0; quiet < 3 && n < 100; n++) {
      const before = this.host.writes.length
      await wait(25)
      await this.store.flush().catch(() => {})
      quiet = this.host.writes.length === before ? quiet + 1 : 0
    }
    await this.copied()
  }
  /** Who is signed in on it, where a case has someone else sign in. */
  who = null
  /** What the next launch would paint, as the store has it, or null: the old value where there is one, else the rows. */
  copy(did = this.who || this.did) {
    const old = this.local.get(`tracker-cache-v2-${did}`)
    if (old != null) return old ? JSON.parse(old) : null
    const rows = [...this.idb.copy.values()].filter((r) => r.key.startsWith(`${did}|`))
    const head = rows.find((r) => r.key === `${did}|`)
    if (!head) return null
    const out = { entriesByTracker: {} }
    const text = new Map(rows.map((r) => [r.key, r.text]))
    const lists = rows.filter((r) => r.key.startsWith(`${did}|e|`)).map((r) => r.key.slice(`${did}|e|`.length))
    for (const uri of new Set([...JSON.parse(head.text).order.filter((u) => lists.includes(u)), ...lists])) out.entriesByTracker[uri] = JSON.parse(text.get(`${did}|e|${uri}`))
    for (const r of rows) if (r.key.startsWith(`${did}|s|`)) Object.assign(out, JSON.parse(r.text))
    return out
  }
  /** Whatever a case did, a moment later the copy is what the store holds. */
  async copied() {
    const { idb } = this
    if (!this.state.loadedAt || this.beside || this.noDatabase || idb.full || idb.shut || idb.missing || Object.keys(idb.bad).length || this.full) return
    const slices = Object.keys(this.copy() || {}).filter((k) => k !== 'known')
    let off = ['nothing stored']
    for (let n = 0; off.length && n < 40; n++) {
      await this.store.saveNow() // what is asked for; when by itself, other cases say
      if (n) await wait(25)
      const copy = this.copy()
      // The public check-in setup is saved, and the one screens read worked out.
      const held = (k) => this.state[k === 'checkins' ? 'checkinSetup' : k]
      off = copy ? slices.filter((k) => show(copy[k] ?? null) !== show(JSON.parse(JSON.stringify(held(k) ?? null)))) : off
    }
    if (off.length) throw new Error(`the copy isn’t the store’s: ${off}`)
  }
  async load() {
    await this.store.load()
    await this.settle()
  }
  async refresh() {
    await this.store.refresh()
    await this.settle()
  }
  async go(online) {
    this.online = online
    if (online) this.events.fire('online')
    await wait(20)
    await this.settle()
  }
  get state() {
    return this.store.getTrackerState()
  }
  tracker(uri) {
    return this.state.trackers.find((t) => t.uri === uri)
  }
  rows(uri) {
    return this.state.entriesByTracker[uri] || []
  }
  /** The days of a number tracker on this device: `{ day: value }`. */
  days(uri) {
    return Object.fromEntries(this.rows(uri).map((e) => [e.value.date, e.value.value]))
  }
  queued() {
    return [...this.idb.rows.values()].map((o) => `${o.type} ${o.collection.split('.').pop()}/${o.rkey}`).sort()
  }
  said() {
    return this.toasts.map((t) => t.message)
  }
}

let people = 0
function world({ now = '2026-10-18T10:00:00.000Z', records = {} } = {}) {
  at(now)
  globalThis.__spaces = null
  globalThis.__spaceListeners?.clear()
  globalThis.__composed = []
  const did = `did:plc:person${++people}`
  const host = new Host(did)
  for (const [collection, list] of Object.entries(records)) for (const [rkey, value] of Object.entries(list)) host.put(collection, rkey, { $type: collection, createdAt: now, ...value })
  return { did, host, uri: (kind, rkey) => `at://${did}/${TC[kind]}/${rkey}`, device: () => new Device(host, did) }
}
/** The entries a tracker has on the host: `{ day: value }`. */
const hostDays = (host, tracker) =>
  Object.fromEntries(
    host
      .all(TC.entry)
      .filter((e) => e.value.tracker === tracker)
      .map((e) => [e.value.date, e.value.value])
      .sort(),
  )

// ---- running -----------------------------------------------------------------
let passed = 0
let failed = 0
const only = process.argv.slice(2)
const cases = []
const check = (name, fn) => cases.push([name, fn])
const show = (v) => JSON.stringify(v, (k, x) => (x === undefined ? '(undefined)' : x))
const eq = (got, want, what = '') => {
  if (show(got) !== show(want)) throw new Error(`${what ? `${what}: ` : ''}got ${show(got)}, want ${show(want)}`)
}
const ok = (cond, what) => {
  if (!cond) throw new Error(what || 'not so')
}

// ==== connections ==============================================================
const PLAY = 'fm.teal.alpha.feed.play'
const POST = 'app.bsky.feed.post'
const CONNECTED = '2026-09-01T08:00:00.000Z'
const connection = (over = {}) => ({ collection: PLAY, metric: 'count', dateField: 'playedTime', connectedAt: CONNECTED, ...over })
const connected = (over, rest = {}) => ({ name: 'Listens', inputMethod: 'value', unit: 'plays', visibility: 'public', connection: connection(over), ...rest })
/** The day of a tracker, counted and on the host already. */
const counted = async (host, uri, date, value) =>
  host.put(TC.entry, await deterministicEntryRkey(uri, date), { $type: TC.entry, tracker: uri, trackerKind: 'number', date, value, auto: true, visibility: 'public', createdAt: `${date}T12:00:00.000Z` })
const pad = (n, w = 8) => String(n).padStart(w, '0')
/** `perDay` plays on each of `days`, oldest first, their rkeys in the order they were played. */
function plays(host, days, perDay, artist = () => 'A') {
  let n = host.all(PLAY).length
  for (const d of days) for (let i = 0; i < perDay; i++) host.put(PLAY, `p${pad(n++)}`, { $type: PLAY, playedTime: `${d}T${pad(8 + (i % 12), 2)}:${pad(i % 60, 2)}:00.000Z`, artist: artist(d, i) })
}
const range = (from, to) => {
  const out = []
  for (let d = from; d <= to; d = day(1, d)) out.push(d)
  return out
}

check('a capped sync deletes no counted day, and leaves the one it stopped in alone', async () => {
  const w = world({ records: { [TC.number]: { listens: connected() } } })
  const uri = w.uri('number', 'listens')
  // 100 plays a day and each day counted as it went by; today has 50 so far,
  // so the 4,000th falls half way through 8 September.
  plays(w.host, range('2026-09-01', '2026-10-17'), 100)
  plays(w.host, ['2026-10-18'], 50)
  const days = range('2026-09-01', '2026-10-17')
  for (const d of days) await counted(w.host, uri, d, d === '2026-10-10' ? 90 : 100)
  const d = await w.device().open()
  const got = hostDays(w.host, uri)
  eq(w.host.writes.filter(([k, c]) => k === 'delete' && c === TC.entry), [], 'deletes')
  eq(Object.keys(got).filter((k) => got[k] !== 100), ['2026-10-18'], 'every day but today whole')
  eq(got['2026-10-18'], 50, 'today')
  eq(got['2026-10-10'], 100, 'a day it read whole is put right')
  eq(d.days(uri), got, 'the same on screen')
  d.close()
})

check('…and one that read everything still takes a day away', async () => {
  const w = world({ records: { [TC.number]: { listens: connected() } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, ['2026-10-16', '2026-10-18'], 3)
  await counted(w.host, uri, '2026-10-17', 2)
  const d = await w.device().open()
  eq(d.days(uri), { '2026-10-16': 3, '2026-10-18': 3 })
  eq(hostDays(w.host, uri), { '2026-10-16': 3, '2026-10-18': 3 })
  d.close()
})

check('…a play dated back doesn’t write a day the read never reached', async () => {
  const w = world({ records: { [TC.number]: { listens: connected() } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, range('2026-09-01', '2026-10-17'), 100)
  for (const x of range('2026-09-01', '2026-10-17')) await counted(w.host, uri, x, 100)
  w.host.put(PLAY, 'p99999999', { $type: PLAY, playedTime: '2026-09-03T10:00:00.000Z' })
  const d = await w.device().open()
  eq(d.days(uri)['2026-09-03'], 100)
  d.close()
})

check('…an import cut short writes no part of the day it stopped in, and rewrites none before', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ connectedAt: '2026-10-10T08:00:00.000Z' }) } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, range('2026-09-01', '2026-10-17'), 100)
  plays(w.host, ['2026-10-18'], 50)
  const d = await w.device().open()
  const res = await d.store.backfillConnectedTracker(d.tracker(uri))
  await d.settle()
  eq([res.ok, res.capped], [true, true])
  const got = Object.keys(hostDays(w.host, uri)).sort()
  eq([got[0], got.length], ['2026-09-09', 40], 'the first day brought in')
  eq(Object.values(hostDays(w.host, uri)).filter((v) => v !== 100), [50], 'each of them whole')
  d.close()
})

check('…a distinct count doesn’t count a first time again as it leaves the read', async () => {
  const w = world({ records: { [TC.number]: { artists: connected({ metric: 'distinct', field: 'artist' }) } } })
  const uri = w.uri('number', 'artists')
  // Ten artists, all heard first on 1 September and every day since.
  plays(w.host, range('2026-09-01', '2026-10-17'), 100, (d, i) => `artist ${i % 10}`)
  await counted(w.host, uri, '2026-09-01', 10)
  await counted(w.host, uri, '2026-10-15', 1)
  const d = await w.device().open()
  const total = Object.values(hostDays(w.host, uri)).reduce((n, v) => n + v, 0)
  eq(total, 11)
  // One heard for the first time today still counts.
  w.host.put(PLAY, 'p90000000', { $type: PLAY, playedTime: '2026-10-18T09:00:00.000Z', artist: 'someone new' })
  await d.load()
  eq(hostDays(w.host, uri)['2026-10-18'], 1, 'today')
  d.close()
})

// A play keeps its artists in a list. A tracker made before that list was
// read through was stored with `artistName`, which no play carries, and
// counted nothing: it is read as the path it meant (connection.js#fieldPath).
check('a tracker stored with a play’s old field counts its artists, and its record is left as it was', async () => {
  for (const collection of [PLAY, 'fm.teal.feed.play']) {
    const w = world({ records: { [TC.number]: { artists: connected({ collection, metric: 'distinct', field: 'artistName' }) } } })
    const uri = w.uri('number', 'artists')
    const play = (n, d, names) => w.host.put(collection, `p${pad(n)}`, { $type: collection, trackName: 'A song', artists: names.map((artistName) => ({ artistName })), playedTime: `${d}T10:00:00.000Z` })
    play(0, '2026-08-20', ['Heilung']) // before it was connected
    play(1, '2026-09-02', ['Heilung']) // heard before: not new
    play(2, '2026-09-03', ['Blood Orange', 'Samantha Urbani'])
    play(3, '2026-10-17', ['Nick Drake'])
    const d = await w.device().open()
    eq(d.days(uri), { '2026-09-03': 2, '2026-10-17': 1 }, collection)
    eq(hostDays(w.host, uri), { '2026-09-03': 2, '2026-10-17': 1 }, 'on the host')
    eq(w.host.get(TC.number, 'artists').connection.field, 'artistName', 'the record is not rewritten')
    eq(w.host.writes.filter(([, c]) => c === TC.number), [], 'and nothing wrote the tracker')
    d.close()
  }
})

check('…and counts again when told to count another way, but for the days it didn’t reach', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ metric: 'distinct', field: 'artist' }) } } })
  const uri = w.uri('number', 'listens')
  // "B" was played on two days only, 100 plays a day.
  plays(w.host, range('2026-09-01', '2026-10-17'), 100, (d, i) => (i < 3 && ['2026-10-10', '2026-10-12'].includes(d) ? 'B' : 'A'))
  for (const [x, value] of [['2026-09-01', 1], ['2026-10-10', 1], ['2026-10-11', 1]]) await counted(w.host, uri, x, value)
  const d = await w.device().open()
  await d.store.connectTracker(d.tracker(uri), { collection: PLAY, metric: 'count', dateField: 'playedTime', filters: [{ path: 'artist', op: 'eq', equals: 'B' }] })
  await d.settle()
  eq(d.days(uri), { '2026-09-01': 1, '2026-10-10': 3, '2026-10-12': 3 })
  d.close()
})

check('…by the next page, when this one went before it could', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ metric: 'distinct', field: 'artist' }) } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, range('2026-09-01', '2026-10-17'), 100, (d, i) => (i < 3 && ['2026-10-10', '2026-10-12'].includes(d) ? 'B' : 'A'))
  for (const [x, value] of [['2026-09-01', 1], ['2026-10-10', 1], ['2026-10-11', 1]]) await counted(w.host, uri, x, value)
  const d = await w.device().open()
  w.host.reads = async (c) => {
    if (c === PLAY) throw xrpc(502, 'down')
  }
  await d.store.connectTracker(d.tracker(uri), { collection: PLAY, metric: 'count', dateField: 'playedTime', filters: [{ path: 'artist', op: 'eq', equals: 'B' }] })
  await d.settle()
  eq(d.days(uri), { '2026-09-01': 1, '2026-10-10': 1, '2026-10-11': 1 }, 'not yet')
  const kept = () => JSON.parse(d.local.get(`tracker-only-here-${w.did}`)).recount
  await d.open()
  eq([d.days(uri), kept()], [{ '2026-09-01': 1, '2026-10-10': 1, '2026-10-11': 1 }, [uri]], 'nor by a page that can’t read it either')
  w.host.reads = null
  await d.open()
  eq([d.days(uri), kept()], [{ '2026-09-01': 1, '2026-10-10': 3, '2026-10-12': 3 }, []])
  // Once is all: a day counted since isn't taken away by the next capped read.
  await counted(w.host, uri, '2026-10-14', 2)
  await d.open()
  eq(d.days(uri), { '2026-09-01': 1, '2026-10-10': 3, '2026-10-12': 3, '2026-10-14': 2 }, 'the next one')
  d.close()
})

/** Another tab on the same device as `d`, open beside it. */
const tabOf = async (w, d) => {
  const tab = w.device()
  d.beside = true
  Object.assign(tab, { local: d.local, idb: d.idb, locks: d.locks, online: d.online, beside: true })
  return tab.open()
}

check('…though another tab has saved what it knows since', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ metric: 'distinct', field: 'artist' }), water: WATER } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, range('2026-09-01', '2026-10-17'), 100, (d, i) => (i < 3 && ['2026-10-10', '2026-10-12'].includes(d) ? 'B' : 'A'))
  for (const [x, value] of [['2026-09-01', 1], ['2026-10-10', 1], ['2026-10-11', 1]]) await counted(w.host, uri, x, value)
  const d = await w.device().open()
  const tab = await tabOf(w, d)
  w.host.reads = async (c) => {
    if (c === PLAY) throw xrpc(502, 'down')
  }
  await d.store.connectTracker(d.tracker(uri), { collection: PLAY, metric: 'count', dateField: 'playedTime', filters: [{ path: 'artist', op: 'eq', equals: 'B' }] })
  await d.settle()
  d.close()
  await tab.store.logNumber(tab.tracker(w.uri('number', 'water')), 3)
  await tab.settle()
  w.host.reads = null
  await d.open()
  eq(d.days(uri), { '2026-09-01': 1, '2026-10-10': 3, '2026-10-12': 3 })
  // Counted: the tab that saw nothing of it doesn't have it done again.
  await tab.store.logNumber(tab.tracker(w.uri('number', 'water')), 4)
  await tab.settle()
  await counted(w.host, uri, '2026-10-14', 2)
  await d.open()
  eq(d.days(uri), { '2026-09-01': 1, '2026-10-10': 3, '2026-10-12': 3, '2026-10-14': 2 }, 'once is all')
  d.close()
  tab.close()
})

check('…and not of one disconnected since, nor by a device whose note of it is damaged', async () => {
  const w = world({ records: { [TC.number]: { listens: connected() } } })
  const uri = w.uri('number', 'listens')
  const d = await w.device().open()
  w.host.reads = async (c) => {
    if (c === PLAY) throw xrpc(502, 'down')
  }
  await d.store.connectTracker(d.tracker(uri), { collection: PLAY, metric: 'distinct', field: 'artist', dateField: 'playedTime' })
  await d.store.disconnectTracker(d.tracker(uri))
  await d.settle()
  const at = `tracker-only-here-${w.did}`
  eq(JSON.parse(d.local.get(at)).recount, [])
  for (const bad of ['{', 'null', '7', '[]', '{"recount":7,"clock":3}', '{"recount":[3,null]}']) {
    d.local.set(at, bad)
    await d.open()
    eq([d.state.status, d.state.trackers.length, d.state.runningTimer], ['ready', 1, null], bad)
  }
  d.close()
})

// ---- records that name the account (D-69) -----------------------------------------
const FOLLOW = 'app.bsky.graph.follow'
const naming = (over = {}) => ({ collection: FOLLOW, linkPath: '.subject', metric: 'distinct', field: 'did', connectedAt: '2026-10-10T08:00:00.000Z', ...over })
const followers = (over, rest = {}) => ({ name: 'New followers', inputMethod: 'value', unit: 'followers', visibility: 'public', connection: naming(over), ...rest })
/**
 * The index, over follows of the account: `rows` the newest first, as it keeps
 * them; `asked` every question, as "follow 0" (a page's cursor); `down` and
 * `lost` what it does instead of answering.
 */
function linkIndex(w) {
  const x = { rows: [], asked: [], down: false, lost: false }
  x.follow = (who, when) => x.rows.unshift({ did: `did:plc:${who}`, collection: FOLLOW, rkey: tidFrom(RealDate.parse(when) * 1000, 1) })
  INDEX = async (url) => {
    const q = url.searchParams
    x.asked.push(`${q.get('collection').split('.').pop()} ${q.get('cursor') || 0}`)
    if (x.down) return json({ error: 'down' }, 502)
    const all = x.lost || q.get('target') !== w.did || q.get('path') !== '.subject' ? [] : x.rows.filter((r) => r.collection === q.get('collection'))
    const from = Number(q.get('cursor')) || 0
    return json({ total: all.length, linking_records: all.slice(from, from + 100), cursor: from + 100 < all.length ? String(from + 100) : null })
  }
  return x
}

check('new followers are counted on the day they followed, from the day it was connected, and not as accounts followed', async () => {
  const w = world({ records: { [TC.number]: { followers: followers(), follows: connected({ collection: FOLLOW, dateField: 'createdAt', connectedAt: '2026-10-10T08:00:00.000Z' }, { unit: 'follows' }) } } })
  const [uri, follows] = [w.uri('number', 'followers'), w.uri('number', 'follows')]
  const index = linkIndex(w)
  index.follow('early', '2026-10-09T12:00:00Z')
  index.follow('a', '2026-10-12T12:00:00Z')
  index.follow('b', '2026-10-12T22:30:00Z')
  index.follow('late', '2026-10-12T23:30:00Z') // half past midnight here
  index.rows.unshift({ did: 'did:plc:odd', collection: FOLLOW, rkey: 'self' }, { ...index.rows[0], did: w.did })
  w.host.put(FOLLOW, '3a', { $type: FOLLOW, subject: 'did:plc:x', createdAt: '2026-10-15T10:00:00.000Z' })
  const d = await w.device().open()
  const want = { '2026-10-12': 2, '2026-10-13': 1 }
  eq([d.days(uri), hostDays(w.host, uri)], [want, want], 'followers')
  eq(hostDays(w.host, follows), { '2026-10-15': 1 }, 'the other way round')
  const [kept] = w.host.all(TC.entry).filter((r) => (r.value || r).tracker === uri).map((r) => r.value || r)
  eq([kept.auto, kept.backfill], [true, undefined], 'as a count writes a day')

  index.rows = index.rows.filter((r) => r.did !== 'did:plc:b')
  index.follow('c', '2026-10-18T09:00:00Z')
  await d.load()
  eq(hostDays(w.host, uri), { '2026-10-12': 1, '2026-10-13': 1, '2026-10-18': 1 }, 'one unfollowed, one new')
  d.close()
  INDEX = null
})

check('…and an index that is down, or has lost everything, takes no day away', async () => {
  const w = world({ records: { [TC.number]: { followers: followers() } } })
  const uri = w.uri('number', 'followers')
  const index = linkIndex(w)
  const d = await w.device().open()
  eq(d.days(uri), {}, 'nobody yet: that is believed')
  index.follow('a', '2026-10-12T12:00:00Z')
  await d.load()
  eq(d.days(uri), { '2026-10-12': 1 })
  for (const how of ['down', 'lost']) {
    index[how] = true
    await d.load()
    eq([d.days(uri), hostDays(w.host, uri)], [{ '2026-10-12': 1 }, { '2026-10-12': 1 }], how)
    eq((await d.store.backfillConnectedTracker(d.tracker(uri))).ok, false, `${how}: an import says it didn’t`)
    index[how] = false
  }
  eq(await d.store.fetchOtherLinks(), null, 'what else names them: no answer is not nothing')
  d.close()
  INDEX = null
})

check('…asks for no more pages than its days take, and for all of them for the past', async () => {
  const w = world({ records: { [TC.number]: { followers: followers() } } })
  const uri = w.uri('number', 'followers')
  const index = linkIndex(w)
  // Ten a day from July to yesterday, 1,090 of them, 80 since it was connected.
  range('2026-07-01', '2026-10-17').forEach((x, i) => Array.from({ length: 10 }, (_, n) => index.follow(`p${i}x${n}`, `${x}T${pad(8 + n, 2)}:00:00Z`)))
  const d = await w.device().open()
  eq([Object.values(hostDays(w.host, uri)), index.asked], [Array(8).fill(10), ['follow 0', 'follow 100']], 'a launch')
  const res = await d.store.backfillConnectedTracker(d.tracker(uri))
  await d.settle()
  eq([res.ok, res.capped, Object.keys(hostDays(w.host, uri)).length, index.asked.length], [true, false, 109, 13], 'the past')
  // Someone from before it was connected leaves: that day was brought in, and stays.
  index.rows = index.rows.filter((r) => r.did !== 'did:plc:p0x0')
  await d.load()
  eq([hostDays(w.host, uri)['2026-07-01'], index.asked.length], [10, 15], 'a day brought in')
  d.close()
  INDEX = null
})

check('…and a tracker told to count the accounts followed instead starts from that day', async () => {
  const w = world({ records: { [TC.number]: { followers: followers() } } })
  const uri = w.uri('number', 'followers')
  const index = linkIndex(w)
  index.follow('a', '2026-10-12T12:00:00Z')
  const d = await w.device().open()
  await d.store.connectTracker(d.tracker(uri), { collection: FOLLOW, metric: 'count', dateField: 'createdAt' })
  await d.settle()
  const conn = d.tracker(uri).value.connection
  eq([conn.linkPath, conn.connectedAt > '2026-10-18'], [undefined, true], 'another source')
  eq(d.days(uri), { '2026-10-12': 1 }, 'what was counted stays')
  d.close()
  INDEX = null
})

/**
 * A long source on a host that is read straight: Listens counts its plays and
 * Artists the new ones among them, 30 a day for nine days, three pages in all.
 * `reads()` is how many pages of it were asked for, and `proofs()` how many
 * times the host was asked about it, since the last time each was.
 */
async function longSource({ proofless = false, atHome = true } = {}) {
  const from = { connectedAt: '2026-10-10T08:00:00.000Z' }
  const w = world({ records: { [TC.number]: { listens: connected(from), artists: connected({ ...from, metric: 'distinct', field: 'artist' }), water: WATER } } })
  if (atHome) w.host.atHome()
  w.host.proofless = proofless
  plays(w.host, range('2026-10-10', '2026-10-18'), 30, (d, i) => (i < 5 ? `${d} ${i}` : 'A'))
  const since = (what) => {
    let seen = 0
    return () => {
      const n = w.host.asked.filter((a) => a.endsWith(what)).length
      const more = n - seen
      seen = n
      return more
    }
  }
  const [reads, proofs] = [since('listRecords play'), since('proof play')]
  const uri = w.uri('number', 'listens')
  const d = w.device()
  // Nothing asked for a while, and nothing waiting that could be sent.
  const settled = async () => {
    await d.settle()
    for (let n = 0, last = -1; n < 6; last = w.host.asked.length) {
      await wait(10)
      n = w.host.asked.length === last && (w.host.before || !d.idb.rows.size) ? n + 1 : 0
    }
  }
  const load = async () => {
    await d.store.load()
    await settled()
  }
  const launch = async () => {
    await d.open()
    await settled()
  }
  // Read until it needn't be, however the loads and the writes fell.
  const calm = async (what) => {
    for (let n = 0; n < 3; n++) await load()
    reads()
    await load()
    eq(reads(), 0, `${what}: calm again`)
  }
  return { w, d, uri, artists: w.uri('number', 'artists'), water: w.uri('number', 'water'), reads, proofs, load, launch, calm }
}
const full = Object.fromEntries(range('2026-10-10', '2026-10-18').map((d) => [d, 30]))

check('a source two trackers count is read once, and a long one not again until something in it changes', async () => {
  const { w, d, uri, artists, water, reads, proofs, load, launch, calm } = await longSource()
  await launch()
  eq([d.days(uri), Object.values(d.days(artists))], [full, [6, 5, 5, 5, 5, 5, 5, 5, 5]])
  eq(reads(), 3, 'pages the first time, for both')
  await load()
  eq([reads(), proofs()], [3, 6], 'pages once more: the repo stood still this time')
  await load()
  eq([reads(), proofs()], [0, 2], 'nothing written to')
  await d.store.logNumber(d.tracker(water), 3)
  await d.settle()
  await load()
  eq([reads(), proofs()], [0, 2], 'a log of another tracker’s')
  await launch()
  eq([reads(), d.days(uri), hostDays(w.host, uri)], [0, full, full], 'the next launch')

  // Whatever happens to a record of it, however old, is seen.
  const now = { ...full }
  for (const [what, change, then] of [
    ['one added', () => plays(w.host, ['2026-10-18'], 1), { '2026-10-18': 31 }],
    ['an old one taken out', () => w.host.remove(PLAY, `p${pad(3)}`), { '2026-10-10': 29 }],
    ['an old one moved to another day', () => w.host.put(PLAY, `p${pad(40)}`, { $type: PLAY, playedTime: '2026-10-17T12:00:00.000Z', artist: 'A' }), { '2026-10-11': 29, '2026-10-17': 31 }],
  ]) {
    change()
    await launch()
    eq([d.days(uri), hostDays(w.host, uri)], [Object.assign(now, then), now], what)
    eq(reads(), 3, `${what}: pages`)
    await calm(what)
  }
  d.close()
})

check('…and read again wherever there is a doubt', async () => {
  const { w, d, uri, water, reads, load, launch, calm } = await longSource()
  await launch()
  await calm('to begin with')
  const rkey = await deterministicEntryRkey(uri, '2026-10-12')

  w.host.remove(TC.entry, rkey) // another device, or another app
  await load()
  eq([reads(), hostDays(w.host, uri)], [3, full], 'a counted day taken away elsewhere')
  await calm('a day put back')

  await d.store.connectTracker(d.tracker(uri), { ...d.tracker(uri).value.connection, filters: [{ path: 'artist', op: 'neq', equals: 'A' }] })
  await d.settle()
  reads()
  await load()
  eq([reads(), d.days(uri)['2026-10-12']], [3, 5], 'told to count another way')
  await calm('the other way')

  // Another device had it count something else, and hasn't counted it yet.
  const tracker = structuredClone(w.host.get(TC.number, 'listens'))
  tracker.connection.filters[0].op = 'eq'
  w.host.put(TC.number, 'listens', tracker)
  await load()
  eq([reads(), d.days(uri)['2026-10-12']], [3, 25], 'told so on another device')
  await calm('told so elsewhere')

  // A day of its own still on its way to the host.
  w.host.before = async (kind, collection) => {
    if (collection === TC.entry) throw xrpc(503, 'down')
  }
  plays(w.host, ['2026-10-18'], 1, () => 'New')
  await load()
  eq(reads(), 3, 'one added')
  await load()
  eq(reads(), 3, 'and its day waiting to be sent')
  w.host.before = null
  await d.refresh()
  await calm('sent')

  pass(25 * HOUR)
  await load()
  eq(reads(), 3, 'a day later')
  await calm('the next day')

  process.env.TZ = 'Asia/Tokyo'
  try {
    await load()
    eq(reads(), 3, 'in another time zone')
  } finally {
    process.env.TZ = 'Europe/London'
  }
  await calm('home again')

  const key = `tracker-counted-${w.did}`
  const kept = JSON.parse(d.local.get(key))
  eq(Object.keys(kept), [PLAY])
  ok(!/Listens|2026-10|playedTime|p0000/.test(JSON.stringify(kept)), 'it holds nothing that was read')
  for (const bad of ['{', 'null', '[]', '7', JSON.stringify({ [PLAY]: 3 }), JSON.stringify({ [PLAY]: { ...kept[PLAY], days: {} } }), JSON.stringify({ [PLAY]: { ...kept[PLAY], sure: false } })]) {
    d.local.set(key, bad)
    await load()
    eq(reads(), 3, `a damaged note: ${bad.slice(0, 20)}`)
  }
  await calm('mended')
  await d.store.disconnectTracker(d.tracker(uri))
  await d.store.disconnectTracker(d.tracker(w.uri('number', 'artists')))
  await load()
  eq([reads(), d.local.has(key)], [0, false], 'nothing connected, nothing kept')
  await d.store.logNumber(d.tracker(water), 2)
  await d.settle()
  d.close()
})

check('…and one that can’t be counted keeps none of the others from it', async () => {
  const over = [{}, { filters: [{ path: 'artist', op: 'contains', equals: 'A' }] }, {}]
  const w = world({ records: { [TC.number]: Object.fromEntries(over.map((o, i) => [`t${i}`, connected(o)])) } })
  plays(w.host, ['2026-10-17'], 3)
  // No words to look in: the app that wrote it put an object there, and not one that reads as text.
  w.host.put(PLAY, 'p90000000', { $type: PLAY, playedTime: '2026-10-17T09:00:00.000Z', artist: { toString: 1, valueOf: 1 } })
  const d = await w.device().open()
  eq([0, 1, 2].map((i) => d.days(w.uri('number', `t${i}`))['2026-10-17'] ?? null), [4, null, 4])
  d.close()
})

check('…nor is a record that came and went while it was read counted for good', async () => {
  const { w, d, uri, reads, load, launch, calm } = await longSource()
  await launch()
  // Posted as the page is asked for, and taken back before the last one is.
  const passing = (on) => {
    let page = 0
    w.host.reads = async (c) => {
      if (c === PLAY && on && !page++) w.host.put(PLAY, 'p9passing', { $type: PLAY, playedTime: '2026-10-18T09:30:00.000Z', artist: 'A' })
    }
    let listed = 0
    w.host.listed = async (c) => {
      if (c === PLAY && on && ++listed === 3) w.host.remove(PLAY, 'p9passing')
    }
  }
  passing(true)
  await load()
  eq(d.days(uri)['2026-10-18'], 31, 'as it was read')
  passing(false)
  reads()
  await load()
  eq([reads(), d.days(uri)['2026-10-18']], [3, 30], 'read again, and right')
  await calm('as it is')
  d.close()
})

check('…and somebody who logs while it is read has it read twice, not every time', async () => {
  const { w, d, water, reads, load, launch } = await longSource()
  let n = 0
  w.host.listed = async (c) => {
    if (c === PLAY && d.store) w.host.put(TC.entry, `water${++n}`, { $type: TC.entry, tracker: water, trackerKind: 'number', date: '2026-10-01', value: n })
  }
  await launch()
  eq(reads(), 3)
  await load()
  eq(reads(), 3)
  await load()
  eq(reads(), 0, 'the same records twice under the same mark')
  await launch()
  eq(reads(), 0)
  d.close()
})

check('…nor are days counted in the time zone a device has just left noted as those of the one it is in', async () => {
  const { w, d, uri, reads, load, launch, calm } = await longSource()
  await launch()
  await calm('to begin with')
  plays(w.host, ['2026-10-18'], 1)
  // It is there by the time what that wants is queued: a third of each day's plays are on the next.
  const there = { ...full, '2026-10-10': 20, '2026-10-18': 31, '2026-10-19': 10 }
  d.idb.done = (name, keys) => {
    if (name !== COPY && keys.length) process.env.TZ = 'Asia/Tokyo'
  }
  try {
    await load()
    eq(process.env.TZ, 'Asia/Tokyo')
    d.idb.done = null
    reads()
    await load()
    eq([reads(), d.days(uri)], [3, there])
  } finally {
    process.env.TZ = 'Europe/London'
  }
  d.close()
})

check('…and a host slow to say where a source stands holds up no import, and the days it brought in are seen', async () => {
  const { w, d, uri, reads, launch, load, calm } = await longSource()
  plays(w.host, ['2026-10-09'], 4)
  let answer
  const answered = new Promise((r) => (answer = r))
  w.host.proving = () => answered // asked after the read, the first time
  await launch()
  eq(reads(), 3)
  const res = await Promise.race([d.store.backfillConnectedTracker(d.tracker(uri)), wait(2000).then(() => 'still waiting')])
  eq([res.ok, d.days(uri)['2026-10-09']], [true, 4])
  w.host.proving = null
  answer()
  await d.settle()
  reads()
  await load()
  eq([reads(), d.days(uri)], [3, { '2026-10-09': 4, ...full }], 'read again after it')
  await calm('the days brought in')
  eq(hostDays(w.host, uri), { '2026-10-09': 4, ...full })
  d.close()
})

check('…and a host that can’t say is read each time, as is one reached through the backend', async () => {
  for (const how of [{ proofless: true }, { atHome: false }]) {
    const { d, uri, reads, load, launch } = await longSource(how)
    await launch()
    eq(reads(), 3)
    for (let n = 0; n < 2; n++) {
      await load()
      eq([reads(), d.days(uri)], [3, full], show(how))
    }
    eq([...d.local.keys()].filter((k) => k.startsWith('tracker-counted-')), [])
    d.close()
  }
})

check('a short source is only read, and its note goes with the account', async () => {
  const { w, d, uri, reads, proofs, load, launch } = await longSource()
  await launch()
  await load()
  ok(d.local.has(`tracker-counted-${w.did}`), 'a long one’s is kept')
  for (const { rkey } of w.host.all(PLAY).slice(0, 150)) w.host.remove(PLAY, rkey)
  await load()
  await load()
  eq([reads(), d.local.has(`tracker-counted-${w.did}`), Object.keys(hostDays(w.host, uri)).length], [3 + 3 + 2 + 2, false, 4])
  proofs()
  await load()
  eq([reads(), proofs()], [2, 0], 'two pages, and nothing asked')
  plays(w.host, ['2026-10-18'], 300)
  await load()
  ok(d.local.has(`tracker-counted-${w.did}`), 'long again')
  d.store.resetTrackers({ forgetSnapshot: true })
  eq(d.local.has(`tracker-counted-${w.did}`), false, 'signed out')
  d.close()
})

check('the day a capped read stopped in', () => {
  const rec = (d) => ({ playedTime: `${d}T10:00:00.000Z` })
  const conn = { dateField: 'playedTime' }
  const read = [...range('2026-10-01', '2026-10-18')].reverse().flatMap((d) => Array(10).fill(rec(d)))
  eq(reachedDay(read, conn), '2026-10-01')
  eq(reachedDay([...read, rec('2026-08-03'), {}], conn), '2026-10-01', 'whatever the last one is dated')
  eq(reachedDay([], conn), null)
  eq(reachedDay([{ createdAt: '2026-10-18T10:00:00.000Z' }], {}), '2026-10-18')
})

/** Holds the source's reads until `release()`; its answers, with 'listed'. */
function hold(host, collection, when = 'reads') {
  let release
  const gate = new Promise((r) => (release = r))
  let asked
  const reached = new Promise((r) => (asked = r))
  host[when] = async (c) => {
    if (c !== collection) return
    asked()
    await gate
  }
  return {
    reached,
    release() {
      host[when] = null
      release()
    },
  }
}

check('an import landing after Disconnect keeps what it counted, and doesn’t connect it again', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ connectedAt: '2026-10-18T08:00:00.000Z' }) } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, ['2026-10-16', '2026-10-17', '2026-10-18'], 3)
  const d = await w.device().open()
  const h = hold(w.host, PLAY)
  const run = d.store.backfillConnectedTracker(d.tracker(uri))
  await h.reached
  await d.store.disconnectTracker(d.tracker(uri))
  h.release()
  const res = await run
  await d.settle()
  ok(res.ok, 'it landed')
  eq(w.host.get(TC.number, 'listens').connection, undefined, 'on the host')
  eq(d.tracker(uri).value.connection, undefined, 'on screen')
  eq(hostDays(w.host, uri), { '2026-10-16': 3, '2026-10-17': 3, '2026-10-18': 3 }, 'what it counted')
  d.close()
})

check('…nor does it touch what was connected in its place', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ connectedAt: '2026-10-18T08:00:00.000Z' }) } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, ['2026-10-16', '2026-10-17'], 3)
  const d = await w.device().open()
  const h = hold(w.host, PLAY)
  const run = d.store.backfillConnectedTracker(d.tracker(uri))
  await h.reached
  await d.store.disconnectTracker(d.tracker(uri))
  await d.store.connectTracker(d.tracker(uri), { collection: POST, metric: 'count', dateField: 'createdAt' })
  h.release()
  const res = await run
  await d.settle()
  eq(res.ok, false)
  const now = w.host.get(TC.number, 'listens').connection
  eq([now.collection, now.backfilledAt], [POST, undefined])
  eq(hostDays(w.host, uri), {}, 'the old source’s days')
  d.close()
})

check('…and one still connected as it was is marked', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ connectedAt: '2026-10-18T08:00:00.000Z' }) } } })
  plays(w.host, ['2026-10-17'], 3)
  const d = await w.device().open()
  await d.store.backfillConnectedTracker(d.tracker(w.uri('number', 'listens')))
  await d.settle()
  ok(w.host.get(TC.number, 'listens').connection.backfilledAt, 'backfilledAt')
  d.close()
})

/** An import of forty days under way, its first writes already in the queue. */
async function importing() {
  const w = world({ records: { [TC.number]: { listens: connected({ connectedAt: '2026-10-18T08:00:00.000Z' }) } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, range('2026-09-08', '2026-10-17'), 3)
  const d = await w.device().open()
  // Nothing is sent, so what is queued stays to be seen.
  w.host.before = async () => {
    throw xrpc(503, 'down')
  }
  const run = d.store.backfillConnectedTracker(d.tracker(uri))
  while (!d.idb.rows.size) await wait(0)
  return { w, d, uri, run, land: async () => ((w.host.before = null), await run, await d.settle(), await d.refresh()) }
}

check('…nor does it write over a day logged by hand while it is being queued', async () => {
  const { w, d, uri, land } = await importing()
  await d.store.disconnectTracker(d.tracker(uri))
  await d.store.logNumber(d.tracker(uri), 7, { date: '2026-10-17' })
  await d.store.logNumber(d.tracker(uri), 5, { date: '2026-10-18' })
  await land()
  const got = hostDays(w.host, uri)
  eq([got['2026-10-17'], got['2026-10-18'], got['2026-09-08'], Object.keys(got).length], [7, 5, 3, 41], 'on the host')
  eq(d.days(uri), got, 'on screen')
  d.close()
})

check('…nor leave days behind of a tracker deleted meanwhile', async () => {
  const { w, d, uri, land } = await importing()
  await d.store.deleteTracker(d.tracker(uri))
  await land()
  eq([w.host.all(TC.number), hostDays(w.host, uri), d.days(uri)], [[], {}, {}])
  d.close()
})

// A book saved as a launch's own sync is reading the shelf: that read may have
// begun before it, so what the save counts waits for it, and isn't dropped.
check('a count asked for while the tracker is being read is made after it', async () => {
  const w = world({ records: { [TC.number]: { listens: connected() } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, ['2026-10-16'], 1)
  const d = await w.device().open()
  const rows = () => w.host.all(PLAY).map(({ rkey, value }) => ({ uri: `at://${w.did}/${PLAY}/${rkey}`, value }))
  // Held once it is made up, so what it answers is from before they were written.
  const h = hold(w.host, PLAY, 'listed')
  const sync = d.store.refreshConnection(d.tracker(uri))
  await h.reached
  plays(w.host, ['2026-10-17'], 1)
  const older = rows()
  plays(w.host, ['2026-10-18'], 2)
  d.store.syncLibraryCount(d.tracker(uri), older)
  d.store.syncLibraryCount(d.tracker(uri), rows())
  eq(d.days(uri), { '2026-10-16': 1 }, 'nothing while it reads')
  h.release()
  await sync
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-16': 1, '2026-10-17': 1, '2026-10-18': 2 }, 'the newest asked for, on the host')
  eq(d.days(uri), hostDays(w.host, uri), 'on screen')
  d.close()
})

// The page's records are kept for the session, so a save is laid over ones that
// may be hours old: what a load counted since isn't in them.
check('a save counts the days it changed, never undoing what a load counted since the shelf was read', async () => {
  const w = world({ records: { [TC.number]: { listens: connected() } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, ['2026-10-14', '2026-10-15'], 1)
  const d = await w.device().open()
  await d.store.refreshConnection(d.tracker(uri))
  const rows = () => w.host.all(PLAY).map(({ rkey, value }) => ({ uri: `at://${w.did}/${PLAY}/${rkey}`, value }))
  const save = async (next, was) => {
    await d.store.syncLibraryCount(d.tracker(uri), next, { was })
    await d.settle()
    eq(d.days(uri), hostDays(w.host, uri), 'on screen as on the host')
    return hostDays(w.host, uri)
  }
  const held = rows()
  // The other app adds one on the 16th and one on the 18th, and a load counts them.
  plays(w.host, ['2026-10-16', '2026-10-18'], 1)
  await d.store.refreshConnection(d.tracker(uri))
  const all = { '2026-10-14': 1, '2026-10-15': 1, '2026-10-16': 1, '2026-10-17': 1, '2026-10-18': 1 }
  eq(await save(held, held), { '2026-10-14': 1, '2026-10-15': 1, '2026-10-16': 1, '2026-10-18': 1 }, 'nothing changed')
  const at17 = [{ uri: 'new', value: { playedTime: '2026-10-17T09:00:00.000Z' } }, ...held]
  eq(await save(at17, held), all, 'one added, the rest as it was counted')
  eq(await save(at17, held), all, 'and once')
  eq(await save(at17.filter((r) => !/10-14T/.test(r.value.playedTime)), at17), { '2026-10-15': 1, '2026-10-16': 1, '2026-10-17': 1, '2026-10-18': 1 }, 'one taken away, and only that')
  const at18 = [{ uri: 'newer', value: { playedTime: '2026-10-18T10:00:00.000Z' } }, ...held]
  eq((await save(at18, held))['2026-10-18'], 1, 'a day that holds one it doesn’t know of waits for the read that follows')
  // Two saves as the tracker is being read: both are counted after it.
  const h = hold(w.host, PLAY, 'listed')
  const sync = d.store.refreshConnection(d.tracker(uri))
  await h.reached
  const one = [{ uri: 'x', value: { playedTime: '2026-10-12T09:00:00.000Z' } }, ...held]
  const two = [{ uri: 'y', value: { playedTime: '2026-10-13T09:00:00.000Z' } }, ...one]
  d.store.syncLibraryCount(d.tracker(uri), one, { was: held })
  d.store.syncLibraryCount(d.tracker(uri), two, { was: one })
  h.release()
  await sync
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-12': 1, '2026-10-13': 1, '2026-10-14': 1, '2026-10-15': 1, '2026-10-16': 1, '2026-10-18': 1 }, 'both of two saves made meanwhile')
  d.close()
})

check('a page’s read from before the sync that is running doesn’t count over it', async () => {
  const w = world({ records: { [TC.number]: { listens: connected() } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, ['2026-10-16'], 1)
  const d = await w.device().open()
  const began = Date.now()
  const older = w.host.all(PLAY).map(({ value }) => value)
  await new Promise((r) => setTimeout(r, 5))
  plays(w.host, ['2026-10-17'], 1)
  const h = hold(w.host, PLAY)
  const sync = d.store.refreshConnection(d.tracker(uri))
  await h.reached
  d.store.syncLibraryCount(d.tracker(uri), older, { began })
  h.release()
  await sync
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-16': 1, '2026-10-17': 1 })
  d.close()
})

check('…unless it counts something else by then', async () => {
  const w = world({ records: { [TC.number]: { listens: connected() } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, ['2026-10-16'], 1)
  const d = await w.device().open()
  const h = hold(w.host, PLAY)
  const sync = d.store.refreshConnection(d.tracker(uri))
  await h.reached
  d.store.syncLibraryCount(d.tracker(uri), [{ uri: 'x', value: { playedTime: '2026-10-17T10:00:00.000Z' } }])
  await d.store.disconnectTracker(d.tracker(uri))
  h.release()
  await sync
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-16': 1 })
  d.close()
})

// A long source's own read is asked for after the host has said whether it
// stands (its proofs): what a page gives while those are out is older than that
// read, and not what it is counted from in the end.
async function whileProving(fn) {
  const src = await longSource()
  const { w, d, calm, launch } = src
  await launch()
  await calm('to begin with')
  const rows = () => w.host.all(PLAY).map(({ rkey, value }) => ({ uri: `at://${w.did}/${PLAY}/${rkey}`, value }))
  const on = (day, k = 'x') => ({ uri: `at://${w.did}/${PLAY}/${k}`, value: { $type: PLAY, playedTime: `${day}T09:00:00.000Z`, artist: 'New' } })
  let answer
  const answered = new Promise((r) => (answer = r))
  let ask
  const asked = new Promise((r) => (ask = r))
  w.host.proving = () => {
    ask()
    return answered
  }
  const load = d.store.load()
  await asked
  await fn({
    ...src,
    rows,
    on,
    give: (records, opts = {}) => d.store.syncLibraryCount(d.tracker(src.uri), records, opts),
    answer: () => {
      w.host.proving = null
      answer()
    },
    done: async () => {
      await load
      await d.settle()
      await wait(20)
      await d.settle()
    },
  })
  d.close()
}

check('a page’s read given while its source is asked whether it stands doesn’t count over the source’s own', async () => {
  await whileProving(async ({ w, d, uri, rows, give, answer, done }) => {
    give(rows(), { began: Date.now() })
    await wait(5)
    plays(w.host, ['2026-10-18'], 1)
    answer()
    await done()
    eq([d.days(uri), hostDays(w.host, uri)], [{ ...full, '2026-10-18': 31 }, { ...full, '2026-10-18': 31 }])
  })
})

check('…nor with a save made as that one is read: only the save’s days are counted from it', async () => {
  await whileProving(async ({ w, d, uri, rows, on, give, answer, done }) => {
    const held = rows()
    give(held, { began: Date.now() })
    await wait(5)
    plays(w.host, ['2026-10-18'], 1)
    const h = hold(w.host, PLAY, 'listed')
    answer()
    await h.reached
    give([on('2026-10-17'), ...held], { was: held })
    h.release()
    await done()
    const then = { ...full, '2026-10-17': 31, '2026-10-18': 31 }
    eq([d.days(uri), hostDays(w.host, uri)], [then, then])
  })
})

check('…but counts where the source’s own didn’t come back, a save before it with it', async () => {
  await whileProving(async ({ w, d, uri, rows, on, give, answer, done }) => {
    const held = rows()
    give([on('2026-10-17', 'saved'), ...held], { was: held })
    plays(w.host, ['2026-10-17', '2026-10-18'], 1) // the save, and one the other app made
    give(rows(), { began: Date.now() })
    await wait(5)
    w.host.reads = async (c) => {
      if (c === PLAY) throw xrpc(502, 'down')
    }
    answer()
    await done()
    w.host.reads = null
    const then = { ...full, '2026-10-17': 31, '2026-10-18': 31 }
    eq([d.days(uri), hostDays(w.host, uri)], [then, then])
  })
})

check('a save made while its source is asked or read is counted, whether the source is read again or left', async () => {
  for (const [when, changed] of [['asked', false], ['asked', true], ['read', true]]) {
    await whileProving(async ({ w, d, uri, artists, rows, on, give, answer, reads, done, load }) => {
      const held = rows()
      if (changed) plays(w.host, ['2026-10-18'], 1)
      const h = when === 'read' ? hold(w.host, PLAY, 'listed') : null
      if (h) {
        answer()
        await h.reached
      }
      reads()
      // On the host before the source is read, else only after what it answered.
      const saved = on('2026-10-14', 'p90000000')
      const lands = () => w.host.put(PLAY, 'p90000000', saved.value)
      const before = changed && !h
      if (before) lands()
      give([saved, ...held], { was: held })
      if (h) h.release()
      else answer()
      await done()
      eq(reads(), { asked: changed ? 3 : 0, read: 2 }[when], `${when}, ${changed}: pages`)
      if (!before) lands()
      const what = `${when}, ${changed ? 'changed' : 'as it was'}`
      const then = { ...full, '2026-10-14': 31, ...(changed ? { '2026-10-18': 31 } : {}) }
      eq([d.days(uri), hostDays(w.host, uri)], [then, then], what)
      // The one beside it, whose page wasn't open, has the save's by the next load.
      await load()
      eq([d.days(uri), hostDays(w.host, uri), d.days(artists)['2026-10-14'], hostDays(w.host, artists)['2026-10-14']], [then, then, 6, 6], `${what}: both, at the next load`)
    })
  }
})

check('…and not over a read that has it already, though the other app changed the same day', async () => {
  for (const page of [false, true])
    await whileProving(async ({ w, d, uri, rows, give, answer, done }) => {
      // The other app added one on the 17th that the shelf doesn't know of, and
      // one of that day is taken out here: 30 before both, and after both.
      const held = rows()
      if (page) give(held, { began: Date.now() })
      plays(w.host, ['2026-10-17'], 1)
      const gone = held.find((r) => r.value.playedTime.startsWith('2026-10-17'))
      w.host.remove(PLAY, gone.uri.split('/').pop())
      give(held.filter((r) => r !== gone), { was: held })
      await wait(5)
      answer()
      await done()
      eq([d.days(uri), hostDays(w.host, uri)], [full, full], `a page’s read first: ${page}`)
    })
})

check('what the owner does to a tracker while its source is asked or read stands, and the one beside it is counted', async () => {
  const conn = (d, uri) => d.tracker(uri).value.connection
  const neqA = { filters: [{ path: 'artist', op: 'neq', equals: 'A' }] }
  const fives = { ...Object.fromEntries(range('2026-10-10', '2026-10-17').map((x) => [x, 5])), '2026-10-18': 6 }
  const news = Object.fromEntries(range('2026-10-10', '2026-10-18').map((x, i) => [x, i % 8 ? 5 : 6]))
  const changes = {
    'told to count another way': { act: (d, uri) => d.store.connectTracker(d.tracker(uri), { ...conn(d, uri), ...neqA }), want: fives },
    disconnected: { act: (d, uri) => d.store.disconnectTracker(d.tracker(uri)), want: full },
    archived: { act: (d, uri) => d.store.toggleArchive(d.tracker(uri)), want: full },
    deleted: { act: (d, uri) => d.store.deleteTracker(d.tracker(uri)), want: {} },
    'logged by hand, disconnected': {
      act: async (d, uri) => {
        await d.store.disconnectTracker(d.tracker(uri))
        await d.store.logNumber(d.tracker(uri), 7, { date: '2026-10-18' })
      },
      want: { ...full, '2026-10-18': 7 },
    },
  }
  for (const when of ['asked', 'read'])
    for (const [what, { act, want }] of Object.entries(changes)) {
      await whileProving(async ({ w, d, uri, artists, answer, done }) => {
        plays(w.host, ['2026-10-18'], 1, () => 'Later')
        const h = when === 'read' ? hold(w.host, PLAY, 'listed') : null
        if (h) {
          answer()
          await h.reached
        }
        await act(d, uri)
        if (h) h.release()
        else answer()
        await done()
        const got = d.days(uri)
        eq(hostDays(w.host, uri), got, `${what}, ${when}: on the host as on screen`)
        eq(got, want, `${what}, ${when}`)
        eq([d.days(artists), hostDays(w.host, artists)], [news, news], `${what}, ${when}: the one beside it`)
      })
    }
})

check('…and one disconnected by then gets nothing more, nor a day cleared since back', async () => {
  for (const when of ['asked', 'read', 'queued'])
    for (const which of ['listens', 'artists']) {
      await whileProving(async ({ w, d, uri, artists, answer, done }) => {
        const [one, other] = which === 'listens' ? [uri, artists] : [artists, uri]
        plays(w.host, ['2026-10-18'], 1, () => 'Later')
        const was = d.days(one)
        const disconnect = () => d.store.disconnectTracker(d.tracker(one))
        const clear = () => d.store.clearDay(d.tracker(one), '2026-10-17')
        const h = when === 'read' ? hold(w.host, PLAY, 'listed') : null
        if (h) {
          answer()
          await h.reached
        }
        // Its own count just kept in the queue, and the source's note to come.
        let off = null
        if (when === 'queued')
          d.idb.done = (name) => {
            if (name !== COPY && !off && show(d.days(one)) !== show(was)) off = disconnect()
          }
        else await disconnect().then(clear)
        if (h) h.release()
        else answer()
        await done()
        if (when === 'queued') {
          d.idb.done = null
          await off.then(clear)
          await d.settle()
        }
        const { '2026-10-17': _gone, ...left } = was
        if (when === 'queued') left['2026-10-18']++
        eq([d.days(one), hostDays(w.host, one)], [left, left], `${which}, ${when}`)
        const then = other === uri ? 31 : 6
        eq([d.days(other)['2026-10-18'], hostDays(w.host, other)['2026-10-18']], [then, then], `${which}, ${when}: the one beside it`)
      })
    }
})

check('a sign-out while a source is asked or read writes nothing after it, and keeps no note', async () => {
  for (const when of ['asked', 'read']) {
    await whileProving(async ({ w, d, rows, give, answer, done }) => {
      plays(w.host, ['2026-10-18'], 1)
      const held = rows()
      const h = when === 'read' ? hold(w.host, PLAY, 'listed') : null
      if (h) {
        answer()
        await h.reached
      }
      give(held.slice(40), { was: held })
      d.store.resetTrackers({ forgetSnapshot: true })
      w.host.writes = []
      if (h) h.release()
      else answer()
      await done()
      eq([w.host.writes, d.state.trackers.length, d.local.has(`tracker-counted-${w.did}`)], [[], 0, false], when)
    })
  }
})

check('a source read as the device moves to another time zone is counted in the days there, and read again at home', async () => {
  await whileProving(async ({ w, d, uri, answer, done, reads, load }) => {
    // Late in the evening here, and the next day there.
    w.host.put(PLAY, 'p90000000', { $type: PLAY, playedTime: '2026-10-16T21:30:00.000Z', artist: 'A' })
    const h = hold(w.host, PLAY, 'listed')
    answer()
    await h.reached
    process.env.TZ = 'Pacific/Auckland'
    try {
      h.release()
      await done()
      eq([d.days(uri)['2026-10-17'] > 30, hostDays(w.host, uri)], [true, d.days(uri)], 'there')
    } finally {
      process.env.TZ = 'Europe/London'
    }
    reads()
    await load()
    const then = { ...full, '2026-10-16': 31 }
    eq([reads(), d.days(uri), hostDays(w.host, uri)], [3, then, then], 'home again')
  })
})

check('an archived tracker isn’t synced, and catches up once it is back', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ connectedAt: '2026-10-15T08:00:00.000Z' }) } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, ['2026-10-15', '2026-10-16'], 3)
  const d = await w.device().open()
  eq(hostDays(w.host, uri), { '2026-10-15': 3, '2026-10-16': 3 })
  await d.store.toggleArchive(d.tracker(uri))
  await d.settle()
  plays(w.host, ['2026-10-16', '2026-10-17', '2026-10-18'], 2)
  await d.load()
  eq(hostDays(w.host, uri), { '2026-10-15': 3, '2026-10-16': 3 }, 'while archived')
  const res = await d.store.backfillConnectedTracker(d.tracker(uri))
  eq([res.ok, w.host.get(TC.number, 'listens').connection.backfilledAt], [false, undefined], 'an import')
  await d.store.toggleArchive(d.tracker(uri))
  await d.load()
  eq(hostDays(w.host, uri), { '2026-10-15': 3, '2026-10-16': 5, '2026-10-17': 2, '2026-10-18': 2 }, 'once back')
  await d.load()
  eq(w.host.all(TC.entry).length, 4, 'no day twice')
  d.close()
})

// ---- suggested from another app (D-45) ----------------------------------------
// First run offers a tracker for what another app already keeps; picked, it
// starts with some of its past (utils/appSuggestions.js#pastFor), brought in
// quietly behind the next step.
const suggested = (over = {}) => ({ name: 'Songs played', inputMethod: 'value', unit: 'plays', visibility: 'public', connection: connection({ connectedAt: '2026-10-18T10:00:00.000Z', ...over }) })
/** A tracker's days on the host that are marked as from before it was connected. */
const pastDays = (host, tracker) =>
  host
    .all(TC.entry)
    .filter((e) => e.value.tracker === tracker && e.value.backfill)
    .map((e) => e.value.date)
    .sort()
const rkeyOf = (uri) => uri.split('/').pop()
/** Wait for what was started without being waited on. */
const until = async (fn, ms = 4000) => {
  for (let t = 0; t < ms && !fn(); t += 20) await wait(20)
}

check('a tracker suggested in first run starts with its last 30 days, each marked as past', async () => {
  const w = world()
  plays(w.host, range('2026-08-01', '2026-10-18'), 2)
  const d = await w.device().open()
  const [t] = await d.store.seedOnboarding([{ id: 'app:music', substrate: 'number', fields: suggested(), past: '2026-09-18' }])
  await until(() => d.rows(t.uri).length > 1)
  await d.settle()
  const days = Object.keys(hostDays(w.host, t.uri))
  eq([days[0], days[days.length - 1], days.length], ['2026-09-18', '2026-10-18', 31], 'the days on the host')
  eq(new Set(Object.values(hostDays(w.host, t.uri))).size, 1, 'each whole')
  const past = pastDays(w.host, t.uri)
  eq([past[0], past[past.length - 1], past.length], ['2026-09-18', '2026-10-17', 30], 'every day before today is marked as past, and today isn’t')
  eq(w.host.get(TC.number, rkeyOf(t.uri)).connection.backfilledAt, undefined, 'its whole past isn’t said to be in')
  eq(d.said(), [], 'and nothing is said')
  // The next load counts on from today and leaves those days be.
  plays(w.host, ['2026-10-18'], 3)
  await d.load()
  eq([hostDays(w.host, t.uri)['2026-10-18'], Object.keys(hostDays(w.host, t.uri)).length, pastDays(w.host, t.uri).length], [5, 31, 30], 'after a load')
  d.close()
})

check('…the days before that day are neither read into it nor taken away', async () => {
  const w = world({ records: { [TC.number]: { listens: connected({ connectedAt: '2026-10-10T08:00:00.000Z' }) } } })
  const uri = w.uri('number', 'listens')
  plays(w.host, range('2026-09-25', '2026-10-18'), 2)
  // A day counted long ago whose plays have since left the source.
  await counted(w.host, uri, '2026-08-30', 7)
  const d = await w.device().open()
  const res = await d.store.importPastFrom(d.tracker(uri), '2026-10-01')
  await d.settle()
  eq([res.ok, res.capped], [true, false])
  const days = Object.keys(hostDays(w.host, uri))
  eq([days[0], days[1], days.length], ['2026-08-30', '2026-10-01', 19], 'from its day on, and the old day kept')
  eq(hostDays(w.host, uri)['2026-08-30'], 7, 'as it was counted')
  eq(pastDays(w.host, uri), range('2026-10-01', '2026-10-09'), 'the days before it was connected marked')
  // Anything but a day is refused: it would read as the whole past.
  for (const bad of ['last month', '', null, 30]) {
    const odd = await d.store.importPastFrom(d.tracker(uri), bad)
    await d.settle()
    eq([odd.ok, Object.keys(hostDays(w.host, uri)).length], [false, 19], `not a day: ${bad}`)
  }
  d.close()
})

check('…Books and Films start with everything, and say so', async () => {
  const w = world()
  plays(w.host, range('2026-08-01', '2026-10-18'), 1)
  const d = await w.device().open()
  const [t] = await d.store.seedOnboarding([{ id: 'app:books', substrate: 'number', fields: suggested({}), past: 'all' }])
  await until(() => !!w.host.get(TC.number, rkeyOf(t.uri))?.connection?.backfilledAt)
  await d.settle()
  const days = Object.keys(hostDays(w.host, t.uri))
  eq([days[0], days.length, pastDays(w.host, t.uri).length], ['2026-08-01', 79, 78], 'every day there is')
  ok(!!w.host.get(TC.number, rkeyOf(t.uri)).connection.backfilledAt, 'marked brought in')
  eq(d.said(), [], 'quietly')
  d.close()
})

check('…made offline, it is counted from today once back, its past left to its settings', async () => {
  const w = world()
  plays(w.host, range('2026-10-01', '2026-10-18'), 2)
  const d = await w.device().open()
  await d.go(false)
  const [t] = await d.store.seedOnboarding([{ id: 'app:music', substrate: 'number', fields: suggested(), past: '2026-09-18' }])
  await wait(300)
  eq([d.rows(t.uri).length, d.said().filter((m) => /past|history|brought/i.test(m))], [0, []], 'nothing read, nothing said about it')
  await d.go(true)
  await d.load()
  eq(hostDays(w.host, t.uri), { '2026-10-18': 2 }, 'today, once back')
  eq(w.host.get(TC.number, rkeyOf(t.uri)).connection.backfilledAt, undefined)
  d.close()
})

check('…and one with no past asked for is counted from today, as before', async () => {
  const w = world()
  plays(w.host, range('2026-10-01', '2026-10-18'), 2)
  const d = await w.device().open()
  const [t] = await d.store.seedOnboarding([{ id: 'preset:music', substrate: 'number', fields: suggested() }])
  await until(() => d.rows(t.uri).length > 0)
  await d.settle()
  eq(hostDays(w.host, t.uri), { '2026-10-18': 2 })
  d.close()
})

check('…one first run makes for a private space is written there, its past days with it, never in the public repo', async () => {
  const w = world()
  plays(w.host, range('2026-08-01', '2026-10-18'), 2)
  const space = `at:space/${w.did}/app.ethogram.personal/self`
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
  const d = await w.device().open()
  const made = await d.store.seedOnboarding([
    { id: 'app:music', substrate: 'number', fields: { ...suggested(), visibility: 'unlisted' }, past: '2026-09-18', space },
    { id: 'idea:water', substrate: 'number', fields: { name: 'Water', inputMethod: 'counter' } },
  ])
  const inSpace = (collection) => [...w.host.spaces].filter(([k]) => k.startsWith(`${space}|${collection}/`)).map(([, v]) => v)
  await until(() => inSpace(TC.entry).length >= 31)
  await d.settle()
  const [t, water] = made
  ok(t.space === space && t.uri.startsWith(`${space}/${w.did}/${TC.number}/`), `its address is in the space (${t.uri})`)
  ok(!water.space && water.uri.startsWith('at://'), 'the other one is where every tracker goes')
  eq([inSpace(TC.number).map((v) => [v.name, v.visibility]), inSpace(TC.entry).length], [[['Songs played', 'unlisted']], 31], 'the tracker and its 31 days, in the space')
  ok(inSpace(TC.entry).every((v) => v.tracker === t.uri), 'each day names it there')
  eq([w.host.all(TC.number).map((x) => x.value.name), w.host.all(TC.entry).length], [['Water'], 0], 'the public repo holds the other tracker and none of its days')
  ok(!JSON.stringify([...w.host.repo]).includes('at:space/') && !JSON.stringify([...w.host.repo]).includes('Songs played'), 'and no public record names the space or what is in it')
  eq(d.said(), [], 'quietly')
  d.close()
})

check('what an account’s other apps hold is read a few pages deep, and a failed read is never none', async () => {
  const w = world()
  plays(w.host, range('2026-10-01', '2026-10-18'), 30)
  w.host.put('network.cosmik.card', 'c1', { $type: 'network.cosmik.card', type: 'URL', createdAt: '2026-10-17T09:00:00.000Z' })
  w.host.put(POST, 'p1', { $type: POST, text: 'hello', createdAt: '2026-10-17T09:00:00.000Z' })
  w.host.collections = [PLAY, 'network.cosmik.card', POST]
  const d = await w.device().open()
  const got = await d.store.readOtherApps()
  eq(Object.keys(got.reads).sort(), [PLAY, 'network.cosmik.card'].sort(), 'only what can be suggested from')
  eq([got.reads[PLAY].records.length, got.reads[PLAY].capped, got.reads['network.cosmik.card'].records.length], [300, true, 1], 'three pages of plays, the read cut short')
  eq(got.reads[PLAY].records[0].playedTime.slice(0, 10), '2026-10-18', 'newest first')
  eq(w.host.writes.length, 0, 'and nothing is written')
  // One collection that won't read is left out; the rest still come.
  w.host.reads = async (collection) => {
    if (collection === PLAY) throw xrpc(500, 'Internal Server Error')
  }
  const part = await d.store.readOtherApps()
  eq(Object.keys(part.reads), ['network.cosmik.card'], 'a collection that didn’t read isn’t an empty one')
  w.host.reads = null
  // The repo that won't list: nothing is known.
  w.host.collections = null
  eq(await d.store.readOtherApps(), null, 'a repo that didn’t list')
  // A repo with none of them costs the one request.
  w.host.collections = [POST]
  let reads = 0
  w.host.reads = async () => void reads++
  eq([(await d.store.readOtherApps()).reads, reads], [{}, 0], 'only Bluesky: nothing read')
  w.host.reads = null
  const store = d.store
  d.close()
  eq(await store.readOtherApps(), null, 'signed out, nothing is read')
})

// ---- which publications (D-79) ------------------------------------------------
const DOC = 'site.standard.document'
const PUB = 'site.standard.publication'

check('a tracker told to count some publications drops the others’ articles, the past ones once it is brought in again', async () => {
  const w = world({ records: { [TC.number]: { articles: { name: 'Articles', inputMethod: 'value', unit: 'articles', visibility: 'public', connection: { collection: DOC, metric: 'count', dateField: 'publishedAt', connectedAt: '2026-10-10T08:00:00.000Z', backfilledAt: '2026-10-10T08:00:01.000Z' } } } } })
  const uri = w.uri('number', 'articles')
  const at = (key) => `at://${w.did}/${PUB}/${key}`
  const write = (rkey, site, d) => w.host.put(DOC, rkey, { $type: DOC, site, publishedAt: `${d}T09:00:00.000Z` })
  write('a1', at('notes'), '2026-10-02')
  write('a2', at('kitchen'), '2026-10-03')
  write('a3', at('notes'), '2026-10-12')
  write('a4', at('kitchen'), '2026-10-12')
  write('a5', at('kitchen'), '2026-10-14')
  write('a6', 'https://zine.example', '2026-10-16')
  for (const d of ['2026-10-02', '2026-10-03']) w.host.put(TC.entry, await deterministicEntryRkey(uri, d), { $type: TC.entry, tracker: uri, trackerKind: 'number', date: d, value: 1, auto: true, backfill: true, visibility: 'public', createdAt: `${d}T12:00:00.000Z` })
  const d = await w.device().open()
  eq(hostDays(w.host, uri), { '2026-10-02': 1, '2026-10-03': 1, '2026-10-12': 2, '2026-10-14': 1, '2026-10-16': 1 }, 'every publication')
  const only = (equals, ...orEquals) => d.store.connectTracker(d.tracker(uri), { ...d.tracker(uri).value.connection, filters: [{ path: 'site', op: 'eq', equals, ...(orEquals.length ? { orEquals } : {}) }] })
  await only(at('notes'))
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-02': 1, '2026-10-03': 1, '2026-10-12': 1 }, 'one: the days since it was connected')
  ok((await d.store.backfillConnectedTracker(d.tracker(uri))).ok, 'brought in again')
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-02': 1, '2026-10-12': 1 }, 'and the ones before')
  await only(at('notes'), 'https://zine.example')
  await d.settle()
  eq([hostDays(w.host, uri), d.days(uri)['2026-10-16']], [{ '2026-10-02': 1, '2026-10-12': 1, '2026-10-16': 1 }, 1], 'two')
  eq(w.host.get(TC.number, 'articles').connection.filters, [{ path: 'site', op: 'eq', equals: at('notes'), orEquals: ['https://zine.example'] }], 'as the record says it')
  d.close()
})

check('the publications to pick from are read whole or not at all', async () => {
  const w = world()
  const theirs = 'at://did:plc:someone/site.standard.publication/x'
  w.host.put(PUB, 'notes', { $type: PUB, name: 'Field notes', url: 'https://notes.example' })
  w.host.put(PUB, 'runs', { $type: PUB, name: 'Long runs' })
  const notes = `at://${w.did}/${PUB}/notes`
  ;[notes, notes, theirs, 'https://zine.example', undefined, 7].forEach((site, i) => w.host.put(DOC, `a${i}`, { $type: DOC, site, publishedAt: '2026-10-12T09:00:00.000Z' }))
  const d = await w.device().open()
  const got = await d.store.fetchPublications({ collection: DOC }, { picked: [`at://${w.did}/${PUB}/gone`, notes] })
  eq(got.own.map((p) => [p.uri, p.value.name]).sort(), [[notes, 'Field notes'], [`at://${w.did}/${PUB}/runs`, 'Long runs']], 'yours')
  eq(Object.entries(got.seen).sort(), [[notes, 2], [theirs, 1], ['https://zine.example', 1]].sort(), 'how many articles name each')
  eq([got.named, got.capped], [{ [`at://${w.did}/${PUB}/gone`]: null, [theirs]: null }, false], 'the others asked for by name, and one that can’t be read is no failure')
  eq(w.host.writes.length, 0, 'and nothing is written')
  // Somebody else's host that never answers holds your own list up for 5 s, and no longer.
  const fetched = globalThis.fetch
  globalThis.fetch = (url, ...rest) => (String(url).includes('someone') ? new Promise(() => {}) : fetched(url, ...rest))
  try {
    const reading = d.store.fetchPublications({ collection: DOC })
    await until(() => d.timers.some((t) => t.at - d.clock === 5000))
    d.timers.filter((t) => t.at - d.clock === 5000).forEach((t) => t.fn())
    const late = await reading
    eq([late.own.length, late.named], [2, { [theirs]: null }], 'yours, and theirs with no name')
  } finally {
    globalThis.fetch = fetched
  }
  for (const failing of [DOC, PUB]) {
    w.host.reads = async (collection) => {
      if (collection === failing) throw xrpc(500, 'Internal Server Error')
    }
    eq(await d.store.fetchPublications({ collection: DOC }), null, `${failing} that didn’t read isn’t none`)
  }
  w.host.reads = null
  const store = d.store
  d.close()
  eq(await store.fetchPublications({ collection: DOC }), null, 'signed out, nothing is read')
})

// ==== the outbox ================================================================
const WATER = { name: 'Water', inputMethod: 'counter', unit: 'glasses', visibility: 'public' }

check('a change the browser won’t store is sent all the same', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  d.idb.full = true
  await d.store.logNumber(d.tracker(uri), 3)
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-18': 3 }, 'on the host')
  await d.load()
  eq(d.days(uri), { '2026-10-18': 3 }, 'after a load')
  eq(d.said(), [], 'nothing to say')
  d.close()
})

check('…with IndexedDB missing, or its connection lost, too', async () => {
  for (const how of ['missing', 'shut']) {
    const w = world({ records: { [TC.number]: { water: WATER } } })
    const uri = w.uri('number', 'water')
    const d = w.device()
    d.idb[how] = true
    d.pictures = how === 'shut'
    await d.open()
    await d.store.logNumber(d.tracker(uri), 3)
    await d.settle()
    eq(hostDays(w.host, uri), { '2026-10-18': 3 }, how)
    eq(d.pictures, how === 'shut', 'the pictures are no part of that')
    d.close()
  }
})

check('…offline it says so, stays on screen, and goes once back online', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  await d.go(false)
  d.idb.full = true
  await d.store.logNumber(d.tracker(uri), 3)
  await d.settle()
  eq(d.said(), ['Couldn’t queue an offline change.'])
  eq(d.days(uri), { '2026-10-18': 3 })
  await d.go(true)
  eq(hostDays(w.host, uri), { '2026-10-18': 3 })
  eq(d.days(uri), { '2026-10-18': 3 }, 'on screen')
  eq(d.queued(), [])
  d.close()
})

check('…unless it is the kept pictures that take the room: they go, and it is stored', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  await d.go(false)
  d.idb.full = true
  d.pictures = true
  await d.store.logNumber(d.tracker(uri), 3)
  await d.settle()
  eq([d.said(), d.queued().length, d.pictures], [[], 1, false])
  d.kill()
  await d.open()
  eq(d.days(uri), { '2026-10-18': 3 }, 'after a reload, still offline')
  // The copy has nowhere else to go either.
  await d.go(true)
  d.idb.bad.full = true
  d.pictures = true
  await d.store.logNumber(d.tracker(uri), 4)
  await d.settle()
  eq([hostDays(w.host, uri), d.queued(), d.pictures, d.copy().entriesByTracker[uri].map((e) => e.value.value)], [{ '2026-10-18': 4 }, [], false, [4]], 'and the copy')
  d.close()
})

check('…over an older one that was stored: the newer goes, and the older never after it', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  await d.go(false)
  await d.store.logNumber(d.tracker(uri), 3)
  await d.settle()
  d.idb.full = true
  await d.store.logNumber(d.tracker(uri), 4)
  await d.settle()
  await d.go(true)
  eq(hostDays(w.host, uri), { '2026-10-18': 4 })
  eq(d.queued(), [], 'left in storage')
  await d.open()
  eq(hostDays(w.host, uri), { '2026-10-18': 4 }, 'after a reload')
  d.close()
})

check('one that was sent isn’t sent again by the next page when storage failed for a moment', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  // As Safari does to a page in the background: the write lands, and the
  // connection it is taken out of the queue on is gone.
  w.host.after = async () => {
    d.idb.shut = true
  }
  await d.store.logNumber(d.tracker(uri), 3)
  await d.store.flush()
  w.host.after = null
  eq(d.queued().length, 1)
  d.idb.shut = false
  await d.refresh()
  eq(d.queued(), [], 'left in storage')
  const other = await w.device().open()
  await other.store.logNumber(other.tracker(uri), 5)
  await other.settle()
  await d.open()
  eq(hostDays(w.host, uri), { '2026-10-18': 5 }, 'after a reload')
  d.close()
  other.close()
})

check('…stored after all once there is room again', async () => {
  const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' } } } })
  const d = await w.device().open()
  await d.go(false)
  d.idb.full = true
  await d.store.logNumber(d.tracker(w.uri('number', 'water')), 3)
  await d.settle()
  d.idb.full = false
  await d.store.logNumber(d.tracker(w.uri('number', 'tea')), 1)
  await d.settle()
  eq(d.queued().length, 2)
  d.online = true
  await d.open()
  eq(hostDays(w.host, w.uri('number', 'water')), { '2026-10-18': 3 }, 'by the next page')
  d.close()
})

check('…and said when it can’t be sent either', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const d = await w.device().open()
  d.idb.full = true
  w.host.before = async (kind) => {
    throw xrpc(503, 'down')
  }
  await d.store.logNumber(d.tracker(w.uri('number', 'water')), 3)
  await wait(400)
  ok(d.said().includes('Couldn’t queue an offline change.'), show(d.said()))
  w.host.before = null
  await d.settle()
  eq(hostDays(w.host, w.uri('number', 'water')), { '2026-10-18': 3 })
  d.close()
})

check('…and no app update reloads the page over it', async () => {
  const listeners = {}
  let reloads = 0
  const real = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
  const sw = { controller: {}, ready: Promise.resolve({ update: async () => {} }), addEventListener: (type, fn) => void (listeners[type] = fn) }
  Object.defineProperty(globalThis, 'navigator', { configurable: true, value: { serviceWorker: sw } })
  globalThis.window = { addEventListener: () => {}, location: { reload: () => void reloads++ } }
  globalThis.document = { addEventListener: () => {} }
  const interval = globalThis.setInterval
  globalThis.setInterval = () => 0
  try {
    const version = await import('../src/utils/versionService.js')
    let stored = false
    version.reloadOnlyWhen(() => stored)
    version.init()
    await wait(0)
    listeners.controllerchange()
    version.applyPendingReload()
    eq([reloads, version.hasPendingReload()], [0, true])
    stored = true
    version.applyPendingReload()
    eq(reloads, 1)
  } finally {
    globalThis.setInterval = interval
    delete globalThis.window
    delete globalThis.document
    if (real) Object.defineProperty(globalThis, 'navigator', real)
  }
})

check('a long queue isn’t read again for every op a pass sends', async () => {
  const many = Object.fromEntries(Array.from({ length: 40 }, (_, i) => [`t${String(i).padStart(2, '0')}`, { ...WATER, name: `Water ${i}` }]))
  const w = world({ records: { [TC.number]: many } })
  const d = await w.device().open()
  await d.go(false)
  for (const rkey of Object.keys(many)) await d.store.logNumber(d.tracker(w.uri('number', rkey)), 1)
  eq(d.queued().length, 40)
  d.idb.read = 0
  await d.go(true)
  eq([d.queued().length, w.host.all(TC.entry).length], [0, 40], 'sent')
  // Once for the pass and once for the load after it, and a little over.
  ok(d.idb.read <= 40 * 4, `${d.idb.read} ops read to send 40`)
  d.close()
})

check('a write an earlier page left, sent while a load is out, stays on screen', async () => {
  const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' } } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  await d.go(false)
  await d.store.logNumber(d.tracker(uri), 7)
  await d.settle()
  // The next page's first pass fails, so its load begins with the entry queued.
  d.online = true
  let down = true
  w.host.before = async () => {
    if (down) throw xrpc(503, 'down')
  }
  let landed
  const listed = new Promise((r) => (landed = r))
  let release
  const gate = new Promise((r) => (release = r))
  w.host.listed = async (c) => {
    if (c !== TC.entry) return
    landed()
    await gate
  }
  await d.open({ settle: false })
  await listed
  // The listing was made before the entry got there; another log sends both.
  down = false
  await d.store.logNumber(d.tracker(w.uri('number', 'tea')), 1)
  await d.store.flush()
  await wait(300)
  await d.store.flush()
  eq(hostDays(w.host, uri), { '2026-10-18': 7 }, 'on the host')
  w.host.listed = null
  release()
  await wait(100)
  eq(d.days(uri), { '2026-10-18': 7 }, 'on screen')
  await d.copied()
  eq((d.copy().entriesByTracker[uri] || []).length, 1, 'in the copy')
  d.close()
})

// What stands in front of a host says of a write while the host is away, as
// the backend passes it on: the SDK gives a bare 404 this name itself.
const BARE = () => xrpc(404, 'XRPC Not Supported', 'XRPCNotSupported')
const notSaved = (d) => d.said().filter((m) => m.includes('couldn’t be saved'))

check('a write answered by a bare 404 waits, and goes once the host is back', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  for (const [what, away] of Object.entries({
    'a 404 the backend found bare': BARE,
    'a 404 with no name': () => xrpc(404, 'Proxy call failed (404)'),
    'a name nobody gives a record': () => xrpc(404, 'Route POST:/xrpc/x not found', 'Not Found'),
    'a 403 from in front of the host': () => xrpc(403, 'no clear answer', 'HOST_UNCLEAR'),
    'a 410, as the SDK numbers it': () => xrpc(400, 'no clear answer', 'HOST_UNCLEAR'),
    'a page where the backend was': () => xrpc(405, 'Proxy call failed (405)'),
    'a sign-in page in front of it': () => xrpc(401, 'Proxy call failed (401)'),
    'a backend switched off': () => xrpc(402, 'Proxy call failed (402)'),
  })) {
    w.host.before = async () => {
      throw away()
    }
    pass(DAY)
    const today = new Date().toISOString().slice(0, 10)
    await d.store.logNumber(d.tracker(uri), 3)
    await d.settle()
    eq([d.queued().length, notSaved(d), d.days(uri)[today]], [1, [], 3], what)
    w.host.before = null
    await d.refresh()
    eq([hostDays(w.host, uri)[today], d.queued()], [3, []], `${what}: once it is back`)
  }
  d.close()
})

check('…and one the host itself turns down is given up, and said', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  for (const no of [
    () => xrpc(404, 'Could not find repo', 'RepoNotFound'),
    () => xrpc(404, 'Could not find repo', 'InvalidRequest'),
    () => xrpc(404, 'Record not found', 'NotFound'),
    () => xrpc(403, 'This account may not write here', 'Forbidden'),
    () => xrpc(401, 'Authentication Required', 'AuthenticationRequired'),
    () => xrpc(413, 'Proxy call failed (413)'),
    () => xrpc(400, 'Record was at bafy', 'InvalidSwap'),
  ]) {
    const d = await w.device().open()
    w.host.before = async () => {
      throw no()
    }
    await d.store.logNumber(d.tracker(uri), 3)
    await d.settle()
    w.host.before = null
    await d.load()
    eq([d.queued(), notSaved(d), d.days(uri)], [[], ['A change couldn’t be saved and was reverted.'], {}], no().message)
    d.close()
  }
})

check('…one that never gets through doesn’t hold up the rest, and its private part waits with it', async () => {
  const w = world({
    records: {
      [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' } },
      [TC.dataset]: { ride: { name: 'Ride', inputMethod: 'form', visibility: 'public', fields: [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }] } },
    },
  })
  const space = `at:space/${w.did}/app.ethogram.personal/self`
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
  const d = await w.device().open()
  await d.go(false)
  const { rkey } = await d.store.addRow(d.tracker(w.uri('dataset', 'ride')), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }] })
  await d.store.logNumber(d.tracker(w.uri('number', 'water')), 3)
  await d.store.logNumber(d.tracker(w.uri('number', 'tea')), 1)
  let asked = 0
  w.host.before = async (kind, c, r) => {
    if (r !== rkey) return
    asked++
    throw BARE()
  }
  await d.go(true)
  eq([hostDays(w.host, w.uri('number', 'water')), hostDays(w.host, w.uri('number', 'tea'))], [{ '2026-10-18': 3 }, { '2026-10-18': 1 }], 'the ones behind it')
  eq(d.queued(), [`put entry/${rkey}`, `put entryPart/${rkey}`], 'what waits')
  eq([w.host.spaces.size, notSaved(d), d.rows(w.uri('dataset', 'ride')).length], [0, [], 1], 'its part, and nothing said')
  // It is asked again when something else is, or a while later (below), never over and over at once.
  await wait(300) // the offline logs' own flush
  const before = asked
  await wait(600)
  eq(asked, before, 'left alone')
  w.host.before = null
  await d.refresh()
  eq([w.host.get(TC.entry, rkey).fields.length, [...w.host.spaces.values()].map((v) => v.fields[0].value), d.queued()], [1, [150], []], 'both once it goes')
  d.close()
})

check('…a host that is away is asked about a few of them, not every one, and the next pass starts with the others', async () => {
  const names = range('2026-10-01', '2026-10-12')
  const w = world({ records: { [TC.number]: Object.fromEntries(names.map((n) => [`t${n}`, { ...WATER, name: n }])) } })
  const d = await w.device().open()
  await d.go(false)
  for (const n of names) await d.store.logNumber(d.tracker(w.uri('number', `t${n}`)), 1)
  const asked = []
  w.host.before = async (kind, c, r) => {
    asked.push(r)
    throw BARE()
  }
  d.online = true
  await d.store.flush()
  eq([asked.length, d.queued().length], [3, 12])
  await d.store.flush()
  eq([asked.length, new Set(asked).size], [6, 6], 'others than those')
  w.host.before = null
  await d.store.flush()
  eq([w.host.all(TC.entry).length, d.queued()], [12, []])
  d.close()
})

check('…and however many never get through, each of the others is asked', async () => {
  const names = ['a', 'b', 'c', 'd', 'e']
  const w = world({ records: { [TC.number]: Object.fromEntries(names.map((n) => [n, { ...WATER, name: n }])) } })
  const d = await w.device().open()
  await d.go(false)
  for (const n of names) await d.store.logNumber(d.tracker(w.uri('number', n)), 1)
  w.host.before = async () => {
    throw BARE()
  }
  d.online = true
  for (let i = 0; i < 2; i++) await d.store.flush() // every one of them, once
  const asked = []
  w.host.before = async (kind, c, r, record) => {
    const n = record.tracker.split('/').pop()
    asked.push(n)
    if ('abc'.includes(n)) throw BARE()
  }
  await d.store.flush()
  await d.store.flush()
  eq(w.host.all(TC.entry).map((e) => e.value.tracker.split('/').pop()).sort(), ['d', 'e'], `asked ${asked}`)
  eq([d.queued().length, notSaved(d)], [3, []])
  d.close()
})

check('…a space’s host with no such method has said so, and one that is away hasn’t', async () => {
  const w = world()
  const space = `at:space/${w.did}/app.ethogram.personal/self`
  const uri = `${space}/${w.did}/${TC.number}/pulse`
  w.host.spaces.set(`${space}|${TC.number}/pulse`, { $type: TC.number, ...WATER, name: 'Pills', visibility: 'unlisted', createdAt: '2026-10-01T10:00:00.000Z' })
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
  for (const [answer, left] of [
    [() => xrpc(501, 'Method Not Implemented', 'MethodNotImplemented'), 0],
    [() => xrpc(404, 'XRPCNotSupported', 'XRPCNotSupported'), 0],
    [() => xrpc(404, 'com.atproto.space.putRecord failed (HTTP 404)'), 1],
  ]) {
    const d = await w.device().open()
    w.host.before = async () => {
      throw answer()
    }
    await d.store.stepCounter(d.tracker(uri), 1)
    await d.settle()
    eq(d.queued().length, left, answer().message)
    w.host.before = null
    d.close()
  }
})

// What a pass couldn't send is tried again with nothing pressed (pass).
const DOWN = () => xrpc(503, 'down')
const LIMIT = (retryAfter) => Object.assign(xrpc(429, 'Too many requests', 'RateLimitExceeded'), { retryAfter })
/** A log the host turns away with `answer` until `w.host.before` is null, and how often it was asked. */
async function turnedAway(answer, { watched = false } = {}) {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const d = w.device()
  d.watched = watched
  await d.open()
  const asked = { n: 0 }
  w.host.before = async () => {
    asked.n++
    throw answer()
  }
  const uri = w.uri('number', 'water')
  await d.store.logNumber(d.tracker(uri), 3)
  await wait(300) // the log's own flush
  eq([asked.n, d.queued().length], [1, 1], 'turned away')
  const back = () => (w.host.before = null)
  return { w, d, uri, asked, back }
}

check('a write the host couldn’t take goes by itself once the host is back, asked less and less often', async () => {
  for (const [what, answer] of Object.entries({ 'a 503': DOWN, 'no answer': lost, 'a 404 from in front of the host': BARE })) {
    const { w, d, uri, asked, back } = await turnedAway(answer)
    await d.pass(4000)
    eq(asked.n, 2, `${what}: after about three seconds`)
    await d.pass(4000)
    eq(asked.n, 2, `${what}: not as soon the next time`)
    await d.pass(4000)
    eq(asked.n, 3, `${what}: after about six`)
    await d.pass(60 * 60 * 1000)
    ok(asked.n > 24 && asked.n < 40, `${what}: asked ${asked.n} times in an hour, every two minutes at most`)
    back()
    await d.pass(150 * 1000)
    eq([hostDays(w.host, uri), d.queued(), notSaved(d)], [{ '2026-10-18': 3 }, [], []], what)
    eq(d.timers.length, 0, 'nothing left to try')
    d.close()
  }
})

check('…starting over once one lands', async () => {
  const { w, d, uri, asked, back } = await turnedAway(DOWN)
  await d.pass(10 * 60 * 1000)
  back()
  await d.store.flush()
  eq(hostDays(w.host, uri), { '2026-10-18': 3 })
  w.host.before = async () => {
    asked.n++
    throw DOWN()
  }
  await d.store.logNumber(d.tracker(uri), 4)
  await wait(300)
  const before = asked.n
  await d.pass(4000)
  eq(asked.n, before + 1)
  d.close()
})

check('…a limit is waited for as long as the host asked', async () => {
  const { w, d, uri, asked, back } = await turnedAway(() => LIMIT(90))
  await d.pass(89 * 1000)
  eq(asked.n, 1)
  back()
  await d.pass(30 * 1000)
  eq(hostDays(w.host, uri), { '2026-10-18': 3 })
  d.close()
})

// ==== many at once =============================================================
// A tracker's entries go with it, and an import's days come in, two hundred to
// a request (outboxBatch.js). Anything but a plain yes ends where one at a time
// does.
const daysBack = (n, from = 1) => Array.from({ length: n }, (_, i) => day(-(i + from)))
const COUNTED_BEFORE = '2026-10-18T08:00:00.000Z'
async function yearsOf(n) {
  const w = world({ records: { [TC.number]: { steps: { name: 'Steps', inputMethod: 'value', visibility: 'public' }, listens: connected({ connectedAt: COUNTED_BEFORE }) } } })
  const uri = w.uri('number', 'steps')
  for (const date of daysBack(n)) w.host.put(TC.entry, await deterministicEntryRkey(uri, date), { $type: TC.entry, tracker: uri, trackerKind: 'number', date, value: 5, visibility: 'public', createdAt: `${date}T12:00:00.000Z` })
  return { w, uri, songs: w.uri('number', 'listens') }
}
/** What the host was asked to write, `before` in front of each request. */
const requests = (host, before = async () => {}) => {
  const list = []
  host.before = async (kind, c, rkey, what) => {
    list.push(kind === 'together' ? `${what[0].$type.split('#')[1]} ${what.length}` : `${kind} ${c.split('.').pop()}`)
    await before(kind, c, rkey, what, list.length)
  }
  return list
}

check('a tracker’s entries go after it two hundred at a time', async () => {
  const { w, uri } = await yearsOf(450)
  const d = await w.device().open()
  const asked = requests(w.host)
  await d.store.deleteTracker(d.tracker(uri))
  await d.settle()
  eq(asked, ['delete number', 'delete 200', 'delete 200', 'delete 50'])
  eq([w.host.all(TC.entry).length, w.host.get(TC.number, 'steps'), d.queued()], [0, undefined, []])
  d.close()
})

check('…a few go one at a time', async () => {
  const { w, uri } = await yearsOf(9)
  const d = await w.device().open()
  await d.store.deleteTracker(d.tracker(uri))
  await d.settle()
  eq([w.host.together, w.host.writes.length, w.host.all(TC.entry).length], [[], 10, 0])
  d.close()
})

check('…all of it or none, wherever the browser ends the page', async () => {
  for (let at = 1, over = false; !over; at++) {
    const { w, uri } = await yearsOf(30)
    const d = await w.device().open()
    let n = 0
    d.idb.done = () => ++n === at && d.kill()
    d.store.deleteTracker(d.tracker(uri))
    for (let i = 0; i < 80 && d.store; i++) await wait(10)
    d.idb.done = null
    over = !!d.store // it was never reached: every place has been tried
    d.kill()
    await d.open()
    const left = [w.host.all(TC.entry).length, !!w.host.get(TC.number, 'steps')]
    ok(['0,false', '30,true'].includes(String(left)), `ended at ${at}: ${left}`)
    eq(d.queued(), [], `ended at ${at}`)
    d.close()
  }
})

check('…an import’s days come in so, and one that is there after all is written as ever', async () => {
  for (const held of [false, true]) {
    const { w, songs } = await yearsOf(0)
    plays(w.host, daysBack(230), 2)
    const d = await w.device().open()
    const asked = requests(w.host)
    // Another device brings a day in between this one's read and its writes.
    if (held) await counted(w.host, songs, day(-40), 1)
    await d.store.backfillConnectedTracker(d.tracker(songs))
    await d.settle()
    const days = hostDays(w.host, songs)
    eq([Object.keys(days).length, Object.values(days).filter((v) => v !== 2), d.queued()], [230, [], []], `held ${held}`)
    eq([w.host.together, w.host.writes.length - w.host.taken], [[['create', 200], ['create', 30]], held ? 201 : 1], `held ${held}`)
    eq(asked.at(-1), 'put number', 'what the tracker says of it, last')
    d.close()
  }
})

check('…an entry another device has deleted already is no failure', async () => {
  const { w, uri } = await yearsOf(250)
  const d = await w.device().open()
  w.host.remove(TC.entry, await deterministicEntryRkey(uri, day(-7)))
  await d.store.deleteTracker(d.tracker(uri))
  await d.settle()
  eq([w.host.all(TC.entry).length, w.host.get(TC.number, 'steps'), d.queued(), d.said()], [0, undefined, [], []])
  eq(w.host.together.length, 2, 'the ones after it still go together')
  d.close()
})

check('…a form’s rows with a private part go alone, each before its part, and nothing in a space goes in one', async () => {
  const w = world({
    records: { [TC.dataset]: { lifts: { name: 'Lifts', inputMethod: 'form', visibility: 'public', fields: [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }] } } },
  })
  const uri = w.uri('dataset', 'lifts')
  const personal = personalOf(w.did)
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal, groups: [] }
  const inSpace = `${personal}/${w.did}/${TC.number}/pulse`
  w.host.spaces.set(`${personal}|${TC.number}/pulse`, { $type: TC.number, name: 'Pulse', inputMethod: 'value', createdAt: '2026-10-01T10:00:00.000Z' })
  const withPart = new Set()
  daysBack(60).forEach((date, i) => {
    const rkey = `3k${pad(i, 11)}`
    w.host.put(TC.entry, rkey, { $type: TC.entry, tracker: uri, trackerKind: 'dataset', date, fields: [{ key: 'km', value: 5 }], visibility: 'public', createdAt: `${date}T12:00:00.000Z` })
    if (i === 20 || i === 35) {
      withPart.add(rkey)
      w.host.spaces.set(`${personal}|${TC.entryPart}/${rkey}`, { $type: TC.entryPart, entry: w.uri('entry', rkey), tracker: uri, fields: [{ key: 'hr', value: 150 }], createdAt: `${date}T12:00:00.000Z` })
    }
    w.host.spaces.set(`${personal}|${TC.entry}/${rkey}`, { $type: TC.entry, tracker: inSpace, trackerKind: 'number', date, value: 60, createdAt: `${date}T12:00:00.000Z` })
  })
  const d = await w.device().open()
  eq([d.rows(uri).length, d.rows(inSpace).length], [60, 60])
  const went = []
  w.host.before = async (kind, c, rkey, what) => {
    if (kind !== 'together') return void went.push(`${c.split('.').pop()}/${rkey}`)
    if (what.some((x) => withPart.has(x.rkey) || x.collection !== TC.entry)) throw new Error('not one to go with others')
  }
  await d.store.deleteTracker(d.tracker(uri))
  await d.settle()
  ok(w.host.together.length > 0, 'the rest go together')
  for (const rkey of withPart) ok(went.indexOf(`entry/${rkey}`) >= 0 && went.indexOf(`entry/${rkey}`) < went.indexOf(`entryPart/${rkey}`), 'the row, then its part')
  const before = w.host.together.length
  await d.store.deleteTracker(d.tracker(inSpace))
  await d.settle()
  eq([w.host.together.length, w.host.repo.size, w.host.spaces.size, d.queued()], [before, 0, 0, []])
  d.close()
})

check('…one refused, lost, cut short or half done ends where one at a time does', async () => {
  const some = (host, writes) => writes.slice(0, 70).forEach((x) => host.remove(x.collection, x.rkey))
  const answers = {
    refused: { before: () => { throw xrpc(400, 'InvalidRequest') } },
    'no such method': { before: () => { throw xrpc(501, 'Method Not Implemented', 'MethodNotImplemented') } },
    lost: { before: () => { throw lost() } },
    down: { before: () => { throw xrpc(503, 'Service Unavailable') } },
    'done and lost': { after: () => { throw lost() } },
    'done and a 502': { after: () => { throw xrpc(502, 'Bad Gateway') } },
    'half an answer': { after: (writes) => writes.slice(0, 3) },
    'half done, and refused': { before: (host, writes) => { some(host, writes); throw xrpc(500, 'Internal Server Error') } },
  }
  for (const [name, { before, after }] of Object.entries(answers)) {
    const { w, uri } = await yearsOf(230)
    const d = await w.device().open()
    if (before) w.host.before = async (kind, c, rkey, writes) => kind === 'together' && before(w.host, writes)
    if (after) w.host.after = async (kind, c, rkey, writes) => (kind === 'together' ? after(writes) : undefined)
    await d.store.deleteTracker(d.tracker(uri))
    await d.settle()
    eq([w.host.all(TC.entry).length, w.host.get(TC.number, 'steps'), d.queued(), d.said()], [0, undefined, [], []], name)
    eq(w.host.together.length, 2, `${name}: each asked once`)
    eq(w.host.writes.filter(([kind, c]) => kind === 'delete' && c === TC.entry).length >= 230, true, name)
    d.close()
  }
})

check('…a limit met by one is waited for, and nothing else asked', async () => {
  const { w, uri } = await yearsOf(450)
  const d = await w.device().open()
  let n = 0
  const asked = requests(w.host, async () => {
    if (++n === 3) throw LIMIT(90)
  })
  await d.store.deleteTracker(d.tracker(uri))
  await wait(400)
  eq([asked, d.queued().length], [['delete number', 'delete 200', 'delete 200'], 250])
  await d.pass(89 * 1000)
  eq(asked.length, 3, 'not before')
  await d.pass(30 * 1000)
  await d.settle()
  eq([w.host.all(TC.entry).length, w.host.get(TC.number, 'steps'), d.queued()], [0, undefined, []])
  d.close()
})

check('…and where little is left of one, the rest goes as it always did', async () => {
  for (const [left, creates, deletes] of [[4000, 3, 3], [2400, 1, 3], [450, 1, 1]]) {
    const { w, uri, songs } = await yearsOf(450)
    plays(w.host, daysBack(450), 1)
    const d = await w.device().open()
    w.host.limit = { limit: 5000, remaining: left, resetIn: 900 }
    await d.store.backfillConnectedTracker(d.tracker(songs))
    await d.settle()
    await d.store.deleteTracker(d.tracker(uri))
    await d.settle()
    const of = (kind) => w.host.together.filter(([k]) => k === kind).length
    eq([of('create'), of('delete')], [creates, deletes], `${left} left`)
    eq([Object.keys(hostDays(w.host, songs)).length, hostDays(w.host, uri), d.queued()], [450, {}, []])
    d.close()
  }
})

check('…a page closed while one is out begins again with what it holds', async () => {
  for (const landed of [false, true]) {
    const { w, uri } = await yearsOf(230)
    const d = await w.device().open()
    const held = async (kind) => (kind === 'together' ? new Promise(() => {}) : undefined)
    if (landed) w.host.after = held
    else w.host.before = held
    await d.store.deleteTracker(d.tracker(uri))
    await wait(400)
    eq(d.queued().length, 230, 'all of them still queued')
    d.kill()
    w.host.before = w.host.after = null
    await d.open()
    eq([d.tracker(uri), w.host.all(TC.entry).length, w.host.get(TC.number, 'steps'), d.queued()], [undefined, 0, undefined, []], `landed ${landed}`)
    d.close()
  }
})

check('…and where the copy can’t hold what they did, they stay queued, sent once', async () => {
  const { w, uri } = await yearsOf(230)
  const d = await w.device().open()
  d.full = true
  d.idb.bad.shut = true
  await d.store.deleteTracker(d.tracker(uri))
  await d.settle()
  await d.pass(10 * 60 * 1000)
  eq([w.host.all(TC.entry).length, w.host.writes.length, d.queued().length], [0, 231, 231])
  d.full = false
  d.idb.bad = {}
  at('2026-10-18T10:20:00.000Z')
  await d.pass(10 * 60 * 1000)
  await d.refresh()
  eq([w.host.writes.length, d.queued()], [231, []], 'and then')
  d.close()
})

check('…a sign-out meanwhile stops it there', async () => {
  const { w, uri } = await yearsOf(450)
  const d = await w.device().open()
  let go = null
  w.host.after = (kind) => (kind === 'together' ? new Promise((r) => (go = r)) : undefined)
  await d.store.deleteTracker(d.tracker(uri))
  await wait(400)
  d.store.resetTrackers()
  go()
  await wait(300)
  eq([w.host.together, w.host.all(TC.entry).length, d.queued().length], [[['delete', 200]], 250, 250])
  d.close()
})

check('…and another tab sends each of them once, and nothing over what is newer', async () => {
  const { w, uri, songs } = await yearsOf(230)
  plays(w.host, daysBack(230), 2)
  const d = await w.device().open()
  const other = await tabOf(w, d)
  // The first tab's request is out; the other has the same queue, and a tap of its own.
  let go = null
  w.host.before = (kind) => {
    if (kind !== 'together' || go) return undefined
    return new Promise((r) => (go = r))
  }
  await d.store.deleteTracker(d.tracker(uri))
  await wait(400)
  await other.store.flush()
  await other.store.backfillConnectedTracker(other.tracker(songs))
  go()
  await d.settle()
  await other.settle()
  eq([w.host.all(TC.entry).filter((e) => e.value.tracker === uri).length, w.host.get(TC.number, 'steps'), d.queued()], [0, undefined, []])
  const days = hostDays(w.host, songs)
  eq([Object.keys(days).length, Object.values(days).filter((v) => v !== 2)], [230, []])
  other.close()
  d.close()
})

check('…and what another tab logs over one of them waits for the answer, and stands', async () => {
  // Twelve days cleared in one tab go in one request; while it is out, the
  // other logs them again.
  for (const answer of ['lands', 'never gets there', 'never comes']) {
    const { w, uri } = await yearsOf(12)
    const first = w.device()
    first.locks = new Locks()
    await first.open()
    const tab = await tabOf(w, first)
    first.online = false
    for (const date of daysBack(12)) await first.store.clearDay(first.tracker(uri), date)
    first.online = true
    let answerNow
    const way = new Promise((r) => (answerNow = r))
    w.host.before = async (kind) => {
      if (kind !== 'together') return
      await way
      if (answer === 'never gets there') throw xrpc(502, 'down')
    }
    const slow = first.store.flush()
    await wait(60)
    eq(w.host.together, [['delete', 12]])
    const again = daysBack(12)
    for (const date of again) await tab.store.logNumber(tab.tracker(uri), 9, { date })
    const later = tab.store.flush()
    await wait(60)
    eq(w.host.writes.length, 0, `${answer}: they wait`)
    // That one never: the first tab is asleep in the background. Its turns are
    // taken from it all at once, not one in every 35 seconds.
    if (answer === 'never comes') await tab.pass(40 * 1000)
    else answerNow()
    await later
    await tab.settle()
    if (answer !== 'never comes') await slow.then(() => first.settle())
    eq(hostDays(w.host, uri), Object.fromEntries(again.map((date) => [date, 9]).sort()), answer)
    eq([tab.queued(), first.locks.held.size], [[], 0], answer)
    tab.close()
    first.page.dead = true
    answerNow()
    await wait(30)
  }
})

check('…never for a sign-in that ended, or one without the permission', async () => {
  for (const answer of [
    () => xrpc(401, 'Ended', 'FRONTEND_SESSION_INVALID'),
    () => xrpc(401, 'Ended', 'OAUTH_SESSION_MISSING'),
    () => Object.assign(xrpc(403, 'Not allowed', 'SCOPE_MISSING'), { base: true }),
  ]) {
    const { d, asked } = await turnedAway(answer, { watched: true })
    await d.pass(60 * 60 * 1000)
    await d.look(false)
    await d.look(true)
    eq([asked.n, d.queued().length], [1, 1], answer().code)
    d.close()
  }
})

check('…not while the page is out of sight, and at once when it is looked at again', async () => {
  const { w, d, uri, asked, back } = await turnedAway(DOWN, { watched: true })
  await d.look(false)
  await d.pass(60 * 60 * 1000)
  eq(asked.n, 1, 'out of sight')
  back()
  await d.look(true)
  eq(hostDays(w.host, uri), { '2026-10-18': 3 }, 'at once')
  // With nothing waiting, a look asks nothing of the host.
  const writes = w.host.writes.length
  await d.look(false)
  await d.look(true)
  eq(w.host.writes.length, writes)
  d.close()
})

check('…nor offline, nor after a sign-out', async () => {
  const off = await turnedAway(DOWN)
  off.d.online = false
  await off.d.pass(60 * 60 * 1000)
  eq(off.asked.n, 1, 'offline')
  off.back()
  await off.d.go(true)
  eq(hostDays(off.w.host, off.uri), { '2026-10-18': 3 }, 'back online')
  off.d.close()
  const { d, asked } = await turnedAway(DOWN)
  d.store.resetTrackers()
  await d.pass(60 * 60 * 1000)
  eq(asked.n, 1, 'signed out')
  const held = await turnedAway(DOWN)
  held.d.store.closeForDeletion()
  await held.d.pass(60 * 60 * 1000)
  eq(held.asked.n, 1, 'the account is being deleted')
  held.d.close()
})

check('…nor does each try say again that the change is kept nowhere', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const d = await w.device().open()
  d.idb.full = true
  w.host.before = async () => {
    throw DOWN()
  }
  await d.store.logNumber(d.tracker(w.uri('number', 'water')), 3)
  await wait(300)
  eq(d.said(), ['Couldn’t queue an offline change.'])
  d.toasts.length = 0 // dismissed
  await d.pass(10 * 60 * 1000)
  eq(d.said(), [])
  await d.store.logNumber(d.tracker(w.uri('number', 'water')), 4)
  await wait(300)
  eq(d.said(), ['Couldn’t queue an offline change.'], 'of another change')
  d.close()
})

check('…and a queue left from before a sign-in is asked about again while the host doesn’t answer', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  await d.go(false)
  await d.store.logNumber(d.tracker(uri), 3)
  await d.settle()
  d.online = true
  w.host.collections = null
  await d.open({ settle: false, signedIn: true })
  await wait(100)
  eq([w.host.writes.length, d.queued().length], [0, 1], 'not sent unasked')
  w.host.collections = [TC.number]
  await d.pass(5000)
  eq([hostDays(w.host, uri), d.queued()], [{ '2026-10-18': 3 }, []])
  d.close()
})

// ==== numbers a record can't hold ===============================================
// atproto has integers alone, and a host takes only the safe ones (the fake
// one answers as it does). What isn't one is refused here first, before the
// screen shows it: a host's refusal comes after, and null, which is what NaN
// is in JSON, a host takes.
const TOO_BIG = 1e16
const HUGE = 'That number is too large to save.'
const ODD = 'That wasn’t saved: one of its numbers can’t be kept.'
const KEPT = {
  [TC.number]: { water: WATER, pages: { name: 'Pages', inputMethod: 'value', unit: 'pages', visibility: 'public' } },
  [TC.time]: { focus: { name: 'Focus', inputMethod: 'clock', visibility: 'public' } },
  [TC.dataset]: { lifts: { name: 'Lifts', inputMethod: 'form', visibility: 'public', fields: [{ key: 'reps', label: 'Reps', type: 'number' }] } },
  [TC.game]: { chess: { name: 'Chess', format: 'solo', roundFields: [{ key: 'pts', label: 'Points', type: 'number' }], scoring: { key: 'pts', aggregation: 'sum' }, visibility: 'public' } },
}
const reps = (value) => ({ fields: [{ key: 'reps', value }] })
const round = (value) => ({ fields: [{ key: 'pts', value }] })
const AIM = { type: 'reach', aggregation: 'sum', targetValue: TOO_BIG }

check('a number a record can’t hold is refused before the screen shows it', async () => {
  const w = world({ records: KEPT })
  const d = await w.device().open()
  const t = (kind, rkey) => d.tracker(w.uri(kind, rkey))
  const water = () => t('number', 'water')
  const lifts = () => t('dataset', 'lifts')
  const chess = () => t('game', 'chess')
  await d.store.logNumber(water(), Number.MAX_SAFE_INTEGER - 1, { date: '2026-10-17' })
  await d.store.addRow(lifts(), reps(5))
  const row = d.rows(lifts().uri)[0]
  const { rkey: match } = await d.store.startGameSession(chess())
  const challenge = await d.store.createChallenge({ name: 'Swim', substrate: 'number', goal: { ...AIM, targetValue: 10 } })
  await d.settle()
  const seen = () => show([d.state.trackers, d.state.entriesByTracker, d.state.challenges])
  const no = (res) => res?.ok === false
  const noDays = { date: '2026-10-17', op: 'add' }
  for (const [name, write, refused, words] of [
    ['a log with a fraction', () => d.store.logNumber(water(), 7.5), no, ODD],
    ['a log too large', () => d.store.logNumber(water(), TOO_BIG), no, HUGE],
    ['a log that is no number', () => d.store.logNumber(water(), NaN), no, ODD],
    ['one that takes its day too far', () => d.store.logNumber(water(), 5, noDays), no, HUGE],
    ['a day edited', () => d.store.editDay(water(), '2026-10-17', TOO_BIG), no, HUGE],
    ['a counter’s tap', () => d.store.stepCounter(water(), 0.5), no, ODD],
    ['a counter’s tap too far', () => d.store.stepCounter(water(), 5, { date: '2026-10-17' }), no, HUGE],
    ['a session', () => d.store.addTimeEntry(t('time', 'focus'), { startedAt: '2026-10-18T08:00:00.000Z', endedAt: '2026-10-18T09:00:00.000Z', durationSeconds: 1e300 }), no, HUGE],
    ['a row', () => d.store.addRow(lifts(), reps(7.5)), no, ODD],
    ['a row edited', () => d.store.editRow(lifts(), row, reps(TOO_BIG)), no, HUGE],
    ['a round', () => d.store.addGameRound(chess(), { rkey: match }, round(0.1)), no, ODD],
    ['a past match', () => d.store.logGameSession(chess(), { rounds: [round(TOO_BIG)] }), no, HUGE],
    ['rounds whose total is too large', () => d.store.logGameSession(chess(), { rounds: [round(Number.MAX_SAFE_INTEGER), round(5)] }), no, HUGE],
    ['a new tracker', () => d.store.createTracker('number', { name: 'Steps', inputMethod: 'value', goal: AIM }), (x) => x === null, HUGE],
    ['a tracker’s settings', () => d.store.updateTracker(water(), { scale: 1.5 }), (x) => x === false, ODD],
    ['a goal', () => d.store.setGoal(water(), AIM), (x) => x === false, HUGE],
    ['a new challenge', () => d.store.createChallenge({ name: 'Run', substrate: 'number', goal: AIM }), (x) => x === null, HUGE],
    ['a challenge edited', () => d.store.updateChallenge(challenge, { goal: AIM }), (x) => x === false, HUGE],
  ]) {
    const before = seen()
    const sent = w.host.writes.length
    d.toasts.splice(0)
    const res = await write()
    ok(refused(res), `${name}: answered ${show(res)}`)
    eq(d.said(), [words], `${name}: said`)
    eq(seen(), before, `${name}: on screen`)
    eq(d.queued(), [], `${name}: queued`)
    await wait(5)
    eq(w.host.writes.length, sent, `${name}: sent`)
  }
  // What was refused is in nothing's way.
  d.toasts.splice(0)
  await d.store.stepCounter(water(), 2)
  await d.store.editRow(lifts(), row, reps(8))
  await d.settle()
  eq([hostDays(w.host, water().uri)['2026-10-18'], w.host.get(TC.entry, row.rkey).fields, d.said()], [2, reps(8).fields, []], 'the next writes')
  d.close()
})

check('…nor does a private column’s get as far as its part', async () => {
  const w = world({ records: { [TC.dataset]: { ride: { name: 'Ride', inputMethod: 'form', visibility: 'public', fields: [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }] } } } })
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: personalOf(w.did), groups: [] }
  const d = await w.device().open()
  const ride = d.tracker(w.uri('dataset', 'ride'))
  const both = (hr) => ({ fields: [{ key: 'km', value: 10 }, { key: 'hr', value: hr }] })
  const { rkey } = await d.store.addRow(ride, both(150))
  await d.settle()
  const sent = w.host.writes.length
  eq([await d.store.addRow(ride, both(150.5)), await d.store.editRow(ride, d.rows(ride.uri)[0], both(TOO_BIG))], [{ ok: false }, { ok: false }])
  await d.settle()
  eq([d.rows(ride.uri).map((e) => e.value.fields), w.host.writes.length, d.said()], [[both(150).fields], sent, [ODD, HUGE]])
  // A writer that asks nobody: the queue takes neither of a row's two records.
  const row = d.rows(ride.uri)[0]
  await d.store.deleteRow(ride, row)
  await d.settle()
  const bad = structuredClone(row)
  for (const fields of [bad.value.fields, bad.part.value.fields]) fields.find((f) => f.key === 'hr').value = 150.5
  await d.store.restoreEntry(ride, bad)
  await d.settle()
  eq([w.host.get(TC.entry, rkey), [...w.host.spaces.keys()], d.queued()], [undefined, [], []], 'its entry isn’t sent alone')
  d.close()
})

check('…and the queue takes none from a writer that doesn’t ask, which the next load puts right', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const d = await w.device().open()
  await d.store.savePreferences({ units: 'metric' })
  await d.settle()
  const sent = w.host.writes.length
  await d.store.savePreferences({ units: 'imperial', odd: NaN })
  eq([d.queued(), d.said()], [[], [ODD]])
  await d.settle()
  eq(w.host.writes.length, sent, 'sent')
  await d.load()
  eq([d.state.preferences.value.units, 'odd' in d.state.preferences.value], ['metric', false], 'after a load')
  await d.store.savePreferences({ units: 'imperial' })
  await d.settle()
  eq(w.host.get(TC.preferences, 'self').units, 'imperial', 'the next one')
  d.close()
})

check('…and a day a connected tracker’s source makes too large is left out, not tried over and over', async () => {
  const sum = { connection: connection({ collection: 'com.example.amount', metric: 'sum', field: 'n', dateField: 'at' }) }
  const w = world({ records: { [TC.number]: { total: { name: 'Total', inputMethod: 'value', visibility: 'public', ...sum } } } })
  const uri = w.uri('number', 'total')
  const put = (rkey, date, n) => w.host.put('com.example.amount', rkey, { at: `${date}T09:00:00.000Z`, n })
  put('a', '2026-10-16', 4)
  put('b', '2026-10-17', Number.MAX_SAFE_INTEGER)
  put('c', '2026-10-17', 9)
  put('d', '2026-10-18', 6)
  let reads = 0
  w.host.reads = async (c) => void (c === 'com.example.amount' && reads++)
  const d = await w.device().open()
  await wait(300)
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-16': 4, '2026-10-18': 6 }, 'on the host')
  eq([d.days(uri), d.said(), d.queued()], [{ '2026-10-16': 4, '2026-10-18': 6 }, [], []], 'on screen')
  ok(reads <= 2, `its source was read ${reads} times`)
  d.close()
})

// ==== this device's copy ========================================================
const OLD_COPY = (did) => `tracker-cache-v2-${did}`
const copyRows = (d) => [...d.idb.copy.keys()].map((k) => k.split('|').slice(1).join('|'))
/** The page opens, and nothing it asks the host to list comes back until `let go()`. */
async function openHeld(w, d, { until = 'ready', before } = {}) {
  let go
  const gate = new Promise((r) => (go = r))
  const held = async (store) => {
    await before?.(store)
    w.host.reads = () => gate
  }
  await d.open({ settle: false, before: held })
  for (let n = 0; d.state.status !== until && n < 400; n++) await wait(5)
  return () => {
    w.host.reads = null
    go()
  }
}
/** What a page paints, as plain values. */
const SLICES = ['trackers', 'entriesByTracker', 'entryParts', 'folderParts', 'folders', 'challenges', 'participations', 'follows', 'likes', 'blocks', 'dashboards', 'widgets', 'preferences', 'progress', 'referral', 'profile', 'runningTimer', 'checkins', 'checkinRecords', 'levelSaid']
const painted = (d) => JSON.parse(JSON.stringify(Object.fromEntries(SLICES.map((k) => [k, d.state[k] ?? null]))))

check('a log touches the one row of the copy it is in', async () => {
  const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' } } } })
  const d = await w.device().open()
  for (const k of ['water', 'tea']) await d.store.logNumber(d.tracker(w.uri('number', k)), 1)
  await d.settle()
  d.idb.saves = []
  await d.store.stepCounter(d.tracker(w.uri('number', 'water')), 1)
  await d.settle()
  eq(d.idb.saves, [[`${w.did}|e|${w.uri('number', 'water')}`, `${w.did}|`]], 'its entries, and the head')
  eq(d.local.has(OLD_COPY(w.did)), false, 'and nothing of it in localStorage')
  d.close()
})

check('…and wherever the browser ends the page, the next one counts on from what the host or the queue holds', async () => {
  for (let at = 1; at < 40; at++) {
    const w = world({ records: { [TC.number]: { water: WATER } } })
    const uri = w.uri('number', 'water')
    const day = '2026-10-18'
    const d = await w.device().open()
    await d.store.stepCounter(d.tracker(uri), 1)
    await d.settle()
    // Three taps, and the page gone as the `at`th transaction after them is kept.
    let n = 0
    d.idb.done = () => ++n === at && d.kill()
    for (let i = 0; i < 3 && d.store; i++) {
      d.store.stepCounter(d.tracker(uri), 1)
      await wait(i === 1 ? 260 : 20)
    }
    for (let i = 0; i < 60 && d.store; i++) await wait(10)
    d.idb.done = null
    const over = !!d.store // it was never reached: every place has been tried
    d.kill()
    const host = hostDays(w.host, uri)[day]
    const queued = [...d.idb.rows.values()].find((o) => o.record?.tracker === uri)?.record.value || 0
    const go = await openHeld(w, d)
    eq(d.days(uri)[day], Math.max(host, queued), `painted, ended at ${at} (host ${host}, queued ${queued})`)
    await d.store.stepCounter(d.tracker(uri), 1)
    go()
    await d.settle()
    eq(hostDays(w.host, uri)[day], Math.max(host, queued) + 1, `after one more, ended at ${at}`)
    d.close()
    if (over) {
      ok(at > 8, `only ${at} places were tried`)
      return
    }
  }
  throw new Error('it never came to an end')
})

check('what was only queued when the page went is painted with the copy, whatever it was', async () => {
  const focus = { name: 'Focus', inputMethod: 'clock', visibility: 'public' }
  const ride = { name: 'Ride', inputMethod: 'form', visibility: 'public', fields: [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }] }
  const acts = {
    'a count': (d, u) => d.store.stepCounter(d.tracker(u('number', 'water')), 1),
    'a day cleared': (d, u) => d.store.clearDay(d.tracker(u('number', 'tea'))),
    'a row with a private column': (d, u) => d.store.addRow(d.tracker(u('dataset', 'ride')), { fields: [{ key: 'km', value: 12 }, { key: 'hr', value: 140 }] }),
    'a private value changed': (d, u) => d.store.editRow(d.tracker(u('dataset', 'ride')), d.rows(u('dataset', 'ride'))[0], { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 155 }] }),
    'a clock started': (d, u) => d.store.startClock(d.tracker(u('time', 'focus'))),
    'a tracker renamed': (d, u) => d.store.updateTracker(d.tracker(u('number', 'water')), { ...d.tracker(u('number', 'water')).value, name: 'Aqua' }),
    'a tracker deleted': (d, u) => d.store.deleteTracker(d.tracker(u('number', 'tea'))),
    'an area': (d, u) => d.store.createFolder({ name: 'Body', members: [u('number', 'water')] }),
    'a setting': (d) => d.store.savePreferences({ theme: 'dark' }),
    'someone followed': (d) => d.store.followUser('did:plc:mira'),
  }
  for (const [what, act] of Object.entries(acts)) {
    const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' } }, [TC.dataset]: { ride }, [TC.time]: { focus } } })
    const space = personalOf(w.did)
    globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
    const d = await w.device().open()
    await d.store.logNumber(d.tracker(w.uri('number', 'tea')), 2)
    await d.store.addRow(d.tracker(w.uri('dataset', 'ride')), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }] })
    await d.settle()
    await d.load()
    await d.go(false)
    d.idb.bad.shut = true // the copy is as it was before this
    const before = show(painted(d))
    await act(d, w.uri)
    await wait(30)
    const want = painted(d)
    ok(show(want) !== before, `${what} changed nothing`)
    ok(d.queued().length > 0, `${what} queued nothing`)
    d.kill()
    d.idb.bad = {}
    const go = await openHeld(w, d)
    const got = painted(d)
    // As a load lays the queue over what it read: a tracker goes to its place
    // by date, and a record is named by its uri whether or not it has a cid.
    for (const x of [want, got]) {
      x.trackers.sort((a, b) => (a.uri < b.uri ? -1 : 1))
      const rows = (l) => l.map(({ rkey, value, part }) => ({ rkey, value, part: part && { value: part.value, own: part.entryFields } }))
      for (const k of SLICES) if (Array.isArray(x[k]) && k !== 'trackers') x[k] = rows(x[k])
      x.entriesByTracker = Object.fromEntries(Object.keys(x.entriesByTracker).sort().filter((u) => x.entriesByTracker[u].length).map((u) => [u, rows(x.entriesByTracker[u])]))
      for (const k of ['preferences']) x[k] = x[k]?.value
    }
    for (const k of SLICES) eq(got[k], want[k], `${what}: ${k}`)
    go()
    await d.go(true)
    await d.load()
    eq(d.queued(), [], `${what}: sent`)
    d.close()
  }
})

check('…once: a log on a private tracker that the copy holds too, and one taken back', async () => {
  const w = world()
  const space = personalOf(w.did)
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
  w.host.spaces.set(`${space}|${TC.number}/pulse`, { $type: TC.number, ...WATER, name: 'Pulse', createdAt: '2026-10-18T10:00:00.000Z' })
  w.host.spaces.set(`${space}|${TC.list}/diary`, { $type: TC.list, name: 'Diary', inputMethod: 'note', createdAt: '2026-10-18T10:00:00.000Z' })
  const [pulse, diary] = [[TC.number, 'pulse'], [TC.list, 'diary']].map(([c, rkey]) => `${space}/${w.did}/${c}/${rkey}`)
  const d = await w.device().open()
  await d.store.addListEntry(d.tracker(diary), { text: 'One' })
  await d.settle()
  await d.go(false)
  await d.store.stepCounter(d.tracker(pulse), 1)
  await d.store.addListEntry(d.tracker(diary), { text: 'Two' })
  await wait(300)
  eq(d.queued().length, 2)
  // The copy has both; the first note, taken back, is still in it.
  d.idb.bad.shut = true
  await d.store.deleteListEntry(d.tracker(diary), d.rows(diary).find((e) => e.value.note === 'One'))
  await wait(20)
  d.kill()
  d.idb.bad = {}
  const go = await openHeld(w, d)
  eq([d.rows(pulse).map((e) => e.value.value), d.rows(diary).map((e) => e.value.note)], [[1], ['Two']])
  go()
  await d.go(true)
  const held = (c) => [...w.host.spaces].filter(([k]) => k.startsWith(`${space}|${c}/`)).map(([, v]) => v.value ?? v.note)
  eq([d.queued(), held(TC.entry).length], [[], 2], 'sent')
  await d.load()
  eq([d.rows(pulse).length, d.rows(diary).length], [1, 1])
  d.close()
})

check('…in one go: no moment shows the copy without them, and nothing is sent or read before', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  d.close()
  await wait(50)
  const [op] = [...d.idb.copy.values()].filter((r) => r.key.includes('|e|')).map((r) => JSON.parse(r.text)[0])
  const record = { ...op.value, value: 5 }
  const key = `${w.did}::${TC.entry}::${op.rkey}`
  d.idb.rows.set(key, { key, id: 'x', did: w.did, type: 'put', collection: TC.entry, rkey: op.rkey, space: null, record, ts: Date.now() })
  d.idb.made.add('tracker-outbox-v2')
  const writes = w.host.writes.length
  const go = await openHeld(w, d, { until: 'idle' })
  const flushed = d.store.flush()
  const seen = []
  for (let n = 0; n < 200 && d.state.status !== 'ready'; n++) {
    seen.push([d.state.status, d.state.trackers.length, w.host.writes.length - writes])
    await wait(0)
  }
  ok(seen.length > 0 && seen.every((x) => show(x) === show(['idle', 0, 0])), show(seen.at(-1)))
  eq(d.days(uri), { '2026-10-18': 5 }, 'the first it shows')
  await flushed
  eq(hostDays(w.host, uri), { '2026-10-18': 5 }, 'sent after')
  go()
  await d.settle()
  d.close()
})

check('a sign-out while the copy is read, or a moment after a change, leaves nothing of it', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  ok(copyRows(d).length > 3, 'a copy')
  // A change whose save is still to come.
  d.store.stepCounter(d.tracker(uri), 1)
  await wait(0)
  d.store.resetTrackers({ forgetSnapshot: true })
  eq(d.copy(), null, 'at once')
  await wait(400)
  eq([copyRows(d), [...d.local.keys()].filter((k) => k.includes('cache'))], [[], []], 'a moment later')
  // And with the read under way.
  await d.open()
  await d.settle()
  d.close()
  await wait(50)
  await d.open({ settle: false })
  eq(d.state.status, 'idle')
  const { store } = d
  store.resetTrackers({ forgetSnapshot: true })
  await wait(400)
  eq([store.getTrackerState().status, store.getTrackerState().trackers, copyRows(d)], ['idle', [], []], 'while it was read')
  d.close()
})

check('…and of another account’s, or one whose page closed before its rows had gone', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const d = await w.device().open()
  const other = `${w.did}x`
  d.idb.copy.set(`${other}|`, { key: `${other}|`, text: '{"v":1,"order":[]}' })
  d.idb.copy.set(`${other}|s|self`, { key: `${other}|s|self`, text: '{}' })
  const mine = copyRows(d).length - 2
  d.store.forgetAccountOnDevice(other)
  await wait(50)
  eq([...d.idb.copy.keys()].filter((k) => k.startsWith(`${other}|`)), [], 'another’s')
  d.idb.bad.mute = true
  d.store.resetTrackers({ forgetSnapshot: true })
  await wait(50)
  d.kill()
  d.idb.bad = {}
  ok(copyRows(d).length >= mine, 'its rows are still there')
  await openHeld(w, d, { until: 'loading' })
  eq([d.state.status, d.state.trackers], ['loading', []], 'never painted')
  d.store.sweepCopies()
  await wait(50)
  eq([copyRows(d), d.local.has(OLD_COPY(w.did))], [[], false], 'swept')
  w.host.reads = null
  d.close()
})

check('the copy an older build kept is moved over once, and let go only when it has been read back', async () => {
  const w = world({ records: { [TC.number]: { water: WATER }, [TC.list]: { notes: { name: 'Notes', inputMethod: 'note', visibility: 'public' } } } })
  const uri = w.uri('number', 'water')
  const d = w.device()
  d.noDatabase = true // the older build's way
  await d.open()
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  const want = painted(d)
  const old = d.local.get(OLD_COPY(w.did))
  ok(old, 'the old copy')
  d.close()
  d.noDatabase = false
  const steps = []
  d.idb.done = (name, wrote) => name === COPY && wrote.length && steps.push(d.local.has(OLD_COPY(w.did)))
  let go = await openHeld(w, d)
  eq(painted(d), want, 'painted from it')
  eq([d.local.get(OLD_COPY(w.did)), copyRows(d)], [old, []], 'untouched until there is something to save')
  await d.store.stepCounter(d.tracker(uri), 1)
  go()
  await d.settle()
  eq([steps[0], d.local.has(OLD_COPY(w.did)), d.copy().entriesByTracker[uri][0].value.value], [true, false, 2], 'moved')
  d.close()
  d.idb.done = null
  // Rows that don't read back are no copy: the old value stays, brought up to date.
  d.local.set(OLD_COPY(w.did), old)
  d.idb.copy.clear()
  d.idb.done = (name, wrote) => name === COPY && wrote.length && d.idb.copy.delete(wrote.find((k) => k.includes('|e|')))
  go = await openHeld(w, d)
  await d.store.stepCounter(d.tracker(uri), 1)
  await wait(400)
  eq(JSON.parse(d.local.get(OLD_COPY(w.did))).entriesByTracker[uri][0].value.value, 2, 'kept')
  d.idb.done = null
  go()
  d.close()
})

check('an account too long for localStorage has a copy, and one that can be kept nowhere paints no old one', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = w.device()
  d.room = 600
  await d.open()
  for (let i = 0; i < 3; i++) await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  d.close()
  let go = await openHeld(w, d)
  eq(d.days(uri), { '2026-10-18': 3 }, 'painted')
  go()
  await d.settle()
  // The device is full: what it holds can't follow any more.
  d.idb.bad.full = true
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  eq([hostDays(w.host, uri), d.queued()], [{ '2026-10-18': 4 }, []], 'sent')
  d.kill()
  d.idb.bad = {}
  go = await openHeld(w, d, { until: 'loading' })
  eq([d.state.status, d.days(uri)], ['loading', {}], 'not loaded yet, rather than three')
  go()
  await d.settle()
  eq(d.days(uri), { '2026-10-18': 4 })
  eq([d.copy().entriesByTracker[uri].length, d.local.has(OLD_COPY(w.did))], [1, false], 'and a copy again')
  d.close()
})

check('…nor where localStorage has no room to say so', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  d.full = true
  d.idb.bad.full = true
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-18': 2 }, 'sent')
  d.kill()
  d.full = false
  d.idb.bad = {}
  const go = await openHeld(w, d, { until: 'loading' })
  eq([d.state.status, d.days(uri)], ['loading', {}], 'not loaded yet, rather than one')
  go()
  await d.settle()
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  eq(hostDays(w.host, uri), { '2026-10-18': 3 })
  d.close()
})

check('where the copy can’t be kept, nor let go of, every change is still sent, once', async () => {
  for (const [all, name] of [[false, 'the queue is kept'], [true, 'nothing is']]) {
    const w = world({ records: { [TC.number]: { water: WATER, run: { ...WATER, name: 'Run' }, walk: { ...WATER, name: 'Walk' } } } })
    const uris = ['water', 'run', 'walk'].map((r) => w.uri('number', r))
    const d = await w.device().open()
    d.full = true
    d.idb.bad.shut = true
    d.idb.shut = all
    for (const uri of uris) await d.store.stepCounter(d.tracker(uri), 1)
    await d.settle()
    await d.pass(10 * 60 * 1000)
    eq(uris.map((uri) => hostDays(w.host, uri)), uris.map(() => ({ '2026-10-18': 1 })), `${name}: at the host`)
    eq([w.host.writes.length, d.queued().length], [3, all ? 0 : 3], `${name}: sent once, and what is queued`)
    // Room again: what waited for the copy goes, and isn't sent again.
    d.full = false
    d.idb.bad = {}
    d.idb.shut = false
    at('2026-10-18T10:20:00.000Z')
    await d.pass(10 * 60 * 1000)
    await d.store.stepCounter(d.tracker(uris[0]), 1)
    await d.settle()
    eq([w.host.writes.length, d.queued()], [4, []], `${name}: and then`)
    d.close()
    d.online = false
    await openHeld(w, d)
    eq(d.days(uris[0]), { '2026-10-18': 2 }, `${name}: painted`)
    d.close()
  }
})

check('…nor held up by it, and what another device writes over one meanwhile is taken', async () => {
  const names = ['water', 'run', 'walk', 'swim']
  const w = world({ records: { [TC.number]: Object.fromEntries(names.map((name) => [name, { ...WATER, name }])) } })
  const uris = names.map((r) => w.uri('number', r))
  const d = await w.device().open()
  d.full = true
  d.idb.bad.mute = true
  for (const uri of uris) d.store.stepCounter(d.tracker(uri), 1)
  await wait(300)
  // The database has 5 s to answer: once for a save, once to let the rows go.
  await d.pass(5 * 1000)
  await d.pass(6 * 1000)
  eq(uris.map((uri) => hostDays(w.host, uri)), uris.map(() => ({ '2026-10-18': 1 })), 'at the host')
  const { rkey, value } = w.host.all(TC.entry).find((e) => e.value.tracker === uris[0])
  pass(MIN)
  w.host.put(TC.entry, rkey, { ...value, value: 5, updatedAt: new Date().toISOString() })
  await d.store.load()
  eq([d.queued().length, d.days(uris[0]), d.days(uris[1])], [4, { '2026-10-18': 5 }, { '2026-10-18': 1 }], 'loaded')
  d.store.stepCounter(d.tracker(uris[0]), 1)
  await wait(300)
  await d.pass(11 * 1000)
  eq(hostDays(w.host, uris[0]), { '2026-10-18': 6 }, 'one more')
  d.close()
})

check('a save the browser dropped is made again at once, and nothing is given up for it', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = w.device()
  d.room = 600
  await d.open()
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  d.idb.cut = 1
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  eq([hostDays(w.host, uri), d.queued()], [{ '2026-10-18': 2 }, []], 'sent')
  d.close()
  // Nothing but the copy to go by.
  d.online = false
  await openHeld(w, d)
  eq(d.days(uri), { '2026-10-18': 2 }, 'painted')
  d.close()
})

check('a database that doesn’t open, or never answers, is no empty account, and the old way carries on', async () => {
  for (const how of ['missing', 'mute']) {
    const w = world({ records: { [TC.number]: { water: WATER } } })
    const uri = w.uri('number', 'water')
    const d = await w.device().open()
    await d.store.stepCounter(d.tracker(uri), 1)
    await d.settle()
    d.close()
    await wait(50)
    d.idb.bad = { [how]: true }
    await openHeld(w, d, { until: 'loading' })
    // Waited for a few seconds, no more.
    if (how === 'mute') {
      eq(d.state.status, 'idle')
      await d.pass(4000)
    }
    eq([d.state.status, d.state.loadedAt, d.state.trackers], ['loading', null, []], how)
    w.host.reads = null
    await d.load()
    eq(d.days(uri), { '2026-10-18': 1 }, how)
    await d.store.stepCounter(d.tracker(uri), 1)
    await d.pass(30 * 1000)
    await d.settle()
    eq([hostDays(w.host, uri), d.queued()], [{ '2026-10-18': 2 }, []], `${how}: sent`)
    eq(JSON.parse(d.local.get(OLD_COPY(w.did))).entriesByTracker[uri][0].value.value, 2, `${how}: kept`)
    // And back in rows once the database is back, by the next page.
    d.close()
    d.idb.bad = {}
    const go = await openHeld(w, d)
    eq(d.days(uri), { '2026-10-18': 2 }, `${how}: painted`)
    go()
    await d.settle()
    eq(d.local.has(OLD_COPY(w.did)), false, `${how}: moved`)
    d.close()
  }
})

check('…and one a launch couldn’t read is no copy once that page has sent what was queued', async () => {
  for (const how of ['missing', 'mute']) {
    const w = world({ records: { [TC.number]: { water: WATER } } })
    const uri = w.uri('number', 'water')
    const d = await w.device().open()
    await d.store.stepCounter(d.tracker(uri), 1)
    await d.settle()
    // A tap the copy never held, and the page gone.
    await d.go(false)
    d.idb.bad = { [how]: true }
    await d.store.stepCounter(d.tracker(uri), 1)
    await wait(20)
    d.kill()
    d.online = true
    // The next one can't read the copy, sends the tap, and ends before its load has come back.
    await openHeld(w, d, { until: 'loading' })
    if (how === 'mute') await d.pass(4000)
    await wait(300)
    eq([d.state.status, hostDays(w.host, uri), d.queued()], ['loading', { '2026-10-18': 2 }, []], how)
    d.kill()
    d.idb.bad = {}
    const go = await openHeld(w, d, { until: 'loading' })
    eq([d.state.status, d.days(uri)], ['loading', {}], `${how}: not loaded yet, rather than one`)
    go()
    await d.settle()
    await d.store.stepCounter(d.tracker(uri), 1)
    await d.settle()
    eq(hostDays(w.host, uri), { '2026-10-18': 3 }, how)
    d.close()
  }
})

check('with no IndexedDB at all the copy is one value, saved at every change', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = w.device()
  d.noDatabase = true
  await d.open()
  d.store.stepCounter(d.tracker(uri), 1)
  const kept = () => JSON.parse(d.local.get(OLD_COPY(w.did))).entriesByTracker[uri]?.[0].value.value
  for (let n = 0; n < 200 && !kept(); n++) await wait(5)
  eq(kept(), 1)
  d.kill()
  const go = await openHeld(w, d)
  eq(d.days(uri), { '2026-10-18': 1 })
  go()
  d.close()
})

check('a page on its way out saves at once, and two tabs keep each other’s rows', async () => {
  const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' } } } })
  const [water, tea] = ['water', 'tea'].map((k) => w.uri('number', k))
  const d = await w.device().open()
  await d.go(false)
  await wait(200)
  d.idb.saves = []
  await d.store.stepCounter(d.tracker(water), 1)
  eq(d.idb.saves.length, 0, 'not yet')
  d.events.fire('pagehide')
  await wait(15)
  eq([d.idb.saves.length, d.copy().entriesByTracker[water]?.length], [1, 1])
  await d.go(true)
  const tab = await tabOf(w, d)
  await tab.store.stepCounter(tab.tracker(tea), 1)
  await tab.settle()
  await d.store.stepCounter(d.tracker(water), 1)
  await d.settle()
  await wait(200)
  eq([water, tea].map((u) => d.copy().entriesByTracker[u][0].value.value), [2, 1])
  // One tab's sign-out of it: the other writes none of it back a part at a time.
  d.idb.copy.clear()
  await d.store.stepCounter(d.tracker(water), 1)
  await d.settle()
  await wait(200)
  eq([d.copy().trackers.length, d.copy().entriesByTracker[water][0].value.value], [2, 3], 'whole again')
  d.close()
  tab.close()
})

check('a row an older load of another tab left in the copy is put right by this one’s next', async () => {
  const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' } } } })
  const [water, tea] = ['water', 'tea'].map((k) => w.uri('number', k))
  const d = await w.device().open()
  await d.store.logNumber(d.tracker(water), 3)
  await d.settle()
  const tab = await tabOf(w, d)
  const held = () => d.copy().entriesByTracker[water][0].value.value
  // The other reads the host; 4 and 5 are logged here, sent and read back
  // before its answer comes, and it saves what it read.
  let go
  const gate = new Promise((r) => (go = r))
  w.host.listed = (c) => (c === TC.entry ? gate : undefined)
  await d.store.logNumber(d.tracker(water), 4)
  await d.settle()
  const loading = tab.store.load()
  await wait(30)
  w.host.listed = null
  await d.store.logNumber(d.tracker(water), 5)
  await d.settle()
  await d.load()
  await d.settle()
  eq(held(), 5)
  go()
  await loading
  await tab.settle()
  eq(held(), 4, 'the older one over it')
  // Nothing about Water is new here, and the copy is this tab’s again all the same.
  await d.store.stepCounter(d.tracker(tea), 1)
  await d.settle()
  await d.load()
  await d.settle()
  eq(held(), 5, 'put right')
  // What the other logs as this one writes them all stays.
  await tab.load()
  await tab.store.stepCounter(tab.tracker(tea), 1)
  await tab.settle()
  await d.store.load()
  await tab.store.logNumber(tab.tracker(water), 6)
  await Promise.all([d.store.saveNow(), tab.store.saveNow()])
  eq(held(), 6, 'the later one')
  await tab.settle()
  // Alone, a load that brings nothing new writes nothing.
  tab.close()
  await d.load()
  const saves = d.idb.saves.length
  await d.load()
  await d.settle()
  eq(d.idb.saves.length, saves, 'nothing to save')
  d.close()
  await d.open()
  eq(Object.values(d.days(water)), [6])
  d.close()
})

check('a log another tab sent is let go of: later ones show over it, and the next tap is on top of them', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  const tab = await tabOf(w, d)
  // Logged here offline, and sent by the other tab as it comes back first.
  d.online = false
  await d.store.stepCounter(d.tracker(uri), 1)
  tab.online = true
  await tab.refresh()
  eq([Object.values(hostDays(w.host, uri)), d.idb.rows.size], [[1], 0], 'sent from there')
  await tab.store.stepCounter(tab.tracker(uri), 1)
  await tab.store.stepCounter(tab.tracker(uri), 1)
  await tab.settle()
  await d.go(true)
  await d.load()
  eq(Object.values(d.days(uri)), [3], 'this one shows them')
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  eq(Object.values(hostDays(w.host, uri)), [4])
  // One the host refuses there isn't shown here for good either.
  d.online = false
  await d.store.stepCounter(d.tracker(uri), 1)
  w.host.before = async (kind) => {
    if (kind === 'put') throw xrpc(400, 'Invalid record', 'InvalidRequest')
  }
  await tab.refresh()
  w.host.before = null
  await d.go(true)
  await d.load()
  eq(Object.values(d.days(uri)), [4], 'as the host has it')
  // One the other tab logged over this one's, sent from here under a load
  // that read neither: the load keeps the later.
  d.online = tab.online = false
  await d.store.logNumber(d.tracker(uri), 5)
  let go
  const gate = new Promise((r) => (go = r))
  w.host.listed = (c) => (c === TC.entry ? gate : undefined)
  d.online = true
  const loading = d.store.load()
  await wait(30)
  await tab.store.logNumber(tab.tracker(uri), 7)
  await d.store.flush()
  go()
  await loading
  eq([Object.values(hostDays(w.host, uri)), Object.values(d.days(uri))], [[7], [7]], 'logged over from the other tab')
  tab.close()
  d.close()
})

check('a tab slow to send the queue sends none of it over what the other has sent since', async () => {
  const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' }, rice: { ...WATER, name: 'Rice' } } } })
  const [water, tea, rice] = ['water', 'tea', 'rice'].map((k) => w.uri('number', k))
  const d = await w.device().open()
  const tab = await tabOf(w, d)
  d.online = tab.online = false
  for (const uri of [tea, water, rice]) await d.store.stepCounter(d.tracker(uri), 1)
  let go
  const gate = new Promise((r) => (go = r))
  let first = true
  w.host.before = () => {
    if (!first) return undefined
    first = false
    return gate
  }
  tab.online = true
  const slow = tab.store.flush()
  await wait(30)
  d.online = true
  await d.store.flush()
  await d.store.stepCounter(d.tracker(water), 1)
  await d.settle()
  eq(Object.values(hostDays(w.host, water)), [2], 'sent by the first')
  // Logged over, and not sent yet: the slow one leaves that to come after.
  d.online = false
  await d.store.stepCounter(d.tracker(rice), 1)
  const before = w.host.writes.length
  go()
  await slow
  await tab.settle()
  eq(Object.values(hostDays(w.host, water)), [2], 'not taken back')
  eq(w.host.writes.slice(before).map(([, , , v]) => [v.tracker, v.value]), [[tea, 1], [rice, 2]], 'what the slow one sent')
  eq(tab.queued(), [])
  // One tapped over while it is on its way, the newer sent by the other tab
  // meanwhile, lands last: the newer goes again.
  for (const answer of ['lands', 'is lost']) {
    d.online = false
    let land
    const way = new Promise((r) => (land = r))
    let sent = 0
    w.host.before = () => (sent++ ? undefined : way)
    w.host.after = () => {
      if (answer !== 'is lost' || sent !== 2) return
      sent = 3
      throw xrpc(502, 'down')
    }
    const was = Object.values(hostDays(w.host, water))[0]
    await d.store.stepCounter(d.tracker(water), 1)
    d.online = true
    const slow = d.store.flush()
    await wait(30)
    await d.store.stepCounter(d.tracker(water), 1)
    w.host.before = null
    await tab.store.flush()
    eq(Object.values(hostDays(w.host, water)), [was + 2], 'sent by the other')
    sent = 2
    const before = w.host.writes.length
    land()
    await slow
    await d.store.flush()
    await d.settle()
    w.host.after = null
    eq(w.host.writes.slice(before).map(([, , , v]) => v.value), [was + 1, was + 2], `it ${answer}, and the newer goes again`)
    eq(Object.values(hostDays(w.host, water)), [was + 2], `it ${answer}, and the newer is what stays`)
  }
  // So it is with a load between, which finds the newer gone from the queue;
  // and one that never got there leaves alone what is on the host since.
  for (const lands of [true, false]) {
    d.online = false
    let land
    const way = new Promise((r) => (land = r))
    let sent = 0
    w.host.before = async () => {
      if (sent++) return
      await way
      if (!lands) throw xrpc(502, 'down')
    }
    const was = Object.values(hostDays(w.host, water))[0]
    await d.store.stepCounter(d.tracker(water), 1)
    d.online = true
    const slow = d.store.flush()
    await wait(30)
    await d.store.stepCounter(d.tracker(water), 1)
    await tab.store.flush()
    if (lands) await d.store.load()
    else {
      await tab.store.load()
      await tab.store.stepCounter(tab.tracker(water), 1)
      await tab.store.flush()
    }
    const then = was + (lands ? 2 : 3)
    eq(Object.values(hostDays(w.host, water)), [then], 'sent by the other')
    land()
    await slow
    w.host.before = null
    await d.store.flush()
    await d.settle()
    eq(Object.values(hostDays(w.host, water)), [then], lands ? 'after a load' : 'and one more logged there')
    await d.load()
    eq(Object.values(d.days(water)), [then])
  }
  tab.close()
  d.close()
})

check('two tabs writing one record while an answer is slow: the older never lands last', async () => {
  // Logged in one tab and on its way when it is logged again in the other,
  // whose write waits for the first one's answer.
  for (const answer of ['lands', 'never gets there', 'never comes']) {
    const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' } } } })
    const [water, tea] = ['water', 'tea'].map((k) => w.uri('number', k))
    const first = w.device()
    first.locks = new Locks()
    await first.open()
    const tab = await tabOf(w, first)
    let answerNow
    const way = new Promise((r) => (answerNow = r))
    let sent = 0
    w.host.before = async () => {
      if (sent++) return
      await way
      if (answer === 'never gets there') throw xrpc(502, 'down')
    }
    await first.store.logNumber(first.tracker(water), 1)
    const slow = first.store.flush()
    await wait(30)
    await tab.store.load()
    await tab.store.logNumber(tab.tracker(water), 2)
    const later = tab.store.flush()
    await wait(60)
    eq([sent, w.host.writes.length], [1, 0], `${answer}: the later one waits`)
    // Nothing else of this account does.
    if (answer === 'never comes') {
      // The first tab is asleep in the background: the turn is taken from it.
      await tab.pass(40 * 1000)
      await later
      eq(Object.values(hostDays(w.host, water)), [2], 'sent in the end')
      tab.close()
      first.page.dead = true
      answerNow()
      await wait(30)
      continue
    }
    answerNow()
    await Promise.all([slow, later])
    await first.settle()
    await tab.settle()
    eq(w.host.writes.filter(([, c]) => c === TC.entry).map(([, , , v]) => v.value), answer === 'lands' ? [1, 2] : [2], `${answer}: in the order they were logged`)
    eq([Object.values(hostDays(w.host, water)), first.queued()], [[2], []])
    // And the turn is over: either tab sends what is logged next.
    await first.store.load()
    await first.store.logNumber(first.tracker(tea), 3)
    await first.settle()
    await tab.store.load()
    await tab.store.logNumber(tab.tracker(tea), 4)
    await tab.settle()
    eq(Object.values(hostDays(w.host, tea)), [4])
    eq(first.locks.held.size, 0, 'no turn is left taken')
    tab.close()
    first.close()
  }
})

check('what another tab logs and sends while this one opens is on its first paint', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const uri = w.uri('number', 'water')
  const d = await w.device().open()
  const tab = w.device()
  d.beside = true
  Object.assign(tab, { local: d.local, idb: d.idb, beside: true })
  const logged = async (store) => {
    store.warmCopy(w.did) // read as the page loads, and the session checked meanwhile
    await wait(30)
    await d.store.stepCounter(d.tracker(uri), 1)
    await d.settle()
    eq([hostDays(w.host, uri), d.queued()], [{ '2026-10-18': 1 }, []], 'sent')
  }
  const go = await openHeld(w, tab, { before: logged })
  eq([tab.state.loadedAt, tab.days(uri)], [null, { '2026-10-18': 1 }])
  go()
  for (const x of [d, tab]) x.close()
})

// ==== private parts, spaces =====================================================
const personalOf = (did) => `at:space/${did}/app.ethogram.personal/self`

check('a clock only this device has: another tab’s save doesn’t end it, and one it ended stays ended', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const space = personalOf(w.did)
  const uri = `${space}/${w.did}/${TC.time}/focus`
  w.host.spaces.set(`${space}|${TC.time}/focus`, { $type: TC.time, name: 'Focus', inputMethod: 'clock', createdAt: '2026-10-01T10:00:00.000Z' })
  const spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
  globalThis.__spaces = spaces
  const d = await w.device().open()
  const tab = await tabOf(w, d)
  const drink = async (n) => {
    await tab.store.logNumber(tab.tracker(w.uri('number', 'water')), n)
    await tab.settle()
  }
  await d.store.startClock(d.tracker(uri))
  const { startedAt } = d.state.runningTimer
  await drink(1)
  d.close()
  await d.open()
  eq(d.state.runningTimer?.startedAt, startedAt, 'after a reload')
  // Stopped in the tab that opened with it, while the first still shows it.
  await tab.open()
  eq(tab.state.runningTimer?.startedAt, startedAt, 'in a tab opened since')
  at(new RealDate(RealDate.parse(startedAt) + HOUR).toISOString()) // an hour from its start, however slowly this ran
  await tab.store.stopClock()
  await tab.settle()
  await d.store.logNumber(d.tracker(w.uri('number', 'water')), 2)
  await d.settle()
  await d.open()
  eq(d.state.runningTimer, null, 'stopped')
  eq([...w.host.spaces.values()].filter((v) => v.startedAt).map((v) => [v.startedAt, v.value]), [[startedAt, 3600]], 'its hour is there once')
  // Started with no room to keep it: kept by the next save there is room for.
  d.full = true
  await d.store.startClock(d.tracker(uri))
  const later = d.state.runningTimer.startedAt
  d.full = false
  await d.store.logNumber(d.tracker(w.uri('number', 'water')), 3)
  await d.settle()
  await d.open()
  eq(d.state.runningTimer?.startedAt, later, 'after a reload, though there was no room at first')
  d.close()
  tab.close()
})

check('…and what each tab changes of it is kept beside what the other did', async () => {
  const w = world({ records: { [TC.number]: { listens: connected(), loves: connected() } } })
  const space = personalOf(w.did)
  const uri = `${space}/${w.did}/${TC.time}/focus`
  w.host.spaces.set(`${space}|${TC.time}/focus`, { $type: TC.time, name: 'Focus', inputMethod: 'clock', createdAt: '2026-10-01T10:00:00.000Z' })
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
  const d = await w.device().open()
  const tab = await tabOf(w, d)
  w.host.reads = async (c) => {
    if (c === PLAY) throw xrpc(502, 'down')
  }
  const [listens, loves] = ['listens', 'loves'].map((k) => w.uri('number', k))
  const recount = (x, at) => x.store.connectTracker(x.tracker(at), { collection: PLAY, metric: 'distinct', field: 'artist', dateField: 'playedTime' })
  await d.store.startClock(d.tracker(uri))
  await recount(d, listens)
  await d.settle()
  await recount(tab, loves)
  await tab.settle()
  const kept = JSON.parse(d.local.get(`tracker-only-here-${w.did}`))
  eq([kept.recount.sort(), kept.clock?.startedAt], [[listens, loves], d.state.runningTimer.startedAt])
  d.close()
  tab.close()
})

check('an edit made with the clock set back keeps its private value apart from the one waiting', async () => {
  const w = world({
    records: { [TC.dataset]: { ride: { name: 'Ride', inputMethod: 'form', visibility: 'public', fields: [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }] } } },
  })
  const uri = w.uri('dataset', 'ride')
  const space = personalOf(w.did)
  w.host.put(TC.entry, 'r1', { $type: TC.entry, tracker: uri, trackerKind: 'dataset', date: '2026-10-17', fields: [{ key: 'km', value: 10 }], visibility: 'public', createdAt: '2026-10-17T10:00:00.000Z' })
  w.host.spaces.set(`${space}|${TC.entryPart}/r1`, { $type: TC.entryPart, entry: `at://${w.did}/${TC.entry}/r1`, tracker: uri, fields: [{ key: 'hr', value: 150 }], createdAt: '2026-10-17T10:00:00.000Z' })
  const spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
  const d = w.device()
  globalThis.__spaces = spaces
  await d.open()
  const edit = async (hr, km) => {
    const row = d.rows(uri).find((r) => r.rkey === 'r1')
    await d.store.editRow(d.tracker(uri), row, { fields: [{ key: 'km', value: km }, { key: 'hr', value: hr }] })
  }
  const heart = () => w.host.spaces.get(`${space}|${TC.entryPart}/r1`).fields[0].value
  eq(d.rows(uri)[0].value.fields.length, 2, 'read whole')
  // The entry reaches the host, its answer doesn't, and the part never goes.
  w.host.after = async (kind, c) => {
    if (c === TC.entry) throw lost()
  }
  await edit(151, 11)
  await wait(300)
  await d.store.flush()
  eq([w.host.get(TC.entry, 'r1').fields[0].value, heart()], [11, 150], 'landed without its part')
  // A new page, the clock an hour back, and an edit the host turns down.
  w.host.after = null
  w.host.before = async (kind, c) => {
    if (kind === 'put' && c === TC.entry) throw xrpc(400, 'InvalidRecord')
  }
  d.online = false
  await d.open()
  pass(-HOUR)
  await edit(152, 12)
  await d.settle()
  await d.go(true)
  eq([w.host.get(TC.entry, 'r1').fields[0].value, heart()], [11, 151])
  d.close()
})

check('a space whose entries won’t read keeps the ones held, however long', async () => {
  const w = world()
  const space = personalOf(w.did)
  const uri = `at:space/${w.did}/app.ethogram.personal/self/${w.did}/${TC.number}/pulse`
  w.host.spaces.set(`${space}|${TC.number}/pulse`, { $type: TC.number, ...WATER, name: 'Pills', visibility: 'unlisted', createdAt: '2026-10-01T10:00:00.000Z' })
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: space, groups: [] }
  const d = await w.device().open()
  await d.store.stepCounter(d.tracker(uri), 5)
  await d.settle()
  eq(d.days(uri), { '2026-10-18': 5 })
  w.host.reads = async (c, sp) => {
    if (sp && c === TC.entry) throw xrpc(502, 'down')
  }
  for (let i = 0; i < 5; i++) await d.load()
  eq(d.days(uri), { '2026-10-18': 5 }, 'five loads on')
  await d.store.stepCounter(d.tracker(uri), 1)
  await d.settle()
  eq([...w.host.spaces].filter(([k]) => k.includes(`|${TC.entry}/`)).map(([, v]) => v.value), [6], 'the next tap')
  // One that is gone from the space takes its entries with it.
  w.host.spaces.delete(`${space}|${TC.number}/pulse`)
  await d.load()
  eq([d.tracker(uri), d.rows(uri)], [undefined, []], 'its tracker gone')
  d.close()
})

// What the space store knows, said to the page that listens to it.
const spacesAre = (did, over = {}) => {
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: personalOf(did), groups: [], ...over }
  for (const l of globalThis.__spaceListeners || []) l()
}
const CHECKING = { status: 'checking', supported: false, reason: null, personal: null, groups: [] }
/** An account with a tracker in its repo and one in its private space, and each listing its loads ask for. */
function spaceWorld() {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const inSpace = (space, rkey, name) => w.host.spaces.set(`${space}|${TC.number}/${rkey}`, { $type: TC.number, ...WATER, name, visibility: 'unlisted', createdAt: '2026-10-01T10:00:00.000Z' })
  inSpace(personalOf(w.did), 'pills', 'Pills')
  const asked = [] // 'entry'; 'space *' for a whole listing of a space, then 'space entry' for each thing it held
  w.host.reads = async (c, space, rkey) => {
    if (!rkey) asked.push(`${space ? 'space ' : ''}${c.split('.').pop()}`)
  }
  const times = (what) => asked.filter((x) => x === what).length
  const names = (d) => d.state.trackers.map((t) => t.value.name).sort()
  return { w, asked, times, names, inSpace }
}

check('a launch that knows its spaces reads the repo once, and them with it', async () => {
  const { w, times, names } = spaceWorld()
  const d = await w.device().open({ settle: false })
  // What initSpaces does straight after: the spaces this device kept.
  spacesAre(w.did)
  await d.settle()
  await wait(50)
  eq([times('entry'), times('number'), times('space *')], [1, 1, 1])
  eq(names(d), ['Pills', 'Water'])
  // The listing that follows finds the same ones.
  spacesAre(w.did)
  await d.settle()
  eq(times('entry'), 1, 'the same set again')
  d.close()
})

check('a space comes in one listing; what it has none of, and the app holds, is asked for by name', async () => {
  const { w, names } = spaceWorld()
  const pills = `${personalOf(w.did)}/${w.did}/${TC.number}/pills`
  const entry = `${personalOf(w.did)}|${TC.entry}/p1`
  w.host.spaces.set(entry, { tracker: pills, trackerKind: 'number', date: '2026-10-17', value: 2, createdAt: '2026-10-17T10:00:00.000Z' })
  spacesAre(w.did)
  const d = await w.device().open()
  const spaceReads = () => w.host.asked.splice(0).filter((x) => x.startsWith('space '))
  eq([names(d), d.days(pills), spaceReads()], [['Pills', 'Water'], { '2026-10-17': 2 }, ['space whole']])
  w.host.lists = () => false
  await d.load()
  eq([names(d), d.days(pills), spaceReads().sort()], [['Pills', 'Water'], { '2026-10-17': 2 }, ['space entry', 'space number', 'space whole']], 'a listing with none of it')
  // Its entries won't read by any name: the ones held stay.
  w.host.reads = async (c, space) => {
    if (space && c === TC.entry) throw xrpc(502, 'Bad gateway')
  }
  await d.load()
  eq([names(d), d.days(pills)], [['Pills', 'Water'], { '2026-10-17': 2 }], 'a listing that fails')
  // Deleted on another device, and so it is when asked.
  w.host.reads = null
  w.host.lists = null
  w.host.spaces.delete(entry)
  await d.load()
  eq([names(d), d.days(pills)], [['Pills', 'Water'], {}])
  d.close()
})

check('…one that learns of them while the repo is read takes them in the same read', async () => {
  const { w, times, names } = spaceWorld()
  globalThis.__spaces = CHECKING
  let said = false
  w.host.listed = async (c) => {
    if (c !== TC.entry || said) return
    said = true
    spacesAre(w.did)
  }
  const d = await w.device().open()
  await wait(50)
  eq([said, times('entry'), times('space *')], [true, 1, 1])
  eq(names(d), ['Pills', 'Water'])
  d.close()
})

check('…and one that learns of them once the repo is read reads again', async () => {
  // Not known yet when the load looked: the probe was still out.
  const { w, asked, times, names } = spaceWorld()
  globalThis.__spaces = CHECKING
  const d = await w.device().open()
  eq([names(d), times('space *')], [['Water'], 0])
  spacesAre(w.did)
  await d.settle()
  await wait(50)
  eq([names(d), times('entry'), times('space *')], [['Pills', 'Water'], 2, 1])
  // None of this account's own: nothing more to read.
  asked.length = 0
  const e = spaceWorld()
  globalThis.__spaces = CHECKING
  const f = await e.w.device().open()
  spacesAre(e.w.did, { personal: null })
  await f.settle()
  await wait(50)
  eq(e.times('entry'), 1, 'no spaces at all')
  d.close()
  f.close()
})

check('…a group joined after the load looked at them is read too, whether or not the load is still out', async () => {
  const { w, times, names, inSpace } = spaceWorld()
  const group = `at:space/did:plc:friend/app.ethogram.group/3kgroup`
  inSpace(group, 'laps', 'Laps')
  const groups = [{ uri: group, authority: 'did:plc:friend', skey: '3kgroup', mine: false }]
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: personalOf(w.did), groups: [] }
  const reads = w.host.reads
  let joined = false
  w.host.reads = async (c, space, rkey) => {
    await reads(c, space, rkey)
    if (!space || joined) return
    joined = true
    spacesAre(w.did, { groups })
  }
  const d = await w.device().open()
  await wait(50)
  eq([joined, names(d)], [true, ['Laps', 'Pills', 'Water']])
  eq(times('entry'), 2)
  // One made with nothing out.
  const mine = `at:space/${w.did}/app.ethogram.group/3kmine`
  inSpace(mine, 'reps', 'Reps')
  spacesAre(w.did, { groups: [...groups, { uri: mine, authority: w.did, skey: '3kmine', mine: true }] })
  await d.settle()
  await wait(50)
  eq([names(d), times('entry')], [['Laps', 'Pills', 'Reps', 'Water'], 3])
  d.close()
})

check('…a launch whose load fails as it learns of them tries once more, and one left hanging doesn’t keep a new space out', async () => {
  const { w, asked, times, names } = spaceWorld()
  globalThis.__spaces = CHECKING
  const reads = w.host.reads
  const failing = (failures) => async (c, space, rkey) => {
    await reads(c, space, rkey)
    if (c === TC.entry && !space && failures-- > 0) {
      spacesAre(w.did)
      throw xrpc(502, 'down')
    }
  }
  w.host.reads = failing(1)
  const first = await w.device().open()
  await wait(50)
  eq([first.state.status, names(first), times('entry')], ['ready', ['Pills', 'Water'], 2])
  first.close()
  asked.length = 0
  globalThis.__spaces = CHECKING
  w.host.reads = failing(Infinity)
  const d = w.device()
  await d.open()
  await wait(50)
  eq([d.state.status, times('entry')], ['error', 2], 'once')
  w.host.reads = reads
  await d.refresh()
  eq([names(d), times('entry')], [['Pills', 'Water'], 3])
  // A resync whose read never answers, then one that does.
  let hang = true
  w.host.reads = async (c, space, rkey) => {
    await reads(c, space, rkey)
    if (c === TC.entry && !space && hang) {
      hang = false
      await new Promise(() => {})
    }
  }
  d.store.refresh()
  await wait(30)
  await d.refresh()
  const before = times('entry')
  spacesAre(w.did, { groups: [{ uri: `at:space/${w.did}/app.ethogram.group/3kmine`, authority: w.did, skey: '3kmine', mine: true }] })
  await d.settle()
  eq(times('entry'), before + 1, 'the new group’s own read')
  d.close()
})

check('…and signing in as someone else mid-read leaves nothing of it behind', async () => {
  const { w } = spaceWorld()
  const other = spaceWorld()
  globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: personalOf(w.did), groups: [] }
  const d = await w.device().open({ settle: false })
  spacesAre(w.did)
  d.store.resetTrackers()
  d.host = other.w.host
  globalThis.__spaces = CHECKING
  d.who = other.w.did
  d.store.initTrackers(other.w.host.agent(d), other.w.did, 'you.example')
  await d.settle()
  await wait(50)
  eq([other.names(d), other.times('entry')], [['Water'], 1])
  spacesAre(other.w.did)
  await d.settle()
  await wait(50)
  eq([other.names(d), other.times('entry')], [['Pills', 'Water'], 2])
  d.close()
})

// ==== a load that brings nothing new ============================================
// What the store holds of an account, less the stamps a load moves.
const STAMPS = ['loadedAt', 'settledAt', 'partsAt', 'folderPartsAt']
const slicesOf = (d) => Object.fromEntries(Object.entries(d.state).filter(([k]) => !STAMPS.includes(k)))
const changed = (before, d) => Object.keys(before).filter((k) => before[k] !== d.state[k])
/** An account with something in every slice: a form with a private column, an area with its private part, a clock, a double stop, trackers past the free limits. */
async function fullAccount() {
  const session = (tracker, over) => ({ tracker, trackerKind: 'time', date: '2026-10-17', value: 3600, startedAt: '2026-10-17T08:00:00.000Z', endedAt: '2026-10-17T09:00:00.000Z', ...over })
  const w = world({
    records: {
      [TC.number]: { water: WATER, pages: { ...WATER, name: 'Pages', createdAt: '2026-10-02T10:00:00.000Z' } },
      [TC.time]: { focus: { name: 'Focus', inputMethod: 'clock', createdAt: '2026-10-03T10:00:00.000Z' } },
      [TC.dataset]: { lifts: { name: 'Lifts', inputMethod: 'form', createdAt: '2026-10-04T10:00:00.000Z', fields: [{ key: 'reps', label: 'Reps', type: 'number' }, { key: 'weight', label: 'Weight', type: 'number', visibility: 'private' }] } },
      [TC.challenge]: { swim: { name: 'Swim', substrate: 'number' } },
      [TC.challengeParticipant]: { swim: { challenge: 'at://did:plc:other/app.ethogram.challenge/a' } },
      [TC.follow]: { mira: { subject: 'did:plc:mira' } },
      [TC.like]: { one: { subject: 'at://did:plc:mira/app.ethogram.entry/1' } },
      [TC.block]: { sam: { subject: 'did:plc:sam' } },
      [TC.dashboard]: { board: { title: 'Board', widgets: [] } },
      [TC.preferences]: { self: { units: 'metric' } },
      [TC.progress]: { self: { claimedLevel: 2 } },
      [TC.referral]: { self: { referrer: 'did:plc:mira' } },
      [TC.profile]: { self: { displayName: 'Ada' } },
      [TC.checkins]: { self: { checkins: [{ id: 'evening', name: 'Evening', trackers: [] }] } },
      [TC.checkin]: { 'evening-2026-10-17-1': { date: '2026-10-17', answered: [] } },
      [TC.timer]: { self: { startedAt: '2026-10-18T09:00:00.000Z' } },
    },
  })
  const uri = w.uri
  w.host.repo.get(`${TC.timer}/self`).tracker = uri('time', 'focus')
  for (let n = 1; n <= 9; n++) w.host.put(TC.entry, `w${n}`, { tracker: uri('number', 'water'), trackerKind: 'number', date: `2026-10-0${n}`, value: n, createdAt: `2026-10-0${n}T10:00:00.000Z` })
  w.host.put(TC.entry, 's1', session(uri('time', 'focus')))
  w.host.put(TC.entry, 's2', session(uri('time', 'focus'), { value: 1800, endedAt: '2026-10-17T08:30:00.000Z' }))
  w.host.put(TC.entry, 'row', { tracker: uri('dataset', 'lifts'), trackerKind: 'dataset', date: '2026-10-17', fields: [{ key: 'reps', value: 5 }], createdAt: '2026-10-17T10:00:00.000Z' })
  w.host.put(TC.folder, 'body', { name: 'Body', members: [uri('number', 'water')] })
  w.host.put(TC.dashboardWidget, 'chart', { dashboard: uri('dashboard', 'board'), tracker: uri('number', 'water'), type: 'line' })
  const space = personalOf(w.did)
  const pulse = `${space}/${w.did}/${TC.number}/pulse`
  w.host.spaces.set(`${space}|${TC.number}/pulse`, { $type: TC.number, ...WATER, name: 'Pulse', createdAt: '2026-10-05T10:00:00.000Z' })
  w.host.spaces.set(`${space}|${TC.entry}/p1`, { tracker: pulse, trackerKind: 'number', date: '2026-10-17', value: 60, createdAt: '2026-10-17T10:00:00.000Z' })
  w.host.spaces.set(`${space}|${TC.entryPart}/row`, { entry: uri('entry', 'row'), tracker: uri('dataset', 'lifts'), fields: [{ key: 'weight', value: 80 }], createdAt: '2026-10-17T10:00:00.000Z' })
  w.host.spaces.set(`${space}|${TC.folderPart}/body`, { folder: uri('folder', 'body'), members: [pulse, uri('number', 'water')], createdAt: '2026-10-17T10:00:00.000Z' })
  w.host.spaces.set(`${space}|${TC.privateSettings}/self`, { theme: 'light', createdAt: '2026-10-17T10:00:00.000Z' })
  w.host.spaces.set(`${space}|${TC.checkins}/self`, { checkins: [{ id: 'night', name: 'Night', trackers: [pulse] }], createdAt: '2026-10-17T10:00:00.000Z' })
  spacesAre(w.did, { keeps: true })
  const d = w.device()
  d.local.set(`tracker-support-${w.did}`, JSON.stringify({ limits: { trackers: 3, boards: 0 }, active: false, endedAt: null }))
  await d.open()
  return { w, d, space, uri, row: () => d.rows(uri('dataset', 'lifts'))[0] }
}

check('a load that brings what is held changes nothing but its stamps, from a cold paint too', async () => {
  const { w, d, uri, row } = await fullAccount()
  const held = slicesOf(d)
  const empty = Object.entries(held).filter(([k, v]) => !['error', 'bsky', 'bskyAt', 'pendingReferrer', 'levelSaid', 'refused', 'retrying', 'bskyFailed'].includes(k) && (Array.isArray(v) ? !v.length : !v)).map(([k]) => k)
  eq(empty, [], 'every slice has something in it')
  eq([row().value.fields.map((f) => f.value), d.state.trackers.filter((t) => t.overLimit).length, d.state.timerConflicts.length], [[5, 80], 2, 1], 'a joined row, two past the limits, a double stop')
  const stamps = STAMPS.map((k) => d.state[k])
  const saved = show(d.copy())
  at('2026-10-18T10:01:00.000Z')
  await d.load()
  eq(changed(held, d), [], 'slices')
  ok(STAMPS.every((k, i) => d.state[k] > stamps[i]), 'the load is stamped')
  await d.copied()
  eq(show(d.copy()), saved, 'the snapshot')
  // A launch paints the snapshot; what the load brings is the same again.
  d.close()
  let go
  const out = new Promise((yes) => (go = yes))
  w.host.reads = () => out
  await d.open({ settle: false })
  for (let n = 0; d.state.status === 'idle' && n < 100; n++) await wait(5)
  const painted = slicesOf(d)
  eq([d.state.loadedAt, d.state.partsAt, painted.trackers.length], [null, null, 5])
  w.host.reads = null
  go()
  await d.settle()
  await wait(50)
  ok(d.state.loadedAt && d.state.partsAt, 'loaded')
  eq(changed(painted, d), [], 'from a cold paint')
  // One row changed on another device, its value and nothing else.
  w.host.put(TC.entry, 'w3', { ...w.host.get(TC.entry, 'w3'), value: 33 })
  const before = { rows: d.rows(uri('number', 'water')), other: d.rows(uri('time', 'focus')), map: d.state.entriesByTracker }
  await d.load()
  eq(changed(painted, d), ['entriesByTracker'])
  eq(d.days(uri('number', 'water'))['2026-10-03'], 33)
  ok(d.state.entriesByTracker !== before.map && d.rows(uri('time', 'focus')) === before.other, 'the other lists are the held ones')
  eq(d.rows(uri('number', 'water')).filter((r, i) => r !== before.rows[i]).map((r) => r.rkey), ['w3'], 'the other rows too')
  // One gone, one new, and the trackers in another order.
  w.host.repo.delete(`${TC.entry}/w9`)
  w.host.put(TC.number, 'pages', { ...w.host.get(TC.number, 'pages'), updatedAt: '2026-10-18T10:00:30.000Z' })
  w.host.put(TC.follow, 'noor', { subject: 'did:plc:noor', createdAt: '2026-10-18T10:00:00.000Z' })
  const [mira] = d.state.follows
  const focus = d.tracker(uri('time', 'focus'))
  await d.load()
  eq([Object.keys(d.days(uri('number', 'water'))).length, d.state.trackers[0].value.name, d.state.follows.length], [8, 'Pages', 2])
  ok(d.state.follows.includes(mira) && d.tracker(uri('time', 'focus')) === focus, 'what moved is the same record')
  d.close()
})

check('…the same by value: a key set to nothing is none, and nothing else is', () => {
  const same = (a, b) => [sameData(a, b), sameData(b, a)]
  eq([same({ a: 1, b: undefined }, { a: 1 }), same({ b: [1, { c: null }], a: 1 }, { a: 1, b: [1, { c: null }] })], [[true, true], [true, true]])
  for (const [a, b] of [[{ a: null }, {}], [{ a: 0 }, { a: '0' }], [{ a: [] }, { a: {} }], [[1, 2], [1]], [[1, 2], [2, 1]], [null, {}], [{ a: undefined, b: 1 }, { a: 1 }]]) eq(same(a, b), [false, false], show([a, b]))
})

check('…a private part, or anything beside the value, changed elsewhere is taken', async () => {
  const { w, d, space, uri, row } = await fullAccount()
  const part = `${space}|${TC.entryPart}/row`
  w.host.spaces.set(part, { ...w.host.spaces.get(part), fields: [{ key: 'weight', value: 85 }] })
  await d.load()
  eq(row().value.fields.map((f) => f.value), [5, 85], 'its value')
  // A route in the part changes no value of the row.
  w.host.spaces.set(part, { ...w.host.spaces.get(part), route: { polyline: '_p~iF~ps|U_ulLnnqC' } })
  await d.load()
  ok(row().part.value.route, 'its route')
  w.host.spaces.delete(part)
  await d.load()
  eq([row().value.fields.map((f) => f.value), row().part], [[5], undefined], 'gone')
  // The same value written again is another version: a swap names it.
  const was = d.tracker(uri('number', 'water')).cid
  w.host.put(TC.number, 'water', w.host.get(TC.number, 'water'))
  await d.load()
  ok(d.tracker(uri('number', 'water')).cid !== was, 'its cid')
  d.close()
})

check('a form and an area made on another device while this one reads keep their private parts', async () => {
  const w = world({ records: { [TC.number]: { water: WATER } } })
  const space = personalOf(w.did)
  spacesAre(w.did)
  const pulse = `${space}/${w.did}/${TC.number}/pulse`
  w.host.spaces.set(`${space}|${TC.number}/pulse`, { $type: TC.number, ...WATER, name: 'Pulse', createdAt: '2026-10-05T10:00:00.000Z' })
  const d = await w.device().open()
  const parts = () => [...w.host.spaces.keys()].filter((k) => /Part[/]/.test(k)).map((k) => k.split('.').pop())
  // Once the forms and the folders are listed, and before the parts are.
  w.host.listed = async (collection) => {
    if (collection !== TC.entry) return
    w.host.listed = null
    await wait(30)
    w.host.put(TC.dataset, 'lifts', { name: 'Lifts', inputMethod: 'form', visibility: 'public', fields: [{ key: 'reps', label: 'Reps', type: 'number' }, { key: 'weight', label: 'Weight', type: 'number', visibility: 'private' }] })
    w.host.put(TC.entry, 'row', { tracker: w.uri('dataset', 'lifts'), trackerKind: 'dataset', date: '2026-10-18', fields: [{ key: 'reps', value: 5 }], createdAt: '2026-10-18T10:00:00.000Z' })
    w.host.put(TC.folder, 'body', { name: 'Body', members: [] })
    w.host.spaces.set(`${space}|${TC.entryPart}/row`, { entry: w.uri('entry', 'row'), tracker: w.uri('dataset', 'lifts'), fields: [{ key: 'weight', value: 80 }], createdAt: '2026-10-18T10:00:00.000Z' })
    w.host.spaces.set(`${space}|${TC.folderPart}/body`, { folder: w.uri('folder', 'body'), members: [pulse], createdAt: '2026-10-18T10:00:00.000Z' })
  }
  await d.load()
  await d.settle()
  eq([parts(), d.state.entryParts.length, d.state.folderParts.length], [['entryPart/row', 'folderPart/body'], 0, 0], 'left out, and left alone')
  await d.load()
  await d.settle()
  eq([parts(), d.rows(w.uri('dataset', 'lifts'))[0].value.fields.map((f) => f.value)], [['entryPart/row', 'folderPart/body'], [5, 80]], 'and there at the next')
  // Their form and folder deleted there: two loads later both are gone.
  w.host.repo.delete(`${TC.dataset}/lifts`)
  w.host.repo.delete(`${TC.folder}/body`)
  await d.load()
  await d.settle()
  eq(parts().length, 2, 'one load')
  await d.load()
  await d.settle()
  eq(parts(), [], 'two')
  d.close()
})

check('an edit the host refuses goes back to the host’s copy, on screen and in the snapshot', async () => {
  const { w, d, uri } = await fullAccount()
  const kinds = {
    'a tracker': [() => d.store.updateTracker(d.tracker(uri('number', 'water')), { name: 'Tea' }), () => d.tracker(uri('number', 'water')).value.name, 'Tea', 'Water'],
    'a number’s day': [() => d.store.editDay(d.tracker(uri('number', 'water')), '2026-10-05', 50), () => d.days(uri('number', 'water'))['2026-10-05'], 50, 5],
    'a session': [() => d.store.editTimeEntry(d.tracker(uri('time', 'focus')), d.rows(uri('time', 'focus')).find((e) => e.rkey === 's1'), { note: 'late' }), () => d.rows(uri('time', 'focus')).find((e) => e.rkey === 's1').value.note, 'late', undefined],
    'the preferences': [() => d.store.savePreferences({ units: 'imperial' }), () => d.state.preferences.value.units, 'imperial', 'metric'],
    'the private settings': [() => d.store.savePreferences({ theme: 'dark' }), () => d.state.settings.value.theme, 'dark', 'light'],
    'the check-ins': [() => d.store.saveCheckins({ checkins: [] }), () => d.state.checkins?.value.checkins.length, 0, 2],
    'the profile': [() => d.store.saveProfile({ displayName: 'Bea' }), () => d.state.profile.value.displayName, 'Bea', 'Ada'],
    'an area': [() => d.store.updateFolder(d.state.folders[0], { name: 'Mind' }), () => d.state.folders[0].value.name, 'Mind', 'Body'],
  }
  for (const [what, [edit, reads, mine, theirs]] of Object.entries(kinds)) {
    let refuse
    const seen = new Promise((r) => (refuse = r))
    w.host.before = async () => {
      await seen
      throw xrpc(400, 'InvalidRecord')
    }
    eq(reads(), theirs, `${what}, before`)
    const done = edit()
    await wait(20)
    eq(reads(), mine, `${what}, until then`)
    refuse()
    await done
    await d.settle()
    await wait(50)
    w.host.before = null
    eq([reads(), d.queued()], [theirs, []], what)
    await d.copied()
    const held = d.copy()
    eq([held.trackers, held.entriesByTracker, held.preferences, held.checkins, held.profile, held.folders], [d.state.trackers, d.state.entriesByTracker, d.state.preferences, d.state.checkinSetup, d.state.profile, d.state.folders], `${what}, in the snapshot`)
    await d.load()
    eq(reads(), theirs, `${what}, after the next load`)
  }
  d.close()
})

// ==== your own host ==============================================================
/** An account whose host's address is known, with a tracker, a day logged and its preferences. */
function homeWorld(records = {}) {
  const w = world({ records: { [TC.number]: { water: WATER }, [TC.preferences]: { self: { theme: 'dark', onboardedAt: '2026-10-01T10:00:00.000Z' } }, ...records } })
  w.host.atHome()
  w.host.put(TC.entry, 'e1', { $type: TC.entry, tracker: w.uri('number', 'water'), trackerKind: 'number', date: '2026-10-17', value: 3, visibility: 'public', createdAt: '2026-10-17T10:00:00.000Z' })
  return Object.assign(w, {
    asked: (way) => w.host.asked.filter((a) => a.startsWith(way)).length,
    log: (rkey, date, value) => w.host.put(TC.entry, rkey, { ...w.host.get(TC.entry, 'e1'), date, value }),
  })
}
const PAGE = () => new Response('<html>Sign in to the network</html>', { headers: { 'content-type': 'text/html' } })

check('the repo is read straight from your host, and only a load after the launch’s asks whether the session stands', async () => {
  const w = homeWorld()
  const d = await w.device().open()
  const water = w.uri('number', 'water')
  eq([d.state.status, d.days(water), d.state.preferences.value.theme], ['ready', { '2026-10-17': 3 }, 'dark'])
  eq([w.asked('straight') > 15, w.asked('proxied'), w.asked('session')], [true, 0, 0], 'the launch just asked')
  w.log('e2', '2026-10-18', 5)
  const { loadedAt } = d.state
  pass(MIN)
  await d.refresh()
  eq([d.days(water), d.state.loadedAt > loadedAt, w.asked('proxied'), w.asked('session')], [{ '2026-10-17': 3, '2026-10-18': 5 }, true, 0, 1])
  // Writes go where they went.
  await d.store.logNumber(d.tracker(water), 6)
  await d.settle()
  eq(w.host.get(TC.entry, await deterministicEntryRkey(water, '2026-10-18')).value, 6)
  // No address (launched offline, an older backend): all of it as it was.
  w.host.home = null
  w.host.asked.length = 0
  await d.refresh()
  eq([w.asked('straight'), w.asked('session'), w.asked('proxied') > 15], [0, 0, true])
  d.close()
})

check('…what it says oddly half way is read on through the backend, whole', async () => {
  const many = Object.fromEntries(Array.from({ length: 250 }, (_, i) => [`m${pad(i)}`, { name: `F${i}`, members: [] }]))
  const odd = {
    'a page of HTML': PAGE,
    'a repo it doesn’t have': () => json({ error: 'InvalidRequest', message: 'Could not find repo' }, 400),
    'a rate limit': () => json({ error: 'RateLimitExceeded' }, 429),
    'no answer': () => Promise.reject(lost()),
  }
  for (const [what, answer] of Object.entries(odd)) {
    const w = homeWorld({ [TC.folder]: many })
    w.host.odd = (method, q) => (q.collection === TC.folder && q.cursor === '100' ? answer() : null)
    const d = await w.device().open()
    eq([d.state.folders.length, d.state.trackers.length, !!d.state.loadedAt], [250, 1, true], what)
    ok(w.host.asked.includes('proxied listRecords folder'), what)
    // Neither answers: the load is not a whole one, and nothing held goes.
    const { loadedAt } = d.state
    w.host.reads = async (c) => {
      if (c === TC.folder) throw xrpc(502, 'down')
    }
    await d.refresh()
    eq([d.state.folders.length, d.state.loadedAt], [250, loadedAt], `${what}, and the backend away`)
    d.close()
  }
})

check('…a session that was refused applies nothing of what was read, and never opens first run', async () => {
  const w = homeWorld()
  const d = await w.device().open()
  const before = JSON.stringify([d.state.trackers, d.state.entriesByTracker, d.state.preferences, d.state.loadedAt])
  // Everything deleted on another device: the repo answers, empty.
  const kept = new Map(w.host.repo)
  w.host.repo.clear()
  w.host.stands = async () => false
  pass(MIN)
  await d.refresh()
  eq(JSON.stringify([d.state.trackers, d.state.entriesByTracker, d.state.preferences, d.state.loadedAt]), before, 'what is held stays')
  eq([d.state.status, d.queued(), w.host.writes], ['ready', [], []])
  d.close()
  // A device with nothing kept, whose first load failed and is tried again.
  const e = w.device()
  w.host.reads = async () => {
    throw xrpc(502, 'down')
  }
  await e.open()
  eq([e.state.status, e.state.loadedAt], ['error', null])
  w.host.reads = null
  await e.refresh()
  eq([e.state.status, e.state.loadedAt, e.state.preferences], ['error', null, null], 'never an account with nothing in it')
  for (const [k, v] of kept) w.host.repo.set(k, v)
  await e.refresh()
  eq([e.state.status, e.state.loadedAt, e.state.preferences], ['error', null, null])
  // One opened offline with nothing kept, still loading as the network comes back.
  const f = w.device()
  f.online = false
  await f.open()
  eq(f.state.status, 'loading')
  await f.go(true)
  eq([f.state.loadedAt, f.state.preferences], [null, null], 'nor drawn before the rest')
  w.host.stands = null
  await e.refresh()
  eq([e.state.status, e.state.trackers.length, e.state.preferences.value.theme], ['ready', 1, 'dark'])
  e.close()
  f.close()
})

check('…deleted elsewhere, the device it was cleared from stays clear', async () => {
  const w = homeWorld()
  const d = await w.device().open()
  w.host.repo.clear()
  // What the client does as it hears (useAuth's onDataDeleted), before it answers.
  w.host.stands = async () => {
    d.signedOut = true
    d.store.resetTrackers({ forgetSnapshot: true })
    d.store.forgetAccountOnDevice(w.did)
    return false
  }
  await d.refresh()
  await wait(50)
  eq([d.state.status, d.state.trackers, [...d.local.keys()].filter((k) => k.includes(w.did))], ['idle', [], []])
  d.close()
})

check('…nothing of a load shows until the session’s answer is in; an older load never lands on a newer one', async () => {
  const w = homeWorld()
  const d = await w.device().open()
  const water = w.uri('number', 'water')
  const answers = []
  w.host.stands = () => new Promise((yes) => answers.push(yes))
  w.log('e2', '2026-10-18', 5)
  const first = d.store.refresh()
  await wait(50)
  eq([answers.length, d.days(water)], [1, { '2026-10-17': 3 }])
  w.log('e2', '2026-10-18', 7)
  const second = d.store.refresh()
  await wait(50)
  answers[1](true)
  await second
  eq(d.days(water), { '2026-10-17': 3, '2026-10-18': 7 })
  answers[0](true)
  await first
  eq(d.days(water), { '2026-10-17': 3, '2026-10-18': 7 })
  // A day logged while the load waits is kept over what it read.
  const third = d.store.refresh()
  await wait(50)
  await d.store.logNumber(d.tracker(water), 9)
  answers[2](true)
  await third
  eq(d.days(water)['2026-10-18'], 9)
  w.host.stands = null
  d.close()
})

check('…and signing out, or in as someone else, while it is read leaves nothing of it behind', async () => {
  const w = homeWorld()
  const other = homeWorld({ [TC.number]: { swim: { ...WATER, name: 'Swim' } } })
  for (const when of ['reading', 'asking']) {
    const d = await w.device().open()
    let go
    const held = new Promise((yes) => (go = yes))
    if (when === 'reading') w.host.reads = (c) => (c === TC.entry ? held : null)
    else w.host.stands = () => held
    d.store.refresh().catch(() => {})
    await wait(30)
    d.signedOut = true
    d.store.resetTrackers()
    eq([d.state.status, d.state.trackers.length], ['idle', 0])
    d.signedOut = false
    d.who = other.did
    d.store.initTrackers(other.host.agent(d), other.did, 'you.example')
    go(true)
    await d.settle()
    await wait(30)
    w.host.reads = w.host.stands = null
    eq(d.state.trackers.map((t) => t.value.name), ['Swim'], when)
    d.close()
  }
})

// ==== the clock =================================================================
const TIMER = TC.timer
const clockWorld = () => world({ now: '2026-10-18T17:00:00.000Z', records: { [TC.time]: { focus: { name: 'Focus', inputMethod: 'clock' }, chores: { name: 'Chores', inputMethod: 'clock' } } } })
const nameOf = (uri) => uri?.split('/').pop()

check('Stop keeps a clock whose tracker didn’t read, and lets go of one whose tracker is gone', async () => {
  const w = clockWorld()
  w.host.put(TIMER, 'self', { $type: TIMER, tracker: w.uri('time', 'focus'), startedAt: '2026-10-18T16:00:00.000Z', createdAt: '2026-10-18T16:00:00.000Z' })
  w.host.reads = async (c) => {
    if (c === TC.time) throw xrpc(502, 'down')
  }
  const d = await w.device().open()
  eq([d.state.status, nameOf(d.state.runningTimer?.trackerUri), d.state.trackers.length], ['ready', 'focus', 0])
  eq(await d.store.stopClock(), null)
  await d.settle()
  ok(w.host.get(TIMER, 'self'), 'still on the host')
  ok(d.state.runningTimer, 'still running here')
  eq(d.said().filter((m) => m.includes('clock')), ['This clock’s tracker hasn’t loaded yet. Try again in a moment.'])
  w.host.reads = null
  await d.load()
  ok((await d.store.stopClock())?.ok, 'stopped once it is there')
  await d.settle()
  eq([w.host.get(TIMER, 'self'), w.host.all(TC.entry).map((e) => Math.round(e.value.value / 60))], [undefined, [60]])
  // Its tracker deleted on another device: nothing to save it to.
  w.host.put(TIMER, 'self', { $type: TIMER, tracker: w.uri('time', 'gone'), startedAt: '2026-10-18T16:00:00.000Z', createdAt: '2026-10-18T16:00:00.000Z' })
  await d.load()
  await d.store.stopClock()
  await d.settle()
  eq([w.host.get(TIMER, 'self'), d.state.runningTimer], [undefined, null])
  d.close()
})

/** Two devices of one account, both open and loaded. */
async function pair() {
  const w = clockWorld()
  const phone = await w.device().open()
  const pad_ = await w.device().open()
  const run = {
    w,
    phone,
    pad: pad_,
    async start(rkey, on) {
      await on.store.startClock(on.tracker(w.uri('time', rkey)))
      await on.settle()
    },
    async stop(on) {
      await on.store.stopClock()
      await on.settle()
    },
    async refresh(...list) {
      for (const x of list) await x.refresh()
    },
    /** Each session on the host: its tracker, the minutes in and its length. */
    sessions: () =>
      w.host
        .all(TC.entry)
        .map((e) => `${nameOf(e.value.tracker)} ${Math.round((Date.parse(e.value.startedAt) - Date.parse('2026-10-18T17:00:00.000Z')) / MIN)}+${Math.round(e.value.value / 60)}`)
        .sort(),
    running: () => [w.host.get(TIMER, 'self')?.tracker, phone.state.runningTimer?.trackerUri, pad_.state.runningTimer?.trackerUri].map((u) => nameOf(u) ?? null),
    close() {
      phone.close()
      pad_.close()
    },
  }
  return run
}

check('a stop sent late leaves the clock started since', async () => {
  const p = await pair()
  await p.start('focus', p.phone)
  await p.refresh(p.pad)
  eq(p.running(), ['focus', 'focus', 'focus'])
  await p.phone.go(false)
  pass(10 * MIN)
  await p.stop(p.phone)
  pass(10 * MIN)
  await p.stop(p.pad)
  await p.start('chores', p.pad)
  pass(5 * MIN)
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq(p.running(), ['chores', 'chores', 'chores'])
  pass(5 * MIN)
  await p.stop(p.pad)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [[null, null, null], ['chores 20+10', 'focus 0+10', 'focus 0+20']])
  p.close()
})

check('a start sent late, before another’s: the later runs, and the first ends where it began', async () => {
  const p = await pair()
  await p.phone.go(false)
  await p.start('focus', p.phone)
  pass(10 * MIN)
  await p.start('chores', p.pad)
  pass(10 * MIN)
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['chores', 'chores', 'chores'], ['focus 0+10']])
  p.close()
})

check('…after another’s: it runs, and the other’s time is kept', async () => {
  const p = await pair()
  await p.phone.go(false)
  await p.start('chores', p.pad)
  pass(10 * MIN)
  await p.start('focus', p.phone)
  pass(10 * MIN)
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['focus', 'focus', 'focus'], ['chores 0+10']])
  p.close()
})

check('…its answer lost, it goes again and logs nothing twice', async () => {
  const p = await pair()
  await p.phone.go(false)
  await p.start('chores', p.pad)
  pass(10 * MIN)
  await p.start('focus', p.phone)
  p.w.host.after = async (kind, c) => {
    if (c === TIMER && kind === 'put') throw lost()
  }
  p.phone.online = true
  p.phone.events.fire('online')
  await wait(100)
  p.w.host.after = null
  await p.refresh(p.phone, p.pad)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['focus', 'focus', 'focus'], ['chores 0+10']])
  p.close()
})

check('…on a tracker made there since, its time is kept too', async () => {
  const p = await pair()
  await p.phone.go(false)
  await p.pad.store.createTracker('time', { name: 'Fresh', inputMethod: 'clock' })
  await p.pad.settle()
  const fresh = p.pad.state.trackers.find((t) => t.value.name === 'Fresh')
  await p.pad.store.startClock(fresh)
  await p.pad.settle()
  pass(10 * MIN)
  await p.start('focus', p.phone)
  pass(10 * MIN)
  // Not while its tracker can’t be read: the start waits.
  p.w.host.reads = async (c) => {
    if (c === TC.time) throw xrpc(503, 'down')
  }
  await p.phone.go(true)
  eq([nameOf(p.w.host.get(TIMER, 'self').tracker), p.sessions()], [fresh.rkey, []])
  p.w.host.reads = null
  await p.refresh(p.phone, p.pad)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['focus', 'focus', 'focus'], [`${fresh.rkey} 0+10`]])
  p.close()
})

check('…nor while a server in front of the host answers 404 for it', async () => {
  const p = await pair()
  await p.phone.go(false)
  await p.pad.store.createTracker('time', { name: 'Fresh', inputMethod: 'clock' })
  await p.pad.settle()
  const fresh = p.pad.state.trackers.find((t) => t.value.name === 'Fresh')
  await p.pad.store.startClock(fresh)
  await p.pad.settle()
  pass(10 * MIN)
  await p.start('focus', p.phone)
  await p.phone.store.createTracker('number', { name: 'Water', inputMethod: 'counter' })
  pass(10 * MIN)
  // In front of its tracker, then of the clock itself. What was queued after it goes on.
  for (const away of [TC.time, TIMER]) {
    p.w.host.reads = async (c) => {
      if (c === away) throw xrpc(404, 'Not Found')
    }
    await p.phone.go(false)
    await p.phone.go(true)
    eq([nameOf(p.w.host.get(TIMER, 'self').tracker), p.sessions(), p.w.host.all(TC.number).length], [fresh.rkey, [], 1], away)
  }
  p.w.host.reads = null
  await p.refresh(p.phone, p.pad)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['focus', 'focus', 'focus'], [`${fresh.rkey} 0+10`]])
  p.close()
})

check('…nor by an answer with no record in it', async () => {
  const p = await pair()
  await p.phone.go(false)
  await p.pad.store.createTracker('time', { name: 'Fresh', inputMethod: 'clock' })
  await p.pad.settle()
  const fresh = p.pad.state.trackers.find((t) => t.value.name === 'Fresh')
  await p.pad.store.startClock(fresh)
  await p.pad.settle()
  pass(10 * MIN)
  await p.start('focus', p.phone)
  pass(10 * MIN)
  p.w.host.empty = TC.time
  p.w.host.reads = async (c, _, rkey) => {
    if (c === TC.time && !rkey) throw xrpc(502, 'down')
  }
  await p.phone.go(true)
  eq([nameOf(p.w.host.get(TIMER, 'self').tracker), p.sessions()], [fresh.rkey, []])
  p.w.host.empty = p.w.host.reads = null
  await p.refresh(p.phone, p.pad)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['focus', 'focus', 'focus'], [`${fresh.rkey} 0+10`]])
  p.close()
})

check('…and one gone from a host that has its own words for it holds nothing up', async () => {
  const p = await pair()
  await p.phone.go(false)
  p.w.host.put(TIMER, 'self', { $type: TIMER, tracker: p.w.uri('time', 'gone'), startedAt: '2026-10-18T17:00:00.000Z', createdAt: '2026-10-18T17:00:00.000Z' })
  p.w.host.reads = async (c, _, rkey) => {
    if (rkey && !p.w.host.get(c, rkey)) throw xrpc(404, 'Not found', 'NotFound')
  }
  pass(10 * MIN)
  await p.start('focus', p.phone)
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['focus', 'focus', 'focus'], []])
  p.close()
})

check('…and one whose tracker is gone holds nothing up', async () => {
  const p = await pair()
  await p.phone.go(false)
  p.w.host.put(TIMER, 'self', { $type: TIMER, tracker: p.w.uri('time', 'gone'), startedAt: '2026-10-18T17:00:00.000Z', createdAt: '2026-10-18T17:00:00.000Z' })
  pass(10 * MIN)
  await p.start('focus', p.phone)
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['focus', 'focus', 'focus'], []])
  p.close()
})

check('a clock this device knew and let go of is no other device’s', async () => {
  const p = await pair()
  await p.start('focus', p.pad)
  await p.refresh(p.phone)
  await p.phone.go(false)
  pass(10 * MIN)
  await p.phone.store.cancelClock()
  await p.start('chores', p.phone)
  pass(10 * MIN)
  await p.phone.store.cancelClock()
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [[null, null, null], []])
  p.close()
})

check('…the same with a reload in between', async () => {
  const p = await pair()
  await p.start('focus', p.pad)
  await p.refresh(p.phone)
  await p.phone.go(false)
  pass(10 * MIN)
  await p.phone.store.cancelClock()
  await p.phone.settle()
  await p.phone.open()
  await p.start('chores', p.phone)
  pass(10 * MIN)
  await p.phone.store.cancelClock()
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [[null, null, null], []])
  p.close()
})

check('a start sent again after its answer was lost, and the clock stopped since: it stays stopped', async () => {
  const p = await pair()
  p.w.host.after = async (kind, collection) => {
    if (collection === TIMER) throw lost()
  }
  await p.start('focus', p.phone)
  await p.phone.go(false)
  p.w.host.after = null
  await p.refresh(p.pad)
  pass(10 * MIN)
  await p.stop(p.pad)
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions(), p.phone.queued()], [[null, null, null], ['focus 0+10'], []])
  // Undo puts a stopped clock back as it was: it goes on.
  await p.start('focus', p.phone)
  const was = p.phone.state.runningTimer
  pass(5 * MIN)
  const { rkey } = await p.phone.store.stopClock()
  await p.phone.settle()
  await p.phone.store.deleteTimeEntry(p.phone.tracker(was.trackerUri), p.phone.rows(was.trackerUri).find((e) => e.rkey === rkey))
  await p.phone.store.restoreClock(was)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions()], [['focus', 'focus', 'focus'], ['focus 0+10']])
  p.close()
})

check('a category chosen for a clock another device has stopped since is written nowhere, and the clock goes', async () => {
  const p = await pair()
  await p.start('focus', p.phone)
  await p.refresh(p.pad)
  await p.phone.go(false)
  pass(10 * MIN)
  p.phone.store.setClockCategory('Writing')
  p.phone.store.setClockNote('Chapter 3')
  pass(10 * MIN)
  await p.stop(p.pad)
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  eq([p.running(), p.sessions(), p.phone.queued()], [[null, null, null], ['focus 0+20'], []])
  eq([p.phone.rows(p.w.uri('time', 'focus')).length, p.phone.said()], [1, []], 'its session shows here')
  p.close()
})

check('…nor over the clock another device has started since, whose category stays its own', async () => {
  const p = await pair()
  await p.start('focus', p.phone)
  await p.refresh(p.pad)
  await p.phone.go(false)
  pass(10 * MIN)
  p.phone.store.setClockCategory('Writing')
  await p.phone.settle()
  await p.phone.open() // the change is an earlier page's by the time it goes
  p.phone.store.setClockNote('Chapter 3')
  await p.pad.store.startClock(p.pad.tracker(p.w.uri('time', 'chores')), { category: 'Kitchen' })
  await p.pad.settle()
  pass(5 * MIN)
  await p.phone.go(true)
  await p.refresh(p.phone, p.pad)
  const { category, note } = p.w.host.get(TIMER, 'self')
  eq([p.running(), p.sessions(), category, note], [['chores', 'chores', 'chores'], ['focus 0+10'], 'Kitchen', undefined])
  eq(p.phone.state.runningTimer.category, 'Kitchen')
  p.close()
})

check('…one that lands between the read and the write is read again', async () => {
  const p = await pair()
  await p.start('focus', p.phone)
  await p.refresh(p.pad)
  // The other device's note reaches the host just before this one's category.
  let times = 0
  p.w.host.before = async (kind, c) => {
    if (kind !== 'put' || c !== TIMER || times++) return
    p.w.host.put(TIMER, 'self', { ...p.w.host.get(TIMER, 'self'), note: 'theirs' })
  }
  p.phone.store.setClockCategory('Writing')
  await p.phone.settle()
  eq([p.w.host.get(TIMER, 'self').category, times], ['Writing', 2])
  // The other device stops it there instead.
  times = 0
  p.w.host.before = async (kind, c) => {
    if (kind === 'put' && c === TIMER && !times++) p.w.host.repo.delete(`${TIMER}/self`)
  }
  p.phone.store.setClockCategory('Reading')
  await p.phone.settle()
  eq([p.running()[0], p.running()[1]], [null, null])
  p.close()
})

check('…and one chosen for a clock whose start hasn’t gone yet goes with it', async () => {
  const p = await pair()
  await p.phone.go(false)
  await p.start('focus', p.phone)
  p.phone.store.setClockCategory('Writing')
  await p.phone.settle()
  await p.phone.open()
  p.phone.store.setClockNote('Chapter 3')
  await p.phone.go(true)
  const { category, note } = p.w.host.get(TIMER, 'self')
  eq([nameOf(p.w.host.get(TIMER, 'self').tracker), category, note], ['focus', 'Writing', 'Chapter 3'])
  // Once it is there, one it was chosen for meanwhile is a change to it.
  p.phone.store.setClockCategory('Reading')
  await p.phone.settle()
  eq(p.w.host.get(TIMER, 'self').category, 'Reading')
  pass(10 * MIN) // under half a second is no session
  await p.phone.store.stopClock()
  await p.phone.settle()
  eq([p.running(), p.sessions().length], [[null, null, null], 1])
  p.close()
})

check('…chosen while the start is on its way, too', async () => {
  const p = await pair()
  let sent
  const going = new Promise((r) => (sent = r))
  let release
  const gate = new Promise((r) => (release = r))
  p.w.host.after = async (kind, c) => {
    if (kind !== 'put' || c !== TIMER) return
    sent()
    await gate
  }
  await p.phone.store.startClock(p.phone.tracker(p.w.uri('time', 'focus')))
  await going
  p.phone.store.setClockCategory('Writing')
  await wait(20)
  // Stopped there before the category goes.
  p.w.host.repo.delete(`${TIMER}/self`)
  p.w.host.after = null
  release()
  await p.phone.settle()
  eq([p.running()[0], p.running()[1]], [null, null])
  p.close()
})

check('…and one that can’t be read waits', async () => {
  const p = await pair()
  await p.start('focus', p.phone)
  p.w.host.reads = async (c) => {
    if (c === TIMER) throw BARE()
  }
  p.phone.store.setClockCategory('Writing')
  await p.phone.settle()
  eq([p.phone.queued(), p.w.host.get(TIMER, 'self').category, p.running()[1]], [['put timer/self'], undefined, 'focus'])
  p.w.host.reads = null
  await p.refresh(p.phone)
  eq([p.phone.queued(), p.w.host.get(TIMER, 'self').category], [[], 'Writing'])
  p.close()
})

// ==== a day another app wrote too (D-59) ========================================
const READING = { name: 'Reading', inputMethod: 'toggle', visibility: 'public' }
const onDay = (d, uri, date = '2026-10-18') => d.rows(uri).filter((e) => e.value.date === date)
async function twiceLogged(rec = READING) {
  const w = world({ records: { [TC.number]: { reading: rec, other: rec } } })
  const d = await w.device().open()
  const uri = w.uri('number', 'reading')
  await d.store.logNumber(d.tracker(uri), 1, { note: 'Light Bringer' })
  await d.store.logNumber(d.tracker(uri), 1, { date: '2026-10-17' })
  await d.store.logNumber(d.tracker(w.uri('number', 'other')), 1)
  await d.settle()
  // Another app, which names its record as any other.
  const theirs = { $type: TC.entry, tracker: uri, trackerKind: 'number', date: '2026-10-18', value: 1, note: 'Light Bringer', visibility: 'public', createdAt: '2026-10-18T10:18:00.000Z' }
  w.host.put(TC.entry, '3ktheirs', theirs)
  const again = async () => {
    await d.store.refresh()
    await d.settle()
  }
  await again()
  const own = await deterministicEntryRkey(uri, '2026-10-18')
  const left = () => w.host.all(TC.entry).filter((r) => r.value.tracker === uri).map((r) => [r.rkey, r.value.date]).sort()
  return { w, d, uri, own, theirs, again, left, day: () => onDay(d, uri).map((e) => e.rkey).sort() }
}

check('a day cleared takes every record of it, whichever app wrote it, and nothing else', async () => {
  for (const [what, clear] of Object.entries({
    'cleared': (t) => t.d.store.clearDay(t.d.tracker(t.uri)),
    'un-ticked': (t) => t.d.store.tapToggle(t.d.tracker(t.uri), t.d.rows(t.uri)),
  })) {
    const t = await twiceLogged()
    eq(t.day(), [t.own, '3ktheirs'].sort(), `${what}: two to begin with`)
    await clear(t)
    eq(t.day(), [], `${what}: off the screen`)
    await t.d.settle()
    await t.again()
    eq([t.day(), t.left().map(([, date]) => date)], [[], ['2026-10-17']], `${what}: and not back with the next load`)
    eq(onDay(t.d, t.w.uri('number', 'other')).length, 1, `${what}: another tracker’s day stands`)
    t.d.close()
  }
})

check('…one this app has logged over since, too, which a load would have brought back', async () => {
  const t = await twiceLogged({ name: 'Water', inputMethod: 'counter', visibility: 'public' })
  await t.d.store.stepCounter(t.d.tracker(t.uri), 1)
  eq(t.day(), [t.own], 'one on the screen')
  eq(t.left().length, 3, 'a log deletes nothing')
  const gone = await t.d.store.clearDay(t.d.tracker(t.uri))
  eq(gone.map((e) => e.rkey).sort(), [t.own, '3ktheirs'].sort(), 'and it says what went')
  await t.d.settle()
  await t.again()
  eq([t.day(), t.left().length], [[], 1])
  // Each goes back as it was.
  for (const e of gone) await t.d.store.restoreEntry(t.d.tracker(t.uri), e)
  await t.d.settle()
  eq(t.w.host.get(TC.entry, '3ktheirs'), t.theirs)
  eq(t.w.host.get(TC.entry, t.own).value, 2)
  await t.again()
  eq(t.day(), [t.own, '3ktheirs'].sort())
  t.d.close()
})

check('…and taking back what this app wrote leaves the other app’s, in view again', async () => {
  const t = await twiceLogged({ name: 'Mood', inputMethod: 'rating', visibility: 'public' })
  await t.d.store.editDay(t.d.tracker(t.uri), '2026-10-18', 4)
  eq(t.day(), [t.own])
  const sent = t.w.host.writes.length
  await t.d.store.clearDay(t.d.tracker(t.uri), '2026-10-18', { own: true })
  eq(t.day(), ['3ktheirs'])
  await t.d.settle()
  eq(t.w.host.writes.slice(sent).length, 1, 'one delete, and nothing written of the other’s')
  await t.again()
  eq([t.day(), t.w.host.get(TC.entry, '3ktheirs')], [['3ktheirs'], t.theirs])
  t.d.close()
})

// ==== a launch whose session check is still out =================================
async function gap() {
  const w = world({ records: { [TC.number]: { water: WATER, tea: { ...WATER, name: 'Tea' }, old: { ...WATER, name: 'Old' } }, [TC.time]: { focus: { name: 'Focus', inputMethod: 'clock', visibility: 'public' } } } })
  w.host.atHome()
  const d = await w.device().open()
  await d.store.logNumber(d.tracker(w.uri('number', 'water')), 2)
  await d.settle()
  d.close()
  let answer
  d.checkOut = new Promise((yes) => (answer = (stands) => ((d.checkOut = null), yes(stands))))
  d.watched = true
  await d.open({ settle: false })
  for (let n = 0; d.state.status !== 'ready' && n < 400; n++) await wait(5)
  Object.assign(w.host, { asked: [], writes: [] })
  const taps = async () => {
    const water = () => d.tracker(w.uri('number', 'water'))
    for (let i = 0; i < 3; i++) await d.store.stepCounter(water(), 1)
    await d.store.logNumber(d.tracker(w.uri('number', 'tea')), 4)
    await d.store.clearDay(d.tracker(w.uri('number', 'tea')))
    await d.store.deleteTracker(d.tracker(w.uri('number', 'old')))
    await d.store.startClock(d.tracker(w.uri('time', 'focus')))
    await d.store.startOccurrence?.('evening', '2026-10-18', 1)
  }
  return { w, d, answer, taps, water: w.uri('number', 'water') }
}

check('a launch whose session check is still out paints, reads nothing and sends nothing', async () => {
  const g = await gap()
  const { d, w } = g
  eq(d.days(g.water), { '2026-10-18': 2 }, 'painted from the copy')
  await g.taps()
  eq(d.days(g.water), { '2026-10-18': 5 })
  await d.look(false)
  await d.look(true) // and whatever else asks for a pass or a load
  d.events.fire('online')
  d.store.refresh()
  d.store.flush({ asks: true })
  await d.pass(5000)
  await wait(300)
  eq([w.host.asked, w.host.writes], [[], []], 'nothing reached the host')
  eq([d.state.loadedAt ?? null, d.state.settledAt ?? null, d.state.retrying ?? false], [null, null, false], 'and no load is said to have come back')
  const queue = d.queued()
  ok(queue.length > 3, `queued: ${queue}`)
  g.answer(true)
  await wait(100)
  await d.settle()
  eq(d.queued(), [])
  const sent = w.host.writes.map(([kind, c, rkey]) => `${kind} ${c.split('.').pop()}/${rkey}`)
  eq([...sent].sort(), queue, 'each went once, as it then stood')
  eq([hostDays(w.host, g.water), d.days(g.water)], [{ '2026-10-18': 5 }, { '2026-10-18': 5 }])
  ok(d.state.loadedAt && w.host.asked.includes('straight listRecords number') && !w.host.asked.some((x) => x.startsWith('proxied listRecords')), `then it is read, straight from its host: ${w.host.asked}`)
  d.close()
})

check('…and when the session turns out to be over, still nothing, with the queue and the page kept', async () => {
  const g = await gap()
  const { d, w } = g
  await g.taps()
  const queue = d.queued()
  const was = painted(d)
  await wait(300)
  g.answer(false)
  await wait(300)
  await d.pass(600_000)
  eq([w.host.asked, w.host.writes], [[], []], 'nothing reached the host')
  eq([d.queued(), painted(d)], [queue, was], 'the queue and what is drawn as they were')
  eq([d.state.status, d.state.loadedAt ?? null, !!d.state.settledAt], ['ready', null, true], 'a load that didn’t come back')
  d.close()
  await d.open() // signed in again
  await d.settle()
  eq([d.queued(), hostDays(w.host, g.water)], [[], { '2026-10-18': 5 }], 'and all of it goes once signed in again')
  d.close()
})

check('…nor a post, which says what is logged once it can go', async () => {
  for (const stands of [true, false]) {
    const { w, d, t } = await poster({ name: 'Read', inputMethod: 'note', visibility: 'public', share: share({ trigger: 'cadence' }) }, 'list')
    await d.settle()
    d.close()
    let answer
    d.checkOut = new Promise((yes) => (answer = (v) => ((d.checkOut = null), yes(v))))
    await d.open({ settle: false })
    for (let n = 0; d.state.status !== 'ready' && n < 400; n++) await wait(5)
    for (const text of ['One', 'Two']) await d.store.addListEntry(t(), { text })
    await d.store.deleteListEntry(t(), d.rows(t().uri).find((e) => e.value.note === 'Two'))
    await wait(300)
    eq(postsOf(w.host), [], 'none before the answer')
    answer(stands)
    await wait(100)
    await d.settle()
    eq(postsOf(w.host), stands ? ['New entry in Read: “One”'] : [], String(stands))
    d.close()
  }
})

check('…nor for an account the page has left by then', async () => {
  for (const stands of [true, false]) {
    const g = await gap()
    await g.taps()
    const queue = g.d.queued()
    const { store } = g.d
    g.d.close()
    g.answer(stands)
    await wait(300)
    eq([g.w.host.asked, g.w.host.writes, g.d.queued()], [[], [], queue])
    eq([store.getTrackerState().trackers.length, store.getTrackerState().settledAt ?? null], [0, null], 'nothing is put back')
  }
})

check('…nor is a source another app writes asked about until it is answered, and one left alone isn’t read then', async () => {
  for (const [stands, changed] of [[true, false], [true, true], [false, true]]) {
    const { w, d, uri, artists, launch, calm, reads, proofs } = await longSource()
    await launch()
    await calm('to begin with')
    d.close()
    if (changed) plays(w.host, ['2026-10-18'], 1, () => 'New')
    let answer
    d.checkOut = new Promise((yes) => (answer = (v) => ((d.checkOut = null), yes(v))))
    Object.assign(w.host, { asked: [], writes: [] })
    await d.open({ settle: false })
    for (let n = 0; d.state.status !== 'ready' && n < 400; n++) await wait(5)
    await d.store.logNumber(d.tracker(w.uri('number', 'water')), 3)
    d.store.load()
    await wait(300)
    const what = `${stands}, ${changed}`
    eq([w.host.asked, w.host.writes, d.days(uri)], [[], [], full], what)
    reads()
    proofs()
    answer(stands)
    await wait(100)
    await d.settle()
    await wait(100)
    await d.settle()
    const then = stands && changed ? { ...full, '2026-10-18': 31 } : full
    eq([d.days(uri), hostDays(w.host, uri), d.days(artists)['2026-10-18'], reads() > 0, proofs() > 0], [then, then, stands && changed ? 6 : 5, stands && changed, stands], what)
    d.close()
  }
})

check('a stop queued before clocks were noted is sent as it was', async () => {
  const p = await pair()
  await p.start('focus', p.pad)
  const key = `${p.w.did}::${TIMER}::self`
  p.phone.idb.rows.set(key, { key, id: 'old', did: p.w.did, type: 'delete', collection: TIMER, rkey: 'self', space: null, ts: 1 })
  await p.refresh(p.phone, p.pad)
  eq(p.running(), [null, null, null])
  p.close()
})

// ==== a check-in on two devices =================================================
check('a check-in picked up from the snapshot doesn’t undo what another device did since', async () => {
  const names = ['a', 'b', 'c']
  const w = world({ records: { [TC.list]: Object.fromEntries(names.map((n) => [n, { name: n, inputMethod: 'note' }])) } })
  const [a, b, c] = names.map((n) => w.uri('list', n))
  const rkey = 'evening-2026-10-18-1'
  const phone = await w.device().open()
  await phone.store.startOccurrence('evening', '2026-10-18', 1)
  await phone.store.skipOccurrence(rkey, a)
  await phone.store.answerOccurrence(rkey, c)
  await phone.settle()
  phone.close()
  const pad_ = await w.device().open()
  await pad_.store.answerOccurrence(rkey, a)
  await pad_.store.unanswerOccurrence(rkey, c)
  await pad_.settle()
  phone.online = false
  await phone.open()
  await phone.store.answerOccurrence(rkey, b)
  await phone.settle()
  await phone.go(true)
  await phone.refresh()
  const says = (v) => [[...v.answered].sort(), v.skipped]
  eq(says(w.host.get(TC.checkin, rkey)), [[a, b], []], 'on the host')
  eq(says(phone.store.occurrenceByRkey(rkey).value), [[a, b], []], 'on the phone')
  phone.close()
  pad_.close()
})

check('…and what was answered here offline before the relaunch still counts', async () => {
  const names = ['a', 'b', 'c']
  const w = world({ records: { [TC.list]: Object.fromEntries(names.map((n) => [n, { name: n, inputMethod: 'note' }])) } })
  const [a, b, c] = names.map((n) => w.uri('list', n))
  const rkey = 'evening-2026-10-18-1'
  const phone = await w.device().open()
  await phone.go(false)
  await phone.store.startOccurrence('evening', '2026-10-18', 1)
  await phone.store.answerOccurrence(rkey, a)
  await phone.settle()
  await phone.open()
  await phone.store.answerOccurrence(rkey, b)
  await phone.settle()
  const pad_ = await w.device().open()
  await pad_.store.startOccurrence('evening', '2026-10-18', 1)
  await pad_.store.answerOccurrence(rkey, c)
  await pad_.settle()
  await phone.go(true)
  await phone.refresh()
  eq([...w.host.get(TC.checkin, rkey).answered].sort(), [a, b, c])
  phone.close()
  pad_.close()
})

// ==== posting ===================================================================
const share = (over = {}) => ({ enabled: true, every: 1, includeStreak: true, trigger: 'goal', ...over })
const READ = (over = {}, rest = {}) => ({ name: 'Read', inputMethod: 'value', unit: 'books', visibility: 'public', goal: { type: 'reach', aggregation: 'sum', targetValue: 24 }, share: share(over), ...rest })
const postsOf = (host) => host.all(POST).map((p) => p.value.text)
/** A device whose tracker has had its first post, so the rest go by themselves. */
async function poster(rec, kind = 'number', now) {
  const w = world({ now, records: { [TC[kind]]: { read: rec } } })
  const d = await w.device().open()
  const uri = w.uri(kind, 'read')
  d.store.markTrackerShared(uri)
  return { w, d, uri, t: () => d.tracker(uri), ledger: () => JSON.parse(d.local.get(`tracker-share-${w.did}`)) }
}

check('a goal met offline is posted once back online, once', async () => {
  const { w, d, t } = await poster(READ())
  await d.go(false)
  await d.store.logNumber(t(), 24)
  await d.settle()
  eq(postsOf(w.host), [])
  await d.go(true)
  await wait(50)
  eq(postsOf(w.host), ['Hit my goal on Read: 24 of 24 books.'])
  eq(d.said().filter((m) => m.includes('Bluesky')), ['Shared to Bluesky'])
  await d.refresh()
  await d.store.logNumber(t(), 1, { date: '2026-10-17' })
  await d.settle()
  await wait(50)
  eq(postsOf(w.host).length, 1, 'no second')
  d.close()
})

check('…after a reload, or at the next log', async () => {
  const { w, d, uri } = await poster(READ())
  await d.go(false)
  await d.store.logNumber(d.tracker(uri), 24)
  await d.settle()
  d.online = true
  await d.open()
  await wait(50)
  eq(postsOf(w.host).length, 1, 'a reload')
  d.close()
  const q = await poster(READ())
  q.w.host.before = async (kind, c) => {
    if (c === POST) throw xrpc(503, 'down')
  }
  await q.d.store.logNumber(q.t(), 24)
  await q.d.settle()
  await wait(50)
  eq(postsOf(q.w.host), [])
  q.w.host.before = null
  await q.d.store.logNumber(q.t(), 1, { date: '2026-10-17' })
  await q.d.settle()
  await wait(50)
  eq(postsOf(q.w.host), ['Hit my goal on Read: 25 of 24 books.'], 'the next log')
  q.d.close()
})

check('…an answer lost makes no second post', async () => {
  const { w, d, t } = await poster(READ())
  w.host.after = async (kind, c) => {
    if (c === POST) throw lost()
  }
  await d.store.logNumber(t(), 24)
  await d.settle()
  await wait(50)
  w.host.after = null
  eq(postsOf(w.host).length, 1)
  await d.refresh()
  await wait(50)
  eq(postsOf(w.host).length, 1)
  eq(d.said().filter((m) => m.includes('Bluesky')), ['Shared to Bluesky'])
  d.close()
})

check('…a day later it doesn’t go by itself, and stays due for the next log', async () => {
  const { w, d, t } = await poster(READ())
  await d.go(false)
  await d.store.logNumber(t(), 24)
  await d.settle()
  pass(DAY)
  await d.go(true)
  await wait(50)
  eq(postsOf(w.host), [], 'its day is over')
  await d.store.logNumber(t(), 1)
  await d.settle()
  await wait(50)
  eq(postsOf(w.host), ['Hit my goal on Read: 25 of 24 books.'])
  d.close()
})

check('…nor once what it says isn’t so: the log cleared, sharing off, archived, deleted', async () => {
  const undone = {
    cleared: (s, t) => s.clearDay(t),
    off: (s, t) => s.saveShareConfig(t, { ...t.value.share, enabled: false }),
    'all off': (s) => s.setAutoShareEnabled(false),
    archived: (s, t) => s.toggleArchive(t),
    deleted: (s, t) => s.deleteTracker(t),
  }
  for (const [how, undo] of Object.entries(undone)) {
    const { w, d, t } = await poster(READ())
    await d.go(false)
    await d.store.logNumber(t(), 24)
    await undo(d.store, t())
    await d.settle()
    await d.go(true)
    await wait(50)
    eq(postsOf(w.host), [], how)
    d.close()
  }
})

check('a post due every log: each waits, with its words as they are now, and none is said twice', async () => {
  const { w, d, t } = await poster({ name: 'Read', inputMethod: 'note', visibility: 'public', share: share({ trigger: 'cadence' }) }, 'list')
  await d.go(false)
  await d.store.addListEntry(t(), { text: 'One' })
  await d.store.addListEntry(t(), { text: 'Two' })
  await d.store.editListEntry(t(), d.rows(t().uri).find((e) => e.value.note === 'Two'), { text: 'Two, again' })
  await d.settle()
  await d.go(true)
  await wait(50)
  eq(postsOf(w.host), ['New entry in Read: “One”', 'New entry in Read: “Two, again”'])
  eq(d.said().filter((m) => m.includes('Bluesky')), ['Shared to Bluesky'])
  await d.go(false)
  await d.store.addListEntry(t(), { text: 'Three' })
  pass(DAY)
  await d.go(true)
  await wait(50)
  eq(postsOf(w.host).length, 2, 'not the day after')
  d.close()
  const f = await poster({ name: 'Focus', inputMethod: 'clock', visibility: 'public', share: share({ trigger: 'cadence' }) }, 'time')
  await f.d.go(false)
  for (const h of ['08', '09']) await f.d.store.addTimeEntry(f.t(), { startedAt: `2026-10-18T${h}:00:00.000Z`, endedAt: `2026-10-18T${h}:30:00.000Z` })
  await f.d.settle()
  await f.d.go(true)
  await wait(50)
  eq(postsOf(f.w.host), ['1h of Focus today'], 'one for two that say the same')
  f.d.close()
})

check('…nor lost to another tab, which hasn’t read what this one logged', async () => {
  const { w, d, t } = await poster({ name: 'Read', inputMethod: 'note', visibility: 'public', share: share({ trigger: 'cadence' }) }, 'list')
  const tab = w.device()
  d.beside = true
  Object.assign(tab, { local: d.local, idb: d.idb, beside: true })
  await tab.open()
  w.host.before = async () => {
    throw xrpc(503, 'down')
  }
  await d.store.addListEntry(t(), { text: 'One' })
  await d.settle()
  w.host.before = null
  await tab.store.addListEntry(tab.tracker(t().uri), { text: 'Two' })
  await wait(50)
  for (const x of [tab, d]) await x.refresh()
  await wait(50)
  eq(postsOf(w.host).sort(), ['New entry in Read: “One”', 'New entry in Read: “Two”'])
  d.close()
  tab.close()
})

check('a streak and a best wait the same way', async () => {
  const { w, d, t } = await poster(READ({ trigger: 'record' }, { goal: undefined }))
  await d.store.logNumber(t(), 5, { date: '2026-10-17' })
  await d.go(false)
  await d.store.logNumber(t(), 9)
  await d.settle()
  await d.go(true)
  await wait(50)
  eq(postsOf(w.host), ['New best on Read: 9 books.'])
  d.close()
  const s = await poster(READ({ trigger: 'streak' }, { goal: { type: 'streak', period: 'day' }, inputMethod: 'toggle' }))
  await s.d.store.logNumber(s.t(), 1, { date: '2026-10-16' })
  await s.d.store.logNumber(s.t(), 1, { date: '2026-10-17' })
  await s.d.go(false)
  await s.d.store.logNumber(s.t(), 1)
  await s.d.settle()
  await s.d.go(true)
  await wait(50)
  eq(postsOf(s.w.host), ['3-day streak on Read.'])
  s.d.close()
})

check('a project’s step waits too, and goes only while it is ticked', async () => {
  const project = { name: 'Shed', visibility: 'public', milestones: [{ id: 'a', title: 'Base' }, { id: 'b', title: 'Roof' }], share: share({ trigger: 'cadence' }) }
  const { w, d, t } = await poster(project, 'project')
  await d.go(false)
  await d.store.toggleMilestone(t(), 'a')
  await d.settle()
  await d.go(true)
  await wait(50)
  eq(postsOf(w.host), ['Milestone done on Shed (50% complete).'])
  await d.go(false)
  await d.store.toggleMilestone(t(), 'b')
  await d.store.toggleMilestone(t(), 'b')
  await d.settle()
  await d.go(true)
  await wait(50)
  eq(postsOf(w.host).length, 1, 'unticked again')
  d.close()
})

check('a post the host turns down says so, once, and isn’t tried again', async () => {
  const { w, d, t } = await poster(READ())
  let asked = 0
  w.host.before = async (kind, c) => {
    if (c !== POST) return
    asked++
    throw xrpc(400, 'InvalidRecord')
  }
  await d.store.logNumber(t(), 24)
  await d.settle()
  await wait(50)
  await d.refresh()
  await d.store.logNumber(t(), 1, { date: '2026-10-17' })
  await d.settle()
  await wait(50)
  eq([asked, d.said().filter((m) => m.includes('Bluesky'))], [1, ['Couldn’t share Read to Bluesky.']])
  d.close()
})

check('a goal only its owner can read is met in silence', async () => {
  const form = (visibility) => ({
    name: 'Read',
    inputMethod: 'form',
    visibility: 'public',
    fields: [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', ...(visibility ? { visibility } : {}) }],
    goal: { type: 'reach', aggregation: 'sum', targetValue: 100, basis: 'field', key: 'hr', countFrom: 'start', startDate: '2026-10-01T00:00:00.000Z' },
    share: share(),
  })
  for (const [visibility, n] of [['private', 0], ['unlisted', 0], [undefined, 1]]) {
    const { w, d, t } = await poster(form(visibility), 'dataset')
    globalThis.__spaces = { status: 'ready', supported: true, reason: null, personal: personalOf(w.did), groups: [] }
    await d.load()
    await d.store.addRow(t(), { fields: [{ key: 'km', value: 5 }, { key: 'hr', value: 150 }] })
    await d.settle()
    await wait(50)
    eq(postsOf(w.host).length, n, String(visibility))
    d.close()
  }
})

check('a ledger that isn’t one reads as empty', async () => {
  for (const bad of ['null', '3', '"x"', '[]', '{"counts":null,"posted":7}', '{']) {
    const { w, d, t } = await poster(READ({ trigger: 'cadence' }, { goal: undefined }))
    d.local.set(`tracker-share-${w.did}`, bad)
    d.store.markTrackerShared(t().uri)
    await d.store.logNumber(t(), 2)
    await d.settle()
    await wait(50)
    eq(postsOf(w.host), ['Logged Read: 2 books'], bad)
    d.close()
  }
})

// ==== kept in the private space (D-50) ==========================================
// The space's 'self' record of a collection, or any other row of it.
const inSpaceOf = (w, kind, rkey = 'self') => w.host.spaces.get(`${personalOf(w.did)}|${TC[kind]}/${rkey}`) ?? null
const putSpace = (w, kind, rkey, value) => w.host.spaces.set(`${personalOf(w.did)}|${TC[kind]}/${rkey}`, { $type: TC[kind], createdAt: '2026-10-01T10:00:00.000Z', ...value })
const kept = (w, kind, rkey) => `${personalOf(w.did)}/${w.did}/${TC[kind]}/${rkey}`
/** A world whose sign-in may write all of the personal space, with Water public and Pulse kept there. */
function privateWorld({ records = {}, keeps = true } = {}) {
  const w = world({ records: { [TC.number]: { water: WATER }, ...records } })
  putSpace(w, 'number', 'pulse', { ...WATER, name: 'Pulse' })
  spacesAre(w.did, { keeps })
  return { ...w, pulse: kept(w, 'number', 'pulse') }
}
/** Nothing public names a space: the leak rule over the whole repo. */
const noneLeaked = (w) => eq([...w.host.repo].filter(([, v]) => JSON.stringify(v).includes('at:space/')).map(([k]) => k), [], 'a public record names a space')
const MORNING = { id: 'morning', name: 'Morning', trackers: [], schedule: { kind: 'times', perDay: 1 } }
const namesOf = (rec) => (rec?.checkins || []).map((c) => c.id)

check('settings move into the private space, and the public copy goes once they are there', async () => {
  const w = privateWorld({ records: { [TC.preferences]: { self: { theme: 'dark', units: 'metric', defaultVisibility: 'unlisted', updatedAt: '2026-10-01T10:00:00.000Z' } } } })
  const d = await w.device().open()
  await d.load()
  const open = w.host.get(TC.preferences, 'self')
  const mine = inSpaceOf(w, 'privateSettings')
  eq([open.theme, open.defaultVisibility, open.units, open.inPrivateSpace], [undefined, undefined, 'metric', true])
  eq([mine.theme, mine.defaultVisibility, mine.units], ['dark', 'unlisted', undefined])
  eq([d.state.settings.value.theme, d.state.settings.value.units, d.store.getDefaultVisibility()], ['dark', 'metric', 'unlisted'])
  const n = w.host.writes.length
  await d.load()
  eq(w.host.writes.length, n, 'and nothing more is written')
  await d.store.savePreferences({ theme: 'light', units: 'imperial' })
  await d.settle()
  eq([w.host.get(TC.preferences, 'self').theme, w.host.get(TC.preferences, 'self').units, inSpaceOf(w, 'privateSettings').theme], [undefined, 'imperial', 'light'])
  d.close()
})

check('…not while the sign-in doesn’t cover it, and a host that refuses it loses nothing', async () => {
  const records = { [TC.preferences]: { self: { theme: 'dark', updatedAt: '2026-10-01T10:00:00.000Z' } } }
  const w = privateWorld({ keeps: false, records })
  const d = await w.device().open()
  await d.store.savePreferences({ theme: 'light' })
  d.store.setCheckinDevice('morning', { times: ['08:00'] })
  await d.settle()
  eq([w.host.get(TC.preferences, 'self').theme, inSpaceOf(w, 'privateSettings')], ['light', null])
  d.close()
  const x = privateWorld({ records })
  x.host.before = async (kind, collection) => {
    if (collection === TC.privateSettings) throw xrpc(400, 'not in this type', 'InvalidRequest')
  }
  const e = await x.device().open()
  await e.load()
  eq([x.host.get(TC.preferences, 'self').theme, inSpaceOf(x, 'privateSettings'), e.state.settings.value.theme], ['dark', null, 'dark'])
  e.close()
})

check('…and a device that can’t read them takes no default for a choice', async () => {
  const paused = { autoShareEnabled: false, defaultVisibility: 'unlisted', updatedAt: '2026-10-01T10:00:00.000Z' }
  const w = privateWorld({ records: { [TC.number]: { read: READ({ trigger: 'cadence' }, { goal: undefined }) }, [TC.preferences]: { self: paused } } })
  const a = await w.device().open()
  await a.load()
  eq(w.host.get(TC.preferences, 'self').autoShareEnabled, undefined, 'moved')
  a.close()
  for (const says of [{ keeps: false, supported: false, personal: null, reason: 'backend' }, { keeps: true }]) {
    spacesAre(w.did, says)
    const b = await w.device().open()
    const uri = w.uri('number', 'read')
    b.store.markTrackerShared(uri)
    await b.store.logNumber(b.tracker(uri), 2)
    await b.settle()
    await wait(50)
    eq([postsOf(w.host).length, b.store.getDefaultVisibility()], [0, 'unlisted'], JSON.stringify(says))
    b.close()
  }
})

check('the times set for a check-in reach another device, the later change winning', async () => {
  const w = privateWorld({ records: { [TC.checkins]: { self: { checkins: [MORNING] } } } })
  const a = await w.device().open()
  a.store.setCheckinDevice('morning', { times: ['08:00'], remind: true })
  await a.settle()
  eq(inSpaceOf(w, 'privateSettings').checkinTimes.map((t) => [t.checkin, t.times]), [['morning', ['08:00']]])
  ok(!JSON.stringify([...w.host.repo]).includes('08:00'), 'nothing public says the time')
  const b = await w.device().open()
  eq([b.store.deviceTimes().morning.times, JSON.parse(b.local.get([...b.local.keys()].find((k) => k.includes('checkin') && b.local.get(k).includes('morning')))).morning.remind], [['08:00'], undefined], 'the time, never the reminder')
  pass(MIN)
  b.store.setCheckinDevice('morning', { times: ['09:30'] })
  await b.settle()
  await a.load()
  eq(a.store.deviceTimes().morning.times, ['09:30'])
  // Deleted: its times go too, and the other device doesn't put them back.
  pass(MIN)
  await b.load()
  await b.store.deleteCheckin('morning')
  await b.settle()
  await a.load()
  eq(inSpaceOf(w, 'privateSettings').checkinTimes || [], [])
  a.close()
  b.close()
})

check('a private space is made without a word when there are times to keep', async () => {
  const w = world({ records: { [TC.checkins]: { self: { checkins: [MORNING] } } } })
  spacesAre(w.did, { keeps: true, personal: null })
  let made = 0
  globalThis.__makeSpace = () => {
    made++
    spacesAre(w.did, { keeps: true })
    return personalOf(w.did)
  }
  const d = w.device()
  await d.open()
  eq(made, 0, 'nothing to keep, none made')
  d.store.setCheckinDevice('morning', { times: ['07:15'] })
  await d.load()
  await d.settle()
  await wait(50)
  await d.settle()
  eq([made, inSpaceOf(w, 'privateSettings')?.checkinTimes?.[0]?.times], [1, ['07:15']])
  delete globalThis.__makeSpace
  d.close()
})

check('a private check-in: its setup, its days and its answers are all in the space', async () => {
  const w = privateWorld({ records: { [TC.checkins]: { self: { checkins: [MORNING] } } } })
  const notes = kept(w, 'list', 'notes')
  putSpace(w, 'list', 'notes', { name: 'Notes', inputMethod: 'note' })
  const d = await w.device().open()
  const c = await d.store.createCheckin({ id: 'evening', name: 'Evening', trackers: [w.pulse, w.uri('number', 'water')], schedule: { kind: 'anytime' }, private: true })
  eq([c.private, c.trackers.length], [true, 2])
  const occ = await d.store.startOccurrence(c.id, '2026-10-18', 1)
  await d.store.logNumber(d.tracker(w.pulse), 60)
  const entry = d.rows(w.pulse)[0]
  await d.store.answerOccurrence(occ, w.pulse, { entryRkey: entry.rkey })
  const note = await d.store.addListEntry(d.tracker(notes), { text: 'Slept badly' })
  await d.store.answerOccurrence(occ, notes, { entryRkey: note.rkey })
  await d.store.finishOccurrence(d.store.occurrenceByRkey(occ.rkey))
  await d.settle()
  eq([namesOf(inSpaceOf(w, 'checkins')), namesOf(w.host.get(TC.checkins, 'self'))], [['evening'], ['morning']])
  const held = inSpaceOf(w, 'checkin', occ.rkey)
  eq([held.answered, held.entries, !!held.finishedAt], [[w.pulse, notes], [kept(w, 'entry', note.rkey)], true])
  ok(!('private' in inSpaceOf(w, 'checkins').checkins[0]), 'the mark is the app’s, never stored')
  eq(w.host.all(TC.checkin), [], 'no public occurrence')
  noneLeaked(w)
  // Another device reads the same, in the order the private record keeps.
  const b = await w.device().open()
  eq([b.store.getCheckins().map((x) => [x.id, !!x.private]), b.state.checkinRecords.map((r) => [r.rkey, !!r.space])], [[['morning', false], ['evening', true]], [[occ.rkey, true]]])
  await b.store.reorderCheckins(['evening', 'morning'])
  await b.settle()
  await d.load()
  eq(d.store.getCheckins().map((x) => x.id), ['evening', 'morning'])
  // A public one still can't ask about a private tracker.
  eq(await d.store.toggleCheckinTracker('morning', w.pulse), null)
  await d.settle()
  noneLeaked(w)
  d.close()
  b.close()
})

check('making a check-in private moves it, the public one going last; a refusal leaves it public', async () => {
  const records = { [TC.checkins]: { self: { checkins: [MORNING, { ...MORNING, id: 'noon', name: 'Noon' }] } }, [TC.checkin]: { 'morning-2026-10-18-1': { checkin: 'morning', date: '2026-10-18', answered: [], startedAt: '2026-10-18T08:00:00.000Z' } } }
  const w = privateWorld({ records })
  const d = await w.device().open()
  await d.store.updateCheckin('morning', { private: true })
  await d.settle()
  await wait(50)
  await d.settle()
  eq([namesOf(inSpaceOf(w, 'checkins')), namesOf(w.host.get(TC.checkins, 'self'))], [['morning'], ['noon']])
  const order = w.host.writes.filter(([, c]) => c === TC.checkins).map(([, , , r]) => namesOf(r).join())
  ok(order.indexOf('morning') < order.indexOf('noon'), `the space’s copy first: ${order}`)
  // Today's occurrence was public; the next answer takes it along.
  const occ = d.store.occurrenceByRkey('morning-2026-10-18-1')
  await d.store.skipOccurrence(occ, w.pulse)
  await d.settle()
  await wait(50)
  await d.settle()
  eq([w.host.get(TC.checkin, occ.rkey), inSpaceOf(w, 'checkin', occ.rkey)?.skipped], [undefined, [w.pulse]])
  // And back: its public copy again, without the private tracker it asked.
  await d.store.updateCheckin('morning', { private: false })
  await d.settle()
  eq([namesOf(inSpaceOf(w, 'checkins')), namesOf(w.host.get(TC.checkins, 'self')).sort()], [[], ['morning', 'noon']])
  noneLeaked(w)
  d.close()

  const x = privateWorld({ records })
  x.host.before = async (kind, collection, rkey, record) => {
    if (collection === TC.checkins && namesOf(record).includes('morning') && !namesOf(record).includes('noon')) throw xrpc(400, 'not in this type', 'InvalidRequest')
  }
  const e = await x.device().open()
  await e.store.updateCheckin('morning', { private: true })
  await e.settle()
  await wait(50)
  await e.settle()
  eq([namesOf(x.host.get(TC.checkins, 'self')), e.store.getCheckins().map((c) => [c.id, !!c.private])], [['morning', 'noon'], [['morning', false], ['noon', false]]])
  e.close()
})

check('a pause reaches the public check-ins and the private ones', async () => {
  const w = privateWorld({ records: { [TC.checkins]: { self: { checkins: [MORNING] } } } })
  putSpace(w, 'checkins', 'self', { checkins: [{ ...MORNING, id: 'night', name: 'Night' }] })
  const d = await w.device().open()
  await d.store.pauseCheckins('2026-10-25T00:00:00.000Z')
  await d.settle()
  eq([w.host.get(TC.checkins, 'self').pausedUntil, inSpaceOf(w, 'checkins').pausedUntil], ['2026-10-25T00:00:00.000Z', '2026-10-25T00:00:00.000Z'])
  pass(HOUR)
  await d.store.resumeCheckins()
  await d.settle()
  eq([w.host.get(TC.checkins, 'self').pausedUntil, inSpaceOf(w, 'checkins').pausedUntil, d.store.checkinsPaused()], [undefined, undefined, false])
  d.close()
})

check('a clock on a private tracker shows on another device, and never in the public record', async () => {
  const w = privateWorld()
  putSpace(w, 'time', 'focus', { name: 'Focus', inputMethod: 'clock' })
  const focus = kept(w, 'time', 'focus')
  const a = await w.device().open()
  await a.store.startClock(a.tracker(focus), { category: null })
  await a.settle()
  eq([a.store.isLocalClock(), inSpaceOf(w, 'timer')?.tracker, w.host.get(TC.timer, 'self')], [false, focus, undefined])
  const b = await w.device().open()
  eq(b.state.runningTimer?.trackerUri, focus)
  pass(10 * MIN)
  await b.store.stopClock()
  await b.settle()
  await a.load()
  eq([a.state.runningTimer, inSpaceOf(w, 'timer'), a.rows(focus).map((r) => r.value.value)], [null, null, [600]])
  // One clock for the account: starting a public one stops the private one.
  w.host.put(TC.time, 'read', { $type: TC.time, name: 'Read', inputMethod: 'clock', createdAt: '2026-10-01T10:00:00.000Z' })
  await a.load()
  await a.store.startClock(a.tracker(focus))
  await a.settle()
  await b.load()
  pass(5 * MIN)
  await b.store.startClock(b.tracker(w.uri('time', 'read')))
  await b.settle()
  await a.load()
  eq([a.state.runningTimer.trackerUri, inSpaceOf(w, 'timer'), a.rows(focus).map((r) => r.value.value).sort()], [w.uri('time', 'read'), null, [300, 600]])
  noneLeaked(w)
  a.close()
  b.close()
})

check('…and two devices’ clocks, one in each repo: the earlier stops where the later began', async () => {
  const w = privateWorld({ records: { [TC.time]: { read: { name: 'Read', inputMethod: 'clock' } } } })
  putSpace(w, 'time', 'focus', { name: 'Focus', inputMethod: 'clock' })
  const focus = kept(w, 'time', 'focus')
  const a = await w.device().open()
  const b = await w.device().open()
  await a.go(false)
  await a.store.startClock(a.tracker(focus))
  pass(20 * MIN)
  await b.store.startClock(b.tracker(w.uri('time', 'read')))
  await b.settle()
  pass(MIN)
  await a.go(true)
  await a.load()
  await wait(50)
  await a.settle()
  eq([a.state.runningTimer?.trackerUri, a.rows(focus).map((r) => r.value.value), inSpaceOf(w, 'timer')], [w.uri('time', 'read'), [1200], null])
  noneLeaked(w)
  a.close()
  b.close()
})

check('a new board is kept in the space and charts a private tracker beside a public one', async () => {
  const w = privateWorld()
  const d = await w.device().open()
  const board = await d.store.createDashboard({ title: 'Body' })
  await d.store.createWidget(board.uri, { tracker: w.pulse, type: 'line' })
  await d.store.createWidget(board.uri, { tracker: w.uri('number', 'water'), type: 'bar' })
  await d.settle()
  eq([w.host.all(TC.dashboard).length, w.host.all(TC.dashboardWidget).length, inSpaceOf(w, 'dashboard', board.rkey).widgets.length], [0, 0, 2])
  const b = await w.device().open()
  eq(b.store.widgetsForDashboard(board.uri).map((x) => x.value.tracker), [w.pulse, w.uri('number', 'water')])
  await b.store.deleteDashboard(b.state.dashboards[0])
  await b.settle()
  eq([inSpaceOf(w, 'dashboard', board.rkey), [...w.host.spaces.keys()].filter((k) => k.includes(TC.dashboardWidget)).length], [null, 0])
  noneLeaked(w)
  d.close()
  b.close()
})

const PUBLIC_BOARD = (did) => ({
  [TC.dashboard]: { body: { title: 'Body', widgets: [`at://${did}/${TC.dashboardWidget}/one`] } },
  [TC.dashboardWidget]: { one: { dashboard: `at://${did}/${TC.dashboard}/body`, tracker: `at://${did}/${TC.number}/water`, type: 'bar' } },
})
function boardWorld(opts) {
  const w = privateWorld(opts)
  for (const [collection, list] of Object.entries(PUBLIC_BOARD(w.did))) for (const [rkey, value] of Object.entries(list)) w.host.put(collection, rkey, { $type: collection, createdAt: '2026-10-01T10:00:00.000Z', ...value })
  return w
}

check('a public board moves whole when a private tracker is charted on it', async () => {
  const w = boardWorld()
  const d = await w.device().open()
  const board = d.state.dashboards[0]
  eq([d.store.boardTakes(board, d.tracker(w.pulse)), d.store.boardTakes(board, d.tracker(w.uri('number', 'water')))], ['moves', 'yes'])
  const chart = await d.store.createWidget(board.uri, { tracker: w.pulse, type: 'line' })
  ok(chart, 'the chart is made')
  await d.settle()
  await wait(50)
  await d.settle()
  eq([w.host.all(TC.dashboard).length, w.host.all(TC.dashboardWidget).length, inSpaceOf(w, 'dashboard', 'body').widgets], [0, 0, [kept(w, 'dashboardWidget', 'one'), chart.uri]])
  eq([d.state.dashboards.length, d.state.dashboards[0].rkey, d.store.widgetsForDashboard(d.state.dashboards[0].uri).length], [1, 'body', 2])
  noneLeaked(w)
  d.close()
})

check('…cut short, the next load finishes it; refused, it stays public; not covered, it can’t', async () => {
  const w = boardWorld()
  const d = await w.device().open()
  // The space has its copies and the page goes before the public ones do.
  w.host.before = async (kind, collection) => {
    if (kind === 'delete') throw lost()
  }
  await d.store.createWidget(d.state.dashboards[0].uri, { tracker: w.pulse, type: 'line' })
  await d.settle()
  d.kill()
  w.host.before = null
  eq([w.host.all(TC.dashboard).length, !!inSpaceOf(w, 'dashboard', 'body')], [1, true])
  const b = await w.device().open()
  await wait(50)
  await b.settle()
  eq([b.state.dashboards.map((x) => !!x.space), w.host.all(TC.dashboard).length, w.host.all(TC.dashboardWidget).length], [[true], 0, 0])
  b.close()

  const x = boardWorld()
  x.host.before = async (kind, collection, rkey, record) => {
    if (JSON.stringify(record || '').includes('at:space/')) throw xrpc(400, 'not in this type', 'InvalidRequest')
  }
  const e = await x.device().open()
  await e.store.createWidget(e.state.dashboards[0].uri, { tracker: x.pulse, type: 'line' })
  await e.settle()
  await wait(50)
  await e.load()
  eq([x.host.all(TC.dashboard).length, x.host.all(TC.dashboardWidget).length, e.state.dashboards.map((r) => !!r.space)], [1, 1, [false]])
  e.close()

  const y = boardWorld({ keeps: false })
  const f = await y.device().open()
  eq([f.store.boardTakes(f.state.dashboards[0], f.tracker(y.pulse)), await f.store.createWidget(f.state.dashboards[0].uri, { tracker: y.pulse, type: 'line' })], ['no', null])
  ok(f.said().includes('This tracker can’t go on this board.'), f.said())
  const made = await f.store.createDashboard({ title: 'New' })
  await f.settle()
  eq([!!made.space, y.host.all(TC.dashboard).length], [false, 2])
  noneLeaked(y)
  f.close()
})

check('private check-ins and boards are held while the space can’t be read, and gone where spaces don’t work', async () => {
  const w = privateWorld()
  putSpace(w, 'checkins', 'self', { checkins: [{ ...MORNING, id: 'night', name: 'Night' }] })
  putSpace(w, 'dashboard', 'body', { title: 'Body', widgets: [] })
  putSpace(w, 'privateSettings', 'self', { theme: 'dark' })
  const d = await w.device().open()
  const held = () => [d.store.getCheckins().map((c) => c.id), d.state.dashboards.length, d.state.settings?.value.theme ?? null]
  eq(held(), [['night'], 1, 'dark'])
  w.host.reads = async (collection, space) => {
    if (space) throw xrpc(500, 'down')
  }
  await d.load()
  eq(held(), [['night'], 1, 'dark'], 'its host is down')
  w.host.reads = null
  globalThis.__spaces = { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] }
  await d.load()
  eq(held(), [[], 0, 'dark'], 'known not to work: the settings stay')
  d.close()
})

for (const [n, [name, fn]] of cases.entries()) {
  if (part && n % PARTS !== Number(part)) continue
  if (only.length && !only.some((o) => name.includes(o))) continue
  try {
    await fn()
    passed++
    console.log(`✓ ${name}`)
  } catch (e) {
    failed++
    console.log(`✗ ${name}\n    ${e.message}${process.env.STACK ? `\n${e.stack}` : ''}`)
  }
}
console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

// Durable offline write queue (IndexedDB). Each op is a pending PDS write
// (put or delete of one record). The key is did::collection::rkey, so a newer
// op on the same record overwrites the older one — automatic coalescing with
// last-write-wins semantics (e.g. ten rapid milestone toggles → one op). Each
// op also carries a unique `id`, so the drain can tell the op it wrote from a
// newer one that replaced it mid-write (deleteOpIf). The store stamps what a
// replaced op stood for onto the op replacing it before it calls addOp or
// addOps (an entry's or folder's `since`, a private part's `versions`:
// trackerStore#stampOps, docs/SPACES.md "Writes"), so one write's ops go in
// one addOps transaction.
//
// A browser with no room left, or one that won't open the database, goes on
// queueing in memory (`isStored` false): a change is sent while the page is
// open whatever its storage does, and only one that can't be sent either is
// worth saying anything about. What it holds is stored as soon as it can be,
// and until it is stored or sent, closing the page asks first (askFirst). The
// pictures the worker keeps go first of all, to make room (makeRoom).
//
// Substrate-recut cutover: the DB name is bumped to `-v2` so the fresh DB starts
// empty. The outbox is keyed only by `did`; a code deploy alone never drains it,
// so any op queued before the recut (e.g. collection:'…habit', trackerKind:'habit')
// would otherwise flush a putRecord to a now-retired NSID. A new DB abandons the
// old queue entirely — pre-cutover ops are stranded (harmless) rather than flushed.
import { makeRoom } from '../utils/keptPictures.js'

const DB_NAME = 'tracker-outbox-v2'
const STORE = 'ops'
const VERSION = 1

let _dbp = null
function db() {
  if (_dbp) return _dbp
  const p = new Promise((resolve, reject) => {
    if (typeof indexedDB === 'undefined') return reject(new Error('no indexedDB'))
    const req = indexedDB.open(DB_NAME, VERSION)
    req.onupgradeneeded = () => {
      const d = req.result
      if (!d.objectStoreNames.contains(STORE)) d.createObjectStore(STORE, { keyPath: 'key' })
    }
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(req.error)
  })
  _dbp = p
  // One that didn't open is asked for again by the next call.
  p.catch(() => {
    if (_dbp === p) _dbp = null
  })
  return p
}

async function withStore(mode, fn) {
  const opened = db()
  const d = await opened
  let tx
  try {
    tx = d.transaction(STORE, mode)
  } catch {
    // The browser closed the connection (Safari does, in the background):
    // over another, once.
    if (_dbp === opened) _dbp = null
    tx = (await db()).transaction(STORE, mode)
  }
  return new Promise((resolve, reject) => {
    const out = fn(tx.objectStore(STORE))
    tx.oncomplete = () => resolve(out && out.result !== undefined ? out.result : undefined)
    tx.onerror = () => reject(tx.error)
    tx.onabort = () => reject(tx.error)
  })
}

// What this page holds that the database wouldn't take: key -> { op, over }.
// `op` lies over whatever is stored under its key (null: the stored one was
// sent, and couldn't be deleted). `over` is the id of the stored op it was
// queued over, so one another tab stores there later is told apart from it;
// undefined when that couldn't be read.
const held = new Map()
const idOf = (op) => op?.id ?? op?.ts ?? null
const liesOver = (h, stored) => h.over === undefined || h.over === idOf(stored) || idOf(h.op) === idOf(stored)
// The queue as this page last read it, with what it wrote since: the answer
// when the database can't be read.
let lastRead = new Map()

async function hold(op, key = op.key) {
  const h = { op, over: held.get(key)?.over }
  const known = held.has(key)
  held.set(key, h)
  globalThis.window?.addEventListener?.('beforeunload', askFirst)
  if (known) return
  h.over = await withStore('readonly', (s) => s.get(key)).then(
    (stored) => idOf(stored),
    () => undefined,
  )
}

/** Is everything queued stored, so that it outlives this page? */
export function isStored() {
  return ![...held.values()].some((h) => h.op)
}

/** Is this op kept by this page alone? */
export const onlyHere = (op) => !!held.get(op.key)?.op && idOf(held.get(op.key).op) === idOf(op)

/** How many changes of `did` only this page has: they go with it. */
export function countUnstored(did) {
  return [...held.values()].filter((h) => h.op?.did === did).length
}

// What the person was told the page takes with it (letGo): not asked about again.
let told = new Set()
/** Is there a change only this page has, which nobody was told is lost with it? */
export function losesUntold() {
  return [...held.values()].some((h) => h.op && !told.has(h.op))
}
/** The person was told, and leaves: the page may go with what it holds. */
export function letGo() {
  told = new Set([...held.values()].map((h) => h.op))
}
// Closing or reloading the page: the browser's own question.
function askFirst(e) {
  if (!losesUntold()) return
  e.preventDefault()
  e.returnValue = ''
}

/** Stores what is held, if there is room now. → isStored() */
export async function store() {
  if (!held.size) return true
  const batch = [...held]
  try {
    await withStore('readwrite', (s) => {
      for (const [key, h] of batch) {
        const req = s.get(key)
        req.onsuccess = () => {
          if (req.result && !liesOver(h, req.result)) return
          if (h.op) s.put(h.op)
          else if (req.result) s.delete(key)
        }
      }
    })
    for (const [key, h] of batch) if (held.get(key) === h) held.delete(key)
  } catch {}
  return isStored()
}

// A record's identity for coalescing. `space` (an atproto Spaces URI) is part
// of it: the same collection/rkey can exist in the public repo AND in a
// permissioned repo, and those are different records that must not overwrite
// each other's queued op. Omitting `space` keeps the original key shape, so ops
// queued before Spaces landed still drain under the key they were stored with.
export function opKey(did, collection, rkey, space = null) {
  return space ? `${did}::${space}::${collection}::${rkey}` : `${did}::${collection}::${rkey}`
}

/** Queues one op. Never fails: what can't be stored is held (isStored). */
export function addOp(op) {
  return addOps([op])
}

// Bulk enqueue in ONE transaction — a tracker delete cascades an op per entry
// record, and per-op transactions would make that O(N) round-trips.
export async function addOps(ops) {
  if (!ops?.length) return
  for (const op of ops) lastRead.set(op.key, op)
  try {
    await withStore('readwrite', (s) => {
      for (const op of ops) s.put(op)
    })
  } catch (e) {
    // All of them or none: a row's entry and its part are never stored apart.
    await Promise.all(ops.map((op) => hold(op)))
    // A connection that was lost says nothing of the room left.
    if (e?.name !== 'InvalidStateError' && (await makeRoom())) await store()
    return
  }
  for (const op of ops) held.delete(op.key)
  await store()
}

// Delete the op under `key` only if it is still the one the caller drained.
// A drain writes a SNAPSHOT of the queue; if the record was edited again while
// that write was in flight, the newer op has replaced the old one under the
// same key, and a plain delete would throw the newer edit away (it would
// never sync, and the next load would revert it). Ops carry an `id`; ones
// queued before ids existed are matched on `ts`. Get and delete share one
// readwrite transaction, so no enqueue can land between them.
//
// One that was held goes from memory, and the older one it lay over from the
// database: sent later, that would undo this. A delete the database won't
// take is held too, so the pass goes on to the next.
export const deleteOpIf = (key, op) => deleteAllIf([[key, op]])

/** The same for each of `ops`, in one transaction: all of them leave, or none has. */
export const deleteOpsIf = (ops) => deleteAllIf(ops.map((op) => [op.key, op]))

async function deleteAllIf(pairs) {
  const going = []
  for (const [key, op] of pairs) {
    const same = (cur) => (op?.id != null || cur.id != null ? cur.id === op?.id : cur.ts === op?.ts)
    const h = held.get(key)
    if (h && !(h.op && same(h.op))) continue
    if (lastRead.has(key) && same(lastRead.get(key))) lastRead.delete(key)
    going.push({ key, op, h, same })
  }
  if (!going.length) return
  try {
    await withStore('readwrite', (s) => {
      for (const { key, h, same } of going) {
        const req = s.get(key)
        req.onsuccess = () => {
          const cur = req.result
          if (cur && (same(cur) || (h && liesOver(h, cur)))) s.delete(key)
        }
      }
    })
    for (const { key, h } of going) if (h && held.get(key) === h) held.delete(key)
  } catch {
    for (const { key, op, h } of going) {
      if (h && held.get(key) !== h) continue
      if (h?.over === null) held.delete(key) // nothing stored under it
      else if (h || !held.has(key)) held.set(key, { op: null, over: h ? h.over : idOf(op) })
    }
  }
}

// What is queued, by key, for every account: the stored ops with the held
// ones laid over them.
async function readAll() {
  let ops
  try {
    ops = new Map(((await withStore('readonly', (s) => s.getAll())) || []).map((op) => [op.key, op]))
    lastRead = new Map(ops)
  } catch {
    ops = new Map(lastRead)
  }
  for (const [key, h] of held) {
    if (ops.has(key) && !liesOver(h, ops.get(key))) continue
    if (h.op) ops.set(key, h.op)
    else ops.delete(key)
  }
  return ops
}

export async function getOps(did) {
  return [...(await readAll()).values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts)
}

// The single pending op for one record (did::collection::rkey), or undefined if
// none is queued. Used to let optimistic local state win over a stale PDS read
// for records that haven't flushed yet (e.g. the running-clock singleton).
export async function getOp(key) {
  const h = held.get(key)
  let stored
  try {
    stored = await withStore('readonly', (s) => s.get(key))
  } catch {
    stored = lastRead.get(key)
  }
  return h && (!stored || liesOver(h, stored)) ? h.op || undefined : stored
}

// Every key of one account: they begin with its DID (opKey).
const keysOf = (did) => IDBKeyRange.bound(`${did}::`, `${did}::\uffff`)

/**
 * How many ops of `did` are queued. Asked after every op a pass sends, so the
 * database counts its own keys: reading the queue for its length made a pass
 * of n ops read n squared over 2 of them. With something only this page holds,
 * or a database that can't be asked, the queue is read as getOps reads it.
 */
export async function countOps(did) {
  if (!held.size) {
    try {
      const n = await withStore('readonly', (s) => s.count(keysOf(did)))
      if (!held.size) return n
    } catch {}
  }
  return (await getOps(did)).length
}

/**
 * Every op of an account, gone for good (Delete account, and Forget in
 * Accounts): the stored ones in one transaction, and what this page holds of
 * them. Another account's stay. Rejects when the database won't have it:
 * then they are all still there. A browser with no database at all has only
 * what is held.
 */
export async function deleteAll(did) {
  if (typeof indexedDB !== 'undefined') {
    await withStore('readwrite', (s) => {
      const req = s.getAll()
      req.onsuccess = () => {
        for (const op of req.result || []) if (op?.did === did) s.delete(op.key)
      }
    })
  }
  const its = (key, op) => op?.did === did || key.startsWith(`${did}::`)
  for (const [key, h] of [...held]) if (its(key, h.op)) held.delete(key)
  for (const [key, op] of [...lastRead]) if (its(key, op)) lastRead.delete(key)
}

/** How many ops of `did` there are, asked of the database itself: rejects when it can't be read. */
export async function countStored(did) {
  const stored = typeof indexedDB === 'undefined' ? [] : (await withStore('readonly', (s) => s.getAll())) || []
  const keys = new Set(stored.filter((op) => op?.did === did).map((op) => op.key))
  for (const [key, h] of held) if (h.op?.did === did) keys.add(key)
  return keys.size
}

// Durable offline write queue (IndexedDB). Each op is a pending PDS write
// (put or delete of one record). The key is did::collection::rkey, so a newer
// op on the same record overwrites the older one — automatic coalescing with
// last-write-wins semantics (e.g. ten rapid milestone toggles → one op). Each
// op also carries a unique `id`, so the drain can tell the op it wrote from a
// newer one that replaced it mid-write (deleteOpIf).
//
// Substrate-recut cutover: the DB name is bumped to `-v2` so the fresh DB starts
// empty. The outbox is keyed only by `did`; a code deploy alone never drains it,
// so any op queued before the recut (e.g. collection:'…habit', trackerKind:'habit')
// would otherwise flush a putRecord to a now-retired NSID. A new DB abandons the
// old queue entirely — pre-cutover ops are stranded (harmless) rather than flushed.
//
// When IndexedDB can't be used at all (site data blocked, a private window
// that refuses it, a backing store that won't open), ops are kept in memory
// instead, under the same keys and rules: they still go out, but a reload
// loses whatever hasn't synced, so `isDurable()` is false while any are kept
// that way and the store says so. A failed open is tried again after a
// while, and a connection the browser closes is opened afresh on next use.

const DB_NAME = 'tracker-outbox-v2'
const STORE = 'ops'
const VERSION = 1
// How long a failed open is believed before the next call tries again.
const REOPEN_MS = 30 * 1000
// An open that hasn't answered by then counts as failed (WebKit has had
// opens that never answer, which would hold every drain and load behind it).
const OPEN_TIMEOUT_MS = 5 * 1000

let _dbp = null
let _failedAt = 0
// Ops kept in memory while IndexedDB wouldn't take them (key → op). A key
// here shadows whatever IndexedDB holds under it: it was written later.
const _mem = new Map()

function open() {
  return new Promise((resolve, reject) => {
    if (typeof indexedDB === 'undefined') return reject(new Error('no indexedDB'))
    let req
    try {
      req = indexedDB.open(DB_NAME, VERSION)
    } catch (e) {
      return reject(e)
    }
    let late = false
    const timer = setTimeout(() => {
      late = true
      reject(new Error('indexedDB open timed out'))
    }, OPEN_TIMEOUT_MS)
    req.onupgradeneeded = () => {
      const d = req.result
      if (!d.objectStoreNames.contains(STORE)) d.createObjectStore(STORE, { keyPath: 'key' })
    }
    req.onsuccess = () => {
      clearTimeout(timer)
      if (!late) return resolve(req.result)
      // It answered after all: let this one go, and open afresh on next use.
      try {
        req.result.close()
      } catch {}
      _failedAt = 0
    }
    req.onerror = () => {
      clearTimeout(timer)
      reject(req.error || new Error('indexedDB open failed'))
    }
    req.onblocked = () => {
      clearTimeout(timer)
      reject(new Error('indexedDB open blocked'))
    }
  })
}

function db() {
  if (_dbp) return _dbp
  if (_failedAt && Date.now() - _failedAt < REOPEN_MS) return Promise.reject(new Error('indexedDB unavailable'))
  const p = open().then(
    (d) => {
      _failedAt = 0
      // A connection the browser closes (WebKit drops them) or that a newer
      // version asks for is let go, and the next call opens a fresh one.
      d.onclose = () => {
        if (_dbp === p) _dbp = null
      }
      d.onversionchange = () => {
        try {
          d.close()
        } catch {}
        if (_dbp === p) _dbp = null
      }
      return d
    },
    (e) => {
      if (_dbp === p) _dbp = null
      _failedAt = Date.now()
      throw e
    },
  )
  _dbp = p
  return p
}

function withStore(mode, fn) {
  return db().then(
    (d) =>
      new Promise((resolve, reject) => {
        let tx
        try {
          tx = d.transaction(STORE, mode)
        } catch (e) {
          // A connection that went bad: open a fresh one next time.
          _dbp = null
          return reject(e)
        }
        const store = tx.objectStore(STORE)
        const out = fn(store)
        tx.oncomplete = () => resolve(out && out.result !== undefined ? out.result : undefined)
        tx.onerror = () => reject(tx.error)
        tx.onabort = () => reject(tx.error)
      }),
  )
}

// This account's ops by key: every key starts with its DID.
const rangeFor = (did) => (typeof IDBKeyRange !== 'undefined' && did ? IDBKeyRange.bound(`${did}::`, `${did}::￿`) : undefined)
const memOps = (did) => [..._mem.values()].filter((o) => o.did === did)

/** Is every queued op kept in IndexedDB (true), or are some only in memory? */
export function isDurable() {
  return _mem.size === 0
}

// A record's identity for coalescing. `space` (an atproto Spaces URI) is part
// of it: the same collection/rkey can exist in the public repo AND in a
// permissioned repo, and those are different records that must not overwrite
// each other's queued op. Omitting `space` keeps the original key shape, so ops
// queued before Spaces landed still drain under the key they were stored with.
export function opKey(did, collection, rkey, space = null) {
  return space ? `${did}::${space}::${collection}::${rkey}` : `${did}::${collection}::${rkey}`
}

export async function addOp(op) {
  return addOps([op])
}

// Bulk enqueue in ONE transaction — a tracker delete cascades an op per entry
// record, and per-op transactions would make that O(N) round-trips.
export async function addOps(ops) {
  if (!ops?.length) return
  try {
    await withStore('readwrite', (s) => {
      for (const op of ops) s.put(op)
    })
    for (const op of ops) _mem.delete(op.key)
  } catch {
    for (const op of ops) _mem.set(op.key, op)
  }
}

export async function deleteOp(key) {
  _mem.delete(key)
  try {
    await withStore('readwrite', (s) => s.delete(key))
  } catch {}
}

// Delete the op under `key` only if it is still the one the caller drained.
// A drain writes a SNAPSHOT of the queue; if the record was edited again while
// that write was in flight, the newer op has replaced the old one under the
// same key, and a plain deleteOp would throw the newer edit away (it would
// never sync, and the next load would revert it). Ops carry an `id`; ones
// queued before ids existed are matched on `ts`. Get and delete share one
// readwrite transaction, so no enqueue can land between them. An op kept in
// memory that was written also takes down an older one IndexedDB still holds
// under its key (from before IndexedDB stopped taking writes): it replaced it.
const sameOp = (cur, op) => (op?.id != null || cur.id != null ? cur.id === op?.id : cur.ts === op?.ts)
export async function deleteOpIf(key, op) {
  const inMem = _mem.get(key)
  const wasMem = !!inMem && sameOp(inMem, op)
  if (wasMem) _mem.delete(key)
  try {
    await withStore('readwrite', (s) => {
      const req = s.get(key)
      req.onsuccess = () => {
        const cur = req.result
        if (!cur) return
        if (sameOp(cur, op) || (wasMem && (cur.ts || 0) < (op?.ts || 0))) s.delete(key)
      }
    })
  } catch {}
}

/**
 * Drop every queued op of `did` into one space (`op.space === space`),
 * queued at or before `before` (ms; every one by default): what is left of
 * your writes there once your records in it were cleared (trackerStore
 * #forgetSpaceRecords, after spaceStore#deleteMyData), so no drain puts one
 * back. One readwrite transaction; ops kept in memory go too. Resolves how
 * many were dropped.
 */
export async function discardSpace(did, space, { before = Infinity } = {}) {
  if (!did || !space) return 0
  const hit = (o) => !!o && o.did === did && o.space === space && (Number(o.ts) || 0) <= before
  const gone = new Set()
  for (const [key, o] of _mem) {
    if (!hit(o)) continue
    _mem.delete(key)
    gone.add(key)
  }
  try {
    await withStore('readwrite', (s) => {
      const req = s.getAll(rangeFor(did))
      req.onsuccess = () => {
        for (const o of req.result || []) {
          if (!hit(o)) continue
          s.delete(o.key)
          gone.add(o.key)
        }
      }
    })
  } catch {}
  return gone.size
}

export async function getOps(did) {
  let stored = null
  try {
    stored = (await withStore('readonly', (s) => s.getAll(rangeFor(did)))) || []
  } catch {}
  // IndexedDB answers again: what was kept in memory meanwhile moves in
  // (it is newer than anything there under the same key).
  if (stored && _mem.size) {
    try {
      const moved = []
      await withStore('readwrite', (s) => {
        for (const op of _mem.values()) {
          s.put(op)
          moved.push(op)
        }
      })
      for (const op of moved) {
        if (_mem.get(op.key) === op) _mem.delete(op.key)
        const i = stored.findIndex((o) => o.key === op.key)
        if (op.did === did) {
          if (i >= 0) stored[i] = op
          else stored.push(op)
        }
      }
    } catch {}
  }
  const byKey = new Map((stored || []).filter((o) => o.did === did).map((o) => [o.key, o]))
  for (const o of memOps(did)) byKey.set(o.key, o)
  const list = [...byKey.values()].sort((a, b) => a.ts - b.ts)
  // `complete`: IndexedDB was read, so an op missing from the list isn't
  // queued (another tab's drain may have written it). Without it the list
  // is only what memory holds.
  if (stored) Object.defineProperty(list, 'complete', { value: true })
  return list
}

// The single pending op for one record (did::collection::rkey), or undefined if
// none is queued. Used to let optimistic local state win over a stale PDS read
// for records that haven't flushed yet (e.g. the running-clock singleton), and
// by the drain to see that an op is still the one it read.
export async function getOp(key) {
  if (_mem.has(key)) return _mem.get(key)
  try {
    return await withStore('readonly', (s) => s.get(key))
  } catch {
    return undefined
  }
}

// How many ops are queued for `did`: a count over its keys, not a read of
// every op (the drain asks after each write).
export async function countOps(did) {
  const range = rangeFor(did)
  if (!range || memOps(did).length) return (await getOps(did)).length
  try {
    return (await withStore('readonly', (s) => s.count(range))) || 0
  } catch {
    return memOps(did).length
  }
}

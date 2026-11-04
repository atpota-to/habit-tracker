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
// Substrate-recut cutover: the DB name is bumped to `-v2` so the fresh DB starts
// empty. The outbox is keyed only by `did`; a code deploy alone never drains it,
// so any op queued before the recut (e.g. collection:'…habit', trackerKind:'habit')
// would otherwise flush a putRecord to a now-retired NSID. A new DB abandons the
// old queue entirely — pre-cutover ops are stranded (harmless) rather than flushed.

const DB_NAME = 'tracker-outbox-v2'
const STORE = 'ops'
const VERSION = 1

let _dbp = null
function db() {
  if (_dbp) return _dbp
  _dbp = new Promise((resolve, reject) => {
    if (typeof indexedDB === 'undefined') return reject(new Error('no indexedDB'))
    const req = indexedDB.open(DB_NAME, VERSION)
    req.onupgradeneeded = () => {
      const d = req.result
      if (!d.objectStoreNames.contains(STORE)) d.createObjectStore(STORE, { keyPath: 'key' })
    }
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(req.error)
  })
  return _dbp
}

function withStore(mode, fn) {
  return db().then(
    (d) =>
      new Promise((resolve, reject) => {
        const tx = d.transaction(STORE, mode)
        const store = tx.objectStore(STORE)
        const out = fn(store)
        tx.oncomplete = () => resolve(out && out.result !== undefined ? out.result : undefined)
        tx.onerror = () => reject(tx.error)
        tx.onabort = () => reject(tx.error)
      }),
  )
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
  await withStore('readwrite', (s) => s.put(op))
}

// Bulk enqueue in ONE transaction — a tracker delete cascades an op per entry
// record, and per-op transactions would make that O(N) round-trips.
export async function addOps(ops) {
  if (!ops?.length) return
  await withStore('readwrite', (s) => {
    for (const op of ops) s.put(op)
  })
}

export async function deleteOp(key) {
  await withStore('readwrite', (s) => s.delete(key))
}

// Delete the op under `key` only if it is still the one the caller drained.
// A drain writes a SNAPSHOT of the queue; if the record was edited again while
// that write was in flight, the newer op has replaced the old one under the
// same key, and a plain deleteOp would throw the newer edit away (it would
// never sync, and the next load would revert it). Ops carry an `id`; ones
// queued before ids existed are matched on `ts`. Get and delete share one
// readwrite transaction, so no enqueue can land between them.
export async function deleteOpIf(key, op) {
  await withStore('readwrite', (s) => {
    const req = s.get(key)
    req.onsuccess = () => {
      const cur = req.result
      if (!cur) return
      const same = op?.id != null || cur.id != null ? cur.id === op?.id : cur.ts === op?.ts
      if (same) s.delete(key)
    }
  })
}

export async function getOps(did) {
  const all = await withStore('readonly', (s) => s.getAll())
  return (all || []).filter((o) => o.did === did).sort((a, b) => a.ts - b.ts)
}

// The single pending op for one record (did::collection::rkey), or undefined if
// none is queued. Used to let optimistic local state win over a stale PDS read
// for records that haven't flushed yet (e.g. the running-clock singleton).
export async function getOp(key) {
  return withStore('readonly', (s) => s.get(key))
}

export async function countOps(did) {
  return (await getOps(did)).length
}

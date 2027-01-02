// Your books, films and coffee as Bookhive, Popfeed and Arabica keep them (D-31, P10; D-82): their
// records, read whole from your repo, for the shelf, the diary and their
// sheets. Network only, never persisted (the records are the other app's,
// and change there): a page reads them when it opens, and keeps them for the
// session. Keyed by the account, so a switch reads its own.
//
//   useLibrary(id)            { status, records, capped, error, loadedAt, refreshing } for 'books', 'films' or 'coffee'
//   useBooksUnderWay(tracker) the books being read, for a Books tracker's head (P10.4)
//   loadLibrary(id, opts)     read it (again with { force: true }); counts every tracker of it after
//   saveLibrary(id, ops)      run a plan (utils/library.js), show what it wrote and count,
//                             then read again behind it
//
// A failed read is never read as none (architecture rule 9): `status` is
// 'error' (or 'offline') with no records, and the page says so with Try again.
import { useEffect, useMemo, useSyncExternalStore } from 'react'
import { BOOKHIVE_BOOK, LIBRARIES, booksUnderWay, libraryOf, withWritten } from '../utils/library.js'
import { listCollections, runOps } from '../services/libraryService.js'
import { useOnline } from './syncStore.js'
import { getTrackerState, networkAccount, syncLibraryCount } from './trackerStore.js'
import { mayWrite } from './deletionStore.js'
import { isReadOnly } from '../utils/limits.js'

const listeners = new Set()
let state = {}
const inflight = new Map() // key → { run }, the newest read for it

function emit() {
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
function setEntry(key, patch) {
  state = { ...state, [key]: { ...(state[key] || EMPTY), ...patch } }
  emit()
}

const EMPTY = Object.freeze({ status: 'idle', records: null, capped: false, error: null, loadedAt: null })
const isOnline = () => typeof navigator === 'undefined' || navigator.onLine !== false
const keyFor = (did, id) => `${did}::${id}`

/** The library's state for the account signed in (EMPTY signed out). */
function entryFor(id) {
  const acct = networkAccount()
  if (!acct) return EMPTY
  return state[keyFor(acct.did, id)] || EMPTY
}

// Count every tracker of this library (not read only, never in a space) from
// the records just read (`began`: when that read did), or from those held with
// what a save wrote laid over them (`was`: as they were before it).
function countAll(id, records, capped, { was = null, began } = {}) {
  const lib = LIBRARIES[id]
  const counted = records?.[lib.collection]
  if (!counted) return
  const trackers = getTrackerState().trackers || []
  for (const t of trackers) {
    if (t.space || isReadOnly(t) || libraryOf(t) !== id) continue
    syncLibraryCount(t, counted, { capped, was: was && (was[lib.collection] || []), began })
  }
}

/**
 * Read a library's records (every collection it uses). Shared while one is
 * running; `force` reads again even when it has been read this session, and
 * never joins one already running (a save's own read must start after its
 * writes). Only the newest read for the account signed in keeps what it
 * read: one overtaken, or begun before a reset, answers with what is held.
 */
export function loadLibrary(id, { force = false } = {}) {
  const lib = LIBRARIES[id]
  const acct = networkAccount()
  if (!lib || !acct) return Promise.resolve(null)
  const key = keyFor(acct.did, id)
  const cur = state[key]
  if (!force && cur?.status === 'ready') return Promise.resolve(cur)
  if (!force && inflight.has(key)) return inflight.get(key).run
  if (!isOnline()) {
    setEntry(key, { status: cur?.records ? 'ready' : 'offline' })
    return Promise.resolve(state[key])
  }
  setEntry(key, { status: cur?.records ? 'ready' : 'loading', refreshing: true, error: null })
  const read = {}
  const began = Date.now()
  const current = () => inflight.get(key) === read && networkAccount()?.did === acct.did
  const overtaken = () => {
    const newest = inflight.get(key)
    return (newest !== read && newest?.run) || state[key] || null
  }
  read.run = listCollections(acct.agent, acct.did, lib.collections)
    .then((byCollection) => {
      if (!current()) return overtaken()
      const records = {}
      let capped = false
      for (const c of lib.collections) {
        records[c] = byCollection[c]?.records || []
        capped = capped || !!byCollection[c]?.capped
      }
      setEntry(key, { status: 'ready', records, capped, error: null, loadedAt: Date.now(), refreshing: false })
      countAll(id, records, capped, { began })
      return state[key]
    })
    .catch((error) => {
      if (!current()) return overtaken()
      // What was read before stays (a refresh that failed); none read is an error, never none.
      setEntry(key, { status: cur?.records ? 'ready' : isOnline() ? 'error' : 'offline', error, refreshing: false })
      return state[key]
    })
    .finally(() => {
      if (inflight.get(key) === read) inflight.delete(key)
    })
  inflight.set(key, read)
  return read.run
}

/**
 * Run a sheet's plan (utils/library.js's ops) and resolve runOps' answer once
 * the shelf and the count hold what was written. That is read off the host's
 * own answers, so a save never waits for the whole library to be read again,
 * and a saved book never leaves the shelf because that read failed (it would
 * be found nowhere, and added a second time). The library is still read again
 * behind it: the other app may have written meanwhile. Waited for only where
 * the answers don't say what the host holds now: a plan that failed part way
 * (an edit that landed shows at once all the same), a write answered with no
 * cid, or no records held to lay it over.
 */
export async function saveLibrary(id, ops) {
  const acct = networkAccount()
  if (!acct) return { ok: false, error: Object.assign(new Error('Signed out'), { code: 'OAUTH_SESSION_MISSING' }) }
  if (!ops.length) return { ok: true, written: [] }
  const res = await runOps(acct.agent, acct.did, ops)
  // Another account's by now, or nobody's: what was written shows when its own is back.
  if (networkAccount()?.did !== acct.did || !mayWrite(acct.did)) return res
  const key = keyFor(acct.did, id)
  const held = state[key]?.records
  const landed = (res.written || []).filter((w) => w.op.op === 'delete' || w.cid)
  // A read begun before the writes may not know them: it can't land over this.
  const show = () => {
    inflight.delete(key)
    const records = withWritten(held, landed)
    setEntry(key, { records, refreshing: false })
    countAll(id, records, state[key].capped, { was: held })
  }
  if (!held || !res.ok || landed.length < ops.length) {
    if (held && !res.ok && landed.length) show()
    await loadLibrary(id, { force: true })
    return res
  }
  show()
  loadLibrary(id, { force: true })
  return res
}

/** A library's records, read when first asked for, and again on reconnect while they haven't been. */
export function useLibrary(id, { load = true } = {}) {
  const entry = useSyncExternalStore(subscribe, () => entryFor(id), () => EMPTY)
  const online = useOnline()
  useEffect(() => {
    if (load && id) loadLibrary(id)
  }, [id, load, online])
  return entry
}

/**
 * The books being read, for the head of a Books tracker (P10.4;
 * utils/library.js#booksUnderWay, handed to heroModel as `ctx.underWay`):
 * null for any other tracker, while the shelf isn't read, and when nothing
 * is being read. The shelf is your own, so only your own tracker's page asks.
 * `load: false` reads nothing: it answers only from a shelf already read
 * this session (the inspector, which draws no shelf).
 */
export function useBooksUnderWay(tracker, { load = true } = {}) {
  const books = libraryOf(tracker) === 'books'
  const entry = useLibrary(books ? 'books' : null, { load })
  const records = books && entry.status === 'ready' ? entry.records?.[BOOKHIVE_BOOK] : null
  return useMemo(() => (records ? booksUnderWay(records) : null), [records])
}

/** Forget every library read (the store's sign-out, and the harness). */
export function resetLibraries() {
  state = {}
  inflight.clear()
  emit()
}

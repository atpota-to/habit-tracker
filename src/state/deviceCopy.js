// The copy of an account this device keeps: what the app paints at launch, and
// all it has offline. trackerStore.js says what is in it (`fields`) and lays
// what is still queued over it; this keeps it, in IndexedDB, in rows:
//
//   <did>|          the head: that the copy is whole, the order of its
//                   trackers' lists, and a stamp of the save that wrote it
//   <did>|e|<uri>   one tracker's entries
//   <did>|s|<name>  the other slices (ROWS)
//
// each `{ key, text }`, the text JSON. A save writes the rows whose slice is
// another object than the one last stored, and no other, in one transaction,
// so what is stored is always one moment of the store's. It used to be one
// localStorage value, written whole at every change: three years of logs took
// longer to write than a tap has, and past about 5 MB nothing was written at
// all, so the next launch painted an old copy and a tap built on it.
//
// What it promises (the drain asks, `copyHolds`): an op leaves the outbox only
// once the copy holds what that op did, so the copy with the queue laid over
// it is what the person last saw, whenever the page was closed. A copy that
// can't be brought up to date by then is given up rather than left behind: the
// next launch reads the account from its host, as on a new device.
//
// The old value (oldKey) still has three uses:
//   - with JSON in it, it is the copy, whatever the rows hold: a build from
//     before the rows wrote it, or this one where the database wouldn't take a
//     save. The first save that is stored replaces it, read back first.
//   - empty, it says the rows are no copy: the account was signed out of, or
//     the copy given up. They go as soon as they can, if not now then at the
//     next launch (sweepCopies).
//   - where there is no IndexedDB, the copy is still kept in it.
//
// It holds private records (a form row's private part, the personal space), in
// clear as before, on the owner's device only: nothing here is ever logged.
import { mayWrite } from './deletionStore.js'
import { getOps } from './outbox.js'
import { makeRoom } from '../utils/keptPictures.js'

// After a build from before the rows has been put back, the next one takes
// another name and deletes this: what is in it was neither kept up nor cleared
// meanwhile (data-map §2.1, "The snapshot").
const DB_NAME = 'tracker-snapshot-v1'
const STORE = 'rows'
const VERSION = 1
const OLD_PREFIX = 'tracker-cache-v2-'
const oldKey = (did) => `tracker-cache-v2-${did}`

// Which slices share a row: those read together (`known` says which of the
// singletons beside it came from the host). One that isn't named here goes in `self`.
const ROWS = {
  trackers: ['trackers'],
  areas: ['folders', 'folderParts'],
  parts: ['entryParts'],
  groups: ['challenges', 'participations'],
  people: ['follows', 'likes', 'blocks'],
  boards: ['dashboards', 'widgets'],
  checkins: ['checkinRecords'],
}
const ROW_OF = new Map(Object.entries(ROWS).flatMap(([name, slices]) => slices.map((s) => [s, name])))

const SAVE_AFTER_MS = 60 // once the screen has answered the tap
const SAVE_EVERY_MS = 150
const ANSWER_MS = 5 * 1000 // the database has this long to answer, or it isn't there
const OPEN_MS = 3 * 1000 // and this long for a launch's reads, before the account is read from its host
const OFFLINE_OPEN_MS = 15 * 1000 // where it can't be: there is nothing else to show
const GOING_MS = 1000 // how long a page on its way out waits for rows to go
const AGAIN_MS = 60 * 1000 // how long one that failed is left alone
const BREATH_MS = 8 // at most this long at a stretch, off a launch and a load

/** Is the copy kept in rows here? Else in localStorage, whole, as it always was. */
export const inRows = () => typeof indexedDB !== 'undefined' && !!indexedDB

// A page that was frozen comes back to a timer long past: counted in parts, the
// answer that waited with it is heard first.
function answered(p, ms) {
  let timer
  const late = new Promise((_, reject) => {
    let parts = 5
    const on = () => {
      if (!parts--) return reject(Object.assign(new Error('The database didn’t answer'), { code: 'TIMEOUT' }))
      timer = setTimeout(on, ms / 5)
    }
    on()
  })
  return Promise.race([p, late]).finally(() => clearTimeout(timer))
}
// Long work lets the screen go first every few ms. Not out of sight, where a
// timer may take a second or a minute, nor while the page is going.
let hurry = false
const isHidden = () => typeof document !== 'undefined' && document.visibilityState === 'hidden'
function breaths() {
  let since = Date.now()
  return async () => {
    if (hurry || isHidden() || Date.now() - since < BREATH_MS) return
    await new Promise((r) => setTimeout(r, 0))
    since = Date.now()
  }
}

// ---- the old value ----

/** What the old value holds: the whole copy, or null for none, an empty one or one that doesn't read. */
export function readOld(did) {
  try {
    const s = localStorage.getItem(oldKey(did))
    return s ? JSON.parse(s) : null
  } catch {
    return null
  }
}
function writeOld(did, text) {
  try {
    localStorage.setItem(oldKey(did), text)
    return true
  } catch {
    return false
  }
}
function oldText(did) {
  try {
    return localStorage.getItem(oldKey(did))
  } catch {
    return null
  }
}
function dropOld(did) {
  try {
    localStorage.removeItem(oldKey(did))
  } catch {}
}

// ---- the database ----

let _dbp = null
function db() {
  if (_dbp) return _dbp
  const p = new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, VERSION)
    req.onupgradeneeded = () => {
      if (!req.result.objectStoreNames.contains(STORE)) req.result.createObjectStore(STORE, { keyPath: 'key' })
    }
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(req.error)
  })
  _dbp = p
  p.catch(() => {
    if (_dbp === p) _dbp = null
  })
  return p
}
// One transaction: `fn(store, tx)` queues its requests, and the one it returns
// has the answer. `may()` is asked with the transaction as good as open. After
// one that failed or never answered, the next opens the database anew.
const withRows = (mode, fn, ms, may) =>
  answered(transact(mode, fn, may), ms).catch((e) => {
    _dbp?.then((d) => d.close()).catch(() => {})
    _dbp = null
    throw e
  })
async function transact(mode, fn, may = () => true) {
  const opened = db()
  const d = await opened
  if (!may()) return undefined
  let tx
  try {
    tx = d.transaction(STORE, mode)
  } catch {
    // The browser closed the connection (Safari does, in the background).
    if (_dbp === opened) _dbp = null
    const again = await db()
    if (!may()) return undefined
    tx = again.transaction(STORE, mode)
  }
  return new Promise((resolve, reject) => {
    const out = fn(tx.objectStore(STORE), tx)
    tx.oncomplete = () => resolve(out?.result)
    tx.onerror = () => reject(tx.error)
    tx.onabort = () => reject(tx.error || new Error('aborted'))
  })
}
const headOf = (did) => `${did}|`
const entriesKey = (did, uri) => `${did}|e|${uri}`
const newStamp = () => `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`
const allOf = (did) => IDBKeyRange.bound(headOf(did), `${did}|\uffff`)

// ---- what each row is made of ----

// key -> { made: the slices in it, value: () => what is stored }
function rowsOf(did, fields) {
  const out = new Map()
  const entries = fields.entriesByTracker || {}
  const uris = Object.keys(entries)
  for (const uri of uris) out.set(entriesKey(did, uri), { made: [entries[uri]], value: () => entries[uri] })
  const named = {}
  for (const [name, value] of Object.entries(fields)) if (name !== 'entriesByTracker') (named[ROW_OF.get(name) || 'self'] ||= {})[name] = value
  for (const [name, slices] of Object.entries(named)) {
    // `self` is small, and what is in it isn't always another object when it
    // changes: told apart by its text.
    const made = name === 'self' ? [JSON.stringify(slices)] : Object.values(slices)
    out.set(`${did}|s|${name}`, { made, value: () => slices })
  }
  out.set(headOf(did), { made: [JSON.stringify(uris)], value: () => ({ v: 1, at: newStamp(), order: uris }) })
  return out
}
const sameMade = (a, b) => !!a && a.length === b.length && a.every((v, i) => v === b[i])

// ---- saving ----

// did -> key -> `made`, as this page last stored or read it. None for an
// account: its next save writes every row, over whatever is there.
const stored = new Map()
const heads = new Map() // did -> the head's text as this page last stored or read it
const shared = new Set() // dids another tab has saved rows of since this one last wrote or read them all
const unsaved = new Map() // did -> { fields, n, loaded }: its last save, not yet begun
const asked = new Map() // did -> how many saves it was given (`n` of the last)
const over = new Map() // did -> the last of them that is done with, stored or not (`behind`)
const left = new Map() // did -> how often it was left here (forgetCopy): a save from before drops out
const behind = new Set() // dids whose last save went nowhere: what is stored is older
const unread = new Set() // dids whose copy couldn't be read at launch, with nothing stored over it since: it may be older
let downUntil = 0 // the database failed: until then saves go to the old value
let stuckUntil = 0 // nor would it let the rows go: until then it isn't asked to (copyHolds)
let timer = null
let lastSave = 0
let saving = null

/**
 * Save `fields` of `did`, in a moment. Called after every change; each call
 * replaces the last. `loaded`, when a load has just brought them, is the copy's
 * stamp as it began (copyStamp). What another tab saved before that is older
 * than they are, and may be in a row this page has stored already and wouldn't
 * write again, so all of them are written, unless another has saved since.
 */
export function saveCopy(did, fields, { loaded } = {}) {
  if (!inRows()) return void writeOld(did, JSON.stringify(fields))
  const n = (asked.get(did) || 0) + 1
  asked.set(did, n)
  unsaved.set(did, { fields, n, loaded: loaded ?? unsaved.get(did)?.loaded })
  saveSoon()
}
function saveSoon() {
  if (timer || saving) return
  timer = setTimeout(saveNow, Math.max(SAVE_AFTER_MS, SAVE_EVERY_MS - (Date.now() - lastSave)))
}

/** What `saveCopy` is told a load began with. Never throws. */
export async function copyStamp(did) {
  if (!inRows() || !stored.has(did)) return undefined
  const head = await headText(did).catch(() => undefined)
  if (head && head !== heads.get(did)) shared.add(did)
  return head
}

/** Begin the next save now. Resolves when it, or the one under way, is done with. */
export function saveNow() {
  if (timer) clearTimeout(timer)
  timer = null
  if (!saving && unsaved.size) {
    const [did, { fields, n, loaded }] = unsaved.entries().next().value
    unsaved.delete(did)
    saving = save(did, fields, loaded).finally(() => {
      over.set(did, Math.max(over.get(did) || 0, n))
      lastSave = Date.now()
      saving = null
      if (unsaved.size) saveSoon()
    })
  }
  return saving || Promise.resolve()
}
/** The page is going: everything that waits is written without stopping. */
export async function saveOnLeaving() {
  hurry = true
  while (saving || unsaved.size) await saveNow()
  hurry = false
}

async function save(did, fields, loaded) {
  const before = left.get(did)
  const mine = () => left.get(did) === before
  let given = false // up: what the database still does of this save counts for nothing
  const may = () => !given && mine() && mayWrite(did)
  const notHeld = () => void (mine() && behind.add(did))
  if (!may()) return notHeld()
  let again = true
  while (Date.now() >= downUntil) {
    try {
      const at = loaded && (await loaded)
      const done = await writeRows(did, fields, may, shared.has(did) && at)
      if (done === 'stored') return void (behind.delete(did), unread.delete(did))
      if (done === 'left') return notHeld()
      stored.delete(did) // the rows went from under it: all of them again
    } catch (e) {
      stored.delete(did)
      // One the browser dropped (Safari does, as it puts a page to sleep) is
      // made again at once, over a new connection; so is one there was no room
      // for, where the kept pictures could make some.
      if (again && e?.code !== 'TIMEOUT' && (e?.name !== 'QuotaExceededError' || (await makeRoom()))) {
        again = false
        continue
      }
      // No room, or a database that won't open or answer. Left alone for a
      // while, so that what changes meanwhile isn't worked out for nothing.
      given = true
      downUntil = Date.now() + AGAIN_MS
    }
  }
  if (!mine() || !mayWrite(did)) return notHeld()
  // Too long for the old value too: not tried again until the database is.
  if (behind.has(did)) return
  if (writeOld(did, JSON.stringify(fields))) unread.delete(did)
  else behind.add(did)
}

// → 'stored'; 'gone': no head, so no copy to change a part of; 'left': not
// this page's to write any more. `all`: every row is written, if the copy still
// has this stamp as they are (one another tab saved meanwhile may be newer).
async function writeRows(did, fields, may, all) {
  const rows = rowsOf(did, fields)
  const before = stored.get(did)
  const head = headOf(did)
  const puts = []
  const rest = [] // the rows that are as this page last stored them
  const breathe = breaths()
  for (const [key, row] of rows) {
    const same = sameMade(before?.get(key), row.made)
    if (key === head || (same && !all)) continue
    ;(same ? rest : puts).push({ key, text: JSON.stringify(row.value()) })
    await breathe()
  }
  const gone = before ? [...before.keys()].filter((key) => !rows.has(key)) : []
  if (all || puts.length || gone.length || !sameMade(before?.get(head), rows.get(head).made)) {
    puts.push({ key: head, text: JSON.stringify(rows.get(head).value()) }) // with every save: its stamp
    let whole = true
    let every = !before
    const done = await withRows(
      'readwrite',
      (s, tx) => {
        const write = () => {
          if (every) s.delete(allOf(did))
          else gone.forEach((key) => s.delete(key))
          for (const row of every ? [...rest, ...puts] : puts) s.put(row)
          tx.commit?.()
        }
        if (!before) {
          write()
          return { result: true }
        }
        const held = s.get(head)
        held.onsuccess = () => {
          whole = !!held.result
          if (held.result?.text !== heads.get(did)) shared.add(did)
          every = !!all && held.result?.text === all
          if (whole) write()
        }
        return { result: true }
      },
      ANSWER_MS,
      may,
    )
    if (!done) return 'left'
    if (!whole) return 'gone'
    heads.set(did, puts.at(-1).text)
    if (every) shared.delete(did)
  }
  if (!may()) return 'left'
  stored.set(did, new Map([...rows].map(([key, row]) => [key, row.made])))
  const old = oldText(did)
  if (old && !(await readsBack(did, puts))) throw new Error('The copy didn’t read back')
  if (old != null && may()) dropOld(did)
  return 'stored'
}
async function readsBack(did, puts) {
  const rows = new Map((await withRows('readonly', (s) => s.getAll(allOf(did)), ANSWER_MS)).map((r) => [r.key, r.text]))
  return rows.has(headOf(did)) && puts.every((r) => rows.get(r.key) === r.text)
}

/**
 * Does the copy of `did` hold everything saved so far? Brings it up to date
 * first. True once it does, or there is no copy left to be behind: one that
 * can't be stored anywhere is given up, and so is one this launch couldn't
 * read, when what an earlier page queued is sent before the first save. False
 * where it can't be given up either, and while the account isn't this page's to
 * write (it is being deleted): what waits for it stays as it is.
 */
export async function copyHolds(did) {
  if (!inRows()) return true
  const n = asked.get(did) || 0
  while ((over.get(did) || 0) < n && (saving || unsaved.has(did))) await saveNow()
  if (!behind.has(did) && !unread.has(did)) return true
  if (!mayWrite(did)) return false
  if (oldText(did) === '' || writeOld(did, '')) return true
  // No room even to say so: the copy itself goes. A database that won't have
  // that either may take ANSWER_MS to say so, and a pass asks after each op.
  if (Date.now() < stuckUntil) return false
  dropOld(did)
  const gone = await emptyRows(did)
  if (!gone) stuckUntil = Date.now() + AGAIN_MS
  return gone
}

// ---- reading ----

let warmed = null // { did, read }: a launch's read, begun before the account is known to be signed in

/** Begin reading the copy of `did` beside the session check; openCopy takes it up. Null lets go of one begun. */
export function warmCopy(did) {
  if (!did) warmed = null
  else if (inRows() && mayWrite(did) && warmed?.did !== did) warmed = { did, read: readCopy(did) }
}

/** What the copy warmCopy is reading for `did` holds (openCopy's `fields`), for a look before the store takes it up; null when none is being read. */
export const copyAhead = async (did) => (warmed?.did === did ? (await warmed.read).fields : null)

/**
 * The copy of `did` and what is queued over it:
 * `{ fields, ops: [{ op, queued }] }`, `fields` null when there is none, or
 * none that could be read in time. Never throws.
 *
 * Another tab may be logging meanwhile, and the copy may have been read a
 * while ago (warmCopy). An op leaves the queue once a copy holds it, so the
 * queue is read again, and then the copy's stamp: where that has moved, both
 * are read again, and every op is in one of them or the other. One that was
 * there at first and has left since is laid over the copy too.
 */
export async function openCopy(did) {
  let read = warmed?.did === did ? warmed.read : readCopy(did)
  warmed = null
  for (let again = 2; ; again--) {
    const { fields, ops, stamp } = await read
    const now = ops && (await answered(getOps(did), openMs()).catch(() => ops))
    const same = stamp === undefined || stamp === (await stampOf(did).catch(() => stamp))
    if (!same && again) {
      read = readCopy(did)
      continue
    }
    if (stamp === undefined) unread.add(did)
    const isOne = !!fields && oldText(did) !== ''
    if (!isOne) stored.delete(did)
    const keys = new Set(now?.map((op) => op.key))
    const left = (ops || []).filter((op) => !keys.has(op.key))
    return { fields: isOne ? fields : null, ops: [...left.map((op) => ({ op, queued: false })), ...(now || []).map((op) => ({ op, queued: true }))] }
  }
}
const openMs = () => (typeof navigator !== 'undefined' && navigator.onLine === false ? OFFLINE_OPEN_MS : OPEN_MS)
// Another whenever the copy is: the old value, or the head's text. Null for no copy.
const headText = async (did, ms = ANSWER_MS) => (await withRows('readonly', (s) => s.get(headOf(did)), ms))?.text ?? null
const stampOf = async (did) => oldText(did) ?? (await headText(did, openMs()))
// `stamp` undefined: it couldn't be read.
async function readCopy(did) {
  const ms = openMs()
  const end = Date.now() + ms
  const ops = await answered(getOps(did), ms).catch(() => null)
  const old = oldText(did)
  if (old != null) return { fields: readOld(did), ops, stamp: old }
  // Never the rows without the queue: a tap would build on one without the other.
  if (!ops) return { fields: null, ops }
  try {
    const rows = await withRows('readonly', (s) => s.getAll(allOf(did)), Math.max(end - Date.now(), ms / 3))
    return { fields: await fieldsOf(did, rows), ops, stamp: rows.find((r) => r.key === headOf(did))?.text ?? null }
  } catch {
    downUntil = Date.now() + AGAIN_MS
    return { fields: null, ops }
  }
}
async function fieldsOf(did, rows) {
  const at = new Map(rows.map((r) => [r.key, r.text]))
  if (!at.has(headOf(did))) return null
  try {
    const { order } = JSON.parse(at.get(headOf(did)))
    const prefix = entriesKey(did, '')
    const entries = {}
    const fields = {}
    const breathe = breaths()
    const keys = new Set([...order.map((uri) => entriesKey(did, uri)), ...at.keys()])
    for (const key of keys) {
      if (key === headOf(did) || !at.has(key)) continue
      const value = JSON.parse(at.get(key))
      if (key.startsWith(prefix)) entries[key.slice(prefix.length)] = value
      else Object.assign(fields, value)
      await breathe()
    }
    fields.entriesByTracker = entries
    stored.set(did, new Map([...rowsOf(did, fields)].map(([key, row]) => [key, row.made])))
    heads.set(did, at.get(headOf(did)))
    shared.delete(did)
    return fields
  } catch {
    return null // one that doesn't read is no copy
  }
}

// ---- leaving ----

const going = new Set() // rows on their way out

/**
 * Leave nothing of `did` in the copy. At once it is no longer one (the old
 * value, emptied), and no save from before can bring it back; the rows go a
 * moment later. Resolves true once they have.
 */
export function forgetCopy(did) {
  if (!did) return Promise.resolve(true)
  left.set(did, (left.get(did) || 0) + 1)
  unsaved.delete(did)
  over.set(did, asked.get(did) || 0)
  stored.delete(did)
  behind.delete(did)
  unread.delete(did)
  if (warmed?.did === did) warmed = null
  if (!inRows()) {
    dropOld(did)
    return Promise.resolve(true)
  }
  if (!writeOld(did, '')) dropOld(did)
  return emptyRows(did)
}
/** Every row of `did` gone, and looked for after: false when one may be left, which then is no copy. */
export function emptyRows(did) {
  if (!inRows()) return Promise.resolve(true)
  const p = (async () => {
    let n = null
    try {
      n = await withRows(
        'readwrite',
        (s) => {
          s.delete(allOf(did))
          return s.count(allOf(did))
        },
        ANSWER_MS,
      )
    } catch {}
    if (n !== 0) {
      if (oldText(did) == null) writeOld(did, '')
      return false
    }
    stored.delete(did)
    if (oldText(did) === '') dropOld(did)
    return true
  })()
  going.add(p)
  p.finally(() => going.delete(p))
  return p
}
/** Wait a little for the rows on their way out, before the page goes. */
export const copiesGone = () => answered(Promise.all([...going]), GOING_MS).catch(() => {})

/** At launch: the rows of accounts left here by a page that closed before they had gone. */
export function sweepCopies() {
  if (!inRows()) return
  const dids = []
  try {
    for (let i = 0; i < localStorage.length; i++) {
      const k = localStorage.key(i)
      if (k?.startsWith(OLD_PREFIX) && localStorage.getItem(k) === '') dids.push(k.slice(OLD_PREFIX.length))
    }
  } catch {}
  dids.forEach(emptyRows)
}

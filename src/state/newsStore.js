// Updates (D-68), as this device has read them. The same for everyone and for
// nobody signed in, since they are one account's public records: so this store
// is not keyed by the account in use, and nothing in it is anybody's.
//
//   useNews()                 the state: `updates` newest first (utils/
//                             news.js#updateOf), `status`, `cursor`, `error`
//   getNews(), subscribeNews  the same outside React (notificationStore)
//   refreshNews({ maxAge })   read the newest again, unless it was read less
//                             than `maxAge` ago
//   loadMoreNews()            the page of older ones after what is held
//   loadNewsItem(rkey)        one by its address, where the pages read don't
//                             hold it
//   layIn(record), takeOut(uri), laidPublication(pub)
//                             what newsWriter.js has just written here
//
// The newest few are kept on the device (KEY, in utils/accountDeletion.js's
// list), so Notifications has them at once and offline, and a launch asks the
// host at most once an hour (app/effects/NewsSync.jsx). Rule 9: a read that
// failed is 'error' (or 'offline') with nothing held, and leaves what was
// held with `stale` true; 'ready' is only ever said of a read that came back.
//
// How one is written is newsWriter.js, which the shell doesn't load.
import { useSyncExternalStore } from 'react'
import { NEWS_FEW, NEWS_PAGE } from '../constants/news.js'
import { readDocument, readDocuments } from '../services/newsService.js'
import { newsUri, updateOf, updatesOf } from '../utils/news.js'

const KEY = 'tracker-news-v1'
const MINUTE = 60 * 1000
export const NEWS_FRESH_MS = 60 * MINUTE
// What one device keeps: a few dozen kilobytes at most.
const KEPT_CHARACTERS = 60 * 1000

const listeners = new Set()
// `records`: every one read, by address. `updates`: those that are updates.
// `cursor`: undefined before a whole page was read, null at the end.
let state = { status: 'idle', records: {}, updates: [], cursor: undefined, at: 0, refreshing: false, loadingMore: false, stale: false, error: null, missing: {}, publication: undefined }
let reading = null // { limit, run }

function emit() {
  listeners.forEach((l) => l())
}
function set(patch) {
  state = { ...state, ...patch }
  if (patch.records) state.updates = sameUpdates(state.updates, updatesOf(Object.values(state.records)))
  emit()
}
// The same updates keep the same list, so nothing that reads it does its work again.
const sameUpdates = (was, is) => (was.length === is.length && was.every((u, i) => u.uri === is[i].uri && u.cid === is[i].cid) ? was : is)

const isOnline = () => typeof navigator === 'undefined' || navigator.onLine !== false
const byUri = (records) => Object.fromEntries(records.map((r) => [r.uri, r]))

// ---- this device's copy ---------------------------------------------------------

function read() {
  try {
    const held = JSON.parse(localStorage.getItem(KEY) || 'null')
    if (!Array.isArray(held?.records)) return
    const at = Number(held.at) || 0
    if (!at) return
    const records = byUri(held.records.filter((r) => typeof r?.uri === 'string' && r.value))
    state = { ...state, status: 'ready', records, updates: updatesOf(Object.values(records)), at: Math.min(at, Date.now()) }
  } catch {
    // Nothing kept, or nothing that reads.
  }
}
function keep() {
  if (!state.at) return
  try {
    const records = []
    let size = 0
    for (const u of state.updates.slice(0, NEWS_FEW)) {
      const { uri, cid, value } = state.records[u.uri]
      // The plain words are the Markdown's again.
      const { textContent, ...rest } = value
      const r = { uri, cid, value: u.markdown ? rest : { ...rest, textContent } }
      size += JSON.stringify(r).length
      if (size > KEPT_CHARACTERS && records.length) break
      records.push(r)
    }
    localStorage.setItem(KEY, JSON.stringify({ at: state.at, records }))
  } catch {
    // No room, or no storage: the next launch asks again.
  }
}
if (typeof localStorage !== 'undefined') read()

// ---- reads ------------------------------------------------------------------------

/**
 * Read the newest again. Nothing is asked within `maxAge` of the last answer,
 * offline, or while the same is being asked. `few`: only what Notifications
 * needs (a launch), which leaves `cursor` as it was. Never rejects.
 */
export function refreshNews({ maxAge = 0, few = false } = {}) {
  const whole = !few
  if (maxAge && Date.now() - state.at < maxAge && (few || state.cursor !== undefined)) return Promise.resolve(state)
  if (!isOnline()) {
    set(state.at ? { stale: true } : { status: 'offline' })
    return Promise.resolve(state)
  }
  if (reading && (reading.whole || few)) return reading.run
  const mine = { whole }
  set({ refreshing: true, error: null, ...(state.status === 'ready' ? {} : { status: 'loading' }) })
  mine.run = readDocuments({ limit: few ? NEWS_FEW : NEWS_PAGE })
    .then((page) => {
      if (reading !== mine) return state
      // The newest page is the whole truth down to its last one: what was held
      // above that and isn't in it has been deleted.
      const oldest = page.records.map((r) => r.uri).sort()[0]
      const older = page.cursor ? Object.values(state.records).filter((r) => r.uri < oldest) : []
      // What lies between the pages held before and this one isn't known, so
      // the older ones are read again from here.
      const keepOlder = few || state.cursor === undefined ? older : []
      set({ status: 'ready', records: byUri([...page.records, ...keepOlder]), at: Date.now(), stale: false, refreshing: false, error: null, missing: {}, ...(few ? {} : { cursor: page.cursor }) })
      keep()
      return state
    })
    .catch((error) => {
      if (reading !== mine) return state
      const held = state.at > 0
      set({ status: held ? 'ready' : isOnline() ? 'error' : 'offline', stale: held, refreshing: false, error })
      return state
    })
    .finally(() => {
      if (reading === mine) reading = null
    })
  reading = mine
  return mine.run
}

/** The next page of older updates. Resolves false when it didn't come. */
export async function loadMoreNews() {
  if (!state.cursor || state.loadingMore) return true
  const { cursor } = state
  set({ loadingMore: true })
  try {
    const page = await readDocuments({ cursor })
    // Read again from the top meanwhile: these are for the list that was.
    if (state.cursor !== cursor) {
      set({ loadingMore: false })
      return true
    }
    set({ records: { ...state.records, ...byUri(page.records) }, cursor: page.cursor, loadingMore: false })
    return true
  } catch {
    set({ loadingMore: false })
    return false
  }
}

/**
 * One update by its key, for its own page: `{ update }`, `{ update: null }`
 * where the host says there is none (or it isn't one of ours), or `{ error }`.
 */
export async function loadNewsItem(rkey) {
  const uri = newsUri(rkey)
  try {
    const record = await readDocument(rkey)
    if (!record) {
      takeOut(uri)
      set({ missing: { ...state.missing, [uri]: true } })
      return { update: null }
    }
    const { [uri]: _gone, ...missing } = state.missing
    const update = updateOf(record)
    set({ records: { ...state.records, [uri]: record }, missing: update ? missing : { ...missing, [uri]: true } })
    return { update }
  } catch (error) {
    return { error }
  }
}

// ---- what was just written here -----------------------------------------------------

export function layIn(record) {
  const { [record.uri]: _gone, ...missing } = state.missing
  // A list still on its way was asked before this.
  reading = null
  set({ records: { ...state.records, [record.uri]: record }, missing, refreshing: false })
  keep()
}
export function takeOut(uri) {
  if (!state.records[uri]) return
  const { [uri]: _gone, ...records } = state.records
  reading = null
  set({ records, refreshing: false })
  keep()
}
export const laidPublication = (publication) => set({ publication })

// ---- reading the state ----------------------------------------------------------------

export const getNews = () => state
export function subscribeNews(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
export function useNews() {
  return useSyncExternalStore(subscribeNews, getNews)
}

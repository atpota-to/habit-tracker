// Reading and writing another app's records in your own repo (D-31, P10):
// Bookhive's books, Popfeed's diary, reviews and lists, and Arabica's brews,
// beans and gear (D-82). Network only,
// never the outbox (architecture rule 16): a write here names the version it
// replaces (`swapRecord`), so it has to be sent while that version is known,
// and the sheet says it needs a connection rather than queue something that
// may land on top of an edit made meanwhile in the other app.
//
//   listAll(agent, did, collection)   every record with its uri and cid, read
//                                     straight from your host (ownRepo.js)
//   runOps(agent, did, ops)           utils/library.js's plan, in order (new
//                                     records alone in one commit); a failure
//                                     deletes what this run made, so a
//                                     half-saved film leaves nothing
//   uploadCover(agent, url, opts)     a catalogue cover as a blob in your repo
//                                     (as Bookhive does), at about 800 px tall,
//                                     best effort

import { APP_NAME } from '../constants/app.js'
import { ownReads } from './ownRepo.js'

/** The most pages read for one collection (100 records a page). */
export const MAX_PAGES = 40
const PAGE = 100

/** Every record in one of your collections: `{ records: [{ uri, cid, value }], capped }`. */
export async function listAll(agent, did, collection, { maxPages = MAX_PAGES } = {}) {
  const reads = ownReads(agent)
  const records = []
  let cursor
  for (let page = 0; page < maxPages; page++) {
    const res = await reads.com.atproto.repo.listRecords({ repo: did, collection, limit: PAGE, ...(cursor ? { cursor } : {}) })
    const batch = res?.data?.records || []
    for (const r of batch) if (r?.uri && r?.value) records.push({ uri: r.uri, cid: r.cid || null, value: r.value })
    cursor = res?.data?.cursor
    if (!cursor || batch.length < PAGE) return { records, capped: false }
  }
  return { records, capped: true }
}

/** Several collections at once: `{ [collection]: { records, capped } }`. */
export async function listCollections(agent, did, collections) {
  const reads = ownReads(agent)
  const out = {}
  await Promise.all(
    collections.map(async (c) => {
      out[c] = await listAll(reads, did, c)
    }),
  )
  return out
}

/** What a write came to: where the host put it, and the cid it gave. */
const landed = (did, op, said) => ({ op, uri: said?.uri || `at://${did}/${op.collection}/${op.rkey}`, cid: said?.cid || null })

/** Take back the creates among `ops`, newest first. */
async function undo(repo, did, ops) {
  for (const o of [...ops].reverse()) {
    if (o.op !== 'create') continue
    try {
      await repo.deleteRecord({ repo: did, collection: o.collection, rkey: o.rkey })
    } catch {
      /* best effort */
    }
  }
}

// A host that won't take them together (or not these): one at a time it may,
// or says which it won't.
const NOT_TOGETHER = new Set([400, 404, 405, 501])

/**
 * New records in one commit, so all of them land or none does. Resolves
 * runOps' answer, or null where they are to go one at a time.
 */
async function createTogether(repo, did, ops) {
  const commit = (action) =>
    repo.applyWrites({
      repo: did,
      writes: ops.map((o) => ({ $type: `com.atproto.repo.applyWrites#${action}`, collection: o.collection, rkey: o.rkey, ...(action === 'create' ? { value: o.record } : {}) })),
    })
  try {
    const res = await commit('create')
    return { ok: true, written: ops.map((o, i) => landed(did, o, res?.data?.results?.[i])) }
  } catch (error) {
    if (NOT_TOGETHER.has(error?.status)) return null
    // Not a no: the answer may be what was lost, and a second press would
    // write the film twice. Taken back in one commit as they were made, best
    // effort: the sheet waits for it, and a host that is slow to fail is slow
    // at each call.
    if (!(error?.status >= 400 && error.status < 500) || error.status === 408) await commit('delete').catch(() => {})
    return { ok: false, error, done: 0, written: [] }
  }
}

/**
 * Run a plan's ops in order. Resolves `{ ok: true, written: [{ op, uri, cid }] }`
 * or `{ ok: false, error, done, written }` (`done`: how many landed before the
 * failure, after undoing this run's creates; `written`: those). An error keeps
 * its `code`: `InvalidSwap` (changed elsewhere meanwhile), `SCOPE_MISSING`, …
 * A plan of new records alone goes as one call; one with a put or a delete
 * can't, since only a write on its own names the version it replaces.
 */
export async function runOps(agent, did, ops) {
  const repo = agent.com.atproto.repo
  if (ops.length > 1 && ops.every((o) => o.op === 'create')) {
    const together = await createTogether(repo, did, ops)
    if (together) return together
  }
  const written = []
  for (const o of ops) {
    const at = { repo: did, collection: o.collection, rkey: o.rkey }
    const swap = o.swap ? { swapRecord: o.swap } : {}
    try {
      if (o.op === 'create') written.push(landed(did, o, (await repo.createRecord({ ...at, record: o.record }))?.data))
      else if (o.op === 'put') written.push(landed(did, o, (await repo.putRecord({ ...at, record: o.record, ...swap }))?.data))
      else if (o.op === 'delete') {
        await repo.deleteRecord({ ...at, ...swap })
        written.push(landed(did, o))
      }
    } catch (error) {
      // An edit or a delete that already landed stays (there is no old version
      // to put back blind).
      await undo(repo, did, written.map((w) => w.op))
      const kept = written.filter((w) => w.op.op !== 'create')
      return { ok: false, error, done: kept.length, written: kept }
    }
  }
  return { ok: true, written }
}

// The catalogue gives a cover's file as it was scanned, up to 4.5 MB for a
// well-known book, and a small one, the same address with a size in it
// (`._SY75_`: 75 px tall; `._SX50_`: 50 wide). Its image server answers any
// size written there, and never a file larger than the one it has. 800 px tall
// is more than any screen here or in Bookhive draws; the smaller one is for
// the few files it hands over as they are because they aren't that tall.
const SIZE = /\._S[XY]\d+_(?=\.[a-z]+$)/i
const SIZES = ['._SY800_', '._SX318_']
const SMALL_ENOUGH = 200_000
const MAX_COVER = 950_000
// A book is worth more than its cover: an image server that hangs is left.
const COVER_TIMEOUT_MS = 20 * 1000

/** The sized addresses of a catalogue cover, the one to ask first, first; [] where the two addresses it gave don't say how. */
export function sizedCovers(url, thumbnail) {
  const small = String(thumbnail || '')
  if (!url || !SIZE.test(small) || small.replace(SIZE, '') !== url) return []
  return SIZES.map((size) => small.replace(SIZE, size))
}

// The smallest file of a cover that is still a good one, or null.
async function fetchCover(url, thumbnail, signal) {
  const at = async (address) => {
    const res = await fetch(address, { signal })
    const blob = res.ok ? await res.blob() : null
    return blob && (blob.type === 'image/jpeg' || blob.type === 'image/png') ? blob : null
  }
  const [tall, narrow] = sizedCovers(url, thumbnail)
  const sized = tall ? await at(tall).catch(() => null) : null
  if (!sized) return at(url)
  return sized.size <= SMALL_ENOUGH ? sized : (await at(narrow).catch(() => null)) || sized
}

/**
 * A catalogue cover as a blob in your repo, as Bookhive keeps one (JPEG or
 * PNG, under 1 MB), or null when it can't be fetched, is too big or is too
 * long coming. `thumbnail` is the catalogue's small one, whose address says
 * how to ask for a size. Never fails a save.
 */
export async function uploadCover(agent, url, { thumbnail = null } = {}) {
  if (!url || !agent?.uploadBlob || !/^https:\/\//.test(url)) return null
  const ctrl = new AbortController()
  const timer = setTimeout(() => ctrl.abort(), COVER_TIMEOUT_MS)
  try {
    const blob = await fetchCover(url, thumbnail, ctrl.signal)
    if (!blob || blob.size > MAX_COVER) return null
    const up = await agent.uploadBlob(new Uint8Array(await blob.arrayBuffer()), { encoding: blob.type })
    return up?.data?.blob || null
  } catch {
    return null
  } finally {
    clearTimeout(timer)
  }
}

/** A failed write in words for the person. */
export function writeWords(error, app) {
  const code = error?.code
  if (code === 'InvalidSwap') return `It changed in ${app} while this was open. Close it and try again.`
  if (code === 'SCOPE_MISSING') return `Let ${APP_NAME} save to ${app} first.`
  if (code === 'FRONTEND_SESSION_INVALID' || code === 'OAUTH_SESSION_MISSING') return 'Sign in again first, then try once more.'
  if (typeof navigator !== 'undefined' && navigator.onLine === false) return 'You’re offline. This needs a connection.'
  return 'That didn’t save. Check your connection and try again.'
}

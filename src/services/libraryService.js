// Reading and writing another app's records in your own repo (D-31, P10):
// Bookhive's books and Popfeed's diary, reviews and lists. Network only,
// never the outbox (architecture rule 16): a write here names the version it
// replaces (`swapRecord`), so it has to be sent while that version is known,
// and the sheet says it needs a connection rather than queue something that
// may land on top of an edit made meanwhile in the other app.
//
//   listAll(agent, did, collection)   every record with its uri and cid, read
//                                     straight from your host (ownRepo.js)
//   runOps(agent, did, ops)           utils/library.js's plan, in order; a
//                                     failure part way deletes what this run
//                                     made, so a half-saved film leaves nothing
//   uploadCover(agent, url)           a catalogue cover as a blob in your repo
//                                     (as Bookhive does), best effort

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

/**
 * Run a plan's ops in order. Resolves `{ ok: true, written: [{ op, uri, cid }] }`
 * or `{ ok: false, error, done, written }` (`done`: how many landed before the
 * failure, after undoing this run's creates; `written`: those). An error keeps its `code`:
 * `InvalidSwap` (changed elsewhere meanwhile), `SCOPE_MISSING`, …
 */
export async function runOps(agent, did, ops) {
  const repo = agent.com.atproto.repo
  const written = []
  for (const o of ops) {
    try {
      if (o.op === 'create') {
        const res = await repo.createRecord({ repo: did, collection: o.collection, rkey: o.rkey, record: o.record })
        written.push({ op: o, uri: res?.data?.uri || `at://${did}/${o.collection}/${o.rkey}`, cid: res?.data?.cid || null })
      } else if (o.op === 'put') {
        const res = await repo.putRecord({ repo: did, collection: o.collection, rkey: o.rkey, record: o.record, ...(o.swap ? { swapRecord: o.swap } : {}) })
        written.push({ op: o, uri: res?.data?.uri || `at://${did}/${o.collection}/${o.rkey}`, cid: res?.data?.cid || null })
      } else if (o.op === 'delete') {
        await repo.deleteRecord({ repo: did, collection: o.collection, rkey: o.rkey, ...(o.swap ? { swapRecord: o.swap } : {}) })
        written.push({ op: o, uri: `at://${did}/${o.collection}/${o.rkey}`, cid: null })
      }
    } catch (error) {
      // Undo what this run made (newest first); an edit or a delete that
      // already landed stays (there is no old version to put back blind).
      for (const w of [...written].reverse()) {
        if (w.op.op !== 'create') continue
        try {
          await repo.deleteRecord({ repo: did, collection: w.op.collection, rkey: w.op.rkey })
        } catch {
          /* best effort */
        }
      }
      const kept = written.filter((w) => w.op.op !== 'create')
      return { ok: false, error, done: kept.length, written: kept }
    }
  }
  return { ok: true, written }
}

/**
 * A catalogue cover as a blob in your repo, as Bookhive keeps one (JPEG or
 * PNG, under 1 MB), or null when it can't be fetched or is too big. Never
 * blocks a save.
 */
export async function uploadCover(agent, url, { signal } = {}) {
  if (!url || !agent?.uploadBlob || !/^https:\/\//.test(url)) return null
  try {
    const res = await fetch(url, { signal })
    if (!res.ok) return null
    const blob = await res.blob()
    const type = blob.type === 'image/png' ? 'image/png' : blob.type === 'image/jpeg' ? 'image/jpeg' : null
    if (!type || blob.size > 950_000) return null
    const up = await agent.uploadBlob(new Uint8Array(await blob.arrayBuffer()), { encoding: type })
    return up?.data?.blob || null
  } catch {
    return null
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

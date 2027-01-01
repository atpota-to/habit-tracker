// Reads for auto-tracking (see utils/connection.js for the pure mapping).
//
// A connected tracker sources its datapoints from another collection in the
// user's OWN repo. com.atproto.repo.listRecords / describeRepo are world-readable
// and need no OAuth scope: the records are read straight from the user's host,
// or through the BFF proxy as the app's own are (ownRepo.js), and describeRepo
// through the proxy.

import { deriveEntries, flattenPaths } from '../utils/connection.js'
import { eachCursor, rowsOf } from '../utils/eachCursor.js'
import { deterministicRkey } from '../utils/tid.js'
import { ownReads } from './ownRepo.js'

const PAGE = 100
// Cap how deep we page a source collection per refresh. A busy collection (e.g.
// scrobbles) can be huge; distinct/count then reflect the most recent N records.
// The UI surfaces `capped` so the number can be shown honestly.
const DEFAULT_MAX_PAGES = 40 // up to ~4000 records

// Paginate a collection from the user's repo → { records: rawValues[], capped,
// pages, listed }: `listed` is which records they were (each one's address and
// version), for telling one read from another (readMark).
export async function listForeignRecords(agent, did, collection, { maxPages = DEFAULT_MAX_PAGES } = {}) {
  if (!collection) return { records: [], capped: false, pages: 0, listed: [] }
  const reads = ownReads(agent)
  const out = []
  const listed = []
  let pages = 0
  let capped = false
  await eachCursor(async (cursor) => {
    const res = await reads.com.atproto.repo.listRecords({ repo: did, collection, limit: PAGE, cursor })
    for (const r of rowsOf(res, 'records')) {
      out.push(r.value)
      listed.push(`${r.uri} ${r.cid}`)
    }
    pages++
    capped = !!res.data.cursor && pages >= maxPages
    return capped ? null : res.data.cursor
  })
  return { records: out, capped, pages, listed }
}

/** One text for what a read listed: two reads that gave the same records have the same. */
export const readMark = (read) => deterministicRkey(read.listed.join('\n'))

/**
 * Where a collection stands now, asked of the repo's tree and not read:
 * `{ rev, mark }` (ownRepo.js#rangeMark), or null where the host can't be
 * asked straight, or doesn't say.
 */
export const sourceMark = async (agent, collection) => (await ownReads(agent).rangeMark?.(collection)) || null

// NSIDs of the collections present in the user's repo (for the connection picker).
// describeRepo lists them; never throws — returns null when the read failed, so
// the picker can tell "couldn't list" from an account with nothing in it ([]).
export async function listRepoCollections(agent, did) {
  try {
    const res = await agent.com.atproto.repo.describeRepo({ repo: did })
    return res?.data?.collections || []
  } catch {
    return null
  }
}

// One-off preview for the editor: fetch + derive without touching the store.
// Returns { records, entries, capped }.
export async function previewConnection(agent, did, connection, scale = 0) {
  if (!connection?.collection) return { records: 0, entries: [], capped: false }
  const { records, capped } = await listForeignRecords(agent, did, connection.collection)
  const entries = deriveEntries(records, connection, scale)
  return { records: records.length, entries, capped }
}

// Read a page of a collection and union the dot-paths found across those records
// — the "fields in a sample record" suggestions for the condition builder.
// Returns { sample, fields } where fields is [{ path, preview }] (deduped), and
// sample is the first raw record. Never throws.
export async function fetchSampleFields(agent, did, collection) {
  if (!collection) return { sample: null, fields: [] }
  try {
    const res = await ownReads(agent).com.atproto.repo.listRecords({ repo: did, collection, limit: PAGE })
    const records = (res?.data?.records || []).map((r) => r.value)
    const byPath = new Map()
    for (const rec of records) {
      for (const f of flattenPaths(rec)) {
        // Keep the first non-empty preview we see for each path.
        if (!byPath.has(f.path) || (!byPath.get(f.path).preview && f.preview)) byPath.set(f.path, f)
      }
    }
    const fields = [...byPath.values()].sort((a, b) => a.path.localeCompare(b.path))
    return { sample: records[0] || null, fields, count: records.length }
  } catch {
    return { sample: null, fields: [] }
  }
}

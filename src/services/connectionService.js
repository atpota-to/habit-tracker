// Reads for auto-tracking (see utils/connection.js for the pure mapping).
//
// A connected tracker sources its datapoints from another collection in the
// user's OWN repo. com.atproto.repo.listRecords / describeRepo are world-readable
// and already routed through the BFF proxy for our own collections — passing a
// different `collection` needs no backend change (the proxy dispatches the XRPC
// method dynamically and the session holds the transition:generic scope).

import { deriveEntries, flattenPaths, tidTime } from '../utils/connection.js'

const PAGE = 100
// Cap how deep we page a source collection per refresh. A busy collection (e.g.
// scrobbles) can be huge; distinct/count then reflect the most recent N records.
// The UI surfaces `capped` so the number can be shown honestly.
const DEFAULT_MAX_PAGES = 40 // up to ~4000 records

const rkeyOf = (row) => String(row?.uri || '').split('/').pop()

/**
 * Page a collection from the user's repo, newest record key first →
 * { records: rawValues[], capped, oldest }.
 *
 * `stopBefore` (ms): stop once a page ends on a record whose TID key was made
 * before then, since every record after it is older still (a sync going
 * forward from connectedAt needs nothing older). `capped` is true only when
 * the page cap stopped the read with records left that it needed: the
 * caller must not treat days it may have seen only part of as whole
 * (utils/connection.js#partialReadFloor). `oldest` is the last record read,
 * { at: its key's time or null, value }, or null when nothing was read.
 */
export async function listForeignRecords(agent, did, collection, { maxPages = DEFAULT_MAX_PAGES, stopBefore = null } = {}) {
  if (!collection) return { records: [], capped: false, oldest: null }
  const out = []
  let cursor
  let pages = 0
  let last = null
  do {
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection, limit: PAGE, cursor })
    const rows = res?.data?.records || []
    for (const r of rows) out.push(r.value)
    if (rows.length) last = rows[rows.length - 1]
    cursor = res?.data?.cursor
    pages++
    if (cursor && stopBefore != null && last) {
      const at = tidTime(rkeyOf(last))
      if (at != null && at < stopBefore) cursor = undefined
    }
  } while (cursor && pages < maxPages)
  return { records: out, capped: !!cursor, oldest: last ? { at: tidTime(rkeyOf(last)), value: last.value } : null }
}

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
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection, limit: PAGE })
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

// Reads for auto-tracking (see utils/connection.js for the pure mapping).
//
// A connected tracker sources its datapoints from another collection in the
// user's OWN repo. com.atproto.repo.listRecords / describeRepo are world-readable
// and already routed through the BFF proxy for our own collections — passing a
// different `collection` needs no backend change (the proxy dispatches the XRPC
// method dynamically and the session holds the transition:generic scope).

import { deriveEntries } from '../utils/connection.js'

const PAGE = 100
// Cap how deep we page a source collection per refresh. A busy collection (e.g.
// scrobbles) can be huge; distinct/count then reflect the most recent N records.
// The UI surfaces `capped` so the number can be shown honestly.
const DEFAULT_MAX_PAGES = 40 // up to ~4000 records

// Paginate a collection from the user's repo → { records: rawValues[], capped }.
export async function listForeignRecords(agent, did, collection, { maxPages = DEFAULT_MAX_PAGES } = {}) {
  if (!collection) return { records: [], capped: false }
  const out = []
  let cursor
  let pages = 0
  do {
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection, limit: PAGE, cursor })
    for (const r of res?.data?.records || []) out.push(r.value)
    cursor = res?.data?.cursor
    pages++
  } while (cursor && pages < maxPages)
  return { records: out, capped: !!cursor }
}

// Derive a connected tracker's synthetic entries from its source collection.
export async function loadConnectedEntries(agent, did, tracker) {
  const conn = tracker?.value?.connection
  if (!conn?.collection) return []
  const { records } = await listForeignRecords(agent, did, conn.collection)
  return deriveEntries(records, conn, tracker.value?.scale || 0)
}

// NSIDs of the collections present in the user's repo (for the connection picker).
// describeRepo lists them; never throws — returns [] on failure.
export async function listRepoCollections(agent, did) {
  try {
    const res = await agent.com.atproto.repo.describeRepo({ repo: did })
    return res?.data?.collections || []
  } catch {
    return []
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

// Other people's public trackers, read for what they count: the entries of one
// off its owner's own host, and the trackers a private group's members count
// a challenge with from outside the group (D-57).
//
//   readPublicEntries(did, trackerUri)   → { entries, partial }, oldest first
//   loadMemberTrackers(list, { start, end })
//       list `[{ did, uri }]`            → { trackers, entriesByTracker, missed }
//
// Nothing here says which group or challenge is asking: each read names a
// public tracker and nothing else. A space's records are never read here
// (services/spaceService.js reads those, as a member).
import { supabase } from './supabase.js'
import { TRACKER_COLLECTIONS, byEntryTime } from './trackerService.js'
import { fromTheirHost, getRecordFromPds, listRecordsFromPds } from '../utils/didResolver.js'
import { isSpaceUri } from '../utils/spaceUri.js'

const MAX_PAGES = 100
const TRACKERS = 'trackerapp_tracker_records'
const ENTRIES = 'trackerapp_entry_records'
const DAYS_PAGE = 1000
const MAX_DAYS = 20000
// People asked at their own hosts at once.
const AT_ONCE = 4

const rkeyOf = (uri) => String(uri || '').split('/').pop()
const rowOf = (r) => ({ uri: r.uri, cid: r.cid, rkey: rkeyOf(r.uri || r.rkey), value: r.value })

/** Every entry of one tracker in its owner's public repo; `partial` past 100 pages. */
export const readPublicEntries = (did, trackerUri) => fromTheirHost(did, (pdsEndpoint) => readAll(pdsEndpoint, did, trackerUri))

async function readAll(pdsEndpoint, did, trackerUri) {
  const out = []
  let cursor
  for (let i = 0; i < MAX_PAGES; i++) {
    const page = await listRecordsFromPds(pdsEndpoint, did, TRACKER_COLLECTIONS.entry, { cursor, limit: 100 })
    const records = page?.records || []
    for (const r of records) if (r?.value?.tracker === trackerUri) out.push(rowOf(r))
    cursor = page?.cursor
    if (!cursor || !records.length) return { entries: out.sort(byEntryTime), partial: false }
  }
  return { entries: out.sort(byEntryTime), partial: true }
}

/** `{ did, collection, rkey }` of a public tracker's address, or null. */
function partsOf(uri) {
  const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(String(uri || ''))
  return m && !isSpaceUri(uri) ? { did: m[1], collection: m[2], rkey: m[3] } : null
}

/**
 * Those members' trackers and what they logged from `start` to `end` (day
 * keys): `trackers` `[{ uri, did, value }]`, `entriesByTracker` by address,
 * oldest first, and `missed`, the addresses that couldn't be read. The index
 * is asked first, in one go; whoever it doesn't know, or all of them where it
 * can't be reached, is read at their own host. One whose tracker isn't their
 * own (`did` is another account) is never read.
 */
export async function loadMemberTrackers(list, { start = null, end = null } = {}) {
  const wanted = new Map()
  for (const { did, uri } of list || []) {
    const at = partsOf(uri)
    if (at && at.did === did) wanted.set(uri, at)
  }
  const out = { trackers: [], entriesByTracker: {}, missed: [] }
  if (!wanted.size) return out
  const indexed = await fromIndex([...wanted.keys()], { start, end })
  for (const [uri, r] of indexed) {
    out.trackers.push(r.tracker)
    out.entriesByTracker[uri] = r.entries
  }
  const rest = [...wanted].filter(([uri]) => !indexed.has(uri))
  const ask = async () => {
    for (let next = rest.shift(); next; next = rest.shift()) {
      const [uri, at] = next
      try {
        const [record, days] = await Promise.all([getRecordFromPds(at.did, at.collection, at.rkey), readPublicEntries(at.did, uri)])
        if (days.partial) throw new Error('more than one read holds')
        out.trackers.push({ uri, did: at.did, value: record.value })
        out.entriesByTracker[uri] = days.entries.filter((e) => inside(e.value?.date, start, end))
      } catch {
        out.missed.push(uri)
      }
    }
  }
  await Promise.all(Array.from({ length: Math.min(AT_ONCE, rest.length) }, ask))
  return out
}

const inside = (date, start, end) => typeof date === 'string' && (!start || date >= start) && (!end || date <= end)

// What the index knows of them: Map(uri → { tracker, entries }), empty where
// it can't say. Entries past one whole read are left to their hosts.
async function fromIndex(uris, { start, end }) {
  const none = new Map()
  if (!supabase) return none
  try {
    const t = await supabase.from(TRACKERS).select('uri,did,record').in('uri', uris)
    if (t.error || !Array.isArray(t.data)) return none
    const known = new Map(t.data.filter((r) => r?.record && uris.includes(r.uri)).map((r) => [r.uri, { tracker: { uri: r.uri, did: r.did, value: r.record }, entries: [] }]))
    if (!known.size) return none
    for (let from = 0; ; from += DAYS_PAGE) {
      if (from >= MAX_DAYS) return none
      let q = supabase.from(ENTRIES).select('uri,did,tracker_uri,record').in('tracker_uri', [...known.keys()])
      if (start) q = q.gte('entry_date', start)
      if (end) q = q.lte('entry_date', end)
      const { data, error } = await q
        .order('entry_date', { ascending: true })
        .order('id', { ascending: true })
        .range(from, from + DAYS_PAGE - 1)
      if (error || !Array.isArray(data)) return none
      for (const r of data) {
        const at = known.get(r.tracker_uri)
        // Only what its owner wrote on it, as the public board's view has it.
        if (at && r.did === at.tracker.did && r.record) at.entries.push(rowOf({ uri: r.uri, cid: null, value: r.record }))
      }
      if (data.length < DAYS_PAGE) break
    }
    for (const at of known.values()) at.entries.sort(byEntryTime)
    return known
  } catch {
    return none
  }
}

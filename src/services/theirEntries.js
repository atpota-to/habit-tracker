// Someone else's entries, read straight from their host: what the figures on
// one of their trackers' pages are worked out from (hooks/useRemoteEntries.js).
//
//   loadTheirEntries(did)        reads every one of them: { byTracker, partial }
//   keptTheirEntries(did, uri)   what was read of that tracker, or null
//   theirEntriesAreNew(did)      they were read less than a minute ago
//
// A repo can't be asked for one tracker's entries: a number's day is keyed by a
// hash and the rest by their time, so a page of them is a bit of every tracker,
// in no order of days. All of them are read, then, in ranges side by side where
// their host allows it, as your own are (ownRepo.js#readInRanges), else a page
// at a time; past 100 pages it stops and says `partial`, rather than let a
// figure be worked out of part of the history.
//
// What came back is every tracker's, so it is kept, for the last person read:
// another of their trackers, or the same one again, shows its figures at once.
// In memory only, and read again behind once it is a minute old. A read that
// failed or stopped short is kept nowhere.
import { fromTheirHost, listRecordsFromPds } from '../utils/didResolver.js'
import { onTheWay } from '../utils/briefMemory.js'
import { keepList } from '../utils/keepHeld.js'
import { isPageOf, readInRanges } from './ownRepo.js'
import { TRACKER_COLLECTIONS, byEntryTime, entryCuts } from './trackerService.js'

const MAX_PAGES = 100
const NEW_MS = 60 * 1000
const NONE = Object.freeze([])
const ENTRY = TRACKER_COLLECTIONS.entry

export const rowOf = (r) => ({ uri: r.uri, cid: r.cid, rkey: String(r.uri || r.rkey || '').split('/').pop(), value: r.value })

let kept = null // { did, byTracker: Map(tracker uri → rows, in byEntryTime order), at }
const reading = onTheWay()

const keptOf = (did) => (kept?.did === did ? kept : null)

export const keptTheirEntries = (did, trackerUri) => (keptOf(did) ? kept.byTracker.get(trackerUri) || NONE : null)

export function theirEntriesAreNew(did) {
  const age = Date.now() - (keptOf(did)?.at ?? -Infinity)
  // A clock set back makes nothing newer.
  return age >= 0 && age < NEW_MS
}

/** Every entry in someone's public repo, by tracker. Throws when their host doesn't answer. */
export function loadTheirEntries(did) {
  const asked = reading.get(did)
  if (asked) return asked
  const answer = fromTheirHost(did, (pds) => readAll(pds, did)).then(({ records, partial }) => {
    if (partial) return { byTracker: new Map(), partial }
    const byTracker = new Map()
    for (const r of records) {
      const uri = r?.value?.tracker
      if (!uri) continue
      const rows = byTracker.get(uri)
      if (rows) rows.push(rowOf(r))
      else byTracker.set(uri, [rowOf(r)])
    }
    // Rows that say what the kept ones do are the kept ones, so nothing
    // worked out from them is worked out again.
    const held = keptOf(did)?.byTracker
    for (const [uri, rows] of byTracker) byTracker.set(uri, keepList(held?.get(uri), rows.sort(byEntryTime)))
    kept = { did, byTracker, at: Date.now() }
    return { byTracker, partial }
  })
  reading.set(did, answer)
  return answer
}

// Where to cut, going by the keys of the first page. A number's days are spread
// evenly over the letters, so how many letters a full page took says how long a
// range must be to hold one: cuts closer than that would ask more questions
// and wait for no fewer. Nothing says so of the keys that go by time.
const LETTERS = '234567abcdefghijklmnopqrstuvwxyz'
const letterOf = (key) => LETTERS.indexOf(key[0])
function cutsBelow(keys) {
  let from = letterOf(keys.at(-1))
  const page = letterOf(keys[0]) - from + 1
  return entryCuts().filter((cut) => {
    if (cut.length > 1) return true
    if (from - letterOf(cut) < page) return false
    from = letterOf(cut)
    return true
  })
}

async function readAll(pds, did) {
  // Each range ends with a page that is partly the next one's.
  let left = MAX_PAGES + entryCuts().length
  let tooLong = false
  const page = async (params) => {
    if (!left) tooLong = true
    if (tooLong) return null
    left -= 1
    try {
      const data = await listRecordsFromPds(pds, did, ENTRY, params)
      return isPageOf(data, params) ? data : null
    } catch (e) {
      // With no first page there is nothing to go on with: that is their host's answer.
      if (!params.cursor) throw e
      return null
    }
  }
  const read = await readInRanges(page, { repo: did, collection: ENTRY, limit: 100 }, cutsBelow)
  if (tooLong) return { records: [], partial: true }
  if (read && !read.cursor) return { records: read.records, partial: false }
  const records = [...(read?.records || [])]
  let cursor = read?.cursor
  for (let i = read ? 1 : 0; i < MAX_PAGES; i++) {
    const next = await listRecordsFromPds(pds, did, ENTRY, { cursor, limit: 100 })
    if (!Array.isArray(next?.records)) throw new Error(`No list of ${did}’s entries`)
    records.push(...next.records)
    cursor = next.cursor
    if (!cursor || !next.records.length) return { records, partial: false }
  }
  return { records: [], partial: true }
}

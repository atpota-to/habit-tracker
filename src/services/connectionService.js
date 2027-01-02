// Reads for auto-tracking (see utils/connection.js for the pure mapping).
//
// A connected tracker sources its datapoints from another collection in the
// user's OWN repo. com.atproto.repo.listRecords / describeRepo are world-readable
// and need no OAuth scope: the records are read straight from the user's host,
// or through the BFF proxy as the app's own are (ownRepo.js), and describeRepo
// through the proxy.
//
// One that counts records naming the user (D-69) reads which ones there are from
// the public index of links instead (linkIndex.js), and never the records: an
// address says whose it is and, in its key, when it was made.

import { NS } from './trackerService.js'
import { deriveEntries, flattenPaths, reachedDay, recordLocalDate } from '../utils/connection.js'
import { eachCursor, rowsOf } from '../utils/eachCursor.js'
import { isLinked, linkRecord, otherLinks, pathsOf } from '../utils/linkSources.js'
import { isRecordAddress, publicationSource } from '../utils/publications.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { deterministicRkey } from '../utils/tid.js'
import { linksAt, linksTo } from './linkIndex.js'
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

// This many records in a row from before the first day wanted end a read for
// the days since it: the index lists them as it heard of them, which is nearly
// the order they were made in.
const ENOUGH_OLDER = 30

// The records that name `did`, as listForeignRecords gives the account's own
// (`since`: only the days from this local one on are wanted, so it may stop
// there). `empty`: the index knew of none at all, and `rows`, how many of
// somebody else's it listed: some can't be put on a day (linkRecord).
export async function listLinkedRecords(did, connection, { maxPages = DEFAULT_MAX_PAGES, since = null, now = Date.now() } = {}) {
  const byKey = new Map()
  const listed = []
  let pages = 0
  let rows = 0
  let reach = null // the day a read that stopped at its cap got to
  let capped = false
  for (const path of pathsOf(connection)) {
    const found = []
    let asked = 0
    let full = false
    await eachCursor(async (cursor) => {
      const page = await linksTo(did, connection.collection, path, { cursor })
      for (const row of page.rows) {
        listed.push(`${row.did} ${row.rkey}`)
        if (row.did !== did) rows++
        const record = linkRecord(row, { me: did, now })
        if (record) found.push(record)
      }
      pages++
      asked++
      if (!page.cursor) return null
      const last = found.slice(-ENOUGH_OLDER)
      if (since && last.length === ENOUGH_OLDER && last.every((r) => recordLocalDate(r) < since)) return null
      full = asked >= maxPages
      return full ? null : page.cursor
    })
    for (const r of found) byKey.set(`${r.did} ${r.rkey}`, r)
    if (!full) continue
    capped = true
    const day = reachedDay(found, connection)
    if (!reach || (day && day > reach)) reach = day
  }
  // Past where one place's read stopped, another's would pass for the whole day.
  const records = [...byKey.values()].filter((r) => !capped || (reach && recordLocalDate(r) >= reach)).sort((a, b) => (a.createdAt < b.createdAt ? 1 : a.createdAt > b.createdAt ? -1 : 0))
  return { records, capped, pages, listed, rows, empty: !listed.length }
}

/** What a connection counts, read: the account's own records, or the ones that name it. */
export const readSource = (agent, did, connection, opts) => (isLinked(connection) ? listLinkedRecords(did, connection, opts) : listForeignRecords(agent, did, connection.collection))

/** What else names the account, for the connection picker. Throws when the index couldn't say. */
export const listOtherLinks = async (did) => otherLinks(await linksAt(did), { own: NS })

/** One text for what a read listed: two reads that gave the same records have the same. */
export const readMark = (read) => deterministicRkey(read.listed.join('\n'))

/**
 * Where a source stands now, asked and not read: `{ rev, mark }`. A collection
 * of the account's, from the repo's tree (ownRepo.js#rangeMark), or null where
 * the host can't be asked straight, or doesn't say. Records that name the
 * account, from how many there are and the newest of them, which are others
 * whenever one is added or taken away; null when the index didn't answer.
 */
export async function sourceMark(agent, did, connection) {
  if (!isLinked(connection)) return (await ownReads(agent).rangeMark?.(connection.collection)) || null
  try {
    const firsts = []
    for (const path of pathsOf(connection)) firsts.push(await linksTo(did, connection.collection, path))
    const mark = await deterministicRkey(JSON.stringify(firsts.map((p) => [p.total, p.rows.map((r) => [r.did, r.rkey])])))
    return { rev: mark, mark }
  } catch {
    return null
  }
}

// As many publications that aren't the account's own are asked for, each of its own host.
const MOST_NAMED = 20
// How long one of them may take: a name is worth no longer a wait for the rest.
const NAMED_WITHIN = 5000

/**
 * The records of publications, by address, for their names: `{ [uri]: value }`,
 * null for one that is gone or whose host didn't answer in time. Read with no sign-in,
 * whoever's they are: an article may be in someone else's publication.
 */
export async function namePublications(uris) {
  const list = [...new Set(uris)].filter(isRecordAddress).slice(0, MOST_NAMED)
  const values = await Promise.all(
    list.map(async (uri) => {
      const [did, collection, rkey] = uri.slice('at://'.length).split('/')
      let timer
      const late = new Promise((done) => {
        timer = setTimeout(() => done(null), NAMED_WITHIN)
      })
      const read = getRecordFromPds(did, collection, rkey).then(
        (r) => r.value,
        () => null,
      )
      return Promise.race([read, late]).finally(() => clearTimeout(timer))
    }),
  )
  return Object.fromEntries(list.map((uri, i) => [uri, values[i]]))
}

/**
 * What the publications to pick from are made of (D-77,
 * utils/publications.js#publicationChoices): `own`, the account's
 * publications; `seen`, how many of the source's records name each value;
 * `named`, the records of the ones it names that aren't the account's, the
 * most named first, and of any `picked` before; `capped`, not every record was
 * read. Throws when the account couldn't be read.
 */
export async function listPublications(agent, did, connection, { picked = [] } = {}) {
  const source = publicationSource(connection)
  const [mine, written] = await Promise.all([listForeignRecords(agent, did, source.records), listForeignRecords(agent, did, connection.collection)])
  const own = mine.records.map((value, i) => ({ uri: mine.listed[i].split(' ')[0], value }))
  const seen = {}
  for (const r of written.records) {
    const value = r?.[source.path]
    if (typeof value === 'string' && value) seen[value] = (seen[value] || 0) + 1
  }
  const held = new Set(own.map((p) => p.uri))
  const others = [...picked, ...Object.keys(seen).sort((a, b) => seen[b] - seen[a])].filter((v) => !held.has(v))
  return { own, seen, named: await namePublications(others), capped: written.capped }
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
  const { records, capped, rows } = await readSource(agent, did, connection)
  const entries = deriveEntries(records, connection, scale)
  return { records: rows ?? records.length, entries, capped }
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

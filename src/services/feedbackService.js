// Feedback (D-61): every read and write of the board's records.
//
// Nothing of ours keeps feedback. A record lives in the repo of whoever
// wrote it (`app.userinput.*`, userinput.app's lexicons), so the board is
// put together from four kinds of read:
//
//   the board's own record        the owner's host (utils/didResolver.js)
//   who moderates and what they   the owner's host, then each moderator's:
//   decided                       their repos are the only place such a
//                                 record counts, so no index is asked
//   what you sent and voted for   your own host (ownRepo.js), which knows
//                                 what you did a second ago
//   everyone else's               a public index of which records link to
//                                 which (FEEDBACK_INDEX_URL: the discussions
//                                 naming the board, the replies and votes
//                                 naming a discussion), then each record
//                                 from a public cache (FEEDBACK_RECORDS_URL)
//
// A read that failed is never an empty one (architecture rule 9): a call
// here throws, or says what it couldn't read (`missed`, `partial`), and only
// a host's own "no such record" is an absence.
//
// Writes go through the signed-in agent, over the network, never the outbox
// (rule 25): a vote or a reply names the version of what it is about, and
// the page shows what the host answered. The records are built by
// utils/feedback.js; this file only sends them.
//
// Other people's records are held to what a record can say (utils/foreign.js).
import { FEEDBACK_INDEX_URL, FEEDBACK_OWNER_DID, FEEDBACK_PAGE, FEEDBACK_RECORDS_URL, FEEDBACK_SPACE_RKEY, USERINPUT } from '../constants/feedback.js'
import { fromTheirHost, getRecordFromPds, listRecordsFromPds } from '../utils/didResolver.js'
import { foreign } from '../utils/foreign.js'
import { isRecordNotFound } from '../utils/recordNotFound.js'
import { moderatorsOf, uriParts } from '../utils/feedback.js'
import { ownReads } from './ownRepo.js'

const ANSWER_TIMEOUT_MS = 12 * 1000
/** How many requests to the index or the cache are out at once. */
const AT_ONCE = 8
/** The most pages of one collection read from one repo (100 records a page). */
const MAX_PAGES = 10
const PAGE = 100
/** The most pages of a thread's replies (100 a page). */
const THREAD_PAGES = 3

async function getJson(url) {
  const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
  const timer = ctrl ? setTimeout(() => ctrl.abort(), ANSWER_TIMEOUT_MS) : null
  try {
    const res = await fetch(url, { headers: { accept: 'application/json' }, ...(ctrl ? { signal: ctrl.signal } : {}) })
    const body = await res.json().catch(() => null)
    if (!res.ok) {
      const err = new Error(body?.message || `HTTP ${res.status}`)
      err.status = res.status
      if (body?.error) err.code = body.error
      throw err
    }
    if (!body || typeof body !== 'object') throw new Error('No answer')
    return body
  } finally {
    if (timer) clearTimeout(timer)
  }
}

// `fn` over `items`, at most `AT_ONCE` at a time, in order.
async function pool(items, fn) {
  const out = new Array(items.length)
  let next = 0
  const run = async () => {
    while (next < items.length) {
      const i = next++
      out[i] = await fn(items[i], i)
    }
  }
  await Promise.all(Array.from({ length: Math.min(AT_ONCE, items.length) }, run))
  return out
}

const withQuery = (base, path, params) => `${base}${path}?${new URLSearchParams(params)}`

// ---- the owner's and the moderators' repos -----------------------------------

/** The board's record, `{ uri, cid, value }`, or null when its owner hasn't made it. */
export async function readSpace() {
  try {
    const r = await getRecordFromPds(FEEDBACK_OWNER_DID, USERINPUT.space, FEEDBACK_SPACE_RKEY)
    return { uri: r.uri, cid: r.cid, value: r.value }
  } catch (e) {
    if (e?.code === 'RecordNotFound') return null
    throw e
  }
}

// Every record of one collection in someone else's repo, each tagged with
// whose it is. `capped` past MAX_PAGES.
async function listTheirs(did, collection) {
  return fromTheirHost(did, async (pds) => {
    const records = []
    let cursor
    for (let page = 0; page < MAX_PAGES; page++) {
      const res = await listRecordsFromPds(pds, did, collection, { cursor, limit: PAGE })
      const batch = res?.records || []
      for (const r of batch) if (r?.uri && r?.value) records.push({ uri: r.uri, cid: r.cid || null, value: r.value, did })
      cursor = res?.cursor
      if (!cursor || batch.length < PAGE) break
    }
    return records
  })
}

// The same of your own, from your own host.
async function listOwn(agent, did, collection) {
  const reads = ownReads(agent)
  const records = []
  let cursor
  for (let page = 0; page < MAX_PAGES; page++) {
    const res = await reads.com.atproto.repo.listRecords({ repo: did, collection, limit: PAGE, ...(cursor ? { cursor } : {}) })
    const batch = res?.data?.records || []
    for (const r of batch) if (r?.uri && r?.value) records.push({ uri: r.uri, cid: r.cid || null, value: r.value, did })
    cursor = res?.data?.cursor
    if (!cursor || batch.length < PAGE) break
  }
  return records
}

const listOf = (agent, me, did, collection) => (did === me && agent ? listOwn(agent, did, collection) : listTheirs(did, collection))

/**
 * Who moderates the board and what they decided, read from the repos where
 * it counts: `{ members, moderators, statuses, pins, hides, locks, partial }`.
 * The owner's repo has to answer (it throws otherwise); a moderator's that
 * didn't leaves `partial` true, and what they decided out.
 */
export async function readModeration({ agent = null, me = null, spaceUri }) {
  const members = await listOf(agent, me, FEEDBACK_OWNER_DID, USERINPUT.member)
  const moderators = moderatorsOf(FEEDBACK_OWNER_DID, members, spaceUri)
  const kinds = [
    ['statuses', USERINPUT.status],
    ['pins', USERINPUT.pin],
    ['hides', USERINPUT.hide],
    ['locks', USERINPUT.lock],
  ]
  const out = { members, moderators, statuses: [], pins: [], hides: [], locks: [], partial: false }
  await Promise.all(
    moderators.map(async (did) => {
      try {
        const lists = await Promise.all(kinds.map(([, collection]) => listOf(agent, me, did, collection)))
        kinds.forEach(([key], i) => out[key].push(...lists[i]))
      } catch (e) {
        if (did === FEEDBACK_OWNER_DID) throw e
        out.partial = true
      }
    }),
  )
  return out
}

// ---- your own repo -------------------------------------------------------------

/** What you sent, said and voted for, on any board: `{ discussions, replies, votes }`. */
export async function readOwn(agent, did) {
  const [discussions, replies, votes] = await Promise.all([
    listOwn(agent, did, USERINPUT.discussion),
    listOwn(agent, did, USERINPUT.reply),
    listOwn(agent, did, USERINPUT.upvote),
  ])
  return { discussions, replies, votes }
}

// ---- the index and the cache ---------------------------------------------------

// One record from the cache: `{ uri, cid, value }`, null when there is no such
// record, and it throws when the cache couldn't say.
async function cachedRecord({ did, collection, rkey }) {
  try {
    const r = await getJson(withQuery(FEEDBACK_RECORDS_URL, '/xrpc/com.atproto.repo.getRecord', { repo: did, collection, rkey }))
    if (!r?.value) return null
    return { uri: r.uri || `at://${did}/${collection}/${rkey}`, cid: r.cid || null, value: foreign(r.value), did }
  } catch (e) {
    if (isRecordNotFound(e)) return null
    throw e
  }
}

// The records that link to `target`, one page: `{ rows: [{ did, collection, rkey }], cursor, total }`.
async function linksTo(target, collection, path, { cursor, limit }) {
  const page = await getJson(
    withQuery(FEEDBACK_INDEX_URL, '/links', { target, collection, path, limit: String(limit), ...(cursor ? { cursor } : {}) }),
  )
  const rows = (Array.isArray(page?.linking_records) ? page.linking_records : [])
    .map((r) => ({ did: String(r?.did || ''), collection: String(r?.collection || ''), rkey: String(r?.rkey || '') }))
    .filter((r) => r.did.startsWith('did:') && r.collection === collection && /^[A-Za-z0-9._:~-]{1,512}$/.test(r.rkey))
  return { rows, cursor: page?.cursor || null, total: Number(page?.total) || 0 }
}

// Each row's record. One the cache has no record for is gone (deleted since
// the index heard of it); one it couldn't answer for is `missed`.
async function hydrate(rows) {
  let missed = 0
  const records = await pool(rows, async (row) => {
    try {
      return await cachedRecord(row)
    } catch {
      missed += 1
      return null
    }
  })
  return { records: records.filter(Boolean), missed }
}

/**
 * A page of the board's discussions, newest first, as the index lists them:
 * `{ records, cursor, total, missed }`. `skip`: an account whose own are read
 * elsewhere (yours, from your repo).
 */
export async function readBoardPage(spaceUri, { cursor = null, skip = null } = {}) {
  const page = await linksTo(spaceUri, USERINPUT.discussion, '.space.uri', { cursor, limit: FEEDBACK_PAGE })
  const { records, missed } = await hydrate(page.rows.filter((r) => r.did !== skip))
  return { records, cursor: page.rows.length ? page.cursor : null, total: page.total, missed }
}

/**
 * How many people voted for each of `uris` and how many replies each has:
 * `{ counts: { [uri]: { votes, replies } }, missed }`. One the index couldn't
 * answer for has no count (and is `missed`), never a zero.
 */
export async function readCounts(uris) {
  const counts = {}
  let missed = 0
  await pool([...new Set(uris)], async (uri) => {
    try {
      const all = await getJson(withQuery(FEEDBACK_INDEX_URL, '/links/all', { target: uri }))
      const links = all?.links || {}
      counts[uri] = {
        votes: Number(links[USERINPUT.upvote]?.['.subject.uri']?.distinct_dids) || 0,
        replies: Number(links[USERINPUT.reply]?.['.subject.uri']?.records) || 0,
      }
    } catch {
      missed += 1
    }
  })
  return { counts, missed }
}

/** A discussion's replies from the index: `{ records, missed, capped }`. */
export async function readReplies(subjectUri, { skip = null } = {}) {
  const rows = []
  let cursor = null
  let capped = false
  for (let page = 0; ; page++) {
    const res = await linksTo(subjectUri, USERINPUT.reply, '.subject.uri', { cursor, limit: PAGE })
    rows.push(...res.rows)
    cursor = res.rows.length ? res.cursor : null
    if (!cursor) break
    if (page + 1 >= THREAD_PAGES) {
      capped = true
      break
    }
  }
  const { records, missed } = await hydrate(rows.filter((r) => r.did !== skip))
  return { records, missed, capped }
}

/**
 * One discussion by its address, from its author's own host: `{ uri, cid,
 * value }`, or null when they have no such record. For a page opened cold.
 */
export async function readDiscussion(did, rkey) {
  try {
    const r = await getRecordFromPds(did, USERINPUT.discussion, rkey)
    return { uri: r.uri, cid: r.cid, value: r.value, did }
  } catch (e) {
    if (e?.code === 'RecordNotFound') return null
    throw e
  }
}

// ---- writes ----------------------------------------------------------------------

/** Put `record` at `collection`/`rkey` in your repo: `{ uri, cid, value, did }` as the host answered. */
export async function writeRecord(agent, did, { collection, rkey, record }) {
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
  return { uri: res?.data?.uri || `at://${did}/${collection}/${rkey}`, cid: res?.data?.cid || null, value: record, did }
}

/** Delete one of your records by its address. Gone already is gone. */
export async function removeRecord(agent, did, uri) {
  const at = uriParts(uri)
  if (!at || at.did !== did) throw new Error('Not your record')
  try {
    await agent.com.atproto.repo.deleteRecord({ repo: did, collection: at.collection, rkey: at.rkey })
  } catch (e) {
    if (!isRecordNotFound(e)) throw e
  }
}

// Your own public records, read straight from your host.
//
// A public repo needs no sign-in to read, and its host answers any page, so
// the app asks it itself: a plain GET to the address this session's answer
// gave (oauth-client-backend.js#pds). Through the backend every page would
// cost a check of the session first, and the same question to the same host.
//
//   ownReads(agent)   what reads your own public repo for one load (or one
//                     listing): `com.atproto.repo.listRecords` and
//                     `getRecord`, asked and answered as the agent's are. The
//                     agent itself where there is no address to ask (launched
//                     offline, a backend that doesn't say).
//
// Only a page of the collection asked for, the record asked for, or the
// host's own "there is no such record" is taken from it. Anything else (no
// answer, a page of HTML, a rate limit, a repo it says it doesn't have) is
// asked again through the backend, as is the rest of that load: a read that
// failed is never an empty one.
//
// The records come as they were written, your own, so they don't go through
// utils/foreign.js as other people's do (utils/didResolver.js). Writes, and
// everything in a space, stay with the backend, which holds the keys.
//
// A long list can be read in ranges side by side (`listInRanges`): on most
// hosts a cursor is only the key to go on below, so one can be made up and a
// listing started part way down. That a host's cursors are keys is never
// assumed. The first page is read with no cursor, and it has to be full, go
// down key by key and give its last key as its cursor; every page after it
// has to hold to the same, and each range has to walk down to the very row
// the one below it started with, so that no gap between two can go unseen.
// Where any of it fails, nothing read that way is kept and the list is walked
// a page at a time. Never through the backend, which has a session to check
// and a lock to take for every call.
// Someone else's entries are read the same way (theirEntries.js, `readInRanges`).
//
// Whether a collection has changed can be asked without reading it
// (`rangeMark`): the host's proofs for its lowest and its highest key say so
// from the repo's own tree (utils/repoRange.js), about 10 KB for one of any
// length. Never through the backend, and an answer that isn't one is none.
//
// A session that ended isn't noticed by a read that carries none. A load
// that isn't the launch's asks about it beside its reads (`sessionStands`),
// and drops them when it has.
import { isRecordNotFound } from '../utils/recordNotFound.js'
import { EDGES, repoRange } from '../utils/repoRange.js'
import { deterministicRkey } from '../utils/tid.js'

const LIST = 'com.atproto.repo.listRecords'
const GET = 'com.atproto.repo.getRecord'
const PROOF = 'com.atproto.sync.getRecord'
// How long the host may take to begin an answer, and then to send the rest of
// it: a dozen pages side by side share the line, and on a slow one each can be
// a long time on its way. The backend is asked after that, and it has its own
// ways to give up.
const ANSWER_TIMEOUT_MS = 10 * 1000
const BODY_TIMEOUT_MS = 30 * 1000

export const ownReads = (agent) => (typeof agent?.ownReads === 'function' ? agent.ownReads() : agent)

/**
 * Reads asked for before the address is known (a launch whose session check is
 * still out, oauth-client-backend.js#settled): each waits for `known()`, which
 * resolves to what answers them, asked once for all of them.
 */
export function readsWhenKnown(known) {
  let reads = null
  const then = async (fn) => fn(await (reads ||= known()))
  const repo = (method) => (params) => then((r) => r.com.atproto.repo[method](params))
  return {
    com: { atproto: { repo: { listRecords: repo('listRecords'), getRecord: repo('getRecord') } } },
    // As a caller reads an agent that has none of them: no ranges, and no doubt.
    listInRanges: (params, cuts) => then((r) => r.listInRanges?.(params, cuts) ?? null),
    rangeMark: (collection) => then((r) => r.rangeMark?.(collection) ?? null),
    sessionStands: () => then((r) => r.sessionStands?.() ?? true),
  }
}

const isObject = (v) => !!v && typeof v === 'object' && !Array.isArray(v)

/** Is this a page of the collection that was asked for? */
export const isPageOf = (data, { repo, collection }) =>
  Array.isArray(data?.records) &&
  data.records.every((r) => String(r?.uri).startsWith(`at://${repo}/${collection}/`) && isObject(r.value)) &&
  (data.cursor == null || typeof data.cursor === 'string')

// Is this the page, or the record, that was asked for?
const ANSWERS = {
  [LIST]: isPageOf,
  [GET]: (data, { repo, collection, rkey }) => data?.uri === `at://${repo}/${collection}/${rkey}` && isObject(data.value),
}

const keysOf = (page) => page.records.map((r) => r.uri.slice(r.uri.lastIndexOf('/') + 1))
const goesDown = (keys) => keys.every((k, i) => !i || k < keys[i - 1])

// One plain GET, no header of ours (one would cost a question to the host
// before each) and nothing kept: `{ ok, status, data }`, or a throw.
const asJson = (res) => res.json()
const asBytes = async (res) => (res.ok ? new Uint8Array(await res.arrayBuffer()) : null)
async function ask(pds, method, params, read = asJson) {
  const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
  const within = (ms) => (ctrl ? setTimeout(() => ctrl.abort(), ms) : null)
  let timer = within(ANSWER_TIMEOUT_MS)
  try {
    const query = new URLSearchParams(Object.entries(params).filter(([, v]) => v != null))
    const res = await fetch(`${pds}/xrpc/${method}?${query}`, { cache: 'no-store', ...(ctrl ? { signal: ctrl.signal } : {}) })
    clearTimeout(timer)
    timer = within(BODY_TIMEOUT_MS)
    return { ok: res.ok, status: res.status, data: await read(res) }
  } finally {
    clearTimeout(timer)
  }
}

/**
 * One collection, newest key first, in ranges: `{ records }`, the whole of
 * it; `{ records, cursor }`, its first page, to go on from there a page at
 * a time; or null, to start again that way. `readPage(params)` is a page of it
 * as its host sent it, or null for anything that isn't one. `cuts(keys)`, given
 * the first page's, resolves to the keys to start the ranges below, in any
 * order, asked for only when there is more than a page.
 */
export async function readInRanges(readPage, params, cuts) {
  const first = await readPage(params)
  if (!first) return null
  const keys = keysOf(first)
  const last = keys.at(-1)
  if (keys.length < params.limit || !goesDown(keys) || first.cursor !== last) return first
  const starts = [last, ...[...new Set(await cuts(keys))].filter((c) => c < last).sort().reverse()]
  let whole = true
  // From below `from` down to `floor`: its rows, the first key it met, and
  // the first one under the floor (null: the list ended above it).
  const walk = async (from, floor) => {
    const range = { records: [], top: undefined, under: null }
    for (let cursor = from; whole; ) {
      const page = await readPage({ ...params, cursor })
      const found = page && keysOf(page)
      if (!page || !goesDown([cursor, ...found]) || (page.cursor != null && page.cursor !== found.at(-1))) break
      if (range.top === undefined) range.top = found[0] ?? null
      const under = found.findIndex((k) => k < floor)
      range.records.push(...(under < 0 ? page.records : page.records.slice(0, under)))
      if (under >= 0) return { ...range, under: found[under] }
      if (!found.length || !page.cursor) return range
      cursor = page.cursor
    }
    whole = false
    return range
  }
  const ranges = await Promise.all(starts.map((from, i) => walk(from, starts[i + 1] ?? '')))
  if (!whole || ranges.some((r, i) => i > 0 && r.top !== ranges[i - 1].under)) return null
  return { records: [...first.records, ...ranges.flatMap((r) => r.records)] }
}

/**
 * A reader of `did`'s public repo at `pds`, for one load. `proxied` is the
 * agent's own `com.atproto.repo`; `signedIn()` whether the app is still in
 * that account (the backend would refuse the read when it isn't);
 * `sessionStands()` resolves false when this session was refused.
 */
export function ownRepoReader({ pds, did, proxied, signedIn, sessionStands }) {
  let direct = true
  // The host's answer; null, and it is not asked again, when that isn't one.
  const straight = async (method, params) => {
    if (!direct || params?.repo !== did) return null
    if (!signedIn()) throw new Error('Not authenticated')
    const answer = await ask(pds, method, params).catch(() => null)
    if (answer?.ok && ANSWERS[method](answer.data, params)) return answer.data
    const { error: code, message } = answer?.data || {}
    if (method === GET && answer && !answer.ok && isRecordNotFound({ code, message })) {
      throw Object.assign(new Error(String(message || code)), { code: 'RecordNotFound', status: answer.status })
    }
    direct = false
    return null
  }
  const read = (method, viaBackend) => async (params) => {
    const data = await straight(method, params)
    return data ? { data } : viaBackend(params)
  }

  /** One collection of it, whole, in ranges (`readInRanges`). */
  const listInRanges = (params, cuts) => readInRanges((page) => straight(LIST, page), params, cuts)

  /**
   * What the repo holds under `collection` now, without reading it: `{ rev,
   * mark }`, the repo's revision and a text that is the same only while every
   * record of the collection is. Null when the host doesn't say, or something
   * was written between its two answers.
   */
  const rangeMark = async (collection) => {
    if (!signedIn()) return null
    try {
      const proof = async (rkey) => (await ask(pds, PROOF, { did, collection, rkey }, asBytes)).data
      const range = repoRange(await Promise.all(EDGES.map(proof)), did, collection)
      return range && { rev: range.rev, mark: await deterministicRkey(range.held.join('\n')) }
    } catch {
      return null
    }
  }

  return {
    com: { atproto: { repo: { listRecords: read(LIST, proxied.listRecords), getRecord: read(GET, proxied.getRecord) } } },
    listInRanges,
    rangeMark,
    sessionStands,
  }
}

// The feedback board (D-61), as this session has read it. Network only and
// in memory: nothing of it is kept on the device (the records are in people's
// own repos, and a page reads them when it opens). Keyed by the account, so a
// switch reads its own votes, and another account's read is let go.
//
//   useFeedbackState()          the account's entry (EMPTY signed out)
//   loadFeedback(opts)          read the board (again with { force: true })
//   loadMoreFeedback()          the next page of other people's
//   loadFeedbackItem(did, rkey) one discussion by its address, where the
//                               pages read so far don't hold it
//   loadThread(uri, opts)       a discussion's replies
//   sendFeedback … removeModerator   every write: the record is built by
//                               utils/feedback.js, sent by
//                               services/feedbackService.js, and what the
//                               host answered is laid into the state, so the
//                               page shows it before any index has heard
//
// Architecture rule 9: a read that failed is 'error' (or 'offline') with
// nothing held, or leaves what was held and `partial`, never an empty board.
// Rule 17: every read and write asks deletionStore#mayWrite first and again
// after it waited. Rule 23: nothing here goes through the outbox.
import { useSyncExternalStore } from 'react'
import { FEEDBACK_OWNER_DID, FEEDBACK_SPACE_RKEY, USERINPUT } from '../constants/feedback.js'
import * as svc from '../services/feedbackService.js'
import {
  COUNT_GRACE_MS,
  discussionRecord,
  editedDiscussion,
  kindsOf,
  lockRecord,
  markRecord,
  memberRecord,
  moderatorsOf,
  replyRecord,
  shownCounts,
  spaceRecord,
  statusRecord,
  uriParts,
  voteRecord,
} from '../utils/feedback.js'
import { generateTid } from '../utils/tid.js'
import { mayWrite } from './deletionStore.js'
import { networkAccount } from './trackerStore.js'

const listeners = new Set()
let state = {}
const inflight = new Map() // did → { run }, the newest read of the board
const voting = new Set() // `${did} ${uri}`: a vote on its way

export const EMPTY = Object.freeze({
  status: 'idle', // idle · loading · ready · error · offline
  space: undefined, // undefined: not read · null: its owner hasn't made it · { uri, cid, value }
  mod: null, // services/feedbackService.js#readModeration's answer
  indexed: [], // other people's discussions, as the index listed them
  cursor: null,
  total: 0,
  own: null, // { discussions, replies, votes }, from your own repo
  counts: {}, // { [uri]: { votes, replies } }, the index's
  overlay: {}, // { [uri]: { votes?, replies?, until } }, what this device did since
  extra: {}, // { [uri]: { status, record } }, discussions opened by their address
  threads: {}, // { [uri]: { status, records, partial, capped } }
  partial: false,
  refreshing: false,
  loadingMore: false,
  error: null,
  loadedAt: null,
})

function emit() {
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
const entryOf = (did) => state[did] || EMPTY
function set(did, patch) {
  const cur = entryOf(did)
  state = { ...state, [did]: { ...cur, ...(typeof patch === 'function' ? patch(cur) : patch) } }
  emit()
}

const isOnline = () => typeof navigator === 'undefined' || navigator.onLine !== false
/** Still the account signed in, and not one being deleted. */
const stillHere = (did) => networkAccount()?.did === did && mayWrite(did)
const signedOut = () => Object.assign(new Error('Signed out'), { code: 'OAUTH_SESSION_MISSING' })
const offlineError = () => Object.assign(new Error('Offline'), { code: 'OFFLINE' })

// The account a read or a write is for, or null signed out and for one being
// deleted. What was read for any other account is let go here: nothing
// outside this file has to remember to reset it (the shell never imports
// this store, so it stays out of the first chunk).
function account() {
  const acct = networkAccount()
  const here = acct && mayWrite(acct.did) ? acct : null
  const keys = Object.keys(state)
  if (keys.some((k) => k !== here?.did)) {
    state = here && state[here.did] ? { [here.did]: state[here.did] } : {}
    for (const k of [...inflight.keys()]) if (k !== here?.did) inflight.delete(k)
  }
  return here
}

// ---- reads -----------------------------------------------------------------------

/**
 * Read the board: its record, who moderates and what they decided, what you
 * sent and voted for, the newest page of everyone else's, and the counts.
 * Shared while one is running; `force` reads again. Only the newest read for
 * the account signed in keeps what it read.
 */
export function loadFeedback({ force = false } = {}) {
  const acct = account()
  if (!acct) return Promise.resolve(null)
  const { did, agent } = acct
  const cur = state[did]
  if (!force && cur?.status === 'ready') return Promise.resolve(cur)
  if (!force && inflight.has(did)) return inflight.get(did).run
  const held = cur?.space !== undefined
  if (!isOnline()) {
    set(did, { status: held ? 'ready' : 'offline', refreshing: false })
    return Promise.resolve(state[did])
  }
  set(did, { status: held ? 'ready' : 'loading', refreshing: true, error: null })
  const read = {}
  const current = () => inflight.get(did) === read && stillHere(did)
  read.run = (async () => {
    const space = await svc.readSpace()
    if (!current()) return state[did] || null
    if (!space) {
      set(did, { ...EMPTY, status: 'ready', space: null, loadedAt: Date.now() })
      return state[did]
    }
    const [mod, own, page] = await Promise.all([
      svc.readModeration({ agent, me: did, spaceUri: space.uri }),
      svc.readOwn(agent, did),
      svc.readBoardPage(space.uri, { skip: did }),
    ])
    const mine = own.discussions.filter((r) => r.value?.space?.uri === space.uri)
    const { counts, missed } = await svc.readCounts([...page.records, ...mine].map((r) => r.uri))
    if (!current()) return state[did] || null
    set(did, (was) => ({
      status: 'ready',
      space,
      mod,
      own,
      indexed: page.records,
      cursor: page.cursor,
      total: page.total,
      counts: { ...was.counts, ...counts },
      partial: !!mod.partial || page.missed > 0 || missed > 0,
      refreshing: false,
      error: null,
      loadedAt: Date.now(),
    }))
    return state[did]
  })()
    .catch((error) => {
      if (!current()) return state[did] || null
      // What was read before stays, and says it is behind; nothing read is an
      // error, never an empty board.
      set(did, { status: held ? 'ready' : isOnline() ? 'error' : 'offline', error, refreshing: false, ...(held ? { partial: true } : {}) })
      return state[did]
    })
    .finally(() => {
      if (inflight.get(did) === read) inflight.delete(did)
    })
  inflight.set(did, read)
  return read.run
}

/** The next page of other people's discussions, with their counts. */
export async function loadMoreFeedback() {
  const acct = account()
  if (!acct) return null
  const { did } = acct
  const cur = entryOf(did)
  if (cur.status !== 'ready' || !cur.space || !cur.cursor || cur.loadingMore) return cur
  set(did, { loadingMore: true })
  try {
    const page = await svc.readBoardPage(cur.space.uri, { cursor: cur.cursor, skip: did })
    const { counts, missed } = await svc.readCounts(page.records.map((r) => r.uri))
    if (!stillHere(did)) return null
    set(did, (was) => {
      const have = new Set(was.indexed.map((r) => r.uri))
      return {
        indexed: [...was.indexed, ...page.records.filter((r) => !have.has(r.uri))],
        cursor: page.cursor,
        total: page.total,
        counts: { ...was.counts, ...counts },
        partial: was.partial || page.missed > 0 || missed > 0,
        loadingMore: false,
      }
    })
  } catch {
    if (stillHere(did)) set(did, { loadingMore: false, partial: true })
  }
  return state[did] || null
}

/** Every discussion record held, whichever read brought it. */
function heldRecords(entry) {
  const extra = Object.values(entry.extra || {})
    .map((e) => e?.record)
    .filter(Boolean)
  return [...(entry.own?.discussions || []), ...entry.indexed, ...extra]
}
const findDiscussion = (entry, uri) => heldRecords(entry).find((r) => r.uri === uri) || null

/**
 * One discussion by its address (a page opened on it), once the board is
 * read: already held, or read from its author's own host. `extra[uri]` says
 * how that went: 'loading', 'ready', 'missing' (they have no such record) or
 * 'error'. Yours are whole in `own`, so one of yours not there is missing.
 */
export async function loadFeedbackItem(authorDid, rkey, { force = false } = {}) {
  const board = await loadFeedback()
  const acct = account()
  if (!acct || !board || board.status !== 'ready' || !board.space) return null
  const { did } = acct
  const uri = `at://${authorDid}/${USERINPUT.discussion}/${rkey}`
  const cur = entryOf(did)
  const known = cur.extra[uri]
  if (!force && (known?.status === 'loading' || known?.status === 'ready' || known?.status === 'missing')) return known
  if (!force && (cur.indexed.some((r) => r.uri === uri) || (cur.own?.discussions || []).some((r) => r.uri === uri))) return { status: 'ready' }
  const put = (row) => set(did, (was) => ({ extra: { ...was.extra, [uri]: row } }))
  if (authorDid === did) {
    put({ status: 'missing', record: null })
    return state[did].extra[uri]
  }
  put({ status: 'loading', record: known?.record || null })
  try {
    const record = await svc.readDiscussion(authorDid, rkey)
    const ours = record && record.value?.space?.uri === cur.space.uri
    const { counts } = ours ? await svc.readCounts([uri]) : { counts: {} }
    if (!stillHere(did)) return null
    set(did, (was) => ({
      extra: { ...was.extra, [uri]: ours ? { status: 'ready', record } : { status: 'missing', record: null } },
      counts: { ...was.counts, ...counts },
    }))
  } catch {
    if (stillHere(did)) put({ status: 'error', record: null })
  }
  return state[did]?.extra[uri] || null
}

/** A discussion's replies, other people's from the index (yours are in `own`). */
export async function loadThread(uri, { force = false } = {}) {
  const acct = account()
  if (!acct) return null
  const { did } = acct
  const known = entryOf(did).threads[uri]
  if (!force && (known?.status === 'ready' || known?.status === 'loading')) return known
  const put = (row) => set(did, (was) => ({ threads: { ...was.threads, [uri]: { ...(was.threads[uri] || {}), ...row } } }))
  if (!isOnline()) {
    put({ status: known?.records ? 'ready' : 'offline' })
    return state[did].threads[uri]
  }
  put({ status: known?.records ? 'ready' : 'loading', refreshing: true })
  try {
    const res = await svc.readReplies(uri, { skip: did })
    if (!stillHere(did)) return null
    put({ status: 'ready', records: res.records, partial: res.missed > 0, capped: res.capped, refreshing: false })
  } catch {
    if (!stillHere(did)) return null
    put({ status: known?.records ? 'ready' : isOnline() ? 'error' : 'offline', refreshing: false })
  }
  return state[did]?.threads[uri] || null
}

// ---- writes ----------------------------------------------------------------------

// One write: `{ ok: true, … }` with what `fn` answered, or `{ ok: false, error }`.
// Nothing is sent offline (a write here is never queued), nor for an account
// on its way out.
async function act(fn) {
  const acct = account()
  if (!acct) return { ok: false, error: signedOut() }
  if (!isOnline()) return { ok: false, error: offlineError() }
  try {
    return { ok: true, ...((await fn(acct)) || {}) }
  } catch (error) {
    return { ok: false, error }
  }
}

const until = () => Date.now() + COUNT_GRACE_MS
// A count as it is shown now, moved by what this device just did.
function bump(entry, uri, { votes = 0, replies = 0 }) {
  const shown = shownCounts(entry.counts[uri], entry.overlay[uri])
  return { ...entry.overlay, [uri]: { votes: Math.max(0, shown.votes + votes), replies: Math.max(0, shown.replies + replies), until: until() } }
}
const ownWith = (entry, key, fn) => ({ ...(entry.own || { discussions: [], replies: [], votes: [] }), [key]: fn(entry.own?.[key] || []) })
const modWith = (entry, key, fn) => ({ ...(entry.mod || { members: [], moderators: [FEEDBACK_OWNER_DID], statuses: [], pins: [], hides: [], locks: [] }), [key]: fn(entry.mod?.[key] || []) })

/** Send new feedback, and your own vote for it. Resolves `{ ok, uri }`. */
export function sendFeedback(draft) {
  return act(async ({ agent, did }) => {
    const cur = entryOf(did)
    if (!cur.space) throw new Error('The board is not open')
    const rkey = generateTid()
    const record = discussionRecord(draft, { space: cur.space, kinds: kindsOf(cur.space) })
    const written = await svc.writeRecord(agent, did, { collection: USERINPUT.discussion, rkey, record })
    if (!stillHere(did)) return { uri: written.uri }
    set(did, (was) => ({
      own: ownWith(was, 'discussions', (list) => [written, ...list]),
      overlay: { ...was.overlay, [written.uri]: { votes: 0, replies: 0, until: until() } },
    }))
    // Whoever sends it is for it. Left for them to press when it doesn't land.
    try {
      const vote = await svc.writeRecord(agent, did, { collection: USERINPUT.upvote, rkey, record: voteRecord(written) })
      if (stillHere(did)) set(did, (was) => ({ own: ownWith(was, 'votes', (list) => [vote, ...list]), overlay: bump(was, written.uri, { votes: 1 }) }))
    } catch {
      /* best effort */
    }
    return { uri: written.uri }
  })
}

/** Save an edit to your own feedback, over the record as your host has it. */
export function saveFeedback(uri, draft) {
  return act(async ({ agent, did }) => {
    const cur = entryOf(did)
    const held = (cur.own?.discussions || []).find((r) => r.uri === uri)
    const at = uriParts(uri)
    if (!held || !at || at.did !== did) throw new Error('Not your feedback')
    const record = editedDiscussion(held.value, draft, { kinds: kindsOf(cur.space) })
    const written = await svc.writeRecord(agent, did, { collection: USERINPUT.discussion, rkey: at.rkey, record })
    if (stillHere(did)) set(did, (was) => ({ own: ownWith(was, 'discussions', (list) => list.map((r) => (r.uri === uri ? written : r))) }))
    return { uri }
  })
}

/** Delete your own feedback, and your vote for it. */
export function deleteFeedback(uri) {
  return act(async ({ agent, did }) => {
    await svc.removeRecord(agent, did, uri)
    const vote = (entryOf(did).own?.votes || []).find((r) => r.value?.subject?.uri === uri)
    if (vote) await svc.removeRecord(agent, did, vote.uri).catch(() => {})
    if (stillHere(did)) {
      set(did, (was) => ({
        own: { ...ownWith(was, 'discussions', (list) => list.filter((r) => r.uri !== uri)), votes: (was.own?.votes || []).filter((r) => r.value?.subject?.uri !== uri) },
      }))
    }
  })
}

/**
 * Vote for a discussion, or take your vote back. Shown at once and put back
 * when the write fails. A second press while one is on its way is ignored.
 */
export function toggleVote(uri) {
  return act(async ({ agent, did }) => {
    const key = `${did} ${uri}`
    if (voting.has(key)) return { ignored: true }
    const cur = entryOf(did)
    const subject = findDiscussion(cur, uri)
    if (!subject || !cur.own) throw new Error('Not read yet')
    const mine = cur.own.votes.find((r) => r.value?.subject?.uri === uri) || null
    const rkey = uriParts(uri).rkey
    const placeholder = { uri: `at://${did}/${USERINPUT.upvote}/${rkey}`, cid: null, value: voteRecord(subject), did }
    voting.add(key)
    set(did, (was) => ({
      own: ownWith(was, 'votes', (list) => (mine ? list.filter((r) => r !== mine) : [placeholder, ...list])),
      overlay: bump(was, uri, { votes: mine ? -1 : 1 }),
    }))
    try {
      if (mine) await svc.removeRecord(agent, did, mine.uri)
      else {
        const written = await svc.writeRecord(agent, did, { collection: USERINPUT.upvote, rkey, record: placeholder.value })
        if (stillHere(did)) set(did, (was) => ({ own: ownWith(was, 'votes', (list) => list.map((r) => (r === placeholder ? written : r))) }))
      }
      return { voted: !mine }
    } catch (error) {
      if (stillHere(did)) {
        set(did, (was) => ({
          own: ownWith(was, 'votes', (list) => (mine ? [mine, ...list] : list.filter((r) => r !== placeholder))),
          overlay: bump(was, uri, { votes: mine ? 1 : -1 }),
        }))
      }
      throw error
    } finally {
      voting.delete(key)
    }
  })
}

/** Reply to a discussion. Resolves `{ ok, uri }`. */
export function sendReply(subjectUri, body) {
  return act(async ({ agent, did }) => {
    const subject = findDiscussion(entryOf(did), subjectUri)
    if (!subject) throw new Error('Not read yet')
    const written = await svc.writeRecord(agent, did, { collection: USERINPUT.reply, rkey: generateTid(), record: replyRecord({ subject, body }) })
    if (stillHere(did)) set(did, (was) => ({ own: ownWith(was, 'replies', (list) => [...list, written]), overlay: bump(was, subjectUri, { replies: 1 }) }))
    return { uri: written.uri }
  })
}

/** Delete one of your replies. Resolves `{ ok, record }`: what `restoreReply` puts back. */
export function deleteReply(uri) {
  return act(async ({ agent, did }) => {
    const record = (entryOf(did).own?.replies || []).find((r) => r.uri === uri)
    if (!record) throw new Error('Not your reply')
    await svc.removeRecord(agent, did, uri)
    if (stillHere(did)) set(did, (was) => ({ own: ownWith(was, 'replies', (list) => list.filter((r) => r.uri !== uri)), overlay: bump(was, record.value?.subject?.uri, { replies: -1 }) }))
    return { record }
  })
}

/** Undo a deleted reply: the same record at the same key. */
export function restoreReply(record) {
  return act(async ({ agent, did }) => {
    const at = uriParts(record?.uri)
    if (!at || at.did !== did) throw new Error('Not your reply')
    const written = await svc.writeRecord(agent, did, { collection: USERINPUT.reply, rkey: at.rkey, record: record.value })
    if (stillHere(did)) set(did, (was) => ({ own: ownWith(was, 'replies', (list) => [...list.filter((r) => r.uri !== written.uri), written]), overlay: bump(was, record.value?.subject?.uri, { replies: 1 }) }))
  })
}

// Anything a moderation record can be about: a discussion, or a reply read in a thread.
function findSubject(entry, uri) {
  const found = findDiscussion(entry, uri)
  if (found) return found
  for (const r of entry.own?.replies || []) if (r.uri === uri) return r
  for (const t of Object.values(entry.threads || {})) for (const r of t?.records || []) if (r.uri === uri) return r
  return null
}
const moderates = (entry, did) => did === FEEDBACK_OWNER_DID || (entry.mod?.moderators || []).includes(did)
const notModerator = () => Object.assign(new Error('Not a moderator'), { code: 'NOT_MODERATOR' })

/** Set a discussion's status (a moderator's). Resolves `{ ok, uri }`, the status record's, for `takeBackStatus`. */
export function setStatus(subjectUri, stateValue, note = '') {
  return act(async ({ agent, did }) => {
    const cur = entryOf(did)
    if (!moderates(cur, did)) throw notModerator()
    const subject = findDiscussion(cur, subjectUri)
    if (!subject) throw new Error('Not read yet')
    const record = statusRecord({ subject, state: stateValue, note })
    const written = await svc.writeRecord(agent, did, { collection: USERINPUT.status, rkey: generateTid(), record })
    if (stillHere(did)) set(did, (was) => ({ mod: modWith(was, 'statuses', (list) => [...list, written]) }))
    return { uri: written.uri }
  })
}

/** Undo a status just set: its record is deleted, and the one before stands. */
export function takeBackStatus(statusUri) {
  return act(async ({ agent, did }) => {
    await svc.removeRecord(agent, did, statusUri)
    if (stillHere(did)) set(did, (was) => ({ mod: modWith(was, 'statuses', (list) => list.filter((r) => r.uri !== statusUri)) }))
  })
}

const MARKS = Object.freeze({
  pin: { key: 'pins', collection: USERINPUT.pin },
  hide: { key: 'hides', collection: USERINPUT.hide },
  lock: { key: 'locks', collection: USERINPUT.lock },
})

/**
 * Pin, hide or close replies (`kind`: 'pin', 'hide', 'lock'), or take your
 * own such record back (`on` false). Another moderator's is theirs to delete.
 */
export function setMark(kind, subjectUri, on) {
  return act(async ({ agent, did }) => {
    const cur = entryOf(did)
    const mark = MARKS[kind]
    if (!mark || !cur.space) throw new Error('Unknown mark')
    if (!moderates(cur, did)) throw notModerator()
    if (!on) {
      const mine = (cur.mod?.[mark.key] || []).filter((r) => r.did === did && r.value?.subject?.uri === subjectUri)
      for (const r of mine) await svc.removeRecord(agent, did, r.uri)
      if (stillHere(did)) set(did, (was) => ({ mod: modWith(was, mark.key, (list) => list.filter((r) => !mine.some((m) => m.uri === r.uri))) }))
      return {}
    }
    const subject = findSubject(cur, subjectUri)
    if (!subject) throw new Error('Not read yet')
    const record = kind === 'lock' ? lockRecord({ subject }) : markRecord(kind, { space: cur.space, subject })
    const written = await svc.writeRecord(agent, did, { collection: mark.collection, rkey: generateTid(), record })
    if (stillHere(did)) set(did, (was) => ({ mod: modWith(was, mark.key, (list) => [...list, written]) }))
    return {}
  })
}

const notOwner = () => Object.assign(new Error('Not the owner'), { code: 'NOT_OWNER' })

/** The owner's first visit: write the board's record, then read the board. */
export function setUpBoard() {
  return act(async ({ agent, did }) => {
    if (did !== FEEDBACK_OWNER_DID) throw notOwner()
    const written = await svc.writeRecord(agent, did, { collection: USERINPUT.space, rkey: FEEDBACK_SPACE_RKEY, record: spaceRecord() })
    if (!stillHere(did)) return {}
    set(did, { ...EMPTY, status: 'ready', space: { uri: written.uri, cid: written.cid, value: written.value }, loadedAt: Date.now() })
    await loadFeedback({ force: true })
    return {}
  })
}

/** Name a moderator (the owner's). What they decided before is read behind it. */
export function addModerator(subjectDid) {
  return act(async ({ agent, did }) => {
    const cur = entryOf(did)
    if (did !== FEEDBACK_OWNER_DID) throw notOwner()
    if (!cur.space) throw new Error('The board is not open')
    const written = await svc.writeRecord(agent, did, { collection: USERINPUT.member, rkey: generateTid(), record: memberRecord({ space: cur.space, did: subjectDid }) })
    if (stillHere(did)) {
      set(did, (was) => {
        const mod = modWith(was, 'members', (list) => [...list, written])
        return { mod: { ...mod, moderators: moderatorsOf(FEEDBACK_OWNER_DID, mod.members, was.space.uri) } }
      })
      loadFeedback({ force: true })
    }
    return {}
  })
}

/** Take a moderator's name back: every member record of yours that names them here. */
export function removeModerator(subjectDid) {
  return act(async ({ agent, did }) => {
    const cur = entryOf(did)
    if (did !== FEEDBACK_OWNER_DID) throw notOwner()
    const mine = (cur.mod?.members || []).filter((r) => r.value?.subject === subjectDid && r.value?.space?.uri === cur.space?.uri)
    for (const r of mine) await svc.removeRecord(agent, did, r.uri)
    if (stillHere(did)) {
      set(did, (was) => {
        const mod = modWith(was, 'members', (list) => list.filter((r) => !mine.some((m) => m.uri === r.uri)))
        return { mod: { ...mod, moderators: moderatorsOf(FEEDBACK_OWNER_DID, mod.members, was.space?.uri) } }
      })
    }
    return {}
  })
}

// ---- the hook and the reset ------------------------------------------------------

// Only ever the entry of the account signed in: one read for another is
// never shown, and is let go the next time anything is asked (account()).
function snapshot() {
  const acct = networkAccount()
  return acct ? entryOf(acct.did) : EMPTY
}

/** The board as read for the account signed in (EMPTY signed out). */
export function useFeedbackState() {
  return useSyncExternalStore(subscribe, snapshot, () => EMPTY)
}

/** The same, outside React (the checks). */
export const getFeedbackState = snapshot

/** Forget everything read (the checks). */
export function resetFeedback() {
  state = {}
  inflight.clear()
  voting.clear()
  emit()
}

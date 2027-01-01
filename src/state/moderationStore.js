// What a moderator's page holds this session (D-61; docs/MODERATION.md §4):
// the queue as the server last gave it, and what was done since. In memory
// only: reports and a moderator's actions are never written to this device,
// so there is no key here for a sign-out or Delete account to clear.
//
// For one account at a time, a moderator (`useAuth().moderator`); for anyone
// else it holds nothing and asks nothing. Whatever reads or acts asks
// `mayWrite(did)` first and again after it waited (architecture rule 17).
//
//   ensureModeration(client, did)      read the queue once, and again after a failure
//   refreshModeration(client, did)     read it again
//   applyChoice(client, did, choice, target)   a menu's choice → { ok, key, action, error }
//   liftAction(client, did, id, { reopen })    undo one → { ok, action, error }
//   useModerationState()               { status, reports, standing, log, excerpts, index, touched }
//
// `touched` is when this moderator last acted on each account this session
// (Map did → a time on this device): hooks/useModerated.js asks the index
// again about anything of theirs it was told before that.
//
// `status` is 'idle' | 'loading' | 'ready' | 'error'. A failed read keeps what
// was held and says it failed: an empty queue is only ever a whole answer.
import { useSyncExternalStore } from 'react'
import { mayWrite } from './deletionStore.js'
import { loadQueue, moderate } from '../services/moderationService.js'
import { EMPTY_STANDING, moderationSubject, standingIndex } from '../utils/moderator.js'

const EMPTY = Object.freeze({ did: null, status: 'idle', reports: [], standing: [], log: [], excerpts: {}, index: EMPTY_STANDING, touched: new Map(), error: null, loadedAt: 0 })

let snap = EMPTY
let reading = null
const listeners = new Set()
function emit(next) {
  snap = next
  listeners.forEach((l) => l())
}
const subscribe = (l) => {
  listeners.add(l)
  return () => listeners.delete(l)
}
export const getModerationState = () => snap
export const useModerationState = () => useSyncExternalStore(subscribe, getModerationState, getModerationState)

/** Forget everything (a sign-out, a switch of account). */
export function resetModeration() {
  reading = null
  if (snap !== EMPTY) emit(EMPTY)
}

function bind(did) {
  if (snap.did !== did) {
    reading = null
    snap = { ...EMPTY, did }
  }
}

/** Read the queue again. → true when it answered. */
export function refreshModeration(client, did) {
  if (!did || !mayWrite(did)) return Promise.resolve(false)
  bind(did)
  if (reading) return reading
  emit({ ...snap, status: snap.loadedAt ? snap.status : 'loading', error: null })
  const mine = loadQueue(client)
    .then((q) => {
      if (snap.did !== did || !mayWrite(did)) return false
      emit({ ...snap, status: 'ready', ...q, index: standingIndex(q.standing), error: null, loadedAt: Date.now() })
      return true
    })
    .catch((error) => {
      if (snap.did === did) emit({ ...snap, status: snap.loadedAt ? 'ready' : 'error', error })
      return false
    })
    .finally(() => {
      if (reading === mine) reading = null
    })
  reading = mine
  return mine
}

/** Read it once a session; after a failure, the next call reads again. */
export function ensureModeration(client, did) {
  if (!did) return Promise.resolve(false)
  if (snap.did === did && (snap.loadedAt || reading)) return reading || Promise.resolve(true)
  return refreshModeration(client, did)
}

const same = (a, b) => a.id === b.id
function withAction(action) {
  if (!action) return snap
  const log = [action, ...snap.log.filter((a) => !same(a, action))]
  let standing = snap.standing.filter((a) => !same(a, action))
  if (!action.liftedAt && action.action !== 'dismiss') {
    // An account has one level: a limit or a stop takes the other's place.
    if (action.action !== 'hide') standing = standing.filter((a) => a.action === 'hide' || a.did !== action.did)
    standing = [action, ...standing]
  }
  return { ...snap, log, standing, index: standingIndex(standing) }
}

// The reports an action answered leave the queue; a stop answers everything
// about the account (sql/038).
function withoutReports(state, action) {
  if (!action || action.liftedAt) return state
  const gone = (r) => {
    if (action.action === 'stop') return r.did === action.did
    if (action.uri) return r.uri === action.uri
    return r.type === 'account' && r.did === action.did
  }
  const reports = state.reports.filter((r) => !gone(r))
  return reports.length === state.reports.length ? state : { ...state, reports }
}

async function send(client, did, body) {
  if (!did || !mayWrite(did)) return { ok: false, error: Object.assign(new Error('Not now.'), { status: 401 }) }
  bind(did)
  try {
    const { action, already } = await moderate(client, body)
    if (snap.did !== did || !mayWrite(did)) return { ok: false, error: Object.assign(new Error('Not now.'), { status: 401 }) }
    if (action) {
      const next = withoutReports(withAction(action), action)
      // A new Map each time: the snapshot is never edited in place.
      emit({ ...next, touched: action.did ? new Map(next.touched).set(action.did, Date.now()) : next.touched })
    }
    return { ok: true, action, already }
  } catch (error) {
    return { ok: false, error }
  }
}

/**
 * A menu's choice (utils/moderator.js#moderatorChoices) on a target:
 * `choice.action` does it, `choice.lift` undoes the standing action of that id.
 */
export function applyChoice(client, did, choice, target, { note = null } = {}) {
  if (choice?.lift != null) return liftAction(client, did, choice.lift)
  const subject = moderationSubject(choice?.action === 'hide' || choice?.action === 'dismiss' ? target : { ...target, type: 'account', uri: null })
  if (!subject || !choice?.action) return Promise.resolve({ ok: false, error: new Error('Nothing to do.') })
  return send(client, did, { action: choice.action, subject, ...(note ? { note } : {}) })
}

/** Undo an action by its id; `reopen` puts the reports it closed back in the queue. */
export async function liftAction(client, did, id, { reopen = false } = {}) {
  const res = await send(client, did, { action: 'lift', id, reopen })
  // Reports put back are the server's to list: read the queue again.
  if (res.ok && reopen) refreshModeration(client, did)
  return res
}

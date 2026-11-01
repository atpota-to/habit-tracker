// Connectivity + sync status for the header indicator. The online flag
// follows the browser's events from load (below), signed in or out.
import { useSyncExternalStore } from 'react'

// `waited`: changes have been waiting to sync (or a flush running) for
// WAIT_MS without a break. A page's sync pill draws the online words only
// then (app/SyncStatus.jsx), so a write that lands in a moment draws nothing.
// Kept here rather than per placement, so a page that mounts mid-wait knows.
export const WAIT_MS = 3000

// `held`: private changes (writes into a space) the outbox keeps but this
// session can't save. They are not in `pending`, which counts what will
// sync by itself. `heldWhy` says why, as counts by code (trackerStore's
// space lane): 'not-granted' and 'scope' (this sign-in doesn't cover them:
// a new sign-in can), 'closed' (their group is closed to you: not a member
// any more, deleted, switched off; they go if a read says it is open
// again), 'env-off' (this app's server hasn't turned private spaces on),
// 'refused' (the account's sign-in server doesn't allow them), 'pds' (the
// account's server doesn't offer them), 'unsupported' (the server they're
// kept on can't take them), 'unreachable' (it isn't answering).
// `heldClosed` is the 'closed' count, kept for callers that read it.
// heldWords says it all in a line.
let state = {
  online: typeof navigator !== 'undefined' ? navigator.onLine : true,
  pending: 0,
  held: 0,
  heldClosed: 0,
  heldWhy: {},
  syncing: false,
  waited: false,
}

// The words for each reason a private change waits that a new sign-in
// can't help with (I6): [one, many], `{n}` the count.
const WAITING_WORDS = {
  'env-off': ['1 private change is waiting: this app’s server hasn’t turned private spaces on.', '{n} private changes are waiting: this app’s server hasn’t turned private spaces on.'],
  refused: ['1 private change is waiting: your account’s sign-in server doesn’t allow private spaces yet.', '{n} private changes are waiting: your account’s sign-in server doesn’t allow private spaces yet.'],
  pds: ['1 private change is waiting: your account’s server doesn’t offer private spaces yet.', '{n} private changes are waiting: your account’s server doesn’t offer private spaces yet.'],
  unsupported: ['1 private change is waiting: the server it’s kept on can’t take it yet.', '{n} private changes are waiting: the server they’re kept on can’t take them yet.'],
  unreachable: ['1 private change is waiting: its server isn’t answering.', '{n} private changes are waiting: their server isn’t answering.'],
}
const OTHER_WORDS = ['1 private change is waiting to be saved.', '{n} private changes are waiting to be saved.']
// The holds a new sign-in can release.
const SIGN_IN_CODES = new Set(['not-granted', 'scope', 'caps'])
const say = ([one, many], n) => (n === 1 ? one : many.replace('{n}', String(n)))

/**
 * The line for held private changes, or '' when there are none. `why` is
 * the counts by reason (`heldWhy`; by default the store's own). Only a
 * hold a new sign-in can release says to sign in again; a closed group
 * says its group isn't open to you; any other says the changes are waiting
 * and why. A number for `why` is the older form: how many wait on a closed
 * group. Held changes no reason accounts for (a caller that passes only
 * `held`) are told to sign in again, as before.
 */
export function heldWords(held, why = state.heldWhy) {
  const n = Number(held) || 0
  if (n <= 0) return ''
  const counts = typeof why === 'number' ? { closed: why } : why && typeof why === 'object' ? why : {}
  let left = n
  const take = (c) => {
    const k = Math.min(left, Math.max(0, Math.trunc(Number(c) || 0)))
    left -= k
    return k
  }
  const closed = take(counts.closed)
  const waiting = []
  for (const [code, words] of Object.entries(WAITING_WORDS)) {
    const k = take(counts[code])
    if (k) waiting.push(say(words, k))
  }
  let other = 0
  for (const [code, c] of Object.entries(counts)) if (code !== 'closed' && !WAITING_WORDS[code] && !SIGN_IN_CODES.has(code)) other += take(c)
  if (other) waiting.push(say(OTHER_WORDS, other))
  const signIn = left
  const out = []
  if (signIn) out.push(signIn === 1 ? '1 private change is waiting. Sign in again to save it.' : `${signIn} private changes are waiting. Sign in again to save them.`)
  out.push(...waiting)
  if (closed) out.push(closed === 1 ? '1 change can’t be saved: its group isn’t open to you.' : `${closed} changes can’t be saved: their groups aren’t open to you.`)
  return out.join(' ')
}
let waitTimer = null
const listeners = new Set()

export function setSync(patch) {
  const next = { ...state, ...patch }
  const busy = (Number(next.pending) || 0) > 0 || !!next.syncing
  if (!busy) {
    if (waitTimer) clearTimeout(waitTimer)
    waitTimer = null
    next.waited = false
  } else if (!next.waited && !waitTimer) {
    waitTimer = setTimeout(() => {
      waitTimer = null
      setSync({ waited: true })
    }, WAIT_MS)
  }
  state = next
  listeners.forEach((l) => l())
}
export function getSync() {
  return state
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
export function useSync() {
  return useSyncExternalStore(subscribe, () => state)
}

// The browser's online flag, live whatever the auth state: signed out (a
// public page, P6.19) nothing else listens, and `online` would stay what it
// was at load (offline words that never clear, a reconnect retry that never
// fires). Only the flag flips here; for a signed-in account the tracker
// store adds the resync on reconnect (trackerStore.js).
if (typeof window !== 'undefined' && window.addEventListener) {
  window.addEventListener('online', () => setSync({ online: true }))
  window.addEventListener('offline', () => setSync({ online: false }))
}

// Connectivity + sync status for the header indicator. The online flag
// follows the browser's events from load (below), signed in or out.
import { useSyncExternalStore } from 'react'

// `waited`: changes have been waiting to sync (or a flush running) for
// WAIT_MS without a break. A page's sync pill draws the online words only
// then (app/SyncStatus.jsx), so a write that lands in a moment draws nothing.
// Kept here rather than per placement, so a page that mounts mid-wait knows.
export const WAIT_MS = 3000

// `held`: private changes (writes into a space) the outbox keeps but this
// session can't save: its sign-in doesn't cover that kind of space, or the
// account's server stopped serving them (trackerStore's space lane). They
// are not in `pending`, which counts what will sync by itself; a new
// sign-in drains them. heldWords says so.
let state = {
  online: typeof navigator !== 'undefined' ? navigator.onLine : true,
  pending: 0,
  held: 0,
  syncing: false,
  waited: false,
}

/** The line for held private changes, or '' when there are none. */
export function heldWords(held) {
  const n = Number(held) || 0
  if (n <= 0) return ''
  return n === 1 ? '1 private change is waiting. Sign in again to save it.' : `${n} private changes are waiting. Sign in again to save them.`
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

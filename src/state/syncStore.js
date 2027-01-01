// Connectivity + sync status for the header indicator. The online flag
// follows the browser's events from load (below), signed in or out.
import { useSyncExternalStore } from 'react'

// `waited`: changes have been waiting to sync (or a flush running) for
// WAIT_MS without a break. A page's sync pill draws the online words only
// then (app/SyncStatus.jsx), so a write that lands in a moment draws nothing.
// Kept here rather than per placement, so a page that mounts mid-wait knows.
export const WAIT_MS = 3000

let state = {
  online: typeof navigator !== 'undefined' ? navigator.onLine : true,
  pending: 0,
  syncing: false,
  waited: false,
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
  // A drain says where it stands after every op; only what moved is news.
  if (Object.keys(next).every((k) => Object.is(next[k], state[k]))) return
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
/**
 * Whether the browser is online, for what needs only that: a count of changes
 * waiting moves several times on every log, and would redraw the whole screen
 * for a figure it doesn't print.
 */
export function useOnline() {
  return useSyncExternalStore(subscribe, () => state.online)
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

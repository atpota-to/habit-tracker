// Connectivity + sync status for the header indicator.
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

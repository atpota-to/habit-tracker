// Connectivity + sync status for the header indicator.
import { useSyncExternalStore } from 'react'

let state = {
  online: typeof navigator !== 'undefined' ? navigator.onLine : true,
  pending: 0,
  syncing: false,
}
const listeners = new Set()

export function setSync(patch) {
  state = { ...state, ...patch }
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

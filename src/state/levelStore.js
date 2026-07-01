// Tiny global store for the level-up celebration. Kept separate from uiStore
// (the sheet registry) because the celebration is triggered by a background
// state derivation (LevelWatcher), not a user tap, and it should be able to
// stack above whatever sheet the user might have open. Holds the pending
// celebration payload ({ from, to, title, schemes }) or null.
import { useSyncExternalStore } from 'react'

let state = { pending: null }
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

export function openLevelUp(payload) {
  state = { pending: payload }
  emit()
}
export function closeLevelUp() {
  state = { pending: null }
  emit()
}

export function useLevelUp() {
  return useSyncExternalStore(subscribe, () => state)
}

// Tiny global store for the lightweight completion celebration (a non-blocking
// confetti burst + pill), separate from levelStore's full sheet. Fired by
// GoalWatcher when a goal is met, a project completes, or a streak milestone
// lands. Holds the pending payload ({ id, title, emoji }) or null.
import { useSyncExternalStore } from 'react'

let state = { pending: null }
let seq = 0
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

export function celebrate(payload) {
  state = { pending: { ...payload, id: ++seq } }
  emit()
}
export function clearCelebration() {
  state = { pending: null }
  emit()
}
export function useCelebration() {
  return useSyncExternalStore(subscribe, () => state)
}

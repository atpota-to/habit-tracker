// Tiny global store for the lightweight completion celebration (a haptic and
// a toast, app/effects/Celebration.jsx); a level-up is a toast (LevelWatcher).
// Fired by GoalWatcher when a goal is met, a project completes, or a streak
// milestone lands. Holds the pending payload ({ id, title, kind }) or null.
//
// A screen a toast mustn't cover can hold celebrations while it is up
// (`const release = holdCelebrations()`; the check-in cards, whose foot sits
// where a toast lands on a phone). While anything holds them, `held` is true:
// the watchers keep what they saw before the hold and say it once the last
// hold is released (the check-in's summary), and a `celebrate` that arrives
// meanwhile waits for the release too.
import { useSyncExternalStore } from 'react'

let state = { pending: null, held: false }
let seq = 0
let holds = 0
let deferred = null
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
  const pending = { ...payload, id: ++seq }
  if (holds > 0) {
    deferred = pending
    return
  }
  state = { ...state, pending }
  emit()
}
export function clearCelebration() {
  state = { ...state, pending: null }
  emit()
}

/**
 * Hold celebrations until the returned release is called (idempotent). Holds
 * nest: they resume when the last one is released.
 */
export function holdCelebrations() {
  holds += 1
  if (!state.held) {
    state = { ...state, held: true }
    emit()
  }
  let released = false
  return () => {
    if (released) return
    released = true
    holds = Math.max(0, holds - 1)
    if (holds) return
    const pending = deferred || state.pending
    deferred = null
    state = { ...state, held: false, pending }
    emit()
  }
}

export function useCelebration() {
  return useSyncExternalStore(subscribe, () => state)
}

/** Is anything holding celebrations right now? */
export function useCelebrationsHeld() {
  return useSyncExternalStore(subscribe, () => state.held)
}

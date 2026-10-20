// Tiny global store for the lightweight completion celebration (a haptic and
// a toast, app/effects/Celebration.jsx); a level-up is a toast (LevelWatcher).
// Fired by GoalWatcher when a goal is met, a project completes, or a streak
// milestone lands. Holds the pending payload ({ id, title, kind }) or null.
//
// A completion taken back while its toast is up (an undo, a write the server
// refused and the store reverted) is retracted: `retractCelebration(id)` (the
// id `celebrate` returned) drops it if it hasn't been said yet, else tells
// Celebration to take its toast down (`retracted`).
//
// A screen a toast mustn't cover can hold celebrations while it is up
// (`const release = holdCelebrations()`; the check-in cards, whose foot sits
// where a toast lands on a phone). While anything holds them, `held` is true:
// the watchers keep what they saw before the hold and say it once the last
// hold is released (the check-in's summary), and a `celebrate` that arrives
// meanwhile waits for the release too.
import { useSyncExternalStore } from 'react'

let state = { pending: null, held: false, retracted: null }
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
    return pending.id
  }
  state = { ...state, pending }
  emit()
  return pending.id
}
export function retractCelebration(id) {
  if (id == null) return
  if (deferred?.id === id) {
    deferred = null
    return
  }
  state = state.pending?.id === id ? { ...state, pending: null } : { ...state, retracted: id }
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

/** The store's state now ({ pending, held, retracted }), outside React. */
export function getCelebration() {
  return state
}

export function useCelebration() {
  return useSyncExternalStore(subscribe, () => state)
}

/** Is anything holding celebrations right now? */
export function useCelebrationsHeld() {
  return useSyncExternalStore(subscribe, () => state.held)
}

// Transient toast notifications (mainly optimistic-write failures).
import { useSyncExternalStore } from 'react'

let state = { toasts: [] }
let nextId = 1
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

// `type` styles the toast: 'info' (neutral accent), 'success' (positive), or
// 'error' (negative). It defaults to the neutral 'info' — a bare pushToast is a
// plain notice, never a scary red alert. Call sites that report a genuine
// failure must pass 'error' explicitly; confirmations pass 'success'.
// `action` (optional) renders a trailing button: { label, onAction }. Used for
// "Undo" after a swipe-delete — give those a longer ttl so there's time to react.
// `{ dismissible: false }` draws no close button: a toast that stands for a
// state (signed out, the first load failed) and goes when the state does.
export function pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {}) {
  const id = nextId++
  state = { toasts: [...state.toasts, { id, message, type, action, dismissible }] }
  emit()
  if (ttl) setTimeout(() => dismissToast(id), ttl)
  return id
}
export function dismissToast(id) {
  state = { toasts: state.toasts.filter((t) => t.id !== id) }
  emit()
}
/** Is this toast still up (not timed out or closed)? */
export function toastShowing(id) {
  return state.toasts.some((t) => t.id === id)
}

export function useToasts() {
  return useSyncExternalStore(subscribe, () => state).toasts
}

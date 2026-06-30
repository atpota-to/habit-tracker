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

export function pushToast(message, type = 'error', ttl = 3500) {
  const id = nextId++
  state = { toasts: [...state.toasts, { id, message, type }] }
  emit()
  if (ttl) setTimeout(() => dismissToast(id), ttl)
  return id
}
export function dismissToast(id) {
  state = { toasts: state.toasts.filter((t) => t.id !== id) }
  emit()
}

export function useToasts() {
  return useSyncExternalStore(subscribe, () => state).toasts
}

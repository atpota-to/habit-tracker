// Tiny global store for transient UI (which sheet is open). Sheets are rendered
// once at the shell level and opened from anywhere.
import { useSyncExternalStore } from 'react'

let state = { sheet: null } // null | { type:'create' } | { type:'detail', uri } | { type:'quicklog' }
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

export function openCreate() {
  state = { sheet: { type: 'create' } }
  emit()
}
export function openQuickLog() {
  state = { sheet: { type: 'quicklog' } }
  emit()
}
export function openDetail(uri) {
  state = { sheet: { type: 'detail', uri } }
  emit()
}
export function closeSheet() {
  state = { sheet: null }
  emit()
}

export function useUI() {
  return useSyncExternalStore(subscribe, () => state)
}

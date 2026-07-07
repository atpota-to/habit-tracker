// Transient screen state for a tracker sheet: keep-screen-awake + focus mode.
//
//  - keepAwake: DEVICE-LOCAL and REMEMBERED (persisted to localStorage, not the
//    synced preferences record). While a tracker sheet is open and this is on, the
//    sheet holds a Screen Wake Lock (see hooks/useWakeLock.js). It stays on across
//    reopens until you turn it off.
//  - focus: TRANSIENT (never persisted; auto-cleared when the sheet closes). When
//    on, `html.focus-mode` hides the app chrome and full-screens + enlarges the
//    tracker sheet (styles/main/47-focus.css). Focus also implies keep-awake while
//    active (you're actively logging).
//
// Mirrors the toastStore useSyncExternalStore template.
import { useSyncExternalStore } from 'react'

const LS_KEY = 'trackerapp:keepAwake'

function loadKeepAwake() {
  if (typeof localStorage === 'undefined') return false
  try {
    return localStorage.getItem(LS_KEY) === '1'
  } catch {
    return false
  }
}

let state = { keepAwake: loadKeepAwake(), focus: false }
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

// Imperatively reflect focus onto the document root (same idiom the app uses for
// theme/hand), so CSS can hide chrome + full-screen the sheet.
function applyFocusClass(on) {
  if (typeof document === 'undefined') return
  document.documentElement.classList.toggle('focus-mode', !!on)
}

export function toggleKeepAwake() {
  const next = !state.keepAwake
  state = { ...state, keepAwake: next }
  try {
    localStorage.setItem(LS_KEY, next ? '1' : '0')
  } catch {
    /* private mode / disabled storage — the in-memory value still works */
  }
  emit()
  return next
}

export function toggleFocus() {
  const next = !state.focus
  state = { ...state, focus: next }
  applyFocusClass(next)
  emit()
  return next
}

// Leave focus mode (called when a tracker sheet closes). No-op if already off.
export function exitFocus() {
  if (!state.focus) return
  state = { ...state, focus: false }
  applyFocusClass(false)
  emit()
}

export function useScreen() {
  return useSyncExternalStore(subscribe, () => state)
}

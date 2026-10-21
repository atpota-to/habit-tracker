// Transient toast notifications (mainly optimistic-write failures).
import { useSyncExternalStore } from 'react'

let state = { toasts: [] }
let nextId = 1
const listeners = new Set()

// Each timed toast's clock: { left, since, timer, held }. `left` is what
// remains of its life, counted from `since` while it runs; held (focus or
// the pointer inside it, app/effects/Toaster.jsx) it stops, and it runs on
// with what was left when let go (WCAG 2.2.1).
const clocks = new Map()

// A toast with an action (Undo, See it) is up at least this long, so there
// is time to reach it (it comes last in the Tab order).
export const ACTION_TTL = 8000

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

function run(id) {
  const c = clocks.get(id)
  if (!c || c.timer || c.held) return
  c.since = Date.now()
  c.timer = setTimeout(() => dismissToast(id), c.left)
}

// `type` styles the toast: 'info' (neutral accent), 'success' (positive), or
// 'error' (negative). It defaults to the neutral 'info' — a bare pushToast is a
// plain notice, never a scary red alert. Call sites that report a genuine
// failure must pass 'error' explicitly; confirmations pass 'success'.
// `action` (optional) renders a trailing button: { label, onAction }. Used for
// "Undo" after a swipe-delete; a toast with one lives at least ACTION_TTL.
// `{ dismissible: false }` draws no close button: a toast that stands for a
// state (signed out, the first load failed) and goes when the state does.
// A ttl of 0 is such a toast: no timer, it goes when it is dismissed.
export function pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {}) {
  const id = nextId++
  state = { toasts: [...state.toasts, { id, message, type, action, dismissible }] }
  emit()
  const life = ttl && action ? Math.max(ttl, ACTION_TTL) : ttl
  if (life) {
    clocks.set(id, { left: life, since: 0, timer: null, held: false })
    run(id)
  }
  return id
}
export function dismissToast(id) {
  const c = clocks.get(id)
  if (c?.timer) clearTimeout(c.timer)
  clocks.delete(id)
  state = { toasts: state.toasts.filter((t) => t.id !== id) }
  emit()
}
/**
 * Hold a toast's timer (focus or the pointer is inside it) or let it go:
 * held, it stays up; let go, it runs on with the time it had left. A toast
 * with no timer is unaffected.
 */
export function holdToast(id, held) {
  const c = clocks.get(id)
  if (!c || c.held === !!held) return
  c.held = !!held
  if (c.held && c.timer) {
    clearTimeout(c.timer)
    c.timer = null
    c.left = Math.max(0, c.left - (Date.now() - c.since))
  } else if (!c.held) run(id)
}
/** Is this toast still up (not timed out or closed)? */
export function toastShowing(id) {
  return state.toasts.some((t) => t.id === id)
}

export function useToasts() {
  return useSyncExternalStore(subscribe, () => state).toasts
}

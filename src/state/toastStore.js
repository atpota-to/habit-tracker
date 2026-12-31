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
//
// One confirmation at a time: a new toast takes the place of the brief ones
// before it (timed, no action, not an error: "Logged 2 km", "Saved."), so a
// log that also meets a goal and raises the level never stacks three bars
// over the foot of the page. An error, a toast with an action (Undo) and one
// that stands for a state stay until their own time.
export function pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {}) {
  const id = nextId++
  const brief = !!ttl && !action && dismissible !== false && type !== 'error'
  const before = state.toasts.filter((t) => t.brief && !t.leaving).map((t) => t.id)
  state = { toasts: [...state.toasts, { id, message, type, action, dismissible, brief }] }
  emit()
  before.forEach(dismissToast)
  const life = ttl && action ? Math.max(ttl, ACTION_TTL) : ttl
  if (life) {
    clocks.set(id, { left: life, since: 0, timer: null, held: false })
    run(id)
  }
  return id
}
// A dismissed toast is marked `leaving` and drawn fading out
// (ui/Toast.module.css, toastOut over --dur-fade) for LEAVE_MS, then taken
// out. It counts as gone at once (toastShowing), takes no focus or pointer
// (app/effects/Toaster.jsx makes it inert) and is never dismissed twice. The
// timer, not the animation's end, takes it out, so a tab in the background or
// reduced motion never leaves one behind.
export const LEAVE_MS = 160
const leaving = new Map()

export function dismissToast(id) {
  const c = clocks.get(id)
  if (c?.timer) clearTimeout(c.timer)
  clocks.delete(id)
  if (leaving.has(id) || !state.toasts.some((t) => t.id === id)) return
  state = { toasts: state.toasts.map((t) => (t.id === id ? { ...t, leaving: true } : t)) }
  emit()
  leaving.set(
    id,
    setTimeout(() => {
      leaving.delete(id)
      state = { toasts: state.toasts.filter((t) => t.id !== id) }
      emit()
    }, LEAVE_MS),
  )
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
/** Is this toast still up (not timed out or closed, nor on its way out)? */
export function toastShowing(id) {
  return state.toasts.some((t) => t.id === id && !t.leaving)
}

export function useToasts() {
  return useSyncExternalStore(subscribe, () => state).toasts
}

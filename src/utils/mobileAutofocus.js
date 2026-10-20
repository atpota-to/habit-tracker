// Global backstop against auto-focusing inputs on mobile.
//
// On touch-primary devices, focusing an input the moment it mounts pops the
// on-screen keyboard and shoves the layout around before the user has tapped
// anything. The convention is to gate `autoFocus` on `!isTouchDevice()`
// (see utils/device.js), but that is opt-in and easy to forget on new inputs.
//
// This guard makes the safe behavior the default: it watches the DOM and, on
// touch devices only, blurs any text-entry field that arrives already focused
// — which only happens via `autoFocus` (or an explicit `.focus()` on mount).
// A field the user deliberately taps is focused *after* it mounts, so it is
// never a freshly-inserted node and is left alone. Native focus moves (e.g. the
// keyboard's "next" button) don't insert nodes either, so they're unaffected.
//
// The decision is `autoFocusedField(node, active)`, pure over the element's
// tag, attributes and parents, so scripts/check-shell.mjs runs it in plain
// Node against fake elements.
import { isTouchDevice } from './device.js'

// Only fields that open the on-screen keyboard. A radio, a checkbox or a
// button-like input focused on mount (a sheet's first choice) is left alone,
// or focus would fall to <body> inside an open dialog; so is a time or date
// field, which opens a picker, not the keyboard (Add a time focuses the new
// time).
const NO_KEYBOARD = new Set([
  'radio', 'checkbox', 'button', 'submit', 'reset', 'range', 'color', 'file', 'image', 'hidden',
  'time', 'date', 'datetime-local', 'month', 'week',
])

/** Does focusing `el` open the on-screen keyboard (a text input, a textarea, a contenteditable)? */
export function opensKeyboard(el) {
  if (!el || el.nodeType !== 1 || typeof el.getAttribute !== 'function') return false
  const tag = String(el.tagName || '').toUpperCase()
  if (tag === 'TEXTAREA') return true
  if (tag === 'INPUT') return !NO_KEYBOARD.has(String(el.getAttribute('type') || 'text').toLowerCase())
  const editable = el.getAttribute('contenteditable')
  return editable === '' || editable === 'true'
}

// A text field is "auto-focused" if it (or a descendant) mounted as the active
// element. We blur it so the keyboard only opens on a deliberate tap.
//
// The one exception is a field the user's own tap brought into being: the
// note a press on Add a note opens, the name field of New board or Rename, the
// search Find people opens, the Field of a condition Add a condition just
// made, the field a tap on a big number opens to type it (AmountInput). There
// the tap IS the deliberate act, and blurring would make the person tap
// twice. Such a field (or a wrapper round it) carries `data-tap-focus` and is
// left alone.
const TAP_FOCUS = '[data-tap-focus]'

/**
 * The field to blur now that `node` was added to the page, or null: the
 * active element, when it is `node` or inside it, opens the keyboard and no
 * tap brought it into being.
 */
export function autoFocusedField(node, active) {
  if (!node || node.nodeType !== 1 || !active || active.nodeType !== 1) return null
  if (node !== active && !(typeof node.contains === 'function' && node.contains(active))) return null
  if (typeof active.closest === 'function' && active.closest(TAP_FOCUS)) return null
  return opensKeyboard(active) ? active : null
}

export function initMobileAutofocusGuard() {
  if (typeof window === 'undefined' || typeof document === 'undefined') return
  if (typeof MutationObserver !== 'function') return
  // Desktop (fine pointer) keeps the convenience of pre-focused fields.
  if (!isTouchDevice()) return

  const observer = new MutationObserver((records) => {
    for (const record of records) {
      for (const node of record.addedNodes) autoFocusedField(node, document.activeElement)?.blur()
    }
  })

  const start = () =>
    observer.observe(document.body, { childList: true, subtree: true })

  if (document.body) start()
  else document.addEventListener('DOMContentLoaded', start, { once: true })
}

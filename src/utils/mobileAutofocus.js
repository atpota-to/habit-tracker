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
import { isTouchDevice } from './device.js'

// Only fields that open the on-screen keyboard: a radio, a checkbox or a
// button-like input focused on mount (a sheet's first choice) is left alone,
// or focus would fall to <body> inside an open dialog.
const NO_KEYBOARD = ['radio', 'checkbox', 'button', 'submit', 'reset', 'range', 'color', 'file', 'image']
const FOCUSABLE = `input${NO_KEYBOARD.map((t) => `:not([type="${t}"])`).join('')}, textarea, [contenteditable="true"], [contenteditable=""]`

// A text field is "auto-focused" if it (or a descendant) mounted as the active
// element. We blur it so the keyboard only opens on a deliberate tap.
//
// The one exception is a field the user's own tap brought into being: the
// note a press on Add a note opens, the name field of New board or Rename, the
// search Find people opens, the Field of a condition Add a condition just
// made. There the tap IS the deliberate act, and blurring
// would make the person tap twice. Such a field carries `data-tap-focus` and
// is left alone.
const TAP_FOCUS = '[data-tap-focus]'

function blurIfAutoFocused(node) {
  if (node.nodeType !== 1) return
  const active = document.activeElement
  if (!active || active === document.body) return
  if (node === active || node.contains(active)) {
    if (!active.matches) return
    if (active.matches(TAP_FOCUS) || active.closest(TAP_FOCUS)) return
    if (active.matches(FOCUSABLE)) active.blur()
  }
}

export function initMobileAutofocusGuard() {
  if (typeof window === 'undefined' || typeof document === 'undefined') return
  if (typeof MutationObserver !== 'function') return
  // Desktop (fine pointer) keeps the convenience of pre-focused fields.
  if (!isTouchDevice()) return

  const observer = new MutationObserver((records) => {
    for (const record of records) {
      for (const node of record.addedNodes) blurIfAutoFocused(node)
    }
  })

  const start = () =>
    observer.observe(document.body, { childList: true, subtree: true })

  if (document.body) start()
  else document.addEventListener('DOMContentLoaded', start, { once: true })
}

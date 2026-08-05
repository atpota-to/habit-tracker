// Global backstop against auto-focusing inputs on mobile.
//
// On touch-primary devices, focusing an input the moment it mounts pops the
// on-screen keyboard and shoves the layout around before the user has tapped
// anything. `autoFocus` is therefore gated on `!isTouchDevice()` (see
// utils/device.js) — inside the primitives that own text entry, so a call site
// can't forget, and at any raw <input>/<textarea> that skips them.
//
// This guard is the BACKSTOP for that, not the primary defence: it watches the
// DOM and, on touch devices only, blurs any text-entry field that arrives
// already focused — which only happens via `autoFocus` (or an explicit
// `.focus()` on mount). It runs a microtask after the node is inserted, so the
// field is focused for a beat before we blur it, and if the mount happened
// inside the tap that opened the sheet, iOS can present the keyboard in that
// beat (or hold it back and present it on the NEXT tap, so the layout lurches
// while the sheet is already closing). That is why the primitives gate
// `autoFocus` themselves (`grain/Field.jsx`, `grain/MarginJot.jsx`) and raw
// inputs gate it at the call site — never focused at all beats blurred late.
// A field the user deliberately taps is focused *after* it mounts, so it is
// never a freshly-inserted node and is left alone. Native focus moves (e.g. the
// keyboard's "next" button) don't insert nodes either, so they're unaffected.
import { isTouchDevice } from './device.js'

const TEXT_ENTRY = 'input, textarea, [contenteditable="true"], [contenteditable=""]'

// True for elements that open the on-screen keyboard when they take focus.
export function isTextEntry(el) {
  return !!el && el.nodeType === 1 && typeof el.matches === 'function' && el.matches(TEXT_ENTRY)
}

// A text field is "auto-focused" if it (or a descendant) mounted as the active
// element. We blur it so the keyboard only opens on a deliberate tap.
function blurIfAutoFocused(node) {
  if (node.nodeType !== 1) return
  const active = document.activeElement
  if (!active || active === document.body) return
  if (node === active || node.contains(active)) {
    if (isTextEntry(active)) active.blur()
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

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
// A sheet has the rule of its own, `sheetFocus`: on a touch device it opens,
// and goes from one of its steps to the next, with focus on itself and never
// on a field, whose keyboard would come up over the sheet before it was seen.
//
// The decisions are `autoFocusedField(node, active)` and `sheetFocus(field,
// panel, touch)`, pure over the element's tag, attributes and parents, so
// scripts/check-shell.mjs runs them in plain Node against fake elements.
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
// The one exception is a field the user's own tap brought into being, in the
// page they were already looking at: the search Find people opens, the Field
// of a condition Add a condition just made, the field a tap on a big number
// opens to type it (AmountInput). There the tap IS the deliberate act, and
// blurring would make the person tap twice. Such a field (or a wrapper round
// it) carries `data-tap-focus` and is left alone.
//
// A field in a sheet the tap opened (New board's name, a note's words) is not
// one: the tap asked for the sheet, and the keyboard would hide it. Search and
// commands alone keeps its field: it is pinned to the top from 1000px, and
// under that only a key opens it.
const TAP_FOCUS = '[data-tap-focus]'
const SHEET = '[role="dialog"]'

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

/**
 * What takes focus as a sheet opens, or as one of its steps is drawn: `field`,
 * or on a touch device `panel`, the sheet itself, where focusing the field
 * would bring the on-screen keyboard up over it. Without a field, the panel.
 */
export function sheetFocus(field, panel = field?.closest?.(SHEET) || null, touch = isTouchDevice()) {
  if (!field) return panel
  return touch && opensKeyboard(field) && !field.closest?.(TAP_FOCUS) ? panel : field
}

export function initMobileAutofocusGuard() {
  if (typeof window === 'undefined' || typeof document === 'undefined') return
  if (typeof MutationObserver !== 'function') return
  // Desktop (fine pointer) keeps the convenience of pre-focused fields.
  if (!isTouchDevice()) return

  const observer = new MutationObserver((records) => {
    for (const record of records) {
      for (const node of record.addedNodes) {
        const field = autoFocusedField(node, document.activeElement)
        // In a sheet, focus stays in it: <body> is behind it, and inert.
        field?.closest(SHEET)?.focus({ preventScroll: true })
        if (field && document.activeElement === field) field.blur()
      }
    }
  })

  const start = () =>
    observer.observe(document.body, { childList: true, subtree: true })

  if (document.body) start()
  else document.addEventListener('DOMContentLoaded', start, { once: true })
}

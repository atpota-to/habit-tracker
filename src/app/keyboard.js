// The keyboard shortcut layer (spec §8, decision D-17).
//
// One keydown listener on the document (installKeyboard, mounted once by the
// root) and a stack of layers. A screen adds its keys with the hook; the
// newest layer wins a key, and a handler that returns `false` passes it down
// to the layer below.
//
//   useShortcuts({ n: openCreate, '/': focusSearch })            // the shell
//   useShortcuts({ Space: startHeroCheckin })                    // Home
//   useShortcuts({ 1: …, 5: …, ArrowLeft: back, n: addNote, l: later, Escape: leave })  // the check-in
//
// Key names: a lower-case letter ('n', 'l'), a digit ('1'), '/', 'Space',
// and the DOM names of the others ('Escape', 'ArrowLeft').
//
// Rules (spec §8, WCAG 2.1.4):
// - Single-character keys (letters, digits, '/', Space) only fire while the
//   "Keyboard shortcuts" setting is on (state/checkinDevice.js, per device,
//   default on). Escape and the arrows are not character keys and stay on.
// - Nothing fires while focus is in a text field (input, textarea, select,
//   contenteditable), with Ctrl, Cmd or Alt held, or during IME composition.
// - Space never steals a press from a focused button, link or other control
//   that Space activates; character keys never reach into a menu, listbox or
//   radiogroup (they own their typeahead and digits).
// - While a modal sheet or dialog is open, the page's shortcuts are off (the
//   modal owns Esc and its own keys).

import { useEffect, useRef } from 'react'
import { keyboardShortcutsEnabled } from '../state/checkinDevice.js'

const layers = [] // { id, get: () => bindings }
let seq = 0
let installs = 0

const TEXT_INPUT_TYPES = new Set([
  'text',
  'search',
  'email',
  'url',
  'tel',
  'password',
  'number',
  'date',
  'datetime-local',
  'month',
  'week',
  'time',
  '',
])

/** Is this element somewhere a typed character belongs? */
export function isTextTarget(el) {
  if (!el || el.nodeType !== 1) return false
  if (el.isContentEditable) return true
  const tag = el.tagName
  if (tag === 'TEXTAREA' || tag === 'SELECT') return true
  if (tag === 'INPUT') return TEXT_INPUT_TYPES.has(String(el.getAttribute('type') || '').toLowerCase())
  const role = el.getAttribute('role')
  return role === 'textbox' || role === 'combobox' || role === 'spinbutton'
}

const SPACE_TARGETS =
  'button, a[href], summary, input, select, textarea, [role="button"], [role="link"], [role="checkbox"], [role="radio"], [role="switch"], [role="tab"], [role="menuitem"], [role="option"], [role="slider"]'
const TYPEAHEAD_OWNERS = '[role="menu"], [role="listbox"], [role="radiogroup"]'

/** The binding name for a keydown event: 'n', '1', '/', 'Space', 'Escape', … */
export function keyName(e) {
  const k = e?.key
  if (!k) return ''
  if (k === ' ' || k === 'Spacebar') return 'Space'
  if (k.length === 1) return k.toLowerCase()
  return k
}

const isCharacterKey = (name) => name === 'Space' || name.length === 1

/** Are single-character shortcuts on for this device? */
export function shortcutsOn() {
  return keyboardShortcutsEnabled()
}

function modalOpen() {
  return typeof document !== 'undefined' && !!document.querySelector('[aria-modal="true"]')
}

function onKeyDown(e) {
  if (e.defaultPrevented || e.isComposing || e.ctrlKey || e.metaKey || e.altKey) return
  const name = keyName(e)
  if (!name) return
  const target = e.target
  if (isTextTarget(target)) return
  if (modalOpen()) return
  if (isCharacterKey(name)) {
    if (!keyboardShortcutsEnabled()) return
    if (target?.closest?.(TYPEAHEAD_OWNERS)) return
    if (name === 'Space' && target?.closest?.(SPACE_TARGETS)) return
  }
  for (let i = layers.length - 1; i >= 0; i--) {
    const fn = layers[i].get()?.[name]
    if (typeof fn !== 'function') continue
    if (fn(e) === false) continue
    e.preventDefault()
    return
  }
}

/** Attach the document listener (once; counted, so StrictMode's double mount is fine). Returns the detach. */
export function installKeyboard() {
  if (typeof document === 'undefined') return () => {}
  if (installs++ === 0) document.addEventListener('keydown', onKeyDown)
  let done = false
  return () => {
    if (done) return
    done = true
    if (--installs === 0) document.removeEventListener('keydown', onKeyDown)
  }
}

/** Add a layer of bindings (newest wins). Returns the remover. */
export function registerShortcuts(bindings) {
  const layer = { id: ++seq, get: typeof bindings === 'function' ? bindings : () => bindings }
  layers.push(layer)
  return () => {
    const i = layers.indexOf(layer)
    if (i >= 0) layers.splice(i, 1)
  }
}

/**
 * A component's shortcuts, for as long as it is mounted. `bindings` may
 * change every render (the latest handlers are always called); pass
 * `enabled: false` to drop the layer.
 */
export function useShortcuts(bindings, { enabled = true } = {}) {
  const ref = useRef(bindings)
  ref.current = bindings
  useEffect(() => {
    if (!enabled) return undefined
    return registerShortcuts(() => ref.current)
  }, [enabled])
}

/**
 * The `/` shortcut: focus the page's search field. A screen marks its field
 * with `data-shortcut="search"` (else the first search input in <main> is
 * used). Returns false when the page has none, so the key passes through.
 */
export function focusSearch() {
  if (typeof document === 'undefined') return false
  const main = document.getElementById('main') || document
  const field = main.querySelector('[data-shortcut="search"]') || main.querySelector('input[type="search"]')
  if (!field) return false
  field.focus()
  if (typeof field.select === 'function') field.select()
  return true
}

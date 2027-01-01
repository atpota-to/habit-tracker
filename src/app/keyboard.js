// The keyboard shortcut layer (spec §8, decisions D-17 and D-49).
//
// One keydown listener on the document (installKeyboard, mounted once by the
// root) and a stack of layers. A screen adds its keys with the hook; the
// newest layer wins a key, and a handler that returns `false` passes it down
// to the layer below.
//
//   useShortcuts({ n: openCreate, '/': search, g: { h: goHome }, 'Mod+k': openPalette })  // the shell
//   useShortcuts({ Space: startHeroCheckin })                    // Home
//   useShortcuts({ 1: …, 5: …, ArrowLeft: back, n: addNote, l: later, Escape: leave })  // the check-in
//
// Key names: a lower-case letter ('n', 'l'), a digit ('1'), '/', '?',
// 'Space', and the DOM names of the others ('Escape', 'ArrowLeft').
//
// A binding is a function, or for a SEQUENCE a map of the keys that may
// follow: `g: { h: goHome, t: goTrackers }` is G then H. The first key
// waits SEQUENCE_MS (utils/shortcuts.js) for the second; a second key the
// map doesn't name is an ordinary press again, and anything that would stop
// a key (a text field, a modal, the setting off) ends the wait.
//
// A CHORD is named 'Mod+k': the platform's modifier (⌘ on Apple devices,
// Ctrl elsewhere) held with one key, and nothing else held. A chord is not a
// single-character key, so it stays on when the setting is off, and it fires
// from inside a text field (⌘K is how Search and commands opens from
// anywhere). It still stops at a modal, which owns its keys, and during IME
// composition.
//
// Rules (spec §8, WCAG 2.1.4):
// - Single-character keys (letters, digits, '/', '?', Space), and so every
//   sequence, only fire while the "Keyboard shortcuts" setting is on
//   (state/checkinDevice.js, per device, default on). Escape, the arrows and
//   chords are not character keys and stay on.
// - Nothing but a chord fires while focus is in a text field (input,
//   textarea, select, contenteditable); nothing at all fires with Alt held,
//   with a modifier that isn't the platform's, or during IME composition.
// - Space never steals a press from a focused button, link or other control
//   that Space activates; character keys never reach into a menu, listbox or
//   radiogroup (they own their typeahead and digits).
// - While a modal sheet or dialog is open, the page's shortcuts are off (the
//   modal owns Esc and its own keys).

import { useEffect, useRef } from 'react'
import { keyboardShortcutsEnabled } from '../state/checkinDevice.js'
import { SEQUENCE_MS, isApplePlatform } from '../utils/shortcuts.js'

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

// The keys held on their own, which name nothing and must not end a sequence
// (Shift on the way to '?').
const MODIFIER_KEYS = new Set(['Shift', 'Control', 'Alt', 'Meta', 'AltGraph', 'CapsLock', 'Fn', 'OS'])

let apple = null
const onApple = () => (apple ??= isApplePlatform())

/**
 * The binding name for a chord, or '': 'Mod+k' when the platform's modifier
 * (⌘ on Apple devices, Ctrl elsewhere) is held with one key and nothing
 * else (no Alt, no Shift, not the other modifier: AltGr is Ctrl+Alt on
 * Windows, and Ctrl+K cuts a line in a Mac's text field).
 */
export function chordName(e, isApple = onApple()) {
  if (!e || e.altKey || e.shiftKey) return ''
  const mod = isApple ? e.metaKey && !e.ctrlKey : e.ctrlKey && !e.metaKey
  if (!mod) return ''
  const k = e.key
  if (!k || k.length !== 1 || k === ' ') return ''
  return `Mod+${k.toLowerCase()}`
}

// A sequence's first key has been pressed: { map, until }, or null.
let pending = null
const stamp = (e) => (Number.isFinite(e?.timeStamp) ? e.timeStamp : Date.now())

/** The keys a pending sequence is waiting for, while it still waits: taken once. */
function takePending(e) {
  const p = pending
  pending = null
  return p && stamp(e) <= p.until ? p.map : null
}

/** Run a key through the layers, newest first; true when one took it. */
function dispatch(name, e) {
  for (let i = layers.length - 1; i >= 0; i--) {
    const binding = layers[i].get()?.[name]
    if (typeof binding === 'function') {
      if (binding(e) === false) continue
      e.preventDefault()
      return true
    }
    // A map of the keys that may follow: wait for one (a sequence).
    if (binding && typeof binding === 'object') {
      pending = { map: binding, until: stamp(e) + SEQUENCE_MS }
      e.preventDefault()
      return true
    }
  }
  return false
}

function onKeyDown(e) {
  if (e.defaultPrevented || e.isComposing) return
  if (e.ctrlKey || e.metaKey || e.altKey) {
    pending = null
    const chord = chordName(e)
    if (chord && !modalOpen()) dispatch(chord, e)
    return
  }
  const name = keyName(e)
  if (!name || MODIFIER_KEYS.has(name)) return
  const after = takePending(e)
  const target = e.target
  if (isTextTarget(target)) return
  if (modalOpen()) return
  if (isCharacterKey(name)) {
    if (!keyboardShortcutsEnabled()) return
    if (target?.closest?.(TYPEAHEAD_OWNERS)) return
    if (name === 'Space' && target?.closest?.(SPACE_TARGETS)) return
  }
  // The second key of a sequence; one its map doesn't name is an ordinary press.
  const second = after?.[name]
  if (typeof second === 'function' && second(e) !== false) {
    e.preventDefault()
    return
  }
  dispatch(name, e)
}

/** Is a sequence waiting for its second key? (scripts/check-shell.mjs) */
export function sequencePending() {
  return !!pending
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

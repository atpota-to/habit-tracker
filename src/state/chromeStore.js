// The CHROME REGISTRY — docs/multitrack.md §C.1.
//
// The shell (`components/Layout.jsx`) renders the chrome exactly once: a
// `TopBar` at the top and a `Dock` at the bottom. A SCREEN declares what goes
// in them by calling `setChrome(spec)` — normally through the
// `hooks/useChrome.js#useChrome(spec)` hook, which registers on mount and
// clears on unmount.
//
// The spec (every field optional):
//
//   { title,          caps text for the top bar's left slot ("WEEK 38")
//     left,           a node that REPLACES the title (a <BackLink/>)
//     centre, right,  nodes (scope words, the Timeline | Log toggle, "+ Track")
//     act, zoom,      the dock's 72px action row and 40px word row; an
//                     omitted row collapses and --dock-h shrinks with it
//     clockStrip,     false suppresses the running-clock strip under the top
//                     bar. A screen whose OWN transport already carries Stop
//                     (Tracks and the Log) says so, because the strip would
//                     then be a second Stop button for the same clock, and
//                     Week.dc.html and Log.dc.html draw none (§C.1)
//     page,           'flush' (no gutter: a timeline or a ledger bleeds to
//                     both edges) or 'insp' (the desktop 1fr | --insp-w grid
//                     that puts the inspector beside the screen). The shell
//                     puts `mt-page--flush` / `mt-page--insp` on <main>, so a
//                     screen never cancels the gutter with a negative margin.
//     tabs }          false hides the dock's tab row: a flow you are INSIDE
//                     (the wizard, a composer) keeps its own way out in the
//                     bar and its action in the dock, and the five words would
//                     only be five ways to lose a draft. Default true.
//
// THIS STORE HOLDS REACT NODES, never serialized state. It is a plain
// `useSyncExternalStore` module like every other store in this folder, so a
// screen deep inside the route tree can drive the chrome without the shell
// knowing anything about it, and the chrome is still rendered ONCE, outside
// the page crossfade (so it does not flicker on a tab change).
//
// A screen that declares nothing gets the route's own name in the top bar and
// a dock with only the tab row — which is what every unconverted screen shows
// during the transition (§K.1).
//
// A page that used to be a sheet declares through `components/PageFrame.jsx`,
// which turns its head into the bar and its foot into the dock's action row
// (§C.3).

import { useSyncExternalStore } from 'react'

// The frozen "nothing declared" spec. Identity matters: `getSnapshot` must
// return the same object every time nothing has changed, or React re-renders
// forever.
export const EMPTY_CHROME = Object.freeze({
  title: null,
  left: null,
  centre: null,
  right: null,
  act: null,
  zoom: null,
  page: null,
  clockStrip: true,
  tabs: true,
})

let state = EMPTY_CHROME
// Monotonic ownership token. Two screens overlap for one commit when React
// mounts the incoming one before the outgoing one's cleanup runs; the token
// lets the outgoing screen's `clearChrome(token)` no-op instead of wiping the
// chrome the new screen just set.
let token = 0
const listeners = new Set()

function emit() {
  listeners.forEach((l) => l())
}

function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

/**
 * Declare the chrome. Returns the ownership token to hand back to
 * `clearChrome` on unmount.
 *
 * @param {object|null} spec
 * @returns {number} token
 */
export function setChrome(spec) {
  token += 1
  state = spec ? { ...EMPTY_CHROME, ...spec } : EMPTY_CHROME
  emit()
  return token
}

/**
 * Drop the chrome back to nothing. With a token, only the CURRENT owner can
 * clear (a stale screen unmounting after its successor registered is a
 * no-op); with no argument it clears unconditionally.
 *
 * @param {number} [owned]
 */
export function clearChrome(owned) {
  if (owned !== undefined && owned !== token) return
  if (state === EMPTY_CHROME) return
  token += 1
  state = EMPTY_CHROME
  emit()
}

/** Imperative read (watchers, tests). */
export function getChrome() {
  return state
}

/**
 * Read the declared chrome. This is the SHELL's hook — it is what `Layout`
 * calls to fill the `TopBar` and the `Dock`.
 *
 * (Not to be confused with `hooks/useChrome.js#useChrome(spec)`, which is the
 * SCREEN's hook and WRITES. Same word, opposite direction, and they are in
 * different folders on purpose.)
 */
export function useChrome() {
  return useSyncExternalStore(subscribe, () => state, () => EMPTY_CHROME)
}

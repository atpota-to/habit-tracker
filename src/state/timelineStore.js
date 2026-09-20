// Which window the multitrack is looking at — MULTITRACK §E.1.
//
// Two scopes share one module: the Tracks screen (`{ zoom, anchor, selected }`)
// and Sessions (`{ anchor }`, always day zoom). This is device-local view
// state, not data: only the ZOOM is persisted (localStorage `tracker-tl-zoom`),
// never the anchor (you always open on today) and never the selection.
//
// Same useSyncExternalStore template as `state/screenStore.js`: plain
// functions for the mutations, one hook for the read.

import { useSyncExternalStore } from 'react'

const LS_KEY = 'tracker-tl-zoom'
const ZOOMS = ['day', 'week', 'year']

function loadZoom() {
  if (typeof localStorage === 'undefined') return 'week'
  try {
    const z = localStorage.getItem(LS_KEY)
    return ZOOMS.includes(z) ? z : 'week'
  } catch {
    return 'week'
  }
}

function startOfToday() {
  const d = new Date()
  d.setHours(0, 0, 0, 0)
  return d
}

function addDays(d, n) {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}

let state = {
  zoom: loadZoom(),
  anchor: startOfToday(),
  selected: null,
  sessions: { anchor: startOfToday() },
}

const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}

function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

/** The zoom the Tracks screen draws at. Persisted per device. */
export function setZoom(zoom) {
  const z = ZOOMS.includes(zoom) ? zoom : 'week'
  if (z === state.zoom) return z
  state = { ...state, zoom: z, selected: null }
  try {
    localStorage.setItem(LS_KEY, z)
  } catch {
    /* private mode / disabled storage — the in-memory zoom still works */
  }
  emit()
  return z
}

/**
 * Move the window by whole units: ±1 day, week or year on 'tracks';
 * ±1 day on 'sessions' (it is always at day zoom).
 */
export function shift(delta, scope = 'tracks') {
  const n = Number(delta) || 0
  if (!n) return
  if (scope === 'sessions') {
    state = { ...state, sessions: { anchor: addDays(state.sessions.anchor, n) } }
    emit()
    return
  }
  const a = state.anchor
  let next
  if (state.zoom === 'day') next = addDays(a, n)
  else if (state.zoom === 'year') next = new Date(a.getFullYear() + n, a.getMonth(), a.getDate())
  else next = addDays(a, n * 7)
  state = { ...state, anchor: next, selected: null }
  emit()
}

/** Back to the window that holds now. */
export function today(scope = 'tracks') {
  if (scope === 'sessions') {
    state = { ...state, sessions: { anchor: startOfToday() } }
    emit()
    return
  }
  state = { ...state, anchor: startOfToday(), selected: null }
  emit()
}

/** Select a mark (its `id`), or clear the selection with null. */
export function select(id) {
  const next = id == null ? null : String(id)
  if (next === state.selected) return
  state = { ...state, selected: next }
  emit()
}

/** Read the whole view state (the store is tiny; there is no selector). */
export function useTimelineView() {
  return useSyncExternalStore(subscribe, () => state)
}

/** Non-reactive read, for handlers that need the current window. */
export function getTimelineView() {
  return state
}

export default useTimelineView

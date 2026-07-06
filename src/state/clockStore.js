// The single global running clock (Time substrate). The running session is
// DEVICE-LOCAL state persisted to localStorage (keyed by DID, like shareStore)
// — never a PDS record. It only becomes a real …entry record when the clock
// STOPS (trackerStore.addTimeEntry), flowing through the same optimistic set +
// IndexedDB outbox as list entries; a page reload/relaunch rehydrates the
// still-running clock from localStorage in initClock. ONE clock per account:
// starting a new one stops (and commits) the current one first.
//
// NO setInterval here — consumers tick their own elapsed display off
// `running.startedAt`. (A same-directory import of trackerStore is cycle-safe:
// trackerStore does not import clockStore.)
import { useSyncExternalStore } from 'react'
import { addTimeEntry, trackerByUri } from './trackerStore.js'

let did = null
let state = { running: null }
const listeners = new Set()

function set(patch) {
  state = { ...state, ...patch }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

const key = (d) => `tracker-clock-${d}`

// Hydrate the persisted running session; tolerate corrupt/foreign JSON → null.
function readRunning(d) {
  try {
    const s = localStorage.getItem(key(d))
    const r = s ? JSON.parse(s) : null
    return r && typeof r === 'object' && r.trackerUri && r.startedAt ? r : null
  } catch {
    return null
  }
}
function persist() {
  if (!did) return
  try {
    if (state.running) localStorage.setItem(key(did), JSON.stringify(state.running))
    else localStorage.removeItem(key(did))
  } catch {}
}

export function initClock(d) {
  if (!d) return
  did = d
  set({ running: readRunning(d) })
}

// -> { running: null | { trackerUri, category, note, startedAt } }
export function useClock() {
  return useSyncExternalStore(subscribe, () => state)
}

export async function startClock(tracker, { category, note } = {}) {
  if (!tracker?.uri) return
  // One global timer: stop (and commit) any clock already running — on ANY
  // tracker — before this one starts.
  if (state.running) await stopClock()
  set({ running: { trackerUri: tracker.uri, category: category ?? null, note: note ?? null, startedAt: new Date().toISOString() } })
  persist()
}

// Stop the clock and commit the session as an entry record. A vanished tracker
// (deleted while the clock ran) or a sub-second blip is discarded; the running
// state always clears either way. Returns the addTimeEntry result, or null.
export async function stopClock() {
  const running = state.running
  if (!running) return null
  const seconds = Math.round((Date.now() - Date.parse(running.startedAt)) / 1000)
  const tracker = trackerByUri(running.trackerUri)
  let result = null
  try {
    if (tracker && seconds >= 1) {
      result = await addTimeEntry(tracker, {
        startedAt: running.startedAt,
        endedAt: new Date().toISOString(),
        category: running.category,
        note: running.note,
      })
    }
  } finally {
    set({ running: null })
    persist()
  }
  return result
}

// Abandon the running session without writing anything.
export function cancelClock() {
  if (!state.running) return
  set({ running: null })
  persist()
}

export function setClockCategory(category) {
  if (!state.running) return
  set({ running: { ...state.running, category: category ?? null } })
  persist()
}

export function setClockNote(note) {
  if (!state.running) return
  set({ running: { ...state.running, note: note ?? null } })
  persist()
}

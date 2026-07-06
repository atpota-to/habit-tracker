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
import { addTimeEntry, trackerByUri, trackersReady } from './trackerStore.js'
import { pushToast } from './toastStore.js'

let did = null
let state = { running: null }
// Single-flight guard: a stop in progress. Concurrent stop/switch/double-tap
// callers share this ONE promise, so a session is only ever committed once (its
// entry uses a fresh TID rkey that outbox coalescing can't dedupe).
let stopping = null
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
  if (!tracker?.uri) return null
  // One global timer: stop (and commit) any clock already running — on ANY
  // tracker — before this one starts. Return the prior session's commit result
  // so callers ("Switch here") can honestly report whether it was logged.
  const prior = state.running ? await stopClock() : null
  // If the prior clock couldn't be committed (kept alive — see stopClock), don't
  // clobber it by starting a new one.
  if (state.running) return prior
  set({ running: { trackerUri: tracker.uri, category: category ?? null, note: note ?? null, startedAt: new Date().toISOString() } })
  persist()
  return prior
}

// Stop the clock and commit the session as an entry record. Single-flight: a
// concurrent call (two stop controls, a double-tap, or startClock's switch)
// rides the same in-flight promise, so the session commits exactly once.
export function stopClock() {
  if (stopping) return stopping
  if (!state.running) return Promise.resolve(null)
  stopping = doStop().finally(() => {
    stopping = null
  })
  return stopping
}

async function doStop() {
  const running = state.running
  if (!running) return null
  const seconds = Math.round((Date.now() - Date.parse(running.startedAt)) / 1000)
  // A sub-second blip is discarded outright.
  if (seconds < 1) {
    set({ running: null })
    persist()
    return null
  }
  const tracker = trackerByUri(running.trackerUri)
  if (!tracker) {
    // Not found: only a discard if the store is actually loaded (tracker truly
    // deleted). Before hydration, keep the session so a reload doesn't destroy it.
    if (trackersReady()) {
      set({ running: null })
      persist()
    }
    return null
  }
  if (tracker.value?.archivedAt) {
    // Archived mid-session: addTimeEntry would refuse and the elapsed time would
    // be lost. Keep the clock running so the user can unarchive and stop it.
    pushToast('Unarchive this tracker to save the running session', 'info', 4000)
    return null
  }
  const result = await addTimeEntry(tracker, {
    startedAt: running.startedAt,
    endedAt: new Date().toISOString(),
    category: running.category,
    note: running.note,
  })
  // Only clear once the session is safely committed to the outbox; on a hard
  // refusal keep it so it isn't silently dropped.
  if (result?.ok) {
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

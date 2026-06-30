// Shared, optimistic tracker store. The UI mutates local state instantly, the
// write goes to the PDS in the background, and on failure we roll back + toast.
// A localStorage snapshot (per DID) gives an instant paint on cold start.
import { useSyncExternalStore } from 'react'
import * as svc from '../services/trackerService.js'
import { generateRkey } from '../utils/tid.js'
import { pushToast } from './toastStore.js'

let agent = null
let did = null
let loadedFor = null

let state = { status: 'idle', trackers: [], entriesByTracker: {}, error: null }
const listeners = new Set()

function set(patch) {
  state = { ...state, ...patch }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
const nowIso = () => new Date().toISOString()

// ---- cache ----
const cacheKey = (d) => `tracker-cache-${d}`
function readCache(d) {
  try {
    const s = localStorage.getItem(cacheKey(d))
    return s ? JSON.parse(s) : null
  } catch {
    return null
  }
}
function persist() {
  try {
    localStorage.setItem(cacheKey(did), JSON.stringify({ trackers: state.trackers, entriesByTracker: state.entriesByTracker }))
  } catch {}
}

// ---- lifecycle ----
export function initTrackers(agentArg, didArg) {
  if (!agentArg || !didArg) return
  agent = agentArg
  did = didArg
  if (loadedFor === did) return
  loadedFor = did
  const cached = readCache(did)
  if (cached && cached.trackers) {
    set({ status: 'ready', trackers: cached.trackers, entriesByTracker: cached.entriesByTracker || {}, error: null })
  } else {
    set({ status: 'loading', trackers: [], entriesByTracker: {}, error: null })
  }
  load()
}

export async function load() {
  if (!agent || !did) return
  if (state.status !== 'ready') set({ status: 'loading', error: null })
  try {
    const [trackers, entriesByTracker] = await Promise.all([
      svc.loadAllTrackers(agent, did),
      svc.loadEntriesByTracker(agent, did),
    ])
    set({ status: 'ready', trackers, entriesByTracker, error: null })
    persist()
  } catch (e) {
    if (state.status !== 'ready') set({ status: 'error', error: e.message })
    else pushToast(`Couldn't refresh: ${e.message}`)
  }
}

// ---- helpers ----
function upsertEntryByDate(list, entry, date) {
  const others = (list || []).filter((x) => x.value?.date !== date)
  return [...others, entry].sort((a, b) => String(a.value?.date).localeCompare(String(b.value?.date)))
}
function patchTracker(uri, fn) {
  return state.trackers.map((t) => (t.uri === uri ? fn(t) : t))
}

// ---- entry mutations (habit / target / average) ----
export async function logValue(tracker, value, opts = {}) {
  const date = opts.date || svc.todayLocalDate()
  const note = opts.note
  const snap = state.entriesByTracker
  const optimistic = {
    rkey: 'optimistic',
    value: {
      tracker: tracker.uri,
      trackerKind: tracker.kind,
      date,
      value,
      note,
      visibility: tracker.value?.visibility || 'unlisted',
      createdAt: nowIso(),
    },
  }
  set({ entriesByTracker: { ...snap, [tracker.uri]: upsertEntryByDate(snap[tracker.uri], optimistic, date) } })
  persist()
  try {
    await svc.logEntry(agent, did, {
      trackerUri: tracker.uri,
      trackerKind: tracker.kind,
      date,
      value,
      note,
      visibility: tracker.value?.visibility || 'unlisted',
    })
    persist()
  } catch (e) {
    set({ entriesByTracker: snap })
    persist()
    pushToast(`Log failed: ${e.message}`)
  }
}

export async function clearDay(tracker, date) {
  const d = date || svc.todayLocalDate()
  const snap = state.entriesByTracker
  set({ entriesByTracker: { ...snap, [tracker.uri]: (snap[tracker.uri] || []).filter((x) => x.value?.date !== d) } })
  persist()
  try {
    await svc.deleteEntryForDate(agent, did, tracker.uri, d)
    persist()
  } catch (e) {
    set({ entriesByTracker: snap })
    persist()
    pushToast(`Couldn't clear: ${e.message}`)
  }
}

// ---- project milestone mutations ----
export async function toggleMilestone(tracker, milestoneId) {
  const snap = state.trackers
  set({
    trackers: patchTracker(tracker.uri, (t) => ({
      ...t,
      value: {
        ...t.value,
        updatedAt: nowIso(),
        milestones: (t.value.milestones || []).map((m) =>
          m.id === milestoneId ? { ...m, done: !m.done, doneAt: !m.done ? nowIso() : undefined } : m,
        ),
      },
    })),
  })
  persist()
  try {
    await svc.toggleMilestone(agent, did, tracker.rkey, milestoneId)
    persist()
  } catch (e) {
    set({ trackers: snap })
    persist()
    pushToast(`Update failed: ${e.message}`)
  }
}

export async function addMilestone(tracker, title) {
  const ms = { id: generateRkey(), title, done: false, order: (tracker.value.milestones || []).length }
  const snap = state.trackers
  set({
    trackers: patchTracker(tracker.uri, (t) => ({
      ...t,
      value: { ...t.value, updatedAt: nowIso(), milestones: [...(t.value.milestones || []), ms] },
    })),
  })
  persist()
  try {
    await svc.mutateProject(agent, did, tracker.rkey, (p) => ({ ...p, milestones: [...(p.milestones || []), ms] }))
    persist()
  } catch (e) {
    set({ trackers: snap })
    persist()
    pushToast(`Add failed: ${e.message}`)
  }
}

export async function removeMilestone(tracker, milestoneId) {
  const snap = state.trackers
  set({
    trackers: patchTracker(tracker.uri, (t) => ({
      ...t,
      value: { ...t.value, updatedAt: nowIso(), milestones: (t.value.milestones || []).filter((m) => m.id !== milestoneId) },
    })),
  })
  persist()
  try {
    await svc.mutateProject(agent, did, tracker.rkey, (p) => ({
      ...p,
      milestones: (p.milestones || []).filter((m) => m.id !== milestoneId),
    }))
    persist()
  } catch (e) {
    set({ trackers: snap })
    persist()
    pushToast(`Remove failed: ${e.message}`)
  }
}

// ---- tracker mutations ----
export async function createTracker(kind, fields) {
  const tempUri = `temp:${generateRkey()}`
  const t0 = nowIso()
  const temp = {
    kind,
    uri: tempUri,
    rkey: 'temp',
    cid: null,
    _pending: true,
    value: { $type: `to.atpota.tracker.${kind}`, visibility: 'unlisted', ...fields, createdAt: t0, updatedAt: t0 },
  }
  set({ trackers: [temp, ...state.trackers] })
  persist()
  try {
    const real = await svc.createTracker(agent, did, kind, fields)
    set({ trackers: state.trackers.map((t) => (t.uri === tempUri ? { ...real, kind } : t)) })
    persist()
    return real
  } catch (e) {
    set({ trackers: state.trackers.filter((t) => t.uri !== tempUri) })
    persist()
    pushToast(`Create failed: ${e.message}`)
    throw e
  }
}

export async function updateTracker(tracker, fields) {
  const snap = state.trackers
  set({ trackers: patchTracker(tracker.uri, (t) => ({ ...t, value: { ...t.value, ...fields, updatedAt: nowIso() } })) })
  persist()
  try {
    await svc.updateTracker(agent, did, tracker.kind, tracker.rkey, fields)
    persist()
  } catch (e) {
    set({ trackers: snap })
    persist()
    pushToast(`Update failed: ${e.message}`)
  }
}

export function toggleArchive(tracker) {
  const archived = !!tracker.value?.archivedAt
  return updateTracker(tracker, { archivedAt: archived ? undefined : nowIso() })
}
export function setVisibility(tracker, visibility) {
  return updateTracker(tracker, { visibility })
}

export async function deleteTracker(tracker) {
  const snapT = state.trackers
  const snapE = state.entriesByTracker
  const nextE = { ...snapE }
  delete nextE[tracker.uri]
  set({ trackers: snapT.filter((t) => t.uri !== tracker.uri), entriesByTracker: nextE })
  persist()
  try {
    await svc.deleteTracker(agent, did, tracker.kind, tracker.rkey)
    persist()
  } catch (e) {
    set({ trackers: snapT, entriesByTracker: snapE })
    persist()
    pushToast(`Delete failed: ${e.message}`)
  }
}

// ---- hooks / selectors ----
export function useTrackers() {
  return useSyncExternalStore(subscribe, () => state)
}
export function entriesFor(uri) {
  return state.entriesByTracker[uri] || []
}
export const refresh = load

// Pure helpers for the Quick Log layout, stored on the synced preferences
// record (preferences.value.quickLog). The layout is a personal UI arrangement,
// not social data — it lives with handedness/theme in the singleton `self`
// preferences record and syncs across devices offline-first like everything else.
//
// Shape: { items: QLItem[], removed: string[] }
//   QLItem =
//     | { type:'tracker', uri, size:'full'|'square', tap? }   // tap = one-tap action
//     | { type:'folder',  id, name, icon?, items: TrackerItem[] }   // one level of nesting
//   removed = tracker URIs the user explicitly UNPINNED (kept out of the sheet).
//
// A tracker that is neither arranged nor removed is shown as a trailing full row,
// so newly-created trackers always appear until the user arranges them. An empty
// config (no items, no removed) therefore renders every active tracker as a full
// row — the pre-customization default.

import { generateRkey } from './tid.js'
import { substrateOf, inputMethodOf } from '../constants/kinds.js'

export const QL_MODES = ['off', 'full', 'square']

// ---------- normalization ----------

function normTracker(it) {
  if (!it || typeof it !== 'object' || typeof it.uri !== 'string') return null
  const out = { type: 'tracker', uri: it.uri, size: it.size === 'square' ? 'square' : 'full' }
  // `tap` is the one-tap action for a square button (a preset id for a Number
  // tracker, 'done'/'missed' for a toggle Number). Migrate the legacy `presetId`.
  const tap = it.tap ?? it.presetId
  if (tap) out.tap = tap
  return out
}

function normItem(it) {
  if (!it || typeof it !== 'object') return null
  if (it.type === 'folder') {
    return {
      type: 'folder',
      id: it.id || generateRkey(),
      name: it.name || 'Folder',
      icon: it.icon || undefined,
      items: Array.isArray(it.items) ? it.items.map(normTracker).filter(Boolean) : [],
    }
  }
  return normTracker(it)
}

// Coerce whatever is on the record into a well-formed { items, removed }.
export function normalizeQuickLog(ql) {
  const items = Array.isArray(ql?.items) ? ql.items.map(normItem).filter(Boolean) : []
  const removed = Array.isArray(ql?.removed) ? ql.removed.filter((u) => typeof u === 'string') : []
  return { items, removed }
}

// ---------- queries ----------

// Every tracker URI referenced anywhere in the arrangement.
export function referencedUris(items) {
  const set = new Set()
  for (const it of items) {
    if (it.type === 'folder') (it.items || []).forEach((c) => set.add(c.uri))
    else set.add(it.uri)
  }
  return set
}

export function findItemSize(items, uri) {
  for (const it of items) {
    if (it.type === 'folder') {
      const c = (it.items || []).find((x) => x.uri === uri)
      if (c) return c.size
    } else if (it.uri === uri) return it.size
  }
  return null
}

export function findTap(items, uri) {
  for (const it of items) {
    if (it.type === 'folder') {
      const c = (it.items || []).find((x) => x.uri === uri)
      if (c) return c.tap
    } else if (it.uri === uri) return it.tap
  }
  return undefined
}

// A tracker's Quick Log mode ('off' | 'full' | 'square') from a normalized config.
// Unreferenced-and-not-removed defaults to 'full' (it shows as a trailing row).
export function modeFor({ items, removed }, uri) {
  if (removed.includes(uri)) return 'off'
  return findItemSize(items, uri) === 'square' ? 'square' : 'full'
}

// Resolve the stored config against the live (non-archived) trackers into a flat,
// ordered DISPLAY list. Drops references to missing/archived trackers and appends
// any active tracker that isn't arranged or removed as a trailing full row.
export function resolveLayout({ items, removed }, activeTrackers) {
  const activeByUri = new Map(activeTrackers.map((t) => [t.uri, t]))
  const out = []
  for (const it of items) {
    if (it.type === 'folder') {
      out.push({ ...it, items: (it.items || []).filter((c) => activeByUri.has(c.uri)) })
    } else if (activeByUri.has(it.uri)) {
      out.push(it)
    }
  }
  const referenced = referencedUris(items)
  const removedSet = new Set(removed)
  for (const t of activeTrackers) {
    if (!referenced.has(t.uri) && !removedSet.has(t.uri)) out.push({ type: 'tracker', uri: t.uri, size: 'full' })
  }
  return out
}

// ---------- mutations (all pure; return a new items array / config) ----------

// Remove a tracker URI from the top level and from every folder.
export function stripUri(items, uri) {
  return items
    .map((it) => (it.type === 'folder' ? { ...it, items: (it.items || []).filter((c) => c.uri !== uri) } : it))
    .filter((it) => it.type === 'folder' || it.uri !== uri)
}

export function setUriSize(items, uri, size) {
  const set = (c) => (c.uri === uri ? { ...c, size } : c)
  return items.map((it) => (it.type === 'folder' ? { ...it, items: (it.items || []).map(set) } : set(it)))
}

export function setTap(items, uri, tap) {
  const set = (c) => (c.uri === uri ? { ...c, tap: tap || undefined } : c)
  return items.map((it) => (it.type === 'folder' ? { ...it, items: (it.items || []).map(set) } : set(it)))
}

// Move one entry from `from` to `to` (splice it out, splice it in), never a
// swap: the rows between the two slots shift by one, which is what a dragged
// row reads as. Out-of-range or equal indices return the list untouched.
function moveIndex(list, from, to) {
  if (from === to || from < 0 || to < 0 || from >= list.length || to >= list.length) return list
  const next = list.slice()
  const [held] = next.splice(from, 1)
  next.splice(to, 0, held)
  return next
}

// Move a top-level item (a tracker or a folder) from `from` to `to`.
export function moveTopTo(items, from, to) {
  return moveIndex(items, from, to)
}

// Move a tracker inside the folder `folderId` from `from` to `to`.
export function moveChildTo(items, folderId, from, to) {
  return items.map((it) => {
    if (it.type !== 'folder' || it.id !== folderId) return it
    const kids = it.items || []
    const next = moveIndex(kids, from, to)
    return next === kids ? it : { ...it, items: next }
  })
}

export function addFolder(items, name) {
  const id = generateRkey()
  return { items: [...items, { type: 'folder', id, name: name?.trim() || 'Folder', items: [] }], id }
}

export function updateFolder(items, folderId, patch) {
  return items.map((it) => (it.type === 'folder' && it.id === folderId ? { ...it, ...patch } : it))
}

// Replace a folder with its children, promoted to the top level (keeps trackers).
export function ungroupFolder(items, folderId) {
  const out = []
  for (const it of items) {
    if (it.type === 'folder' && it.id === folderId) out.push(...(it.items || []).map((c) => ({ ...c })))
    else out.push(it)
  }
  return out
}

// Move a tracker to a folder (folderId) or back to the top level (null),
// preserving its size/preset. Appends a new top-level item if it wasn't present.
export function assignFolder(items, uri, folderId) {
  const size = findItemSize(items, uri) || 'full'
  const tap = findTap(items, uri)
  const entry = { type: 'tracker', uri, size }
  if (tap) entry.tap = tap
  const stripped = stripUri(items, uri)
  if (!folderId) return [...stripped, entry]
  let found = false
  const next = stripped.map((it) => {
    if (it.type === 'folder' && it.id === folderId) {
      found = true
      return { ...it, items: [...(it.items || []), entry] }
    }
    return it
  })
  return found ? next : [...stripped, entry]
}

// ---------- one-tap actions ----------

// The available one-tap actions for a square button, branched on substrate +
// inputMethod (not the retired `kind`):
//   number/toggle → done|missed;  number/{counter,value,rating} → presets
//   time          → start/stop the clock;  list → open to write
//   dataset       → open to add a row;  project → next
// `labelFor(preset)` formats a Number preset's label. Returns { options, def }.
export function tapOptions(tracker, labelFor) {
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  if (substrate === 'number' && input === 'toggle') {
    return { options: [{ value: 'done', label: 'Mark done' }, { value: 'missed', label: 'Mark missed' }], def: 'done' }
  }
  if (substrate === 'time') {
    return { options: [{ value: 'clock', label: 'Start / stop the clock' }], def: 'clock' }
  }
  if (substrate === 'project') {
    return { options: [{ value: 'next', label: 'Complete next milestone' }], def: 'next' }
  }
  if (substrate === 'list') {
    return { options: [{ value: 'write', label: 'Open to write' }], def: 'write' }
  }
  if (substrate === 'dataset') {
    return { options: [{ value: 'open', label: 'Open to add a row' }], def: 'open' }
  }
  // Number counter/value/rating → the tracker's user-defined presets.
  const presets = tracker.value?.presets || []
  return {
    options: presets.map((p) => ({ value: p.id, label: labelFor ? labelFor(p) : p.label || String(p.value) })),
    def: presets[0]?.id,
  }
}

// The effective one-tap action value for an item, falling back to the default.
export function resolveTap(tracker, item) {
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  const raw = item?.tap
  if (substrate === 'number' && input === 'toggle') return raw === 'missed' ? 'missed' : 'done'
  if (substrate === 'time') return 'clock'
  if (substrate === 'project') return 'next'
  if (substrate === 'list') return 'write'
  if (substrate === 'dataset') return 'open'
  const presets = tracker.value?.presets || []
  if (raw && presets.some((p) => p.id === raw)) return raw
  return presets[0]?.id
}

// Apply a Quick Log mode change from a tracker's settings. Returns a new config.
export function applyMode({ items, removed }, uri, mode) {
  if (mode === 'off') {
    return { items: stripUri(items, uri), removed: removed.includes(uri) ? removed : [...removed, uri] }
  }
  const size = mode === 'square' ? 'square' : 'full'
  const nextRemoved = removed.filter((u) => u !== uri)
  if (findItemSize(items, uri) != null) return { items: setUriSize(items, uri, size), removed: nextRemoved }
  return { items: [...items, { type: 'tracker', uri, size }], removed: nextRemoved }
}

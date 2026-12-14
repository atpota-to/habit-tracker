// The Trackers list's grouping and filtering (pure): folders as groups (an
// area in the UI, D-27; the code keeps `folder`), archived trackers, search,
// and the folder filter's words.
//
// Salvaged from the legacy `homeView.js`. One change (data-map §1.2): a
// group space's DESCRIPTOR folder (a folder record inside the space, written
// by `spaceService.writeSpaceDescriptor`, whose name is the group's name) is
// filtered out explicitly. The legacy code hid it only because such a folder
// has no members.
//
// A nameless folder reads 'Area' (utils/areas.js#AREA_WORDS.one, written out
// here because areas.js imports this file).

import { isSpaceUri } from './spaceUri.js'

/**
 * Is this folder a group space's descriptor rather than a folder of trackers?
 * Every folder the app creates lives in the public repo (`createFolder`); a
 * folder inside a space is the record that names that space.
 */
export function isSpaceDescriptor(folder) {
  return !!folder?.space || isSpaceUri(folder?.uri)
}

/** The folders that group trackers: descriptors and empty folders dropped. */
export function trackerFolders(folders) {
  return (folders || []).filter((f) => !isSpaceDescriptor(f) && (f.value?.members || []).length > 0)
}

/**
 * The live trackers in drawing order, cut into folder groups:
 * `[{ key, name, tracks }]`. A group with a null `name` is the ungrouped run
 * and needs no heading; once any folder group exists that run is named
 * "Everything else". With `folderUri` only that folder's trackers come back,
 * in one unnamed group (the filter already names it). A tracker in two
 * folders is drawn under both (boardGroups.js#countTrackers counts it once).
 */
export function groupTracks(trackers, folders, folderUri = null) {
  const live = (trackers || []).filter((t) => !t.value?.archivedAt)
  const list = trackerFolders(folders)
  if (folderUri) {
    const f = list.find((x) => x.uri === folderUri)
    const members = new Set(f?.value?.members || [])
    return [{ key: 'folder', name: null, tracks: live.filter((t) => members.has(t.uri)) }]
  }
  const groups = []
  const claimed = new Set()
  for (const f of list) {
    const members = f.value?.members || []
    const tracks = members.map((u) => live.find((t) => t.uri === u)).filter(Boolean)
    if (!tracks.length) continue
    for (const t of tracks) claimed.add(t.uri)
    groups.push({ key: f.uri, name: f.value?.name || 'Area', tracks })
  }
  const rest = live.filter((t) => !claimed.has(t.uri))
  if (rest.length) groups.push({ key: 'ungrouped', name: groups.length ? 'Everything else' : null, tracks: rest })
  return groups
}

/** The archived trackers, most recently archived first (still reachable, to unarchive). */
export function archivedTracks(trackers) {
  return (trackers || [])
    .filter((t) => t.value?.archivedAt)
    .slice()
    .sort((a, b) => String(b.value?.archivedAt || '').localeCompare(String(a.value?.archivedAt || '')))
}

/** Does a tracker's name or description hold every word of the query? */
export function matchesQuery(tracker, query) {
  const q = String(query || '').trim().toLowerCase()
  if (!q) return true
  const hay = `${tracker?.value?.name || ''} ${tracker?.value?.description || ''}`.toLowerCase()
  return q.split(/\s+/).every((w) => hay.includes(w))
}

/**
 * The folder filter's choices: All, then each folder that groups trackers,
 * as `[{ id, label }]`. Empty when there are no such folders.
 */
export function folderWords(folders) {
  const list = trackerFolders(folders)
  if (!list.length) return []
  return [{ id: 'all', label: 'All' }, ...list.map((f) => ({ id: f.uri, label: f.value?.name || 'Area' }))]
}

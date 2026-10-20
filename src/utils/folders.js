// Editing a folder's members (pure).
//
// Salvaged from the legacy `components/FolderSheet.jsx`. A folder stores its
// members as ordered at-uris, trackers AND challenges (`trackerStore
// .toggleFolderMember`). The editor only draws the members it can show (live
// trackers in the folder's own repo), so a reorder moves those and leaves
// every other member (an archived tracker, a challenge) in the slot it had.
// One fix (data-map §7.1): seeding the editor keeps challenge URIs; the legacy
// editor dropped every member that was not a tracker in the store, so saving
// a folder silently removed its challenges.

import { TRACKER_COLLECTIONS as C } from '../services/trackerService.js'
import { parseSpaceUri, isSpaceUri, sameRepo } from './spaceUri.js'

function collectionOf(uri) {
  if (isSpaceUri(uri)) return parseSpaceUri(uri)?.collection || null
  const m = /^at:\/\/[^/]+\/([^/]+)\/[^/]+$/.exec(uri || '')
  return m ? m[1] : null
}

/** Is this member URI a challenge? */
export function isChallengeUri(uri) {
  return collectionOf(uri) === C.challenge
}

/**
 * The members an editor starts from: the folder's own order, keeping the
 * trackers the store holds (archived ones too, so their slot survives) and
 * every challenge, and dropping URIs of trackers that no longer exist.
 */
export function seedMembers(folder, trackers) {
  const known = new Set((trackers || []).map((t) => t.uri))
  return (folder?.value?.members || []).filter((u) => typeof u === 'string' && (known.has(u) || isChallengeUri(u)))
}

/**
 * The trackers a folder can hold and draw: live ones in the folder's own repo
 * (a public folder must never list a space tracker's URI). For a new folder
 * pass `folder = null`, which means the public repo.
 */
export function folderCandidates(trackers, folder = null) {
  return (trackers || []).filter((t) => !t.value?.archivedAt && sameRepo(t, folder))
}

/** The members the editor draws, in order: the candidate trackers that are members. */
export function shownMembers(members, candidates) {
  return (members || []).map((u) => (candidates || []).find((t) => t.uri === u)).filter(Boolean)
}

/** The candidates not in the folder yet, in store order. */
export function outsideMembers(members, candidates) {
  const set = new Set(members || [])
  return (candidates || []).filter((t) => !set.has(t.uri))
}

/** Add (`into` true, at the end) or remove a member; unchanged when already so. */
export function setMember(members, uri, into) {
  const m = members || []
  if (into) return m.includes(uri) ? m : [...m, uri]
  return m.filter((x) => x !== uri)
}

/**
 * Move a drawn member from place `from` to place `to` in the DRAWN run (the
 * places `shownMembers` gives); hidden members keep their slots. Returns the
 * members unchanged for an out-of-range move.
 *
 * @param {string[]} members
 * @param {number} from @param {number} to
 * @param {(uri: string) => boolean} isShown  whether the editor draws a member
 */
export function moveMember(members, from, to, isShown) {
  const m = members || []
  const order = m.filter(isShown)
  if (from === to || from < 0 || to < 0 || from >= order.length || to >= order.length) return m
  order.splice(to, 0, order.splice(from, 1)[0])
  let k = 0
  return m.map((u) => (isShown(u) ? order[k++] : u))
}

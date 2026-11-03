// useArea(uri, { now, did }) → an area's page (P8.4, D-27): its folder, the
// private part the store holds for it, the join, and the edits, written at
// once through the store's one members chokepoint (`setAreaMembers`, which
// splits the order between the public folder and the part in the personal
// space: the leak rule), offline first like every other write.
//
//   folder        the area's folder (a public folder in your repo), or null
//   part          its private part (state.folderParts), or null
//   gate          whether a part may be written here: 'ready' | 'loading' | 'unavailable'
//   model         utils/areas.js#areaMembers: { members, order, missing, unavailable, … }
//   drawn         the members the page draws, in order: every tracker and
//                 project, and each challenge useChallengeList holds (one it
//                 doesn't hold is neither drawn nor counted, but keeps its
//                 slot in the order on every save)
//   items         useChallengeList's items, for the challenge rows
//   candidates(q) what Add offers (areas.js#areaCandidates): your trackers
//                 and challenges not in it, by Trackers' search; a tracker
//                 in your personal space only while the part can be written
//   add(uris)     at the end, in the order given
//   remove(uri)   with Undo, which puts it back in its slot
//   move(uri, ±1) up or down among the drawn members; the others keep their slots
//   saveDetails({ name, description })   the name and the description
//   deleteArea()  the folder and its part, with Undo (restoreArea)
//
// Every edit reads the area as it is at that moment (the current folder, its
// part and the store's trackers), so two quick edits never undo each other.
import { useCallback, useMemo, useRef } from 'react'
import {
  areaGateFor,
  areaMembersOf,
  deleteFolder,
  folderPartOf,
  getTrackerState,
  restoreArea,
  setAreaMembers,
  updateFolder,
  useAreaPartsState,
  useTrackers,
} from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { AREA_WORDS, areaCandidates, areaMembers, isAreaFolder, joinedOrder } from '../utils/areas.js'
import { moveMember } from '../utils/folders.js'
import { clampText } from '../utils/trackerDraft.js'
import { useChallengeList } from './useChallengeList.js'

/** An area's name: the folder lexicon's limits (graphemes, bytes). */
export const AREA_NAME_MAX = 100
export const AREA_NAME_BYTES = 200
/** Its description's. */
export const AREA_DESCRIPTION_MAX = 1000
export const AREA_DESCRIPTION_BYTES = 2000

const UNDO_TTL = 6000

/** A name and a description, trimmed and clamped to the lexicon's limits. */
export function cleanDetails({ name = '', description = '' } = {}) {
  return {
    name: clampText(String(name || '').trim(), AREA_NAME_MAX, AREA_NAME_BYTES).trim(),
    description: clampText(String(description || '').trim(), AREA_DESCRIPTION_MAX, AREA_DESCRIPTION_BYTES).trim(),
  }
}

// The folder `uri` names, when it is one of your areas.
function areaFolderOf(folders, uri, did) {
  if (!uri) return null
  return (folders || []).find((f) => f.uri === uri && isAreaFolder(f, { did })) || null
}

// What the page draws of a model: every tracker, and the challenges with a row.
function drawnOf(model, itemsByUri) {
  return (model?.members || []).filter((m) => m.kind !== 'challenge' || itemsByUri.has(m.uri))
}

// An area's name for a toast.
const areaName = (f) => f?.value?.name?.trim() || AREA_WORDS.one

// A member's name for a toast.
function memberName(m, itemsByUri) {
  if (!m) return 'It'
  if (m.kind === 'challenge') return itemsByUri.get(m.uri)?.challenge?.value?.name || m.record?.value?.name || 'The challenge'
  return m.record?.value?.name || 'It'
}

export function useArea(uri, { now = new Date(), did = null } = {}) {
  const store = useTrackers()
  // Re-renders when the parts or the space state change (the gate reads both).
  const partsState = useAreaPartsState()
  const { items } = useChallengeList(now)
  const folder = areaFolderOf(store.folders, uri, did)
  const part = folder ? folderPartOf(folder) : null
  const gate = folder ? areaGateFor(folder) : 'unavailable'
  const privateRead = !!partsState?.privateRead
  const challenges = useMemo(() => items.map((it) => it.challenge).filter(Boolean), [items])
  const itemsByUri = useMemo(() => new Map(items.map((it) => [it.uri, it])), [items])
  const model = useMemo(
    () => (folder ? areaMembers(folder, part, { trackers: store.trackers, challenges, privateRead }) : null),
    [folder, part, store.trackers, challenges, privateRead],
  )
  const drawn = useMemo(() => drawnOf(model, itemsByUri), [model, itemsByUri])

  // The latest of what an edit reads beside the store: the challenge rows.
  const latest = useRef(null)
  latest.current = { challenges, itemsByUri }

  // The area as it is now: the store's folder, its part and the join over
  // them. An edit starts from its `order`: the store's (areaMembersOf, which
  // keeps the members not drawn here in their slots), or before a whole load
  // this session the join alone, since a member the store doesn't hold yet
  // may only be unread (rule 9), as the store's own edits do.
  const current = useCallback(() => {
    const st = getTrackerState()
    const f = areaFolderOf(st.folders, uri, did)
    if (!f) return null
    const l = latest.current
    const m = areaMembersOf(f, { challenges: l.challenges })
    const order = st.loadedAt == null ? joinedOrder(f, folderPartOf(f)) : m.order
    return { folder: f, model: m, order, drawn: drawnOf(m, l.itemsByUri), itemsByUri: l.itemsByUri }
  }, [uri, did])

  const candidates = useCallback(
    (query = '') => {
      if (!model) return []
      const partSpace = gate === 'ready' ? partsState?.partSpace || null : null
      return areaCandidates(model.order, { trackers: store.trackers, challenges, partSpace, query })
    },
    [model, gate, partsState, store.trackers, challenges],
  )

  const add = useCallback(
    async (uris) => {
      const cur = current()
      const list = (uris || []).filter(Boolean)
      if (!cur || !list.length) return false
      const order = cur.order
      const next = [...order, ...list.filter((u, i) => !order.includes(u) && list.indexOf(u) === i)]
      if (next.length === order.length) return false
      const res = await setAreaMembers(cur.folder, next)
      return res?.ok !== false
    },
    [current],
  )

  const remove = useCallback(
    async (memberUri) => {
      const cur = current()
      if (!cur) return false
      const index = cur.order.indexOf(memberUri)
      if (index < 0) return false
      const name = memberName(
        cur.model.members.find((m) => m.uri === memberUri),
        cur.itemsByUri,
      )
      const res = await setAreaMembers(
        cur.folder,
        cur.order.filter((u) => u !== memberUri),
      )
      if (res?.ok === false) return false
      pushToast(`Removed ${name} from ${areaName(cur.folder)}.`, 'info', UNDO_TTL, {
        label: 'Undo',
        onAction: () => {
          const back = current()
          if (!back || back.order.includes(memberUri)) return undefined
          const order = [...back.order]
          order.splice(Math.min(index, order.length), 0, memberUri)
          return setAreaMembers(back.folder, order)
        },
      })
      return true
    },
    [current],
  )

  const move = useCallback(
    async (memberUri, dir) => {
      const cur = current()
      if (!cur) return null
      const shown = new Set(cur.drawn.map((m) => m.uri))
      const isShown = (u) => shown.has(u)
      const run = cur.order.filter(isShown)
      const from = run.indexOf(memberUri)
      const to = from + (dir < 0 ? -1 : 1)
      const next = moveMember(cur.order, from, to, isShown)
      if (from < 0 || next === cur.order) return null
      const res = await setAreaMembers(cur.folder, next)
      if (res?.ok === false) return null
      return { index: to, count: run.length }
    },
    [current],
  )

  const saveDetails = useCallback(
    async (details) => {
      const cur = current()
      const { name, description } = cleanDetails(details)
      if (!cur || !name) return false
      // An emptied description is taken off the record (the store drops the key).
      // Refused (a legacy area's private tracker can't be moved here): the
      // store has said why, and the details stay open.
      const res = await updateFolder(cur.folder, { name, description })
      return res?.ok !== false
    },
    [current],
  )

  // Deletes the area (its folder and its part) and says so with Undo. The
  // page goes first (`leave`), so it never draws the area as gone.
  const deleteArea = useCallback(
    async ({ leave } = {}) => {
      const cur = current()
      if (!cur) return false
      const name = areaName(cur.folder)
      leave?.()
      const snapshot = await deleteFolder(cur.folder)
      pushToast(`Deleted the ${name} ${AREA_WORDS.noun}. Its trackers are still here.`, 'info', UNDO_TTL, {
        label: 'Undo',
        onAction: () => restoreArea(snapshot),
      })
      return true
    },
    [current],
  )

  return { folder, part, gate, model, drawn, items, candidates, add, remove, move, saveDetails, deleteArea }
}

export default useArea

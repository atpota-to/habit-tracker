/**
 * Whether a project solo's Steps list is in EDIT mode — shared between the
 * body (ProjectDetail, which draws the rename / reorder / remove controls)
 * and the foot (SoloFoot, which carries Solo-Project.dc.html's "Edit list"
 * escape word at its right edge).
 *
 * They sit in different subtrees under two different parents (RecordView and
 * TrackerDetailSheet), so the flag is a module store rather than a prop
 * threaded through both. It is pure screen state: nothing is written, nothing
 * is persisted, and it resets when the solo changes track.
 */
import { useSyncExternalStore } from 'react'

let uri = null
let on = false
const listeners = new Set()

function emit() {
  listeners.forEach((l) => l())
}

function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

/** True while `trackerUri`'s Steps list is being edited. */
export function useStepsEdit(trackerUri) {
  return useSyncExternalStore(
    subscribe,
    () => on && uri === trackerUri,
    () => false,
  )
}

/** Flip it. A different track always starts closed. */
export function toggleStepsEdit(trackerUri) {
  on = uri === trackerUri ? !on : true
  uri = trackerUri
  emit()
}

/** Close it (a solo unmounting, a step added, the track changing). */
export function closeStepsEdit() {
  if (!on) return
  on = false
  emit()
}

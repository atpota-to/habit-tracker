// The board's one pending Undo ("Removed Mood · Undo", plan P6.8), held so a
// sheet that opens over the board can take it away first. On a phone the
// toast region sits above where the tab bar is, which is over the last lines
// of a sheet, and it stays pressable there (an open sheet leaves the toast
// region live). Opening another sheet is moving on from the removal, so its
// Undo goes, rather than covering that sheet's words.
import { dismissToast } from '../../state/toastStore.js'

let pending = null

/** Hold the toast just pushed (its id from pushToast); one held at a time. */
export function holdUndo(id) {
  if (pending != null && pending !== id) dismissToast(pending)
  pending = id
}

/** Take the held Undo away, if it is still showing. */
export function dropUndo() {
  if (pending == null) return
  dismissToast(pending)
  pending = null
}

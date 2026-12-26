// When a press last took an account out of its row, in the Accounts sheet's
// or the sign-in page's Edit: signed out of, or forgotten. Another row, or
// the same one with another button on it, comes up under the finger then, so
// the two share one instant: the end of a double press on Sign out is no
// Forget, and the end of one on Forget signs nobody out.
import { wasRead } from '../../utils/readFirst.js'

let movedAt = -Infinity

export function rowMoved() {
  movedAt = performance.now()
}

/** Was the press at `pressed` made for the rows as they are now? */
export const rowWasRead = (pressed) => wasRead(pressed, movedAt)

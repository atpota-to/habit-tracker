// A log made by the press itself: from the sheet behind the tab bar's plus
// (D-76), where a count goes up by its step and a yes or no is done, and a
// count's own plus wherever it is drawn (a row, a board's tile, its page's
// foot). A toast says what was logged, with Undo: a yes or no's button takes
// its press back, a count's has no other way to. Over the sheet's page it says
// where the day stands too; beside a count's own plus the page shows it.
// What is said and what Undo writes are utils/addSheet.js's.
import { clearDay, editDay, entriesFor, stepCounter, tapToggle, trackerByUri } from '../state/trackerStore.js'
import { dismissToast, pushToast } from '../state/toastStore.js'
import { dayKey } from '../utils/dates.js'
import { ADD_WORDS, loggedWords, undoFor } from '../utils/addSheet.js'

/** The day's figure as stored, null with none. */
function dayValue(uri, date) {
  const value = entriesFor(uri).find((e) => e?.value?.date === date)?.value?.value
  return value == null ? null : Number(value) || 0
}

// The last one's toast. Another log takes its place, or a glass after a glass
// would stack one Undo on another.
let said = null

/** Log `tile`'s tracker now. The store says why itself when it can't. */
export async function logNow(tile) {
  const tracker = trackerByUri(tile.uri)
  if (!tracker) return
  const date = dayKey(new Date())
  const before = dayValue(tile.uri, date)
  // Ticked meanwhile (another device's, just loaded): a press never takes it back.
  const isDone = tile.press === 'done' && before >= 1
  const res = tile.press === 'step' ? await stepCounter(tracker, tile.step, { date }) : isDone ? { ok: true } : await tapToggle(tracker, entriesFor(tile.uri))
  if (!res?.ok) return
  if (said != null) dismissToast(said)
  const undo = isDone ? null : { label: ADD_WORDS.undo, onAction: () => takeBack(tile, date, before) }
  said = pushToast(loggedWords(tile, tracker, tile.inView ? null : res.value), 'success', 2500, undo)
}

/** A count's own plus: its step (scaled, as stepCounter takes it) added to today. */
export const stepNow = (tracker, step) => logNow({ uri: tracker.uri, name: tracker.value?.name || 'Untitled', press: 'step', step: step || 1, inView: true })

/** Undo: the day as it was, less whatever has been logged since. */
function takeBack(tile, date, before) {
  const tracker = trackerByUri(tile.uri)
  const plan = tracker && undoFor(tile, { before, now: dayValue(tile.uri, date) })
  if (!plan) return
  if (plan.action === 'step') stepCounter(tracker, plan.step, { date })
  else if (plan.action === 'set') editDay(tracker, date, plan.value)
  // Only what this app wrote: a record of another app's on that day stays (D-59).
  else clearDay(tracker, date, { own: true })
}

// The log sheet's day, and what a change of it re-seeds (pure; LogSheet.jsx,
// asserted by scripts/check-trackers.mjs).

import { logDateFor } from '../../utils/trackerPageLog.js'

/**
 * The day the sheet logs to: an entry's own day; an edit's day as it was
 * opened (a number day edited from History keeps its date when the clock
 * passes midnight, rather than moving with "today" or "yesterday"); else the
 * day picker's choice read against `now`.
 */
export function sheetDate({ entry = null, edit = false, initialDate = null, day = 'today', picked = null, now = new Date() } = {}) {
  if (entry) return entry.value?.date || null
  if (edit && initialDate) return initialDate
  return logDateFor(day, picked, now)
}

/**
 * What the inputs re-seed from when the sheet's subject changes, given the
 * last one seeded (`{ uri, rkey, date, found }`, `found` whether the entry
 * being edited is in the store): 'all' for another tracker or entry, or the
 * entry turning up; 'day' when only the day changed and the figure (an
 * amount, a count, a rating, a yes or no) wasn't touched, so it reads the
 * new day's; '' when nothing needs it. A day change never clears what was
 * typed: a row, a note, a session's times. Nor does the entry going from
 * the store while it is edited (deleted on another device): what was typed
 * stays, to be saved as a new entry.
 */
export function reseedFor(prev, next, { figureTouched = false } = {}) {
  if (!prev || prev.uri !== next.uri || prev.rkey !== next.rkey || (!prev.found && next.found)) return 'all'
  if (prev.date === next.date || figureTouched) return ''
  return 'day'
}

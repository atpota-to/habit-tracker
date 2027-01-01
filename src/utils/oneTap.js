// The one-tap action a tracker offers in a list row (D4's Trackers list, Home
// when no check-in is due): what the button says and what pressing it does.
// The check-in is optional (D-15), so every tracker must be loggable from a
// row in one tap or one sheet. Pure: the hook (hooks/useOneTap.js) binds the
// result to the store and the log sheet.
import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { hasConnection } from './connection.js'
import { todayValueScaled } from './metrics.js'
import { toStored } from './scale.js'
import { formatNum } from './format.js'
import { libraryOf } from './library.js'
import { isReadOnly } from './limits.js'

/**
 * What a "sheet" action's button says in a row, and its whole name for
 * assistive tech: Rate a rating, Note a journal, Pick a choice list, else
 * Log. Every row that draws the action words it here (Trackers, Home, an
 * area), so the same tracker never reads "Log" in one place and "Rate" in
 * another.
 * @returns {{ text: string, ariaLabel: string }}
 */
export function sheetWord(tracker) {
  const name = tracker?.value?.name || 'this tracker'
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  if (substrate === 'list') {
    return input === 'choice' ? { text: 'Pick', ariaLabel: `Pick one for ${name}` } : { text: 'Note', ariaLabel: `Add a note to ${name}` }
  }
  if (substrate === 'number' && input === 'rating') return { text: 'Rate', ariaLabel: `Rate ${name}` }
  return { text: 'Log', ariaLabel: `Log ${name}` }
}

/**
 * @param {object} tracker   a store tracker ({ uri, value })
 * @param {Array}  entries   its entries (state.entriesByTracker[uri] or [])
 * @param {object|null} running  state.runningTimer
 * @returns {null | {
 *   action: 'toggle'|'step'|'sheet'|'start'|'stop'|'open'|'library',
 *   label: string,        the visible word ('Done', '+1', 'Log', 'Start', 'Stop', 'Open';
 *                         Books' 'Add', Films' 'Log', which open their sheet, D-31)
 *   ariaLabel: string,    the full name for assistive tech (a toggle's never
 *                         changes: pressed says whether it is done)
 *   done: boolean,        logged today (a toggle that's done, a counter above 0)
 *   pressed: boolean|null a toggle's pressed state (aria-pressed), else null
 *   step: number|null,    a counter's step (scaled)
 * }}
 * null when the tracker takes no action from a row (archived, past the free
 * limit, auto-tracked).
 */
export function oneTapFor(tracker, entries = [], running = null) {
  if (!tracker?.uri) return null
  const v = tracker.value || {}
  const name = v.name || 'this tracker'
  const substrate = substrateOf(tracker)
  // Past the free limit a clock already running can still be stopped (D-43).
  const stoppable = substrate === 'time' && !v.archivedAt && running && running.trackerUri === tracker.uri
  if (isReadOnly(tracker) && !stoppable) return null

  if (substrate === 'number') {
    // Books and Films (D-31) take another app's record, through their own sheet.
    const library = libraryOf(tracker)
    if (library === 'books') return { action: 'library', label: 'Add', ariaLabel: `Add a book to ${name}`, done: false, pressed: null, step: null }
    if (library === 'films') return { action: 'library', label: 'Log', ariaLabel: `Log a film in ${name}`, done: false, pressed: null, step: null }
    if (hasConnection(tracker)) return null
    const input = inputMethodOf(tracker) || 'value'
    const today = todayValueScaled(entries)
    const logged = today != null
    if (input === 'toggle') {
      const done = (today || 0) >= 1
      // A toggle button keeps one name and says done by aria-pressed, so a
      // reader hears "Stretch done today, toggle button, pressed".
      return {
        action: 'toggle',
        label: 'Done',
        ariaLabel: `${name} done today`,
        done,
        pressed: done,
        step: null,
      }
    }
    if (input === 'counter') {
      // A counter's step is a real number (value.entry.step);
      // stepCounter takes the scaled delta.
      const scale = v.scale || 0
      const stepReal = Number(v.entry?.step) > 0 ? Number(v.entry.step) : 1
      const step = toStored(stepReal, scale) || 1
      return {
        action: 'step',
        label: `+${formatNum(stepReal)}`,
        ariaLabel: `Add ${formatNum(stepReal)} to ${name}`,
        done: (today || 0) > 0,
        pressed: null,
        step,
      }
    }
    return { action: 'sheet', label: 'Log', ariaLabel: `Log ${name}`, done: logged, pressed: null, step: null }
  }

  if (substrate === 'time') {
    const mine = running && running.trackerUri === tracker.uri
    return mine
      ? { action: 'stop', label: 'Stop', ariaLabel: `Stop the clock on ${name}`, done: false, pressed: null, step: null }
      : { action: 'start', label: 'Start', ariaLabel: `Start the clock on ${name}`, done: false, pressed: null, step: null }
  }

  if (substrate === 'list' || substrate === 'dataset') {
    return { action: 'sheet', label: 'Log', ariaLabel: `Log ${name}`, done: false, pressed: null, step: null }
  }

  // Games keep score on their page; projects tick steps on theirs.
  return { action: 'open', label: 'Open', ariaLabel: `Open ${name}`, done: false, pressed: null, step: null }
}

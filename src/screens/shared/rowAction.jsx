// A tracker row's one-tap button (D4), built once from the one-tap model
// (utils/oneTap.js, hooks/useOneTap.js), so every list that draws a tracker
// (Trackers, an area, Home) gives it the same button: a check for a yes/no,
// a plus or "+250" for a counter, Rate, Note, Pick or Log for the log sheet,
// Start and Stop for a clock, Open for a project, Add or Log for a library.
import { Icons } from '../../ui'
import { trackerPath } from '../../app/nav.js'
import { stopClockWithToast } from '../../hooks/useTrackerClock.js'
import { sheetWord } from '../../utils/oneTap.js'

/**
 * @param {object} tracker  the store's tracker
 * @param {object|null} tap  useOneTap(tracker)
 * @param {{ before?: () => void }} [options]  `before` runs first on a press
 *   (Home pins the row where it is)
 * @returns {object|undefined} ui/TrackerRow's `action`
 */
export function rowActionFor(tracker, tap, { before } = {}) {
  if (!tap) return undefined
  const press = (run) => () => {
    before?.()
    return run()
  }
  const base = { label: tap.ariaLabel, onClick: press(tap.onPress) }
  switch (tap.action) {
    case 'toggle':
      return { ...base, kind: 'toggle', icon: <Icons.check size={20} strokeWidth={2.6} />, pressed: tap.pressed }
    case 'step':
      // "+1" is a plus; a larger step says how much ("+250").
      return tap.label === '+1' ? { ...base, icon: <Icons.plus size={20} /> } : { ...base, text: tap.label }
    case 'start':
      return { ...base, wide: true, icon: <Icons.play size={12} />, text: 'Start' }
    case 'stop':
      // The store pushes no success toast for a stop; every Stop says what it logged (data-map §2.8).
      return { label: tap.ariaLabel, wide: true, kind: 'solid', icon: <Icons.stop size={12} />, text: 'Stop', onClick: press(stopClockWithToast) }
    case 'open':
      return { label: tap.ariaLabel, text: tap.label, href: trackerPath(tracker.uri) }
    case 'library':
      return { ...base, text: tap.label }
    default: {
      const word = sheetWord(tracker)
      return { ...base, label: word.ariaLabel, text: word.text }
    }
  }
}

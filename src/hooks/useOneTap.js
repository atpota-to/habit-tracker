// Binds utils/oneTap.js#oneTapFor to the store, the clock and the log sheet:
// one call gives a list row its button (D4, Home without a due check-in).
import { useCallback } from 'react'
import { tapToggle, useClock, useTrackers } from '../state/trackerStore.js'
import { stepNow } from './logNow.js'
import { startClockWithToast, stopClockWithToast } from './useTrackerClock.js'
import { openLibrarySheet, openLogSheet } from '../app/overlays.js'
import { openTracker } from '../app/nav.js'
import { oneTapFor } from '../utils/oneTap.js'

/**
 * @param {object} tracker
 * @returns {null | (ReturnType<typeof oneTapFor> & { onPress: () => void })}
 */
export function useOneTap(tracker) {
  const { entriesByTracker } = useTrackers()
  const { running } = useClock()
  const entries = (tracker && entriesByTracker?.[tracker.uri]) || []
  const tap = oneTapFor(tracker, entries, running)
  const action = tap?.action
  const step = tap?.step

  const onPress = useCallback(() => {
    if (!tracker) return
    switch (action) {
      case 'toggle':
        return void tapToggle(tracker, entries)
      // No second press takes a count back, so its toast has Undo.
      case 'step':
        return void stepNow(tracker, step)
      // Starting stops a clock running elsewhere; both say what they logged.
      case 'start':
        return void startClockWithToast(tracker)
      case 'stop':
        return void stopClockWithToast()
      case 'sheet':
        return void openLogSheet(tracker.uri)
      case 'library':
        return void openLibrarySheet(tracker.uri)
      case 'open':
        return void openTracker(tracker.uri)
      default:
        return undefined
    }
  }, [tracker, entries, action, step])

  return tap ? { ...tap, onPress } : null
}

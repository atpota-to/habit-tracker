// Binds utils/oneTap.js#oneTapFor to the store, the clock and the log sheet:
// one call gives a list row its button (D4, Home without a due check-in).
import { useCallback } from 'react'
import { stepCounter, tapToggle, startClock, stopClock, useClock, useTrackers } from '../state/trackerStore.js'
import { openLogSheet } from '../app/overlays.js'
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
      case 'step':
        return void stepCounter(tracker, step || 1)
      case 'start':
        return void startClock(tracker)
      case 'stop':
        return void stopClock()
      case 'sheet':
        return void openLogSheet(tracker.uri)
      case 'open':
        return void openTracker(tracker.uri)
      default:
        return undefined
    }
  }, [tracker, entries, action, step])

  return tap ? { ...tap, onPress } : null
}

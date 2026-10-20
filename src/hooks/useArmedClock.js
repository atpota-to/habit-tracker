import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers, useClock, startClock, stopClock } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatDurationPadded } from '../utils/duration.js'
import { armedClockTracker, elapsedSeconds, readLastClock, timeTrackers, writeLastClock } from '../utils/clock.js'

/**
 * useArmedClock() → the one clock, and the time tracker a "Start" puts it on.
 *
 *   running          the store's `runningTimer`, or null
 *   runningTracker   the tracker it runs on, or null
 *   armed            the running tracker, else the one this device used last,
 *                    else the only time tracker; null when the person must choose
 *   timeTrackers     the live time trackers
 *   seconds          the running clock's elapsed seconds, ticking once a second
 *   category         the running category, else the armed tracker's first
 *   start(tracker?)  start a clock (on `tracker`, else the armed one) with its
 *                    first category; remembers it for next time. Returns false
 *                    when there is nothing to start (the caller asks which)
 *   stop()           stop and log it, toasting "Logged 1h 06m" (the store does not)
 *
 * The clock is the store's PDS singleton, so it follows the account across
 * devices; only "which tracker this device used last" is local. Salvaged from
 * the legacy `TracksTransport.jsx`, `ClockBar.jsx` and `ChooserPage.jsx`.
 */
export function useArmedClock() {
  const { trackers } = useTrackers()
  const { running } = useClock()
  const { session } = useAuth()
  const did = session?.did
  const [, setTick] = useState(0)

  useEffect(() => {
    if (!running) return undefined
    const id = setInterval(() => setTick((n) => n + 1), 1000)
    return () => clearInterval(id)
  }, [running])

  const runningTracker = running ? trackers.find((t) => t.uri === running.trackerUri) || null : null
  const armed = armedClockTracker(trackers, running, readLastClock(did))
  const seconds = running ? elapsedSeconds(running.startedAt) : 0
  const category = running?.category || (armed ? (armed.value?.categories || [])[0] || null : null)

  const start = useCallback(
    (tracker) => {
      // Called as an event handler, the argument is an event, not a tracker.
      const t = tracker?.uri ? tracker : armed
      if (!t) return false
      writeLastClock(did, t.uri)
      startClock(t, { category: (t.value?.categories || [])[0] || null })
      return true
    },
    [armed, did],
  )

  const stop = useCallback(async () => {
    const logged = running ? elapsedSeconds(running.startedAt) : 0
    const res = await stopClock()
    if (res?.ok) pushToast(`Logged ${formatDurationPadded(logged)}`, 'info', 2500)
    return res
  }, [running])

  return { running, runningTracker, armed, timeTrackers: timeTrackers(trackers), seconds, category, start, stop }
}

export default useArmedClock

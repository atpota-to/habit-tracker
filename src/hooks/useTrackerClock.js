// useTrackerClock() → the one running clock (state.runningTimer) and how long
// it has run, ticking once a second while it runs and not at all otherwise:
// `{ running, liveSeconds, liveFor(uri) }`. `liveFor(uri)` is the elapsed
// seconds when the clock is on that tracker, else 0 (a time tracker's
// reading counts its running session toward today).
//
// Also the clock's two writes with their words (data-map §2.8: every stop
// says what it logged): startClockWithToast and stopClockWithToast.
import { useEffect, useState } from 'react'
import { entriesFor, getTrackerState, startClock, stopClock, trackerByUri, useClock } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { elapsedSeconds } from '../utils/clock.js'
import { formatDurationPadded } from '../utils/duration.js'

const nameOf = (uri) => trackerByUri(uri)?.value?.name || 'the other tracker'

/** The category a new session starts in: the tracker's last session's, if it still has it. */
export function lastCategoryFor(tracker) {
  const cats = tracker?.value?.categories || []
  if (!cats.length) return null
  const list = entriesFor(tracker.uri)
  for (let i = list.length - 1; i >= 0; i--) {
    const c = list[i]?.value?.choice
    if (c && cats.includes(c)) return c
  }
  return null
}

/** Stop the running clock and say what it logged ("Logged 1h 06m of Reading"). */
export async function stopClockWithToast() {
  const run = getTrackerState().runningTimer
  if (!run) return null
  const secs = elapsedSeconds(run.startedAt)
  const res = await stopClock()
  if (res?.ok) pushToast(`Logged ${formatDurationPadded(secs)} of ${nameOf(run.trackerUri)}`, 'success', 2500)
  return res
}

/**
 * Start a tracker's clock. One clock runs at a time, so a clock running on
 * another tracker is stopped and logged first, and the toast says so. With no
 * `category` it starts in the tracker's last session's category.
 */
export async function startClockWithToast(tracker, { category } = {}) {
  if (!tracker?.uri) return null
  const run = getTrackerState().runningTimer
  const other = run && run.trackerUri !== tracker.uri ? run : null
  const secs = other ? elapsedSeconds(other.startedAt) : 0
  const prior = await startClock(tracker, { category: category !== undefined ? category : lastCategoryFor(tracker) })
  if (other && prior?.ok) {
    pushToast(`Logged ${formatDurationPadded(secs)} of ${nameOf(other.trackerUri)}. ${tracker.value?.name || 'This tracker'} is running now.`, 'success', 3500)
  }
  return prior
}

export function useTrackerClock() {
  const { running } = useClock()
  const [, setTick] = useState(0)
  useEffect(() => {
    if (!running) return undefined
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [running])
  const liveSeconds = running ? elapsedSeconds(running.startedAt) : 0
  const liveFor = (uri) => (running && running.trackerUri === uri ? liveSeconds : 0)
  return { running, liveSeconds, liveFor }
}

export default useTrackerClock

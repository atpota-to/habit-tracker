import { useEffect, useState } from 'react'

import Btn from './mt/Btn.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { useClock, startClock, stopClock } from '../state/clockStore.js'
import { openCreate, openQuickLog } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { substrateOf } from '../constants/kinds.js'
import { formatDuration } from '../utils/duration.js'
import { clockReading, elapsedSeconds, readLastClock, writeLastClock } from '../utils/homeView.js'

/**
 * THE TRANSPORT — the dock's 72px action row on Tracks and on the Log
 * (docs/multitrack.md §G, Week.dc.html and Log.dc.html).
 *
 * `Stop 0:42` while a clock runs, otherwise `Record`, which arms the time track
 * this device used last; with more than one and none used yet it asks
 * (`onChoose`), and with no time track at all the button is a real disabled
 * button that says so beside it. Then the armed track's two quiet lines, and
 * `+ Mark` at the reachable edge.
 *
 * It reads the clock itself rather than taking the elapsed as a prop, so the
 * figure can tick once a second without re-registering the screen's whole
 * chrome spec every second.
 */
function TracksTransport({ onChoose, desktop = false }) {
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

  const timeTracks = trackers.filter((t) => substrateOf(t) === 'time' && !t.value?.archivedAt)
  const runningTracker = running ? trackers.find((t) => t.uri === running.trackerUri) : null
  const armedUri = readLastClock(did)
  const armed = runningTracker || timeTracks.find((t) => t.uri === armedUri) || (timeTracks.length === 1 ? timeTracks[0] : null)
  const secs = running ? elapsedSeconds(running.startedAt) : 0

  const stop = async () => {
    const logged = secs
    const res = await stopClock()
    if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'info', 2500)
  }

  const record = () => {
    if (!armed) {
      onChoose()
      return
    }
    writeLastClock(did, armed.uri)
    startClock(armed, { category: (armed.value?.categories || [])[0] || null })
  }

  const category = running?.category || (armed ? (armed.value?.categories || [])[0] : null)
  const size = desktop ? 's' : 'l'

  return (
    <>
      {running ? (
        <Btn
          variant="rec"
          size={size}
          onClick={stop}
          ariaLabel={`Stop recording ${runningTracker?.value?.name || 'the clock'}`}
        >
          {`Stop ${clockReading(secs)}`}
        </Btn>
      ) : (
        <Btn
          variant="rec"
          size={size}
          onClick={record}
          disabled={timeTracks.length === 0}
          ariaLabel={armed ? `Start recording ${armed.value?.name}` : 'Start recording'}
        >
          Record
        </Btn>
      )}

      {/* Week.dc.html's two quiet lines. The desk foot has none (the running
          clip is named in the inspector and in the strip under the bar), so
          the row there is buttons and the nav words. */}
      {desktop ? null : (
        <span className="mt-home-armed">
          <span className="mt-dim">{running ? 'Recording' : armed ? 'Armed' : 'No time track'}</span>
          <span>
            {armed ? armed.value?.name || 'Untitled' : 'Make one to put a clock on it'}
            {armed && category ? ` · ${category}` : ''}
          </span>
        </span>
      )}

      <Btn variant="line" size={size} onClick={openQuickLog}>
        + Mark
      </Btn>
      {desktop ? (
        <Btn variant="line" size={size} onClick={openCreate}>
          + Track
        </Btn>
      ) : null}
    </>
  )
}

export default TracksTransport

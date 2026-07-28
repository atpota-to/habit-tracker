import { useState, useEffect } from 'react'
import { Square } from 'lucide-react'
import { useClock, stopClock } from '../state/clockStore.js'
import { trackerByUri } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatClock, formatDuration } from '../utils/duration.js'
import Btn from './grain/Btn.jsx'

// The one-clock-per-account telltale. In Grain a running clock is normally the
// ROW itself filling (RunningBand), so this global version is the smallest
// honest form of that: a bordered strip — paper, one hairline, no glass, no pill
// — carrying the tracker's name, the elapsed time (a LIVE value, which is what
// the accent is for) and a stop target. Its position and reachable side are the
// stylesheet's job (`.g-clock-chip` follows `[data-hand]`).
//
// The name opens the tracker; the square stops the clock and logs the session.
// Renders nothing when no clock is running.
export default function RunningClockChip() {
  const { running } = useClock()
  const [, setTick] = useState(0)

  useEffect(() => {
    if (!running) return
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [running])

  if (!running) return null

  const tracker = trackerByUri(running.trackerUri)
  const name = tracker?.value?.name || 'Tracker'
  const secs = Math.max(0, Math.floor((Date.now() - Date.parse(running.startedAt)) / 1000))

  const stop = async () => {
    const logged = secs
    const res = await stopClock()
    if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'success', 2500)
  }

  // No live region on purpose — the readout ticks every second and would spam
  // screen readers; the stop button's label carries the state.
  return (
    <div className="g-clock-chip">
      <button
        type="button"
        className="g-inline g-nowrap"
        onClick={() => openDetail(running.trackerUri)}
        aria-label={`Clock running on ${name} — open tracker`}
      >
        <span className="g-trunc">{name}</span>
        <span className="g-num">{formatClock(secs)}</span>
      </button>
      <Btn iconOnly variant="quiet" onClick={stop} ariaLabel="Stop the clock and log" icon={<Square size={14} />} />
    </div>
  )
}

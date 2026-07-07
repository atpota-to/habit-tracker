import { useState, useEffect } from 'react'
import { Square } from 'lucide-react'
import TrackerGlyph from './TrackerGlyph.jsx'
import { useClock, stopClock } from '../state/clockStore.js'
import { trackerByUri } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatClock, formatDuration } from '../utils/duration.js'

// The one-clock-per-account telltale: a small floating glass chip (chrome —
// blur is on budget) above the bottom nav while a session runs anywhere in the
// app. Glyph + name open the tracker; the accent square stops the clock and
// logs the session. Renders nothing when no clock is running.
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

  // No live region on purpose — the readout ticks every second and would
  // spam screen readers; the stop button's label carries the state.
  return (
    <div className="clock-chip">
      <button
        type="button"
        className="clock-chip-open"
        onClick={() => openDetail(running.trackerUri)}
        aria-label={`Clock running on ${name} — open tracker`}
      >
        <span className="clock-chip-glyph" aria-hidden="true">
          <TrackerGlyph icon={tracker?.value?.icon} substrate="time" size={12} />
        </span>
        <span className="clock-chip-name truncate">{name}</span>
        <span className="clock-chip-time tnum">{formatClock(secs)}</span>
      </button>
      <button type="button" className="clock-chip-stop" onClick={stop} aria-label="Stop the clock and log">
        <Square size={12} />
      </button>
    </div>
  )
}

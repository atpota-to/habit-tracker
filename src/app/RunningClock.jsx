// RunningClock: the slim strip that shows a running clock anywhere in the
// app, with Stop (data-map §6.15; P6.4 polishes it: categories, the
// cross-device states, reconciling double stops). The shell draws it at the
// top of the content column. Renders nothing while no clock runs.
//
// It is a labelled region (a landmark), since it sits outside <main> in the
// shell. It ticks once a second, so the elapsed time is not a live region; the
// timer's name carries the reading for a screen reader, and Stop is named by
// its tracker.
import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { useClock, stopClock, trackerByUri } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatDuration } from '../utils/duration.js'
import { elapsedSeconds } from '../utils/clock.js'
import { labelOf } from '../utils/labels.js'
import { Button, Icons, formatElapsed } from '../ui'
import { trackerPath } from './nav.js'
import s from './RunningClock.module.css'

export default function RunningClock({ className }) {
  const { running } = useClock()
  const [, setTick] = useState(0)
  const [stopping, setStopping] = useState(false)

  useEffect(() => {
    if (!running) return undefined
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [running])

  if (!running) return null

  const tracker = trackerByUri(running.trackerUri)
  const name = tracker?.value?.name || 'Tracker'
  const color = labelOf(tracker) || 'grey'
  const secs = elapsedSeconds(running.startedAt)
  const what = running.category ? `${name} · ${running.category}` : name

  const stop = async () => {
    if (stopping) return
    setStopping(true)
    const logged = elapsedSeconds(running.startedAt)
    try {
      const res = await stopClock()
      if (res?.ok) pushToast(`Logged ${formatDuration(logged)} of ${name}`, 'success', 2500)
    } finally {
      setStopping(false)
    }
  }

  return (
    <div className={[s.strip, className].filter(Boolean).join(' ')} data-label={color} role="region" aria-label="Running clock">
      <span className={s.dot} aria-hidden="true" />
      <Link to={trackerPath(running.trackerUri)} className={s.name}>
        {what}
      </Link>
      <span className={s.elapsed} role="timer" aria-live="off" aria-label={`${name}, running for ${formatDuration(secs)}`}>
        {formatElapsed(secs)}
      </span>
      <Button
        variant="secondary"
        size="sm"
        icon={<Icons.stop size={16} />}
        busy={stopping}
        busyLabel="Stopping"
        onClick={stop}
        aria-label={`Stop ${name}`}
      >
        Stop
      </Button>
    </div>
  )
}

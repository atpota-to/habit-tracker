// RunningClock: the strip that shows the one running clock anywhere in the
// app (plan P6.4; data-map §2.8, §6.15). The clock is the PDS singleton
// (trackerStore.runningTimer), so a clock started on another device shows
// here too, and Stop here ends it there.
//
//   ● Reading · Fiction ⌄                    42:00   ■ Stop
//
// The dot and the band are the tracker's colour; the name opens the
// tracker; the category is a native select that changes the running
// session's category (setClockCategory, synced with the clock); Stop saves
// the session and says what it logged ("Logged 42m of Reading").
//
// Where it sits: on a phone, just above the tab bar, under the thumb; on a
// page that brings its own bottom bar (data-tabbar="off"), at the top
// instead, so it never covers that bar; on desktop, at the top of the content
// column, sticky as the page scrolls. It hides on its own tracker's page,
// which shows the same clock with its own Stop. The CSS module places it
// (RunningClock.module.css says how it shares the safe areas with the shell).
//
// It is a labelled region (a landmark), since it sits outside <main>. It
// ticks once a second, so the elapsed time is not a live region; the timer's
// name carries the reading, and Stop is named by its tracker.
import { useEffect, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { setClockCategory, useClock, useTrackers } from '../state/trackerStore.js'
import { stopClockWithToast } from '../hooks/useTrackerClock.js'
import { formatDuration } from '../utils/duration.js'
import { categoryChoices, clockModel } from '../utils/timeTracking.js'
import { labelOf } from '../utils/labels.js'
import { Button, Icons, Select, formatElapsed } from '../ui'
import { trackerPath } from './nav.js'
import s from './RunningClock.module.css'

const strip = (p) => String(p || '').replace(/\/+$/, '')

export default function RunningClock({ className }) {
  const { running } = useClock()
  const { trackers } = useTrackers()
  const { pathname } = useLocation()
  const [, setTick] = useState(0)
  const [stopping, setStopping] = useState(false)

  useEffect(() => {
    if (!running) return undefined
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [running])

  if (!running) return null
  const clock = clockModel(running, trackers)
  const href = trackerPath(running.trackerUri)
  // Its own page draws this clock already (the head, Running now, Stop in the foot).
  if (strip(pathname) === strip(href)) return null

  const tracker = trackers.find((t) => t.uri === running.trackerUri)
  const color = labelOf(tracker) || 'grey'
  const cats = clock.categories

  const stop = async () => {
    if (stopping) return
    setStopping(true)
    try {
      await stopClockWithToast()
    } finally {
      setStopping(false)
    }
  }

  return (
    <div
      className={[s.strip, className].filter(Boolean).join(' ')}
      data-label={color}
      data-clock-strip=""
      role="region"
      aria-label="Running clock"
    >
      <span className={s.dot} aria-hidden="true" />
      <span className={s.what}>
        <Link to={href} className={s.name}>
          {clock.name}
        </Link>
        {cats.length > 0 ? (
          <>
            <span className={s.sep} aria-hidden="true">
              ·
            </span>
            <Select
              className={s.category}
              look="bare"
              size="sm"
              label={`Category of the running ${clock.name} session`}
              value={running.category || ''}
              options={categoryChoices(cats, running.category)}
              onChange={(c) => setClockCategory(c || null)}
            />
          </>
        ) : running.category ? (
          <span className={s.plain}>{` · ${running.category}`}</span>
        ) : null}
      </span>
      <span className={s.elapsed} role="timer" aria-live="off" aria-label={`${clock.name}, running for ${formatDuration(clock.seconds)}`}>
        <span aria-hidden="true">{formatElapsed(clock.seconds)}</span>
      </span>
      <Button
        variant="label"
        color={color}
        size="sm"
        icon={<Icons.stop size={16} />}
        busy={stopping}
        busyLabel="Stopping"
        onClick={stop}
        aria-label={`Stop ${clock.name}`}
        className={s.stop}
      >
        Stop
      </Button>
    </div>
  )
}

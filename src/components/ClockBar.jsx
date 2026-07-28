import { useState, useEffect } from 'react'
import { useClock, startClock, stopClock, cancelClock, setClockCategory } from '../state/clockStore.js'
import { trackerByUri } from '../state/trackerStore.js'
import { openTimeEntry } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatClock, formatDuration } from '../utils/duration.js'
import RunningBand from './grain/RunningBand.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Banner from './grain/Banner.jsx'

// Time entry control — the RUNNING BAND. The row itself is the clock: press and
// hold to start, tap to stop, and the fill grows in real time. Categories stay a
// chip strip above it.
//
// Three states, unchanged: idle (category preselect + hold to start + a manual
// session), running HERE (live readout, tappable category, tap to stop, a
// two-tap discard), and running ELSEWHERE (one clock per account — a note plus
// a hold-to-switch that commits the other session first, in the store). The
// running session is a PDS singleton; a session record only exists once Stop
// fires.

const elapsedSeconds = (startedAt) => Math.max(0, Math.floor((Date.now() - Date.parse(startedAt)) / 1000))
// RunningBand ticks in ms; the app speaks whole seconds everywhere else.
const fmtClock = (ms) => formatClock(Math.floor(ms / 1000))

export default function ClockBar({ tracker }) {
  const { running } = useClock()
  const categories = tracker.value?.categories || []
  const mine = running?.trackerUri === tracker.uri
  const [pick, setPick] = useState(null) // idle-state category preselection
  const [confirmCancel, setConfirmCancel] = useState(false)

  useEffect(() => {
    setPick(null)
    setConfirmCancel(false)
  }, [tracker.uri])

  // An armed discard quietly stands down if it isn't confirmed.
  useEffect(() => {
    if (!confirmCancel) return
    const t = setTimeout(() => setConfirmCancel(false), 4000)
    return () => clearTimeout(t)
  }, [confirmCancel])

  const name = tracker.value?.name || 'Session'

  // ---- running on THIS tracker ----
  if (mine) {
    const stop = async () => {
      const logged = elapsedSeconds(running.startedAt)
      const res = await stopClock()
      if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'success', 2500)
    }
    const discard = () => {
      cancelClock()
      setConfirmCancel(false)
      pushToast('Session discarded', 'info', 2000)
    }
    return (
      <>
        <ChipStrip aria-label="Session category">
          {categories.map((c) => (
            <Chip
              key={c}
              selected={running.category === c}
              onClick={() => setClockCategory(running.category === c ? null : c)}
            >
              {c}
            </Chip>
          ))}
          {confirmCancel ? (
            <Chip key="discard" ghost className="g-neg" onClick={discard}>
              Discard session?
            </Chip>
          ) : (
            <Chip key="discard" ghost onClick={() => setConfirmCancel(true)} ariaLabel="Discard without logging">
              Discard
            </Chip>
          )}
        </ChipStrip>
        <RunningBand
          label={name}
          category={running.category || undefined}
          running
          startedAt={running.startedAt}
          format={fmtClock}
          onStop={stop}
          ariaLabel={`${name}, stop the clock`}
        />
      </>
    )
  }

  // ---- running on ANOTHER tracker ----
  if (running) {
    const other = trackerByUri(running.trackerUri)
    const switchHere = async () => {
      const prevSecs = elapsedSeconds(running.startedAt)
      const prevName = other?.value?.name || 'the other tracker'
      const res = await startClock(tracker, { category: pick }) // stops + logs the other one
      // Only claim we logged it if the prior session actually committed (not a
      // deleted/archived source, which the store keeps or discards silently).
      if (res?.ok) pushToast(`Logged ${formatDuration(prevSecs)} on ${prevName}`, 'success', 2500)
    }
    return (
      <>
        <Banner>Clock running on {other?.value?.name || 'another tracker'}</Banner>
        <RunningBand
          label={name}
          running={false}
          format={fmtClock}
          idleLabel="Hold to switch here"
          onStart={switchHere}
          ariaLabel={`${name}, switch the clock here`}
        />
      </>
    )
  }

  // ---- idle ----
  return (
    <>
      <ChipStrip aria-label="Session category">
        {categories.map((c) => (
          <Chip key={c} selected={pick === c} onClick={() => setPick(pick === c ? null : c)}>
            {c}
          </Chip>
        ))}
        <Chip key="manual" ghost onClick={() => openTimeEntry(tracker.uri)} ariaLabel="Add a session manually">
          + Session
        </Chip>
      </ChipStrip>
      <RunningBand
        label={name}
        category={pick || undefined}
        running={false}
        format={fmtClock}
        idleLabel="Hold to start"
        onStart={() => startClock(tracker, { category: pick })}
        ariaLabel={`${name}, start the clock`}
      />
    </>
  )
}

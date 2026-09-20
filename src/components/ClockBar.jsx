import { useState, useEffect } from 'react'
import { useClock, startClock, stopClock, cancelClock, setClockCategory } from '../state/clockStore.js'
import { trackerByUri } from '../state/trackerStore.js'
import { openTimeEntry } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatDuration } from '../utils/duration.js'
import { haptic } from '../utils/haptics.js'
import { HAPTIC } from './mt/constants.js'
import { hoursMins } from '../utils/timeline.js'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'

/**
 * The time track's foot — MULTITRACK §G (Solo-Time.dc.html's transport).
 *
 * Two lines: the category WORDS with `Add past` at their right, then the one
 * primary — `Stop 0:42` while a clock runs here, `Start` when it does not, and
 * `Start here` when the account's one clock is running on another track (the
 * store stops and commits that one first).
 *
 * The running clock is a PDS SINGLETON, so a session started on one device is
 * stopped correctly on another: this row only reports the intents and prints
 * the elapsed it is given. A record only exists once Stop fires.
 */

const elapsedSeconds = (startedAt) => Math.max(0, Math.floor((Date.now() - Date.parse(startedAt)) / 1000))

function useTick(active) {
  const [, set] = useState(0)
  useEffect(() => {
    if (!active) return undefined
    const id = setInterval(() => set((n) => n + 1), 1000)
    return () => clearInterval(id)
  }, [active])
}

export default function ClockBar({ tracker }) {
  const { running } = useClock()
  const categories = tracker.value?.categories || []
  const mine = running?.trackerUri === tracker.uri
  const [pick, setPick] = useState(null) // idle-state category preselection
  const [confirmCancel, setConfirmCancel] = useState(false)
  useTick(!!mine)

  useEffect(() => {
    setPick(null)
    setConfirmCancel(false)
  }, [tracker.uri])

  // An armed discard quietly stands down if it isn't confirmed.
  useEffect(() => {
    if (!confirmCancel) return undefined
    const t = setTimeout(() => setConfirmCancel(false), 4000)
    return () => clearTimeout(t)
  }, [confirmCancel])

  const name = tracker.value?.name || 'Session'
  const addPast = (
    <Btn
      variant="text"
      size="s"
      className="mt-right"
      onClick={() => openTimeEntry(tracker.uri)}
      ariaLabel="Add a past session"
    >
      Add past
    </Btn>
  )

  // ---- running on THIS tracker ----
  if (mine) {
    const secs = elapsedSeconds(running.startedAt)
    const stop = async () => {
      haptic(HAPTIC.clockStop)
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
      <div className="mt-solo-foot">
        <div className="mt-solo-foot-row">
          {categories.length ? (
            <Words
              className="mt-grow"
              value={running.category || null}
              onChange={(c) => setClockCategory(running.category === c ? null : c)}
              options={categories.map((c) => ({ id: c, label: c }))}
              ariaLabel="Session category"
            />
          ) : (
            <span className="mt-grow" />
          )}
          {addPast}
        </div>
        <div className="mt-solo-foot-row">
          <Btn variant="stop" size="l" onClick={stop} ariaLabel={`Stop recording ${name}`}>
            Stop {hoursMins(secs)}
          </Btn>
          {confirmCancel ? (
            <Btn variant="text" size="s" className="mt-neg" onClick={discard}>
              Discard this session?
            </Btn>
          ) : (
            <Btn
              variant="text"
              size="s"
              onClick={() => setConfirmCancel(true)}
              ariaLabel="Discard the session without logging it"
            >
              Discard
            </Btn>
          )}
        </div>
      </div>
    )
  }

  // ---- running on ANOTHER tracker ----
  if (running) {
    const other = trackerByUri(running.trackerUri)
    const switchHere = async () => {
      haptic(HAPTIC.clockStart)
      const prevSecs = elapsedSeconds(running.startedAt)
      const prevName = other?.value?.name || 'the other track'
      const res = await startClock(tracker, { category: pick }) // stops + logs the other one
      if (res?.ok) pushToast(`Logged ${formatDuration(prevSecs)} on ${prevName}`, 'success', 2500)
    }
    return (
      <div className="mt-solo-foot">
        <div className="mt-solo-foot-row">
          <span className="mt-s mt-dim mt-grow mt-ellipsis">
            The clock is running on {other?.value?.name || 'another track'}.
          </span>
          {addPast}
        </div>
        <div className="mt-solo-foot-row">
          <Btn variant="rec" size="l" onClick={switchHere} ariaLabel={`Move the clock to ${name}`}>
            Start here
          </Btn>
        </div>
      </div>
    )
  }

  // ---- idle ----
  return (
    <div className="mt-solo-foot">
      <div className="mt-solo-foot-row">
        {categories.length ? (
          <Words
            className="mt-grow"
            value={pick}
            onChange={(c) => setPick(pick === c ? null : c)}
            options={categories.map((c) => ({ id: c, label: c }))}
            ariaLabel="Session category"
          />
        ) : (
          <span className="mt-grow" />
        )}
        {addPast}
      </div>
      <div className="mt-solo-foot-row">
        <Btn variant="rec" size="l" onClick={() => {
            haptic(HAPTIC.clockStart)
            startClock(tracker, { category: pick })
          }} ariaLabel={`Start recording ${name}`}>
          Start
        </Btn>
      </div>
    </div>
  )
}

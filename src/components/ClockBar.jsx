import { useState, useEffect } from 'react'
import { Play, Square, Plus, X } from 'lucide-react'
import { useClock, startClock, stopClock, cancelClock, setClockCategory } from '../state/clockStore.js'
import { trackerByUri } from '../state/trackerStore.js'
import { openTimeEntry } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatClock, formatDuration } from '../utils/duration.js'

// Time footer control — the start/stop clock for a Time tracker's detail sheet.
// Three states: idle (category preselect chips + Start + a small manual '+'),
// running HERE (mono ticking readout, tappable category, Stop, a two-tap
// discard), and running ELSEWHERE (one clock per account — a mono caption plus
// a 'Switch here' Start that commits the other session first, in clockStore).
// The running session is device-local; a record only exists once Stop fires.

const elapsedSeconds = (startedAt) => Math.max(0, Math.floor((Date.now() - Date.parse(startedAt)) / 1000))

export default function ClockBar({ tracker }) {
  const { running } = useClock()
  const categories = tracker.value?.categories || []
  const mine = running?.trackerUri === tracker.uri
  const [pick, setPick] = useState(null) // idle-state category preselection
  const [confirmCancel, setConfirmCancel] = useState(false)
  const [, setTick] = useState(0)

  useEffect(() => {
    setPick(null)
    setConfirmCancel(false)
  }, [tracker.uri])

  // Tick the elapsed readout once a second while OUR clock runs (the store
  // deliberately holds no interval — consumers derive from startedAt).
  useEffect(() => {
    if (!mine) return
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [mine])

  // An armed discard quietly stands down if it isn't confirmed.
  useEffect(() => {
    if (!confirmCancel) return
    const t = setTimeout(() => setConfirmCancel(false), 4000)
    return () => clearTimeout(t)
  }, [confirmCancel])

  // ---- running on THIS tracker ----
  if (mine) {
    const secs = elapsedSeconds(running.startedAt)
    // Tap the category chip to cycle current → next → … → none → first.
    const cycleCategory = () => {
      if (!categories.length) return
      const idx = running.category ? categories.indexOf(running.category) : -1
      setClockCategory(idx + 1 >= categories.length ? null : categories[idx + 1])
    }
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
      <div className="clockbar grow">
        <div className="clockbar-row">
          <div className="clockbar-readout tnum" aria-live="polite">
            {formatClock(secs)}
          </div>
          {categories.length > 0 && (
            <button
              type="button"
              className={`chip choice-chip clockbar-cat${running.category ? ' chip-active' : ''}`}
              onClick={cycleCategory}
              title="Change category"
            >
              <span className="truncate">{running.category || 'No category'}</span>
            </button>
          )}
          <span className="grow" />
          {confirmCancel ? (
            <button className="btn btn-danger btn-lg" onClick={discard}>
              Discard
            </button>
          ) : (
            <button
              className="btn btn-icon btn-ghost clockbar-x"
              onClick={() => setConfirmCancel(true)}
              aria-label="Discard this session"
              title="Discard without logging"
            >
              <X size={16} />
            </button>
          )}
          <button className="btn btn-primary btn-lg" onClick={stop}>
            <Square size={18} /> Stop
          </button>
        </div>
      </div>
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
      // deleted/archived source, which clockStore keeps or discards silently).
      if (res?.ok) pushToast(`Logged ${formatDuration(prevSecs)} on ${prevName}`, 'success', 2500)
    }
    return (
      <div className="clockbar grow">
        <div className="clockbar-row">
          <span className="clockbar-elsewhere grow">Clock running on {other?.value?.name || 'another tracker'}</span>
          <button className="btn btn-primary btn-lg" onClick={switchHere}>
            <Play size={18} /> Switch here
          </button>
        </div>
      </div>
    )
  }

  // ---- idle ----
  return (
    <div className="clockbar grow">
      {categories.length > 0 && (
        <div className="clockbar-cats">
          {categories.map((c) => (
            <button
              key={c}
              type="button"
              className={`chip choice-chip${pick === c ? ' chip-active' : ''}`}
              onClick={() => setPick(pick === c ? null : c)}
            >
              {c}
            </button>
          ))}
        </div>
      )}
      <div className="clockbar-row">
        <button
          type="button"
          className="btn btn-lg btn-note"
          onClick={() => openTimeEntry(tracker.uri)}
          aria-label="Add a session manually"
          title="Add a session manually"
        >
          <Plus size={20} />
        </button>
        <button className="btn btn-primary btn-lg grow" onClick={() => startClock(tracker, { category: pick })}>
          <Play size={18} /> Start
        </button>
      </div>
    </div>
  )
}

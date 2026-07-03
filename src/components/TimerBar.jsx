import { useState, useRef, useEffect } from 'react'
import { Play, Square, Plus } from 'lucide-react'
import { logNumber } from '../state/trackerStore.js'
import { toStored } from '../utils/scale.js'

// Timer footer control — a live start/stop stopwatch plus a manual duration
// entry. Both ADD to today's total (many sessions accrue into one day), stored
// as a scaled int in the tracker's unit (default minutes). The stopwatch tracks
// wall-clock elapsed via a ref so a re-render can't drift the count.
function fmtClock(secs) {
  const m = Math.floor(secs / 60)
  const s = secs % 60
  return `${m}:${String(s).padStart(2, '0')}`
}

export default function TimerBar({ tracker, note, onLogged }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const unit = v.unit || 'min'
  const [running, setRunning] = useState(false)
  const [elapsed, setElapsed] = useState(0) // seconds shown while running
  const [manual, setManual] = useState('')
  const startRef = useRef(0)

  useEffect(() => {
    setRunning(false)
    setElapsed(0)
    setManual('')
  }, [tracker.uri])

  useEffect(() => {
    if (!running) return
    const id = setInterval(() => setElapsed(Math.floor((Date.now() - startRef.current) / 1000)), 250)
    return () => clearInterval(id)
  }, [running])

  const logMinutes = async (minutes) => {
    if (!(minutes > 0)) return false
    const res = await logNumber(tracker, toStored(minutes, scale), { op: 'add', note: note || undefined })
    if (res?.ok !== false) onLogged?.()
    return res?.ok !== false
  }

  const start = () => {
    startRef.current = Date.now()
    setElapsed(0)
    setRunning(true)
  }
  const stop = async () => {
    setRunning(false)
    const secs = Math.floor((Date.now() - startRef.current) / 1000)
    const ok = await logMinutes(secs / 60)
    if (ok) setElapsed(0)
  }
  const logManual = async () => {
    const n = Number(manual)
    if (manual === '' || Number.isNaN(n)) return
    const ok = await logMinutes(n)
    if (ok) setManual('')
  }

  if (running) {
    return (
      <div className="timer-bar grow">
        <div className="timer-readout tnum" aria-live="polite">{fmtClock(elapsed)}</div>
        <button className="btn btn-lg btn-primary grow" onClick={stop}>
          <Square size={18} /> Stop &amp; log
        </button>
      </div>
    )
  }

  return (
    <div className="timer-bar grow">
      <input
        className="log-input tnum grow"
        type="number"
        inputMode="decimal"
        placeholder={unit}
        value={manual}
        onChange={(e) => setManual(e.target.value)}
        onKeyDown={(e) => e.key === 'Enter' && logManual()}
        aria-label={`Add ${unit}`}
      />
      {manual !== '' ? (
        <button className="btn btn-primary btn-lg" onClick={logManual}>
          <Plus size={18} /> Add
        </button>
      ) : (
        <button className="btn btn-primary btn-lg" onClick={start}>
          <Play size={18} /> Start
        </button>
      )}
    </div>
  )
}

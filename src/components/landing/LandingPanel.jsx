import { useState, useEffect } from 'react'
import { Play, Square } from 'lucide-react'
import { formatClock } from '../../utils/duration.js'

// The hero's right-hand instrument panel for the Mission Deck layout: a small
// "today at a glance" dashboard of real tracker readouts sitting on glass over
// the live sky. One tile is genuinely live (the stopwatch ticks and toggles);
// the rest are static readouts. Throwaway local state, no auth/store, so it
// runs on the logged-out page.

// A fixed two-row habit heatmap (levels 0..3), deterministic, not random.
const HEAT = [
  2, 1, 3, 0, 2, 3, 1, 2, 0, 3, 1, 2, 3, 1, 0, 2, 1, 3, 2, 1,
  1, 3, 2, 0, 1, 2, 3, 1, 2, 0, 3, 2, 1, 3, 2, 1, 0, 2, 3, 3,
]
const SLEEP = [62, 74, 52, 88, 100, 70, 80] // % of goal, per weekday
const RACE = [
  { r: 1, name: 'maya', pct: 92 },
  { r: 2, name: 'you', pct: 81, me: true },
  { r: 3, name: 'devin', pct: 64 },
]

export default function LandingPanel() {
  const [running, setRunning] = useState(true)
  const [secs, setSecs] = useState(41 * 60 + 12)

  useEffect(() => {
    if (!running) return
    const id = setInterval(() => setSecs((s) => s + 1), 1000)
    return () => clearInterval(id)
  }, [running])

  return (
    <div className="lp-panel" aria-hidden="true">
      <div className="lp-tile lp-tile-heat">
        <span className="lp-tile-lbl">Morning run · 12-day streak</span>
        <div className="lp-heat">
          {HEAT.map((lvl, i) => (
            <span key={i} className="lp-heatcell" data-lvl={lvl} />
          ))}
        </div>
      </div>

      <div className="lp-tile lp-tile-clock">
        <span className="lp-tile-lbl">Deep work · today</span>
        <span className="lp-readout tnum">{formatClock(secs)}</span>
        <div className="lp-clock-row">
          <button
            type="button"
            className={`lp-clock-btn${running ? ' running' : ''}`}
            onClick={() => setRunning((v) => !v)}
            aria-label={running ? 'Stop the timer' : 'Start the timer'}
          >
            {running ? <Square size={13} strokeWidth={2.5} /> : <Play size={13} strokeWidth={2.5} />}
            {running ? 'Stop' : 'Start'}
          </button>
          <span className="lp-chip-mini">Reading</span>
        </div>
      </div>

      <div className="lp-tile lp-tile-sleep">
        <span className="lp-tile-lbl">Hours slept · goal 8</span>
        <div className="lp-bars">
          {SLEEP.map((h, i) => (
            <span key={i} className={`lp-bar${h >= 100 ? ' hit' : ''}`} style={{ height: `${h}%` }} />
          ))}
        </div>
      </div>

      <div className="lp-tile lp-tile-board">
        <span className="lp-tile-lbl">Summer reading race</span>
        <div className="lp-board">
          {RACE.map((row) => (
            <div key={row.name} className={`lp-brow${row.me ? ' me' : ''}`}>
              <span className="lp-brank tnum">{row.r}</span>
              <span className="lp-bname">{row.name}</span>
              <span className="lp-btrack"><span style={{ width: `${row.pct}%` }} /></span>
            </div>
          ))}
        </div>
      </div>
    </div>
  )
}

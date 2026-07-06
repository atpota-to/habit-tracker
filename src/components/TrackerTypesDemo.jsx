import { useState, useEffect } from 'react'
import { Check, Plus, Flame, Play, Square } from 'lucide-react'
import { SUBSTRATE_ORDER, SUBSTRATE_META } from '../constants/kinds.js'
import { formatClock, formatDuration } from '../utils/duration.js'
import SubstrateIcon from './SubstrateIcon.jsx'

// A small, self-contained interactive showcase of the five tracker substrates.
// Each preview is live-tappable (toggle days for a Number, run the stopwatch for
// Time, jot a List note, add a row to a Dataset, check off Project milestones)
// but backed by throwaway local state — no auth/store, so it works on the
// logged-out landing page. The active substrate's color drives the whole panel
// via a --k custom property.

const DAY_LABELS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
const PROJECT_STEPS = ['Sketch the idea', 'Build the MVP', 'Get feedback', 'Ship it']

// trailing run of `true` values = the current streak
function trailingStreak(days) {
  let n = 0
  for (let i = days.length - 1; i >= 0; i--) {
    if (!days[i]) break
    n++
  }
  return n
}

export default function TrackerTypesDemo() {
  const [substrate, setSubstrate] = useState('number')

  const [days, setDays] = useState([true, true, true, false, true, true, true])
  const [logs, setLogs] = useState([
    { t: '8:12 AM', text: 'Planted the tomato starts' },
    { t: '6:40 PM', text: 'Frost warning tonight — covered the beds' },
  ])
  const [logInput, setLogInput] = useState('')
  const [rows, setRows] = useState([
    { exercise: 'Squat', reps: 5, weight: 100 },
    { exercise: 'Bench', reps: 8, weight: 70 },
  ])
  const [proj, setProj] = useState([true, true, false, false])

  // Time: a live stopwatch. Start accumulates seconds; Stop files the elapsed
  // session under the picked category (throwaway state — a real one commits to
  // the PDS via clockStore).
  const [clockCat, setClockCat] = useState('Deep work')
  const [clockRunning, setClockRunning] = useState(false)
  const [clockSecs, setClockSecs] = useState(0)
  const [sessions, setSessions] = useState([
    { cat: 'Reading', secs: 1500 },
    { cat: 'Deep work', secs: 3300 },
  ])

  useEffect(() => {
    if (!clockRunning) return
    const id = setInterval(() => setClockSecs((s) => s + 1), 1000)
    return () => clearInterval(id)
  }, [clockRunning])

  const toggleClock = () => {
    if (clockRunning) {
      if (clockSecs > 0) setSessions((ss) => [...ss.slice(-2), { cat: clockCat, secs: clockSecs }])
      setClockSecs(0)
      setClockRunning(false)
    } else {
      setClockRunning(true)
    }
  }

  const toggleDay = (i) => setDays((d) => d.map((v, j) => (j === i ? !v : v)))
  const addLog = () => {
    const text = logInput.trim()
    if (!text) return
    setLogs((l) => [...l.slice(-2), { t: 'Just now', text }])
    setLogInput('')
  }
  const addRow = () => {
    const next = ['Deadlift', 'Row', 'Press', 'Curl'][rows.length % 4]
    setRows((r) => [...r.slice(-3), { exercise: next, reps: 5, weight: 60 + r.length * 10 }])
  }
  const toggleStep = (i) => setProj((s) => s.map((v, j) => (j === i ? !v : v)))

  const projDone = proj.filter(Boolean).length
  const meta = SUBSTRATE_META[substrate]

  return (
    <div className="lt-stage" style={{ '--k': meta.color, '--k-soft': meta.soft }}>
      <div className="lt-tabs" role="tablist" aria-label="Tracker types">
        {SUBSTRATE_ORDER.map((s) => (
          <button
            key={s}
            type="button"
            role="tab"
            aria-selected={s === substrate}
            className={`lt-tab${s === substrate ? ' active' : ''}`}
            style={{ '--k': SUBSTRATE_META[s].color }}
            onClick={() => setSubstrate(s)}
          >
            <SubstrateIcon substrate={s} size={15} strokeWidth={2.25} />
            <span>{SUBSTRATE_META[s].label}</span>
          </button>
        ))}
      </div>

      <p className="lt-blurb">{meta.blurb}</p>

      <div className="lt-preview">
        {substrate === 'number' && (
          <div className="lt-habit">
            <div className="lt-days">
              {days.map((on, i) => (
                <button
                  key={i}
                  type="button"
                  className={`lt-day${on ? ' on' : ''}`}
                  onClick={() => toggleDay(i)}
                  aria-pressed={on}
                  aria-label={`Toggle day ${i + 1}`}
                >
                  <span className="lt-day-lbl">{DAY_LABELS[i]}</span>
                  <span className="lt-day-dot">{on && <Check size={14} strokeWidth={3} />}</span>
                </button>
              ))}
            </div>
            <div className="lt-stat">
              <Flame size={14} /> {trailingStreak(days)}-day streak
            </div>
          </div>
        )}

        {substrate === 'time' && (
          <div className="lt-clock">
            <div className="lt-clock-cats">
              {['Deep work', 'Reading'].map((c) => (
                <button
                  key={c}
                  type="button"
                  className={`lt-clock-cat${clockCat === c ? ' on' : ''}`}
                  onClick={() => setClockCat(c)}
                  aria-pressed={clockCat === c}
                >
                  {c}
                </button>
              ))}
            </div>
            <div className="lt-clock-main">
              <span className="lt-clock-readout tnum">{formatClock(clockSecs)}</span>
              <button
                type="button"
                className={`lt-clock-btn${clockRunning ? ' running' : ''}`}
                onClick={toggleClock}
                aria-label={clockRunning ? 'Stop the clock' : 'Start the clock'}
              >
                {clockRunning ? <Square size={14} strokeWidth={2.5} /> : <Play size={14} strokeWidth={2.5} />}
                {clockRunning ? 'Stop' : 'Start'}
              </button>
            </div>
            <ul className="lt-clock-list">
              {sessions.map((s, i) => (
                <li key={i} className="lt-clock-item">
                  <span className="lt-clock-cat-lbl">{s.cat}</span>
                  <span className="lt-clock-dur tnum">{formatDuration(s.secs)}</span>
                </li>
              ))}
            </ul>
          </div>
        )}

        {substrate === 'list' && (
          <div className="lt-log">
            <ul className="lt-log-list">
              {logs.map((e, i) => (
                <li key={i} className="lt-log-item">
                  <span className="lt-log-time">{e.t}</span>
                  <span className="lt-log-text">{e.text}</span>
                </li>
              ))}
            </ul>
            <div className="lt-log-compose">
              <input
                value={logInput}
                onChange={(e) => setLogInput(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && addLog()}
                placeholder="Write an entry…"
                aria-label="Write a list entry"
              />
              <button type="button" onClick={addLog} disabled={!logInput.trim()} aria-label="Add entry">
                <Plus size={16} />
              </button>
            </div>
          </div>
        )}

        {substrate === 'dataset' && (
          <div className="lt-form">
            <div className="lt-form-table">
              <div className="lt-form-row lt-form-head">
                <span>Exercise</span>
                <span>Reps</span>
                <span>Weight</span>
              </div>
              {rows.map((r, i) => (
                <div key={i} className="lt-form-row">
                  <span>{r.exercise}</span>
                  <span className="tnum">{r.reps}</span>
                  <span className="tnum">{r.weight} kg</span>
                </div>
              ))}
            </div>
            <button type="button" className="lt-form-add" onClick={addRow}>
              <Plus size={15} /> Add a row
            </button>
          </div>
        )}

        {substrate === 'project' && (
          <div className="lt-proj">
            <ul className="lt-steps">
              {PROJECT_STEPS.map((label, i) => (
                <li key={i}>
                  <button
                    type="button"
                    className={`lt-step${proj[i] ? ' done' : ''}`}
                    onClick={() => toggleStep(i)}
                    aria-pressed={proj[i]}
                  >
                    <span className="lt-check">{proj[i] && <Check size={13} strokeWidth={3} />}</span>
                    <span className="lt-step-lbl">{label}</span>
                  </button>
                </li>
              ))}
            </ul>
            <div className="lt-bar">
              <span style={{ width: `${(projDone / proj.length) * 100}%` }} />
            </div>
          </div>
        )}
      </div>

      <p className="lt-hint">Tap to try it →</p>
    </div>
  )
}

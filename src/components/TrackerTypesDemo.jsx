import { useState } from 'react'
import { Check, Plus, Minus, Flame } from 'lucide-react'
import { KIND_ORDER, KIND_META } from '../constants/kinds.js'
import KindIcon from './KindIcon.jsx'

// A small, self-contained interactive showcase of the five tracker kinds. Each
// preview is live-tappable (toggle days, nudge a target, adjust an average,
// check off milestones, jot a logbook note) but backed by throwaway local state —
// no auth/store, so it works on the logged-out landing page. The active kind's
// color drives the whole panel via a --k custom property.

const DAY_LABELS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
const PROJECT_STEPS = ['Sketch the idea', 'Build the MVP', 'Get feedback', 'Ship it']

const clamp = (n, lo, hi) => Math.max(lo, Math.min(hi, n))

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
  const [kind, setKind] = useState('habit')

  const [habit, setHabit] = useState([true, true, true, false, true, true, true])
  const [target, setTarget] = useState(8) // of 12
  const [avg, setAvg] = useState([7.5, 6, 8, 7, 6.5, 8, 7.5])
  const [proj, setProj] = useState([true, true, false, false])
  const [logs, setLogs] = useState([
    { t: '8:12 AM', text: 'Planted the tomato starts' },
    { t: '6:40 PM', text: 'Frost warning tonight — covered the beds' },
  ])
  const [logInput, setLogInput] = useState('')

  const toggleDay = (i) => setHabit((d) => d.map((v, j) => (j === i ? !v : v)))
  const bumpTarget = (delta) => setTarget((v) => clamp(v + delta, 0, 12))
  const bumpToday = (delta) =>
    setAvg((a) => a.map((v, j) => (j === a.length - 1 ? clamp(Math.round((v + delta) * 2) / 2, 0, 12) : v)))
  const toggleStep = (i) => setProj((s) => s.map((v, j) => (j === i ? !v : v)))
  const addLog = () => {
    const text = logInput.trim()
    if (!text) return
    setLogs((l) => [...l.slice(-2), { t: 'Just now', text }])
    setLogInput('')
  }

  const targetPct = Math.round((target / 12) * 100)
  const avgMean = avg.reduce((s, v) => s + v, 0) / avg.length
  const projDone = proj.filter(Boolean).length

  return (
    <div className="lt-stage" style={{ '--k': KIND_META[kind].color, '--k-soft': KIND_META[kind].soft }}>
      <div className="lt-tabs" role="tablist" aria-label="Tracker types">
        {KIND_ORDER.map((k) => (
          <button
            key={k}
            type="button"
            role="tab"
            aria-selected={k === kind}
            className={`lt-tab${k === kind ? ' active' : ''}`}
            style={{ '--k': KIND_META[k].color }}
            onClick={() => setKind(k)}
          >
            <KindIcon kind={k} size={15} strokeWidth={2.25} />
            <span>{KIND_META[k].label}</span>
          </button>
        ))}
      </div>

      <p className="lt-blurb">{KIND_META[kind].blurb}</p>

      <div className="lt-preview">
        {kind === 'habit' && (
          <div className="lt-habit">
            <div className="lt-days">
              {habit.map((on, i) => (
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
              <Flame size={14} /> {trailingStreak(habit)}-day streak
            </div>
          </div>
        )}

        {kind === 'target' && (
          <div className="lt-target">
            <div className="lt-target-head">
              <span className="lt-big">{target}</span>
              <span className="lt-of">of 12 books this year</span>
            </div>
            <div className="lt-bar">
              <span style={{ width: `${targetPct}%` }} />
            </div>
            <div className="lt-steppers">
              <button type="button" onClick={() => bumpTarget(-1)} aria-label="Decrease">
                <Minus size={16} />
              </button>
              <span className="lt-step-val">{targetPct}%</span>
              <button type="button" onClick={() => bumpTarget(1)} aria-label="Increase">
                <Plus size={16} />
              </button>
            </div>
          </div>
        )}

        {kind === 'average' && (
          <div className="lt-avg">
            <div className="lt-avg-bars">
              {avg.map((v, i) => (
                <span
                  key={i}
                  className={`lt-avg-bar${i === avg.length - 1 ? ' today' : ''}`}
                  style={{ height: `${clamp((v / 10) * 100, 6, 100)}%` }}
                />
              ))}
            </div>
            <div className="lt-steppers">
              <button type="button" onClick={() => bumpToday(-0.5)} aria-label="Less sleep">
                <Minus size={16} />
              </button>
              <span className="lt-step-val">
                <span className="lt-big">{avgMean.toFixed(1)}h</span> avg sleep
              </span>
              <button type="button" onClick={() => bumpToday(0.5)} aria-label="More sleep">
                <Plus size={16} />
              </button>
            </div>
          </div>
        )}

        {kind === 'project' && (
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

        {kind === 'logbook' && (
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
                aria-label="Write a logbook entry"
              />
              <button type="button" onClick={addLog} disabled={!logInput.trim()} aria-label="Add entry">
                <Plus size={16} />
              </button>
            </div>
          </div>
        )}
      </div>

      <p className="lt-hint">Tap to try it →</p>
    </div>
  )
}

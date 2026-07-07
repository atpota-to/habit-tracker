import { useState, useEffect } from 'react'
import { Play, Square, Plus, Check, ArrowRight } from 'lucide-react'
import { SUBSTRATE_META } from '../../constants/kinds.js'
import SubstrateIcon from '../SubstrateIcon.jsx'
import { formatClock, formatDuration } from '../../utils/duration.js'

// The "Instrument bento" showcase section: an asymmetric grid of tiles, one per
// tracker type plus a few capability tiles. Several are genuinely interactive
// (tap habit days, run a timer, log a book, score a game round, check off a
// milestone); the rest are lively readouts. All throwaway local state.

function TileHead({ substrate, label }) {
  return (
    <div className="bt-head" style={{ '--k': SUBSTRATE_META[substrate]?.color || 'var(--color-accent)' }}>
      <span className="bt-glyph"><SubstrateIcon substrate={substrate} size={14} strokeWidth={2.25} /></span>
      <span className="bt-type">{label}</span>
    </div>
  )
}

function HabitTile() {
  const [days, setDays] = useState([true, true, true, false, true, true, false])
  const streak = (() => {
    let n = 0
    for (let i = days.length - 1; i >= 0; i--) { if (!days[i]) break; n++ }
    return n
  })()
  return (
    <div className="bento-tile w3" style={{ '--k': SUBSTRATE_META.number.color, '--k-soft': SUBSTRATE_META.number.soft }}>
      <TileHead substrate="number" label="Number" />
      <p className="bt-name">Did I run today?</p>
      <div className="bt-days">
        {['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((d, i) => (
          <button
            key={i}
            type="button"
            className={`bt-day${days[i] ? ' on' : ''}`}
            aria-pressed={days[i]}
            aria-label={`Toggle day ${i + 1}`}
            onClick={() => setDays((p) => p.map((v, j) => (j === i ? !v : v)))}
          >
            <span className="bt-day-l">{d}</span>
            <span className="bt-day-dot">{days[i] && <Check size={12} strokeWidth={3} />}</span>
          </button>
        ))}
      </div>
      <span className="bt-foot tnum">{streak}-day streak</span>
    </div>
  )
}

function TimerTile() {
  const [running, setRunning] = useState(false)
  const [secs, setSecs] = useState(0)
  useEffect(() => {
    if (!running) return
    const id = setInterval(() => setSecs((s) => s + 1), 1000)
    return () => clearInterval(id)
  }, [running])
  return (
    <div className="bento-tile w3" style={{ '--k': SUBSTRATE_META.time.color, '--k-soft': SUBSTRATE_META.time.soft }}>
      <TileHead substrate="time" label="Time" />
      <p className="bt-name">Time on deep work</p>
      <span className="bt-readout tnum">{formatClock(secs)}</span>
      <button
        type="button"
        className={`bt-run${running ? ' running' : ''}`}
        onClick={() => setRunning((v) => !v)}
      >
        {running ? <Square size={13} strokeWidth={2.5} /> : <Play size={13} strokeWidth={2.5} />}
        {running ? 'Stop timer' : 'Start timer'}
      </button>
    </div>
  )
}

function BookTile() {
  const [rows, setRows] = useState([
    { title: 'Piranesi', rating: 5 },
    { title: 'Project Hail Mary', rating: 4 },
    { title: 'The Left Hand of Darkness', rating: 5 },
    { title: 'Klara and the Sun', rating: 4 },
  ])
  const NEXT = [
    { title: 'A Psalm for the Wild-Built', rating: 5 },
    { title: 'The Fifth Season', rating: 5 },
    { title: 'Babel', rating: 4 },
  ]
  return (
    <div className="bento-tile w3 h2" style={{ '--k': SUBSTRATE_META.dataset.color, '--k-soft': SUBSTRATE_META.dataset.soft }}>
      <TileHead substrate="dataset" label="Multi-field" />
      <p className="bt-name">Books read</p>
      <ul className="bt-rows">
        {rows.map((r, i) => (
          <li key={i} className="bt-row">
            <span className="truncate">{r.title}</span>
            <span className="bt-stars">{'★'.repeat(r.rating)}<span className="bt-stars-off">{'★'.repeat(5 - r.rating)}</span></span>
          </li>
        ))}
      </ul>
      <button type="button" className="bt-add" onClick={() => setRows((p) => [...p.slice(-3), NEXT[p.length % NEXT.length]])}>
        <Plus size={14} /> Log a book
      </button>
    </div>
  )
}

function GameTile() {
  const ROUNDS = [{ me: 60, opp: 45 }, { me: 100, opp: 80 }, { me: 57, opp: 66 }, { me: 41, opp: 39 }]
  const [n, setN] = useState(2)
  const shown = ROUNDS.slice(0, n)
  const me = shown.reduce((a, r) => a + r.me, 0)
  const opp = shown.reduce((a, r) => a + r.opp, 0)
  return (
    <div className="bento-tile w3" style={{ '--k': SUBSTRATE_META.game.color, '--k-soft': SUBSTRATE_META.game.soft }}>
      <TileHead substrate="game" label="Games" />
      <p className="bt-name">Darts vs Sam</p>
      <div className="bt-score">
        <div className={`bt-side${me >= opp ? ' lead' : ''}`}><span>You</span><b className="tnum">{me}</b></div>
        <div className={`bt-side${opp > me ? ' lead' : ''}`}><span>Sam</span><b className="tnum">{opp}</b></div>
      </div>
      <button type="button" className="bt-add" onClick={() => setN((v) => (v >= ROUNDS.length ? 1 : v + 1))}>
        {n >= ROUNDS.length ? 'New match' : 'Score a round'}
      </button>
    </div>
  )
}

function ListTile() {
  const [logs, setLogs] = useState([
    { t: '8:12', text: 'Planted tomato starts' },
    { t: '18:40', text: 'Covered the beds, frost tonight' },
  ])
  const [val, setVal] = useState('')
  const add = () => {
    const text = val.trim()
    if (!text) return
    setLogs((l) => [...l.slice(-2), { t: 'now', text }])
    setVal('')
  }
  return (
    <div className="bento-tile w3" style={{ '--k': SUBSTRATE_META.list.color, '--k-soft': SUBSTRATE_META.list.soft }}>
      <TileHead substrate="list" label="List" />
      <p className="bt-name">Garden log</p>
      <ul className="bt-loglist">
        {logs.map((e, i) => (
          <li key={i}><span className="bt-logtime tnum">{e.t}</span><span className="truncate">{e.text}</span></li>
        ))}
      </ul>
      <div className="bt-compose">
        <input value={val} onChange={(e) => setVal(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && add()} placeholder="Add an entry" aria-label="Add a list entry" />
        <button type="button" onClick={add} disabled={!val.trim()} aria-label="Add entry"><Plus size={15} /></button>
      </div>
    </div>
  )
}

function ProjectTile() {
  const STEPS = ['Outline chapters', 'Draft 10k words', 'First edit', 'Send to readers']
  const [done, setDone] = useState([true, true, false, false])
  const pct = (done.filter(Boolean).length / done.length) * 100
  return (
    <div className="bento-tile w3" style={{ '--k': SUBSTRATE_META.project.color, '--k-soft': SUBSTRATE_META.project.soft }}>
      <TileHead substrate="project" label="Project" />
      <p className="bt-name">Finish the novel</p>
      <ul className="bt-steps">
        {STEPS.map((s, i) => (
          <li key={i}>
            <button type="button" className={`bt-step${done[i] ? ' done' : ''}`} aria-pressed={done[i]} onClick={() => setDone((p) => p.map((v, j) => (j === i ? !v : v)))}>
              <span className="bt-check">{done[i] && <Check size={11} strokeWidth={3} />}</span>
              <span>{s}</span>
            </button>
          </li>
        ))}
      </ul>
      <span className="bt-progress"><span style={{ width: `${pct}%` }} /></span>
    </div>
  )
}

// --- capability tiles ---

function chartGeom(series, goal, w = 300, h = 90, pad = 8) {
  const lo = Math.min(goal, ...series)
  const hi = Math.max(goal, ...series)
  const span = hi - lo || 1
  const x = (i) => pad + (i * (w - pad * 2)) / (series.length - 1)
  const y = (v) => h - pad - ((v - lo) / span) * (h - pad * 2)
  const pts = series.map((v, i) => [x(i), y(v)])
  const line = pts.map((p, i) => `${i ? 'L' : 'M'}${p[0].toFixed(1)} ${p[1].toFixed(1)}`).join(' ')
  const area = `${line} L${pts[pts.length - 1][0].toFixed(1)} ${h - pad} L${pts[0][0].toFixed(1)} ${h - pad} Z`
  return { pts, line, area, goalY: y(goal), w, h }
}

function InsightsTile() {
  const g = chartGeom([6.5, 7, 6, 7.5, 8, 8.5, 7.5], 8)
  return (
    <div className="bento-tile w6 bento-feature">
      <div className="bt-head bt-head-feat"><span className="bt-feat-tag">Insights</span></div>
      <p className="bt-name">Every tracker becomes charts</p>
      <p className="bt-sub">Line, area, calendar and stat widgets you arrange into your own dashboards.</p>
      <svg className="bt-chart" viewBox={`0 0 ${g.w} ${g.h}`} preserveAspectRatio="none" role="presentation">
        <path className="bt-chart-area" d={g.area} />
        <line className="bt-chart-goal" x1="0" x2={g.w} y1={g.goalY} y2={g.goalY} />
        <path className="bt-chart-line" d={g.line} />
        {g.pts.map((p, i) => <circle key={i} cx={p[0]} cy={p[1]} r="2.6" className="bt-chart-dot" />)}
      </svg>
    </div>
  )
}

const SOURCES = [
  { nsid: 'app.bsky.feed.post', label: 'Posts' },
  { nsid: 'fm.teal.alpha.feed.play', label: 'Songs played' },
  { nsid: 'social.popfeed.feed.listItem', label: 'Books' },
]

function ConnectedTile() {
  const [i, setI] = useState(0)
  useEffect(() => {
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    const id = setInterval(() => setI((v) => (v + 1) % SOURCES.length), 3200)
    return () => clearInterval(id)
  }, [])
  const s = SOURCES[i]
  return (
    <div className="bento-tile w3 bento-feature">
      <div className="bt-head bt-head-feat"><span className="bt-feat-tag">Connected</span></div>
      <p className="bt-name">Trackers that log themselves</p>
      <div className="bt-flow" key={s.nsid}>
        <span className="bt-nsid">{s.nsid}</span>
        <ArrowRight size={14} className="muted" />
        <span className="bt-nsid bt-nsid-out">{s.label}</span>
      </div>
    </div>
  )
}

// Order matters: with the tall Book tile (h2) this set packs into a clean
// rectangle on the 6-col grid (Habit+Timer / Book·Game·List / Project+Connected /
// Insights). Ownership gets its own full section below, so no gold tile here.
export default function LandingBento() {
  return (
    <div className="lp-bento">
      <HabitTile />
      <TimerTile />
      <BookTile />
      <GameTile />
      <ListTile />
      <ProjectTile />
      <ConnectedTile />
      <InsightsTile />
    </div>
  )
}

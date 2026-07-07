import { useState, useEffect } from 'react'
import { Flame, Trophy, Zap, ArrowRight, LineChart } from 'lucide-react'

// The "A closer look" cards. Each rotates through a set of examples on its own
// staggered schedule so the sections don't all change at once. Content is
// static/deterministic; only the visible index advances. Motion is disabled for
// visitors who prefer reduced motion.

// Deterministic 35-cell heatmap (7×5, levels 0–3) from a seed, so each habit
// example has its own stable-looking history without hand-writing arrays.
function heatFrom(seed) {
  const cells = []
  let x = (seed + 1) * 1013904223
  for (let i = 0; i < 35; i++) {
    x = (x * 1103515245 + 12345) & 0x7fffffff
    // use high bits (an LCG's low bits barely vary) for a real-looking mix
    cells.push((x >>> 22) & 3)
  }
  return cells
}

const HABITS = [
  { emoji: '🏃', name: 'Morning run', streak: 12 },
  { emoji: '🧘', name: 'Meditate', streak: 8 },
  { emoji: '💧', name: 'Drink water', streak: 21 },
  { emoji: '📚', name: 'Read 20 min', streak: 6 },
  { emoji: '🎸', name: 'Practice guitar', streak: 15 },
].map((h, i) => ({ ...h, heat: heatFrom(i) }))

const CHALLENGES = [
  { title: '🏃 30-day run streak', rows: [
    { label: 'M', name: 'maya', pct: 94 },
    { label: 'Y', name: 'You', pct: 81, me: true },
    { label: 'D', name: 'devin', pct: 67 },
  ] },
  { title: '📚 Summer reading race', rows: [
    { label: 'Y', name: 'You', pct: 88, me: true },
    { label: 'P', name: 'priya', pct: 72 },
    { label: 'L', name: 'leo', pct: 55 },
  ] },
  { title: '🎯 100 darts nights', rows: [
    { label: 'S', name: 'sam', pct: 90 },
    { label: 'J', name: 'jo', pct: 76 },
    { label: 'Y', name: 'You', pct: 61, me: true },
  ] },
  { title: '⏱️ Deep-work hours', rows: [
    { label: 'Y', name: 'You', pct: 96, me: true },
    { label: 'A', name: 'alex', pct: 83 },
    { label: 'K', name: 'kai', pct: 70 },
  ] },
]

const SOURCES = [
  { nsid: 'app.bsky.feed.post', emoji: '📮', label: 'Posts' },
  { nsid: 'fm.teal.alpha.feed.play', emoji: '🎵', label: 'Songs played' },
  { nsid: 'net.anisota.lab.poetry', emoji: '✍️', label: 'Poetry posts' },
  { nsid: 'place.stream.livestream', emoji: '📺', label: 'Live streams' },
  { nsid: 'site.standard.document', emoji: '📝', label: 'Blog posts' },
  { nsid: 'social.popfeed.feed.listItem', emoji: '📚', label: 'Books' },
]

// Insights: a few weekly series the chart card rotates through. Values are the
// raw metric per day; the goal is a horizontal reference line.
const CHARTS = [
  { name: 'Hours slept', unit: 'h', goal: 8, series: [6.5, 7, 6, 7.5, 8, 8.5, 7.5] },
  { name: 'Words written', unit: '', goal: 1000, series: [400, 1200, 800, 0, 1500, 1100, 1300] },
  { name: 'Weight', unit: 'kg', goal: 74, series: [78, 77.5, 77, 76, 75.5, 75, 74.5] },
  { name: 'Focus time', unit: 'h', goal: 4, series: [3, 4.5, 2, 5, 4, 3.5, 5.5] },
]

const INTERVAL_MS = 6000

function reducedMotion() {
  return (
    typeof window !== 'undefined' &&
    window.matchMedia &&
    window.matchMedia('(prefers-reduced-motion: reduce)').matches
  )
}

// Advance an index every `interval` ms, but wait `interval + offset` before the
// first change so each section's rotations stay out of phase with the others.
function useRotation(length, offset) {
  const [i, setI] = useState(0)
  useEffect(() => {
    if (reducedMotion()) return
    let intId
    const toId = setTimeout(() => {
      setI((v) => (v + 1) % length)
      intId = setInterval(() => setI((v) => (v + 1) % length), INTERVAL_MS)
    }, INTERVAL_MS + offset)
    return () => {
      clearTimeout(toId)
      if (intId) clearInterval(intId)
    }
  }, [length, offset])
  return i
}

// Build the SVG geometry for a small area+line chart with a dashed goal line.
function chartGeom(series, goal, w = 260, h = 96, pad = 8) {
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

export default function FeatureDemos() {
  const habit = HABITS[useRotation(HABITS.length, 0)]
  const chal = CHALLENGES[useRotation(CHALLENGES.length, 1500)]
  const src = SOURCES[useRotation(SOURCES.length, 3000)]
  const chart = CHARTS[useRotation(CHARTS.length, 4500)]
  const g = chartGeom(chart.series, chart.goal)

  return (
    <>
      <article className="lp-demo">
        <div className="lp-demo-copy">
          <span className="lp-demo-tag"><Flame size={14} /> Habits &amp; streaks</span>
          <h2>Keep your streaks alive</h2>
          <p>Mark a habit done each day and watch your history fill in, one glowing dot at a time.</p>
        </div>
        <div className="lp-demo-art" aria-hidden="true">
          <div className="lpm-card">
            {/* header fades on change; the grid below stays mounted so cells
                transition color individually */}
            <div className="lp-swap" key={habit.name}>
              <div className="lpm-head">
                <span className="lpm-glyph">{habit.emoji}</span>
                <span className="lpm-headtext">
                  <span className="lpm-name">{habit.name}</span>
                  <span className="lpm-meta">{habit.streak}-day streak</span>
                </span>
                <span className="lpm-flame"><Flame size={12} /> {habit.streak}</span>
              </div>
            </div>
            <div className="lpm-heat">
              {habit.heat.map((lvl, i) => (
                <span
                  key={i}
                  className="lpm-cell"
                  data-lvl={lvl}
                  style={{ transitionDelay: `${i * 9}ms` }}
                />
              ))}
            </div>
          </div>
        </div>
      </article>

      <article className="lp-demo lp-demo-alt">
        <div className="lp-demo-copy">
          <span className="lp-demo-tag"><LineChart size={14} /> Insights</span>
          <h2>Watch your data draw itself</h2>
          <p>Every tracker becomes charts — line, area, calendar and stat cards you arrange into your own dashboards.</p>
        </div>
        <div className="lp-demo-art" aria-hidden="true">
          <div className="lpm-card">
            <div className="lp-swap" key={chart.name}>
              <div className="lpm-chart-head">
                <span className="lpm-name">{chart.name}</span>
                <span className="lpm-chart-goal">GOAL {chart.goal}{chart.unit}</span>
              </div>
              <svg className="lpm-chart" viewBox={`0 0 ${g.w} ${g.h}`} preserveAspectRatio="none" role="presentation">
                <path className="lpm-chart-area" d={g.area} />
                <line className="lpm-chart-goalline" x1="0" x2={g.w} y1={g.goalY} y2={g.goalY} />
                <path className="lpm-chart-line" d={g.line} />
                {g.pts.map((p, i) => (
                  <circle key={i} className="lpm-chart-dot" cx={p[0]} cy={p[1]} r="2.6" />
                ))}
              </svg>
            </div>
          </div>
        </div>
      </article>

      <article className="lp-demo">
        <div className="lp-demo-copy">
          <span className="lp-demo-tag"><Trophy size={14} /> Challenges</span>
          <h2>Challenge your friends</h2>
          <p>Start a shared challenge, invite people by their handle, and race on a live leaderboard.</p>
        </div>
        <div className="lp-demo-art" aria-hidden="true">
          <div className="lpm-card lpm-board">
            <div className="lpm-board-body" key={chal.title}>
              <div className="lpm-board-title lp-stagger-item">{chal.title}</div>
              {chal.rows.map((row, i) => (
                <div
                  key={i}
                  className={`lpm-row lp-stagger-item${row.me ? ' me' : ''}`}
                  style={{ animationDelay: `${90 * (i + 1)}ms` }}
                >
                  <span className="lpm-rank">{i + 1}</span>
                  <span className="lpm-ava">{row.label}</span>
                  <span className="lpm-rowname truncate">{row.name}</span>
                  <span className="lpm-bar"><span style={{ width: `${row.pct}%` }} /></span>
                </div>
              ))}
            </div>
          </div>
        </div>
      </article>

      <article className="lp-demo lp-demo-alt">
        <div className="lp-demo-copy">
          <span className="lp-demo-tag"><Zap size={14} /> Connected</span>
          <h2>Trackers that log themselves</h2>
          <p>Point one at your Bluesky posts, your music scrobbles, or any AT&nbsp;Protocol collection, and it fills in on its own.</p>
        </div>
        <div className="lp-demo-art" aria-hidden="true">
          <div className="lpm-card lpm-connect">
            <div className="lpm-connect-swap" key={src.nsid}>
              <span className="lpm-chip lp-stagger-item">{src.nsid}</span>
              <ArrowRight size={16} className="muted lp-stagger-item" style={{ animationDelay: '90ms' }} />
              <span className="lpm-chip lpm-chip-accent lp-stagger-item" style={{ animationDelay: '180ms' }}>
                {src.emoji} {src.label}
              </span>
            </div>
          </div>
        </div>
      </article>
    </>
  )
}

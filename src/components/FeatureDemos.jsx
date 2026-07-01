import { useState, useEffect } from 'react'
import { Flame, Trophy, Zap, ArrowRight } from 'lucide-react'

// The three "A closer look" cards. Each rotates through a set of example
// trackers on its own staggered schedule so the sections don't all change at
// once. Content is static/deterministic; only the visible index advances.
// Motion is disabled for visitors who prefer reduced motion.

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
  { title: '🧘 Meditation month', rows: [
    { label: 'S', name: 'sam', pct: 90 },
    { label: 'J', name: 'jo', pct: 76 },
    { label: 'Y', name: 'You', pct: 61, me: true },
  ] },
  { title: '💪 100 push-ups a day', rows: [
    { label: 'Y', name: 'You', pct: 96, me: true },
    { label: 'A', name: 'alex', pct: 83 },
    { label: 'K', name: 'kai', pct: 70 },
  ] },
]

const SOURCES = [
  { nsid: 'app.bsky.feed.post', emoji: '📮', label: 'Posts' },
  { nsid: 'fm.teal.feed.play', emoji: '🎵', label: 'Songs played' },
  { nsid: 'net.anisota.lab.poetry', emoji: '✍️', label: 'Poetry posts' },
  { nsid: 'place.stream.livestream', emoji: '📺', label: 'Live streams' },
  { nsid: 'site.standard.document', emoji: '📝', label: 'Blog posts' },
  { nsid: 'social.popfeed.feed.listItem', emoji: '📚', label: 'Books' },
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

export default function FeatureDemos() {
  const habit = HABITS[useRotation(HABITS.length, 0)]
  const chal = CHALLENGES[useRotation(CHALLENGES.length, 2000)]
  const src = SOURCES[useRotation(SOURCES.length, 4000)]

  return (
    <>
      <article className="lp-demo">
        <div className="lp-demo-copy">
          <span className="lp-demo-tag"><Flame size={14} /> Habits &amp; streaks</span>
          <h2>Keep your streaks going</h2>
          <p>Mark a habit done each day and watch your history fill in over time.</p>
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
          <span className="lp-demo-tag"><Trophy size={14} /> Challenges</span>
          <h2>Challenge your friends</h2>
          <p>Create a shared challenge, invite people by their handle, and compare progress on a live board.</p>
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

      <article className="lp-demo">
        <div className="lp-demo-copy">
          <span className="lp-demo-tag"><Zap size={14} /> Connected</span>
          <h2>Auto-track from the Atmosphere</h2>
          <p>Point a tracker at your Bluesky posts, music plays, or any AT&nbsp;Protocol collection and let it log itself.</p>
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

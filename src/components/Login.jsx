import { useState, useEffect, useRef } from 'react'
import { ArrowRight, BarChart3, Flame, Trophy, Zap, Search } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { KIND_ORDER, KIND_META } from '../constants/kinds.js'
import KindIcon from './KindIcon.jsx'
import TrackerTypesDemo from './TrackerTypesDemo.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'

// A fixed, hand-tuned activity pattern for the demo heatmap (35 cells, levels
// 0–3). Static so the marketing art is deterministic and dependency-free.
const DEMO_HEAT = [
  0, 1, 2, 1, 3, 2, 1, 1, 0, 2, 3, 2, 1, 0, 2, 3, 3, 2,
  1, 2, 3, 0, 1, 2, 3, 3, 2, 1, 1, 2, 3, 2, 3, 3, 2,
]

// A tiny mock leaderboard for the challenges demo.
const DEMO_BOARD = [
  { name: 'maya.bsky.social', label: 'M', pct: 94 },
  { name: 'you', label: 'Y', pct: 81, me: true },
  { name: 'devin.bsky.social', label: 'D', pct: 67 },
]

function TypeaheadAvatar({ actor }) {
  if (actor.avatar) return <img className="ta-avatar" src={actor.avatar} alt="" style={{ width: 26, height: 26 }} />
  return (
    <div className="ta-avatar center" style={{ width: 26, height: 26, display: 'flex' }}>
      {(actor.handle || '?')[0]?.toUpperCase()}
    </div>
  )
}

// The logged-out landing page. The first viewport stays a single calm hero with
// the sign-in card; below the fold sits a short, minimal tour of the app.
export default function Login() {
  const { login, authError } = useAuth()
  const [handle, setHandle] = useState('')
  const [submitting, setSubmitting] = useState(false)

  // ---- Atmosphere handle typeahead (public AppView search, debounced) ----
  const [results, setResults] = useState([])
  const [loading, setLoading] = useState(false)
  const [open, setOpen] = useState(false)
  const timer = useRef(null)
  const fieldRef = useRef(null)

  useEffect(() => {
    const q = handle.trim().replace(/^@/, '')
    if (timer.current) clearTimeout(timer.current)
    if (q.length < 2) {
      setResults([])
      setLoading(false)
      return
    }
    setLoading(true)
    timer.current = setTimeout(async () => {
      const actors = await searchActorsTypeahead(q, 6)
      setResults(actors)
      setLoading(false)
    }, 220)
    return () => timer.current && clearTimeout(timer.current)
  }, [handle])

  // Close the suggestion list on an outside click.
  useEffect(() => {
    const onDoc = (e) => {
      if (fieldRef.current && !fieldRef.current.contains(e.target)) setOpen(false)
    }
    document.addEventListener('mousedown', onDoc)
    return () => document.removeEventListener('mousedown', onDoc)
  }, [])

  const doLogin = (raw) => {
    const h = (raw || '').trim().replace(/^@/, '')
    if (!h) return
    setSubmitting(true)
    login(h) // redirects to the backend, then the PDS
  }

  const onSubmit = (e) => {
    e.preventDefault()
    doLogin(handle)
  }

  const pick = (actor) => {
    setHandle(actor.handle)
    setResults([])
    setOpen(false)
    doLogin(actor.handle)
  }

  const showList = open && handle.trim().replace(/^@/, '').length >= 2

  return (
    <div className="lp">
      <div className="lp-glow" aria-hidden="true" />

      <main className="lp-inner fade-in">
        <section className="lp-hero">
          <div className="lp-mark" aria-hidden="true">
            <BarChart3 size={30} strokeWidth={2.25} />
          </div>
          <h1 className="lp-title">Track anything in your life, together with friends or solo</h1>
          <p className="lp-sub">
            Log habits, goal progress, and any data about your life, from sleep
            to savings to mood. Create challenges with friends and keep each
            other accountable. Everything is saved to your portable Atmosphere
            account so your data can never be held hostage.
          </p>
        </section>

        <ul className="lp-kinds" aria-label="What you can track">
          {KIND_ORDER.map((k) => (
            <li key={k} className="lp-kind" style={{ '--k': KIND_META[k].color }}>
              <KindIcon kind={k} size={15} strokeWidth={2.25} />
              {KIND_META[k].label}s
            </li>
          ))}
        </ul>

        <div className="lp-card">
          {authError && (
            <div className="banner-error" role="alert">
              {String(authError)}
            </div>
          )}
          <form onSubmit={onSubmit} className="lp-form">
            <div className="field lp-ta" ref={fieldRef}>
              <label htmlFor="lp-handle">
                Atmosphere handle <span className="lp-label-muted">(or Bluesky username)</span>
              </label>
              <div className="lp-ta-wrap">
                <Search size={15} className="muted lp-ta-icon" aria-hidden="true" />
                <input
                  id="lp-handle"
                  className="lp-ta-input"
                  placeholder="you.bsky.social"
                  value={handle}
                  onChange={(e) => {
                    setHandle(e.target.value)
                    setOpen(true)
                  }}
                  onFocus={() => setOpen(true)}
                  onKeyDown={(e) => e.key === 'Escape' && setOpen(false)}
                  autoCapitalize="none"
                  autoCorrect="off"
                  autoComplete="off"
                  spellCheck={false}
                  enterKeyHint="go"
                  role="combobox"
                  aria-expanded={showList}
                  aria-autocomplete="list"
                />
              </div>

              {showList && (
                <div className="lp-ta-results" role="listbox">
                  {loading && results.length === 0 && (
                    <div className="ta-empty tiny muted">Searching…</div>
                  )}
                  {!loading && results.length === 0 && (
                    <div className="ta-empty tiny muted">No matches — sign in with the full handle</div>
                  )}
                  {results.map((a) => (
                    <button
                      key={a.did}
                      type="button"
                      className="ta-result"
                      role="option"
                      onClick={() => pick(a)}
                    >
                      <TypeaheadAvatar actor={a} />
                      <span className="ta-result-main">
                        <span className="ta-result-name truncate">{a.displayName || a.handle}</span>
                        <span className="ta-result-handle truncate">@{a.handle}</span>
                      </span>
                    </button>
                  ))}
                </div>
              )}
            </div>

            <button
              className="btn btn-primary btn-lg btn-block"
              disabled={submitting || !handle.trim()}
            >
              {submitting ? (
                'Redirecting…'
              ) : (
                <>
                  Sign in <ArrowRight size={17} />
                </>
              )}
            </button>
          </form>
          <p className="lp-fine">
            Authenticate with secure OAuth through your hosting provider. We never
            see or store your password.
          </p>
        </div>

        <p className="lp-foot">
          Every entry saves to your own AT&nbsp;Protocol account on the
          Atmosphere, even offline.
        </p>
      </main>

      {/* ---- distinct, interactive tracker-type showcase ---- */}
      <section className="lp-types" aria-label="Tracker types">
        <div className="lp-glow lp-glow-2" aria-hidden="true" />
        <div className="lp-types-inner">
          <p className="lp-demos-eyebrow">Four ways to track</p>
          <h2 className="lp-types-title">One app, every kind of goal</h2>
          <p className="lp-types-sub">
            Habits, targets, averages, or projects — pick a type and give it a try.
          </p>
          <TrackerTypesDemo />
        </div>
      </section>

      {/* ---- below the fold: a short, minimal tour ---- */}
      <section className="lp-demos" aria-label="A quick look">
        <p className="lp-demos-eyebrow">See it in action</p>

        <article className="lp-demo">
          <div className="lp-demo-copy">
            <span className="lp-demo-tag"><Flame size={14} /> Habits &amp; streaks</span>
            <h2>Build streaks that stick</h2>
            <p>Tick off habits, chase targets, and watch your history fill in day by day.</p>
          </div>
          <div className="lp-demo-art" aria-hidden="true">
            <div className="lpm-card">
              <div className="lpm-head">
                <span className="lpm-glyph">🏃</span>
                <span className="lpm-headtext">
                  <span className="lpm-name">Morning run</span>
                  <span className="lpm-meta">12-day streak</span>
                </span>
                <span className="lpm-flame"><Flame size={12} /> 12</span>
              </div>
              <div className="lpm-heat">
                {DEMO_HEAT.map((lvl, i) => (
                  <span key={i} className="lpm-cell" data-lvl={lvl} />
                ))}
              </div>
            </div>
          </div>
        </article>

        <article className="lp-demo lp-demo-alt">
          <div className="lp-demo-copy">
            <span className="lp-demo-tag"><Trophy size={14} /> Challenges</span>
            <h2>Challenge your friends</h2>
            <p>Start a shared challenge, invite people by handle, and race up the board together.</p>
          </div>
          <div className="lp-demo-art" aria-hidden="true">
            <div className="lpm-card lpm-board">
              {DEMO_BOARD.map((row, i) => (
                <div key={row.name} className={`lpm-row${row.me ? ' me' : ''}`}>
                  <span className="lpm-rank">{i + 1}</span>
                  <span className="lpm-ava">{row.label}</span>
                  <span className="lpm-rowname truncate">{row.me ? 'You' : row.name}</span>
                  <span className="lpm-bar"><span style={{ width: `${row.pct}%` }} /></span>
                </div>
              ))}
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
              <span className="lpm-chip">app.bsky.feed.post</span>
              <ArrowRight size={16} className="muted" />
              <span className="lpm-chip lpm-chip-accent">📮 Posts this week</span>
            </div>
          </div>
        </article>

        <p className="lp-demos-foot">
          Open, portable, and yours — built on the AT&nbsp;Protocol.
        </p>
      </section>
    </div>
  )
}

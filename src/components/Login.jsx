import { useState, useEffect, useRef } from 'react'
import { ArrowRight, BarChart3, Search, TrendingUp, TrendingDown, Check, Ban, UserPlus, ShieldCheck, ChevronDown } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { SUBSTRATE_ORDER, SUBSTRATE_META } from '../constants/kinds.js'
import SubstrateIcon from './SubstrateIcon.jsx'
import TrackerTypesDemo from './TrackerTypesDemo.jsx'
import FeatureDemos from './FeatureDemos.jsx'
import PdsHostChooser from './PdsHostChooser.jsx'
import AtmosphereExplainer from './onboarding/AtmosphereExplainer.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'

// The different goal "shapes" a tracker can take, shown as a small grid. Each
// borrows a substrate color token (--kind-*) for its accent.
const GOAL_STYLES = [
  { icon: TrendingUp, substrate: 'number', title: 'Increase', ex: '“Read 24 books this year.”' },
  { icon: TrendingDown, substrate: 'dataset', title: 'Decrease', ex: '“Cut coffee to one a day.”' },
  { icon: Check, substrate: 'list', title: 'Build', ex: '“Stretch every morning.”' },
  { icon: Ban, substrate: 'project', title: 'Break', ex: '“No phone after 10pm.”' },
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
  const [mode, setMode] = useState('signin') // 'signin' | 'create'
  const [showExplainer, setShowExplainer] = useState(false)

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
    try {
      login(h) // redirects to the backend, then the PDS
    } catch {
      // A synchronous failure (e.g. backend URL not configured) shouldn't leave
      // the button — or the host chooser — stuck on "Redirecting…".
      setSubmitting(false)
    }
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
            other accountable.
          </p>
        </section>

        <ul className="lp-kinds" aria-label="What you can track">
          {SUBSTRATE_ORDER.map((k) => (
            <li key={k} className="lp-kind" style={{ '--k': SUBSTRATE_META[k].color }}>
              <SubstrateIcon substrate={k} size={15} strokeWidth={2.25} />
              {SUBSTRATE_META[k].label}
            </li>
          ))}
        </ul>

        <div className="lp-card">
          {authError && (
            <div className="banner-error" role="alert">
              {String(authError)}
            </div>
          )}
          {mode === 'create' ? (
            <PdsHostChooser onCreate={doLogin} onBack={() => setMode('signin')} />
          ) : (
          <>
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
                    <div className="ta-empty tiny muted">No matches. Sign in with your full handle.</div>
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

          <div className="lp-or"><span>new to the Atmosphere?</span></div>
          <button type="button" className="btn btn-block lp-create" onClick={() => setMode('create')}>
            <UserPlus size={16} /> Create an account
          </button>

          <button
            type="button"
            className={`lp-learn${showExplainer ? ' lp-learn-open' : ''}`}
            onClick={() => setShowExplainer((v) => !v)}
            aria-expanded={showExplainer}
          >
            <ShieldCheck size={15} /> How your data works
            <ChevronDown size={15} className="lp-learn-chev" />
          </button>
          {showExplainer && (
            <div className="lp-explainer">
              <AtmosphereExplainer />
            </div>
          )}
          </>
          )}
        </div>

        <p className="lp-foot">
          Everything is saved to your portable Atmosphere account so your data
          can never be held hostage.
        </p>
      </main>

      {/* ---- distinct, interactive tracker-type showcase ---- */}
      <section className="lp-types" aria-label="Tracker types">
        <div className="lp-glow lp-glow-2" aria-hidden="true" />
        <div className="lp-types-inner">
          <p className="lp-demos-eyebrow">Four ways to track</p>
          <h2 className="lp-types-title">Different data, different trackers</h2>
          <p className="lp-types-sub">
            Numbers, lists, multi-field data, and projects. Pick one to see how it works.
          </p>
          <TrackerTypesDemo />
        </div>
      </section>

      {/* ---- goal-style flexibility ---- */}
      <section className="lp-styles" aria-label="Goal styles">
        <p className="lp-demos-eyebrow">Flexible by design</p>
        <h2 className="lp-styles-title">Track it the way you think about it</h2>
        <ul className="lp-styles-grid">
          {GOAL_STYLES.map(({ icon: Icon, substrate, title, ex }) => (
            <li key={title} className="lp-style" style={{ '--k': SUBSTRATE_META[substrate].color }}>
              <span className="lp-style-icon"><Icon size={18} strokeWidth={2.25} /></span>
              <span className="lp-style-title">{title}</span>
              <span className="lp-style-ex">{ex}</span>
            </li>
          ))}
        </ul>
      </section>

      {/* ---- below the fold: an animated tour that rotates examples ---- */}
      <section className="lp-demos" aria-label="A quick look">
        <p className="lp-demos-eyebrow">A closer look</p>

        <FeatureDemos />

        <p className="lp-demos-foot">
          Open, portable, and yours. Built on the AT&nbsp;Protocol.
        </p>
      </section>
    </div>
  )
}

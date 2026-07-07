import { useState, useEffect, useRef } from 'react'
import {
  ArrowRight, Search, UserPlus, ShieldCheck, ChevronDown,
  TrendingUp, Repeat, Minus, Ban,
  Database, Globe, Wifi, Sparkles,
} from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { SUBSTRATE_ORDER, SUBSTRATE_META } from '../constants/kinds.js'
import SubstrateIcon from './SubstrateIcon.jsx'
import TrackerTypesDemo from './TrackerTypesDemo.jsx'
import FeatureDemos from './FeatureDemos.jsx'
import PdsHostChooser from './PdsHostChooser.jsx'
import AtmosphereExplainer from './onboarding/AtmosphereExplainer.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'
import { skyAt, skyDebugDate, phaseGreeting } from '../utils/sky.js'

// The goal "shapes" a tracker can take, shown as a small grid. Each borrows a
// substrate color token (--kind-*) as its accent.
const GOAL_STYLES = [
  { icon: TrendingUp, substrate: 'number', title: 'Reach a target', ex: 'Read 24 books this year.' },
  { icon: Repeat, substrate: 'time', title: 'Keep a streak', ex: 'Meditate every morning.' },
  { icon: Minus, substrate: 'dataset', title: 'Stay in range', ex: 'Sleep 7–9 hours a night.' },
  { icon: Ban, substrate: 'list', title: 'Stay under a limit', ex: 'One coffee a day, max.' },
]

// Why-it's-different pillars for the ownership strip.
const OWN_POINTS = [
  { icon: Database, title: 'Your data, your repo', body: 'Everything saves to an account you own on the open Atmosphere — not a database we control.' },
  { icon: Globe, title: 'It travels with you', body: 'Switch apps or hosting providers later and your whole history comes along. No lock-in, no export dance.' },
  { icon: Wifi, title: 'Works offline', body: 'An installable app that logs instantly and syncs when you’re back online. Your day never waits on a spinner.' },
]

function TypeaheadAvatar({ actor }) {
  if (actor.avatar) return <img className="ta-avatar" src={actor.avatar} alt="" style={{ width: 26, height: 26 }} />
  return (
    <div className="ta-avatar center" style={{ width: 26, height: 26, display: 'flex' }}>
      {(actor.handle || '?')[0]?.toUpperCase()}
    </div>
  )
}

// The logged-out landing page. The live SkyBackdrop (mounted in App.jsx) paints
// behind the whole page; the first viewport is a calm hero + sign-in card
// sitting directly on that sky, then an interactive tour scrolls below.
export default function Login() {
  const { login, authError } = useAuth()
  const [handle, setHandle] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [mode, setMode] = useState('signin') // 'signin' | 'create'
  const [showExplainer, setShowExplainer] = useState(false)

  // A live nod to the backdrop: the current sky phase where the visitor is.
  // skyDebugDate() is null unless the ?skyt freeze is set, so fall back to the
  // real clock (matching skyForChoice) — passing null would crash skyAt.
  const [phase, setPhase] = useState(() => skyAt(skyDebugDate() || new Date()).phase)
  useEffect(() => {
    const id = setInterval(() => setPhase(skyAt(skyDebugDate() || new Date()).phase), 60000)
    return () => clearInterval(id)
  }, [])

  // ---- Atmosphere handle typeahead (public AppView search, debounced) ----
  const [results, setResults] = useState([])
  const [loading, setLoading] = useState(false)
  const [open, setOpen] = useState(false)
  const timer = useRef(null)
  const fieldRef = useRef(null)
  const cardRef = useRef(null)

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

  // The closing CTA sends visitors back up to the sign-in card.
  const scrollToSignIn = () => {
    cardRef.current?.scrollIntoView({ behavior: 'smooth', block: 'center' })
    // give focus a beat to land after the scroll settles
    setTimeout(() => document.getElementById('lp-handle')?.focus(), 480)
  }

  const showList = open && handle.trim().replace(/^@/, '').length >= 2

  const signInCard = (
    <div className="lp-card" ref={cardRef}>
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
            You sign in with OAuth through your hosting provider. We never see or
            store your password.
          </p>

          <div className="lp-or"><span>new here?</span></div>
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
  )

  return (
    <div className="lp">
      <div className="lp-glow" aria-hidden="true" />

      {/* ---- first viewport: hero + sign-in, directly on the sky ---- */}
      <main className="lp-inner fade-in">
        <section className="lp-hero">
          <div className="lp-brand">
            <span className="lp-brand-dot" aria-hidden="true" />
            <span className="lp-brand-word">Personal telemetry</span>
          </div>
          <h1 className="lp-title">
            Track your whole life,<br />under a living sky.
          </h1>
          <p className="lp-sub">
            Habits, hours, books, workouts, game scores, whole projects — logged
            to an account you own, on the open network behind Bluesky. Build
            streaks, race friends, and watch your data draw itself.
          </p>
          <p className="lp-skynote">
            <Sparkles size={13} aria-hidden="true" />
            The backdrop is the real sky where you are — right now it’s{' '}
            <strong>{phaseGreeting(phase).toLowerCase()}</strong>.
          </p>
        </section>

        {signInCard}

        <ul className="lp-kinds" aria-label="What you can track">
          {SUBSTRATE_ORDER.map((k) => (
            <li key={k} className="lp-kind" style={{ '--k': SUBSTRATE_META[k].color }}>
              <SubstrateIcon substrate={k} size={15} strokeWidth={2.25} />
              {SUBSTRATE_META[k].label}
            </li>
          ))}
        </ul>

        <p className="lp-foot">
          Everything saves to your own Atmosphere account. Switch apps or hosts
          later and your data comes with you.
        </p>
      </main>

      {/* ---- interactive tracker-type showcase ---- */}
      <section className="lp-section lp-types" aria-label="Tracker types">
        <div className="lp-section-inner">
          <p className="lp-eyebrow">Six ways to track</p>
          <h2 className="lp-h2">Different data wants a different tracker</h2>
          <p className="lp-lead">
            Numbers, timers, running lists, multi-field logs, game scores and
            milestone projects. Pick one below to try it.
          </p>
          <TrackerTypesDemo />
        </div>
      </section>

      {/* ---- goal-style flexibility ---- */}
      <section className="lp-section lp-styles" aria-label="Goal styles">
        <div className="lp-section-inner">
          <p className="lp-eyebrow">Any kind of goal</p>
          <h2 className="lp-h2">Track it the way you think about it</h2>
          <ul className="lp-styles-grid">
            {GOAL_STYLES.map(({ icon: Icon, substrate, title, ex }) => (
              <li key={title} className="lp-style" style={{ '--k': SUBSTRATE_META[substrate].color }}>
                <span className="lp-style-icon"><Icon size={18} strokeWidth={2.25} /></span>
                <span className="lp-style-title">{title}</span>
                <span className="lp-style-ex">“{ex}”</span>
              </li>
            ))}
          </ul>
        </div>
      </section>

      {/* ---- an animated tour of the social + insight features ---- */}
      <section className="lp-section lp-demos" aria-label="A closer look">
        <div className="lp-section-inner">
          <p className="lp-eyebrow">A closer look</p>
          <h2 className="lp-h2">Not just a spreadsheet</h2>
          <div className="lp-demos-list">
            <FeatureDemos />
          </div>
        </div>
      </section>

      {/* ---- ownership / the Atmosphere ---- */}
      <section className="lp-section lp-own" aria-label="Own your data">
        <div className="lp-section-inner">
          <p className="lp-eyebrow">Built on the AT Protocol</p>
          <h2 className="lp-h2">Your data belongs to you</h2>
          <p className="lp-lead">
            Nothing here lives in a walled garden. Your trackers are records in
            your own repo on the Atmosphere — the same open network that runs
            Bluesky.
          </p>
          <ul className="lp-own-grid">
            {OWN_POINTS.map(({ icon: Icon, title, body }) => (
              <li key={title} className="lp-own-card">
                <span className="lp-own-icon"><Icon size={18} strokeWidth={2} /></span>
                <span className="lp-own-title">{title}</span>
                <span className="lp-own-body">{body}</span>
              </li>
            ))}
          </ul>
        </div>
      </section>

      {/* ---- closing CTA ---- */}
      <section className="lp-cta" aria-label="Get started">
        <div className="lp-cta-inner">
          <h2 className="lp-cta-title">Start tracking under your own sky.</h2>
          <p className="lp-cta-sub">
            Free, open, and yours. Sign in with a Bluesky account or make a new one.
          </p>
          <button type="button" className="btn btn-primary btn-lg lp-cta-btn" onClick={scrollToSignIn}>
            Get started <ArrowRight size={17} />
          </button>
          <p className="lp-cta-foot">
            Built on the AT&nbsp;Protocol. No trackers, no ads, no lock-in.
          </p>
        </div>
      </section>
    </div>
  )
}

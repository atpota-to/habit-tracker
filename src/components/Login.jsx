import { useState, useEffect, useRef } from 'react'
import {
  ArrowRight, Search, UserPlus, ShieldCheck, X,
  Database, Globe, Wifi,
} from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import PdsHostChooser from './PdsHostChooser.jsx'
import AtmosphereExplainer from './onboarding/AtmosphereExplainer.jsx'
import LandingPanel from './landing/LandingPanel.jsx'
import LandingBento from './landing/LandingBento.jsx'
import LandingTimeline from './landing/LandingTimeline.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'

// Short factual facts under the hero sign-in.
const FACTS = [
  'Six tracker types, from habits to game scores',
  'Works offline, installs as an app',
  'Your data stays in your repo, portable to any app',
]

// Ownership strip on the AT Protocol.
const OWN_POINTS = [
  { icon: Database, title: 'Your data, your repo', body: 'Everything saves to an account you own on the AT Protocol, not a database we control.' },
  { icon: Globe, title: 'It travels with you', body: 'Switch apps or hosting providers later and your whole history comes with you.' },
  { icon: Wifi, title: 'Works offline', body: 'An installable app that logs instantly and syncs when you are back online.' },
]

function TypeaheadAvatar({ actor }) {
  if (actor.avatar) return <img className="ta-avatar" src={actor.avatar} alt="" style={{ width: 26, height: 26 }} />
  return (
    <div className="ta-avatar center" style={{ width: 26, height: 26, display: 'flex' }}>
      {(actor.handle || '?')[0]?.toUpperCase()}
    </div>
  )
}

// The logged-out landing page. The live SkyBackdrop (App.jsx) paints behind the
// whole page; content scrolls over it with a subtle parallax. Above the fold is
// a "mission deck": a left rail with the wordmark, headline and sign-in, and a
// live instrument panel on the right. Below, a bento of the tracker types and a
// timeline of a day using them.
export default function Login() {
  const { login, authError } = useAuth()

  const [handle, setHandle] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [modal, setModal] = useState(null) // null | 'create' | 'info'

  // Modal: close on Escape, lock the background scroll while open.
  useEffect(() => {
    if (!modal) return
    const onKey = (e) => e.key === 'Escape' && setModal(null)
    document.addEventListener('keydown', onKey)
    const prev = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.removeEventListener('keydown', onKey)
      document.body.style.overflow = prev
    }
  }, [modal])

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
      login(h)
    } catch {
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

  const scrollToSignIn = () => {
    cardRef.current?.scrollIntoView({ behavior: 'smooth', block: 'center' })
    setTimeout(() => document.getElementById('lp-handle')?.focus(), 480)
  }

  const showList = open && handle.trim().replace(/^@/, '').length >= 2

  const signInCard = (
    <div className="lp-card" ref={cardRef}>
      {authError && (
        <div className="banner-error" role="alert">{String(authError)}</div>
      )}
      <form onSubmit={onSubmit} className="lp-form">
        <div className="field lp-ta" ref={fieldRef}>
          <div className="lp-ta-wrap">
            <Search size={15} className="muted lp-ta-icon" aria-hidden="true" />
            <input
              id="lp-handle"
              className="lp-ta-input"
              placeholder="you.bsky.social"
              aria-label="Your Bluesky or AT Protocol handle"
              value={handle}
              onChange={(e) => { setHandle(e.target.value); setOpen(true) }}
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
              {loading && results.length === 0 && <div className="ta-empty tiny muted">Searching…</div>}
              {!loading && results.length === 0 && (
                <div className="ta-empty tiny muted">No matches. Sign in with your full handle.</div>
              )}
              {results.map((a) => (
                <button key={a.did} type="button" className="ta-result" role="option" onClick={() => pick(a)}>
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

        <button className="btn btn-primary btn-lg btn-block" disabled={submitting || !handle.trim()}>
          {submitting ? 'Redirecting…' : (<>Sign in <ArrowRight size={17} /></>)}
        </button>
      </form>

      <button type="button" className="btn btn-block lp-create" onClick={() => setModal('create')}>
        <UserPlus size={16} /> Create an account
      </button>

      <button type="button" className="lp-learn" onClick={() => setModal('info')}>
        <ShieldCheck size={15} /> How your data works
      </button>
    </div>
  )

  const modalEl = modal && (
    <div className="lp-modal-overlay" onClick={() => setModal(null)}>
      <div
        className="lp-modal"
        role="dialog"
        aria-modal="true"
        aria-labelledby="lp-modal-title"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="lp-modal-head">
          <h2 id="lp-modal-title" className="lp-modal-title">
            {modal === 'create' ? 'Create an account' : 'How your data works'}
          </h2>
          <button type="button" className="lp-modal-close" onClick={() => setModal(null)} aria-label="Close">
            <X size={18} />
          </button>
        </div>
        <div className="lp-modal-body">
          {modal === 'create' ? (
            <PdsHostChooser onCreate={doLogin} onBack={() => setModal(null)} />
          ) : (
            <>
              <p className="pds-fine">
                You sign in with OAuth through your hosting provider, so we never see or
                store your password.
              </p>
              <AtmosphereExplainer />
            </>
          )}
        </div>
      </div>
    </div>
  )

  return (
    <>
    <div className="lp">
      {/* decorative depth layer that drifts on scroll, adding parallax to the sky */}
      <div className="lp-depth" aria-hidden="true" data-parallax style={{ '--pspeed': 0.05 }} />

      {/* ---- above the fold: the mission deck ---- */}
      <main className="lp-deck fade-in">
        <div className="lp-rail">
          <div className="lp-brand">
            <span className="lp-brand-dot" aria-hidden="true" />
            <span className="lp-brand-word">Tracker</span>
          </div>
          <h1 className="lp-title">Track habits, time, and data you own.</h1>
          <p className="lp-sub">
            Habits, time, lists, structured data, game scores, and projects.
            Everything saves to your account on the AT Protocol, the network that
            runs Bluesky.
          </p>
          {signInCard}
          <ul className="lp-facts">
            {FACTS.map((f) => <li key={f}>{f}</li>)}
          </ul>
        </div>

        <div className="lp-panel-wrap" data-parallax style={{ '--pspeed': -0.05 }}>
          <LandingPanel />
        </div>
      </main>

      {/* ---- bento of tracker types ---- */}
      <section className="lp-section" aria-label="What you can track">
        <div className="lp-section-inner wide">
          <p className="lp-eyebrow">What you can track</p>
          <h2 className="lp-h2">Six tracker types, one place.</h2>
          <p className="lp-lead">Every tile below is live. Tap a habit, run a timer, log a book, score a round.</p>
          <LandingBento />
        </div>
      </section>

      {/* ---- timeline of a day ---- */}
      <section className="lp-section" aria-label="A day, logged">
        <div className="lp-section-inner">
          <p className="lp-eyebrow">A day, logged</p>
          <h2 className="lp-h2">It all lands in one timeline.</h2>
          <p className="lp-lead">One place for every kind of entry, in the order you made them.</p>
          <LandingTimeline />
        </div>
      </section>

      {/* ---- ownership strip ---- */}
      <section className="lp-section" aria-label="Own your data">
        <div className="lp-section-inner wide">
          <p className="lp-eyebrow">Built on the AT Protocol</p>
          <h2 className="lp-h2">Your data belongs to you.</h2>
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
          <h2 className="lp-cta-title">Start tracking.</h2>
          <p className="lp-cta-sub">Free and open source. Sign in with a Bluesky account or create a new one.</p>
          <button type="button" className="btn btn-primary btn-lg lp-cta-btn" onClick={scrollToSignIn}>
            Get started <ArrowRight size={17} />
          </button>
          <p className="lp-cta-foot">On the AT Protocol. No ads, no lock-in.</p>
        </div>
      </section>
    </div>
    {modalEl}
    </>
  )
}

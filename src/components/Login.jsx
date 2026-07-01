import { useState } from 'react'
import { ArrowRight, BarChart3 } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { KIND_ORDER, KIND_META } from '../constants/kinds.js'
import KindIcon from './KindIcon.jsx'

// The logged-out landing page. Keeps the whole marketing/entry surface to a
// single, calm viewport: a short hero, the four tracker kinds, and the sign-in.
export default function Login() {
  const { login, authError } = useAuth()
  const [handle, setHandle] = useState('')
  const [submitting, setSubmitting] = useState(false)

  const onSubmit = (e) => {
    e.preventDefault()
    const h = handle.trim().replace(/^@/, '')
    if (!h) return
    setSubmitting(true)
    login(h) // redirects to the backend, then the PDS
  }

  return (
    <div className="lp">
      <div className="lp-glow" aria-hidden="true" />

      <main className="lp-inner fade-in">
        <section className="lp-hero">
          <div className="lp-mark" aria-hidden="true">
            <BarChart3 size={30} strokeWidth={2.25} />
          </div>
          <h1 className="lp-title">Track anything in your life, together</h1>
          <p className="lp-sub">
            Log habits, goals, and any data about your life, from sleep to
            savings to mood. Join challenges with friends and keep each other
            accountable.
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
            <div className="field">
              <label htmlFor="lp-handle">Bluesky handle</label>
              <input
                id="lp-handle"
                className="input"
                placeholder="you.bsky.social"
                value={handle}
                onChange={(e) => setHandle(e.target.value)}
                autoCapitalize="none"
                autoCorrect="off"
                autoComplete="username"
                spellCheck={false}
                enterKeyHint="go"
              />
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
            You'll authorize at your PDS; this app never sees your password.
          </p>
        </div>

        <p className="lp-foot">
          Every entry saves to your own AT&nbsp;Protocol account, even offline.
        </p>
      </main>
    </div>
  )
}

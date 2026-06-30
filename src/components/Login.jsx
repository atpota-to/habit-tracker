import { useState } from 'react'
import { useAuth } from '../hooks/useAuth.js'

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
    <div className="app-shell">
      <main className="container" style={{ maxWidth: 420, paddingTop: '12vh' }}>
        <div className="card stack fade-in">
          <div>
            <h1 style={{ marginBottom: 4 }}>tracker</h1>
            <p className="muted" style={{ marginTop: 0 }}>
              Track habits, goals, and data on the AT Protocol.
            </p>
          </div>
          {authError && (
            <div
              className="card"
              style={{ borderColor: 'var(--color-error)', color: 'var(--color-error)' }}
            >
              {String(authError)}
            </div>
          )}
          <form onSubmit={onSubmit} className="stack">
            <div className="field">
              <label>Bluesky handle</label>
              <input
                className="input"
                placeholder="you.bsky.social"
                value={handle}
                onChange={(e) => setHandle(e.target.value)}
                autoCapitalize="none"
                autoCorrect="off"
                spellCheck={false}
              />
            </div>
            <button className="btn btn-primary" disabled={submitting || !handle.trim()}>
              {submitting ? 'Redirecting…' : 'Sign in'}
            </button>
          </form>
          <p className="muted" style={{ fontSize: 12 }}>
            You'll be redirected to your PDS to authorize, then back here.
          </p>
        </div>
      </main>
    </div>
  )
}

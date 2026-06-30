import { useAuth } from '../hooks/useAuth.js'
import { toggleMode } from '../utils/theme.js'
import Login from './Login.jsx'
import { SunMoon, LogOut } from 'lucide-react'

export default function Layout({ children }) {
  const { isReady, isAuthenticated, session, logout } = useAuth()

  if (!isReady) {
    return (
      <div className="app-shell">
        <main className="container">
          <div className="skeleton" style={{ height: 56, marginBottom: 12 }} />
          <div className="skeleton" style={{ height: 120 }} />
        </main>
      </div>
    )
  }

  if (!isAuthenticated) return <Login />

  return (
    <div className="app-shell">
      <header
        style={{
          borderBottom: '1px solid var(--color-border)',
          background: 'var(--color-surface)',
        }}
      >
        <div
          className="container row spread"
          style={{ paddingTop: 12, paddingBottom: 12 }}
        >
          <strong style={{ letterSpacing: '-0.01em' }}>tracker</strong>
          <div className="row" style={{ gap: 12 }}>
            <span className="muted" style={{ fontSize: 14 }}>
              @{session?.handle}
            </span>
            <button className="btn btn-ghost" title="Toggle light/dark" onClick={toggleMode}>
              <SunMoon size={16} />
            </button>
            <button className="btn btn-ghost" title="Log out" onClick={logout}>
              <LogOut size={16} />
            </button>
          </div>
        </div>
      </header>
      <main className="container fade-in">{children}</main>
    </div>
  )
}

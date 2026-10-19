// Create an account (plan P2.10): pick a host, and its own sign-up page
// does the rest (config/pdsHosts.js; the logic of the legacy
// PdsHostChooser, kept): the host's base URL goes to useAuth().login, which
// OAuth-redirects to that host's authorize page, where the account is made.
// We collect no handle and no password. One press at a time: the rows lock
// while the redirect starts, and unlock if it fails to, or when Back from the
// host restores this page from the back/forward cache (useRestored).
//
// The address the visitor arrived on (location state `from`, set by the
// sign-in page) is where OAuth returns and where Back goes, so a new account
// made from a shared link lands on that link, not Home.
import { useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { useAuth } from '../../hooks/useAuth.js'
import { PDS_HOSTS } from '../../config/pdsHosts.js'
import { AlertIcon, BackLink, List, ListRow } from '../../ui'
import AuthFrame from './AuthFrame.jsx'
import { returnPathFor, signInErrorWords } from './authWords.js'
import { useRestored } from './useRestored.js'
import s from './Auth.module.css'

export default function CreateAccount() {
  const { login } = useAuth()
  const location = useLocation()
  const from = returnPathFor(location.state?.from)
  const [redirecting, setRedirecting] = useState(null)
  const [error, setError] = useState(null)
  useRestored(() => setRedirecting(null))

  const pick = (h) => {
    if (redirecting) return
    setError(null)
    setRedirecting(h.id)
    try {
      login(h.host, { redirectPath: from })
    } catch (err) {
      setRedirecting(null)
      const words = signInErrorWords(err?.message || 'error')
      setError(words === signInErrorWords('error') ? 'Couldn’t reach that host. Try again, or pick another.' : words)
    }
  }

  return (
    <AuthFrame
      name="create-account"
      title="Create an account"
      lede="Your account lives on a host you pick. It holds your handle and your data, and you can move to another host later and keep everything."
      top={
        <div>
          <BackLink href={from === '/' ? '/sign-in' : from} linkAs={Link}>
            Sign in
          </BackLink>
        </div>
      }
    >
      {error && (
        <p className={s.alert} role="alert">
          <AlertIcon />
          <span>{error}</span>
        </p>
      )}
      <List label="Choose a host">
        {PDS_HOSTS.map((h) => {
          const here = redirecting === h.id
          return (
            <ListRow
              key={h.id}
              title={h.name}
              subtitle={h.region}
              value={here ? 'Redirecting' : h.recommended ? 'Recommended' : undefined}
              onClick={() => pick(h)}
              aria-disabled={redirecting && !here ? 'true' : undefined}
              aria-label={`Create an account on ${h.name}, ${h.region}${h.recommended ? ', recommended' : ''}`}
            />
          )
        })}
      </List>
      <p className={s.small}>You choose a handle and password on the host’s own page, then come back here signed in.</p>
    </AuthFrame>
  )
}

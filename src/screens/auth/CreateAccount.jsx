// Create an account (plan P2.10, P6.1): pick a host, and its own sign-up page
// does the rest (config/pdsHosts.js; the logic of the legacy
// PdsHostChooser, kept): the host's base URL goes to useAuth().login, which
// OAuth-redirects to that host's authorize page, where the account is made.
// We collect no handle and no password. One press at a time: the rows lock
// while the redirect starts (the pressed one says "Redirecting", in its name
// too), and unlock if it fails to, or when Back from the host restores this
// page from the back/forward cache (useRestored).
// Offline, a press stays on the page and says why.
//
// The address the visitor arrived on (location state `from`, set by the
// landing, the sign-in page and a public page's bar) is where OAuth returns, so a new account
// made from a shared link lands on that link, not Home. Back goes back in
// history when the app pushed this page (the landing, the sign-in, a public
// page's bar), else to `from` (the landing for '/'); "Sign in" is its own
// link under the hosts, to /sign-in carrying `from` (a public page draws
// itself at its address, not the sign-in), so the way back never loops
// between the two pages.
import { useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { useAuth } from '../../hooks/useAuth.js'
import { useBack } from '../../app/nav.js'
import { PDS_HOSTS } from '../../config/pdsHosts.js'
import { AlertIcon, BackLink, Button, List, ListRow } from '../../ui'
import AuthFrame from './AuthFrame.jsx'
import { returnPathFor, signInErrorWords } from './authWords.js'
import { useRestored } from './useRestored.js'
import { useOnline } from './useOnline.js'
import s from './Auth.module.css'

export default function CreateAccount() {
  const { login } = useAuth()
  const location = useLocation()
  const from = returnPathFor(location.state?.from)
  const [redirecting, setRedirecting] = useState(null)
  const [error, setError] = useState(null)
  const [offlineTries, setOfflineTries] = useState(0)
  const online = useOnline()
  const back = useBack(from, 'Back')
  useRestored(() => setRedirecting(null))

  const pick = (h) => {
    if (redirecting) return
    if (online === false) {
      setOfflineTries((n) => n + 1)
      return
    }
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
      lede="Your account lives on a host you pick, the server that keeps your handle and your data. You can move to another host later and keep everything."
      top={
        <BackLink href={back.href} linkAs={back.linkAs} onClick={back.onClick} plain>
          Back
        </BackLink>
      }
    >
      {error && (
        <p className={s.alert} role="alert">
          <AlertIcon />
          <span>{error}</span>
        </p>
      )}
      {online === false && (
        <p key={offlineTries} className={s.alert} role={offlineTries ? 'alert' : 'status'}>
          <AlertIcon />
          <span>You’re offline. Making an account needs a connection.</span>
        </p>
      )}
      <List label="Choose a host">
        {PDS_HOSTS.map((h) => {
          const here = redirecting === h.id
          const value = here ? 'Redirecting' : h.recommended ? 'Recommended' : undefined
          // The name says what the row shows, in its order: the value word
          // too, so a row on its way to the host is heard as redirecting.
          return (
            <ListRow
              key={h.id}
              title={h.name}
              subtitle={h.region}
              value={value}
              onClick={() => pick(h)}
              aria-busy={here || undefined}
              aria-disabled={redirecting && !here ? 'true' : undefined}
              aria-label={`Create an account on ${h.name}, ${h.region}${value ? `, ${value.toLowerCase()}` : ''}`}
            />
          )
        })}
      </List>
      <p className={s.small}>You choose a handle and a password on the host’s own page, then come back here signed in. The same account works in Bluesky and other AT Protocol apps.</p>
      <div className={s.or}>
        <p className={s.small}>Already have an account?</p>
        <Button variant="secondary" href="/sign-in" linkAs={Link} state={{ from }}>
          Sign in
        </Button>
      </div>
    </AuthFrame>
  )
}

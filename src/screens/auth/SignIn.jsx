// Sign in (plan P2.10, improved in P6.1). Shown at /sign-in and, while
// signed out, at any address but / (the landing), /create-account and a
// public page (app/gate.js#signedOutView; a public page's bar links to
// /sign-in with the page as location state `from`): OAuth returns to the
// page sign-in started from, so a deep link still lands where it pointed.
// The handle field suggests Bluesky handles as you type (HandleField, an
// accessible combobox over hooks/useActorSearch). An empty press, or a
// handle that can't be one (a space, a bare name), is caught before the
// redirect and said under the field, with focus put there (a press made from
// the field, Enter, moves no focus, so a hidden status says it instead);
// otherwise the handle goes to useAuth().login, which redirects to the
// account's host. An error from the OAuth callback is shown above the form
// in plain words, never as the raw code (authWords.js): useAuth().authError
// (its code) with the client's authErrorDescription beside it, read off
// whatever address the sign-in returned to, since the backend sends a failed
// sign-in back to the deep link it started from.
// Create an account carries this address along (location state `from`), so a
// new account lands on the deep link too. Back from the host restores the
// page from the back/forward cache with its busy state, so a restore unlocks
// the button (useRestored). At /sign-in the way back leads to the landing; on
// a deep link, where there is nothing to go back to, "What is [App name]?"
// does, carrying the link along (location state `from`): the landing hands
// it back to /sign-in and /create-account, so OAuth still returns to it.
// Offline, Sign in stays on the page and says why (the redirect would only
// reach the browser's own offline page).
import { useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { Link, useLocation } from 'react-router-dom'
import { useAuth } from '../../hooks/useAuth.js'
import { useBack } from '../../app/nav.js'
import { AlertIcon, BackLink, Button, PrivacyNote } from '../../ui'
import AuthFrame from './AuthFrame.jsx'
import { APP_NAME } from './Brand.jsx'
import HandleField from './HandleField.jsx'
import { NO_HANDLE, cleanHandle, handleProblem, returnPathFor, signInErrorWords } from './authWords.js'
import { useRestored } from './useRestored.js'
import { useOnline } from './useOnline.js'
import s from './Auth.module.css'

export default function SignIn() {
  const { login, authError, oauthClient } = useAuth()
  const online = useOnline()
  const [handle, setHandle] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const [problem, setProblem] = useState('')
  // The problem again, for a press made from the field (keyed per press).
  const [said, setSaid] = useState({ text: '', n: 0 })
  // Presses made offline: each one says so again (a fresh alert).
  const [offlineTries, setOfflineTries] = useState(0)
  const field = useRef(null)
  const location = useLocation()
  const { pathname, search } = location
  useRestored(() => setBusy(false))
  const fromLanding = /^\/sign-in\/?$/.test(pathname)
  // Where OAuth returns: this deep link (its query too: a group's page is
  // /friends/groups?group=…), or at /sign-in the one the landing carried
  // here ('/' with none).
  const returnTo = fromLanding ? returnPathFor(location.state?.from) : returnPathFor(pathname + search)
  const back = useBack('/', 'Back')

  const submit = (e) => {
    e.preventDefault()
    if (busy) return
    const h = cleanHandle(handle)
    const why = h ? handleProblem(h) : NO_HANDLE
    if (why) {
      const el = field.current
      if (el && document.activeElement === el) {
        setProblem(why)
        setSaid((x) => ({ text: why, n: x.n + 1 }))
      } else {
        // The field carries the words before focus lands, so they are read
        // as its description.
        flushSync(() => setProblem(why))
        el?.focus()
      }
      return
    }
    setProblem('')
    if (online === false) {
      setOfflineTries((n) => n + 1)
      return
    }
    setError(null)
    setBusy(true)
    try {
      login(h, { redirectPath: returnTo })
    } catch (err) {
      setBusy(false)
      setError(signInErrorWords(err?.message || 'error'))
    }
  }

  const shown = error || signInErrorWords(authError, oauthClient?.authErrorDescription)

  return (
    <AuthFrame
      name="sign-in"
      title="Sign in"
      lede="Use your Bluesky account, or any account on the AT Protocol."
      top={
        fromLanding ? (
          <BackLink href={back.href} linkAs={back.linkAs} onClick={back.onClick} plain>
            Back
          </BackLink>
        ) : (
          <Button variant="text" size="sm" href="/" linkAs={Link} state={{ from: returnTo }} className={s.topText}>
            What is {APP_NAME}?
          </Button>
        )
      }
    >
      {shown && (
        <p className={s.alert} role="alert">
          <AlertIcon />
          <span>{shown}</span>
        </p>
      )}
      {online === false && (
        <p key={offlineTries} className={s.alert} role={offlineTries ? 'alert' : 'status'}>
          <AlertIcon />
          <span>You’re offline. Signing in needs a connection.</span>
        </p>
      )}
      <form className={s.form} onSubmit={submit} noValidate>
        <HandleField
          ref={field}
          value={handle}
          onChange={(v) => {
            setHandle(v)
            if (problem) setProblem('')
          }}
          error={problem || undefined}
        />
        <span role="status" className="sr">
          {said.text && <span key={said.n}>{said.text}</span>}
        </span>
        <Button type="submit" busy={busy} busyLabel="Taking you to your account">
          Sign in
        </Button>
      </form>
      <div className={s.or}>
        <p className={s.small}>New to the AT Protocol?</p>
        <Button variant="secondary" href="/create-account" linkAs={Link} state={{ from: returnTo }}>
          Create an account
        </Button>
      </div>
      <PrivacyNote kind="public" className={s.inset}>
        What you log is saved to your own account, where anyone can look it up. New trackers start off your profile.
      </PrivacyNote>
    </AuthFrame>
  )
}

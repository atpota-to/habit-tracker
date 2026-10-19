// Sign in (plan P2.10, the minimal sign-in; P6.1 builds the landing). Shown
// at /sign-in and, while signed out, at any address: OAuth returns to the
// page sign-in started from, so a deep link still lands where it pointed.
// The handle goes to useAuth().login, which redirects to the account's host;
// an empty press puts focus in the field. An error from the OAuth callback
// (useAuth().authError) is shown above the form in plain words, never as
// the raw code (authWords.js). Create an account carries this address along
// (location state `from`), so a new account lands on the deep link too.
// Back from the host restores the page from the back/forward cache with its
// busy state, so a restore unlocks the button (useRestored).
import { useRef, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { useAuth } from '../../hooks/useAuth.js'
import { AlertIcon, Button, Field, PrivacyNote } from '../../ui'
import AuthFrame from './AuthFrame.jsx'
import { returnPathFor, signInErrorWords } from './authWords.js'
import { useRestored } from './useRestored.js'
import s from './Auth.module.css'

const cleanHandle = (raw) =>
  String(raw || '')
    .trim()
    .replace(/^@/, '')

export default function SignIn() {
  const { login, authError } = useAuth()
  const [handle, setHandle] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const field = useRef(null)
  const { pathname } = useLocation()
  useRestored(() => setBusy(false))

  const submit = (e) => {
    e.preventDefault()
    if (busy) return
    const h = cleanHandle(handle)
    if (!h) {
      field.current?.focus()
      return
    }
    setError(null)
    setBusy(true)
    try {
      login(h)
    } catch (err) {
      setBusy(false)
      setError(signInErrorWords(err?.message || 'error'))
    }
  }

  const shown = error || signInErrorWords(authError)

  return (
    <AuthFrame name="sign-in" title="Sign in" lede="Use your Bluesky account, or any account on the AT Protocol.">
      {shown && (
        <p className={s.alert} role="alert">
          <AlertIcon />
          <span>{shown}</span>
        </p>
      )}
      <form className={s.form} onSubmit={submit} noValidate>
        <Field
          ref={field}
          label="Your handle"
          placeholder="you.bsky.social"
          value={handle}
          onChange={(e) => setHandle(e.target.value)}
          autoCapitalize="none"
          autoCorrect="off"
          autoComplete="username"
          spellCheck={false}
          enterKeyHint="go"
        />
        <Button type="submit" busy={busy} busyLabel="Taking you to your account">
          Sign in
        </Button>
      </form>
      <div className={s.or}>
        <Button variant="secondary" href="/create-account" linkAs={Link} state={{ from: returnPathFor(pathname) }}>
          Create an account
        </Button>
      </div>
      <PrivacyNote kind="public">
        What you log is saved to your own account, where anyone can look it up. New trackers start off your profile.
      </PrivacyNote>
    </AuthFrame>
  )
}

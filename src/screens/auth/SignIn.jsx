// Sign in (plan P2.10, improved in P6.1; in steps since P9.1, anisota's
// pattern). Shown at /sign-in and, while signed out, at any address but /
// (the landing), /create-account and a public page (app/gate.js#signedOutView;
// a public page's bar links to /sign-in with the page as location state
// `from`): OAuth returns to the page sign-in started from, so a deep link
// still lands where it pointed.
//
// Three steps, each its own h1 (AuthFrame's `step`: focus moves to it, and
// the step slides, app/viewTransitions.js#stepTransition):
//   - accounts, "Welcome back": the accounts this device has signed in with
//     (useAuth().accounts, utils/accounts.js), newest first, opened when
//     there are any. One still signed in here switches to it at once
//     (useAuth().switchAccount); a signed-out one goes straight to its host,
//     as anisota's saved accounts do. Edit forgets one on this device (one
//     still signed in is signed out first). Use another account goes on to
//     the handle.
//   - handle, "Sign in": the handle field (HandleField, an accessible
//     combobox over hooks/useActorSearch). An empty press, or a handle that
//     can't be one, is caught before anything is asked and said under the
//     field, with focus put there (a press made from the field, Enter, moves
//     no focus, so a hidden status says it instead). Otherwise Continue
//     looks the account up (useIdentityLookup over
//     services/identityService.js): no such handle is said under the field;
//     a lookup that couldn't ask says so with Continue anyway, which signs in
//     with what was typed. A host's address (a URL) goes to the host at once.
//   - found, "Is this you?": the account's face, name and handle, then
//     "Continue at bsky.social" (the host whose page the password is typed
//     on), the line saying so, and Not you?, back to the handle. An account
//     already signed in on this device just switches.
// An error from the OAuth callback (useAuth().authError) is shown above the
// step in plain words, never as the raw code (authWords.js). Create an
// account carries this address along (location state `from`), so a new
// account lands on the deep link too. Back from the host restores the page
// from the back/forward cache with its busy state, so a restore unlocks it
// (useRestored). At /sign-in the way back leads to the landing (or a step
// back); on a deep link, where there is nothing to go back to, "What is
// [App name]?" does, carrying the link along (location state `from`): the
// landing hands it back to /sign-in and /create-account, so OAuth still
// returns to it. Offline, nothing leaves the page and it says why (the
// redirect would only reach the browser's own offline page).
import { useId, useMemo, useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { Link, useLocation } from 'react-router-dom'
import { useAuth } from '../../hooks/useAuth.js'
import { useBack } from '../../app/nav.js'
import { stepTransition } from '../../app/viewTransitions.js'
import { AlertIcon, BackLink, Button, Icons, List, PrivacyNote } from '../../ui'
import AuthFrame from './AuthFrame.jsx'
import { APP_NAME } from './Brand.jsx'
import HandleField from './HandleField.jsx'
import { NO_HANDLE, handleProblem, returnPathFor, signInErrorWords } from './authWords.js'
import { useRestored } from './useRestored.js'
import { useOnline } from './useOnline.js'
import { AccountFace, AccountRow } from '../accounts/AccountFace.jsx'
import { useIdentityLookup } from '../accounts/useIdentityLookup.js'
import { resolveSignInHost } from '../../services/identityService.js'
import { accountLabel } from '../../utils/accounts.js'
import {
  classifySignInInput,
  continueWords,
  hostPageWords,
  lookupFailedWords,
  normalizeSignInInput,
  notFoundWords,
  openingWords,
  signInIdOf,
} from '../../utils/signInIdentity.js'
import s from './Auth.module.css'

const TITLES = { accounts: 'Welcome back', handle: 'Sign in', found: 'Is this you?' }
// Edit's second press on an account with a clock running only on this
// device, within this long, forgets it anyway (useAuth().signOutAccount).
const CLOCK_WINDOW_MS = 60 * 1000

export default function SignIn() {
  const { login, authError, accounts, oauthClient, switchAccount, signOutAccount, forgetAccount } = useAuth()
  const online = useOnline()
  const saved = useMemo(() => (accounts?.length ? accounts : oauthClient?.accounts?.() || []), [accounts, oauthClient])
  const [step, setStep] = useState(() => (saved.length ? 'accounts' : 'handle'))
  const [handle, setHandle] = useState('')
  const [identity, setIdentity] = useState(null)
  const [finding, setFinding] = useState(false)
  // What's on its way: { did | 'found' | 'anyway', host }.
  const [leaving, setLeaving] = useState(null)
  const [editing, setEditing] = useState(false)
  const [error, setError] = useState(null)
  const [notice, setNotice] = useState(null) // { text, anyway? }
  const [problem, setProblem] = useState('')
  // The problem again, for a press made from the field (keyed per press).
  const [said, setSaid] = useState({ text: '', n: 0 })
  // Presses made offline: each one says so again (a fresh alert).
  const [offlineTries, setOfflineTries] = useState(0)
  const clockWarned = useRef({ did: null, at: 0 })
  const field = useRef(null)
  const location = useLocation()
  const { pathname, search } = location
  const { lookup, cancel } = useIdentityLookup()
  const listId = useId()
  useRestored(() => {
    setLeaving(null)
    setFinding(false)
  })
  const fromLanding = /^\/sign-in\/?$/.test(pathname)
  // Where OAuth returns: this deep link (its query too: a group's page is
  // /friends/groups?group=…), or at /sign-in the one the landing carried
  // here ('/' with none).
  const returnTo = fromLanding ? returnPathFor(location.state?.from) : returnPathFor(pathname + search)
  const back = useBack('/', 'Back')

  const go = (next, direction = 'forward') => {
    setError(null)
    setNotice(null)
    stepTransition(direction, () => setStep(next))
  }
  // The step before this one, if any: Back goes there before it leaves the page.
  const prev = step === 'found' ? 'handle' : step === 'handle' && saved.length ? 'accounts' : null

  const offline = () => {
    if (online !== false) return false
    setOfflineTries((n) => n + 1)
    return true
  }

  // Leave for the host. `what` names the row or button that waits.
  const leave = (id, what, host = null) => {
    if (!id || offline()) return
    setError(null)
    setLeaving({ what, host })
    try {
      login(id, { redirectPath: returnTo })
    } catch (err) {
      setLeaving(null)
      setError(signInErrorWords(err?.message || 'error'))
    }
  }

  // An account signed in on this device: switch to it. One whose session
  // ended, or whose host wants the password again, goes to its host instead.
  const continueAs = async (account, what, host = null) => {
    if (leaving) return
    if (account.signedIn) {
      setLeaving({ what, host, switching: true })
      const r = await switchAccount(account.did, { to: returnTo })
      if (r.ok) return
    }
    if (!host && what !== 'found') {
      // Its host, for the busy words, while the browser is on its way.
      resolveSignInHost(account.did)
        .then((h) => h && setLeaving((x) => (x && x.what === what ? { ...x, host: h } : x)))
        .catch(() => {})
    }
    leave(signInIdOf(account), what, host)
  }

  const savedFor = (did) => saved.find((a) => a.did === did) || null

  const submit = async (e) => {
    e.preventDefault()
    if (finding || leaving) return
    const value = normalizeSignInInput(handle)
    const kind = classifySignInInput(value)
    const why = kind === 'empty' ? NO_HANDLE : handleProblem(value)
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
    setNotice(null)
    if (offline()) return
    // A host's address: nothing to look up, so straight there.
    if (kind === 'url') return leave(value, 'anyway')
    setError(null)
    setFinding(true)
    const r = await lookup(value)
    setFinding(false)
    if (r.aborted) return
    if (r.identity) {
      setIdentity(r.identity)
      go('found')
      return
    }
    if (r.error === 'not-found') {
      const words = notFoundWords(value)
      const el = field.current
      if (el && document.activeElement === el) {
        setProblem(words)
        setSaid((x) => ({ text: words, n: x.n + 1 }))
      } else {
        flushSync(() => setProblem(words))
        el?.focus()
      }
      return
    }
    setNotice({ text: lookupFailedWords(value), anyway: value })
  }

  // The identity stays until the next lookup, so the step sliding away
  // still shows it.
  const notMe = () => {
    cancel()
    go('handle', 'back')
  }

  const forget = async (account) => {
    if (account.signedIn) {
      const now = Date.now()
      const again = clockWarned.current.did === account.did && now - clockWarned.current.at < CLOCK_WINDOW_MS
      const r = await signOutAccount(account.did, { discardClock: again })
      if (!r.ok && r.reason === 'clock') {
        clockWarned.current = { did: account.did, at: now }
        setNotice({ text: `${accountLabel(account)} has a clock running only on this device. Forget it again to discard the clock.` })
        return
      }
    }
    clockWarned.current = { did: null, at: 0 }
    forgetAccount(account.did)
    setNotice(null)
    if (saved.length <= 1) {
      setEditing(false)
      go('handle')
    }
  }

  const shown = error || signInErrorWords(authError)
  const already = identity ? savedFor(identity.did) : null
  const foundHere = !!already?.signedIn

  const top = prev ? (
    <BackLink
      href={back.href}
      plain
      onClick={(e) => {
        e?.preventDefault?.()
        if (step === 'found') return notMe()
        go(prev, 'back')
      }}
    >
      Back
    </BackLink>
  ) : fromLanding ? (
    <BackLink href={back.href} linkAs={back.linkAs} onClick={back.onClick} plain>
      Back
    </BackLink>
  ) : (
    <Button variant="text" size="sm" href="/" linkAs={Link} state={{ from: returnTo }} className={s.topText}>
      What is {APP_NAME}?
    </Button>
  )

  return (
    <AuthFrame
      name="sign-in"
      step={step}
      title={TITLES[step]}
      lede={step === 'handle' ? 'Use your Bluesky account, or any account on the AT Protocol.' : undefined}
      top={top}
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
      {notice && (
        <div className={s.alert} role="alert">
          <AlertIcon />
          <span className={s.alertBody}>
            <span>{notice.text}</span>
            {notice.anyway && (
              <Button variant="text" size="sm" className={s.alertAction} onClick={() => leave(notice.anyway, 'anyway')} busy={leaving?.what === 'anyway'}>
                Continue anyway
              </Button>
            )}
          </span>
        </div>
      )}

      {step === 'accounts' && (
        <>
          <div className={s.listHead}>
            <h2 className={s.listTitle} id={listId}>
              On this device
            </h2>
            <Button variant="text" size="sm" aria-pressed={editing} onClick={() => setEditing((on) => !on)}>
              {editing ? 'Done' : 'Edit'}
            </Button>
          </div>
          <List labelledBy={listId} className={s.accounts}>
            {saved.map((a) => (
              <AccountRow
                key={a.did}
                account={a}
                onClick={editing ? undefined : () => continueAs(a, a.did)}
                busy={leaving?.what === a.did ? (leaving.switching ? 'Signing in' : openingWords(leaving.host)) : ''}
                chevron={editing ? false : undefined}
                trailing={
                  editing ? (
                    <Button variant="text" size="sm" onClick={() => forget(a)} aria-label={`Forget ${accountLabel(a)} on this device`}>
                      Forget
                    </Button>
                  ) : undefined
                }
              />
            ))}
          </List>
          <Button variant="secondary" onClick={() => go('handle')} disabled={editing}>
            Use another account
          </Button>
        </>
      )}

      {step === 'handle' && (
        <form className={s.form} onSubmit={submit} noValidate>
          <HandleField
            ref={field}
            value={handle}
            onChange={(v) => {
              setHandle(v)
              if (problem) setProblem('')
              if (notice) setNotice(null)
            }}
            error={problem || undefined}
          />
          <span role="status" className="sr">
            {said.text && <span key={said.n}>{said.text}</span>}
          </span>
          <Button type="submit" busy={finding || leaving?.what === 'anyway'} busyLabel={finding ? 'Looking up your account' : 'Taking you to your account'}>
            Continue
          </Button>
        </form>
      )}

      {step === 'found' && identity && (
        <>
          <AccountFace account={identity} />
          {foundHere ? (
            <Button busy={!!leaving} busyLabel="Signing in" onClick={() => continueAs(already, 'found', identity.host)}>
              Continue
            </Button>
          ) : (
            <>
              <Button
                iconEnd={<Icons.arrowRight />}
                busy={leaving?.what === 'found'}
                busyLabel={openingWords(identity.host)}
                onClick={() => !leaving && leave(signInIdOf(identity), 'found', identity.host)}
              >
                {continueWords(identity.host)}
              </Button>
              <p className={`${s.small} ${s.inset}`}>{hostPageWords(identity.host)}</p>
            </>
          )}
          <div className={s.links}>
            <Button variant="text" size="sm" onClick={notMe}>
              Not you?
            </Button>
          </div>
        </>
      )}

      {step !== 'found' && (
        <div className={s.or}>
          <p className={s.small}>New to the AT Protocol?</p>
          <Button variant="secondary" href="/create-account" linkAs={Link} state={{ from: returnTo }}>
            Create an account
          </Button>
        </div>
      )}
      {step === 'handle' && (
        <PrivacyNote kind="public" className={s.inset}>
          What you log is saved to your own account, where anyone can look it up. New trackers start off your profile.
        </PrivacyNote>
      )}
    </AuthFrame>
  )
}

// Accounts (P9.1, anisota's pattern): the accounts this device has signed in
// with, opened from the Accounts row in You and Settings
// (app/overlays.js#openAccounts, an app overlay that needs an account).
//
// Steps, one sheet:
//   - list, "Accounts": the account you're in (marked current), the others
//     signed in here, each a press away (useAuth().switchAccount: the page
//     reloads as it), and the signed-out ones, each pressed to sign back in
//     at its host. Edit signs out of another one (its snapshot and check-in
//     times go, as a sign-out's do) or forgets a signed-out one (useForget:
//     what it never sent goes with it, asked by a second press). The account
//     you're in signs out from Settings' Sign out, never here. One whose
//     deletion isn't finished says so, and while the account you're in is
//     being deleted a line says that waits for as long as you're away.
//   - add, "Add an account": the handle, looked up as the sign-in page does
//     (useIdentityLookup); no such handle is said under the field.
//   - found, "Is this you?": the face, then "Continue at bsky.social" and
//     the line saying the password is typed there, or a switch when that
//     account is already signed in here, or that it's the one you're in.
//   - pending: leaving the account you're in with changes it couldn't send
//     (useAuth().changesLeft) asks first; they stay keyed to it and sync
//     when it is back, but for any the browser wouldn't store.
// Opening it asks the backend which saved sessions still stand
// (checkAccounts) and refreshes the signed-out ones' faces from the public
// AppView (services/identityService.js#loadAccountProfiles).
import { useEffect, useId, useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { AlertIcon, Button, Icons, List, ResponsiveSheet } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import HandleField from '../auth/HandleField.jsx'
import { NO_HANDLE, handleProblem, signInErrorWords } from '../auth/authWords.js'
import { useOnline } from '../auth/useOnline.js'
import { useRestored } from '../auth/useRestored.js'
import { AccountFace, AccountRow } from './AccountFace.jsx'
import { useForget } from './useForget.js'
import { useIdentityLookup } from './useIdentityLookup.js'
import { useFlaggedDids } from '../../state/deletionStore.js'
import { DELETE_WORDS, UNFINISHED } from '../../utils/accountDeletion.js'
import { loadAccountProfiles, resolveSignInHost } from '../../services/identityService.js'
import { accountHandle, accountLabel, needsRefresh, switchPendingWords } from '../../utils/accounts.js'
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
import s from './Accounts.module.css'

const TITLES = { list: 'Accounts', add: 'Add an account', found: 'Is this you?' }
const CLOCK_WINDOW_MS = 60 * 1000

export default function AccountsSheet({ open, onClose, intent = null }) {
  const { accounts, oauthClient, login, switchAccount, changesLeft, signOutAccount, checkAccounts } = useAuth()
  const unfinished = useFlaggedDids()
  const online = useOnline()
  const [step, setStep] = useState(intent === 'add' ? 'add' : 'list')
  const [editing, setEditing] = useState(false)
  const [handle, setHandle] = useState('')
  const [identity, setIdentity] = useState(null)
  const [finding, setFinding] = useState(false)
  const [leaving, setLeaving] = useState(null) // { what, host, switching }
  const [problem, setProblem] = useState('')
  const [notice, setNotice] = useState(null) // { text, anyway? }
  const [asking, setAsking] = useState(null) // { pending, unkept, title, confirm, run }
  const clockWarned = useRef({ did: null, at: 0 })
  const formId = useId()
  const signedOutId = useId()
  const field = useRef(null)
  const addRef = useRef(null)
  const faceRef = useRef(null)
  const stayRef = useRef(null)
  const { lookup, cancel } = useIdentityLookup()
  useRestored(() => {
    setLeaving(null)
    setFinding(false)
  })

  const current = accounts.find((a) => a.active) || null
  const others = accounts.filter((a) => !a.active && a.signedIn)
  const signedOut = accounts.filter((a) => !a.active && !a.signedIn)
  const editable = others.length + signedOut.length > 0

  // Which saved sessions still stand, and fresher faces for the signed-out.
  useEffect(() => {
    if (!open) return undefined
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
    checkAccounts().catch(() => {})
    const stale = (oauthClient?.accounts?.() || []).filter((a) => !a.signedIn && needsRefresh(a)).map((a) => a.did)
    if (stale.length) {
      loadAccountProfiles(stale, { signal: ctrl?.signal })
        .then((profiles) => !ctrl?.signal.aborted && oauthClient?.updateProfiles?.(profiles))
        .catch(() => {})
    }
    return () => ctrl?.abort()
  }, [open, checkAccounts, oauthClient])

  // Each step puts focus where it starts: the field, the account found, the
  // way back to the list.
  const moved = useRef(false)
  useEffect(() => {
    if (!moved.current) {
      moved.current = true
      return
    }
    if (step === 'add') field.current?.focus()
    else if (step === 'found') faceRef.current?.focus()
    else if (step === 'list') addRef.current?.focus()
  }, [step])
  useEffect(() => {
    if (asking) stayRef.current?.focus()
  }, [asking])

  const go = (next) => {
    setNotice(null)
    setProblem('')
    setEditing(false)
    setStep(next)
  }

  const offline = () => {
    if (online !== false) return false
    setNotice({ text: 'You’re offline. Signing in needs a connection.' })
    return true
  }

  // Leaving the account you're in (a switch, or a trip to a host): send what
  // it queued first, and ask when some of it can't go yet.
  const leaveCurrent = async (what, run, words) => {
    setLeaving({ what, host: words.host || null, switching: !!words.switching })
    const { pending, unkept } = await changesLeft()
    if (pending) {
      setLeaving(null)
      setAsking({ pending, unkept, title: words.title, confirm: words.confirm, run })
      return
    }
    run()
  }

  // To a host: the browser leaves the app.
  const toHost = (id, what, host = null) => {
    setLeaving((x) => ({ what, host: host || (x?.what === what ? x.host : null) }))
    try {
      login(id, { redirectPath: '/' })
    } catch (err) {
      setLeaving(null)
      setNotice({ text: signInErrorWords(err?.message || 'error') })
    }
  }

  // An account signed in here: the page reloads as it. One whose session
  // ended, or whose host wants the password again, goes to its host.
  const doSwitch = async (account, what) => {
    setLeaving({ what, switching: true })
    const r = await switchAccount(account.did, { leavePending: true })
    if (r.ok) return
    if (offline()) {
      setLeaving(null)
      return
    }
    toHost(signInIdOf(account), what)
  }

  const pickOther = (account) => {
    if (leaving) return
    leaveCurrent(account.did, () => doSwitch(account, account.did), {
      switching: true,
      title: `Switch to ${accountLabel(account)}?`,
      confirm: 'Switch',
    })
  }

  const pickSignedOut = (account) => {
    if (leaving || offline()) return
    resolveSignInHost(account.did)
      .then((h) => h && setLeaving((x) => (x && x.what === account.did ? { ...x, host: h } : x)))
      .catch(() => {})
    leaveCurrent(account.did, () => toHost(signInIdOf(account), account.did), {
      title: `Sign in as ${accountLabel(account)}?`,
      confirm: 'Continue',
    })
  }

  const signOutOther = async (account) => {
    const now = Date.now()
    const again = clockWarned.current.did === account.did && now - clockWarned.current.at < CLOCK_WINDOW_MS
    const r = await signOutAccount(account.did, { discardClock: again })
    if (!r.ok && r.reason === 'clock') {
      clockWarned.current = { did: account.did, at: now }
      setNotice({ text: `${accountLabel(account)} has a clock running only on this device. Sign out again to discard it.` })
      return
    }
    clockWarned.current = { did: null, at: 0 }
    setNotice(null)
  }

  const forgetOne = useForget((text) => setNotice(text ? { text } : null))
  const forget = async (account) => {
    if ((await forgetOne(account)) && !others.length && signedOut.length <= 1) setEditing(false)
  }

  const say = (words) => {
    const el = field.current
    if (el && document.activeElement === el) setProblem(words)
    else {
      flushSync(() => setProblem(words))
      el?.focus()
    }
  }

  const submit = async (e) => {
    e?.preventDefault?.()
    if (finding || leaving) return
    const value = normalizeSignInInput(handle)
    const kind = classifySignInInput(value)
    const why = kind === 'empty' ? NO_HANDLE : handleProblem(value)
    if (why) return say(why)
    setProblem('')
    setNotice(null)
    if (offline()) return
    if (kind === 'url') {
      return leaveCurrent('anyway', () => toHost(value, 'anyway'), { title: 'Add an account?', confirm: 'Continue' })
    }
    setFinding(true)
    const r = await lookup(value)
    setFinding(false)
    if (r.aborted) return
    if (r.identity) {
      setIdentity(r.identity)
      go('found')
      return
    }
    if (r.error === 'not-found') return say(notFoundWords(value))
    setNotice({ text: lookupFailedWords(value), anyway: value })
  }

  const close = () => {
    if (leaving?.switching) return
    cancel()
    onClose?.()
  }

  const found = identity ? accounts.find((a) => a.did === identity.did) || null : null
  const foundIsCurrent = !!found?.active
  const foundHere = !!found?.signedIn && !foundIsCurrent

  const continueFound = () => {
    if (leaving || !identity) return
    if (foundHere) return pickOther(found)
    if (offline()) return
    leaveCurrent('found', () => toHost(signInIdOf(identity), 'found', identity.host), {
      host: identity.host,
      title: `Sign in as ${accountLabel(identity)}?`,
      confirm: continueWords(identity.host),
    })
  }

  let footer = null
  if (step === 'list') {
    footer = (
      <>
        {editable && (
          <Button variant="secondary" aria-pressed={editing} onClick={() => setEditing((on) => !on)} disabled={!!leaving}>
            {editing ? 'Done' : 'Edit'}
          </Button>
        )}
        <Button ref={addRef} full onClick={() => go('add')} disabled={editing || !!leaving}>
          Add an account
        </Button>
      </>
    )
  } else if (step === 'add') {
    footer = (
      <>
        <Button variant="secondary" onClick={() => (cancel(), go('list'))} disabled={!!leaving}>
          Back
        </Button>
        <Button type="submit" form={formId} full busy={finding || leaving?.what === 'anyway'} busyLabel={finding ? 'Looking up the account' : 'Taking you to the account'}>
          Continue
        </Button>
      </>
    )
  } else if (step === 'found') {
    // One wide button ("Continue at bsky.social" fits a phone on one line);
    // Not you? waits under the account.
    footer = foundIsCurrent ? (
      <Button variant="secondary" full onClick={() => go('add')}>
        Back
      </Button>
    ) : (
      <Button
        full
        iconEnd={foundHere ? undefined : <Icons.arrowRight />}
        onClick={continueFound}
        busy={leaving?.what === 'found' || (foundHere && leaving?.what === found?.did)}
        busyLabel={foundHere ? 'Switching' : openingWords(identity?.host)}
      >
        {foundHere ? `Switch to ${accountLabel(found)}` : continueWords(identity?.host)}
      </Button>
    )
  }

  const underName = (a) => (unfinished.includes(a.did) ? UNFINISHED : editing ? accountHandle(a) : undefined)
  const busyWords = (a) => (leaving?.what === a.did ? (leaving.switching ? 'Switching' : openingWords(leaving.host)) : '')

  return (
    <>
      <ResponsiveSheet open={open && !asking} onClose={close} title={TITLES[step]} closeDisabled={!!leaving?.switching} footer={footer}>
        <div className={s.sheet}>
          {notice && (
            <div className={s.alert} role="alert">
              <AlertIcon />
              <span className={s.alertBody}>
                <span>{notice.text}</span>
                {notice.anyway && (
                  <Button
                    variant="text"
                    size="sm"
                    className={s.alertAction}
                    busy={leaving?.what === 'anyway'}
                    onClick={() => leaveCurrent('anyway', () => toHost(notice.anyway, 'anyway'), { title: 'Add an account?', confirm: 'Continue' })}
                  >
                    Continue anyway
                  </Button>
                )}
              </span>
            </div>
          )}

          {step === 'list' && (
            <>
              {current && unfinished.includes(current.did) && <p className={s.note}>{DELETE_WORDS.accountsNote}</p>}
              <List label="Signed in here" className={s.list}>
                {current && <AccountRow account={current} current value={<Icons.check size={18} />} subtitle={accountHandle(current)} />}
                {others.map((a) => (
                  <AccountRow
                    key={a.did}
                    account={a}
                    subtitle={underName(a)}
                    onClick={editing ? undefined : () => pickOther(a)}
                    busy={busyWords(a)}
                    chevron={editing ? false : undefined}
                    trailing={
                      editing ? (
                        <Button variant="text" size="sm" onClick={() => signOutOther(a)} aria-label={`Sign out of ${accountLabel(a)}`}>
                          Sign out
                        </Button>
                      ) : undefined
                    }
                  />
                ))}
              </List>
              {signedOut.length > 0 && (
                <>
                  <h3 className={s.listTitle} id={signedOutId}>
                    Signed out
                  </h3>
                  <List labelledBy={signedOutId} className={s.list}>
                    {signedOut.map((a) => (
                      <AccountRow
                        key={a.did}
                        account={a}
                        subtitle={underName(a)}
                        onClick={editing ? undefined : () => pickSignedOut(a)}
                        busy={busyWords(a)}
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
                </>
              )}
            </>
          )}

          {step === 'add' && (
            <form id={formId} className={s.form} onSubmit={submit} noValidate>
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
            </form>
          )}

          {step === 'found' && identity && (
            <>
              <div ref={faceRef} tabIndex={-1} role="group" aria-label={`Is this you? ${accountLabel(identity)}`} className={s.faceWrap}>
                <AccountFace account={identity} />
              </div>
              {foundIsCurrent ? (
                <p className={s.note}>You’re signed in as {accountLabel(identity)} now.</p>
              ) : !foundHere ? (
                <p className={s.note}>{hostPageWords(identity.host)}</p>
              ) : null}
              {!foundIsCurrent && (
                <div className={s.links}>
                  <Button variant="text" size="sm" onClick={() => go('add')} disabled={!!leaving}>
                    Not you?
                  </Button>
                </div>
              )}
            </>
          )}
        </div>
      </ResponsiveSheet>
      <ResponsiveSheet
        open={open && !!asking}
        onClose={() => setAsking(null)}
        title={asking?.title || ''}
        description={asking ? switchPendingWords(asking.pending, current, asking.unkept) : ''}
        footer={
          <>
            <Button ref={stayRef} variant="secondary" onClick={() => setAsking(null)}>
              Stay
            </Button>
            <Button
              full
              data-final={asking?.unkept ? '' : undefined}
              onClick={() => {
                const run = asking?.run
                setAsking(null)
                run?.()
              }}
            >
              {asking?.confirm || 'Continue'}
            </Button>
          </>
        }
      />
    </>
  )
}

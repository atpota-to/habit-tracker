import { useState, useEffect, useRef } from 'react'
import { useAuth } from '../hooks/useAuth.js'
import PdsHostChooser from './PdsHostChooser.jsx'
import AtmosphereExplainer from './onboarding/AtmosphereExplainer.jsx'
import LandingSections from './landing/LandingSections.jsx'
import Sheet from './mt/Sheet.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import Avatar from './mt/Avatar.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'

// Three facts, one line each at 320px. Rows, because a fact is a row.
const FACTS = [
  ['Six kinds', 'habits to projects'],
  ['Offline', 'installs as an app'],
  ['Yours', 'your own account'],
]

// The ownership strip. Sentences, not row values.
const OWN_POINTS = [
  {
    title: 'Your data, your account',
    body: 'Everything saves to an account you own on the AT Protocol, not a database we control.',
  },
  {
    title: 'It travels with you',
    body: 'Switch apps or hosting providers later and your whole history comes with you.',
  },
  {
    title: 'Works offline',
    body: 'An installable app that logs instantly and syncs when you are back online.',
  },
]

// THE LOGIN PAGE — docs/multitrack.md §G "Login".
//
// Paper, the wordmark in narrow caps, one text input with an ink line under
// it, an ink Sign in button, the create-an-account path, and "How your data
// works" as rows. Then ONE column of three short sections, each a static mini
// multitrack: no bento, no tiles, no icons, no hero card.
//
// It sits OUTSIDE the shell (Layout returns it instead of Shell when nobody is
// signed in), so it renders its own `.mt-app[data-dock='none']` — there is no
// dock to reserve — and owns the Escape key for its two sheets.
export default function Login() {
  const { login, authError } = useAuth()

  const [handle, setHandle] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [modal, setModal] = useState(null) // null | 'create' | 'info'

  // Escape closes a sheet. (Inside the shell that is the shared backdrop's
  // job; out here nobody else is listening.)
  useEffect(() => {
    if (!modal) return
    const onKey = (e) => e.key === 'Escape' && setModal(null)
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [modal])

  // ---- handle typeahead (the public AppView's search, debounced) ----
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
    // An empty press moves you to the one thing sign-in needs; the button
    // itself never renders disabled at first paint.
    if (!h) {
      document.getElementById('lp-handle')?.focus()
      return
    }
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

  return (
    <div className="mt-app" data-dock="none">
      <main className="mt-page mt-landing">
        {/* ---- the wordmark, the sentence, the sign-in ---- */}
        <p className="mt-caps--l mt-ink">Tracker</p>
        <h1 className="mt-h mt-mt-2">Track habits, time and data you own.</h1>
        <p className="mt-copy mt-dim mt-mt-3">
          Habits, time, lists, structured data, games and projects. Everything saves to your account on the
          AT Protocol, the network that runs Bluesky.
        </p>

        <div ref={cardRef} className="mt-mt-3">
          {authError ? (
            <p className="mt-copy mt-neg mt-mb-3" role="alert">
              {String(authError)}
            </p>
          ) : null}

          <form onSubmit={onSubmit}>
            <div ref={fieldRef}>
              <Field k="Your handle" note="A Bluesky handle, or any AT Protocol account.">
                <TextInput
                  id="lp-handle"
                  placeholder="you.bsky.social"
                  value={handle}
                  onChange={(v) => {
                    setHandle(v)
                    setOpen(true)
                  }}
                  onFocus={() => setOpen(true)}
                  onKeyDown={(e) => e.key === 'Escape' && setOpen(false)}
                  autoCapitalize="none"
                  autoCorrect="off"
                  autoComplete="username"
                  spellCheck={false}
                  enterKeyHint="go"
                  role="combobox"
                  aria-expanded={showList}
                  aria-autocomplete="list"
                />
              </Field>

              {showList ? (
                <div className="mt-mt-2">
                  {loading && results.length === 0 ? <p className="mt-copy mt-dim">Searching…</p> : null}
                  {!loading && results.length === 0 ? (
                    <p className="mt-copy mt-dim">No matches yet. You can sign in with your full handle.</p>
                  ) : null}
                  {results.length > 0 ? (
                    <Group role="listbox" aria-label="Matching accounts">
                      {results.map((a) => (
                        <Row
                          key={a.did}
                          large
                          role="option"
                          aria-selected={false}
                          onClick={() => pick(a)}
                          ariaLabel={`Sign in as ${a.handle}`}
                          // Geometry only: the key column becomes the avatar.
                          style={{ gridTemplateColumns: '34px minmax(0, 1fr) auto' }}
                        >
                          <Avatar src={a.avatar} name={a.displayName || a.handle} size={26} />
                          <span className="mt-ellipsis">{a.displayName || a.handle}</span>
                          <span className="mt-row-t mt-ellipsis">@{a.handle}</span>
                        </Row>
                      ))}
                    </Group>
                  ) : null}
                </div>
              ) : null}
            </div>

            <div className="mt-mt-3">
              {/* Enabled at first paint — a disabled hero action reads as "the
                  app is off". doLogin focuses the field when it is empty. */}
              <Btn type="submit" size="l" block disabled={submitting}>
                {submitting ? 'Redirecting…' : 'Sign in'}
              </Btn>
            </div>
            <div className="mt-mt-2">
              <Btn variant="line" size="l" block onClick={() => setModal('create')}>
                Create an account
              </Btn>
            </div>
          </form>

          <div className="mt-mt-2">
            <Btn variant="text" onClick={() => setModal('info')}>
              How your data works
            </Btn>
          </div>
        </div>

        <Section label="In short">
          <Group>
            {FACTS.map(([k, v]) => (
              <Row key={k} k={k} v={v} />
            ))}
          </Group>
        </Section>

        {/* ---- one column, three sections, a mini multitrack each ---- */}
        <LandingSections />

        <Section label="Built on the AT Protocol">
          {OWN_POINTS.map((p) => (
            <div key={p.title} className="mt-mt-3">
              <div className="mt-hr mt-mb-2" />
              <span className="mt-num">{p.title}</span>
              <p className="mt-copy mt-dim mt-mt-1">{p.body}</p>
            </div>
          ))}
        </Section>

        <Section label="Get started">
          <p className="mt-copy mt-dim mt-mb-3">
            Free and open source, on the AT Protocol. No ads, no lock-in. Sign in with a Bluesky account or
            create a new one.
          </p>
          <Btn size="l" onClick={scrollToSignIn}>
            Start tracking
          </Btn>
        </Section>
      </main>

      <Sheet open={modal === 'create'} onClose={() => setModal(null)} title="Create an account">
        <PdsHostChooser onCreate={doLogin} />
      </Sheet>
      <Sheet open={modal === 'info'} onClose={() => setModal(null)} title="How your data works">
        <p className="mt-copy mt-dim mt-mb-3">
          You sign in with OAuth through your hosting provider, so we never see or store your password.
        </p>
        <AtmosphereExplainer />
      </Sheet>
    </div>
  )
}

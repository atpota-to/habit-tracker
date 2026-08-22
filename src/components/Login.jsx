import { useState, useEffect, useRef } from 'react'
import { ArrowRight } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import PdsHostChooser from './PdsHostChooser.jsx'
import AtmosphereExplainer from './onboarding/AtmosphereExplainer.jsx'
import LandingPanel from './landing/LandingPanel.jsx'
import LandingBento from './landing/LandingBento.jsx'
import LandingTimeline from './landing/LandingTimeline.jsx'
import Sheet from './grain/Sheet.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Banner from './grain/Banner.jsx'
import Field from './grain/Field.jsx'
import Avatar from './grain/Avatar.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'

// Short factual facts under the hero sign-in. Kept short enough to sit on one
// line at 320px (an iPhone SE): the old set ellipsised two of three lines there
// and one of three at 390px, and "repo" is developer vocabulary in the third
// sentence a stranger reads.
const FACTS = [
  'Six tracker types, habits to games',
  'Works offline, installs as an app',
  'Your data stays in your own account',
]

// Ownership strip on the AT Protocol. These are sentences, not row values — as
// `Row sub`s they were clipped at every width (448px of text in a 358px row at
// 390, 288px at 320), so they read as prose blocks instead.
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

// The logged-out landing page. Grain's landing is typographic and flat on paper:
// a wordmark, one honest sentence, the sign-in row, and a disclosure explaining
// how your data works. No hero card, no bento of glass tiles, no sky behind it —
// the sections below are the real primitives, wired to throwaway local state, so
// a visitor touches the actual mechanics before signing in.
export default function Login() {
  const { login, authError } = useAuth()

  const [handle, setHandle] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [modal, setModal] = useState(null) // null | 'create' | 'info'

  // Escape closes the disclosure. (The panel itself is a Grain Sheet, which owns
  // the body-scroll lock and focus management.)
  useEffect(() => {
    if (!modal) return
    const onKey = (e) => e.key === 'Escape' && setModal(null)
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [modal])

  // ---- Atmosphere handle typeahead (public AppView search, debounced) ----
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
    // data-dock="none": the landing page renders no dock, so .g-page must not
    // reserve the dock band at its foot.
    <div className="g-app" data-dock="none">
      <main className="g-page">
        {/* ---- the wordmark, the sentence, the sign-in row ---- */}
        <p className="g-label">Tracker</p>
        <h1 className="g-h1 g-mt-2">Track habits, time, and data you own.</h1>
        <p className="g-lede g-mt-3">
          Habits, time, lists, structured data and projects. Everything saves to your account on the AT
          Protocol, the network that runs Bluesky.
        </p>

        <div ref={cardRef} className="g-mt-5">
          {authError && (
            <div className="g-mb-4">
              <Banner tone="err">{String(authError)}</Banner>
            </div>
          )}

          <form onSubmit={onSubmit}>
            <div ref={fieldRef}>
              {/* This is the identity the whole sign-in hangs on, so it is a
                  labelled field like every other input in the app. It used to be
                  a `.g-search` box behind a magnifying glass — an icon that says
                  "search this app" — and it was the only unlabelled input in the
                  flow. */}
              <Field label="Your handle" htmlFor="lp-handle" hint="A Bluesky handle, or any AT Protocol account.">
                <input
                  id="lp-handle"
                  className="g-input"
                  placeholder="you.bsky.social"
                  value={handle}
                  onChange={(e) => {
                    setHandle(e.target.value)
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

              {/* The searching / no-match states are sentences, not rows: as
                  bare `Row`s they rendered in the bold ink of a row label and
                  read as a heading sitting on the field. */}
              {showList && (
                <div className="g-mt-2">
                  {loading && results.length === 0 && <p className="g-lede">Searching…</p>}
                  {!loading && results.length === 0 && (
                    <p className="g-lede">No matches yet. You can sign in with your full handle.</p>
                  )}
                  {results.length > 0 && (
                    <Group role="listbox" aria-label="Matching accounts">
                      {results.map((a) => (
                        <Row key={a.did} units={2} role="option" aria-selected={false} onPress={() => pick(a)}>
                          <span className="g-ident">
                            <Avatar src={a.avatar} name={a.displayName || a.handle} size={26} />
                            <span className="g-k g-k--stack g-grow g-trunc">
                              <b>{a.displayName || a.handle}</b>
                              <span className="g-sub">@{a.handle}</span>
                            </span>
                          </span>
                        </Row>
                      ))}
                    </Group>
                  )}
                </div>
              )}
            </div>

            {/* Stacked, not split 50/50: at 390px each half was 176px and
                "Create an account" wrapped to two lines inside a 56px box while
                "Sign in" sat on one, and at 320px both dropped to 141px and it
                still wrapped. Full width, one under the other, reads as a
                hierarchy and neither wraps. */}
            <div className="g-mt-4">
              {/* Enabled at first paint — a disabled hero CTA reads as "the app
                  is off". doLogin focuses the field when the handle is empty. */}
              <Btn type="submit" variant="primary" size="lg" block disabled={submitting}>
                {submitting ? 'Redirecting…' : 'Sign in'}
              </Btn>
            </div>
            <div className="g-mt-2">
              <Btn size="lg" block onClick={() => setModal('create')}>
                Create an account
              </Btn>
            </div>
          </form>

          <div className="g-mt-3">
            <Btn variant="quiet" size="sm" onClick={() => setModal('info')}>
              How your data works
            </Btn>
          </div>
        </div>

        <Section label="In short">
          <Group>
            {FACTS.map((f) => (
              <Row key={f} label={f} />
            ))}
          </Group>
        </Section>

        {/* ---- today at a glance ---- */}
        <LandingPanel />

        {/* ---- the tracker types, as the real mechanics ---- */}
        <LandingBento />

        {/* ---- a day, logged ---- */}
        <Section label="A day, logged">
          <p className="g-lede g-mb-4">One place for every kind of entry, in the order you made them.</p>
          <LandingTimeline />
        </Section>

        {/* ---- ownership ---- */}
        <Section label="Built on the AT Protocol">
          <h2 className="g-h2 g-mb-3">Your data belongs to you.</h2>
          {OWN_POINTS.map((p) => (
            <div key={p.title} className="g-mt-4">
              <div className="g-hr g-mb-3" />
              <span className="g-h3">{p.title}</span>
              <p className="g-lede g-mt-1">{p.body}</p>
            </div>
          ))}
        </Section>

        {/* ---- closing CTA ---- */}
        <Section label="Get started">
          <h2 className="g-h2">Start tracking.</h2>
          {/* One lede, then the action — the page ends on the button, not on a
              footnote that wandered underneath it. */}
          <p className="g-lede g-mt-2">
            Free and open source, on the AT Protocol. No ads, no lock-in. Sign in with a Bluesky account or
            create a new one.
          </p>
          <div className="g-mt-4">
            <Btn variant="primary" size="lg" onClick={scrollToSignIn}>
              Get started <ArrowRight size={17} />
            </Btn>
          </div>
        </Section>
      </main>

      {/* The landing page sits outside Layout's Shell, so it owns its own scrim. */}
      {modal && <div className="g-sheet-scrim" onClick={() => setModal(null)} aria-hidden="true" />}
      <Sheet
        open={modal === 'create'}
        onClose={() => setModal(null)}
        title="Create an account"
      >
        <PdsHostChooser onCreate={doLogin} onBack={() => setModal(null)} />
      </Sheet>
      <Sheet open={modal === 'info'} onClose={() => setModal(null)} title="How your data works">
        <p className="g-lede">
          You sign in with OAuth through your hosting provider, so we never see or store your password.
        </p>
        <AtmosphereExplainer />
      </Sheet>
    </div>
  )
}

import { useCallback, useEffect, useMemo, useState } from 'react'
import { useAuth } from '../hooks/useAuth.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { cx } from './mt/cx.js'
import TopBar from './mt/TopBar.jsx'
import Dock from './mt/Dock.jsx'
import Sheet from './mt/Sheet.jsx'
import Btn from './mt/Btn.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Inspector, { InspectorSection } from './mt/Inspector.jsx'
import PdsHostChooser from './PdsHostChooser.jsx'
import LandingBoard from './landing/LandingBoard.jsx'
import LandingLog from './landing/LandingLog.jsx'
import LandingSections from './landing/LandingSections.jsx'
import SectionWords from './landing/SectionWords.jsx'
import SignInForm from './landing/SignInForm.jsx'
import { buildLandingSample } from '../utils/landingSample.js'
import { dayName, keptSummary, labelForWindow, windowFor } from '../utils/timeline.js'
import { windowRange } from '../utils/homeView.js'

// ─────────────────────────────────────────────────────────────────────────────
// THE LANDING — the logged-out page (docs/multitrack.md §G "Landing";
// Landing.dc.html, Landing-Log.dc.html, Desktop-Landing.dc.html).
//
// The app is the page. A sample week fills the first screen: the same
// `Timeline` the home screen draws, over records in the store's own shapes
// (`utils/landingSample.js`), with the playhead at the real now and a clock
// running on Reading. Under it the same week reads down as the Log, then the
// honest data rows and the six kinds, then the way in.
//
// It sits OUTSIDE the shell (Layout returns it instead of Shell when nobody is
// signed in), so it renders the chrome itself with the shell's own pieces: a
// TopBar, and on a phone a Dock whose action row is the transport — `Sign in`
// where Stop sits, `Create an account` where + Mark sits — with the four
// section words in the word row; on desktop the inspector column holds the
// sign-in and the desk foot carries the words. Signing in on a phone opens a
// sheet with the handle field; on desktop the field is already there.
// ─────────────────────────────────────────────────────────────────────────────

const SECTIONS = [
  { id: 'board', label: 'Board' },
  { id: 'log', label: 'Log' },
  { id: 'data', label: 'Your data' },
  { id: 'kinds', label: 'Kinds' },
]

// Three facts, one line each. Rows, because a fact is a row.
const FACTS = [
  ['Six kinds', 'habits to projects'],
  ['Offline', 'installs as an app'],
  ['Yours', 'your own account'],
]

const hhmm = (d) => `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`

const reducedMotion = () =>
  typeof window !== 'undefined' && !!window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches

export default function Login() {
  const { login, authError } = useAuth()
  const isMobile = useIsMobile()

  const [modal, setModal] = useState(null) // null | 'signin' | 'create'
  const [active, setActive] = useState('board')
  // The dock reports its own height (the sum of the rows it shows); the page
  // reserves it, as the shell does.
  const [dockH, setDockH] = useState('calc(var(--act-h) + var(--zoom-h))')

  // The sample is built once, for the moment the page opened; the playhead
  // and the running clock tick once a second, as the home board's do while a
  // clock runs (§E.3).
  const sample = useMemo(() => buildLandingSample(new Date()), [])
  const [tick, setTick] = useState(() => Date.now())
  useEffect(() => {
    const id = setInterval(() => setTick(Date.now()), 1000)
    return () => clearInterval(id)
  }, [])
  const now = useMemo(() => new Date(tick), [tick])

  // Escape closes a sheet. (Inside the shell that is the shared backdrop's
  // job; out here nobody else is listening.)
  useEffect(() => {
    if (!modal) return undefined
    const onKey = (e) => e.key === 'Escape' && setModal(null)
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [modal])

  // Which section the page is at — the last one whose top has scrolled past
  // the upper part of the viewport — so the word row follows the reader.
  useEffect(() => {
    let raf = 0
    const measure = () => {
      raf = 0
      const line = window.innerHeight * 0.4
      let cur = SECTIONS[0].id
      for (const s of SECTIONS) {
        const el = document.getElementById(s.id)
        if (el && el.getBoundingClientRect().top <= line) cur = s.id
      }
      setActive((a) => (a === cur ? a : cur))
    }
    const onScroll = () => {
      if (!raf) raf = requestAnimationFrame(measure)
    }
    window.addEventListener('scroll', onScroll, { passive: true })
    window.addEventListener('resize', onScroll)
    measure()
    return () => {
      window.removeEventListener('scroll', onScroll)
      window.removeEventListener('resize', onScroll)
      if (raf) cancelAnimationFrame(raf)
    }
  }, [])

  const go = useCallback((id) => {
    const behavior = reducedMotion() ? 'auto' : 'smooth'
    if (id === 'board') {
      window.scrollTo({ top: 0, behavior })
      return
    }
    document.getElementById(id)?.scrollIntoView({ behavior, block: 'start' })
  }, [])

  const openSignIn = useCallback(() => setModal('signin'), [])
  const openCreate = useCallback(() => setModal('create'), [])
  const close = useCallback(() => setModal(null), [])
  // From the sheet: let it close (and release the page) before the page moves.
  const goInfoFromSheet = useCallback(() => {
    setModal(null)
    setTimeout(() => go('data'), 80)
  }, [go])
  // On desktop the field is already on screen: the page-end "Sign in" is a
  // shortcut to it, not a second form.
  const signInHere = useCallback(() => {
    if (isMobile) setModal('signin')
    else document.getElementById('lp-signin-handle')?.focus()
  }, [isMobile])

  /* ---- the words in the chrome ---- */

  const win = useMemo(() => windowFor('week', now, now), [now])
  const title = labelForWindow('week', win)
  const range = windowRange('week', win)
  const summary = keptSummary(sample.trackers, sample.entriesByTracker, now, now)
  const statusLine = `Now ${hhmm(now)} · ${dayName(now)}${summary ? ` · ${summary}` : ''}`

  return (
    <>
      <div className="mt-app" style={{ '--dock-h': isMobile ? dockH : '0px', '--clock-h': '0px' }}>
        <TopBar
          desktop={!isMobile}
          title={isMobile ? 'Tracker' : undefined}
          left={
            isMobile ? undefined : (
              <>
                <span className="mt-caps--xl mt-ink mt-nowrap">Tracker</span>
                <span className="mt-caps mt-dim mt-nowrap">
                  {title} · {range} · sample
                </span>
              </>
            )
          }
          right={
            isMobile ? (
              <span className="mt-caps mt-dim mt-ellipsis">{title} · sample</span>
            ) : (
              <span className="mt-caps mt-dim mt-nowrap">{statusLine}</span>
            )
          }
        />

        <main className={cx('mt-page', 'mt-page--flush', 'mt-landing', !isMobile && 'mt-page--insp')}>
          <div className="mt-landing-main">
            {isMobile ? (
              <div className="mt-landing-intro">
                <h1 className="mt-h">Your week, across the screen.</h1>
                <p className="mt-meta mt-dim mt-mt-1">Every tracker is a track and now is the line.</p>
              </div>
            ) : null}
            {isMobile && authError ? (
              <p className="mt-landing-alert mt-copy mt-neg" role="alert">
                {String(authError)}
              </p>
            ) : null}

            <div id="board" className="mt-landing-board">
              <LandingBoard sample={sample} now={now} desktop={!isMobile} />
            </div>
            <div className="mt-landing-kept">
              <span className="mt-caps--s">{summary || 'A sample week'}</span>
              <Btn variant="text" onClick={() => go('log')}>
                Read it as a Log ›
              </Btn>
            </div>

            <section id="log" className="mt-landing-sec">
              <div className="mt-landing-pad">
                <Section label="Log">
                  <h2 className="mt-h mt-mt-2">The same week, read down.</h2>
                  <p className="mt-copy mt-dim mt-mt-2 mt-mb-3 mt-landing-lede">
                    Every entry is a line with its time and the track’s running total, today at the bottom.
                    These are the last two days.
                  </p>
                </Section>
              </div>
              <LandingLog sample={sample} now={now} />
            </section>

            <LandingSections onSignIn={signInHere} onCreate={openCreate} />
          </div>

          {isMobile ? null : (
            <Inspector head={<span className="mt-caps--s">Sign in</span>}>
              <InspectorSection>
                <h2 className="mt-h">Your week, across the screen.</h2>
                <p className="mt-copy mt-dim mt-mt-2">
                  This is a sample week. Every tracker is a track, now is the line, and the clip touching it is
                  running. Sign in and the board is yours.
                </p>
              </InspectorSection>
              <InspectorSection>
                <SignInForm id="lp-signin" onCreate={openCreate} onInfo={() => go('data')} error={authError} />
              </InspectorSection>
              <InspectorSection label="In short">
                <Group bare>
                  {FACTS.map(([k, v]) => (
                    <Row key={k} k={k} v={v} />
                  ))}
                </Group>
              </InspectorSection>
            </Inspector>
          )}
        </main>

        {isMobile ? (
          <Dock
            act={
              <>
                <Btn size="l" onClick={openSignIn}>
                  Sign in
                </Btn>
                <span className="mt-landing-armed">
                  <span className="mt-dim">Sample week</span>
                  <span>See your own</span>
                </span>
                <Btn variant="line" size="l" onClick={openCreate}>
                  Create an account
                </Btn>
              </>
            }
            zoom={<SectionWords items={SECTIONS} active={active} onGo={go} />}
            onHeight={setDockH}
          />
        ) : (
          <div className="mt-desk-foot">
            <span className="mt-s mt-dim mt-ellipsis">Free and open source, on the AT Protocol. No ads, no lock-in.</span>
            <SectionWords items={SECTIONS} active={active} onGo={go} desk />
          </div>
        )}
      </div>

      {/* The phone's sign-in: the field in a sheet, the primary in its foot
          with the quiet "How your data works" as the text secondary beside it
          (§C.3). The auth error, if any, is already printed under the intro. */}
      <Sheet
        open={modal === 'signin'}
        onClose={close}
        title="Sign in"
        foot={
          <>
            <Btn variant="text" onClick={goInfoFromSheet}>
              How your data works
            </Btn>
            <Btn type="submit" form="lp-sheet" size="l">
              Sign in
            </Btn>
          </>
        }
      >
        <SignInForm id="lp-sheet" submit={false} info={false} autoFocus onCreate={openCreate} onInfo={goInfoFromSheet} />
      </Sheet>
      <Sheet open={modal === 'create'} onClose={close} title="Create an account">
        <PdsHostChooser onCreate={(host) => login(host)} />
      </Sheet>
    </>
  )
}

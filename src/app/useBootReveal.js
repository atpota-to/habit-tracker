// useBootReveal: the gate's phase as AppRoot draws it, so the boot screen the
// launch update gate held dissolves into the app rather than being swapped
// for it (spec §3.5 "Motion").
//
// When the gate held the boot screen for an update (utils/updateGate.js
// #wantsUpdateReveal: here, or before the reload that loaded this build) and
// the phase moves past booting, the boot screen stays a moment longer, in two
// beats:
//   1. "Updating the app" fades and the line it took closes, in the page
//      (html[data-reveal], SyncStatus.module.css), so the skeleton moves up
//      to where the app's page will be; meanwhile the next screen's code
//      comes (`prepare(phase)`, REVEAL_WAIT_MS at most), the skeleton still
//      sweeping;
//   2. app/viewTransitions.js#revealTransition crossfades the skeleton into
//      the app as it settles; the tab bar and the sidebar hold still.
// The state change inside the transition is sealUpdateGate, which ends the
// reveal and the words in the same commit, so the app never shows them.
// Without the API or under reduced motion the app is drawn at once, as
// before.
//
// The splash (app/splash.js: the plain boot page's animated mark) gives way
// the same way, update or not: when it is on the page and past its fade in
// as the gate first moves past booting, the boot screen stays while the next
// screen's code comes, the mark still moving, and then dissolves into it
// (beat 2; it has no line to close, its words go with it). A splash that
// hasn't shown yet (a launch that was quick) is left undrawn and the app
// draws at once.
import { useEffect, useRef, useSyncExternalStore } from 'react'
import { flushSync } from 'react-dom'
import { isUpdateSealed, sealUpdateGate, subscribeUpdateGate, wantsUpdateReveal } from '../utils/updateGate.js'
import { drawnPhase } from './gate.js'
import { splashShowing } from './splash.js'
import { canTransition, revealTransition } from './viewTransitions.js'

// How long the boot screen waits on the next screen's code before it goes
// anyway (that screen then draws its loading frame first, as it would have).
const REVEAL_WAIT_MS = 2000
// How long the words may take to go (their own animation is --dur-step).
const WORDS_MS = 1500

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

// Beat 1: the words drawn now (laid out: the phone's line is hidden on
// desktop) fade and their line closes; resolves when they have.
function letWordsGo() {
  const words = [...document.querySelectorAll('[data-updating]')].filter((el) => el.getClientRects().length > 0)
  document.documentElement.setAttribute('data-reveal', '')
  if (!words.length) return Promise.resolve()
  const gone = words.map((el) => new Promise((resolve) => el.addEventListener('animationend', resolve, { once: true })))
  return Promise.race([Promise.all(gone), sleep(WORDS_MS)])
}

/** `phase` is the gate's; `prepare(phase)` resolves once what it draws first is here. */
export function useBootReveal(phase, prepare) {
  const update = useSyncExternalStore(subscribeUpdateGate, wantsUpdateReveal, wantsUpdateReveal)
  const sealed = useSyncExternalStore(subscribeUpdateGate, isUpdateSealed, isUpdateSealed)
  // Asked once, as the gate first moves past booting: is the splash up?
  const splash = useRef(null)
  if (splash.current === null && phase !== 'booting') splash.current = splashShowing()
  const wanted = update || (splash.current === true && !sealed)
  const drawn = drawnPhase(phase, wanted && canTransition())
  const latest = useRef({ phase, prepare })
  latest.current = { phase, prepare }
  const started = useRef(false)
  const holding = drawn !== phase
  useEffect(() => {
    if (!holding || started.current) return
    started.current = true
    const next = latest.current
    const code = Promise.race([Promise.resolve().then(() => next.prepare?.(next.phase)), sleep(REVEAL_WAIT_MS)]).catch(() => {})
    Promise.all([code, letWordsGo()])
      .then(() => revealTransition(() => flushSync(() => sealUpdateGate())))
      .finally(() => document.documentElement.removeAttribute('data-reveal'))
  }, [holding])
  return drawn
}

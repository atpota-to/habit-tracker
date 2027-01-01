// View transitions (spec §3.5 "Motion"): every route change that moves to
// another screen is drawn with the View Transitions API, where the browser
// has it (Safari 18, Chrome 111, Firefox 144); elsewhere the page changes at
// once, as before. Nothing moves under prefers-reduced-motion.
//
// The router runs the transition itself (React Router's `viewTransition`
// option, which waits for the new screen to render). withPageTransitions
// wraps router.navigate so each navigation asks for one when
// app/pageTransition.js#transitionFor names a kind, and writes the kind on
// <html data-vt> before the old page is captured. Back and Forward (a
// popstate, heard before the router hears it) write theirs too; the router
// replays a transition on Back only for a pair it ran one for going forward.
// src/ui/base.css draws each kind; the chrome that stays put while the page
// moves (the tab bar, the sidebar, the running clock, the toasts) names
// itself under html[data-vt] in its own CSS. effects/PageTransitions.jsx
// takes the attribute off when the router's transition ends.
//
// A screen whose code hasn't loaded yet would be captured as its loading
// frame, so a navigation to one changes at once, as before; the screens that
// may be opened next load in the background after boot
// (screens.jsx#preloadScreens).
//
// stepTransition does the same for a flow whose steps live in state (first
// run, Start something together): the step ([data-step]) slides, the rest
// of the screen crossfades.
//
// revealTransition draws the boot screen dissolving into the app after the
// launch update gate held it (app/useBootReveal.js): kind 'reveal'.
import { flushSync } from 'react-dom'
import { matchRoutes } from 'react-router-dom'
import { parseRecordRoute } from '../utils/permalinks.js'
import { transitionFor } from './pageTransition.js'
import { signedOutScreen } from './gate.js'
import { placeOf, recordTarget } from './nav.js'
import { S, screenReady } from './screens.jsx'

let me = null
let lastKind = null
let running = false
let generation = 0
let started = 0
let fallback = null
let appRouter = null

// How long a reveal's new frame may wait on a screen past its loading frame
// (the page is still while it waits).
const REVEAL_SETTLE_MS = 400

const supported = () => typeof document !== 'undefined' && typeof document.startViewTransition === 'function'
const reduced = () => typeof window !== 'undefined' && !!window.matchMedia?.('(prefers-reduced-motion: reduce)').matches

/** Can a transition be drawn here: the API, and motion not reduced? */
export function canTransition() {
  return supported() && !reduced()
}

/** Your DID and handle, so your own profile and trackers count as You and Trackers. */
export function setTransitionIdentity(next) {
  me = next?.did ? { did: next.did, handle: next.handle } : null
}

function mark(kind) {
  generation += 1
  lastKind = kind
  document.documentElement.setAttribute('data-vt', kind)
  // A navigation that never ran (a leave guard held it) leaves no kind behind.
  clearTimeout(fallback)
  fallback = setTimeout(() => {
    if (!running) document.documentElement.removeAttribute('data-vt')
  }, 1000)
}

function unmark(gen) {
  if (gen === generation) document.documentElement.removeAttribute('data-vt')
}

/** The router's transition started (true) or ended (false): PageTransitions reports it. */
export function routerTransitioning(on) {
  if (on) {
    running = true
    started = generation
    // A navigation a leave guard held, then let go, starts after its kind
    // came off: put it back before the old page is captured.
    if (!document.documentElement.hasAttribute('data-vt') && lastKind) document.documentElement.setAttribute('data-vt', lastKind)
  } else if (running) {
    running = false
    unmark(started)
  }
}

// The path a navigate() call goes to, or null when it can't tell (a relative
// path); a change to the query alone stays on this path.
function pathOf(to, here) {
  const raw = typeof to === 'string' ? to : to && typeof to === 'object' ? (to.pathname ?? here) : null
  if (typeof raw !== 'string') return null
  if (raw === '' || raw.startsWith('?') || raw.startsWith('#')) return here
  return raw.startsWith('/') ? raw.split(/[?#]/)[0] : null
}

// The lazy screen a path draws (one of screens.jsx#S), or null when the route
// isn't one (a redirect).
function screenAt(routes, path) {
  const leaf = matchRoutes(routes, path)?.at(-1)?.route
  if (leaf?.element?.props?.screen) return leaf.element.props.screen
  const rr = parseRecordRoute(path)
  return rr && rr.kind !== 'profile' ? S[recordTarget(path).screen] || null : null
}

// Would the screen at `path` draw at once? (Not: the loading frame.) With
// nobody signed in the gate draws its own at most addresses, the landing at /.
function drawsAtOnce(routes, path) {
  const gates = !me && signedOutScreen(path)
  const screen = gates ? S[gates] : screenAt(routes, path)
  return !screen || screenReady(screen)
}

/** The lazy screen the route table draws at `path` (one of screens.jsx#S), or null. */
export function screenAtPath(path) {
  return appRouter && typeof path === 'string' ? screenAt(appRouter.routes, path) : null
}

/**
 * Make the router and give it page transitions: `create` makes the router
 * (createBrowserRouter). Back and Forward are heard first, so the kind is on
 * <html> before the router captures the page it leaves.
 */
export function withPageTransitions(create) {
  let router = null
  if (supported() && typeof window !== 'undefined') {
    window.addEventListener(
      'popstate',
      (e) => {
        if (!router) return
        // A swipe back the browser already animated (Safari) isn't drawn twice.
        const to = window.location.pathname
        const skip = reduced() || e.hasUAVisualTransition || !drawsAtOnce(router.routes, to)
        mark((!skip && transitionFor(router.state.location.pathname, to, { action: 'POP', me, place: placeOf(router.state.location, me) })) || 'none')
      },
      true,
    )
  }
  router = create()
  appRouter = router
  if (!supported()) return router
  const navigate = router.navigate
  router.navigate = (to, opts) => {
    if (typeof to === 'number' || opts?.viewTransition === false || reduced()) return navigate(to, opts)
    const here = router.state.location.pathname
    const path = pathOf(to, here)
    const kind = transitionFor(here, path, { action: opts?.replace ? 'REPLACE' : 'PUSH', me, place: placeOf(router.state.location, me) })
    if (!kind || !drawsAtOnce(router.routes, path)) return navigate(to, opts)
    mark(kind)
    return navigate(to, { ...opts, viewTransition: true })
  }
  return router
}

/**
 * Move a flow to its next step ('forward') or back a step ('back'): `update`
 * sets the step, inside a view transition where there is one.
 */
export function stepTransition(direction, update) {
  if (!supported() || reduced() || running) {
    update()
    return
  }
  mark(direction === 'back' ? 'step-back' : 'step-forward')
  const gen = generation
  running = true
  const done = () => {
    running = false
    unmark(gen)
  }
  try {
    document.startViewTransition(() => flushSync(update)).finished.then(done, done)
  } catch {
    done()
    update()
  }
}

// Resolves once no loading frame is drawn (a lazy screen whose code came, a
// Suspense boundary that resolved), or after `ms`. Polled: the page doesn't
// render while a transition's update runs, so there are no frames to wait on.
function untilDrawn(ms) {
  const end = Date.now() + ms
  return new Promise((resolve) => {
    const check = () => {
      if (Date.now() >= end || !document.querySelector('main[data-screen="loading"], main[data-screen="booting"]')) resolve()
      else setTimeout(check, 16)
    }
    check()
  })
}

/**
 * The boot screen dissolving into the app: `update` draws the app at once
 * (flushSync); the new frame is taken once its screen is past any loading
 * frame (REVEAL_SETTLE_MS at most). Without the API, under reduced motion or
 * while another transition runs, it draws the app at once. Resolves when it
 * is over.
 */
export function revealTransition(update) {
  if (!canTransition() || running) {
    update()
    return Promise.resolve()
  }
  mark('reveal')
  const gen = generation
  running = true
  const done = () => {
    running = false
    unmark(gen)
  }
  try {
    return document
      .startViewTransition(async () => {
        update()
        await untilDrawn(REVEAL_SETTLE_MS)
      })
      .finished.then(done, done)
  } catch {
    done()
    update()
    return Promise.resolve()
  }
}

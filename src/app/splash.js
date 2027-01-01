// The splash's switch (spec §10.5 "Loading"): the animated mark, the name
// and a line of words, centred, while the app loads or updates for someone
// it has no page shape to draw for (a visitor, a sign-in not known yet, the
// plain pages while their code comes: BootScreen's 'neutral').
//
// There is one splash node, outside React's root, so its motion runs on
// through everything that happens under it. index.html carries it
// (ui/splash.js, written in by vite.config.js) and its pre-paint script
// (SPLASH_PREPAINT_SCRIPT, below) may show it before any of the app's code
// is here; after that it is shown while something holds it:
//
//   holdSplash()       show it; returns the release. The boot screen holds
//                      it while its plain page is drawn. A release and a
//                      hold in the same commit (the boot screen giving way
//                      to a screen's loading fallback) leave it as it is,
//                      mid-motion: the node is hidden only once the task
//                      that released it ends with nobody holding.
//   setSplashWords(w)  the line under the name ("Updating the app"), or '';
//                      from its first call the line is the app's, and what
//                      a carried splash said by itself goes (the same
//                      words, where the update gate still says so)
//   endPrepaint()      the app has drawn its first frame: the pre-paint
//                      script's hold ends (AppRoot, after whatever it drew
//                      took its own hold; the root's error page too)
//   splashShowing()    is it on the page and past its fade in? Then what
//                      comes next dissolves out of it (app/useBootReveal.js)
//                      rather than replacing it between two frames.
//
// html[data-splash] is the switch ui/splash.css reads: 'on', or 'carried'
// where this page took over from one that was already showing it (below).
//
// The pre-paint script decides with what the device already holds, before
// the app's code is here to ask:
//   a session hint (hooks/useAuth.js SESSION_HINT)   somebody was signed in
//       here, so the page-shaped loading screen comes next: no splash
//   `signin=` in the address   the way back from a sign-in: somebody is
//       about to be signed in, and the app's frame comes next: no splash
//   the update gate's reload mark, its words up (utils/updateGate.js
//   REVEAL_KEY)   this page is the new build an update reloaded into, and
//       the old one had been saying "Updating the app" on the splash: it is
//       'carried', drawn settled from its first frame, so the reload doesn't
//       show. The mark is only read here; the gate takes it.
// Both keys are copies, which scripts/check-shell.mjs holds to their owners.
// No React here, so the check script and vite.config.js can import it
// (`splashMarkup()` is the node as index.html carries it).
import { APP_NAME } from '../constants/app.js'
import { SPLASH_ID, SPLASH_WORDS_ID, splashHtml } from '../ui/splash.js'
import { UPDATING_WORDS } from './syncWords.js'

export const SPLASH_ATTR = 'data-splash'
export const SPLASH_HINT_KEY = 'tracker-had-session'
export const SPLASH_MARK_KEY = 'tracker-update-reveal'
// As long as the gate's own mark counts (UPDATE_GATE_TIMINGS.LOOP_MS).
export const SPLASH_CARRY_MS = 60000

/** index.html's inline script, verbatim (scripts/check-shell.mjs fails if they drift). */
export const SPLASH_PREPAINT_SCRIPT = `(function(){var v='on';try{if(localStorage.getItem(${JSON.stringify(SPLASH_HINT_KEY)})==='1'||/[?&]signin=/.test(location.search))return;var m=JSON.parse(sessionStorage.getItem(${JSON.stringify(SPLASH_MARK_KEY)})||'null'),a=m?Date.now()-m.at:-1;if(m&&m.words===true&&a>=0&&a<${SPLASH_CARRY_MS})v='carried'}catch(e){}document.documentElement.setAttribute(${JSON.stringify(SPLASH_ATTR)},v)})();`

/** The splash node's markup: index.html's (vite.config.js), and the one made here. */
export const splashMarkup = () => splashHtml({ name: APP_NAME, carried: UPDATING_WORDS })

// How far its fade in has to be before what follows dissolves out of it.
const SHOWING_OPACITY = 0.5

const root = () => (typeof document !== 'undefined' ? document.documentElement : null)

let holders = 0
// The pre-paint script's hold: on until the app's first frame.
let prepaint = !!root()?.hasAttribute(SPLASH_ATTR)
let leaving = false

// The node, made here where the page came without one (a shell that isn't
// index.html's, a test).
function node() {
  let el = document.getElementById(SPLASH_ID)
  if (!el && document.body) {
    document.body.insertAdjacentHTML('beforeend', splashMarkup())
    el = document.getElementById(SPLASH_ID)
  }
  return el
}

function sync() {
  const r = root()
  if (!r) return
  if (holders > 0 || prepaint) {
    leaving = false
    if (!r.hasAttribute(SPLASH_ATTR) && node()) r.setAttribute(SPLASH_ATTR, 'on')
    return
  }
  if (leaving || !r.hasAttribute(SPLASH_ATTR)) return
  // Not yet: a hold in this same commit keeps it running.
  leaving = true
  queueMicrotask(() => {
    if (!leaving) return
    leaving = false
    r.removeAttribute(SPLASH_ATTR)
    const words = document.getElementById(SPLASH_WORDS_ID)
    if (words) words.textContent = ''
  })
}

/** Show the splash until the function this returns is called. */
export function holdSplash() {
  holders += 1
  sync()
  let held = true
  return () => {
    if (!held) return
    held = false
    holders -= 1
    sync()
  }
}

/** The app's first frame is drawn: the pre-paint hold ends. Idempotent. */
export function endPrepaint() {
  if (!prepaint) return
  prepaint = false
  sync()
}

/** The line under the name: `words`, or '' for none. */
export function setSplashWords(words) {
  if (!root()) return
  const el = document.getElementById(SPLASH_WORDS_ID) || node()?.querySelector(`#${SPLASH_WORDS_ID}`)
  if (!el) return
  el.removeAttribute('data-carried')
  const next = String(words || '')
  if (el.textContent !== next) el.textContent = next
}

/** On the page and past its fade in (never under a hold that has just ended)? */
export function splashShowing() {
  const r = root()
  if (!r || leaving || !r.hasAttribute(SPLASH_ATTR)) return false
  const inner = document.getElementById(SPLASH_ID)?.firstElementChild
  if (!inner || typeof getComputedStyle !== 'function') return false
  return Number(getComputedStyle(inner).opacity) >= SHOWING_OPACITY
}

/** For the check script: back to a fresh module (`prepainted`: the script had shown it). */
export function __resetSplash(prepainted = false) {
  holders = 0
  leaving = false
  prepaint = !!prepainted
}

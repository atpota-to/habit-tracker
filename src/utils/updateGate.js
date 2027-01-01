// The launch update gate (anisota's splash update gate, for the boot screen).
//
// On a cold open the service worker answers with the build this device last
// saw. When a newer one is deployed the browser installs it in the background
// and versionService reloads once it takes control: by then the old build has
// been drawn and is in use, so the reload lands under the user, or on a slow
// connection only after minutes on the old build. This checks at launch
// instead. While it asks, and while a new build it found installs, AppRoot
// keeps the boot screen up (html[data-app="booting"]); when the new worker
// takes control it reloads behind it, so the first build drawn is the new one.
//
//   idle → checking → clear
//                   → holding → reloading | clear
//
// The check goes out before the app's code is here: index.html's head carries
// UPDATE_CHECK_SCRIPT, which asks where this gate would and leaves what it
// heard on the page (`early`), and the gate goes on from there. A launch that
// draws from this device has little else to wait for (hooks/useAuth.js). A new
// build can then be in charge of the page before the code that would hold for
// it has run: the page reloads at once.
//
// It fails open, leaving the update to versionService as before (deferred
// while busy): no service worker, an uncontrolled page (a first visit or a
// hard reload is already the newest build), offline, the OAuth trip's way back
// (a reload there would spend the sign-in's nonce), a reload this gate made
// under a minute ago, an error, or a budget run out. When a budget runs out
// the download is still going and the old build is about to be used, so that
// update waits for a page change or the app being put away or reopened
// (versionService#deferNextUpdate) rather than reloading the screen in use.
//
// A hold that lasts says so: after ANNOUNCE_MS the sync words read "Updating
// the app" (isUpdateAnnounced, app/syncWords.js), and a quick one says
// nothing, as the sync words wait before they move a page.
//
// The hand-off to the app. A reload this gate makes leaves a mark for the
// build it loads (REVEAL_KEY: when, and whether the words were up), read at
// start: that build's boot screen says "Updating the app" from its first
// frame when the old one said it (isUpdateAnnounced, until the app is drawn
// or CARRY_MS), so the reload itself doesn't show, and wantsUpdateReveal()
// asks AppRoot to dissolve the boot screen into the app rather than swap it
// (app/useBootReveal.js). A hold that gives up wants the same for the old
// build it draws. The first build to carry this reads a mark from one that
// didn't write it: no words, no reveal, as before.
//
// Sealed once the app is drawn (AppRoot, the first phase past booting): a
// worker that turns up after that never brings the boot screen back over the
// page. Until then a late one (the browser's own check on navigation can
// outlast ours) still engages the hold.
import { readCallbackQuery } from '../../oauth-client-backend.js'
import { deferNextUpdate, reloadForUpdate } from './versionService.js'

export const UPDATE_GATE_TIMINGS = {
  // The forced check (fetching sw.js), from when it was asked.
  CHECK_MS: 4000,
  // update() can resolve a beat before `updatefound` fires: this long from
  // when it did. A new worker is the registration's `installing` before then
  // (the Install algorithm's order, and Chromium's, 1 to 15 ms before the
  // event), so this only has to outlast two tasks run in the other order; one
  // later still is held for until the app is drawn (watchLate). Every launch
  // with no update waits it out.
  FOUND_GRACE_MS: 100,
  // The new worker precaching the build. It fetches the changed files six at
  // a time (public/sw-install.js), so this is their size more than their
  // number, and the entry, the largest, is nearly always one of them; the
  // rest are the screens the deploy touched (vite.config.js keeps a change
  // from renaming the others).
  // Past it the old build is drawn and the update applies later.
  INSTALL_MS: 10000,
  // Activating and claiming the page, once installed.
  FINISH_MS: 5000,
  // No gate within this long of a reload it made (a loop guard).
  LOOP_MS: 60000,
  // A hold this long gets its words.
  ANNOUNCE_MS: 1500,
  // The words carried over a reload last until the app is drawn, this long
  // at most (a boot that runs on is loading, not updating).
  CARRY_MS: 4000,
}

const RELOAD_KEY = 'tracker-update-reload'
// The reload's mark for the build it loads: { at, words }.
const REVEAL_KEY = 'tracker-update-reveal'

/** Where UPDATE_CHECK_SCRIPT leaves what it heard, on `window`. */
export const UPDATE_CHECK_KEY = '__updateCheck'

/**
 * index.html's inline script, verbatim (scripts/check-shell.mjs fails if they
 * drift): the forced check, asked as the page's head is read. It stands down
 * where startUpdateGate does, so nothing is asked with no one to hold for it.
 * It leaves, in the clock of performance.now():
 *   at      when it asked
 *   done    when update() was over, found or failed; 0 until then
 *   asked   a promise of that
 *   worker  the new worker, once `updatefound` has named it
 *   taken   a new worker has taken control of the page
 */
export const UPDATE_CHECK_SCRIPT = `(function(){try{var w=navigator.serviceWorker;if(!w||!w.controller||navigator.onLine===false||/[?&](session|did|signin|error)(=|&|$)/.test(location.search))return;var t=Number(sessionStorage.getItem(${JSON.stringify(RELOAD_KEY)}));if(t>0&&Date.now()-t<${UPDATE_GATE_TIMINGS.LOOP_MS})return;var c={at:performance.now(),done:0,worker:null,taken:false},d=function(){c.done=performance.now()};w.addEventListener('controllerchange',function(){c.taken=true});c.asked=w.getRegistration().then(function(r){if(!r)return;c.worker=r.installing||r.waiting;r.addEventListener('updatefound',function(){c.worker=r.installing||c.worker});return r.update()}).then(d,d);window[${JSON.stringify(UPDATE_CHECK_KEY)}]=c}catch(e){}})();`

let state = 'idle'
let sealed = false
let lateDetach = null
let stopHold = null
let announced = false
let announceTimer = null
// This document's boot screen was held for an update; this document is the
// reload of one that was; the words that reload carried, and their clock.
let heldHere = false
let arrived = false
let carried = false
let carryTimer = null
let env = null
const listeners = new Set()

function setState(next) {
  if (state === next) return
  state = next
  // Cleared, the old build is drawn: it isn't updating any more.
  if (next === 'clear') announced = false
  emit()
}

function emit() {
  listeners.forEach((cb) => {
    try {
      cb()
    } catch {
      /* a bad subscriber must not stall the gate */
    }
  })
}

/** Whether the boot screen should stay up: the check is running or an update is installing. */
export function isUpdateHeld() {
  return state === 'checking' || state === 'holding' || state === 'reloading'
}

export function updateGateState() {
  return state
}

/**
 * A new build has been installing for ANNOUNCE_MS, or this is the build it
 * reloaded into while the words were up and the app isn't drawn yet: the
 * boot screen says it is updating.
 */
export function isUpdateAnnounced() {
  return announced || carried
}

/**
 * The boot screen was held for an update (here, or before the reload that
 * loaded this build) and the app isn't drawn yet: it should dissolve into
 * the app (app/useBootReveal.js).
 */
export function wantsUpdateReveal() {
  return !sealed && (heldHere || arrived)
}

/** The app has been drawn (sealUpdateGate): nothing dissolves into it any more. */
export function isUpdateSealed() {
  return sealed
}

/** For useSyncExternalStore. Returns the unsubscribe. */
export function subscribeUpdateGate(cb) {
  listeners.add(cb)
  return () => listeners.delete(cb)
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

function readMark() {
  try {
    const t = Number(env.storage?.getItem(RELOAD_KEY))
    return Number.isFinite(t) && t > 0 && env.now() - t < UPDATE_GATE_TIMINGS.LOOP_MS
  } catch {
    return false
  }
}

function writeMark(on) {
  try {
    if (on) env.storage?.setItem(RELOAD_KEY, String(env.now()))
    else env.storage?.removeItem(RELOAD_KEY)
  } catch {
    /* sessionStorage can throw in a private window */
  }
}

// The reload's mark for the build it loads (again when the words come while
// it waits on the worker).
function writeReveal() {
  try {
    env.storage?.setItem(REVEAL_KEY, JSON.stringify({ at: env.now(), words: announced }))
  } catch {
    /* as writeMark */
  }
}

// Read once, and taken: { words } from a reload under a minute ago, else null.
function takeReveal() {
  try {
    const raw = env.storage?.getItem(REVEAL_KEY)
    if (raw == null) return null
    env.storage.removeItem(REVEAL_KEY)
    const mark = JSON.parse(raw)
    const age = env.now() - Number(mark?.at)
    return age >= 0 && age < UPDATE_GATE_TIMINGS.LOOP_MS ? { words: mark.words === true } : null
  } catch {
    return null
  }
}

// The new worker on its way to this page, null for none. Between waiting and
// in charge it is neither of the registration's two, so the one the early
// check saw come is asked for itself.
function incoming(reg, early) {
  const seen = early?.worker
  return reg.installing || reg.waiting || (seen && seen.state !== 'redundant' ? seen : null)
}

// Force a check, or go on with the one index.html asked; resolve whether a new
// worker is on its way, as soon as one is: the browser's own check on
// navigation can be running already, and then update() queues behind it and
// resolves only once that install has finished.
async function detectUpdate(reg, early) {
  if (early?.taken || incoming(reg, early)) return true
  let found = false
  let onFound
  const foundNow = new Promise((resolve) => {
    onFound = () => {
      found = true
      resolve()
    }
  })
  reg.addEventListener('updatefound', onFound)
  const since = (at) => performance.now() - at
  try {
    await Promise.race([
      early
        ? early.asked
        : Promise.resolve()
            .then(() => reg.update())
            .catch(() => {}),
      foundNow,
      sleep(UPDATE_GATE_TIMINGS.CHECK_MS - (early ? since(early.at) : 0)),
    ])
    if (!found && !incoming(reg, early)) await sleep(UPDATE_GATE_TIMINGS.FOUND_GRACE_MS - (early?.done ? since(early.done) : 0))
    return found || !!early?.taken || !!incoming(reg, early)
  } finally {
    reg.removeEventListener('updatefound', onFound)
  }
}

// Hold until the new worker takes control (reload), dies or a budget runs out
// (clear). Two budgets: INSTALL_MS while it downloads, then FINISH_MS.
function hold(sw, reg, early) {
  if (state === 'holding' || state === 'reloading') return Promise.resolve()
  heldHere = true
  setState('holding')
  clearTimeout(announceTimer)
  // The clock runs on through 'reloading': the reload waits on the new
  // worker activating (clearing the old caches), a second or so on screen.
  announceTimer = setTimeout(() => {
    if ((state !== 'holding' && state !== 'reloading') || announced) return
    announced = true
    if (state === 'reloading') writeReveal()
    emit()
  }, UPDATE_GATE_TIMINGS.ANNOUNCE_MS)
  // Stamped before the reload, which versionService may make first; taken
  // back if none happens, so the next launch can gate this update.
  writeMark(true)
  return new Promise((resolve) => {
    let done = false
    let tracked = null
    let finishing = false
    let timer = null
    const arm = (ms, fire) => {
      clearTimeout(timer)
      timer = setTimeout(fire, ms)
    }
    // Ends the hold's listeners and timer; false when it had already ended.
    const stop = () => {
      if (done) return false
      done = true
      stopHold = null
      clearTimeout(timer)
      sw.removeEventListener('controllerchange', onControl)
      reg.removeEventListener('updatefound', track)
      if (tracked) tracked.removeEventListener('statechange', onState)
      resolve()
      return true
    }
    stopHold = stop
    // `late`: a budget ran out with the worker still on its way.
    const finish = (reload, late = false) => {
      if (!stop()) return
      if (reload) {
        setState('reloading')
        writeReveal()
        env.reload()
      } else {
        clearTimeout(announceTimer)
        writeMark(false)
        if (late) env.defer()
        setState('clear')
      }
    }
    const onControl = () => finish(true)
    const onState = () => {
      if (!tracked) return
      if (tracked.state === 'redundant') return finish(false)
      if (tracked.state !== 'installing' && !finishing) {
        finishing = true
        // Activated without claiming this page: a fresh load is served by it.
        arm(UPDATE_GATE_TIMINGS.FINISH_MS, () => finish(tracked.state === 'activated', true))
      }
    }
    // The incoming worker, including one that appears after the hold starts.
    function track() {
      const w = incoming(reg, early)
      if (!w || w === tracked) return
      if (tracked) tracked.removeEventListener('statechange', onState)
      tracked = w
      tracked.addEventListener('statechange', onState)
      onState()
    }
    sw.addEventListener('controllerchange', onControl)
    reg.addEventListener('updatefound', track)
    arm(UPDATE_GATE_TIMINGS.INSTALL_MS, () => finish(false, true))
    track()
    if (early?.taken) finish(true) // it was quicker than the app's code
  })
}

function watchLate(sw, reg) {
  if (sealed) return
  const detach = () => {
    reg.removeEventListener('updatefound', engage)
    if (lateDetach === detach) lateDetach = null
  }
  function engage() {
    detach()
    if (!sealed) hold(sw, reg).catch(() => setState('clear'))
  }
  // One may have slipped in between the check and this watcher.
  if (reg.installing || reg.waiting) return engage()
  reg.addEventListener('updatefound', engage)
  lateDetach = detach
}

async function run(sw, early) {
  try {
    const reg = await sw.getRegistration()
    if (!reg) return
    if (await detectUpdate(reg, early)) await hold(sw, reg, early)
    else watchLate(sw, reg)
  } catch {
    if (state === 'holding') setState('clear')
  } finally {
    if (state === 'checking') setState('clear')
  }
}

/**
 * Start the gate; idempotent. main.jsx calls it at module scope, so the check
 * overlaps the session check; index.html has asked already. `opts` are for
 * the check script: `sw` (a ServiceWorkerContainer, null for none), `early`
 * (UPDATE_CHECK_SCRIPT's), `search` (location.search), `online`, `storage`
 * (sessionStorage), `reload`, `defer`, `now`.
 */
export function startUpdateGate(opts = {}) {
  if (state !== 'idle') return
  const nav = typeof navigator !== 'undefined' ? navigator : null
  const win = typeof window !== 'undefined' ? window : null
  let storage = null
  try {
    storage = 'storage' in opts ? opts.storage : win?.sessionStorage || null
  } catch {
    storage = null
  }
  env = {
    storage,
    reload: opts.reload || reloadForUpdate,
    defer: opts.defer || deferNextUpdate,
    now: opts.now || (() => Date.now()),
  }
  // The reload of a build this gate held: its words, if they were up, and
  // its reveal (whatever this launch then decides).
  const reveal = takeReveal()
  if (reveal) {
    arrived = true
    if (reveal.words) {
      carried = true
      carryTimer = setTimeout(() => {
        if (!carried) return
        carried = false
        emit()
      }, UPDATE_GATE_TIMINGS.CARRY_MS)
    }
  }
  const sw = 'sw' in opts ? opts.sw : nav && 'serviceWorker' in nav ? nav.serviceWorker : null
  const search = 'search' in opts ? opts.search : win?.location?.search || ''
  const online = 'online' in opts ? opts.online : nav?.onLine !== false
  const early = ('early' in opts ? opts.early : win?.[UPDATE_CHECK_KEY]) || null
  // Every reason to stand down is known now, so the boot screen never waits
  // on any of them.
  if (!sw || !sw.controller || !online || readCallbackQuery(search).found || readMark()) {
    setState('clear')
    return
  }
  setState('checking')
  run(sw, early)
}

/**
 * The app is drawn: nothing here holds the page from now on, and the words
 * a reload carried go with the boot screen. Idempotent.
 */
export function sealUpdateGate() {
  if (sealed) return
  sealed = true
  if (lateDetach) lateDetach()
  clearTimeout(carryTimer)
  carried = false
  // Always said: the splash's own reveal (app/useBootReveal.js) ends on it.
  emit()
}

/** For the check script: back to a fresh module. */
export function __resetUpdateGate() {
  if (stopHold) stopHold()
  if (lateDetach) lateDetach()
  clearTimeout(announceTimer)
  clearTimeout(carryTimer)
  state = 'idle'
  sealed = false
  announced = false
  heldHere = false
  arrived = false
  carried = false
  lateDetach = null
  env = null
  listeners.clear()
}

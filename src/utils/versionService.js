// Auto-refresh on new deployments — the habit-tracker port of anisota's version
// service.
//
// The PWA is built with `registerType: 'autoUpdate'` (+ `skipWaiting`), so Workbox
// quietly installs and activates a fresh service worker whenever the deployed
// assets change. Activating it does NOT reload the running page, though — the user
// keeps seeing the old build until they reload by hand. This closes that gap:
//
//   • it listens for the new worker taking control (`controllerchange`) and
//     reloads so the latest build is actually applied, and
//   • it actively polls for a new worker — on an interval and whenever the app is
//     re-opened / regains focus — so a long-lived tab or installed PWA notices a
//     deploy without a manual refresh.
//
// The reload is deferred while the app is "busy" (auth still initialising, or a
// create/detail sheet open with possibly-unsaved input) and applied the moment it
// settles — or silently while the app is backgrounded, so the user comes back to
// the new version with no interruption. Pending offline writes survive the reload:
// they live in the durable IndexedDB outbox. While one is only in memory, because
// the browser wouldn't store it, the reload waits for that too (reloadOnlyWhen).
//
// At launch utils/updateGate.js gets in first: it asks for a new build while
// the boot screen is up and, when one is installing, keeps the boot screen up
// and reloads behind it, so this only applies updates found once the app is
// drawn (and one the gate gave up waiting for: deferNextUpdate).
import { makeRoomForBuild } from './keptPictures.js'

const APP_VERSION = typeof __APP_VERSION__ !== 'undefined' ? __APP_VERSION__ : '0.0.0'

// How often to actively poll for a newly-deployed service worker.
const CHECK_INTERVAL_MS = 10 * 60 * 1000

// Letting in a new worker that is left waiting (letIn): looked at this often,
// asked after this many looks in a row with no request come back, and after
// this many whatever the page does.
export const LET_IN_TIMINGS = { LOOK_MS: 50, QUIET: 5, LOOKS: 60 }

let _started = false
let _registration = null
let _pendingReload = false
let _reloading = false
let _busy = false
let _deferNext = false
let _mayReload = () => true
const _subs = new Set()

function emit(event) {
  _subs.forEach((fn) => {
    try {
      fn(event)
    } catch {
      /* a bad subscriber shouldn't break an update */
    }
  })
}

// Subscribe to lifecycle events ('update-available' | 'update-deferred' |
// 'reloading'). Returns an unsubscribe fn. Reloading is automatic — this is only
// for optional UI (e.g. a brief "updating…" hint).
export function onUpdate(fn) {
  _subs.add(fn)
  return () => _subs.delete(fn)
}

// Which deploy this page is. The commit and the build's time are in
// index.html (<meta name="app-build" content="abc1234 1767225600">, written by
// vite.config.js), not in the code, so a build of the same code is the same
// code. The page is in the service worker's precache, so they read offline too.
export function getVersionInfo() {
  const stamp = typeof document !== 'undefined' ? document.querySelector?.('meta[name="app-build"]')?.getAttribute('content') : ''
  const [, commit, seconds] = /^(\S+) (\d+)$/.exec(stamp || '') || []
  return {
    version: APP_VERSION,
    commit: commit || 'dev',
    buildTime: Number(seconds) ? new Date(Number(seconds) * 1000) : null,
  }
}

function reloadNow() {
  if (_reloading) return
  _reloading = true
  emit('reloading')
  window.location.reload()
}

// Is a new build waiting to be applied (a reload deferred while busy)? A
// screen whose chunk failed to load uses it to reload at once: its old chunk
// is gone from the new worker's precache (app/RouteError.jsx).
export function hasPendingReload() {
  return _pendingReload
}

// Reload now, busy or not (a failed chunk after a deploy: the page can't go
// on without the new build).
export function reloadForUpdate() {
  reloadNow()
}

// Apply a queued reload once we're no longer busy. Called when the busy state
// clears, when the app is re-opened / navigated, and when it's backgrounded.
export function applyPendingReload() {
  if (_pendingReload && !_busy && _mayReload()) reloadNow()
}

// `fn` says whether anything would be lost by a reload now: asked each time
// one is about to be made.
export function reloadOnlyWhen(fn) {
  _mayReload = fn
}

// The app flags when a reload would interrupt the user (mid-login, or a sheet is
// open). Clearing the flag flushes any reload that arrived while we were busy.
export function setBusy(busy) {
  const was = _busy
  _busy = !!busy
  if (was && !_busy) applyPendingReload()
}

// The launch gate gave up waiting on a slow download (utils/updateGate.js), so
// the old build is drawn and in use: when that update takes control it waits
// like a busy one, for a page change or the app being put away or reopened,
// rather than reloading the screen in front of the user.
export function deferNextUpdate() {
  _deferNext = true
}

function onNewWorkerActive() {
  // A newly-deployed service worker took control → apply it.
  emit('update-available')
  const defer = _busy || _deferNext || !_mayReload()
  _deferNext = false
  if (defer) {
    _pendingReload = true
    emit('update-deferred')
  } else {
    reloadNow()
  }
}

// A new worker asks to take over as it starts (skipWaiting), and Chromium lets
// it in once it has stopped the old one. When a request comes in that moment it
// starts the old one again instead, and the new one waits until the old has had
// 30 seconds with nothing to do: the launch has drawn the old build long before.
// A launch is when the app asks for most, and a small deploy is installed in the
// middle of it. So one still waiting is asked to ask again (public/sw-push.js).
// Chromium tries again only once for each worker, so it is asked when the
// requests have stopped for a moment.
let _letting = null
function letIn(worker) {
  if (!worker || _letting === worker) return
  _letting = worker
  let came = false
  let quiet = 0
  let looks = 0
  let requests = null
  try {
    requests = new PerformanceObserver(() => (came = true))
    requests.observe({ type: 'resource' })
  } catch {
    /* then the first quiet is taken for one */
  }
  // Looks are counted, not time: a page too busy to look is not a quiet one.
  const look = () => {
    quiet = came ? 0 : quiet + 1
    came = false
    looks += 1
    const waits = worker.state === 'installed'
    if (waits && quiet < LET_IN_TIMINGS.QUIET && looks < LET_IN_TIMINGS.LOOKS) {
      setTimeout(look, LET_IN_TIMINGS.LOOK_MS)
      return
    }
    requests?.disconnect()
    if (!waits) return
    try {
      worker.postMessage({ type: 'SKIP_WAITING' })
    } catch {
      /* it went while we asked */
    }
  }
  setTimeout(look, LET_IN_TIMINGS.LOOK_MS)
}

// The one waiting or on its way now, and every one from here on.
function watchIncoming(reg) {
  const track = () => {
    const w = reg.installing
    let installed = false
    w?.addEventListener('statechange', () => {
      if (w.state === 'installed') {
        installed = true
        letIn(w)
      } else if (w.state === 'redundant' && !installed) {
        // The next check tries again, with more room where that was it.
        makeRoomForBuild()
      }
    })
  }
  reg.addEventListener('updatefound', track)
  track()
  letIn(reg.waiting)
}

// Ask the browser to re-fetch the service worker script. If a new deploy exists it
// installs, activates (skipWaiting), and fires `controllerchange`. Resolves true
// when an update was found, false when the check ran and found none, and null
// when it couldn't run (no service worker yet, or the fetch failed, e.g.
// offline), so a caller can say so instead of "you have the latest". Both
// non-true answers are falsy. Safe to call anytime.
export async function checkForUpdates() {
  if (!_registration) return null
  try {
    await _registration.update()
    return !!(_registration.installing || _registration.waiting)
  } catch {
    return null
  }
}

export function init() {
  if (_started || typeof window === 'undefined' || !('serviceWorker' in navigator)) return
  _started = true

  // If the page is already controlled at startup, a later controllerchange means a
  // NEW worker replaced the old one → reload. If it isn't controlled yet (first
  // ever visit), the first controllerchange is just the initial worker claiming
  // the page — not an update — so swallow that one to avoid a needless reload.
  let controlled = !!navigator.serviceWorker.controller
  navigator.serviceWorker.addEventListener('controllerchange', () => {
    if (!controlled) {
      controlled = true
      return
    }
    onNewWorkerActive()
  })

  navigator.serviceWorker.ready
    .then((reg) => {
      _registration = reg
      watchIncoming(reg)
      // Poll periodically so long-lived sessions pick up new deploys on their own.
      setInterval(() => checkForUpdates(), CHECK_INTERVAL_MS)
    })
    .catch(() => {})

  // "When the user opens/visits the app": re-check on focus / when it becomes
  // visible again, and use a backgrounding moment to flush a deferred reload.
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') checkForUpdates()
    applyPendingReload()
  })
  window.addEventListener('focus', () => {
    checkForUpdates()
    applyPendingReload()
  })
}

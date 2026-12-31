// The running clock's small readers and the "last clock" device memory (pure,
// apart from best-effort localStorage).
//
// Salvaged from the legacy `homeView.js`. The clock itself is the store's PDS
// singleton (`trackerStore.runningTimer`); this file only remembers, per
// account and on this device, which time tracker was last put on the clock,
// so "Start" can arm it again. That memory never leaves the browser.

import { substrateOf } from '../constants/kinds.js'
import { isReadOnly } from './limits.js'

/** The localStorage key: `{ [did]: trackerUri }`. */
export const LAST_CLOCK_KEY = 'tracker-last-clock'

function readMap() {
  if (typeof localStorage === 'undefined') return {}
  try {
    const raw = localStorage.getItem(LAST_CLOCK_KEY)
    const parsed = raw ? JSON.parse(raw) : null
    return parsed && typeof parsed === 'object' ? parsed : {}
  } catch {
    return {}
  }
}

/** The tracker uri this DID last started a clock on, here, or null. */
export function readLastClock(did) {
  if (!did) return null
  const v = readMap()[did]
  return typeof v === 'string' ? v : null
}

/** Remember the tracker a clock was started on (best effort; private mode is fine). */
export function writeLastClock(did, uri) {
  if (!did || !uri || typeof localStorage === 'undefined') return
  try {
    localStorage.setItem(LAST_CLOCK_KEY, JSON.stringify({ ...readMap(), [did]: uri }))
  } catch {
    /* storage disabled: the armed tracker just does not survive a reload */
  }
}

/** Forget it for one account, keeping the others'. True once it is gone. */
export function forgetLastClock(did) {
  if (!did || typeof localStorage === 'undefined') return true
  try {
    const { [did]: _gone, ...rest } = readMap()
    if (Object.keys(rest).length) localStorage.setItem(LAST_CLOCK_KEY, JSON.stringify(rest))
    else localStorage.removeItem(LAST_CLOCK_KEY)
    return !String(localStorage.getItem(LAST_CLOCK_KEY) || '').includes(JSON.stringify(did))
  } catch {
    return false
  }
}

/** Whole seconds since an ISO start (0 when the start is not a date). */
export function elapsedSeconds(startedAt, now = Date.now()) {
  const t = Date.parse(startedAt || '')
  if (!Number.isFinite(t)) return 0
  return Math.max(0, Math.floor((now - t) / 1000))
}

/** The time trackers that can be logged to (not archived, nor past the free limit), in store order. */
export function timeTrackers(trackers) {
  return (trackers || []).filter((t) => substrateOf(t) === 'time' && !isReadOnly(t))
}

/**
 * Which tracker a "Start" press puts on the clock: the one already running,
 * else the one this device used last, else the only time tracker there is.
 * null when the person has to choose (or has no time tracker).
 *
 * @param {Array} trackers  the store's trackers
 * @param {object|null} running  the store's `runningTimer`
 * @param {string|null} lastUri  `readLastClock(did)`
 */
export function armedClockTracker(trackers, running, lastUri) {
  if (running?.trackerUri) {
    const t = (trackers || []).find((x) => x.uri === running.trackerUri)
    if (t) return t
  }
  const times = timeTrackers(trackers)
  return times.find((t) => t.uri === lastUri) || (times.length === 1 ? times[0] : null)
}

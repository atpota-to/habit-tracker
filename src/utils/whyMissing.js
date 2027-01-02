// Why a record isn't here (pure): one of yours the store doesn't hold
// (missingState) and someone else's whose public read threw
// (remoteReadFailure). Most of the app asks (every list of yours, every
// address with someone's handle in it), so these live apart from a tracker's
// page (utils/trackerPage.js, which hands them on): an import of that page's
// words would bring them all into the app's first file.

import { isRecordNotFound } from './recordNotFound.js'

/**
 * Why one of your own records (a tracker at its link, a board in `?board=`)
 * isn't in the store, from the store's `status`, `loadedAt` and `settledAt`
 * and whether the device is online:
 *
 *   'wait'     this session's load hasn't come back yet
 *   'offline'  nothing whole has loaded on this device, and it's offline
 *   'failed'   the load came back failed or partial, so its absence proves
 *              nothing (Try again)
 *   'gone'     a whole load came back without it
 *
 * A snapshot makes the store 'ready' at once with `loadedAt` null; only a
 * load whose every read answered sets `loadedAt` (a failed or partial one
 * sets only `settledAt`). A first load that fails with no snapshot is
 * `status: 'error'`.
 */
export function missingState({ status, loadedAt = null, settledAt = null } = {}, online = true) {
  if (status === 'error') return online === false ? 'offline' : 'failed'
  if (status !== 'ready') return 'wait'
  if (loadedAt) return 'gone'
  if (online === false) return 'offline'
  return settledAt ? 'failed' : 'wait'
}

/**
 * Someone else's record whose public read threw: 'missing' when something
 * answered no (its PDS has no such record; the PLC directory has no such
 * account or a tombstone, 404 or 410; a handle that no longer resolves; a DID
 * this app can't resolve or one with no PDS), 'failed' when nothing answered
 * (a network error, a server error, a timeout, a page that isn't JSON, a
 * PDS's 404 that doesn't say the record isn't there), so Try again can help.
 * The resolver's own errors carry the HTTP status only in their message
 * ("…: HTTP 404"), so it is read from there.
 */
export function remoteReadFailure(e) {
  if (e?.status === 404 && !isRecordNotFound(e)) return 'failed'
  const status = Number(e?.status) || Number(/HTTP (\d{3})\b/.exec(String(e?.message || ''))?.[1]) || 0
  if (status) return status >= 500 || status === 408 || status === 429 ? 'failed' : 'missing'
  const name = e?.name || ''
  if (name === 'TypeError' || name === 'AbortError' || name === 'TimeoutError' || name === 'SyntaxError') return 'failed'
  return 'missing'
}

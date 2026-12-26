// The Bluesky composer hand-off: the one opener kept state code still calls.
//
// trackerStore asks for the composer from inside a write (the first
// auto-share preview, `previewTrackerShare`), and the store must not import
// the app layer (`state/` never imports `app/`). So this module is a tiny
// registry: the always-mounted app root registers the real handler
// (`app/overlays.js` opens the composer overlay), and until it has, every
// payload waits in a queue and is handed over in order on registration.
//
//   import { openBskyCompose } from './uiStore.js'      // the store, unchanged
//   openBskyCompose({ kind: 'log', message, embed, link, trackerUri, firstRun })
//
//   setBskyComposeHandler((payload) => …)               // the app root, once
//   setBskyComposeHandler(null)                         // on unmount
//
// Payload shape (data-map §2.19): { kind: 'log' | 'challenge' | 'invite',
// message, mentions?: [{ did, handle }], embed?, link?, ogImageUrl?,
// trackerUri?, firstRun? }.
//
// The same way, hooks/useAuth.js#mayLeave asks whether the page may leave for
// another site with a change only it has (`askToLeave`): no hook imports the
// app either.
//
// Every other legacy opener (openDetail, openUserProfile, …) moved to
// `app/nav.js` with the new routes; nothing here navigates.

let handler = null
const queue = []

// The queue never grows without bound: a store left running without a root
// (a test, a broken boot) keeps only the latest few previews.
const MAX_QUEUED = 5

/** Ask for the composer. Queued until a handler is registered. */
export function openBskyCompose(payload = {}) {
  if (handler) {
    handler(payload)
    return
  }
  queue.push(payload)
  if (queue.length > MAX_QUEUED) queue.splice(0, queue.length - MAX_QUEUED)
}

/** Register (or with null, clear) the handler; drains anything queued first. */
export function setBskyComposeHandler(fn) {
  handler = typeof fn === 'function' ? fn : null
  if (!handler) return
  while (queue.length) handler(queue.shift())
}

/** How many payloads are waiting for a handler (for checks). */
export function pendingBskyCompose() {
  return queue.length
}

let leaveHandler = null
/** Register (or with null, clear) what asks: (unkept) => Promise<boolean>. */
export function setLeaveHandler(fn) {
  leaveHandler = fn
}
/** May the page go, and lose `unkept` changes? No, while there is no root to ask. */
export async function askToLeave(unkept) {
  return leaveHandler ? leaveHandler(unkept) : false
}

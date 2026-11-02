// The sync status words (spec §10.5), pure: app/SyncStatus.jsx draws them.
//   a new build installing  "Updating the app" (the launch update gate's hold,
//                           once it has lasted: utils/updateGate.js
//                           #isUpdateAnnounced; the page reloads after it)
//   offline                 "Offline" / "Offline · 3 changes to sync"
//   the server unreachable  "Can’t reach the server" / "… · 3 changes to sync"
//                           (online, but the backend didn't answer at launch:
//                           useAuth().offline; the app runs on the saved
//                           session and writes queue)
//   a flush in flight       "Syncing" / "Syncing 3 changes"
//   queued, online          "3 changes to sync"
//   synced                  '' (nothing is drawn)

export const UPDATING_WORDS = 'Updating the app'

const changes = (n) => `${n} ${n === 1 ? 'change' : 'changes'}`

/** The words for a sync state ({ online, pending, syncing, unreachable, updating }), or '' when synced. */
export function syncWords({ online = true, pending = 0, syncing = false, unreachable = false, updating = false } = {}) {
  if (updating) return UPDATING_WORDS
  const n = Number(pending) || 0
  if (!online) return n > 0 ? `Offline · ${changes(n)} to sync` : 'Offline'
  if (unreachable) return n > 0 ? `Can’t reach the server · ${changes(n)} to sync` : 'Can’t reach the server'
  if (syncing) return n > 0 ? `Syncing ${changes(n)}` : 'Syncing'
  if (n > 0) return `${changes(n)} to sync`
  return ''
}

/**
 * Draw the words in a page now? Where the status takes a line of the page
 * (a phone's title row, a flow's bar row) its coming and going moves what is
 * under it, so only what lasts is drawn at once: offline and the server
 * unreachable. The online words ("Syncing", "3 changes to sync") wait until
 * changes have waited a few seconds (syncStore's `waited`), so a write that
 * lands in a moment draws nothing. Updating has waited already (it is only
 * set once the hold has lasted).
 */
export function syncShown({ online = true, unreachable = false, waited = false, updating = false } = {}) {
  return !!updating || !online || !!unreachable || !!waited
}

/** Which connection state the words describe: 'online' | 'offline' | 'unreachable'. */
export function connectionOf({ online = true, unreachable = false } = {}) {
  if (!online) return 'offline'
  if (unreachable) return 'unreachable'
  return 'online'
}

export default syncWords

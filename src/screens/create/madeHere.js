// The trackers made in this tab, by uri (New tracker, Duplicate, Track this
// too: each opens the new one's page). The store shows a new one at once and
// writes it after; if your account's server refuses the write for good (a
// 4xx), the outbox drops it and reloads, and the tracker is gone. Its page
// and its settings then say it wasn't saved (screens/tracker/Tracker.jsx,
// TrackerSettings.jsx) rather than that it may have been deleted, and the
// toast that said it was made goes (useRefusedCard). Deleting one here
// forgets it (settings/MoreSection.jsx), so Back to its page says it's gone;
// so does a whole load that came back with it while nothing waited to sync
// (useMadeHereProof), since the server took it and a later absence is a
// delete.
import { useEffect } from 'react'
import { useTrackers } from '../../state/trackerStore.js'
import { getSync } from '../../state/syncStore.js'
import { dismissToast } from '../../state/toastStore.js'

const made = new Map() // uri -> { at: when it was made, toast: the "made" toast's id }

/** `toast`: the id pushToast gave the toast saying it was made. */
export function markMade(uri, { toast = null } = {}) {
  if (uri) made.set(uri, { at: Date.now(), toast })
}

export function forgetMade(uri) {
  made.delete(uri)
}

export function wasMadeHere(uri) {
  return !!uri && made.has(uri)
}

/**
 * Forget the ones the server has taken: a whole load that finished after one
 * was made, with the outbox empty, came back with it (a queued write is laid
 * over a load, so the empty outbox is what makes it the server's copy).
 */
export function useMadeHereProof() {
  const { trackers, loadedAt } = useTrackers()
  useEffect(() => {
    if (!loadedAt || !made.size) return
    const sync = getSync()
    if (sync.pending || sync.syncing) return
    for (const [uri, m] of made) if (loadedAt > m.at && trackers.some((t) => t.uri === uri)) made.delete(uri)
    // Only when a load lands: `trackers` changes on every write.
  }, [loadedAt]) // eslint-disable-line react-hooks/exhaustive-deps
}

/** While a "wasn't saved" card is up: the toast that said it was made goes (one fact, one place). */
export function useRefusedCard(uri, active) {
  useEffect(() => {
    const m = active ? made.get(uri) : null
    if (!m?.toast) return
    dismissToast(m.toast)
    m.toast = null
  }, [uri, active])
}

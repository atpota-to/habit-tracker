// The trackers made in this tab, by uri (New tracker, Duplicate, Track this
// too: each opens the new one's page). The store shows a new one at once and
// writes it after; if your account's server refuses the write for good (a
// 4xx), the outbox drops it and reloads, and the tracker is gone. Its page
// and its settings then say it wasn't saved (screens/tracker/Tracker.jsx,
// TrackerSettings.jsx) rather than that it may have been deleted. Deleting
// one here forgets it (settings/MoreSection.jsx), so Back to its page says
// it's gone.
const made = new Set()

export function markMade(uri) {
  if (uri) made.add(uri)
}

export function forgetMade(uri) {
  made.delete(uri)
}

export function wasMadeHere(uri) {
  return !!uri && made.has(uri)
}

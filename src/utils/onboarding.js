// First-run onboarding, the pure parts (data-map §5.2, fix 3).
//
// No React, no store, no network: pass in what the screen already holds.

/**
 * Should the first-run wizard open on its own?
 *
 * Only for an account the PDS has just confirmed is empty: no trackers, no
 * folders, and no `preferences.onboardedAt` (set on finish and on skip, and
 * synced, so a second device never shows it again). "Just confirmed" is
 * `state.loadedAt`: set by a load in this session whose every read came back,
 * never by the snapshot. Without it an existing user on a new device, offline
 * or with a failed read, would look empty and be walked through first run.
 *
 * `state` is the tracker store's state (useTrackers()); `sync` is syncStore's
 * `{ online }` (useSync() or getSync()), and an offline device never opens
 * it. A replay from Settings is the onboarding store's job, not this
 * predicate's.
 */
export function needsOnboarding(state, sync) {
  if (!state || state.status !== 'ready') return false
  if (!state.loadedAt) return false
  if (sync && sync.online === false) return false
  if (state.preferences?.value?.onboardedAt) return false
  if ((state.trackers || []).length) return false
  if ((state.folders || []).length) return false
  return true
}

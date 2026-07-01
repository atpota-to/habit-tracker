import { useMemo } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { deriveLeveling } from '../utils/leveling.js'

// Derive the signed-in user's leveling state from the offline-first store. Memoized
// on the record counts that actually feed XP so it doesn't recompute every render.
// Also surfaces the persisted progress record (equipped flair + claimedLevel).
export function useLeveling() {
  const store = useTrackers()
  const { trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards, progress, status } = store

  // Every store mutation replaces these object/array references (via set()), so
  // referential deps recompute exactly when the underlying data changes — no deep
  // compare needed, and no recompute on unrelated renders.
  const leveling = useMemo(
    () => deriveLeveling({ trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards }),
    [trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards],
  )

  return {
    ...leveling,
    status,
    equippedBadge: progress?.value?.equippedBadge || '',
    claimedLevel: progress?.value?.claimedLevel,
    hasProgressRecord: !!progress,
  }
}

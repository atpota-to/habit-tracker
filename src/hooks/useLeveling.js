import { useMemo, useEffect, useState } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { useAuth } from './useAuth.js'
import { deriveLeveling, levelingFromXp } from '../utils/leveling.js'
import { loadLevel } from '../services/levelingService.js'
import { supabase } from '../services/supabase.js'

// The signed-in user's leveling state. The AppView is the SOURCE OF TRUTH for the
// number (utils/leveling.js weights are mirrored in sql/017's trackerapp_levels
// view): when online we read the authoritative XP from there. The local
// derivation from the offline-first store is the instant / offline / pre-deploy
// fallback and what the badge/breakdown UI reads (badges are earned from local
// stats the AppView can't see, e.g. streaks). Once the AppView row loads it wins
// for xp/level/progress/title, so the two reconcile.
export function useLeveling() {
  const store = useTrackers()
  const { trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards, progress, status } = store
  const { session } = useAuth()
  const did = session?.did

  // Local derivation — referential deps recompute exactly when data changes.
  const local = useMemo(
    () => deriveLeveling({ trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards }),
    [trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards],
  )

  // Authoritative XP from the AppView (null until it loads / if undeployed).
  // Re-pulled when local xp changes so a fresh log reconciles once indexed.
  const [remoteXp, setRemoteXp] = useState(null)
  useEffect(() => {
    if (!supabase || !did) {
      setRemoteXp(null)
      return
    }
    let alive = true
    loadLevel(did).then((r) => {
      if (alive) setRemoteXp(r && r.xp != null ? r.xp : null)
    })
    return () => {
      alive = false
    }
  }, [did, local.xp])

  const online = remoteXp != null
  const authoritative = online ? levelingFromXp(remoteXp) : local

  return {
    ...local, // stats, sources, earnedIds, earnedBadges (local-earned badges)
    ...authoritative, // xp, level, progress, title (AppView when online)
    source: online ? 'appview' : 'local',
    status,
    equippedBadge: progress?.value?.equippedBadge || '',
    claimedLevel: progress?.value?.claimedLevel,
    hasProgressRecord: !!progress,
  }
}

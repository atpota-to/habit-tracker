import { useMemo, useEffect, useState } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { useAuth } from './useAuth.js'
import { useMinute } from './useMinute.js'
import { dayKey } from '../utils/dates.js'
import { cachedDeriveLeveling, levelingFromXp } from '../utils/leveling.js'
import { loadLevel } from '../services/levelingService.js'
import { loadReferralCount, referralPerks } from '../services/referralService.js'
import { supabase } from '../services/supabase.js'

// The signed-in user's leveling state. The AppView is the SOURCE OF TRUTH for the
// number (utils/leveling.js weights are mirrored in sql/017's trackerapp_levels
// view, last re-cut in sql/025): when online we read the authoritative XP from there. The local
// derivation from the offline-first store is the instant / offline / pre-deploy
// fallback and what the badge/breakdown UI reads (badges are earned from local
// stats the AppView can't see, e.g. streaks). Once the AppView row loads it wins
// for xp/level/progress/title, so the two reconcile.
//
// Referrals are the one XP source not derivable locally (they come from other
// people's records), so we fetch the count from the AppView and inject it into
// the local derivation — this lights up the referral badges and (once the
// consumer is deployed) keeps the local fallback in step with the SQL total.
export function useLeveling() {
  const store = useTrackers()
  const { trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards, progress, status } = store
  const { session } = useAuth()
  const did = session?.did

  // Referral count from the AppView (0 offline / pre-deploy). Keyed on did only
  // so it can't loop with the xp-derived effect below.
  const [referrals, setReferrals] = useState(0)
  useEffect(() => {
    if (!supabase || !did) {
      setReferrals(0)
      return
    }
    let alive = true
    loadReferralCount(did).then((n) => {
      if (alive) setReferrals(n || 0)
    })
    return () => {
      alive = false
    }
  }, [did])

  // Local derivation — referential deps recompute exactly when data changes,
  // and when the day does (streak badges are read at `now`, the app's clock).
  // Cached per tracker (cachedDeriveLeveling), so a write works out again only
  // the tracker it touched, and every caller (LevelWatcher, You, achievements)
  // shares one answer for the same store.
  const minute = useMinute()
  const today = dayKey(minute)
  const local = useMemo(
    () => cachedDeriveLeveling({ trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards, referrals, now: minute }),
    [trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards, referrals, today], // eslint-disable-line react-hooks/exhaustive-deps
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
    referrals,
    referralPerks: referralPerks(referrals),
    equippedBadge: progress?.value?.equippedBadge || '',
    claimedLevel: progress?.value?.claimedLevel,
    hasProgressRecord: !!progress,
  }
}

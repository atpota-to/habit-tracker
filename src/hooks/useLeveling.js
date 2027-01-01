import { useMemo, useEffect, useState } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { useAuth } from './useAuth.js'
import { useMinute } from './useMinute.js'
import { dayKey } from '../utils/dates.js'
import { deriveLeveling, ownLeveling } from '../utils/leveling.js'
import { loadLevel } from '../services/levelingService.js'
import { loadReferralCount, referralPerks } from '../services/referralService.js'
import { supabase } from '../services/supabase.js'

// The AppView is asked again this long after an answer higher than this
// device's count: it hears of a deleted record a moment after this device does.
const RECHECK_MS = 5000

// The signed-in user's leveling state: worked out from the offline-first store
// at once, so a log counts as soon as it is made, and offline too. The AppView's
// figure (sql/017's trackerapp_levels view, whose weights utils/leveling.js
// mirrors) is always a moment behind that log and never sees a private space,
// so it counts only where it is the higher (leveling.js#ownLeveling).
// `publicLevel` is the one other people see.
//
// Referrals are the one XP source not derivable locally (they come from other
// people's records), so we fetch the count from the AppView and inject it into
// the local derivation — this lights up the referral badges and keeps the local
// count in step with the SQL total.
export function useLeveling() {
  const store = useTrackers()
  const { trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards, checkins, checkinRecords, progress, status } = store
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
  const minute = useMinute()
  const today = dayKey(minute)
  const local = useMemo(
    () => deriveLeveling({ trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards, checkins, checkinRecords, referrals, now: minute }),
    [trackers, entriesByTracker, folders, challenges, participations, follows, likes, dashboards, checkins, checkinRecords, referrals, today], // eslint-disable-line react-hooks/exhaustive-deps
  )

  // The AppView's XP (null until it loads / if undeployed), read again as the
  // public count changes.
  const [remoteXp, setRemoteXp] = useState(null)
  useEffect(() => {
    if (!supabase || !did) {
      setRemoteXp(null)
      return
    }
    let alive = true
    let again = null
    const read = (last) =>
      loadLevel(did).then((r) => {
        if (!alive) return
        const xp = r && r.xp != null ? r.xp : null
        setRemoteXp(xp)
        if (!last && xp > local.publicXp) again = setTimeout(() => read(true), RECHECK_MS)
      })
    read(false)
    return () => {
      alive = false
      clearTimeout(again)
    }
  }, [did, local.publicXp])

  return {
    ...local, // stats, sources, earnedIds, earnedBadges (badges come from this device)
    ...ownLeveling(local, remoteXp), // xp, level, progress, title, publicXp, publicLevel, privateXp, source
    status,
    referrals,
    referralPerks: referralPerks(referrals),
    equippedBadge: progress?.value?.equippedBadge || '',
    claimedLevel: progress?.value?.claimedLevel,
    levelSaid: store.levelSaid,
    hasProgressRecord: !!progress,
  }
}

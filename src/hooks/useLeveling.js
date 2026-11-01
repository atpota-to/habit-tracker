import { useMemo, useEffect, useState } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { useAuth } from './useAuth.js'
import { useMinute } from './useMinute.js'
import { dayKey } from '../utils/dates.js'
import { cachedDeriveLeveling, levelingFromXp } from '../utils/leveling.js'
import { loadLevel } from '../services/levelingService.js'
import { loadReferralCount, referralPerks } from '../services/referralService.js'
import { supabase } from '../services/supabase.js'

// The signed-in user's leveling state. The AppView's trackerapp_levels view
// (sql/017, last re-cut in sql/025) sums the same records with the same
// weights as utils/leveling.js, and also counts what this device can't see
// (referrals). The local derivation from the offline-first store is the
// instant / offline / pre-deploy figure and what the badge/breakdown UI reads
// (badges are earned from local stats the AppView can't see, e.g. streaks).
// The xp/level/progress/title shown is the higher of the two (levelShown).
//
// Referrals are the one XP source not derivable locally (they come from other
// people's records), so we fetch the count from the AppView and inject it into
// the local derivation — this lights up the referral badges and (once the
// consumer is deployed) keeps the local fallback in step with the SQL total.

/**
 * The xp, level, progress and title to show, from this device's own count
 * (`local`, a deriveLeveling answer) and the AppView's total (`remoteXp`, null
 * until it answers): the higher of the two, and `source`, which one it is.
 * The view sums the same records with the same weights (the parity contract),
 * so it is below this device's count only while it hasn't indexed your
 * latest writes yet: a write still in the outbox, or on its way through the
 * relay and the consumer. A read made at the moment of a write is always
 * such an answer, so an answer like that never lowers what this device
 * counts. It is higher when it counts what this device can't (a referral,
 * records a load here didn't bring), and then it wins.
 */
export function levelShown(local, remoteXp) {
  const xp = remoteXp == null || remoteXp === '' ? NaN : Number(remoteXp)
  const own = Math.max(0, Number(local?.xp) || 0)
  if (!Number.isFinite(xp) || xp < own) {
    return { xp: local?.xp ?? own, level: local?.level, progress: local?.progress, title: local?.title, source: 'local' }
  }
  return { ...levelingFromXp(xp), source: 'appview' }
}

// The AppView read for one account and local count, shared while it is out:
// every mounted useLeveling (LevelWatcher, You, achievements, the
// leaderboard) re-reads on the same change, and they make one request
// between them. Once it settles the next one asks again. Resolves the XP, or
// null (no row, or the read failed).
const levelReads = new Map() // did → { key, promise }
export function sharedLevelRead(did, key) {
  const held = levelReads.get(did)
  if (held && held.key === key) return held.promise
  const entry = { key, promise: null }
  entry.promise = new Promise((resolve) => resolve(loadLevel(did)))
    .then(
      (r) => (r && r.xp != null ? r.xp : null),
      () => null,
    )
    .finally(() => {
      if (levelReads.get(did) === entry) levelReads.delete(did)
    })
  levelReads.set(did, entry)
  return entry.promise
}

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

  // The AppView's XP (null until it loads / if undeployed), read again when
  // local xp changes so a fresh log reconciles once indexed.
  const [remoteXp, setRemoteXp] = useState(null)
  useEffect(() => {
    if (!supabase || !did) {
      setRemoteXp(null)
      return
    }
    let alive = true
    sharedLevelRead(did, local.xp).then((xp) => {
      if (alive) setRemoteXp(xp)
    })
    return () => {
      alive = false
    }
  }, [did, local.xp])

  const shown = levelShown(local, remoteXp)

  return {
    ...local, // stats, sources, earnedIds, earnedBadges (local-earned badges)
    ...shown, // xp, level, progress, title, and source: 'appview' | 'local'
    status,
    referrals,
    referralPerks: referralPerks(referrals),
    equippedBadge: progress?.value?.equippedBadge || '',
    claimedLevel: progress?.value?.claimedLevel,
    hasProgressRecord: !!progress,
  }
}

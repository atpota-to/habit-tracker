// usePeopleStreak(did): someone's check-in streak for their profile (D15),
// shown only when they chose to show it (`preferences.showStreak`, D-10 and
// D-16), or null.
//
// Everything here is a public read off their PDS (data-map §3.8): their
// preferences singleton first, and only when it says yes, their check-ins
// singleton and their occurrence records (a few pages, newest first, which is
// enough for any streak a profile prints). The streak is worked out exactly
// as yours is (utils/checkin.js#streak through utils/friendsProfile.js).
// Cached per DID for the session; a failed read (offline, an unknown host)
// is simply no streak, and is asked again on the next visit.
import { useEffect, useState } from 'react'
import { fromTheirHost, getRecordFromPds, listRecordsFromPds } from '../utils/didResolver.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { bestStreak } from '../utils/friendsProfile.js'

const MAX_PAGES = 5
const cache = new Map() // did → { length, unit } | null

async function read(did) {
  const pref = await getRecordFromPds(did, TRACKER_COLLECTIONS.preferences, 'self')
  if (pref?.value?.showStreak !== true) return null
  const config = await getRecordFromPds(did, TRACKER_COLLECTIONS.checkins, 'self').catch(() => null)
  if (!config?.value) return null
  const records = await fromTheirHost(did, async (pdsEndpoint) => {
    const out = []
    let cursor
    for (let i = 0; i < MAX_PAGES; i++) {
      const page = await listRecordsFromPds(pdsEndpoint, did, TRACKER_COLLECTIONS.checkin, { cursor, limit: 100 })
      out.push(...(page?.records || []))
      cursor = page?.cursor
      if (!cursor || !(page?.records || []).length) break
    }
    return out
  })
  return bestStreak(true, config.value, records, new Date())
}

export function usePeopleStreak(did, { active = true } = {}) {
  const [streak, setStreak] = useState(() => (did && cache.has(did) ? cache.get(did) : null))
  useEffect(() => {
    if (!active || !did) {
      setStreak(null)
      return undefined
    }
    if (cache.has(did)) {
      setStreak(cache.get(did))
      return undefined
    }
    let alive = true
    setStreak(null)
    read(did)
      .then((s) => {
        cache.set(did, s)
        if (alive) setStreak(s)
      })
      .catch(() => {})
    return () => {
      alive = false
    }
  }, [did, active])
  return streak
}

export default usePeopleStreak

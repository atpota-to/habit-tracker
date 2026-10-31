// usePeopleStreak(did): someone's check-in streak for their profile (D15),
// shown only when they chose to show it (`preferences.showStreak`, D-10 and
// D-16), or null.
//
// Everything here is a public read off their PDS (data-map §3.8): their
// preferences singleton first, and only when it says yes, their check-ins
// singleton and their occurrence records: for each check-in, a few pages of
// its own occurrences newest first (enough for any streak a profile prints).
// The listing runs by rkey, `<id>-<date>-<n>`, so a plain one would page
// through one check-in's whole history before reaching the next; each read
// starts at its check-in's newest day instead (utils/friendsOccurrences.js,
// as the Friends cards read them). The streak is worked out exactly as yours
// is (utils/checkin.js#streak through utils/friendsProfile.js).
// Cached per DID for the session; a failed read (offline, an unknown host)
// is simply no streak, and is asked again on the next visit.
import { useEffect, useState } from 'react'
import { getRecordFromPds, listRecordsFromPds, resolvePdsEndpoint } from '../utils/didResolver.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { bestStreak } from '../utils/friendsProfile.js'
import { checkinIds, dayAfter, localDay, occurrenceCursor, pageFor } from '../utils/friendsOccurrences.js'

/** Pages of 100 read per check-in. */
export const MAX_PAGES = 5
const cache = new Map() // did → { length, unit } | null

/**
 * Every check-in's newest occurrences, `pages` pages of 100 each at most:
 * `listPage(cursor)` is one listRecords page of the occurrence collection
 * (`{ records, cursor }`). Each check-in's read starts at `latest`'s next day
 * and stops where its occurrences end and the next id's begin.
 */
export async function readOccurrences(listPage, ids, latest, { pages = MAX_PAGES } = {}) {
  const one = async (id) => {
    const out = []
    let cursor = occurrenceCursor(id, latest)
    for (let i = 0; i < pages && cursor; i++) {
      const page = await listPage(cursor)
      const records = page?.records || []
      const mine = pageFor(id, records)
      out.push(...mine)
      if (!records.length || mine.length < records.length) break
      cursor = page?.cursor
    }
    return out
  }
  return (await Promise.all(ids.map(one))).flat()
}

async function read(did) {
  const pref = await getRecordFromPds(did, TRACKER_COLLECTIONS.preferences, 'self')
  if (pref?.value?.showStreak !== true) return null
  const [config, { pdsEndpoint }] = await Promise.all([
    getRecordFromPds(did, TRACKER_COLLECTIONS.checkins, 'self').catch(() => null),
    resolvePdsEndpoint(did),
  ])
  if (!config?.value) return null
  const now = new Date()
  // A day past today here, for someone whose day is already tomorrow.
  const latest = dayAfter(localDay(now.getTime()))
  const listPage = (cursor) => listRecordsFromPds(pdsEndpoint, did, TRACKER_COLLECTIONS.checkin, { cursor, limit: 100 })
  const records = await readOccurrences(listPage, checkinIds(config), latest)
  return bestStreak(true, config.value, records, now)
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

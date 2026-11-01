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
// Cached per DID for the session, answers only: a singleton that isn't
// there (a 400 or 404, RecordNotFound) is an answer, no streak; a read that
// failed (offline, a 5xx, a timeout, an unknown host) shows no streak this
// time and is asked again on the next visit (loadPeopleStreak).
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

// A record that isn't there is an answer (null); any other failure throws on.
const orNone = (read) =>
  read.catch((e) => {
    if (e?.status === 400 || e?.status === 404) return null
    throw e
  })

async function read(did) {
  const pref = await orNone(getRecordFromPds(did, TRACKER_COLLECTIONS.preferences, 'self'))
  if (pref?.value?.showStreak !== true) return null
  const [config, { pdsEndpoint }] = await Promise.all([
    orNone(getRecordFromPds(did, TRACKER_COLLECTIONS.checkins, 'self')),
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

/**
 * Someone's streak (`{ length, unit }`), or null when they don't show one:
 * the session's kept answer, else a read of their PDS, kept once it answers.
 * Rejects when the read failed, and keeps nothing, so the next visit asks
 * again.
 */
export function loadPeopleStreak(did) {
  if (cache.has(did)) return Promise.resolve(cache.get(did))
  return read(did).then((s) => {
    cache.set(did, s)
    return s
  })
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
    loadPeopleStreak(did)
      .then((s) => {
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

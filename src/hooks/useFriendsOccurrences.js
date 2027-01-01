// useFriendsOccurrences(items, { viewerDid }): which check-in each of other
// people's feed items was answered in, so their Friends cards read
// "Evening check-in · 8:12 PM" as yours do (D11, DD5; spec §5 FeedCard).
//
//   const occurrenceOf = useFriendsOccurrences(items, { viewerDid })
//   occurrenceOf(item)  // { key, name, at, date } | null, for someone else's item
//
// The AppView doesn't index check-in occurrences (D-2), so they are read off
// each author's own PDS (public records, data-map §3.8): their check-ins
// singleton for the names, then, per check-in, one page of its newest
// occurrences up to the newest day of their cards
// (utils/friendsOccurrences.js plans the reads; utils/friendsFeed.js
// #occurrenceIndex matches an entry to its occurrence, as it does yours).
// Someone with no check-ins, or whose host doesn't answer, simply keeps the
// grouping by time ("Run · 8:12 PM", or the time alone).
//
// Cached for the session per author; read again when a card from a newer
// day turns up. A failed read (offline, an unknown host) is asked again on
// the next change. Your own items are left to the store (the caller's
// index).
import { useEffect, useMemo, useState } from 'react'
import { fromTheirHost, listRecordsFromPds } from '../utils/didResolver.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { itemTime, occurrenceIndex } from '../utils/friendsFeed.js'
import { authorsToRead, checkinIds, occurrenceCursor, pageFor } from '../utils/friendsOccurrences.js'

/** Occurrences read per check-in: the feed's newest days, with room for "Show older". */
const PAGE = 40
const MAX_AUTHORS = 30

const cache = new Map() // did → { upTo, index } (index: item → occ | null)
const inflight = new Map() // did → Promise
let version = 0
const listeners = new Set()
const bump = () => {
  version++
  listeners.forEach((l) => l())
}

const readAuthor = (did, upTo) => fromTheirHost(did, (pdsEndpoint) => readOff(pdsEndpoint, did, upTo))

async function readOff(pdsEndpoint, did, upTo) {
  // The singleton names the check-ins (a listing finds it without a
  // not-found error for the many people who have none).
  const single = await listRecordsFromPds(pdsEndpoint, did, TRACKER_COLLECTIONS.checkins, { limit: 1 })
  const config = (single?.records || []).find((r) => String(r?.uri || '').endsWith('/self')) || null
  const ids = checkinIds(config)
  if (!config || !ids.length) return { upTo, index: null }
  const pages = await Promise.all(
    ids.map((id) =>
      listRecordsFromPds(pdsEndpoint, did, TRACKER_COLLECTIONS.checkin, { cursor: occurrenceCursor(id, upTo), limit: PAGE })
        .then((page) => pageFor(id, page?.records || []))
        .catch(() => []),
    ),
  )
  const records = pages.flat()
  return { upTo, index: records.length ? occurrenceIndex(records, config) : null }
}

function ensure(did, upTo) {
  const held = cache.get(did)
  if (held && held.upTo >= upTo) return
  if (inflight.has(did)) return
  const p = readAuthor(did, upTo)
    .then((res) => {
      cache.set(did, res)
      bump()
    })
    .catch(() => {
      // Asked again on the next change (offline, a host that didn't answer).
    })
    .finally(() => inflight.delete(did))
  inflight.set(did, p)
}

export function useFriendsOccurrences(items = [], { viewerDid = null, enabled = true } = {}) {
  const [, setTick] = useState(version)
  useEffect(() => {
    const l = () => setTick(version)
    listeners.add(l)
    return () => listeners.delete(l)
  }, [])

  const wanted = useMemo(() => {
    if (!enabled) return ''
    const m = authorsToRead(items, { viewerDid, timeOf: itemTime })
    return [...m.entries()]
      .slice(0, MAX_AUTHORS)
      .map(([did, day]) => `${did}=${day}`)
      .sort()
      .join(' ')
  }, [items, viewerDid, enabled])

  useEffect(() => {
    for (const pair of wanted ? wanted.split(' ') : []) {
      const at = pair.lastIndexOf('=')
      ensure(pair.slice(0, at), pair.slice(at + 1))
    }
  }, [wanted])

  // A new function whenever a read lands, so the caller's clustering re-runs.
  return useMemo(
    () => (item) => {
      if (!item?.actorDid || item.actorDid === viewerDid) return null
      const held = cache.get(item.actorDid)
      return held?.index ? held.index(item) : null
    },
    // `version` moves when a read lands; `wanted` when the authors do.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [viewerDid, wanted, version],
  )
}

export default useFriendsOccurrences

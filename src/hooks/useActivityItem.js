import { useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { getProfiles } from '../services/bskyService.js'
import { TRACKER_COLLECTIONS, buildAtUri } from '../services/trackerService.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { myFeedItems, feedItemFromRecords } from '../utils/feedItem.js'

const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/

/**
 * The feed item behind an activity permalink (`/activity/:did/:rkey`).
 * Salvaged from `ActivityDetailSheet` (data-map §7.2).
 *
 * - `given` (the row the app opened it from) is used as it is.
 * - Your own entry comes from the offline-first store, so it reads offline,
 *   unlisted ones included (it is your thread).
 * - Anyone else's is read cold off their PDS: the entry, then its tracker
 *   (name, colour, engagement gate) and their Bluesky profile, all public
 *   reads that need no AppView.
 *
 * `totalOf` is passed through to `myFeedItems` for your own item's running
 * total. Returns `{ uri, item, loading }`: `uri` is the entry's at-uri (the
 * thread loads by it either way) and `item` stays null until something lands.
 */
export function useActivityItem(did, rkey, { given = null, uri: givenUri = null, totalOf = null } = {}) {
  const { session } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  const uri = givenUri || (did && rkey ? buildAtUri(did, TRACKER_COLLECTIONS.entry, rkey) : null)

  const mineItem = useMemo(() => {
    if (given || !session?.did || did !== session.did || !uri) return null
    for (const t of trackers) {
      const list = entriesByTracker[t.uri] || []
      if (!list.some((e) => e.uri === uri)) continue
      const items = myFeedItems([t], { [t.uri]: list }, {
        did: session.did,
        handle: session.handle,
        totalOf,
        includeUnlisted: true,
      })
      return items.find((it) => it.uri === uri) || null
    }
    return null
  }, [given, session?.did, session?.handle, did, uri, trackers, entriesByTracker, totalOf])

  const [fetched, setFetched] = useState(null)
  const [loading, setLoading] = useState(false)
  useEffect(() => {
    if (given || mineItem || !did || !rkey) {
      setLoading(false)
      return undefined
    }
    let alive = true
    setLoading(true)
    ;(async () => {
      try {
        const entry = await getRecordFromPds(did, TRACKER_COLLECTIONS.entry, rkey)
        const m = PUBLIC_URI.exec(entry?.value?.tracker || '')
        const [track, profiles] = await Promise.all([
          m ? getRecordFromPds(m[1], m[2], m[3]).catch(() => null) : null,
          getProfiles([did]).catch(() => new Map()),
        ])
        if (!alive) return
        setFetched(feedItemFromRecords(entry, track, profiles.get(did) || null, { did, rkey }))
      } catch {
        /* the head stays plain; the thread still loads by uri */
      } finally {
        if (alive) setLoading(false)
      }
    })()
    return () => {
      alive = false
    }
  }, [given, mineItem, did, rkey])

  return { uri, item: given || mineItem || fetched, loading }
}

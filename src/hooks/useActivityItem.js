import { useCallback, useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { getProfiles } from '../services/bskyService.js'
import { TRACKER_COLLECTIONS, buildAtUri } from '../services/trackerService.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { myFeedItems, feedItemFromRecords } from '../utils/feedItem.js'
import { remoteReadFailure } from '../utils/trackerPage.js'

const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/

/**
 * The feed item behind an activity permalink (`/activity/:did/:rkey`).
 * Salvaged from `ActivityDetailSheet` (data-map §7.2).
 *
 * - `given` (the row the app opened it from) is used as it is.
 * - Your own entry comes from the offline-first store, so it reads offline,
 *   unlisted ones included (it is your thread).
 * - Anyone else's is read cold off their PDS: the entry, with their Bluesky
 *   profile beside it, then its tracker (name, colour, engagement gate), all
 *   public reads that need no AppView.
 *
 * `totalOf` is passed through to `myFeedItems` for your own item's running
 * total. Returns `{ uri, item, loading, failed, busy, retry }`: `uri` is the
 * entry's at-uri (the thread loads by it either way) and `item` stays null
 * until something lands. A cold read that came back without it is one of
 * two answers (utils/trackerPage.js#remoteReadFailure, as useRemoteRecord):
 * no such record or account (`failed` false: it is gone), or no answer at
 * all, a network or server error (`failed`), which `retry()` reads again
 * (`busy` while it does, the failed state kept so its Try again keeps
 * focus) and which is read again on its own once the device is back
 * online.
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

  // The cold read, tagged with the entry it was made for, so a page reused
  // for another entry never shows the last one's; until it answers for this
  // entry the page is loading (never a moment of "gone" before the read).
  const reads = !given && !mineItem && !!did && !!rkey
  const key = `${did || ''}|${rkey || ''}`
  const [cold, setCold] = useState({ key: '', item: null, failed: false })
  const [inFlight, setInFlight] = useState(false)
  const [nonce, setNonce] = useState(0)
  useEffect(() => {
    if (!reads) return undefined
    let alive = true
    setInFlight(true)
    ;(async () => {
      try {
        // Whose it is the address says, so that is asked beside the entry (it never throws).
        const who = getProfiles([did], { fresh: nonce > 0 })
        const entry = await getRecordFromPds(did, TRACKER_COLLECTIONS.entry, rkey)
        const m = PUBLIC_URI.exec(entry?.value?.tracker || '')
        const [track, profiles] = await Promise.all([m ? getRecordFromPds(m[1], m[2], m[3]).catch(() => null) : null, who])
        if (!alive) return
        setCold({ key, item: feedItemFromRecords(entry, track, profiles.get(did) || null, { did, rkey }), failed: false })
      } catch (e) {
        // The head stays plain; the thread still loads by uri. An answer of
        // no is gone; no answer is a retry.
        if (alive) setCold((c) => (c.key === key && c.item ? c : { key, item: null, failed: remoteReadFailure(e) === 'failed' }))
      } finally {
        if (alive) setInFlight(false)
      }
    })()
    return () => {
      alive = false
    }
    // key names did and rkey
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [reads, key, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])

  const answered = cold.key === key
  const fetched = answered ? cold.item : null
  const failed = reads && answered && !fetched && cold.failed
  // Back online after a read that didn't answer: read it again.
  const online = useOnline()
  useEffect(() => {
    if (online !== false && failed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  return { uri, item: given || mineItem || fetched, loading: reads && !answered, failed, busy: failed && inFlight, retry }
}

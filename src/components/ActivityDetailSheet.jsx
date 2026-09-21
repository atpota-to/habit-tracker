import { useEffect, useMemo, useState } from 'react'
import { useLocation, useParams } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import FeedInspector from './FeedInspector.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useTrackers } from '../state/trackerStore.js'
import { getProfiles } from '../services/bskyService.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { inputMethodOf } from '../constants/kinds.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { recordUri, splitAtUri } from '../utils/sheetRoutes.js'
import { myFeedItems, trackOf } from '../utils/feedTimeline.js'

// THE THREAD — MULTITRACK §H "Activity detail": the page at
// /activity/:did/:rkey, opened from a mark on the Sessions screen, a feed
// card or a notification. Back returns to Sessions.
//
// The body is the same inspector block the desktop feed shows in its
// right-hand column (who and what, the figure, the words, who noted it), then
// the replies as lines and a reply Jot. The block carries its own gutter, so
// the page is flush.
//
// The path names the entry by its owner's DID and its rkey (utils/
// sheetRoutes.js); the collection is always the entry collection, so the
// at-uri rebuilds from the two. An in-app open also hands over the uri it was
// pressed on and the feed row itself, which paints the head without a
// round-trip. Opened cold, the mark is read back from where it lives — your
// own from the offline-first store, anyone else's from their PDS — and the
// head reads "This mark" until it arrives; the thread loads by uri either way.
export default function ActivityDetailSheet() {
  const { did, rkey } = useParams()
  const hint = useLocation().state?.hint
  const close = useClosePage('/feed')
  const { session } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()

  const hinted = hint?.type === 'activity' ? hint : null
  const uri = hinted?.uri || recordUri(did, TRACKER_COLLECTIONS.entry, rkey)
  const given = hinted?.item || null

  // Your own mark, from the store (so it also reads offline).
  const mineItem = useMemo(() => {
    if (given || !session?.did || did !== session.did) return null
    for (const t of trackers) {
      const list = entriesByTracker[t.uri] || []
      if (!list.some((e) => e.uri === uri)) continue
      const items = myFeedItems([t], { [t.uri]: list }, { did: session.did, handle: session.handle })
      return items.find((it) => it.uri === uri) || null
    }
    return null
  }, [given, session?.did, session?.handle, did, uri, trackers, entriesByTracker])

  // Anyone else's: the entry, then its track (the name, the tape label, the
  // engagement gate), then the handle — public reads, no AppView needed.
  const [fetched, setFetched] = useState(null)
  useEffect(() => {
    if (given || mineItem || !did || !rkey) return undefined
    let alive = true
    ;(async () => {
      try {
        const entry = await getRecordFromPds(did, TRACKER_COLLECTIONS.entry, rkey)
        const ev = entry?.value || {}
        const ref = splitAtUri(ev.tracker)
        const [track, profiles] = await Promise.all([
          ref ? getRecordFromPds(ref.did, ref.collection, ref.rkey).catch(() => null) : null,
          getProfiles([did]).catch(() => new Map()),
        ])
        if (!alive) return
        const tv = track?.value || {}
        const p = profiles.get(did) || {}
        setFetched({
          id: entry.uri,
          uri: entry.uri,
          actorDid: did,
          actorHandle: p.handle || null,
          actorName: p.displayName || p.handle || null,
          actorAvatar: p.avatar || '',
          trackerUri: ev.tracker || null,
          engagement: tv.engagement || null,
          substrate: ev.trackerKind || 'number',
          inputMethod: inputMethodOf({ value: tv }),
          name: tv.name || 'a tracker',
          icon: tv.icon || '',
          color: tv.color || '',
          unit: tv.unit || '',
          scale: tv.scale || 0,
          date: ev.date,
          value: ev.value,
          title: ev.title || '',
          note: ev.note || '',
          choice: ev.choice || '',
          fields: ev.fields || null,
          startedAt: ev.startedAt || null,
          endedAt: ev.endedAt || null,
          images: ev.images || [],
          createdAt: ev.createdAt || null,
          type: 'entry',
          rkey,
        })
      } catch {
        /* the head stays plain; the thread still loads by uri */
      }
    })()
    return () => {
      alive = false
    }
  }, [given, mineItem, did, rkey])

  const item = given || mineItem || fetched

  return (
    <PageFrame title={item ? trackOf(item) : 'Mark'} back="Sessions" onClose={close} flush>
      <FeedInspector uri={uri} item={item} onClose={close} head="Selected mark" />
    </PageFrame>
  )
}

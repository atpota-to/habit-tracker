// useYouFeed(own, { now }): your own check-ins on You, as the cards someone
// else sees on your profile.
//
//   const own = useOwnItems(true)            // hooks/useFriendsFeed
//   const feed = useYouFeed(own, { now })
//   { cards, hasMore, loadMore, failed, refreshing, refresh }
//
// - The cards are the store's: your public entries, whole, at once and
//   offline, and none of them wait for the AppView. A card's check-in comes
//   from your public check-ins (a private one groups nothing here, D-50).
// - The AppView adds the likes and replies, and an entry logged on another
//   device since this one last read the account. Its rows of what you deleted
//   here or took off your profile yield to the store (feedItem.js#ownRowGone).
// - They are shown by how many there are, not by how long ago
//   (utils/friendsFeed.js#ownWindow); Show older reads the store, so it works
//   offline, and asks the AppView for the next page's counts beside it.
// - `failed`: the AppView answered its first page with an error, so the cards
//   have no figures; `refresh` asks again.
import { useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useFeed } from './useFeed.js'
import { markAppViewLive } from './useFriendsAppView.js'
import { isFollowing, useTrackers } from '../state/trackerStore.js'
import { useDeletedHere } from '../state/deletedHere.js'
import { supabase } from '../services/supabase.js'
import { ownRowGone } from '../utils/feedItem.js'
import { publicOccurrences } from '../utils/privateCheckins.js'
import { OWN_PAGE, cardGate, cardWords, clusterItems, decorateAppItem, occurrenceIndex, ownWindow } from '../utils/friendsFeed.js'

export function useYouFeed(own, { now = new Date() } = {}) {
  const { session } = useAuth()
  const did = session?.did || null
  const { trackers, entriesByTracker, checkinRecords, checkinSetup } = useTrackers()
  const gone = useDeletedHere()
  const feed = useFeed(supabase ? 'own' : 'none')
  const [want, setWant] = useState(OWN_PAGE)
  const anything = feed.items.length > 0
  useEffect(() => {
    if (anything) markAppViewLive()
  }, [anything])

  const { items, older } = useMemo(() => {
    const mine = { did, trackers: new Map((trackers || []).map((t) => [t.uri, t])), entriesByTracker, gone }
    const app = feed.items.filter((i) => !ownRowGone(i, mine)).map(decorateAppItem)
    return ownWindow(app, own, want)
  }, [feed.items, own, want, did, trackers, entriesByTracker, gone])

  const occurrenceOf = useMemo(() => occurrenceIndex(publicOccurrences(checkinRecords), checkinSetup), [checkinRecords, checkinSetup])
  // A card keeps the lead it was first shown with as Show older adds to it.
  const leads = useRef(new Set())
  const clustered = useMemo(() => clusterItems(items, { occurrenceOf, leads: leads.current }), [items, occurrenceOf])
  useEffect(() => {
    for (const c of clustered) if (c.lead?.uri) leads.current.add(c.lead.uri)
  }, [clustered])
  const cards = useMemo(
    () => clustered.filter((c) => cardWords(c, now).shown).map((c) => ({ ...c, gate: cardGate(c, { viewerDid: did, follows: isFollowing }) })),
    [clustered, did, now],
  )

  return {
    cards,
    hasMore: older,
    loadMore: () => {
      setWant((n) => n + OWN_PAGE)
      if (feed.hasMore) feed.loadMore()
    },
    failed: feed.failed,
    refreshing: feed.settled && feed.loading,
    refresh: feed.refresh,
  }
}

export default useYouFeed

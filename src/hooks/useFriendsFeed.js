// useFriendsFeed(scope, { now }): the Friends feed (P5.1, D11, DD5) as cards,
// one per person per check-in session (utils/friendsFeed.js).
//
//   const feed = useFriendsFeed('following')   // 'following' | 'all'
//   { cards, loading, settled, failed, refreshing, loadingMore, hasMore,
//     moreFailed, moreNeedsNet, loadMore, configured, live, followingCount,
//     ownOnly, newest, others, online, refresh }
//
// - `settled` is false until the scope's first AppView read has come back
//   (`loading` is the same thing, kept for callers): until then the screen
//   shows its loading state, not your own cards alone with "Only your own
//   check-ins show here so far", which would be a guess. A refresh later
//   (pull to refresh, a new follow) keeps the cards it has. `failed`: the
//   AppView answered that read with an error (useFeed#failed), which is not
//   the same as nothing to show; `moreFailed`, the same for the last older
//   page (Show older stays, to try it again).
//
// - Following and All read the AppView through hooks/useFeed (paged by
//   `indexedAt`, your blocks and follows in the key). It degrades to empty
//   while the AppView is dark (data-map §3.2).
// - All also holds your own public entries from the store (data-map §6.9),
//   so what you just logged shows at once, offline too, with the check-in
//   that asked for it. Without the AppView they are all there is (`ownOnly`).
//   They are windowed to the AppView's pages, else to the last 7 days, and
//   "Show older" reaches back a week at a time.
// - A card keeps the lead it was first shown with (its like target and
//   thread), whatever "Show older" or a refresh adds to it.
// - Blocked accounts never appear, either way round (the service drops them;
//   your local blocks are dropped here too, for a block not yet indexed).
// - The engagement gate per card: a tracker that only lets people its owner
//   follows respond needs the owner-to-viewer edge, read once per owner from
//   the AppView (unknown denies, data-map §2.15).
// - `live` is true once any AppView read this session came back with
//   something (hooks/useFriendsAppView), so an empty Following tells
//   "nothing yet" from "not on yet" only as far as it honestly can
//   (data-map §3.1).
// - Someone else's items take the words their tracker's public record gives
//   (a counter's daily target, "Water 8 of 8"; `decorateAppItem`).
// - A card with nothing worth showing (only a recorded "No" on a yes/no) is
//   left out, so nobody is invited to like a "No".
// - Everyone's cards name the check-in they were answered in ("Evening
//   check-in · 8:12 PM"): yours from the store's occurrence records, anyone
//   else's from theirs, read off their PDS (hooks/useFriendsOccurrences);
//   until those land, or for someone with no check-ins, a card groups by
//   time ("Run · 8:12 PM").
// - The index's rows of your own entries yield to the store: one you deleted
//   here, or took off your profile (or whose tracker you did), leaves at
//   once, though the index answers with it until it has heard
//   (utils/feedItem.js#ownRowGone over state/deletedHere.js). Undo puts it back.
// - `newest`: when the newest thing on the cards was logged (ms, or null), and
//   `others`: whether anyone else's card is among them. Friends opens on All by
//   the first and says so by the second (hooks/useFriendsScope).
// - `refresh()` reads the first page again (pull to refresh).
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useFeed } from './useFeed.js'
import { getDefaultEngagement, isFollowing, spaceOf, useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { supabase } from '../services/supabase.js'
import { loadRelationship } from '../services/feedService.js'
import { TRACKER_COLLECTIONS, buildAtUri } from '../services/trackerService.js'
import { useDeletedHere } from '../state/deletedHere.js'
import { myFeedItems, ownRowGone } from '../utils/feedItem.js'
import { publicOccurrences } from '../utils/privateCheckins.js'
import { effectiveProfile } from '../utils/profile.js'
import { cardGate, cardWords, clusterItems, decorateAppItem, decorateOwnItem, itemTime, mergeOwnItems, occurrenceIndex } from '../utils/friendsFeed.js'
import { itemsShown } from '../utils/moderator.js'
import { useModerator } from './useModerator.js'
import { markAppViewLive, useFriendsAppView } from './useFriendsAppView.js'
import { useFriendsOccurrences } from './useFriendsOccurrences.js'
import { useOwnGraph } from './useOwnRecords.js'

const DAY = 86400000
/** How far back your own entries reach before "Show older" (days). */
export const OWN_DAYS = 7

const edges = new Map() // `${viewer} ${owner}` → true | false | null
const edgeWaits = new Map()

function readEdge(viewer, owner) {
  const key = `${viewer} ${owner}`
  if (edges.has(key)) return Promise.resolve(edges.get(key))
  if (edgeWaits.has(key)) return edgeWaits.get(key)
  const p = loadRelationship(viewer, owner)
    .then((r) => {
      const v = r?.ownerFollowsViewer ?? null
      // An unknown edge (the AppView dark) is asked again on the next visit.
      if (v !== null) edges.set(key, v)
      return v
    })
    .catch(() => null)
    .finally(() => edgeWaits.delete(key))
  edgeWaits.set(key, p)
  return p
}

/** Your own feed items, decorated with what the store knows, their URIs filled in. */
export function useOwnItems(enabled) {
  const { session } = useAuth()
  const { trackers, entriesByTracker, profile } = useTrackers()
  const did = session?.did || null
  return useMemo(() => {
    if (!enabled || !did) return []
    const shown = (trackers || []).filter((t) => !spaceOf(t))
    const name = effectiveProfile(profile?.value || null, session).displayName || session?.handle || ''
    const byUri = new Map(shown.map((t) => [t.uri, t]))
    const def = getDefaultEngagement()
    return myFeedItems(shown, entriesByTracker, { did, handle: session?.handle || null })
      .filter((it) => it.type === 'entry')
      .map((it) => {
        // An optimistic entry has no URI until the next load (data-map §1 rule 4).
        const uri = it.entry?.uri || (it.rkey ? buildAtUri(did, TRACKER_COLLECTIONS.entry, it.rkey) : null)
        return decorateOwnItem({ ...it, uri, id: uri || it.id, actorName: name, actorAvatar: session?.avatar || '' }, byUri.get(it.trackerUri), def)
      })
      .filter((it) => it.uri)
    // `session` fields are read through did and handle.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [enabled, did, session?.handle, session?.displayName, session?.avatar, trackers, entriesByTracker, profile])
}

export function useFriendsFeed(scope = 'following', { now = new Date() } = {}) {
  const { session } = useAuth()
  const viewer = session?.did || null
  const { checkinSetup, checkinRecords, graph, trackers, entriesByTracker } = useTrackers()
  const gone = useDeletedHere()
  const online = useOnline()
  const configured = !!supabase
  const all = scope === 'all'
  const active = scope === 'all' || scope === 'following'
  const readKey = configured && active ? (all ? 'global' : 'following') : 'none'
  const feed = useFeed(readKey)
  const av = useFriendsAppView()
  const ownState = useOwnGraph('follow')
  // The scope's first read has come back (useFeed#settled): until then the
  // page shows its loading state (a switch of scope starts over).
  const settled = readKey === 'none' || feed.settled
  const anything = (feed.items || []).length > 0
  useEffect(() => {
    if (anything) markAppViewLive()
  }, [anything])

  const own = useOwnItems(all)
  const [ownDays, setOwnDays] = useState(OWN_DAYS)
  useEffect(() => setOwnDays(OWN_DAYS), [scope])

  const nowMs = now.getTime()
  const blocked = graph.allBlocks
  const staff = useModerator()
  // What this device knows of your own entries, for the index's rows of them.
  const mine = useMemo(() => ({ did: viewer, trackers: new Map((trackers || []).map((t) => [t.uri, t])), entriesByTracker, gone }), [viewer, trackers, entriesByTracker, gone])

  const { items, ownOlder } = useMemo(() => {
    // A page held from the scope before is not this scope's.
    // A moderator's own actions leave the feed as they are done (D-66).
    const rows = (feed.items || []).filter((i) => !blocked.has(i.actorDid) && !ownRowGone(i, mine))
    const app = settled ? itemsShown(rows, staff.index, { viewerDid: viewer }).map(decorateAppItem) : []
    if (!all) return { items: app, ownOlder: false }
    // Your own entries reach as far back as the AppView's pages do (so no gap
    // opens between them), else the last `ownDays` days.
    const appOldest = app.length ? Math.min(...app.map((i) => itemTime(i) ?? nowMs)) : null
    const floor = nowMs - ownDays * DAY
    const cutoff = feed.hasMore && appOldest != null ? appOldest : Math.min(floor, appOldest ?? floor)
    const shown = own.filter((i) => (itemTime(i) ?? 0) >= cutoff)
    return { items: mergeOwnItems(app, shown), ownOlder: !feed.hasMore && own.some((i) => (itemTime(i) ?? 0) < cutoff) }
  }, [feed.items, feed.hasMore, blocked, all, own, ownDays, nowMs, settled, mine, staff.index, viewer])

  // Other people's check-ins, off their own PDSes (the AppView has none).
  const theirs = useFriendsOccurrences(items, { viewerDid: viewer, enabled: settled })
  const occurrenceOf = useMemo(() => {
    // A private check-in groups nothing here: the card is a public one's (D-50).
    const idx = occurrenceIndex(publicOccurrences(checkinRecords), checkinSetup)
    return (item) => (viewer && item.actorDid === viewer ? idx(item) : theirs(item))
  }, [checkinRecords, checkinSetup, viewer, theirs])

  // The leads already shown keep their cards (utils/friendsFeed.js): Show
  // older or a refresh never moves a card's like target or its thread.
  const leads = useRef(new Set())
  const clustered = useMemo(() => clusterItems(items, { occurrenceOf, leads: leads.current }), [items, occurrenceOf])
  useEffect(() => {
    for (const c of clustered) if (c.lead?.uri) leads.current.add(c.lead.uri)
  }, [clustered])

  // The owner-to-viewer edges the gates need, read once per owner.
  const needEdge = useMemo(() => {
    const out = new Set()
    for (const c of clustered) {
      if (!viewer || !c.actorDid || c.actorDid === viewer) continue
      if (cardGate(c, { viewerDid: viewer, follows: isFollowing }).needsEdge) out.add(c.actorDid)
    }
    return [...out].sort().join(',')
    // graph changes the gate's local half
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [clustered, viewer, graph])
  const [edgeTick, setEdgeTick] = useState(0)
  useEffect(() => {
    if (!viewer || !needEdge || !configured) return undefined
    let alive = true
    Promise.all(needEdge.split(',').map((o) => readEdge(viewer, o))).then(() => alive && setEdgeTick((n) => n + 1))
    return () => {
      alive = false
    }
  }, [viewer, needEdge, configured])

  const cards = useMemo(
    () =>
      clustered
        .filter((c) => cardWords(c, now).shown)
        .map((c) => {
          const edge = viewer && c.actorDid ? (edges.has(`${viewer} ${c.actorDid}`) ? edges.get(`${viewer} ${c.actorDid}`) : null) : null
          return { ...c, gate: cardGate(c, { viewerDid: viewer, follows: isFollowing, edge, own: ownState }) }
        }),
    // edgeTick re-reads the edge cache; graph re-runs the local half; the
    // minute (nowMs) only matters to `shown` through the card's words.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [clustered, viewer, edgeTick, graph, ownState],
  )

  const loadMore = () => {
    if (feed.hasMore) return feed.loadMore()
    if (ownOlder) setOwnDays((d) => d + OWN_DAYS)
    return undefined
  }

  const { refresh: refetch } = feed
  const refresh = useCallback(() => (configured && active ? refetch() : Promise.resolve()), [configured, active, refetch])

  return {
    cards,
    // Only the first read: a refresh keeps the cards it has.
    loading: !settled,
    settled,
    // A read of the first page again (Try again, pull to refresh) after the first.
    refreshing: settled && !!feed.loading,
    loadingMore: feed.loadingMore,
    moreFailed: settled && !!feed.moreFailed,
    hasMore: settled && ((configured && feed.hasMore) || ownOlder),
    // The next older page is the AppView's (else your own, which reads offline).
    moreNeedsNet: settled && configured && !!feed.hasMore,
    loadMore,
    configured,
    live: av.live,
    followingCount: configured ? feed.followingCount : graph.follows.length,
    // Not while the AppView's first read is still out: an empty page so far
    // is not "only yours".
    ownOnly: all && settled && !feed.failed && (!configured || !(feed.items || []).length),
    failed: settled && !!feed.failed,
    newest: cards.length ? Math.max(...cards.map((c) => c.newest)) : null,
    others: cards.some((c) => c.actorDid !== viewer),
    online: online !== false,
    refresh,
  }
}

export default useFriendsFeed

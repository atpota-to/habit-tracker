import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useAvatarUrl } from './useAvatarUrl.js'
import { useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { getProfiles } from '../services/bskyService.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import {
  loadFollowCounts,
  loadFollowingDids,
  loadFollowerDids,
  loadUserFeed,
  loadPublicTrackers,
  loadSupporterSet,
} from '../services/feedService.js'
import { loadAccountHere } from '../services/friendsService.js'
import { supabase } from '../services/supabase.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { effectiveProfile } from '../utils/profile.js'
import { ownBlockRead } from './useOwnRecords.js'

/** Activity items per page on a profile. */
export const PROFILE_FEED_PAGE = 30

/** How long a page waits for their host to say whether they are here. */
const HERE_WAIT_MS = 2500

const EMPTY = {
  profile: null,
  counts: { followers: 0, following: 0 },
  supporter: false,
  feed: [],
  feedMore: false,
  publicTrackers: [],
  followerDids: [],
  followingDids: [],
  failed: { counts: false, feed: false, trackers: false, people: false },
}

/**
 * Someone's public profile: everything a profile page reads about one DID.
 * Salvaged from `UserProfileBody` (data-map §7.2).
 *
 * - Seven reads in parallel when `did` (or `active`) changes: the Bluesky
 *   profile, follow counts, the supporter flag, their first page of public
 *   activity, their public trackers, and their followers and following DIDs.
 *   `actor` (what the opener already knew: `{ handle, displayName, avatar }`)
 *   paints the head until the profile read lands.
 * - Their custom profile record (`app.ethogram.profile`, rkey `self`) is
 *   read off their PDS; yours comes from the store. It wins field by field
 *   over Bluesky (`effective`, from `utils/profile.js#effectiveProfile`).
 * - `loadOlder()` pages their activity by `indexedAt`, dropping repeats. A
 *   page that didn't come back keeps `feedMore` and sets `olderFailed`, so
 *   the page can say so and offer it again.
 * - `failed` says which AppView reads came back with an error (`counts`,
 *   `feed`, `trackers`, `people`), which is not the same as nothing to show;
 *   `retry()` reads them all again, and so does coming back online.
 * - The count rules: followers is the larger of the AppView count and the
 *   follower list; following is your local follows for yourself, else the
 *   larger of the count and the list. While the AppView is dark a count is
 *   not known (`countsKnown`), except your own following count, so a screen
 *   shows "not available yet" rather than a false 0.
 * - Whether they have ever kept anything of this app's (D-56) is their own
 *   host's word (`friendsService.loadAccountHere`): `here` is true, false,
 *   or null while it hasn't said and when it couldn't (never read as not
 *   here). `hereAsked` turns true with the answer, or after 2.5 s without
 *   one, so a page holds an empty state no longer than that for it; a late
 *   answer still counts. You are always here. `askHere: false` leaves it
 *   unasked (a list of their followers never says it).
 *
 * `active: false` holds the reads (a page not yet shown). Returns `{ isMe,
 * blocked, loading, profile, customProfile, effective, name, handle,
 * avatarUrl, followerCount, followingCount, countsKnown, supporter, feed,
 * feedMore, loadOlder, olderFailed, publicTrackers, followerDids,
 * followingDids, failed, retry, here, hereAsked }`.
 */
export function useUserProfile(did, { actor = null, active = true, askHere = true } = {}) {
  const { session } = useAuth()
  const { graph, profile: myProfile } = useTrackers()
  const viewerDid = session?.did || null
  const isMe = !!did && did === viewerDid
  const blocked = !!did && !isMe && graph.allBlocks.has(did)

  const [data, setData] = useState(EMPTY)
  const [loading, setLoading] = useState(false)
  const [customProfile, setCustomProfile] = useState(null)
  const [olderFailed, setOlderFailed] = useState(false)
  const [nonce, setNonce] = useState(0)
  const readFor = useRef(null)

  useEffect(() => {
    if (!active || !did) return undefined
    let alive = true
    // A retry of the same person keeps what it has on screen until the reads land.
    if (readFor.current !== did) setData({ ...EMPTY, profile: actor || null })
    readFor.current = did
    setOlderFailed(false)
    setLoading(true)
    const failed = { counts: false, feed: false, trackers: false, people: false }
    const heard = (k) => ({
      onError: () => {
        failed[k] = true
      },
    })
    Promise.all([
      getProfiles([did], { fresh: nonce > 0 }),
      loadFollowCounts(did, heard('counts')),
      loadSupporterSet([did]),
      loadUserFeed({ did, viewerDid, ...ownBlockRead(), limit: PROFILE_FEED_PAGE, ...heard('feed') }),
      loadPublicTrackers(did, 30, heard('trackers')),
      loadFollowerDids(did, 200, heard('people')),
      loadFollowingDids(did, heard('people')),
    ]).then(([profiles, counts, supporters, items, pub, followers, following]) => {
      if (!alive) return
      setData({
        profile: profiles.get(did) || actor || null,
        counts,
        supporter: supporters.has(did),
        feed: items,
        feedMore: items.length === PROFILE_FEED_PAGE,
        publicTrackers: pub,
        followerDids: followers,
        followingDids: following,
        failed,
      })
      setLoading(false)
    })
    return () => {
      alive = false
    }
    // `actor` only seeds the head; a new object for the same person must not refetch.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [active, did, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  // Back online after a read that failed: read them again.
  const online = useOnline()
  const anyFailed = Object.values(data.failed).some(Boolean)
  useEffect(() => {
    if (online !== false && anyFailed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  // Yours is in the store (read below, so it paints at once); anyone else's
  // is read off their PDS.
  useEffect(() => {
    if (!active || !did || isMe) return undefined
    let alive = true
    setCustomProfile(null)
    getRecordFromPds(did, TRACKER_COLLECTIONS.profile, 'self')
      .then((r) => alive && setCustomProfile(r?.value || null))
      .catch(() => {})
    return () => {
      alive = false
    }
  }, [active, did, isMe])
  const custom = isMe ? myProfile?.value || null : customProfile

  // Whether they are here, from their own host (D-56). A retry asks again.
  const [here, setHere] = useState({ did: null, is: null })
  useEffect(() => {
    if (!active || !did || isMe || !askHere) return undefined
    let alive = true
    const giveUp = setTimeout(() => alive && setHere((h) => (h.did === did ? h : { did, is: null })), HERE_WAIT_MS)
    loadAccountHere(did).then((is) => {
      clearTimeout(giveUp)
      // A retry that got no answer keeps the one it had.
      if (alive) setHere((h) => (is === null && h.did === did ? h : { did, is }))
    })
    return () => {
      alive = false
      clearTimeout(giveUp)
    }
  }, [active, did, isMe, askHere, nonce])

  const loadOlder = useCallback(async () => {
    const cursor = data.feed[data.feed.length - 1]?.indexedAt
    if (!cursor || !did) return
    let failedPage = false
    const page = await loadUserFeed({
      did,
      viewerDid,
      ...ownBlockRead(),
      limit: PROFILE_FEED_PAGE,
      before: cursor,
      onError: () => {
        failedPage = true
      },
    })
    // A page that didn't come back keeps Show older, to try it again.
    setOlderFailed(failedPage)
    if (failedPage) return
    setData((prev) => {
      const seen = new Set(prev.feed.map((i) => i.id))
      return { ...prev, feed: [...prev.feed, ...page.filter((i) => !seen.has(i.id))], feedMore: page.length === PROFILE_FEED_PAGE }
    })
  }, [data.feed, did, viewerDid])

  const { profile } = data
  const effective = effectiveProfile(custom, {
    handle: profile?.handle,
    displayName: profile?.displayName,
    avatar: profile?.avatar,
    description: profile?.description,
  })
  const name = effective.displayName || (did ? `${did.slice(0, 18)}…` : '')
  // Your own handle is in the session, so your public page still names you
  // while the AppView (and its profile read) is dark.
  const handle = profile?.handle || actor?.handle || (isMe ? session?.handle : '') || ''
  const avatarUrl = useAvatarUrl(did, effective.avatarBlob, effective.bskyAvatarUrl)
  const dark = !supabase
  const followingCount = isMe ? graph.follows.length : Math.max(data.counts.following, data.followingDids.length)
  const followerCount = Math.max(data.counts.followers, data.followerDids.length)

  return {
    isMe,
    blocked,
    loading,
    profile,
    customProfile: custom,
    effective,
    name,
    handle,
    avatarUrl,
    followerCount,
    followingCount,
    // Not known until the reads land, so a loading page never prints a false
    // 0; nor after a read that failed, which answers 0 too.
    countsKnown: {
      followers: !dark && !loading && !data.failed.counts && !data.failed.people,
      following: isMe || (!dark && !loading && !data.failed.counts && !data.failed.people),
    },
    supporter: data.supporter,
    feed: data.feed,
    feedMore: data.feedMore,
    loadOlder,
    olderFailed,
    publicTrackers: data.publicTrackers,
    followerDids: data.followerDids,
    followingDids: data.followingDids,
    failed: data.failed,
    retry,
    here: isMe ? true : here.did === did ? here.is : null,
    hereAsked: isMe || here.did === did,
  }
}

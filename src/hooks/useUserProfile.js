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
import { useChallengeBlocks } from './useChallengeBlocks.js'
import { ownBlockRead } from './useOwnRecords.js'

/** Activity items per page on a profile. */
export const PROFILE_FEED_PAGE = 30

/**
 * How long the head waits for the profile they keep in their own account, when
 * their host is slow, before it goes by Bluesky's alone.
 */
export const OWN_PROFILE_MS = 1000

/** How long a page waits for their host to say whether they are here. */
const HERE_WAIT_MS = 2500

const NO_COUNTS = { followers: 0, following: 0, any: false, supporter: false }
const NO_FEED = { items: [], more: false }
const NO_PEOPLE = { followers: [], following: [] }
const NONE = []

/**
 * One of a profile's reads, which lands when it does and holds up no other:
 * `{ value, landed, waiting, failed, change }`. `read(onError)` runs while `on`,
 * once for each person and each `ask` (what else the answer depends on); `nonce`
 * asks again for one that failed, or for any with `always`. What is on screen
 * stays until the new answer is in. `waiting` from the first render, before the
 * read has begun, so an empty answer is never drawn ahead of it.
 */
function usePart(did, { on, ask = '', nonce, always = false, none }, read) {
  const [state, setState] = useState({ did: null, value: none, landed: false, reading: false, failed: false })
  const have = useRef(null) // the question last answered
  useEffect(() => {
    const question = `${did} ${ask}`
    if (!on || !did) return undefined
    if (!always && have.current === question) {
      // Asked something else and back before that came: what is here answers it.
      setState((prev) => (prev.reading ? { ...prev, reading: false } : prev))
      return undefined
    }
    let alive = true
    let failed = false
    setState((prev) => (prev.did === did ? { ...prev, reading: true } : { did, value: none, landed: false, reading: true, failed: false }))
    read(() => {
      failed = true
    }).then((value) => {
      if (!alive) return
      if (!failed) have.current = question
      // A head read again that brings nothing leaves what it had.
      setState((prev) => ({ did, value: value ?? prev.value, landed: true, reading: false, failed }))
    })
    return () => {
      alive = false
    }
    // `read` is new at each render; what it reads is `did` and `ask`.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [did, on, ask, nonce])
  const change = useCallback((fn) => setState((prev) => (prev.did === did ? { ...prev, value: fn(prev.value) } : prev)), [did])
  const mine = state.did === did ? state : null
  return { value: mine ? mine.value : none, landed: !!mine?.landed, waiting: !mine?.landed || mine.reading, failed: !!mine?.failed, change }
}

/**
 * Someone's public profile: everything a profile page reads about one DID.
 * Salvaged from `UserProfileBody` (data-map §7.2).
 *
 * - Each part is read on its own and shows as it lands (`waiting` and `failed`
 *   name them): the head (`profile`), the `counts` with the supporter flag, and
 *   what `show` names: their `trackers`, and behind them, since it is the next
 *   tab, the first page of their public activity (`feed`, for 'check-ins'); or
 *   one list of people ('followers', 'following'), which then is all that is
 *   read beside the head.
 * - Nothing of theirs is read from the AppView while `open` is false: the page
 *   holds it until the block read has answered, and for good where either of
 *   you blocked the other. Who they are is read at once: a blocked profile
 *   says whose it is.
 * - The head is the Bluesky profile under their custom record
 *   (`app.ethogram.profile`, rkey `self`), read off their PDS (yours comes
 *   from the store), which wins field by field (`effective`, from
 *   `utils/profile.js#effectiveProfile`). `actor` (what the opener already
 *   knew: `{ handle, displayName, avatar }`) paints it until both have
 *   answered, so a name never lands and then changes; a host that takes longer
 *   than OWN_PROFILE_MS is not waited for.
 * - `loadOlder()` reads their activity on from the last item, dropping repeats. A
 *   page that didn't come back keeps `feedMore` and sets `olderFailed`, so
 *   the page can say so and offer it again.
 * - `failed` says which AppView reads came back with an error (`counts`,
 *   `feed`, `trackers`, `people`), which is not the same as nothing to show;
 *   `retry()` reads those and the head again, and so does coming back online.
 * - The count rules: the AppView's figures less the accounts either side of a
 *   block with you, which the lists they open leave out too, and following is
 *   your local follows for yourself. While the AppView is dark a count is
 *   not known (`countsKnown`), except your own following count, so a screen
 *   shows "not available yet" rather than a false 0. `anyone` says whether
 *   anybody follows or is followed at all.
 * - Whether they have ever kept anything of this app's (D-56) is their own
 *   host's word (`friendsService.loadAccountHere`): `here` is true, false,
 *   or null while it hasn't said and when it couldn't (never read as not
 *   here). `hereAsked` turns true with the answer, or after 2.5 s without
 *   one, so a page holds an empty state no longer than that for it; a late
 *   answer still counts. You are always here. `askHere: false` leaves it
 *   unasked (a list of their followers never says it).
 *
 * Returns `{ isMe, blocked, waiting, profile, customProfile, effective, name,
 * handle, avatarUrl, followerCount, followingCount, countsKnown, anyone,
 * supporter, feed, feedMore, loadOlder, olderFailed, publicTrackers,
 * followerDids, followingDids, failed, retry, here, hereAsked }`.
 */
export function useUserProfile(did, { actor = null, open = true, show = 'trackers', askHere = true } = {}) {
  const { session } = useAuth()
  const { graph, profile: myProfile } = useTrackers()
  const viewerDid = session?.did || null
  const isMe = !!did && did === viewerDid
  const blocked = !!did && !isMe && graph.allBlocks.has(did)
  const { blocked: exclude } = useChallengeBlocks(viewerDid)
  const people = show === 'followers' || show === 'following' ? show : null

  const [olderFailed, setOlderFailed] = useState(false)
  const [nonce, setNonce] = useState(0)

  const bluesky = usePart(did, { on: true, nonce, always: true, none: null }, () => getProfiles([did], { fresh: nonce > 0 }).then((m) => m.get(did) || null))
  const own = usePart(did, { on: !isMe, nonce, always: true, none: null }, () =>
    getRecordFromPds(did, TRACKER_COLLECTIONS.profile, 'self').then(
      (r) => r?.value || null,
      () => null,
    ),
  )
  const without = [...exclude].sort()
  const counts = usePart(did, { on: open && !people, ask: without.join(' '), nonce, none: NO_COUNTS }, (onError) =>
    Promise.all([loadFollowCounts(did, { without, onError }), loadSupporterSet([did])]).then(([c, supporters]) => ({ ...c, supporter: supporters.has(did) })),
  )
  const trackers = usePart(did, { on: open && show === 'trackers', nonce, none: NONE }, (onError) => loadPublicTrackers(did, 30, { onError }))
  // Their check-ins once the tiles have been answered, so the next tab opens at once.
  const feed = usePart(did, { on: open && (show === 'check-ins' || (show === 'trackers' && trackers.landed)), nonce, none: NO_FEED }, (onError) =>
    loadUserFeed({ did, viewerDid, ...ownBlockRead(), limit: PROFILE_FEED_PAGE, onError }).then((items) => ({ items, more: items.length === PROFILE_FEED_PAGE })),
  )
  const list = usePart(did, { on: open && !!people, ask: people || '', nonce, none: NO_PEOPLE }, async (onError) => {
    const load = { followers: () => loadFollowerDids(did, 200, { onError }), following: () => loadFollowingDids(did, { onError }) }
    const got = { ...NO_PEOPLE, [people]: await load[people]() }
    // Nobody in it: anyone in the other says the index is there to be believed.
    const other = people === 'followers' ? 'following' : 'followers'
    return got[people].length ? got : { ...got, [other]: await load[other]() }
  })

  const retry = useCallback(() => {
    setOlderFailed(false)
    setNonce((n) => n + 1)
  }, [])
  const failed = { counts: counts.failed, feed: feed.failed, trackers: trackers.failed, people: list.failed }
  // Back online after a read that failed: read them again.
  const online = useOnline()
  const anyFailed = Object.values(failed).some(Boolean)
  useEffect(() => {
    if (online !== false && anyFailed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  const [slowHost, setSlowHost] = useState(null) // whose own record isn't waited for any longer
  useEffect(() => {
    if (!did || isMe) return undefined
    const t = setTimeout(() => setSlowHost(did), OWN_PROFILE_MS)
    return () => clearTimeout(t)
  }, [did, isMe])
  const headIn = bluesky.landed && (isMe || own.landed || slowHost === did)
  // Yours is in the store, so it paints at once.
  const custom = isMe ? myProfile?.value || null : own.value

  // Whether they are here, from their own host (D-56). A retry asks again.
  const [here, setHere] = useState({ did: null, is: null })
  useEffect(() => {
    if (!open || !did || isMe || !askHere) return undefined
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
  }, [open, did, isMe, askHere, nonce])

  const changeFeed = feed.change
  const loadOlder = useCallback(async () => {
    const last = feed.value.items[feed.value.items.length - 1]
    if (!last?.indexedAt || !did) return
    let failedPage = false
    const page = await loadUserFeed({
      did,
      viewerDid,
      ...ownBlockRead(),
      limit: PROFILE_FEED_PAGE,
      before: last,
      onError: () => {
        failedPage = true
      },
    })
    // A page that didn't come back keeps Show older, to try it again.
    setOlderFailed(failedPage)
    if (failedPage) return
    changeFeed((prev) => {
      const seen = new Set(prev.items.map((i) => i.id))
      return { items: [...prev.items, ...page.filter((i) => !seen.has(i.id))], more: page.length === PROFILE_FEED_PAGE }
    })
  }, [feed.value.items, changeFeed, did, viewerDid])

  const profile = (headIn && bluesky.value) || actor || null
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
  const counted = !dark && counts.landed && !counts.failed

  return {
    isMe,
    blocked,
    waiting: { profile: !headIn || bluesky.waiting, counts: counts.waiting, feed: feed.waiting, trackers: trackers.waiting, people: list.waiting },
    profile,
    customProfile: custom,
    effective,
    name,
    handle,
    avatarUrl,
    followerCount: counts.value.followers,
    followingCount: isMe ? graph.follows.length : counts.value.following,
    // Not known until the read lands, so a loading page never prints a false
    // 0; nor after one that failed, which answers 0 too.
    countsKnown: { followers: counted, following: isMe || counted },
    anyone: counts.value.any,
    supporter: counts.value.supporter,
    feed: feed.value.items,
    feedMore: feed.value.more,
    loadOlder,
    olderFailed,
    publicTrackers: trackers.value,
    followerDids: list.value.followers,
    followingDids: list.value.following,
    failed,
    retry,
    here: isMe ? true : here.did === did ? here.is : null,
    hereAsked: isMe || here.did === did,
  }
}

// useHomeFriends(now, did): the people you follow who logged something today,
// for Home's friends strip (D1) and rail card (DD1), with what Home needs to
// say honestly why there is nothing to show (utils/homeModel.js#friendsQuiet).
//
//   { people, configured, following, loading, online, live, failed, retry }
//
// `configured` is `!!supabase`, which means set up, not deployed (data-map
// §3.1): with the consumer dark every read is empty and looks the same as a
// quiet day. So the AppView only counts as `live` once a read in this
// session came back with something (hooks/useFriendsAppView, the app's one
// signal: Home's Following read marks it, and so do the Friends screens');
// until then an empty day is "coming online", never "no one checked in".
// Offline it says so, and coming back online reads again. `failed`: the read
// didn't come back; `retry` reads again. Someone you blocked is left out by
// the store's own blocks, as Friends does: a read that fails keeps the last
// one's people.
import { useEffect, useMemo, useRef } from 'react'
import { useFeed } from './useFeed.js'
import { markAppViewLive, useFriendsAppView } from './useFriendsAppView.js'
import { useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { friendsToday } from '../utils/homeModel.js'

export function useHomeFriends(now, did) {
  const { follows, blocks } = useTrackers()
  const { online } = useSync()
  const following = (follows || []).length
  const { configured, live } = useFriendsAppView()
  const feed = useFeed(configured && following ? 'following' : 'none')
  const read = (feed.items || []).length > 0
  useEffect(() => {
    if (read) markAppViewLive()
  }, [read])
  // Back online: read again (a read made offline came back empty or failed).
  const wasOnline = useRef(online)
  const { refresh } = feed
  useEffect(() => {
    if (wasOnline.current === false && online !== false && configured && following) refresh()
    wasOnline.current = online
  }, [online, configured, following, refresh])
  const items = useMemo(() => {
    const blocked = new Set((blocks || []).map((b) => b.value?.subject).filter(Boolean))
    return (feed.items || []).filter((i) => !blocked.has(i.actorDid))
  }, [feed.items, blocks])
  return {
    people: friendsToday(items, now, did),
    configured,
    following,
    loading: feed.loading,
    online: online !== false,
    live,
    failed: !!feed.failed,
    retry: refresh,
  }
}

export default useHomeFriends

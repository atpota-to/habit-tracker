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
//
// Opened again while the last word on who blocked you still stands, it shows the
// people the last read had today at once and reads again behind them (useFeed's
// `strip`). That nobody had is believed for a few minutes of the same day. Else
// it is loading, as the first time.
import { useEffect, useMemo, useRef } from 'react'
import { useFeed } from './useFeed.js'
import { markAppViewLive, useFriendsAppView } from './useFriendsAppView.js'
import { useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { friendsToday, quietStands } from '../utils/homeModel.js'

export function useHomeFriends(now, did) {
  const { graph } = useTrackers()
  const online = useOnline()
  const following = graph.follows.length
  const { configured, live } = useFriendsAppView()
  const feed = useFeed(configured && following ? 'following' : 'none', { strip: true })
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
  const items = useMemo(() => (feed.items || []).filter((i) => !graph.allBlocks.has(i.actorDid)), [feed.items, graph])
  return {
    people: friendsToday(items, now, did),
    configured,
    following,
    loading: feed.loading && !quietStands(feed.heldAt, now),
    online: online !== false,
    live,
    failed: !!feed.failed,
    retry: refresh,
  }
}

export default useHomeFriends

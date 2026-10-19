// useHomeFriends(now, did): the people you follow who logged something today,
// for Home's friends strip (D1) and rail card (DD1), with what Home needs to
// say honestly why there is nothing to show (utils/homeModel.js#friendsQuiet).
//
//   { people, configured, following, loading, online, live }
//
// `configured` is `!!supabase`, which means set up, not deployed (data-map
// §3.1): with the consumer dark every read is empty and looks the same as a
// quiet day. So the AppView only counts as `live` once a Following read in
// this session came back with something (any day); until then an empty day
// is "coming online", never "no one checked in". Offline it says so.
import { useFeed } from './useFeed.js'
import { useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { supabase } from '../services/supabase.js'
import { friendsToday } from '../utils/homeModel.js'

let seenLive = false

export function useHomeFriends(now, did) {
  const { follows } = useTrackers()
  const { online } = useSync()
  const following = (follows || []).length
  const configured = !!supabase
  const feed = useFeed(configured && following ? 'following' : 'none')
  if ((feed.items || []).length > 0) seenLive = true
  return {
    people: friendsToday(feed.items, now, did),
    configured,
    following,
    loading: feed.loading,
    online: online !== false,
    live: seenLive,
  }
}

export default useHomeFriends

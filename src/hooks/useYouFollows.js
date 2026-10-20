// You's followers and following (data-map §6.12), as `{ followers,
// following }`, each `{ figure, noun }` (utils/friendsProfile.js#countWords:
// "212" "followers", or no figure and "Followers" while the count isn't
// known).
//
// Following is your own follow records (OFF: it reads offline and at once,
// once the first load is in). Followers is the AppView's count (AV), which
// prints only once an AppView read this session has come back with
// something, or the count itself is above 0 (data-map §3.1: a configured
// AppView answers 0 before the consumer runs). Dark, offline or still
// unproven, the link reads "Followers" and no 0 is said.
import { useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { markAppViewLive, useFriendsAppView } from './useFriendsAppView.js'
import { loadFollowCounts } from '../services/feedService.js'
import { useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { countWords } from '../utils/friendsProfile.js'

export function useYouFollows() {
  const { session } = useAuth()
  const { follows, status } = useTrackers()
  const { online } = useSync()
  const av = useFriendsAppView()
  const did = session?.did || null
  const [followers, setFollowers] = useState(null)

  useEffect(() => {
    if (!did || !av.configured || online === false) return undefined
    let alive = true
    loadFollowCounts(did).then((c) => {
      if (!alive) return
      setFollowers(c.followers)
      if (c.followers > 0 || c.following > 0) markAppViewLive()
    })
    return () => {
      alive = false
    }
  }, [did, av.configured, online])

  return {
    followers: countWords(followers, followers != null && (av.live || followers > 0), 'followers'),
    following: countWords((follows || []).length, status === 'ready', 'following'),
  }
}

export default useYouFollows

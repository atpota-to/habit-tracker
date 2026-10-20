// You's followers and following (data-map §6.12), as `{ followers,
// following }`, each `{ figure, noun }` (utils/friendsProfile.js#countWords:
// "212" "followers", or no figure and "Followers" while the count isn't
// known).
//
// Each figure counts what the list it opens shows: both lists leave out
// anyone blocked either way (a blocked pair never sees each other), through
// the same set (hooks/useChallengeBlocks: your blocks from the store, and
// who blocked you once the AppView says).
// Following is your own follow records (OFF: it reads offline and at once;
// a 0 only once the store's lists are the whole of them, hooks/useOwnRecords,
// so a failed or partial first load says no 0; blocking someone drops your
// follow of them, but a follow of someone who blocked you stays in your repo).
// Followers is the AppView's count (AV). It prints only once an AppView read
// this session has come back with something, or the count itself is above 0
// (data-map §3.1: a configured AppView answers 0 before the consumer runs).
// Dark, offline, failed or still unproven, the link reads "Followers" and no
// 0 is said.
import { useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'
import { useOwnRecords } from './useOwnRecords.js'
import { markAppViewLive, useFriendsAppView } from './useFriendsAppView.js'
import { loadFollowCounts, loadFollowerDids } from '../services/feedService.js'
import { useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { countWords } from '../utils/friendsProfile.js'

export function useYouFollows() {
  const { session } = useAuth()
  const { follows } = useTrackers()
  const own = useOwnRecords()
  const { online } = useSync()
  const av = useFriendsAppView()
  const did = session?.did || null
  const exclude = useChallengeBlocks(did)
  // The AppView's answer: `{ count, dids }` (who follows you), or null.
  const [read, setRead] = useState(null)

  useEffect(() => {
    if (!did || !av.configured || online === false) return undefined
    let alive = true
    let failed = false
    const onError = () => {
      failed = true
    }
    Promise.all([loadFollowCounts(did, { onError }), loadFollowerDids(did, 200, { onError })]).then(([c, dids]) => {
      if (!alive) return
      if (failed) {
        setRead(null)
        return
      }
      setRead({ count: c.followers, dids })
      if (c.followers > 0 || c.following > 0) markAppViewLive()
    })
    return () => {
      alive = false
    }
  }, [did, av.configured, online])

  const followers = read ? Math.max(0, read.count - read.dids.filter((d) => exclude.has(d)).length) : null
  const following = (follows || []).map((f) => f.value?.subject).filter((d) => d && !exclude.has(d)).length
  return {
    followers: countWords(followers, followers != null && (av.live || followers > 0), 'followers'),
    following: countWords(following, own === 'known' || following > 0, 'following'),
  }
}

export default useYouFollows

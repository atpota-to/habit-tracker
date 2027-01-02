// NewsSync: what the app itself posts, for everyone's Notifications: the
// updates about it (D-68) and the community challenges (D-81). Renders nothing.
//
//   - Says from when they are news to this account (utils/news.js#newsSince):
//     what came out before it joined isn't, and until that is known none is.
//   - Reads the newest few once the launch's own requests are out of the way,
//     and again as the app comes back to the screen: once an hour at most,
//     whichever it is (state/newsStore.js and communityStore.js keep them on
//     the device). Opening Notifications, Updates or the community page asks
//     by itself.
import { useEffect } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { COMMUNITY_FRESH_MS, refreshCommunity } from '../../state/communityStore.js'
import { NEWS_FRESH_MS, refreshNews } from '../../state/newsStore.js'
import { setNewsSince } from '../../state/notificationStore.js'
import { useTrackers } from '../../state/trackerStore.js'
import { newsSince } from '../../utils/news.js'

const AFTER_LAUNCH_MS = 5000

export default function NewsSync() {
  const { isAuthenticated, session } = useAuth()
  const since = newsSince(useTrackers())
  const did = (isAuthenticated && session?.did) || null

  useEffect(() => {
    setNewsSince(did ? since : null)
  }, [did, since])

  const reads = !!did && since != null
  useEffect(() => {
    if (!reads) return undefined
    const ask = () => {
      if (document.visibilityState !== 'visible') return
      refreshNews({ maxAge: NEWS_FRESH_MS, few: true })
      refreshCommunity({ maxAge: COMMUNITY_FRESH_MS })
    }
    const first = setTimeout(ask, AFTER_LAUNCH_MS)
    document.addEventListener('visibilitychange', ask)
    return () => {
      clearTimeout(first)
      document.removeEventListener('visibilitychange', ask)
    }
  }, [reads])

  return null
}

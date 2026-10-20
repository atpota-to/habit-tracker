// useFriendsCounts(items): the AppView's like and reply counts for feed items
// that came without them (data-map §3.15), so a card of several entries adds
// up every entry's likes, not only the lead's.
//
//   const { counts, ready } = useFriendsCounts(items)
//   // counts: Map(entry URI → { likeCount, likedByMe, commentCount })
//
// A feed row carries its counts (feedService.enrichEntries); your own entries
// from the store and an entry read straight off someone's PDS don't. The
// activity page asks for the rest of its card's entries here (the lead's
// figures are its thread's own).
//
// - Read once per set of URIs through feedService.loadEngagement, which
//   leaves blocked accounts out, as every count does.
// - `ready` is false while a read is in flight, offline, and after a read
//   that failed (it comes back as 0, which would be a figure the app
//   doesn't know).
// - Any count above 0 proves the AppView answers (hooks/useFriendsAppView).
// - With no AppView configured there is nothing to read: `ready` with no
//   counts (the card prints no figure while the AppView is dark anyway).
import { useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useSync } from '../state/syncStore.js'
import { supabase } from '../services/supabase.js'
import { loadEngagement } from '../services/feedService.js'
import { answerableItem, hasCounts } from '../utils/friendsFeed.js'
import { isSpaceUri } from '../utils/spaceUri.js'
import { markAppViewLive } from './useFriendsAppView.js'
import { ownBlockRead } from './useOwnRecords.js'

const NONE = new Map()

export function useFriendsCounts(items = []) {
  const { session } = useAuth()
  const viewer = session?.did || null
  const { online } = useSync()
  const key = useMemo(
    () =>
      [...new Set((items || []).filter((it) => answerableItem(it) && !hasCounts(it) && !isSpaceUri(it.uri)).map((it) => it.uri))]
        .sort()
        .join(' '),
    [items],
  )
  const offline = online === false
  const [state, setState] = useState({ key: '', viewer: null, counts: NONE })

  useEffect(() => {
    if (!key || !supabase || offline) return undefined
    let alive = true
    const uris = key.split(' ')
    const { blockedDids, localOutgoing } = ownBlockRead()
    let failed = false
    const onError = () => {
      failed = true
    }
    Promise.all(
      uris.map((u) =>
        loadEngagement(u, viewer, blockedDids, { localOutgoing, onError }).then((e) => [u, { likeCount: e.likeCount || 0, likedByMe: !!e.likedByMe, commentCount: (e.comments || []).length }]),
      ),
    )
      .then((rows) => {
        if (!alive || failed) return
        setState({ key, viewer, counts: new Map(rows) })
        if (rows.some(([, c]) => c.likeCount > 0 || c.commentCount > 0)) markAppViewLive()
      })
      .catch(() => {
        /* left unread: the like figure stays unprinted */
      })
    return () => {
      alive = false
    }
  }, [key, viewer, offline])

  const fresh = state.key === key && state.viewer === viewer
  if (!key || !supabase) return { counts: NONE, ready: true }
  return { counts: fresh ? state.counts : NONE, ready: fresh }
}

export default useFriendsCounts

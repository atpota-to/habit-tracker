// useFriendsBluesky({ enabled }): DD5's "You follow them on Bluesky" card:
// people you follow on Bluesky who use this app and whom you don't follow
// here yet (utils/friendsBluesky.js picks and words them).
//
//   const { people, ready } = useFriendsBluesky({ enabled })
//   people: [{ did, handle, displayName, avatar, line }]   line "Tracks climbing, sleep"
//
// Two reads, once per session per account (services/friendsService.js):
// your Bluesky follows off the public Bluesky AppView, then which of them
// have a public tracker in the app's AppView. While the AppView is dark
// nobody can be shown to use the app, so `people` stays empty and the card
// stays hidden (never a guess), as it does until the store has read your
// own follows (hooks/useOwnRecords). Someone you follow from the card stays on
// it for the visit, their button turned to Following, so focus never falls
// out from under you; blocks either way leave them out, and nobody is on it
// until who blocked you is known.
import { useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'
import { useOwnRecords } from './useOwnRecords.js'
import { useTrackers } from '../state/trackerStore.js'
import { supabase } from '../services/supabase.js'
import { loadBskyFollows, loadPublicTrackerNames } from '../services/friendsService.js'
import { blueskySuggestions } from '../utils/friendsBluesky.js'
import { graphSettings } from '../utils/bskyGraph.js'

/** Bluesky follows looked at, at most (getFollows pages of 100). */
const MAX_FOLLOWS = 200
/** Of those, how many are asked about in the AppView (the newest follows first). */
const MAX_ASKED = 100

const cache = new Map() // viewer DID → { follows, byDid }
const inflight = new Map()

function read(viewer, skip) {
  if (cache.has(viewer)) return Promise.resolve(cache.get(viewer))
  if (inflight.has(viewer)) return inflight.get(viewer)
  const p = (async () => {
    const { follows, answered } = await loadBskyFollows(viewer, { max: MAX_FOLLOWS })
    const asked = follows.filter((f) => f.did !== viewer && !skip.has(f.did)).slice(0, MAX_ASKED)
    const { byDid, answered: av } = await loadPublicTrackerNames(asked.map((f) => f.did))
    const res = { follows, byDid }
    // A read that didn't come back is asked again on the next visit.
    if (answered && av) cache.set(viewer, res)
    return res
  })()
    .catch(() => ({ follows: [], byDid: new Map() }))
    .finally(() => inflight.delete(viewer))
  inflight.set(viewer, p)
  return p
}

export function useFriendsBluesky({ enabled = true } = {}) {
  const { session } = useAuth()
  const viewer = session?.did || null
  const { graph, preferences } = useTrackers()
  const { blocked, known } = useChallengeBlocks(enabled ? viewer : null)
  const followingKey = [...graph.follows].sort().join(' ')
  // "Whom you don't follow here yet" holds only once the store has read your follows.
  const own = useOwnRecords()
  // With your Bluesky follows counted here (D-36) there is nobody left to offer.
  const counted = graphSettings(preferences?.value).follows
  const on = !!(enabled && viewer && supabase && own === 'known' && !counted)
  const [state, setState] = useState(() => (on && cache.has(viewer) ? { ...cache.get(viewer), ready: true } : { follows: [], byDid: new Map(), ready: !on }))

  useEffect(() => {
    if (!on) {
      setState({ follows: [], byDid: new Map(), ready: true })
      return undefined
    }
    let alive = true
    read(viewer, new Set(followingKey ? followingKey.split(' ') : [])).then((res) => alive && setState({ ...res, ready: true }))
    return () => {
      alive = false
    }
    // The follows at the first read decide who is asked about; a follow
    // made since only changes who is listed (below).
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [on, viewer])

  // Who was listed this visit stays listed (a fresh follow flips its button).
  const shown = useRef(new Set())
  const people = useMemo(() => {
    const following = new Set(followingKey ? followingKey.split(' ') : [])
    for (const d of shown.current) following.delete(d)
    if (!known) return []
    const list = blueskySuggestions({ follows: state.follows, trackersByDid: state.byDid, viewerDid: viewer, following, blocked })
    for (const p of list) shown.current.add(p.did)
    return list
  }, [state, viewer, followingKey, known, blocked])

  return { people, ready: state.ready }
}

export default useFriendsBluesky

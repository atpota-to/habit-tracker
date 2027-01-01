// useFriendsBluesky({ enabled }): the people you follow on Bluesky, on
// Friends (D-56; DD5's "You follow them on Bluesky"): who of them uses this
// app and whom you don't follow here yet, and whether your Bluesky follows
// count here (D-36). utils/friendsBluesky.js says what can be offered, picks
// the people and holds the words.
//
//   const b = useFriendsBluesky({ enabled })
//   b.offer   null while nothing can be said, else { total, here, dids, on }
//   b.people  [{ did, handle, displayName, avatar, line }]   line "Tracks climbing, sleep"
//   b.read    what the lists' reading gave ({ follows, blocks, here }), for
//             trackerStore#setBskyGraph, or null
//
// The lists are your own repo's, every follow of them (hooks/useBskyGraph,
// once in half an hour per account), and who is here is the AppView's word
// (services/bskyGraphService.js#accountsHere). With your Bluesky follows
// already counted here the store holds both, and nothing is read. Until the
// AppView has said who is here nobody is shown (never a guess), as until the
// store has read your own follows (hooks/useOwnRecords). A read that failed
// shows nothing: this only suggests.
//
// Who was offered this visit stays offered, their button turned to
// Following, through a Follow, a Follow all and its undoing, so focus never
// falls out from under you; blocks either way leave them out, and nobody
// is offered until who blocked you is known.
import { useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useBskyGraph } from './useBskyGraph.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'
import { useOwnRecords } from './useOwnRecords.js'
import { useProfiles } from './useProfiles.js'
import { useTrackers } from '../state/trackerStore.js'
import { loadPublicTrackerNames } from '../services/friendsService.js'
import { LIST_MAX, blueskyHere, blueskySuggestions } from '../utils/friendsBluesky.js'
import { graphSettings } from '../utils/bskyGraph.js'

/** How old a reading of the lists Friends takes: it is opened often and only suggests. */
const KEEP_MS = 30 * 60 * 1000

const NO_LINES = new Map()
const lines = new Map() // viewer DID → { key, byDid }: their public trackers, once a session

export function useFriendsBluesky({ enabled = true } = {}) {
  const { session } = useAuth()
  const viewer = session?.did || null
  const { graph, preferences, bsky } = useTrackers()
  const { blocked, known: blocksKnown } = useChallengeBlocks(enabled ? viewer : null)
  // "Whom you don't follow here yet" holds only once the store has read your follows.
  const own = useOwnRecords()
  const settings = graphSettings(preferences?.value)
  const counted = settings.follows
  const ready = !!(enabled && viewer && own === 'known')
  // Counted here, the store reads the lists; else this page does, and goes on
  // doing so through a Follow all (what it read is what the store is handed).
  const asking = useRef(false)
  if (ready && !counted) asking.current = true
  const g = useBskyGraph(ready && asking.current, { keep: KEEP_MS })
  const mine = g.status === 'found' || g.status === 'none' ? g.read : null
  const read = mine || (counted ? bsky : null)

  const shown = useRef(new Set())
  const offer = useMemo(() => {
    if (!ready || !blocksKnown) return null
    const following = new Set(graph.allFollows)
    for (const d of shown.current) following.delete(d)
    const o = blueskyHere({ read, settings: { follows: counted }, following, blocked, viewerDid: viewer })
    if (o) for (const d of o.dids) shown.current.add(d)
    return o
    // `graph.key` moves when who you follow does.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ready, blocksKnown, read, counted, graph.key, blocked, viewer])

  // Their names and faces, and what they track, for as many as the sheet lists.
  const listed = useMemo(() => (offer ? offer.dids.slice(0, LIST_MAX) : []), [offer])
  const rows = useProfiles(listed)
  const key = listed.join(' ')
  const [byDid, setByDid] = useState(() => (viewer && lines.get(viewer)?.key === key ? lines.get(viewer).byDid : NO_LINES))
  useEffect(() => {
    if (!viewer || !key) return undefined
    const had = lines.get(viewer)
    if (had?.key === key) {
      setByDid(had.byDid)
      return undefined
    }
    let alive = true
    loadPublicTrackerNames(key.split(' ')).then((res) => {
      // A read that didn't come back is asked again on the next visit.
      if (res.answered) lines.set(viewer, { key, byDid: res.byDid })
      if (alive) setByDid(res.byDid)
    })
    return () => {
      alive = false
    }
  }, [viewer, key])

  const people = useMemo(() => {
    const want = new Set(listed)
    const known = new Map(rows.filter((r) => want.has(r.did)).map((r) => [r.did, r]))
    // Nobody is listed before their name is: a row of blanks says nothing.
    if (known.size < listed.length) return []
    return blueskySuggestions({ follows: listed.map((d) => known.get(d)), trackersByDid: byDid, here: want, viewerDid: viewer, max: LIST_MAX })
  }, [listed, rows, byDid, viewer])

  return { offer, people, read: mine }
}

export default useFriendsBluesky

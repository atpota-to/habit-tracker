// useChallengeBlocks(): the accounts a challenge surface leaves out (a
// blocked pair never sees each other: CLAUDE.md, Moderation): the ones you
// blocked (the store's own, fresh from a tap or an Unblock) and, once the
// AppView is online, the ones who blocked you (feedService#loadBlockEdges,
// read once per session per account). Until the store has loaded your
// blocks (hooks/useOwnRecords: a failed first load holds none) the AppView's
// rows of who you blocked count too. Returns a Set of DIDs; used by the
// public board, Starting soon, the leaderboard and the people picker.
//
// A read that failed (offline, the AppView not answering) is not kept: the
// next mount, or the device coming back online, reads again, so one hiccup
// never stands for "nobody blocked you" for the rest of the session.
//
// useBlockedBy(viewerDid, owner) is one account's side of the same read:
// `{ known, blocked, iBlocked, failed, busy, retry }`. `known` is false until
// the read has answered (and stays false after a failure, with `failed`), so
// a profile can hold its reads of them until it can say; `blocked` is "they
// blocked you"; `iBlocked` is that you blocked them: the store's own blocks
// say, and until it has loaded them the AppView's row counts too; `busy` is
// true while a read runs, so a Try again after a failed read shows it is
// reading again (the failure stays on screen until it answers).
//
// unblockAccount(viewerDid, did) unblocks through the store and forgets the
// AppView's row of that block for the session (it stays until the consumer
// indexes the delete), so Unblock counts at once whichever half said it.
import { useCallback, useEffect, useMemo, useState } from 'react'
import { blockedDids, blueskyHas, unblockUser, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { stillOnBluesky } from '../utils/bskyGraph.js'
import { useSync } from '../state/syncStore.js'
import { loadBlockEdges } from '../services/feedService.js'
import { useOwnGraph } from './useOwnRecords.js'

const remote = new Map() // viewer DID → { outgoing, incoming } (Sets of DIDs, from the AppView)
const inflight = new Map()
const NONE = { outgoing: new Set(), incoming: new Set() }

/** The AppView's block rows for `viewerDid`, or null when the read failed (not kept). */
function readRemote(viewerDid) {
  if (!viewerDid) return Promise.resolve(NONE)
  if (remote.has(viewerDid)) return Promise.resolve(remote.get(viewerDid))
  if (inflight.has(viewerDid)) return inflight.get(viewerDid)
  let failed = false
  const p = loadBlockEdges(viewerDid, {
    onError: () => {
      failed = true
    },
  })
    .then((edges) => {
      if (failed) return null
      remote.set(viewerDid, edges)
      return edges
    })
    .catch(() => null)
    .finally(() => inflight.delete(viewerDid))
  inflight.set(viewerDid, p)
  return p
}

/**
 * `{ edges, failed, busy, retry }` for `viewerDid`: read once, again after a
 * failure on reconnect or retry(); `busy` while a read runs.
 */
function useRemoteEdges(viewerDid) {
  const { online } = useSync()
  const [state, setState] = useState({ key: null, edges: null, failed: false })
  const [nonce, setNonce] = useState(0)
  // The viewer DID whose read is running (null when none is).
  const [reading, setReading] = useState(null)
  // Another surface's read this session answers for this one too.
  const mine = state.key === viewerDid ? state : null
  const edges = (viewerDid && remote.get(viewerDid)) || mine?.edges || null
  const answered = !!edges
  useEffect(() => {
    if (!viewerDid || answered) return undefined
    let alive = true
    setReading(viewerDid)
    readRemote(viewerDid).then((got) => {
      if (!alive) return
      setState({ key: viewerDid, edges: got, failed: !got })
      setReading(null)
    })
    return () => {
      alive = false
    }
    // `online` and `nonce` read it again after a failure.
  }, [viewerDid, answered, online, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  return { edges, failed: !edges && !!mine?.failed, busy: !edges && !!viewerDid && reading === viewerDid, retry }
}

export function useChallengeBlocks(viewerDid) {
  const { graph } = useTrackers()
  const own = useOwnGraph('block', { fresh: true })
  const { edges } = useRemoteEdges(viewerDid)
  const ownKnown = own === 'known'
  return useMemo(() => {
    const set = new Set(blockedDids())
    for (const d of edges?.incoming || []) set.add(d)
    if (!ownKnown) for (const d of edges?.outgoing || []) set.add(d)
    return set
  }, [graph, edges, ownKnown]) // eslint-disable-line react-hooks/exhaustive-deps
}

/** Has `owner` blocked you, or you them? Only the AppView can say the first; dark, it is known and no. */
export function useBlockedBy(viewerDid, owner) {
  const key = viewerDid && owner && viewerDid !== owner ? viewerDid : null
  const { graph } = useTrackers()
  const ownKnown = useOwnGraph('block', { fresh: true }) === 'known'
  const { edges, failed, busy, retry } = useRemoteEdges(key)
  if (!key) return { known: true, blocked: false, iBlocked: false, failed: false, busy: false, retry }
  const iBlocked = graph.allBlocks.has(owner) || (!ownKnown && !!edges?.outgoing.has(owner))
  return { known: !!edges, blocked: !!edges && edges.incoming.has(owner), iBlocked, failed, busy, retry }
}

/** Unblock, and what Bluesky still has said where the screen itself has no toast (D-36). */
export function unblockAccountHere(viewerDid, did, who) {
  if (blueskyHas('block', did)) pushToast(stillOnBluesky('block', who), 'info')
  unblockAccount(viewerDid, did)?.catch?.(() => pushToast('Couldn’t unblock. Try again.', 'error'))
}

export function unblockAccount(viewerDid, did) {
  const edges = viewerDid ? remote.get(viewerDid) : null
  if (edges?.outgoing.has(did)) {
    const outgoing = new Set(edges.outgoing)
    outgoing.delete(did)
    remote.set(viewerDid, { ...edges, outgoing })
  }
  return unblockUser(did)
}

export default useChallengeBlocks

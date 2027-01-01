// useChallengeBlocks(): the accounts a challenge surface leaves out (a
// blocked pair never sees each other: CLAUDE.md, Moderation): the ones you
// blocked (the store's own, fresh from a tap or an Unblock) and, once the
// AppView is online, the ones who blocked you (feedService#blocks, the one
// answer every screen and feed goes by). Until the store has loaded your
// blocks (hooks/useOwnRecords: a failed first load holds none) the AppView's
// rows of who you blocked count too, and only then are they asked for. Returns
// a Set of DIDs; used by the public board, Starting soon, the leaderboard and
// the people picker.
//
// What the session last heard is drawn by at once, and one heard more than two
// minutes ago is asked again behind it as a screen opens. A read that failed
// (offline, the AppView not answering) is not kept: the next mount, or the
// device coming back online, reads again, so one hiccup never stands for
// "nobody blocked you" for the rest of the session.
//
// useBlockedBy(viewerDid, owner) is one account's side of the same read:
// `{ known, blocked, iBlocked, failed, busy, retry }`. `known` is false until
// the read has answered (and stays false after a failure, with `failed`), so
// a profile can hold its reads of them until it can say. What was heard more
// than two minutes before the page opened doesn't make it true, as it does not
// for a feed; a page already open stays as it is when the two minutes pass.
// `blocked` is "they blocked you"; `iBlocked` is that you blocked them: the
// store's own blocks say, and until it has loaded them the AppView's row
// counts too; `busy` is true while a read runs, so a Try again after a failed
// read shows it is reading again (the failure stays on screen until it
// answers).
//
// unblockAccount(viewerDid, did) unblocks through the store and forgets the
// AppView's row of that block for the session (it stays until the consumer
// indexes the delete), so Unblock counts at once whichever half said it.
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { blockedDids, blueskyHas, unblockUser, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { stillOnBluesky } from '../utils/bskyGraph.js'
import { useOnline } from '../state/syncStore.js'
import { blocks } from '../services/feedService.js'
import { useOwnGraph } from './useOwnRecords.js'

/**
 * `{ incoming, outgoing, answered, failed, busy, retry }` for `viewerDid`, the
 * Sets null until they have been read: `outgoing` is asked for only while the
 * store can't say who you blocked (`ownKnown` false). `answered` when what is
 * needed is here; read again after a failure on reconnect or retry(); `busy`
 * while the first of it is being read. `about`, where a page is about one
 * account: then an answer counts only once it has been two minutes old at most
 * while that page is open.
 */
function useRemoteEdges(viewerDid, ownKnown, about = null) {
  const online = useOnline()
  const [state, setState] = useState({ key: null, failed: false })
  const [nonce, setNonce] = useState(0)
  // The viewer DID whose read is running (null when none is).
  const [reading, setReading] = useState(null)
  const page = `${viewerDid} ${about}`
  const heard = useRef({ page, incoming: false, outgoing: false }) // the halves that count on this page
  if (heard.current.page !== page) heard.current = { page, incoming: false, outgoing: false }
  const held = (half) => {
    const dids = viewerDid ? blocks.last(half, viewerDid) : null
    if (!about || !dids) return dids
    heard.current[half] ||= !!blocks.now(half, viewerDid)
    return heard.current[half] ? dids : null
  }
  const incoming = held('incoming')
  const outgoing = held('outgoing')
  const answered = !!incoming && (ownKnown || !!outgoing)
  useEffect(() => {
    const halves = ownKnown ? ['incoming'] : ['incoming', 'outgoing']
    if (!viewerDid || (answered && halves.every((h) => blocks.now(h, viewerDid)))) return undefined
    let alive = true
    const done = (failed) => {
      if (!alive) return
      setState({ key: viewerDid, failed })
      setReading(null)
    }
    setReading(viewerDid)
    Promise.all(halves.map((h) => blocks.read(h, viewerDid))).then(
      () => {
        if (alive) for (const h of halves) heard.current[h] = true
        done(false)
      },
      () => done(true),
    )
    return () => {
      alive = false
    }
    // `online` and `nonce` read it again after a failure. Not as it is answered.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [viewerDid, about, ownKnown, online, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  return { incoming, outgoing, answered, failed: !answered && state.key === viewerDid && state.failed, busy: !answered && !!viewerDid && reading === viewerDid, retry }
}

export function useChallengeBlocks(viewerDid) {
  const { graph } = useTrackers()
  const ownKnown = useOwnGraph('block', { fresh: true }) === 'known'
  const { incoming, outgoing } = useRemoteEdges(viewerDid, ownKnown)
  return useMemo(() => {
    const set = new Set(blockedDids())
    for (const d of incoming || []) set.add(d)
    if (!ownKnown) for (const d of outgoing || []) set.add(d)
    return set
  }, [graph, incoming, outgoing, ownKnown]) // eslint-disable-line react-hooks/exhaustive-deps
}

/** Has `owner` blocked you, or you them? Only the AppView can say the first; dark, it is known and no. */
export function useBlockedBy(viewerDid, owner) {
  const key = viewerDid && owner && viewerDid !== owner ? viewerDid : null
  const { graph } = useTrackers()
  const ownKnown = useOwnGraph('block', { fresh: true }) === 'known'
  const { incoming, outgoing, answered, failed, busy, retry } = useRemoteEdges(key, ownKnown, owner)
  if (!key) return { known: true, blocked: false, iBlocked: false, failed: false, busy: false, retry }
  const iBlocked = graph.allBlocks.has(owner) || (!ownKnown && !!outgoing?.has(owner))
  return { known: answered, blocked: answered && incoming.has(owner), iBlocked, failed, busy, retry }
}

/** Unblock, and what Bluesky still has said where the screen itself has no toast (D-36). */
export function unblockAccountHere(viewerDid, did, who) {
  if (blueskyHas('block', did)) pushToast(stillOnBluesky('block', who), 'info')
  unblockAccount(viewerDid, did)?.catch?.(() => pushToast('Couldn’t unblock. Try again.', 'error'))
}

export function unblockAccount(viewerDid, did) {
  if (viewerDid) blocks.unblocked(did)
  return unblockUser(did)
}

export default useChallengeBlocks

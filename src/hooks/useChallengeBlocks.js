// useChallengeBlocks(): the accounts a challenge surface leaves out (a
// blocked pair never sees each other: CLAUDE.md, Moderation): the ones you
// blocked (the store's own, fresh from a tap) and, once the AppView is
// online, the ones who blocked you (feedService#loadBlockExclusion, read once
// per session per account). Returns a Set of DIDs; used by the public board,
// Starting soon, the leaderboard and the people picker.
import { useEffect, useMemo, useState } from 'react'
import { blockedDids, useTrackers } from '../state/trackerStore.js'
import { loadBlockExclusion } from '../services/feedService.js'

const remote = new Map() // viewer DID → Set of DIDs (both directions, from the AppView)
const inflight = new Map()

function readRemote(viewerDid) {
  if (!viewerDid) return Promise.resolve(new Set())
  if (remote.has(viewerDid)) return Promise.resolve(remote.get(viewerDid))
  if (inflight.has(viewerDid)) return inflight.get(viewerDid)
  const p = loadBlockExclusion(viewerDid, [])
    .then((set) => {
      remote.set(viewerDid, set)
      return set
    })
    .catch(() => new Set())
    .finally(() => inflight.delete(viewerDid))
  inflight.set(viewerDid, p)
  return p
}

export function useChallengeBlocks(viewerDid) {
  const { blocks } = useTrackers()
  const [far, setFar] = useState(() => remote.get(viewerDid) || null)
  useEffect(() => {
    if (!viewerDid) return undefined
    let alive = true
    readRemote(viewerDid).then((set) => alive && setFar(set))
    return () => {
      alive = false
    }
  }, [viewerDid])
  const key = (blocks || []).map((b) => b.value?.subject).filter(Boolean).join(' ')
  return useMemo(() => {
    const set = new Set(blockedDids())
    for (const d of far || []) set.add(d)
    return set
  }, [key, far]) // eslint-disable-line react-hooks/exhaustive-deps
}

export default useChallengeBlocks

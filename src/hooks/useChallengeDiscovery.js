// useChallengeDiscovery({ exclude }): public challenges you could join, for
// D12's "Starting soon" and DD5's featured card (AV). The read is
// services/challengeService.js#loadOpenChallenges (the challenges the
// consumer has indexed, `trackerapp_challenge_records`, public: the ones
// still to start first, soonest first, then, while there is room, ones
// running now, with how many have joined each); the service owns the dark
// state.
//
//   const { items, configured, loading, answered, failed, blocked } = useChallengeDiscovery({ exclude: [uri, …], viewerDid })
//   items: [{ uri, did, handle, value, joined }]   value is the challenge record
//   blocked: the accounts left out
//
// Until the consumer is deployed the tables are empty and `items` is [], so
// the section hides: there is never sample data. Challenges you are in or
// made (`exclude`), invite-only ones you are not invited to, games, and
// challenges by accounts you blocked or who blocked you
// (useChallengeBlocks) are left out, and there is none until that is known. So
// are the community challenges (D-81), which the same screens offer by
// themselves (useCommunity.js), and read from their host.
// `enabled: false` reads nothing (a
// caller whose own list isn't known yet, so `exclude` would leave yours in).
// Never throws.
import { useEffect, useMemo, useState } from 'react'
import { COMMUNITY_OWNER_DID } from '../constants/community.js'
import { challengeReadsConfigured, loadOpenChallenges } from '../services/challengeService.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'

export function useChallengeDiscovery({ exclude = [], viewerDid = null, limit = 6, enabled = true } = {}) {
  const skip = [...new Set((exclude || []).filter(Boolean))].sort().join(' ')
  const { blocked, known, ...asked } = useChallengeBlocks(viewerDid)
  const blockKey = [...blocked].sort().join(' ')
  const configured = challengeReadsConfigured()
  const on = configured && enabled
  const [state, setState] = useState({ items: [], loading: on, answered: false, failed: false })

  useEffect(() => {
    if (!on) {
      setState({ items: [], loading: false, answered: false, failed: false })
      return undefined
    }
    let alive = true
    loadOpenChallenges({
      exclude: skip ? skip.split(' ') : [],
      blocked: new Set([...(blockKey ? blockKey.split(' ') : []), COMMUNITY_OWNER_DID]),
      viewerDid,
      limit,
    }).then((res) => {
      if (alive) setState({ items: res.items, loading: false, answered: res.answered, failed: res.failed })
    })
    return () => {
      alive = false
    }
  }, [on, skip, viewerDid, limit, blockKey])

  const items = useMemo(() => (known ? state.items.filter((i) => !blocked.has(i.did)) : []), [known, state.items, blocked])
  const waits = on && !known
  return { items, loading: state.loading || (waits && !asked.failed), configured, answered: state.answered && !waits, failed: state.failed || (waits && asked.failed), blocked }
}

export default useChallengeDiscovery

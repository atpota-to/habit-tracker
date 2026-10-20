// useChallengeDiscovery({ exclude }): public challenges you could join, for
// D12's "Starting soon" and DD5's featured card (AV). The read is
// services/challengeService.js#loadOpenChallenges (the challenges the
// consumer has indexed, `trackerapp_challenge_records`, public: the ones
// still to start first, soonest first, then, while there is room, ones
// running now, with how many have joined each); the service owns the dark
// state.
//
//   const { items, configured, loading, answered, failed } = useChallengeDiscovery({ exclude: [uri, …], viewerDid })
//   items: [{ uri, did, handle, value, joined }]   value is the challenge record
//
// Until the consumer is deployed the tables are empty and `items` is [], so
// the section hides: there is never sample data. Challenges you are in or
// made (`exclude`), invite-only ones you are not invited to, games, and
// challenges by accounts you blocked or who blocked you
// (useChallengeBlocks) are left out. `enabled: false` reads nothing (a
// caller whose own list isn't known yet, so `exclude` would leave yours in).
// Never throws.
import { useEffect, useState } from 'react'
import { challengeReadsConfigured, loadOpenChallenges } from '../services/challengeService.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'

export function useChallengeDiscovery({ exclude = [], viewerDid = null, limit = 6, enabled = true } = {}) {
  const skip = [...new Set((exclude || []).filter(Boolean))].sort().join(' ')
  const blocked = useChallengeBlocks(viewerDid)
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
      blocked: new Set(blockKey ? blockKey.split(' ') : []),
      viewerDid,
      limit,
    }).then((res) => {
      if (alive) setState({ items: res.items, loading: false, answered: res.answered, failed: res.failed })
    })
    return () => {
      alive = false
    }
  }, [on, skip, viewerDid, limit, blockKey])

  return { items: state.items, loading: state.loading, configured, answered: state.answered, failed: state.failed }
}

export default useChallengeDiscovery

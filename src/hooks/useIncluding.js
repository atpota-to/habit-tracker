// useIncluding(uri, { blocked }): the first name of someone you follow who is
// in a public challenge, for "214 people in, including Jonas" (DD5's featured
// card, a community challenge's; data-map §6.11), or '' while nobody is known
// to be.
//
// The first of them to have joined, off the AppView (services/
// challengeService.js#firstFollowedIn: nothing while it is dark), never one
// who blocked you (`blocked`, hooks/useChallengeBlocks). Without a uri it asks
// nothing. Never throws.
import { useEffect, useState } from 'react'
import { firstFollowedIn } from '../services/challengeService.js'
import { getProfiles } from '../services/bskyService.js'
import { useTrackers } from '../state/trackerStore.js'
import { firstName } from '../utils/friendsGroups.js'

const NOBODY = new Set()

export function useIncluding(uri, { blocked = NOBODY } = {}) {
  const { graph } = useTrackers()
  const followKey = uri ? graph.follows.filter((d) => !blocked.has(d)).sort().join(' ') : ''
  const [found, setFound] = useState({ uri: null, name: '' })

  useEffect(() => {
    if (!uri || !followKey) return undefined
    let alive = true
    ;(async () => {
      const did = await firstFollowedIn(uri, followKey.split(' '))
      if (!alive || !did) return
      const profiles = await getProfiles([did])
      if (!alive) return
      const name = firstName(profiles.get(did) || {})
      if (name) setFound({ uri, name })
    })()
    return () => {
      alive = false
    }
  }, [uri, followKey])

  return found.uri === uri ? found.name : ''
}

export default useIncluding

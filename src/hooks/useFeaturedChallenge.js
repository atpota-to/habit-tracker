// useFeaturedChallenge(entries, now): the challenge DD5's Friends rail
// features (data-map §6.11).
//
//   const featured = useFeaturedChallenge(entries, now)   // an entry, or null
//
// The next upcoming challenge of yours you haven't joined
// (utils/friendsGroups.js#featuredChallenge); else the soonest public one
// still to start that you could join, from the AppView
// (hooks/useChallengeDiscovery: not yours, not one you're in, not invite only
// without you, nobody you blocked or who blocked you), carrying how many are
// in and the first person you follow among them
// (services/challengeService.js#firstFollowedIn), so the card reads "214
// people in, including Jonas". `entries` are useFriendsGroups' (every
// challenge you can see). Until the AppView answers, and while it is dark,
// there is no public one: null, never sample data. `active` false reads
// nothing (useFriendsGroups passes it until your own list is known). Never
// throws.
import { useEffect, useMemo, useState } from 'react'
import { firstFollowedIn } from '../services/challengeService.js'
import { getProfiles } from '../services/bskyService.js'
import { useTrackers } from '../state/trackerStore.js'
import { useAuth } from './useAuth.js'
import { useChallengeDiscovery } from './useChallengeDiscovery.js'
import { featuredChallenge, featuredFromDiscovery, firstName } from '../utils/friendsGroups.js'

export function useFeaturedChallenge(entries = [], now = new Date(), { active = true } = {}) {
  const own = featuredChallenge(entries)
  const { follows } = useTrackers()
  const { session } = useAuth()
  const viewerDid = session?.did || null
  // `active` false (your own list isn't known yet) reads nothing: `exclude` would leave yours in.
  const discovery = useChallengeDiscovery({ exclude: (entries || []).map((e) => e.uri), viewerDid, limit: 3, enabled: active })
  const dayKey = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}`
  const found = useMemo(
    () => (own ? null : featuredFromDiscovery(discovery.items, now)),
    // Whether it has started only moves by the day.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [own, discovery.items, dayKey],
  )
  const followKey = [...new Set((follows || []).map((f) => f?.value?.subject).filter((d) => typeof d === 'string' && d.startsWith('did:')))].sort().join(' ')
  const [including, setIncluding] = useState({ uri: null, name: '' })

  const uri = found?.uri || null
  useEffect(() => {
    if (!uri || !followKey) return undefined
    let alive = true
    ;(async () => {
      const did = await firstFollowedIn(uri, followKey.split(' '))
      if (!alive || !did) return
      const profiles = await getProfiles([did])
      if (!alive) return
      const name = firstName(profiles.get(did) || {})
      if (name) setIncluding({ uri, name })
    })()
    return () => {
      alive = false
    }
  }, [uri, followKey])

  if (own) return own
  if (!found) return null
  return including.uri === found.uri ? { ...found, including: including.name } : found
}

export default useFeaturedChallenge

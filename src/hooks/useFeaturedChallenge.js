// useFeaturedChallenge(entries, now): the challenge DD5's Friends rail
// features (data-map §6.11).
//
//   const featured = useFeaturedChallenge(entries, now)   // an entry, or null
//
// The next upcoming challenge of yours you haven't joined
// (utils/friendsGroups.js#featuredChallenge); else a community challenge you
// aren't in, under way or still to start (D-81, `community`:
// hooks/useCommunity.js); else the soonest public one still to start that you
// could join, from the AppView (hooks/useChallengeDiscovery: not yours, not
// one you're in, not invite only without you, nobody you blocked or who
// blocked you). Either of the last two carries how many are in and the first
// person you follow among them (hooks/useIncluding.js), so the card reads
// "214 people in, including Jonas". `entries` are useFriendsGroups' (every
// challenge you can see). Until the AppView answers, and while it is dark,
// there is no public one: null, never sample data. `active` false reads
// nothing (useFriendsGroups passes it until your own list is known). Never
// throws.
import { useMemo } from 'react'
import { useAuth } from './useAuth.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'
import { useChallengeDiscovery } from './useChallengeDiscovery.js'
import { useChallengePeople } from './useChallengePeople.js'
import { useIncluding } from './useIncluding.js'
import { featuredChallenge, featuredFromDiscovery } from '../utils/friendsGroups.js'

export function useFeaturedChallenge(entries = [], now = new Date(), { active = true, community = null } = {}) {
  const own = featuredChallenge(entries)
  const { session } = useAuth()
  const viewerDid = session?.did || null
  // `active` false (your own list isn't known yet) reads nothing: `exclude` would leave yours in.
  const discovery = useChallengeDiscovery({ exclude: (entries || []).map((e) => e.uri), viewerDid, limit: 3, enabled: active && !community })
  const dayKey = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}`
  const found = useMemo(
    () => (own || community ? null : featuredFromDiscovery(discovery.items, now)),
    // Whether it has started only moves by the day.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [own, community, discovery.items, dayKey],
  )
  const { count } = useChallengePeople(own ? null : community?.challenge, { enabled: active })
  const pick = own ? null : community ? { ...community, people: count || 0 } : found
  // Nobody is named until who blocked you is known.
  const blocks = useChallengeBlocks(viewerDid)
  const including = useIncluding(blocks.known ? pick?.uri || null : null, { blocked: blocks.blocked })

  if (own) return own
  return pick && including ? { ...pick, including } : pick
}

export default useFeaturedChallenge

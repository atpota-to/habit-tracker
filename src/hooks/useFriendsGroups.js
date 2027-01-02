// useFriendsGroups(now): what Friends shows under "Groups and challenges"
// (D11's carousel, DD5's rail and featured challenge; data-map §6.11).
//
//   { entries, groups, featured, community, own }
//
// - `entries`: every challenge you can see, ordered by utils/friendsGroups
//   (running ending soonest, upcoming, recently ended): the ones you created
//   (the store's `challenges`) and the ones you joined, read publicly off
//   their owners' PDSes (hooks/useHomeChallenges, cached for the session).
// - `groups`: your private groups (state/spaceStore), each with its name
//   (from its descriptor record, read once) and its member count when known
//   (read once for a group you own; only the owner may list members).
//   A group that runs a challenge you can see still lists once as a group.
// - `featured`: the next upcoming challenge you haven't joined, yours, a
//   community one (D-81, under way too) or a public one from the AppView
//   (hooks/useFeaturedChallenge), or null; null too until the store has loaded
//   your challenges (`own`), so it never offers Join on one you are in.
// - `community`: the community challenge to offer, an entry, or null: what a
//   phone, which has no featured card, puts first among its tiles.
// - `own`: hooks/useOwnRecords's word on the store's lists ('known' |
//   'wait' | 'offline' | 'failed'): an empty `entries` means none only once
//   it is 'known'.
import { useEffect, useMemo } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { loadMembers, loadSpaceLabel, useSpaces } from '../state/spaceStore.js'
import { useHomeChallenges } from './useHomeChallenges.js'
import { useTakenDown } from './useModerated.js'
import { useAuth } from './useAuth.js'
import { useFeaturedChallenge } from './useFeaturedChallenge.js'
import { challengeEntries, featuredFromCommunity } from '../utils/friendsGroups.js'
import { useCommunity } from './useCommunity.js'
import { useOwnRecords } from './useOwnRecords.js'

export function useFriendsGroups(now = new Date()) {
  const { challenges, participations } = useTrackers()
  const spaces = useSpaces()
  const own = useMemo(() => new Map((challenges || []).map((c) => [c.uri, c])), [challenges])
  const remoteUris = (participations || []).map((p) => p.value?.challenge).filter((u) => u && !own.has(u))
  const read = useHomeChallenges(remoteUris)
  // Less the ones a moderator hid, or whose maker isn't shown (D-66).
  const { session } = useAuth()
  const down = useTakenDown(session?.did || null, remoteUris)
  const remote = useMemo(() => (down.size ? new Map([...read].filter(([uri]) => !down.has(uri))) : read), [read, down])

  const dayKey = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}-${now.getHours()}`
  const entries = useMemo(
    () => challengeEntries({ challenges: [...(challenges || []), ...remote.values()], participations, now }),
    // The order only moves by the hour.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [challenges, remote, participations, dayKey],
  )

  const groupList = spaces.supported ? spaces.groups || [] : []
  const groupKey = groupList.map((g) => g.uri).join(' ')
  useEffect(() => {
    for (const g of groupList) {
      if (spaces.labelsBySpace[g.uri] === undefined) loadSpaceLabel(g.uri)
      // Only a group's owner can list its members; the count is read once.
      if (g.mine && spaces.membersBySpace[g.uri] === undefined) loadMembers(g.uri)
    }
    // The two maps are read as guards; both loaders cache what they read.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [groupKey])

  const groups = groupList.map((g) => ({
    uri: g.uri,
    mine: !!g.mine,
    name: spaces.labelsBySpace[g.uri] || 'A private group',
    members: Array.isArray(spaces.membersBySpace[g.uri]) ? spaces.membersBySpace[g.uri].length : null,
  }))

  const ownState = useOwnRecords()
  const known = ownState === 'known'
  const offered = useCommunity().challenges
  const community = useMemo(
    () => (known ? featuredFromCommunity(offered, (participations || []).map((p) => p.value?.challenge), now) : null),
    // What is over only moves by the day.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [known, offered, participations, dayKey],
  )
  const featured = useFeaturedChallenge(entries, now, { active: known, community })
  return { entries, groups, featured: known ? featured : null, community, own: ownState }
}

export default useFriendsGroups

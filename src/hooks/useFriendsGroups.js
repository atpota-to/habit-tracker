// useFriendsGroups(now): what Friends shows under "Groups and challenges"
// (D11's carousel, DD5's rail and featured challenge; data-map §6.11).
//
//   { entries, groups, featured, community, own }
//
// - `entries`: every challenge you can see, ordered by utils/friendsGroups
//   (running ending soonest, upcoming, recently ended): the ones you created
//   (the store's `challenges`) and the ones you joined, read publicly off
//   their owners' PDSes (hooks/useHomeChallenges, cached for the session).
// - `groups`: your Atmosphere Groups (state/groupStore), then your circles
//   (state/spaceStore), `{ key, kind, name, members }`, each with its name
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
import { useGroupStore } from '../state/groupStore.js'
import { useHomeChallenges } from './useHomeChallenges.js'
import { useTakenDown } from './useModerated.js'
import { useAuth } from './useAuth.js'
import { useFeaturedChallenge } from './useFeaturedChallenge.js'
import { useSpaceKind } from './useSpaceKind.js'
import { groupName, memberCount } from '../utils/atgroups.js'
import { challengeEntries, featuredFromCommunity } from '../utils/friendsGroups.js'
import { NAMELESS_CIRCLE } from '../utils/groupKind.js'
import { useCommunity } from './useCommunity.js'
import { useOwnRecords } from './useOwnRecords.js'

export function useFriendsGroups(now = new Date()) {
  const { challenges, participations } = useTrackers()
  const spaces = useSpaces()
  const atgroups = useGroupStore()
  const kindOf = useSpaceKind()
  const own = useMemo(() => new Map((challenges || []).map((c) => [c.uri, c])), [challenges])
  const remoteUris = (participations || []).map((p) => p.value?.challenge).filter((u) => u && !own.has(u))
  const read = useHomeChallenges(remoteUris)
  // Less the ones a moderator hid, or whose maker isn't shown (D-66).
  const { session } = useAuth()
  const down = useTakenDown(session?.did || null, remoteUris)
  const remote = useMemo(() => (down.size ? new Map([...read].filter(([uri]) => !down.has(uri))) : read), [read, down])

  const dayKey = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}-${now.getHours()}`
  const entries = useMemo(
    () => challengeEntries({ challenges: [...(challenges || []), ...remote.values()], participations, now, kindOf }),
    // The order only moves by the hour.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [challenges, remote, participations, dayKey, kindOf],
  )

  // A group's own tracker space is the group, listed by its account.
  const groupList = spaces.supported ? (spaces.groups || []).filter((g) => kindOf(g.uri) === 'circle') : []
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

  const circles = groupList.map((g) => ({
    key: g.uri,
    kind: 'circle',
    name: spaces.labelsBySpace[g.uri] || NAMELESS_CIRCLE,
    members: Array.isArray(spaces.membersBySpace[g.uri]) ? spaces.membersBySpace[g.uri].length : null,
  }))
  const groups = [
    ...atgroups.mine.map((did) => {
      const e = atgroups.groups[did]
      return { key: e?.handle || did, kind: 'group', name: groupName(e?.profile, e?.handle), members: memberCount(e) }
    }),
    ...circles,
  ]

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

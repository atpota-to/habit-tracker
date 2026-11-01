// useFriendsGroups(now): what Friends shows under "Groups and challenges"
// (D11's carousel, DD5's rail and featured challenge; data-map §6.11).
//
//   { entries, groups, featured, own }
//
// - `entries`: every challenge you can see, ordered by utils/friendsGroups
//   (running ending soonest, upcoming, recently ended): the ones you created
//   (the store's `challenges`) and the ones you joined, read publicly off
//   their owners' PDSes (hooks/useHomeChallenges, cached for the session).
// - `groups`: your private groups (state/spaceStore), both kinds, each with
//   its name (an app-made group's from its owner's descriptor record, a
//   group host's from the host) and how many are in it when known (an
//   app-made group's published member list, which every member can read; a
//   group host's count). `kind`, `added` and `joined` say which: a group on
//   a group host that hasn't added this app holds nothing yet. A group that
//   runs a challenge you can see still lists once as a group.
// - `featured`: the next upcoming challenge you haven't joined, yours or a
//   public one from the AppView (hooks/useFeaturedChallenge), or null; null
//   too until the store has loaded your challenges (`own`), so it never
//   offers Join on one you are in.
// - `own`: hooks/useOwnRecords's word on the store's lists ('known' |
//   'wait' | 'offline' | 'failed'): an empty `entries` means none only once
//   it is 'known'.
import { useEffect, useMemo } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { loadMembers, loadSpaceLabel, useSpaces } from '../state/spaceStore.js'
import { useHomeChallenges } from './useHomeChallenges.js'
import { useFeaturedChallenge } from './useFeaturedChallenge.js'
import { challengeEntries } from '../utils/friendsGroups.js'
import { useOwnRecords } from './useOwnRecords.js'

// A row's name: an app-made group's from its owner's descriptor record (the
// labels), else 'A private group'; a group host's group is named by the
// host (its display name, else its handle), the name the device last knew
// while the host is held up or down (spaceStore keeps it in its cache), else
// 'A group' (it may be open to anyone, so never 'private').
export function groupName(g, labels = {}) {
  const known = String(labels?.[g.uri] || g.name || '').trim()
  if (known) return known
  if (g.kind === 'hosted') return String(g.handle || '').trim() || 'A group'
  return 'A private group'
}

export function useFriendsGroups(now = new Date()) {
  const { challenges, participations } = useTrackers()
  const spaces = useSpaces()
  const own = useMemo(() => new Map((challenges || []).map((c) => [c.uri, c])), [challenges])
  const remoteUris = (participations || []).map((p) => p.value?.challenge).filter((u) => u && !own.has(u))
  const remote = useHomeChallenges(remoteUris)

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
      if (g.kind !== 'own') continue
      // Both loaders dedupe and cache what they find; a miss is asked again later.
      if (!spaces.labelsBySpace[g.uri]) loadSpaceLabel(g.uri)
      if (spaces.membersBySpace[g.uri] === undefined && spaces.membersStateBySpace?.[g.uri] !== 'loading') loadMembers(g.uri)
    }
    // The maps are read as guards.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [groupKey])

  const groups = groupList.map((g) => {
    const list = spaces.membersBySpace[g.uri]
    const count = Array.isArray(list) && list.length ? list.length : g.kind === 'hosted' && Number(g.memberCount) > 0 ? Number(g.memberCount) : null
    return {
      uri: g.uri,
      kind: g.kind,
      mine: !!g.mine,
      joined: !!g.joined,
      added: g.kind === 'hosted' ? !!g.added : true,
      handle: g.handle || null,
      name: groupName(g, spaces.labelsBySpace),
      members: count,
    }
  })

  // Your challenges in your groups too (useOwnRecords' `spaces`).
  const ownState = useOwnRecords({ spaces: true })
  const featured = useFeaturedChallenge(entries, now, { active: ownState === 'known' })
  return { entries, groups, featured: ownState === 'known' ? featured : null, own: ownState }
}

export default useFriendsGroups

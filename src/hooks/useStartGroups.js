import { useMemo } from 'react'
import { useSpaces } from '../state/spaceStore.js'
import { useGroupStore } from '../state/groupStore.js'
import { groupName, trackerSpaceOf } from '../utils/atgroups.js'

/**
 * The groups you can start a challenge in: your own private groups, then the
 * Atmosphere Groups you're in that have a tracker space (docs/GROUPS.md; a
 * challenge there is for every member). `[{ uri, skey, name, atgrp? }]`, `uri`
 * the space it would be kept in.
 */
export function useStartGroups() {
  const spaces = useSpaces()
  const atgroups = useGroupStore()
  return useMemo(() => {
    const friends = (spaces.groups || []).filter((g) => g.mine).map((g) => ({ uri: g.uri, skey: g.skey, name: spaces.labelsBySpace?.[g.uri] || '' }))
    const own = atgroups.mine
      .map((d) => atgroups.groups[d])
      .filter(Boolean)
      .map((e) => ({ e, uri: trackerSpaceOf(e.roster) || e.trackerSpace || null }))
      .filter((x) => x.uri)
      .map(({ e, uri }) => ({ uri, skey: uri.split('/').pop(), name: groupName(e.profile, e.handle), atgrp: true }))
    return [...friends, ...own]
  }, [spaces.groups, spaces.labelsBySpace, atgroups.mine, atgroups.groups])
}

export default useStartGroups

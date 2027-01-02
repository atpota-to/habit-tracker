// useSpaceKind(): which of the two kinds a space is, for what a screen calls
// it (utils/groupKind.js#spaceKind; D-84): `kindOf(space)` is 'group',
// 'circle' or null, worked out again when your groups change.
//
// useSpaceName(): a space's name on screen, `nameOf(space)`: a group's own (its
// tracker space has none), a circle's as its owner wrote it, '' until it's read.
//
// useCanStartGroup(): whether a group can be started here besides a circle, by
// what the session said (a group host is set), so nothing is asked for it. New
// group itself reads the host (state/groupStore.js#loadHost).
import { useCallback } from 'react'
import { useGroupStore } from '../state/groupStore.js'
import { useSpaces } from '../state/spaceStore.js'
import { groupDidOfSpace, groupName } from '../utils/atgroups.js'
import { spaceKind } from '../utils/groupKind.js'
import { useAuth } from './useAuth.js'

export function useSpaceKind() {
  const { mine, groups } = useGroupStore()
  return useCallback((space) => (space ? spaceKind(space, { mine, groups }) : null), [mine, groups])
}

export function useSpaceName() {
  const { mine, groups } = useGroupStore()
  const { labelsBySpace } = useSpaces()
  return useCallback(
    (space) => {
      if (!space) return ''
      if (spaceKind(space, { mine, groups }) !== 'group') return labelsBySpace?.[space] || ''
      const e = groups[groupDidOfSpace(space)]
      return groupName(e?.profile, e?.handle)
    },
    [mine, groups, labelsBySpace],
  )
}

export function useCanStartGroup() {
  const { status } = useGroupStore()
  const { oauthClient } = useAuth()
  return status !== 'off' && status !== 'idle' && !!oauthClient?.capabilities?.groupHost
}

export default useSpaceKind

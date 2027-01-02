// What the Invite sheet can invite someone to beside the app (D-77): your
// challenges that haven't ended and your Atmosphere Groups people can get into
// from a link (utils/inviteTargets.js#inviteTargets has the rules). `to` is
// the one it was opened for, which is listed first whatever the lists say: a
// group's page knows its group before the list has read it.
//
//   const { targets, loading } = useInviteTargets(to)
import { useMemo } from 'react'
import { useAtGroups } from './useAtGroups.js'
import { useChallengeList } from './useChallengeList.js'
import { useMinute } from './useMinute.js'
import { phaseOf, whenWords } from '../utils/groups.js'
import { inviteTargets } from '../utils/inviteTargets.js'

export function useInviteTargets(to = null) {
  const now = useMinute()
  const { items, loading } = useChallengeList(now)
  const { rows, groups } = useAtGroups()
  const targets = useMemo(() => {
    const all = inviteTargets({
      challenges: items,
      groups: rows.map((g) => ({ ...g, policy: groups[g.did]?.profile?.config?.joinPolicy || null })),
      phase: (v) => phaseOf(v, now),
      when: (v) => whenWords(v, now),
    })
    return to ? [all.find((t) => t.id === to.id) || to, ...all.filter((t) => t.id !== to.id)] : all
  }, [items, rows, groups, now, to])
  return { targets, loading }
}

export default useInviteTargets

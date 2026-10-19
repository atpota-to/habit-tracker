// useGroupRows(): your private groups (atproto group spaces) for D12, each
// with its name, how many members it has and what it is doing together.
//
//   const { supported, status, groups } = useGroupRows()
//   groups: [{ uri, name, mine, members: number | null, challenge: { uri, value } | null }]
//
// The name comes from the group's descriptor record (spaceStore#loadSpaceLabel,
// one read the first time, then cached); the member count from
// spaceStore#loadMembers (a member who isn't the group's owner may be refused
// the list, which leaves the count unknown, never a false 0). The challenge
// is the first one held in that space that you made or joined: the store
// holds your own records there. Reads are NET; offline the last known name
// and count stay.
import { useEffect, useMemo } from 'react'
import { loadMembers, loadSpaceLabel, useSpaces } from '../state/spaceStore.js'
import { spaceOf, useTrackers } from '../state/trackerStore.js'
import { spaceOfUri } from '../utils/spaceUri.js'
import { dayOf, phaseOf, rankRows } from '../utils/groups.js'
import { useSpaceLeaderboard } from './useSpaceLeaderboard.js'

const asked = new Set()

export function useGroupRows(now = new Date()) {
  const spaces = useSpaces()
  const { challenges, participations } = useTrackers()

  const uris = (spaces.groups || []).map((g) => g.uri).join(' ')
  useEffect(() => {
    for (const uri of uris ? uris.split(' ') : []) {
      if (asked.has(uri)) continue
      asked.add(uri)
      loadSpaceLabel(uri).catch(() => {})
      loadMembers(uri).catch(() => {})
    }
  }, [uris])

  const day = now.toDateString()
  const groups = useMemo(() => {
    const today = new Date(day)
    return (spaces.groups || []).map((g) => {
      const inside = (challenges || []).filter((c) => spaceOf(c) === g.uri)
      const joinedUris = new Set((participations || []).filter((p) => spaceOfUri(p.value?.challenge) === g.uri).map((p) => p.value.challenge))
      const pool = [...inside.filter((c) => joinedUris.has(c.uri)), ...inside.filter((c) => !joinedUris.has(c.uri))]
      // A running one first, else the next to start, else the latest.
      const rank = (c) => ({ active: 0, upcoming: 1, ended: 2 })[phaseOf(c.value, today)]
      const challenge = [...pool].sort((a, b) => rank(a) - rank(b) || String(dayOf(a.value?.endDate)).localeCompare(String(dayOf(b.value?.endDate))))[0] || null
      const members = spaces.membersBySpace?.[g.uri]
      return {
        uri: g.uri,
        name: spaces.labelsBySpace?.[g.uri] || '',
        mine: !!g.mine,
        members: Array.isArray(members) && members.length ? members.length : null,
        challenge,
      }
    })
  }, [spaces, challenges, participations, day])

  return { supported: !!spaces.supported, status: spaces.status, groups, busy: !!spaces.busy }
}

/**
 * A private group's board for one of its challenges (hooks/useSpaceLeaderboard:
 * assembled from the members' repos, so it works today), ranked by the
 * challenge's rule (utils/groups.js#rankRows), with your row marked.
 *
 *   const { ranked, rows, loading, partial, error } = useGroupBoard(challenge, myDid)
 *   ranked: [{ id, did, name, current, progress, status, you, rank }]
 *
 * A challenge that isn't in a space (or `active` false) reads nothing.
 */
export function useGroupBoard(challenge, myDid, active = true) {
  const board = useSpaceLeaderboard(active && challenge && spaceOf(challenge) ? challenge : null)
  const ranked = useMemo(() => {
    if (!challenge) return []
    const rows = (board.rows || []).map((r) => ({
      id: r.did,
      did: r.did,
      name: r.displayName,
      current: r.status?.current ?? null,
      progress: r.status?.progress ?? null,
      status: r.status,
      you: !!myDid && r.did === myDid,
    }))
    return rankRows(rows, challenge.value)
  }, [board.rows, challenge, myDid])
  return { ...board, ranked }
}

export default useGroupRows

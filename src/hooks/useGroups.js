// useGroupRows(): your private groups (atproto group spaces) for D12, each
// with its name, how many members it has and what it is doing together.
//
//   const { supported, status, groups } = useGroupRows()
//   groups: [{ uri, name, mine, members: number | null, memberList: [{ did }] | null,
//              challenge: { uri, value } | null, challenges: [{ uri, value }],
//              challengesState: 'loading' | 'ready' | 'error' }]
//
// The name comes from the group's descriptor record (spaceStore#loadSpaceLabel,
// one read the first time, then cached); the members from
// spaceStore#loadMembers (a member who isn't the group's owner may be refused
// the list, which leaves the count unknown, never a false 0). The group's
// challenges are read across every member's repo (the BFF's /spaces/read,
// loadGroupChallenges below): a member who isn't the owner holds none of them
// in their own repo, so the store's `challenges` alone would leave their row
// at "Nothing running yet". Your own records in the space (the store's) are
// folded in, so one you just made shows before the read. `challenge` is the
// one the row names: a running one first (yours or one you joined before
// others), else the next to start, else the latest. Reads are NET; offline
// the last known name, count and challenges stay.
import { useCallback, useEffect, useMemo, useState } from 'react'
import { loadMembers, loadSpaceLabel, useSpaces } from '../state/spaceStore.js'
import { useGroupStore } from '../state/groupStore.js'
import { spaceOf, useTrackers } from '../state/trackerStore.js'
import { spaceKind } from '../utils/groupKind.js'
import { spaceOfUri } from '../utils/spaceUri.js'
import { dayOf, phaseOf, rankRows } from '../utils/groups.js'
import { personName } from '../utils/groupMembers.js'
import { useAuth } from './useAuth.js'
import { useProfiles } from './useProfiles.js'
import { useSpaceLeaderboard } from './useSpaceLeaderboard.js'
import { groupChallengesOf, isGroupReadInflight, loadGroupChallenges, useGroupCacheVersion } from './useGroupsChallenges.js'

const asked = new Set()

// The group-challenge cache lives in its own module (no store import), so
// useChallengeRecord can read through it without pulling in the boards.
export { forgetGroupChallenge, groupChallengeByUri, groupChallengesOf, loadGroupChallenges, useGroupCacheVersion } from './useGroupsChallenges.js'

// Running first (ending soonest), then the next to start, then the latest to end.
const PHASE = { active: 0, upcoming: 1, ended: 2 }
function sortGroupChallenges(list, today) {
  return [...list].sort((a, b) => {
    const pa = PHASE[phaseOf(a.value, today)]
    const pb = PHASE[phaseOf(b.value, today)]
    if (pa !== pb) return pa - pb
    const ka = String(dayOf(pa === 1 ? a.value?.startDate : a.value?.endDate))
    const kb = String(dayOf(pb === 1 ? b.value?.startDate : b.value?.endDate))
    return pa === 2 ? kb.localeCompare(ka) : ka.localeCompare(kb)
  })
}

export function useGroupRows(now = new Date()) {
  const spaces = useSpaces()
  const atgroups = useGroupStore()
  const { oauthClient } = useAuth()
  const { challenges, participations } = useTrackers()
  const version = useGroupCacheVersion()

  // A tracker space under an Atmosphere Group belongs on that group's page
  // (hooks/useAtGroups.js), not among the friends groups anchored on people.
  const friendsGroups = useMemo(
    () => (spaces.groups || []).filter((g) => spaceKind(g.uri, atgroups) === 'circle'),
    [spaces.groups, atgroups.mine, atgroups.groups],
  )
  const uris = friendsGroups.map((g) => g.uri).join(' ')
  useEffect(() => {
    for (const uri of uris ? uris.split(' ') : []) {
      if (!asked.has(uri)) {
        asked.add(uri)
        loadSpaceLabel(uri).catch(() => {})
        loadMembers(uri).catch(() => {})
      }
      if (groupChallengesOf(uri)?.status !== 'ready') loadGroupChallenges(oauthClient, uri)
    }
  }, [uris, oauthClient])

  const day = now.toDateString()
  const groups = useMemo(() => {
    const today = new Date(day)
    return friendsGroups.map((g) => {
      const own = (challenges || []).filter((c) => spaceOf(c) === g.uri)
      const read = groupChallengesOf(g.uri)
      const byUri = new Map((read?.challenges || []).map((c) => [c.uri, c]))
      for (const c of own) byUri.set(c.uri, c)
      const inside = sortGroupChallenges([...byUri.values()], today)
      const joinedUris = new Set((participations || []).filter((p) => spaceOfUri(p.value?.challenge) === g.uri).map((p) => p.value.challenge))
      const challenge = inside.find((c) => joinedUris.has(c.uri) && phaseOf(c.value, today) !== 'ended') || inside[0] || null
      const members = spaces.membersBySpace?.[g.uri]
      return {
        uri: g.uri,
        name: spaces.labelsBySpace?.[g.uri] || '',
        mine: !!g.mine,
        members: Array.isArray(members) && members.length ? members.length : null,
        memberList: Array.isArray(members) && members.length ? members : null,
        challenge,
        challenges: inside,
        challengesState: read ? read.status : isGroupReadInflight(g.uri) || oauthClient?.readSpace ? 'loading' : 'error',
      }
    })
  }, [spaces, friendsGroups, challenges, participations, day, version, oauthClient]) // eslint-disable-line react-hooks/exhaustive-deps

  return { supported: !!spaces.supported, status: spaces.status, groups, busy: !!spaces.busy }
}

/**
 * A private group's board for one of its challenges (hooks/useSpaceLeaderboard:
 * assembled from the members' repos, so it works today), ranked by the
 * challenge's rule (utils/groups.js#rankRows), with your row marked.
 *
 *   const { ranked, rows, loading, partial, error } = useGroupBoard(challenge, myDid)
 *   ranked: [{ id, did, name, avatar, trackerUri, current, progress, status, days, you, rank }]
 *   (name: the one they joined with, else Bluesky's, as the picture is)
 *   (days: the member's days for the challenge's lines, utils/challengeLines.js)
 *   (trackerUri: the tracker each member counts with, in the space)
 *
 * A challenge that isn't in a space (or `active` false) reads nothing.
 */
export function useGroupBoard(challenge, myDid, active = true) {
  const board = useSpaceLeaderboard(active && challenge && spaceOf(challenge) ? challenge : null)
  const people = useProfiles((board.rows || []).map((r) => r.did))
  const ranked = useMemo(() => {
    if (!challenge) return []
    const byDid = new Map(people.map((p) => [p.did, p]))
    const rows = (board.rows || []).map((r) => ({
      id: r.did,
      did: r.did,
      name: r.displayName || personName(byDid.get(r.did), null),
      avatar: byDid.get(r.did)?.avatar || '',
      trackerUri: r.trackerUri || null,
      current: r.status?.current ?? null,
      progress: r.status?.progress ?? null,
      status: r.status,
      days: r.days || null,
      you: !!myDid && r.did === myDid,
    }))
    return rankRows(rows, challenge.value)
  }, [board.rows, people, challenge, myDid])
  return { ...board, ranked }
}

/**
 * One group space for its page: the row useGroupRows builds for it (or a
 * bare one while the spaces load), re-reading its members and challenges
 * when the page opens online, so a change someone else made shows
 * (`challenges: false` leaves those be, for the page of its members).
 * `retry()` reads them again (a Try again after a read that failed).
 * `called` is its name, '' for one that never got one: the owner's descriptor
 * folder is in their own repo in the space, so the store has it before the
 * label is read.
 */
export function useGroup(uri, now = new Date(), { challenges: itsChallenges = true } = {}) {
  const state = useGroupRows(now)
  const { folders } = useTrackers()
  const { oauthClient } = useAuth()
  const [fresh, setFresh] = useState(false)
  const [nonce, setNonce] = useState(0)
  useEffect(() => {
    if (!uri) return
    let alive = true
    loadMembers(uri)
      .catch(() => {})
      .finally(() => alive && setFresh(true))
    if (itsChallenges) loadGroupChallenges(oauthClient, uri, { force: true })
    return () => {
      alive = false
    }
  }, [uri, oauthClient, nonce, itsChallenges])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  const group = state.groups.find((g) => g.uri === uri) || null
  const descriptor = group?.mine ? (folders || []).find((f) => spaceOf(f) === uri && f.value?.name) : null
  return { ...state, group, called: group?.name || descriptor?.value?.name || '', membersLoaded: fresh, retry }
}

export default useGroupRows

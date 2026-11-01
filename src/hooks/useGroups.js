// useGroupRows(): your private groups for D12, both kinds (the ones this app
// made, and Open Social groups on a group host), each with its name, how
// many are in it and what it is doing together.
//
//   const { supported, status, groups, hosted, lookup } = useGroupRows()
//   groups: [{ ...the group row (state/spaceStore.js: uri, kind, authority,
//              mine, joined, name, and a hosted group's handle, url, host,
//              canAdd, added, stuck, private, open, access, deactivated,
//              vouched, hostRefused),
//              members: number | null, memberList: [{ did, joined, … }] | null,
//              membersPartial: the last read of who is in it came back in
//              part (spaceStore#membersPartialBySpace): `members` and
//              `memberList` are who was found, and someone may be missing,
//              refused: code | null,
//              challenge: { uri, value } | null, challenges: [{ uri, value }],
//              challengesState: 'loading' | 'ready' | 'error' | 'refused',
//              challengesPartial: the last read of its challenges came back
//              in part (a member's server didn't answer): one may be
//              missing, so none isn't "Nothing running yet" }]
//
// An app-made group's name comes from its owner's descriptor record
// (spaceStore#loadSpaceLabel: one read, cached once found, asked again a
// while after a miss), a hosted group's from its host. Who is in it from
// spaceStore#loadMembers (the owner first; a member who isn't the owner
// sees only who has joined), or a hosted group's roster; a count is never a
// false 0. The group's challenges are read across every member's repo (the
// BFF's /spaces/read, loadGroupChallenges below): a member who isn't the
// owner holds none of them in their own repo, so the store's `challenges`
// alone would leave their row at "Nothing running yet". Your own records in
// the space (the store's) are folded in, so one you just made shows before
// the read. `challenge` is the one the row names: a running one first (yours
// or one you joined before others), else the next to start, else the latest.
// A hosted group not added yet has nothing to read. Reads are NET; offline
// the last known name, count and challenges stay.
import { useCallback, useEffect, useMemo, useState } from 'react'
import { groupConfirmed, groupRowFor, joinGroup, loadMembers, loadSpaceLabel, openGroup, refreshHostedGroup, useSpaces } from '../state/spaceStore.js'
import { spaceOf, useTrackers } from '../state/trackerStore.js'
import { groupKindOf, spaceOfUri } from '../utils/spaceUri.js'
import { dayOf, phaseOf, rankRows } from '../utils/groups.js'
import { useAuth } from './useAuth.js'
import { useProfiles } from './useProfiles.js'
import { useSpaceLeaderboard } from './useSpaceLeaderboard.js'
import { groupChallengesOf, isGroupReadInflight, loadGroupChallenges, useGroupCacheVersion } from './useGroupsChallenges.js'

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

// Is there anything of the group's to read? A hosted group's space exists
// only once this app was added to it.
const readable = (g) => g && (g.kind === 'own' || (g.kind === 'hosted' && g.added))

/** A group row with its name, people and challenges, for any row the store has (in your list or opened from a link). */
function fullRow(g, ctx) {
  const { spaces, challenges, participations, today, oauthClient } = ctx
  const own = (challenges || []).filter((c) => spaceOf(c) === g.uri)
  const read = readable(g) ? groupChallengesOf(g.uri) : { status: 'ready', challenges: [] }
  const byUri = new Map((read?.challenges || []).map((c) => [c.uri, c]))
  for (const c of own) byUri.set(c.uri, c)
  const inside = sortGroupChallenges([...byUri.values()], today)
  const joinedUris = new Set((participations || []).filter((p) => spaceOfUri(p.value?.challenge) === g.uri).map((p) => p.value.challenge))
  const challenge = inside.find((c) => joinedUris.has(c.uri) && phaseOf(c.value, today) !== 'ended') || inside[0] || null
  const members = spaces.membersBySpace?.[g.uri]
  const count = Array.isArray(members) && members.length ? members.length : g.kind === 'hosted' && Number(g.memberCount) > 0 ? Number(g.memberCount) : null
  const refused = spaces.refusedBySpace?.[g.uri] || (read?.status === 'refused' ? read.refused : null) || null
  return {
    ...g,
    name: spaces.labelsBySpace?.[g.uri] || g.name || '',
    mine: !!g.mine,
    members: count,
    memberList: Array.isArray(members) && members.length ? members : null,
    membersPartial: !!spaces.membersPartialBySpace?.[g.uri],
    refused,
    challenge,
    challenges: inside,
    challengesState: read ? read.status : isGroupReadInflight(g.uri) || oauthClient?.readSpace ? 'loading' : 'error',
    // A member's server didn't answer the read (or a cap cut it): a
    // challenge may be missing, so none in it isn't "Nothing running yet".
    challengesPartial: !!read?.partial,
  }
}

export function useGroupRows(now = new Date()) {
  const spaces = useSpaces()
  const { oauthClient } = useAuth()
  const { challenges, participations } = useTrackers()
  const version = useGroupCacheVersion()

  // Names and people are asked for each time the list changes; the store
  // dedupes and caches what it finds, so a miss is asked again later.
  const rows = spaces.groups || []
  const key = rows.map((g) => `${g.uri}:${readable(g) ? 1 : 0}`).join(' ')
  useEffect(() => {
    for (const g of rows) {
      if (!readable(g)) continue
      if (!spaces.labelsBySpace?.[g.uri]) loadSpaceLabel(g.uri).catch(() => {})
      if (g.kind === 'own' && spaces.membersBySpace?.[g.uri] === undefined && spaces.membersStateBySpace?.[g.uri] !== 'loading') loadMembers(g.uri).catch(() => {})
      // Never read, a read that failed, or one that came back in part (the
      // cache keeps a partial read as ready, so it is asked for afresh).
      const read = groupChallengesOf(g.uri)
      if (!read || read.status === 'error' || read.partial) loadGroupChallenges(oauthClient, g.uri, { force: !!read?.partial })
    }
    // `key` stands for the rows; the maps are read as guards.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, oauthClient])

  const day = now.toDateString()
  const groups = useMemo(() => {
    const ctx = { spaces, challenges, participations, today: new Date(day), oauthClient }
    return rows.map((g) => fullRow(g, ctx))
  }, [spaces, challenges, participations, day, version, oauthClient]) // eslint-disable-line react-hooks/exhaustive-deps

  return { supported: !!spaces.supported, status: spaces.status, groups, busy: !!spaces.busy, hosted: spaces.hosted, lookup: !!spaces.lookup }
}

/**
 * A private group's board for one of its challenges (hooks/useSpaceLeaderboard:
 * assembled from the members' repos, so it works today), ranked by the
 * challenge's rule (utils/groups.js#rankRows), with your row marked.
 *
 *   const { ranked, rows, loading, partial, error, refused } = useGroupBoard(challenge, myDid)
 *   ranked: [{ id, did, name, trackerUri, current, progress, status, you, rank }]
 *   (trackerUri: the tracker each member counts with, in the space)
 *
 * Names are never the self-declared one a participant record carries: a
 * hosted group's come from its host's roster, an app-made group's from each
 * member's profile (as the group page's members do). A challenge that isn't
 * in a space (or `active` false) reads nothing.
 */
export function useGroupBoard(challenge, myDid, active = true) {
  const space = challenge ? spaceOf(challenge) : null
  const board = useSpaceLeaderboard(active && space ? challenge : null)
  const sp = useSpaces()
  const roster = space ? sp.membersBySpace?.[space] || null : null
  const hosted = groupKindOf(space) === 'hosted'
  const dids = useMemo(() => (hosted ? [] : (board.rows || []).map((r) => r.did).filter((d) => d && d !== myDid)), [hosted, board.rows, myDid])
  const profiles = useProfiles(dids)
  const ranked = useMemo(() => {
    if (!challenge) return []
    const fromRoster = new Map((roster || []).map((m) => [m.did, m.name || (m.handle ? `@${m.handle}` : null)]))
    const fromProfile = new Map((profiles || []).map((p) => [p.did, p.displayName || (p.handle ? `@${p.handle}` : null)]))
    const rows = (board.rows || []).map((r) => ({
      id: r.did,
      did: r.did,
      name: fromRoster.get(r.did) || fromProfile.get(r.did) || null,
      trackerUri: r.trackerUri || null,
      current: r.status?.current ?? null,
      progress: r.status?.progress ?? null,
      status: r.status,
      you: !!myDid && r.did === myDid,
    }))
    return rankRows(rows, challenge.value)
  }, [board.rows, challenge, myDid, roster, profiles])
  return { ...board, ranked }
}

/**
 * One group for its page (design §6.5), always by its space URI
 * (`?group=<space uri>`):
 *
 *   const { status, refused, group, confirm, join, joining, membersLoaded,
 *           retry, … } = useGroup(uri)
 *   status: 'loading'    the spaces are still being checked, or a link is
 *                        being opened
 *           'confirm'    a group link that isn't in your list: nothing has
 *                        been read; `confirm()` opens it (SPACE_COPY
 *                        .openUnknown says what that tells whom)
 *           'ready'      one of yours (`group` is its row)
 *           'invitee'    an app-made group you can read but haven't joined:
 *                        `join()` (NET; spaceStore#joinGroup)
 *           'refused'    with `refused`: the refusal's code
 *                        (utils/spacesView.js#groupRefusedWords; a hosted
 *                        group whose host says you're a member but that
 *                        refused the read is 'closed-to-members'), or
 *                        'unsupported' where spaces don't work here
 *           'error'      the link couldn't be opened just now: `retry()`
 *
 * Opened online, its members and challenges are read again, so a change
 * someone else made shows. `retry()` reads them again (a Try again after a
 * read that failed).
 */
export function useGroup(uri, now = new Date()) {
  const state = useGroupRows(now)
  const sp = useSpaces()
  const { oauthClient } = useAuth()
  const { challenges, participations } = useTrackers()
  const version = useGroupCacheVersion()
  const [fresh, setFresh] = useState(false)
  const [nonce, setNonce] = useState(0)
  const [joining, setJoining] = useState(false)
  const kind = groupKindOf(uri)
  const listedRow = state.groups.find((g) => g.uri === uri) || null
  const visit = uri ? sp.visits?.[uri] : undefined
  const known = sp.status === 'ready' || sp.status === 'unsupported'

  // A visited group (opened from a link, not in your list) as a row too:
  // the store's row for it, with what its host said of a hosted one.
  const day = now.toDateString()
  const visitedRow = useMemo(() => {
    if (listedRow || !uri || !kind || !visit || (visit.status !== 'invitee' && visit.status !== 'ready')) return null
    const base = groupRowFor(uri, sp)
    return base ? fullRow(base, { spaces: sp, challenges, participations, today: new Date(day), oauthClient }) : null
  }, [listedRow, uri, kind, visit, sp, challenges, participations, day, version, oauthClient]) // eslint-disable-line react-hooks/exhaustive-deps
  const group = listedRow || visitedRow

  // Opened online: read its members and challenges again. A group on a
  // group host is read afresh from its host (that one group: whether this
  // app is added, who can read it, who is in it), added or not; an app-made
  // group's members from the group itself.
  const reading = !!group && readable(group)
  const hasGroup = !!group
  useEffect(() => {
    if (!uri || !hasGroup || (!reading && kind !== 'hosted')) return undefined
    let alive = true
    const people = kind === 'hosted' ? refreshHostedGroup(uri) : loadMembers(uri)
    Promise.resolve(people)
      .catch(() => {})
      .finally(() => alive && setFresh(true))
    if (reading) loadGroupChallenges(oauthClient, uri, { force: true })
    return () => {
      alive = false
    }
  }, [uri, hasGroup, reading, oauthClient, nonce, kind])

  const confirm = useCallback(() => (uri ? openGroup(uri) : Promise.resolve(null)), [uri])
  const join = useCallback(async () => {
    if (!uri || joining) return { ok: false }
    setJoining(true)
    try {
      return await joinGroup(uri)
    } finally {
      setJoining(false)
    }
  }, [uri, joining])
  const retry = useCallback(() => {
    if (uri && !listedRow && visit?.status === 'error') openGroup(uri)
    setNonce((n) => n + 1)
  }, [uri, listedRow, visit])

  // What the page shows.
  let status
  let refused = null
  if (!uri || !kind) {
    status = 'refused'
    refused = 'not-member'
  } else if (!known) status = 'loading'
  else if (!sp.supported) {
    status = 'refused'
    refused = 'unsupported'
  } else if (listedRow) {
    refused = listedRow.refused || (listedRow.kind === 'hosted' ? listedRow.hostRefused : null) || null
    // A hosted group whose host no longer lists you as a member (you left on
    // its site, or were taken out): not open to you, whatever you hold there.
    if (!refused && listedRow.kind === 'hosted' && listedRow.vouched === false) refused = 'not-member'
    // A hosted group whose host says you're in it but whose read was refused.
    if (refused === 'not-member' && listedRow.kind === 'hosted' && listedRow.vouched) refused = 'closed-to-members'
    if (listedRow.kind === 'hosted' && listedRow.deactivated) refused = 'deactivated'
    status = refused ? 'refused' : 'ready'
  } else if (!visit) status = groupConfirmed(uri) ? 'loading' : 'confirm'
  else if (visit.status === 'loading') status = 'loading'
  else if (visit.status === 'error') status = 'error'
  else if (visit.status === 'refused') {
    status = 'refused'
    refused = visit.refused || 'not-member'
  } else {
    refused = sp.refusedBySpace?.[uri] || null
    status = refused ? 'refused' : visit.status === 'invitee' ? 'invitee' : 'ready'
  }

  return { ...state, status, refused, group, confirm, join, joining, membersLoaded: fresh, retry }
}

export default useGroupRows

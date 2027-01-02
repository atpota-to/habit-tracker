// Atmosphere Groups for the screens (docs/GROUPS.md), over state/groupStore.js.
//
//   useAtGroups()            the store, plus `rows`: your groups for the list
//   useAtGroup(ref)          one group by handle or DID: resolves, reads its
//                            profile, roster and members as the page opens
//                            (what isn't held alone for the page of its
//                            members, and going back to the group from there),
//                            and this person's group session where they
//                            manage it
//   useGroupAvatar(did, a)   its picture, read with your space credential
//   useTrackerSpaceGroup(space, now)
//                            the group's tracker space shaped like a friends
//                            group's row (useGroups), so the page draws its
//                            challenges with the same blocks
import { useCallback, useEffect, useMemo, useState } from 'react'
import { useNavigationType } from 'react-router-dom'
import { getGroupState, loadFound, loadGroup, loadSession, resolveGroupRef, useGroupStore } from '../state/groupStore.js'
import { blockedDids, spaceOf, useTrackers } from '../state/trackerStore.js'
import { FOUND_SHOWN, abilitiesOf, findGroupRows, groupRowLine, managesAnything, memberCount, memberOf, rolesWords, trackerSpaceOf } from '../utils/atgroups.js'
import { dayOf, phaseOf } from '../utils/groups.js'
import { groupAvatarUrl } from '../services/groupService.js'
import { useAuth } from './useAuth.js'
import { groupChallengesOf, isGroupReadInflight, loadGroupChallenges, useGroupCacheVersion } from './useGroupsChallenges.js'

/** The store, and your groups as rows: { did, handle, name, line, profile, roster }. */
export function useAtGroups() {
  const st = useGroupStore()
  const { session } = useAuth()
  const me = session?.did || null
  const rows = useMemo(
    () =>
      st.mine.map((did) => {
        const e = st.groups[did] || { did }
        const member = memberOf(e.roster, me)
        return {
          did,
          handle: e.handle || null,
          name: e.profile?.about?.displayName || (e.handle ? `@${e.handle}` : ''),
          avatar: e.profile?.about?.avatar || null,
          line: groupRowLine({ roles: member ? rolesWords(e.roster, member) : '', count: memberCount(e), state: member?.confirmed === false ? 'confirm' : 'member' }),
          profileState: e.profileState,
        }
      }),
    [st.mine, st.groups, me],
  )
  return { ...st, capable: st.status !== 'off' && st.status !== 'idle', rows }
}

/** Find a group's rows (utils/atgroups.js#findGroupRows) and where its read stands. */
export function useFindGroups() {
  const st = useGroupStore()
  const rows = useMemo(
    () => findGroupRows({ list: st.discover.list, groups: st.groups, mine: st.mine, invites: st.invites, blocked: blockedDids() }),
    [st.discover.list, st.groups, st.mine, st.invites],
  )
  const due = st.discover.state === 'ready' && rows.length < FOUND_SHOWN
  useEffect(() => {
    if (due) loadFound(blockedDids)
  }, [due, rows.length])
  return { state: st.discover.state, rows }
}

// When each group was last read whole for its page. Reading one asks every
// member's server whether they confirmed, so Back to its page, from someone's
// profile or from all its members, asks nobody again within two minutes,
// unless a server hadn't answered.
const readAt = new Map()
const READ_KEEPS = 2 * 60 * 1000

/**
 * One group, by handle or DID. `status`: 'resolving' | 'notfound' | 'ready'.
 * `abilities` reads this person's roles; `session` is their group session
 * (null until read), read only when their roles manage something. `held`: the
 * page of its members, one further in, which reads only what isn't here yet.
 */
export function useAtGroup(ref, { held = false } = {}) {
  const st = useGroupStore()
  const wentBack = useNavigationType() === 'POP'
  const { session } = useAuth()
  const me = session?.did || null
  const [did, setDid] = useState(() => (/^did:/.test(String(ref || '')) ? ref : st.handles[String(ref || '').toLowerCase().replace(/^@/, '')] || null))
  const [resolveFailed, setResolveFailed] = useState(false)
  const [nonce, setNonce] = useState(0)

  useEffect(() => {
    let alive = true
    if (did) return undefined
    resolveGroupRef(ref)
      .then((d) => {
        if (!alive) return
        if (d) setDid(d)
        else setResolveFailed(true)
      })
      .catch(() => alive && setResolveFailed(true))
    return () => {
      alive = false
    }
  }, [ref, did])

  useEffect(() => {
    if (!did) return
    const justRead = Date.now() - (readAt.get(did) || 0) < READ_KEEPS && !getGroupState().groups[did]?.partial
    const keeps = nonce === 0 && (held || (wentBack && justRead))
    if (!keeps) readAt.set(did, Date.now())
    loadGroup(did, { force: !keeps })
  }, [did, nonce]) // eslint-disable-line react-hooks/exhaustive-deps

  const entry = did ? st.groups[did] || null : null
  const abilities = useMemo(() => abilitiesOf(entry?.roster, me, did), [entry?.roster, me, did])
  const manages = managesAnything(abilities)
  useEffect(() => {
    if (did && manages && !getGroupState().groups[did]?.session) loadSession(did)
  }, [did, manages])

  const retry = useCallback(() => setNonce((n) => n + 1), [])
  const status = did ? 'ready' : resolveFailed ? 'notfound' : 'resolving'
  const member = memberOf(entry?.roster, me)
  return {
    did,
    status,
    entry,
    member,
    abilities,
    manages,
    trackerSpace: (entry?.roster ? trackerSpaceOf(entry.roster) : null) || entry?.trackerSpace || null,
    asked: did ? !!st.asked[did] : false,
    invite: did ? st.invites.find((i) => i.group === did) || null : null,
    mine: did ? st.mine.includes(did) : false,
    retry,
  }
}

/** The group's picture as an object URL, or null (none, or not readable). */
export function useGroupAvatar(groupDid, avatar) {
  const { oauthClient } = useAuth()
  const [url, setUrl] = useState(null)
  const cid = avatar?.ref?.$link || null
  useEffect(() => {
    let alive = true
    setUrl(null)
    if (!groupDid || !cid || !oauthClient?.groupBlobUrl) return undefined
    groupAvatarUrl(oauthClient, groupDid, avatar).then((u) => alive && setUrl(u || null))
    return () => {
      alive = false
    }
  }, [groupDid, cid, oauthClient]) // eslint-disable-line react-hooks/exhaustive-deps
  return url
}

// Running first (ending soonest), then the next to start, then the latest to end
// (the order useGroups gives a friends group's challenges).
const PHASE = { active: 0, upcoming: 1, ended: 2 }
function sortChallenges(list, today) {
  return [...list].sort((a, b) => {
    const pa = PHASE[phaseOf(a.value, today)]
    const pb = PHASE[phaseOf(b.value, today)]
    if (pa !== pb) return pa - pb
    const ka = String(dayOf(pa === 1 ? a.value?.startDate : a.value?.endDate))
    const kb = String(dayOf(pb === 1 ? b.value?.startDate : b.value?.endDate))
    return pa === 2 ? kb.localeCompare(ka) : ka.localeCompare(kb)
  })
}

/**
 * The group's tracker space as GroupPage's blocks read a group:
 * { uri, challenges, challengesState }, read across its writers (and your own
 * records there from the store, so one you just made shows at once).
 */
export function useTrackerSpaceGroup(space, now = new Date()) {
  const { oauthClient } = useAuth()
  const { challenges } = useTrackers()
  const version = useGroupCacheVersion()
  useEffect(() => {
    if (space && oauthClient?.readSpace) loadGroupChallenges(oauthClient, space, { force: true })
  }, [space, oauthClient])
  const day = now.toDateString()
  return useMemo(() => {
    if (!space) return null
    const read = groupChallengesOf(space)
    const byUri = new Map((read?.challenges || []).map((c) => [c.uri, c]))
    for (const c of challenges || []) if (spaceOf(c) === space) byUri.set(c.uri, c)
    return {
      uri: space,
      challenges: sortChallenges([...byUri.values()], new Date(day)),
      challengesState: read ? read.status : isGroupReadInflight(space) || oauthClient?.readSpace ? 'loading' : 'error',
    }
  }, [space, challenges, day, version, oauthClient]) // eslint-disable-line react-hooks/exhaustive-deps
}

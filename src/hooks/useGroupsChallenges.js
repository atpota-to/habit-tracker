// The challenges held in a group space, read across every member's repo (the
// BFF's /spaces/read, spaceService#readAcrossMembers): a member who isn't the
// group's owner holds none of them in their own repo, so the store's own
// `challenges` can't show them. A session cache per space, shared by the
// group rows (useGroups), a challenge's page and Your challenges
// (useChallengeRecord, useChallengeList). It imports no store, so the record
// reader stays light.
//
// A refusal is not an empty group (architecture rule 9): a read the backend
// refused says 'refused' with its code when the code means the group is gone
// for you (not a member, deleted, switched off; constants/spaces.js
// #GONE_REFUSALS), and 'error' for every other refusal (can't reach it now).
import { useSyncExternalStore } from 'react'
import { readAcrossMembers } from '../services/spaceService.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { GONE_REFUSALS } from '../constants/spaces.js'
import { spaceOfUri } from '../utils/spaceUri.js'

const groupCache = new Map() // space -> { status: 'ready' | 'error' | 'refused', refused, challenges, partial, at }
const groupInflight = new Map()
const groupListeners = new Set()
let groupVersion = 0
const notify = () => {
  groupVersion++
  groupListeners.forEach((l) => l())
}

/**
 * Every challenge record in a group space, from all its members' repos.
 * Resolves `{ status, refused, challenges: [{ uri, cid, rkey, did, space,
 * value }], partial }` (`partial`: a member's host didn't answer, or a cap
 * was hit, so one may be missing) or null when space reads aren't available.
 * Never throws: a failed read keeps what was read before and says 'error'
 * (with the refusal's code when it was one that isn't final); a refusal that
 * means the group is gone for you says 'refused' and holds none. Cached for
 * the session; `force` re-reads.
 */
export function loadGroupChallenges(oauthClient, space, { force = false } = {}) {
  if (!space || !oauthClient?.readSpace) return Promise.resolve(null)
  const held = groupCache.get(space)
  if (!force && held?.status === 'ready') return Promise.resolve(held)
  if (groupInflight.has(space)) return groupInflight.get(space)
  const collection = TRACKER_COLLECTIONS.challenge
  const p = readAcrossMembers(oauthClient, space, [collection])
    .then((out) => {
      const challenges = (out?.records || [])
        .filter((r) => r && r.collection === collection && r.value && r.uri)
        .map((r) => ({ uri: r.uri, cid: r.cid || null, rkey: r.rkey, did: r.did, space, value: r.value }))
      const entry = { status: 'ready', refused: null, challenges, partial: !!out?.partial || !!out?.truncated, at: Date.now() }
      groupCache.set(space, entry)
      return entry
    })
    .catch((e) => {
      const prev = groupCache.get(space)
      const refused = e?.code === 'SpaceRefused' ? e.refused || null : null
      const entry =
        refused && GONE_REFUSALS.has(refused)
          ? { status: 'refused', refused, challenges: [], partial: false, at: Date.now() }
          : { status: 'error', refused, challenges: prev?.challenges || [], partial: true, at: Date.now() }
      groupCache.set(space, entry)
      return entry
    })
    .finally(() => {
      groupInflight.delete(space)
      notify()
    })
  groupInflight.set(space, p)
  return p
}

/** What the last read of a group held: `{ status, refused, challenges, partial }` or undefined (never read). */
export function groupChallengesOf(space) {
  return groupCache.get(space)
}

/** A challenge in a group space read across its members this session, or null. */
export function groupChallengeByUri(uri) {
  const space = spaceOfUri(uri)
  return (space && groupCache.get(space)?.challenges.find((c) => c.uri === uri)) || null
}

/** Drop a deleted challenge from the cache, so its group stops naming it. */
export function forgetGroupChallenge(uri) {
  const space = spaceOfUri(uri)
  const held = space && groupCache.get(space)
  if (!held) return
  groupCache.set(space, { ...held, challenges: held.challenges.filter((c) => c.uri !== uri) })
  notify()
}

/** Re-render when a group read lands. */
export function useGroupCacheVersion() {
  return useSyncExternalStore(
    (l) => {
      groupListeners.add(l)
      return () => groupListeners.delete(l)
    },
    () => groupVersion,
    () => groupVersion,
  )
}

/** Is a read of this group in flight? */
export function isGroupReadInflight(space) {
  return groupInflight.has(space)
}

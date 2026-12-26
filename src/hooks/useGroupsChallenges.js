// The challenges held in a group space, read across every member's repo (the
// BFF's /spaces/read, spaceService#readAcrossMembers): a member who isn't the
// group's owner holds none of them in their own repo, so the store's own
// `challenges` can't show them. A session cache per space, shared by the
// group rows (useGroups), a challenge's page and Your challenges
// (useChallengeRecord, useChallengeList). It imports no store, so the record
// reader stays light.
import { useSyncExternalStore } from 'react'
import { readAcrossMembers } from '../services/spaceService.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { spaceOfUri } from '../utils/spaceUri.js'

const groupCache = new Map() // space -> { status: 'ready' | 'error', challenges, partial, at }
const groupInflight = new Map()
const groupListeners = new Set()
let groupVersion = 0
const notify = () => {
  groupVersion++
  groupListeners.forEach((l) => l())
}

/**
 * Every challenge record in a group space, from all its members' repos.
 * Resolves `{ status, challenges: [{ uri, cid, rkey, did, space, value }], partial }`
 * (`partial`: a member's host didn't answer, so one may be missing) or null
 * when space reads aren't available. Never throws; a failed read keeps what
 * was read before and says 'error', and a partial one keeps what it couldn't
 * reach. Cached for the session; `force` re-reads.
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
      if (out?.partial) {
        // What it couldn't reach stays as it was, until a whole read.
        const found = new Set(challenges.map((c) => c.uri))
        challenges.push(...(groupCache.get(space)?.challenges || []).filter((c) => !found.has(c.uri)))
      }
      const entry = { status: 'ready', challenges, partial: !!out?.partial, at: Date.now() }
      groupCache.set(space, entry)
      return entry
    })
    .catch(() => {
      const prev = groupCache.get(space)
      const entry = { status: 'error', challenges: prev?.challenges || [], partial: true, at: Date.now() }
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

/** What the last read of a group held: `{ status, challenges, partial }` or undefined (never read). */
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

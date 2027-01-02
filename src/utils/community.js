// Community challenges (D-81): which challenges are one, and their rows in
// Notifications.
//
// PURE. This half is in the app's first chunk, through Notifications. The
// page's sections and every word of its screens are communityView.js, which
// comes with the screens (`check-community` holds the two apart).
//
// A community challenge is one in the repo of the app's own account
// (constants/community.js) that anyone may join. So nothing in a record makes
// it one: a challenge anywhere else is never one, whatever it says.
import { APP_NAME } from '../constants/app.js'
import { COMMUNITY_OWNER_DID, COMMUNITY_OWNER_HANDLE } from '../constants/community.js'
import { dayKey } from './dates.js'

// A literal, as utils/notifications.js's: a pure util can't import the service that owns the namespace.
const CHALLENGE = 'app.ethogram.challenge'
const PREFIX = `at://${COMMUNITY_OWNER_DID}/${CHALLENGE}/`

/** Is this the address of one of the app's own account's challenges? */
export const isCommunityUri = (uri) => String(uri || '').startsWith(PREFIX) && String(uri).length > PREFIX.length

/**
 * Is this challenge (`{ uri, value }`) a community one: the app's own
 * account's, listed, and open to everyone? One of its challenges for the
 * people it invited, or kept to its link, is a challenge like anyone's.
 */
export function isCommunity(challenge) {
  const v = challenge?.value
  if (!v || !isCommunityUri(challenge.uri)) return false
  if (!String(v.name || '').trim() || !v.substrate) return false
  if (v.visibility && v.visibility !== 'public') return false
  return !(Array.isArray(v.allowlist) && v.allowlist.length)
}

/** The community challenges among records: each once, the newest made first. */
export function communityOf(records) {
  const byUri = new Map()
  for (const r of records || []) if (isCommunity(r) && !byUri.has(r.uri)) byUri.set(r.uri, { uri: r.uri, cid: r.cid || null, value: r.value })
  return [...byUri.values()].sort((a, b) => madeAt(b) - madeAt(a) || (a.uri < b.uri ? 1 : -1))
}
const madeAt = (c) => Date.parse(c?.value?.createdAt || '') || 0

/** Over: its last day, as it is written, has gone by (groups.js#phaseOf's 'ended', without that module). */
export function isOver(value, now = new Date()) {
  const end = /^\d{4}-\d{2}-\d{2}/.exec(String(value?.endDate || ''))?.[0]
  return !!end && dayKey(now) > end
}

/** The row's title, and a row's word in a list of kinds. */
export const COMMUNITY_TITLE = `${APP_NAME} started a community challenge`

/**
 * The challenges as Notifications' rows, in the shape the AppView's have: the
 * ones made since this account joined (`since`, in ms, the updates' own rule:
 * utils/news.js#newsSince; null or Infinity gives none), less those that are
 * over, which there is nothing to do about. None for the account that hosts
 * them.
 */
export function communityRows(challenges, { since, me, now = new Date() } = {}) {
  if (since == null || !me || me === COMMUNITY_OWNER_DID) return []
  return (challenges || [])
    .filter((c) => madeAt(c) > since && madeAt(c) <= now.getTime() && !isOver(c.value, now))
    .map((c) => ({
      key: `community:${c.uri}`,
      type: 'community',
      actor_did: COMMUNITY_OWNER_DID,
      actor_handle: COMMUNITY_OWNER_HANDLE,
      subject_uri: c.uri,
      subject_collection: CHALLENGE,
      record: { name: String(c.value.name).trim() },
      created_at: new Date(madeAt(c)).toISOString(),
    }))
}

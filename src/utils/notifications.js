// Notifications: the words a notification row prints, where it leads, and
// the day groups the list reads in.
//
// PURE. Salvaged from the legacy `NotificationsSheet.jsx` (data-map §7.1).
// `navigate` became `targetFor`, which returns where a row leads and lets the
// router decide how to get there. Copy follows spec §7: a challenge is a
// challenge (was "league"), an entry is an entry (was "mark"), a like is a
// like (was "noted"), sentence case.
//
// A row is a `trackerapp_notifications` row as `notificationService` returns
// it: `{ id, key?, type, actor_did, actor_handle, subject_uri,
// subject_collection, record, indexed_at, created_at }`.

import { APP_NAME } from '../constants/app.js'
import { COMMUNITY_TITLE } from './community.js'
import { clockTime } from './timeOfDay.js'

// The two collections a row's subject can name. Literal NSIDs, as the legacy
// sheet had them: `services/trackerService.js#TRACKER_COLLECTIONS` owns the
// namespace, and a pure util can't import a service.
const NS_CHALLENGE = 'app.ethogram.challenge'
const NS_ENTRY = 'app.ethogram.entry'

// An update about the app (utils/news.js#newsRows): its actor is the app.
const NEWS = 'news'
/** The row's title, for an update: what it says is under it. */
export const NEWS_TITLE = `${APP_NAME} posted an update`

// A community challenge (utils/community.js#communityRows): the app's own too.
const COMMUNITY = 'community'

/** The type as one word: Invite, Join, Follow, Like, Reply, Referral, Group, Update, Challenge. */
export const TYPE_WORD = {
  challenge_invite: 'Invite',
  challenge_join: 'Join',
  follow: 'Follow',
  like: 'Like',
  comment: 'Reply',
  referral: 'Referral',
  group_invite: 'Invite',
  group_admitted: 'Group',
  group_requests: 'Group',
  news: 'Update',
  community: 'Challenge',
}

// The group rows (utils/atgroups.js#groupNotifications): their actor is the
// group, and they lead to its page.
const GROUP_TYPES = new Set(['group_invite', 'group_admitted', 'group_requests'])

/** "One person is waiting", "3 people are waiting": a group_requests row's count in words. */
export function waitingWords(count) {
  const n = Number(count) || 0
  return n === 1 ? 'One person is waiting' : `${n} people are waiting`
}

/**
 * When a row happened, in ms since the epoch (its `indexed_at`, else
 * `created_at`; NaN when neither parses). The same rule as
 * `notificationStore.tsOf`, which compares it with the read mark.
 */
export function notificationTime(n) {
  return new Date(n?.indexed_at || n?.created_at || 0).getTime()
}

/** The row's sentence: "@mira invited you to “Autumn kilometres”". */
export function textFor(n) {
  if (n?.type === NEWS) return `${NEWS_TITLE}: ${n.record?.title || ''}`
  if (n?.type === COMMUNITY) return `${COMMUNITY_TITLE}: ${n.record?.name || ''}`
  const who = n?.actor_handle ? `@${n.actor_handle}` : 'Someone'
  if (n?.type === 'challenge_invite') return `${who} invited you to “${n.record?.name || 'a challenge'}”`
  if (n?.type === 'challenge_join') return `${who} joined your challenge`
  if (n?.type === 'follow') return `${who} followed you`
  if (n?.type === 'like') return `${who} liked your entry`
  if (n?.type === 'comment') return `${who} replied: ${n.record?.text || ''}`
  if (n?.type === 'referral') return `${who} joined through your invite`
  if (n?.type === 'group_invite') return `${n.group_name || 'A group'} invited you to join`
  if (n?.type === 'group_admitted') return `You’re in ${n.group_name || 'the group'}`
  if (n?.type === 'group_requests') return `${waitingWords(n.record?.count)} to join ${n.group_name || 'your group'}`
  return `${who} sent you a notification`
}

/**
 * Where a row leads, or null when it leads nowhere:
 *
 * - `{ kind: 'profile', did, handle }` for a follow or a referral (a person,
 *   not a record);
 * - `{ kind: 'challenge', uri }` for an invite, a join, a community
 *   challenge, or any challenge subject;
 * - `{ kind: 'activity', uri }` for a like or any entry subject (the thread);
 * - `{ kind: 'group', ref }` for a group's row (its handle, else its DID);
 * - `{ kind: 'news', uri }` for an update about the app;
 * - `{ kind: 'record', uri }` for anything else (the record's own page).
 */
export function targetFor(n) {
  if (!n) return null
  if (GROUP_TYPES.has(n.type)) {
    const ref = n.actor_handle || n.actor_did
    return ref ? { kind: 'group', ref } : null
  }
  if (n.type === 'follow' || n.type === 'referral') {
    return n.actor_did ? { kind: 'profile', did: n.actor_did, handle: n.actor_handle || null } : null
  }
  const uri = n.subject_uri
  if (!uri) return null
  if (n.type === NEWS) return { kind: 'news', uri }
  if (n.type === 'challenge_invite' || n.type === 'challenge_join' || n.subject_collection === NS_CHALLENGE) {
    return { kind: 'challenge', uri }
  }
  if (n.type === 'like' || n.subject_collection === NS_ENTRY) return { kind: 'activity', uri }
  return { kind: 'record', uri }
}

const pad2 = (n) => String(n).padStart(2, '0')
const dayKeyOf = (d) => `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`

/** "8:20 AM": a row's clock, from `notificationTime`, or ''. */
export function clockFor(n) {
  const ts = notificationTime(n)
  return ts ? clockTime(ts) : ''
}

function dayLabelFor(key, now) {
  if (key === dayKeyOf(now)) return 'Today'
  const y = new Date(now)
  y.setDate(y.getDate() - 1)
  if (key === dayKeyOf(y)) return 'Yesterday'
  return new Date(`${key}T00:00:00`).toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'long' })
}

/**
 * The rows grouped into local days, newest day first (a notification list
 * reads from the top), rows kept in their given order inside a day:
 * `[{ key, label, today, count, countText, rows: [{ n, at }] }]`. `label` is
 * "Today", "Yesterday" or the locale's long date; a row with no readable time
 * goes in a last "Earlier" group (`key: 'unknown'`; the legacy sheet sorted it
 * first).
 */
export function groupByDay(items, now = new Date()) {
  const today = dayKeyOf(now)
  const days = new Map()
  for (const n of items || []) {
    const ts = notificationTime(n)
    const d = ts ? new Date(ts) : null
    const key = d ? dayKeyOf(d) : 'unknown'
    if (!days.has(key)) days.set(key, [])
    days.get(key).push({ n, at: d })
  }
  // 'unknown' would sort above every date key; it belongs at the end.
  return [...days.entries()]
    .sort((a, b) => (a[0] === 'unknown' ? 1 : b[0] === 'unknown' ? -1 : b[0].localeCompare(a[0])))
    .map(([key, rows]) => ({
      key,
      label: key === 'unknown' ? 'Earlier' : dayLabelFor(key, now),
      today: key === today,
      count: rows.length,
      countText: `${rows.length} ${rows.length === 1 ? 'notification' : 'notifications'}`,
      rows,
    }))
}

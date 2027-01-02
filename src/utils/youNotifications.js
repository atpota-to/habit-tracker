// How a notification row reads on the Notifications page (plan P6.11; not
// drawn, built from D12's rows): who did what as the title, the quoted
// words of a reply under it, then just when ("New · 6:50 PM").
//
// PURE. The sentence for other surfaces stays `utils/notifications.js#textFor`;
// this splits it so the title is short and a reply's words read at body
// weight instead of in the bold title. A row is a `trackerapp_notifications`
// row as notificationService returns it.

import { COMMUNITY_TITLE } from './community.js'
import { NEWS_TITLE, clockFor, waitingWords } from './notifications.js'

const who = (n, name) => {
  const named = String(name || '').trim()
  if (named) return named
  return n?.actor_handle ? `@${n.actor_handle}` : 'Someone'
}

/**
 * The row's title: "Sam Lee replied", "Mira Okafor invited you to “Autumn
 * kilometres”". `name` is the actor's display name when the screen has it
 * (Bluesky's, as every other screen names people); without one the row
 * names them by handle ("@sam replied").
 */
export function notificationTitle(n, name = '') {
  const w = who(n, name)
  if (n?.type === 'news') return NEWS_TITLE
  if (n?.type === 'community') return COMMUNITY_TITLE
  if (n?.type === 'challenge_invite') return `${w} invited you to “${n.record?.name || 'a challenge'}”`
  if (n?.type === 'challenge_join') return `${w} joined your challenge`
  if (n?.type === 'follow') return `${w} followed you`
  if (n?.type === 'like') return `${w} liked your entry`
  if (n?.type === 'comment') return `${w} replied`
  if (n?.type === 'referral') return `${w} joined through your invite`
  // A group's rows name the group, never a person.
  if (n?.type === 'group_invite') return `${n.group_name || 'A group'} invited you to join`
  if (n?.type === 'group_admitted') return `You’re in ${n.group_name || 'the group'}`
  if (n?.type === 'group_requests') return `${waitingWords(n.record?.count)} to join ${n.group_name || 'your group'}`
  return `${w} sent you a notification`
}

/** A reply's own words, a group invite's message, an update's title or a community challenge's name (trimmed), or '' for anything else. */
export function notificationQuote(n) {
  if (n?.type === 'news') return String(n.record?.title || '').replace(/\s+/g, ' ').trim()
  if (n?.type === 'community') return String(n.record?.name || '').replace(/\s+/g, ' ').trim()
  if (n?.type === 'group_invite') return String(n.record?.message || '').replace(/\s+/g, ' ').trim()
  if (n?.type !== 'comment') return ''
  return String(n.record?.text || '').replace(/\s+/g, ' ').trim()
}

/** The meta line: "New · 6:50 PM", "6:50 PM", "New" or ''. */
export function notificationMeta(n, isNew) {
  return [isNew ? 'New' : '', clockFor(n)].filter(Boolean).join(' · ')
}

/**
 * The actor's avatar initials when no name resolves: from the handle, else
 * two letters of the DID's own part, else '?'.
 */
export function actorInitials(n) {
  const h = String(n?.actor_handle || '').replace(/^@/, '')
  if (h) return h.slice(0, 2).toUpperCase()
  const own = String(n?.actor_did || '').split(':').pop() || ''
  return own.slice(0, 2).toUpperCase() || '?'
}

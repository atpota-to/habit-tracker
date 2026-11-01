// The Bluesky composer's rules (plan P6.14, data-map §6.15): what blocks Post
// and why, the budget's words, the one privacy sentence, the first-run line,
// what Copy link says it copied, and the address of a post on bsky.app.
//
// PURE: no React, no store, no network. hooks/useBskyCompose.js holds the
// draft; app/Composer.jsx draws it; scripts/check-sharing.mjs pins these.

import { POST_MAX_GRAPHEMES, postBudget } from './richtext.js'
import { isSpaceUri } from './spaceUri.js'
import { placesWords } from './groups.js'

const BSKY_POST = 'app.bsky.feed.post'

/**
 * Where a post you just made opens on Bluesky:
 * `https://bsky.app/profile/<handle or did>/post/<rkey>`. Null when `uri` is
 * not a post's at-uri.
 */
export function bskyPostUrl(uri, handle) {
  const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/?#]+)$/.exec(String(uri || ''))
  if (!m || m[2] !== BSKY_POST) return null
  const who = String(handle || '').replace(/^@/, '').trim() || m[1]
  return `https://bsky.app/profile/${encodeURIComponent(who)}/post/${encodeURIComponent(m[3])}`
}

/** Is there anything in this payload to post (words, a link card, someone to mention)? */
export function isComposable(payload) {
  if (!payload || typeof payload !== 'object') return false
  return !!(String(payload.message || '').trim() || payload.embed?.external?.uri || payload.link || (payload.mentions || []).length)
}

/** Does the payload name something in a private space? Nothing is posted for one. */
export function namesSpace(payload) {
  return [payload?.subject, payload?.trackerUri].some((u) => isSpaceUri(u))
}

/**
 * Where the private record a payload names is, in the screens' words
 * (utils/groups.js#placesWords, spec §7: a group is never a space): "a
 * private group" for one this app made, "a group" for an Open Social group,
 * "your private space" for your own (what you post is yours), or null when
 * it names none.
 */
export function payloadPlace(payload) {
  const uris = [payload?.subject, payload?.trackerUri].filter((u) => isSpaceUri(u))
  if (!uris.length) return null
  return placesWords(uris) || null
}

/** The composer's toast when it is opened on something private (it closes; nothing is posted), or null. */
export function spaceRefusedToast(payload) {
  const place = payloadPlace(payload)
  return place ? `That’s in ${place}, so it isn’t posted to Bluesky.` : null
}

/** The people a draft can mention: those whose handle is known (a facet is drawn over "@handle"). */
export function postableMentions(mentions = []) {
  return (mentions || []).filter((m) => m?.did && m?.handle)
}

/**
 * The budget of a draft (utils/richtext.js#postBudget over the message and
 * the mentions that will be posted), with how far over it is:
 * `{ used, left, max, over }`.
 */
export function draftBudget(message, mentions = [], max = POST_MAX_GRAPHEMES) {
  const b = postBudget(message, postableMentions(mentions), max)
  return { ...b, over: Math.max(0, b.used - b.max) }
}

/**
 * "275 left" under the message, or null once it is over (the error says
 * that). With mentions that will post, "167 left, mentions included": the
 * mention line counts though the field doesn't show it.
 */
export function budgetWords(budget, mentions = []) {
  if (!budget || budget.over > 0) return null
  return postableMentions(mentions).length ? `${budget.left} left, mentions included` : `${budget.left} left`
}

/** A DID cut short for a line: "did:plc:nob7…". */
export function shortDid(did) {
  const d = String(did || '')
  return d.length > 16 ? `${d.slice(0, 15)}…` : d
}

/** Who a mention is, in words: their handle, else their name, else a shortened DID. */
export function mentionName(m) {
  if (m?.handle) return `@${String(m.handle).replace(/^@/, '')}`
  return String(m?.displayName || '').trim() || shortDid(m?.did) || 'Someone'
}

/**
 * A mention chip's words and its remove button's name, by its state:
 *   ok        "@mira.test"                                  "Remove @mira.test"
 *   finding   "Looking up did:plc:nob7…"                    "Remove did:plc:nob7…"
 *   missing   "Couldn’t find Nobody, so they aren’t mentioned"  "Remove Nobody"
 */
export function mentionWords(m) {
  const who = mentionName(m)
  if (m?.handle && m?.status !== 'missing') return { text: who, remove: `Remove ${who}` }
  if (m?.status === 'finding') return { text: `Looking up ${who}`, remove: `Remove ${who}` }
  return { text: `Couldn’t find ${who}, so they aren’t mentioned`, remove: `Remove ${who}` }
}

/** The message field's error once a draft is over the limit, else null. */
export function overWords(budget, mentions = []) {
  if (!budget || !(budget.over > 0)) return null
  const what = postableMentions(mentions).length ? 'characters, mentions included' : 'characters'
  return `Too long by ${budget.over}. A Bluesky post holds ${budget.max} ${what}.`
}

/**
 * Why Post can't go now, or null: `{ kind, text }`, checked in this order:
 *   space       the payload names something in a private space or group
 *   signed-out  no account to post as
 *   offline     posting needs a connection (it never rides the outbox)
 *   empty       nothing to post
 *   over        too long (the field's error carries the words)
 */
export function composeBlocker({ payload, message, mentions = [], online = true, signedIn = true } = {}) {
  if (namesSpace(payload)) return { kind: 'space', text: `This is in ${payloadPlace(payload)}, so it can’t go on Bluesky.` }
  if (!signedIn) return { kind: 'signed-out', text: 'Sign in to post to Bluesky.' }
  if (!online) return { kind: 'offline', text: 'You’re offline. Posting needs a connection.' }
  const people = postableMentions(mentions)
  if (!String(message || '').trim() && !people.length) return { kind: 'empty', text: 'Write something to post.' }
  const budget = draftBudget(message, people)
  if (budget.over > 0) return { kind: 'over', text: overWords(budget, people) }
  return null
}

/**
 * What the composer announces (once, politely) when Post starts to wait:
 * the reason, worded so it doesn't change with every key ("Too long for a
 * Bluesky post." while over, the field's error has the count). Nothing for
 * an empty draft (the line by Post says so) or a draft that can go.
 */
export function blockerAnnouncement(blocker) {
  if (!blocker || blocker.kind === 'empty') return ''
  if (blocker.kind === 'over') return 'Too long for a Bluesky post.'
  return blocker.text || ''
}

/**
 * The name the privacy sentence gives a tracker that is off your profile
 * (`composerPrivacy`'s `offProfile`), else null: null with no tracker, for
 * one in a space (that is refused outright) and for a public one. A
 * settings preview passes its draft's `visibility` (the payload's), which
 * stands in for the saved one, so "Off your profile" chosen but not saved
 * already reads as off. An unnamed tracker is ''.
 */
export function offProfileName(tracker, { visibility } = {}) {
  if (!tracker || tracker.space || isSpaceUri(tracker.uri)) return null
  const vis = visibility === 'public' || visibility === 'unlisted' ? visibility : tracker.value?.visibility
  if (vis === 'public') return null
  return String(tracker.value?.name || '').trim()
}

const listWords = (names) => (names.length <= 1 ? names.join('') : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`)

/**
 * The composer's one privacy sentence (spec §7), the first that applies:
 *   a summary with no public answer      "Bluesky posts are public, so your answers are left out."
 *   a summary or board that left some out "Bluesky posts are public, so Mood is left out."
 *   a tracker off your profile           "Mood is off your profile, but this post is public on Bluesky."
 *     (`offProfile`: its name, for a post about a tracker that isn't public,
 *     an auto-share or its preview)
 *   with mentions                         "Bluesky posts are public, and @mira.test is told."
 *   else                                  "Bluesky posts are public: anyone can see this one."
 */
export function composerPrivacy({ payload, mentions = [], offProfile = null } = {}) {
  if (payload?.omittedAll) return 'Bluesky posts are public, so your answers are left out.'
  const left = (payload?.omitted || []).filter(Boolean)
  if (left.length > 3) return `Bluesky posts are public, so ${left.length} trackers that aren’t public are left out.`
  if (left.length) return `Bluesky posts are public, so ${listWords(left)} ${left.length === 1 ? 'is' : 'are'} left out.`
  if (offProfile != null) return `${String(offProfile).trim() || 'This tracker'} is off your profile, but this post is public on Bluesky.`
  const people = postableMentions(mentions)
  if (people.length === 1) return `Bluesky posts are public, and @${people[0].handle} is told.`
  if (people.length) return 'Bluesky posts are public, and the people you mention are told.'
  return 'Bluesky posts are public: anyone can see this one.'
}

const possessive = (name) => {
  const n = String(name || '').trim()
  return n ? `${n}’s` : 'this tracker’s'
}

/**
 * The first auto-share preview's one sentence. Posting it is the consent:
 * "Post this one, and Run’s later posts go out without asking." Anything
 * else (Not now, Esc, the scrim, the close button) skips this one only, and
 * the next post opens here again.
 */
export function firstRunLine(name) {
  return `Post this one, and ${possessive(name)} later posts go out without asking.`
}

/** What skipping a first-run preview says: "Not posted. You’ll see Run’s next post before it goes out." */
export function notNowWords(name) {
  return `Not posted. You’ll see ${possessive(name)} next post before it goes out.`
}

/**
 * The words under a tracker's "Post to Bluesky as you log" (its settings).
 * Off your profile says the posts are public anyway; turned on, it says the
 * posts open for you to check until you post one.
 */
export function autoShareWords({ enabled = false, offProfile = false } = {}) {
  const where = offProfile ? 'Public on Bluesky, though this tracker is off your profile.' : enabled ? 'Public, on your Bluesky account.' : 'Public, on your own Bluesky account.'
  return enabled ? `${where} Until you post the first one, each opens for you to check.` : where
}

/** What Copy link says it copied, by the payload's kind. */
export function copiedWords(payload) {
  if (payload?.kind === 'challenge') return 'Challenge link copied'
  if (payload?.kind === 'invite') return 'Invite link copied'
  return 'Link copied'
}

/** Has the draft moved from what the payload opened with (a reload would lose it)? */
export function draftChanged(payload, message, mentions = []) {
  if (!payload) return false
  if (String(message ?? '') !== String(payload.message || '')) return true
  const a = (payload.mentions || []).map((m) => m?.did).filter(Boolean)
  const b = (mentions || []).map((m) => m?.did).filter(Boolean)
  return a.length !== b.length || a.some((d, i) => d !== b[i])
}

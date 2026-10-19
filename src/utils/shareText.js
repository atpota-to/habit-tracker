// Default copy for the Bluesky posts the app composes — accountability logs,
// league invites, and plain referral invites. Pure: returns strings + an
// external-embed object. The compose sheet uses these as the *initial* editable
// message; mentions and the link card are attached at send time (see
// services/postService.js), so what the user types here stays plain text and the
// facet byte-offsets can't drift.
//
// Voice: plain and factual — a person noting their progress, not marketing. No
// emojis, no "follow along" cheerleading; the attached link card is the call to
// action on its own.

import { externalEmbed } from './richtext.js'
import { ogImageUrl, shareUrl } from './og.js'
import { rankDescriptor } from './challenge.js'
import { pluralize } from './format.js'

// No final brand yet (see CLAUDE.md). Neutral, honest naming.
export const APP_NAME = 'tracker'
const TAGLINE = 'Track your habits and goals on the AT Protocol.'

// Accountability post body. `event` selects the framing — a routine log, a goal
// reached, a new personal record, or a streak milestone. `valueText` is the
// already-formatted datapoint (e.g. "5 km"), `streak` an optional day count.
export function logPostText({ trackerName, kind, valueText, streak, note, custom, includeStreak = true, event = 'log' } = {}) {
  const lines = []
  if (custom && String(custom).trim()) lines.push(String(custom).trim())
  const name = trackerName || 'my tracker'
  const val = valueText ? `${valueText}` : ''
  if (event === 'goal') {
    lines.push(`Hit my goal on ${name}${val ? `: ${val}` : ''}.`)
  } else if (event === 'record') {
    lines.push(`New best on ${name}${val ? `: ${val}` : ''}.`)
  } else if (event === 'streak') {
    lines.push(`${streak}-day streak on ${name}.`)
  } else if (kind === 'time') {
    // `valueText` is an already-formatted duration (formatDuration) when the
    // caller supplies one; without it the post still reads honestly.
    let head = val ? `${val} of ${name} today` : `Logged time on ${name} today`
    if (includeStreak && streak >= 2) head += ` · ${streak}-day streak`
    lines.push(head)
  } else if (kind === 'list') {
    const snippet = note ? ` — “${String(note).replace(/\s+/g, ' ').trim().slice(0, 140)}”` : ''
    lines.push(`New entry in ${name}${snippet}`)
  } else if (kind === 'project') {
    lines.push(`Milestone done on ${name}${val ? ` (${val})` : ''}.`)
  } else {
    let head = `Logged ${name}${val ? `: ${val}` : ''}`
    if (includeStreak && streak >= 2) head += ` · ${streak}-day streak`
    lines.push(head)
  }
  return lines.join('\n')
}

// External link card for an accountability post. `event`/`valueText`/`streak`
// tune the card copy; `image` (optional) is a pre-uploaded thumb blob ref.
export function logCardEmbed({ link, trackerName, event = 'log', valueText, streak, image }) {
  const name = trackerName || 'My tracker'
  let title = `${name} · ${APP_NAME}`
  if (event === 'goal') title = `Goal reached: ${name}`
  else if (event === 'record') title = `Personal record: ${name}`
  else if (event === 'streak') title = `${streak}-day streak: ${name}`
  return externalEmbed({
    uri: link,
    title,
    description: valueText ? `${valueText} · ${TAGLINE}` : `${TAGLINE} Your data lives in your own AT Protocol repo.`,
    image,
  })
}

// Default editable body for a league invite. The record is still a
// `…challenge` (the lexicon does not move), but every screen calls it a
// LEAGUE, and this copy was the one place the old noun reached other people.
// Mentions of the invitees are appended by the composer, not baked in here.
export function challengeInviteText({ challengeName, unit, goalType } = {}) {
  const name = challengeName || 'a league'
  const how = goalType === 'streak' ? 'the longest streak' : goalType === 'limit' ? 'staying under the cap' : unit ? `the most ${unit}` : 'the top spot'
  return `I started a league on ${APP_NAME}: “${name}”. Come compete for ${how}.`
}

export function challengeCardEmbed({ link, challengeName, description }) {
  return externalEmbed({
    uri: link,
    title: `${challengeName || 'League'} · ${APP_NAME}`,
    description: description || `Join this league and track together on the AT Protocol.`,
  })
}

// Default editable body for a plain "join the app" referral invite.
export function referralInviteText() {
  return `I'm tracking my habits and goals on ${APP_NAME} — an open app on the AT Protocol where your data stays yours.`
}

export function inviteCardEmbed({ link, handle }) {
  return externalEmbed({
    uri: link,
    title: `Join ${handle ? `@${handle}` : ''} on ${APP_NAME}`.trim(),
    description: `${TAGLINE} No lock-in; your records live in your own repo.`,
  })
}

// Sharing an Insights widget / report stat.
export function widgetPostText({ title, valueText, sublabel } = {}) {
  return `${title || 'My progress'}${valueText ? `: ${valueText}` : ''}${sublabel ? ` (${sublabel})` : ''}`
}
export function widgetCardEmbed({ link, title, valueText, image }) {
  return externalEmbed({
    uri: link,
    title: `${title || 'My progress'} · ${APP_NAME}`,
    description: valueText ? `${valueText} · ${TAGLINE}` : TAGLINE,
    image,
  })
}

// ---- whole compose payloads (salvaged from the legacy share buttons) ----
//
// Each returns the `openBskyCompose` payload (data-map §2.19): `{ kind,
// message, mentions?, embed, link, ogImageUrl }`. The link goes through the
// `/s` share route with the sharer's referral code (`session.handle`, else
// their DID), so it unfurls anywhere and attributes a sign-up.

const refOf = (session) => session?.handle || session?.did

// Where a shared link lands in the new UI (spec §6, data-map §5.6). These
// links are public and permanent, so they name routes that keep resolving:
// a challenge's own permalink (the record route renders the challenge page),
// else Groups and challenges; a board lands on Trackers, board. A caller may
// pass its own `to` (the legacy screens keep theirs until the swap).
export const GROUPS_PATH = '/friends/groups'
export const BOARD_PATH = '/trackers/board'
const PUBLIC_RECORD = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/

/** The permalink a challenge's share link opens: `/profile/:did/:nsid/:rkey`, else Groups. */
export function challengeSharePath(challenge) {
  const m = PUBLIC_RECORD.exec(challenge?.uri || '')
  return m ? `/profile/${m[1]}/${m[2]}/${m[3]}` : GROUPS_PATH
}

// The invite body in the new UI's words. `challengeInviteText` above keeps
// the legacy screens' "league" until they are deleted.
function challengeInviteMessage({ challengeName, unit, goalType } = {}) {
  const name = challengeName || 'a challenge'
  const how = goalType === 'streak' ? 'the longest streak' : goalType === 'limit' ? 'staying under the cap' : unit ? `the most ${unit}` : 'the top spot'
  return `I started a challenge on ${APP_NAME}: “${name}”. Come compete for ${how}.`
}

function challengeInviteEmbed({ link, challengeName, description }) {
  return externalEmbed({
    uri: link,
    title: `${challengeName || 'Challenge'} · ${APP_NAME}`,
    description: description || 'Join this challenge and track together on the AT Protocol.',
  })
}

/**
 * The Bluesky invite to a challenge: the invitees @-mentioned (`mentions`:
 * `[{ did, handle }]`; rows without a handle are dropped, since a mention
 * facet needs one), the challenge link card, and its OG image. `challenge` is
 * the record (`{ value }`) or its value. Never offer it for a challenge in a
 * space: a public post would name a door nobody outside the space can open.
 */
export function challengeInvitePayload({ challenge, mentions = [], session = null, to = null } = {}) {
  const v = challenge?.value ?? challenge ?? {}
  const og = {
    kind: 'challenge',
    title: v.name || 'Challenge',
    subtitle: v.description || rankDescriptor(v),
    handle: session?.handle,
  }
  const link = shareUrl({ ...og, ref: refOf(session), to: to || challengeSharePath(challenge) })
  return {
    kind: 'challenge',
    message: challengeInviteMessage({ challengeName: v.name, unit: v.template?.unit, goalType: v.goal?.type }),
    mentions: (mentions || []).filter((m) => m?.did && m?.handle).map((m) => ({ did: m.did, handle: m.handle })),
    embed: challengeInviteEmbed({ link, challengeName: v.name, description: v.description }),
    link,
    ogImageUrl: ogImageUrl(og),
  }
}

/**
 * Share a whole board (a dashboard): its title and how many charts it holds.
 * The link lands on Trackers, board (`to` overrides).
 */
export function reportSharePayload({ title, widgetCount = 0, session = null, to = BOARD_PATH } = {}) {
  const name = title || 'Untitled board'
  const sub = pluralize(widgetCount, 'chart')
  const og = { kind: 'log', title: name, subtitle: sub, handle: session?.handle }
  const link = shareUrl({ ...og, ref: refOf(session), to })
  return {
    kind: 'log',
    message: widgetPostText({ title: name, sublabel: sub }),
    embed: widgetCardEmbed({ link, title: name, valueText: sub }),
    link,
    ogImageUrl: ogImageUrl(og),
  }
}

/**
 * Share one chart's headline figure: `heading` (the chart's title) and
 * `headline` (`{ value, unit?, sublabel? }`). Null without a headline. The
 * link lands on Trackers, board (`to` overrides).
 */
export function widgetSharePayload({ heading, headline, session = null, to = BOARD_PATH } = {}) {
  if (!headline) return null
  const valueText = `${headline.value}${headline.unit ? ` ${headline.unit}` : ''}`.trim()
  const og = {
    kind: 'log',
    title: heading,
    value: valueText,
    subtitle: headline.sublabel || undefined,
    handle: session?.handle,
  }
  const link = shareUrl({ ...og, ref: refOf(session), to })
  return {
    kind: 'log',
    message: widgetPostText({ title: heading, valueText, sublabel: headline.sublabel }),
    embed: widgetCardEmbed({ link, title: heading, valueText }),
    link,
    ogImageUrl: ogImageUrl(og),
  }
}

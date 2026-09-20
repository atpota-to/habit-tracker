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

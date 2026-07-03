// Default copy for the Bluesky posts the app composes — accountability logs,
// challenge invites, and plain referral invites. Pure: returns strings + an
// external-embed object. The compose sheet uses these as the *initial* editable
// message; mentions and the link card are attached at send time (see
// services/postService.js), so what the user types here stays plain text and the
// facet byte-offsets can't drift.

import { externalEmbed } from './richtext.js'

// No final brand yet (see CLAUDE.md). Neutral, honest naming.
export const APP_NAME = 'tracker'
const TAGLINE = 'Track your habits & goals on the AT Protocol.'

// Icon per tracker kind for the accountability post's lead.
const KIND_ICON = { habit: '✅', target: '📈', average: '📊', project: '🏁', logbook: '📓' }

// Accountability post body for a fresh log. `valueText` is the already-formatted
// datapoint (e.g. "5 km", "30 min", "Meditation"), `streak` an optional day
// count. Kept short — the link card carries the call-to-action.
export function logPostText({ trackerName, kind, valueText, streak, note, custom, includeStreak = true } = {}) {
  const icon = KIND_ICON[kind] || '•'
  const lines = []
  if (custom && String(custom).trim()) lines.push(String(custom).trim())
  const name = trackerName || 'my tracker'
  if (kind === 'logbook') {
    const snippet = note ? `: “${String(note).replace(/\s+/g, ' ').trim().slice(0, 140)}”` : ''
    lines.push(`${icon} New entry in ${name}${snippet}`)
  } else if (kind === 'project') {
    lines.push(`${icon} Milestone done — ${valueText ? `${valueText} · ` : ''}${name}`)
  } else {
    const val = valueText ? `${valueText} · ` : ''
    let head = `${icon} ${val}${name}`
    if (includeStreak && streak >= 2) head += ` — ${streak}-day streak 🔥`
    lines.push(head)
  }
  lines.push('')
  lines.push('Keeping myself publicly accountable. Follow along 👇')
  return lines.join('\n')
}

// External link card for an accountability post.
export function logCardEmbed({ link, trackerName }) {
  return externalEmbed({
    uri: link,
    title: `${trackerName || 'My tracker'} · ${APP_NAME}`,
    description: `${TAGLINE} Your data lives in your own AT Protocol repo.`,
  })
}

// Default editable body for a challenge invite. Mentions of the invitees are
// appended as chips by the composer, not baked into this string.
export function challengeInviteText({ challengeName, unit, rule } = {}) {
  const name = challengeName || 'a challenge'
  const how = rule === 'longestStreak' ? 'longest streak' : rule === 'mostDaysLogged' ? 'most days' : unit ? `most ${unit}` : 'the top spot'
  return `I just started “${name}” on ${APP_NAME} — come compete for ${how}! 🏆\n\nJoin me 👇`
}

export function challengeCardEmbed({ link, challengeName, description }) {
  return externalEmbed({
    uri: link,
    title: `${challengeName || 'Challenge'} · ${APP_NAME}`,
    description: description || `Join this challenge and track together on the AT Protocol.`,
  })
}

// Default editable body for a plain "join the app" referral invite.
export function referralInviteText() {
  return `I'm tracking my habits & goals on ${APP_NAME} — an open app on the AT Protocol where your data is yours. Come try it 👇`
}

export function inviteCardEmbed({ link, handle }) {
  return externalEmbed({
    uri: link,
    title: `Join ${handle ? `@${handle}` : ''} on ${APP_NAME}`.trim(),
    description: `${TAGLINE} No lock-in — your records live in your own repo.`,
  })
}

// The words and the subject of a report (plan P6.12; data-map §3.10, §6.15).
// Pure, so scripts/check-moderation.mjs can test it; the one report sheet
// (screens/moderation/ReportSheet.jsx) and every place that offers Report
// read it.
//
// A report target (app/overlays.js#openReport) is
//   { type: 'account' | 'tracker' | 'entry' | 'comment' | 'challenge',
//     did,          the account reported, or whose the thing is
//     uri?,         the record's at-uri (every type but account)
//     collection?,  its NSID
//     handle?,      their handle, for the words
//     name?,        their display name, for the words
//     label?,       the thing in words: a tracker's or challenge's name, an
//                   entry's reading ("Run 8.4 km"), a reply's text
//     trackerName?, the older name for a tracker's `label`
//     noun? }       'note' for a note on a challenge (a comment the UI calls a note)
//
// Never offer reporting your own things: `canReportTarget` says no when the
// target is the viewer's.

import { isAtUri } from './spaceUri.js'

export const REPORT_TYPES = ['account', 'tracker', 'entry', 'comment', 'challenge']

const clean = (s) =>
  String(s ?? '')
    .replace(/\s+/g, ' ')
    .trim()
const bareHandle = (h) => clean(h).replace(/^@/, '')

/** "@miraokafor.bsky.social", else their name, else "this account" (never a made-up name). */
export function whoWords(person) {
  const handle = bareHandle(person?.handle)
  if (handle) return `@${handle}`
  return clean(person?.name) || 'this account'
}

/**
 * The one way moderation names a person (menus, the block confirm and its
 * toast, the report sheet's title and its Block offer): their name, else
 * "@handle", else "this account". Where both are known, the handle is the
 * line under the title, so a name never stands alone for an account.
 */
export function personWords(person) {
  const name = clean(person?.name)
  if (name && !name.startsWith('@') && name !== 'Someone') return name
  const handle = bareHandle(person?.handle)
  return handle ? `@${handle}` : 'this account'
}

/**
 * The line beside every Block, where the decision is made: what a block does,
 * that they aren't told, and (spec §7, CLAUDE.md Privacy) that a block is a
 * public record. "You'll stop following them" only when you do.
 */
export function blockWords({ following = false } = {}) {
  const seen = following
    ? 'You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them.'
    : 'You won’t see each other’s check-ins, likes or replies here.'
  return `${seen} They aren’t told, but blocks are public records, as on Bluesky.`
}

/** Their name, else their handle, else '' (the detail line leaves it out). */
export function ownerWords(target) {
  const name = clean(target?.name)
  if (name) return name
  const handle = bareHandle(target?.handle)
  return handle ? `@${handle}` : ''
}

/** A reply's or note's text, cut on a word to at most `max` characters, with an ellipsis. */
export function snippet(text, max = 60) {
  const t = clean(text)
  if (t.length <= max) return t
  const cut = t.slice(0, max - 1)
  const at = cut.lastIndexOf(' ')
  return `${(at > max * 0.5 ? cut.slice(0, at) : cut).replace(/[\s,.;:!?-]+$/, '')}…`
}

const labelOf = (target) => clean(target?.label || (target?.type === 'tracker' ? target?.trackerName : ''))

/**
 * May this viewer report it? A known type, a DID, an at-uri for anything
 * but an account, and never the viewer's own (account or content).
 */
export function canReportTarget(target, viewerDid = null) {
  if (!target || !REPORT_TYPES.includes(target.type)) return false
  if (!target.did || typeof target.did !== 'string') return false
  if (viewerDid && target.did === viewerDid) return false
  if (target.type !== 'account' && !isAtUri(target.uri)) return false
  return true
}

/**
 * The subject `services/reportService.js#submitReport` sends:
 * `{ type: 'account', did }` or `{ type, uri, did, collection }`; null when
 * the target can't be reported.
 */
export function reportSubject(target) {
  if (!canReportTarget(target)) return null
  if (target.type === 'account') return { type: 'account', did: target.did }
  return { type: target.type, uri: target.uri, did: target.did, collection: target.collection || null }
}

/**
 * The sheet's title, naming what is reported: "Report @mira.bsky.social",
 * "Report “Morning run”", "Report this check-in", "Report this reply" (or
 * "Report this note"), "Report this challenge".
 */
export function reportTitle(target) {
  switch (target?.type) {
    case 'account':
      return `Report ${personWords(target)}`
    case 'tracker': {
      const name = labelOf(target)
      return name ? `Report “${name}”` : 'Report this tracker'
    }
    case 'entry':
      return 'Report this check-in'
    case 'comment':
      return target.noun === 'note' ? 'Report this note' : target.noun === 'feedback' ? 'Report this feedback' : 'Report this reply'
    case 'challenge':
      return 'Report this challenge'
    default:
      return 'Report'
  }
}

/**
 * The line under the title, saying exactly which one ('' when the title
 * already says it all): an account's name beside its handle; whose a
 * tracker is; an entry's reading and whose; a reply's words and whose; a
 * challenge's name and whose.
 */
export function reportDetail(target) {
  if (!target) return ''
  const owner = ownerWords(target)
  const label = labelOf(target)
  const join = (a, b) => [a, b].filter(Boolean).join(' · ')
  switch (target.type) {
    case 'account': {
      // The title names them; the handle says which account, when the title doesn't.
      const handle = bareHandle(target.handle)
      return handle && personWords(target) !== `@${handle}` ? `@${handle}` : ''
    }
    case 'tracker':
      return owner ? `By ${owner}` : ''
    case 'entry':
      return join(label, owner)
    case 'comment': {
      const said = snippet(target.label)
      return join(said ? `“${said}”` : '', owner)
    }
    case 'challenge':
      return join(label, owner ? `made by ${owner}` : '')
    default:
      return ''
  }
}

/**
 * What a send that failed means, for the sheet's words: 'offline' (no
 * connection), 'unavailable' (nowhere to keep reports yet), 'signed-out'
 * (the session lapsed), 'rate-limited' (too many reports in a short time)
 * or 'error' (anything else: try again). `err` is what submitReport threw
 * (`status`, `code`).
 */
export function reportFailure(err, { online = true } = {}) {
  if (online === false) return 'offline'
  if (err?.code === 'not_configured' || err?.code === 'not-configured') return 'unavailable'
  if (err?.status === 401) return 'signed-out'
  if (err?.status === 429 || err?.code === 'rate_limited') return 'rate-limited'
  return 'error'
}

/** The words each failure shows (ink with the alert icon, never red). */
export const FAILURE_WORDS = {
  offline: 'Reporting needs a connection. Send it once you’re back online.',
  unavailable: 'Reporting isn’t available in this app yet, so it can’t be sent.',
  'signed-out': 'Your sign-in has lapsed. Sign in again, then send it: what you chose here is kept.',
  'rate-limited': 'You’ve sent a lot of reports in a short time. Try again in a while.',
  error: 'Couldn’t send the report. Try again.',
}

/**
 * Where an unsent report's reason and note wait across a sign-in (the
 * sheet keeps them in sessionStorage under this key, and clears it once the
 * report is sent): one per thing reported.
 */
export function reportDraftKey(target) {
  if (!target?.type || !target?.did) return ''
  return `report-draft:${target.type}:${target.type === 'account' ? target.did : target.uri || target.did}`
}

/** The draft kept as `raw`, for the account that wrote it (`by`): null for any other one signed in here. */
export function reportDraftOf(raw, did) {
  try {
    const d = JSON.parse(raw || 'null')
    return d && typeof d === 'object' && !Array.isArray(d) && (!d.by || d.by === did) ? d : null
  } catch {
    return null
  }
}

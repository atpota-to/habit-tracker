// "Groups and challenges" on Friends (D11's carousel on a phone, DD5's rail
// card and featured challenge on desktop; data-map §6.11).
//
// PURE. The screen hands in the challenges you can see (yours from the
// store, joined ones read off their owners' PDSes), your participations and
// a scoring function; this file orders them and words each one. Rank words
// name ranks, never people (spec §2.5, §7). The cards' figures come from the
// same board as the Groups rows (hooks/useChallengeBoard); `challengeFigure`
// is the older card figure, kept for its callers. The featured card falls
// back to a public challenge from the AppView (`featuredFromDiscovery`).

import { challengeLifecycle } from './challenge.js'
import { challengeWindow, whenText } from './challengeView.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { spaceOfUri } from './spaceUri.js'

const ORD = { one: 'st', two: 'nd', few: 'rd', other: 'th' }
let plural = null
/** 1st, 2nd, 3rd, 4th, 11th, 22nd. */
export function ordinal(n) {
  const k = Math.round(Number(n))
  if (!Number.isFinite(k) || k <= 0) return ''
  try {
    plural = plural || new Intl.PluralRules('en-GB', { type: 'ordinal' })
    return `${k}${ORD[plural.select(k)] || 'th'}`
  } catch {
    const t = k % 100
    if (t >= 11 && t <= 13) return `${k}th`
    return `${k}${['th', 'st', 'nd', 'rd'][k % 10] || 'th'}`
  }
}

const LIFE_ORDER = { active: 0, upcoming: 1, ended: 2 }
const DAY = 86400000
/** How long an ended challenge stays in the list. */
export const ENDED_KEEP_DAYS = 7

/**
 * The challenges to show, in order: running ones ending soonest first, then
 * upcoming ones starting soonest, then ones that ended in the last week. Each
 * `{ uri, challenge, joined, participation, space, lifecycle, when, kind }`;
 * `kind` is 'Group challenge' in a space, else 'Challenge'. `challenges` are
 * records (`{ uri, value }`), deduped by URI; `participations` your
 * `challengeParticipant` records.
 */
export function challengeEntries({ challenges = [], participations = [], now = new Date() } = {}) {
  const joinedBy = new Map()
  for (const p of participations || []) if (p?.value?.challenge) joinedBy.set(p.value.challenge, p)
  const seen = new Set()
  const out = []
  for (const c of challenges || []) {
    if (!c?.uri || !c.value || seen.has(c.uri)) continue
    seen.add(c.uri)
    const v = c.value
    const lifecycle = challengeLifecycle(v, now)
    if (lifecycle === 'ended') {
      const end = v.endDate ? Date.parse(`${String(v.endDate).slice(0, 10)}T23:59:59`) : NaN
      if (!Number.isFinite(end) || now.getTime() - end > ENDED_KEEP_DAYS * DAY) continue
    }
    const space = c.space || spaceOfUri(c.uri) || null
    out.push({
      uri: c.uri,
      challenge: c,
      joined: joinedBy.has(c.uri),
      participation: joinedBy.get(c.uri) || null,
      space,
      lifecycle,
      when: whenText(lifecycle, challengeWindow(v, now)) || (lifecycle === 'ended' ? 'Ended' : ''),
      kind: space ? 'Group challenge' : 'Challenge',
      name: v.name || 'Challenge',
    })
  }
  const key = (e) => {
    const v = e.challenge.value
    if (e.lifecycle === 'active') return Date.parse(v.endDate || '') || Infinity
    if (e.lifecycle === 'upcoming') return Date.parse(v.startDate || '') || Infinity
    return -(Date.parse(v.endDate || '') || 0)
  }
  out.sort((a, b) => LIFE_ORDER[a.lifecycle] - LIFE_ORDER[b.lifecycle] || key(a) - key(b) || a.name.localeCompare(b.name))
  return out
}

/**
 * The challenge DD5's rail features: the next upcoming one you haven't
 * joined yet (so Join means something), or null.
 */
export function featuredChallenge(entries = []) {
  return (entries || []).find((e) => e.lifecycle === 'upcoming' && !e.joined) || null
}

/**
 * The public challenge DD5 features when none of yours is upcoming: of the
 * AppView's open challenges (hooks/useChallengeDiscovery's items, `{ uri,
 * value, joined }`, which already leave out yours, the ones you're in and the
 * invite-only ones you aren't on), the first still to start, as an entry in
 * `challengeEntries`' shape carrying `people`, how many are in. Null with none.
 */
export function featuredFromDiscovery(items = [], now = new Date()) {
  for (const it of items || []) {
    if (!it?.uri || !it.value) continue
    const [e] = challengeEntries({ challenges: [{ uri: it.uri, value: it.value }], now })
    if (e && e.lifecycle === 'upcoming') return { ...e, people: Math.max(0, Math.trunc(Number(it.joined) || 0)) }
  }
  return null
}

/**
 * The featured card's line (DD5): "214 people in, including Jonas" from the
 * entry's `people` and `including` (the first name of someone you follow who
 * is in), else the challenge's description, else ''.
 */
export function featuredLine(entry) {
  if (!entry) return ''
  const n = Number(entry.people)
  if (Number.isFinite(n) && n > 0) {
    const count = `${n.toLocaleString()} ${n === 1 ? 'person' : 'people'} in`
    return entry.including ? `${count}, including ${entry.including}` : count
  }
  return String(entry.challenge?.value?.description || '').trim()
}

/** A first name for "including Jonas": the display name's first word, else the @handle, else ''. */
export function firstName(profile) {
  const word = String(profile?.displayName || '').trim().split(/\s+/)[0]
  if (word) return word
  return profile?.handle ? `@${profile.handle}` : ''
}

/**
 * "Public challenge · starts Sunday 1 November": the featured card's kicker.
 * Dates read in the user's locale (spec §7); `locale` pins it for checks.
 */
export function featuredKicker(entry, locale) {
  if (!entry) return ''
  const v = entry.challenge?.value || {}
  const kind = entry.space ? 'Group challenge' : v.visibility === 'public' ? 'Public challenge' : 'Challenge'
  const start = v.startDate ? new Date(`${String(v.startDate).slice(0, 10)}T12:00:00`) : null
  if (!start || Number.isNaN(start.getTime())) return kind
  const day = start.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long' })
  return `${kind} · starts ${day}`
}

/**
 * A card's figure as `{ big, small }`:
 * - in a group, your rank among its members: { big: '3rd', small: 'of 6' };
 * - otherwise your own figure: { big: '47.6', small: 'km' } or with a
 *   target { big: '17', small: 'of 18 days' };
 * - a streak: { big: '2', small: 'days in a row', compact: 'in a row' }
 *   (`compact` is for a row whose title already names the challenge);
 * - nothing to read yet (not joined, no entries, nothing logged in its
 *   window: `current` null): null.
 * `status` is your standing (`challengeSelfProgress`), `rank` `{ at, of }`
 * when a group's standings are known.
 */
export function challengeFigure(entry, status, rank = null) {
  if (rank && rank.at > 0 && rank.of > 0) return { big: ordinal(rank.at), small: `of ${rank.of}` }
  if (!status || status.indeterminate) return null
  // Nothing logged yet is no reading (goals.js gives `current: null`), never 0.
  if (status.current == null || status.current === '') return null
  const cur = Number(status.current)
  if (!Number.isFinite(cur)) return null
  const substrate = entry?.challenge?.value?.substrate
  const asTime = substrate === 'time' && !status.unit && (status.type === 'reach' || status.type === 'limit')
  const fmt = asTime ? formatDurationPadded : formatNum
  const tgt = Number(status.target)
  const unit = status.unit || ''
  if (status.type === 'streak' && !unit) {
    // A streak's figure is a run of periods: "2 days in a row".
    const period = PERIOD_WORD[entry?.challenge?.value?.goal?.cadence?.frequency] || 'day'
    return { big: fmt(cur), small: `${cur === 1 ? period : `${period}s`} in a row`, compact: 'in a row' }
  }
  if (Number.isFinite(tgt) && tgt > 0) return { big: fmt(cur), small: `of ${[fmt(tgt), unit].filter(Boolean).join(' ')}` }
  return { big: fmt(cur), small: unit }
}

const PERIOD_WORD = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

/** The figure as one string for a row's value ("3rd of 6", "47.6 km"), or ''. */
export function figureText(fig) {
  if (!fig) return ''
  return [fig.big, fig.small].filter(Boolean).join(' ')
}

/** "5 members", "1 member", or '' when the count isn't known. */
export function membersText(n) {
  const k = Number(n)
  if (!Number.isFinite(k) || k <= 0) return ''
  return `${k} ${k === 1 ? 'member' : 'members'}`
}

// The refusals that close a group to you (constants/spaces.js#GONE_REFUSALS,
// and a group host's member whose read was refused).
const CLOSED = new Set(['not-member', 'closed-to-members', 'deleted', 'deactivated'])

/**
 * The groups Friends shows (D11's cards, DD5's rows), of both kinds: the
 * ones this app made that you're in, and a group host's that has added this
 * app (one that hasn't holds nothing yet: Groups and challenges lists it).
 * Never one closed to you (`refusedBySpace`: spaceStore's last refusal per
 * group), or a group host's switched off or no longer listing you.
 */
export function stripGroups(groups = [], refusedBySpace = {}) {
  return (groups || []).filter((g) => {
    if (!g?.uri || CLOSED.has(refusedBySpace?.[g.uri])) return false
    if (g.kind !== 'hosted') return true
    // One none of this app's group hosts knows can't be opened: Groups and challenges says so.
    return (g.added || g.joined) && !g.deactivated && g.vouched !== false && !g.hostRefused
  })
}

/**
 * A group's card and row words: `{ kicker, line, subtitle, members, open }`.
 * A group this app made is a "Private group" with its members; a group
 * host's reads its handle (its name is the title), and one whose admins
 * opened it to anyone is a "Group" (`open`: its icon is the globe, not the
 * lock). D11's card prints the kicker over the name and `line` under it;
 * DD5's row its `subtitle` under the name and `members` on the right.
 */
export function groupTileWords(group = {}) {
  const members = membersText(group.members)
  if (group.kind !== 'hosted') return { kicker: 'Private group', line: members, subtitle: 'Private group', members, open: false }
  const open = !!group.open
  const kicker = open ? 'Group' : 'Private group'
  // A group with no display name is named by its handle: never twice on one card.
  const raw = String(group.handle || '').trim()
  const handle = raw && raw !== String(group.name || '').trim() ? raw : ''
  return { kicker, line: [handle, members].filter(Boolean).join(' · '), subtitle: handle || kicker, members, open }
}

/** Your rank in a ranked field (`rows` from `rankParticipants`, yours flagged `you`): `{ at, of }` or null. */
export function rankOf(rows = []) {
  const i = (rows || []).findIndex((r) => r && r.you)
  if (i < 0) return null
  return { at: i + 1, of: rows.length }
}

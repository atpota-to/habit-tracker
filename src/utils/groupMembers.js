// The people in a group, and the ones waiting to join it (pure; spec §6 "A
// group", §10.77): who a group's page shows, and the two pages of all of them
// with a search (/friends/groups/members, /friends/groups/requests). Both
// kinds of group have members: an Atmosphere Group's come from its roster
// (utils/atgroups.js), a private group's from its member list. Only an
// Atmosphere Group is asked to let people in. scripts/check-atgroups.mjs
// asserts it.
//
//   groupMembers(roster)               [{ did, roles, member }], whoever runs it first
//   privateMembers(list, authority)    [{ did, owner }], its owner first
//   memberRow(m, profile, myDid)       the words of a row
//   requestRow(request, profile)       someone waiting, as a row
//   fewRequests(rows, total)           { rows, more } for the group's page
//   findMembers(rows, query)           the rows a search keeps
//   membersLine, waitingLine, nobodyWords
//                                      what a page says over them, or in their place
import { ADMIN_ROLE, MEMBER_ROLE } from '../constants/groups.js'
import { abilitiesOf, managesAnything, memberCountWords, rolesWords } from './atgroups.js'
import { snippet } from './moderation.js'
import { fold, tokensOf, wordsOf } from './searchText.js'

/** How many of its members a group's page shows; the rest are a press away. */
export const MEMBERS_SHOWN = 5
/** And of the people waiting to join, each with two answers and maybe a message under them. */
export const REQUESTS_SHOWN = 3
/** How much of a message the group's page shows: about three lines on a phone, of up to 2,000 characters. */
export const MESSAGE_SHOWN = 120

// An admin, someone whose roles run something, a role that is only a name, everyone else.
function rankIn(roster) {
  const known = new Map()
  return (m) => {
    const roles = (m.roles || []).filter((r) => r !== MEMBER_ROLE)
    if (!roles.length) return 3
    if (roles.includes(ADMIN_ROLE)) return 0
    const key = roles.join(' ')
    if (!known.has(key)) known.set(key, managesAnything(abilitiesOf(roster, m.did)) ? 1 : 2)
    return known.get(key)
  }
}

/** Everyone who confirmed, whoever runs the group first, then the longest in it. */
export function groupMembers(roster) {
  const rank = rankIn(roster)
  return (roster?.members || [])
    .filter((m) => m.confirmed)
    .map((m) => ({ did: m.did, roles: rolesWords(roster, m), member: m, rank: rank(m), since: Date.parse(m.createdAt) || Infinity }))
    .sort((a, b) => a.rank - b.rank || (a.since === b.since ? 0 : a.since - b.since))
    .map(({ did, roles, member }) => ({ did, roles, member }))
}

/** A private group's members, its owner first, the others as the list has them. */
export function privateMembers(list, authority) {
  const all = (list || []).map((m) => ({ did: m.did, owner: m.did === authority }))
  return [...all.filter((m) => m.owner), ...all.filter((m) => !m.owner)]
}

export const personName = (p, unknown = 'A member') => p?.displayName || (p?.handle ? `@${p.handle}` : unknown)

/** A member as a row: who they are (`profile`, {} while it isn't known), and their roles or their handle under it. */
export function memberRow(m, profile, myDid) {
  const p = profile || {}
  const you = !!myDid && m.did === myDid
  return {
    ...m,
    you,
    name: you ? 'You' : personName(p),
    sub: m.roles || (!you && p.displayName && p.handle ? `@${p.handle}` : ''),
    displayName: p.displayName || '',
    handle: p.handle || '',
    avatar: p.avatar || '',
  }
}

/** Someone waiting to join, as a row: what they wrote, else their handle, under who they are. */
export function requestRow(request, profile) {
  const p = profile || {}
  return {
    did: request.member,
    name: personName(p, 'Someone'),
    sub: (request.message || '').trim() || (p.displayName && p.handle ? `@${p.handle}` : ''),
    displayName: p.displayName || '',
    handle: p.handle || '',
    avatar: p.avatar || '',
  }
}

/**
 * The few a group's page shows of `total` waiting, a long message cut short,
 * and whether there is `more` to read on the page of all of them.
 */
export function fewRequests(rows = [], total = rows.length) {
  const few = rows.slice(0, REQUESTS_SHOWN).map((r) => ({ ...r, sub: snippet(r.sub, MESSAGE_SHOWN) }))
  return { rows: few, more: total > few.length || few.some((r, i) => r.sub !== snippet(rows[i].sub, Infinity)) }
}

// A handle answers by its first part or from its start, and by what follows
// only once a dot is typed: most end alike (.bsky.social), so "so" would
// otherwise find everyone.
function inHandle(handle, t) {
  return handle.split('.')[0].includes(t) || handle.startsWith(t) || (t.includes('.') && handle.includes(t))
}

/**
 * The rows a search keeps: every word of it is in their name, their handle
 * (an @ asks for the handle alone), a role of theirs, or "you". Someone whose
 * name has a word beginning as the search does comes first.
 */
export function findMembers(rows = [], query = '') {
  const tokens = tokensOf(query).filter((t) => t !== '@')
  if (!tokens.length) return rows
  const first = []
  const rest = []
  for (const r of rows) {
    const name = fold(r.displayName)
    const handle = fold(r.handle)
    const begins = (t) => wordsOf(name).some((w) => w.startsWith(t)) || (r.you && 'you'.startsWith(t))
    const roles = wordsOf(fold([r.roles, r.owner ? 'owner' : ''].join(' ')))
    const has = (t) => (t[0] === '@' ? inHandle(handle, t.slice(1)) : begins(t) || name.includes(t) || inHandle(handle, t) || roles.some((w) => w.startsWith(t)))
    if (tokens.every(has)) (begins(tokens[0]) ? first : rest).push(r)
  }
  return [...first, ...rest]
}

const matchWords = (n) => `${n} ${n === 1 ? 'match' : 'matches'}`
/** "168 members", or what a search found: "1 match". */
export const membersLine = (found, searching) => (searching ? matchWords(found) : memberCountWords(found))
/** "24 people", the same way. */
export const waitingLine = (found, searching) => (searching ? matchWords(found) : `${found} ${found === 1 ? 'person' : 'people'}`)

/** When a search finds nobody. */
export const nobodyWords = (query) => `Nobody here matches “${String(query || '').trim()}”`

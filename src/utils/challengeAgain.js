// Doing a challenge that has ended again (D-67): the same setup in a new
// record of your own. Pure; screens/challenge/AgainSheet.jsx draws it.
//
//   againDates(v, now)                       → { start, end } day keys
//   againFields(v, { name, start, end, … })  → what the store's createChallenge takes
//   againProblem(v, { name, start, end, now }) → { field, message } | null
//   againTracker(challenge, trackers, { spaceOf, last }) → the one it would count with, or null
//   againWho(v, { space, myDid })            → who it is for, in a line

import { dayKey } from './dates.js'
import { NAME_MAX, datesProblem, dayIso, dayOf, suggestedDates } from './groups.js'
import { periodsIn, streakRule } from './challengeStreaks.js'
import { compatibleTrackers, dayTrackers } from './challenge.js'

// What a copy takes of a record someone else may have written: the lexicon's
// own fields and nothing more, so nothing unknown is carried into your repo.
const KEPT = ['substrate', 'goal', 'winBy', 'sharedTarget', 'template', 'icon', 'description']

const dayFrom = (key) => {
  const [y, m, d] = String(key).split('-').map(Number)
  return new Date(y, m - 1, d)
}

// Whole days from one key to another, whatever the clocks did between them.
const daysBetween = (a, b) => Math.round((dayFrom(b) - dayFrom(a)) / 86400000)

/**
 * As long again: the same number of days from today; for one won on weeks or
 * months, as many whole ones as it had, from the next one (today when it is a
 * Monday, or the 1st).
 */
export function againDates(v, now = new Date()) {
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  const long = start && end && end >= start ? daysBetween(start, end) : 29
  const rule = streakRule(v)
  const freq = rule?.freq
  if (freq !== 'weekly' && freq !== 'monthly') {
    return { start: dayKey(now), end: dayKey(new Date(now.getFullYear(), now.getMonth(), now.getDate() + long)) }
  }
  const from = suggestedDates({ win: 'periods', every: freq }, now).start
  const at = dayFrom(from)
  const n = Math.max(1, periodsIn(v))
  return { start: from, end: dayKey(freq === 'weekly' ? new Date(at.getFullYear(), at.getMonth(), at.getDate() + n * 7 - 1) : new Date(at.getFullYear(), at.getMonth() + n, 0)) }
}

/** The people it counted, without you: who an invite-only one is for again. */
export function againPeople(v, myDid) {
  const list = Array.isArray(v?.allowlist) ? v.allowlist : []
  return [...new Set(list.filter((d) => typeof d === 'string' && d.startsWith('did:') && d !== myDid))]
}

/** The `createChallenge` fields for doing `v` again: its setup, a name and dates, and the same people (a public one's allowlist, with you on it). */
export function againFields(v, { name, start, end, space = false, myDid = null, makerDid = null } = {}) {
  const fields = { name: Array.from(String(name || '').trim()).slice(0, NAME_MAX).join(''), startDate: dayIso(start), endDate: dayIso(end) }
  for (const k of KEPT) if (v?.[k] !== undefined) fields[k] = v[k]
  // One kept off the lists (older versions and other apps make them) stays off.
  if (!space && v?.visibility === 'unlisted') fields.visibility = 'unlisted'
  const people = againPeople(v, myDid)
  // Whoever made the last one counted on it without being invited to their own.
  if (!space && people.length) fields.allowlist = [...new Set([myDid, ...people, makerDid].filter(Boolean))].slice(0, 500)
  return fields
}

/** The first thing stopping it, with the field it belongs to; null when nothing is. */
export function againProblem(v, { name, start, end, now = new Date() } = {}) {
  if (!String(name || '').trim()) return { field: 'name', message: 'Give it a name.' }
  return datesProblem(v, { start, end, now })
}

/** The tracker of yours it would count with: the one that counted the last one, where it still can, else the first that can as it is; null for a new one. */
export function againTracker(challenge, trackers, { spaceOf, last = null } = {}) {
  const fits = compatibleTrackers(challenge, trackers, spaceOf)
  const again = last && [...fits, ...dayTrackers(challenge, trackers, spaceOf)].find((t) => t.uri === last.uri)
  // One off your profile is never picked for you, but for one that counted already (D-57).
  return again || fits.find((t) => spaceOf?.(t) || t.value?.visibility === 'public') || null
}

/** Who it is for, in a line: "Anyone can join.", "It counts you and the 3 people who were invited.", "Everyone in the group can join." */
export function againWho(v, { space = false, myDid = null } = {}) {
  if (space) return 'Everyone in the group can join.'
  const n = againPeople(v, myDid).length
  if (!n) return 'Anyone can join.'
  return n === 1 ? 'It counts only you and the person who was in the last one.' : `It counts only you and the ${n} people who were in the last one.`
}

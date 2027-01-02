// What the app lets you use without supporting it (D-43): so many active
// trackers, so many custom boards. Pure: the store (state/trackerStore.js), the
// screens, scripts/check-limits.mjs and the iOS app's Limits.swift, which is
// held to it, all go by these rules.
//
// The numbers are the server's (backend/lib/limits.js), kept on this device
// with when they were read (state/limitsStore.js). Nothing known of them limits
// nothing, and neither does support that counts now, or that ended less than
// SUPPORT_GRACE_DAYS ago.
//
// Past a limit, what is over it is read only: it stays, with its history and
// its figures, and can be exported, archived and deleted, but takes no log, and
// a connected one stops counting. The oldest stay in use. The store marks each
// one as its state changes, so a screen asks isReadOnly(tracker) and never
// counts for itself: a tracker's `overLimit` is the limit it is past (10), a
// board's is true.
import { isSpaceUri, parseSpaceUri } from './spaceUri.js'
import { cleanInvites } from './invites.js'

export const SUPPORT_GRACE_DAYS = 30
const DAY_MS = 86400000

const ms = (iso) => {
  const t = typeof iso === 'string' ? Date.parse(iso) : NaN
  return Number.isNaN(t) ? null : t
}
const allowance = (v, least) => (Number.isInteger(v) && v >= least ? v : null)

/** The server's `limits` as they may be used: `{ trackers, boards }`, each a count or null for no limit; null for none. */
export function cleanLimits(raw) {
  const trackers = allowance(raw?.trackers, 1)
  const boards = allowance(raw?.boards, 0)
  return trackers === null && boards === null ? null : { trackers, boards }
}

/**
 * What this device keeps of the server's answer, or null for one it can't read.
 * `via` is there only for what a supporter has without paying: 'anisota', an
 * Anisota membership, or 'grant', given by an admin (D-55), or 'invites',
 * earned by bringing friends (D-72). `invited` is how those friends stood at
 * the last answer (utils/invites.js#inviteMark), so the next one that moved
 * can be told from it; `invites` what they earn, for the Invite card to be
 * there from the first frame, without who they are.
 */
export function cleanReading(raw) {
  if (!raw || typeof raw !== 'object') return null
  const invites = cleanInvites(raw.invites && { ...raw.invites, friends: [], granted: false })
  return {
    limits: cleanLimits(raw.limits),
    active: raw.active === true,
    endedAt: ms(raw.endedAt) === null ? null : raw.endedAt,
    ...(VIA.includes(raw.via) ? { via: raw.via } : {}),
    ...(Number.isInteger(raw.invited?.counted) && Number.isInteger(raw.invited.given) ? { invited: { counted: raw.invited.counted, given: raw.invited.given } } : {}),
    ...(invites ? { invites } : {}),
  }
}
const VIA = ['anisota', 'grant', 'invites']

const ENDED = { anisota: 'Your Anisota membership has ended.', grant: 'Your full access has ended.', invites: 'The time you earned as a supporter has ended.' }
/** What ended, in words: support, or what stood for it without paying (`via`, D-55, D-72). */
export const endedWords = (via) => ENDED[via] || 'Your support has ended.'

/** When limits come back after support that ended (ms), or null. */
export function graceEnds(reading) {
  const ended = ms(reading?.endedAt)
  return ended === null || reading.active ? null : ended + SUPPORT_GRACE_DAYS * DAY_MS
}

/** The limits in force for this account now, or null for none. */
export function limitsFor(reading, nowMs) {
  if (!reading?.limits || reading.active) return null
  const until = graceEnds(reading)
  return until !== null && nowMs < until ? null : reading.limits
}

/** Oldest first; one with no date last, and the same date by address, so every device agrees. */
function oldestFirst(a, b) {
  const x = ms(a.value?.createdAt) ?? Infinity
  const y = ms(b.value?.createdAt) ?? Infinity
  if (x !== y) return x < y ? -1 : 1
  return a.uri < b.uri ? -1 : a.uri > b.uri ? 1 : 0
}

/** Whose record it is: in a space, the member who wrote it, not the space's. */
export const challengeOwner = (uri) => (isSpaceUri(uri) ? parseSpaceUri(uri)?.did : /^at:\/\/([^/]+)/.exec(uri || '')?.[1]) || null

/**
 * The trackers that count toward no limit: each made to join someone else's
 * challenge, until that challenge is over (`over`: the uris of those known to
 * be). One that couldn't be looked up is taken to be running.
 */
export function challengeTrackers(participations, did, over = new Set()) {
  const free = new Set()
  for (const p of participations || []) {
    const v = p?.value
    if (v?.joinedVia !== 'clone' || !v.tracker || !v.challenge) continue
    if (challengeOwner(v.challenge) !== did && !over.has(v.challenge)) free.add(v.tracker)
  }
  return free
}

/** The active trackers that count toward the limit, oldest first. */
export const countedTrackers = (trackers, exempt = new Set()) =>
  (trackers || []).filter((t) => !t.value?.archivedAt && !exempt.has(t.uri)).sort(oldestFirst)

/** The uris past `limit`, of `list` in the order they are kept. */
const past = (list, limit) => new Set(limit === null || limit === undefined ? [] : list.slice(limit).map((r) => r.uri))

/** `list` with `overLimit: mark` on those in `over`: the same array, and the same objects, where nothing changes. */
export function markOver(list, over, mark = true) {
  let changed = false
  const next = (list || []).map((r) => {
    const want = over.has(r.uri) ? mark : undefined
    if (r.overLimit === want) return r
    changed = true
    if (want) return { ...r, overLimit: want }
    const { overLimit, ...rest } = r
    return rest
  })
  return changed ? next : list
}

/** The store's trackers and custom boards, each marked by the limits in force. */
export function applyLimits({ trackers, dashboards, participations }, { limits, did, over }) {
  const exempt = limits ? challengeTrackers(participations, did, over) : new Set()
  return {
    trackers: markOver(trackers, past(limits ? countedTrackers(trackers, exempt) : [], limits?.trackers), limits?.trackers),
    dashboards: markOver(dashboards, past(limits ? [...(dashboards || [])].sort(oldestFirst) : [], limits?.boards)),
  }
}

/** How many more trackers can be active: a count, or null for no limit. */
export function trackersLeft({ trackers, participations }, { limits, did, over }) {
  if (!limits || limits.trackers === null) return null
  return Math.max(0, limits.trackers - countedTrackers(trackers, challengeTrackers(participations, did, over)).length)
}

/** How many more custom boards can be made: a count, or null for no limit. */
export const boardsLeft = ({ dashboards }, { limits }) =>
  !limits || limits.boards === null ? null : Math.max(0, limits.boards - (dashboards || []).length)

export const NO_LIMITS = Object.freeze({ limits: null, trackers: null, boards: null, past: 0 })

/** What the limits in force leave: them, how many more trackers and boards can be made (null for no limit), and how many trackers are past it. */
export function roomOf(state, now) {
  if (!now.limits) return NO_LIMITS
  const { limits, did, over } = now
  const counted = countedTrackers(state.trackers, challengeTrackers(state.participations, did, over)).length
  return { limits, trackers: trackersLeft(state, now), boards: boardsLeft(state, now), past: limits.trackers === null ? 0 : Math.max(0, counted - limits.trackers) }
}

/** Does this tracker take nothing now: archived, or past the limit? */
export const isReadOnly = (tracker) => !!(tracker?.value?.archivedAt || tracker?.overLimit)

/* ---- the words ---- */

const many = (n, one, more = `${one}s`) => `${n} ${n === 1 ? one : more}`

/** Under a tracker past the limit, and the toast when something would log to it; `name` where the screen isn't the tracker's own. */
export const readOnlyWords = (n, name = '') => `${String(name || '').trim() ? `${String(name).trim()} is read only` : 'Read only'}. You can keep ${many(n, 'active tracker')} without supporting the app, the oldest first. Archive older ones to use this one.`

/** At the top of Trackers while some are past the limit (`room`, roomOf's): how many, why, and the way out that costs nothing; '' with none. */
export function pastLimitWords({ limits, past = 0 } = {}) {
  if (!limits || !(past > 0)) return ''
  const one = past === 1
  return `${many(past, 'tracker')} ${one ? 'is' : 'are'} read only. You can keep ${many(limits.trackers, 'active tracker')} without supporting the app, the oldest first. Archive ${one ? 'an older one to use it' : 'older ones to use them'}.`
}

/** Where a tracker would be made, or made active again, and there is no room (`room`, roomOf's). */
export function trackersFullWords({ limits, past = 0 }) {
  const keep = `You can keep ${many(limits.trackers, 'active tracker')} without supporting the app`
  return past ? `${keep}, and you have ${limits.trackers + past}. Archive ${past + 1} to make room.` : `${keep}. Archive one to make room.`
}

/** Room for some, but not for all that was picked: "You can add 2 more trackers without supporting the app." */
export const roomWords = (left) =>
  left > 0 ? `You can add ${left} more ${left === 1 ? 'tracker' : 'trackers'} without supporting the app.` : 'You can’t add more trackers without supporting the app.'

/** Where room is worth saying before anything is filled in: when little is left. */
export const ROOM_SAID_FROM = 3
export const roomNote = (left) => (left !== null && left > 0 && left <= ROOM_SAID_FROM ? roomWords(left) : '')

/** Where a custom board would be made and there is no room. */
export const boardsFullWords = (n) => (n > 0 ? `You can keep ${many(n, 'custom board')} without supporting the app.` : 'Custom boards come with supporting the app.')

/** On a custom board past the limit. */
export const boardReadOnlyWords = (n) => (n > 0 ? `View only. ${boardsFullWords(n)}` : `View only. ${boardsFullWords(0)}`)

/** More picked than there is room for (first run, a new area). */
export const tooManyWords = (picked, left) => `You picked ${many(picked, 'new tracker')}. ${roomWords(left)}`

/** What supporting gives, on the Support sheet. */
export function supportWords(limits) {
  if (!limits) return 'Support pays for running the app, and a supporter badge shows beside your name.'
  const more = [limits.trackers === null ? null : 'active trackers', limits.boards === null ? null : 'custom boards'].filter(Boolean)
  return `Support pays for running the app. You can keep as many ${more.join(' and ')} as you like, and a supporter badge shows beside your name.`
}

/** What there is without it, on the same sheet, and from when for support that ended lately ('' when nothing is limited). */
export function withoutSupportWords(reading, nowMs) {
  const limits = reading?.limits
  if (!limits || reading.active) return ''
  const has = [limits.trackers === null ? null : many(limits.trackers, 'active tracker'), limits.boards === null ? null : limits.boards ? many(limits.boards, 'custom board') : 'no custom boards'].filter(Boolean)
  const until = graceEnds(reading)
  if (until === null || nowMs >= until) return `Without it you can keep ${has.join(' and ')}.`
  const day = new Date(until).toLocaleDateString('en-GB', { day: 'numeric', month: 'long' })
  return `${endedWords(reading.via)} From ${day} you can keep ${has.join(' and ')}, and the rest will be read only.`
}

// How the Trackers list and board group their trackers (pure; plan P4.1,
// P4.2; decision D-13; artboards D4, D5, DD3):
//
//   checkinGroups(input)   by check-in: each check-in a group with its time
//                          and state ("8:30 PM · 6 to go", "Done 7:12 AM"), then
//                          "Not in a check-in" (no heading when that is the
//                          only group)
//   folderGroups(...)      by area, a folder's UI name (D-27; group space
//                          descriptors left out; the list keeps an empty
//                          area in its place; with the areas' private parts,
//                          a tracker kept in the personal space draws under
//                          its area)
//   groupFrom(value)       which of the two an address asks for: by area
//                          unless it says `?group=checkin` (D-53)
//   groupQuery(group)      the query string a grouping travels in: none for
//                          by area, the one you get without asking
//   filterGroups(...)      the groups with only the trackers a search matches
//   folderPickList(...)    the trackers a folder can hold (live, same repo)
//   folderMembersToSave()  a folder's members after the folder sheet: the
//                          chosen trackers in their order, and what it held
//                          that the sheet didn't list (challenges, archived)
//   moveMember(...)        one tracker a place up or down in a folder
//
// Each group draws its trackers in an order of its owner's: an area's its
// members', a check-in's the one it asks in, and those in neither the one
// they were put in on the board (trackerOrder.js, D-79).
//
// A tracker asked by several check-ins is drawn once, under the first one
// that still asks today (then the finished ones, then the paused ones).
// Pure: `now` is an argument and the device settings come in as functions
// (scripts/check-trackers.mjs).

import { nextOccurrence, slotProgress, progressFor, isPaused, dayKey, addDays } from './checkin.js'
import { clockTime } from './timeOfDay.js'
import { groupTracks, isSpaceDescriptor, matchesQuery } from './trackers.js'
import { isSpaceUri } from './spaceUri.js'
import { isChallengeUri } from './folders.js'
import { AREA_WORDS, areaMembers, areaPrivateWords, folderPartOf, isAreaFolder } from './areas.js'
import { weekdayName } from './dates.js'
import { byPosition } from './trackerOrder.js'

/**
 * How Trackers is grouped until you choose (D-53: by area; it was by
 * check-in). The value stays `folder`, as the record and `?group=folder` do
 * (D-27).
 */
export const DEFAULT_GROUP = 'folder'

/**
 * The two groupings as the Group by select offers them, the default first:
 * `[{ value, label, phrase }]`, "Area" on desktop under its "Group by" lead,
 * "Grouped by area" on a phone, where the select has no lead.
 */
export const GROUP_CHOICES = Object.freeze([
  Object.freeze({ value: 'folder', label: 'Area', phrase: 'Grouped by area' }),
  Object.freeze({ value: 'checkin', label: 'Check-in', phrase: 'Grouped by check-in' }),
])

/**
 * The grouping an address asks for, from its `group` value: `checkin` is by
 * check-in, and anything else (none, `folder`, a word nobody knows) by area.
 * So `/trackers?group=folder`, which is what AREAS_PATH and every link made
 * before D-53 say, still opens the areas.
 */
export function groupFrom(value) {
  return value === 'checkin' ? 'checkin' : DEFAULT_GROUP
}

/** The query string a grouping travels in: '' for the default, so a plain address is the default's. */
export function groupQuery(group) {
  const g = groupFrom(group)
  return g === DEFAULT_GROUP ? '' : `group=${g}`
}

// The live ones in their owner's order (D-79), which the trackers in no area or
// no check-in are drawn in: the others follow their area's or their check-in's.
const live = (trackers) => byPosition((trackers || []).filter((t) => t?.uri && !t.value?.archivedAt))
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`
const NUMBER_WORD = { 1: 'Once', 2: 'Twice' }

// When a check-in with no clock time runs, in words ("Twice a week", "Any time").
function scheduleWords(checkin) {
  const s = checkin?.schedule || {}
  const n = Math.max(1, Number(s.count) || 1)
  const times = NUMBER_WORD[n] || `${n} times`
  if (s.kind === 'anytime' || !s.kind) return 'Any time'
  if (s.kind === 'count') return `${times} a ${s.period === 'week' ? 'week' : 'day'}`
  if (s.kind === 'random') return `${times} a day, at random`
  return `${times} a day`
}

// The time words for an occurrence: "8:30 PM" today, "Tomorrow 7:00 AM", "Monday 7:00 AM".
function whenWords(next, today) {
  if (!next?.at) return ''
  const t = clockTime(next.at)
  if (!next.date || next.date === today) return t
  if (next.date === addDays(today, 1)) return `Tomorrow ${t}`
  return `${weekdayName(next.date)} ${t}`
}

/**
 * The live trackers grouped by check-in:
 * `[{ key, kind: 'checkin' | 'none', checkinId, title, state, meta, doneAt,
 *    toGo, trackers }]`.
 *
 *   state   'active' (still asks today, or next asks), 'done' (every slot
 *           of today's, or this week's, done), 'paused', or 'none' for the
 *           trackers no check-in asks
 *   meta    the words beside the title: "8:30 PM · 6 to go", "Twice a week ·
 *           1 to go", "Paused", "Done 7:12 AM · 2" (a finished check-in, with
 *           how many trackers it holds); '' for "Not in a check-in"
 *   doneAt  'HH:MM' a finished check-in finished at, else ''
 *
 * Groups come active first (in hero order: the one due soonest first), then
 * finished, then paused, then "Not in a check-in"; a group with no live
 * trackers is left out. Where that leaves one group, the trackers no
 * check-in asks (there are no check-ins, or none of them asks a live
 * tracker), it is titled null: a heading over everything says nothing, as
 * by area with no areas and Home's list.
 *
 * @param {{ trackers: Array, checkins: object|Array, records: Array,
 *   entriesByTracker: object, now: Date, device?: (id) => object,
 *   later?: (id, date) => string[] }} input
 *   `checkins` is the store's Singleton, its value, or the array
 */
export function checkinGroups({ trackers, checkins, records = [], entriesByTracker = {}, now = new Date(), device = () => null, later = () => [] }) {
  const v = Array.isArray(checkins) ? { checkins } : checkins?.value && typeof checkins.value === 'object' ? checkins.value : checkins || {}
  const list = (Array.isArray(v.checkins) ? v.checkins : []).filter((c) => c?.id)
  const opts = { pausedUntil: v.pausedUntil, pauses: v.pauses }
  const pool = live(trackers)
  const byUri = new Map(pool.map((t) => [t.uri, t]))
  const today = dayKey(now)

  if (!list.length) return pool.length ? [{ key: 'none', kind: 'none', checkinId: null, title: null, state: 'none', meta: '', doneAt: '', toGo: 0, trackers: pool }] : []

  const rated = list.map((checkin, i) => {
    const dev = device(checkin.id) || null
    const paused = isPaused(checkin, now, opts.pausedUntil)
    const next = paused ? null : nextOccurrence(checkin, dev, records, now, opts)
    const prog = slotProgress(checkin, dev, records, today, now, opts)
    const todayRecs = (records || []).filter((r) => r?.value?.checkin === checkin.id && r.value?.date === today && r.value?.finishedAt)
    const lastFinish = todayRecs.map((r) => r.value.finishedAt).sort().pop()
    const busyToday = next && next.date === today && ['due', 'waiting', 'in-progress', 'open'].includes(next.state)
    let state = 'active'
    if (paused) state = 'paused'
    else if (prog.met && !busyToday) state = 'done'
    return { checkin, i, dev, next, prog, state, doneAt: state === 'done' && lastFinish ? clockTime(new Date(lastFinish)) : '' }
  })
  const RANK = { active: 0, done: 1, paused: 2 }
  rated.sort((a, b) => RANK[a.state] - RANK[b.state] || (a.state === 'active' ? (a.next?.rank ?? 9) - (b.next?.rank ?? 9) || (a.next?.at?.getTime?.() ?? Infinity) - (b.next?.at?.getTime?.() ?? Infinity) : 0) || a.i - b.i)

  const claimed = new Set()
  const groups = []
  for (const r of rated) {
    const mine = (r.checkin.trackers || []).filter((u) => byUri.has(u) && !claimed.has(u)).map((u) => byUri.get(u))
    if (!mine.length) continue
    mine.forEach((t) => claimed.add(t.uri))
    const title = `${r.checkin.name || 'Your'} check-in`
    let meta = ''
    let toGo = 0
    if (r.state === 'paused') meta = 'Paused'
    else if (r.state === 'done') meta = `Done${r.doneAt ? ` ${r.doneAt}` : ''} · ${mine.length}`
    else {
      const date = r.next?.date || today
      const p = progressFor(r.checkin, r.next?.record || null, pool, entriesByTracker, later(r.checkin.id, date), date)
      toGo = p.toGo
      const when = whenWords(r.next, today) || scheduleWords(r.checkin)
      meta = [when, toGo ? `${toGo} to go` : 'Nothing left to ask'].filter(Boolean).join(' · ')
    }
    groups.push({ key: r.checkin.id, kind: 'checkin', checkinId: r.checkin.id, title, state: r.state, meta, doneAt: r.doneAt, toGo, trackers: mine })
  }
  const rest = pool.filter((t) => !claimed.has(t.uri))
  if (rest.length) groups.push({ key: 'none', kind: 'none', checkinId: null, title: groups.length ? 'Not in a check-in' : null, state: 'none', meta: '', doneAt: '', toGo: 0, trackers: rest })
  return groups
}

/**
 * The live trackers grouped by area (D-13, D-27: a folder is an area in the
 * UI), group space descriptors left out: `[{ key, kind: 'folder' | 'none',
 * title, meta, trackers, empty? }]`. The trackers in no area come last as
 * "In no area"; with no areas at all the one group is titled null. An area
 * with no live tracker of its own is left out, unless `withEmpty` (the list,
 * where areas are made): then it keeps its place with no trackers and
 * `empty` says why in a line ("Nothing in it yet.", "Its trackers are
 * archived.", how many of its private trackers aren't here, or, for one
 * holding challenges, "No trackers in it yet."), its `meta` counting its
 * challenges ("1 challenge") or '' (the line says the rest, once). A
 * tracker in two areas shows in both.
 *
 * `parts` are the areas' private parts (the store's `folderParts`, D-27):
 * with them an area's trackers are its joined order
 * (utils/areas.js#areaMembers), so a tracker kept in the personal space
 * draws under its area rather than in "In no area", and an area holding only
 * those is drawn like any other. A private tracker this device doesn't hold
 * is set aside; an area holding nothing else says how many where "Nothing in
 * it yet." would go (areas.js#areaPrivateWords: `partsLoading`, they haven't
 * loaded yet; else they aren't available here). `privateRead`: the personal space's
 * trackers were read whole, so one it doesn't hold is gone (areaMembers'
 * option). Without parts the groups are exactly what a folder's always were.
 */
export function folderGroups(trackers, folders, { withEmpty = false, parts = null, privateRead = false, partsLoading = false } = {}) {
  if (!Array.isArray(parts) || !parts.length) return groupsByFolder(trackers, folders, { withEmpty })
  // Each area that has a part reads its joined order; the grouping is a folder's.
  const setAside = new Map()
  const joined = (folders || []).map((f) => {
    const part = isAreaFolder(f) ? folderPartOf(parts, f) : null
    if (!part) return f
    const m = areaMembers(f, part, { trackers, privateRead })
    if (m.unavailable.length) setAside.set(f.uri, m.unavailable)
    return { ...f, value: { ...f.value, members: m.order } }
  })
  return groupsByFolder(trackers, joined, { withEmpty, setAside, reason: partsLoading ? 'loading' : 'unavailable' })
}

// The grouping itself. `setAside`: the URIs each area holds that this device
// can't draw (its private trackers, not here), so an area holding nothing
// else is neither called empty nor said to be archived (`reason` says why).
function groupsByFolder(trackers, folders, { withEmpty = false, setAside = null, reason = 'unavailable' } = {}) {
  const pool = live(trackers)
  const groups = groupTracks(pool, folders).map((g) => ({
    key: g.key,
    kind: g.key === 'ungrouped' ? 'none' : 'folder',
    checkinId: null,
    title: g.key === 'ungrouped' ? (g.name ? AREA_WORDS.none : null) : g.name,
    state: g.key === 'ungrouped' ? 'none' : 'folder',
    meta: g.key === 'ungrouped' ? '' : plural(g.tracks.length, 'tracker', 'trackers'),
    doneAt: '',
    toGo: 0,
    trackers: g.tracks,
  }))
  if (!withEmpty) return groups
  const all = (folders || []).filter((f) => f?.uri && !isSpaceDescriptor(f))
  const shown = new Set(groups.map((g) => g.key))
  if (!all.some((f) => !shown.has(f.uri))) return groups
  // Rebuild in area order, with the empty ones in their places and "In no area" last.
  const byKey = new Map(groups.map((g) => [g.key, g]))
  const liveUris = new Set(pool.map((t) => t.uri))
  const allUris = new Set((trackers || []).map((t) => t?.uri).filter(Boolean))
  const out = []
  for (const f of all) {
    if (byKey.has(f.uri)) {
      out.push(byKey.get(f.uri))
      continue
    }
    // groupTracks draws every area with a live tracker in it, so this one has
    // none. It may still hold challenges (D-27), counted in its meta, so an
    // area holding only those is never called empty; the line says the rest.
    const members = f.value?.members || []
    const away = setAside?.get(f.uri) || []
    const archived = members.some((u) => allUris.has(u) && !liveUris.has(u))
    const challenges = new Set(members.filter((u) => typeof u === 'string' && !isSpaceUri(u) && isChallengeUri(u))).size
    let empty = 'Nothing in it yet.'
    if (archived) empty = 'Its trackers are archived.'
    // Its only trackers are private ones this device can't draw: not empty.
    else if (away.length) empty = areaPrivateWords(away.length, reason)
    else if (challenges) empty = 'No trackers in it yet.'
    const meta = challenges ? plural(challenges, 'challenge', 'challenges') : ''
    out.push({ key: f.uri, kind: 'folder', checkinId: null, title: f.value?.name || AREA_WORDS.one, state: 'folder', meta, doneAt: '', toGo: 0, trackers: [], empty })
  }
  const rest = groups.find((g) => g.kind === 'none')
  if (rest) out.push({ ...rest, title: AREA_WORDS.none })
  return out
}

/** The trackers a folder can hold, in the store's order: live ones in the public repo (a folder is a public record, so a tracker in a space never goes in one). */
export function folderPickList(trackers) {
  return live(trackers).filter((t) => !t.space && !isSpaceUri(t.uri))
}

/**
 * A folder's members after its sheet is saved: the chosen trackers in the
 * order chosen, then whatever it held that the sheet didn't list (a
 * challenge, an archived tracker, one this device doesn't know), in their
 * old order, so saving never drops them (data-map §2.6).
 *
 * @param {string[]} before   the folder's members now ([] for a new folder)
 * @param {string[]} chosen   the ticked trackers, in order
 * @param {string[]} listed   every tracker the sheet offered
 */
export function folderMembersToSave(before = [], chosen = [], listed = []) {
  const offered = new Set(listed)
  const seen = new Set()
  const out = []
  for (const u of chosen) {
    if (!u || seen.has(u)) continue
    seen.add(u)
    out.push(u)
  }
  for (const u of before || []) {
    if (!u || offered.has(u) || seen.has(u)) continue
    seen.add(u)
    out.push(u)
  }
  return out
}

/** `list` with `uri` moved one place up (-1) or down (+1); the same list at an end. */
export function moveMember(list = [], uri, dir) {
  const i = list.indexOf(uri)
  const j = i + dir
  if (i < 0 || j < 0 || j >= list.length) return list
  const next = [...list]
  ;[next[i], next[j]] = [next[j], next[i]]
  return next
}

/** The groups with only the trackers whose name or description holds every word of `query`; empty groups dropped. */
export function filterGroups(groups, query) {
  const q = String(query || '').trim()
  if (!q) return groups
  return groups.map((g) => ({ ...g, trackers: g.trackers.filter((t) => matchesQuery(t, q)) })).filter((g) => g.trackers.length)
}

/** How many trackers the groups hold, each once (a tracker in two folders shows in both). */
export function countTrackers(groups) {
  const seen = new Set()
  for (const g of groups || []) for (const t of g.trackers || []) seen.add(t?.uri || t)
  return seen.size
}

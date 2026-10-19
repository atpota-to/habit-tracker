// How the Trackers list and board group their trackers (pure; plan P4.1,
// P4.2; decision D-13; artboards D4, D5, DD3):
//
//   checkinGroups(input)   by check-in: each check-in a group with its time
//                          and state ("20:30 · 6 to go", "Done 07:12"), then
//                          "Not in a check-in"
//   folderGroups(...)      by folder (group space descriptors left out)
//   filterGroups(...)      the groups with only the trackers a search matches
//
// A tracker asked by several check-ins is drawn once, under the first one
// that still asks today (then the finished ones, then the paused ones).
// Pure: `now` is an argument and the device settings come in as functions
// (scripts/check-trackers.mjs).

import { nextOccurrence, slotProgress, progressFor, isPaused, hhmm, dayKey, addDays } from './checkin.js'
import { groupTracks, matchesQuery } from './trackers.js'
import { weekdayName } from './dates.js'

const live = (trackers) => (trackers || []).filter((t) => t?.uri && !t.value?.archivedAt)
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

// The time words for an occurrence: "20:30" today, "Tomorrow 07:00", "Monday 07:00".
function whenWords(next, today) {
  if (!next?.at) return ''
  const t = hhmm(next.at)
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
 *   meta    the words beside the title: "20:30 · 6 to go", "Twice a week ·
 *           1 to go", "Paused", "Done 07:12 · 2" (a finished check-in, with
 *           how many trackers it holds); '' for "Not in a check-in"
 *   doneAt  'HH:MM' a finished check-in finished at, else ''
 *
 * Groups come active first (in hero order: the one due soonest first), then
 * finished, then paused, then "Not in a check-in"; a group with no live
 * trackers is left out. With no check-ins at all the one group is titled
 * null (the list needs no heading).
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
    return { checkin, i, dev, next, prog, state, doneAt: state === 'done' && lastFinish ? hhmm(new Date(lastFinish)) : '' }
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
  if (rest.length) groups.push({ key: 'none', kind: 'none', checkinId: null, title: 'Not in a check-in', state: 'none', meta: '', doneAt: '', toGo: 0, trackers: rest })
  return groups
}

/**
 * The live trackers grouped by folder (D-13), group space descriptors and
 * empty folders left out: `[{ key, kind: 'folder' | 'none', title, meta,
 * trackers }]`. The trackers in no folder come last as "In no folder"; with
 * no folders at all the one group is titled null.
 */
export function folderGroups(trackers, folders) {
  const groups = groupTracks(live(trackers), folders)
  return groups.map((g) => ({
    key: g.key,
    kind: g.key === 'ungrouped' ? 'none' : 'folder',
    checkinId: null,
    title: g.key === 'ungrouped' ? (g.name ? 'In no folder' : null) : g.name,
    state: g.key === 'ungrouped' ? 'none' : 'folder',
    meta: g.key === 'ungrouped' ? '' : plural(g.tracks.length, 'tracker', 'trackers'),
    doneAt: '',
    toGo: 0,
    trackers: g.tracks,
  }))
}

/** The groups with only the trackers whose name or description holds every word of `query`; empty groups dropped. */
export function filterGroups(groups, query) {
  const q = String(query || '').trim()
  if (!q) return groups
  return groups.map((g) => ({ ...g, trackers: g.trackers.filter((t) => matchesQuery(t, q)) })).filter((g) => g.trackers.length)
}

/** How many trackers the groups hold. */
export function countTrackers(groups) {
  return (groups || []).reduce((n, g) => n + g.trackers.length, 0)
}

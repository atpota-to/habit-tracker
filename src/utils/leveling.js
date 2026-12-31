// Leveling / progression engine (pure). XP is DERIVED from the user's existing
// world-readable activity records — never a separate ledger — so it recomputes
// identically on any device, works offline, and can't drift or double-count.
//
// Everything here is a pure function of the offline-first store's state (trackers,
// entriesByTracker, folders, challenges, participations, follows, likes,
// dashboards, checkins, checkinRecords). The only persisted progression data (in
// the app.ethogram.progress record) is the equipped-badge flair + a claimedLevel
// bookkeeping value used to decide when to say a level was reached
// (utils/levelClaim.js).
//
// Two totals. Yours counts everything you log, what you keep in a private space
// included; the public one leaves the spaces out, since no server ever sees
// them, and is the level other people see (`publicXp`, `ownLeveling`).

import { longestStreak, habitPeriod, habitTarget } from './metrics.js'
import { dailyItemCounts } from './analytics.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { isSpaceDescriptor } from './trackers.js'
import { isSpaceUri } from './spaceUri.js'
import { streak as checkinStreak } from './checkin.js'
import { dayKey } from './dates.js'
import { UNLOCKABLE_SCHEMES } from '../constants/schemes.js'

// ---- XP weights -------------------------------------------------------------
// D-43 (docs/design/leveling.md; scripts/leveling/simulate.mjs runs a year of
// it). A day pays for showing up, not for how many trackers you keep: its first
// tracker earns the most and its fifth nothing. What can be made in one sitting
// counts only so many times (XP_CAPS). Imported history earns nothing.
//
// PARITY: these numbers, and the rules around them, are written again in the
// trackerapp_levels view (sql/035_level_scoring.sql) and MUST match it: the view
// is what other people see of your level, and this is what you see
// (check-leveling runs the two against each other). Only what the AppView can
// see scores here, so streaks and dashboards (not indexed by the consumer) feed
// BADGES only, never XP.
export const XP = {
  day: [20, 10, 6, 4], // a day's first, second, third and fourth tracker; no more after
  auto: 0.5, // what another app logged for you, against a log by hand
  week: 30, // a week (Monday to Sunday) with WEEK_DAYS days logged
  milestone: 30, // a project's step finished by hand
  tracker: 20, // each tracker created
  folder: 8, // each area (a folder record: organizing your trackers; never its private part)
  challengeCreated: 50,
  challengeJoined: 30,
  follow: 6, // each account followed
  like: 2, // each like given
  referral: 100, // each person you brought to the app (mirrors referralService.REFERRAL_XP)
}
// How many of each count. A project's steps: this many a day.
export const XP_CAPS = { milestone: 3, tracker: 5, folder: 5, challengeCreated: 5, challengeJoined: 10, follow: 20, like: 100 }
export const WEEK_DAYS = 4
// A log written more than this many days after its day earns nothing. (Nor one
// for a day still to come; a day ahead of UTC is only somebody's time zone.)
export const LATE_DAYS = 7
// What a day's trackers come to: `hand` of them logged by hand, `all` in all.
const upTo = (n) => XP.day.slice(0, n).reduce((a, b) => a + b, 0)
export const dayXp = (hand, all = hand) => upTo(hand) + (upTo(all) - upTo(hand)) * XP.auto
// NOTE on referrals: unlike everything else here, a referral is scored from
// records OTHER people wrote (their app.ethogram.referral pointing at you),
// which you don't hold locally. So the referral count is AppView-authoritative —
// the local derivation only sees it once useLeveling injects the AppView count
// (state.referrals); offline/pre-deploy it reads 0 and the AppView number wins
// on reconnect. The SQL parity mirror lives in sql/035_level_scoring.sql.

// ---- level curve ------------------------------------------------------------
// What a level costs: 100, 200, 300, 400 and 500 XP for the first five, then 25
// more each time (525, 550, …), so a level always asks a little more than the
// last and never stops coming. Only here and in the iOS app: the server keeps
// XP, never a level.
const LEVEL_STEP = 100
const LEVEL_FAST = 5 // the levels that go up by LEVEL_STEP
const LEVEL_RISE = 25
const FAST_COST = LEVEL_STEP * LEVEL_FAST
const FAST_XP = (LEVEL_STEP * LEVEL_FAST * (LEVEL_FAST + 1)) / 2 // where level 6 starts: 1,500

// Cumulative XP required to REACH a level. Level 1 sits at 0 XP.
export function cumulativeXpForLevel(level) {
  const L = Math.max(1, Math.floor(level))
  if (L <= LEVEL_FAST + 1) return (LEVEL_STEP * L * (L - 1)) / 2
  const more = L - LEVEL_FAST - 1
  return FAST_XP + FAST_COST * more + (LEVEL_RISE * more * (more + 1)) / 2
}

export function levelForXp(xp) {
  const x = Math.max(0, Number(xp) || 0)
  // The closed-form inverse of each half, then its boundary settled exactly.
  let level
  if (x < FAST_XP) level = Math.floor((1 + Math.sqrt(1 + (8 * x) / LEVEL_STEP)) / 2)
  else {
    const b = FAST_COST + LEVEL_RISE / 2
    level = LEVEL_FAST + 1 + Math.floor((Math.sqrt(b * b + 2 * LEVEL_RISE * (x - FAST_XP)) - b) / LEVEL_RISE)
  }
  if (level < 1) level = 1
  while (cumulativeXpForLevel(level + 1) <= x) level++
  while (level > 1 && cumulativeXpForLevel(level) > x) level--
  return level
}

// { level, xp, floor, ceil, into, span, toNext, pct } for a total XP value.
export function levelProgress(xp) {
  const x = Math.max(0, Number(xp) || 0)
  const level = levelForXp(x)
  const floor = cumulativeXpForLevel(level)
  const ceil = cumulativeXpForLevel(level + 1)
  const span = ceil - floor
  const into = x - floor
  return { level, xp: x, floor, ceil, into, span, toNext: ceil - x, pct: span ? into / span : 0 }
}

// ---- titles (rank name by level) -------------------------------------------
export const TITLES = [
  { minLevel: 1, name: 'Sprout' },
  { minLevel: 3, name: 'Habitual' },
  { minLevel: 6, name: 'Committed' },
  { minLevel: 10, name: 'Dedicated' },
  { minLevel: 15, name: 'Relentless' },
  { minLevel: 20, name: 'Unstoppable' },
  { minLevel: 30, name: 'Legendary' },
]
export function titleForLevel(level) {
  let title = TITLES[0]
  for (const t of TITLES) if (level >= t.minLevel) title = t
  return title.name
}

// ---- unlocks (rewards tied to reaching a level) ----------------------------
// Schemes that were once a level reward in the (from, to] level window. No
// caller: a scheme changes nothing visible (constants/schemes.js), so no
// screen offers one as a reward.
export function schemesUnlockedBetween(from, to) {
  return UNLOCKABLE_SCHEMES.filter((s) => s.unlockLevel > from && s.unlockLevel <= to)
}
// A title is "newly unlocked" if its rank name changed across the window.
export function titleUnlockedBetween(from, to) {
  const next = titleForLevel(to)
  return next !== titleForLevel(from) ? next : null
}
// The next level a scheme was once a reward at. No caller either, for the
// same reason as schemesUnlockedBetween.
export function nextSchemeUnlock(level) {
  return UNLOCKABLE_SCHEMES.filter((s) => s.unlockLevel > level).sort((a, b) => a.unlockLevel - b.unlockLevel)[0] || null
}

// ---- badges (achievement flair) --------------------------------------------
// Each badge's `test` runs against the derived stats object (see deriveStats).
// Earned badges can be equipped as flair beside the profile name.
export const BADGES = [
  { id: 'firstSteps', icon: '🌱', name: 'First Steps', desc: 'Log your first entry', test: (s) => s.entries >= 1 },
  { id: 'onFire', icon: '🔥', name: 'On Fire', desc: 'Reach a 7-day streak', test: (s) => s.bestStreak >= 7 },
  { id: 'unstoppable', icon: '⚡', name: 'Unstoppable', desc: 'Reach a 30-day streak', test: (s) => s.bestStreak >= 30 },
  { id: 'centurion', icon: '💯', name: 'Centurion', desc: 'Log 100 entries', test: (s) => s.entries >= 100 },
  { id: 'collector', icon: '🗂️', name: 'Collector', desc: 'Keep 5 trackers', test: (s) => s.trackers >= 5 },
  { id: 'finisher', icon: '🏁', name: 'Finisher', desc: 'Complete a project milestone', test: (s) => s.milestones >= 1 },
  { id: 'dedicated', icon: '📅', name: 'Dedicated', desc: 'Be active on 30 days', test: (s) => s.activeDays >= 30 },
  { id: 'competitor', icon: '🏆', name: 'Competitor', desc: 'Join a challenge', test: (s) => s.challengesJoined >= 1 },
  { id: 'connected', icon: '🤝', name: 'Connected', desc: 'Follow 5 people', test: (s) => s.follows >= 5 },
  { id: 'analyst', icon: '📊', name: 'Analyst', desc: 'Build a dashboard', test: (s) => s.dashboards >= 1 },
  { id: 'recruiter', icon: '🎟️', name: 'Recruiter', desc: 'Refer your first friend', test: (s) => s.referrals >= 1 },
  { id: 'evangelist', icon: '📣', name: 'Evangelist', desc: 'Refer 3 people', test: (s) => s.referrals >= 3 },
  { id: 'ambassador', icon: '🌟', name: 'Ambassador', desc: 'Refer 10 people', test: (s) => s.referrals >= 10 },
]
export const BADGES_BY_ID = Object.fromEntries(BADGES.map((b) => [b.id, b]))

// ---- derivation -------------------------------------------------------------
// Roll the store's raw records up into the counts used by XP + badges. `state`
// is the trackerStore shape ({ trackers, entriesByTracker, folders, challenges,
// participations, follows, likes, dashboards, checkins, checkinRecords }), plus
// an optional `now` (a Date: the moment streaks are read at; the real clock
// without one).
export function deriveStats(state = {}) {
  const now = state.now instanceof Date && !Number.isNaN(state.now.getTime()) ? state.now : new Date()
  const trackers = state.trackers || []
  const entriesByTracker = state.entriesByTracker || {}
  const byUri = Object.fromEntries(trackers.map((t) => [t.uri, t]))
  const days = new Set()
  const scored = new Map() // a day's number -> { hand, all }, how many trackers were logged on it in time
  let entries = 0
  let autoEntries = 0
  for (const [uri, list] of Object.entries(entriesByTracker)) {
    const t = byUri[uri]
    const sub = t ? substrateOf(t) : 'number'
    // Time, list, dataset & game append many rows a day (TID rkeys): counted
    // once a day here, as a number's one entry a day is (for the badges).
    const manyPerDay = sub === 'time' || sub === 'list' || sub === 'dataset' || sub === 'game'
    const seenManual = manyPerDay ? new Set() : null
    const seenAuto = manyPerDay ? new Set() : null
    const mine = new Map() // a day's number -> whether any of this tracker's was by hand
    for (const e of list || []) {
      const v = e.value || {}
      if (v.backfill) continue // imported history doesn't earn XP
      if (v.date) days.add(v.date)
      const day = scoredDay(v)
      if (day !== null) mine.set(day, mine.get(day) || !v.auto)
      if (manyPerDay) {
        const key = v.date || e.rkey
        if (v.auto) {
          if (!seenAuto.has(key)) { seenAuto.add(key); autoEntries++ }
        } else if (!seenManual.has(key)) {
          seenManual.add(key)
          entries++
        }
      } else if (v.auto) {
        autoEntries++
      } else {
        entries++
      }
    }
    // However many rows a day has, its tracker counts once in it.
    for (const [day, byHand] of mine) {
      const n = scored.get(day) || { hand: 0, all: 0 }
      n.all++
      if (byHand) n.hand++
      scored.set(day, n)
    }
  }
  let milestones = 0
  const stepDays = new Map() // the day each step was ticked -> how many
  for (const t of trackers) {
    // Only steps ticked by hand earn XP: a linked one stores no `done` and
    // grants nothing.
    if (substrateOf(t) !== 'project') continue
    for (const m of Array.isArray(t.value?.milestones) ? t.value.milestones : []) {
      if (m?.done !== true || m.trackerUri) continue
      milestones++
      const day = String(m.doneAt || '').slice(0, 10)
      stepDays.set(day, (stepDays.get(day) || 0) + 1)
    }
  }
  const folders = state.folders || []
  return {
    entries,
    autoEntries,
    activeDays: days.size,
    bestStreak: Math.max(trackerStreak(trackers, entriesByTracker, now), checkinsStreak(state, now)),
    milestones,
    trackers: trackers.length,
    // Every folder record scores (XP.folder), as it always has: the areas
    // and, kept in a group space, the descriptor that names each group you
    // made (spaceService#writeSpaceDescriptor; never an area, D-27).
    // `groupNames` counts those, so the breakdown can say which is which.
    folders: folders.length,
    groupNames: folders.filter(isSpaceDescriptor).length,
    challengesCreated: (state.challenges || []).length,
    challengesJoined: (state.participations || []).length,
    dashboards: (state.dashboards || []).length,
    follows: (state.follows || []).length,
    likes: (state.likes || []).length,
    // AppView-authoritative (injected by useLeveling); 0 in the local fallback.
    referrals: Math.max(0, Number(state.referrals) || 0),
    ...scoredDays(scored),
    scoredSteps: [...stepDays.values()].reduce((n, c) => n + Math.min(c, XP_CAPS.milestone), 0),
  }
}

const DAY_MS = 864e5
/**
 * The day an entry earns for, as days since 1970, or null: one with no day, or
 * written too long after it (LATE_DAYS), earns nothing. By the entry's own
 * `createdAt` in UTC, as the SQL view has it.
 */
function scoredDay(v) {
  const day = /^\d{4}-\d{2}-\d{2}$/.test(v.date) ? Date.parse(v.date) / DAY_MS : NaN
  if (!Number.isFinite(day)) return null
  const written = Math.floor(Date.parse(v.createdAt) / DAY_MS)
  return Number.isNaN(written) || (written - day <= LATE_DAYS && day - written <= 1) ? day : null
}

// What the days logged come to: the days with something by hand and their XP,
// the days another app added to and what it added, and the full weeks.
function scoredDays(scored) {
  const out = { handDays: 0, handXp: 0, autoDays: 0, autoXp: 0, fullWeeks: 0 }
  const weeks = new Map()
  for (const [day, { hand, all }] of scored) {
    const byHand = dayXp(hand)
    if (hand) out.handDays++
    out.handXp += byHand
    if (all > hand) out.autoDays++
    out.autoXp += dayXp(hand, all) - byHand
    const monday = day - ((((day + 3) % 7) + 7) % 7) // 1 January 1970 was a Thursday
    weeks.set(monday, (weeks.get(monday) || 0) + 1)
  }
  out.fullWeeks = [...weeks.values()].filter((n) => n >= WEEK_DAYS).length
  return out
}

// The longest streak ever kept (streaks feed BADGES only, never XP, so this has
// no SQL-parity constraint), so a badge earned by one outlives its end.
//
// On a tracker: any with a streak goal, read as goals.js#deriveStreak reads it
// (a number's own values, any other's rows or sessions a day).
function trackerStreak(trackers, entriesByTracker, now) {
  let best = 0
  for (const t of trackers) {
    if (goalOf(t)?.type !== 'streak') continue
    const list = entriesByTracker[t.uri] || []
    const series = substrateOf(t) === 'number' ? list : dailyItemCounts(list)
    best = Math.max(best, longestStreak(series, habitPeriod(t), habitTarget(t), now))
  }
  return best
}

// On a check-in, by its own rules (rest days, pauses: checkin.js#streak). One
// since removed left its occurrences behind, and they are read as a daily
// check-in's, its schedule being gone. The last answer is kept, since every log
// asks again and only a check-in changes it.
let checkinsRead = null
function checkinsStreak(state, now) {
  const records = state.checkinRecords || []
  if (!records.length) return 0
  const config = state.checkins?.value || {}
  const day = dayKey(now instanceof Date && !Number.isNaN(now.getTime()) ? now : new Date())
  if (checkinsRead?.records === records && checkinsRead.config === state.checkins && checkinsRead.day === day) return checkinsRead.best
  const list = (Array.isArray(config.checkins) ? config.checkins : []).filter((c) => c && typeof c.id === 'string')
  const kept = new Set(list.map((c) => c.id))
  const gone = new Set(records.map((r) => r?.value?.checkin).filter((id) => typeof id === 'string' && !kept.has(id)))
  let best = 0
  for (const c of [...list, ...[...gone].map((id) => ({ id, schedule: { kind: 'times' } }))]) {
    try {
      best = Math.max(best, checkinStreak(c, records, day, { pausedUntil: config.pausedUntil, pauses: config.pauses }).longest)
    } catch {
      continue
    }
  }
  checkinsRead = { records, config: state.checkins, day, best }
  return best
}

// The state without what is kept in a space, which no server sees; the same
// object when there is nothing in one.
const inSpace = (r) => isSpaceUri(r?.uri)
function publicState(state) {
  const lists = ['trackers', 'folders', 'challenges', 'participations'].filter((k) => (state[k] || []).some(inSpace))
  const uris = Object.keys(state.entriesByTracker || {})
  if (!lists.length && !uris.some(isSpaceUri)) return state
  const out = { ...state, entriesByTracker: Object.fromEntries(uris.filter((u) => !isSpaceUri(u)).map((u) => [u, state.entriesByTracker[u]])) }
  for (const k of lists) out[k] = state[k].filter((r) => !inSpace(r))
  return out
}

// XP total + a per-source breakdown (for the "how you earned it" list). Scores
// only the AppView-visible quantities (see the PARITY note on XP above). A
// source is `{ key, label, count, xp }`; `each` is what one is worth where they
// are all worth the same, and `of` how many there are where only `count` of
// them earn.
export function computeXp(stats) {
  const s = stats
  const n = (v) => Math.max(0, Number(v) || 0)
  const some = (key, label, all, weight = key) => {
    const count = Math.min(n(all), XP_CAPS[weight] ?? Infinity)
    return { key, label, count, xp: count * XP[weight], each: XP[weight], ...(n(all) > count ? { of: n(all) } : {}) }
  }
  // The folder records cut in two (the same XP each): the areas, which
  // Trackers groups by, and the descriptors naming groups you made, so the
  // line that says "areas" counts only areas. They share one cap, areas first.
  const groupNames = Math.min(n(s.folders), n(s.groupNames))
  const areas = some('folder', 'Areas', n(s.folders) - groupNames)
  const named = Math.min(groupNames, XP_CAPS.folder - areas.count)
  const steps = Math.min(n(s.milestones), n(s.scoredSteps))
  const sources = [
    { key: 'day', label: 'Days logged', count: n(s.handDays), xp: n(s.handXp) },
    { key: 'auto', label: 'Auto-tracked', count: n(s.autoDays), xp: n(s.autoXp) },
    { key: 'week', label: 'Full weeks', count: n(s.fullWeeks), xp: n(s.fullWeeks) * XP.week, each: XP.week },
    { key: 'milestone', label: 'Milestones', count: steps, xp: steps * XP.milestone, each: XP.milestone, ...(n(s.milestones) > steps ? { of: n(s.milestones) } : {}) },
    some('tracker', 'Trackers', s.trackers),
    areas,
    { key: 'groupFolder', label: 'Groups you named', count: named, xp: named * XP.folder, each: XP.folder, ...(groupNames > named ? { of: groupNames } : {}) },
    some('challengeCreated', 'Challenges started', s.challengesCreated),
    some('challengeJoined', 'Challenges joined', s.challengesJoined),
    some('follow', 'Following', s.follows),
    some('like', 'Likes given', s.likes),
    some('referral', 'Referrals', s.referrals),
  ].filter((r) => r.count > 0)
  const total = sources.reduce((sum, r) => sum + r.xp, 0)
  return { total, sources }
}

// Build a leveling summary straight from an XP number — used where only the XP
// total is known (other users on feeds and leaderboards: no local records to
// derive badges/stats from).
export function levelingFromXp(xp) {
  const progress = levelProgress(xp)
  return { xp: progress.xp, level: progress.level, progress, title: titleForLevel(progress.level) }
}

// The single entry point the UI uses. Returns everything about the user's
// progression derived from the store state. `publicXp` is the part of `xp` that
// public records earned.
export function deriveLeveling(state = {}) {
  const stats = deriveStats(state)
  const { total: xp, sources } = computeXp(stats)
  const seen = publicState(state)
  const progress = levelProgress(xp)
  const earnedIds = BADGES.filter((b) => b.test(stats)).map((b) => b.id)
  return {
    stats,
    xp,
    publicXp: seen === state ? xp : computeXp(deriveStats({ ...seen, checkinRecords: [] })).total,
    sources,
    level: progress.level,
    progress,
    title: titleForLevel(progress.level),
    earnedIds,
    earnedBadges: earnedIds.map((id) => BADGES_BY_ID[id]),
  }
}

// Your own total, from this device's count (`deriveLeveling`) and the AppView's
// figure for you (`remoteXp`, null for none). The AppView is always a moment
// behind a log just made, and never sees a private space, so its figure counts
// only where it is the higher of the two public ones: it also has what this
// device hasn't loaded. What a private space earned goes on top.
//
// → { xp, level, progress, title } yours; `publicXp`, `publicLevel` what other
// people see (or will, once the index has caught up); `privateXp` the
// difference; `source` 'appview' when the AppView's figure is the one counted.
export function ownLeveling(local, remoteXp = null) {
  const remote = remoteXp == null ? 0 : Math.max(0, Number(remoteXp) || 0)
  const privateXp = Math.max(0, local.xp - local.publicXp)
  const publicXp = Math.max(remote, local.publicXp)
  return {
    ...levelingFromXp(publicXp + privateXp),
    publicXp,
    publicLevel: levelForXp(publicXp),
    privateXp,
    source: remote > local.publicXp ? 'appview' : 'local',
  }
}

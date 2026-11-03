// Leveling / progression engine (pure). XP is DERIVED from the user's existing
// world-readable activity records — never a separate ledger — so it recomputes
// identically on any device, works offline, and can't drift or double-count.
//
// Everything here is a pure function of the offline-first store's state (trackers,
// entriesByTracker, folders, challenges, participations, follows, likes,
// dashboards). The only persisted progression data (in the to.atpota.tracker.
// progress record) is the equipped-badge flair + a claimedLevel bookkeeping value
// used to decide when to fire a level-up celebration.

import { habitStreak, habitPeriod, habitTarget } from './metrics.js'
import { dailyItemCounts } from './analytics.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { isSpaceDescriptor } from './trackers.js'
import { UNLOCKABLE_SCHEMES } from '../constants/schemes.js'

// ---- XP weights -------------------------------------------------------------
// Tuned so leveling feels rewarding early and slows gracefully. Manual logs are
// the core loop; automated (connected) datapoints count for less; backfilled
// history doesn't count at all (it'd let you "import" a high level).
//
// PARITY: these weights are mirrored server-side in the trackerapp_levels view
// (sql/017_leveling.sql, last re-created in sql/023_game_substrate.sql). The
// AppView is the source of truth for the number; this table is the
// offline/pre-deploy fallback and MUST match the SQL. Only
// quantities the AppView can see are scored here — so habit streaks and
// dashboards (not indexed by the consumer) feed BADGES only, never XP, keeping
// the two sides identical.
export const XP = {
  entry: 12, // each manual logged datapoint
  autoEntry: 3, // a connected/auto-tracked datapoint (lower — it's automated)
  activeDay: 4, // per distinct day with any activity (rewards showing up)
  milestone: 30, // a completed project milestone
  tracker: 20, // each tracker created
  folder: 8, // each area (a folder record: organizing your trackers; never its private part)
  challengeCreated: 50,
  challengeJoined: 30,
  follow: 6, // each account followed
  like: 2, // each like given
  referral: 100, // each person you brought to the app (mirrors referralService.REFERRAL_XP)
}
// NOTE on referrals: unlike everything else here, a referral is scored from
// records OTHER people wrote (their to.atpota.tracker.referral pointing at you),
// which you don't hold locally. So the referral count is AppView-authoritative —
// the local derivation only sees it once useLeveling injects the AppView count
// (state.referrals); offline/pre-deploy it reads 0 and the AppView number wins
// on reconnect. The SQL parity mirror lives in sql/018_referrals.sql.

// ---- level curve ------------------------------------------------------------
// Cumulative XP required to REACH a level: 50·L·(L-1). Level 1 sits at 0 XP and
// each level costs 100 XP more than the last (100, 200, 300, …) — a gentle
// quadratic. levelForXp inverts it; levelProgress gives the bar math.
export function cumulativeXpForLevel(level) {
  const L = Math.max(1, Math.floor(level))
  return 50 * L * (L - 1)
}

export function levelForXp(xp) {
  const x = Math.max(0, Number(xp) || 0)
  // Closed-form inverse of 50·L·(L-1) ≤ x, then guard the boundary numerically.
  let level = Math.floor((1 + Math.sqrt(1 + x / 12.5)) / 2)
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
// participations, follows, likes, dashboards }), plus an optional `now` (a
// Date: the moment streaks are read at; the real clock without one).
export function deriveStats(state = {}) {
  const now = state.now instanceof Date && !Number.isNaN(state.now.getTime()) ? state.now : new Date()
  const trackers = state.trackers || []
  const entriesByTracker = state.entriesByTracker || {}
  const byUri = Object.fromEntries(trackers.map((t) => [t.uri, t]))
  const days = new Set()
  let entries = 0
  let autoEntries = 0
  for (const [uri, list] of Object.entries(entriesByTracker)) {
    const t = byUri[uri]
    const sub = t ? substrateOf(t) : 'number'
    // R14 / sql/019, 022 and 023 parity: time, list, dataset & game append
    // many rows per day (TID rkeys), so they'd let you farm the per-entry XP:
    // a time session must NEVER score per session, and playing many matches a
    // day mustn't mint XP.
    // Score them per ACTIVE-DAY — de-dupe (tracker,date) — matching the
    // trackerapp_levels view de-dupe (SQL⇄JS XP parity). Number already caps at
    // one entry/day (deterministic day rkey).
    const manyPerDay = sub === 'time' || sub === 'list' || sub === 'dataset' || sub === 'game'
    const seenManual = manyPerDay ? new Set() : null
    const seenAuto = manyPerDay ? new Set() : null
    for (const e of list || []) {
      const v = e.value || {}
      if (v.backfill) continue // imported history doesn't earn XP
      if (v.date) days.add(v.date)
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
  }
  let milestones = 0
  let streakSum = 0
  for (const t of trackers) {
    // Streaks live on Number or Time trackers carrying a streak goal. (Streaks
    // feed BADGES only, never XP — so this has no SQL-parity constraint.) Time
    // counts SESSIONS PER DAY (dailyItemCounts), matching goals.js deriveStreak.
    if (goalOf(t)?.type === 'streak') {
      const sub = substrateOf(t)
      if (sub === 'number') {
        streakSum += habitStreak(entriesByTracker[t.uri] || [], habitPeriod(t), habitTarget(t), now)
      } else if (sub === 'time') {
        streakSum += habitStreak(dailyItemCounts(entriesByTracker[t.uri] || []), habitPeriod(t), habitTarget(t), now)
      }
    }
    // Only MANUAL milestones earn XP — linked (derived) completions carry no
    // stored `done` and grant nothing (parity with sql/019's trackerUri IS NULL).
    if (substrateOf(t) === 'project') {
      milestones += (t.value?.milestones || []).filter((m) => m.done && !m.trackerUri).length
    }
  }
  const folders = state.folders || []
  return {
    entries,
    autoEntries,
    activeDays: days.size,
    streakSum,
    bestStreak: bestStreakOf(trackers, entriesByTracker, now),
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
  }
}

function bestStreakOf(trackers, entriesByTracker, now) {
  let best = 0
  for (const t of trackers) {
    if (goalOf(t)?.type !== 'streak') continue
    const sub = substrateOf(t)
    const series =
      sub === 'number'
        ? entriesByTracker[t.uri] || []
        : sub === 'time'
          ? dailyItemCounts(entriesByTracker[t.uri] || [])
          : null
    if (!series) continue
    best = Math.max(best, habitStreak(series, habitPeriod(t), habitTarget(t), now))
  }
  return best
}

// XP total + a per-source breakdown (for the "how you earned it" list). Scores
// only the AppView-visible quantities (see the PARITY note on XP above).
export function computeXp(stats) {
  const s = stats
  // The folder records cut in two (the same XP each): the areas, which
  // Trackers groups by, and the descriptors naming groups you made, so the
  // line that says "areas" counts only areas.
  const groupNames = Math.max(0, Math.min(Number(s.folders) || 0, Number(s.groupNames) || 0))
  const areas = Math.max(0, (Number(s.folders) || 0) - groupNames)
  const sources = [
    { key: 'entry', label: 'Logs', count: s.entries, xp: s.entries * XP.entry },
    { key: 'autoEntry', label: 'Auto-tracked', count: s.autoEntries, xp: s.autoEntries * XP.autoEntry },
    { key: 'activeDay', label: 'Active days', count: s.activeDays, xp: s.activeDays * XP.activeDay },
    { key: 'milestone', label: 'Milestones', count: s.milestones, xp: s.milestones * XP.milestone },
    { key: 'tracker', label: 'Trackers', count: s.trackers, xp: s.trackers * XP.tracker },
    { key: 'folder', label: 'Areas', count: areas, xp: areas * XP.folder },
    // `each`: the weight, for a source whose key isn't in XP.
    { key: 'groupFolder', label: 'Groups you named', count: groupNames, xp: groupNames * XP.folder, each: XP.folder },
    { key: 'challengeCreated', label: 'Challenges started', count: s.challengesCreated, xp: s.challengesCreated * XP.challengeCreated },
    { key: 'challengeJoined', label: 'Challenges joined', count: s.challengesJoined, xp: s.challengesJoined * XP.challengeJoined },
    { key: 'follow', label: 'Following', count: s.follows, xp: s.follows * XP.follow },
    { key: 'like', label: 'Likes given', count: s.likes, xp: s.likes * XP.like },
    { key: 'referral', label: 'Referrals', count: s.referrals, xp: s.referrals * XP.referral },
  ].filter((r) => r.count > 0)
  const total = sources.reduce((sum, r) => sum + r.xp, 0)
  return { total, sources }
}

// Build a leveling summary straight from an XP number — used for the AppView's
// authoritative XP (own level) and for other users on feeds/leaderboards, where
// only the XP total is known (no local records to derive badges/stats from).
export function levelingFromXp(xp) {
  const progress = levelProgress(xp)
  return { xp: progress.xp, level: progress.level, progress, title: titleForLevel(progress.level) }
}

// The single entry point the UI uses. Returns everything about the user's
// progression derived from the store state.
export function deriveLeveling(state = {}) {
  const stats = deriveStats(state)
  const { total: xp, sources } = computeXp(stats)
  const progress = levelProgress(xp)
  const earnedIds = BADGES.filter((b) => b.test(stats)).map((b) => b.id)
  return {
    stats,
    xp,
    sources,
    level: progress.level,
    progress,
    title: titleForLevel(progress.level),
    earnedIds,
    earnedBadges: earnedIds.map((id) => BADGES_BY_ID[id]),
  }
}

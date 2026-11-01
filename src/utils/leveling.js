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
import { UNLOCKABLE_SCHEMES } from '../constants/schemes.js'
import { isSpaceUri } from './spaceUri.js'
import { dayKey } from './dates.js'

// ---- XP weights -------------------------------------------------------------
// Tuned so leveling feels rewarding early and slows gracefully. Manual logs are
// the core loop; automated (connected) datapoints count for less; backfilled
// history doesn't count at all (it'd let you "import" a high level).
//
// PARITY: these weights are mirrored server-side in the trackerapp_levels view
// (sql/017_leveling.sql, last re-cut in sql/025_review_fixes.sql). The
// AppView is the source of truth for the number; this table is the
// offline/pre-deploy fallback and MUST match the SQL, its counting rules
// included (deriveStats: entries one per tracker, day and auto; follows and
// likes one per subject; `auto`, `backfill` and a step's `done` only when
// exactly true; a date or a subject read as the consumer stores it, so one
// that isn't a real day or isn't text is none; every public join). Only
// quantities the AppView can see are scored here — so habit streaks and
// dashboards (not indexed by the consumer) feed BADGES only, never XP, keeping
// the two sides identical.
export const XP = {
  entry: 12, // each manual logged datapoint
  autoEntry: 3, // a connected/auto-tracked datapoint (lower — it's automated)
  activeDay: 4, // per distinct day with any activity (rewards showing up)
  milestone: 30, // a completed project milestone
  tracker: 20, // each tracker created
  folder: 8, // each folder (organizing your trackers)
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
// on reconnect. The SQL parity mirror lives in sql/018_referrals.sql, re-cut in
// sql/025: trackerapp_referrals leaves out a referral naming its own writer,
// so a self-referral scores nothing in the count injected here either, and
// the local derivation never scores the account's own referral record.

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
// Records in a space earn nothing, XP or badges: the AppView can never see
// them (no firehose for permissioned data), so scoring them here would break
// the SQL-JS parity contract and let private activity raise a public level or
// a badge you can equip on your profile (docs/SPACES.md).
const inSpace = (r) => !!r?.space || isSpaceUri(r?.uri)
const publicOnly = (list) => (list || []).filter((r) => !inSpace(r))

// A real calendar day as YYYY-MM-DD, read as the consumer's mapper.js#toDate
// reads one (any year from 1 to 9999).
const DAY_RE = /^(\d{4})-(\d{2})-(\d{2})$/
function realDay(v) {
  const m = typeof v === 'string' ? DAY_RE.exec(v) : null
  if (!m) return false
  const [y, mo, d] = [+m[1], +m[2], +m[3]]
  if (y < 1 || mo < 1 || mo > 12 || d < 1) return false
  const dt = new Date(Date.UTC(2000, mo - 1, d))
  dt.setUTCFullYear(y)
  return dt.getUTCMonth() === mo - 1 && dt.getUTCDate() === d
}

// One tracker's entries rolled up for XP, counted as the trackerapp_levels
// view counts them (sql/025): one per (date, auto) whatever the substrate,
// so the many rows a day time, list, dataset and game append (and any a
// client writes for a number tracker) score the day once, never per session
// or per match. Imported history (`backfill`) scores nothing. `auto` and
// `backfill` count only when exactly true, as the consumer indexes them, and
// entries with no date are one row, as SQL's DISTINCT reads a null date. A
// date that isn't a real YYYY-MM-DD ('2026-10-1', '2026-02-30') is no date:
// the consumer stores NULL for it (jetstream-consumer/src/mapper.js#toDate).
// `days` is the dates it logged, for the active days.
function tallyEntries(list) {
  const seen = new Set()
  const days = new Set()
  let entries = 0
  let autoEntries = 0
  for (const e of list || []) {
    const v = e?.value || {}
    if (v.backfill === true) continue
    const date = realDay(v.date) ? v.date : ''
    if (date) days.add(date)
    const auto = v.auto === true
    const key = `${auto ? 'a' : 'm'}:${date}`
    if (seen.has(key)) continue
    seen.add(key)
    if (auto) autoEntries++
    else entries++
  }
  return { entries, autoEntries, days }
}

// The current streak of a Number or Time tracker carrying a streak goal, else
// 0. Streaks feed BADGES only, never XP, so this has no SQL-parity
// constraint. Time counts SESSIONS PER DAY (dailyItemCounts), matching
// goals.js deriveStreak.
function streakOf(t, list, now) {
  if (goalOf(t)?.type !== 'streak') return 0
  const sub = substrateOf(t)
  const series = sub === 'number' ? list || [] : sub === 'time' ? dailyItemCounts(list || []) : null
  return series ? habitStreak(series, habitPeriod(t), habitTarget(t), now) : 0
}

// A project's manual steps done. Only MANUAL milestones earn XP: linked
// (derived) completions carry no stored `done` and grant nothing. As
// sql/025 reads them: a step object whose `done` is exactly true and whose
// `trackerUri` is absent or null.
function stepsDone(t) {
  if (substrateOf(t) !== 'project') return 0
  const steps = t.value?.milestones
  if (!Array.isArray(steps)) return 0
  return steps.filter((m) => m && typeof m === 'object' && !Array.isArray(m) && m.done === true && m.trackerUri == null).length
}

// One per subject however many records name it (the view's COUNT(DISTINCT)),
// and a record naming none counts nothing: follows by the DID followed,
// likes by the record liked. The subject is a text column, so a number or
// true/false counts as its text, and an object or array (a strongRef
// another client wrote) is no subject: the consumer stores NULL for it.
function distinctSubjects(list) {
  const seen = new Set()
  for (const r of list || []) {
    const subject = r?.value?.subject
    if (subject == null || typeof subject === 'object') continue
    seen.add(String(subject))
  }
  return seen.size
}

const validNow = (now) => (now instanceof Date && !Number.isNaN(now.getTime()) ? now : new Date())

// The parts below, worked out fresh (deriveStats) or reused while their input
// is the same object (cachedDeriveLeveling).
const FRESH = {
  tally: tallyEntries,
  streak: streakOf,
  subjects: distinctSubjects,
}

function statsOf(state, parts) {
  const now = validNow(state.now)
  const trackers = publicOnly(state.trackers)
  const days = new Set()
  let entries = 0
  let autoEntries = 0
  for (const [uri, list] of Object.entries(state.entriesByTracker || {})) {
    if (isSpaceUri(uri)) continue
    const tally = parts.tally(list)
    entries += tally.entries
    autoEntries += tally.autoEntries
    for (const d of tally.days) days.add(d)
  }
  let milestones = 0
  let streakSum = 0
  let bestStreak = 0
  for (const t of trackers) {
    const streak = parts.streak(t, state.entriesByTracker?.[t.uri], now)
    streakSum += streak
    if (streak > bestStreak) bestStreak = streak
    milestones += stepsDone(t)
  }
  return {
    entries,
    autoEntries,
    activeDays: days.size,
    streakSum,
    bestStreak,
    milestones,
    trackers: trackers.length,
    folders: publicOnly(state.folders).length,
    challengesCreated: publicOnly(state.challenges).length,
    // Every public participant record, as the view counts them, even one that
    // names a challenge in a space (a leak this app never writes, but the
    // consumer indexes it).
    challengesJoined: publicOnly(state.participations).length,
    dashboards: (state.dashboards || []).length,
    follows: parts.subjects(state.follows),
    likes: parts.subjects(state.likes),
    // AppView-authoritative (injected by useLeveling); 0 in the local fallback.
    referrals: Math.max(0, Number(state.referrals) || 0),
  }
}

// Roll the store's raw records up into the counts used by XP + badges. `state`
// is the trackerStore shape ({ trackers, entriesByTracker, folders, challenges,
// participations, follows, likes, dashboards }), plus an optional `now` (a
// Date: the moment streaks are read at; the real clock without one). Space
// records are left out first (above).
export function deriveStats(state = {}) {
  return statsOf(state, FRESH)
}

// XP total + a per-source breakdown (for the "how you earned it" list). Scores
// only the AppView-visible quantities (see the PARITY note on XP above).
export function computeXp(stats) {
  const s = stats
  const sources = [
    { key: 'entry', label: 'Logs', count: s.entries, xp: s.entries * XP.entry },
    { key: 'autoEntry', label: 'Auto-tracked', count: s.autoEntries, xp: s.autoEntries * XP.autoEntry },
    { key: 'activeDay', label: 'Active days', count: s.activeDays, xp: s.activeDays * XP.activeDay },
    { key: 'milestone', label: 'Milestones', count: s.milestones, xp: s.milestones * XP.milestone },
    { key: 'tracker', label: 'Trackers', count: s.trackers, xp: s.trackers * XP.tracker },
    { key: 'folder', label: 'Folders', count: s.folders, xp: s.folders * XP.folder },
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
  return levelingOf(deriveStats(state))
}

function levelingOf(stats) {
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

// ---- the same answer, reused ---------------------------------------------
// deriveLeveling reads every entry, and the app asks for it on each write
// (hooks/useLeveling: LevelWatcher, You, achievements). The store keeps an
// untouched tracker's record and entries as the same objects, so the parts
// are kept per object: a tracker's entry tally per entries array, its streak
// per record while its entries and the day are the ones it was worked out
// from, the follows' and likes' subjects per array. A write then works out
// again only what it touched. And while every input is the same object (and
// the same day), the last answer is handed back whole.
const tallies = new WeakMap() // an entries array → tallyEntries(it)
const streaks = new WeakMap() // a tracker → { list, day, streak }
const subjectCounts = new WeakMap() // a follows or likes array → distinctSubjects(it)
const keep = (map, key, make) => {
  if (!key || typeof key !== 'object') return make(key)
  let v = map.get(key)
  if (v === undefined) {
    v = make(key)
    map.set(key, v)
  }
  return v
}
const KEPT = {
  tally: (list) => keep(tallies, list, tallyEntries),
  streak: (t, list, now) => {
    if (!t || typeof t !== 'object') return streakOf(t, list, now)
    const day = dayKey(now)
    let part = streaks.get(t)
    if (!part || part.list !== list || part.day !== day) {
      part = { list, day, streak: streakOf(t, list, now) }
      streaks.set(t, part)
    }
    return part.streak
  },
  subjects: (list) => keep(subjectCounts, list, distinctSubjects),
}
const INPUTS = ['trackers', 'entriesByTracker', 'folders', 'challenges', 'participations', 'follows', 'likes', 'dashboards']
let last = null // { inputs, referrals, day, result }

/**
 * deriveLeveling(state), the same answer, reusing what didn't change. For
 * the store's own objects, which are replaced, never changed in place: an
 * array edited in place would keep its old tally.
 */
export function cachedDeriveLeveling(state = {}) {
  const day = dayKey(validNow(state.now))
  const referrals = Math.max(0, Number(state.referrals) || 0)
  if (last && last.day === day && last.referrals === referrals && INPUTS.every((k, i) => last.inputs[i] === state[k])) return last.result
  const result = levelingOf(statsOf(state, KEPT))
  last = { inputs: INPUTS.map((k) => state[k]), referrals, day, result }
  return result
}

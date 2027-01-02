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

import { habitStreak, longestStreak, habitPeriod, habitTarget } from './metrics.js'
import { dailyItemCounts } from './analytics.js'
import { substrateOf, goalOf, inputMethodOf } from '../constants/kinds.js'
import { isSpaceDescriptor } from './trackers.js'
import { isSpaceUri } from './spaceUri.js'
import { streak as checkinStreak } from './checkin.js'
import { dayKey } from './dates.js'
import { isWorkout } from './workout.js'
import { libraryOf } from './library.js'
import { UNLOCKABLE_SCHEMES } from '../constants/schemes.js'

// ---- XP weights -------------------------------------------------------------
// D-46 (docs/design/leveling.md; scripts/leveling/simulate.mjs runs a year of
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
  goal: 100, // a goal reached (one that builds over time: utils/reached.js)
  project: 100, // a project finished
  checkpoint: 25, // a goal's checkpoint reached
}
// How many of each count. A project's steps: this many a day. What was reached
// (goals, projects and checkpoints together): the best one a month on each
// tracker, and this many a month in all, so a goal set to 1 on tracker after
// tracker can't be farmed.
export const XP_CAPS = { milestone: 3, reached: 3, tracker: 5, folder: 5, challengeCreated: 5, challengeJoined: 10, follow: 20, like: 100 }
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
// One of a family (`family`: the same thing at 7, 30, 100 and 365 days) stands
// for the ones before it: a screen shows the furthest earned and the next to earn
// (youSettings.js#badgeGallery).
const badge = (id, icon, name, desc, stat, at, family) => ({ id, icon, name, desc, stat, at, ...(family ? { family } : {}), test: (s) => s[stat] >= at })
export const BADGES = [
  badge('firstSteps', '🌱', 'First Steps', 'Log your first entry', 'entries', 1),
  badge('onFire', '🔥', 'On Fire', 'Reach a 7-day streak', 'bestStreak', 7, 'streak'),
  badge('unstoppable', '⚡', 'A Month Straight', 'Reach a 30-day streak', 'bestStreak', 30, 'streak'),
  badge('streak100', '🔥', '100 Days Straight', 'Reach a 100-day streak', 'bestStreak', 100, 'streak'),
  badge('streak365', '🔥', 'A Year Straight', 'Reach a 365-day streak', 'bestStreak', 365, 'streak'),
  badge('centurion', '💯', 'Centurion', 'Log 100 entries', 'entries', 100),
  badge('collector', '🗂️', 'Collector', 'Keep 5 trackers', 'trackers', 5),
  badge('finisher', '🏁', 'Finisher', 'Complete a project milestone', 'milestones', 1, 'project'),
  badge('project1', '🏁', 'All Done', 'Finish a project', 'projectsFinished', 1, 'project'),
  badge('days10', '📅', '10 Days In', 'Be active on 10 days', 'activeDays', 10, 'days'),
  badge('dedicated', '📅', '30 Days In', 'Be active on 30 days', 'activeDays', 30, 'days'),
  badge('days100', '📅', '100 Days In', 'Be active on 100 days', 'activeDays', 100, 'days'),
  badge('days200', '📅', '200 Days In', 'Be active on 200 days', 'activeDays', 200, 'days'),
  badge('days365', '📅', '365 Days In', 'Be active on 365 days', 'activeDays', 365, 'days'),
  badge('comeback', '👋', 'Back At It', 'Log on 7 days in a month after 2 weeks away', 'comebackDays', 7),
  badge('goal1', '🎯', 'First Goal', 'Reach a goal', 'goalsReached', 1, 'goals'),
  badge('goal5', '🎯', 'Five Goals', 'Reach 5 goals', 'goalsReached', 5, 'goals'),
  badge('workouts10', '👟', '10 Workouts', 'Work out on 10 days', 'workoutDays', 10, 'workouts'),
  badge('workouts50', '👟', '50 Workouts', 'Work out on 50 days', 'workoutDays', 50, 'workouts'),
  badge('workouts150', '👟', '150 Workouts', 'Work out on 150 days', 'workoutDays', 150, 'workouts'),
  badge('journal10', '📓', '10 Pages', 'Write in a journal on 10 days', 'journalDays', 10, 'journal'),
  badge('journal50', '📓', '50 Pages', 'Write in a journal on 50 days', 'journalDays', 50, 'journal'),
  badge('journal150', '📓', '150 Pages', 'Write in a journal on 150 days', 'journalDays', 150, 'journal'),
  badge('hours10', '⏱️', '10 Hours', 'Track 10 hours', 'clockHours', 10, 'hours'),
  badge('hours100', '⏱️', '100 Hours', 'Track 100 hours', 'clockHours', 100, 'hours'),
  badge('hours500', '⏱️', '500 Hours', 'Track 500 hours', 'clockHours', 500, 'hours'),
  badge('books1', '📚', 'First Book', 'Finish a book', 'books', 1, 'books'),
  badge('books12', '📚', '12 Books', 'Finish 12 books', 'books', 12, 'books'),
  badge('books24', '📚', '24 Books', 'Finish 24 books', 'books', 24, 'books'),
  badge('films1', '🎬', 'First Film', 'Log a film', 'films', 1, 'films'),
  badge('films12', '🎬', '12 Films', 'Log 12 films', 'films', 12, 'films'),
  badge('films24', '🎬', '24 Films', 'Log 24 films', 'films', 24, 'films'),
  badge('competitor', '🏆', 'Competitor', 'Join a challenge', 'challengesJoined', 1),
  badge('connected', '🤝', 'Connected', 'Follow 5 people', 'follows', 5),
  badge('analyst', '📊', 'Analyst', 'Build a dashboard', 'dashboards', 1),
  badge('recruiter', '🎟️', 'Recruiter', 'Refer your first friend', 'referrals', 1, 'referrals'),
  badge('evangelist', '📣', 'Evangelist', 'Refer 3 people', 'referrals', 3, 'referrals'),
  badge('ambassador', '🌟', 'Ambassador', 'Refer 10 people', 'referrals', 10, 'referrals'),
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
  const counts = deriveCounts(state)
  const on = [trackerStreak(state.trackers || [], state.entriesByTracker || {}, now), checkinsStreak(state, now)]
  return { ...counts, bestStreak: Math.max(...on.map((x) => x.best)), streakNow: Math.max(...on.map((x) => x.current)) }
}

// Everything but the streaks, which take the longest to read and earn no XP.
function deriveCounts(state) {
  const trackers = state.trackers || []
  const entriesByTracker = state.entriesByTracker || {}
  const byUri = Object.fromEntries(trackers.map((t) => [t.uri, t]))
  const days = new Set()
  const scored = new Map() // a day's number -> { hand, all }, how many trackers were logged on it in time
  let entries = 0
  let autoEntries = 0
  const workoutDays = new Set()
  const journalDays = new Set()
  let clockSeconds = 0
  const library = { books: 0, films: 0 }
  for (const [uri, list] of Object.entries(entriesByTracker)) {
    const t = byUri[uri]
    const sub = t ? substrateOf(t) : 'number'
    // Time, list, dataset & game append many rows a day (TID rkeys): counted
    // once a day here, as a number's one entry a day is (for the badges).
    const manyPerDay = sub === 'time' || sub === 'list' || sub === 'dataset' || sub === 'game'
    const seenManual = manyPerDay ? new Set() : null
    const seenAuto = manyPerDay ? new Set() : null
    const daysOf = isWorkout(t) ? workoutDays : isJournal(t) ? journalDays : null
    const shelf = libraryOf(t)
    const mine = new Map() // a day's number -> whether any of this tracker's was by hand
    for (const e of list || []) {
      const v = e.value || {}
      if (v.backfill) continue // imported history doesn't earn XP
      if (v.date) days.add(v.date)
      if (v.date) daysOf?.add(v.date)
      if (sub === 'time') clockSeconds += Math.max(0, Number(v.value) || 0)
      if (shelf && shelf in library) library[shelf] += Math.max(0, Number(v.value) || 0)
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
    comebackDays: comebackDays(days),
    workoutDays: workoutDays.size,
    journalDays: journalDays.size,
    clockHours: Math.floor(clockSeconds / 3600),
    ...library,
    ...scoredDays(scored),
    ...reachedCounts(trackers),
    scoredSteps: [...stepDays.values()].reduce((n, c) => n + Math.min(c, XP_CAPS.milestone), 0),
  }
}

// A journal is written in; a list you pick from is not.
const isJournal = (t) => !!t && substrateOf(t) === 'list' && inputMethodOf(t) !== 'choice'

// The most days logged within a month of coming back, after two weeks or more
// with nothing logged (Back at it).
const AWAY_DAYS = 14
const BACK_WITHIN = 30
function comebackDays(days) {
  const at = [...days].map((d) => Date.parse(d) / DAY_MS).filter(Number.isFinite).sort((a, b) => a - b)
  let best = 0
  for (let i = 1; i < at.length; i++) {
    if (at[i] - at[i - 1] <= AWAY_DAYS) continue
    let n = 0
    while (i + n < at.length && at[i + n] - at[i] < BACK_WITHIN) n++
    best = Math.max(best, n)
  }
  return best
}

// What the trackers say they reached (`reached`, written by utils/reached.js),
// and which of it earns: the best one a month on each tracker, then the month's
// best XP_CAPS.reached. By the month it was written down, in UTC, as the SQL
// view has it.
const REACHED = ['goal', 'project', 'checkpoint'] // the ones worth most first
function reachedCounts(trackers) {
  const all = { goal: 0, project: 0, checkpoint: 0 }
  const months = new Map() // a month -> what each tracker's best was
  for (const t of trackers) {
    const best = new Map()
    for (const r of Array.isArray(t.value?.reached) ? t.value.reached : []) {
      const rank = REACHED.indexOf(r?.kind)
      if (rank < 0) continue
      all[r.kind]++
      const month = typeof r.at === 'string' ? r.at.slice(0, 7) : ''
      if (!best.has(month) || rank < REACHED.indexOf(best.get(month))) best.set(month, r.kind)
    }
    for (const [month, kind] of best) months.set(month, [...(months.get(month) || []), kind])
  }
  const scored = { goal: 0, project: 0, checkpoint: 0 }
  for (const kinds of months.values()) {
    for (const k of kinds.sort((a, b) => REACHED.indexOf(a) - REACHED.indexOf(b)).slice(0, XP_CAPS.reached)) scored[k]++
  }
  return {
    goalsReached: all.goal,
    projectsFinished: all.project,
    checkpointsReached: all.checkpoint,
    scoredGoals: scored.goal,
    scoredProjects: scored.project,
    scoredCheckpoints: scored.checkpoint,
  }
}

const DAY_MS = 864e5
/**
 * The day an entry earns for, as days since 1970, or null: one with no day, or
 * written too long after it (LATE_DAYS), earns nothing. By the entry's own
 * `createdAt` in UTC, as the SQL view has it.
 */
export function scoredDay(v) {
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

// The longest streak ever kept, and the one going now (streaks feed BADGES only, never XP, so this has
// no SQL-parity constraint), so a badge earned by one outlives its end.
//
// On a tracker: any with a streak goal, read as goals.js#deriveStreak reads it
// (a number's own values, any other's rows or sessions a day). In days: a
// weekly goal's weeks are seven each and a monthly one's months thirty, from the
// second on (one alone is no streak yet).
const DAYS_IN = { weekly: 7, monthly: 30 }
const inDays = (n, period) => (n > 1 ? n * (DAYS_IN[period] || 1) : n)
function trackerStreak(trackers, entriesByTracker, now) {
  let best = 0
  let current = 0
  for (const t of trackers) {
    if (goalOf(t)?.type !== 'streak') continue
    const list = entriesByTracker[t.uri] || []
    const series = substrateOf(t) === 'number' ? list : dailyItemCounts(list)
    best = Math.max(best, inDays(longestStreak(series, habitPeriod(t), habitTarget(t), now), habitPeriod(t)))
    if (!t.value?.archivedAt) current = Math.max(current, inDays(habitStreak(series, habitPeriod(t), habitTarget(t), now), habitPeriod(t)))
  }
  return { best, current }
}

// On a check-in, by its own rules (rest days, pauses: checkin.js#streak). One
// since removed left its occurrences behind, and they are read as a daily
// check-in's, its schedule being gone. The last answer is kept, since every log
// asks again and only a check-in changes it.
let checkinsRead = null
function checkinsStreak(state, now) {
  const records = state.checkinRecords || []
  if (!records.length) return { best: 0, current: 0 }
  const config = state.checkins?.value || {}
  const day = dayKey(now instanceof Date && !Number.isNaN(now.getTime()) ? now : new Date())
  if (checkinsRead?.records === records && checkinsRead.config === state.checkins && checkinsRead.day === day) return checkinsRead
  const list = (Array.isArray(config.checkins) ? config.checkins : []).filter((c) => c && typeof c.id === 'string')
  const kept = new Set(list.map((c) => c.id))
  const gone = new Set(records.map((r) => r?.value?.checkin).filter((id) => typeof id === 'string' && !kept.has(id)))
  let best = 0
  let current = 0
  for (const c of [...list, ...[...gone].map((id) => ({ id, schedule: { kind: 'times' } }))]) {
    try {
      const kept = checkinStreak(c, records, day, { pausedUntil: config.pausedUntil, pauses: config.pauses })
      const period = kept.unit === 'week' ? 'weekly' : 'daily'
      best = Math.max(best, inDays(kept.longest, period))
      if (!gone.has(c.id)) current = Math.max(current, inDays(kept.length, period))
    } catch {
      continue
    }
  }
  checkinsRead = { records, config: state.checkins, day, best, current }
  return checkinsRead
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
  const reached = (key, label, all, scored) => ({ key, label, count: n(scored), xp: n(scored) * XP[key], each: XP[key], ...(n(all) > n(scored) ? { of: n(all) } : {}) })
  const sources = [
    { key: 'day', label: 'Days logged', count: n(s.handDays), xp: n(s.handXp) },
    { key: 'auto', label: 'Auto-tracked', count: n(s.autoDays), xp: n(s.autoXp) },
    { key: 'week', label: 'Full weeks', count: n(s.fullWeeks), xp: n(s.fullWeeks) * XP.week, each: XP.week },
    { key: 'milestone', label: 'Milestones', count: steps, xp: steps * XP.milestone, each: XP.milestone, ...(n(s.milestones) > steps ? { of: n(s.milestones) } : {}) },
    reached('goal', 'Goals reached', s.goalsReached, s.scoredGoals),
    reached('project', 'Projects finished', s.projectsFinished, s.scoredProjects),
    reached('checkpoint', 'Checkpoints reached', s.checkpointsReached, s.scoredCheckpoints),
    some('tracker', 'Trackers', s.trackers),
    areas,
    { key: 'groupFolder', label: 'Circles you named', count: named, xp: named * XP.folder, each: XP.folder, ...(groupNames > named ? { of: groupNames } : {}) },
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
    publicXp: seen === state ? xp : computeXp(deriveCounts(seen)).total,
    sources,
    level: progress.level,
    progress,
    title: titleForLevel(progress.level),
    earnedIds,
    earnedBadges: earnedIds.map((id) => BADGES_BY_ID[id]),
  }
}

/**
 * What a check-in earned: your XP with its answers, less your XP without.
 * `uris` are the trackers it asked and `rkeys` the entries that answered them.
 * `since` and `until` (ISO) are when it began and ended: an answer logged
 * before it isn't its own, what its trackers reached from then on is, and a log
 * made after it changes nothing (the day's first tracker stays the first).
 */
export function checkinXp(state = {}, { uris = [], rkeys = [], since = '', until = '' } = {}) {
  const from = Date.parse(since)
  const to = Date.parse(until)
  const on = new Set(uris)
  const answers = new Set(rkeys)
  const its = (at) => !(Date.parse(at) < from)
  const entries = Object.entries(state.entriesByTracker || {})
  const xpWith = (own) =>
    computeXp(
      deriveCounts({
        ...state,
        trackers: (state.trackers || []).map((t) => {
          const list = t.value?.reached
          if (own || !on.has(t.uri) || Number.isNaN(from) || !Array.isArray(list)) return t
          return { ...t, value: { ...t.value, reached: list.filter((r) => !its(r?.at)) } }
        }),
        entriesByTracker: Object.fromEntries(
          entries.map(([uri, list]) => [
            uri,
            (list || []).filter((e) => (on.has(uri) && answers.has(e?.rkey) && its(e.value?.createdAt) ? own : !(Date.parse(e?.value?.createdAt) > to))),
          ]),
        ),
      }),
    ).total
  return Math.max(0, xpWith(true) - xpWith(false))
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

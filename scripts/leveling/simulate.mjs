// What a year of use comes to, under the scoring the app has
// (src/utils/leveling.js) and under the one proposed in
// docs/design/leveling.md. Nothing in the app reads this file.
//
//   node scripts/leveling/simulate.mjs            the tables, as Markdown
//   node scripts/leveling/simulate.mjs --json     the same as JSON
//
// The people are made up (people.mjs), so this compares two sets of rules; it
// says nothing about how people really use the app.
import { deriveLeveling } from '../../src/utils/leveling.js'
import { DAYS, people, stateOf } from './people.mjs'

// ---- the proposal -----------------------------------------------------------
export const PROPOSED = {
  day: [20, 10, 6, 4], // a day's first, second, third and fourth tracker; no more after
  week: 30, // a week with four days logged
  goal: 100, // a goal reached, or a project finished
  checkpoint: 25, // a checkpoint reached
  milestone: 30,
  tracker: 20,
  folder: 8,
  challengeCreated: 50,
  challengeJoined: 30,
  follow: 6,
  like: 2,
  referral: 100,
}
export const WEEK_DAYS = 4
export const LATE_DAYS = 7 // a log written later than this after its day earns nothing
export const CAPS = { milestone: 20, tracker: 5, folder: 5, challengeCreated: 5, challengeJoined: 10, follow: 20, like: 100 } // how many count; a project's steps each project
export const LEVEL_STEP = 100
export const LEVEL_MOST = 500 // what a level costs from the fifth on

const upTo = (n) => PROPOSED.day.slice(0, n).reduce((a, b) => a + b, 0)
export const cumulative = (level) => {
  let xp = 0
  for (let n = 1; n < level; n++) xp += Math.min(LEVEL_STEP * n, LEVEL_MOST)
  return xp
}
export const levelOf = (xp) => {
  let level = 1
  while (cumulative(level + 1) <= xp) level++
  return level
}

/** The Monday that starts a day's week, as days since 1970. */
const mondayOf = (date) => {
  const n = Date.parse(date) / 864e5
  return n - ((n + 3) % 7)
}

/** The days logged: date -> { hand, auto }, each a Set of trackers. */
function daysOf(state) {
  const days = new Map()
  for (const [uri, list] of Object.entries(state.entriesByTracker)) {
    for (const { value: v } of list) {
      if (v.backfill || !v.date) continue
      if ((Date.parse(v.createdAt.slice(0, 10)) - Date.parse(v.date)) / 864e5 > LATE_DAYS) continue
      if (!days.has(v.date)) days.set(v.date, { hand: new Set(), auto: new Set() })
      days.get(v.date)[v.auto ? 'auto' : 'hand'].add(uri)
    }
  }
  return days
}

const finished = (t) => t.value.milestones?.length > 2 && t.value.milestones.every((m) => m.done)

/** The goals and checkpoints reached, at most one a tracker a month. */
function goalsOf(state) {
  let goals = 0
  let checkpoints = 0
  for (const t of state.trackers) {
    if (finished(t)) goals++
    const g = t.value.goal
    if (g?.type !== 'reach') continue
    const months = new Map()
    let sum = 0
    for (const { value: v } of [...(state.entriesByTracker[t.uri] || [])].sort((a, b) => (a.value.date < b.value.date ? -1 : 1))) {
      const before = sum
      sum += v.value
      const month = v.date.slice(0, 7)
      if (before < g.targetValue && sum >= g.targetValue) months.set(month, 'goal')
      else if ((g.checkpoints || []).some((c) => before < c.value && sum >= c.value) && !months.has(month)) months.set(month, 'checkpoint')
    }
    for (const kind of months.values()) kind === 'goal' ? goals++ : checkpoints++
  }
  return { goals, checkpoints }
}

export function proposedXp(state) {
  const days = daysOf(state)
  let xp = 0
  const weeks = new Map()
  for (const [date, { hand, auto }] of days) {
    const all = new Set([...hand, ...auto]).size
    // What another app logged for you is worth half.
    xp += upTo(hand.size) + (upTo(all) - upTo(hand.size)) / 2
    const week = mondayOf(date)
    weeks.set(week, (weeks.get(week) || 0) + 1)
  }
  xp += [...weeks.values()].filter((n) => n >= WEEK_DAYS).length * PROPOSED.week
  const { goals, checkpoints } = goalsOf(state)
  xp += goals * PROPOSED.goal + checkpoints * PROPOSED.checkpoint
  for (const t of state.trackers) {
    const steps = (t.value.milestones || []).filter((m) => m.done && !m.trackerUri).length
    xp += Math.min(steps, CAPS.milestone) * PROPOSED.milestone
  }
  const some = (key, list) => Math.min((list || []).length, CAPS[key]) * PROPOSED[key]
  xp += some('tracker', state.trackers) + some('folder', state.folders)
  xp += some('challengeCreated', state.challenges) + some('challengeJoined', state.participations)
  xp += some('follow', state.follows) + some('like', state.likes)
  return xp + (state.referrals || 0) * PROPOSED.referral
}

// ---- the proposed badges ----------------------------------------------------
// A streak in days: a weekly goal's weeks are seven each and a monthly one's
// months thirty, from the second on (one period alone is no streak).
const DAYS_IN = { daily: 1, weekly: 7, monthly: 30 }
function streakDays(state, now) {
  let best = 0
  for (const t of state.trackers) {
    const f = t.value.goal?.type === 'streak' ? t.value.goal.cadence?.frequency || 'daily' : null
    if (!f) continue
    const n = deriveLeveling({ trackers: [t], entriesByTracker: { [t.uri]: state.entriesByTracker[t.uri] || [] }, now }).stats.bestStreak
    best = Math.max(best, f === 'daily' || n > 1 ? n * DAYS_IN[f] : 0)
  }
  const checkins = deriveLeveling({ checkins: state.checkins, checkinRecords: state.checkinRecords, now }).stats.bestStreak
  return Math.max(best, checkins)
}
/** Two weeks or more away, then seven days logged within a month of coming back. */
function returned(dates) {
  const at = dates.map((d) => Date.parse(d) / 864e5)
  return at.some((d, i) => i > 0 && d - at[i - 1] > 14 && at[i + 6] - d < 30)
}
export function proposedBadges(state) {
  const dates = [...daysOf(state).keys()].sort()
  const streak = streakDays(state, state.now)
  const { goals } = goalsOf(state)
  const rows = Object.values(state.entriesByTracker).flat().filter((e) => !e.value.backfill)
  const workouts = new Set(rows.filter((e) => state.trackers.some((t) => t.uri === e.value.tracker && t.value.entryMode === 'workout')).map((e) => e.value.date)).size
  const pages = new Set(rows.filter((e) => e.value.trackerKind === 'list').map((e) => e.value.date)).size
  const hours = rows.filter((e) => e.value.trackerKind === 'time').reduce((n, e) => n + e.value.value, 0) / 3600
  const books = rows.filter((e) => state.trackers.some((t) => t.uri === e.value.tracker && t.value.connection?.collection === 'buzz.bookhive.book')).length
  const steps = state.trackers.some((t) => (t.value.milestones || []).some((m) => m.done))
  const at = (name, n, marks) => marks.filter((m) => n >= m).map((m) => `${name} ${m}`)
  return [
    ...(rows.length ? ['First log'] : []),
    ...at('Logs', deriveLeveling(state).stats.entries, [100]),
    ...at('Streak', streak, [7, 30, 100, 365]),
    ...at('Days logged', dates.length, [10, 30, 100, 200, 365]),
    ...(returned(dates) ? ['Back again'] : []),
    ...at('Goals', goals, [1, 5]),
    ...(steps ? ['A step finished'] : []),
    ...(state.trackers.some(finished) ? ['A project finished'] : []),
    ...at('Workouts', workouts, [10, 50, 150]),
    ...at('Journal days', pages, [10, 50, 150]),
    ...at('Hours tracked', hours, [10, 100, 500]),
    ...at('Books', books, [1, 12, 24]),
    ...at('Trackers', state.trackers.length, [5]),
    ...at('Follows', state.follows.length, [5]),
    ...(state.participations.length ? ['A challenge joined'] : []),
    ...(state.dashboards.length ? ['A board made'] : []),
  ]
}

// ---- the year ---------------------------------------------------------------
const CHECK = [0, 6, 29, 89, 179, DAYS - 1]
const avg = (list) => (list.length ? list.reduce((a, b) => a + b, 0) / list.length : 0)

function run(person) {
  const level = { now: [], then: [] }
  const badges = { now: new Map(), then: new Map() }
  let xp
  for (let d = 0; d < DAYS; d++) {
    const state = stateOf(person, d)
    const now = deriveLeveling(state)
    xp = { now: now.xp, then: proposedXp(state) }
    level.now.push(now.level)
    level.then.push(levelOf(xp.then))
    for (const id of now.earnedIds) if (!badges.now.has(id)) badges.now.set(id, d + 1)
    // The badges are asked for only on the days something was written or done.
    if (d === DAYS - 1 || person.records.some((r) => r.day === d || r.value.milestones?.some((m) => m.doneDay === d))) for (const id of proposedBadges(state)) if (!badges.then.has(id)) badges.then.set(id, d + 1)
  }
  const wait = (levels) => {
    const ups = levels.flatMap((l, d) => (d && l > levels[d - 1] ? [d] : [])).filter((d) => d > DAYS / 2)
    return ups.length > 1 ? Math.round(avg(ups.slice(1).map((d, i) => d - ups[i]))) : null
  }
  const last = (m) => (m.size ? Math.max(...m.values()) : null)
  const one = (k) => ({ xp: xp[k], levels: CHECK.map((d) => level[k][d]), wait: wait(level[k]), badges: badges[k].size, lastBadge: last(badges[k]), when: Object.fromEntries(badges[k]) })
  return { name: person.name, now: one('now'), then: one('then') }
}

const isMain = process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href
if (isMain) {
  const rows = people().map(run)
  if (process.argv.includes('--json')) console.log(JSON.stringify(rows, null, 1))
  else {
    const n = (x) => x.toLocaleString('en-GB')
    console.log('| | XP after a year, now | proposed | Level after a day, a week, 1, 3, 6 and 12 months, now | proposed |\n|---|---:|---:|---|---|')
    for (const r of rows) console.log(`| ${r.name} | ${n(r.now.xp)} | ${n(r.then.xp)} | ${r.now.levels.join(', ')} | ${r.then.levels.join(', ')} |`)
    console.log('\n| | Days between levels, second half of the year, now | proposed | Badges in the year, now | proposed | Last one on day, now | proposed |\n|---|---:|---:|---:|---:|---:|---:|')
    for (const r of rows) console.log(`| ${r.name} | ${r.now.wait ?? 'none'} | ${r.then.wait ?? 'none'} | ${r.now.badges} | ${r.then.badges} | ${r.now.lastBadge ?? ''} | ${r.then.lastBadge ?? ''} |`)
  }
}

// What a year of use comes to: under the scoring the app had until D-43
// (`before`), under the one it has (src/utils/leveling.js, `now`), and with what
// docs/design/leveling.md still has to come, XP for goals and more badges
// (`later`). Nothing in the app reads this file.
//
//   node scripts/leveling/simulate.mjs            the tables, as Markdown
//   node scripts/leveling/simulate.mjs --json     the same as JSON
//
// The people are made up (people.mjs), so this compares sets of rules; it says
// nothing about how people really use the app.
import { deriveLeveling, LATE_DAYS, levelForXp } from '../../src/utils/leveling.js'
import { DAYS, people, stateOf } from './people.mjs'

// ---- before -----------------------------------------------------------------
/** The old score, by the counts the app still keeps for its badges. */
export const beforeXp = (s) =>
  s.entries * 12 + s.autoEntries * 3 + s.activeDays * 4 + s.milestones * 30 + s.trackers * 20 + s.folders * 8 +
  s.challengesCreated * 50 + s.challengesJoined * 30 + s.follows * 6 + s.likes * 2 + s.referrals * 100
/** The old curve: each level 100 XP more than the last. */
export const beforeLevel = (xp) => {
  let level = 1
  while (50 * (level + 1) * level <= xp) level++
  return level
}

// ---- still to come ----------------------------------------------------------
export const LATER = { goal: 100, checkpoint: 25 } // a goal reached or a project finished; a checkpoint

/** The dates that count, in order: logged, not imported, not written late. */
const datesOf = (state) =>
  [...new Set(
    Object.values(state.entriesByTracker).flat()
      .map((e) => e.value)
      .filter((v) => !v.backfill && v.date && (Date.parse(v.createdAt.slice(0, 10)) - Date.parse(v.date)) / 864e5 <= LATE_DAYS)
      .map((v) => v.date),
  )].sort()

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

// ---- the badges to come ------------------------------------------------------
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
export function laterBadges(state) {
  const dates = datesOf(state)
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

const KINDS = ['before', 'now', 'later']
function run(person) {
  const level = { before: [], now: [], later: [] }
  const badges = { now: new Map(), later: new Map() }
  let xp
  for (let d = 0; d < DAYS; d++) {
    const state = stateOf(person, d)
    const l = deriveLeveling(state)
    const { goals, checkpoints } = goalsOf(state)
    xp = { before: beforeXp(l.stats), now: l.xp, later: l.xp + goals * LATER.goal + checkpoints * LATER.checkpoint }
    level.before.push(beforeLevel(xp.before))
    level.now.push(l.level)
    level.later.push(levelForXp(xp.later))
    for (const id of l.earnedIds) if (!badges.now.has(id)) badges.now.set(id, d + 1)
    // The badges to come are asked for only on the days something was written or done.
    if (d === DAYS - 1 || person.records.some((r) => r.day === d || r.value.milestones?.some?.((m) => m.doneDay === d))) for (const id of laterBadges(state)) if (!badges.later.has(id)) badges.later.set(id, d + 1)
  }
  const wait = (levels) => {
    const ups = levels.flatMap((l, d) => (d && l > levels[d - 1] ? [d] : [])).filter((d) => d > DAYS / 2)
    return ups.length > 1 ? Math.round(avg(ups.slice(1).map((d, i) => d - ups[i]))) : null
  }
  const last = (m) => (m.size ? Math.max(...m.values()) : null)
  return {
    name: person.name,
    ...Object.fromEntries(KINDS.map((k) => [k, { xp: xp[k], levels: CHECK.map((d) => level[k][d]), wait: wait(level[k]) }])),
    badges: Object.fromEntries(Object.entries(badges).map(([k, m]) => [k, { count: m.size, last: last(m), when: Object.fromEntries(m) }])),
  }
}

const isMain = process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href
if (isMain) {
  const rows = people().map(run)
  if (process.argv.includes('--json')) console.log(JSON.stringify(rows, null, 1))
  else {
    const n = (x) => x.toLocaleString('en-GB')
    const end = (r, k) => r[k].levels.at(-1)
    console.log('| | XP before | XP now | Level before | Level now | Days a level, before | now | With goals: XP | level |\n|---|---:|---:|---:|---:|---:|---:|---:|---:|')
    for (const r of rows) console.log(`| ${r.name} | ${n(r.before.xp)} | ${n(r.now.xp)} | ${end(r, 'before')} | ${end(r, 'now')} | ${r.before.wait ?? 'none'} | ${r.now.wait ?? 'none'} | ${n(r.later.xp)} | ${end(r, 'later')} |`)
    console.log('\n| | Level after a day, a week, 1, 3, 6 and 12 months: before | now | Badges in the year, now | to come | Last one on day, now | to come |\n|---|---|---|---:|---:|---:|---:|')
    for (const r of rows) console.log(`| ${r.name} | ${r.before.levels.join(', ')} | ${r.now.levels.join(', ')} | ${r.badges.now.count} | ${r.badges.later.count} | ${r.badges.now.last ?? ''} | ${r.badges.later.last ?? ''} |`)
  }
}

// What a year of use comes to: under the scoring the app had until D-46
// (`before`) and under the one it has (src/utils/leveling.js, `now`), with what
// each person reached written down as the app does (people.mjs). Nothing in the
// app reads this file.
//
//   node scripts/leveling/simulate.mjs            the tables, as Markdown
//   node scripts/leveling/simulate.mjs --json     the same as JSON
//
// The people are made up (people.mjs), so this compares sets of rules; it says
// nothing about how people really use the app.
import { deriveLeveling } from '../../src/utils/leveling.js'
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

/** The thirteen badges there were, by the counts they still use. */
const BEFORE_IDS = ['firstSteps', 'onFire', 'unstoppable', 'centurion', 'collector', 'finisher', 'dedicated', 'competitor', 'connected', 'analyst', 'recruiter', 'evangelist', 'ambassador']

// ---- the year ---------------------------------------------------------------
const CHECK = [0, 6, 29, 89, 179, DAYS - 1]
const avg = (list) => (list.length ? list.reduce((a, b) => a + b, 0) / list.length : 0)

const KINDS = ['before', 'now']
function run(person) {
  const level = { before: [], now: [] }
  const badges = { before: new Map(), now: new Map() }
  let xp
  for (let d = 0; d < DAYS; d++) {
    const l = deriveLeveling(stateOf(person, d))
    xp = { before: beforeXp(l.stats), now: l.xp }
    level.before.push(beforeLevel(xp.before))
    level.now.push(l.level)
    for (const id of l.earnedIds) {
      if (!badges.now.has(id)) badges.now.set(id, d + 1)
      if (BEFORE_IDS.includes(id) && !badges.before.has(id)) badges.before.set(id, d + 1)
    }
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
    console.log('| | XP before | XP now | Level before | Level now | Days a level, before | now | Badges before | now | Last one on day, before | now |\n|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|')
    for (const r of rows) console.log(`| ${r.name} | ${n(r.before.xp)} | ${n(r.now.xp)} | ${end(r, 'before')} | ${end(r, 'now')} | ${r.before.wait ?? 'none'} | ${r.now.wait ?? 'none'} | ${r.badges.before.count} | ${r.badges.now.count} | ${r.badges.before.last ?? ''} | ${r.badges.now.last ?? ''} |`)
    console.log('\n| | Level after a day, a week, 1, 3, 6 and 12 months: before | now |\n|---|---|---|')
    for (const r of rows) console.log(`| ${r.name} | ${r.before.levels.join(', ')} | ${r.now.levels.join(', ')} |`)
  }
}

/**
 * check-leveling: your level (utils/leveling.js) and when a rise in it is said
 * (utils/levelClaim.js).
 *
 *   node scripts/check-leveling.mjs     → exits 0, prints a line per check
 *
 * What earns XP and what a level costs (D-46), the streak badges (the longest streak ever kept, on any tracker with a streak
 * goal or a check-in), your own total against the one other people see (a log
 * counts at once; a private space counts for you alone), what the level toast
 * says and which level reaches the public progress record, and then the device's
 * count against the SQL view's (sql/, `trackerapp_levels`) for a year of
 * made-up people (leveling/people.mjs), their records put through the
 * consumer's own registry and mapper.
 *
 * The SQL runs in PGlite, which isn't in package.json: without it this says so
 * and skips that part. To run it all:
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 */
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { createRequire } from 'node:module'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { BADGES, computeXp, cumulativeXpForLevel, dayXp, deriveLeveling, deriveStats, LATE_DAYS, levelForXp, levelProgress, ownLeveling, titleForLevel, WEEK_DAYS, XP, XP_CAPS } from '../src/utils/leveling.js'
import { claimStep } from '../src/utils/levelClaim.js'
import { habitStreak, longestStreak, periodData } from '../src/utils/metrics.js'
import { PRIVATE_XP_NOTE, badgeGallery, badgeLook, xpDifferenceWords } from '../src/utils/youSettings.js'
import { DAYS, NS, dayKeyOf, edgePeople, momentOf, people, stateOf, valueOn } from './leveling/people.mjs'

let passed = 0
let failed = 0
async function check(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
const eq = (a, b, msg = '') => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg ? `${msg}: ` : ''}expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
}
const ok = (v, msg) => {
  if (!v) throw new Error(msg)
}

const PEOPLE = people()
const who = (name) => PEOPLE.find((p) => p.name.startsWith(name))
const span = (from, to, step = 1) => {
  const out = []
  for (let d = from; d <= to; d += step) out.push(d)
  return out
}
const entry = (day, extra) => ({ rkey: `e${day}`, value: { date: dayKeyOf(day), value: 1, ...extra } })
const streakOn = (substrate, on, { frequency = 'daily', times = 1, now = 199, more = {} } = {}) =>
  deriveLeveling({
    trackers: [{ uri: 'at://me/t', substrate, value: { goal: { type: 'streak', cadence: { frequency, timesPerPeriod: times } } } }],
    entriesByTracker: { 'at://me/t': on.map((d) => entry(d)) },
    now: momentOf(now),
    ...more,
  })
const occurrence = (id, day) => ({ rkey: `${id}-${day}`, value: { checkin: id, date: dayKeyOf(day), n: 1, startedAt: momentOf(day).toISOString(), finishedAt: momentOf(day).toISOString() } })
const STREAKS = ['onFire', 'unstoppable']
const streakBadges = (l) => l.earnedIds.filter((id) => STREAKS.includes(id))

// ---------------------------------------------------------------- streaks
await check('the longest streak is the most habitStreak ever read, day by day', () => {
  let seed = 11
  const chance = (p) => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648 < p
  for (const [period, times, p, reach] of [['daily', 1, 0.8, 200], ['daily', 2, 0.9, 200], ['weekly', 3, 0.5, 364], ['monthly', 10, 0.35, 364], ['yearly', 1, 0.1, 364]]) {
    const on = span(0, reach).filter(() => chance(p)).map((d) => entry(d, { value: chance(0.3) ? 1 : 2 }))
    const most = Math.max(...span(0, reach).map((d) => habitStreak(on.filter((e) => e.value.date <= dayKeyOf(d)), period, times, momentOf(d))))
    eq(longestStreak(on, period, times, momentOf(reach)), most, `${times} ${period}`)
  }
})
await check('a history’s periods are worked out once for each entries array, and a changed one afresh', () => {
  const on = span(0, 20).map((d) => entry(d))
  const days = periodData(on, 'daily')
  ok(periodData(on, 'daily') === days, 'the same array is the same answer')
  ok(Object.isFrozen(days) && Object.isFrozen(days[dayKeyOf(3)]), 'which no reader can change')
  eq(Object.keys(periodData(on, 'weekly')).length, 4, 'a week is its own answer')
  eq(Object.keys(days).length, 21)
  const more = on.map((e) => (e.value.date === dayKeyOf(20) ? entry(20, { value: 0 }) : e))
  eq([habitStreak(on, 'daily', 1, momentOf(20)), habitStreak(more, 'daily', 1, momentOf(20)), habitStreak(on, 'daily', 1, momentOf(20))], [21, 20, 21], 'today undone')
  eq(Object.keys(periodData(null)).length, 0)
})
await check('nothing after today counts, nor does a day that isn’t one', () => {
  eq(longestStreak([entry(10), entry(11), entry(12)], 'daily', 1, momentOf(10)), 1)
  eq(longestStreak([{ value: { date: 'soon', value: 1 } }, { value: {} }, {}], 'daily', 1, momentOf(10)), 0)
  eq(longestStreak([], 'daily', 1, momentOf(10)), 0)
})
await check('a streak that ends takes no badge back', () => {
  eq(streakBadges(streakOn('number', span(0, 199))), STREAKS)
  eq(streakBadges(streakOn('number', span(0, 196))), STREAKS, 'two days missed')
  eq(streakBadges(streakOn('number', span(0, 9))), ['onFire'], 'ten days, half a year ago')
  const worn = badgeGallery(streakOn('number', span(0, 196)).earnedIds, 'unstoppable')
  eq([worn.wearing?.id, worn.lost], ['unstoppable', null], 'and the one worn stays on')
})
await check('every tracker with a streak goal counts, whatever it is made of', () => {
  for (const sub of ['number', 'time', 'list', 'dataset', 'game']) eq(streakBadges(streakOn(sub, span(0, 199))), STREAKS, sub)
  const noGoal = deriveLeveling({ trackers: [{ uri: 'at://me/t', substrate: 'list', value: {} }], entriesByTracker: { 'at://me/t': span(0, 199).map((d) => entry(d)) }, now: momentOf(199) })
  eq(streakBadges(noGoal), [], 'no streak goal, no streak')
})
await check('a check-in’s streak counts, by its own rules, and outlives the check-in', () => {
  const records = span(0, 34).map((d) => occurrence('evening', d))
  const config = { value: { checkins: [{ id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 1 } }] } }
  const own = (checkins, checkinRecords) => deriveLeveling({ checkins, checkinRecords, now: momentOf(199) })
  eq([own(config, records).stats.bestStreak, streakBadges(own(config, records))], [35, STREAKS])
  eq(streakBadges(own({ value: { checkins: [] } }, records)), STREAKS, 'the check-in removed')
  eq(streakBadges(own(null, records)), STREAKS, 'the setup not read')
  eq(streakBadges(own(config, records.map((r) => ({ ...r, value: { ...r.value, finishedAt: undefined } })))), [], 'started and never finished')
  eq(own(config, [null, {}, { value: { checkin: 7 } }]).stats.bestStreak, 0, 'what isn’t an occurrence')
})
await check('streaks and check-ins earn badges, never XP', () => {
  const p = who('Three habits in a check-in')
  const s = stateOf(p)
  ok(deriveStats(s).bestStreak > 7, 'they have a streak')
  eq(deriveLeveling(s).xp, deriveLeveling({ ...s, checkins: null, checkinRecords: [] }).xp)
})
await check('the streak badges say what earns them', () => {
  // Any streak: a check-in's too, so never a tracker's alone.
  for (const id of STREAKS) ok(/^Keep a streak for (7|30) days\.$/.test(badgeLook(id).how), badgeLook(id).how)
  eq(BADGES.filter((b) => STREAKS.includes(b.id)).length, 2)
})
await check('a check-in is read again only when one changes', () => {
  let reads = 0
  const counted = (records) => new Proxy(records, { get: (t, k, r) => (k === Symbol.iterator || k === 'filter' || k === 'map' ? (reads++, Reflect.get(t, k, r)) : Reflect.get(t, k, r)) })
  const checkins = { value: { checkins: [{ id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 1 } }] } }
  const records = counted(span(0, 9).map((d) => occurrence('evening', d)))
  const best = (over) => deriveLeveling({ checkins, checkinRecords: records, now: momentOf(9), ...over }).stats.bestStreak
  eq(best(), 10)
  const once = reads
  ok(once > 0, 'they were read')
  eq([best({ follows: [{}] }), reads], [10, once], 'a follow since')
  eq(best({ now: momentOf(4) }), 5, 'another day')
  eq(best({ checkinRecords: span(0, 6).map((d) => occurrence('evening', d)) }), 7, 'other records')
})

// ---------------------------------------------------------------- the score
const T = (i, sub = 'number') => ({ uri: `at://me/${sub}/${i}`, substrate: sub, value: {} })
const written = (day, on = day) => `${dayKeyOf(on)}T12:00:00.000Z`
const logOn = (day, extra = {}, on = day) => ({ rkey: `e${day}-${on}`, value: { date: dayKeyOf(day), value: 1, createdAt: written(day, on), ...extra } })
/** The XP of some logs alone: `{ tracker: [logs] }`, the trackers' own XP left out. */
const logsXp = (byTracker) => {
  const trackers = Object.keys(byTracker).map((k) => ({ ...T(k), substrate: k.split(' ')[1] || 'number' }))
  const l = deriveLeveling({ trackers, entriesByTracker: Object.fromEntries(Object.values(byTracker).map((list, i) => [trackers[i].uri, list])), now: momentOf(300) })
  return l.sources.filter((s) => ['day', 'auto', 'week'].includes(s.key)).reduce((n, s) => n + s.xp, 0)
}
await check('a day pays 20, 10, 6 and 4, and nothing for a fifth tracker', () => {
  const on = (n) => logsXp(Object.fromEntries(span(1, n).map((i) => [i, [logOn(8)]])))
  eq(span(1, 7).map(on), [20, 30, 36, 40, 40, 40, 40])
  eq([dayXp(0), dayXp(1), dayXp(9), dayXp(0, 1), dayXp(1, 2), dayXp(4, 9)], [0, 20, 40, 10, 25, 40], 'what an app logged is worth half')
})
await check('many rows a day are one tracker, whatever it is made of; by hand wins', () => {
  for (const sub of ['time', 'list', 'dataset', 'game', 'number']) eq(logsXp({ [`a ${sub}`]: [logOn(8), logOn(8, {}, 9), logOn(8, { auto: true })] }), 20, sub)
  eq(logsXp({ a: [logOn(8, { auto: true })] }), 10, 'an app’s alone')
  eq(logsXp({ a: [logOn(8, { auto: true })], b: [logOn(8)] }), 25)
  eq(logsXp({ a: [logOn(8, { backfill: true, auto: true })] }), 0, 'imported history')
})
await check('a log written late earns nothing, nor one for a day to come', () => {
  eq([0, 1, LATE_DAYS, LATE_DAYS + 1, 200].map((late) => logsXp({ a: [logOn(50, {}, 50 + late)] })), [20, 20, 20, 0, 0])
  eq([-1, -2, -40].map((early) => logsXp({ a: [logOn(50, {}, 50 + early)] })), [20, 0, 0], 'a day ahead is a time zone')
  eq(logsXp({ a: [{ value: { date: 'soon', createdAt: written(5) } }, { value: { createdAt: written(5) } }, {}] }), 0, 'no day at all')
  eq(logsXp({ a: [{ value: { date: dayKeyOf(5) } }] }), 20, 'with no time of its own it is taken at its word')
  const late = deriveStats({ trackers: [T('a')], entriesByTracker: { [T('a').uri]: [logOn(50, {}, 90)] } })
  eq([late.entries, late.activeDays], [1, 1], 'and it still counts toward the badges')
})
await check('a week with four days logged, Monday to Sunday', () => {
  // Day 4 is Monday 5 January 2026.
  const week = (...on) => logsXp({ a: on.map((d) => logOn(d)) }) - 20 * on.length
  eq([week(4, 5, 6), week(4, 5, 6, 7), week(4, 5, 6, 7, 8, 9, 10)], [0, XP.week, XP.week])
  eq(week(4, 5, 6, 10), XP.week, 'Sunday is the last day of it')
  eq(week(4, 5, 6, 11), 0, 'and Monday the first of the next')
  eq(week(9, 10, 11, 12), 0, 'four days across two weeks')
  eq(logsXp({ a: [logOn(4), logOn(5)], b: [logOn(6), logOn(7, { auto: true })] }), 20 * 3 + 10 + XP.week, 'any trackers, an app’s too')
  eq(WEEK_DAYS, 4)
})
await check('what can be made in one sitting counts only so often', () => {
  const s = { ...deriveStats({}), trackers: 30, folders: 9, challengesCreated: 9, challengesJoined: 40, follows: 500, likes: 5000 }
  const { total, sources } = computeXp(s)
  eq(sources.map((x) => [x.key, x.count, x.of]), [['tracker', 5, 30], ['folder', 5, 9], ['challengeCreated', 5, 9], ['challengeJoined', 10, 40], ['follow', 20, 500], ['like', 100, 5000]])
  eq(total, 100 + 40 + 250 + 300 + 120 + 200)
  ok(levelForXp(total) < 6, `level ${levelForXp(total)}`)
  eq(computeXp({ ...deriveStats({}), folders: 7, groupNames: 4 }).sources.map((x) => [x.key, x.count, x.of]), [['folder', 3, undefined], ['groupFolder', 2, 4]], 'areas and named groups share the five')
  eq(computeXp({ ...deriveStats({}), referrals: 40 }).total, 4000, 'every friend counts')
})
await check('a project’s steps: the first three of a day', () => {
  const steps = (...on) => deriveLeveling({ trackers: [{ uri: 'at://me/p', substrate: 'project', value: { milestones: on.map((d, i) => ({ id: `${i}`, title: 'x', done: true, ...(d == null ? {} : { doneAt: written(d) }) })) } }] }).sources.find((s) => s.key === 'milestone')
  eq([steps(1, 2, 3).xp, steps(1, 1, 1, 1, 1).xp, steps(1, 1, 1, 1, 2).xp], [90, 90, 120])
  eq([steps(1, 1, 1, 1, 1).of, steps(1, 2).of], [5, undefined])
  eq(steps(null, null, null, null).xp, 90, 'with no day they share one')
  eq(XP_CAPS.milestone, 3)
})
await check('a level costs 100 to 500 XP, then 25 more each time', () => {
  const cost = (l) => cumulativeXpForLevel(l + 1) - cumulativeXpForLevel(l)
  eq(span(1, 9).map(cost), [100, 200, 300, 400, 500, 525, 550, 575, 600])
  ok(span(1, 400).every((l) => cost(l + 1) > cost(l)), 'always more than the last')
  eq([1, 6, 10, 20, 30].map(cumulativeXpForLevel), [0, 1500, 3750, 11125, 21000])
  for (const l of span(1, 400)) eq([levelForXp(cumulativeXpForLevel(l)), levelForXp(cumulativeXpForLevel(l + 1) - 1)], [l, l], `level ${l}`)
  eq([levelForXp(-5), levelForXp('x'), levelForXp(null), levelProgress(1499).toNext, titleForLevel(30)], [1, 1, 1, 1, 'Legendary'])
})

// ---------------------------------------------------------------- your total
const PRIVATE = 'Three private trackers'
await check('a log counts at once, whatever the server has heard of', () => {
  const s = (day) => deriveLeveling(stateOf(who('One habit'), day))
  const before = s(2)
  const after = s(3)
  eq([before.level, after.level], [1, 2], 'the log that reaches level 2')
  const own = ownLeveling(after, before.xp)
  eq([own.xp, own.level, own.source], [after.xp, 2, 'local'], 'the server still a log behind')
  eq(ownLeveling(after, null).level, 2, 'the server silent')
  eq(ownLeveling(after, after.xp), { ...ownLeveling(after, null) }, 'and once it agrees nothing moves')
})
await check('a server that has seen more wins, and says so', () => {
  const l = deriveLeveling(stateOf(who('One habit'), 30))
  const own = ownLeveling(l, l.xp + 200)
  eq([own.xp, own.publicXp, own.privateXp, own.source], [l.xp + 200, l.xp + 200, 0, 'appview'])
  ok(/other people’s records/.test(xpDifferenceWords(l.xp, own.xp)))
  eq([xpDifferenceWords(500, 500), xpDifferenceWords(500, 20), xpDifferenceWords(0, 0)], ['', '', ''], 'nothing to say otherwise')
})
await check('one public follow never costs you what your private trackers earned', () => {
  const l = deriveLeveling(stateOf(who(PRIVATE)))
  eq(l.publicXp, XP.follow, 'the follow is all anyone else sees')
  const own = ownLeveling(l, XP.follow)
  eq([own.xp, own.level, own.publicLevel, own.privateXp], [l.xp, l.level, 1, l.xp - XP.follow])
  ok(own.level > 10, `level ${own.level}`)
  ok(/private spaces/.test(PRIVATE_XP_NOTE) && !/encrypted/.test(PRIVATE_XP_NOTE))
  const more = ownLeveling(l, 100 + XP.follow)
  eq([more.xp, more.publicXp], [l.xp + 100, 100 + XP.follow], 'what the server adds goes under it')
})
await check('with nothing in a space the two totals are one', () => {
  for (const p of PEOPLE.filter((x) => !x.name.startsWith(PRIVATE))) {
    const l = deriveLeveling(stateOf(p))
    eq(l.publicXp, l.xp, p.name)
  }
})
await check('everything kept in a space is left out of the public total', () => {
  const at = 'at:space/did:plc:me/app.ethogram.group/3abc/did:plc:me/app.ethogram.'
  const l = deriveLeveling({
    trackers: [{ uri: `${at}number/a`, substrate: 'number', value: {} }, { uri: 'at://did:plc:me/app.ethogram.number/b', substrate: 'number', value: {} }],
    entriesByTracker: { [`${at}number/a`]: [logOn(1)], 'at://did:plc:me/app.ethogram.number/b': [logOn(1)] },
    folders: [{ uri: `${at}folder/self`, value: {} }],
    challenges: [{ uri: `${at}challenge/c`, value: {} }],
    participations: [{ uri: `${at}challengeParticipant/p`, value: {} }],
    now: momentOf(2),
  })
  eq(l.publicXp, XP.tracker + dayXp(1))
  eq(l.xp, 2 * XP.tracker + dayXp(2) + XP.folder + XP.challengeCreated + XP.challengeJoined)
})

// ---------------------------------------------------------------- saying it
await check('the level toast: once, never from a snapshot, the first one taken quietly', () => {
  const none = { say: false, from: null, record: null, device: null }
  eq(claimStep({ level: 4, loaded: false, record: 3, device: 3 }), none, 'before a load')
  eq(claimStep({ level: undefined, loaded: true }), none, 'no level yet')
  eq(claimStep({ level: 4, loaded: true }), { say: false, from: null, record: 4, device: 4 }, 'the first ever')
  eq(claimStep({ level: 5, loaded: true, record: 4, device: 4 }), { say: true, from: 4, record: 5, device: 5 }, 'a rise')
  eq(claimStep({ level: 5, loaded: true, record: 5, device: 5 }), { say: false, from: 5, record: null, device: null }, 'said already')
  eq(claimStep({ level: 3, loaded: true, record: 5, device: 5 }), { say: false, from: 5, record: null, device: null }, 'a fall lowers nothing')
  eq(claimStep({ level: 5, loaded: true, record: 5, device: 4 }), { say: false, from: 5, record: null, device: 5 }, 'said on another device')
  eq(claimStep({ level: 5, loaded: true, record: 4, device: null }), { say: true, from: 4, record: 5, device: 5 }, 'a device with no mark goes by the record')
})
await check('the public record never holds a level private spaces lifted', () => {
  eq(claimStep({ level: 13, publicLevel: 1, loaded: true, record: 1, device: 12 }), { say: true, from: 12, record: null, device: 13 }, 'said, and kept here')
  eq(claimStep({ level: 13, publicLevel: 1, loaded: true }), { say: false, from: null, record: 1, device: 13 }, 'the first ever')
  eq(claimStep({ level: 13, publicLevel: 1, loaded: true, record: 1, device: null }), { say: false, from: 1, record: null, device: 13 }, 'a new device can’t tell whether it was said')
  eq(claimStep({ level: 13, publicLevel: 2, loaded: true, record: 1, device: 13 }), { say: false, from: 13, record: 2, device: null }, 'the public one follows by itself')
  for (const level of span(1, 15)) for (const publicLevel of span(1, level)) for (const record of [null, 1, 4]) for (const device of [null, 1, 9]) {
    const step = claimStep({ level, publicLevel, record, device, loaded: true })
    ok(step.record === null || step.record <= publicLevel, `level ${level}, public ${publicLevel} would write ${step.record}`)
  }
})

// ---------------------------------------------------------------- the SQL view
async function findPGlite() {
  for (const from of [process.env.PGLITE && `${process.env.PGLITE}/x.js`, import.meta.url, new URL('../backend/x.js', import.meta.url).href].filter(Boolean)) {
    try {
      const at = createRequire(from).resolve('@electric-sql/pglite')
      const esm = at.replace(/\.cjs$/, '.js')
      return await import(pathToFileURL(existsSync(esm) ? esm : at))
    } catch {
      continue
    }
  }
  return null
}
const lib = await findPGlite()
if (!lib) console.log('skip  the device’s count is the SQL view’s  (PGlite isn’t installed: npm i --no-save --no-package-lock @electric-sql/pglite)')
else {
  await check('the device’s public count is the SQL view’s, for everyone', async () => {
    const { COLLECTIONS } = await import('../jetstream-consumer/src/collections.js')
    const { buildRow } = await import('../jetstream-consumer/src/mapper.js')
    const SQL = fileURLToPath(new URL('../sql/', import.meta.url))
    const db = new lib.PGlite()
    await db.exec('CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN; CREATE ROLE service_role NOLOGIN BYPASSRLS; CREATE SCHEMA trackerapp;')
    for (const f of readdirSync(SQL).filter((x) => /^\d{3}_.*\.sql$/.test(x)).sort()) await db.exec(readFileSync(SQL + f, 'utf8'))
    const EVERYONE = [...PEOPLE, ...edgePeople()]
    const defs = Object.fromEntries(Object.values(COLLECTIONS).map((d) => [d.nsid, d]))
    const batches = new Map()
    for (const p of EVERYONE) for (const r of p.records) {
      const def = defs[NS + r.coll]
      if (r.space || !def) continue // a space is on no firehose; a check-in is not indexed
      const { table, row } = buildRow(def, { did: p.did, commit: { rkey: r.rkey, record: JSON.parse(JSON.stringify(valueOn(r))), cid: 'c' } }, 'someone.example')
      const key = `${table} ${r.coll}`
      if (!batches.has(key)) batches.set(key, [])
      batches.get(key).push(row)
    }
    for (const [key, rows] of batches) {
      const table = key.split(' ')[0]
      const cols = Object.keys(rows[0]).join(', ')
      for (let i = 0; i < rows.length; i += 2000) await db.query(`INSERT INTO trackerapp.${table} (${cols}) SELECT ${cols} FROM jsonb_populate_recordset(NULL::trackerapp.${table}, $1::jsonb)`, [JSON.stringify(rows.slice(i, i + 2000))])
    }
    const seen = Object.fromEntries((await db.query('SELECT did, xp FROM trackerapp.trackerapp_levels')).rows.map((r) => [r.did, Number(r.xp)]))
    for (const p of EVERYONE) eq(seen[p.did] ?? 0, deriveLeveling(stateOf(p, DAYS - 1)).publicXp, p.name)
    const row = (name) => db.query('SELECT * FROM trackerapp.trackerapp_levels WHERE did = $1', [EVERYONE.find((p) => p.name.startsWith(name)).did]).then((r) => r.rows[0])
    eq([Number((await row('Weeks of')).full_weeks), Number((await row('Steps in')).milestones)], [3, 16], 'its counts')
    eq([Number((await row('24 books by hand')).reached), Number((await row('Goals in')).reached)], [4, 22], 'what was reached')
    // What another app could write: the same follow and like again and again, and yourself as who invited you.
    await db.exec(`INSERT INTO trackerapp.trackerapp_follow_records (uri, did, collection, subject_did, record) SELECT 'at://did:plc:farm/f/' || i, 'did:plc:farm', 'x', 'did:plc:one', '{}' FROM generate_series(1, 9) i;
      INSERT INTO trackerapp.trackerapp_like_records (uri, did, collection, subject, record) SELECT 'at://did:plc:farm/l/' || i, 'did:plc:farm', 'x', 'at://did:plc:one/x/1', '{}' FROM generate_series(1, 9) i;
      INSERT INTO trackerapp.trackerapp_referral_records (uri, did, collection, referrer_did, record) VALUES ('at://did:plc:farm/r/self', 'did:plc:farm', 'x', 'did:plc:farm', '{}')`)
    const farm = (await db.query("SELECT follows, likes, referrals, xp FROM trackerapp.trackerapp_levels WHERE did = 'did:plc:farm'")).rows[0]
    eq([farm.follows, farm.likes, farm.referrals, farm.xp].map(Number), [1, 1, 0, XP.follow + XP.like], 'each subject once, and nobody invites themselves')
    seen['did:plc:farm'] = Number(farm.xp)
    // Replacing a view drops the options it isn't given again.
    eq((await db.query("SELECT reloptions FROM pg_class WHERE oid = 'trackerapp.trackerapp_levels'::regclass")).rows[0].reloptions, ['security_invoker=true'])
    // The tables' grants are Supabase's own defaults; who reads which rows is the policies'.
    await db.exec('GRANT USAGE ON SCHEMA trackerapp TO anon; GRANT SELECT ON ALL TABLES IN SCHEMA trackerapp TO anon; SET ROLE anon')
    eq((await db.query('SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_levels')).rows[0].n, Object.keys(seen).length, 'anyone may read it')
  })
}

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

/**
 * check-leveling: your level (utils/leveling.js) and when a rise in it is said
 * (utils/levelClaim.js).
 *
 *   node scripts/check-leveling.mjs     → exits 0, prints a line per check
 *
 * The streak badges (the longest streak ever kept, on any tracker with a streak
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
import { BADGES, deriveLeveling, deriveStats, ownLeveling, XP } from '../src/utils/leveling.js'
import { claimStep } from '../src/utils/levelClaim.js'
import { habitStreak, longestStreak } from '../src/utils/metrics.js'
import { PRIVATE_XP_NOTE, badgeGallery, badgeLook, xpDifferenceWords } from '../src/utils/youSettings.js'
import { DAYS, NS, dayKeyOf, momentOf, people, stateOf, valueOn } from './leveling/people.mjs'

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

// ---------------------------------------------------------------- your total
const PRIVATE = 'Three private trackers'
await check('a log counts at once, whatever the server has heard of', () => {
  const s = (day) => deriveLeveling(stateOf(who('One habit'), day))
  const before = s(3)
  const after = s(4)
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
    entriesByTracker: { [`${at}number/a`]: [entry(1)], 'at://did:plc:me/app.ethogram.number/b': [entry(1)] },
    folders: [{ uri: `${at}folder/self`, value: {} }],
    challenges: [{ uri: `${at}challenge/c`, value: {} }],
    participations: [{ uri: `${at}challengeParticipant/p`, value: {} }],
    now: momentOf(2),
  })
  eq(l.publicXp, XP.tracker + XP.entry + XP.activeDay)
  eq(l.xp, 2 * XP.tracker + 2 * XP.entry + XP.activeDay + XP.folder + XP.challengeCreated + XP.challengeJoined)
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
    const defs = Object.fromEntries(Object.values(COLLECTIONS).map((d) => [d.nsid, d]))
    const batches = new Map()
    for (const p of PEOPLE) for (const r of p.records) {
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
    for (const p of PEOPLE) eq(seen[p.did] ?? 0, deriveLeveling(stateOf(p, DAYS - 1)).publicXp, p.name)
  })
}

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)

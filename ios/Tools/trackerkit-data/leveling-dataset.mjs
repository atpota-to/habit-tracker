// F-leveling-dataset (04 §2.14, §2.17, §2.20, §5.13, §5.16, §5.19; build unit
// 2c): what the web's own leveling.js, levelText.js, dataset.js and
// journal.js answer, for the Swift ports in Util/Leveling, Util/Dataset.swift
// and Util/Journal.swift to be held against.
//
//   js-leveling-curve.json         leveling.js's tables (XP, TITLES, BADGES with the stat and the number each
//                                  test reads), the level curve, what a level unlocks, computeXp and the
//                                  badges earned over drawn stats, and levelText.js in en-US
//   js-leveling-words-de.json      levelText.js again in de-DE (the figures are grouped another way)
//   js-leveling-stats.json         deriveLeveling over drawn accounts: every substrate, entries by hand, by
//                                  connection and backfilled, many a day, under no tracker, with awkward dates
//   js-leveling-accounts.json      deriveLeveling over two whole accounts: check-tracker-models' fixture and
//                                  the preview harness's sample account, each variant at its moment and later
//   js-dataset-schema.json         dataset.js's schema half: slug, newField, detailOf, serializeFields,
//                                  numericFieldKeys, fieldsToRows, rollupsToRows, isValidExpr,
//                                  serializeRollups, ratingOptions and the constants
//   js-dataset-rows.json           its row half over drawn schemas and rows, in en-US: the composer's drafts,
//                                  what a cell and a row print, rollups by row, the bests, the headline
//                                  measure, the last session and the table layout
//   js-dataset-rows-gb.json        the rows of the same that print a number or a date, in en-GB
//   js-dataset-volume-<zone>.json  weeklyVolume over weeks at and away from a change of clocks
//   js-dataset-accounts.json       the row half over the two whole accounts' dataset trackers
//   js-journal-composer.json       journal.js's zone-free half: the order of entries, photos kept and written,
//                                  names, labels, the composer's blocker and choices, the words
//   js-journal-days-<name>.json    dayHeading, journalItem and journalDays: london (en-US), gb (London,
//                                  en-GB), santiago, and utc (with the preview account's journals)
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes. Nothing reads the real
// clock or Math.random.
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string.
// An instant is whole milliseconds since 1970. A key the JS left undefined is
// absent, or null where the row is a list.
//
// A row is only ever an input the Swift port is meant to answer as the JS
// does. Where the port is narrower on purpose the input is left out, and the
// exporter stops if one slips in:
// - the `key` of a field, a rollup or a field's cell is a string, and no
//   field key is a member of Object.prototype (`constructor`) or `undefined`;
// - an entry's `date` is a string or missing where a day is read from it
//   (the journal, a dataset's summaries, a streak), and a day key is exactly
//   YYYY-MM-DD or text V8 reads no date in once `T00:00:00` is added (for
//   a dataset's row, whose day is printed after a best, nor as it is);
// - a timestamp that is a date to V8 is in a form JSDate.parse reads;
// - a draft row's and a rollup row's words are strings, a typed figure is
//   one JSON can hold once stored, and a choice is never a flag;
// - detailOf is not asked for the step of a scale with a fraction, which
//   is Math.pow's to the last digit;
// - XP stays at or under 2^53, where a JS number and an Int agree.
// And it never asks what the JS does not answer: a record it throws on.
//
// `build` at the foot gives the same rows with more draws, for a comparison
// too large to commit (JSLevelingDatasetFixture.swift says how it is read).

const NS = 'to.atpota.tracker'
const DID = 'did:plc:test'

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  return { next, int, pick, chance: (p) => next() < p }
}

// How much is drawn. The committed files are one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
// A number as the fixtures spell it; null for null and undefined. Every
// NaN is spelled one way (a NaN has a sign bit, and nothing reads it).
const num = (x) => (x == null ? null : Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : Number.isNaN(x) ? '7ff8000000000000' : bitsOf(x))
const two = (n) => String(n).padStart(2, '0')
const keyOf = (d) => `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`
// As a record is: plain data, every object its own, no key that is undefined.
const json = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))
// A word the JS would find on Object.prototype when it looks it up in a table.
const inherited = (word) => typeof word === 'string' && word in {}
// undefined as null, for a place in a list.
const orNull = (v) => (v === undefined ? null : v)
const LONE = /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which leveling-dataset.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

// Text that is no day key: none is a date to V8 once `T00:00:00` is added.
const JUNK_KEYS = ['junk', ' ', '2026-1-5', '20261018', '2026/10/18', 'today', 'zz']

function checkKey(fail, key) {
  if (key == null || key === '') return
  if (typeof key !== 'string') fail(`a date of ${JSON.stringify(key)} is not a string: the Swift port reads it as missing`)
  if (/^\d{4}-\d{2}-\d{2}$/.test(key)) return
  if (!Number.isNaN(new Date(`${key}T00:00:00`).getTime())) fail(`V8 reads ${JSON.stringify(key)}T00:00:00 as a date, and the Swift port reads no such key: take it out`)
}

// A dataset row's day is also printed after a best (`shortDate`), which
// hands a key that is not YYYY-MM-DD to `new Date` as it is: V8's older
// parser reads `2026-1-5`, `20261018` and `2026/10/18` as dates there, and
// the Swift port reads none of them (01 §3.6).
const JUNK_DAYS = ['junk', ' ', 'today', 'zz']
function checkDay(fail, key) {
  checkKey(fail, key)
  if (typeof key === 'string' && key !== '' && !/^\d{4}-\d{2}-\d{2}$/.test(key) && !Number.isNaN(Date.parse(key))) fail(`V8 reads ${JSON.stringify(key)} as a date, and the Swift port reads no such key: take it out`)
}

// A timestamp: missing, a string in a form JSDate.parse reads, or text that
// is no date to V8.
const STAMP = /^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})?)?$/
function checkStamp(fail, s) {
  if (s == null || s === '') return
  if (typeof s !== 'string') fail(`a timestamp of ${JSON.stringify(s)} is not a string: the Swift port reads it as missing`)
  if (Number.isNaN(Date.parse(s))) return
  const named = /^(\d{4})-(\d{2})-(\d{2})/.exec(s)
  const day = new Date(0)
  if (named) day.setUTCFullYear(Number(named[1]), Number(named[2]) - 1, Number(named[3]))
  if (!STAMP.test(s) || !named || day.getUTCMonth() !== Number(named[2]) - 1) fail(`${JSON.stringify(s)} is a date to V8 in a form JSDate.parse does not read: take it out`)
}

const uriOf = (substrate, rkey) => `at://${DID}/${NS}.${substrate}/${rkey}`
// A tracker as the store holds one, from the fixture's `{ s, k, v }`.
const trackerOf = ({ s, k, v }) => ({ substrate: s, uri: uriOf(s, k), cid: null, rkey: k, value: json(v) })

/* ==========================================================================
   leveling.js
   ========================================================================== */

const LEVELING = ['XP', 'cumulativeXpForLevel', 'levelForXp', 'levelProgress', 'TITLES', 'titleForLevel', 'schemesUnlockedBetween', 'titleUnlockedBetween', 'nextSchemeUnlock', 'BADGES', 'BADGES_BY_ID', 'deriveStats', 'computeXp', 'levelingFromXp', 'deriveLeveling']
const STATS = ['entries', 'autoEntries', 'activeDays', 'streakSum', 'bestStreak', 'milestones', 'trackers', 'folders', 'challengesCreated', 'challengesJoined', 'dashboards', 'follows', 'likes', 'referrals']
const XP_KEYS = ['entry', 'autoEntry', 'activeDay', 'milestone', 'tracker', 'folder', 'challengeCreated', 'challengeJoined', 'follow', 'like', 'referral']
const SAFE = 2 ** 53

const statsOf = (list) => Object.fromEntries(STATS.map((k, i) => [k, list[i]]))
const progressRow = (p) => [p.level, p.xp, p.floor, p.ceil, p.into, p.span, p.toNext, num(p.pct)]

// The stat a badge's test reads and the number it asks for, found by asking
// the test itself (as referrals.js#badgeThreshold does).
function badgeRule(fail, badge) {
  const zero = statsOf(STATS.map(() => 0))
  if (badge.test(zero)) fail(`the badge ${badge.id} is earned with nothing`)
  const reads = STATS.filter((k) => badge.test({ ...zero, [k]: 1e9 }))
  if (reads.length !== 1) fail(`the badge ${badge.id} reads ${reads.length} stats (${reads.join(', ')}): the Swift Badge holds one stat and one number`)
  let atLeast = 1
  while (!badge.test({ ...zero, [reads[0]]: atLeast })) atLeast++
  for (const n of [atLeast, atLeast + 1, atLeast * 3, 1e6]) if (!badge.test({ ...zero, [reads[0]]: n })) fail(`the badge ${badge.id} is not "at least ${atLeast}"`)
  return { stat: reads[0], atLeast }
}

function drawStats(r) {
  const big = r.chance(0.15)
  return STATS.map((k) => {
    if (r.chance(0.3)) return 0
    if (r.chance(0.04)) return -r.int(1, 5)
    if (k === 'referrals') return r.pick([1, 2, 3, 9, 10, 11, 40])
    if (k === 'bestStreak' || k === 'streakSum') return r.pick([1, 6, 7, 8, 29, 30, 31, 120])
    return big ? r.int(1, 2_000_000) : r.int(1, 130)
  })
}

async function curveFixture(load, fail, more = ONCE) {
  const L = await load('src/utils/leveling.js')
  const T = await load('src/utils/levelText.js')
  readsAll(fail, 'leveling.js', L, LEVELING)
  readsAll(fail, 'levelText.js', T, ['levelWords'])
  if (Object.keys(L.XP).join() !== XP_KEYS.join()) fail(`leveling.js#XP has the keys ${Object.keys(L.XP).join(', ')}: XPWeights and computeXp's rows hold ${XP_KEYS.join(', ')}`)
  const r = random(0x2c01 + more.seed)

  const cumulative = [-3, 0, 1, 2, 3, 4, 5, 10, 30, 99, 100, 1000, 12345, 1_000_000, 13_421_773].map((level) => [level, L.cumulativeXpForLevel(level)])

  const xps = [0, 1, 99, 100, 101, 299, 300, 599, 600, 4499, 4500, 4950, 5000, 12345, 999999, -5, -1, 150, 4160, 4162, 2 ** 31, SAFE - 1, SAFE]
  for (const level of [2, 3, 4, 5, 6, 7, 9, 10, 15, 16, 20, 29, 30, 31, 100, 141, 1000, 12345, 1_000_000]) {
    const at = L.cumulativeXpForLevel(level)
    xps.push(at - 1, at, at + 1)
  }
  for (let i = 0; i < 150 * more.times; i++) xps.push(r.chance(0.5) ? r.int(0, 60000) : Math.floor(r.next() * 10 ** r.int(5, 15)))
  const levels = xps.map((xp) => {
    const p = L.levelProgress(xp)
    const f = L.levelingFromXp(xp)
    if (L.levelForXp(xp) !== p.level) fail(`levelForXp(${xp}) is not levelProgress(${xp}).level`)
    if (f.xp !== p.xp || f.level !== p.level || JSON.stringify(f.progress) !== JSON.stringify(p) || Object.keys(f).join() !== 'xp,level,progress,title') fail(`levelingFromXp(${xp}) is not its level, its progress and its title alone`)
    if (f.title !== L.titleForLevel(p.level)) fail(`levelingFromXp(${xp}).title is not titleForLevel`)
    return [xp, ...progressRow(p), f.title]
  })

  const around = [-2, -1, 0, 1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 14, 15, 16, 17, 19, 20, 21, 29, 30, 31, 99, 1000]
  const pairs = []
  for (const from of around) for (const to of around) pairs.push([from, to])

  const drawn = []
  for (let i = 0; i < 60 * more.times; i++) drawn.push(drawStats(r))
  drawn.push(STATS.map(() => 0), STATS.map(() => 1), STATS.map((k) => (k === 'entries' ? 282 : 0)))
  const xpOf = drawn.map((list) => {
    const stats = statsOf(list)
    const { total, sources } = L.computeXp(stats)
    if (Math.abs(total) > SAFE) fail('a drawn total of XP is past 2^53')
    return [list, total, sources.map((s) => [s.key, s.label, s.count, s.xp]), L.BADGES.filter((b) => b.test(stats)).map((b) => b.id)]
  })

  return {
    about:
      'leveling.js and levelText.js. xp: the XP table. titles: TITLES as [minLevel, name]. badges: BADGES, with the `stat` each test reads and the number it asks for (`atLeast`), found by asking the test. byId: the keys of BADGES_BY_ID. cumulative: [level, cumulativeXpForLevel]. levels: [xp, then levelProgress(xp) as level, xp, floor, ceil, into, span, toNext, pct, then levelingFromXp(xp).title]; levelForXp(xp) is the level. titlesAt: [level, titleForLevel]. unlocks: [from, to, the ids of schemesUnlockedBetween, titleUnlockedBetween or null]. nextScheme: [level, the id of nextSchemeUnlock or null]. xpOf: [stats, total, sources as [key, label, count, xp], the ids of the badges those stats earn], stats in the order of `stats`. words: levelWords, in ' +
      'en-US, as [level, title, into, span, head, xp, toNext, pct, into, span, left]; a null title, into or span was not given (into and span both null: no progress at all). A number is itself when whole, else the 16 hex digits of its bits.',
    stats: STATS,
    xp: { ...L.XP },
    titles: L.TITLES.map((t) => [t.minLevel, t.name]),
    badges: L.BADGES.map((b) => ({ id: b.id, icon: b.icon, name: b.name, desc: b.desc, ...badgeRule(fail, b) })),
    byId: Object.keys(L.BADGES_BY_ID),
    cumulative,
    levels,
    titlesAt: around.concat([8, 12, 13, 18, 25]).map((level) => [level, L.titleForLevel(level)]),
    unlocks: pairs.map(([from, to]) => [from, to, L.schemesUnlockedBetween(from, to).map((s) => s.id), L.titleUnlockedBetween(from, to)]),
    nextScheme: around.map((level) => [level, L.nextSchemeUnlock(level)?.id ?? null]),
    xpOf,
    words: wordsRows(T, r, more),
  }
}

// levelWords over whole numbers, which is what an Int holds.
function wordsRows(T, r, more) {
  const TITLES = [undefined, '', 'Committed', 'Sapling', 'Grove', 'Sprout', 'A · B', '0']
  const cases = [
    [7, 'Sapling', 240, 700],
    [9, 'Committed', 560, 900],
    [1, '', 0, 100],
    [30, 'Legendary', 0, 0],
    [12, 'Grove', 12500, 1200],
    [2, 'Sprout', undefined, undefined],
    [3, 'T', -5, 100],
    [3, 'T', 1234567, 7654321],
    [4, undefined, 50, -100],
    [4, 'T', undefined, 300],
    [4, 'T', 20, undefined],
    [0, 'Zero', 1, 3],
    [5, 'Half', 1, 2],
    [5, 'Half', 5, 1000],
    [5, 'Half', 995, 1000],
    [14, 'Dedicated', 160, 1400],
  ]
  for (let i = 0; i < 40 * more.times; i++) {
    const span = r.pick([0, 100, 700, 900, 1200, 1400, 99999, 1234567, r.int(1, 5000)])
    cases.push([r.int(1, 60), r.pick(TITLES), r.chance(0.1) ? undefined : r.int(-50, Math.max(1, span) + 200), r.chance(0.1) ? undefined : span])
  }
  return cases.map(([level, title, into, span]) => {
    const progress = into === undefined && span === undefined ? undefined : { into, span }
    const w = T.levelWords({ level, title, progress })
    return [level, orNull(title), orNull(into), orNull(span), w.head, w.xp, w.toNext, w.pct, w.into, w.span, w.left]
  })
}

async function wordsFixture(load, fail, more = ONCE) {
  const T = await load('src/utils/levelText.js')
  return {
    about: 'levelText.js#levelWords in de-DE, as the `words` of js-leveling-curve.json: [level, title, into, span, head, xp, toNext, pct, into, span, left].',
    locale: 'de_DE',
    words: wordsRows(T, random(0x2c02 + more.seed), more),
  }
}

/* ---- deriveLeveling over drawn accounts ------------------------------------------ */

// What deriveLeveling answers, as a row.
function levelingAnswer(L, fail, state, what) {
  const a = L.deriveLeveling(state)
  if (Object.keys(a.stats).join() !== STATS.join()) fail(`deriveStats answers the keys ${Object.keys(a.stats).join(', ')}: LevelStats holds ${STATS.join(', ')}`)
  if (a.earnedBadges.map((b) => b.id).join() !== a.earnedIds.join()) fail(`${what}: earnedBadges are not the badges of earnedIds`)
  if (a.xp > SAFE) fail(`${what}: ${a.xp} XP is past 2^53`)
  return {
    stats: STATS.map((k) => a.stats[k]),
    xp: a.xp,
    sources: a.sources.map((s) => [s.key, s.label, s.count, s.xp]),
    level: a.level,
    title: a.title,
    progress: progressRow(a.progress),
    earned: a.earnedIds,
  }
}

const SUBSTRATES = ['number', 'number', 'number', 'time', 'list', 'dataset', 'game', 'project', 'hologram']
// What may stand where an entry's flag is: read by truthiness.
const FLAGS = [undefined, undefined, undefined, undefined, undefined, true, true, false, 1, 0, 'yes', '', null]
// A date that is no string, on a tracker whose streak is not read: a member
// of the JS's set of days all the same.
const ODD_DATES = [20261018, 20261018, 7, 7.5, 1, true, [1], ['2026-10-18'], { d: 1 }, 0, false, null]

function drawGoal(r) {
  const roll = r.next()
  if (roll < 0.4) return { type: 'streak', cadence: { frequency: r.pick(['daily', 'daily', 'weekly', 'monthly']), timesPerPeriod: r.pick([1, 1, 1, 2, 3]) } }
  if (roll < 0.5) return { type: 'streak' }
  if (roll < 0.6) return { type: 'reach', aggregation: 'sum', targetValue: 10, cadence: { frequency: 'weekly' } }
  if (roll < 0.65) return 'streak'
  if (roll < 0.7) return { type: null }
  if (roll < 0.75) return [{ type: 'streak' }]
  return undefined
}

// One account: its trackers as `{ s, k, v }`, its entries by tracker URI,
// the counts of the lists deriveStats only counts, and a moment.
function drawAccount(r, fail) {
  const now = new Date(2026, 9, r.int(10, 25), r.int(0, 23), r.int(0, 59))
  const day = (back) => {
    const d = new Date(now)
    d.setDate(d.getDate() - back)
    return keyOf(d)
  }
  const trackers = []
  const n = r.int(0, 6)
  for (let i = 0; i < n; i++) {
    const s = r.pick(SUBSTRATES)
    const v = { name: `T${i}` }
    const goal = drawGoal(r)
    if (goal !== undefined) v.goal = goal
    if (s === 'project' || r.chance(0.08)) {
      const steps = []
      for (let j = r.int(0, 6); j > 0; j--) {
        steps.push(r.chance(0.08) ? r.pick([5, 'step', true, [1]]) : { id: `m${j}`, title: `Step ${j}`, done: r.pick([true, true, false, 1, 0, 'x', undefined, null]), trackerUri: r.pick([undefined, undefined, undefined, uriOf('number', 'run'), '', null]) })
      }
      v.milestones = r.chance(0.1) ? r.pick([null, '', 0]) : steps
      if (v.milestones === null && r.chance(0.5)) delete v.milestones
    }
    trackers.push({ s, k: `t${i}`, v })
  }
  // Two trackers with one URI: the later one is the tracker of that URI.
  if (trackers.length && r.chance(0.12)) {
    const twin = r.pick(trackers)
    trackers.push({ s: twin.s, k: twin.k, v: { ...twin.v, goal: drawGoal(r), name: 'Twin' } })
  }

  const entries = {}
  let serial = 0
  const uris = [...new Set(trackers.map((t) => uriOf(t.s, t.k)))]
  if (r.chance(0.3)) uris.push(uriOf('number', 'gone'))
  if (r.chance(0.15)) uris.push(uriOf('list', 'gone'))
  for (const uri of uris) {
    if (r.chance(0.12)) continue
    // The tracker of this URI as deriveStats finds it: the last one.
    const t = trackers.findLast((x) => uriOf(x.s, x.k) === uri)
    // Whether any tracker of this URI has its streak read.
    const streaked = trackers.some((x) => uriOf(x.s, x.k) === uri && x.v.goal?.type === 'streak' && (x.s === 'number' || x.s === 'time'))
    const list = []
    for (let i = r.int(0, 14); i > 0; i--) {
      const v = {}
      const roll = r.next()
      if (roll < 0.8) v.date = day(r.int(0, 9))
      else if (roll < 0.86) v.date = r.pick(['', 'junk', '2026-1-5'])
      else if (roll < 0.94 && !streaked) v.date = r.pick(ODD_DATES)
      if (t?.s === 'dataset') v.fields = [{ key: 'reps', value: r.int(1, 12) }]
      else v.value = streaked ? r.pick([1, 1, 1, 0, 2, 5, null]) : r.pick([1, 1, 0, 3, 1500, null, '2', 'x'])
      if (v.value === null && r.chance(0.5)) delete v.value
      for (const flag of ['auto', 'backfill']) {
        const value = r.chance(flag === 'auto' ? 0.35 : 0.15) ? r.pick(FLAGS) : undefined
        if (value !== undefined) v[flag] = value
      }
      // A record key is a string. Now and then an empty one, or one that
      // reads like a day (it is the key an entry with no date is counted by).
      const rkey = r.chance(0.06) ? r.pick(['', day(1), day(2)]) : `e${serial++}`
      list.push({ rkey, value: v })
    }
    if (streaked) for (const e of list) checkKey(fail, e.value.date)
    entries[uri] = list
  }
  const counts = [0, 0, 0, 0, 0, 0].map(() => (r.chance(0.4) ? 0 : r.int(1, r.chance(0.2) ? 40 : 6)))
  const referrals = r.chance(0.5) ? undefined : r.pick([0, 1, 3, 10, 12, -3])
  return { trackers, entries, counts, referrals, now }
}

const COUNTED = ['folders', 'challenges', 'participations', 'dashboards', 'follows', 'likes']
function stateOf(account) {
  const state = { trackers: account.trackers.map(trackerOf), entriesByTracker: json(account.entries), now: new Date(account.now) }
  COUNTED.forEach((k, i) => {
    state[k] = Array.from({ length: account.counts[i] }, () => ({}))
  })
  if (account.referrals !== undefined) state.referrals = account.referrals
  return state
}

// 04 §5.13's rows of deriveStats, as accounts.
function namedAccounts() {
  const now = new Date(2026, 9, 18, 20, 20)
  const list = { s: 'list', k: 'garden', v: { name: 'Garden' } }
  const run = { s: 'number', k: 'run', v: { name: 'Run' } }
  const none = [0, 0, 0, 0, 0, 0]
  const e = (rkey, value) => ({ rkey, value })
  return [
    { what: 'two list entries the same day', trackers: [list], entries: { [uriOf('list', 'garden')]: [e('a', { date: '2026-10-18', value: 1 }), e('b', { date: '2026-10-18', value: 1 })] }, counts: none, now },
    { what: 'a backfill entry', trackers: [run], entries: { [uriOf('number', 'run')]: [e('a', { date: '2026-10-17', value: 5, auto: true, backfill: true })] }, counts: none, now },
    { what: 'an auto number entry', trackers: [run], entries: { [uriOf('number', 'run')]: [e('a', { date: '2026-10-17', value: 5, auto: true })] }, counts: none, now },
    { what: 'entries under an unknown tracker', trackers: [], entries: { [uriOf('list', 'gone')]: [e('a', { date: '2026-10-18', value: 1 }), e('b', { date: '2026-10-18', value: 1 })] }, counts: none, now },
    { what: 'a linked done step', trackers: [{ s: 'project', k: 'p', v: { name: 'P', milestones: [{ id: 'a', done: true, trackerUri: uriOf('number', 'run') }, { id: 'b', done: true }, { id: 'c' }] } }], entries: {}, counts: none, now },
    { what: 'nothing at all', trackers: [], entries: {}, counts: none, now },
    { what: 'a week of runs, kept every day', trackers: [{ s: 'number', k: 'run', v: { name: 'Run', goal: { type: 'streak', cadence: { frequency: 'daily' } } } }], entries: { [uriOf('number', 'run')]: [12, 13, 14, 15, 16, 17, 18].map((d) => e(`d${d}`, { date: `2026-10-${d}`, value: 1 })) }, counts: [0, 0, 1, 1, 5, 0], referrals: 3, now },
    { what: 'a time streak counts sessions a day', trackers: [{ s: 'time', k: 'read', v: { name: 'Read', goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 2 } } } }], entries: { [uriOf('time', 'read')]: [e('a', { date: '2026-10-18', value: 600 }), e('b', { date: '2026-10-18', value: 60 }), e('c', { date: '2026-10-17', value: 6000 })] }, counts: none, now },
  ]
}

async function statsFixture(load, fail, more = ONCE) {
  const L = await load('src/utils/leveling.js')
  const r = random(0x2c03 + more.seed)
  const accounts = namedAccounts()
  for (let i = 0; i < 110 * more.times; i++) accounts.push(drawAccount(r, fail))
  const cases = accounts.map((account, i) => {
    const row = { t: account.trackers, e: json(account.entries), c: account.counts, now: account.now.getTime(), r: levelingAnswer(L, fail, stateOf(account), `account ${i}`) }
    if (account.what) row.what = account.what
    if (account.referrals !== undefined) row.ref = account.referrals
    return row
  })
  // The fixture must hold what the port is asked: every substrate scored,
  // a streak, a milestone, and a day that is no string.
  const seen = (test) => cases.some(test)
  if (!seen((c) => c.r.stats[4] >= 7)) fail('no drawn account has a streak of 7')
  if (!seen((c) => c.r.stats[5] > 0)) fail('no drawn account has a milestone')
  if (!seen((c) => c.r.stats[1] > 0)) fail('no drawn account has an auto entry')
  if (!seen((c) => Object.values(c.e).some((list) => list.some((e) => typeof e.value.date === 'number')))) fail('no drawn account has a date that is a number')
  return {
    about:
      'leveling.js#deriveLeveling over accounts. A case: `t`, the trackers as { s: substrate, k: record key, v: value } (the URI is at://did:plc:test/to.atpota.tracker.<s>/<k>; two with one URI are two trackers of one URI); `e`, the entries by tracker URI as { rkey, value }; `c`, how many folders, challenges, participations, dashboards, follows and likes the state holds; `ref`, state.referrals when it has one; `now`, the moment as milliseconds; `r`, the answer: stats in the order of `stats`, xp, sources as [key, label, count, xp], level, title, progress as [level, xp, floor, ceil, into, span, toNext, pct], and the ids earned. The first rows are 04 §5.13\'s (`what` says which).',
    zone: 'Europe/London',
    stats: STATS,
    cases,
  }
}

async function levelingAccounts(load, fail) {
  const L = await load('src/utils/leveling.js')
  const models = await load('ios/Tools/models-fixture.mjs')
  const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
  const later = new Date(2027, 2, 1, 12)
  const preview = {}
  for (const variant of ['artboard', 'evening:2', 'random-due', 'count', 'no-checkins', 'dashboards']) {
    const f = buildFixture(PREVIEW_DID, new Date('2026-10-18T20:20'), { variant })
    const now = new Date(f.now)
    preview[variant] = {
      now: now.getTime(),
      r: levelingAnswer(L, fail, { ...f.snapshot, now }, `preview ${variant}`),
      later: later.getTime(),
      laterR: levelingAnswer(L, fail, { ...f.snapshot, now: later }, `preview ${variant}, later`),
      // The --social variant's one like (check-preview-social's 4162).
      liked: levelingAnswer(L, fail, { ...f.snapshot, likes: [...f.snapshot.likes, {}], now }, `preview ${variant}, with a like`),
    }
  }
  const state = { trackers: models.trackers, entriesByTracker: models.entriesByTracker, now: models.NOW }
  return {
    about:
      'leveling.js#deriveLeveling over two whole accounts. models: the trackers and entries of models-fixture.json at its `now` (no folders, challenges or follows). preview: each variant of preview-london-2026-10-18T2020.json: `r` at its `now`, `laterR` at `later` (1 March 2027, noon: the streaks are gone and the XP is the same), `liked` at `now` with one like more. An answer is as in js-leveling-stats.json.',
    stats: STATS,
    models: { now: models.NOW.getTime(), r: levelingAnswer(L, fail, state, 'models') },
    preview,
  }
}

/* ==========================================================================
   dataset.js
   ========================================================================== */

const DATASET = ['NUMERIC_FIELD_TYPES', 'MEASURE_FIELD_TYPES', 'FIELD_TYPES', 'SELECT_AT', 'slug', 'newField', 'detailOf', 'serializeFields', 'numericFieldKeys', 'fieldsToRows', 'rollupsToRows', 'isValidExpr', 'serializeRollups', 'ratingOptions', 'blankDraft', 'rowToDraft', 'draftToFields', 'missingRequired', 'fieldDisplay', 'fieldFigure', 'fieldHead', 'fieldKeyLine', 'rollupAstsFor', 'astVars', 'rowRollup', 'rowLine', 'namingField', 'bestPerField', 'bestByName', 'newestFirst', 'fieldScalesOf', 'headlineMeasure', 'measureValue', 'weeklyVolume', 'lastSession', 'tableLayout']
const FIELD_TYPE_IDS = ['number', 'text', 'choice', 'rating', 'duration', 'toggle']

const NAMES = ['Exercise', ' Sets ', 'Weight', 'Reps', 'Feel', 'Where', 'Rep Max (kg)', 'Größe', 'K\u{212a}elvin', 'İstanbul', 'ΟΔΟΣ', '!!!', 'Total load', 'a b  c', '__x__', 'Ünïcödé name', '日本語', 'e\u{301}clair', 'Sets', 'sets', 'SETS', 'x'.repeat(80), `${'y'.repeat(63)} z w`, '0', 'f2', 'Mins/day', 'tab\tbed', '\u{a0}nbsp\u{a0}', 'ﬁne', 'ǅ', 'Σίσυφος', 'ΑΣ ΑΣ', '🏋️ Lift']
const UNITS = ['', '', 'kg', ' kg ', 'min', 'km/h', '%', 'reps', '  ']
const WORDS = ['low', ' ok ', '', 'high', 'Gym', ' Home ', '  ', 'e\u{301}', 'é', 'Gym']
// What the editor may hold where a number is read with Number().
const SCALES = [0, 0, 1, 2, 3, 6, '0', '2', 9, -1, 2.9, '2.9', 'abc', '', null, true, 1e30, ' 4 ']
const BOUNDS = [1, 5, 0, 10, '0', '10', 3.7, -2.5, 'x', '', null, true, 1e30, '-0.5']

function drawDraftRow(r, id) {
  const row = { id }
  const type = r.chance(0.08) ? r.pick([undefined, '', 'hologram']) : r.pick(FIELD_TYPE_IDS)
  if (type !== undefined) row.type = type
  if (r.chance(0.9)) row.label = r.chance(0.1) ? r.pick(['', '  ']) : r.pick(NAMES)
  if (r.chance(0.5)) row.key = r.chance(0.6) ? '' : r.pick(['reps', ' weight ', 'sets', 'Odd Key', 'f1', 'f2', 'sets_2'])
  if (r.chance(0.6)) row.unit = r.pick(UNITS)
  if (r.chance(0.7)) row.scale = r.pick(SCALES)
  if (r.chance(0.6)) {
    const rating = {}
    if (r.chance(0.8)) rating.min = r.pick(BOUNDS)
    if (r.chance(0.8)) rating.max = r.pick(BOUNDS)
    if (r.chance(0.7)) rating.labels = Array.from({ length: r.int(0, 4) }, () => r.pick(WORDS))
    row.rating = rating
  }
  if (r.chance(0.6)) row.vocabulary = Array.from({ length: r.int(0, 5) }, () => r.pick(WORDS))
  if (r.chance(0.5)) row.required = r.chance(0.5)
  return row
}

// A stored field as a record may hold one: keys of the right kind, values
// of every kind where the JS reads a number or a flag.
function drawStoredField(r, key) {
  const f = {}
  if (key !== undefined) f.key = key
  if (r.chance(0.85)) f.label = r.pick(['Lift', 'Reps', 'Weight', 'Minutes', '', 'Feel', 'Done'])
  const type = r.chance(0.06) ? r.pick([undefined, '', 'hologram']) : r.pick(FIELD_TYPE_IDS)
  if (type !== undefined) f.type = type
  if (r.chance(0.5)) f.unit = r.pick(['kg', 'min', '', 'km'])
  if (r.chance(0.7)) f.scale = r.pick([0, 0, 1, 1, 2, 3, 6, 9, -1, 2.7, '2', null, true])
  if (r.chance(0.4)) f.min = r.pick([0, 1, 3, '2', 1.5, null, 'x', true])
  if (r.chance(0.4)) f.max = r.pick([5, 10, 3, '4', 4.5, null, 'x', 100])
  if (r.chance(0.4)) f.labels = Array.from({ length: r.int(0, 4) }, () => r.pick(['low', 'mid', '', 'high']))
  if (r.chance(0.3)) f.vocabulary = Array.from({ length: r.int(0, 4) }, () => r.pick(['Gym', 'Home', '', 'Park']))
  if (r.chance(0.5)) f.required = r.pick([true, false, 1, 0, 'yes', '', null])
  return f
}

// Whether detailOf's step is 10 to a whole power. For a scale with a
// fraction (2.9) it is Math.pow's answer, which the platform's pow can miss
// by one in the last digit: the Swift port is not asked.
const wholeStep = (row) => !(row.type === 'number' || row.type === 'duration') || Number.isInteger(Math.max(0, Math.min(6, Number(row.scale) || 0)))

const EXPRS = ['reps * weight', 'sets * reps * weight', ' sets * weight ', 'reps +', '', '   ', '-(reps + 2) / 2', 'nope + 1', '(reps', 'reps / 0', '1.5 * weight', '2', 'reps * (weight - 10) / sets', '$', '1.', 'reps reps', '+reps', '((((reps))))', 'weight / reps / 2']
const KEY_LISTS = [['sets', 'reps', 'weight'], ['reps', 'weight'], ['sets'], [], ['reps']]

async function schemaFixture(load, fail, more = ONCE) {
  const D = await load('src/utils/dataset.js')
  readsAll(fail, 'dataset.js', D, DATASET)
  if (D.FIELD_TYPES.map((t) => t.id).join() !== FIELD_TYPE_IDS.join()) fail('FIELD_TYPES has changed: the Swift table and this exporter list six')
  const r = random(0x2c11 + more.seed)
  const ids = () => {
    let n = 0
    return () => `id${++n}`
  }

  const slugInputs = [...NAMES, '  Rep Max (kg) ', '', null, undefined, '_', '___', 'a_b', 'A-B.C', ' 1 2 3 ', 'a\u{301}', 'Ⅻ', 'ß', 'ẞ', 'I', 'İ', 'ı', 'Ω', 'x'.repeat(64), `${'x'.repeat(64)}_y`, `${'ab '.repeat(40)}`]
  const slug = slugInputs.map((s) => [orNull(s), D.slug(s)])
  for (const [, out] of slug) if (!/^[a-z0-9_]{0,64}$/.test(out)) fail(`slug gave ${JSON.stringify(out)}`)

  // check-tracker-models' rows a to h (04 §5.16), then drawn ones.
  const bench = [
    { id: 'a', key: '', label: ' Exercise ', type: 'text' },
    { id: 'b', key: '', label: 'Sets', type: 'number', unit: '', scale: '0' },
    { id: 'c', key: '', label: 'Weight', type: 'number', unit: ' kg ', scale: 9, required: true },
    { id: 'd', key: '', label: 'Feel', type: 'rating', rating: { min: '0', max: '10', labels: [' ok ', ''] } },
    { id: 'e', key: '', label: 'Where', type: 'choice', vocabulary: [' Gym ', '', 'Home'] },
    { id: 'f', key: '', label: '', type: 'number' },
    { id: 'g', key: '', label: 'Sets', type: 'number' },
    { id: 'h', key: '', label: '!!!', type: 'toggle' },
  ]
  const tables = [bench, [], [D.newField('z1')], [{ ...D.newField('z2'), label: 'Count' }]]
  for (let i = 0; i < 50 * more.times; i++) tables.push(Array.from({ length: r.int(0, 7) }, (_, j) => drawDraftRow(r, `r${j}`)))
  const serialize = tables.map((rows) => {
    const fields = D.serializeFields(json(rows))
    const back = D.fieldsToRows(json(fields), ids())
    return { rows, fields, numeric: D.numericFieldKeys(json(rows)), back, again: D.serializeFields(json(back)), detail: rows.map((row) => (wholeStep(row) ? D.detailOf(json(row)) : null)) }
  })

  // fieldsToRows of fields as a record may hold them.
  const toRows = []
  for (let i = 0; i < 40 * more.times; i++) {
    const fields = Array.from({ length: r.int(0, 5) }, (_, j) => drawStoredField(r, r.chance(0.08) ? r.pick([undefined, '']) : r.pick(['lift', 'reps', 'weight', 'mins', 'ok', `f${j}`])))
    toRows.push({ fields, rows: D.fieldsToRows(json(fields), ids()) })
  }

  const rollupRow = (i) => {
    const row = { id: `q${i}` }
    if (r.chance(0.7)) row.key = r.pick(['', '', 'v', ' volume ', 'total'])
    if (r.chance(0.8)) row.label = r.pick(['Volume', ' Total load ', '', 'Größe', '!!!'])
    if (r.chance(0.95)) row.expr = r.pick(EXPRS)
    if (r.chance(0.4)) row.unit = r.pick(['kg', ' kg ', '', 'u'.repeat(40), `${'u'.repeat(29)} 🏋️x`, `${'é'.repeat(33)}`])
    if (r.chance(0.4)) row.scale = r.pick([0, 1, 3, 6, 9, -2, null])
    return row
  }
  const rollupTables = [
    { rows: [{ id: 'id1', key: 'v', label: 'Volume', expr: 'sets * weight' }], keys: ['sets', 'weight'] },
    { rows: [{ label: 'Bad', expr: 'sets *' }, { label: 'Nothing', expr: '' }], keys: ['sets'] },
    { rows: [{ label: 'Total load', expr: ' sets * weight ' }], keys: ['sets', 'weight'] },
    { rows: [], keys: [] },
  ]
  for (let i = 0; i < 50 * more.times; i++) rollupTables.push({ rows: Array.from({ length: r.int(0, 4) }, (_, j) => rollupRow(j)), keys: r.pick(KEY_LISTS) })
  const rollups = rollupTables.map(({ rows, keys }) => {
    const out = D.serializeRollups(json(rows), keys)
    if (LONE.test(JSON.stringify(out ?? null))) fail('a rollup unit was cut inside a surrogate pair: the Swift port drops the half (JSText.utf16Prefix)')
    return { rows, keys, out: orNull(out) }
  })

  // rollupsToRows of rollups as a record may hold them, and back.
  const storedRollups = [[{ key: 'v', label: 'Volume', expr: 'sets * weight' }], [{ key: 'volume', label: 'Volume', expr: 'sets * reps', unit: 'kg', scale: 1 }]]
  for (let i = 0; i < 40 * more.times; i++) {
    storedRollups.push(
      Array.from({ length: r.int(0, 3) }, () => {
        const def = {}
        if (r.chance(0.9)) def.key = r.pick(['v', 'volume', '', 'total'])
        if (r.chance(0.7)) def.label = r.pick(['Volume', '', 'Total'])
        if (r.chance(0.9)) def.expr = r.pick(EXPRS)
        if (r.chance(0.5)) def.unit = r.pick(['kg', '', 'km'])
        if (r.chance(0.6)) def.scale = r.pick([0, 1, 2, 6, 9, -1, 2.7, '2', 'abc', null, true, 1e30])
        return def
      }),
    )
  }
  const rollupRows = storedRollups.map((defs) => {
    const keys = r.pick(KEY_LISTS)
    const rows = D.rollupsToRows(json(defs), ids())
    return { rollups: defs, rows, keys, again: orNull(D.serializeRollups(json(rows), keys)) }
  })

  const valid = []
  for (const expr of [...EXPRS, null, undefined]) for (const keys of KEY_LISTS) valid.push([orNull(expr), keys, D.isValidExpr(expr, keys)])

  const ratingFields = [{ min: 1, max: 3, labels: ['low'] }, { min: 0, max: 100 }, {}, { min: 5, max: 1 }, { min: null, max: 2 }, { min: 1.5, max: 4, labels: ['a', 0, 'c'] }, { min: '2', max: '3' }, { labels: 'abc' }, { min: 1, max: 2, labels: ['', null, 'two'] }]
  for (let i = 0; i < 40 * more.times; i++) ratingFields.push(drawStoredField(r, 'feel'))
  const rating = ratingFields.map((f) => [f, D.ratingOptions(json(f)).map((o) => [o.id, String(o.label)])])

  const nf = D.newField('z1')
  return {
    about:
      'dataset.js, the schema half. constants: NUMERIC_FIELD_TYPES, MEASURE_FIELD_TYPES, FIELD_TYPES as [id, label, note], SELECT_AT. slug: [text or null, slug]. newField: newField("z1") and its keys in order. serialize: draft rows (`rows`; a key left out was not given), serializeFields of them (`fields`), numericFieldKeys (`numeric`), fieldsToRows of those fields with ids id1, id2, ... (`back`), serializeFields of that (`again`), and detailOf of each row (`detail`; null for a number whose scale has a fraction, where the step is Math.pow\'s to the last digit). toRows: fieldsToRows of stored fields as a record may hold them, ids id1, id2, .... rollups: draft rollup rows, the field keys, and serializeRollups (`out`, null for undefined). rollupRows: stored rollups, rollupsToRows of them (ids id1, ...), field keys, and serializeRollups of those rows (`again`). valid: [expr or null, keys, isValidExpr]. rating: [field, ratingOptions as [id, label]].',
    constants: { numeric: D.NUMERIC_FIELD_TYPES, measure: D.MEASURE_FIELD_TYPES, types: D.FIELD_TYPES.map((t) => [t.id, t.label, t.note]), selectAt: D.SELECT_AT },
    slug,
    newField: { row: nf, keys: Object.keys(nf) },
    serialize,
    toRows,
    rollups,
    rollupRows,
    valid,
    rating,
  }
}

/* ---- rows --------------------------------------------------------------------------- */

const FIELD_KEYS = ['lift', 'reps', 'weight', 'mins', 'ok', 'kind', 'note', 'rpe', 'sets']
const LIFTS = ['Squat', 'Bench', ' Press ', 'Chin-up', 'Row', '', '  ', 'squat', 'Squat']
const KINDS = ['a', 'b', 'Gym', '']
// What may stand where a cell's `value` is: read with Number(x) || 0.
const CELL_VALUES = [0, 1, 5, 8, 12, 60, 450, 700, 750, 800, 825, 1000, 123456, -5, 2.5, '5', ' 60 ', 'abc', '', true, false, 1e9]

function checkField(fail, f) {
  if (typeof f.key !== 'string') fail(`a field key of ${JSON.stringify(f.key)} is not a string: the Swift port reads the field as keyless`)
  if (inherited(f.key) || f.key === 'undefined') fail(`a field keyed ${f.key} reads another way in the JS: take it out`)
}

function drawSchema(r, fail) {
  const keys = []
  const pool = [...FIELD_KEYS]
  for (let i = r.int(0, 6); i > 0 && pool.length; i--) keys.push(pool.splice(r.int(0, pool.length - 1), 1)[0])
  // Now and then two fields share a key.
  if (keys.length > 1 && r.chance(0.08)) keys.push(keys[0])
  const fields = keys.map((key) => {
    const f = drawStoredField(r, key)
    // A dataset usually names its rows and measures something.
    if (key === 'lift' || key === 'note') f.type = r.chance(0.9) ? 'text' : f.type
    if (key === 'kind') f.type = 'choice'
    if (key === 'ok') f.type = 'toggle'
    if (['reps', 'weight', 'mins', 'sets'].includes(key) && r.chance(0.85)) f.type = r.pick(['number', 'number', 'duration'])
    if (key === 'rpe') f.type = 'rating'
    if (f.type === undefined) delete f.type
    checkField(fail, f)
    return f
  })
  const rollups = Array.from({ length: r.chance(0.5) ? 0 : r.int(1, 3) }, (_, i) => {
    const def = { key: r.pick(['volume', 'v', `r${i}`]) }
    if (r.chance(0.7)) def.label = r.pick(['Volume', 'Load', ''])
    const roll = r.next()
    if (roll < 0.55 && keys.length) def.expr = `${r.pick(keys)} ${r.pick(['*', '+', '-', '/'])} ${r.pick(keys)}`
    else if (roll < 0.7 && keys.length) def.expr = `${r.pick(keys)} * 2`
    else if (roll < 0.95) def.expr = r.pick([...EXPRS, 5, null])
    if (r.chance(0.4)) def.unit = r.pick(['kg', '', 'min'])
    if (r.chance(0.3)) def.scale = r.pick([0, 1, 2])
    return def
  })
  return { fields, rollups, keys }
}

function drawCells(r, keys) {
  const roll = r.next()
  if (roll < 0.04) return undefined
  if (roll < 0.07) return r.pick([null, '', 0, 'abc', []])
  const cells = []
  for (const key of keys) {
    if (r.chance(0.2)) continue
    const cell = { key }
    const kind = r.next()
    if (key === 'lift' || key === 'note') {
      // A text is a string: the JS trims a row's name and throws on any other.
      if (kind < 0.9) cell.text = r.pick(LIFTS)
    } else if (key === 'kind') {
      // A choice that is no string is printed as its text. Never a flag:
      // rowToDraft would hand the flag on, and the draft would hold a yes.
      if (kind < 0.85) cell.choice = r.pick(KINDS)
      else if (kind < 0.92) cell.choice = r.pick([7, 2.5])
    } else if (kind < 0.88) cell.value = r.pick(CELL_VALUES)
    else if (kind < 0.94) cell.value = null
    // A cell may hold more than its field reads.
    if (r.chance(0.05)) cell.text = 'extra'
    if (r.chance(0.05)) cell.value = r.pick(CELL_VALUES)
    cells.push(cell)
  }
  // What a row should not hold and can: a cell with no key, one keyed by a
  // number, one for a field the schema lacks, a cell twice, a scalar.
  if (r.chance(0.06)) cells.push({ value: 3 })
  if (r.chance(0.04)) cells.push({ key: 5, value: 3 })
  if (r.chance(0.06)) cells.push({ key: 'gone', value: 7 })
  if (keys.length && r.chance(0.08)) cells.push({ key: r.pick(keys), value: r.pick(CELL_VALUES), text: 'again', choice: 'again' })
  if (r.chance(0.04)) cells.push(r.pick([5, 'cell', true]))
  return cells
}

function drawRows(r, fail, keys, { now = new Date(2026, 8, 19, 14, 32), n = r.int(0, 12), span = 20 } = {}) {
  const out = []
  for (let i = 0; i < n; i++) {
    const v = {}
    const back = r.int(0, span)
    const d = new Date(now)
    d.setDate(d.getDate() - back)
    const roll = r.next()
    if (roll < 0.88) v.date = keyOf(d)
    else if (roll < 0.92) v.date = r.pick(['', null])
    else if (roll < 0.95) v.date = r.pick(JUNK_DAYS)
    if (r.chance(0.9)) {
      d.setHours(r.int(6, 22), r.int(0, 59), 0, 0)
      v.createdAt = r.chance(0.04) ? r.pick([5, '']) : d.toISOString()
    }
    const cells = drawCells(r, keys)
    if (cells !== undefined) v.fields = cells
    checkDay(fail, v.date)
    out.push({ rkey: `r${String(i).padStart(2, '0')}`, value: v })
  }
  return out
}

// A typed draft for a schema: what the composer may hold for each field.
const TYPED = ['', '  ', '5', ' 5 ', '82.5', '-3', '1e3', '0x10', '1,5', 'abc', '.5', '5.', '-0', '0', '12abc', '\u{a0}5\u{a0}', '1.005', '2.675', '99999999']
function drawDraft(r, fields) {
  const draft = {}
  for (const f of fields) {
    if (r.chance(0.15)) continue
    if (f.type === 'toggle') draft[f.key] = r.pick([true, false, 'yes', ''])
    else if (f.type === 'text') draft[f.key] = r.pick([' Squat ', '', '  ', 'Bench', true, false])
    else if (f.type === 'choice') draft[f.key] = r.pick(['a', '', ' b '])
    else draft[f.key] = r.pick([...TYPED, true, false])
  }
  // Two fields may share a key, so a choice field can meet another field's
  // flag: the JS would write it as the choice, and the port is not asked.
  for (const f of fields) if (f.type === 'choice' && typeof draft[f.key] === 'boolean') draft[f.key] = draft[f.key] ? 'a' : ''
  return draft
}

// The cells of a row by key, as rowLine and rowToDraft file them.
const cellsByKey = (entry) => {
  const byKey = {}
  for (const fv of entry?.value?.fields || []) byKey[fv.key] = fv
  return byKey
}

// A headline measure without its tree. A field's scale is given as scale.js
// reads it: a million at that scale.
function measureRow(S, measure) {
  if (!measure) return null
  const row = { kind: measure.kind, key: measure.key, label: String(measure.label), unit: String(measure.unit) }
  if (measure.kind === 'field') row.million = S.fromStored(1e6, measure.scale)
  return row
}

// Everything dataset.js answers about one schema and its rows.
function datasetAnswers(D, S, fail, fields, rollups, entries, { wordsOnly = false } = {}) {
  for (const f of fields) checkField(fail, f)
  for (const e of entries) {
    checkDay(fail, e.value?.date)
    if (Array.isArray(e.value?.fields)) for (const fv of e.value.fields) if (fv === null) fail('a null among a row\'s cells: the JS throws on it')
  }
  const F = json(fields)
  const R = json(rollups)
  const E = json(entries)
  const scales = D.fieldScalesOf(F)
  const asts = D.rollupAstsFor(R, Object.keys(scales))
  const measure = D.headlineMeasure(F, R)
  const fieldMeasure = D.headlineMeasure(F, [])
  const words = {
    rows: E.map((entry) => {
      const byKey = cellsByKey(entry)
      return {
        display: F.map((f) => String(D.fieldDisplay(f, byKey[f.key]))),
        figure: F.map((f) => String(D.fieldFigure(f, byKey[f.key]))),
        line: D.rowLine(F, entry),
        skip: D.rowLine(F, entry, { skipKey: F[0]?.key ?? null }),
      }
    }),
    bestPerField: D.bestPerField(F, E),
    bestByName: [3, 0, 1, 10, -1].map((limit) => D.bestByName(F, E, { limit })),
  }
  if (wordsOnly) return words
  const index = (f) => (f ? F.indexOf(f) : null)
  const layout = (m) => {
    const t = D.tableLayout(F, m)
    return [index(t.namer), t.cols.map(index), t.asTable]
  }
  const last = D.lastSession(E)
  return {
    ...words,
    blank: D.blankDraft(F),
    head: F.map((f) => D.fieldHead(f)),
    keyLine: F.map((f) => D.fieldKeyLine(f)),
    naming: index(D.namingField(F)),
    // Each field's scale as scale.js reads it: a million at that scale.
    scales: Object.fromEntries(Object.keys(scales).map((k) => [k, S.fromStored(1e6, scales[k])])),
    vars: asts.map((a) => (a.ast ? D.astVars(a.ast) : null)),
    measure: measureRow(S, measure),
    fieldMeasure: measureRow(S, fieldMeasure),
    layout: [layout(measure), layout(null)],
    newest: D.newestFirst(E).map((e) => E.indexOf(e)),
    last: [last.date, last.rows.map((e) => E.indexOf(e))],
    more: E.map((entry) => {
      // A draft value is a flag or text. Where the JS hands a cell's own
      // value on (a choice that is a number), the row holds its text.
      const draft = Object.fromEntries(Object.entries(D.rowToDraft(F, entry)).map(([k, v]) => [k, typeof v === 'boolean' ? v : String(v)]))
      return {
        draft,
        rollup: asts.map((a) => num(D.rowRollup(entry, a.ast, scales))),
        value: num(D.measureValue(measure, entry, scales)),
        fieldValue: num(D.measureValue(fieldMeasure, entry, scales)),
      }
    }),
  }
}

// Schemas a draw seldom gives: two names with one best, a name whose best
// comes twice, a field that shares the naming field's key, and no rows.
function namedSchemas() {
  const row = (rkey, date, cells) => ({ rkey, value: { date, createdAt: `${date}T12:00:00.000Z`, fields: cells } })
  const lift = (name, kg) => [{ key: 'lift', text: name }, { key: 'weight', value: kg }]
  const fields = [{ key: 'lift', label: 'Lift', type: 'text' }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 0 }]
  return [
    {
      fields,
      rollups: [],
      entries: [row('a', '2026-09-10', lift('Press', 50)), row('b', '2026-09-11', lift('Bench', 50)), row('c', '2026-09-12', lift('Press', 50)), row('d', '2026-09-13', lift('Squat', 70)), row('e', '2026-09-14', lift('Row', 50)), row('f', '2026-09-09', lift('Curl', 50))],
    },
    {
      fields: [...fields.slice(0, 1), { key: 'reps', label: 'Reps', type: 'number' }, { key: 'lift', label: 'Load', type: 'number', unit: 'kg' }, { label: 'No key', type: 'text', key: '' }],
      rollups: [{ key: 'v', expr: 'reps * 2' }],
      entries: [row('a', '2026-09-10', [{ key: 'lift', text: 'Press', value: 5 }, { key: 'reps', value: 3 }, { key: '', text: 'x' }])],
    },
    { fields, rollups: [{ key: 'v', label: 'Twice', expr: 'weight * 2', unit: 'kg' }], entries: [] },
  ]
}

// A typed figure the port is asked about: one JSON can hold once stored.
function checkDraft(fail, fields, draft, cells) {
  for (const f of fields) {
    const v = draft[f.key]
    if (f.type === 'choice' && typeof v === 'boolean') fail('a flag in a choice field: the JS writes `true`, the Swift port nothing')
  }
  for (const c of cells) if ('value' in c && !Number.isSafeInteger(c.value)) fail(`a draft stores ${c.value}: take the figure out`)
}

async function rowsFixture(load, fail, more = ONCE, { wordsOnly = false, locale = 'en_US' } = {}) {
  const D = await load('src/utils/dataset.js')
  const S = await load('src/utils/scale.js')
  const r = random(0x2c12 + more.seed)
  const cases = []
  const schemas = namedSchemas()
  for (let i = 0; i < 60 * more.times; i++) {
    const { fields, rollups, keys } = drawSchema(r, fail)
    schemas.push({ fields, rollups, entries: drawRows(r, fail, keys) })
  }
  for (const { fields, rollups, entries } of schemas) {
    const a = datasetAnswers(D, S, fail, fields, rollups, entries, { wordsOnly })
    // The en-GB file holds the answers alone: its schemas and rows are the en-US file's.
    const row = wordsOnly ? { a } : { f: fields, r: rollups, e: entries, a }
    // The composer: typed drafts, what they write and what they leave
    // empty. Drawn for the en-GB file too, so both hold the same schemas.
    const drafts = Array.from({ length: 3 }, () => {
      const draft = drawDraft(r, fields)
      // -0 (a typed "-0") as JSON writes it into the record: 0.
      const cells = D.draftToFields(json(fields), draft).map((c) => (Object.is(c.value, -0) ? { ...c, value: 0 } : c))
      checkDraft(fail, fields, draft, cells)
      return { draft, cells, missing: D.missingRequired(json(fields), draft).map((m) => [m.key, String(m.label)]) }
    })
    if (!wordsOnly) row.drafts = drafts
    cases.push(row)
  }
  const about = wordsOnly
    ? 'dataset.js, what prints a number or a date, in en-GB: for each case of js-dataset-rows.json, in its order, `a` with rows (display, figure, line, skip), bestPerField and bestByName alone. The schemas and the rows are in that file.'
    : 'dataset.js, the row half, in en-US. A case: `f`, the fields as the record holds them; `r`, the rollups; `e`, the entries as { rkey, value }; `a`, the answers. a.rows, one per entry: display and figure, fieldDisplay and fieldFigure of each field with the row\'s last cell of that key; line, rowLine; skip, rowLine without the first field\'s key. a.bestPerField; a.bestByName for the limits 3, 0, 1, 10 and -1. a.blank, blankDraft. a.head and a.keyLine, fieldHead and fieldKeyLine of each field. a.naming, the place of namingField or null. a.scales, by field key: a million at the field\'s scale, as scale.js reads fieldScalesOf. a.vars, for each rollup: astVars of its tree, or null where it does not parse against the fields\' keys. a.measure, headlineMeasure without its tree (a field\'s scale as `million`, a million at that scale); a.fieldMeasure, the same with no rollups. a.layout, tableLayout with the measure and with none, each as [the namer\'s place or null, the columns\' places, asTable]. a.newest, newestFirst as places in `e`. a.last, lastSession as [date or null, places]. a.more, one per entry: draft, rowToDraft (a value that is not a flag as its text); rollup, rowRollup for each rollup (null where it has none); value, measureValue of the measure; fieldValue, of the field measure. drafts: typed drafts, draftToFields of each (`cells`), and missingRequired as [key, label]. A number is itself when whole, else the 16 hex digits of its bits.'
  return { about, zone: 'Europe/London', locale, cases }
}

/* ---- a week's volume ------------------------------------------------------------------- */

const VOLUME_ZONES = [
  { name: 'london', zone: 'Europe/London' },
  { name: 'santiago', zone: 'America/Santiago' }, // the clocks skip midnight
]

async function volumeFixture(load, fail, { zone }, more = ONCE) {
  const D = await load('src/utils/dataset.js')
  const dates = await load('src/utils/dates.js')
  const r = random(0x2c13 + more.seed)
  const weekOf = (d) => dates.weekWindow(d, d).cols.map((c) => c.key)
  const from = (d, n) => Array.from({ length: n }, (_, i) => keyOf(new Date(d.getFullYear(), d.getMonth(), d.getDate() + i)))
  // Weeks at the zone's changes of clocks in 2026, and away from them.
  const anchors = zone === 'America/Santiago'
    ? [new Date(2026, 8, 6, 12), new Date(2026, 8, 9, 12), new Date(2026, 8, 14, 12), new Date(2026, 3, 5, 12), new Date(2026, 3, 8, 12), new Date(2026, 5, 10, 12)]
    : [new Date(2026, 2, 29, 12), new Date(2026, 3, 1, 12), new Date(2026, 9, 25, 12), new Date(2026, 9, 28, 12), new Date(2026, 8, 19, 14, 32), new Date(2026, 0, 1, 9)]
  const cases = []
  for (const anchor of anchors) {
    for (let i = 0; i < 4 * more.times; i++) {
      const fields = [
        { key: 'lift', type: 'text' },
        { key: 'reps', type: 'number', scale: r.pick([0, 0, 1]) },
        { key: 'weight', type: 'number', unit: 'kg', scale: r.pick([0, 1, 2]) },
      ]
      const rollups = r.chance(0.6) ? [{ key: 'volume', label: 'Volume', expr: r.pick(['reps * weight', 'reps + weight', 'weight / reps']) }] : []
      const entries = drawRows(r, fail, ['lift', 'reps', 'weight'], { now: new Date(anchor.getFullYear(), anchor.getMonth(), anchor.getDate() + 7), n: r.int(4, 18), span: 21 })
      const F = json(fields)
      const scales = D.fieldScalesOf(F)
      const measure = r.chance(0.1) ? null : D.headlineMeasure(F, json(rollups))
      const weeks = [weekOf(anchor), from(anchor, 7), from(anchor, 1), [], r.pick([['junk', keyOf(anchor)], [keyOf(anchor), 'junk'], from(anchor, 3).reverse()])]
      for (const week of weeks) for (const k of week) checkKey(fail, k)
      cases.push({
        f: fields,
        r: rollups,
        e: entries,
        measured: measure !== null,
        weeks: weeks.map((week) => {
          const v = D.weeklyVolume(json(entries), week, measure, scales)
          return [week, v ? { rows: v.rows.map((x) => [x.date, num(x.value), num(x.pct)]), total: num(v.total), prev: num(v.prev) } : null]
        }),
      })
    }
  }
  // What a day adds up to when a row's value is no finite number (text that
  // reads as an infinity): the sum starts again from 0 once it is NaN.
  {
    const fields = [{ key: 'n', type: 'number' }]
    const row = (rkey, date, value) => ({ rkey, value: { date, fields: [{ key: 'n', value }] } })
    const day = keyOf(anchors[0])
    const next = keyOf(new Date(anchors[0].getFullYear(), anchors[0].getMonth(), anchors[0].getDate() + 1))
    const entries = [row('a', day, 'Infinity'), row('b', day, '-Infinity'), row('c', day, 7), row('d', next, 'Infinity'), row('e', next, '-Infinity'), row('f', next, 'Infinity')]
    const measure = D.headlineMeasure(json(fields), [])
    const weeks = [[day], [next], [day, next]]
    cases.push({
      f: fields,
      r: [],
      e: entries,
      measured: true,
      weeks: weeks.map((week) => {
        const v = D.weeklyVolume(json(entries), week, measure, D.fieldScalesOf(json(fields)))
        return [week, v ? { rows: v.rows.map((x) => [x.date, num(x.value), num(x.pct)]), total: num(v.total), prev: num(v.prev) } : null]
      }),
    })
  }
  if (!cases.some((c) => c.weeks.some(([, v]) => v && v.prev !== 0))) fail('no week has a week before it')
  return {
    about:
      'dataset.js#weeklyVolume. A case: `f`, `r` and `e` as in js-dataset-rows.json; `measured`, false when the measure handed over is null, else it is headlineMeasure(f, r); weeks: [the week\'s day keys, the answer or null], the answer as { rows: [date, value, pct], total, prev }. The first week of a case is the Monday-to-Sunday week of a day; the rest start on that day (seven days, one day, none) or hold a key that is no day. A number is itself when whole, else the 16 hex digits of its bits.',
    zone,
    cases,
  }
}

async function datasetAccounts(load, fail) {
  const D = await load('src/utils/dataset.js')
  const S = await load('src/utils/scale.js')
  const dates = await load('src/utils/dates.js')
  const models = await load('ios/Tools/models-fixture.mjs')
  const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
  const answer = (trackers, entriesByTracker, now) => {
    const out = {}
    for (const t of trackers.filter((x) => x.substrate === 'dataset')) {
      const fields = t.value.fields || []
      const rollups = t.value.rollups || []
      const entries = entriesByTracker[t.uri] || []
      const week = dates.weekWindow(now, now).cols.map((c) => c.key)
      const measure = D.headlineMeasure(fields, rollups)
      const v = D.weeklyVolume(entries, week, measure, D.fieldScalesOf(fields))
      out[t.uri] = {
        ...datasetAnswers(D, S, fail, fields, rollups, entries),
        week,
        volume: v ? { rows: v.rows.map((x) => [x.date, num(x.value), num(x.pct)]), total: num(v.total), prev: num(v.prev) } : null,
        // Each row typed back: rowToDraft, then draftToFields of it.
        typed: entries.map((e) => D.draftToFields(fields, D.rowToDraft(fields, e))),
      }
    }
    return out
  }
  const f = buildFixture(PREVIEW_DID, new Date('2026-10-18T20:20'), { variant: 'artboard' })
  return {
    about:
      'dataset.js over the dataset trackers of two whole accounts, by tracker URI: models-fixture.json at its `now`, and the `artboard` variant of preview-london-2026-10-18T2020.json at its `now`. An answer is `a` of js-dataset-rows.json, with `week` (the Monday-to-Sunday week of `now`), `volume` (weeklyVolume of that week, as in js-dataset-volume-london.json) and `typed` (for each row, draftToFields of rowToDraft of it).',
    models: { now: models.NOW.getTime(), trackers: answer(models.trackers, models.entriesByTracker, models.NOW) },
    preview: { now: new Date(f.now).getTime(), trackers: answer(f.snapshot.trackers, f.snapshot.entriesByTracker, new Date(f.now)) },
  }
}

/* ==========================================================================
   journal.js
   ========================================================================== */

const JOURNAL = ['JOURNAL_LIMITS', 'JOURNAL_PAGE', 'newestEntries', 'dayHeading', 'photosOf', 'entryName', 'journalItem', 'journalDays', 'photoLabel', 'photoName', 'stepPhoto', 'keptPhotos', 'photoRoom', 'imagesForEdit', 'composerBlocker', 'choiceOptions', 'SPACE_PHOTOS', 'deleteEntryWords', 'savedWords']

const blob = (cid) => ({ $type: 'blob', ref: { $link: cid }, mimeType: 'image/jpeg', size: 10 })
const img = (cid, alt) => ({ image: blob(cid), ...(alt === undefined ? {} : { alt }) })
// What may stand among an entry's `images`: only an object with a truthy
// `image` is a photo.
const IMAGE_ITEMS = () => [img('a', 'one'), img('b', 'two'), img('c'), img('d', ' Beans '), img('e', ''), { alt: 'no blob' }, { image: null }, { image: '' }, { image: 0 }, { image: 'bafy-as-text' }, { image: {} }, { image: [] }, null, 5, 'photo', true, [], {}]

const TITLES_J = [undefined, '', '  Bean rows ', 'Bean rows', 'Rain', '  ', 'e\u{301}', 'A “quoted” title', 5, 0, true]
const CHOICES_J = [undefined, '', 'Rain', ' Cloudy ', 'Clear', '  ', 7]
const TIMES_J = [undefined, '', '20:47', '07:00', '00:00']
const DAYS_J = [undefined, '', 'Today', 'Yesterday', 'today', 'TODAY', 'Tuesday 13 October', 'Thursday, October 15', 'Wednesday, 31 December 2025', ' ']

async function composerFixture(load, fail, more = ONCE) {
  const J = await load('src/utils/journal.js')
  readsAll(fail, 'journal.js', J, JOURNAL)
  const r = random(0x2c21 + more.seed)

  // The order of entries: ties on the day, on the time and on the key.
  const newest = []
  const stamps = ['2026-10-18T08:00:00.000Z', '2026-10-18T21:00:00.000Z', '2026-10-17T21:00:00.000Z', '2026-10-18T21:00:00.000+01:00', '', undefined, 5, 'soon']
  for (let i = 0; i < 30 * more.times; i++) {
    const list = Array.from({ length: r.int(0, 9) }, () => {
      const value = {}
      const roll = r.next()
      if (roll < 0.8) value.date = r.pick(['2026-10-18', '2026-10-18', '2026-10-17', '2026-10-15', '2025-12-31', '2026-10-2', 'junk'])
      else if (roll < 0.9) value.date = r.pick(['', null])
      const at = r.pick(stamps)
      if (at !== undefined) value.createdAt = at
      checkKey(fail, value.date)
      return { rkey: r.pick(['a', 'b', 'c', 'd', '3lxyz', '3lxyy', 'A', 'é', 'e\u{301}', '']), value }
    })
    // Which entries came back, by place in the list.
    const E = json(list)
    newest.push({ e: list, order: J.newestEntries(E).map((e) => E.indexOf(e)) })
  }

  const photos = []
  for (let i = 0; i < 30 * more.times; i++) {
    const roll = r.next()
    const pool = IMAGE_ITEMS()
    const images = roll < 0.06 ? undefined : roll < 0.12 ? r.pick([null, 'abc', {}, 5]) : Array.from({ length: r.int(0, 6) }, () => r.pick(pool))
    const value = { date: '2026-10-18', note: 'x' }
    if (images !== undefined) value.images = images
    const entry = { rkey: 'e', value }
    const own = J.photosOf(json(entry))
    const edits = []
    for (let j = 0; j < 5; j++) {
      const removed = r.chance(0.4) ? [] : Array.from({ length: r.int(1, 4) }, () => r.int(-1, 5))
      const uploaded = r.chance(0.4) ? [] : Array.from({ length: r.int(1, 4) }, (_, k) => img(`new${k}`, r.chance(0.5) ? `alt ${k}` : undefined))
      const kept = J.keptPhotos(json(entry), removed)
      const out = J.imagesForEdit(json(entry), removed, uploaded)
      edits.push({ removed, uploaded, kept, room: J.photoRoom(kept), out: orNull(out) })
    }
    photos.push({ value, own, edits })
  }
  photos.push({ value: {}, own: J.photosOf({ value: {} }), edits: [{ removed: [], uploaded: [img('z')], kept: [], room: 4, out: J.imagesForEdit({ value: {} }, [], [img('z')]) }] })
  // More photos than an entry may hold (another app's record): no room, and an edit writes four.
  const six = { rkey: 'e', value: { images: ['a', 'b', 'c', 'd', 'e', 'f'].map((cid) => img(cid, cid)) } }
  photos.push({
    value: six.value,
    own: J.photosOf(json(six)),
    edits: [[], [0], [0, 1, 2]].map((removed) => {
      const kept = J.keptPhotos(json(six), removed)
      return { removed, uploaded: [img('z')], kept, room: J.photoRoom(kept), out: orNull(J.imagesForEdit(json(six), removed, [img('z')])) }
    }),
  })

  const names = []
  const name = (title, choice, time, day) => {
    const given = {}
    if (title !== undefined) given.title = title
    if (choice !== undefined) given.choice = choice
    if (time !== undefined) given.time = time
    // The Swift entryName takes strings: a title or a choice of another
    // kind is given as the text JS makes of it (String(x || '')).
    names.push([title === undefined ? null : String(title || ''), choice === undefined ? null : String(choice || ''), orNull(time), orNull(day), J.entryName(given, day)])
  }
  name('Bean rows', 'Rain', '20:47', 'Tuesday 13 October')
  name(' ', ' Rain ', '07:00', 'Today')
  name(undefined, undefined, undefined, 'Yesterday')
  name(undefined, undefined, '07:00', '')
  for (let i = 0; i < 80 * more.times; i++) name(r.pick(TITLES_J), r.pick(CHOICES_J), r.pick(TIMES_J), r.pick(DAYS_J))

  const counts = [-1, 0, 1, 2, 3, 4, 10]
  const labels = []
  for (const i of [-1, 0, 1, 2, 3, 9]) for (const n of counts) labels.push([i, n, J.photoLabel(i, n)])
  const alts = [undefined, null, {}, { alt: ' Beans ' }, { alt: '' }, { alt: '  ' }, { alt: 5 }, { alt: 0 }, { alt: 'A “photo”' }, img('a', 'one'), img('a')]
  const photoNames = []
  for (const image of alts) for (const [i, n] of [[0, 1], [1, 2], [0, 3], [2, 3]]) photoNames.push([orNull(image), i, n, J.photoName(image, i, n)])
  const steps = []
  for (const i of [-3, -1, 0, 1, 2, 3, 7]) for (const n of [-1, 0, 1, 3, 4]) for (const dir of [-5, -1, 0, 1, 2]) steps.push([i, n, dir, J.stepPhoto(i, n, dir)])

  const texts = [undefined, '', '  ', 'x', ' words ', '\u{a0}', '\n']
  const blockers = []
  for (const kind of ['note', 'composer', 'choice', '', 'Choice', 'form']) {
    for (const text of texts) {
      for (const choice of [undefined, '', 'Rain', '  ']) {
        const given = {}
        if (text !== undefined) given.text = text
        if (choice !== undefined) given.choice = choice
        blockers.push([kind, orNull(text), orNull(choice), J.composerBlocker(kind, given)])
      }
    }
  }
  blockers.push(['choice', null, null, J.composerBlocker('choice', {})], ['note', null, null, J.composerBlocker('note')])

  const vocabularies = [[' Clear', 'Rain', 'Rain', '', 'Fog'], ['Clear'], [], ['é', 'Clear'], ['é', 'e\u{301}', ' é '], ['a', 'A', ' a', 'a '], ['  ', ''], ['Sleet', 'Clear', 'Sleet']]
  const options = []
  for (const vocabulary of vocabularies) for (const current of [undefined, '', 'Sleet', 'Clear', ' Clear', 'é', 'e\u{301}', 'a']) options.push([vocabulary, orNull(current), current === undefined ? J.choiceOptions(vocabulary) : J.choiceOptions(vocabulary, current)])

  const deletes = []
  for (const title of ['Bean rows', '', ' Bean rows ', 'A “quoted” title']) for (const n of [0, 1, 2, 4]) {
    const w = J.deleteEntryWords({ title, photos: Array.from({ length: n }, (_, k) => img(`p${k}`)) })
    deletes.push([title, n, w.title, w.text])
  }
  const saved = []
  for (const name of [undefined, null, '', 'Garden log', ' Sky ']) for (const edit of [undefined, false, true]) saved.push([orNull(name), orNull(edit), edit === undefined ? J.savedWords(name) : J.savedWords(name, { edit })])

  return {
    about:
      'journal.js, the half no zone can change. limits, page, spacePhotos: the constants. newest: entries as { rkey, value } and newestEntries of them as places in the list. photos: an entry\'s value, photosOf of it (`own`), and edits: the places removed, the photos uploaded, keptPhotos (`kept`), photoRoom of those (`room`) and imagesForEdit (`out`, null for undefined). names: [title, choice, time, day, entryName], null for an argument not given; a title or a choice the JS was handed as something other than a string is written as the text it makes of it. labels: [index, count, photoLabel]. photoNames: [image or null, index, count, photoName]. steps: [index, count, dir, stepPhoto]. blockers: [kind, text, choice, composerBlocker]. options: [vocabulary, current or null, choiceOptions]. deletes: [title, the number of photos, the confirm\'s title, its text]. saved: [name or null, edit or null, savedWords].',
    limits: { ...J.JOURNAL_LIMITS },
    page: J.JOURNAL_PAGE,
    spacePhotos: J.SPACE_PHOTOS,
    newest,
    photos,
    names,
    labels,
    photoNames,
    steps,
    blockers,
    options,
    deletes,
    saved,
  }
}

/* ---- days, by zone and locale ------------------------------------------------------------ */

const DAY_FILES = [
  { name: 'london', zone: 'Europe/London', locale: 'en_US' },
  { name: 'gb', zone: 'Europe/London', locale: 'en_GB' },
  { name: 'santiago', zone: 'America/Santiago', locale: 'en_US' },
  { name: 'utc', zone: 'UTC', locale: 'en_US' },
]

function itemRow(i) {
  return { id: i.id, rkey: i.rkey, date: orNull(i.date), time: i.time, title: i.title, text: i.text, choice: i.choice, photos: i.photos.length, name: i.name }
}

function pageRow(E, page) {
  return {
    days: page.days.map((d) => [d.date, d.heading, d.items.map((i) => E.indexOf(i.entry)), d.items.map((i) => i.name)]),
    shown: page.shown,
    total: page.total,
    more: page.more,
  }
}

function drawNote(r, fail, now, i) {
  const value = { value: 1 }
  const d = new Date(now)
  d.setDate(d.getDate() - r.pick([0, 0, 0, 1, 1, 2, 3, 5, 8, 40, 300, 400]))
  const roll = r.next()
  if (roll < 0.9) value.date = keyOf(d)
  else if (roll < 0.94) value.date = r.pick(['', null])
  else if (roll < 0.97) value.date = r.pick(JUNK_KEYS)
  d.setHours(r.int(0, 23), r.int(0, 59), r.int(0, 59), 0)
  const stamp = r.next()
  if (stamp < 0.7) value.createdAt = d.toISOString()
  else if (stamp < 0.78) value.createdAt = `${keyOf(d)}T${two(d.getHours())}:${two(d.getMinutes())}`
  else if (stamp < 0.84) value.createdAt = `${keyOf(d)}T${two(d.getHours())}:${two(d.getMinutes())}:00+05:30`
  else if (stamp < 0.88) value.createdAt = keyOf(d)
  else if (stamp < 0.93) value.createdAt = r.pick(['', 'soon', 'not a time'])
  const title = r.pick(TITLES_J)
  if (title !== undefined) value.title = title
  const choice = r.pick(CHOICES_J)
  if (choice !== undefined) value.choice = choice
  if (r.chance(0.85)) value.note = r.pick(['words', 'Dry at last.', '', '  two\nlines ', 5, 0])
  if (r.chance(0.3)) value.images = Array.from({ length: r.int(0, 4) }, () => r.pick(IMAGE_ITEMS()))
  checkKey(fail, value.date)
  checkStamp(fail, value.createdAt)
  return { rkey: r.chance(0.05) ? '' : `n${String(i).padStart(3, '0')}`, value }
}

async function daysFixture(load, fail, { name, zone, locale }, more = ONCE) {
  const J = await load('src/utils/journal.js')
  const r = random(0x2c22 + more.seed)
  const NOW = new Date(2026, 9, 18, 20, 20)
  const moments = [NOW, new Date(2026, 10, 1, 9), new Date(2026, 0, 1, 0, 30), new Date(2026, 2, 29, 12), new Date(2026, 9, 25, 0, 30), new Date(2026, 8, 6, 12), new Date(2027, 0, 1, 23, 59)]

  const keys = [undefined, null, '', '2026-10-18', '2026-10-17', '2026-10-15', '2025-12-31', '2026-10-31', '2026-01-01', '2025-01-01', '2027-01-01', '2026-02-29', '2026-02-31', '2024-02-29', '2026-09-06', '2026-03-29', 'junk', '2026-1-5', '20261018', '1999-12-31', '2026-12-31', '2026-10-19', '2026-11-01']
  const headings = []
  for (const now of moments) {
    const near = [-1, 0, 1, 2].map((back) => keyOf(new Date(now.getFullYear(), now.getMonth(), now.getDate() - back)))
    for (const key of [...keys, ...near]) {
      checkKey(fail, key)
      headings.push([orNull(key), now.getTime(), J.dayHeading(key, now)])
    }
  }

  const items = []
  for (let i = 0; i < 40 * more.times; i++) {
    const entry = drawNote(r, fail, NOW, i)
    const day = r.pick([undefined, '', 'Today', 'Yesterday', 'Thursday 15 October'])
    items.push({ e: entry, day: orNull(day), r: itemRow(day === undefined ? J.journalItem(json(entry)) : J.journalItem(json(entry), { day })) })
  }

  const pages = []
  const page = (entries, now, limit) => {
    const E = json(entries)
    const row = { e: entries, now: now.getTime(), limit: orNull(limit), r: pageRow(E, limit === undefined ? J.journalDays(E, { now }) : J.journalDays(E, { now, limit })) }
    pages.push(row)
  }
  // check-journalboard's thirty notes, two a day, and its same time on two days.
  const ago = (n, h = 20, m = 0) => new Date(NOW.getFullYear(), NOW.getMonth(), NOW.getDate() - n, h, m)
  const note = (rkey, n, h, text, extra = {}) => ({ rkey, value: { date: keyOf(ago(n)), createdAt: ago(n, h).toISOString(), value: 1, note: text, ...extra } })
  const thirty = Array.from({ length: 30 }, (_, i) => note(`r${String(i).padStart(2, '0')}`, Math.floor(i / 2), 10 + (i % 2), `n${i}`))
  page(thirty, NOW, J.JOURNAL_PAGE)
  page(thirty, NOW, undefined)
  page([note('a', 0, 7, '', { choice: 'Cloudy' }), note('b', 1, 7, '', { choice: 'Cloudy' }), note('c', 3, 7, 'x'), note('d', 4, 7, 'y')], NOW, undefined)
  for (let i = 0; i < 20 * more.times; i++) {
    const now = r.pick(moments)
    page(Array.from({ length: r.int(0, 14) }, (_, j) => drawNote(r, fail, now, j)), now, r.pick([undefined, undefined, 25, 0, 3, 1, -2, 100]))
  }

  const out = {
    about:
      `journal.js in ${zone}, ${locale.replace('_', '-')}. headings: [day key or null, now, dayHeading]. items: an entry as { rkey, value }, the day handed over (null for none) and journalItem as { id, rkey, date, time, title, text, choice, photos (how many), name }. pages: entries, now, the limit (null for none) and journalDays as { days: [date, heading, the places of its entries in \`e\`, their names], shown, total, more }. A moment is whole milliseconds since 1970. The first three pages are check-journalboard's.`,
    zone,
    locale,
    headings,
    items,
    pages,
  }

  // Two whole accounts' journals: the bench's in London, the preview
  // harness's `journal` variant where the benches read it, in UTC.
  if (name === 'london') {
    const models = await load('ios/Tools/models-fixture.mjs')
    out.account = { name: 'models', now: models.NOW.getTime(), trackers: accountJournals(J, models.trackers, models.entriesByTracker, models.NOW) }
  }
  if (name === 'utc') {
    const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
    const f = buildFixture(PREVIEW_DID, new Date('2026-10-18T20:20'), { variant: 'journal' })
    out.account = { name: 'preview journal', now: new Date(f.now).getTime(), trackers: accountJournals(J, f.snapshot.trackers, f.snapshot.entriesByTracker, new Date(f.now)) }
  }
  return out
}

// journalDays of each list tracker of an account, by URI, whole and paged.
function accountJournals(J, trackers, entriesByTracker, now) {
  const out = {}
  for (const t of trackers.filter((x) => x.substrate === 'list')) {
    const E = entriesByTracker[t.uri] || []
    out[t.uri] = { all: pageRow(E, J.journalDays(E, { now })), paged: pageRow(E, J.journalDays(E, { now, limit: 5 })), items: J.journalDays(E, { now }).days.flatMap((d) => d.items.map(itemRow)) }
  }
  return out
}

/* ---- registration -------------------------------------------------------------------- */

const LONDON_ZONE = 'Europe/London'
const FIXTURES = {
  'js-leveling-curve': { run: (load, fail, more) => curveFixture(load, fail, more) },
  'js-leveling-words-de': { run: (load, fail, more) => wordsFixture(load, fail, more), locale: 'de_DE' },
  'js-leveling-stats': { run: (load, fail, more) => statsFixture(load, fail, more), depth: 2 },
  'js-leveling-accounts': { run: (load, fail) => levelingAccounts(load, fail), depth: 3 },
  'js-dataset-schema': { run: (load, fail, more) => schemaFixture(load, fail, more) },
  'js-dataset-rows': { run: (load, fail, more) => rowsFixture(load, fail, more) },
  'js-dataset-rows-gb': { run: (load, fail, more) => rowsFixture(load, fail, more, { wordsOnly: true, locale: 'en_GB' }), locale: 'en_GB' },
  'js-dataset-accounts': { run: (load, fail) => datasetAccounts(load, fail), depth: 4 },
  'js-journal-composer': { run: (load, fail, more) => composerFixture(load, fail, more) },
}
for (const z of VOLUME_ZONES) FIXTURES[`js-dataset-volume-${z.name}`] = { run: (load, fail, more) => volumeFixture(load, fail, z, more), zone: z.zone }
for (const d of DAY_FILES) FIXTURES[`js-journal-days-${d.name}`] = { run: (load, fail, more) => daysFixture(load, fail, d, more), zone: d.zone, locale: d.locale }

export default function register({ fixture, load, fail }) {
  for (const [name, { run, zone = LONDON_ZONE, locale = 'en_US', depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone, locale, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the four Swift suites with
 * TRACKERKIT_LEVELING_DATASET_FIXTURES naming that folder
 * (JSLevelingDatasetFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run each with the TZ and LC_ALL its file is written in (`zoneOf`,
 * `localeOf`), as the tool runs this module. `load` is import() of a path
 * from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = (name) => FIXTURES[name].zone || LONDON_ZONE
export const localeOf = (name) => FIXTURES[name].locale || 'en_US'
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}

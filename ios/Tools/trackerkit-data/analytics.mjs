// F-analytics (04 §2.7, §2.8, §5.9, §5.10; build unit 2b): what the web's own
// metrics.js and analytics.js answer, for the Swift ports in Util/Metrics
// and Util/Analytics (Analytics, Rollup, GameAnalytics) to be held against.
//
//   js-analytics-metrics-<zone>.json  metrics.js over lists of { date, value }, one file per time zone
//   js-analytics-charts-<zone>.json   analytics.js: withinRange, series, fillDays, buckets, fillBuckets,
//                                     calendarCells and maxValue over the same kind of list
//   js-analytics-trackers.json        metrics.js where it reads a tracker record: the cadence readers, goalReached
//   js-analytics-entries.json         analytics.js where it reads whole entries: the daily projections, choices,
//                                     categories, a day's sessions, double stops, field and rollup series
//   js-analytics-rollup.json          parseRollupExpr and evalRollup
//   js-analytics-games.json           the game helpers of analytics.js
//   js-analytics-accounts.json        both modules over two whole accounts: check-tracker-models' fixture and
//                                     the preview harness's sample account
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes. Nothing reads the real
// clock or Math.random: where the JS reads the clock itself, the clock is
// pinned (atClock).
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string
// (so NaN, the infinities, -0 and fractions all pass). An instant is whole
// milliseconds since 1970, null for an Invalid Date. A key the JS left
// undefined is absent or null.
//
// A row is only ever an input the Swift port is meant to answer as the JS
// does. Where the port is narrower on purpose the input is left out, and
// the exporter stops if one slips in:
// - a day key is exactly YYYY-MM-DD, or text V8 does not read as a date
//   once `T00:00:00` is added (V8 also reads `2026-10` and `2026` there);
// - in a list of { date, value } the value is a number or missing
//   (Util/Core/DayValue reads anything else as missing; 04 §6 question 6);
// - a date, choice, opponent, note or timestamp is a string or missing;
// - a timestamp that is a date to V8 is in one of the forms JSDate.parse reads;
// - `rounds`, `fields` and `oppFields` are lists or missing.
//
// `builders` is exported so a larger comparison can be run from a scratch
// folder (each builder takes a `scale`); the committed files are scale 1.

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

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
// A number as the fixtures spell it; null for null and undefined.
const num = (x) => (x == null ? null : Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : bitsOf(x))
const time = (d) => (d instanceof Date && !Number.isNaN(d.getTime()) ? d.getTime() : null)
const two = (n) => String(n).padStart(2, '0')
const keyOf = (d) => `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`
const DAY = 86400000

/* ---- the two modules, whole --------------------------------------------------- */

// Every export of metrics.js and analytics.js, each read by a builder below.
// A name that is not here stops the run, so a new function cannot go
// unported unnoticed.
const METRICS_EXPORTS = [
  'valuesByDate', 'habitPeriod', 'PERIOD_LABEL', 'PERIOD_THIS', 'habitTarget', 'habitRate', 'habitMultiPerDay', 'habitPerDayMax', 'periodData', 'habitStreak', 'successCount', 'loggedPeriodCount',
  'forgivingStreak', 'periodProgress', 'lastNPeriods', 'lastNDays', 'heatmapDays', 'todayState', 'targetCurrentScaled', 'meanScaled', 'recentValues', 'todayValueScaled', 'goalReached', 'allTimeMaxScaled',
  'STREAK_MILESTONES', 'streakMilestone', 'entriesInScope',
]
const ANALYTICS_EXPORTS = [
  'localKey', 'parseDay', 'dailyItemCounts', 'dailyCountEntries', 'withinRange', 'series', 'fillDays', 'bucketLabel', 'buckets', 'fillBuckets', 'calendarCells', 'maxValue', 'distributionByChoice',
  'dailyDurationTotals', 'durationByCategory', 'sessionsForDay', 'findSessionConflicts', 'fieldSeries', 'rollupSeries', 'parseRollupExpr', 'evalRollup', 'gameSessionTotal', 'deriveGameResult',
  'isFinishedMatch', 'winLossRecord', 'headToHead', 'sessionScoreSeries',
]

async function modules(load, fail) {
  const M = await load('src/utils/metrics.js')
  const A = await load('src/utils/analytics.js')
  for (const [name, module, known] of [['metrics.js', M, METRICS_EXPORTS], ['analytics.js', A, ANALYTICS_EXPORTS]]) {
    const added = Object.keys(module).filter((k) => !known.includes(k))
    const gone = known.filter((k) => !(k in module))
    if (added.length) fail(`${name} exports ${added.join(', ')}, which this exporter does not read: add it here, to the Swift port and to its suite`)
    if (gone.length) fail(`${name} no longer exports ${gone.join(', ')}`)
  }
  // The old name is the same function, and the Swift port has the one name.
  if (A.dailyCountEntries !== A.dailyItemCounts) fail('analytics.js#dailyCountEntries is no longer dailyItemCounts')
  return { M, A }
}

/* ---- zones ------------------------------------------------------------------- */

const ZONES = [
  { name: 'london', zone: 'Europe/London', full: true },
  { name: 'santiago', zone: 'America/Santiago' }, // the clocks skip midnight
  { name: 'apia', zone: 'Pacific/Apia' }, // skipped 30 December 2011 whole
]

// The years whose changes of offset each zone file lists (`offsets`), so a
// test can tell a rule that is wrong from a time zone database that is not
// Node's (as js-core-date-<zone>.json does).
const OFFSETS_FROM = 1971
const OFFSETS_TO = 2038

function transitions(fromYear, toYear) {
  const out = []
  const end = Date.UTC(toYear, 0, 1)
  let t = Date.UTC(fromYear, 0, 1)
  let offset = new Date(t).getTimezoneOffset()
  for (; t < end; t += 3600000) {
    const next = new Date(t + 3600000).getTimezoneOffset()
    if (next === offset) continue
    let lo = t
    let hi = t + 3600000
    while (hi - lo > 1) {
      const mid = Math.floor((lo + hi) / 2)
      if (new Date(mid).getTimezoneOffset() === offset) lo = mid
      else hi = mid
    }
    out.push({ at: hi, after: -next * 60000 })
    offset = next
  }
  return out
}

function zoneBlock(zone) {
  const all = transitions(OFFSETS_FROM, OFFSETS_TO)
  return {
    zone,
    tz: process.versions.tz,
    offsets: {
      from: Date.UTC(OFFSETS_FROM, 0, 1),
      to: Date.UTC(OFFSETS_TO, 0, 1),
      // 0 - x, not -x: UTC itself would come out as -0, which JSON cannot hold.
      first: 0 - new Date(Date.UTC(OFFSETS_FROM, 0, 1)).getTimezoneOffset(),
      changes: all.map((tr) => [tr.at, 0 + tr.after / 60000]),
    },
  }
}

// The moments a zone file reads its lists at: the specs' NOW, the turns of a
// week, a month and a year, both sides of the zone's changes of clocks in
// 2026, and (Apia) the day that never was.
function moments(r, { name }) {
  const out = [
    new Date(2026, 9, 18, 20, 20),
    new Date(2026, 9, 19, 7, 30),
    new Date(2026, 9, 19, 0, 0),
    new Date(2026, 9, 18, 23, 59),
    new Date(2026, 8, 19, 14, 32),
    new Date(2026, 9, 31, 12, 0),
    new Date(2026, 10, 1, 0, 5),
    new Date(2026, 11, 31, 23, 30),
    new Date(2027, 0, 1, 0, 30),
    new Date(2026, 1, 28, 9, 0),
    new Date(2024, 1, 29, 9, 0),
    new Date(2026, 2, 1, 9, 0),
  ].map((d) => d.getTime())
  for (const tr of transitions(2026, 2027)) for (const by of [-2 * DAY, -3600000, -1, 0, 3600000, DAY, 3 * DAY]) out.push(tr.at + by)
  if (name === 'apia') for (const d of [28, 29, 31]) out.push(new Date(2011, 11, d, 12).getTime(), new Date(2012, 0, d - 27, 8).getTime())
  for (let i = 0; i < 6; i++) out.push(Date.UTC(r.int(2022, 2030), r.int(0, 11), r.int(1, 28), r.int(0, 23), r.int(0, 59)))
  return out
}

/* ---- lists of { date, value } ------------------------------------------------- */

// Text that is no day key. Checked below: none is a date to V8 once
// `T00:00:00` is added, so JS and the Swift port both read an Invalid Date.
const JUNK_KEYS = ['junk', '', ' ', '2026-1-5', '20261018', '2026/10/18', 'NaN', 'undefined', 'null', 'today', '2026-10-18T', '2026-10-18 ', 'Nb', 'é', 'zz', '2026-10-18x']
// A day key in shape that names no day: V8 and the port read no date in the
// first four, and roll the rest into the next month.
const ODD_KEYS = ['2026-13-01', '2026-01-32', '2026-00-10', '0000-00-00', '2026-02-29', '2026-02-30', '2026-02-31', '2026-04-31', '2026-09-31']

function checkKey(fail, key) {
  if (key == null) return
  if (typeof key !== 'string') fail(`a date of ${JSON.stringify(key)} is not a string: the Swift port reads it as missing`)
  if (/^\d{4}-\d{2}-\d{2}$/.test(key)) return
  if (!Number.isNaN(new Date(`${key}T00:00:00`).getTime())) fail(`V8 reads ${JSON.stringify(key)}T00:00:00 as a date, and the Swift port reads no such key: take it out`)
}

// The values a stored number takes: mostly small counts, then what a record
// should never hold and a list in memory can.
function someValue(r) {
  const roll = r.next()
  if (roll < 0.38) return 1
  if (roll < 0.48) return 0
  if (roll < 0.66) return r.pick([2, 3, 4, 5, 8, 12])
  if (roll < 0.74) return r.int(10, 5000)
  if (roll < 0.79) return -r.int(1, 40)
  if (roll < 0.85) return r.pick([0.5, 2.5, 1.25, 0.1, 71.8, 1e-7, 3.999999])
  if (roll < 0.93) return null
  if (roll < 0.95) return r.pick([NaN, Infinity, -Infinity, -0])
  return r.pick([1e21, 2 ** 60, 1e300, 9007199254740993, -1e18])
}

// A list as [date, value] pairs around `now`.
function dayList(r, now, { n = r.int(0, 28), span = r.int(1, 45), junk = 0.04, tidy = r.chance(0.7) } = {}) {
  const out = []
  for (let i = 0; i < n; i++) {
    let date
    const roll = r.next()
    if (roll < 0.03) date = null
    else if (roll < 0.03 + junk) date = r.pick(JUNK_KEYS)
    else if (roll < 0.03 + junk * 2) date = r.pick(ODD_KEYS)
    else {
      const d = new Date(now)
      d.setDate(d.getDate() - r.int(r.chance(0.1) ? -3 : 0, span))
      date = keyOf(d)
    }
    out.push([date, someValue(r)])
  }
  // Records come oldest first, most of the time.
  if (tidy) out.sort((a, b) => String(a[0]).localeCompare(String(b[0])))
  return out
}

// The entries the JS is handed. A missing date or value is undefined at
// even places and null at odd ones: the two answer alike.
const toEntries = (list) =>
  list.map(([date, value], i) => {
    const v = {}
    if (date != null) v.date = date
    else if (i % 2) v.date = null
    if (value != null) v.value = value
    else if (i % 2) v.value = null
    return { value: v }
  })

const spell = (list) => list.map(([date, value]) => [date, num(value)])

// The vectors of 04 §5.9 and §5.10 as lists, and a few built by hand.
function handLists() {
  const oct = (d, v = 1) => [`2026-10-${two(d)}`, v]
  return [
    [],
    [13, 14, 15, 16, 17].map((d) => oct(d)),
    [13, 14, 15, 16, 17, 18].map((d) => oct(d)),
    [['2026-09-28', 1], oct(6), oct(12)],
    [['2026-09-21', 1], oct(6), oct(12)],
    [['2026-08-03', 1], ['2026-09-15', 1]],
    [['2026-08-03', 1], ['2026-09-15', 1], oct(1)],
    [oct(16, 2), oct(17, 1), oct(17, 1)],
    [oct(12, 0), oct(13, 2), oct(19, -1)],
    [oct(12), oct(14)],
    [oct(11), oct(12), oct(25)],
    [oct(12, 3), oct(14, 5), oct(18, 2), ['2026-09-30', 7]],
    [oct(14, 1), oct(16, 2)],
    [oct(18, 0)],
    [oct(18, null)],
    [oct(18, 0.5)],
    [oct(18, -0)],
    [oct(18, NaN), oct(17, Infinity), oct(16, -Infinity)],
    [[null, 4], ['junk', 2], ['', 3], ['2026-13-01', 1], oct(18, 1)],
    [['junk', 2]],
    [['2026-02-31', 2], ['2026-03-03', 1]],
    [oct(18, 1e300), oct(18, 1e300), oct(17, 1e300)],
    [['0050-06-15', 1], ['0000-06-15', 2], ['1500-03-01', 1]],
    [['2011-12-29', 1], ['2011-12-30', 2], ['2011-12-31', 1], ['2012-01-01', 1]],
    Array.from({ length: 40 }, (_, i) => {
      const d = new Date(2026, 9, 18 - i)
      return [keyOf(d), 1]
    }).reverse(),
    Array.from({ length: 30 }, (_, i) => {
      const d = new Date(2026, 9, 18 - i * 7)
      return [keyOf(d), (i % 3) + 1]
    }),
    Array.from({ length: 30 }, (_, i) => {
      const d = new Date(2026, 9 - i, 15)
      return [keyOf(d), i % 4 === 3 ? 0 : 2]
    }),
    Array.from({ length: 8 }, (_, i) => [`${2026 - i}-06-15`, 1]),
  ]
}

// Whether the day before `key` is `key` again: the zone skipped it whole.
function afterSkippedDay(key) {
  const d = new Date(`${key}T00:00:00`)
  if (Number.isNaN(d.getTime())) return false
  const before = new Date(d)
  before.setDate(before.getDate() - 1)
  return before.getTime() >= d.getTime()
}

// The place in handLists() of the list of years before 1900.
const OLD_YEARS = 22

/* ---- metrics.js, one zone at a time ---------------------------------------------- */

const PERIODS = ['daily', 'weekly', 'monthly', 'yearly']
const SCOPES = [
  { p: 'day', s: 'current' },
  { p: 'week', s: 'current' },
  { p: 'month', s: 'current' },
  { p: 'rolling', s: 'current' },
  { p: 'rolling', s: 'current', w: 7 },
  { p: 'rolling', s: 'current', w: 1 },
  { p: 'rolling', s: 'current', w: 30 },
  { p: 'rolling', s: 'current', w: 2.5 },
  { p: 'rolling', s: 'current', w: 0 },
  { p: 'rolling', s: 'current', w: -3 },
  { p: 'rolling', s: 'current', w: 0.4 },
  { p: 'rolling', s: 'current', w: 1e9 },
  { p: 'rolling', s: 'current', w: 99999999 },
  { p: 'rolling', s: 'current', w: Infinity },
  { p: 'rolling', s: 'current', w: -Infinity },
  { p: 'rolling', s: 'current', w: NaN },
  { p: 'rolling', s: 'current', w: 1e300 },
  { p: 'week', s: 'all' },
  { p: 'week' },
  { p: 'year', s: 'current' },
  { s: 'current' },
  {},
]

async function metricsFixture(load, atClock, fail, entry, seed, scale = 1) {
  const { M } = await modules(load, fail)
  const r = random(seed)
  const count = (n) => Math.max(1, Math.round(n * (entry.full ? 1 : 0.35) * scale))
  const nows = moments(r, entry)

  async function one(list, now, p) {
    for (const [date, value] of list) {
      checkKey(fail, date)
      if (value != null && typeof value !== 'number') fail(`a value of ${JSON.stringify(value)} is not a number: the Swift port reads it as missing`)
    }
    if (!(p.target >= 1)) fail('habitStreak never returns for a target below 1')
    // Nor do habitStreak and forgivingStreak return when their walk reaches a
    // day whose yesterday the zone skipped (Pacific/Apia, 31 December 2011:
    // `setDate(getDate() - 1)` lands on the 31st again). Such a list is read
    // by the week, which steps over the gap.
    if (!['weekly', 'monthly', 'yearly'].includes(p.period) && list.some(([date]) => date != null && afterSkippedDay(date))) p = { ...p, period: 'weekly' }
    const entries = toEntries(list)
    const at = new Date(now)
    const out = { e: spell(list), now, period: p.period, target: p.target, rate: num(p.rate), n: p.n, start: num(p.start), recentN: p.recentN }

    const byDate = M.valuesByDate(entries)
    out.byDate = Object.keys(byDate).map((k) => [k, num(byDate[k])])
    const data = M.periodData(entries, p.period)
    out.data = Object.keys(data).map((k) => [k, num(data[k].count), data[k].logged])
    out.streak = M.habitStreak(entries, p.period, p.target, at)
    out.success = M.successCount(entries, p.period, p.target)
    out.logged = M.loggedPeriodCount(entries, p.period)
    const progress = M.periodProgress(entries, p.period, p.target, at)
    out.progress = [num(progress.count), progress.met]

    // The readers that take the moment from the clock.
    await atClock(at, () => {
      const f = M.forgivingStreak(entries, p.period, p.target, p.rate)
      out.forgiving = [f.streak, num(f.rate), num(f.target), f.met, f.hits, f.total]
      out.periods = M.lastNPeriods(entries, p.period, p.n, p.target).map((x) => [x.key, x.state, num(x.count), x.current])
      out.days = M.lastNDays(entries, p.n).map((x) => [x.date, x.state, x.today])
      out.state = M.todayState(entries, p.period, p.target)
      // [value] when today has an entry ([null]: one with no value), null when it has none.
      out.today = Object.hasOwn(byDate, keyOf(at)) ? [num(M.todayValueScaled(entries))] : null
      if (out.streak !== M.habitStreak(entries, p.period, p.target)) fail('habitStreak with no `now` no longer reads the clock')
      // The port's heatmapDays is lastNDays over weeks * 7 days: hold the JS to that.
      if (JSON.stringify(M.heatmapDays(entries, 2)) !== JSON.stringify(M.lastNDays(entries, 14))) fail('heatmapDays(entries, weeks) is no longer lastNDays(entries, weeks * 7)')
    })

    out.sum = num(M.targetCurrentScaled(entries, 'sum', p.start))
    out.latest = num(M.targetCurrentScaled(entries, 'latest', p.start))
    out.mean = num(M.meanScaled(entries))
    out.recent = M.recentValues(entries, p.recentN).map(num)
    out.max = num(M.allTimeMaxScaled(entries))
    out.scope = (p.scopes || []).map((s) => ({
      ...(s.p === undefined ? {} : { p: s.p }),
      ...(s.s === undefined ? {} : { s: s.s }),
      ...(s.w === undefined ? {} : { w: num(s.w) }),
      kept: M.entriesInScope(entries, { period: s.p, scope: s.s, rollingWindowDays: s.w }, at).map((e) => entries.indexOf(e)),
    }))
    return out
  }

  const params = (i) => ({
    period: i % 9 === 8 ? r.pick(['hourly', '', 'week', 'Daily']) : PERIODS[i % 4],
    target: r.chance(0.6) ? 1 : r.pick([2, 3, 4, 7, 1000000]),
    rate: r.pick([100, 100, 80, 50, 0, 33.3, 150, -5, NaN]),
    n: r.pick([7, 7, 3, 1, 0, 12, -2]),
    start: r.pick([0, 0, 9, -4, 2.5]),
    recentN: r.pick([14, 14, 3, 1, 0, -1, -3, 100]),
    scopes: [SCOPES[i % SCOPES.length], SCOPES[(i * 7 + 3) % SCOPES.length], SCOPES[(i * 5 + 11) % SCOPES.length]],
  })

  const cases = []
  // Every hand list at the specs' NOW in each period, and with every scope once.
  const hand = handLists()
  for (let i = 0; i < hand.length; i++) {
    // Years before the zones had standard time: London only, as in js-small-dates-<zone>.json.
    if (i === OLD_YEARS && !entry.full) continue
    // The specs' own lists (the first thirteen) in every period in London; the rest in one.
    for (const period of entry.full && i < 13 ? PERIODS : [PERIODS[i % 4]]) {
      cases.push(await one(hand[i], nows[0], { ...params(i), period, target: i === 7 ? 2 : i === 9 ? 3 : 1, rate: 100, n: 7, scopes: i === 10 ? SCOPES : params(i).scopes }))
    }
  }
  // The turn of a month, with every scope: a window of 2.5 days from the 1st
  // counts back to day -0.5, which is cut toward zero (the last day of the
  // month before), not down.
  for (const now of [new Date(2026, 10, 1, 0, 5), new Date(2026, 10, 2, 9, 0), new Date(2026, 2, 1, 9, 0)]) {
    const list = Array.from({ length: 9 }, (_, i) => {
      const d = new Date(now)
      d.setDate(d.getDate() - i + 2)
      return [keyOf(d), i + 1]
    })
    cases.push(await one(list, now.getTime(), { ...params(1), period: 'daily', target: 1, rate: 100, n: 3, scopes: SCOPES }))
  }
  // A moment in a year below 100. The 1st of a month and 1 January are built
  // with `new Date(y, m, 1)`, which reads such a year as 19xx: the walk goes
  // on from 1950, and a streak is found there.
  if (entry.full) {
    const year50 = new Date('0050-06-20T12:00:00').getTime()
    const list = [['0050-06-15', 1], ['1950-06-10', 1], ['1950-05-03', 1], ['1950-04-01', 1], ['0050-06-19', 1], ['0050-06-20', 2], ['0049-12-31', 1], ['1949-01-01', 1]]
    for (const period of PERIODS) cases.push(await one(list, year50, { ...params(0), period, target: 1, rate: 50, n: 4, scopes: SCOPES.slice(0, 5) }))
  }
  for (let i = 0; i < count(96); i++) {
    const now = r.pick(nows)
    cases.push(await one(dayList(r, now), now, params(i)))
  }
  return {
    about:
      'metrics.js in one zone. tz and offsets: as in js-core-date-<zone>.json. A number is itself when whole, else the 16 hex digits of its bits. Each case: e, the entries as [date, value] (null: missing); now, ms; period, target, rate (ratePct), n, start (startValueScaled), recentN. byDate: valuesByDate as [date, value]. data: periodData as [key, count, logged]. streak: habitStreak(e, period, target, now). success, logged: successCount, loggedPeriodCount. progress: periodProgress as [count, met]. With the clock at now: forgiving, forgivingStreak as [streak, rate, target, met, hits, total]; periods, lastNPeriods(e, period, n, target) as [key, state, count, current]; days, lastNDays(e, n) as [date, state, today]; state, todayState; today, [todayValueScaled] when the day has an entry, else null. sum, latest: targetCurrentScaled(e, "sum" | "latest", start). mean, recent (recentValues(e, recentN)), max (allTimeMaxScaled). scope: entriesInScope(e, { period: p, scope: s, rollingWindowDays: w }, now) as the places of the entries kept.',
    ...zoneBlock(entry.zone),
    cases,
  }
}

/* ---- analytics.js over { date, value }, one zone at a time ---------------------------- */

const BUCKET_PERIODS = ['week', 'month', 'day', 'year']
const AGGREGATIONS = ['sum', 'mean', 'max', 'min', 'last', 'count']

// Up to `most` rows whole; a longer answer as its length, its ends, how many
// of its rows are not filled in (`unfilled`) and those rows, each with its
// place (the first and last thirty of them, when there are more than sixty).
function digest(rows, isFilled, most = 70) {
  if (rows.length <= most) return { rows }
  const known = rows.map((row, i) => [i, row]).filter(([, row]) => !isFilled(row))
  return { n: rows.length, first: rows[0], last: rows[rows.length - 1], unfilled: known.length, known: known.length > 60 ? [...known.slice(0, 30), ...known.slice(-30)] : known }
}

async function chartsFixture(load, fail, entry, seed, scale = 1) {
  const { A } = await modules(load, fail)
  const r = random(seed)
  const count = (n) => Math.max(1, Math.round(n * (entry.full ? 1 : 0.35) * scale))
  const nows = moments(r, entry)

  function one(list, now, p) {
    for (const [date, value] of list) {
      checkKey(fail, date)
      if (value != null && typeof value !== 'number') fail(`a value of ${JSON.stringify(value)} is not a number`)
    }
    const entries = toEntries(list)
    const at = new Date(now)
    const out = { e: spell(list), now, today: A.localKey(at), range: p.range, scale: p.scale, empty: p.empty, period: p.period, agg: p.agg }
    if (time(A.parseDay(out.today)) !== new Date(at.getFullYear(), at.getMonth(), at.getDate()).getTime()) fail('parseDay(localKey(now)) is no longer the start of the day')
    out.within = A.withinRange(entries, p.range, at).map((e) => entries.indexOf(e))

    const points = A.series(entries, { rangeDays: p.range, scale: p.scale, now: at })
    out.series = points.map((x) => [x.key, time(x.date), num(x.value)])
    out.max = num(A.maxValue(points))
    const filled = A.series(entries, { rangeDays: p.range, scale: p.scale, fill: true, empty: p.empty, now: at })
    out.filled = digest(filled.map((x) => [x.key, time(x.date), num(x.value), x.empty ? 1 : 0]), (row) => row[3] === 1)

    const bars = A.buckets(entries, { period: p.period, aggregation: p.agg, rangeDays: p.range, scale: p.scale, now: at })
    out.bars = bars.map((b) => [b.key, time(b.date), num(b.value), b.label])
    const filledBars = A.buckets(entries, { period: p.period, aggregation: p.agg, rangeDays: p.range, scale: p.scale, fill: true, empty: p.empty, now: at })
    out.filledBars = digest(filledBars.map((b) => [b.key, time(b.date), num(b.value), b.label, b.empty ? 1 : 0]), (row) => row[4] === 1)

    if (p.weeks !== undefined) {
      out.weeks = p.weeks
      const cells = A.calendarCells(entries, { weeks: p.weeks, scale: p.scale, now: at })
      // A cell is key|instant|value|today|future|weekday, the value empty for a day with none.
      out.cells = cells.map((c) => [c.key, time(c.date), c.value == null ? '' : num(c.value), c.today ? 1 : 0, c.future ? 1 : 0, c.weekday].join('|'))
      out.cellMax = num(A.maxValue(cells))
    }
    return out
  }

  const params = (i) => ({
    range: r.pick([0, 0, 7, 7, 14, 28, 30, 1, 2, 90, -5]),
    scale: r.pick([0, 0, 0, 1, 2, 6, 7, -1]),
    empty: r.chance(0.5) ? 0 : null,
    period: BUCKET_PERIODS[i % 4],
    agg: AGGREGATIONS[i % 6],
    weeks: i % 3 === 0 ? r.pick([1, 2, 2, 3, 4, 0, -1]) : undefined,
  })

  const cases = []
  const hand = handLists()
  for (let i = 0; i < hand.length; i++) {
    // The words of a month before the year 1 are not the same in every ICU.
    if (i === OLD_YEARS) continue
    cases.push(one(hand[i], nows[0], { range: i % 2 ? 7 : 0, scale: 0, empty: i % 4 < 2 ? 0 : null, period: BUCKET_PERIODS[i % 4], agg: AGGREGATIONS[i % 6], weeks: i % 4 === 3 ? 2 : undefined }))
  }
  // 04 §5.10's own calls, on its list (hand list 11) at NOW.
  const ents = hand[11]
  cases.push(one(ents, nows[0], { range: 7, scale: 0, empty: null, period: 'week', agg: 'sum', weeks: 2 }))
  cases.push(one(ents, nows[0], { range: 0, scale: 0, empty: 0, period: 'month', agg: 'mean' }))
  cases.push(one(ents, nows[0], { range: 28, scale: 0, empty: 0, period: 'week', agg: 'max' }))
  // Entries after today only: with no range the window is the span they
  // cover, and a range below zero is no window to fill either.
  cases.push(one([['2026-10-21', 2], ['2026-10-23', 3]], nows[0], { range: 0, scale: 0, empty: 0, period: 'day', agg: 'sum', weeks: 1 }))
  cases.push(one([['2026-10-27', 2], ['2026-10-30', 3]], nows[0], { range: -5, scale: 0, empty: null, period: 'day', agg: 'sum' }))
  cases.push(one([['2026-11-09', 2], ['2026-11-25', 3]], nows[0], { range: -5, scale: 0, empty: 0, period: 'week', agg: 'sum' }))
  // The day after one the zone skipped: a step back from it lands on it
  // again, so the bars repeat it until there are 520.
  if (entry.name === 'apia') {
    const around = [['2011-12-28', 1], ['2011-12-29', 2], ['2011-12-31', 3], ['2012-01-01', 1]]
    const after = new Date(2012, 0, 2, 8).getTime()
    cases.push(one(around, after, { range: 0, scale: 0, empty: 0, period: 'day', agg: 'sum', weeks: 2 }))
    cases.push(one(around, after, { range: 7, scale: 0, empty: null, period: 'week', agg: 'sum' }))
    cases.push(one(around, new Date(2011, 11, 29, 12).getTime(), { range: 7, scale: 0, empty: 0, period: 'day', agg: 'max', weeks: 1 }))
  }
  // Windows too long to draw whole (1830 days, 520 bars), and too long to have a start.
  if (entry.full) {
    const long = [['2019-01-01', 3], ['2021-06-15', 4], ['2026-10-01', 5], ['2026-10-18', 6]]
    cases.push(one(long, nows[0], { range: 0, scale: 0, empty: 0, period: 'week', agg: 'sum' }))
    cases.push(one(long, nows[0], { range: 5000, scale: 0, empty: null, period: 'day', agg: 'last' }))
    cases.push(one([['2001-03-04', 1], ['2026-10-18', 6]], nows[0], { range: 0, scale: 1, empty: 0, period: 'month', agg: 'sum' }))
    cases.push(one([['1960-03-04', 1], ['2026-10-18', 6]], nows[0], { range: 0, scale: 0, empty: null, period: 'year', agg: 'count' }))
    cases.push(one(long, nows[0], { range: 1e12, scale: 0, empty: 0, period: 'week', agg: 'sum', weeks: 1e12 }))
    cases.push(one(long, nows[0], { range: 99999999, scale: 0, empty: 0, period: 'month', agg: 'sum', weeks: 26 }))
    cases.push(one(long, nows[0], { range: -1e12, scale: 0, empty: 0, period: 'week', agg: 'sum' }))
  }
  for (let i = 0; i < count(84); i++) {
    const now = r.pick(nows)
    cases.push(one(dayList(r, now, { n: r.int(0, 22), span: r.int(1, 40) }), now, params(i)))
  }
  return {
    about:
      'analytics.js over lists of { date, value } in one zone, in en-US. tz and offsets: as in js-core-date-<zone>.json. A number is itself when whole, else the 16 hex digits of its bits; an instant is ms since 1970, null for an Invalid Date. Each case: e, the entries as [date, value]; now, and today, localKey(now); range (rangeDays), scale, empty (null: a gap), period, agg, and weeks when the calendar was read. within: withinRange(e, range, now) as the places kept. series: series(e, { rangeDays, scale, now }) as [key, date, value]. max: maxValue of those points. filled: the same with fill and empty, as [key, date, value, empty]. bars: buckets(e, { period, aggregation, rangeDays, scale, now }) as [key, date, value, label]. filledBars: the same with fill, as [key, date, value, label, empty]. filled and filledBars hold `rows` when there are 70 or fewer; else n, first, last, unfilled (how many rows are not filled in) and known, those rows as [place, row] (the first and last thirty when there are more than sixty). cells: calendarCells(e, { weeks, scale, now }), each key|date|value|today|future|weekday with the value empty for a day with none. cellMax: maxValue of the cells.',
    ...zoneBlock(entry.zone),
    cases,
  }
}

/* ---- metrics.js where it reads a tracker ------------------------------------------------- */

async function trackersFixture(load, fail, scale = 1) {
  const { M } = await modules(load, fail)
  const r = random(907)

  // What may stand where a cadence's numbers and its frequency are.
  const numbers = [undefined, null, 1, 2, 3, 0, -1, 2.9, 0.5, '3', ' 4 ', '3.9', 'x', '', true, false, [], [5], [1, 2], {}, 1e30, 2 ** 63, 2 ** 53, 1e18, 100, 150, -20, 33.3, '0x10', 'Infinity', '-Infinity', '1e400']
  const frequencies = [undefined, null, 'daily', 'weekly', 'monthly', 'yearly', 'hourly', '', 'Daily', ' daily', 0, 5, true, false]
  const trackers = [undefined, null, {}, { value: null }, { value: {} }, { value: { goal: null } }, { value: { goal: {} } }, { value: { goal: 'streak' } }, { value: { goal: { cadence: null } } }, { value: { goal: { cadence: 'daily' } } }, { value: { goal: { cadence: [] } } }]
  for (const frequency of frequencies) trackers.push({ value: { goal: { type: 'streak', cadence: { frequency } } } })
  for (const timesPerPeriod of numbers) trackers.push({ value: { goal: { cadence: { frequency: 'daily', timesPerPeriod } } } })
  for (const timesPerPeriod of numbers.slice(0, 12)) trackers.push({ value: { goal: { cadence: { frequency: 'weekly', timesPerPeriod } } } })
  for (const rate of numbers) trackers.push({ value: { goal: { cadence: { rate } } } })
  for (let i = 0; i < Math.round(40 * scale); i++) {
    trackers.push({ value: { goal: { type: r.pick(['streak', 'reach', undefined]), cadence: { frequency: r.pick(frequencies), timesPerPeriod: r.pick(numbers), rate: r.pick(numbers) } } } })
  }
  const habit = []
  for (const tracker of trackers) {
    const period = M.habitPeriod(tracker)
    // The port answers a string. What is not one is given as JS writes it, which is no period.
    if (typeof period === 'object' || PERIODS.includes(String(period)) !== PERIODS.includes(period)) fail(`habitPeriod answered ${JSON.stringify(period)}: leave that frequency out`)
    // A tracker that is not a record at all: the port takes a record, so the row holds an empty one.
    const record = tracker && typeof tracker === 'object' ? tracker : { value: {} }
    if (tracker !== record && (M.habitPeriod(record) !== period || M.habitTarget(record) !== M.habitTarget(tracker))) fail('a missing tracker no longer reads as an empty one')
    habit.push({ tracker: { value: record.value && typeof record.value === 'object' ? record.value : {} }, period: String(period), target: num(M.habitTarget(tracker)), rate: num(M.habitRate(tracker)), multi: M.habitMultiPerDay(tracker), perDayMax: num(M.habitPerDayMax(tracker)) })
  }

  // goalReached: every kind of goal, with what should never stand in one.
  const lists = [[], [['2026-10-17', 4], ['2026-10-18', 6]], [['2026-10-18', 10]], [['2026-10-18', 0]], [['2026-10-18', null]], [['2026-10-16', 3], ['2026-10-17', 4]], [['2026-10-18', -5]], [['2026-10-18', 70], ['2026-10-17', 72]]]
  const targets = [10, 0, 7, -5, 3.5, '10', '7', 'x', '', true, false, null, undefined, [], [10], [1, 2], {}, 1e21]
  const starts = [undefined, 0, 9, 12, -3, '5', '12', 'x', true, [], [9], [20], {}, null]
  const goals = [undefined, null, 'reach', [], {}, { type: 'reach' }, { type: 'streak', targetValue: 10 }, { type: 'Reach', targetValue: 10 }, { type: ['reach'], targetValue: 1 }]
  for (const aggregation of ['sum', 'latest', 'mean', undefined, 'max', 5]) {
    for (const direction of ['increase', 'decrease', undefined, 'Decrease']) {
      for (const targetValue of targets.slice(0, 6)) goals.push({ type: 'reach', aggregation, direction, targetValue, startValue: r.pick(starts) })
    }
  }
  for (const targetValue of targets) for (const startValue of starts) goals.push({ type: 'reach', aggregation: r.pick(['latest', 'sum', 'mean']), direction: r.pick(['increase', 'decrease']), targetValue, startValue })
  const reached = []
  goals.forEach((goal, i) => {
    for (const list of i < 9 ? lists.slice(0, 3) : [lists[i % lists.length], lists[0]]) {
      const tracker = { value: goal === undefined ? {} : { goal } }
      reached.push({ goal: goal === undefined ? undefined : goal, e: spell(list), r: M.goalReached(tracker, toEntries(list)) })
    }
  })
  const strip = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v, (k, x) => (typeof x === 'number' && !Number.isFinite(x) ? fail('a goal holds a number JSON cannot') : x))))
  return {
    about:
      'metrics.js where it reads a tracker record. habit: for the tracker `tracker`, habitPeriod (`period`, as String() writes it), habitTarget (`target`, a number: the port answers Int.max past an Int), habitRate (`rate`), habitMultiPerDay (`multi`) and habitPerDayMax (`perDayMax`). goalReached: r = goalReached({ value: { goal } }, e), e as [date, value]; a row with no `goal` is a tracker with none. A number is itself when whole, else the 16 hex digits of its bits. STREAK_MILESTONES, PERIOD_LABEL and PERIOD_THIS are given whole, and streakMilestone for each n of `milestone`.',
    milestones: M.STREAK_MILESTONES,
    periodLabel: M.PERIOD_LABEL,
    periodThis: M.PERIOD_THIS,
    milestone: [-1, 0, 1, 2, 3, 4, 6, 7, 8, 13, 14, 30, 31, 60, 99, 100, 150, 200, 364, 365, 366, 500, 999, 1000, 1001, 5000].map((n) => [n, M.streakMilestone(n)]),
    habit: habit.map((row) => ({ ...row, tracker: strip(row.tracker) })),
    goalReached: reached.map((row) => ({ ...row, goal: strip(row.goal) })),
  }
}

/* ---- analytics.js over whole entries ------------------------------------------------------ */

// What may stand where an entry's `value` is (the port reads it as Number() does).
const RAW_VALUES = [1500, 60, 0, 3600, 2100, 600, 45, null, undefined, '900', ' 60 ', 'abc', '', true, false, [120], [], [1, 2], {}, 1.5, -30, 1e12, '0x10', '1e3', 'Infinity', '-Infinity', '1e400']
// The same without the infinities, for an entry with a start and no end:
// sessionsForDay throws on the end it would work out for one.
const FINITE_VALUES = RAW_VALUES.filter((v) => Number.isFinite(Number(v) || 0))
const CHOICES = ['Fiction', 'Papers', 'Curry', 'Soup', 'Apple', '', null, undefined, 'é', 'é', 'fiction', 'Z', 'a b', 'null', 'Éclair', 'zebra', '10', '9']
// Timestamps JSDate.parse reads as V8 does, and text that is no date to either.
const NOT_STAMPS = ['nonsense', 'x', ' ', 'T12:00', '2026-13-01T00:00:00Z', '2026-10-18T25:00:00Z', 'tomorrow', '2026-10-18TT12:00']
const STAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})?$/

function checkStamp(fail, s) {
  if (s == null || s === '') return
  if (typeof s !== 'string') fail(`a timestamp of ${JSON.stringify(s)} is not a string: the Swift port reads it as missing`)
  const t = Date.parse(s)
  if (Number.isNaN(t)) {
    if (STAMP.test(s) && !NOT_STAMPS.includes(s)) fail(`${JSON.stringify(s)} looks like a timestamp and is no date to V8: list it in NOT_STAMPS`)
    return
  }
  const named = /^(\d{4})-(\d{2})-(\d{2})T/.exec(s)
  const day = new Date(0)
  if (named) day.setUTCFullYear(Number(named[1]), Number(named[2]) - 1, Number(named[3]))
  // The day has to exist: V8 rolls one that does not, and JSDate.parse reads no date.
  if (!STAMP.test(s) || !named || day.getUTCMonth() !== Number(named[2]) - 1) fail(`${JSON.stringify(s)} is a date to V8 in a form JSDate.parse does not read: take it out`)
}

function checkEntry(fail, e) {
  const v = e.value
  checkKey(fail, v.date)
  for (const k of ['choice', 'opponent', 'note']) if (v[k] != null && typeof v[k] !== 'string') fail(`${k} of ${JSON.stringify(v[k])} is not a string: the Swift port reads it as missing`)
  for (const k of ['startedAt', 'endedAt', 'createdAt']) checkStamp(fail, v[k])
  for (const k of ['fields', 'rounds']) if (v[k] != null && !Array.isArray(v[k])) fail(`${k} is not a list`)
  for (const round of v.rounds || []) for (const k of ['fields', 'oppFields']) if (round && typeof round === 'object' && round[k] != null && !Array.isArray(round[k])) fail(`a round's ${k} is not a list`)
}

// Each file counts its record keys from 1, so one file's rows never move another's.
let rkeys = 0
const rkey = () => `3k${String(++rkeys).padStart(6, '0')}`
// Without the keys that are undefined, as a record is.
const record = (value) => ({ rkey: rkey(), value: JSON.parse(JSON.stringify(value)) })

function iso(r, now, back) {
  const d = new Date(now)
  d.setDate(d.getDate() - back)
  d.setHours(r.int(0, 23), r.int(0, 59), r.int(0, 59), r.chance(0.3) ? r.int(0, 999) : 0)
  return d
}

function sessionEntry(r, now, span) {
  const back = r.int(0, span)
  const start = iso(r, now, back)
  const value = r.chance(0.75) ? r.pick([1500, 60, 600, 2100, 3960, 45, 7200, 0]) : r.pick(RAW_VALUES)
  const stamp = (d) => r.pick([d.toISOString(), d.toISOString(), d.toISOString().replace('.000Z', 'Z'), `${keyOf(d)}T${two(d.getHours())}:${two(d.getMinutes())}`, `${keyOf(d)}T${two(d.getHours())}:${two(d.getMinutes())}:${two(d.getSeconds())}+02:00`])
  const end = new Date(start.getTime() + (typeof value === 'number' && value >= 0 && value < 1e6 ? value : 600) * 1000)
  const endless = !Number.isFinite(Number(value) || 0)
  return record({
    tracker: 'at://did:plc:test/to.atpota.tracker.time/reading',
    trackerKind: 'time',
    date: r.chance(0.92) ? keyOf(start) : r.pick([undefined, null, '', 'junk', '2026-02-31']),
    value,
    choice: r.pick(CHOICES),
    startedAt: r.chance(0.8) ? stamp(start) : r.pick([undefined, null, '', ...NOT_STAMPS]),
    endedAt: endless || r.chance(0.55) ? stamp(end) : r.pick([undefined, undefined, null, '', 'nonsense']),
    createdAt: r.chance(0.8) ? stamp(new Date(start.getTime() + 1000)) : undefined,
    note: r.pick([undefined, undefined, null, '', 'n', 'Chapter 4', ' ']),
  })
}

function listEntry(r, now, span) {
  const d = iso(r, now, r.int(0, span))
  return record({ tracker: 'at://did:plc:test/to.atpota.tracker.list/meals', trackerKind: 'list', date: r.chance(0.9) ? keyOf(d) : r.pick([undefined, null, '', 'junk']), value: r.chance(0.8) ? 1 : r.pick(FINITE_VALUES), choice: r.pick(CHOICES), note: r.pick(['Lunch', undefined, '']), createdAt: d.toISOString() })
}

const FIELD_KEYS = ['reps', 'weight', 'sets', 'reps', 'weight', 'rpe', 5, null, undefined, '', '__proto__', 'constructor', '5']
const CELL_VALUES = [8, 5, 80, 825, 3, 0, null, undefined, '8', ' 12 ', 'x', true, false, 2.5, -4, [6], {}, 100000, 'Infinity', '-Infinity']

function rowEntry(r, now, span) {
  const d = iso(r, now, r.int(0, span))
  const cells = () => {
    if (r.chance(0.06)) return r.pick([undefined, null, []])
    const out = []
    for (let i = r.int(0, 5); i > 0; i--) {
      if (r.chance(0.07)) out.push(r.pick([null, 'cell', 5, [], true]))
      else out.push({ key: r.pick(FIELD_KEYS), value: r.pick(CELL_VALUES), ...(r.chance(0.2) ? { text: 'Deadlift' } : {}) })
    }
    return out
  }
  return record({ tracker: 'at://did:plc:test/to.atpota.tracker.dataset/strength', trackerKind: 'dataset', date: r.chance(0.9) ? keyOf(d) : r.pick([undefined, null, '', 'junk']), fields: cells(), createdAt: d.toISOString() })
}

const ROLLUP_EXPRS = ['reps * weight', 'reps + sets', 'weight / reps', 'reps *', '', undefined, null, 'bogus + reps', '-(reps + 2) / 2', '__proto__ + reps', 'constructor + 1', 5, 0, true, ' reps ', `1${'0'.repeat(400)}`, 'reps / (sets - sets)', 'rpe - weight * 0.5', '(reps', 'toString']
const FIELD_SCALES = [{ reps: 0, weight: 1, sets: 0 }, {}, { reps: 2, weight: 3, sets: 0, rpe: 1 }, { reps: 9, weight: -2 }, { reps: 0 }, { constructor: 1, reps: 0, weight: 0 }]

async function entriesFixture(load, fail, scale = 1) {
  const { A } = await modules(load, fail)
  const r = random(911)
  rkeys = 0
  const NOW = new Date(2026, 9, 18, 20, 20)
  const now = NOW.getTime()
  const E = (value) => record(value)
  const z = (hhmm) => `2026-10-18T${hhmm}:00.000Z`

  // 04 §5.10's own lists.
  const hand = [
    [],
    ['Curry', 'Soup', 'Curry', '', 'Apple', 'Soup'].map((choice) => E({ date: '2026-10-18', value: 1, choice })),
    [E({ date: '2026-10-18', value: 1500, choice: 'Fiction' }), E({ date: '2026-10-18', value: 3960 }), E({ date: '2026-10-17', value: 2100, choice: 'Papers' }), E({ date: '2026-10-17', value: 600, choice: '' })],
    [E({ date: '2026-10-18' }), E({ date: '2026-10-16' }), E({ date: '2026-10-18' }), E({ value: 1 })],
    [E({ date: '2026-10-18', value: 1500 }), E({ date: '2026-10-16', value: null }), E({ date: '2026-10-18', value: 60 })],
    [{ rkey: 'b', value: { date: '2026-10-18', value: 600, startedAt: z('09:00') } }, { rkey: 'a', value: { date: '2026-10-18', value: 60, createdAt: z('08:00'), choice: 'X', note: 'n' } }],
    [E({ date: '2026-10-18', fields: [{ key: 'reps', value: 5 }, { key: 'weight', value: 800 }] }), E({ date: '2026-10-17', fields: [{ key: 'reps', value: 8 }] }), E({ date: '2026-10-17', fields: [{ key: 'weight', value: 825 }, { key: 'reps', value: null }, { key: 'reps', value: 3 }] })],
    // Seconds that are infinite (a string reads as Number() reads it): two categories tie at
    // Infinity, where the difference is NaN and the names decide. Each has an end, so no
    // session's end is worked out from them (the JS throws there).
    [
      E({ date: '2026-10-18', value: 'Infinity', choice: 'b', startedAt: z('09:00'), endedAt: z('10:00') }),
      E({ date: '2026-10-18', value: 'Infinity', choice: 'a', startedAt: z('11:00'), endedAt: z('12:00') }),
      E({ date: '2026-10-18', value: 5, choice: 'c' }),
      E({ date: '2026-10-17', value: '-Infinity', choice: 'd', endedAt: z('12:00') }),
      E({ date: '2026-10-17', value: '-Infinity', endedAt: z('12:00') }),
    ],
    [E({ date: '2026-10-18', value: 'Infinity', choice: 'a', endedAt: z('10:00') }), E({ date: '2026-10-18', value: '-Infinity', choice: 'a', endedAt: z('10:00') }), E({ date: '2026-10-18', value: 7, choice: 'b' })],
  ]
  const lists = [...hand]
  for (let i = 0; i < Math.round(22 * scale); i++) lists.push(Array.from({ length: r.int(1, 12) }, () => sessionEntry(r, now, r.pick([1, 3, 10]))))
  for (let i = 0; i < Math.round(12 * scale); i++) lists.push(Array.from({ length: r.int(1, 12) }, () => listEntry(r, now, r.pick([1, 6]))))
  for (let i = 0; i < Math.round(24 * scale); i++) lists.push(Array.from({ length: r.int(1, 9) }, () => rowEntry(r, now, r.pick([1, 5]))))

  const pairs = (rows) => rows.map((x) => [x.value.date, num(x.value.value)])
  const cases = lists.map((entries, i) => {
    for (const e of entries) checkEntry(fail, e)
    const at = (e) => entries.indexOf(e)
    const range = [0, 7, 1, 3, 30][i % 5]
    const day = i % 4 === 3 ? '2026-10-17' : '2026-10-18'
    const fieldKey = ['reps', 'weight', 'missing', '5', '__proto__', ''][i % 6]
    const fieldScale = [0, 1, 2, 7, -1][i % 5]
    const rollup = { key: 'volume', label: 'Volume' }
    const expr = ROLLUP_EXPRS[i % ROLLUP_EXPRS.length]
    if (expr !== undefined) rollup.expr = expr
    const fieldScales = FIELD_SCALES[i % FIELD_SCALES.length]
    return {
      entries,
      counts: pairs(A.dailyItemCounts(entries)),
      durations: pairs(A.dailyDurationTotals(entries)),
      choices: A.distributionByChoice(entries).map((c) => [c.label, c.count, num(c.pct)]),
      range,
      within: A.withinRange(entries, range, NOW).map(at),
      categories: A.durationByCategory(entries, { rangeDays: range, now: NOW }).map((c) => [c.label, num(c.seconds), c.count, num(c.pct)]),
      day,
      sessions: A.sessionsForDay(entries, day).map((s) => ({ at: at(s.entry), rkey: s.rkey, startedAt: s.startedAt, endedAt: s.endedAt, seconds: num(s.seconds), category: s.category, note: s.note })),
      fieldKey,
      fieldScale,
      field: pairs(A.fieldSeries(entries, fieldKey, fieldScale)),
      rollup,
      fieldScales,
      rolled: pairs(A.rollupSeries(entries, rollup, fieldScales)),
    }
  })

  // Double stops. The map's keys are put in sorted, so the JS's order (the
  // order they were put in) is the port's (by URI).
  const uris = ['at://did:plc:test/to.atpota.tracker.time/a', 'at://did:plc:test/to.atpota.tracker.time/b', 'at://did:plc:test/to.atpota.tracker.time/c']
  const S = '2026-10-18T19:00:00.000Z'
  const T = '2026-10-18T07:30:00.000Z'
  const stops = [
    {},
    { [uris[0]]: [{ rkey: 'x', value: { startedAt: S, endedAt: '2026-10-18T19:52:00.000Z', value: 2820 } }, { rkey: 'y', value: { startedAt: S, endedAt: '2026-10-18T19:40:00.000Z', value: 2100 } }, { rkey: 'z', value: { startedAt: T, value: 1 } }] },
    { [uris[0]]: [], [uris[1]]: [{ rkey: 'p', value: { startedAt: T, endedAt: T } }] },
  ]
  for (let i = 0; i < Math.round(24 * scale); i++) {
    const map = {}
    for (const uri of uris.slice(0, r.int(1, 3))) {
      const starts = [S, T, '2026-10-17T10:00:00.000Z', '2026-10-17T10:00:00Z', 'nonsense']
      map[uri] = Array.from({ length: r.int(0, 9) }, () => {
        const startedAt = r.pick([...starts, ...starts, undefined, null, ''])
        const endedAt = r.pick(['2026-10-18T19:52:00.000Z', '2026-10-18T19:40:00.000Z', '2026-10-18T19:40:00.000Z', '2026-10-18T20:05:10.500Z', 'x', 'é', 'é', undefined, null, ''])
        return record({ trackerKind: r.pick(['time', 'game', undefined]), date: '2026-10-18', startedAt, endedAt, value: r.pick(RAW_VALUES) })
      })
    }
    stops.push(map)
  }
  const conflicts = stops.map((byTracker) => {
    for (const list of Object.values(byTracker)) for (const e of list) checkEntry(fail, e)
    if (Object.keys(byTracker).join() !== Object.keys(byTracker).sort().join()) fail('findSessionConflicts: put the trackers in by URI')
    return { byTracker, found: A.findSessionConflicts(byTracker).map((c) => ({ trackerUri: c.trackerUri, startedAt: c.startedAt, sessions: c.sessions.map((s) => [s.rkey, s.endedAt, num(s.seconds)]) })) }
  })

  return {
    about:
      'analytics.js over whole entries ({ rkey, value }), in Europe/London with now = 2026-10-18T20:20 local. A number is itself when whole, else the 16 hex digits of its bits. Each case holds `entries` and: counts, dailyItemCounts as [date, n]; durations, dailyDurationTotals as [date, seconds]; choices, distributionByChoice as [label, count, pct]; within, withinRange(entries, range, now) as places; categories, durationByCategory(entries, { rangeDays: range, now }) as [label, seconds, count, pct]; sessions, sessionsForDay(entries, day), each with `at`, the place of its entry; field, fieldSeries(entries, fieldKey, fieldScale) as [date, value]; rolled, rollupSeries(entries, rollup, fieldScales) as [date, value]. conflicts: found = findSessionConflicts(byTracker), each session as [rkey, endedAt, seconds]; the trackers are in URI order.',
    now,
    cases,
    conflicts,
  }
}

/* ---- the rollup engine ---------------------------------------------------------------------- */

// A tree as one line, in the order it is read: `n:<num>`, `v:<name>`, `~`
// (neg) before its operand, an operator before its two sides.
function line(ast, out = []) {
  // Not by recursion: a tree may be 512 deep.
  const stack = [ast]
  while (stack.length) {
    const node = stack.pop()
    if (node.type === 'num') out.push(`n:${num(node.value)}`)
    else if (node.type === 'var') out.push(`v:${node.name}`)
    else if (node.type === 'neg') {
      out.push('~')
      stack.push(node.operand)
    } else {
      out.push(node.op)
      stack.push(node.right, node.left)
    }
  }
  return out.join(' ')
}

function depthOf(ast) {
  let deepest = 0
  const stack = [[ast, 1]]
  while (stack.length) {
    const [node, depth] = stack.pop()
    if (depth > deepest) deepest = depth
    if (node.type === 'neg') stack.push([node.operand, depth + 1])
    else if (node.type === 'op') stack.push([node.left, depth + 1], [node.right, depth + 1])
  }
  return deepest
}

const NAMES = ['reps', 'weight', 'sets', 'a', 'b', 'x', '_', 'e3', 'Reps', 'r2_d2', 'constructor', '__proto__']

// A well-formed expression, with the spacing and the signs a person types.
function someExpr(r, depth = 0) {
  const space = () => r.pick(['', '', ' ', ' ', '  ', '\t', '\n'])
  const factor = () => {
    const roll = r.next()
    if (roll < 0.12 && depth < 4) return `${r.pick(['-', '-', '+'])}${space()}${factor()}`
    if (roll < 0.3 && depth < 4) return `(${space()}${someExpr(r, depth + 1)}${space()})`
    if (roll < 0.65) return r.pick(NAMES)
    return r.pick(['1', '2', '3', '4', '10', '0', '.5', '1.25', '0.1', '007', '3.0', '100', '2.50', '1000000', '0.000001', '12345.6789'])
  }
  let out = factor()
  for (let i = r.int(0, depth ? 2 : 4); i > 0; i--) out += `${space()}${r.pick(['+', '-', '*', '/'])}${space()}${factor()}`
  return out
}

// One edit away from an expression: a character taken out, put in or changed.
function broken(r, expr) {
  const alphabet = ['(', ')', '+', '-', '*', '/', '.', '0', '7', 'a', '_', ' ', '$', 'é', ',', '%', '^', '=', '"', '\\', ' ', '\v', '{']
  const at = r.int(0, expr.length)
  const roll = r.next()
  if (roll < 0.35 && expr.length) return expr.slice(0, at) + expr.slice(at + 1)
  if (roll < 0.75) return expr.slice(0, at) + r.pick(alphabet) + expr.slice(at)
  return expr.slice(0, at) + r.pick(alphabet) + expr.slice(at + 1)
}

async function rollupFixture(load, fail, scale = 1) {
  const { A } = await modules(load, fail)
  const r = random(919)
  const KEYS = ['reps', 'weight']

  // 04 §5.10's rows, then what the grammar's corners hold.
  const exprs = [
    ['reps * weight', KEYS], ['-(reps + 2) / 2 - -3 * +.5', KEYS], ['reps *', KEYS], ['', KEYS], ['1..2', KEYS], ['1.', KEYS], ['a $ b', KEYS], ['(1 + 2', KEYS], ['1 + 2)', KEYS], ['foo', KEYS], ['1 2', KEYS], ['()', KEYS], ['- -1', KEYS],
    ['a / b', []], ['a / b + 1', []], ['2 + 3 * 4 - 6 / 3', []], ['(2 + 3) * (4 - 6) / 3', []], ['1 - 2 - 3', []], ['8 / 2 / 2', []], ['.5 + 1.25', []], ['x', []],
    ['   ', []], ['\t\n\r ', []], ['.', []], ['..', []], ['.5', []], ['5.', []], ['0.5.', []], ['1.2.3', []], ['1e3', []], ['1e3', ['e3']], ['1e', []], ['1 e3', []], ['2x', []], ['2 x', []], ['x2', []], ['_', []], ['__', []], ['_1', []], ['1_000', []],
    ['+', []], ['-', []], ['*', []], ['/', []], ['+ 1', []], ['++1', []], ['+-+-1', []], ['--x', []], ['1 +', []], ['1 + + 2', []], ['1 * / 2', []], ['1 * -2', []], ['1 */ 2', []], ['* 2', []], ['/ 2', []], [') 1', []], ['1 )', []], ['( )', []], ['(', []], [')', []],
    ['((1))', []], ['((1)', []], ['(1))', []], ['(1)(2)', []], ['(1) 2', []], ['1 (2)', []], ['x y', []], ['x (y)', []], ['(x) y', []], ['(1 + 2) * 3)', []], ['((1 + 2) * 3', []], ['(1 + (2 * 3) 4)', []], ['(1 +', []], ['(1 + )', []], ['(+)', []], ['(-)', []],
    ['reps', ['Reps']], ['Reps', ['reps']], ['reps', ['reps', 'reps']], ['reps + foo * bar', KEYS], ['foo + $', KEYS], ['$ + foo', KEYS], ['(foo', KEYS], ['reps )', KEYS], ['1 + 2 3 foo', KEYS], ['(reps weight)', KEYS], ['reps weight', KEYS],
    ['1 ; 2', []], ['a,b', []], ['a % b', []], ['a ^ b', []], ['a = b', []], ['a == b', []], ['a ** b', []], ['a // b', []], ['a + b', []], ['a \v b', []], ['a\f', []], ['"a"', []], ["'a'", []], ['a.b', []], ['a .5', []], ['a.5', []], ['a.', []],
    ['é', []], ['é', []], ['x́ + 1', []], ['ｘ', []], ['１', []], ['٣', []], ['a + б', []], ['​1', []], ['1 ', []], ['﻿1', []],
    ['0', []], ['00', []], ['007', []], ['0.0', []], ['-0', []], ['0 * -1', []], ['1 / 0', []], ['0 / 0', []], ['1 / (2 - 2)', []], ['1 / -0', []], ['-(0)', []],
    [`1${'0'.repeat(400)}`, []], [`-1${'0'.repeat(400)}`, []], [`1${'0'.repeat(400)} + 1`, []], [`1${'0'.repeat(400)} * 0`, []], [`.${'0'.repeat(400)}1`, []], ['9007199254740993', []], ['0.1 + 0.2', []], ['1.7976931348623157e308', []], [`${'9'.repeat(309)}`, []], ['179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497791.999', []],
    ['constructor', []], ['__proto__', []], ['toString + 1', []], ['hasOwnProperty', ['hasOwnProperty']], ['constructor', KEYS], ['__proto__', ['__proto__']],
    [`${'-'.repeat(511)}1`, []], [`${'('.repeat(300)}1${')'.repeat(300)}`, []], [`${'('.repeat(300)}1${')'.repeat(299)}`, []], [`${'('.repeat(299)}1${')'.repeat(300)}`, []], [`${'-('.repeat(250)}x${')'.repeat(250)}`, []], [`${'+'.repeat(600)}1`, []],
    [Array.from({ length: 200 }, () => 'a').join(' + '), []], [Array.from({ length: 256 }, (_, i) => (i % 2 ? 'a' : '2')).join('*'), []], [`${Array.from({ length: 120 }, () => '(a').join(' - ')}${')'.repeat(120)}`, []],
  ]
  for (let i = 0; i < Math.round(260 * scale); i++) {
    const expr = someExpr(r)
    const keys = r.pick([[], [], NAMES, KEYS, ['a', 'b', 'x'], ['reps', 'weight', 'sets']])
    exprs.push([expr, keys])
    exprs.push([broken(r, expr), keys])
    if (r.chance(0.3)) exprs.push([broken(r, broken(r, expr)), keys])
  }

  const VALUES = [
    {}, { reps: 5, weight: 80 }, { reps: 5 }, { a: 3, b: 0 }, { a: 3 }, { x: 7 }, { reps: 0, weight: 0 }, { reps: -0, weight: 5 }, { reps: NaN, weight: 5 }, { reps: Infinity, weight: 2 }, { reps: -Infinity, weight: 2 },
    { reps: 1e308, weight: 1e308 }, { reps: 0.1, weight: 0.2, sets: 3 }, { a: 1e-320, b: 3, x: -2.5 }, { reps: 12, weight: 82.5, sets: 3, a: 2, b: 4, x: 9, _: 1, e3: 1000, Reps: 6, r2_d2: 0.5 },
  ]
  const parse = []
  const evals = []
  for (const [expr, keys] of exprs) {
    if (/[\ud800-\udfff]/.test(expr)) fail(`${JSON.stringify(expr)} holds a character outside the BMP, which the JS names by half of it: leave it out`)
    let ast
    try {
      ast = A.parseRollupExpr(expr, keys)
    } catch (err) {
      if (!(err instanceof Error) || err instanceof RangeError) fail(`parseRollupExpr(${JSON.stringify(expr.slice(0, 40))}) threw ${err}`)
      parse.push({ expr, keys, error: err.message })
      continue
    }
    const depth = depthOf(ast)
    if (depth > 512) fail(`${JSON.stringify(expr.slice(0, 40))}… parses ${depth} deep, past what the Swift port builds (512): leave it out`)
    parse.push({ expr, keys, ast: line(ast) })
    // Every tree is worked out over a few rows, one of them empty.
    for (const values of [VALUES[0], r.pick(VALUES), r.pick(VALUES)]) {
      evals.push({ at: parse.length - 1, values: Object.fromEntries(Object.entries(values).map(([k, v]) => [k, num(v)])), r: num(A.evalRollup(ast, values)) })
    }
  }
  return {
    about:
      'The rollup engine of analytics.js. parse: parseRollupExpr(expr, keys), as `ast` or as the message of the `error` it threw. A tree is one line in the order it is read: n:<number>, v:<name>, ~ (neg) before its operand, an operator before its left and right sides. eval: r = evalRollup(tree, values), the tree being that of the parse row at place `at`. A number is itself when whole, else the 16 hex digits of its bits.',
    parse,
    eval: evals,
  }
}

/* ---- games ------------------------------------------------------------------------------------ */

async function gamesFixture(load, fail, scale = 1) {
  const { A } = await modules(load, fail)
  const r = random(929)
  rkeys = 0

  const cell = (key, value) => ({ key, value })
  const round = (index, mine, opp) => ({ index, fields: [cell('s', mine)], ...(opp === undefined ? {} : { oppFields: [cell('s', opp)] }) })
  // 04 §5.10's match, then one-sided, empty and broken ones.
  const hand = [
    { rounds: [round(0, 140, 100), round(1, 161, 120)] },
    { rounds: [round(0, 140), round(1, 161)] },
    { rounds: [] },
    {},
    { rounds: null },
    { rounds: [round(0, 100, 100)] },
    { rounds: [round(0, 100, 140), round(1, 90, 60)] },
    { rounds: [null, 'x', 5, [], {}, { fields: null }, { fields: [] }, { fields: [null, 's', 5, [], {}] }, round(2, 7, 9)] },
    { rounds: [{ fields: [cell('s', null), cell('s', 50)], oppFields: [cell('t', 3), cell('s', '45')] }, { fields: [cell('s', 'x')], oppFields: [cell('s', true)] }] },
    { rounds: [{ fields: [cell(5, 12), cell('5', 30)], oppFields: [cell(5, 9)] }, { fields: [cell('5', 1)], oppFields: [cell(5.0, 2)] }] },
    { rounds: [round(0, 1e300, 1e300), round(1, 1e300, -1e300)] },
    { rounds: [round(0, 0, 0), round(1, -5, -5)] },
    { value: 301, rounds: [round(0, 140, 100)] },
    // Totals that are NaN (Infinity and -Infinity added; a string cell reads as Number() reads it):
    // NaN equals nothing and is above nothing, so the result goes by the direction alone.
    { rounds: [round(0, 'Infinity', 5), round(1, '-Infinity', 6)] },
    { rounds: [round(0, 'Infinity', '-Infinity'), round(1, '-Infinity', 'Infinity')] },
    { rounds: [round(0, 7, 'Infinity'), round(1, 8, '-Infinity')] },
    { rounds: [{ fields: [cell(2.5, 10)], oppFields: [cell(2.5, 4)] }, { fields: [cell('2.5', 99)] }] },
  ]
  const scorings = [
    undefined, null, {}, { key: 's' }, { key: 's', aggregation: 'sum' }, { key: 's', aggregation: 'last' }, { key: 's', aggregation: 'mean' }, { key: 's', aggregation: 'count' }, { aggregation: 'count' }, { key: '', aggregation: 'sum' },
    { key: 's', aggregation: 'max' }, { key: 's', aggregation: '' }, { key: 's', aggregation: 5 }, { key: 's', aggregation: null }, { key: 5 }, { key: '5', aggregation: 'last' }, { key: 't' }, { key: null }, { key: 0 }, { key: true },
    { key: 's', direction: 'low' }, { key: 's', direction: 'high' }, { key: 's', direction: 'banana' }, { key: 's', direction: '' }, { key: 's', direction: 0 }, { key: 's', direction: null }, { key: 's', direction: 'High' }, { key: 's', aggregation: 'mean', direction: 'low' },
    { key: 's', aggregation: 'count', direction: 'low' }, { key: [], aggregation: 'sum' }, { key: {}, aggregation: 'last' }, { key: 2.5 },
  ]
  const someRound = (i) => {
    if (r.chance(0.04)) return r.pick([null, 'x', {}])
    const cells = () => {
      if (r.chance(0.08)) return r.pick([undefined, null, []])
      return Array.from({ length: r.int(1, 3) }, () => (r.chance(0.05) ? r.pick([null, 5]) : cell(r.pick(['s', 's', 's', 't', 5, '5', null]), r.pick([140, 100, 161, 120, 60, 0, -3, 2.5, '45', null, undefined, true, 'x', 1505, 'Infinity', '-Infinity']))))
    }
    const out = { index: i, fields: cells() }
    if (r.chance(0.75)) out.oppFields = cells()
    return JSON.parse(JSON.stringify(out))
  }
  const sessions = hand.map((value) => record(value))
  for (let i = 0; i < Math.round(56 * scale); i++) {
    const value = { rounds: Array.from({ length: r.int(0, 6) }, (_, k) => someRound(k)) }
    if (r.chance(0.5)) value.result = r.pick(['win', 'loss', 'draw', 'x', ''])
    if (r.chance(0.5)) value.endedAt = '2026-10-18T19:52:00.000Z'
    sessions.push(record(value))
  }
  const totals = []
  sessions.forEach((session, i) => {
    checkEntry(fail, session)
    const picked = i < hand.length ? scorings : [scorings[i % scorings.length], r.pick(scorings), r.pick(scorings)]
    for (const scoring of picked) {
      const scale10 = i < hand.length ? 0 : r.pick([0, 0, 1, 2, 7])
      const row = { at: i, scale: scale10, mine: num(A.gameSessionTotal(session, scoring, { side: 'mine', scale: scale10 })), opp: num(A.gameSessionTotal(session, scoring, { side: 'opp', scale: scale10 })), result: A.deriveGameResult(session, scoring, { scale: scale10 }) }
      if (scoring != null) row.scoring = JSON.parse(JSON.stringify(scoring))
      // With no options the side is mine and the scale 0.
      if (scale10 === 0 && num(A.gameSessionTotal(session, scoring)) !== row.mine) fail('gameSessionTotal: the defaults are no longer mine and scale 0')
      totals.push(row)
    }
  })

  // Tallies over lists of matches.
  const names = [' Sam ', 'Sam', 'Ada', 'Bo', '', undefined, null, 'sam', 'Zoë', 'Zoë', 'ada', '  ', 'Ada ', '10', '9']
  const match = (over) => record(over)
  const lists = [
    [],
    [match({ result: 'win' }), match({ result: 'draw' }), match({ result: 'win' }), match({ result: 'x' })],
    [
      match({ opponent: ' Sam ', result: 'win', endedAt: '2026-10-18T19:52:00.000Z' }),
      match({ opponent: 'Ada', result: 'loss', endedAt: '2026-10-18T19:52:00.000Z' }),
      match({ opponent: 'Sam', result: 'draw' }),
      match({ opponent: 'Bo' }),
      match({ result: 'win' }),
    ],
  ]
  for (let i = 0; i < Math.round(28 * scale); i++) {
    lists.push(
      Array.from({ length: r.int(0, 12) }, () => {
        const value = { date: r.chance(0.9) ? `2026-10-${two(r.int(1, 18))}` : r.pick([undefined, null, '', 'junk']), opponent: r.pick(names), rounds: Array.from({ length: r.int(0, 3) }, (_, k) => someRound(k)) }
        if (r.chance(0.8)) value.result = r.pick(['win', 'win', 'loss', 'draw', 'x', '', 'Win', null, 0, 1, true])
        if (r.chance(0.6)) value.endedAt = r.pick(['2026-10-18T19:52:00.000Z', ''])
        if (r.chance(0.4)) value.value = r.pick([301, 0, null, '45', 1505, -20, 'Infinity', 'x'])
        return record(value)
      }),
    )
  }
  const tallies = lists.map((entries, i) => {
    for (const e of entries) checkEntry(fail, e)
    const scoring = [{ key: 's' }, { key: 's', aggregation: 'mean' }, undefined, { key: 's', aggregation: 'count' }, { key: 't', aggregation: 'last' }][i % 5]
    const scale10 = [0, 1, 0, 2][i % 4]
    const out = {
      entries,
      finished: entries.map((e) => A.isFinishedMatch(e)),
      record: A.winLossRecord(entries).map((x) => [x.label, x.count, num(x.pct)]),
      headToHead: A.headToHead(entries).map((x) => [x.opponent, x.wins, x.losses, x.draws, x.games]),
      scale: scale10,
      scores: A.sessionScoreSeries(entries, scoring, { scale: scale10 }).map((x) => [x.value.date, num(x.value.value)]),
    }
    if (scoring) out.scoring = scoring
    return out
  })
  return {
    about:
      'The game helpers of analytics.js. sessions: matches as entries ({ rkey, value }). totals: for the session at place `at`, a `scoring` (absent: none) and a `scale`: mine and opp, gameSessionTotal(session, scoring, { side, scale }) (null: no total), and result, deriveGameResult (null: none). tallies: over `entries`: finished, isFinishedMatch of each; record, winLossRecord as [label, count, pct]; headToHead as [opponent, wins, losses, draws, games]; scores, sessionScoreSeries(entries, scoring, { scale }) as [date, total]. A number is itself when whole, else the 16 hex digits of its bits.',
    sessions,
    totals,
    tallies,
  }
}

/* ---- two whole accounts ------------------------------------------------------------------------ */

function accountAnswers(M, A, fail, trackers, entriesByTracker, now) {
  const today = keyOf(now)
  const pairs = (rows) => rows.map((x) => [x.value.date, num(x.value.value)])
  const out = {}
  for (const t of trackers) {
    const entries = entriesByTracker[t.uri] || []
    for (const e of entries) checkEntry(fail, e)
    const v = t.value || {}
    const period = M.habitPeriod(t)
    const target = M.habitTarget(t)
    const scale = v.scale || 0
    const counts = A.dailyItemCounts(entries)
    const answer = {
      period,
      target,
      rate: M.habitRate(t),
      multi: M.habitMultiPerDay(t),
      perDayMax: M.habitPerDayMax(t),
      reached: M.goalReached(t, entries),
      // Over the entries as they are, and over the days that hold any.
      streak: M.habitStreak(entries, period, target, now),
      dayStreak: M.habitStreak(counts, period, target, now),
      success: M.successCount(entries, period, target),
      logged: M.loggedPeriodCount(entries, period),
      progress: [num(M.periodProgress(entries, period, target, now).count), M.periodProgress(entries, period, target, now).met],
      sum: num(M.targetCurrentScaled(entries, 'sum', 0)),
      latest: num(M.targetCurrentScaled(entries, 'latest', 0)),
      mean: num(M.meanScaled(entries)),
      max: num(M.allTimeMaxScaled(entries)),
      week: M.entriesInScope(entries, { period: 'week', scope: 'current' }, now).length,
      counts: pairs(counts),
      durations: pairs(A.dailyDurationTotals(entries)),
      series: A.series(entries, { rangeDays: 14, scale, now }).map((x) => [x.key, time(x.date), num(x.value)]),
      filled: A.series(counts, { rangeDays: 14, fill: true, empty: 0, now }).map((x) => [x.key, time(x.date), num(x.value), x.empty ? 1 : 0]),
      bars: A.buckets(entries, { period: 'week', aggregation: 'sum', rangeDays: 56, scale, fill: true, empty: null, now }).map((b) => [b.key, time(b.date), num(b.value), b.label, b.empty ? 1 : 0]),
      months: A.buckets(counts, { period: 'month', aggregation: 'mean', now }).map((b) => [b.key, time(b.date), num(b.value), b.label]),
      cells: A.calendarCells(entries, { weeks: 2, scale, now }).map((c) => [c.key, time(c.date), c.value == null ? '' : num(c.value), c.today ? 1 : 0, c.future ? 1 : 0, c.weekday].join('|')),
      choices: A.distributionByChoice(entries).map((c) => [c.label, c.count, num(c.pct)]),
      categories: A.durationByCategory(entries, { rangeDays: 7, now }).map((c) => [c.label, num(c.seconds), c.count, num(c.pct)]),
      sessions: A.sessionsForDay(entries, today).map((s) => ({ rkey: s.rkey, startedAt: s.startedAt, endedAt: s.endedAt, seconds: num(s.seconds), category: s.category, note: s.note })),
    }
    if (Array.isArray(v.fields)) {
      const fieldScales = {}
      for (const f of v.fields) fieldScales[f.key] = f.scale || 0
      answer.fields = v.fields.map((f) => [f.key, pairs(A.fieldSeries(entries, f.key, f.scale || 0))])
      answer.rollups = (v.rollups || []).map((def) => [def.key, pairs(A.rollupSeries(entries, def, fieldScales))])
    }
    if (t.substrate === 'game' || /tracker\.game\//.test(t.uri)) {
      const roundScale = (v.roundFields || []).find((f) => f.key === v.scoring?.key)?.scale || 0
      answer.game = {
        scale: roundScale,
        totals: entries.map((e) => [num(A.gameSessionTotal(e, v.scoring, { side: 'mine', scale: roundScale })), num(A.gameSessionTotal(e, v.scoring, { side: 'opp', scale: roundScale })), A.deriveGameResult(e, v.scoring, { scale: roundScale }), A.isFinishedMatch(e)]),
        record: A.winLossRecord(entries).map((x) => [x.label, x.count, num(x.pct)]),
        headToHead: A.headToHead(entries).map((x) => [x.opponent, x.wins, x.losses, x.draws, x.games]),
        scores: pairs(A.sessionScoreSeries(entries, v.scoring, { scale: roundScale })),
      }
    }
    out[t.uri] = answer
  }
  const conflicts = A.findSessionConflicts(entriesByTracker).map((c) => ({ trackerUri: c.trackerUri, startedAt: c.startedAt, sessions: c.sessions.map((s) => [s.rkey, s.endedAt, num(s.seconds)]) }))
  return { now: now.getTime(), trackers: out, conflicts }
}

async function accountsFixture(load, fail) {
  const { M, A } = await modules(load, fail)
  const models = await load('ios/Tools/models-fixture.mjs')
  const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
  const built = '2026-10-18T20:20'
  const preview = {}
  for (const variant of ['artboard', 'dashboards']) {
    const f = buildFixture(PREVIEW_DID, new Date(built), { variant })
    preview[variant] = accountAnswers(M, A, fail, f.snapshot.trackers, f.snapshot.entriesByTracker, new Date(f.now))
  }
  return {
    about:
      'metrics.js and analytics.js over two whole accounts, by tracker URI. models: the trackers and entries of models-fixture.json at its `now`. preview: the `artboard` and `dashboards` variants of preview-london-2026-10-18T2020.json at their `now`. For each tracker: the cadence readers and goalReached; habitStreak over the entries (streak) and over dailyItemCounts (dayStreak), successCount, loggedPeriodCount, periodProgress as [count, met], each at the tracker\'s own period and target; targetCurrentScaled (sum, latest), meanScaled, allTimeMaxScaled; week, how many entries entriesInScope keeps for this week; counts and durations, the daily projections as [date, value]; series (14 days, the tracker\'s scale) as [key, date, value]; filled, the counts over 14 days with fill; bars, weeks over 56 days with fill and gaps, as [key, date, value, label, empty]; months, the counts by month as a mean; cells, two weeks of the calendar; choices; categories over 7 days; sessions, today\'s. A dataset also has fields and rollups, each [key, series]; a game has its totals as [mine, opp, result, finished] and its tallies. conflicts: findSessionConflicts over the account (compare by tracker URI: the JS walks the map in the order it was filled).',
    models: accountAnswers(M, A, fail, models.trackers, models.entriesByTracker, models.NOW),
    preview,
  }
}

/* ---- registration ------------------------------------------------------------------------------ */

export const builders = { ZONES, metricsFixture, chartsFixture, trackersFixture, entriesFixture, rollupFixture, gamesFixture, accountsFixture }

export default function register({ fixture, load, atClock, fail, LONDON }) {
  ZONES.forEach((entry, index) => {
    fixture(`js-analytics-metrics-${entry.name}`, () => metricsFixture(load, atClock, fail, entry, 801 + index), { zone: entry.zone, depth: 2 })
    fixture(`js-analytics-charts-${entry.name}`, () => chartsFixture(load, fail, entry, 821 + index), { zone: entry.zone, depth: 2 })
  })
  fixture('js-analytics-trackers', () => trackersFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-analytics-entries', () => entriesFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-analytics-rollup', () => rollupFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-analytics-games', () => gamesFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-analytics-accounts', () => accountsFixture(load, fail), { zone: LONDON, depth: 3 })
}

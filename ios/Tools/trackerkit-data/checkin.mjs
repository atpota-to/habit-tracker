// F-checkin (04 §5.2, §5.3, §5.5; unit 2f): what the web's own checkin.js and
// checkinFlowMerge.js answer, so CheckinModel, CheckinQueue, CheckinStreak
// and OccurrenceMerge are checked against the JS row by row.
//
//   js-checkin-model.json     checkin.js's helpers, in Europe/London: its
//                             constants, days, instants, clocks, schedules,
//                             the seeded draw, rkeys, readOccurrence,
//                             withoutDeviceFields, isPaused, occurrencesFor
//                             and nextOccurrenceN
//   js-checkin-states.json    occurrenceStates with slotProgress, catchUpFor,
//                             nextOccurrence and startTarget over drawn
//                             check-ins, devices, records and moments, and
//                             rankCheckins, in Europe/London
//   js-checkin-streaks.json   streak, in Europe/London
//   js-checkin-santiago.json  the states, the hero and the streak again in
//                             America/Santiago, around the two days of 2026
//                             its clocks change at midnight
//   js-checkin-queue.json     queueFor and progressFor
//   js-checkin-merge.json     checkinFlowMerge.js: mergeOccurrenceValues and
//                             sameOccurrence
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random: every moment is built from a day and a
// clock in the zone the file is written in.
//
// How values are spelled:
// - a moment is whole milliseconds since 1970;
// - a key whose value is null, undefined or false in a slot is left out;
// - a record a slot, a start or a queue item holds is its index in the list
//   of records (or trackers) the case was handed: the JS hands back the very
//   object, so the index names it, two equal records included;
// - a slot's `checkin`, `kind` and `rkey` are not written: the exporter
//   checks that each is the case's id, the normalized kind and
//   `occurrenceRkey(id, date, n)`, and the suites check the same of the
//   port.
// The suites that read these are CheckinModelTests, CheckinStreakTests and
// CheckinFlowMergeTests (JSCheckinFixture.swift).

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
  // `k` items of a list, each at most once, in the list's order.
  const some = (list, k) => {
    const chosen = new Set()
    while (chosen.size < Math.min(k, list.length)) chosen.add(int(0, list.length - 1))
    return [...chosen].sort((a, b) => a - b).map((i) => list[i])
  }
  return { next, int, pick, some, chance: (p) => next() < p }
}

// How much is drawn. The committed files are one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

// A row with the keys whose value is undefined left out, in the order given.
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which checkin.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))

/* ---- days and moments, in the zone the file is written in ------------------- */

const pad = (n) => String(n).padStart(2, '0')
// Plain calendar maths at UTC noon, independent of the module under test.
const utcDay = (day, n) => {
  const [y, m, d] = day.split('-').map(Number)
  return new Date(Date.UTC(y, m - 1, d + n, 12)).toISOString().slice(0, 10)
}
// The local moment `hm` on `day`, as the JS's own `new Date(y, m, d, h, mi)`.
const at = (day, hm) => {
  const [y, mo, d] = day.split('-').map(Number)
  const [h, m] = hm.split(':').map(Number)
  return new Date(y, mo - 1, d, h, m)
}
const msOf = (d) => (d == null ? undefined : d.getTime())

/* ---- timestamps ---------------------------------------------------------------- */

// The timestamps JSDate.parse reads (01 §3.6): a date, or a date and a time
// with a T or a space between, with or without an offset.
const ISO_STAMP = /^\d{4}-\d{2}-\d{2}(?:[Tt ]\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:[Zz]|[+-]\d{2}(?::?\d{2})?)?)?$/
// What is no time at all, to V8 and to the port.
const BROKEN_STAMPS = ['garbage', 'nope', ' ', '2026-13-01T00:00:00Z', '2026-10-18T25:00:00Z', ' 2026-10-18T20:31:00Z', '2026-10-18T20', 'yesterday', 'Invalid Date']

// Stops on a string only V8's older parser reads: JSDate.parse would give no
// time where the JS gives one, and the row would be wrong on purpose.
function stampGuard(fail) {
  for (const s of BROKEN_STAMPS) if (!Number.isNaN(Date.parse(s))) fail(`${JSON.stringify(s)} is a time to V8: it is no broken stamp`)
  return (s) => {
    if (typeof s === 'string' && s && !Number.isNaN(Date.parse(s)) && !ISO_STAMP.test(s)) fail(`${JSON.stringify(s)} is a time only V8's older parser reads`)
    return s
  }
}

// `stamp(ms)`: an instant written as `stampOf` draws it, checked by the guard.
function stamper(r, fail) {
  const guard = stampGuard(fail)
  return (ms) => guard(stampOf(r, ms))
}

// An instant written the ways a record can hold it.
function stampOf(r, ms) {
  const d = new Date(ms)
  const iso = d.toISOString()
  const local = `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`
  switch (r.int(0, 9)) {
    case 5:
      // No offset: local time.
      return `${local}:${pad(d.getSeconds())}`
    case 6:
      return local
    case 7: {
      // The same instant on another meridian.
      const minutes = r.pick([60, -180, 330, -240])
      const shifted = new Date(ms + minutes * 60000).toISOString().slice(0, 19)
      const abs = Math.abs(minutes)
      return `${shifted}${minutes < 0 ? '-' : '+'}${pad(Math.floor(abs / 60))}:${pad(abs % 60)}`
    }
    case 8:
      // A space where the T is, local time, as Postgres prints it.
      return `${local.replace('T', ' ')}:${pad(d.getSeconds())}`
    default:
      return iso
  }
}

/* ---- check-ins, devices and records ---------------------------------------------- */

const TIME_POOL = ['07:00', '07:00', '12:00', '18:00', '20:30', '20:30', '21:00', '23:30', '00:30', '01:30', '02:30', '7:05', '06:00', '09:00', '13:00', '22:15', '23:59', '00:00']
const BAD_TIMES = ['7:5', '24:00', '25:00', 'abc', null, 730, ' 20:30 ', '']
const WINDOWS = [
  { from: '10:00', to: '20:00' }, { start: '10:00', end: '20:00' }, { from: '22:00', to: '02:00' }, { from: '20:00', to: '02:00' },
  { start: '00:00', end: '06:00' }, { from: '09:00', to: '09:00' }, { start: 'nope' }, { from: '24:00', to: '10:00' }, { from: '10:00', to: '24:00' },
  { start: '08:30', end: '21:45' }, { from: '23:00', to: '00:30' }, { start: null, from: '11:00', to: '15:00' }, { start: 5, end: '12:00' },
  { from: '23:30', to: '23:31' }, { from: '00:00', to: '23:59' }, 'x', null, [],
]

function drawDevice(r, kind) {
  if (r.chance(0.08)) return null
  if (r.chance(0.05)) return {}
  const times = r.chance(0.12) ? [...r.some(TIME_POOL, r.int(0, 2)), r.pick(BAD_TIMES)] : r.some(TIME_POOL, r.int(kind === 'times' ? 1 : 0, 4))
  return row({
    times: kind === 'times' || r.chance(0.15) ? times : undefined,
    window: kind === 'random' || r.chance(0.15) ? r.pick(WINDOWS) : undefined,
    remind: r.chance(0.3) ? true : undefined,
  })
}

// Pause stretches around a day: open, closed, backwards, garbage.
function drawPauses(r, center, stamp) {
  const out = []
  for (let i = r.int(1, 2); i > 0; i--) {
    const a = at(utcDay(center, r.int(-12, 1)), r.pick(['00:00', '08:00', '09:00', '12:00', '20:00', '23:30'])).getTime()
    const b = a + r.int(1, 9) * 86400000 + r.int(-12, 12) * 3600000
    switch (r.int(0, 9)) {
      case 0: out.push({ start: stamp(b), end: stamp(a) }); break
      case 1: out.push({ start: r.pick(BROKEN_STAMPS), end: stamp(b) }); break
      case 2: out.push(r.pick([null, 5, 'x', { end: stamp(b) }])); break
      case 3: case 4: out.push({ start: stamp(a) }); break
      case 5: out.push({ start: stamp(a), end: null }); break
      case 6: out.push({ start: stamp(a), end: r.pick(BROKEN_STAMPS) }); break
      case 7: out.push({ start: stamp(a), end: stamp(a) }); break // empty: dropped
      default: out.push({ start: stamp(a), end: stamp(b) })
    }
  }
  return out
}

function drawSchedule(r) {
  const kind = r.pick(['times', 'times', 'times', 'random', 'random', 'count', 'count', 'count', 'anytime', 'hourly', undefined])
  const daily = kind === 'times' || kind === 'random'
  return row({
    kind,
    count: r.chance(0.75) ? r.pick([1, 1, 1, 2, 2, 3, 4]) : r.chance(0.85) ? r.pick([undefined, 0, 2.5, '3', -1, null, 3.0]) : r.pick([24, 30]),
    period: kind === 'count' ? r.pick(['week', 'week', 'day', undefined, 'month']) : r.chance(0.08) ? 'week' : undefined,
    days: (daily && r.chance(0.3)) || r.chance(0.05) ? r.pick([[1, 2, 3, 4, 5], [3], [6, 7], [9], [7, 1, 1, 'x', 3.5], [], [1, 3, 5, 7], 'weekdays']) : undefined,
  })
}

function drawCheckin(r, id, center, stamp) {
  const schedule = r.chance(0.97) ? drawSchedule(r) : r.pick([null, 'x', []])
  return row({
    id,
    schedule,
    paused: r.chance(0.12) ? r.pick([true, true, true, 'true', 1]) : r.chance(0.15) ? false : undefined,
    pauses: r.chance(0.22) ? drawPauses(r, center, stamp) : undefined,
  })
}

// A stored occurrence of `id` on `day`, number `n`, in one of the shapes a
// store or a bare value takes.
function drawRecord(r, id, day, n, stamp) {
  const startHm = r.pick(['06:55', '07:05', '07:30', '11:40', '12:10', '17:55', '20:20', '20:31', '20:35', '21:00', '22:30', '23:50'])
  let start = at(day, startHm).getTime()
  // A catch-up begun the next morning, or a night moment begun after midnight.
  if (r.chance(0.1)) start = at(utcDay(day, 1), r.pick(['00:20', '01:20', '06:30', '08:50', '11:50'])).getTime()
  const startedAt = r.chance(0.06) ? r.pick(BROKEN_STAMPS) : stamp(start)
  const finishedAt = r.chance(0.62) ? stamp(start + r.int(1, 90) * 60000) : r.chance(0.12) ? r.pick([...BROKEN_STAMPS, null, '']) : undefined
  const value = row({ checkin: id, date: day, n, startedAt, finishedAt })
  const rkey = `${id}-${day}-${n}`
  const uri = `at://${DID}/${NS}.checkin/${rkey}`
  switch (r.int(0, 19)) {
    case 5: case 6: return { uri, rkey, value: { $type: `${NS}.checkin`, ...value } } // as the store holds it
    case 0: return { rkey, value: row({ startedAt, finishedAt }) } // placed by its rkey
    case 1: return { uri, value: row({ startedAt, finishedAt }) } // placed by its URI
    case 2: return value // a bare value
    case 3: return { uri, rkey: 'other', value: row({ startedAt, finishedAt }) } // a key that names nothing: never looked up by its URI
    case 4: return { uri, rkey, value: { ...value, n: r.pick([0, 100, '1', 1.5]) } } // n wrong in the value: placed by its rkey
    default: return { rkey, value }
  }
}

// What else a store holds beside one check-in's occurrences.
function strangers(r, id, center, stamp) {
  const day = utcDay(center, r.int(-3, 0))
  const s = stamp(at(day, '20:31').getTime())
  const out = [
    { uri: `at://${DID}/${NS}.checkin/${id}-x-${day}-1`, rkey: `${id}-x-${day}-1`, value: { checkin: `${id}-x`, date: day, n: 1, startedAt: s, finishedAt: s } },
    { rkey: `${id}-${day}-2`, value: { checkin: 'other', date: day, n: 2, startedAt: s, finishedAt: s } },
    { rkey: `other-${day}-1`, value: { checkin: id, date: day, n: 3, startedAt: s, finishedAt: s } },
    { rkey: `${id}-${day}-4`, value: { checkin: id, date: '2026-02-30', n: 4, startedAt: s } },
    { rkey: `${id}-${day}-5`, value: { checkin: 'Bad Id', date: day, n: 5, startedAt: s, finishedAt: s } },
    { value: { checkin: id } },
    {},
    { value: null },
    { value: [] },
    { value: 'x', rkey: `${id}-${day}-6` },
  ]
  return r.some(out, r.int(1, 4))
}

// One check-in id's records from `span` days before `center` to two after.
function drawPool(r, id, center, stamp, { span = 12, density = 0.5, finish = 0.62 } = {}) {
  const recs = []
  for (let i = -span; i <= 2; i++) {
    const day = utcDay(center, i)
    // Now and then a day near the lexicon's last n (99).
    let n = r.chance(0.03) ? 96 : 0
    const stop = n + 4
    while (n < stop && n < 99 && r.chance(i > 0 ? density / 3 : density)) {
      n = Math.min(99, n + (r.chance(0.85) ? 1 : 2))
      const rec = drawRecord(r, id, day, n, stamp)
      // A run of kept days: most of a dense pool is finished.
      if (r.chance(finish) && rec.value && typeof rec.value === 'object' && rec.value.checkin === id && rec.value.finishedAt === undefined) rec.value.finishedAt = rec.value.startedAt
      recs.push(rec)
    }
  }
  return [...recs, ...strangers(r, id, center, stamp)]
}

/* ---- the answers, as the suites read them ---------------------------------------- */

// A slot of occurrencesFor, without what the exporter checks itself.
function slotOut(fail, C, o, id, kind) {
  if (o.checkin !== id || o.kind !== kind) fail(`a slot of ${id} says ${o.checkin}, ${o.kind}`)
  const rkey = o.n && o.date ? C.occurrenceRkey(id, o.date, o.n) : null
  if (o.rkey !== rkey) fail(`a slot's rkey ${o.rkey} is not ${rkey}`)
  if (o.period !== 'day' && o.period !== 'week') fail(`a slot's period is ${o.period}`)
  if (typeof o.periodStart !== 'string') fail(`a slot's periodStart is ${o.periodStart}`)
  return row({ slot: o.slot, date: o.date ?? undefined, n: o.n ?? undefined, at: msOf(o.at), week: o.period === 'week' || undefined, start: o.periodStart })
}

// A slot state, with its record as an index into `records`.
function stateOut(fail, C, o, records, id, kind) {
  if ((o.record ?? null) !== (o.occurrence?.record ?? null) || o.finished !== (o.occurrence?.finished ?? false)) fail('a slot whose record and occurrence disagree')
  const record = o.record ? records.indexOf(o.record) : undefined
  if (record === -1) fail('a slot holds a record it was not handed')
  if (!(o.closesAt instanceof Date)) fail(`a slot of ${id} closes at ${o.closesAt}`)
  return row({
    ...slotOut(fail, C, o, id, kind),
    record,
    finished: o.finished || undefined,
    opens: msOf(o.opensAt),
    closes: msOf(o.closesAt),
    extra: o.extra || undefined,
    state: o.state,
    catchUp: o.catchUp || undefined,
    rank: o.rank,
  })
}

/* ---- js-checkin-model ---------------------------------------------------------- */

const EXPORTS = [
  'SCHEDULE_KINDS', 'OCCURRENCE_STATES', 'CATCH_UP_UNTIL', 'STARTED_GRACE_MINUTES', 'DEFAULT_RANDOM_WINDOW', 'SECONDS_PER_CARD', 'MAX_COUNT', 'MAX_N', 'CHECKIN_ID_RE',
  'dayKey', 'isDay', 'parseDay', 'addDays', 'isoWeekday', 'weekStart', 'weekDays', 'parseClock', 'atClock', 'hhmm',
  'DEVICE_ONLY_KEYS', 'withoutDeviceFields', 'isValidCheckinId', 'normalizeSchedule', 'runsOn', 'isPaused',
  'seedFor', 'lcg', 'randomMinutes', 'occurrenceRkey', 'parseOccurrenceRkey', 'readOccurrence', 'nextOccurrenceN',
  'occurrencesFor', 'occurrenceStates', 'catchUpFor', 'nextOccurrence', 'rankCheckins', 'soonestCheckin', 'startTarget', 'slotProgress',
  'asksAgainAfterLogging', 'queueFor', 'progressFor', 'streak',
]

const DAYS = [
  '2026-10-18', '2026-10-19', '2026-10-25', '2026-10-24', '2026-03-29', '2026-03-28', '2026-12-31', '2027-01-01', '2028-02-29', '2028-03-01',
  '2026-02-28', '2026-03-01', '2026-02-29', '2026-02-30', '2026-04-31', '2026-13-01', '2026-00-10', '2026-01-00', '2026-01-32', '2026-1-01',
  '2026-10-18T00:00', '', ' 2026-10-18', '2026-10-18 ', '0099-12-31', '0100-01-01', '0100-03-01', '1000-01-01', '1000-01-06', '0999-12-31',
  '1582-10-10', '1900-02-29', '2000-02-29', '9999-12-31', '9999-12-26', '١٢٣٤-٠١-٠١', '２０２６-１０-１８', 'abcd-ef-gh', '2026/10/18', '+02026-10-18',
]
const ADDS = [0, 1, -1, 1.7, -1.7, 0.5, -0.5, 6, -6, 7, 30, -400, 2900000, 3000000, -800000, 1e9]
const CLOCKS = ['00:00', '01:30', '02:30', '12:00', '23:59', '24:00', '7:5', 0, 90, 1439, 1440, 1500, 2879, 2.9, -5, 1e9]

const CLOCK_TEXT = [
  '07:00', '7:00', ' 20:30 ', '00:00', '23:59', '24:00', '24:01', '12:60', '7:5', '', 'x', '1:00', '01:0', '001:00', '23:5', '\t07:00\n',
  '07:00 ', '　07:00', '﻿07:00', '​07:00', '07:00 am', '٠٧:٠٠', '０７:００', '-1:00', '+7:00', '7:00:00', '7.00', '19:59', '20:00',
  '23:60', '2:30', '29:00', '24:00 ', ' 24:00', '24:00:00', '0:00', '9:59', '10:0', '1:5', '  12:00', '12:00\r', '00:00 ', 'one:00', ':30', '12:',
]

async function modelFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const C = await load('src/utils/checkin.js')
  readsAll(fail, 'checkin.js', C, EXPORTS)
  const r = random(301 + seed)
  const stamp = stamper(r, fail)

  const constants = {
    kinds: C.SCHEDULE_KINDS, states: C.OCCURRENCE_STATES, catchUpUntil: C.CATCH_UP_UNTIL, grace: C.STARTED_GRACE_MINUTES,
    window: C.DEFAULT_RANDOM_WINDOW, secondsPerCard: C.SECONDS_PER_CARD, maxCount: C.MAX_COUNT, maxN: C.MAX_N,
    idPattern: C.CHECKIN_ID_RE.source, deviceOnly: C.DEVICE_ONLY_KEYS,
  }

  /* -- days -------------------------------------------------------------------- */

  const dayList = [...DAYS]
  const randomDay = () => {
    const y = r.chance(0.8) ? r.int(2024, 2030) : r.int(100, 9999)
    return `${String(y).padStart(4, '0')}-${pad(r.int(1, 12))}-${pad(r.int(1, r.chance(0.9) ? 28 : 31))}`
  }
  while (dayList.length < 70 * times) dayList.push(r.chance(0.85) ? randomDay() : utcDay('2026-10-25', r.int(-200, 200)))
  const days = dayList.map((d) => {
    const isDay = C.isDay(d)
    return row({
      d,
      isDay,
      parse: msOf(C.parseDay(d)) ?? null,
      wd: C.isoWeekday(d),
      ws: C.weekStart(d),
      week: C.weekDays(d),
      add: isDay ? ADDS.map((n) => C.addDays(d, n)) : undefined,
      clock: isDay ? CLOCKS.map((c) => msOf(C.atClock(d, c)) ?? null) : undefined,
    })
  })
  for (const d of dayList) if (!C.isDay(d) && (C.addDays(d, 1) !== null || C.atClock(d, '12:00') !== null)) fail(`${d} is no day, yet it moves`)

  /* -- instants ---------------------------------------------------------------- */

  const instants = [
    Date.parse('2026-10-18T19:20:00Z'), Date.parse('2026-10-18T23:00:00Z'), Date.parse('2026-10-18T22:59:59.999Z'), Date.parse('2026-10-25T00:30:00Z'),
    Date.parse('2026-10-25T01:30:00Z'), Date.parse('2026-03-29T00:59:59Z'), Date.parse('2026-03-29T01:00:00Z'), Date.parse('2026-12-31T23:59:59Z'),
    0, -1, 86399999, Date.parse('2000-02-29T12:00:00Z'), Date.parse('1999-12-31T23:59:59.999Z'),
  ]
  while (instants.length < 50 * times) instants.push(Date.parse('2026-01-01T00:00:00Z') + Math.floor(r.next() * 3 * 365 * 86400000))
  const dates = instants.map((t) => {
    const d = new Date(t)
    return { t, key: C.dayKey(d), hhmm: C.hhmm(d), parse: msOf(C.parseDay(d)) ?? null, add: C.addDays(d, 1), back: C.addDays(d, -7) }
  })

  /* -- clocks ------------------------------------------------------------------ */

  const clockList = [...CLOCK_TEXT]
  while (clockList.length < 70 * times) clockList.push(`${r.chance(0.5) ? pad(r.int(0, 29)) : r.int(0, 29)}:${r.chance(0.9) ? pad(r.int(0, 65)) : r.int(0, 9)}`)
  const clocks = clockList.map((s) => [s, C.parseClock(s)])

  /* -- schedules --------------------------------------------------------------- */

  const scheduleList = [
    null, 'x', [], 5, {}, { kind: 'hourly' }, { kind: 'count', count: 0 }, { kind: 'count', count: 30 }, { kind: 'count', count: 2.5 }, { kind: 'count', count: '3' },
    { kind: 'count', count: 3.0 }, { kind: 'count', count: 1e300 }, { kind: 'count', count: -1e300 }, { kind: 'count', count: true },
    { kind: 'count', period: 'month' }, { kind: 'count', period: 'week' }, { kind: 'count', period: 'WEEK' }, { kind: 'times', days: [7, 1, 1, 9, 0, 'x', 3.5] },
    { kind: 'times', days: [9] }, { kind: 'times', days: 'weekdays' }, { kind: 'times', days: [3.0, 2, 2e0, '1', true, null] }, { kind: 'Times' }, { kind: 3 },
    { kind: 'random', count: 3, days: [1] }, { kind: 'anytime', days: [1] }, { kind: 'count', days: [1] }, { kind: 'times', count: null }, { kind: ['times'] },
  ]
  while (scheduleList.length < 60 * times) scheduleList.push(drawSchedule(r))
  const week = Array.from({ length: 7 }, (_, i) => utcDay('2026-10-12', i))
  const schedules = scheduleList.map((s) => ({ s, r: C.normalizeSchedule(s), runs: week.map((d) => C.runsOn({ schedule: s }, d)) }))

  /* -- the seeded draw ------------------------------------------------------------ */

  const seedPairs = [
    ['mood-sample', '2026-10-18'], ['mood-sample', '2026-10-19'], ['a', '2026-10-18'], ['evening', '2026-01-01'], ['night', '2026-10-18'],
    ['x', '2026-10-18'], ['é', '2026-10-18'], ['é', '2026-10-18'], ['😀', '2026-10-18'], ['', ''], ['a|b', 'c'], ['\u0000', '￿'],
  ]
  const IDS = ['mood-sample', 'night', 'energy', 'tight', 'x', 'a', 'w-1', 'mood']
  while (seedPairs.length < 40 * times) seedPairs.push([r.pick(IDS), utcDay('2026-10-18', r.int(-400, 400))])
  const seeds = seedPairs.map(([id, date]) => [id, date, C.seedFor(id, date)])
  const lcgs = [0, 1, 7, 12345, 4041516563, 0xffffffff, 2147483648].map((s) => {
    const next = C.lcg(s)
    return [s, Array.from({ length: 6 }, () => next())]
  })
  const drawList = [
    ['mood-sample', '2026-10-18', 3, { from: '10:00', to: '20:00' }], ['mood-sample', '2026-10-19', 3, null], ['night', '2026-10-18', 3, { from: '20:00', to: '02:00' }],
    ['mood-sample', '2026-10-18', 3, { start: '22:00', end: '02:00' }], ['tight', '2026-10-18', 24, { start: '10:00', end: '10:10' }], ['x', '2026-10-18', 0, null],
    ['energy', '2026-10-18', 3, { from: '10:00', to: '20:00' }], ['mood-sample', '2026-10-18', 1, null], ['mood-sample', '2026-10-18', 5, { from: '08:30', to: '21:45' }],
    ['a', '2026-10-18', 3, { from: '10:00', to: '24:00' }], ['a', '2026-10-18', 3, { from: '24:00', to: '10:00' }], ['x', '2026-10-18', 'two', null],
    ['x', '2026-10-18', 99, null], ['x', '2026-10-18', 2.5, null], ['x', '2026-10-18', -3, null], ['x', '2026-10-18', null, 'x'], ['x', '2026-10-18', 2.0, []],
    ['x', '2026-10-18', 4, { start: 'nope', from: '06:00', to: '07:00' }], ['x', '2026-10-18', 4, { start: null, from: '06:00', to: '07:00' }],
  ]
  while (drawList.length < 60 * times) drawList.push([r.pick(IDS), utcDay('2026-10-18', r.int(-60, 60)), r.pick([1, 2, 3, 3, 4, 6, 24]), r.pick(WINDOWS)])
  const draws = drawList.map(([id, date, count, window]) => [id, date, count, window, C.randomMinutes(id, date, count, window)])

  /* -- rkeys --------------------------------------------------------------------- */

  const long = 'a'.repeat(31) + 'z'
  const rkeyArgs = [
    ['evening', '2026-10-18', 1], ['weekend-review', '2026-10-17', 12], [long, '2026-10-18', 99], ['a'.repeat(33), '2026-10-18', 1], ['Evening', '2026-10-18', 1],
    ['-evening', '2026-10-18', 1], ['my_id', '2026-10-18', 1], ['', '2026-10-18', 1], [null, '2026-10-18', 1], ['evening', '2026-02-30', 1], ['evening', '2026-1-5', 1],
    ['evening', '2026-10-18', 0], ['evening', '2026-10-18', 100], ['evening', '2026-10-18', 1.5], ['evening', '2026-10-18', '1'], ['evening', '2026-10-18', 2.0],
    ['evening', '0099-01-01', 1], ['evening', '0100-01-01', 1], ['a-', '2026-10-18', 9], ['x--y', '2028-02-29', 42], ['é', '2026-10-18', 1], ['evening', null, 1],
  ]
  const ID_POOL = ['morning', 'evening', 'mood-sample', 'weigh-in', 'weekend-review', 'a', '0', 'a-1', 'x--y', '3kp2abcdefghi', 'a-2026-10-18', 'abc-']
  while (rkeyArgs.length < 60 * times) rkeyArgs.push([r.pick(ID_POOL), r.chance(0.9) ? utcDay('2026-10-18', r.int(-800, 800)) : randomDay(), r.pick([1, 2, 9, 10, 42, 99, 0, 100])])
  const rkeys = rkeyArgs.map(([id, date, n]) => [id, date, n, C.occurrenceRkey(id, date, n)])
  const parseList = [
    'evening-2026-10-18-1', 'weekend-review-2026-10-17-12', 'a-2026-10-18-2026-10-18-1', 'x-1-2026-01-01-9', 'abc--2026-10-18-3', '3kp2abcdefghi-2026-10-18-99',
    `${long}-2026-10-18-99`, 'evening-2026-10-18-01', 'evening-2026-10-18-0', 'evening-2026-10-18-100', 'evening-2026-10-18', 'evening', 'Evening-2026-10-18-1',
    'evening-2026-02-30-1', '-2026-10-18-1', 'evening-2026-10-18-1x', ' evening-2026-10-18-1', '', 'evening-0099-01-01-1', 'evening-0100-01-01-1',
    `${'a'.repeat(33)}-2026-10-18-1`, 'evening-2026-10-18-1-', 'evening--2026-10-18-1', 'e-2026-10-18-٣', 'é-2026-10-18-1', 'evening-2026-10-18-1\n', 'a-2028-02-29-7',
  ]
  while (parseList.length < 80 * times) {
    const [id, date, n] = r.pick(rkeyArgs)
    let s = `${id}-${date}-${n}`
    if (r.chance(0.4)) {
      const i = r.int(0, s.length)
      s = r.chance(0.5) ? s.slice(0, i) + r.pick(['-', '0', 'x', 'A', ' ', '1']) + s.slice(i) : s.slice(0, i) + s.slice(i + 1)
    }
    parseList.push(s)
  }
  const parses = parseList.map((s) => [s, C.parseOccurrenceRkey(s)])

  /* -- readOccurrence -------------------------------------------------------------- */

  const water = `at://${DID}/${NS}.number/water`
  const runUri = `at://${DID}/${NS}.number/run`
  const readList = [
    { uri: `at://${DID}/${NS}.checkin/evening-2026-10-18-1`, rkey: 'evening-2026-10-18-1', value: { checkin: 'evening', date: '2026-10-18', n: 1, answered: [water, water, 5, null, ''], skipped: [runUri], entries: ['at://x/e/1'], startedAt: '2026-10-18T19:31:00.000Z', finishedAt: '2026-10-18T19:52:00.000Z' } },
    { checkin: 'evening', date: '2026-10-18', n: 1, startedAt: '2026-10-18T19:31:00.000Z' },
    { rkey: 'mood-sample-2026-10-18-2', value: { answered: [] } },
    { uri: `at://${DID}/${NS}.checkin/weigh-in-2026-10-14-1`, value: {} },
    { value: { checkin: 'evening', date: '2026-10-18', n: 1, finishedAt: 'garbage' } },
    { value: { checkin: 'evening', date: '2026-10-18', n: 1, answered: 'x' } },
    null, 42, 'x', {}, { value: null }, { value: { checkin: 'evening' } }, { value: { checkin: 'Evening', date: '2026-10-18', n: 1 } },
    { value: { checkin: 'evening', date: '2026-10-18', n: 0 } }, { value: [] }, { value: [], rkey: 'evening-2026-10-18-3' }, { value: 'x', checkin: 'evening', date: '2026-10-18', n: 2 },
    { value: { checkin: 'evening', date: '2026-10-18', n: 2.0 } }, { value: { checkin: 'evening', date: '2026-10-18', n: '2' }, rkey: 'evening-2026-10-18-4' },
    { value: { checkin: 'evening', date: '2026-10-18', n: 1 }, rkey: 'morning-2026-10-18-2' }, { rkey: 5, uri: 'evening-2026-10-18-1' }, { uri: 'at://x/y/z/evening-2026-10-18-7/' },
    { value: { checkin: 'evening', date: '2026-10-18', n: 1, answered: ['é', 'é', 'é'], startedAt: '', finishedAt: null } },
    { value: { checkin: 'evening', date: '0099-12-31', n: 1 } }, { value: { checkin: 'evening', date: '2026-10-18', n: 1, startedAt: 5, finishedAt: true } },
  ]
  while (readList.length < 90 * times) {
    const id = r.pick(['evening', 'mood-sample', 'weigh-in', 'a-2026-10-18', 'x--y'])
    const rec = drawRecord(r, id, utcDay('2026-10-18', r.int(-30, 3)), r.pick([1, 1, 2, 3, 12, 99]), stamp)
    if (rec && typeof rec.value === 'object' && rec.value && !Array.isArray(rec.value) && r.chance(0.3)) {
      rec.value.answered = r.some([water, runUri, water, '', null, 7, 'é', 'é', 'at://x/e/1'], r.int(0, 5))
      if (r.chance(0.5)) rec.value.entries = r.pick([[], ['at://x/e/1', 'at://x/e/1'], 'at://x/e/2', null])
    }
    readList.push(rec)
  }
  const reads = readList.map((rec) => {
    const o = C.readOccurrence(rec)
    if (o && o.record !== rec) fail('readOccurrence answered another record')
    return { rec, r: o ? row({ ...o, record: undefined }) : null }
  })

  /* -- the device's fields ---------------------------------------------------------- */

  const deviceList = [
    { id: 'evening', trackers: [water], schedule: { kind: 'times', times: ['20:30'], window: { from: '10:00', to: '20:00' } }, times: ['20:30'], window: {}, remind: true, reminders: true, later: [water] },
    { schedule: { kind: 'times' } }, null, ['times'], 'x', 5, {}, { later: null, remind: undefined, name: 'Evening', $type: 'x' },
  ]
  const deviceOut = deviceList.map((o) => [o, C.withoutDeviceFields(o)])

  /* -- isPaused -------------------------------------------------------------------- */

  const NOW = at('2026-10-18', '20:20').getTime()
  const pauseList = []
  const untils = [undefined, null, '2026-10-25T00:00:00.000Z', '2026-10-01T00:00:00.000Z', 'garbage', '', '2026-10-18T20:20:00', '2026-10-18T20:21', '2026-10-18', '2026-10-19', 5, true]
  for (const paused of [undefined, true, false, 'true', 1]) {
    for (const until of untils) for (const now of [NOW, null]) pauseList.push([row({ id: 'evening', paused }), now, until])
  }
  pauseList.push([null, NOW, '2026-10-25T00:00:00.000Z'], [null, NOW, undefined])
  const paused = pauseList.map(([c, now, until]) => row({ c, now, until, r: C.isPaused(c, now == null ? now : new Date(now), until) }))

  /* -- planned slots ---------------------------------------------------------------- */

  const SLOT_IDS = ['mood-sample', 'night', 'ev', 't', 'weigh-in', 'a-1', 'Bad Id']
  const slots = []
  const slotCases = [
    [{ id: 'mood-sample', schedule: { kind: 'random', count: 3 } }, { window: { from: '10:00', to: '20:00' } }, '2026-10-18'],
    [{ id: 'mood-sample', schedule: { kind: 'random', count: 3 } }, { window: { start: '22:00', end: '02:00' } }, '2026-10-18'],
    [{ id: 'mood-sample', schedule: { kind: 'random', count: 3 } }, { window: { start: '00:00', end: '06:00' } }, '2026-03-29'],
    [{ id: 'mood', schedule: { kind: 'random', count: 3 } }, { window: { start: '00:00', end: '06:00' } }, '2026-03-29'],
    [{ id: 't', schedule: { kind: 'times', count: 5 } }, { times: ['00:30', '01:30', '02:30', '03:30', '04:30'] }, '2026-03-29'],
    [{ id: 't', schedule: { kind: 'times', count: 5 } }, { times: ['00:30', '01:30', '02:30', '03:30', '04:30'] }, '2026-10-25'],
    [{ id: 'two', schedule: { kind: 'times', count: 2 } }, { times: ['20:30', '07:00', '07:00'] }, '2026-10-18'],
    [{ id: 'three', schedule: { kind: 'times', count: 3 } }, { times: ['07:00'] }, '2026-10-18'],
    [{ id: 'evening', schedule: { kind: 'times', count: 1 } }, { times: ['7:5', '25:00', 'abc', null, 730, '24:00'] }, '2026-10-18'],
    [{ id: 'weigh-in', schedule: { kind: 'count', count: 2, period: 'week' } }, null, '2026-10-18'],
    [{ id: 'water-check', schedule: { kind: 'count', count: 3 } }, null, '2026-10-18'],
    [{ id: 'x', schedule: { kind: 'later-kind', count: 4 } }, { times: ['20:30'] }, '2026-10-18'],
    [{ id: 'Bad Id', schedule: { kind: 'times' } }, { times: ['20:30'] }, '2026-10-18'],
    [{ id: 'evening', schedule: { kind: 'times' } }, { times: ['20:30'] }, '2026-02-30'],
  ]
  while (slotCases.length < 90 * times) {
    const c = { id: r.pick(SLOT_IDS), schedule: drawSchedule(r) }
    slotCases.push([c, drawDevice(r, c.schedule.kind), r.chance(0.85) ? utcDay(r.pick(['2026-10-18', '2026-10-25', '2026-03-29']), r.int(-3, 3)) : r.pick(['2026-02-30', 'x'])])
  }
  for (const [c, device, day] of slotCases) {
    const kind = C.normalizeSchedule(c.schedule).kind
    slots.push(row({ c, device, day, r: C.occurrencesFor(c, device, day).map((o) => slotOut(fail, C, o, c.id, kind)) }))
  }

  /* -- nextOccurrenceN --------------------------------------------------------------- */

  const nexts = []
  for (let i = 0; i < 30 * times; i++) {
    const id = r.pick(['review', 'ev', 'a-1'])
    const center = utcDay('2026-10-18', r.int(-2, 2))
    const pool = drawPool(r, id, center, stamp, { span: 2, density: 0.6 })
    if (r.chance(0.15)) pool.push({ rkey: `${id}-${center}-99`, value: { checkin: id, date: center, n: 99 } })
    const day = r.chance(0.9) ? utcDay(center, r.int(-2, 1)) : r.pick(['x', '2026-02-30'])
    nexts.push({ id, records: pool, day, r: C.nextOccurrenceN(pool, id, day) })
  }

  return { zone: Intl.DateTimeFormat().resolvedOptions().timeZone, constants, dayArgs: { add: ADDS, clock: CLOCKS }, days, dates, clocks, schedules, seeds, lcgs, draws, rkeys, parses, reads, device: deviceOut, paused, slots, nexts }
}

/* ---- js-checkin-states (and the Santiago file) ------------------------------------ */

const CASE_IDS = ['ev', 'morning', 'mood-sample', 'night', 'weigh-in', 'x-1', 'a-2026-10-18']

// The moments worth asking about on `day`: its slots' times and a minute
// either side, the catch-up's noon, midnights, and the records' grace.
function momentsFor(C, r, c, device, day, records) {
  const next = utcDay(day, 1)
  const morning = [at(next, '00:00'), at(next, '01:50'), at(next, '02:00'), at(next, '06:59'), at(next, '07:00'), at(next, '07:30'), at(next, '11:59'), at(next, '12:00'), at(next, '12:30')]
  const other = [at(day, '00:00'), at(day, '09:00'), at(day, '12:00'), at(day, '20:20'), at(day, '23:59'), at(utcDay(day, -1), '22:00'), at(utcDay(day, 2), '09:00'), at(utcDay(day, 8), '09:00')]
  const slots = []
  for (const o of C.occurrencesFor(c, device, day)) if (o.at) slots.push(new Date(o.at.getTime() - 60000), o.at, new Date(o.at.getTime() + 60000))
  for (const rec of records) {
    const v = rec?.value && typeof rec.value === 'object' ? rec.value : rec
    const t = Date.parse(v?.startedAt)
    if (v?.date === day && Number.isFinite(t)) slots.push(new Date(t + 59 * 60000), new Date(t + 60 * 60000), new Date(t + 61 * 60000))
  }
  const roll = r.next()
  const from = roll < 0.35 ? morning : roll < 0.7 && slots.length ? slots : other
  return r.pick(from).getTime()
}

function drawOpts(r, center, stamp, laterPool) {
  const o = row({
    pausedUntil: r.chance(0.12) ? (r.chance(0.8) ? stamp(at(utcDay(center, r.int(-6, 7)), r.pick(['00:00', '08:00', '20:00'])).getTime()) : r.pick(BROKEN_STAMPS)) : undefined,
    pauses: r.chance(0.15) ? drawPauses(r, center, stamp) : undefined,
    later: r.chance(0.4) ? r.some(laterPool, r.int(0, 3)) : undefined,
  })
  return Object.keys(o).length ? o : undefined
}

function statesFixture(centers, seedBase) {
  return async (load, fail, more = ONCE) => {
    const { times, seed } = more
    const C = await load('src/utils/checkin.js')
    const r = random(seedBase + seed)
    const stamp = stamper(r, fail)
    const laterPool = [`at://${DID}/${NS}.list/garden`, `at://${DID}/${NS}.number/mood`, `at://${DID}/${NS}.number/water`, '', null]

    // Record pools: one check-in id's occurrences around one day.
    const pools = []
    const poolFor = new Map()
    const pool = (id, center, sparse = false) => {
      const k = `${id}|${center}|${sparse}`
      if (!poolFor.has(k)) {
        poolFor.set(k, pools.length)
        pools.push(drawPool(r, id, center, stamp, sparse ? { span: 3, density: 0.3, finish: 0.3 } : { span: r.pick([3, 9]), density: r.pick([0.35, 0.55, 0.8]) }))
      }
      return poolFor.get(k)
    }

    const cases = []
    const total = Math.round(150 * times)
    for (let i = 0; i < total; i++) {
      // The last quarter: `times` check-ins asked the morning after, where
      // last night's catch-up and its Later are.
      const catchUps = i >= total * 0.75
      const center = r.pick(centers)
      const id = r.pick(CASE_IDS)
      const c = drawCheckin(r, id, center, stamp)
      if (catchUps) c.schedule = row({ ...(c.schedule && typeof c.schedule === 'object' && !Array.isArray(c.schedule) ? c.schedule : {}), kind: 'times', period: undefined })
      const kind = C.normalizeSchedule(c.schedule).kind
      const device = catchUps ? { times: r.some(TIME_POOL, r.int(1, 3)) } : drawDevice(r, kind)
      const p = r.chance(0.9) ? pool(id, center, catchUps) : null
      const records = p == null ? [] : pools[p]
      const day = utcDay(center, r.pick([0, 0, 0, -1, 1, -2]))
      const now = catchUps ? at(utcDay(day, 1), r.pick(['00:00', '00:30', '06:30', '06:59', '07:30', '09:00', '11:59', '12:00'])).getTime() : momentsFor(C, r, c, device, day, records)
      const opts = drawOpts(r, center, stamp, laterPool)
      const when = new Date(now)
      const states = C.occurrenceStates(c, device, records, day, when, opts)
      const progress = C.slotProgress(c, device, records, day, when, opts)
      const cu = C.catchUpFor(c, device, records, when, opts)
      const next = C.nextOccurrence(c, device, records, when, opts)
      const start = C.startTarget(c, device, records, when, opts)
      if (start?.record && records.indexOf(start.record) < 0) fail('a start holds a record it was not handed')
      cases.push(row({
        c,
        device: device ?? undefined,
        pool: p ?? undefined,
        day,
        now,
        opts,
        states: states.map((o) => stateOut(fail, C, o, records, id, kind)),
        progress,
        nextN: C.nextOccurrenceN(records, id, day),
        catchUp: cu ? { ...cu, occurrence: stateOut(fail, C, cu.occurrence, records, id, kind), until: cu.until.getTime() } : null,
        next: next ? stateOut(fail, C, next, records, id, kind) : null,
        start: start ? { ...start, record: start.record ? records.indexOf(start.record) : null } : null,
      }))
    }

    // Several check-ins in hero order.
    const ranks = []
    for (let i = 0; i < 25 * times; i++) {
      const center = r.pick(centers)
      const ids = r.some(CASE_IDS, r.int(1, 5))
      const list = ids.map((id) => drawCheckin(r, r.chance(0.92) ? id : r.pick(['Bad Id', '', 'X']), center, stamp))
      const poolList = ids.map((id) => pool(id, center))
      const records = poolList.flatMap((p) => pools[p])
      const devices = Object.fromEntries(list.filter(() => r.chance(0.85)).map((c) => [c.id, drawDevice(r, C.normalizeSchedule(c.schedule).kind)]))
      const now = at(utcDay(center, r.pick([0, 0, 1])), r.pick(['06:00', '07:30', '12:00', '20:20', '20:31', '23:59', '01:50'])).getTime()
      const singleton = r.chance(0.3) ? row({ checkins: list, pausedUntil: r.chance(0.4) ? stamp(at(utcDay(center, r.int(-3, 7)), '00:00').getTime()) : undefined, pauses: r.chance(0.3) ? drawPauses(r, center, stamp) : undefined }) : undefined
      const opts = drawOpts(r, center, stamp, laterPool)
      const answer = C.rankCheckins(singleton ?? list, devices, records, new Date(now), opts)
      ranks.push(row({
        list,
        singleton: singleton ? row({ ...singleton, checkins: undefined }) : undefined,
        devices,
        pools: poolList,
        now,
        opts,
        r: answer.map((x) => ({
          i: list.indexOf(x.checkin),
          next: x.next ? stateOut(fail, C, x.next, records, x.checkin.id, C.normalizeSchedule(x.checkin.schedule).kind) : null,
          rank: x.rank,
        })),
      }))
    }
    return { zone: Intl.DateTimeFormat().resolvedOptions().timeZone, pools, cases, ranks }
  }
}

/* ---- js-checkin-streaks (and the Santiago file's streaks) -------------------------- */

function streaksFixture(centers, seedBase) {
  return async (load, fail, more = ONCE) => {
    const { times, seed } = more
    const C = await load('src/utils/checkin.js')
    const r = random(seedBase + seed)
    const stamp = stamper(r, fail)
    const pools = []
    const poolIds = []
    let center = centers[0]
    const cases = []
    for (let i = 0; i < 90 * times; i++) {
      // Three cases a pool: one check-in's runs, asked about three ways.
      if (i % 3 === 0) {
        center = r.pick(centers)
        const id = r.pick(CASE_IDS)
        poolIds.push(id)
        pools.push(drawPool(r, id, center, stamp, { span: r.pick([8, 16, 28]), density: r.pick([0.6, 0.8, 0.9]), finish: r.pick([0.8, 0.95]) }))
      }
      const p = pools.length - 1
      const records = pools[p]
      const c = drawCheckin(r, r.chance(0.95) ? poolIds[p] : 'Bad Id', center, stamp)
      const kind = C.normalizeSchedule(c.schedule).kind
      const day = utcDay(center, r.pick([0, 0, 1, -1, 2, 7]))
      const now = momentsFor(C, r, c, null, day, records)
      const opts = row({
        device: r.chance(0.4) ? drawDevice(r, kind) : undefined,
        pausedUntil: r.chance(0.15) ? stamp(at(utcDay(center, r.int(-8, 8)), r.pick(['00:00', '08:00', '09:00', '20:00'])).getTime()) : undefined,
        pauses: r.chance(0.15) ? drawPauses(r, center, stamp) : undefined,
        now: r.chance(0.3) ? at(utcDay(day, 1), r.pick(['01:50', '06:30', '07:30', '11:59', '12:30'])).getTime() : undefined,
      })
      const dayOpts = { ...opts, now: opts.now == null ? undefined : new Date(opts.now) }
      const dateOpts = { ...opts, now: undefined }
      cases.push(row({
        c,
        pool: p,
        day,
        now,
        opts: Object.keys(opts).length ? opts : undefined,
        atNow: C.streak(c, records, new Date(now), dateOpts),
        onDay: C.streak(c, records, day, dayOpts),
      }))
    }
    return { zone: Intl.DateTimeFormat().resolvedOptions().timeZone, pools, cases }
  }
}

/* ---- js-checkin-queue ----------------------------------------------------------- */

async function queueFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const C = await load('src/utils/checkin.js')
  const r = random(501 + seed)
  const SPACE = `at://${DID}/space/${NS}.space.personal/self`
  const tracker = (substrate, rkey, value, extra = {}) => ({ substrate, uri: `at://${DID}/${NS}.${substrate}/${rkey}`, rkey, value: { $type: `${NS}.${substrate}`, visibility: 'public', ...value }, ...extra })
  const trackers = [
    tracker('number', 'water', { name: 'Water', inputMethod: 'counter' }),
    tracker('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle' }),
    tracker('number', 'mood', { name: 'Mood', inputMethod: 'rating', visibility: 'unlisted' }),
    tracker('number', 'run', { name: 'Run', inputMethod: 'value' }),
    tracker('dataset', 'strength', { name: 'Strength', inputMethod: 'form' }),
    tracker('list', 'garden', { name: 'Garden log', inputMethod: 'note' }),
    tracker('time', 'reading', { name: 'Reading', inputMethod: 'clock' }),
    tracker('number', 'old', { name: 'Old habit', inputMethod: 'toggle', archivedAt: '2026-10-01T08:00:00.000Z' }),
    tracker('number', 'steps', { name: 'Posts', inputMethod: 'value', connection: { collection: 'app.bsky.feed.post', metric: 'count' } }),
    { substrate: 'number', uri: `${SPACE}/${DID}/${NS}.number/secret`, rkey: 'secret', space: SPACE, value: { name: 'Secret', inputMethod: 'toggle' } },
    tracker('number', 'tally', { name: 'Tally', inputMethod: 'counter', archivedAt: '' }),
    tracker('number', 'plain', { name: 'Plain' }),
    tracker('game', 'darts', { name: 'Darts' }),
    tracker('project', 'reno', { name: 'Kitchen reno' }),
    tracker('number', 'linked', { name: 'Linked', inputMethod: 'toggle', connection: { collection: '' } }),
    tracker('number', 'gone-from', { name: 'Odd', inputMethod: 'toggle', archivedAt: 0 }),
    tracker('number', 'é', { name: 'Composed' }),
    tracker('number', 'é', { name: 'Decomposed', inputMethod: 'counter' }),
    tracker('number', 'water', { name: 'Water again', inputMethod: 'toggle' }), // the same URI as the first: the last one wins
  ]
  const uris = [...new Set(trackers.map((t) => t.uri))]
  const GONE = `at://${DID}/${NS}.number/gone`
  const DAY = '2026-10-18'
  const days = [utcDay(DAY, -1), DAY, utcDay(DAY, 1)]
  let e = 0
  const entry = (t, date, value) => ({ uri: `at://${DID}/${NS}.entry/e${++e}`, rkey: `e${e}`, value: row({ $type: `${NS}.entry`, tracker: t, date, value }) })
  const entriesBy = {}
  for (const uri of uris) {
    // A JSON object cannot hold both spellings of é as keys for Swift: its
    // dictionary takes them for one. The decomposed one has no entries, so
    // the port's lookup is asked for a key it holds only in the other form.
    if (r.chance(0.15) || uri.endsWith('e\u0301')) continue
    entriesBy[uri] = Array.from({ length: r.int(0, 3) }, () => entry(uri, r.chance(0.9) ? r.pick(days) : r.pick([5, null, '2026-10-18T12:00:00Z']), r.pick([1, 0, 5])))
  }
  entriesBy[GONE] = [entry(GONE, DAY, 1)]

  const cases = []
  const occOf = (id, date, answered, skipped) => ({ uri: `at://${DID}/${NS}.checkin/${id}-${date}-1`, rkey: `${id}-${date}-1`, value: { $type: `${NS}.checkin`, checkin: id, date, n: 1, answered, skipped, startedAt: `${date}T19:31:00.000Z` } })
  for (let i = 0; i < 140 * times; i++) {
    const list = r.chance(0.92) ? [...r.some(uris, r.int(0, 8)), ...(r.chance(0.3) ? r.some([GONE, null, 42, uris[0], '', uris[2]], r.int(1, 3)) : [])] : r.pick(['nope', null, 7])
    if (Array.isArray(list) && r.chance(0.3)) list.reverse()
    const c = row({ id: 'ev', trackers: list, schedule: { kind: 'times' } })
    const pickSome = () => r.some([...uris, GONE, null, 3, ''], r.int(0, 4))
    const date = r.pick(days)
    let occurrence
    switch (r.int(0, 9)) {
      case 0: case 1: occurrence = null; break
      case 2: occurrence = occOf('ev', date, pickSome(), pickSome()).value; break // a bare value
      case 3: occurrence = r.pick([{}, { value: null }, 'x', { value: { checkin: 'ev' } }]); break
      case 4: occurrence = { rkey: `ev-${date}-1`, value: { answered: pickSome() } }; break
      default: occurrence = occOf('ev', date, pickSome(), pickSome())
    }
    const later = r.chance(0.4) ? r.some([...uris, GONE, null, 42, uris[1], uris[1]], r.int(1, 4)) : r.pick([[], undefined])
    const day = r.chance(0.85) ? r.pick(days) : r.pick([undefined, 'x', '2026-02-30'])
    const ebt = r.chance(0.9) ? entriesBy : r.pick([undefined, {}])
    const q = C.queueFor(c, occurrence, trackers, ebt, later, day)
    const p = C.progressFor(c, occurrence, trackers, ebt, later, day)
    cases.push(row({
      c,
      occurrence,
      later,
      day,
      entries: ebt === entriesBy ? undefined : ebt === undefined ? 'none' : 'empty',
      r: q.map((x) => ({ uri: x.uri, t: trackers.indexOf(x.tracker), later: x.later })),
      p,
    }))
  }
  const asks = trackers.map((t) => C.asksAgainAfterLogging(t))
  return { trackers, entries: entriesBy, asks, cases }
}

/* ---- js-checkin-merge ------------------------------------------------------------ */

async function mergeFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const M = await load('src/utils/checkinFlowMerge.js')
  readsAll(fail, 'checkinFlowMerge.js', M, ['mergeOccurrenceValues', 'sameOccurrence'])
  const r = random(601 + seed)
  const stamp = stamper(r, fail)
  const T = (k) => `at://did:example/${NS}.number/${k}`
  const E = (k) => `at://did:example/${NS}.entry/${k}`
  const URIS = [T('water'), T('run'), T('strength'), T('mood'), T('garden'), T('é'), T('é'), E('s1'), E('s2'), E('g1'), '', null, 7]
  const base = at('2026-10-18', '20:20').getTime()
  const time = () => {
    if (r.chance(0.12)) return r.pick([...BROKEN_STAMPS, '', null, false, 0, true, {}, []])
    return stamp(base + r.int(-90, 90) * 60000)
  }
  const value = () => {
    const v = row({
      $type: r.chance(0.7) ? `${NS}.checkin` : undefined,
      checkin: 'evening',
      date: '2026-10-18',
      n: 1,
      answered: r.chance(0.9) ? r.some(URIS, r.int(0, 5)) : r.pick([undefined, 'x', null]),
      skipped: r.chance(0.8) ? r.some(URIS, r.int(0, 3)) : r.pick([undefined, 'x']),
      entries: r.chance(0.6) ? r.some(URIS, r.int(0, 4)) : undefined,
      startedAt: r.chance(0.9) ? time() : undefined,
      finishedAt: r.chance(0.5) ? time() : undefined,
      createdAt: r.chance(0.8) ? time() : undefined,
      updatedAt: r.chance(0.3) ? time() : undefined,
      extra: r.chance(0.2) ? { kept: true } : undefined,
    })
    return v
  }
  // The other side of a value: some of it the same, some changed.
  const edit = (v) => {
    const out = clone(v)
    for (const k of ['answered', 'skipped', 'entries']) if (r.chance(0.5)) out[k] = r.some(URIS, r.int(0, 5))
    for (const k of ['startedAt', 'finishedAt', 'createdAt']) {
      if (r.chance(0.3)) out[k] = r.chance(0.2) ? undefined : time()
      // The same instant spelled another way: a tie, which goes to `local`.
      else if (r.chance(0.3) && typeof out[k] === 'string' && Number.isFinite(Date.parse(out[k]))) out[k] = stamp(Date.parse(out[k]))
    }
    return row(out)
  }
  const cases = []
  const big = Array.from({ length: 70 }, (_, i) => E(`e${i}`))
  cases.push({ local: { answered: [], entries: big.slice(0, 40) }, server: { answered: [], entries: big.slice(30, 70) }, base: null })
  cases.push({ local: { answered: big.slice(0, 66) }, server: { answered: [] }, base: { answered: [big[0]] } })
  while (cases.length < 130 * times) {
    const b = r.chance(0.25) ? null : value()
    const server = r.chance(0.05) ? null : b && r.chance(0.7) ? edit(b) : value()
    const local = r.chance(0.04) ? null : b && r.chance(0.7) ? edit(b) : value()
    cases.push({ local, server, base: b })
  }
  const merges = cases.map(({ local, server, base: b }) => {
    const got = M.mergeOccurrenceValues(clone(local), clone(server), clone(b))
    return { local, server, base: b, r: got ?? null }
  })
  const sames = []
  for (let i = 0; i < 60 * times; i++) {
    const a = r.chance(0.05) ? null : value()
    const b = r.chance(0.05) ? null : !a || r.chance(0.3) ? value() : r.chance(0.4) ? row({ ...clone(a), answered: [...(Array.isArray(a.answered) ? a.answered : [])].reverse() }) : edit(a)
    sames.push({ a, b, r: M.sameOccurrence(clone(a), clone(b)) })
  }
  sames.push({ a: null, b: null, r: M.sameOccurrence(null, null) })
  return { merges, sames }
}

/* ---- the registry ------------------------------------------------------------------ */

const LONDON_CENTERS = ['2026-10-18', '2026-10-18', '2026-10-25', '2026-10-24', '2026-03-29', '2026-03-28', '2026-12-31', '2026-10-12', '2026-10-14']
const SANTIAGO_CENTERS = ['2026-04-04', '2026-04-05', '2026-04-06', '2026-09-05', '2026-09-06', '2026-09-07']

const FIXTURES = {
  'js-checkin-model': { run: modelFixture, depth: 2 },
  'js-checkin-states': { run: statesFixture(LONDON_CENTERS, 401), depth: 2 },
  'js-checkin-streaks': { run: streaksFixture(LONDON_CENTERS, 451), depth: 2 },
  'js-checkin-santiago': {
    run: async (load, fail, more = ONCE) => {
      const states = await statesFixture(SANTIAGO_CENTERS, 701)(load, fail, { times: more.times * 0.3, seed: more.seed })
      const streaks = await streaksFixture(SANTIAGO_CENTERS, 751)(load, fail, { times: more.times * 0.3, seed: more.seed })
      return { zone: states.zone, states: { pools: states.pools, cases: states.cases, ranks: states.ranks }, streaks: { pools: streaks.pools, cases: streaks.cases } }
    },
    zone: 'America/Santiago',
    depth: 3,
  },
  'js-checkin-queue': { run: queueFixture, depth: 2 },
  'js-checkin-merge': { run: mergeFixture, depth: 2 },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, zone = LONDON, depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_CHECKIN_FIXTURES naming that folder (JSCheckinFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it with TZ set to `zoneOf(name)`, as the tool runs this module.
 * `load` is import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = (name) => FIXTURES[name].zone || 'Europe/London'
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}

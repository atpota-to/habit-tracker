// F-small (04 §2.12 to §2.14, §5.12, §5.13; build unit 2a): what the web's
// own small modules answer, for the Swift ports in Util/Dates, Duration,
// NumMath, Labels and Model/Schemes to be held against.
//
//   js-small-dates-<zone>.json  dates.js whole, and the half of format.js that reads a zone
//                               (dayLabel, timeLabel, relativeTime from a week on), one file
//                               per time zone
//   js-small-duration.json      duration.js
//   js-small-num.json           num.js
//   js-small-labels.json        labels.js#labelOf and trackerGlyph.js#colorIdOf of a tracker record
//   js-small-schemes.json       constants/schemes.js whole, and isSchemeUnlocked
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes. Nothing reads the
// clock or Math.random. Values are spelled as core.mjs spells them: a double
// is its 64 bits as 16 hex digits, an instant is whole milliseconds since
// 1970 (null for an Invalid Date).
//
// A row is only ever an input the Swift port is meant to answer as the JS
// does. Where the port is narrower on purpose, the input is left out, and
// the exporter stops if one slips in:
// - a day key is exactly YYYY-MM-DD (V8 also reads `2026-10` and `2026`
//   where dates.js builds `${key}T00:00:00`);
// - a timestamp names a real calendar day (V8 rolls `2026-02-31T…`);
// - initials are taken by character, so names are built from characters
//   that are one UTF-16 unit each;
// - groupByDay throws in JS for a date that names something every object
//   has (`constructor`).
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
const cell = (x) => (x == null ? null : bitsOf(x))
const two = (n) => String(n).padStart(2, '0')
const time = (d) => (Number.isNaN(d.getTime()) ? null : d.getTime())
const DAY = 86400000

/* ---- dates.js, one zone at a time -------------------------------------------- */

const DATE_ZONES = [
  { name: 'london', zone: 'Europe/London', full: true },
  { name: 'los-angeles', zone: 'America/Los_Angeles' },
  { name: 'santiago', zone: 'America/Santiago' }, // the clocks skip midnight
  { name: 'lord-howe', zone: 'Australia/Lord_Howe' }, // a half-hour change
  { name: 'apia', zone: 'Pacific/Apia' }, // skipped 30 December 2011 whole
]

// The years whose changes of offset each file lists (`offsets`), so a test
// can tell a rule that is wrong from a time zone database that is not Node's.
const OFFSETS_FROM = 1971
const OFFSETS_TO = 2038

// Every change of offset between two years, to the millisecond.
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
    out.push({ at: hi, before: -offset * 60000, after: -next * 60000 })
    offset = next
  }
  return out
}

// Text that is a day key in shape and text that is not. None of the second
// kind is a date to V8 once dates.js has added `T00:00:00` (checked below).
const DAY_KEYS = [
  '2026-09-19', '2026-09-14', '2026-10-18', '2026-03-29', '2026-10-25', '2026-09-06', '2026-03-01', '2026-01-01', '2026-12-31', '2027-01-01', '2024-02-29',
  '2026-02-29', '2026-02-30', '2026-02-31', '2026-04-31', '2026-06-31', '2011-12-29', '2011-12-30', '2011-12-31', '1999-12-31', '2000-02-29', '2037-12-31',
  '2026-13-01', '2026-01-32', '2026-01-00', '2026-00-10', '2026-99-99', '0000-00-00',
]
const NOT_DAY_KEYS = [
  'x', '', ' ', '2026-1-5', '2026-10-1', '20261018', '2026-10-18T', '2026-10-18T12:00', ' 2026-10-18', '2026-10-18 ', '2026/10/18', '18-10-2026', '12345-01-01',
  '２０２６-10-18', '2026-10-1x', 'undefined', 'null', 'NaN', 'today', 'Oct 18 2026', '2026-W42', '2026-291', '2026_10_18', '2026-10-18Z', '2026-10-18\n',
]

// Text that is no date to V8 (checked below), for the readers of an instant.
const NOT_INSTANTS = [
  'nonsense', 'x', ' ', 'T12:00', '2026-13-01T00:00:00Z', '2026-10-18T25:00:00Z', '2026-10-18T12:60:00Z', '2026-10-18T12:00:00+', '2026-10-18T12:00:00ZZ', '2026-00-10',
  '2026-10-18T', '2026-10-18T12', 'undefined', 'null', 'NaN', 'tomorrow', '2026-10-18T12:00:00Zjunk', '2026-10-18T1:00', '2026-10-18T12:0', '--', '2026-10-18TT12:00',
]

// Days before 15 October 1582, and the first from it. Before that day ICU's
// own Gregorian calendar is the Julian one. V8 words every date in the
// Gregorian calendar (it moves that change to the start of time), so a
// formatter left as ICU makes it names another day: 1 March 1500 is
// 20 February in the Julian calendar, which also has a 29 February 1500.
// For the functions that put a date into words (shortDate, dayLabel,
// relativeTime), in the London file only, like the other years before 1971:
// the offset there is London's local mean time in every time zone database.
const OLD_DAY_KEYS = [
  '1582-10-15', '1582-10-14', '1582-10-05', '1582-10-04', '1582-01-01', '1500-03-01', '1500-02-29', '1500-02-28', '1000-01-01', '0100-03-01', '0100-02-29', '0099-12-31', '0050-06-15',
  '0026-10-31', '0004-02-29', '0001-01-01', '0000-06-15',
]
// Each names a real calendar day, in a form JSDate.parse reads (a year of four digits).
const OLD_STAMPS = [
  '1582-10-20T12:00:00Z', '1582-10-15T12:00:00Z', '1582-10-14T12:00:00Z', '1582-10-10T12:00:00.000Z', '1582-10-04T12:00:00Z', '1500-03-01T12:00:00Z', '1500-03-01', '1200-02-29T12:00:00Z',
  '1000-01-01T09:30', '0099-12-31T12:00:00Z', '0050-06-15T12:00:00Z', '0004-02-29T12:00:00+02:00', '0001-01-01T12:00:00Z', '0000-12-31T12:00:00Z',
]

async function datesFixture(load, atClock, fail, { zone, full }, seed, scale = 1) {
  const D = await load('src/utils/dates.js')
  const F = await load('src/utils/format.js')
  const r = random(seed)
  const count = (n) => Math.max(1, Math.round(n * (full ? 1 : 0.5) * scale))

  for (const key of NOT_DAY_KEYS) if (!Number.isNaN(D.parseDayKey(key).getTime())) fail(`V8 reads ${JSON.stringify(key)}T00:00:00 as a date, and the Swift port reads no such key: take it off NOT_DAY_KEYS`)
  for (const s of NOT_INSTANTS) if (!Number.isNaN(Date.parse(s))) fail(`V8 reads ${JSON.stringify(s)} as a date: take it off NOT_INSTANTS`)
  for (const key of OLD_DAY_KEYS) if (!/^\d{4}-\d{2}-\d{2}$/.test(key) || Number.isNaN(D.parseDayKey(key).getTime())) fail(`${JSON.stringify(key)} is no day key to V8: take it off OLD_DAY_KEYS`)
  for (const s of OLD_STAMPS) {
    const named = /^(\d{4})-(\d{2})-(\d{2})(T|$)/.exec(s)
    const day = new Date(0)
    if (named) day.setUTCFullYear(Number(named[1]), Number(named[2]) - 1, Number(named[3]))
    // The day the text names has to exist: V8 rolls one that does not, and JSDate.parse reads no date.
    if (!named || Number.isNaN(Date.parse(s)) || day.getUTCMonth() !== Number(named[2]) - 1) fail(`${JSON.stringify(s)} is not an instant on a real calendar day: take it off OLD_STAMPS`)
  }

  // The changes this zone's clocks make: those of 2026, the latest, the
  // first, and a spread of the others. Moments crowd around them.
  const all = transitions(OFFSETS_FROM, OFFSETS_TO)
  const chosen = new Map()
  for (const tr of all) if (new Date(tr.at).getUTCFullYear() === 2026) chosen.set(tr.at, tr)
  for (const tr of all.slice(-4)) chosen.set(tr.at, tr)
  for (const tr of all.slice(0, 2)) chosen.set(tr.at, tr)
  // The largest change the zone ever made (Apia's skipped day).
  const largest = [...all].sort((a, b) => Math.abs(b.after - b.before) - Math.abs(a.after - a.before))[0]
  if (largest) chosen.set(largest.at, largest)
  for (let i = 0; i < (full ? 12 : 6) && all.length; i++) {
    const tr = r.pick(all)
    chosen.set(tr.at, tr)
  }
  const changes = [...chosen.values()].sort((a, b) => a.at - b.at)
  const instant = () => (r.chance(0.6) ? Date.UTC(r.int(1975, 2037), 0, 1) + r.int(0, 366 * DAY) : Date.UTC(r.int(2025, 2027), 0, 1) + r.int(0, 366 * DAY))
  const nearChange = () => {
    if (!changes.length) return instant()
    const tr = r.pick(changes)
    return tr.at + r.int(-4 * DAY, 4 * DAY)
  }
  const moment = () => (r.chance(0.55) ? instant() : nearChange())
  const NOW2 = new Date(2026, 8, 19, 14, 32).getTime()
  const keyOf = (t) => D.dayKey(new Date(t))
  // A day key near a moment, or one of the lists.
  const someKey = () => (r.chance(0.7) ? keyOf(moment()) : r.pick(DAY_KEYS))

  // dayName and weekdayName: of a Date, and of a day key.
  const dayName = []
  const weekdayName = []
  for (const t of [NOW2, ...Array.from({ length: count(60) }, moment)]) {
    dayName.push({ t, s: D.dayName(new Date(t)) })
    weekdayName.push({ t, s: D.weekdayName(new Date(t)) })
  }
  for (const key of [...DAY_KEYS, ...NOT_DAY_KEYS, ...Array.from({ length: count(40) }, someKey)]) {
    dayName.push({ key, s: D.dayName(key) })
    // undefined for a key that is no day: the row has no `s`.
    weekdayName.push({ key, s: D.weekdayName(key) })
  }

  // isoWeek: the turn of every year from 2019 to 2033, then anywhere.
  const isoWeek = []
  const pushWeek = (t) => isoWeek.push({ t, w: D.isoWeek(new Date(t)) })
  for (const t of [NOW2, new Date(2027, 0, 1).getTime(), new Date(2026, 0, 1).getTime(), new Date(2026, 11, 31).getTime(), new Date(2026, 9, 18).getTime()]) pushWeek(t)
  for (let y = 2019; y <= 2033; y++) for (const d of [-3, -2, -1, 0, 1, 2, 3]) pushWeek(new Date(y, 0, 1 + d, r.int(0, 23), r.int(0, 59)).getTime())
  for (let i = 0; i < count(120); i++) pushWeek(moment())
  // A year below 100: dates.js builds 1 January with `new Date(year, 0, 1)`,
  // which JS reads as 19xx, so the week number is a large negative one.
  if (full) for (const iso of ['0050-06-15T12:00:00Z', '0099-12-31T12:00:00Z', '0100-01-01T12:00:00Z', '1850-03-10T12:00:00Z', '1900-01-01T12:00:00Z']) pushWeek(Date.parse(iso))

  // weekWindow: a column is `key|label|long|short|today|future`.
  const weekWindow = []
  const pushWindow = (anchor, now) => {
    const w = D.weekWindow(new Date(anchor), new Date(now))
    weekWindow.push({ anchor, now, start: time(w.start), end: time(w.end), cols: w.cols.map((c) => [c.key, c.label, c.long, c.short, c.today ? 1 : 0, c.future ? 1 : 0].join('|')) })
  }
  pushWindow(NOW2, NOW2)
  pushWindow(new Date(2026, 9, 21, 12).getTime(), NOW2)
  for (const tr of changes) {
    pushWindow(tr.at, tr.at)
    pushWindow(tr.at + r.int(-3 * DAY, 3 * DAY), tr.at + r.int(-3 * DAY, 3 * DAY))
  }
  if (full) pushWindow(Date.parse('0050-06-15T12:00:00Z'), Date.parse('0050-06-14T12:00:00Z'))
  for (let i = 0; i < count(50); i++) {
    const anchor = moment()
    // Mostly in or beside the anchor's week, so every flag is met.
    pushWindow(anchor, r.chance(0.8) ? anchor + r.int(-9 * DAY, 9 * DAY) : moment())
  }

  // shiftWeek: whole weeks, at the same wall time.
  const shiftWeek = []
  const pushShift = (t, n) => shiftWeek.push({ t, n, r: time(D.shiftWeek(new Date(t), n)) })
  for (const n of [-1, 0, 2]) pushShift(NOW2, n)
  for (let i = 0; i < count(70); i++) pushShift(moment(), r.chance(0.8) ? r.int(-8, 8) : r.int(-3000, 3000))

  // weekDays: a day is `key|instant|label|today`.
  const weekDays = []
  const weekNows = [NOW2, ...Array.from({ length: count(40) }, moment)]
  // On the day of each change and on the days after it: where a day's first
  // moment is not midnight, `new Date(y, m, d - i)` and a step back from today differ.
  for (const tr of changes) for (const days of [0, 1, 3, 6]) weekNows.push(tr.at + days * DAY + r.int(0, 20 * 3600000))
  // The same reading of a year below 100: the seven days are in 19xx.
  if (full) weekNows.push(Date.parse('0050-06-15T12:00:00Z'), Date.parse('1900-03-01T12:00:00Z'))
  for (const now of weekNows) {
    weekDays.push({ now, days: D.weekDays(new Date(now)).map((d) => [d.key, d.date.getTime(), d.label, d.today ? 1 : 0].join('|')) })
  }

  // dateToIso: what a person types into a date field.
  const dateToIso = []
  const pushTyped = (s) => dateToIso.push({ s, iso: D.dateToIso(s) })
  for (const s of [null, '2026-10-31', '2026-1-31', '', '2026-02-31x', ' 2026-10-31 ', '\t2026-10-31\n', '﻿2026-10-31 ', '​2026-10-31', '2026-10-31\u0085', ...DAY_KEYS, ...NOT_DAY_KEYS]) pushTyped(s)
  if (full) for (const s of ['0000-01-01', '0050-06-15', '0099-12-31', '0100-01-01', '1900-01-01', '9999-12-31']) pushTyped(s)
  for (let i = 0; i < count(50); i++) pushTyped(`${r.int(1972, 2037)}-${two(r.int(1, 12))}-${two(r.int(1, 31))}`)
  for (const tr of changes) pushTyped(keyOf(tr.at + Math.min(tr.before, tr.after)))

  // An instant spelled the ways the app and other apps write one. Every one
  // names a real calendar day.
  const spell = (t) => {
    const d = new Date(t)
    const iso = d.toISOString()
    const local = `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}T${two(d.getHours())}:${two(d.getMinutes())}`
    const form = r.int(0, 7)
    if (form === 0) return iso
    if (form === 1) return `${iso.slice(0, 19)}Z`
    if (form === 2) return local
    if (form === 3) return `${local}:${two(d.getSeconds())}`
    if (form === 4) return `${local.replace('T', ' ')}:${two(d.getSeconds())}`
    if (form === 5) {
      // The same instant at another offset.
      const minutes = r.pick([60, 120, -300, 330, -210, 765, 0])
      const shifted = new Date(t + minutes * 60000).toISOString().slice(0, 23)
      const size = Math.abs(minutes)
      return `${shifted}${minutes < 0 ? '-' : '+'}${two(Math.floor(size / 60))}:${two(size % 60)}`
    }
    if (form === 6) return iso.slice(0, 10) // the day alone: midnight UTC
    return `${iso.slice(0, 16)}Z`
  }
  const stamps = [new Date(2026, 8, 19, 9, 5).toISOString(), new Date(2026, 9, 31).toISOString(), '2026-08-20', '2026-10-18T09:05', '2026-10-18', '2026-03-29T01:30:00', '2026-10-25T01:30:00']
  for (let i = 0; i < count(90); i++) stamps.push(spell(moment()))
  for (const s of stamps) if (Number.isNaN(Date.parse(s))) fail(`${JSON.stringify(s)} is no date to V8: the generator spelled an instant wrongly`)

  // isoToDate, hhmm and shortDate of a string; hhmm of a Date.
  const isoToDate = []
  const hhmm = []
  const shortDate = []
  for (const s of [null, '', ...NOT_INSTANTS, ...stamps]) {
    isoToDate.push({ s, key: D.isoToDate(s) })
    hhmm.push({ iso: s, s: D.hhmm(s) })
  }
  for (const t of [new Date(2026, 0, 1, 7, 3).getTime(), ...Array.from({ length: count(40) }, moment)]) hhmm.push({ t, s: D.hhmm(new Date(t)) })
  // A bare day key is read as a local day here, so the keys join the list.
  for (const s of [null, '', ...NOT_INSTANTS, ...stamps, ...DAY_KEYS, ...NOT_DAY_KEYS.filter((k) => Number.isNaN(Date.parse(k)))]) shortDate.push({ iso: s, s: D.shortDate(s) })
  if (full) for (const s of [...OLD_STAMPS, ...OLD_DAY_KEYS]) shortDate.push({ iso: s, s: D.shortDate(s) })

  // plusDays: from a Date, and from a day key.
  const plusDays = []
  for (const [n, t] of [[30, NOW2], [0, NOW2]]) plusDays.push({ n, t, s: D.plusDays(n, new Date(t)) })
  plusDays.push({ n: -1, key: '2026-03-01', s: D.plusDays(-1, '2026-03-01') })
  for (let i = 0; i < count(60); i++) {
    const n = r.chance(0.75) ? r.int(-40, 40) : r.int(-20000, 20000)
    if (r.chance(0.5)) {
      const t = moment()
      plusDays.push({ n, t, s: D.plusDays(n, new Date(t)) })
    } else {
      const key = r.chance(0.9) ? someKey() : r.pick(NOT_DAY_KEYS)
      plusDays.push({ n, key, s: D.plusDays(n, key) })
    }
  }

  // groupByDay: entries by their `date` (null: an entry with none), and each
  // block as `date|label|sub|count|places`, the places its entries came from.
  const groupByDay = []
  const pushGroups = (now, dates) => {
    const entries = dates.map((date, i) => ({ rkey: `e${i}`, value: date === null ? {} : { date } }))
    const blocks = D.groupByDay(entries, new Date(now))
    groupByDay.push({ now, dates, blocks: blocks.map((b) => [b.date, b.label, b.sub, b.count, b.items.map((e) => entries.indexOf(e)).join(',')].join('|')) })
  }
  pushGroups(NOW2, ['2026-09-17', '2026-09-18', '2026-09-19'])
  pushGroups(NOW2, [])
  pushGroups(NOW2, [null, '', 'x', '2026-13-01', '2026-09-19', 'x', null, '2026-09-19'])
  for (let i = 0; i < count(30); i++) {
    const now = moment()
    const pool = [keyOf(now), keyOf(now - DAY), keyOf(now - 2 * DAY), keyOf(now + DAY), someKey(), someKey(), r.pick(NOT_DAY_KEYS.filter((k) => !k.includes('|')))]
    const dates = Array.from({ length: r.int(0, 12) }, () => (r.chance(0.1) ? null : r.pick(pool)))
    pushGroups(now, dates)
  }

  // format.js at a pinned clock: dayLabel, timeLabel, and relativeTime from
  // a week on (the nearer ones have no date in them and are in js-core-format).
  const dayLabel = []
  const relativeTime = []
  const clocks = [new Date(2026, 9, 18, 20, 20).getTime(), new Date(2026, 9, 26, 0, 30).getTime(), new Date(2026, 2, 30, 0, 10).getTime()]
  for (const tr of changes.slice(-2)) clocks.push(tr.at + DAY + r.int(0, 3600000))
  for (let i = 0; i < count(8); i++) clocks.push(moment())
  for (const now of clocks) {
    await atClock(new Date(now), () => {
      const keys = [keyOf(now), keyOf(now - DAY), keyOf(now - 2 * DAY), keyOf(now + DAY), keyOf(now - 12 * 3600000), '2026-06-30', someKey(), r.pick(NOT_DAY_KEYS), r.pick(DAY_KEYS)]
      for (const key of keys) dayLabel.push({ now, key, s: F.dayLabel(key) })
      for (const ago of [7 * DAY, 7 * DAY - 1000, 8 * DAY, 30 * DAY, r.int(7 * DAY, 400 * DAY), r.int(7 * DAY, 4000 * DAY)]) {
        const iso = new Date(now - ago).toISOString()
        relativeTime.push({ now, iso, s: F.relativeTime(iso) })
      }
    })
  }
  // The days before 1582, after the rest, so the rows above stay as they were.
  if (full) {
    const now = clocks[0]
    await atClock(new Date(now), () => {
      for (const key of OLD_DAY_KEYS) dayLabel.push({ now, key, s: F.dayLabel(key) })
      for (const iso of OLD_STAMPS) relativeTime.push({ now, iso, s: F.relativeTime(iso) })
    })
  }
  const timeLabel = []
  for (const s of [null, '', 'nonsense', ...stamps.slice(0, count(40))]) timeLabel.push({ iso: s, s: F.timeLabel(s) })

  return {
    about:
      'dates.js and the zone-reading half of format.js in one zone, in en-US. tz and offsets: as in js-core-date-<zone>.json. An instant (t, now, anchor, start, end, r) is ms since 1970. dayName, weekdayName: of new Date(t), or of the day `key` (weekdayName answers undefined for a key that is no day: no `s`). isoWeek: w of t. weekWindow: weekWindow(new Date(anchor), new Date(now)), each column as key|label|long|short|today|future. shiftWeek: shiftWeek(new Date(t), n). weekDays: of now, each day as key|instant|label|today. dateToIso: of the typed text s (undefined: no `iso`). isoToDate: of s. hhmm: of the string `iso`, or of new Date(t). shortDate: of `iso`. plusDays: plusDays(n, new Date(t)) or plusDays(n, key). groupByDay: of entries { value: { date } } for each of `dates` (null: an entry with no date) at now, each block as date|label|sub|count|the places of its entries. dayLabel: format.js#dayLabel(key) with the clock at now. relativeTime: format.js#relativeTime(iso) with the clock at now. timeLabel: format.js#timeLabel(iso).',
    zone,
    tz: process.versions.tz,
    offsets: {
      from: Date.UTC(OFFSETS_FROM, 0, 1),
      to: Date.UTC(OFFSETS_TO, 0, 1),
      // 0 - x, not -x: UTC itself would come out as -0, which JSON cannot hold.
      first: 0 - new Date(Date.UTC(OFFSETS_FROM, 0, 1)).getTimezoneOffset(),
      changes: all.map((tr) => [tr.at, 0 + tr.after / 60000]),
    },
    dayName,
    weekdayName,
    isoWeek,
    weekWindow,
    shiftWeek,
    weekDays,
    dateToIso,
    isoToDate,
    hhmm,
    shortDate,
    plusDays,
    groupByDay,
    dayLabel,
    relativeTime,
    timeLabel,
  }
}

/* ---- duration.js ---------------------------------------------------------------- */

const AWKWARD_SECONDS = [
  0, -0, 1, 29, 30, 59, 59.5, 59.9, 60, 61, 89, 90, 119, 120, 149, 150, 599, 600, 2520, 2700, 3540, 3569, 3570, 3599, 3599.5, 3599.999, 3600, 3601, 3629, 3630, 3659, 3660, 3959,
  3960, 5520, 7199, 7200, 8100, 18300, 35999, 36000, 86399, 86400, 359999, 360000, 3599999, 1e7, 1e9, 1e12, 1e15, 2 ** 53, 1e21, 1e25, 1.7976931348623157e308, 0.4, 0.5, 0.999, 1.5,
  -1, -5, -0.5, -29, -30, -31, -60, -3600, -1e25, 5e-324, NaN, Infinity, -Infinity,
]

async function durationFixture(load, fail, scale = 1) {
  const U = await load('src/utils/duration.js')
  const r = random(301)
  const seconds = [...AWKWARD_SECONDS]
  for (let i = 0; i < Math.round(260 * scale); i++) {
    const kind = i % 5
    if (kind === 0) seconds.push(r.int(0, 7200))
    else if (kind === 1) seconds.push(r.int(0, 400000))
    else if (kind === 2) seconds.push(r.int(0, 90000) + r.next())
    else if (kind === 3) seconds.push(r.int(1, 2000) * 60 + r.pick([-1, 0, 29, 30, 31, 59]))
    else seconds.push((r.next() - 0.2) * 10 ** r.int(0, 12))
  }
  const rows = (fn) => {
    // The Swift side has one nil for null and undefined: the JS must answer both alike.
    if (fn(null) !== fn(undefined)) fail(`duration.js#${fn.name} answers null and undefined differently`)
    return [null, ...seconds].map((x) => ({ x: cell(x), s: fn(x) }))
  }

  // hmsToSeconds: the three fields as a form holds them, text or nothing.
  const FIELDS = ['', '0', '1', '5', '30', '59', '60', '90', '1.9', '0.5', ' 30 ', '\t2\n', '0x10', '1e3', '1e30', 'abc', '1h', '-1', '-0.5', '-90', '+7', '.5', '5.', 'Infinity', '-Infinity', 'NaN', '１', '12,5', '007']
  const hms = []
  const pushHms = (h, m, s) => {
    const row = {}
    if (h !== undefined) row.h = h
    if (m !== undefined) row.m = m
    if (s !== undefined) row.s = s
    hms.push({ ...row, r: bitsOf(U.hmsToSeconds({ hours: h, minutes: m, seconds: s })) })
  }
  pushHms(undefined, undefined, undefined)
  pushHms('1', '30', undefined)
  pushHms('1.9', ' 30 ', '0x10')
  pushHms('Infinity', undefined, undefined)
  pushHms('Infinity', '-Infinity', undefined)
  pushHms('-Infinity', undefined, '5')
  pushHms('1e30', undefined, undefined)
  pushHms('2562047788015215', '30', undefined) // just under 2^63 seconds
  pushHms('2562047788015216', undefined, undefined) // past it
  for (const f of FIELDS) {
    pushHms(f, undefined, undefined)
    pushHms(undefined, f, undefined)
    pushHms(undefined, undefined, f)
  }
  for (let i = 0; i < Math.round(160 * scale); i++) {
    const field = () => (r.chance(0.15) ? undefined : r.chance(0.6) ? String(r.int(0, 200)) : r.pick(FIELDS))
    pushHms(field(), field(), field())
  }
  if (bitsOf(U.hmsToSeconds()) !== bitsOf(0)) fail('duration.js#hmsToSeconds() is no longer 0')

  return {
    about:
      'duration.js. formatDuration, formatDurationPadded, formatClock, hoursMins, hoursSpaced: s of the double x (16 hex digits of its bits), null for null and undefined, which answer alike. hmsToSeconds: r (a double, as bits: it can be an infinity or NaN) of { hours: h, minutes: m, seconds: s }, a field left out being undefined.',
    formatDuration: rows(U.formatDuration),
    formatDurationPadded: rows(U.formatDurationPadded),
    formatClock: rows(U.formatClock),
    hoursMins: rows(U.hoursMins),
    hoursSpaced: rows(U.hoursSpaced),
    hmsToSeconds: hms,
  }
}

/* ---- num.js ------------------------------------------------------------------------ */

// Characters that are one UTF-16 unit and one grapheme each, wherever they
// stand: the names initials() is asked about are built from these alone.
const INITIAL_LETTERS = [...'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789', ...'éèñüöøåçßÉÑØæœþðıİǆǅŉſ', ...'αβγδςσΩΣ', ...'абвгдёЖЯ', ...'中文読かなカナ', ...'!?&+=,;:()[]\'"*#@']
const INITIAL_SEPARATORS = [' ', ' ', ' ', '.', '_', '-', '\t', '\n', ' ', '　', '﻿', '  ', ' - ', '._', '-.-']

async function numFixture(load, fail, scale = 1) {
  const N = await load('src/utils/num.js')
  const r = random(401)
  const n = (k) => Math.round(k * scale)
  const number = () => {
    const kind = r.int(0, 5)
    if (kind === 0) return r.int(-20, 120)
    if (kind === 1) return r.int(-2000, 12000) / 10 ** r.int(0, 4)
    if (kind === 2) return (r.next() - 0.3) * 10 ** r.int(-3, 9)
    if (kind === 3) return r.int(-200, 200) + r.pick([0.5, 0.25, 0.125, 0.75])
    if (kind === 4) return r.pick([0, -0, 1, -1, 100, 0.1, 0.01, 1e21, -1e21, 1e-9, 5e-324])
    return r.pick([NaN, Infinity, -Infinity, 0, 50])
  }

  const clamp = []
  for (const a of [[5, 0, 10], [-1, 0, 10], [11, 0, 10], [NaN, 0, 10], [5, 10, 0], [-5, 10, 0], [15, 10, 0], [5, NaN, 10], [5, 0, NaN], [0, -0, -0], [-0, 0, 0], [Infinity, 0, 10], [-Infinity, 0, 10]]) {
    clamp.push({ v: bitsOf(a[0]), lo: bitsOf(a[1]), hi: bitsOf(a[2]), r: bitsOf(N.clamp(...a)) })
  }
  for (let i = 0; i < n(120); i++) {
    const a = [number(), number(), number()]
    clamp.push({ v: bitsOf(a[0]), lo: bitsOf(a[1]), hi: bitsOf(a[2]), r: bitsOf(N.clamp(...a)) })
  }

  // snapToStep: with every argument, with the range left to its defaults,
  // and with the step left out too.
  const snap = []
  const pushSnap = (raw, step, min, max) => {
    const row = { raw: bitsOf(raw) }
    const args = [raw]
    if (step !== undefined) {
      row.step = bitsOf(step)
      args.push(step)
      if (min !== undefined) {
        row.min = bitsOf(min)
        row.max = bitsOf(max)
        args.push(min, max)
      }
    }
    snap.push({ ...row, r: bitsOf(N.snapToStep(...args)) })
  }
  for (const a of [
    [13, 5, 0, 100], [0.123, 0.01, 0, 1], [150, 10, 0, 100], [-3, 2, 0, 9], [-2.5, 1], [-2.5, 1, -10, 10], [2.5, 1], [0.5], [1.5], [-0.5, 1, -5, 5], [0.3, 0.1, 0, 1], [0.7, 0.1, 0, 1],
    [5, 0], [5, NaN], [5, -1], [5, -0.5, -10, 10], [7, 2, 0, 10], [7.5, 0.25, 0, 10], [1e25, 0.5, 0, 1e30], [NaN, 1], [NaN, 0.1], [Infinity, 1], [Infinity, 0.5, 0, Infinity], [-Infinity, 0.5, -Infinity, 0],
    [-1e-9, 0.5, -1, 1], [1e-7, 0.000001, 0, 1], [0.0000005, 0.000001, 0, 1], [0.1 + 0.2, 0.05, 0, 1], [33.335, 0.01, 0, 100], [1.005, 0.01, 0, 2], [8.345, 0.01, 0, 10], [50], [101], [-1],
    [5, Infinity], [5, 1e-320, 0, 10], [3, 7, 0, 100], [3.5, 7, 0, 100], [1e21, 0.5, 0, 1e22],
  ]) pushSnap(...a)
  for (let i = 0; i < n(200); i++) {
    const raw = number()
    const step = r.chance(0.5) ? r.pick([1, 5, 10, 2, 0.5, 0.25, 0.1, 0.05, 0.01, 0.001, 3, 7, 15, 0, -1, -0.1]) : r.int(1, 2000) / 10 ** r.int(0, 4)
    const form = r.int(0, 9)
    if (form === 0) pushSnap(raw)
    else if (form <= 2) pushSnap(raw, step)
    else {
      const lo = r.chance(0.6) ? 0 : r.int(-100, 50)
      pushSnap(raw, step, lo, r.chance(0.9) ? lo + r.int(0, 200) : lo - r.int(1, 20))
    }
  }

  const ratio = []
  const pushRatio = (v, min, max) => ratio.push({ v: bitsOf(v), min: bitsOf(min), max: bitsOf(max), ratio: bitsOf(N.ratio(v, min, max)), pct: bitsOf(N.pct(v, min, max)), str: N.pctStr(v, min, max) })
  for (const a of [[5, 0, 10], [5, 5, 5], [20, 0, 10], [1, 0, 3], [2, 0, 3], [1, 0, 7], [NaN, 0, 3], [2, 0, Infinity], [2, -Infinity, 0], [2, NaN, 3], [-1, 0, 10], [5, 10, 0], [0.1, 0, 0.3], [1, 0, 1e-320], [3, 0, 9], [1, 0, 6], [5, 0, 8]]) pushRatio(...a)
  for (let i = 0; i < n(160); i++) pushRatio(number(), number(), number())

  // initials: names as people and handles are written.
  const names = [null, '', ' ', 'mira', 'Mira Okafor', '@jonas.berg', 'a-b-c', 'Mira', 'm', '@', '@@a', ' @a b', '@ a b', 'a b', '._-', '-a', 'a.', '.a.b.', 'ßa', 'ß', 'ǆx', 'ŉ b', 'alexrivera.bsky.social', '@sam', 'Jean-Luc Picard Jr', 'é', '   ', 'x y z', 'A_B', 'a\tb', 'a\nb', '﻿a b', 'a@b', '@a@b', '中文', '中 文', 'İstanbul', 'ıİ', 'ǅ ǅ']
  for (let i = 0; i < n(220); i++) {
    const words = r.int(1, 4)
    let s = r.chance(0.2) ? '@' : ''
    if (r.chance(0.1)) s = r.pick(INITIAL_SEPARATORS) + s
    for (let w = 0; w < words; w++) {
      if (w > 0) s += r.pick(INITIAL_SEPARATORS)
      const length = r.int(1, 6)
      for (let k = 0; k < length; k++) s += r.pick(INITIAL_LETTERS)
    }
    if (r.chance(0.1)) s += r.pick(INITIAL_SEPARATORS)
    names.push(s)
  }
  for (const name of names) {
    for (const c of name || '') if (c.length !== 1) fail(`initials: ${JSON.stringify(name)} holds a character of more than one UTF-16 unit, where the Swift port differs on purpose`)
    if (/\p{M}/u.test(name || '')) fail(`initials: ${JSON.stringify(name)} holds a combining mark, where the Swift port differs on purpose`)
  }

  return {
    about:
      'num.js. A double is the 16 hex digits of its bits. clamp: r = clamp(v, lo, hi). snapToStep: r = snapToStep(raw, step, min, max), with the arguments a row leaves out left to their defaults. ratio: ratio(v, min, max), pct and pctStr (`str`). initials: s = initials(name).',
    clamp,
    snapToStep: snap,
    ratio,
    initials: names.map((name) => ({ name, s: N.initials(name) })),
  }
}

/* ---- labels.js of a tracker record --------------------------------------------------- */

async function labelsFixture(load, fail, scale = 1) {
  const { labelOf, LABEL_IDS } = await load('src/utils/labels.js')
  const { colorIdOf } = await load('src/utils/trackerGlyph.js')
  const r = random(501)

  // Whole records, and things that are not one. What stands where `color`
  // is: every kind of JSON value.
  const colors = [
    'brick', ' Slate ', '#3E6CA0', '#888888', 'grey', 'moss', 'teal', '', ' ', 'MUSTARD', '#abc', 'abc', '123456', '123', 123456, 123, 255, 808, 304050, 150000, 100000, 999999, 111, 0, 1, 12, 1234,
    12345, 1234567, -12345, -123, 12.5, 123.5, 1e21, 1.5e-7, 2 ** 53, 0.5, true, false, null, {}, { a: 1 }, { color: 'brick' }, { value: 'brick' }, [], ['brick'], ['#3E6CA0'], [' moss '],
    ['brick', 'moss'], [null], [null, null], [[['plum']]], [123456], [1, 2, 3], [12, 34, 56], [''], [[]], [{}], [true], ['grey'], [['kraft'], []], [null, 'plum'], ['plum', null],
  ]
  const trackers = []
  for (const color of colors) trackers.push({ value: { color } })
  trackers.push({ value: {} }, {}, { color: 'brick' }, { value: 'brick' }, { value: null }, { value: ['brick'] }, { value: 5 }, { value: { name: 'Run' } }, { uri: 'at://x/y/z', value: { name: 'Run', color: 'plum' } })
  // Numbers at length: the ones whose digits are three or six hex digits are colours.
  for (let i = 0; i < Math.round(170 * scale); i++) {
    const kind = i % 6
    let color
    if (kind === 0) color = r.int(100, 999)
    else if (kind === 1) color = r.int(100000, 999999)
    else if (kind === 2) color = r.int(0, 99999999)
    else if (kind === 3) color = [r.pick([...LABEL_IDS, 'grey', '#c0392b', '#27ae60', 'x', r.int(100, 999)])]
    else if (kind === 4) color = r.pick([r.int(-999999, -1), r.int(1, 999999) / 10, r.int(1, 999) * 1000])
    else color = String(r.int(0, 999999)).padStart(r.pick([3, 6]), '0')
    trackers.push({ value: { color } })
  }

  const rows = trackers.map((tracker) => ({ tracker, label: labelOf(tracker), color: colorIdOf(tracker) }))
  for (const row of rows) {
    if (row.label !== null && !LABEL_IDS.includes(row.label)) fail(`labelOf answered ${JSON.stringify(row.label)}`)
    if (row.color !== (row.label || 'grey')) fail('trackerGlyph.js#colorIdOf is no longer labelOf(tracker) || "grey"')
  }
  // The one input the JS throws on: an object whose own `toString` is no function.
  const throwing = [{ value: { color: { toString: 'x' } } }, { value: { color: [{ toString: 1 }] } }]
  for (const tracker of throwing) {
    let threw = false
    try {
      labelOf(tracker)
    } catch {
      threw = true
    }
    if (!threw) fail(`labelOf(${JSON.stringify(tracker)}) no longer throws`)
    rows.push({ tracker, throws: true })
  }
  return {
    about:
      'labels.js#labelOf(tracker) as `label` (null: no label) and trackerGlyph.js#colorIdOf(tracker) as `color`, for whole tracker records and for things that are not one. A row with `throws` is one the JS throws a TypeError on, and has no answer.',
    trackers: rows,
  }
}

/* ---- constants/schemes.js --------------------------------------------------------------- */

async function schemesFixture(load, fail) {
  const S = await load('src/constants/schemes.js')
  const known = ['COLOR_SCHEMES', 'DEFAULT_SCHEME', 'SCHEME_IDS', 'UNLOCKABLE_SCHEMES', 'isSchemeUnlocked']
  const added = Object.keys(S).filter((k) => !known.includes(k))
  if (added.length) fail(`constants/schemes.js exports ${added.join(', ')}, which this exporter does not read: add it here and to Model/Schemes.swift`)

  const ids = [...S.SCHEME_IDS, 'nope', '', 'Sky', 'SUNSET', ' sky', 'sunset ', 'constructor', 'toString']
  const unlocked = []
  for (const id of ids) {
    // The defaults: level 1, no referral premium.
    unlocked.push({ id, r: S.isSchemeUnlocked(id) })
    for (const level of [-1, 0, 1, 2, 3, 5, 6, 9, 10, 15, 16, 17, 99]) unlocked.push({ id, level, r: S.isSchemeUnlocked(id, level) })
    for (const level of [1, 2]) unlocked.push({ id, level, premium: true, r: S.isSchemeUnlocked(id, level, true) })
    unlocked.push({ id, level: 99, premium: false, r: S.isSchemeUnlocked(id, 99, false) })
  }
  return {
    about:
      'constants/schemes.js. schemes: COLOR_SCHEMES. defaultScheme: DEFAULT_SCHEME. ids: SCHEME_IDS. unlockable: the ids of UNLOCKABLE_SCHEMES. unlocked: r = isSchemeUnlocked(id, level, premium), an argument a row leaves out left to its default.',
    schemes: S.COLOR_SCHEMES,
    defaultScheme: S.DEFAULT_SCHEME,
    ids: S.SCHEME_IDS,
    unlockable: S.UNLOCKABLE_SCHEMES.map((s) => s.id),
    unlocked,
  }
}

/* ---- registration -------------------------------------------------------------------------- */

export const builders = { DATE_ZONES, datesFixture, durationFixture, numFixture, labelsFixture, schemesFixture }

export default function register({ fixture, load, atClock, fail, LONDON }) {
  DATE_ZONES.forEach((entry, index) => {
    fixture(`js-small-dates-${entry.name}`, () => datesFixture(load, atClock, fail, entry, 701 + index), { zone: entry.zone, depth: 2 })
  })
  fixture('js-small-duration', () => durationFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-small-num', () => numFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-small-labels', () => labelsFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-small-schemes', () => schemesFixture(load, fail), { zone: LONDON, depth: 2 })
}

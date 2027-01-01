#!/usr/bin/env node
/**
 * check-checkin — the check-in model's test bench (plan P1.2).
 *
 * There is no test runner in this repo, so this is one: check-ins, device
 * settings, trackers, entries and occurrence records in their EXACT stored
 * shapes (store Records with `value`, number entries on per-day dates, the
 * occurrence rkey `<id>-<YYYY-MM-DD>-<n>`), run through utils/checkin.js at
 * pinned moments, with the rules the Home hero, the check-in flow and the
 * summary depend on asserted.
 *
 *   node scripts/check-checkin.mjs     → exits 0, prints a line per group
 */

// A PINNED zone, so a run reads the same on every machine (the `local days`
// group switches zones on purpose, then comes back). London also puts the end
// of summer time a week after the pinned moment.
process.env.TZ = 'Europe/London'

import {
  SCHEDULE_KINDS,
  OCCURRENCE_STATES,
  CATCH_UP_UNTIL,
  DEFAULT_RANDOM_WINDOW,
  SECONDS_PER_CARD,
  dayKey,
  isDay,
  parseDay,
  addDays,
  isoWeekday,
  weekStart,
  weekDays,
  parseClock,
  atClock,
  isValidCheckinId,
  normalizeSchedule,
  runsOn,
  isPaused,
  seedFor,
  lcg,
  randomMinutes,
  occurrenceRkey,
  parseOccurrenceRkey,
  readOccurrence,
  nextOccurrenceN,
  occurrencesFor,
  occurrenceStates,
  catchUpFor,
  nextOccurrence,
  rankCheckins,
  soonestCheckin,
  startTarget,
  slotProgress,
  asksAgainAfterLogging,
  queueFor,
  progressFor,
  streak,
  DEVICE_ONLY_KEYS,
  withoutDeviceFields,
} from '../src/utils/checkin.js'
import { clockTime } from '../src/utils/timeOfDay.js'

// A moment as its 'HH:MM' here, or null.
const hhmm = (d) => clockTime(d, '24h') || null

let failures = 0
let checks = 0

function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}

function group(name, fn) {
  console.log(name)
  fn()
}

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)

/* ==========================================================================
   Fixtures — the stored shapes, not convenient ones.
   ========================================================================== */

// The artboards' moment (D1, DD1): Sunday 18 October 2026, 20:20 local; the
// evening check-in asks at 20:30. D1b is the next morning before noon.
const NOW = new Date(2026, 9, 18, 20, 20)
const MON_AM = new Date(2026, 9, 19, 7, 30)
const TODAY = '2026-10-18'
const MONDAY = '2026-10-19'

// Independent of the module under test: plain calendar maths at local noon.
const pad = (n) => String(n).padStart(2, '0')
const key = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
const back = (n) => key(new Date(2026, 9, 18 - n, 12)) // n days before Sunday 18 Oct
const at = (day, hm) => {
  const [y, mo, d] = day.split('-').map(Number)
  const [h, m] = hm.split(':').map(Number)
  return new Date(y, mo - 1, d, h, m)
}
const iso = (day, hm) => at(day, hm).toISOString()

const DID = 'did:plc:test'
const NS = 'app.ethogram'

const tracker = (substrate, rkey, value) => ({
  substrate,
  uri: `at://${DID}/${NS}.${substrate}/${rkey}`,
  cid: null,
  rkey,
  value: { $type: `${NS}.${substrate}`, visibility: 'public', createdAt: iso('2026-09-01', '09:00'), ...value },
})

const water = tracker('number', 'water', { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate', goal: { type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } } })
const stretch = tracker('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle', scale: 0, color: 'moss', goal: { type: 'streak', cadence: { frequency: 'daily' } } })
const mood = tracker('number', 'mood', { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 }, color: 'plum', visibility: 'unlisted', prompt: 'How was today, overall?' })
const run = tracker('number', 'run', { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', prompt: 'How far did you run?' })
const strength = tracker('dataset', 'strength', { name: 'Strength', inputMethod: 'form', color: 'kraft', prompt: 'Did you train today?', fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }] })
const garden = tracker('list', 'garden', { name: 'Garden log', inputMethod: 'note', color: 'mustard' })
const meditate = tracker('number', 'meditate', { name: 'Meditate', inputMethod: 'toggle', scale: 0, color: 'moss' })
const weight = tracker('number', 'weight', { name: 'Weight', inputMethod: 'value', unit: 'kg', scale: 1 })
const reading = tracker('time', 'reading', { name: 'Reading', inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'] })
const old = tracker('number', 'old', { name: 'Old habit', inputMethod: 'toggle', scale: 0, archivedAt: iso('2026-10-01', '09:00') })
const steps = tracker('number', 'steps', { name: 'Posts', inputMethod: 'value', scale: 0, connection: { collection: 'app.bsky.feed.post', metric: 'count' } })
const SPACE = `at:space/${DID}/${NS}.space.personal/self`
const secret = { substrate: 'number', uri: `${SPACE}/${DID}/${NS}.number/secret`, cid: null, rkey: 'secret', space: SPACE, value: { name: 'Secret', inputMethod: 'toggle', scale: 0, visibility: 'unlisted' } }
const GONE = `at://${DID}/${NS}.number/gone`
const TRACKERS = [water, stretch, mood, run, strength, garden, meditate, weight, reading, old, steps, secret]
const u = (...ts) => ts.map((t) => t.uri)

let tidN = 0
const entry = (t, date, value, extra = {}) => ({
  uri: `at://${DID}/${NS}.entry/e${++tidN}`,
  cid: null,
  rkey: `e${tidN}`,
  value: { $type: `${NS}.entry`, tracker: t.uri, trackerKind: t.substrate, date, ...(value == null ? {} : { value }), visibility: t.value.visibility, createdAt: iso(date, '12:00'), ...extra },
})

// The sample week, Mon 12 to Sun 18 Oct (data-map §10.4). Water's 5 today was
// logged outside the check-in; Meditate and Weight were answered this morning.
function entriesFixture() {
  const e = {}
  const add = (t, list) => (e[t.uri] = list.sort((a, b) => (a.value.date < b.value.date ? -1 : 1)))
  add(water, [8, 7, 8, 6, 8, 8, 5].map((v, i) => entry(water, back(6 - i), v)))
  add(stretch, [1, 1, 1, 1, 1].map((v, i) => entry(stretch, back(5 - i), v)))
  add(mood, [3, 4, 2, 3, 4, 4].map((v, i) => entry(mood, back(6 - i), v)))
  add(run, [entry(run, back(3), 80), entry(run, back(1), 61)])
  add(strength, [entry(strength, back(6), null, { fields: [{ key: 'exercise', text: 'Squat' }] }), entry(strength, back(3), null, { fields: [{ key: 'exercise', text: 'Squat' }] })])
  add(garden, [entry(garden, back(5), 1, { note: 'Beans up.' }), entry(garden, back(3), 1, { note: 'Garlic in, bed three.' })])
  add(meditate, Array.from({ length: 13 }, (_, i) => entry(meditate, back(12 - i), 1)))
  add(weight, [718, 719, 717, 716, 716, 715, 714].map((v, i) => entry(weight, back(6 - i), v)))
  return e
}
const ENTRIES = entriesFixture()

const morning = { id: 'morning', name: 'Morning', trackers: u(meditate, weight), schedule: { kind: 'times', count: 1, days: [1, 2, 3, 4, 5, 6, 7] } }
const evening = { id: 'evening', name: 'Evening', trackers: u(water, stretch, mood, run, strength, garden), schedule: { kind: 'times', count: 1 } }
const moodSample = { id: 'mood-sample', name: 'Mood', trackers: u(mood), schedule: { kind: 'random', count: 3 }, paused: true }
const moodLive = { ...moodSample, paused: false }
const weighIn = { id: 'weigh-in', name: 'Weigh in', trackers: u(weight), schedule: { kind: 'count', count: 2, period: 'week' } }
const review = { id: 'weekend-review', name: 'Weekend review', trackers: u(garden, reading), schedule: { kind: 'anytime' } }
const CHECKINS = [morning, evening, moodSample, weighIn, review]

// This device: the times and the window never leave it (D-1). The window uses
// the device store's { from, to } spelling; the model also reads { start, end }.
const DEVICES = {
  morning: { times: ['07:00'], remind: true },
  evening: { times: ['20:30'], remind: true },
  'mood-sample': { window: { from: '10:00', to: '20:00' } },
}
const devM = DEVICES.morning
const devE = DEVICES.evening
const devR = DEVICES['mood-sample']

const occ = (id, date, n, { answered = [], skipped = [], start = '20:31', finish = '20:52', finishedAt, entries } = {}) => {
  const rkey = `${id}-${date}-${n}`
  const value = { $type: `${NS}.checkin`, checkin: id, date, n, answered, skipped, startedAt: iso(date, start), createdAt: iso(date, start) }
  if (finishedAt) value.finishedAt = finishedAt
  else if (finish) value.finishedAt = iso(date, finish)
  if (entries) value.entries = entries
  return { uri: `at://${DID}/${NS}.checkin/${rkey}`, cid: null, rkey, value }
}

// Morning off 0 to 23 (today answered at 07:12), evening off 1 to 23: the
// "23-day streak" before tonight (D1) and "24" after (D3).
const morningHistory = () => Array.from({ length: 24 }, (_, i) => occ('morning', back(i), 1, { start: '07:00', finish: '07:12', answered: u(meditate, weight) }))
const eveningHistory = (from = 1) => Array.from({ length: 24 - from }, (_, i) => occ('evening', back(i + from), 1, { answered: u(water, stretch, mood, run, strength, garden) }))
const RECORDS = [...morningHistory(), ...eveningHistory()]

/* ==========================================================================
   Groups
   ========================================================================== */

group('constants', () => {
  ok(same(SCHEDULE_KINDS, ['anytime', 'times', 'random', 'count']), 'the four schedule kinds of D-11')
  ok(['upcoming', 'due', 'waiting', 'open', 'in-progress', 'done', 'missed', 'paused'].every((s) => OCCURRENCE_STATES.includes(s)), 'every occurrence state is named')
  ok(CATCH_UP_UNTIL === '12:00', 'the catch-up runs until noon (D1b)')
  ok(DEFAULT_RANDOM_WINDOW.start === '10:00' && DEFAULT_RANDOM_WINDOW.end === '20:00', 'the default random window is 10:00 to 20:00')
  ok(SECONDS_PER_CARD * 6 === 120, 'six cards is about two minutes')
})

group('rkeys', () => {
  ok(occurrenceRkey('evening', '2026-10-18', 1) === 'evening-2026-10-18-1', 'the D-2 rkey shape')
  ok(occurrenceRkey('weekend-review', '2026-10-17', 12) === 'weekend-review-2026-10-17-12', 'a hyphenated id and a two-digit n')
  ok(same(parseOccurrenceRkey('evening-2026-10-18-1'), { id: 'evening', date: '2026-10-18', n: 1 }), 'parses the D-2 rkey')
  ok(same(parseOccurrenceRkey('weekend-review-2026-10-17-12'), { id: 'weekend-review', date: '2026-10-17', n: 12 }), 'parses a hyphenated id from the right')
  ok(same(parseOccurrenceRkey('a-2026-10-18-2026-10-18-1'), { id: 'a-2026-10-18', date: '2026-10-18', n: 1 }), 'an id that itself looks like a date')
  ok(same(parseOccurrenceRkey('x-1-2026-01-01-9'), { id: 'x-1', date: '2026-01-01', n: 9 }), 'an id ending in digits')
  ok(same(parseOccurrenceRkey('abc--2026-10-18-3'), { id: 'abc-', date: '2026-10-18', n: 3 }), 'an id ending in a hyphen')
  ok(same(parseOccurrenceRkey('3kp2abcdefghi-2026-10-18-99'), { id: '3kp2abcdefghi', date: '2026-10-18', n: 99 }), 'a TID id and n = 99')
  const long = 'a'.repeat(31) + 'z'
  ok(occurrenceRkey(long, '2026-10-18', 99).length === 46, 'the longest rkey is 46 characters')
  ok(same(parseOccurrenceRkey(occurrenceRkey(long, '2026-10-18', 99)), { id: long, date: '2026-10-18', n: 99 }), 'the longest rkey round-trips')

  // Refusals: the builder never makes a broken rkey, the parser never invents one.
  ok(occurrenceRkey('a'.repeat(33), '2026-10-18', 1) === null, 'an id over 32 characters is refused')
  ok(occurrenceRkey('Evening', '2026-10-18', 1) === null, 'an uppercase id is refused')
  ok(occurrenceRkey('-evening', '2026-10-18', 1) === null, 'an id starting with a hyphen is refused')
  ok(occurrenceRkey('my_id', '2026-10-18', 1) === null, 'an underscore is refused')
  ok(occurrenceRkey('', '2026-10-18', 1) === null && occurrenceRkey(null, '2026-10-18', 1) === null, 'an empty or missing id is refused')
  ok(occurrenceRkey('evening', '2026-02-30', 1) === null, 'an impossible date is refused')
  ok(occurrenceRkey('evening', '2026-1-5', 1) === null, 'an unpadded date is refused')
  ok(occurrenceRkey('evening', '2026-10-18', 0) === null, 'n = 0 is refused')
  ok(occurrenceRkey('evening', '2026-10-18', 100) === null, 'n = 100 is refused')
  ok(occurrenceRkey('evening', '2026-10-18', 1.5) === null, 'a fractional n is refused')
  ok(occurrenceRkey('evening', '2026-10-18', '1') === null, 'a string n is refused')
  for (const bad of ['evening-2026-10-18-01', 'evening-2026-10-18-0', 'evening-2026-10-18-100', 'evening-2026-10-18', 'evening', 'Evening-2026-10-18-1', 'evening-2026-02-30-1', '-2026-10-18-1', 'evening-2026-10-18-1x', ' evening-2026-10-18-1', '', null, undefined, 42, {}]) {
    ok(parseOccurrenceRkey(bad) === null, `parse refuses ${JSON.stringify(bad)}`)
  }

  // Round trips and the atproto record-key charset, over many combinations.
  const ids = ['morning', 'evening', 'mood-sample', 'weigh-in', 'weekend-review', 'a', '0', 'a-1', 'x--y', '3kp2abcdefghi']
  const dates = ['2026-01-01', '2026-02-28', '2026-10-18', '2026-12-31', '2028-02-29']
  let trips = true
  let charset = true
  for (const id of ids) {
    for (const date of dates) {
      for (const n of [1, 2, 9, 10, 42, 99]) {
        const rk = occurrenceRkey(id, date, n)
        if (!same(parseOccurrenceRkey(rk), { id, date, n })) trips = false
        if (!/^[A-Za-z0-9._:~-]{1,512}$/.test(rk) || rk === '.' || rk === '..') charset = false
      }
    }
  }
  ok(trips, 'build then parse round-trips 300 combinations')
  ok(charset, 'every rkey stays inside the atproto record-key charset')

  ok(isValidCheckinId('evening') && isValidCheckinId('weekend-review') && isValidCheckinId('a'.repeat(32)), 'valid ids')
  ok(!isValidCheckinId('a'.repeat(33)) && !isValidCheckinId('A') && !isValidCheckinId('a b') && !isValidCheckinId(7), 'invalid ids')

  ok(nextOccurrenceN([], 'review', TODAY) === 1, 'the first occurrence of a day is n = 1')
  const recs = [occ('review', TODAY, 1), occ('review', TODAY, 2, { finish: null }), occ('review', back(1), 5), occ('other', TODAY, 7)]
  ok(nextOccurrenceN(recs, 'review', TODAY) === 3, 'one more than the day’s highest n')
  ok(nextOccurrenceN(recs, 'review', back(1)) === 6, 'per day')
  ok(nextOccurrenceN(recs, 'review', NOW) === 3, 'a Date is read as its local day')
  ok(nextOccurrenceN([occ('review', TODAY, 99)], 'review', TODAY) === null, 'none past 99')
  ok(nextOccurrenceN(recs, 'review', 'not a day') === null && nextOccurrenceN(null, 'review', TODAY) === 1, 'malformed input')
})

group('records', () => {
  const rec = occ('evening', TODAY, 1, { answered: [water.uri, water.uri, 5, null], skipped: u(run), entries: ['at://x/e/1'] })
  const o = readOccurrence(rec)
  ok(o.checkin === 'evening' && o.date === TODAY && o.n === 1 && o.rkey === 'evening-2026-10-18-1', 'a store Record reads')
  ok(same(o.answered, [water.uri]) && same(o.skipped, [run.uri]) && same(o.entries, ['at://x/e/1']), 'lists are de-duplicated and keep only URIs')
  ok(o.finished && o.finishedAt === rec.value.finishedAt && o.record === rec, 'finished, and the record is kept')
  ok(readOccurrence(rec.value)?.rkey === 'evening-2026-10-18-1', 'a bare value reads')
  ok(readOccurrence({ rkey: 'mood-sample-2026-10-18-2', value: { answered: [] } })?.checkin === 'mood-sample', 'falls back to the rkey')
  ok(readOccurrence({ uri: `at://${DID}/${NS}.checkin/weigh-in-2026-10-14-1`, value: {} })?.date === '2026-10-14', 'falls back to the URI')
  ok(readOccurrence({ value: { checkin: 'evening', date: TODAY, n: 1, finishedAt: 'garbage' } }).finished === false, 'an unparseable finishedAt is not finished')
  ok(readOccurrence({ value: { checkin: 'evening', date: TODAY, n: 1, answered: 'x' } }).answered.length === 0, 'a non-array list reads empty')
  for (const bad of [null, undefined, 42, 'x', {}, { value: null }, { value: { checkin: 'evening' } }, { value: { checkin: 'Evening', date: TODAY, n: 1 } }, { value: { checkin: 'evening', date: TODAY, n: 0 } }]) {
    ok(readOccurrence(bad) === null, `readOccurrence refuses ${JSON.stringify(bad)}`)
  }

  // Each record is read once and each list sorted once, by the object itself.
  ok(readOccurrence(rec) === o && Object.isFrozen(o) && Object.isFrozen(o.answered) && Object.isFrozen(o.entries), 'a record read again is the same answer, which no one can change')
  const empty = { value: {} }
  ok(readOccurrence(empty) === null && readOccurrence(empty) === null, 'nothing read stays nothing')
  const redone = { ...rec, value: { ...rec.value, answered: [], finishedAt: undefined } }
  ok(!readOccurrence(redone).finished && readOccurrence(redone).answered.length === 0 && readOccurrence(rec).finished, 'the record that replaces it is read for itself')
  const list = [occ('review', TODAY, 2), rec, occ('evening', back(1), 1), occ('review', TODAY, 1)]
  ok(nextOccurrenceN(list, 'review', TODAY) === 3 && nextOccurrenceN(list, 'evening', TODAY) === 2 && nextOccurrenceN(list, 'review', TODAY) === 3, 'one list, asked about two check-ins')
  ok(nextOccurrenceN([...list, occ('review', TODAY, 3)], 'review', TODAY) === 4 && nextOccurrenceN(list, 'review', TODAY) === 3, 'the list that replaces it too')
  ok(list[0].rkey === `review-${TODAY}-2` && list.length === 4, 'the records keep their own order')
})

group('local days', () => {
  ok(dayKey(NOW) === TODAY && dayKey(MON_AM) === MONDAY, 'dayKey is the local day')
  ok(dayKey(new Date(2026, 9, 18, 23, 59)) === TODAY && dayKey(new Date(2026, 9, 19, 0, 0)) === MONDAY, 'midnight starts the next day')
  ok(dayKey(new Date('nope')) === null && dayKey(TODAY) === null && dayKey(null) === null, 'dayKey needs a valid Date')
  ok(isDay('2028-02-29') && !isDay('2026-02-29') && !isDay('2026-13-01') && !isDay('2026-1-01') && !isDay('2026-10-18T00:00') && !isDay(null), 'isDay is a real calendar day')
  ok(parseDay(TODAY).getTime() === new Date(2026, 9, 18).getTime() && parseDay(NOW).getTime() === new Date(2026, 9, 18).getTime() && parseDay('x') === null, 'parseDay is the day’s first instant')
  ok(addDays('2026-12-31', 1) === '2027-01-01' && addDays('2027-01-01', -1) === '2026-12-31', 'across a year')
  ok(addDays('2026-03-01', -1) === '2026-02-28' && addDays('2028-03-01', -1) === '2028-02-29', 'across February, leap and not')
  ok(addDays(TODAY, 0) === TODAY && addDays(NOW, 1) === MONDAY && addDays(TODAY, 1.7) === MONDAY, 'zero, a Date, a fraction')
  ok(addDays(TODAY, 365) === '2027-10-18' && addDays(TODAY, -365) === '2025-10-18', 'a year either way')
  ok(addDays('x', 1) === null && addDays(TODAY, NaN) === null && addDays(TODAY, Infinity) === null, 'malformed input')
  ok(isoWeekday(TODAY) === 7 && isoWeekday(MONDAY) === 1 && isoWeekday('2026-10-14') === 3 && isoWeekday('x') === null, 'ISO weekdays, Monday = 1, Sunday = 7')
  ok(weekStart(TODAY) === '2026-10-12' && weekStart(MONDAY) === MONDAY && weekStart('2026-10-14') === '2026-10-12', 'weeks start on Monday (D-18)')
  ok(weekStart('2027-01-03') === '2026-12-28' && weekStart('2026-03-01') === '2026-02-23', 'a week across a year and a month')
  const wk = weekDays(TODAY)
  ok(wk.length === 7 && wk[0] === '2026-10-12' && wk[6] === TODAY && weekDays('x').length === 0, 'weekDays is Monday to Sunday')
  ok(parseClock('07:00') === 420 && parseClock('7:00') === 420 && parseClock(' 20:30 ') === 1230 && parseClock('00:00') === 0 && parseClock('23:59') === 1439, 'parseClock')
  ok(parseClock('24:00') === 1440 && parseClock('24:01') === null && parseClock('12:60') === null && parseClock('7:5') === null && parseClock(730) === null && parseClock('') === null, 'parseClock refuses the rest')
  ok(hhmm(atClock(TODAY, '20:30')) === '20:30' && dayKey(atClock(TODAY, '20:30')) === TODAY, 'atClock and hhmm')
  ok(hhmm(atClock(TODAY, 1500)) === '01:00' && dayKey(atClock(TODAY, 1500)) === MONDAY, 'minutes past 1440 roll into the next day')
  ok(atClock('x', '10:00') === null && atClock(TODAY, 'nope') === null && atClock(TODAY, -5) === null && hhmm(null) === null, 'malformed input')

  // DST: the zone changes under the same code. The oracle is UTC calendar
  // maths, which has no DST, against the local maths of the module.
  const ZONES = ['America/New_York', 'Europe/London', 'Australia/Sydney', 'America/Santiago', 'Pacific/Auckland', 'Asia/Kolkata']
  const utcKey = (i) => new Date(Date.UTC(2026, 0, 1 + i)).toISOString().slice(0, 10)
  for (const tz of ZONES) {
    process.env.TZ = tz
    let stepOk = true
    let wdOk = true
    let wsOk = true
    let parseOk = true
    const transitions = []
    for (let i = 0; i < 400; i++) {
      const k = utcKey(i)
      if (addDays('2026-01-01', i) !== k || addDays(k, 1) !== utcKey(i + 1) || addDays(utcKey(i + 1), -1) !== k) stepOk = false
      if (isoWeekday(k) !== ((new Date(Date.UTC(2026, 0, 1 + i)).getUTCDay() + 6) % 7) + 1) wdOk = false
      const ws = weekStart(k)
      if (isoWeekday(ws) !== 1 || ws > k || addDays(ws, 6) < k) wsOk = false
      if (dayKey(parseDay(k)) !== k || dayKey(atClock(k, '23:59')) !== k) parseOk = false
      if (parseDay(utcKey(i + 1)) - parseDay(k) !== 86400000) transitions.push(k)
    }
    ok(stepOk, `${tz}: addDays steps one calendar day at a time for 400 days`)
    ok(wdOk, `${tz}: isoWeekday matches the calendar every day`)
    ok(wsOk, `${tz}: weekStart is always the Monday on or before`)
    ok(parseOk, `${tz}: every day starts and ends on itself`)
    ok(transitions.length === (tz === 'Asia/Kolkata' ? 0 : 2), `${tz}: ${tz === 'Asia/Kolkata' ? 'no' : 'two'} DST days in the span`)
    for (const d of transitions) {
      const [slot] = occurrenceStates({ id: 'day', trackers: [], schedule: { kind: 'count', count: 1 } }, null, [], d, atClock(d, '12:00'))
      const hours = (slot.closesAt - slot.opensAt) / 3600000
      ok(dayKey(slot.opensAt) === d && dayKey(slot.closesAt) === addDays(d, 1) && (hours === 23 || hours === 25), `${tz} ${d}: a count slot spans the whole ${hours}-hour day`)
      const timesOk = ['00:30', '01:30', '02:30', '03:30', '23:30'].every((t) => dayKey(occurrencesFor({ id: 't', schedule: { kind: 'times' } }, { times: [t] }, d)[0].at) === d)
      ok(timesOk, `${tz} ${d}: a clock time in the small hours stays on its day`)
      const two = occurrencesFor({ id: 't', schedule: { kind: 'times', count: 5 } }, { times: ['00:30', '01:30', '02:30', '03:30', '04:30'] }, d)
      ok(two.every((o, i) => i === 0 || o.at >= two[i - 1].at), `${tz} ${d}: timed slots stay in time order through the change`)
      const draws = occurrencesFor({ id: `r-${tz.toLowerCase().replace(/[^a-z]/g, '')}`, schedule: { kind: 'random', count: 4 } }, { window: { start: '00:00', end: '06:00' } }, d)
      ok(draws.length === 4 && draws.every((o, i) => dayKey(o.at) === d && (i === 0 || o.at >= draws[i - 1].at)), `${tz} ${d}: random moments across the change stay on the day, in order`)
      const [ev] = occurrenceStates({ id: 'ev', schedule: { kind: 'times' } }, { times: ['20:30'] }, [], d, atClock(addDays(d, 1), '11:59'))
      ok(ev.state === 'due' && ev.catchUp && hhmm(ev.closesAt) === '12:00' && dayKey(ev.closesAt) === addDays(d, 1), `${tz} ${d}: the catch-up closes at noon wall time the next day`)
      const recs = Array.from({ length: 21 }, (_, i) => occ('ev', addDays(d, i - 10), 1))
      ok(streak({ id: 'ev', schedule: { kind: 'times' } }, recs, addDays(d, 10)).length === 21, `${tz} ${d}: a streak runs straight through the change`)
      const wk = recs.filter((r) => weekStart(r.value.date) === weekStart(d)).length
      ok(slotProgress({ id: 'ev', schedule: { kind: 'count', count: 7, period: 'week' } }, null, recs, d, atClock(d, '12:00')).done === wk, `${tz} ${d}: the week holds its own days`)
    }
  }
  process.env.TZ = 'Europe/London'
  ok(dayKey(new Date(2026, 9, 18, 0, 30)) === TODAY, 'back in the pinned zone')
})

group('schedules', () => {
  ok(same(normalizeSchedule(null), { kind: 'anytime', count: 1, period: 'day', days: [] }), 'no schedule reads as anytime')
  ok(normalizeSchedule({ kind: 'hourly' }).kind === 'anytime', 'an unknown kind reads as anytime')
  ok(normalizeSchedule({ kind: 'count', count: 0 }).count === 1 && normalizeSchedule({ kind: 'count', count: 30 }).count === 24 && normalizeSchedule({ kind: 'count', count: 2.5 }).count === 1 && normalizeSchedule({ kind: 'count', count: '3' }).count === 1, 'count is an integer 1..24')
  ok(normalizeSchedule({ kind: 'count', period: 'month' }).period === 'day' && normalizeSchedule({ kind: 'count', period: 'week' }).period === 'week', 'an unknown period reads as day')
  ok(same(normalizeSchedule({ kind: 'times', days: [7, 1, 1, 9, 0, 'x', 3.5] }).days, [1, 7]), 'days keeps valid ISO weekdays, sorted')
  const weekdays = { id: 'w', schedule: { kind: 'times', days: [1, 2, 3, 4, 5] } }
  ok(runsOn(weekdays, '2026-10-16') && !runsOn(weekdays, '2026-10-17') && !runsOn(weekdays, TODAY) && runsOn(weekdays, MONDAY), 'times runs on its weekdays')
  ok(runsOn({ schedule: { kind: 'times', days: [9] } }, '2026-10-17'), 'no valid weekday means every day')
  ok(runsOn({ schedule: { kind: 'count', days: [1] } }, TODAY) && runsOn({ schedule: { kind: 'anytime', days: [1] } }, TODAY), 'count and anytime ignore days')
  ok(!runsOn(evening, 'x'), 'not a day, not run')
  ok(isPaused(moodSample, NOW) && !isPaused(evening, NOW), 'a check-in paused on its own')
  ok(isPaused(evening, NOW, '2026-10-25T00:00:00.000Z') && isPaused(evening, NOW, new Date(2026, 9, 25)), 'the account paused until next week (string or Date)')
  ok(!isPaused(evening, NOW, '2026-10-01T00:00:00.000Z') && !isPaused(evening, NOW, 'garbage') && !isPaused(evening, null, '2026-10-25T00:00:00.000Z'), 'a pause in the past, malformed, or no clock')
})

group('random moments', () => {
  ok(seedFor('mood-sample', TODAY) === seedFor('mood-sample', TODAY) && seedFor('mood-sample', TODAY) !== seedFor('mood-sample', MONDAY), 'the seed is id + date')
  ok(Number.isInteger(seedFor('a', TODAY)) && seedFor('a', TODAY) >= 0 && seedFor('a', TODAY) < 2 ** 32, 'the seed is a 32-bit unsigned integer')
  const r1 = lcg(12345)
  const r2 = lcg(12345)
  const seq = Array.from({ length: 50 }, () => r1())
  ok(same(seq, Array.from({ length: 50 }, () => r2())), 'the LCG repeats for a seed')
  ok(seq.every((x) => x >= 0 && x < 1) && new Set(seq).size === 50, 'the LCG yields distinct numbers in [0, 1)')
  // The same LCG as the preview fixture's rng (scripts/preview/fixture.mjs).
  let s = 7
  const fixtureNext = () => ((s = (s * 1664525 + 1013904223) >>> 0), s / 0x100000000)
  const mine = lcg(7)
  ok(Array.from({ length: 20 }, () => mine() === fixtureNext()).every(Boolean), 'the same sequence as the fixture’s LCG')

  const day = occurrencesFor(moodLive, devR, TODAY)
  ok(day.length === 3 && day.every((o, i) => o.slot === i + 1 && o.n === i + 1 && o.rkey === `mood-sample-${TODAY}-${i + 1}` && o.kind === 'random'), 'three draws, numbered 1 to 3')
  const mins = day.map((o) => o.at.getHours() * 60 + o.at.getMinutes())
  ok(mins.every((m) => m >= 600 && m < 1200), 'every moment inside 10:00 to 20:00')
  ok(mins.every((m, i) => m >= 600 + 200 * i + 20 && m < 600 + 200 * i + 180), 'one moment in the middle of each third of the window')
  ok(mins[1] - mins[0] >= 40 && mins[2] - mins[1] >= 40, 'moments never bunch up')
  ok(same(occurrencesFor(moodLive, devR, TODAY), day), 'a reload draws the same moments')
  ok(same(occurrencesFor(moodLive, { window: { start: '10:00', end: '20:00' } }, TODAY), day), '{ start, end } and { from, to } draw alike')
  ok(same(occurrencesFor(moodLive, { window: { from: '10:00', to: '20:00', start: '01:00', end: '02:00' } }, TODAY), day), 'one holding both is read as the setup and the device read it: from and to')
  ok(same(occurrencesFor(moodLive, null, TODAY), day), 'no window falls back to the default (here the same)')
  ok(same(occurrencesFor(moodLive, { window: { start: 'nope' } }, TODAY), day) && same(occurrencesFor(moodLive, { window: { from: '09:00', to: '09:00' } }, TODAY), day), 'a malformed or empty window falls back')
  ok(same(randomMinutes('mood-sample', TODAY, 3, devR.window), mins), 'randomMinutes is the same draw')
  const month = Array.from({ length: 30 }, (_, i) => JSON.stringify(randomMinutes('mood-sample', addDays('2026-10-01', i), 3, devR.window)))
  ok(new Set(month).size === 30, 'thirty days, thirty different draws')
  ok(!same(randomMinutes('mood-sample', TODAY, 3, devR.window), randomMinutes('energy', TODAY, 3, devR.window)), 'different check-ins draw differently on one day')
  const night = occurrencesFor(moodLive, { window: { start: '22:00', end: '02:00' } }, TODAY)
  ok(night.every((o) => o.at >= at(TODAY, '22:00') && o.at < at(MONDAY, '02:00') && o.date === TODAY), 'a window past midnight keeps its moments on the evening’s occurrence')
  const tight = occurrencesFor({ id: 'tight', schedule: { kind: 'random', count: 24 } }, { window: { start: '10:00', end: '10:10' } }, TODAY)
  ok(tight.length === 24 && tight.every((o) => o.at >= at(TODAY, '10:00') && o.at < at(TODAY, '10:10')), 'twenty-four moments in ten minutes stay inside')
  ok(randomMinutes('x', TODAY, 0, null).length === 1 && randomMinutes('x', TODAY, 'two', null).length === 1 && randomMinutes('x', TODAY, 99, null).length === 24, 'count is clamped')
  ok(occurrencesFor({ ...moodLive, schedule: { kind: 'random', count: 3, days: [1] } }, devR, TODAY).length === 0, 'no draws on a day off')
})

group('occurrences · times, count, anytime', () => {
  const [m] = occurrencesFor(morning, devM, TODAY)
  ok(m && m.at.getTime() === at(TODAY, '07:00').getTime() && m.n === 1 && m.slot === 1 && m.rkey === 'morning-2026-10-18-1', 'morning: one slot at 07:00')
  ok(m.date === TODAY && m.period === 'day' && m.periodStart === TODAY && m.kind === 'times' && m.checkin === 'morning', 'slot fields')
  ok(same(occurrencesFor(morning, devM, NOW), occurrencesFor(morning, devM, TODAY)), 'a Date is read as its local day')
  const two = occurrencesFor({ id: 'two', schedule: { kind: 'times', count: 2 } }, { times: ['20:30', '07:00', '07:00'] }, TODAY)
  ok(two.length === 2 && hhmm(two[0].at) === '07:00' && hhmm(two[1].at) === '20:30', 'times are sorted and de-duplicated')
  ok(occurrencesFor(morning, { times: ['07:00', '20:30'] }, TODAY).length === 1, 'the record’s count wins over extra device times')
  const short = occurrencesFor({ id: 'three', schedule: { kind: 'times', count: 3 } }, { times: ['07:00'] }, TODAY)
  ok(short.length === 3 && short[0].at && short[1].at === null && short[2].at === null, 'slots this device has no time for have no clock')
  ok(occurrencesFor(evening, null, TODAY)[0].at === null && occurrencesFor(evening, {}, TODAY)[0].at === null, 'a second device with no times')
  ok(occurrencesFor(evening, { times: ['7:5', '25:00', 'abc', null, 730, '24:00'] }, TODAY)[0].at === null, 'malformed times are dropped')
  ok(hhmm(occurrencesFor(evening, { times: ['7:05'] }, TODAY)[0].at) === '07:05', 'an unpadded hour is fine')
  const weekdays = { id: 'work', schedule: { kind: 'times', days: [1, 2, 3, 4, 5] } }
  ok(occurrencesFor(weekdays, devE, '2026-10-17').length === 0 && occurrencesFor(weekdays, devE, MONDAY).length === 1, 'times only on its weekdays')

  const wk = occurrencesFor(weighIn, null, TODAY)
  ok(wk.length === 2 && wk.every((o) => o.date === null && o.n === null && o.rkey === null && o.at === null), 'weekly count: two undated slots')
  ok(wk.every((o) => o.period === 'week' && o.periodStart === '2026-10-12'), 'Sunday belongs to the week of Monday 12')
  ok(occurrencesFor(weighIn, null, '2026-10-12')[0].periodStart === '2026-10-12' && occurrencesFor(weighIn, null, MONDAY)[0].periodStart === MONDAY, 'Monday starts a week')
  const daily = occurrencesFor({ id: 'water-check', schedule: { kind: 'count', count: 3 } }, null, TODAY)
  ok(daily.length === 3 && daily.every((o, i) => o.date === TODAY && o.n === i + 1 && o.at === null && o.period === 'day'), 'daily count: three open slots')
  ok(occurrencesFor({ id: 'c', schedule: { kind: 'count', count: 1, days: [1] } }, null, TODAY).length === 1, 'count ignores weekdays')
  ok(occurrencesFor(review, null, TODAY).length === 0, 'anytime plans nothing')
  ok(occurrencesFor({ id: 'x', schedule: { kind: 'later-kind', count: 4 } }, devE, TODAY).length === 0, 'an unknown kind plans nothing')
  for (const bad of [null, undefined, {}, { id: 'Bad Id', schedule: { kind: 'times' } }, { id: 7 }]) {
    ok(occurrencesFor(bad, devE, TODAY).length === 0, `occurrencesFor refuses ${JSON.stringify(bad)}`)
  }
  ok(occurrencesFor(evening, devE, 'not a day').length === 0 && occurrencesFor(evening, devE, null).length === 0, 'no day, no slots')
})

group('state · times and the catch-up (D1b)', () => {
  const st = (c, dev, recs, day, when, opts) => occurrenceStates(c, dev, recs, day, when, opts)
  const [mDone] = st(morning, devM, RECORDS, TODAY, NOW)
  ok(mDone.state === 'done' && mDone.record && mDone.occurrence.finishedAt === iso(TODAY, '07:12'), 'morning: done at 07:12')
  const [ev] = st(evening, devE, RECORDS, TODAY, NOW)
  ok(ev.state === 'upcoming' && hhmm(ev.opensAt) === '20:30' && ev.record === null, 'evening at 20:20: upcoming, asks at 20:30')
  ok(ev.closesAt.getTime() === at(MONDAY, '12:00').getTime() && !ev.catchUp, 'it stays open until noon tomorrow')
  ok(st(evening, devE, RECORDS, TODAY, at(TODAY, '20:30'))[0].state === 'due', 'due at 20:30')
  ok(st(evening, devE, RECORDS, TODAY, at(TODAY, '23:59'))[0].state === 'due', 'still due at 23:59')
  const late = st(evening, devE, RECORDS, TODAY, MON_AM)[0]
  ok(late.state === 'due' && late.catchUp && late.date === TODAY, 'Monday 07:30: last night’s is still due, dated Sunday')
  ok(st(evening, devE, RECORDS, TODAY, at(MONDAY, '11:59'))[0].state === 'due', 'due at 11:59')
  ok(st(evening, devE, RECORDS, TODAY, at(MONDAY, '12:00'))[0].state === 'missed', 'missed at noon')
  ok(st(evening, devE, RECORDS, TODAY, at('2026-10-17', '10:00'))[0].state === 'upcoming', 'a later day is upcoming')

  const started = [...RECORDS, occ('evening', TODAY, 1, { start: '20:31', finish: null, answered: u(water, stretch) })]
  ok(st(evening, devE, started, TODAY, at(TODAY, '21:00'))[0].state === 'in-progress', 'started at 20:31: in progress')
  const resumed = st(evening, devE, started, TODAY, MON_AM)[0]
  ok(resumed.state === 'in-progress' && resumed.catchUp, 'in progress through the catch-up')
  ok(st(evening, devE, started, TODAY, at(MONDAY, '12:00'))[0].state === 'missed', 'unfinished at noon: missed')
  const early = [...RECORDS, occ('evening', TODAY, 1, { start: '20:20', finish: null })]
  ok(st(evening, devE, early, TODAY, NOW)[0].state === 'in-progress', 'started before its time ("or start now")')
  const finished = [...RECORDS, occ('evening', TODAY, 1, { start: '20:31', finish: '21:14' })]
  ok(st(evening, devE, finished, TODAY, at('2026-10-21', '09:00'))[0].state === 'done', 'done stays done')

  // A 07:00 check-in's catch-up ends when the next morning's opens.
  const noToday = RECORDS.filter((r) => !(r.value.checkin === 'morning' && r.value.date === TODAY))
  const mLate = st(morning, devM, noToday, TODAY, at(MONDAY, '06:59'))[0]
  ok(mLate.state === 'due' && mLate.catchUp && mLate.closesAt.getTime() === at(MONDAY, '07:00').getTime(), 'morning: open until Monday’s 07:00, not noon')
  ok(st(morning, devM, noToday, TODAY, at(MONDAY, '07:00'))[0].state === 'missed', 'missed once the next one opens')
  ok(st(morning, devM, RECORDS, MONDAY, at(MONDAY, '06:00'))[0].state === 'upcoming' && st(morning, devM, RECORDS, MONDAY, MON_AM)[0].state === 'due', 'Monday’s morning: upcoming at 06:00, due at 07:30')
  const weekdays = { id: 'work', schedule: { kind: 'times', days: [1, 2, 3, 4, 5] } }
  ok(st(weekdays, { times: ['07:00'] }, [], '2026-10-16', at('2026-10-17', '11:59'))[0].catchUp, 'Friday’s catch-up runs to noon Saturday (no slot on Saturday)')

  // Two times a day: the first closes when the second opens.
  const lunch = { id: 'lunch', schedule: { kind: 'times', count: 2 } }
  const devL = { times: ['12:00', '18:00'] }
  const s13 = st(lunch, devL, [], TODAY, at(TODAY, '13:00'))
  ok(s13[0].state === 'due' && s13[1].state === 'upcoming', '13:00: the first due, the second upcoming')
  const s1830 = st(lunch, devL, [], TODAY, at(TODAY, '18:30'))
  ok(s1830[0].state === 'missed' && s1830[1].state === 'due' && s1830[0].closesAt.getTime() === at(TODAY, '18:00').getTime(), '18:30: the first missed, the second due')
  const s1830b = st(lunch, devL, [occ('lunch', TODAY, 1, { start: '17:55', finish: null })], TODAY, at(TODAY, '18:30'))
  ok(s1830b[0].state === 'in-progress' && s1830b[1].state === 'due', 'a started first slot stays in progress past the second’s time')
  ok(s1830b[0].closesAt.getTime() === at(TODAY, '18:55').getTime(), 'for an hour after it was started')
  // Started at 07:05 and left: by 21:00 the evening slot is the one due.
  const twice = { id: 'twice-daily', schedule: { kind: 'times', count: 2 } }
  const devT = { times: ['07:00', '20:30'] }
  const leftAm = [occ('twice-daily', TODAY, 1, { start: '07:05', finish: null })]
  const s21 = st(twice, devT, leftAm, TODAY, at(TODAY, '21:00'))
  ok(s21[0].state === 'missed' && s21[0].closesAt.getTime() === at(TODAY, '20:30').getTime() && s21[1].state === 'due', 'an abandoned morning closes when the evening opens')
  ok(st(twice, devT, leftAm, TODAY, at(TODAY, '12:00'))[0].state === 'in-progress', 'and is still in progress until then')
  ok(nextOccurrence(twice, devT, leftAm, at(TODAY, '21:00'))?.n === 2 && startTarget(twice, devT, leftAm, at(TODAY, '21:00'))?.n === 2, 'the hero and Start move on to the evening')
  const leftPm = [occ('twice-daily', TODAY, 2, { start: '20:35', finish: null })]
  const sixThirty = at(MONDAY, '06:30')
  ok(st(twice, devT, leftPm, TODAY, sixThirty)[1].state === 'in-progress' && st(twice, devT, leftPm, TODAY, sixThirty)[1].catchUp, 'the last slot keeps its catch-up (to Monday’s 07:00)')
  const noClock = st(lunch, { times: ['12:00'] }, [], TODAY, at(TODAY, '09:00'))
  ok(noClock[0].state === 'upcoming' && noClock[1].state === 'open', 'a slot with no time on this device is open')
  const off = st(lunch, devL, [occ('lunch', TODAY, 3)], TODAY, at(TODAY, '19:00'))
  ok(off.length === 3 && off[2].extra && off[2].state === 'done' && !off[0].extra, 'a record beyond the plan comes last as an extra')
  ok(st(weekdays, { times: ['07:00'] }, [occ('work', TODAY, 1, { finish: null })], TODAY, NOW)[0].extra, 'a record on a day off is an extra')

  // Pausing.
  ok(st(evening, devE, RECORDS, TODAY, at(TODAY, '20:31'), { pausedUntil: '2026-10-25T00:00:00.000Z' })[0].state === 'paused', 'paused for the account: never due')
  ok(st(evening, devE, RECORDS, TODAY, at(TODAY, '20:31'), { pausedUntil: '2026-10-01T00:00:00.000Z' })[0].state === 'due', 'a pause that ended')
  ok(st({ ...evening, paused: true }, devE, finished, TODAY, NOW)[0].state === 'done', 'pausing keeps what was done')
  const pausedLate = st({ ...evening, paused: true }, devE, RECORDS, TODAY, MON_AM)[0]
  ok(pausedLate.state === 'paused' && !pausedLate.catchUp, 'no catch-up while paused')

  // Malformed.
  ok(st(evening, devE, RECORDS, TODAY, null).length === 0 && st(evening, devE, RECORDS, TODAY, new Date('x')).length === 0, 'no clock, no states')
  ok(st(evening, devE, [null, 42, {}, { value: { checkin: 'evening' } }], TODAY, NOW)[0].state === 'upcoming', 'junk records are ignored')
  ok(st(evening, devE, 'junk', TODAY, NOW)[0].state === 'upcoming', 'records that are not an array')
  ok(st(null, devE, RECORDS, TODAY, NOW).length === 0, 'no check-in, no states')
})

group('state · random, count, anytime', () => {
  const st = (c, dev, recs, day, when) => occurrenceStates(c, dev, recs, day, when)
  const [d1, d2, d3] = occurrencesFor(moodLive, devR, TODAY).map((o) => o.at)
  const plus = (d, m) => new Date(d.getTime() + m * 60000)
  ok(st(moodLive, devR, [], TODAY, plus(d1, -1)).every((o) => o.state === 'upcoming'), 'before the first moment: all upcoming')
  const a = st(moodLive, devR, [], TODAY, plus(d1, 1))
  ok(a[0].state === 'waiting' && a[1].state === 'upcoming' && a[2].state === 'upcoming', 'a moment passed: one is waiting')
  const b = st(moodLive, devR, [], TODAY, plus(d2, 1))
  ok(b[0].state === 'missed' && b[1].state === 'waiting', 'the next moment replaces it')
  ok(st(moodLive, devR, [], TODAY, at(TODAY, '23:59'))[2].state === 'waiting', 'the last one waits until the end of the day')
  const c = st(moodLive, devR, [], TODAY, at(MONDAY, '00:00'))
  ok(c[2].state === 'missed' && c.every((o) => !o.catchUp), 'no catch-up for random moments')
  const d = st(moodLive, devR, [occ('mood-sample', TODAY, 1, { start: hhmm(plus(d1, 2)), finish: hhmm(plus(d1, 3)) })], TODAY, plus(d2, 1))
  ok(d[0].state === 'done' && d[1].state === 'waiting', 'the first answered, the second waiting')
  ok(st(moodLive, devR, [occ('mood-sample', TODAY, 2, { start: hhmm(plus(d2, 2)), finish: null })], TODAY, plus(d3, 5))[1].state === 'in-progress', 'a started moment stays in progress past the next')
  ok(st(moodSample, devR, [], TODAY, plus(d2, 1)).every((o) => o.state === 'paused'), 'paused (as in the fixture): never waiting')

  const wedDone = [occ('weigh-in', '2026-10-14', 1, { start: '07:20', finish: '07:21' })]
  const w = st(weighIn, null, wedDone, TODAY, NOW)
  ok(w[0].state === 'done' && w[0].date === '2026-10-14' && w[0].rkey === 'weigh-in-2026-10-14-1', 'weekly: Wednesday’s fills the first slot')
  ok(w[1].state === 'open' && w[1].date === null && w[1].closesAt.getTime() === new Date(2026, 9, 19).getTime(), 'the second is open until Monday')
  ok(st(weighIn, null, wedDone, TODAY, at(MONDAY, '00:00'))[1].state === 'missed', 'missed when the week ends')
  ok(st(weighIn, null, wedDone, MONDAY, MON_AM).every((o) => o.state === 'open'), 'a new week opens both again')
  ok(st(weighIn, null, wedDone, '2026-10-26', NOW).every((o) => o.state === 'upcoming'), 'a later week is upcoming')
  ok(st(weighIn, null, [occ('weigh-in', '2026-10-15', 1, { finish: null })], TODAY, NOW)[0].state === 'in-progress', 'a started one is in progress until the week ends')
  const three = st(weighIn, null, [occ('weigh-in', '2026-10-12', 1), occ('weigh-in', '2026-10-14', 1), occ('weigh-in', '2026-10-16', 1)], TODAY, NOW)
  ok(three.length === 3 && three[2].extra && three[2].date === '2026-10-16' && three.every((o) => o.state === 'done'), 'a third in a week of two is an extra')
  ok(st(weighIn, null, [occ('weigh-in', '2026-10-11', 1)], TODAY, NOW).every((o) => o.state === 'open'), 'last Sunday belongs to last week')

  const waterCheck = { id: 'water-check', schedule: { kind: 'count', count: 3 } }
  const gaps = st(waterCheck, null, [occ('water-check', TODAY, 1), occ('water-check', TODAY, 3, { finish: null })], TODAY, at(TODAY, '15:00'))
  ok(gaps[0].state === 'done' && gaps[1].state === 'in-progress' && gaps[1].n === 3, 'daily count: records fill slots in order')
  ok(gaps[2].state === 'open' && gaps[2].n === 4 && gaps[2].rkey === 'water-check-2026-10-18-4', 'an open slot gets the next free n, never a taken one')

  ok(st(review, null, [], TODAY, NOW).length === 0, 'anytime: nothing planned')
  const rv = st(review, null, [occ('weekend-review', TODAY, 1), occ('weekend-review', TODAY, 2, { finish: null }), occ('weekend-review', back(1), 1)], TODAY, NOW)
  ok(rv.length === 2 && rv.every((o) => o.extra) && rv[0].state === 'done' && rv[1].state === 'in-progress', 'anytime: today’s records, done and in progress')
  ok(st(review, null, [occ('weekend-review', TODAY, 2, { finish: null })], TODAY, MON_AM)[0].state === 'missed', 'an unfinished anytime one closes with its day')
})

group('catch-up · last night (D1b)', () => {
  const none = catchUpFor(evening, devE, RECORDS, MON_AM)
  ok(none?.reason === 'unfinished' && none.date === TODAY && none.until.getTime() === at(MONDAY, '12:00').getTime(), 'not done last night: open until noon, dated Sunday')
  ok(none.occurrence.rkey === 'evening-2026-10-18-1' && none.occurrence.state === 'due', 'it is last night’s occurrence')
  ok(catchUpFor(evening, devE, RECORDS, at(MONDAY, '12:00')) === null, 'gone at noon')
  ok(catchUpFor(evening, devE, RECORDS, NOW) === null, 'nothing to catch up on Sunday night')
  const started = [...RECORDS, occ('evening', TODAY, 1, { finish: null, answered: u(water) })]
  ok(catchUpFor(evening, devE, started, MON_AM)?.occurrence.state === 'in-progress', 'a started one resumes')

  // D3 → D1b: finished at 21:14 with Garden log put off.
  const done = [...RECORDS, occ('evening', TODAY, 1, { start: '20:31', finish: '21:14', answered: u(water, stretch, mood, run, strength) })]
  ok(catchUpFor(evening, devE, done, MON_AM) === null, 'finished with nothing put off: no catch-up')
  const left = catchUpFor(evening, devE, done, MON_AM, { later: [garden.uri] })
  ok(left?.reason === 'later' && same(left.later, [garden.uri]) && left.date === TODAY && left.occurrence.state === 'done', 'finished with Garden log put off: one left from last night')
  ok(left.until.getTime() === at(MONDAY, '12:00').getTime(), '"open until noon"')
  const q = queueFor(evening, left.occurrence.record, TRACKERS, ENTRIES, left.later, MON_AM)
  ok(q.length === 1 && q[0].uri === garden.uri && q[0].later, 'its queue is Garden log, and it will be dated Sunday')
  ok(catchUpFor(evening, devE, done, at(MONDAY, '12:00'), { later: [garden.uri] }) === null, 'let go at noon')
  ok(catchUpFor(evening, devE, done, MON_AM, { later: new Set([garden.uri]) })?.reason === 'later', 'Later as a Set')
  ok(catchUpFor(moodLive, devR, [], MON_AM) === null && catchUpFor(weighIn, null, [], MON_AM) === null && catchUpFor(review, null, [], MON_AM) === null, 'only times check-ins catch up')
  ok(catchUpFor({ ...evening, paused: true }, devE, RECORDS, MON_AM) === null, 'not while paused')
  ok(catchUpFor(evening, devE, RECORDS, null) === null && catchUpFor(null, devE, RECORDS, MON_AM) === null, 'malformed input')
})

group('next and soonest (the hero)', () => {
  const ev = nextOccurrence(evening, devE, RECORDS, NOW)
  ok(ev.state === 'upcoming' && hhmm(ev.at) === '20:30' && ev.date === TODAY && ev.rank === 4, '"It asks at 20:30"')
  const mo = nextOccurrence(morning, devM, RECORDS, NOW)
  ok(mo.state === 'upcoming' && mo.date === MONDAY && hhmm(mo.at) === '07:00', 'morning done: tomorrow at 07:00')
  ok(nextOccurrence(evening, devE, RECORDS, at(TODAY, '20:31')).state === 'due', 'due at 20:31')
  ok(nextOccurrence(review, null, [], NOW) === null, 'anytime: nothing to show')
  ok(nextOccurrence(moodSample, devR, [], NOW) === null, 'paused: nothing to show')
  ok(nextOccurrence(moodSample, devR, [occ('mood-sample', TODAY, 1, { finish: null })], NOW)?.state === 'in-progress', 'paused, but one in progress still shows')
  const wk = nextOccurrence(weighIn, null, [], NOW)
  ok(wk.state === 'open' && wk.rank === 5, 'weekly count: an open slot')
  const met = nextOccurrence(weighIn, null, [occ('weigh-in', '2026-10-13', 1), occ('weigh-in', '2026-10-15', 1)], NOW)
  ok(met.state === 'upcoming' && met.periodStart === MONDAY && met.opensAt.getTime() === new Date(2026, 9, 19).getTime(), 'met this week: next week')
  const weekdays = { id: 'work', schedule: { kind: 'times', days: [1, 2, 3, 4, 5] } }
  ok(nextOccurrence(weekdays, { times: ['09:00'] }, [], at('2026-10-16', '10:00'))?.date === '2026-10-16', 'Friday 10:00: today’s is due')
  ok(nextOccurrence(weekdays, { times: ['09:00'] }, [occ('work', '2026-10-16', 1)], at('2026-10-16', '10:00'))?.date === MONDAY, 'done on Friday: next Monday')
  ok(nextOccurrence({ id: 'z', schedule: { kind: 'times', days: [3] } }, { times: ['09:00'] }, [], NOW)?.date === '2026-10-21', 'a weekly times day, found ahead')

  const order = (when, recs = RECORDS, list = CHECKINS) => rankCheckins(list, DEVICES, recs, when).map((r) => r.checkin.id)
  ok(same(order(NOW), ['evening', 'morning', 'weigh-in', 'mood-sample', 'weekend-review']), 'Sunday 20:20: evening, then tomorrow’s morning, then the open count')
  ok(soonestCheckin(CHECKINS, DEVICES, RECORDS, NOW).checkin.id === 'evening', 'the hero is the evening check-in (D1)')
  ok(soonestCheckin(CHECKINS, DEVICES, RECORDS, at(TODAY, '20:31')).next.state === 'due', 'due at 20:31')
  ok(order(MON_AM)[0] === 'morning' && order(MON_AM)[1] === 'evening', 'Monday 07:30: the morning check-in leads, last night’s next')
  ok(rankCheckins(CHECKINS, DEVICES, RECORDS, MON_AM)[1].next.catchUp, 'last night’s is the catch-up')
  ok(order(at(MONDAY, '06:00'))[0] === 'evening', 'Monday 06:00: last night’s catch-up beats a morning not open yet')
  const both = [...RECORDS, occ('morning', MONDAY, 1, { start: '07:05', finish: null })]
  ok(order(at(MONDAY, '20:31'), both)[0] === 'morning', 'one in progress beats one due')
  ok(order(NOW, RECORDS, [weighIn, evening])[0] === 'evening', 'something with a time beats an open count')
  ok(rankCheckins({ value: { checkins: CHECKINS, pausedUntil: '2026-10-25T00:00:00.000Z' } }, DEVICES, RECORDS, NOW).every((r) => r.next === null && r.rank === 6), 'the singleton’s pausedUntil pauses them all')
  ok(soonestCheckin({ value: { checkins: CHECKINS, pausedUntil: '2026-10-25T00:00:00.000Z' } }, DEVICES, RECORDS, NOW) === null, 'nothing for the hero while paused')
  ok(rankCheckins({ checkins: CHECKINS }, DEVICES, RECORDS, NOW)[0].checkin.id === 'evening', 'the singleton’s value')
  ok(rankCheckins(CHECKINS, (id) => DEVICES[id], RECORDS, NOW)[0].checkin.id === 'evening', 'devices as a function')
  ok(rankCheckins([null, { id: 'Bad Id' }, 7, evening], DEVICES, RECORDS, NOW).length === 1, 'junk check-ins are dropped')
  ok(rankCheckins([], DEVICES, RECORDS, NOW).length === 0 && soonestCheckin(null, DEVICES, RECORDS, NOW) === null, 'no check-ins: no hero (D-15)')
  ok(rankCheckins(CHECKINS, null, RECORDS, NOW).length === 5, 'no device settings at all still ranks')
})

group('start', () => {
  ok(same(startTarget(evening, devE, RECORDS, NOW), { date: TODAY, n: 1, rkey: 'evening-2026-10-18-1', record: null, resume: false }), '"or start now": tonight’s, early')
  const started = [...RECORDS, occ('evening', TODAY, 1, { finish: null })]
  ok(startTarget(evening, devE, started, at(TODAY, '21:00'))?.resume === true, 'resume the one in progress')
  ok(startTarget(morning, devM, RECORDS, NOW) === null, 'morning done today: nothing to start')
  ok(startTarget(evening, devE, RECORDS, MON_AM)?.date === TODAY, 'Monday morning: last night’s, dated Sunday')
  ok(same(startTarget(review, null, [], NOW), { date: TODAY, n: 1, rkey: 'weekend-review-2026-10-18-1', record: null, resume: false }), 'anytime: a new one')
  ok(startTarget(review, null, [occ('weekend-review', TODAY, 1), occ('weekend-review', TODAY, 2)], NOW)?.n === 3, 'anytime: the next n today')
  ok(startTarget(weighIn, null, [occ('weigh-in', '2026-10-14', 1)], NOW)?.rkey === 'weigh-in-2026-10-18-1', 'weekly count: keyed by the day it happens')
  ok(startTarget(weighIn, null, [occ('weigh-in', TODAY, 1)], NOW)?.n === 2, 'weekly count: a second today')
  ok(startTarget(moodSample, devR, [], NOW) === null, 'paused: nothing to start')
  ok(startTarget(moodLive, devR, [], at(TODAY, '09:00'))?.n === 1, 'random: the first moment, early')
  ok(startTarget(null, devE, RECORDS, NOW) === null && startTarget(evening, devE, RECORDS, null) === null, 'malformed input')
})

group('slot progress ("2 of 3 today")', () => {
  const [d1, d2] = occurrencesFor(moodLive, devR, TODAY).map((o) => o.at)
  const p = slotProgress(moodLive, devR, [occ('mood-sample', TODAY, 1, { start: hhmm(d1), finish: hhmm(new Date(d1.getTime() + 60000)) })], TODAY, new Date(d2.getTime() + 60000))
  ok(p.period === 'day' && p.periodStart === TODAY && p.total === 3 && p.done === 1 && p.waiting === 1 && p.upcoming === 1 && !p.met, 'random: 1 of 3, one waiting')
  const w = slotProgress(weighIn, null, [occ('weigh-in', '2026-10-14', 1)], TODAY, NOW)
  ok(w.period === 'week' && w.periodStart === '2026-10-12' && w.total === 2 && w.done === 1 && w.open === 1, 'weekly: 1 of 2 this week')
  ok(slotProgress(weighIn, null, [occ('weigh-in', '2026-10-14', 1), occ('weigh-in', TODAY, 1)], TODAY, NOW).met, 'weekly: met')
  ok(slotProgress(weighIn, null, [occ('weigh-in', '2026-10-14', 1)], MONDAY, MON_AM).done === 0, 'a new week starts at 0')
  const extra = slotProgress(weighIn, null, [occ('weigh-in', '2026-10-12', 1), occ('weigh-in', '2026-10-13', 1), occ('weigh-in', '2026-10-14', 1)], TODAY, NOW)
  ok(extra.total === 2 && extra.done === 3 && extra.met, 'extras count as done')
  const rv = slotProgress(review, null, [occ('weekend-review', TODAY, 1)], TODAY, NOW)
  ok(rv.total === 0 && rv.done === 1 && !rv.met, 'anytime: no slots, one done')
  ok(slotProgress(moodSample, devR, [], TODAY, NOW).paused === 3, 'paused slots are counted as paused')
  ok(slotProgress(evening, devE, RECORDS, TODAY, NOW).upcoming === 1 && slotProgress(evening, devE, RECORDS, TODAY, at(TODAY, '20:31')).due === 1, 'times: upcoming, then due')
  ok(slotProgress(null, devE, RECORDS, TODAY, NOW).total === 0, 'malformed input')
})

group('queue · what is still to ask', () => {
  const uris = (q) => q.map((x) => x.uri)
  const q0 = queueFor(evening, null, TRACKERS, ENTRIES, [], TODAY)
  ok(same(uris(q0), u(water, stretch, mood, run, strength, garden)), 'tonight, in the check-in’s order')
  ok(q0.every((x) => !x.later && x.tracker && x.tracker.uri === x.uri), 'items carry the tracker')
  const p0 = progressFor(evening, null, TRACKERS, ENTRIES, [], TODAY)
  ok(p0.toGo === 6 && p0.done === 0 && p0.total === 6 && p0.position === 1 && p0.seconds === 120, '"6 to go · About 2 minutes" (D1)')
  ok(asksAgainAfterLogging(water) && !asksAgainAfterLogging(stretch) && !asksAgainAfterLogging(mood) && !asksAgainAfterLogging(run) && !asksAgainAfterLogging(garden), 'only a counter is asked again after logging')
  ok(q0[0].uri === water.uri, 'Water’s 5 logged outside the check-in is still asked (a counter: "5 of 8")')

  const two = occ('evening', TODAY, 1, { finish: null, answered: u(water, stretch) })
  const q2 = queueFor(evening, two, TRACKERS, ENTRIES, [], TODAY)
  ok(same(uris(q2), u(mood, run, strength, garden)), 'two answered: four to go, in order')
  const p2 = progressFor(evening, two, TRACKERS, ENTRIES, [], TODAY)
  ok(p2.position === 3 && p2.total === 6 && p2.done === 2 && p2.answered === 2 && p2.toGo === 4, '"Question 3 of 6"')
  const sk = occ('evening', TODAY, 1, { finish: null, answered: u(water, stretch), skipped: u(run) })
  ok(same(uris(queueFor(evening, sk, TRACKERS, ENTRIES, [], TODAY)), u(mood, strength, garden)), 'a real no ("No run today") leaves the queue')
  const psk = progressFor(evening, sk, TRACKERS, ENTRIES, [], TODAY)
  ok(psk.skipped === 1 && psk.done === 3 && psk.total === 6, 'and counts as done, not answered')

  const ql = queueFor(evening, two, TRACKERS, ENTRIES, [mood.uri], TODAY)
  ok(same(uris(ql), u(run, strength, garden, mood)) && ql[3].later && !ql[0].later, 'Later goes to the end')
  ok(progressFor(evening, two, TRACKERS, ENTRIES, [mood.uri], TODAY).later === 1, 'and is still to go')
  ok(same(uris(queueFor(evening, two, TRACKERS, ENTRIES, new Set([garden.uri, mood.uri]), TODAY)), u(run, strength, garden, mood)), 'Later keeps the order things were put off (a Set)')
  ok(same(uris(queueFor(evening, two, TRACKERS, ENTRIES, [water.uri, GONE, null, mood.uri, mood.uri], TODAY)), u(run, strength, garden, mood)), 'Later ignores what is answered, missing or repeated')

  // Logged outside the check-in today: a once-a-day number counts as answered.
  const withStretch = { ...ENTRIES, [stretch.uri]: [...ENTRIES[stretch.uri], entry(stretch, TODAY, 1)] }
  ok(!uris(queueFor(evening, null, TRACKERS, withStretch, [], TODAY)).includes(stretch.uri), 'Stretch done from Trackers today is not asked again')
  const pl = progressFor(evening, null, TRACKERS, withStretch, [], TODAY)
  ok(pl.logged === 1 && pl.done === 1 && pl.total === 6 && pl.toGo === 5, 'it counts as done')
  const missToday = { ...ENTRIES, [stretch.uri]: [...ENTRIES[stretch.uri], entry(stretch, TODAY, 0)] }
  ok(!uris(queueFor(evening, null, TRACKERS, missToday, [], TODAY)).includes(stretch.uri), 'a recorded miss today counts too (D-21)')
  ok(uris(queueFor(evening, null, TRACKERS, ENTRIES, [], TODAY)).includes(stretch.uri), 'logged yesterday only: asked')
  const gardenToday = { ...ENTRIES, [garden.uri]: [...ENTRIES[garden.uri], entry(garden, TODAY, 1)] }
  ok(uris(queueFor(evening, null, TRACKERS, gardenToday, [], TODAY)).includes(garden.uri), 'a list (many a day) is still asked')
  const lastNight = occ('evening', TODAY, 1, { finish: null, answered: u(water) })
  const stretchMonday = { ...ENTRIES, [stretch.uri]: [...ENTRIES[stretch.uri], entry(stretch, MONDAY, 1)] }
  ok(uris(queueFor(evening, lastNight, TRACKERS, stretchMonday, [], MON_AM)).includes(stretch.uri), 'last night’s catch-up is judged on last night, not this morning')
  ok(!uris(queueFor(evening, lastNight, TRACKERS, withStretch, [], MON_AM)).includes(stretch.uri), 'and something logged last night counts')
  ok(!uris(queueFor(evening, null, TRACKERS, new Map(Object.entries(withStretch)), [], TODAY)).includes(stretch.uri), 'entries as a Map')

  // The morning: both answered this morning.
  const mRec = RECORDS.find((r) => r.rkey === 'morning-2026-10-18-1')
  ok(queueFor(morning, mRec, TRACKERS, ENTRIES, [], TODAY).length === 0, 'morning: nothing left')
  const pm = progressFor(morning, mRec, TRACKERS, ENTRIES, [], TODAY)
  ok(pm.toGo === 0 && pm.done === 2 && pm.total === 2 && pm.position === 2 && pm.seconds === 0, 'morning: 2 of 2')
  const pMon = progressFor(morning, null, TRACKERS, ENTRIES, [], MON_AM)
  ok(pMon.toGo === 2 && pMon.seconds === 40, '"2 to go · Under a minute" (D1b)')

  // What a check-in never asks.
  const junk = { id: 'junk', trackers: [water.uri, old.uri, steps.uri, secret.uri, GONE, water.uri, null, 42, mood.uri], schedule: { kind: 'anytime' } }
  ok(same(uris(queueFor(junk, null, TRACKERS, ENTRIES, [], TODAY)), u(water, mood)), 'archived, connected, space, deleted and repeated trackers are dropped')
  ok(progressFor(junk, null, TRACKERS, ENTRIES, [], TODAY).total === 2, 'and are not in the total')
  const byUri = Object.fromEntries(TRACKERS.map((t) => [t.uri, t]))
  ok(same(uris(queueFor(evening, two, byUri, ENTRIES, [], TODAY)), u(mood, run, strength, garden)), 'trackers as an object keyed by URI')
  ok(same(uris(queueFor(evening, two, new Map(Object.entries(byUri)), ENTRIES, [], TODAY)), u(mood, run, strength, garden)), 'trackers as a Map')
  ok(same(uris(queueFor(evening, two.value, TRACKERS, ENTRIES, [], TODAY)), u(mood, run, strength, garden)), 'a bare occurrence value')
  ok(same(uris(queueFor(evening, two, TRACKERS, undefined, undefined, TODAY)), u(mood, run, strength, garden)), 'no entries, no Later')
  ok(same(uris(queueFor(evening, null, TRACKERS, ENTRIES, [], undefined)), u(water, stretch, mood, run, strength, garden)), 'no day: nothing counts as logged')
  ok(queueFor(null, two, TRACKERS, ENTRIES, [], TODAY).length === 0 && queueFor(evening, two, null, ENTRIES, [], TODAY).length === 0, 'no check-in or no trackers: nothing to ask')
  ok(queueFor({ id: 'e', trackers: 'nope' }, null, TRACKERS, ENTRIES, [], TODAY).length === 0, 'trackers that are not a list')
  ok(same(progressFor(null, null, null, null, null, null), { toGo: 0, done: 0, total: 0, answered: 0, skipped: 0, logged: 0, later: 0, position: 0, seconds: 0 }), 'progress of nothing is zeros')
  const removed = occ('evening', TODAY, 1, { finish: null, answered: [...u(water), GONE, meditate.uri] })
  ok(progressFor(evening, removed, TRACKERS, ENTRIES, [], TODAY).answered === 1, 'answers for trackers no longer in it do not count')
})

group('streak · daily, one rest day a week (D3)', () => {
  const s0 = streak(evening, RECORDS, TODAY)
  ok(s0.length === 23 && s0.unit === 'day' && s0.longest === 23 && !s0.thisPeriodMet && s0.rested === 0, '"23-day streak" before tonight (D1)')
  const tonight = [...RECORDS, occ('evening', TODAY, 1, { finish: '21:14' })]
  const s1 = streak(evening, tonight, TODAY)
  ok(s1.length === 24 && s1.thisPeriodMet && s1.longest === 24, '"24 days" after (D3)')
  ok(streak(morning, RECORDS, TODAY).length === 24 && streak(morning, RECORDS, MON_AM).length === 24, 'morning: 24, still 24 on Monday before it’s done (D1b)')
  ok(streak(evening, tonight, MON_AM).length === 24, 'evening on Monday morning: 24')
  ok(streak(evening, RECORDS, NOW).length === 23, 'a Date works as today')

  const without = (...offs) => RECORDS.filter((r) => !(r.value.checkin === 'evening' && offs.map(back).includes(r.value.date)))
  const tue = streak(evening, without(5), TODAY)
  ok(tue.length === 22 && tue.rested === 1, 'one missed day in a week is forgiven (22 kept)')
  ok(streak(evening, without(5, 4), TODAY).length === 3, 'two in the same week break it')
  ok(streak(evening, without(5, 4), TODAY).longest === 18, 'the longest run survives the break')
  const twoWeeks = streak(evening, without(5, 9), TODAY)
  ok(twoWeeks.length === 21 && twoWeeks.rested === 2, 'one a week in two weeks: both forgiven')
  ok(streak(evening, without(6, 7), TODAY).length === 21, 'Sunday and Monday are different weeks')
  const sat = streak(evening, without(1), TODAY)
  ok(sat.length === 22 && sat.rested === 1, 'yesterday missed, tonight to come: still alive')
  ok(streak(evening, without(1, 2), TODAY).length === 0, 'two missed in this week before tonight: gone')

  // The catch-up keeps last night open in the streak too.
  const sunMissing = streak(evening, RECORDS, MON_AM)
  ok(sunMissing.length === 23 && sunMissing.rested === 0, 'Monday 07:30, last night not done yet: not a miss')
  const atNoon = streak(evening, RECORDS, at(MONDAY, '12:30'))
  ok(atNoon.length === 23 && atNoon.rested === 1, 'after noon it is a miss, forgiven as the rest day')
  ok(streak(evening, RECORDS, MONDAY).rested === 1, 'a day key alone has no catch-up')
  ok(streak(evening, RECORDS, MONDAY, { now: MON_AM }).rested === 0, 'opts.now brings it back')
  ok(streak(morning, RECORDS.filter((r) => r.rkey !== 'morning-2026-10-18-1'), at(MONDAY, '07:10'), { device: devM }).rested === 1, 'with the device, a morning catch-up ends at 07:00')
  const lateFinish = [...RECORDS, occ('evening', TODAY, 1, { start: '08:50', finishedAt: iso(MONDAY, '09:00') })]
  ok(streak(evening, lateFinish, at(MONDAY, '10:00')).length === 24, 'finished on Monday morning, counted for Sunday')

  // Weekdays the schedule skips are neutral.
  const work = { id: 'work', schedule: { kind: 'times', days: [1, 2, 3, 4, 5] } }
  const workRecs = []
  for (let i = 0; i < 21; i++) {
    const d = addDays('2026-09-28', i)
    if (isoWeekday(d) <= 5) workRecs.push(occ('work', d, 1))
  }
  ok(streak(work, workRecs, TODAY).length === 15 && streak(work, workRecs, TODAY).rested === 0, 'weekdays only: 15, weekends don’t count against it')
  const everyDay = streak({ ...work, schedule: { kind: 'times' } }, workRecs, TODAY)
  ok(everyDay.length === 5 && everyDay.rested === 1 && everyDay.longest === 5, 'every day: Saturday is the rest day, last weekend breaks it')

  // Three years of weekdays: every weekend ends a run that the next week carries on.
  const years = Array.from({ length: 1095 }, (_, i) => back(1094 - i)).filter((d) => isoWeekday(d) <= 5)
  const yearsOf = years.map((d) => occ('work', d, 1))
  const long = streak(work, yearsOf, TODAY)
  ok(long.length === years.length && long.longest === years.length && long.rested === 0, `three years of weekdays are one run of ${years.length}`)
  // Away from 1 June to 1 September in the second of them, recorded: neutral, and the run goes on.
  const away = [{ start: iso('2025-06-01', '08:00'), end: iso('2025-09-01', '08:00') }]
  const there = yearsOf.filter((r) => r.value.date < '2025-06-02' || r.value.date > '2025-09-01')
  const through = streak({ ...work, pauses: away }, there, TODAY)
  ok(through.length === there.length && through.longest === there.length && through.rested === 0, 'a recorded pause in the middle is neither a break nor a rest day')
  const broken = streak(work, there, TODAY)
  const since = there.filter((r) => r.value.date > '2025-09-01').length
  ok(broken.length === since && broken.longest === there.length - since, 'with no pause recorded the same gap ends the run')

  // How a day is judged.
  const multi = [occ('lunch', TODAY, 1), occ('lunch', TODAY, 2), occ('lunch', back(1), 1)]
  ok(streak({ id: 'lunch', schedule: { kind: 'times', count: 2 } }, multi, TODAY).length === 2, 'times: a day counts once, however many finished')
  ok(streak({ id: 'lunch', schedule: { kind: 'times', count: 2 } }, [occ('lunch', back(1), 2)], TODAY).length === 1, 'times: one finished of two keeps the day')
  const unfinished = RECORDS.map((r) => (r.rkey === `evening-${back(2)}-1` ? { ...r, value: { ...r.value, finishedAt: undefined } } : r))
  ok(streak(evening, unfinished, TODAY).length === 22, 'an unfinished occurrence is not a day kept')
  const twice = { id: 'twice', schedule: { kind: 'count', count: 2 } }
  const tw = [occ('twice', back(1), 1), occ('twice', back(2), 1), occ('twice', back(2), 2), occ('twice', back(3), 1), occ('twice', back(3), 2)]
  const ts = streak(twice, tw, TODAY)
  ok(ts.length === 2 && ts.rested === 1 && ts.unit === 'day', 'count per day: a day needs the count (Saturday’s one is the rest day)')
  const rnd = [occ('mood-sample', back(1), 3), occ('mood-sample', back(2), 1), occ('mood-sample', back(3), 2)]
  ok(streak(moodLive, rnd, TODAY).length === 3, 'random: any finished moment keeps the day')

  // Paused: the streak holds.
  const oldRuns = RECORDS.filter((r) => r.value.checkin === 'evening' && r.value.date <= back(6))
  ok(streak({ ...evening, paused: true }, oldRuns, TODAY).length === 18, 'paused: holds at its last day kept')
  ok(streak(evening, oldRuns, TODAY, { pausedUntil: '2026-10-25T00:00:00.000Z' }).length === 18, 'the account pause holds it too')
  const unpaused = streak(evening, oldRuns, TODAY)
  ok(unpaused.length === 0 && unpaused.longest === 18, 'unpaused, the gap counts')

  // Longest.
  const runs = [...Array.from({ length: 10 }, (_, i) => occ('evening', back(30 + i), 1)), ...Array.from({ length: 4 }, (_, i) => occ('evening', back(1 + i), 1))]
  const lr = streak(evening, runs, TODAY)
  ok(lr.length === 4 && lr.longest === 10, 'a 10-day run then a fresh 4')
  // It is the most the streak ever read, day by day, on any history.
  let seed = 11
  const chance = (p) => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648 < p
  const off = []
  for (const schedule of [{ kind: 'times' }, { kind: 'times', days: [1, 2, 4, 5, 7] }, { kind: 'random', count: 2 }, { kind: 'count', count: 2 }, { kind: 'count', count: 3, period: 'week' }, { kind: 'anytime' }]) {
    for (let run = 0; run < 12; run++) {
      const c = { id: 'any', schedule, ...(run % 3 ? {} : { pauses: [{ start: iso(back(31), '08:00'), end: iso(back(24), '08:00') }] }) }
      const recs = Array.from({ length: 60 }, (_, i) => i).flatMap((i) => [1, 2].filter((n) => chance(n === 1 ? 0.8 : 0.6)).map((n) => occ('any', back(i), n)))
      const most = Math.max(...Array.from({ length: 61 }, (_, i) => streak(c, recs, back(60 - i)).length))
      if (streak(c, recs, TODAY).longest !== most) off.push(`${JSON.stringify(schedule)}: ${streak(c, recs, TODAY).longest}, not ${most}`)
    }
  }
  ok(off.length === 0, `the longest is the most it ever read${off.length ? ` (${off[0]})` : ''}`)

  // Malformed.
  ok(same(streak(evening, [], TODAY), { length: 0, unit: 'day', longest: 0, thisPeriodMet: false, rested: 0 }), 'no records')
  ok(streak(evening, [null, 42, {}, { value: { checkin: 'evening' } }, occ('morning', TODAY, 1), occ('evening', back(1), 1, { finishedAt: 'garbage', finish: null })], TODAY).length === 0, 'junk, other check-ins and bad timestamps are ignored')
  ok(streak(evening, [occ('evening', '2026-10-25', 1), occ('evening', back(1), 1)], TODAY).length === 1, 'future records are ignored')
  ok(streak(null, RECORDS, TODAY).length === 0 && streak(evening, RECORDS, 'x').length === 0 && streak(evening, 'x', TODAY).length === 0, 'malformed input')
})

group('streak · pauses are neutral, during and after', () => {
  // Kept the 20 days to Thursday 8 October, paused Friday 9 to the morning of
  // Sunday 18 (a week's holiday), checked at 09:00 on the Sunday.
  const kept20 = Array.from({ length: 20 }, (_, i) => occ('evening', back(10 + i), 1))
  const sunAm = at(TODAY, '09:00')
  const holiday = { start: iso('2026-10-09', '09:00'), end: iso(TODAY, '08:00') }
  ok(streak({ ...evening, paused: true }, kept20, sunAm).length === 20, 'paused: holds at 20')
  ok(streak({ ...evening, paused: true, pauses: [{ start: holiday.start }] }, kept20, sunAm).length === 20, 'paused with its open stretch recorded: 20')
  ok(streak({ ...evening, pauses: [holiday] }, kept20, sunAm).length === 20, 'resumed: the paused days still don’t count (20, not 0)')
  ok(streak({ ...evening, pauses: [holiday] }, kept20, sunAm).rested === 0, 'and they aren’t rest days either')
  ok(streak(evening, kept20, sunAm, { pausedUntil: holiday.end, pauses: [holiday] }).length === 20, 'the account pause, recorded, after it ran out')
  ok(streak(evening, kept20, sunAm, { pausedUntil: holiday.end }).length === 20, 'a pausedUntil nothing recorded covers the gap before it')
  ok(streak(evening, kept20, sunAm, { pausedUntil: '2026-10-25T00:00:00.000Z', pauses: [{ start: holiday.start, end: '2026-10-25T00:00:00.000Z' }] }).length === 20, 'the account still paused, recorded')
  ok(streak({ ...evening, pauses: [holiday] }, [...kept20, occ('evening', '2026-10-12', 1)], sunAm).length === 21, 'a day kept during the pause still counts')
  ok(streak(evening, kept20, sunAm).length === 0, 'with no pause at all the gap counts')
  ok(streak({ ...evening, pauses: [{ start: 'garbage' }, { start: holiday.end, end: holiday.start }, null] }, kept20, sunAm).length === 0, 'malformed and backwards stretches are ignored')

  // After the pause it's an ordinary streak again.
  ok(streak({ ...evening, pauses: [holiday] }, kept20, at('2026-10-21', '13:00')).length === 0, 'two missed days after resuming break it')
  ok(streak({ ...evening, pauses: [holiday] }, [...kept20, occ('evening', TODAY, 1), occ('evening', MONDAY, 1)], at('2026-10-20', '09:00')).length === 22, 'and days kept after it add on')
  // Misses before the pause began still count, paused or resumed.
  const gapFirst = Array.from({ length: 20 }, (_, i) => occ('evening', back(13 + i), 1)) // kept to Mon 5 Oct
  ok(streak({ ...evening, pauses: [holiday] }, gapFirst, sunAm).length === 0, 'three days missed before the pause: broken after it')
  ok(streak({ ...evening, paused: true, pauses: [{ start: holiday.start }] }, gapFirst, sunAm).length === 0, 'and broken while it runs, the same answer')

  // Weeks: a week the pause touched is neutral.
  const w = (date) => occ('weigh-in', date, 1, { start: '07:20', finish: '07:21' })
  const wk = [w('2026-09-29'), w('2026-10-02'), w('2026-10-06'), w('2026-10-08')]
  const away = { start: iso('2026-10-12', '08:00'), end: iso(TODAY, '20:00') }
  ok(streak({ ...weighIn, pauses: [away] }, wk, '2026-10-21').length === 2, 'weekly: the paused week is skipped, not a break')
  ok(streak(weighIn, wk, '2026-10-21').length === 0, 'weekly, unpaused: the empty week breaks it')

  // The slots themselves: closed in a pause reads paused, not missed.
  const st = (c, day, when, opts) => occurrenceStates(c, devE, [], day, when, opts)[0]?.state
  ok(st({ ...evening, pauses: [holiday] }, '2026-10-12', sunAm) === 'paused', 'a slot inside the pause: paused')
  ok(st(evening, '2026-10-12', sunAm, { pauses: [holiday] }) === 'paused', 'the account’s stretches too')
  ok(st({ ...evening, pauses: [holiday] }, '2026-10-07', sunAm) === 'missed', 'a slot before it: missed')
  ok(st({ ...evening, pauses: [holiday] }, TODAY, at(TODAY, '21:00')) === 'due', 'tonight, after resuming this morning: due')
  ok(slotProgress({ ...evening, pauses: [holiday] }, devE, [], '2026-10-12', sunAm).paused === 1, 'slot progress counts it as paused')
})

group('random · a window past midnight', () => {
  const night = { id: 'night', name: 'Night', trackers: u(mood), schedule: { kind: 'random', count: 3 } }
  const devN = { window: { from: '20:00', to: '02:00' } }
  const late = at(MONDAY, '01:50')
  const sun = occurrenceStates(night, devN, [], TODAY, late)
  ok(sun[2].state === 'waiting' && dayKey(sun[2].at) === MONDAY, 'Sunday’s third moment, after midnight, is waiting at 01:50')
  const next = nextOccurrence(night, devN, [], late)
  ok(next?.state === 'waiting' && next.date === TODAY && next.n === 3, 'the hero shows last night’s waiting moment, not tonight’s first')
  ok(same(startTarget(night, devN, [], late), { date: TODAY, n: 3, rkey: `night-${TODAY}-3`, record: null, resume: false }), 'Start fills last night’s third, dated Sunday')
  const begun = [occ('night', TODAY, 3, { start: '01:20', finish: null })]
  ok(nextOccurrence(night, devN, begun, late)?.state === 'in-progress', 'one started after midnight is still in progress')
  ok(startTarget(night, devN, begun, late)?.resume === true && startTarget(night, devN, begun, late)?.date === TODAY, 'and Start resumes it')
  const after = nextOccurrence(night, devN, [], at(MONDAY, '02:00'))
  ok(after?.state === 'upcoming' && after.date === MONDAY && after.n === 1, 'at 02:00 the window is shut: tonight’s first is next')
  ok(nextOccurrence(moodLive, devR, [], at(MONDAY, '01:50'))?.date === MONDAY, 'a window that ends before midnight leaves nothing over')

  const kept = Array.from({ length: 8 }, (_, i) => occ('night', back(1 + i), 2, { start: '22:30', finish: '22:31' }))
  const open = streak(night, kept, late, { device: devN })
  ok(open.length === 8 && open.rested === 0, 'the streak waits for last night while its window is open')
  ok(streak(night, kept, at(MONDAY, '02:30'), { device: devN }).rested === 1, 'after the window, last night is a miss')
  ok(streak(night, kept, late).rested === 1, 'without the device’s window, the default one has closed')
})

group('streak · weeks and anytime', () => {
  const w = (date, n = 1) => occ('weigh-in', date, n, { start: '07:20', finish: '07:21' })
  const hist = [w('2026-09-29'), w('2026-10-02'), w('2026-10-05'), w('2026-10-09'), w('2026-10-14')]
  const s0 = streak(weighIn, hist, TODAY)
  ok(s0.length === 2 && s0.unit === 'week' && !s0.thisPeriodMet, 'twice a week: two weeks, this one still open')
  const s1 = streak(weighIn, [...hist, w(TODAY)], TODAY)
  ok(s1.length === 3 && s1.thisPeriodMet && s1.longest === 3, 'met this week: three ("3-week streak")')
  ok(streak(weighIn, [...hist, w(TODAY)], MON_AM).length === 3, 'a new week does not break it')
  ok(streak(weighIn, [...hist, w(TODAY)], '2026-10-27').length === 0, 'a whole week missed breaks it')
  ok(streak(weighIn, [w('2026-09-29'), w('2026-10-05'), w('2026-10-09'), w('2026-10-14'), w(TODAY)], TODAY).length === 2, 'a week short of the count breaks it, no rest week')
  ok(streak(weighIn, [w('2026-10-11'), w('2026-10-12')], TODAY).length === 0, 'Sunday 11 and Monday 12 are different weeks')
  ok(streak(weighIn, [w('2026-10-10'), w('2026-10-11'), w('2026-10-12'), w(TODAY)], TODAY).length === 2, 'each week holds its own days')
  ok(streak(weighIn, [w('2026-10-13'), w('2026-10-13', 2)], TODAY).length === 1, 'two on one day count as two')

  const r = (date, n = 1, finish = '18:00') => occ('weekend-review', date, n, { start: '17:00', finish })
  const days = [r(back(9)), r(back(8)), r(back(7)), r(back(6)), r(back(4)), r(back(3)), r(back(1))]
  const a = streak(review, days, TODAY)
  ok(a.length === 1 && a.longest === 4 && a.unit === 'day' && a.rested === 0, 'anytime: no rest day, a gap breaks it')
  ok(streak(review, [...days, r(TODAY)], TODAY).length === 2, 'today extends it')
  ok(streak(review, [r(back(1)), r(back(2)), r(back(2), 2)], TODAY).length === 2, 'anytime: a day counts once')
  ok(streak(review, [r(back(1), 1, null)], TODAY).length === 0, 'anytime: unfinished does not count')
})

group('purity · no clock, no randomness, no mutation', () => {
  const RealDate = Date
  const realRandom = Math.random
  class TrapDate extends RealDate {
    constructor(...args) {
      if (args.length === 0) throw new Error('new Date() read the clock')
      super(...args)
    }
    static now() {
      throw new Error('Date.now() read the clock')
    }
  }
  const deepFreeze = (o) => {
    if (o && typeof o === 'object' && !Object.isFrozen(o)) {
      Object.freeze(o)
      for (const v of Object.values(o)) deepFreeze(v)
    }
    return o
  }
  let threw = null
  let outputs = null
  const runAll = (when, monday) => {
    const recs = [...RECORDS, occ('evening', TODAY, 1, { finish: null, answered: u(water) }), occ('weigh-in', '2026-10-14', 1), occ('weekend-review', TODAY, 1)]
    const frozen = deepFreeze(JSON.parse(JSON.stringify({ recs, CHECKINS, DEVICES, TRACKERS, ENTRIES })))
    const { recs: R, CHECKINS: C, DEVICES: D, TRACKERS: T, ENTRIES: E } = frozen
    const out = []
    for (const c of C) {
      const dev = D[c.id]
      out.push(occurrencesFor(c, dev, TODAY), occurrenceStates(c, dev, R, TODAY, when), occurrenceStates(c, dev, R, TODAY, monday))
      out.push(catchUpFor(c, dev, R, monday, { later: [garden.uri] }), nextOccurrence(c, dev, R, when), startTarget(c, dev, R, when))
      out.push(slotProgress(c, dev, R, TODAY, when), streak(c, R, when), streak(c, R, TODAY, { now: monday, device: dev }))
      out.push(queueFor(c, R[R.length - 3], T, E, [mood.uri], TODAY), progressFor(c, R[R.length - 3], T, E, [mood.uri], TODAY))
    }
    out.push(rankCheckins(C, D, R, when), soonestCheckin(C, D, R, monday), nextOccurrenceN(R, 'evening', TODAY), isPaused(C[0], when, '2026-10-25T00:00:00.000Z'))
    const paused = { ...C[1], paused: true, pauses: [{ start: '2026-10-09T08:00:00.000Z', end: '2026-10-12T08:00:00.000Z' }] }
    out.push(streak(paused, R, when, { pausedUntil: '2026-10-14T08:00:00.000Z' }), occurrenceStates(paused, D.evening, R, '2026-10-10', when, { pauses: [{ start: '2026-10-13T08:00:00.000Z' }] }))
    return JSON.stringify(out)
  }
  const plain = runAll(NOW, MON_AM)
  try {
    globalThis.Date = TrapDate
    Math.random = () => {
      throw new Error('Math.random() was called')
    }
    outputs = runAll(new TrapDate(NOW.getTime()), new TrapDate(MON_AM.getTime()))
  } catch (e) {
    threw = e
  } finally {
    globalThis.Date = RealDate
    Math.random = realRandom
  }
  ok(threw === null, `no export reads the clock or Math.random${threw ? ` (${threw.message})` : ''}`)
  ok(outputs === plain, 'frozen inputs: nothing is mutated, and the answers are the same')
  ok(runAll(NOW, MON_AM) === plain, 'the same inputs give the same answers, twice')
})

// The device store (state/checkinDevice.js) against the model's spellings, on
// an in-memory localStorage. It imports React only for its hook.
const memory = new Map()
globalThis.localStorage = {
  getItem: (k) => (memory.has(k) ? memory.get(k) : null),
  setItem: (k, v) => memory.set(k, String(v)),
  removeItem: (k) => memory.delete(k),
}
const device = await import('../src/state/checkinDevice.js')
group('device · what stays on this device', () => {
  device.initCheckinDevice(DID)
  ok(device.setCheckinDevice('mood-sample', { window: { ...DEFAULT_RANDOM_WINDOW, start: '09:00' } }), 'a window in the model’s { start, end } spelling saves')
  ok(same(device.deviceSettingsFor('mood-sample').window, { from: '09:00', to: '20:00' }), 'and is stored as { from, to }')
  ok(same(occurrencesFor(moodLive, device.deviceSettingsFor('mood-sample'), TODAY), occurrencesFor(moodLive, { window: { start: '09:00', end: '20:00' } }, TODAY)), 'the stored window draws the same moments')
  device.setCheckinDevice('evening', { times: ['7:00', '20:30', '07:00'] })
  ok(same(device.deviceSettingsFor('evening').times, ['07:00', '20:30']), '"7:00" is kept, padded, and de-duplicated')
  ok(device.setCheckinDevice('evening', { window: { from: 'nope', to: '20:00' } }) && device.deviceSettingsFor('evening').window === null, 'a malformed window is still refused')
  device.setCheckinDevice('evening', { remind: true })
  const kept = device.deviceSettingsFor('evening')
  ok(Object.keys(kept).every((k) => DEVICE_ONLY_KEYS.includes(k)), 'every device setting is a DEVICE_ONLY_KEYS name')

  // A setup form edits a check-in together with this device's settings; what
  // goes on the public record must lose them.
  const merged = { ...evening, ...kept, schedule: { ...evening.schedule, times: kept.times, window: { from: '10:00', to: '20:00' } }, reminders: true, later: [garden.uri] }
  const clean = withoutDeviceFields(merged)
  ok(!DEVICE_ONLY_KEYS.some((k) => k in clean) && clean.id === 'evening' && same(clean.trackers, evening.trackers), 'a check-in loses its device fields, keeps the rest')
  const sched = withoutDeviceFields(merged.schedule)
  ok(!('times' in sched) && !('window' in sched) && sched.kind === 'times', 'and so does its schedule')
  ok(!JSON.stringify({ ...clean, schedule: sched }).includes('20:30'), 'the clock time never reaches the record')
  ok(same(withoutDeviceFields(null), {}) && same(withoutDeviceFields(['times']), {}), 'anything but an object reads as {}')

  device.forgetCheckinDeviceAccount(DID)
  ok(device.deviceSettingsFor('evening').times.length === 0 && ![...memory.keys()].some((k) => k.includes(DID)), 'sign-out forgets this account’s times, windows and Later')
  device.initCheckinDevice(null)
})

// The preview fixture keeps a synchronous node:crypto copy of the per-day
// entry rkey (data-map §10.4); it must stay byte-identical to the app's.
const tid = await import('../src/utils/tid.js')
let fixture = null
try {
  fixture = await import('./preview/fixture.mjs')
} catch (e) {
  fixture = { error: e }
}
group('parity · the fixture’s entry rkey', () => {
  ok(typeof fixture?.deterministicEntryRkey === 'function', `scripts/preview/fixture.mjs exports deterministicEntryRkey${fixture?.error ? ` (${fixture.error.message})` : ''}`)
})
if (typeof fixture?.deterministicEntryRkey === 'function') {
  const cases = [[water.uri, TODAY], [run.uri, '2026-10-15'], [`${SPACE}/${DID}/${NS}.number/secret`, '2026-01-01'], ['at://did:plc:x/app.ethogram.number/ü', '2028-02-29']]
  const want = await Promise.all(cases.map(([uri, date]) => tid.deterministicEntryRkey(uri, date)))
  group('parity · the fixture’s entry rkey (values)', () => {
    cases.forEach(([uri, date], i) => ok(fixture.deterministicEntryRkey(uri, date) === want[i] && want[i].length === 13, `same rkey for ${date}`))
  })
}

/* ==========================================================================
   Labels (moved from check-timeline, which the swap deleted with the engine:
   data-map §8). The landing sample's determinism group moved to
   check-welcome.mjs with buildLandingWeek; the legacy buildLandingSample is
   gone.
   ========================================================================== */

const labels = await import('../src/utils/labels.js')

group('labels · a tracker’s colour', () => {
  ok(labels.labelOf({ value: { color: 'brick' } }) === 'brick', 'a label id passes through')
  ok(labels.labelOf({ value: { color: ' Slate ' } }) === 'slate', 'case and spaces are forgiven')
  // A hex is a colour of the owner's own (D-37), read as it is, in one spelling.
  ok(labels.labelOf({ value: { color: '#3E6CA0' } }) === '#3E6CA0', 'a hex is itself')
  ok(labels.labelOf({ value: { color: ' #3e6ca0 ' } }) === '#3E6CA0' && labels.labelOf('#abc') === '#AABBCC', 'upper case, six digits')
  ok(labels.labelOf({ value: { color: '#88888' } }) === null && labels.labelOf('3E6CA0') === null && labels.labelOf('teal') === null, 'anything else is no colour')
  ok(labels.isCustomLabel('#3E6CA0') && !labels.isCustomLabel('slate') && !labels.isCustomLabel(null), 'isCustomLabel')
  ok(labels.labelName('#3E6CA0') === '#3E6CA0' && labels.labelName('slate') === 'Slate' && labels.labelName(null) === 'None', 'its name is its hex')
  ok(labels.labelOf({ value: {} }) === null && labels.labelOf({ value: { color: 'grey' } }) === null && labels.labelOf(null) === null, 'no colour, or grey, is no label')
  ok(labels.labelOf('moss') === 'moss', 'the raw field reads too')
  ok(same(labels.LABEL_IDS, ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft']), 'the six label ids, in picker order (the stored values)')
  ok(labels.LABEL_IDS.every((id) => labels.labelOf({ value: { color: id } }) === id), 'every id reads as itself')
  ok(labels.labelName('plum') === 'Plum' && labels.labelName(null) === 'None', 'a label’s name, and None for grey')
  // data-map §8: the legacy token helpers went with the legacy stylesheet
  // (public/theme.css); the UI applies data-label and tokens.css maps it to
  // the --l-* roles.
  ok(['labelVar', 'labelHex', 'tintFor', 'TINTS'].every((k) => !(k in labels)), 'no colour helpers: a label is a data-label id, never a CSS value')
})

console.log('')
if (failures) {
  console.error(`check-checkin: ${failures} of ${checks} checks FAILED`)
  process.exit(1)
}
console.log(`check-checkin: ${checks} checks passed`)

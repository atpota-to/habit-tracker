#!/usr/bin/env node
/**
 * check-tracker-models — the salvaged tracker models' test bench
 * (data-map §7.1, plan P2.11).
 *
 * The legacy UI's logic was moved into kept pure modules under src/utils/
 * before the swap deleted it (D-7). Until then this script ran both copies
 * side by side; what is left are the pinned expectations: the figures and
 * words each module must produce for the stored shapes below, the named fixes
 * (spec §7 copy, the linked-step and descriptor fixes), and one render of
 * every salvaged hook against a stubbed store.
 *
 *   node scripts/check-tracker-models.mjs     → exits 0, prints a line per group
 */

// A pinned zone, so a run reads the same on every machine (like check-checkin).
process.env.TZ = 'Europe/London'

import path from 'node:path'
import { fileURLToPath } from 'node:url'

// ---- the new modules ------------------------------------------------------
import * as dates from '../src/utils/dates.js'
import * as duration from '../src/utils/duration.js'
import * as num from '../src/utils/num.js'
import * as clock from '../src/utils/clock.js'
import * as permalinks from '../src/utils/permalinks.js'
import * as project from '../src/utils/project.js'
import * as kept from '../src/utils/kept.js'
import * as readings from '../src/utils/readings.js'
import * as trackersM from '../src/utils/trackers.js'
import * as folders from '../src/utils/folders.js'
import * as settings from '../src/utils/trackerSettings.js'
import * as goalText from '../src/utils/goalText.js'
import { goalLineFor } from '../src/utils/trackerForm.js'
import * as goalForm from '../src/utils/goalForm.js'
import * as dataset from '../src/utils/dataset.js'
import * as spec from '../src/utils/spec.js'
import * as draftM from '../src/utils/trackerDraft.js'
import * as entryActions from '../src/utils/entryActions.js'
import * as timeEntry from '../src/utils/timeEntry.js'
import * as game from '../src/utils/game.js'
import * as gameScorecard from '../src/utils/gameScorecard.js'
import * as charts from '../src/utils/charts.js'
import * as completions from '../src/utils/completions.js'

import { deriveGoalStatus } from '../src/utils/goals.js'
import * as connM from '../src/utils/connection.js'
import { PRESETS, buildPresetFields, presetBaseStored, presetPickedUnit } from '../src/constants/onboardingPresets.js'
import { IDEAS } from '../src/utils/firstRunIdeas.js'
import * as U from '../src/utils/units.js'
import { defaultMetrics, workoutColumns } from '../src/utils/workout.js'
import { deriveLeveling } from '../src/utils/leveling.js'
import { buildTemplate, templateFromTracker } from '../src/utils/challenge.js'
import { libraryConnection } from '../src/utils/library.js'
import { deriveMetric, isBrokenMetric } from '../src/utils/trackerMetrics.js'
import * as analytics from '../src/utils/analytics.js'
import { rollupInputs } from '../src/utils/fieldPrivacy.js'
import { presetWrite } from '../src/utils/trackerPageLog.js'
import { TRACKER_COLLECTIONS as C } from '../src/services/trackerService.js'
import { MINI_REACT } from './mini-react.mjs'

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

async function groupAsync(name, fn) {
  console.log(name)
  await fn()
}

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
const noEmDash = (s) => !String(s ?? '').includes('—')
// Run fn and return what it printed through console.warn (the pure modules
// warn when a project is read without the trackers its linked steps need).
const captureWarn = (fn) => {
  const said = []
  const was = console.warn
  console.warn = (...a) => said.push(a.join(' '))
  try {
    fn()
  } finally {
    console.warn = was
  }
  return said
}
// Deep equality that ignores key order.
const canon = (o) => (Array.isArray(o) ? o.map(canon) : o && typeof o === 'object' ? Object.fromEntries(Object.keys(o).sort().map((k) => [k, canon(o[k])])) : o)
const deq = (a, b) => same(canon(a), canon(b))

/* ==========================================================================
   Fixtures: the stored shapes, not convenient ones (as check-checkin).
   ========================================================================== */

// A pinned moment: a Saturday afternoon, five earlier days in its week.
const NOW = new Date(2026, 8, 19, 14, 32, 0, 0)

const day = (n) => {
  const d = new Date(NOW)
  d.setDate(d.getDate() + n)
  return dates.dayKey(d)
}
const at = (n, h, m = 0) => {
  const d = new Date(NOW)
  d.setDate(d.getDate() + n)
  d.setHours(h, m, 0, 0)
  return d.toISOString()
}

let tid = 0
const rk = () => `tid${String(++tid).padStart(4, '0')}`

const tracker = (substrate, rkey, value, extra = {}) => ({
  substrate,
  uri: `at://did:plc:test/app.ethogram.${substrate}/${rkey}`,
  cid: null,
  rkey,
  ...extra,
  value: { $type: `app.ethogram.${substrate}`, visibility: 'public', createdAt: at(-90, 9), ...value },
})

const entry = (t, v) => ({
  rkey: v.rkey || rk(),
  value: {
    $type: 'app.ethogram.entry',
    tracker: t.uri,
    trackerKind: t.substrate,
    visibility: 'public',
    createdAt: v.createdAt || `${v.date}T12:00:00.000Z`,
    ...v,
  },
})

const run = tracker('number', 'run', {
  name: 'Run',
  inputMethod: 'value',
  unit: 'km',
  scale: 1,
  color: 'brick',
  presets: [{ id: 'p1', label: 'Easy', value: 30, op: 'set' }, { id: 'p2', value: 50, op: 'add' }],
  goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, cadence: { frequency: 'weekly' } },
})
const water = tracker('number', 'water', {
  name: 'Water',
  inputMethod: 'counter',
  unit: 'gl',
  scale: 0,
  color: 'mustard',
  goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } },
})
const floss = tracker('number', 'floss', {
  name: 'Floss',
  inputMethod: 'toggle',
  scale: 0,
  color: 'moss',
  goal: { type: 'streak', basis: 'count', cadence: { frequency: 'daily', timesPerPeriod: 1 } },
})
const mood = tracker('number', 'mood', {
  name: 'Mood',
  inputMethod: 'rating',
  scale: 0,
  rating: { min: 1, max: 5, labels: ['low', 'flat', 'okay', 'good', 'high'] },
})
const weight = tracker('number', 'weight', { name: 'Weight', inputMethod: 'value', unit: 'kg', scale: 1, entry: { min: 400, max: 1200, step: 1 } })
const coffee = tracker('number', 'coffee', {
  name: 'Coffee',
  inputMethod: 'counter',
  scale: 0,
  goal: { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } },
})
const sleep = tracker('number', 'sleep', {
  name: 'Sleep',
  inputMethod: 'value',
  unit: 'h',
  scale: 1,
  goal: { type: 'range', min: 70, max: 90 },
})
const posts = tracker('number', 'posts', { name: 'Posts', inputMethod: 'counter', scale: 0, connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: at(-30, 9) } })
const reading = tracker('time', 'reading', {
  name: 'Reading',
  inputMethod: 'clock',
  categories: ['Fiction', 'Papers', 'With kid'],
  color: 'slate',
  goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1800, cadence: { frequency: 'daily' } },
})
const garden = tracker('list', 'garden', { name: 'Garden', inputMethod: 'note', color: 'moss', description: 'Beds and the greenhouse' })
const meals = tracker('list', 'meals', { name: 'Meals', inputMethod: 'choice', vocabulary: ['Pasta', 'Curry', 'Soup', 'Salad', 'Stew'] })
const strength = tracker('dataset', 'strength', {
  name: 'Strength',
  inputMethod: 'form',
  color: 'plum',
  fields: [
    { key: 'lift', label: 'Lift', type: 'text' },
    { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
    { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1, required: true },
  ],
  rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight' }],
})
const darts = tracker('game', 'darts', {
  name: 'Darts',
  inputMethod: 'scorecard',
  format: 'versus',
  roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }],
  scoring: { key: 'score', aggregation: 'sum', direction: 'high' },
  resultMode: 'manual',
})
const kitchen = tracker('project', 'kitchen', {
  name: 'Kitchen',
  color: 'kraft',
  startDate: at(-100, 9),
  targetDate: at(40, 9),
  milestones: [
    { id: 'm1', title: 'Demo', order: 0, done: true, doneAt: at(-40, 11) },
    { id: 'm2', title: 'Worktop', order: 1, done: true, doneAt: at(-3, 15) },
    { id: 'm3', title: 'Splashback', order: 2, dueDate: at(9, 9) },
    { id: 'm4', title: 'Paint', order: 3, dueDate: at(20, 9), trackerUri: water.uri },
  ],
})
const oldOne = tracker('number', 'old', { name: 'Old', inputMethod: 'value', scale: 0, archivedAt: at(-30, 9) })
const older = tracker('number', 'older', { name: 'Older', inputMethod: 'value', scale: 0, archivedAt: at(-60, 9) })

const trackers = [run, water, floss, mood, weight, coffee, sleep, posts, reading, garden, meals, strength, darts, kitchen, oldOne, older]

const entriesByTracker = {
  [run.uri]: [
    entry(run, { date: day(-200), value: 52, createdAt: at(-200, 7, 10), backfill: true, auto: true }),
    entry(run, { date: day(-9), value: 75, createdAt: at(-9, 7, 0) }),
    entry(run, { date: day(-4), value: 80, createdAt: at(-4, 7, 20) }),
    entry(run, { date: day(-2), value: 61, createdAt: at(-2, 7, 31) }),
  ],
  [water.uri]: [
    entry(water, { date: day(-2), value: 8, createdAt: at(-2, 21, 0) }),
    entry(water, { date: day(-1), value: 8, createdAt: at(-1, 21, 0) }),
    entry(water, { date: day(0), value: 3, createdAt: at(0, 7, 5) }),
  ],
  [floss.uri]: [
    entry(floss, { date: day(-2), value: 1, createdAt: at(-2, 22, 0) }),
    entry(floss, { date: day(-1), value: 0, createdAt: at(-1, 22, 0) }),
    entry(floss, { date: day(0), value: 1, createdAt: at(0, 8, 0) }),
  ],
  [mood.uri]: [entry(mood, { date: day(-1), value: 3, createdAt: at(-1, 19, 40) }), entry(mood, { date: day(0), value: 4, createdAt: at(0, 9, 40) })],
  [weight.uri]: [entry(weight, { date: day(-3), value: 712, createdAt: at(-3, 7, 0) })],
  [coffee.uri]: [entry(coffee, { date: day(-1), value: 3, createdAt: at(-1, 15, 0) }), entry(coffee, { date: day(0), value: 1, createdAt: at(0, 8, 0) })],
  [sleep.uri]: [entry(sleep, { date: day(-1), value: 75, createdAt: at(-1, 7, 0) }), entry(sleep, { date: day(0), value: 62, createdAt: at(0, 7, 0) })],
  [posts.uri]: [entry(posts, { date: day(0), value: 4, auto: true })],
  [reading.uri]: [
    entry(reading, { date: day(-1), value: 2100, choice: 'Papers', startedAt: at(-1, 12, 10), endedAt: at(-1, 12, 45) }),
    entry(reading, { date: day(0), value: 1500, choice: 'Fiction', startedAt: at(0, 7, 20), endedAt: at(0, 7, 45) }),
    entry(reading, { date: day(0), value: 3960, startedAt: at(0, 9, 0), endedAt: at(0, 10, 6) }),
  ],
  [garden.uri]: [
    entry(garden, { date: day(-3), value: 1, note: 'Mulched the beds', createdAt: at(-3, 16, 10) }),
    entry(garden, { date: day(-1), value: 1, note: 'Staked tomatoes along the south fence before the rain', createdAt: at(-1, 18, 40) }),
  ],
  [meals.uri]: [
    entry(meals, { date: day(-2), value: 1, choice: 'Curry' }),
    entry(meals, { date: day(-1), value: 1, choice: 'Curry' }),
    entry(meals, { date: day(0), value: 1, choice: 'Soup' }),
  ],
  [strength.uri]: [
    entry(strength, { date: day(-11), createdAt: at(-11, 20, 15), fields: [{ key: 'lift', text: 'Squat' }, { key: 'reps', value: 5 }, { key: 'weight', value: 750 }] }),
    entry(strength, { date: day(-4), createdAt: at(-4, 20, 15), fields: [{ key: 'lift', text: 'Squat' }, { key: 'reps', value: 5 }, { key: 'weight', value: 800 }] }),
    entry(strength, { date: day(-4), createdAt: at(-4, 20, 25), fields: [{ key: 'lift', text: 'Press' }, { key: 'reps', value: 5 }, { key: 'weight', value: 450 }] }),
    entry(strength, { date: day(-2), createdAt: at(-2, 20, 15), fields: [{ key: 'lift', text: 'Bench' }, { key: 'reps', value: 5 }, { key: 'weight', value: 700 }] }),
    entry(strength, { date: day(-2), createdAt: at(-2, 20, 35), fields: [{ key: 'lift', text: 'Chin-up' }, { key: 'reps', value: 8 }] }),
  ],
  [darts.uri]: [
    entry(darts, {
      date: day(-2),
      createdAt: at(-2, 20, 0),
      startedAt: at(-2, 20, 0),
      endedAt: at(-2, 21, 0),
      result: 'win',
      opponent: 'Sam',
      value: 301,
      rounds: [
        { index: 0, fields: [{ key: 'score', value: 140 }], oppFields: [{ key: 'score', value: 100 }] },
        { index: 1, fields: [{ key: 'score', value: 161 }], oppFields: [{ key: 'score', value: 120 }] },
      ],
    }),
    entry(darts, {
      date: day(-1),
      createdAt: at(-1, 20, 0),
      startedAt: at(-1, 20, 0),
      endedAt: at(-1, 21, 0),
      result: 'loss',
      opponent: 'Sam',
      rounds: [{ index: 0, fields: [{ key: 'score', value: 90 }], oppFields: [{ key: 'score', value: 130 }] }],
    }),
    entry(darts, {
      rkey: 'live1',
      date: day(0),
      createdAt: at(0, 13, 0),
      startedAt: at(0, 13, 0),
      opponent: 'Ana',
      rounds: [{ index: 0, fields: [{ key: 'score', value: 121 }], oppFields: [{ key: 'score', value: 98 }] }],
    }),
  ],
  [kitchen.uri]: [],
  [oldOne.uri]: [],
}

const runningTimer = { trackerUri: reading.uri, startedAt: at(0, 13, 50), category: 'Papers', note: null }
const WEEK = dates.weekWindow(NOW, NOW)
const live = trackers.filter((t) => !t.value?.archivedAt)
const eOf = (t) => entriesByTracker[t.uri] || []

/* ==========================================================================
   1. dates.js ⇐ timeline.js, soloView.js, soloBodyView.js
   ========================================================================== */

group('dates', () => {
  // Pinned from the engine they were salvaged from (until the swap this group
  // compared the two copies on dates ±400 days around NOW).
  ok(dates.dayKey(NOW) === '2026-09-19' && dates.dayName(NOW) === 'Sat 19' && dates.dayName('2026-09-14') === 'Mon 14', 'dayKey and dayName')
  ok(dates.isoWeek(NOW) === 38 && dates.isoWeek(new Date(2027, 0, 1)) === 53, 'isoWeek, a 53-week year included')
  ok(dates.parseDayKey('2026-09-19').getTime() === new Date(2026, 8, 19).getTime(), 'parseDayKey is local midnight')
  ok(same([-1, 0, 2].map((n) => dates.dayKey(dates.shiftWeek(NOW, n))), ['2026-09-12', '2026-09-19', '2026-10-03']), 'shiftWeek moves whole weeks')
  ok(dates.shortDate(at(0, 9, 5)) === 'Sep 19' && dates.shortDate('') === '' && dates.shortDate('2026-08-20') === 'Aug 20', 'shortDate')
  ok(WEEK.cols.length === 7 && WEEK.cols[0].short === 'Mon', 'a week runs Monday to Sunday')
  ok(WEEK.cols.filter((c) => c.today).length === 1 && WEEK.cols[5].today, 'Saturday is today in the pinned week')
  ok(WEEK.cols[6].future && !WEEK.cols[4].future, 'Sunday is still to come')
  ok(WEEK.cols[0].label === 'Mon 14' && WEEK.cols[1].label === 'Tue' && WEEK.cols[5].label === 'Sat 19', 'labels date the first column and today')

  // The week the clocks go back (Sunday 25 October 2026 in London): seven columns, local midnights.
  const dst = dates.weekWindow(new Date(2026, 9, 21, 12), NOW)
  ok(same(dst.cols.map((c) => c.key), ['2026-10-19', '2026-10-20', '2026-10-21', '2026-10-22', '2026-10-23', '2026-10-24', '2026-10-25']), 'the DST week keeps seven local days')
  ok(dst.end.getHours() === 0 && dst.end.getDate() === 26, 'it ends at local midnight after the change')

  ok(dates.weekDays(NOW)[6].today && dates.weekDays(NOW)[0].key === day(-6), 'weekDays: today last, six days back first')

  ok(same(dates.groupByDay(eOf(water), NOW).map((g) => g.sub), ['', '', 'today']), 'groupByDay marks today')

  ok(dates.dateToIso('2026-10-31') === new Date(2026, 9, 31).toISOString(), 'dateToIso is local midnight')
  ok(dates.dateToIso('2026-1-31') === undefined && dates.dateToIso('') === undefined && dates.dateToIso('2026-02-31x') === undefined, 'dateToIso refuses what is not a date')
  ok(dates.isoToDate(new Date(2026, 9, 31).toISOString()) === '2026-10-31', 'isoToDate reads the local day back')
  ok(dates.isoToDate('') === '' && dates.isoToDate('x') === '', 'isoToDate of nothing is empty')
  // Fixed: the legacy CreateChallengeSheet#plusDays read the UTC date, a day off late in the evening west of Greenwich.
  ok(dates.plusDays(30, NOW) === day(30) && dates.plusDays(0, NOW) === day(0) && dates.plusDays(-1, '2026-03-01') === '2026-02-28', 'plusDays counts local days')
  ok(dates.weekdayName('2026-09-19') === 'Saturday', 'weekdayName')
})

/* ==========================================================================
   2. duration.js additions, num.js, clock.js
   ========================================================================== */

group('duration, num, clock', () => {
  const padded = [
    [0, '0m'],
    [null, '0m'],
    [30, '30s'],
    [60, '1m'],
    [2700, '45m'],
    [3600, '1h'],
    [3960, '1h 06m'],
    [7200, '2h'],
    [8100, '2h 15m'],
    [18300, '5h 05m'],
  ]
  for (const [s, want] of padded) ok(duration.formatDurationPadded(s) === want, `formatDurationPadded(${s}) → ${want}`)
  ok(duration.formatDuration(3960) === '1h 6m', 'formatDuration is unchanged')
  // Pinned from the legacy timeline engine's clock-face and spaced voices
  // (the deleted utils/timeline.js); no screen calls either now.
  const clockFace = [[0, '0:00'], [59, '0:01'], [2520, '0:42'], [3600, '1:00'], [5520, '1:32'], [86399, '24:00'], [-5, '0:00'], [null, '0:00']]
  for (const [s, want] of clockFace) ok(duration.hoursMins(s) === want, `hoursMins(${s}) → ${want}`)
  const spaced = [[0, '0 min'], [59, '1 min'], [2520, '42 min'], [3600, '1 h'], [3660, '1 h 01'], [3959, '1 h 06'], [7200, '2 h'], [null, '0 min']]
  for (const [s, want] of spaced) ok(duration.hoursSpaced(s) === want, `hoursSpaced(${s}) → ${want}`)

  // Pinned from the legacy components/mt/num.js, which num.js replaced.
  ok(num.clamp(5, 0, 10) === 5 && num.clamp(-1, 0, 10) === 0 && num.clamp(11, 0, 10) === 10, 'clamp')
  ok(num.snapToStep(13, 5, 0, 100) === 15 && num.snapToStep(0.123, 0.01, 0, 1) === 0.12 && num.snapToStep(150, 10, 0, 100) === 100 && num.snapToStep(-3, 2, 0, 9) === 0, 'snapToStep rounds to the step, inside the bounds')
  ok(same([num.ratio(5, 0, 10), num.pct(5, 0, 10), num.pctStr(5, 0, 10)], [0.5, 50, '50%']) && num.ratio(5, 5, 5) === 0 && num.pctStr(20, 0, 10) === '100%', 'ratio, pct and pctStr: an empty span is 0, past the top is 100%')
  ok(same(['', 'mira', 'Mira Okafor', '@jonas.berg', 'a-b-c', null].map((n) => num.initials(n)), ['?', 'MI', 'MO', 'JB', 'AB', '?']), 'initials')

  ok(clock.elapsedSeconds(at(0, 13, 50), NOW.getTime()) === 42 * 60, 'a clock started 42 minutes ago reads 2520 s')

  // Device memory, through a stand-in localStorage.
  const mem = new Map()
  globalThis.localStorage = { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) }
  ok(clock.readLastClock('did:plc:a') === null, 'nothing remembered yet')
  clock.writeLastClock('did:plc:a', reading.uri)
  clock.writeLastClock('did:plc:b', 'at://x/y/z')
  ok(clock.readLastClock(null) === null, 'no DID, no memory')
  mem.set(clock.LAST_CLOCK_KEY, '{not json')
  ok(clock.readLastClock('did:plc:a') === null, 'a broken memory reads as none')
  delete globalThis.localStorage

  const second = tracker('time', 'practice', { name: 'Practice', inputMethod: 'clock' })
  ok(clock.armedClockTracker(trackers, runningTimer, null) === reading, 'the running clock is armed')
  ok(clock.armedClockTracker(trackers, null, null) === reading, 'the only time tracker is armed')
  ok(clock.armedClockTracker([...trackers, second], null, null) === null, 'two time trackers and no memory: ask')
  ok(clock.armedClockTracker([...trackers, second], null, second.uri) === second, 'the one used last is armed')
  ok(clock.timeTrackers([...trackers, second]).length === 2, 'timeTrackers')
})

/* ==========================================================================
   3. permalinks.js ⇐ sheetRoutes.js
   ========================================================================== */

group('permalinks', () => {
  const uris = [
    run.uri,
    `at://did:plc:abc/${C.challenge}/3k2a`,
    'at:space/did:plc:auth/app.ethogram.space.group/3kx/did:plc:me/app.ethogram.time/3ky',
    'at:space/did:plc:auth/app.ethogram.space.personal/self/did:plc:me/app.ethogram.number/abc',
    'not-a-uri',
    '',
    null,
    'at://did:plc:x/only-two',
  ]
  ok(permalinks.recordPathForUri(run.uri) === '/profile/did:plc:test/app.ethogram.number/run', 'the public permalink shape')
  ok(
    permalinks.recordPathForUri(uris[2]) === '/space/did:plc:auth/app.ethogram.space.group/3kx/did:plc:me/app.ethogram.time/3ky',
    'the space permalink shape',
  )
  const space = { authority: 'did:plc:auth', type: 'app.ethogram.space.group', skey: '3kx' }
  ok(permalinks.recordUri('did:plc:me', C.time, '3ky', space) === uris[2], 'recordUri round-trips a space uri')
  // An address's `%2F` arrives as a slash inside a part: no record is there.
  const slashed = [['did:plc:me', C.time, 'a/b'], ['did:plc:me', 'x/y', 'a'], ['did:plc:me/x', C.time, 'a'], ['did:plc:me', C.time, 'a/b', space], ['did:plc:me', C.time, 'a', { ...space, skey: '3k/x' }]]
  ok(slashed.every((p) => permalinks.recordUri(...p) === null), `recordUri refuses a part with a slash: ${JSON.stringify(slashed.map((p) => permalinks.recordUri(...p)))}`)

  // Pinned from sheetRoutes, which permalinks replaced (the two were compared
  // path by path until the swap). These paths are public: posts, OG cards and
  // referral links carry them, so they must keep parsing the same way.
  const rec = (actor, nsid, rkey, extra) => ({ kind: 'record', actor, nsid, rkey, space: null, suffix: null, ...extra })
  const routes = [
    ['/profile/did:plc:me', { kind: 'profile', actor: 'did:plc:me', tab: null }],
    ['/profile/alice.bsky.social/activity', { kind: 'profile', actor: 'alice.bsky.social', tab: 'activity' }],
    ['/profile/did:plc:me/nsid', { kind: 'profile', actor: 'did:plc:me', tab: null }],
    ['/profile/did:plc:me/app.ethogram.number/run', rec('did:plc:me', C.number, 'run')],
    ['/profile/did:plc:me/app.ethogram.number/run/history', rec('did:plc:me', C.number, 'run', { suffix: 'history' })],
    ['/profile/did:plc:me/app.ethogram.list/x/log', rec('did:plc:me', C.list, 'x', { suffix: 'log' })],
    ['/profile/did:plc:me/app.ethogram.number/run/edit/goal', { kind: 'record-edit', actor: 'did:plc:me', nsid: C.number, rkey: 'run', space: null, section: 'goal' }],
    [
      '/space/did:plc:auth/t/3kx/did:plc:me/app.ethogram.time/3ky/edit/categories',
      { kind: 'record-edit', actor: 'did:plc:me', nsid: C.time, rkey: '3ky', space: { authority: 'did:plc:auth', type: 't', skey: '3kx' }, section: 'categories' },
    ],
    ['/space/a%3Ab/t/k/d/n/r/log', rec('d', 'n', 'r', { space: { authority: 'a:b', type: 't', skey: 'k' }, suffix: 'log' })],
    ['/space/did:plc:auth/t/3kx/did:plc:me/app.ethogram.time', null],
    ['/profile/edit', null],
    ['/trackers', null],
    ['', null],
    [null, null],
  ]
  for (const [p, want] of routes) ok(deq(permalinks.parseRecordRoute(p), want), `parseRecordRoute(${p}): ${JSON.stringify(permalinks.parseRecordRoute(p))}`)
  ok(deq(permalinks.splitAtUri(run.uri), { did: 'did:plc:test', collection: C.number, rkey: 'run', space: null }), 'splitAtUri of a public uri')
  ok(deq(permalinks.splitAtUri(uris[2]), { did: 'did:plc:me', collection: C.time, rkey: '3ky', space: { authority: 'did:plc:auth', type: 'app.ethogram.space.group', skey: '3kx' } }), 'splitAtUri of a space uri')
  ok(['not-a-uri', '', null, 'at://did:plc:x/only-two'].every((u) => permalinks.splitAtUri(u) === null), 'splitAtUri of what is not a record uri')
  ok(same([C.dataset, C.time, C.game, C.list, C.number, C.project, 'x'].map((n) => permalinks.composerForCollection(n)), ['formComposer', 'timeEntry', 'scorecard', 'logComposer', null, null, null]), 'composerForCollection')

  // Rewritten for the new flows (spec §6).
  const flows = [
    ['/check-in/evening', true],
    ['/check-in/evening/', true],
    ['/check-in/evening/done', true],
    ['/check-in/evening/other', false],
    ['/check-in', false],
    ['/check-ins', false],
    ['/check-ins/morning', true],
    ['/trackers/new', true],
    ['/trackers/new/goal', true],
    ['/trackers/new/2', true],
    ['/trackers', false],
    ['/trackers/board', false],
    ['/', false],
    ['/friends', false],
    ['/profile/edit', true],
    ['/profile', false],
    ['/profile/did:plc:me/app.ethogram.number/run/edit', true],
    ['/profile/did:plc:me/app.ethogram.number/run/edit/goal', true],
    ['/space/did:plc:auth/t/3kx/did:plc:me/app.ethogram.time/3ky/edit', true],
    ['/profile/did:plc:me/app.ethogram.number/run', false],
    ['/profile/did:plc:me/app.ethogram.list/x/log', false],
    ['/quick-log', false],
    ['/compose', false],
    [null, false],
  ]
  for (const [p, want] of flows) ok(permalinks.isFlowPath(p) === want, `isFlowPath(${p}) → ${want}`)
  ok(permalinks.isFlowPath('/', { firstRun: true }) && permalinks.isFlowPath('/friends', { firstRun: true }), 'first run is a flow wherever it shows')
  ok(permalinks.isFlowPath('/friends/groups', { busy: true }) && !permalinks.isFlowPath('/friends/groups'), 'a screen holding a draft on an unnamed route says busy')
})

/* ==========================================================================
   4. project.js, kept.js ⇐ timeline.js (and the linked-step fix)
   ========================================================================== */

group('project and kept', () => {
  const ms = project.resolveMilestones(kitchen, trackers, entriesByTracker)
  ok(ms.length === 4 && ms[0].done && ms[1].done && !ms[2].done, 'manual steps read their own done')
  const waterMet = deriveGoalStatus(water, eOf(water)).met === true
  ok(ms[3].linked && ms[3].done === waterMet && !ms[3].broken, 'a linked step reads its goal')
  ok(project.resolveMilestones(kitchen, [], {})[3].broken, 'a linked step with its tracker gone is broken')
  const noGoal = tracker('number', 'ng', { name: 'Open', inputMethod: 'value', scale: 0 })
  const kitchen2 = { ...kitchen, value: { ...kitchen.value, milestones: [{ id: 'x', title: 'X', order: 0, trackerUri: noGoal.uri }] } }
  ok(project.resolveMilestones(kitchen2, [noGoal], {})[0].broken, 'a linked step whose tracker has no goal is broken')
  const pr = project.projectProgress(kitchen, trackers, entriesByTracker)
  ok(pr.total === 4 && pr.done === (waterMet ? 3 : 2) && !pr.indeterminate, 'projectProgress weighs the steps')
  ok(same(project.projectProgress({ value: {} }), { percent: 0, indeterminate: false, done: 0, total: 0 }), 'a project with no steps is 0 of 0')
  ok(project.linkedNote(ms[0], trackers) === '', 'a manual step has no linked note')
  ok(project.linkedNote(ms[3], trackers).startsWith('Linked to Water'), `the linked note: ${project.linkedNote(ms[3], trackers)}`)
  ok(project.linkedNote({ ...ms[3] }, []) === 'Linked, but that tracker is gone', 'a missing tracker says so')
  ok(project.linkedNote({ ...ms[3], broken: true }, trackers) === 'Linked, but that tracker has no goal', 'a goalless tracker says so')
  const span = project.projectSpan(kitchen, NOW)
  ok(span.start.toISOString() === kitchen.value.startDate && span.end.toISOString() === kitchen.value.targetDate, 'the span runs start to target')
  const loose = project.projectSpan({ value: { milestones: [{ dueDate: at(5, 9) }, { doneAt: at(-5, 9) }] } }, NOW)
  ok(loose.start.toISOString() === at(-5, 9) && loose.end.toISOString() === at(5, 9), 'without dates the span runs first step to last')
  ok(project.projectSpan({ value: {} }, NOW).end.getTime() === NOW.getTime() + 30 * 864e5, 'with nothing, now to 30 days on')

  ok(Math.abs(kept.paceFor(run) - 20 / 7) < 1e-9, 'a weekly 20 km sum paces 2.86 a day')

  // The fix: a goal-carrying project whose linked step's goal is met.
  const metWater = { ...water, uri: 'at://did:plc:test/app.ethogram.number/w2' }
  const metEntries = { [metWater.uri]: [entry(metWater, { date: day(0), value: 9 })] }
  const proj = tracker('project', 'p2', {
    name: 'Linked',
    goal: { type: 'reach', targetValue: 1 },
    milestones: [{ id: 'a', title: 'A', order: 0, done: true }, { id: 'b', title: 'B', order: 1, trackerUri: metWater.uri }],
  })
  ok(deriveGoalStatus(metWater, metEntries[metWater.uri]).met === true, 'the linked goal is met')
  ok(kept.keptOnDate(proj, [], day(0), NOW, { trackers: [metWater], entriesByTracker: metEntries }) === true, 'fixed: the linked step reads its goal')
  let noCtxKept
  const keptWarned = captureWarn(() => (noCtxKept = kept.keptOnDate(proj, [], day(0), NOW)))
  ok(noCtxKept === false, 'without the trackers it reads as before')
  ok(keptWarned.length === 1 && keptWarned[0].startsWith('kept.keptOnDate:'), `and warns that it needs them: ${keptWarned}`)
  ok(kept.keptOn([proj, metWater], metEntries, day(0), NOW).kept === 2, 'keptOn passes the trackers along')

  // ledgerRows, transposed to one row per tracker, in the spec's voice (DD1):
  // durations "1h 31m", "Done", "A note", hidden "Nothing" and "Still to come
  // tonight".
  const rows = kept.ledgerRows(trackers, entriesByTracker, { window: WEEK, now: NOW })
  ok(rows.length === trackers.length && rows.every((r) => r.cells.length === 7), 'one row per tracker, a cell per day')
  const days7 = kept.ledgerDays(trackers, entriesByTracker, { window: WEEK, now: NOW })
  ok(days7.length === 7 && days7[6].future && days7[6].text === '' && days7[5].today && /so far$/.test(days7[5].text), `the day columns: today "so far", nothing to come (${days7.map((x) => x.text).join(' | ')})`)
  ok(rows[0].cells[6].future && rows[0].cells[6].text === '' && !rows[0].cells[6].blank && rows[0].cells[6].mark === 'future', 'Sunday is a future cell')
  const readRow = rows.find((r) => r.trackerUri === reading.uri)
  ok(readRow.cells[5].text === '1h 31m' && readRow.cells[5].figure === '1h 31m', `a time cell sums the day in the spec voice: ${readRow.cells[5].text}`)
  ok(readRow.cells[5].sr === ', so far' && readRow.cells[5].aria.endsWith('1h 31m, so far'), `today's figure carries "so far": ${readRow.cells[5].aria}`)
  const runRow = rows.find((r) => r.trackerUri === run.uri)
  ok(runRow.cells[0].mark === 'nothing' && runRow.cells[0].sr === 'Nothing' && runRow.cells[0].aria === 'Mon 14, Run: Nothing', `an empty day says Nothing: ${runRow.cells[0].aria}`)
  ok(runRow.cells[5].mark === 'pending' && runRow.cells[5].blank && runRow.cells[5].sr === 'Still to come tonight', 'a blank today is still to come tonight')
  ok(runRow.cells[1].figure === '8.0' && runRow.cells[1].text === '8.0 km', `a figure prints bare on the tint and keeps its unit in words: ${runRow.cells[1].figure} / ${runRow.cells[1].text}`)
  const flossRow = rows.find((r) => r.trackerUri === floss.uri)
  ok(flossRow.cells[3].mark === 'done' && flossRow.cells[3].sr === 'Done' && flossRow.cells[4].mark === 'not-done' && flossRow.cells[4].sr === 'Not done', 'a yes is a check, a logged no says so')
  const gardenRow = rows.find((r) => r.trackerUri === garden.uri)
  ok(gardenRow.cells[2].mark === 'note' && gardenRow.cells[2].sr === 'A note', 'a note day is a note icon')
  const strengthRow = rows.find((r) => r.trackerUri === strength.uri)
  ok(strengthRow.cells[1].mark === 'done' && strengthRow.cells[1].text === 'Done, 2 rows', `a dataset day is a check: ${strengthRow.cells[1].text}`)
  ok(rows.every((r) => r.cells.every((c) => !/^\d+:\d\d$/.test(c.text) && c.aria.indexOf('nothing') < 0)), 'no clock-face durations, no lower-case nothing')

  // The "This week" column, pinned to the DD1 artboard: a week Mon 12 to
  // Sun 18 October 2026, seen on the Sunday evening.
  {
    const now = new Date(2026, 9, 18, 20, 12, 0, 0)
    const win = dates.weekWindow(now, now)
    const key = (i) => win.cols[i].key
    const mk = (substrate, rkey, value) => tracker(substrate, `dd1${rkey}`, value)
    const ents = (t, rows) => rows.map(([i, v]) => entry(t, { date: key(i), ...(typeof v === 'object' ? v : { value: v }) }))
    const daily = (target) => ({ type: 'reach', basis: 'value', aggregation: 'sum', targetValue: target, cadence: { frequency: 'daily' } })
    const water1 = mk('number', 'water', { name: 'Water', inputMethod: 'counter', scale: 0, goal: daily(8) })
    const stretch1 = mk('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle', scale: 0, goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } } })
    const mood1 = mk('number', 'mood', { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 } })
    const run1 = mk('number', 'run', { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, goal: { type: 'reach', aggregation: 'sum', targetValue: 200, cadence: { frequency: 'weekly' } } })
    const strength1 = mk('dataset', 'strength', { name: 'Strength', inputMethod: 'form', fields: [{ key: 'lift', type: 'text' }], goal: { type: 'reach', basis: 'count', aggregation: 'sum', targetValue: 3, cadence: { frequency: 'weekly' } } })
    const garden1 = mk('list', 'garden', { name: 'Garden log', inputMethod: 'note' })
    const meditate1 = mk('number', 'meditate', { name: 'Meditate', inputMethod: 'toggle', scale: 0, goal: { type: 'streak', cadence: { frequency: 'daily' } } })
    const weight1 = mk('number', 'weight', { name: 'Weight', inputMethod: 'value', unit: 'kg', scale: 1 })
    const reading1 = mk('time', 'reading', { name: 'Reading', inputMethod: 'clock' })
    const game1 = mk('game', 'darts', { name: 'Darts', inputMethod: 'scorecard' })
    // A linked step whose goal is met whatever the clock says (a latest reading).
    const done1 = mk('number', 'done', { name: 'Done', inputMethod: 'value', scale: 0, goal: { type: 'reach', aggregation: 'latest', targetValue: 1 } })
    const proj1 = mk('project', 'shed', { name: 'Shed', milestones: [{ id: 'a', title: 'A', done: true }, { id: 'b', title: 'B', trackerUri: done1.uri }, { id: 'c', title: 'C' }] })
    const byT = {
      [water1.uri]: ents(water1, [[0, 8], [1, 7], [2, 8], [3, 6], [4, 8], [5, 8], [6, 5]]),
      [stretch1.uri]: ents(stretch1, [[1, 1], [2, 1], [3, 1], [4, 1], [5, 1]]),
      [mood1.uri]: ents(mood1, [[0, 3], [1, 4], [2, 2], [3, 3], [4, 4], [5, 4]]),
      [run1.uri]: ents(run1, [[3, 80], [5, 61]]),
      [strength1.uri]: ents(strength1, [[0, { fields: [{ key: 'lift', text: 'Squat' }] }], [3, { fields: [{ key: 'lift', text: 'Bench' }] }]]),
      [garden1.uri]: ents(garden1, [[1, { value: 1, note: 'Beds' }], [3, { value: 1, note: 'Seeds' }]]),
      // Thirteen days in a row up to today.
      [meditate1.uri]: Array.from({ length: 13 }, (_, i) => {
        const d = new Date(now)
        d.setDate(d.getDate() - i)
        return entry(meditate1, { date: dates.dayKey(d), value: 1 })
      }),
      [weight1.uri]: ents(weight1, [[0, 718], [1, 719], [2, 717], [3, 716], [4, 716], [5, 715], [6, 714]]),
      [reading1.uri]: ents(reading1, [[0, 2400], [2, 3300], [3, 1800], [5, 4800], [6, 3960]]),
      [game1.uri]: ents(game1, [[2, { result: 'win' }], [4, { result: 'loss' }], [5, { result: 'draw' }]]),
      [done1.uri]: ents(done1, [[0, 1]]),
    }
    const all = [water1, stretch1, mood1, run1, strength1, garden1, meditate1, weight1, reading1, game1, proj1]
    const wk = kept.ledgerRows(all, byT, { window: win, now, ctx: { trackers: [...all, done1], entriesByTracker: byT } })
    const by = Object.fromEntries(wk.map((r) => [r.name, r]))
    const pins = [
      ['Water', '4 days at 8'],
      ['Stretch', '5-day streak'],
      ['Mood', 'Average 3.3'],
      ['Run', '14.1 of 20 km'],
      ['Strength', '2 of 3'],
      ['Garden log', '2 notes'],
      ['Meditate', '13-day streak'],
      ['Weight', '−0.4 kg'],
      ['Reading', '4h 31m'],
      ['Darts', '3 played · 1 won'],
      ['Shed', '2 of 3 steps'],
    ]
    for (const [name, want] of pins) ok(by[name].week === want, `This week, ${name}: "${by[name].week}" = "${want}"`)
    ok(by.Reading.cells.map((c) => c.figure).join('|') === '40m||55m|30m||1h 20m|1h 06m', `time cells as DD1 draws them: ${by.Reading.cells.map((c) => c.figure).join('|')}`)
    ok(by.Water.cells[6].figure === '5' && by.Water.cells[6].sr === ', so far', 'today keeps "so far" on its figure')
    ok(by.Stretch.cells[0].sr === 'Nothing' && by.Stretch.cells[6].sr === 'Still to come tonight', 'Nothing, and still to come tonight')
    ok(by.Mood.cells[0].figure === '3' && by['Garden log'].cells[1].sr === 'A note' && by.Strength.cells[0].sr === 'Done', 'a rating figure, a note and a check')
    let noCtx
    const weekWarned = captureWarn(() => (noCtx = kept.weekSummary(proj1, [], { window: win, now })))
    ok(noCtx === '1 of 3 steps' && weekWarned.length === 1, `without the trackers a linked step reads not done, with a warning: ${noCtx}`)
    // Smaller rules.
    const wsum = (t, list) => kept.weekSummary(t, list, { window: win, now })
    ok(wsum(garden1, []) === 'No notes' && wsum(weight1, []) === '' && wsum(reading1, []) === '', 'an empty week: no notes, else nothing to say')
    ok(wsum(weight1, ents(weight1, [[2, 712]])) === '71.2 kg' && wsum(weight1, ents(weight1, [[1, 712], [3, 712]])) === 'No change' && wsum(weight1, ents(weight1, [[1, 700], [3, 712]])) === '+1.2 kg', 'a measurement: one reading, no change, a rise')
    ok(wsum(water1, []) === 'No days at 8', 'a daily target with nothing kept')
    const stretchCold = wsum(stretch1, ents(stretch1, [[1, 1], [3, 1]]))
    ok(stretchCold === '2 of 7 days', `a broken streak counts its days: ${stretchCold}`)
    const timeWeek = mk('time', 'tw', { name: 'TW', inputMethod: 'clock', goal: { type: 'reach', aggregation: 'sum', targetValue: 10800, cadence: { frequency: 'weekly' } } })
    ok(wsum(timeWeek, ents(timeWeek, [[1, 3960], [2, 3600]])) === '2h 06m of 3h', 'a weekly time sum')
    const counter = mk('number', 'cups', { name: 'Cups', inputMethod: 'counter', unit: 'cups', scale: 0 })
    ok(wsum(counter, ents(counter, [[1, 2], [2, 3]])) === '5 cups', 'an amount without a goal sums')
    ok(wsum(coffee, ents(coffee, [[1, 1], [2, 3]])) === '6 of 7 days', `any other goal counts its kept days: ${wsum(coffee, ents(coffee, [[1, 1], [2, 3]]))}`)
    const dsNoGoal = mk('dataset', 'dsn', { name: 'DS', inputMethod: 'form', fields: [] })
    ok(wsum(dsNoGoal, ents(dsNoGoal, [[1, {}], [1, {}], [3, {}]])) === '2 sessions', 'a dataset without a count goal reads sessions')
    ok(kept.ledgerDays(all, byT, { window: win, now })[6].text.endsWith('so far') && kept.ledgerDays(all, byT, { window: win, now })[0].text.includes(' of '), 'the day counts read "N of M" and today "N so far"')
  }
})

/* ==========================================================================
   5. readings.js ⇐ timeline.js, homeView.js, soloView.js, profileView.js
   ========================================================================== */

group('readings', () => {
  // Every reader gets the trackers, so a project counts its linked steps (the
  // data-map §7.1 fix; the legacy readers counted hand-ticked steps only).
  const CTX = { trackers, entriesByTracker }
  const waterMet = deriveGoalStatus(water, eOf(water)).met === true
  const steps = `${waterMet ? 3 : 2} of 4`
  for (const t of trackers) {
    const fresh = readings.trackerReading(t, eOf(t), NOW, CTX)
    ok(noEmDash(fresh) && !/\bwk\b|\bsess\b/.test(fresh), `trackerReading(${t.value.name}) has no Multitrack words: ${fresh}`)
  }
  const pins = [
    [reading, '2h 06m this week'],
    [garden, '2 notes this week'],
    [strength, '2 sessions this week'],
    [darts, '3 played · 1 won'],
    [kitchen, `${steps} steps`],
    [water, '3 of 8 today'],
    [floss, '1 of 1 done today'],
    [mood, 'good · 4'],
    [posts, '4 today · auto'],
    [weight, '71.2 kg this week'],
    [sleep, '6.2 h today'],
  ]
  for (const [t, want] of pins) ok(readings.trackerReading(t, eOf(t), NOW, CTX) === want, `trackerReading(${t.value.name}) → ${want}: ${readings.trackerReading(t, eOf(t), NOW, CTX)}`)
  // Without the trackers: the legacy count, and a warning per reader.
  let bare
  const readWarned = captureWarn(() => {
    bare = [readings.trackerReading(kitchen, [], NOW), readings.runningTotal(kitchen, [], day(0), NOW).text, readings.soloFigure(kitchen, [], NOW, 0).fig]
  })
  ok(same(bare, ['2 of 4 steps', '2 of 4 steps', '2 of 4']), `without the trackers a linked step reads not done: ${JSON.stringify(bare)}`)
  ok(readWarned.length === 3 && ['readings.trackerReading', 'readings.runningTotal', 'readings.soloFigure'].every((w, i) => readWarned[i].startsWith(w)), `each reader warns once: ${readWarned.join(' / ')}`)
  const fullStep = tracker('project', 'all-linked', { name: 'All linked', milestones: [{ id: 'a', title: 'A', trackerUri: water.uri }] })
  if (waterMet) ok(readings.soloFigure(fullStep, [], NOW, 0, CTX).fig === '1 of 1', 'a project of linked steps reads complete when their goals are')
  ok(readings.trackerReading(mood, [], NOW) === 'Not rated today', 'an unrated day says so')
  // A yes/no with nothing answered reads out of what its streak asks, never "0 of 0".
  const flossOpen = tracker('number', 'floss-open', { name: 'Floss open', inputMethod: 'toggle', scale: 0 })
  ok(readings.trackerReading(floss, [], NOW) === '0 of 1 done today', `a streak with nothing today: ${readings.trackerReading(floss, [], NOW)}`)
  ok(readings.trackerReading(flossOpen, [], NOW) === 'Not done yet today', `no goal and nothing today: ${readings.trackerReading(flossOpen, [], NOW)}`)
  ok(readings.trackerReading(oldOne, [], NOW) === '0 this week', 'an empty amount reads 0 this week')

  for (const t of trackers) {
    for (const c of WEEK.cols.slice(0, 6)) {
      const nt = readings.runningTotal(t, eOf(t), c.key, NOW, CTX)
      if (t.substrate === 'project') ok(nt.text === `${steps} steps`, `runningTotal(${t.value.name}) counts the linked step: ${nt.text}`)
      ok(noEmDash(nt.text), 'runningTotal has no em dash')
    }
  }
  ok(readings.runningTotal(water, eOf(water), day(0), NOW).text === '3 of 8 today', 'a daily total today')
  ok(readings.runningTotal(water, eOf(water), day(-2), NOW).text === '8 of 8 that day', 'a daily total on an earlier day')
  ok(readings.runningTotal(run, eOf(run), day(-2), NOW).text === '14.1 of 20 this week', 'a weekly total this week')
  ok(readings.runningTotal(run, eOf(run), day(-9), NOW).text === '7.5 of 20 that week', 'a weekly total last week')
  ok(readings.runningTotal(strength, eOf(strength), day(-2), NOW).text === '2 rows that day', 'dataset totals count rows')
  ok(readings.runningTotal(reading, eOf(reading), day(0), NOW).text === '1h 31m today', 'a time total today')
  ok(readings.runningTotal(water, eOf(water), day(0), NOW).cadence === 'day' && readings.runningTotal(run, eOf(run), day(0), NOW).cadence === 'week', 'cadence words')

  ok(readings.entryText(reading, { substrate: 'time', value: 3960 }) === '1h 06m', 'a session reads as a duration')

  ok(same(readings.soloFigure(reading, eOf(reading), NOW, 0), { fig: '1h 31m', sub: 'today' }), 'a time head reads 1h 31m today')

  ok(readings.figureFor(floss, eOf(floss)[0]) === 'Done' && readings.figureFor(floss, eOf(floss)[1]) === 'Not done', 'figureFor a yes or no')
  ok(readings.figureFor(mood, eOf(mood)[1]) === 'good · 4' && readings.figureFor(run, eOf(run)[2]) === '8.0 km', 'figureFor a rating and an amount')

  ok(readings.quickInputFor({ ...weight, value: { ...weight.value, inputMethod: 'timer' } }) === 'value', 'the retired timer input reads as an amount')
  ok(readings.quickInputFor(null) === null, 'quickInputFor(null)')

  ok(readings.fmtReal(null) === '' && readings.fmtReal('x') === '', 'fmtReal of nothing')

  ok(readings.itemReading(null) === '', 'itemReading(null)')
})

/* ==========================================================================
   6. trackers.js, folders.js ⇐ homeView.js, FolderSheet.jsx
   ========================================================================== */

group('trackers and folders', () => {
  const challengeUri = `at://did:plc:test/${C.challenge}/c1`
  const fold = [
    { uri: 'at://did:plc:test/app.ethogram.folder/f1', value: { name: 'Health', members: [water.uri, floss.uri, oldOne.uri, challengeUri] } },
    { uri: 'at://did:plc:test/app.ethogram.folder/f2', value: { name: 'Empty', members: [] } },
    { uri: 'at://did:plc:test/app.ethogram.folder/f3', value: { name: 'Gone', members: ['at://did:plc:test/app.ethogram.number/nope'] } },
    { uri: 'at://did:plc:test/app.ethogram.folder/f4', value: { members: [reading.uri, water.uri] } },
  ]
  const g = trackersM.groupTracks(trackers, fold)
  ok(g[0].name === 'Health' && g[0].tracks.length === 2 && g[g.length - 1].name === 'Everything else', 'folders first, then everything else')
  ok(!g.some((x) => x.tracks.some((t) => t.value.archivedAt)), 'archived trackers are not grouped')
  ok(trackersM.archivedTracks(trackers)[0] === oldOne, 'most recently archived first')
  ok(same(['', 'gar', 'greenhouse beds', 'GARDEN', 'zzz', '  '].map((q) => trackersM.matchesQuery(garden, q)), [true, true, true, true, false, true]), 'matchesQuery: name or description, any case, words in any order; blank matches all')
  ok(same(trackersM.folderWords([]), []), 'no folders, no filter')
  // The descriptor fix: a group space's folder is never a tracker folder, members or not.
  const descriptor = { uri: 'at:space/did:plc:auth/app.ethogram.space.group/3kx/did:plc:test/app.ethogram.folder/d1', space: 'at:space/did:plc:auth/app.ethogram.space.group/3kx', value: { name: 'Run crew', members: [water.uri] } }
  ok(trackersM.folderWords([descriptor]).length === 0, 'fixed: a descriptor never shows')
  ok(trackersM.isSpaceDescriptor(descriptor) && trackersM.isSpaceDescriptor({ uri: descriptor.uri, value: {} }) && !trackersM.isSpaceDescriptor(fold[0]), 'isSpaceDescriptor')
  ok(trackersM.groupTracks(trackers, [descriptor])[0].name === null, 'a descriptor does not group trackers')

  // Folder editing: challenge URIs survive, hidden members keep their slots.
  ok(same(folders.seedMembers(fold[0], trackers), [water.uri, floss.uri, oldOne.uri, challengeUri]), 'seedMembers keeps archived trackers and challenges')
  ok(same(folders.seedMembers(fold[2], trackers), []), 'seedMembers drops trackers that are gone')
  ok(folders.isChallengeUri(challengeUri) && !folders.isChallengeUri(water.uri), 'isChallengeUri')
  const cands = folders.folderCandidates(trackers, fold[0])
  ok(cands.length === live.length && !cands.includes(oldOne), 'candidates are the live trackers in the same repo')
  const spaceT = tracker('number', 'sp', { name: 'Secret', inputMethod: 'value' }, { space: descriptor.space })
  ok(!folders.folderCandidates([...trackers, spaceT], null).includes(spaceT), 'a public folder never lists a space tracker')
  const members = [water.uri, oldOne.uri, floss.uri, challengeUri, run.uri]
  const shown = (u) => cands.some((t) => t.uri === u)
  ok(same(folders.shownMembers(members, cands).map((t) => t.value.name), ['Water', 'Floss', 'Run']), 'shownMembers draws what it can')
  ok(same(folders.moveMember(members, 0, 2, shown), [floss.uri, oldOne.uri, run.uri, challengeUri, water.uri]), 'a move keeps hidden slots')
  ok(same(folders.moveMember(members, 2, 0, shown), [run.uri, oldOne.uri, water.uri, challengeUri, floss.uri]), 'a move up keeps hidden slots')
  ok(folders.moveMember(members, 0, 9, shown) === members && folders.moveMember(members, 1, 1, shown) === members, 'an out-of-range move changes nothing')
  ok(same(folders.setMember([water.uri], run.uri, true), [water.uri, run.uri]) && same(folders.setMember([water.uri], water.uri, false), []), 'setMember')
  const m0 = [water.uri]
  ok(folders.setMember(m0, water.uri, true) === m0, 'adding a member already there changes nothing')
  ok(same(folders.outsideMembers([water.uri], cands).length, cands.length - 1), 'outsideMembers')
})

/* ==========================================================================
   7. trackerSettings.js ⇐ trackSettingsView.js
   ========================================================================== */

group('tracker settings', () => {
  const goals = trackers.map((t) => t.value.goal).filter(Boolean)
  const variants = [
    null,
    undefined,
    {},
    { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' },
    { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current', direction: 'increase', basis: 'value', cadence: { frequency: 'weekly' } },
    { scope: 'current', period: 'week', aggregation: 'sum', targetValue: 200, type: 'reach' },
    { type: 'reach', targetValue: 201, aggregation: 'sum', period: 'week', scope: 'current' },
    { type: 'streak', cadence: { frequency: 'daily' } },
    { type: 'streak', cadence: { frequency: 'weekly' } },
    { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } },
    { type: 'reach', targetValue: 5, scope: 'overall' },
    { type: 'reach', targetValue: 5, undefinedKey: undefined },
    ...goals,
  ]
  ok(settings.goalEquals(variants[3], variants[4]) && settings.goalEquals(variants[3], variants[5]) && !settings.goalEquals(variants[3], variants[6]), 'goalEquals ignores what the engine ignores')

  ok(settings.fieldTypeWord({ type: 'toggle' }) === 'Yes or no' && settings.fieldTypeWord({ type: 'text' }) === 'Text' && settings.fieldTypeWord(null) === 'Number', 'fieldTypeWord in sentence case')
  ok(settings.rollupDetail(strength.value.rollups[0], strength.value.fields) === 'Reps × Weight', 'rollupDetail reads in names and signs')

  const unlisted = { ...garden, value: { ...garden.value, visibility: 'unlisted' } }
  ok(settings.settingsSummary(unlisted, []).endsWith('nothing logged yet · off your profile'), 'an unlisted tracker is off your profile')
  ok(settings.visibilityWords({ space: 'at://x', value: { visibility: 'public' } }) === 'a private space', 'a space tracker is in a private space')
  ok(settings.lockNote(71) === 'Fixed once you log: 71 entries already use it. Duplicate the tracker to start fresh.', 'lockNote')
  ok(settings.lockNote(1).includes('1 entry already'), 'lockNote counts one entry')

  const cr = settings.categoryRows(reading, eOf(reading), NOW)
  ok(cr.uncategorised === 1 && cr.uncategorisedSeconds === 3960 && cr.weekTotal === 7560, 'uncategorised sessions are counted apart')
  ok(!('tint' in cr.rows[0]), 'categoryRows carries no tint')

  const cl = settings.configLine(kitchen, [], 'project', null, { trackers, entriesByTracker })
  const waterMet = deriveGoalStatus(water, eOf(water)).met === true
  ok(same(cl.status, [`${waterMet ? 3 : 2} of 4 done`]), `configLine counts a met linked step: ${cl.status}`)
  ok(same(settings.configLine(run, eOf(run), 'number', 'value'), { config: ['Number', 'Value', 'km'], status: [] }), 'configLine for an amount')
  ok(same(settings.configLine(reading, [], 'time', 'clock').config, ['Time', 'Clock', '3 categories']), 'configLine for a clock')
})

/* ==========================================================================
   8. goalText.js ⇐ mt/spec.js, soloView.js, trackSettingsView.js
   ========================================================================== */

group('goal words', () => {
  // A deadline: the legacy line sliced the UTC date; the new one reads the local day.
  const deadline = new Date(2026, 9, 31).toISOString()
  ok(goalText.goalLine({ type: 'reach', targetValue: 5, deadline }, 0) === 'reach 5 by 2026-10-31', 'goalLine writes the local deadline day')
  // A time goal is written in the spec's duration voice, and still reads back.
  ok(goalText.goalLine(reading.value.goal, 0, 'time') === 'reach 30m sum', `goalLine for a time goal: ${goalText.goalLine(reading.value.goal, 0, 'time')}`)
  ok(goalText.goalLine({ type: 'limit', targetValue: 8100, cadence: { frequency: 'daily' } }, 0, 'time') === 'limit 2h 15m daily', 'goalLine for a time limit')
  for (const secs of [1800, 3600, 3960, 8100, 36000]) {
    const gl = { type: 'reach', targetValue: secs, aggregation: 'sum', period: 'week', scope: 'current' }
    const text = `name: T\nsubstrate: time\ngoal: ${goalText.goalLine(gl, 0, 'time')}`
    ok(spec.parseSpec(text).value.goal.targetValue === secs, `a ${secs}s time goal round-trips`)
  }

  ok(goalText.goalClause(reading) === 'goal 30m a day', 'a time goal clause')
  ok(goalText.goalClause(run) === 'goal 20 km a week', 'a weekly sum clause')
  ok(goalText.goalClause({ ...floss, value: { ...floss.value, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } } }) === 'goal 3 times a week', 'a streak clause in words')
  ok(goalText.goalClause(coffee) === 'goal under 2 a day' && goalText.goalClause(sleep) === 'goal 7 h to 9 h', 'limit and range clauses')

  ok(goalText.specLine(reading, { now: NOW }) === 'Time · a timer · goal 30m a day', 'specLine for a clock')
  ok(goalText.specLine(meals, { now: NOW }) === 'List · pick a word · Pasta, Curry, Soup and 2 more', 'specLine for a choice list')
  ok(goalText.specLine(run, { goal: false }) === 'Number · an amount · km', 'specLine without the goal')
  ok(goalText.specLine(null) === '', 'specLine(null)')

  ok(goalText.runOut('', NOW) === '' && goalText.runOut('x', NOW) === '', 'runOut of nothing')

  const wordCases = [
    [run, undefined],
    [run, null],
    [run, { type: 'reach', aggregation: 'sum', period: 'week', targetValue: 200 }],
    [run, { type: 'reach', aggregation: 'latest', targetValue: 650, direction: 'decrease', deadline }],
    [water, undefined],
    [floss, undefined],
    [floss, { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3, rate: 80 } }],
    [sleep, undefined],
    [coffee, undefined],
    [reading, undefined],
    [reading, { type: 'limit', targetValue: 7200, cadence: { frequency: 'daily' } }],
    [strength, { type: 'reach', basis: 'field', key: 'weight', targetValue: 1000 }],
    [garden, { type: 'reach', basis: 'count', targetValue: 10, period: 'month' }],
  ]
  for (const [t, gl] of wordCases) {
    const nw = goalText.goalWords(t, gl)
    ok(noEmDash(nw), `goalWords has no em dash: ${nw}`)
  }
  ok(goalText.goalWords(run, null) === 'No goal, just a record', 'no goal')
  ok(goalText.goalWords(run, { type: 'reach', aggregation: 'sum', period: 'week', targetValue: 200 }) === 'Reach 20 km · in total · every week', 'a reach in words')
  ok(goalText.goalWords(floss, { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3, rate: 80 } }) === 'Streak · 3 times a week · 80% forgiving', 'a streak in words')
  ok(goalText.goalWords(reading, { type: 'limit', targetValue: 7200, cadence: { frequency: 'daily' } }) === 'Under 2h a day', 'a time limit in words')
  const dlWords = goalText.goalWords(run, { type: 'reach', aggregation: 'latest', targetValue: 650, direction: 'decrease', deadline }, { now: NOW })
  ok(dlWords === `Down to 65 km · latest · by ${dates.shortDate('2026-10-31')}`, `a deadline reads as the local date: ${dlWords}`)
})

/* ==========================================================================
   9. goalForm.js ⇐ GoalParamsForm.jsx, GoalPicker.jsx, GoalFieldBinding.jsx
   ========================================================================== */

group('goal form', () => {
  const ctxN = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 1 }
  const f0 = goalForm.goalFormFrom(null, ctxN)
  ok(f0.targetValue === '' && f0.aggregation === 'latest' && f0.sumPeriod === 'all' && f0.direction === 'increase' && f0.deadline === '', 'a fresh reach form')
  ok(same(goalForm.goalFromForm({ ...f0, targetValue: '20', aggregation: 'sum', sumPeriod: 'week' }, ctxN), { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current' }), 'a weekly sum: scaled target, period and scope')
  ok(same(goalForm.goalFromForm({ ...f0, targetValue: '20', aggregation: 'sum', sumPeriod: 'all' }, ctxN), { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 200 }), 'all time leaves period and scope off')
  ok(same(goalForm.goalFromForm({ ...f0, targetValue: '5.5', aggregation: 'mean', period: 'rolling', rollingWindowDays: '0' }, ctxN), { type: 'reach', aggregation: 'mean', direction: 'increase', targetValue: 55, scope: 'current', period: 'rolling', rollingWindowDays: 7 }), 'a rolling mean defaults to 7 days')
  ok(goalForm.goalFromForm({ ...f0, targetValue: '80', startValue: '95.5', direction: 'decrease' }, ctxN).startValue === 955, 'a start value is scaled')
  ok(!('startValue' in goalForm.goalFromForm({ ...f0, targetValue: '80', startValue: '' }, ctxN)), 'a blank start value is left off')
  const dl = goalForm.goalFromForm({ ...f0, targetValue: '1', deadline: '2026-10-31' }, ctxN).deadline
  ok(dl === '2026-10-31T12:00:00.000Z', 'a deadline is its day at noon UTC (the same day in every zone)')
  ok(!('deadline' in goalForm.goalFromForm({ ...f0, targetValue: '1', deadline: '31/10/2026' }, ctxN)), 'a deadline that is not a date is left off')

  const ctxT = { type: 'reach', substrate: 'time', inputMethod: 'clock', scale: 0 }
  const ft = goalForm.goalFormFrom(reading.value.goal, ctxT)
  ok(ft.targetHours === '0' && ft.targetMinutes === '30', 'a time target reads as hours and minutes')
  ok(goalForm.goalFromForm({ ...ft, targetHours: '2', targetMinutes: '15' }, ctxT).targetValue === 8100, 'hours and minutes store as seconds')
  ok(goalForm.goalFromForm({ ...ft, targetHours: '1', targetMinutes: '6' }, { ...ctxT, type: 'limit' }).targetValue === 3960, 'a time limit too')
  ok(goalForm.goalFormDuration({ targetHours: '1', targetMinutes: '6' }) === 'That is 1h 06m.', 'the duration in words')

  const ctxS = { type: 'streak', substrate: 'number', inputMethod: 'toggle', scale: 0 }
  ok(same(goalForm.goalFromForm(goalForm.goalFormFrom(null, ctxS), ctxS), { type: 'streak', cadence: { frequency: 'daily' } }), 'a fresh streak is daily')
  ok(same(goalForm.goalFromForm({ frequency: 'weekly', timesPerPeriod: '3', rate: '150' }, ctxS), { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3, rate: 100 } }), 'times and a clamped forgiving rate')
  ok(same(goalForm.goalFromForm({ frequency: 'daily', timesPerPeriod: '0', rate: '-5' }, ctxS), { type: 'streak', cadence: { frequency: 'daily' } }), 'defaults are not written')

  const ctxL = { type: 'limit', substrate: 'number', inputMethod: 'counter', scale: 0 }
  ok(same(goalForm.goalFromForm({ ...goalForm.goalFormFrom(null, ctxL), targetValue: '2' }, ctxL), { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } }), 'a daily limit')
  const ctxR = { type: 'range', substrate: 'number', inputMethod: 'rating', scale: 0, bounds: { min: 1, max: 5 } }
  const fr = goalForm.goalFormFrom(null, ctxR)
  ok(fr.min === '1' && fr.max === '5', 'a rating range starts at its bounds')
  ok(goalForm.goalFormFrom(null, { ...ctxR, type: 'reach' }).targetValue === '5' && goalForm.goalFormFrom(null, { ...ctxR, type: 'reach' }).aggregation === 'mean', 'a rating reach starts at its top, averaged')
  ok(same(goalForm.goalFromForm({ min: '6.5', max: '9' }, { type: 'range', substrate: 'number', inputMethod: 'value', scale: 1 }), { type: 'range', min: 65, max: 90 }), 'a range is scaled')

  const ctxC = { type: 'reach', substrate: 'list', inputMethod: 'note', scale: 0 }
  ok(same(goalForm.goalFromForm({ targetValue: '12.7' }, ctxC), { type: 'reach', basis: 'count', targetValue: 12 }), 'a list reach counts entries')
  const ctxD = { type: 'reach', substrate: 'dataset', inputMethod: 'form', scale: 1, basis: 'field', bindKey: 'weight' }
  ok(same(goalForm.goalFromForm({ targetValue: '100', aggregation: 'latest' }, ctxD), { type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', direction: 'increase', targetValue: 1000 }), 'a bound dataset reach')

  // Round trips: a stored goal through the form comes back the same goal.
  const trips = [
    [run.value.goal, { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 1 }],
    [{ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current' }, ctxN],
    [{ type: 'reach', aggregation: 'mean', direction: 'decrease', targetValue: 55, period: 'month', scope: 'overall' }, ctxN],
    [{ type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 30, deadline: dl, startValue: 10 }, ctxN],
    [reading.value.goal, ctxT],
    [{ type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3, rate: 80 } }, ctxS],
    [coffee.value.goal, ctxL],
    [{ type: 'range', min: 2, max: 4 }, { ...ctxR, type: 'range' }],
    [{ type: 'reach', basis: 'count', targetValue: 12 }, ctxC],
  ]
  for (const [gl, ctx] of trips) {
    const back = goalForm.goalFromForm(goalForm.goalFormFrom(gl, ctx), ctx)
    ok(settings.goalEquals(back, gl), `round trip ${JSON.stringify(gl)} → ${JSON.stringify(back)}`)
  }
  ok(goalForm.goalFormFrom(run.value.goal, { ...ctxN, type: 'streak' }).frequency === 'daily', 'a goal of another kind starts the form fresh')

  ok(same(goalForm.reachAggFor('number', 'rating'), ['latest', 'mean']) && same(goalForm.reachAggFor('list', 'note'), ['count']) && same(goalForm.reachAggFor('number', 'x'), ['latest', 'sum', 'mean']), 'reachAggFor')
  ok(goalForm.defaultAgg('number', 'rating', { min: 1, max: 5 }) === 'mean' && goalForm.defaultAgg('number', 'value') === 'latest' && goalForm.defaultAgg('time', 'clock') === 'sum', 'defaultAgg')
  ok(same(goalForm.goalKindsFor('project'), []) && goalForm.goalKindsFor('list', 'note').join() === 'none,streak,reach', 'goalKindsFor')

  const fields = strength.value.fields
  ok(same(goalForm.resolveBinding({ basis: 'field', key: 'weight' }, fields), { basis: 'field', key: 'weight', scale: 1, unit: 'kg' }), 'resolveBinding for a field')
  ok(same(goalForm.resolveBinding({ basis: 'count' }), { basis: 'count', key: null, scale: 0, unit: 'rows' }) && goalForm.resolveBinding({}) === null, 'resolveBinding for a count and nothing')
  const opts = goalForm.bindingOptions([...fields, { key: 'ok', label: 'OK', type: 'toggle' }], strength.value.rollups, 'reach')
  ok(same(opts.map((o) => o.id), ['count::', 'field:reps', 'field:weight', 'field:ok', 'rollup:volume']), 'bindingOptions for a reach')
  ok(goalForm.bindingOptions(fields, [], 'limit')[0].id === 'field:reps', 'a limit binds no row count')
  ok(goalForm.bindingId({ basis: 'count' }) === 'count::' && goalForm.bindingId({ basis: 'rollup', key: 'volume' }) === 'rollup:volume' && goalForm.bindingId(null) === '', 'bindingId')
  const gc = goalForm.goalContext({ type: 'reach', substrate: 'dataset', inputMethod: 'form', scale: 3, binding: { basis: 'field', key: 'weight', scale: 1, unit: 'kg' } })
  ok(gc.needsBinding && gc.scale === 1 && gc.unit === 'kg' && gc.basis === 'field' && gc.bindKey === 'weight', 'goalContext reads the binding')
  const gr = goalForm.goalContext({ type: 'reach', substrate: 'number', inputMethod: 'rating', scale: 0, unit: '', rating: { min: 1, max: 5 } })
  ok(same(gr.bounds, { min: 1, max: 5 }) && !gr.needsBinding, 'goalContext bounds a rating')
  ok(goalForm.goalContext({ type: 'streak', substrate: 'dataset', inputMethod: 'form' }).needsBinding === false, 'a dataset streak binds nothing')
  ok(goalForm.goalFormSignature(gc) === 'reach|field|weight|1', 'the re-init signature')
  ok(same(goalForm.goalTargetSpan({ targetValue: '20' }, ctxN), { min: 0, max: 400 }) && same(goalForm.goalTargetSpan({ targetValue: '' }, ctxC), { min: 0, max: 100 }), 'goalTargetSpan')
  ok(same(goalForm.goalTargetSpan({ targetValue: '3' }, ctxR), { min: 1, max: 5 }), 'a rating spans its bounds')
  ok(goalForm.goalFormPace({ targetValue: '20', aggregation: 'sum', sumPeriod: 'week' }, { ...ctxN, unit: 'km' }) === 'That is 2.9 km a day.', 'goalFormPace')
  const posts = { ...ctxN, unit: 'posts', spec: { substrate: 'number', unit: 'posts', connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  const pace = (n, ctx) => goalForm.goalFormPace({ targetValue: n, aggregation: 'sum', sumPeriod: 'week' }, ctx)
  ok(pace('7', posts) === 'That is 1 post a day.' && pace('14', posts) === 'That is 2 posts a day.' && pace('7', { ...posts, spec: null }) === 'That is 1 posts a day.', `one of what a source counts (${pace('7', posts)})`)
  ok(goalForm.goalFormPace({ targetValue: '20', aggregation: 'sum', sumPeriod: 'all' }, ctxN) === '', 'no pace for all time')
  // A record's own word is never read off the table's prototype.
  const odd = ['toString', 'constructor', '__proto__', 'hasOwnProperty']
  ok(odd.every((sumPeriod) => goalForm.goalFormPace({ targetValue: '20', aggregation: 'sum', sumPeriod }, ctxN) === goalForm.goalFormPace({ targetValue: '20', aggregation: 'sum', sumPeriod: 'fortnight' }, ctxN)), 'an odd period reads as any unknown one')
  const said = (frequency) => {
    const t = { ...floss, value: { ...floss.value, goal: { type: 'streak', cadence: { frequency } } } }
    const lim = { ...coffee, value: { ...coffee.value, goal: { type: 'limit', targetValue: 2, cadence: { frequency } } } }
    const sum = { ...run, value: { ...run.value, goal: { type: 'reach', aggregation: 'sum', targetValue: 200, scope: 'current', period: frequency } } }
    return [goalText.goalClause(t), goalText.goalClause(lim), goalText.goalClause(sum), goalText.goalWords(t), goalText.goalWords(sum), deriveGoalStatus(t, [], { now: NOW }).label, goalLineFor(t.value.goal, { substrate: 'number' }), goalLineFor(sum.value.goal, { substrate: 'number', unit: 'km', scale: 1 })]
  }
  ok(odd.every((f) => same(said(f), said('fortnight'))), `an odd cadence too: ${JSON.stringify(said('toString'))}`)
  ok(goalForm.GOAL_KIND_WORDS.streak.long === 'Do it often' && goalForm.GOAL_KIND_WORDS.none.blurb === 'Just keep a record', 'kind labels follow D9')
})

/* ==========================================================================
   10. dataset.js ⇐ soloBodyView.js, the schema editors, StructuredDetail.jsx
   ========================================================================== */

group('dataset', () => {
  const fields = strength.value.fields
  const rows = eOf(strength)
  const drafts = [
    { lift: ' Squat ', reps: '5', weight: '82.5', ok: true, kind: 'a', mins: '' },
    { lift: '', reps: 'x', weight: '', ok: false, kind: '', mins: '12' },
    {},
  ]
  ok(same(dataset.draftToFields(fields, drafts[0]), [{ key: 'lift', text: 'Squat' }, { key: 'reps', value: 5 }, { key: 'weight', value: 825 }]), 'a row writes fields and no value')
  ok(!('value' in Object.fromEntries(dataset.draftToFields(fields, drafts[0]).map((f) => [f.key, 1]))), 'no top-level value')
  // Added: the required-field check.
  ok(same(dataset.missingRequired(fields, { lift: 'Chin-up', reps: '8', weight: '' }), [{ key: 'weight', label: 'Weight' }]), 'a required field left empty is named')
  ok(same(dataset.missingRequired(fields, drafts[0]), []), 'a complete row is fine')
  ok(same(dataset.missingRequired([{ key: 't', label: 'T', type: 'toggle', required: true }], {}), []), 'a yes or no always has an answer')
  // A figure no record can hold (atproto has only whole numbers, safe ones).
  for (const big of ['1e400', '-1e400', 'Infinity', '1e30', '9007199254740992']) {
    const d = { ...drafts[0], weight: big }
    ok(same(dataset.draftToFields(fields, d), [{ key: 'lift', text: 'Squat' }, { key: 'reps', value: 5 }]), `${big} is never written, as null or as a figure the host refuses`)
    ok(same(dataset.missingRequired(fields, d), [{ key: 'weight', label: 'Weight' }]), `…and the column is named, so the save is refused (${big})`)
  }
  const load = { uri: 'at://me/d/load', value: { fields: [{ key: 'load', label: 'Load', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }] } }
  const loads = load.value.fields
  ok(same(dataset.draftToFields(loads, { load: '1e30' }, { tracker: load }), []), 'the same for a measured column')
  ok(same(dataset.missingRequired(loads, { load: '1e30' }, { tracker: load }), [{ key: 'load', label: 'Load' }]), '…named though it isn’t required: a typed figure is never dropped without a word')
  ok(same(dataset.unheldFigures(fields, { weight: '1e400' }), [{ key: 'weight', label: 'Weight' }]), 'a row holding only such a figure is not a blank one')
  // Words no figure is read from ("5 km", "1.234,5" to a reader in English) are typed too.
  const unread = (reps, locale) => [dataset.draftToFields(fields, { ...drafts[0], reps }, { locale }).length, dataset.missingRequired(fields, { ...drafts[0], reps }, { locale }).map((m) => m.key)]
  for (const typed of ['5 km', '1.234,5', '1 500', 'x', '-', '12,34,56']) ok(same(unread(typed, 'en-US'), [2, ['reps']]), `"${typed}" doesn’t read: the column is named, never left out without a word`)
  ok(same([unread('1.234,5', 'de-DE'), unread('1 500', 'fr-FR')], [[3, []], [3, []]]), 'to a reader who writes it so, it is a figure')
  ok(same(dataset.unheldFigures(loads, { load: '5 km' }, { tracker: load }), [{ key: 'load', label: 'Load' }]), 'a measured column’s the same')
  ok(same([dataset.unheldFigures(fields, drafts[0]), dataset.unheldFigures(fields, drafts[1]), dataset.unheldFigures(fields, { lift: '1e400' }), dataset.unheldFigures(loads, { load: ' ' }, { tracker: load })], [[], [{ key: 'reps', label: 'Reps' }], [], []]), 'words in their own column and nothing typed aren’t')
  // What is there and can't be read was asked for as if it were empty.
  const needs = (d, noun) => dataset.rowNeeds(dataset.missingRequired(fields, d), dataset.unheldFigures(fields, d), noun)
  ok(same([needs({ ...drafts[0], weight: '' }), needs({ ...drafts[0], weight: 'lots' }), needs({ ...drafts[0], reps: 'x', weight: '1e400' }, 'run'), needs({ ...drafts[0], weight: ' ', reps: '5 kg' }, 'run'), needs(drafts[0])], ['Fill in Weight to log this row.', 'Weight needs a number, like 12 or 7.5.', 'Reps and Weight need a number, like 12 or 7.5.', 'Fill in Weight to log this run. Reps needs a number, like 12 or 7.5.', '']), 'an empty column is to fill in, a figure that is there and can’t be read has words of its own')
  ok(same(dataset.draftToFields(fields, { weight: '900719925474099.1' }), [{ key: 'weight', value: 9007199254740991 }]), 'the largest one a record holds is kept')

  const keys = fields.map((f) => f.key)
  const exprs = [{ key: 'v', expr: 'reps * weight' }, { key: 'bad', expr: 'reps *' }, { key: 'x', expr: 'nope + 1' }, { key: 'n', expr: '-(reps + 2) / 2' }]
  const na = dataset.rollupAstsFor(exprs, keys)
  ok(dataset.rowRollup(rows[4], na[0].ast, { weight: 1 }) === null, 'a chin-up with no weight has no volume')
  ok(dataset.bestByName(fields, rows)[0].startsWith('Squat 80 kg'), `bestByName: ${dataset.bestByName(fields, rows)[0]}`)

  // The schema editor's rows ⇄ the record.
  const draftRows = [
    { id: 'a', key: '', label: ' Exercise ', type: 'text' },
    { id: 'b', key: '', label: 'Sets', type: 'number', unit: '', scale: '0' },
    { id: 'c', key: '', label: 'Weight', type: 'number', unit: ' kg ', scale: 9, required: true },
    { id: 'd', key: '', label: 'Feel', type: 'rating', rating: { min: '0', max: '10', labels: [' ok ', ''] } },
    { id: 'e', key: '', label: 'Where', type: 'choice', vocabulary: [' Gym ', '', 'Home'] },
    { id: 'f', key: '', label: '', type: 'number' },
    { id: 'g', key: '', label: 'Sets', type: 'number' },
    { id: 'h', key: '', label: '!!!', type: 'toggle' },
  ]
  const ser = dataset.serializeFields(draftRows)
  ok(
    same(ser, [
      { key: 'exercise', label: 'Exercise', type: 'text' },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', required: true, unit: 'kg', scale: 6 },
      { key: 'feel', label: 'Feel', type: 'rating', min: 0, max: 10, labels: ['ok', ''] },
      { key: 'where', label: 'Where', type: 'choice', vocabulary: ['Gym', 'Home'] },
      { key: 'sets_2', label: 'Sets', type: 'number', scale: 0 },
      { key: 'f7', label: '!!!', type: 'toggle' },
    ]),
    `serializeFields: ${JSON.stringify(ser)}`,
  )
  ok(same(dataset.numericFieldKeys(draftRows), ['sets', 'weight', 'feel', 'sets_2', 'f7']), 'numericFieldKeys includes a yes or no')
  let n = 0
  const ids = () => `id${++n}`
  const back = dataset.fieldsToRows(ser, ids)
  ok(same(dataset.serializeFields(back), ser), 'fields → rows → fields round-trips')
  ok(back[0].id === 'id1' && back[3].rating.min === 0, 'fieldsToRows gives each row an id and a rating')
  const rr = dataset.rollupsToRows([{ key: 'v', label: 'Volume', expr: 'sets * weight' }], ids)
  ok(same(dataset.serializeRollups(rr, ['sets', 'weight']), [{ key: 'v', expr: 'sets * weight', label: 'Volume' }]), 'rollups round-trip')
  ok(dataset.serializeRollups([{ label: 'Bad', expr: 'sets *' }, { label: 'Nothing', expr: '' }], ['sets']) === undefined, 'a rollup that does not parse is dropped')
  ok(same(dataset.serializeRollups([{ label: 'Total load', expr: ' sets * weight ' }], ['sets', 'weight']), [{ key: 'total_load', expr: 'sets * weight', label: 'Total load' }]), 'a rollup key from its name')
  ok(dataset.isValidExpr('reps * weight', keys) && !dataset.isValidExpr('', keys) && !dataset.isValidExpr('reps +', keys), 'isValidExpr')
  ok(dataset.slug('  Rep Max (kg) ') === 'rep_max_kg' && dataset.slug('x'.repeat(80)).length === 64, 'slug')
  const nf = dataset.newField('z1')
  ok(same(Object.keys(nf), ['id', 'key', 'label', 'type', 'unit', 'scale', 'rating', 'vocabulary', 'required']) && nf.id === 'z1', 'newField is the game-preset row shape')

  // A column's visibility (D-26, P8.3): opt-in, never 'public', the last key.
  {
    const visRows = [
      { id: 'a', key: '', label: 'Distance', type: 'number', unit: 'km', scale: 1, visibility: 'public' },
      { id: 'b', key: '', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0, required: true, visibility: 'private' },
      { id: 'c', key: '', label: 'Calories', type: 'number', unit: 'kcal', scale: 0, visibility: 'unlisted' },
      { id: 'd', key: '', label: 'Feel', type: 'rating', rating: { min: 1, max: 5 }, visibility: 'secret' },
      { id: 'e', key: '', label: 'Where', type: 'choice', vocabulary: ['Road'], visibility: 'private' },
    ]
    const plain = dataset.serializeFields(visRows)
    ok(plain.every((f) => !('visibility' in f)), `without withVisibility no column carries it: ${JSON.stringify(plain)}`)
    const withV = dataset.serializeFields(visRows, { withVisibility: true })
    ok(
      same(withV, [
        { key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 1 },
        { key: 'heart_rate', label: 'Heart rate', type: 'number', required: true, unit: 'bpm', scale: 0, visibility: 'private' },
        { key: 'calories', label: 'Calories', type: 'number', unit: 'kcal', scale: 0, visibility: 'unlisted' },
        { key: 'feel', label: 'Feel', type: 'rating', min: 1, max: 5 },
        { key: 'where', label: 'Where', type: 'choice', vocabulary: ['Road'], visibility: 'private' },
      ]),
      `withVisibility writes unlisted and private only, as the last key: ${JSON.stringify(withV)}`,
    )
    ok(withV.every((f) => !('visibility' in f) || Object.keys(f).at(-1) === 'visibility'), 'visibility is always the last key')
    ok(same(dataset.serializeFields(draftRows, { withVisibility: true }), ser), 'rows without one serialize exactly as before, with the option on')
    const measuredPrivate = dataset.serializeFields([{ id: 'm', key: '', label: 'Weight', type: 'number', dimension: 'mass', unitPick: 'kg', visibility: 'private' }], { system: 'metric', withVisibility: true })
    ok(Object.keys(measuredPrivate[0]).at(-1) === 'visibility' && measuredPrivate[0].dimension === 'mass', `a measured column's visibility follows its measure: ${JSON.stringify(measuredPrivate)}`)
    // Stored → rows → stored.
    let k = 0
    const vRows = dataset.fieldsToRows(withV, () => `v${++k}`)
    ok(vRows[1].visibility === 'private' && vRows[2].visibility === 'unlisted' && vRows[4].visibility === 'private', 'fieldsToRows carries a stored unlisted or private onto the row')
    ok(!('visibility' in vRows[0]) && !('visibility' in vRows[3]), 'a public column\'s row has no visibility key')
    ok(same(Object.keys(vRows[0]), ['id', 'key', 'label', 'type', 'unit', 'scale', 'rating', 'vocabulary', 'required']), 'a row without one keeps today\'s exact shape')
    ok(same(dataset.serializeFields(vRows, { withVisibility: true }), withV), 'fields → rows → fields round-trips with visibility')
    ok(same(dataset.serializeFields(vRows), plain), 'and without the option drops it again')
    const odd = dataset.fieldsToRows([{ key: 'x', label: 'X', type: 'text', visibility: 'public' }, { key: 'y', label: 'Y', type: 'text', visibility: 'nope' }], () => 'r')
    ok(odd.every((r) => !('visibility' in r)), 'a stored public or unknown visibility never reaches a row')
    ok(!('visibility' in dataset.newField('z2')), 'newField has no visibility')
  }
  ok(dataset.detailOf({ type: 'number', unit: 'kg', scale: 1, required: true }) === 'kg · step 0.1 · required', 'detailOf a number')
  ok(dataset.detailOf({ type: 'choice', vocabulary: ['a', ''] }) === '1 choice · optional' && dataset.detailOf({ type: 'text' }) === 'Free words, never charted · optional', 'detailOf a choice and a text')
  ok(same(dataset.ratingOptions({ min: 1, max: 3, labels: ['low'] }), [{ id: '1', label: 'low' }, { id: '2', label: '2' }, { id: '3', label: '3' }]), 'ratingOptions')
  ok(dataset.ratingOptions({ min: 0, max: 100 }).length === 20, 'ratingOptions caps at 20')
  ok(dataset.SELECT_AT === 12 && dataset.FIELD_TYPES.length === 6 && dataset.FIELD_TYPES[5].label === 'Yes or no', 'SELECT_AT and FIELD_TYPES')

  // The dataset page's summaries.
  const measure = dataset.headlineMeasure(fields, strength.value.rollups)
  ok(measure.kind === 'rollup' && measure.key === 'volume', 'the headline measure is the first rollup')
  ok(dataset.headlineMeasure(fields, []).key === 'reps' && dataset.headlineMeasure([{ key: 'ok', type: 'toggle' }], []) === null, 'else the first measured field')
  const scales = dataset.fieldScalesOf(fields)
  const vol = dataset.weeklyVolume(rows, WEEK.cols.map((c) => c.key), measure, scales)
  ok(same(vol.rows.map((r) => [r.date, r.value]), [[day(-4), 625], [day(-2), 350]]), `weeklyVolume per day: ${JSON.stringify(vol.rows)}`)
  ok(vol.total === 975 && vol.prev === 375 && vol.rows[0].pct === 100, 'weeklyVolume totals this week and last')
  ok(dataset.weeklyVolume([], WEEK.cols.map((c) => c.key), measure, scales) === null, 'an empty week has no volume')
  const ls = dataset.lastSession(rows)
  ok(ls.date === day(-2) && same(ls.rows.map((e) => e.value.fields[0].text), ['Bench', 'Chin-up']), 'the last session, in the order it was done')
  const tl = dataset.tableLayout(fields, measure)
  ok(tl.namer.key === 'lift' && tl.cols.length === 2 && tl.asTable, 'a three-column table')
  ok(!dataset.tableLayout([{ key: 'n', type: 'text' }, ...['a', 'b', 'c', 'd'].map((k) => ({ key: k, type: 'number' }))], measure).asTable, 'past four columns it is a line')
})

/* ==========================================================================
   11. spec.js ⇐ mt/spec.js
   ========================================================================== */

// Entries and columns another app wrote, or a hand.
group('records in a shape of their own', () => {
  const odd = [{ value: { date: '2026-01-02', value: 60 } }, { value: { date: 20260101, value: 30 } }, { value: { date: '2026-01-01', value: 5 } }, { value: { date: '2026-01-02', value: 1 } }]
  ok(same(analytics.dailyItemCounts(odd).map((e) => e.value), [{ date: '2026-01-01', value: 1 }, { date: '2026-01-02', value: 2 }]), 'an entry whose date isn’t text is on no day')
  ok(same(analytics.dailyDurationTotals(odd).map((e) => e.value), [{ date: '2026-01-01', value: 5 }, { date: '2026-01-02', value: 61 }]), '…nor are its seconds')
  const at = new Date('2026-01-02T12:00:00')
  const streak = { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } }
  const as = (substrate, inputMethod) => ({ uri: `at://me/${C[substrate]}/x`, substrate, value: { name: 'X', inputMethod, goal: streak, createdAt: '2026-01-01T00:00:00Z' } })
  const kinds = [as('list', 'note'), as('dataset', 'form'), as('game', 'scorecard'), as('time', 'clock')]
  ok(same(kinds.map((t) => deriveGoalStatus(t, odd, { now: at }).met), [true, true, true, true]), 'a goal is read over the rest')
  const level = deriveLeveling({ trackers: [kinds[3]], entriesByTracker: { [kinds[3].uri]: odd }, folders: [], challenges: [], participations: [], follows: [], likes: [], now: at })
  ok(level.xp > 0, 'and so is the level')

  const holed = { uri: 'at://me/d/holed', substrate: 'dataset', value: { inputMethod: 'form', fields: [null, { key: 'a', label: 'A', type: 'number', scale: 1 }], rollups: [{ key: 'r', label: 'R', expr: 'a * 2' }] } }
  ok(same(dataset.fieldScalesOf(holed.value.fields), { a: 1 }), 'a column that is null is no column')
  const total = { key: 'm', label: 'M', basis: 'rollup', field: 'r', aggregation: 'sum', period: 'all' }
  const rows = [{ value: { date: '2026-01-02', fields: [{ key: 'a', value: 25 }] } }]
  ok(deriveMetric(holed, rows, total, { now: at }).value === 5 && same(rollupInputs(holed, 'r').map((f) => f.key), ['a']), 'the form’s metrics and its totals’ privacy are read all the same')
})

group('spec', () => {
  for (const t of trackers) {
    const fresh = spec.serializeSpec(t)
    ok(noEmDash(fresh), `serializeSpec(${t.value.name}) has no em dash`)

    // Its own text round-trips.
    const rp = spec.parseSpec(fresh)
    ok(rp.ok && rp.value.substrate === t.substrate && rp.value.name === (t.value.name || '') && same(spec.parseSpec(fresh), rp), `parseSpec(new ${t.value.name}) reads its own text: ${JSON.stringify(rp.errors)}`)
  }

  // The changes.
  const dl = spec.parseSpec('input: value\ngoal: reach 5 by 2026-10-31')
  ok(dl.value.goal.deadline === new Date(2026, 9, 31).toISOString(), 'a typed deadline is local midnight')
  ok(spec.parseSpec('input: value\ngoal: reach 5 by soon').errors.length === 1, 'a deadline that is not a date is reported')
  const errs = spec.parseSpec('nonsense\nwhat: ever\ninput: frob\nlabel: teal\ngoal: zoom 4\nrating: high\npreset: oops\nvisibility: secret\nconnection: notanid frob\ncolumn: X - wibble').errors
  ok(errs.length === 11 && errs.every((e) => noEmDash(e) && /^[A-Z]/.test(e)), `every error is a sentence: ${JSON.stringify(errs)}`)
  ok(spec.parseSpec('').ok === false && spec.parseSpec('').errors[0].startsWith('No kind of tracker'), 'no substrate')
  ok(spec.parseSpec('column: Weight - number kg (1 dp) required').value.config.fields[0].unit === 'kg', 'the spaced-hyphen column reads back')
  ok(spec.parseSpec('column: Weight — number kg').value.config.fields[0].unit === 'kg', 'the old em dash column still reads')
  ok(spec.specVerdict('').text === 'Nothing pasted yet', 'specVerdict of nothing')
  ok(spec.goalLine === goalText.goalLine, 'spec re-exports goalLine')
})

/* ==========================================================================
   12. trackerDraft.js ⇐ CreateTrackerSheet.jsx and its editors, createView.js
   ========================================================================== */

group('tracker draft', () => {
  const T0 = new Date(2026, 8, 19, 9, 0)
  const base = (p) => ({ ...draftM.EMPTY_DRAFT, name: ' Run ', ...p })
  ok(draftM.EMPTY_DRAFT.visibility === undefined, 'a fresh draft inherits the account default')
  ok(!('visibility' in draftM.buildFields(base({ substrate: 'number', inputMethod: 'toggle' }), { now: T0 })), 'no visibility in the draft, none in the fields')

  const cases = [
    [
      base({ substrate: 'number', inputMethod: 'value', visibility: 'public', color: 'brick', icon: '🏃', description: ' Out the door ', engagement: 'followers', config: { unit: ' km ', scale: '1', presets: [{ id: 'p', label: ' Easy ', value: '3', op: 'set' }, { id: 'q', value: '', op: 'add' }] }, goal: { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' } }),
      { name: 'Run', visibility: 'public', description: 'Out the door', icon: '🏃', color: 'brick', engagement: 'followers', inputMethod: 'value', unit: 'km', scale: 1, presets: [{ id: 'p', value: 30, op: 'set', label: 'Easy' }], goal: { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' } },
    ],
    [
      base({ substrate: 'number', inputMethod: 'counter', visibility: 'unlisted', color: 'grey', config: { unit: 'gl', step: '2.7', scale: 3, presets: [{ id: 'a', value: '2', op: 'add' }] } }),
      { name: 'Run', visibility: 'unlisted', inputMethod: 'counter', scale: 0, unit: 'gl', entry: { step: 2 }, presets: [{ id: 'a', value: 2, op: 'add' }] },
    ],
    [base({ substrate: 'number', inputMethod: 'toggle', visibility: 'public', goal: { type: null } }), { name: 'Run', visibility: 'public', inputMethod: 'toggle', scale: 0 }],
    [
      base({ substrate: 'number', inputMethod: 'rating', config: { rating: { min: '1', max: '5', labels: ['', ' low ', ''] } } }),
      { name: 'Run', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5, labels: ['', 'low', ''] } },
    ],
    [base({ substrate: 'time', inputMethod: 'clock', config: { categories: [' Fiction ', '', 'Papers'] } }), { name: 'Run', inputMethod: 'clock', categories: ['Fiction', 'Papers'] }],
    [base({ substrate: 'list', inputMethod: 'choice', config: { vocabulary: [' Pasta', ''] } }), { name: 'Run', inputMethod: 'choice', vocabulary: ['Pasta'] }],
    [base({ substrate: 'list', inputMethod: 'note', config: { vocabulary: ['ignored'] } }), { name: 'Run', inputMethod: 'note' }],
    [
      base({ substrate: 'dataset', inputMethod: null, config: { fields: [{ label: 'Lift', type: 'text' }, { label: 'Reps', type: 'number' }, { label: 'Done', type: 'toggle' }], rollups: [{ label: 'Load', expr: 'reps * done' }, { label: 'Bad', expr: 'lift * 2' }] } }),
      { name: 'Run', inputMethod: 'form', fields: [{ key: 'lift', label: 'Lift', type: 'text' }, { key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'done', label: 'Done', type: 'toggle' }], rollups: [{ key: 'load', expr: 'reps * done', label: 'Load' }] },
    ],
    [
      base({ substrate: 'game', inputMethod: 'scorecard', config: { format: 'solo', entryMode: 'generic', roundFields: [{ label: 'Score', type: 'number' }], scoring: { key: 'score' }, resultMode: 'none' } }),
      { name: 'Run', inputMethod: 'scorecard', format: 'solo', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }], scoring: { key: 'score', aggregation: 'sum', direction: 'high' }, resultMode: 'none' },
    ],
    [
      base({ substrate: 'game', inputMethod: 'scorecard', config: { entryMode: 'cricket', roundFields: [] } }),
      { name: 'Run', inputMethod: 'scorecard', format: 'versus', entryMode: 'cricket', roundFields: [] },
    ],
    [
      base({ substrate: 'project', inputMethod: null, goal: { type: 'reach' }, config: { targetDate: '2026-12-01', milestones: [{ id: 'a', title: ' Demo ' }, { id: 'b', title: '', trackerUri: water.uri }, { id: 'c', title: '  ' }] } }),
      { name: 'Run', milestones: [{ id: 'a', title: 'Demo', order: 0, done: false }, { id: 'b', title: 'Milestone', order: 1, trackerUri: water.uri }], startDate: T0.toISOString(), targetDate: new Date(2026, 11, 1).toISOString() },
    ],
    [
      base({ substrate: 'number', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' }, connectionBackfill: true }),
      { name: 'Run', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: T0.toISOString() }, scale: 0 },
    ],
  ]
  for (const [d, want] of cases) {
    const got = draftM.buildFields(d, { now: T0 })
    ok(same(got, want), `buildFields ${d.substrate}/${d.inputMethod}: ${JSON.stringify(got)}`)
  }
  ok(!('connection' in draftM.buildFields(base({ substrate: 'time', inputMethod: 'clock', connection: { collection: 'app.bsky.feed.post' } }), { now: T0 })), 'only a number tracker connects')
  ok(!JSON.stringify(draftM.buildFields(cases[11][0], { now: T0 })).includes('connectionBackfill'), 'the import intent is never written')
  const linked = draftM.buildFields(cases[10][0], { now: T0 }).milestones.find((m) => m.trackerUri)
  ok(!('done' in linked), 'a linked step never carries done')

  ok(draftM.blockerFor(base({ name: ' ' })) === 'Name it to continue', 'a name first')
  ok(draftM.blockerFor(base({ substrate: 'dataset', config: { fields: [] } })) === 'Add a column to continue', 'a dataset needs a column')
  ok(draftM.blockerFor(base({ substrate: 'dataset', config: { fields: [{ label: '' }] } })) === 'Name your column to continue', 'a named column')
  ok(draftM.blockerFor(base({ substrate: 'game', config: { roundFields: [] } })) === 'Add a score column to continue', 'a game needs a score column')
  ok(draftM.blockerFor(base({ substrate: 'number', inputMethod: 'value' })) === '', 'nothing blocks a named amount')

  ok(same(draftM.withDefaultGoal(base({ substrate: 'number', inputMethod: 'toggle', config: {} })).goal, { type: 'streak', cadence: { frequency: 'daily' } }), 'a yes or no gets a daily streak')
  ok(same(draftM.withDefaultGoal(base({ substrate: 'number', inputMethod: 'toggle', config: { polarity: 'bad' } })).goal, { type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }), 'something to break gets a zero limit')
  const withG = base({ substrate: 'number', inputMethod: 'toggle', goal: { type: 'reach' } })
  ok(draftM.withDefaultGoal(withG) === withG && draftM.withDefaultGoal(base({ substrate: 'number', inputMethod: 'value' })).goal === null, 'other drafts are unchanged')

  // The kinds.
  ok(draftM.OPTION_GROUPS.every((g) => g.options.every((o) => !('mark' in o) && noEmDash(o.sub))), 'no Multitrack mark, no em dash')
  ok(draftM.OPTION_GROUPS[0].options[0].name === 'Yes or no' && draftM.optionForPreset('measurement').name === 'An amount', 'words follow D7')
  ok(draftM.optionForPreset('nope') === null && draftM.optionForPreset('note').preset === draftM.NOTE_PRESET, 'optionForPreset')
  ok(draftM.presetFor('number', 'value').id === 'measurement' && draftM.presetFor('list', 'composer').id === 'note' && draftM.presetFor('project', null).id === 'project' && draftM.presetFor('x', 'y') === null, 'presetFor')
  const typed = base({ substrate: 'number', inputMethod: 'value', presetId: 'measurement', config: { unit: 'km' }, goal: { type: 'reach' }, connection: { collection: 'x' } })
  const applied = draftM.applyPreset(typed, draftM.presetFor('number', 'counter'))
  ok(applied.name === ' Run ' && applied.inputMethod === 'counter' && same(applied.config, { step: 1, scale: 0 }) && applied.goal === null && applied.connection === null, 'applying a kind keeps what was typed and re-seeds the rest')
  ok(draftM.pickPreset(typed, draftM.presetFor('number', 'value')) === typed, 're-picking the chosen kind keeps the draft')
  const conn = draftM.withConnection(base({ substrate: 'list', inputMethod: 'note' }))
  ok(conn.substrate === 'number' && conn.inputMethod === 'value' && same(conn.connection, { metric: 'count', dateField: 'createdAt' }), 'counting a collection makes an amount')
  ok(draftM.withConnection(typed).connection.collection === 'x' && draftM.withConnection(typed).config.unit === 'km', 'a number draft keeps its connection and config')

  // Quick picks, ratings, steps, categories.
  const pr = draftM.deserializePresets([{ id: 'p', label: 'Easy', value: 30, op: 'set', note: 'n' }, { value: 25, op: 'add' }], 1)
  ok(pr[0].value === '3' && pr[1].value === '2.5' && pr[1].op === 'add' && pr[1].id, 'deserializePresets reads real values')
  ok(same(draftM.serializePresets(pr, 1).map((p) => p.value), [30, 25]), 'serializePresets writes them back scaled')
  ok(draftM.serializePresets([{ value: '' }, { value: 'x' }], 0) === undefined, 'no figures, no presets')
  ok(same(Object.keys(draftM.emptyPreset('e')), ['id', 'label', 'value', 'op']) && draftM.emptyPreset('e').op === 'set', 'emptyPreset')
  ok(draftM.cleanRating({ min: 3, max: 1 }) === undefined && draftM.cleanRating(null) === undefined, 'a backwards range is no rating')
  ok(same(draftM.cleanRating({ min: '1.7', max: 5, labels: ['', ''] }), { min: 1, max: 5 }), 'empty names are dropped')
  ok(draftM.cleanRating({ min: 0, max: 20, labels: Array.from({ length: 21 }, (_, i) => `s${i}`) }).labels.length === 16, 'at most 16 step names (the fix)')
  ok(draftM.clampCategory('x'.repeat(50)).length === 40, 'categories clamp to 40 characters')
  // ...and to the lexicon item's 80 bytes: 40 CJK characters are 120 bytes.
  const cjk = draftM.clampCategory('読'.repeat(40))
  ok(Array.from(cjk).length === 26 && new TextEncoder().encode(cjk).length <= 80, `CJK clamps by bytes: ${Array.from(cjk).length} characters`)
  ok(Array.from(draftM.clampCategory('😀'.repeat(45))).length === 20, 'an emoji is 4 bytes, so 20 fit')
  const family = '👨‍👩‍👧'
  ok(draftM.clampCategory(family.repeat(6)) === family.repeat(4), 'a joined emoji is one grapheme, never cut in half (18 bytes, so 4 fit)')
  ok(draftM.graphemesOf(family + 'ab').length === 3 && draftM.clampText('abcdef', 3) === 'abc' && draftM.clampText('abcdef', 10, 4) === 'abcd', 'clampText counts graphemes and bytes')
  ok(same(draftM.cleanRating({ min: 1, max: 3, labels: ['x'.repeat(30), '読'.repeat(20), 'ok'] }).labels, ['x'.repeat(20), '読'.repeat(13), 'ok']), 'step names clamp to 20 graphemes and 40 bytes')
  ok(same(draftM.addCategory(['A'], ' B '), ['A', 'B']) && draftM.addCategory(['A'], 'A') === null && draftM.addCategory(['A'], '  ') === null, 'addCategory refuses blanks and repeats')
  ok(draftM.addCategory(Array.from({ length: 64 }, (_, i) => `c${i}`), 'more') === null, 'addCategory refuses a 65th')
  ok(same(draftM.cleanCategories([' A ', 'A', '', 'B']), ['A', 'B']) && draftM.cleanCategories(Array.from({ length: 70 }, (_, i) => `c${i}`)).length === 64, 'cleanCategories')
  ok(draftM.MAX_CATEGORIES === 64 && draftM.CATEGORY_MAX_CHARS === 40 && draftM.CATEGORY_MAX_BYTES === 80, 'the category limits')
  ok(draftM.cleanChoices === draftM.cleanCategories, 'choices take the category rules')

  // buildFields applies them itself, whatever editor (or spec) fed it.
  const many = Array.from({ length: 70 }, (_, i) => `c${i % 66}`)
  const dirty = [' Papers ', 'Papers', '', '   ', 'x'.repeat(50), '読'.repeat(40), ...many]
  const timeRec = draftM.buildFields(base({ substrate: 'time', inputMethod: 'clock', config: { categories: dirty } }), { now: T0 })
  ok(timeRec.categories.length === 64 && new Set(timeRec.categories).size === 64 && timeRec.categories[0] === 'Papers', `categories: unique, no blanks, at most 64 (${timeRec.categories.length})`)
  ok(timeRec.categories.every((c) => draftM.graphemesOf(c).length <= 40 && new TextEncoder().encode(c).length <= 80), 'each category within 40 graphemes and 80 bytes')
  const listRec = draftM.buildFields(base({ substrate: 'list', inputMethod: 'choice', config: { vocabulary: dirty } }), { now: T0 })
  ok(same(listRec.vocabulary, timeRec.categories), 'choices too')
  const fromPaste = draftM.buildFields(draftM.draftFromSpec(spec.parseSpec('name: Read\nsubstrate: time\ninput: clock\ncategory: Novel\ncategory: Novel\ncategory: ' + 'y'.repeat(60))), { now: T0 })
  ok(same(fromPaste.categories, ['Novel', 'y'.repeat(40)]), `a pasted spec is held to the limits: ${JSON.stringify(fromPaste.categories)}`)

  // Paste a spec → a draft → the same record.
  const fromRun = draftM.draftFromSpec(spec.parseSpec(spec.serializeSpec(run)))
  const rebuilt = draftM.buildFields(fromRun, { now: T0 })
  const { $type, createdAt, ...stored } = run.value
  // An unnamed quick pick comes back named by its figure (the spec is lossy there).
  const strip = (v) => ({ ...v, presets: v.presets.map(({ value, op }) => ({ value, op })), goal: undefined })
  ok(deq(strip(rebuilt), strip(stored)) && settings.goalEquals(rebuilt.goal, stored.goal), `a pasted Run rebuilds a Run: ${JSON.stringify(rebuilt)}`)
  ok(rebuilt.name === 'Run' && rebuilt.unit === 'km' && rebuilt.scale === 1 && rebuilt.color === 'brick' && rebuilt.visibility === 'public' && rebuilt.goal.targetValue === 200, `a pasted spec rebuilds the record: ${JSON.stringify(rebuilt)}`)
  const ds = draftM.draftFromSpec(spec.parseSpec(spec.serializeSpec(strength)))
  ok(ds.substrate === 'dataset' && ds.config.fields.length === 3 && ds.config.fields[0].id && deq(draftM.buildFields(ds, { now: T0 }).fields, strength.value.fields), 'a pasted dataset rebuilds its fields')
  ok(deq(draftM.buildFields(ds, { now: T0 }).rollups, strength.value.rollups), 'and its rollups')
  ok(draftM.draftFromSpec(spec.parseSpec('name: x')) === null, 'no substrate, no draft')
  const gm = draftM.draftFromSpec(spec.parseSpec('input: scorecard\nname: Darts'))
  ok(gm.config.roundFields.length === 1 && gm.config.scoring.key === 'score', 'a pasted game takes the scorecard defaults')
  // Merged with onboardingPresets#buildPresetFields: every preset in the
  // catalogue serializes through buildFields to what the legacy builder
  // wrote, with a yes-or-no's scale 0 and a manual step's done: false spelled
  // out (both read the same everywhere), ids and the moment a connection
  // began aside. A goal for the year (D-60) depends on the day it is made,
  // so the two are compared on the same day, its dates and its prorated
  // figure included: the middle of October, a December (next year's plan),
  // a 1 January (the whole figure) and a leap day.
  {
    const strip = (f) => JSON.parse(JSON.stringify(f, (k, v) => (k === 'id' || k === 'connectedAt' ? undefined : v)))
    const DAYS = [new Date(2026, 9, 18, 20, 20), new Date(2026, 11, 15, 9, 0), new Date(2027, 0, 1, 0, 30), new Date(2028, 1, 29, 23, 50)]
    const stamp = DAYS[0]
    // On either system (P8.1): a measuring preset is built for its owner's units by both.
    for (const system of ['metric', 'imperial']) {
      U.setUnitsViewer({ system })
      let checked = 0
      let yearly = 0
      for (const day of DAYS) {
        const stamp = day
        const at = dates.dayKey(stamp)
        for (const p of Object.values(PRESETS)) {
          const legacy = strip(buildPresetFields(p, { now: stamp }))
          if (p.substrate === 'number' && p.inputMethod === 'toggle') legacy.scale = 0
          if (p.substrate === 'project') legacy.milestones = legacy.milestones.map((m) => ({ done: false, ...m }))
          const fresh = draftM.presetFields(p, { now: stamp })
          ok(deq(strip(fresh), legacy), `${system} ${at}: presetFields(${p.id}) is buildPresetFields: ${JSON.stringify(strip(fresh)).slice(0, 160)}`)
          ok(deq(strip(draftM.presetFields(p, { now: stamp, system })), legacy), `${system} ${at}: presetFields(${p.id}) with the system passed`)
          ok(deq(strip(buildPresetFields(p, { system, now: stamp })), strip(buildPresetFields(p, { now: stamp }))), `${system} ${at}: buildPresetFields(${p.id}) with the system passed`)
          if (p.goal?.perYear != null) {
            yearly++
            ok(fresh.goal.startDate === dates.dayStamp(at) && /-12-31T12:00:00\.000Z$/.test(fresh.goal.deadline), `${at}: presetFields(${p.id}) dates its goal from that day to a 31 December`)
          } else ok(!fresh.goal?.deadline && !fresh.goal?.startDate, `${at}: presetFields(${p.id}) carries no date`)
          if (p.connection) ok(fresh.connection.connectedAt === stamp.toISOString(), `presetFields(${p.id}) connects from now`)
          checked++
        }
      }
      ok(checked >= 600 && yearly >= 120, `the whole catalogue on four days (${checked} built, ${yearly} with a goal for the year)`)
    }
    U.setUnitsViewer({ system: null })
    const d = draftM.draftFromPreset(PRESETS['reader-shelf'])
    ok(d.substrate === 'dataset' && d.inputMethod === 'form' && d.config.fields.every((f) => f.id) && d.presetId === 'multifield', 'a preset becomes an editable draft')
    ok(draftM.draftFromPreset(null) === null && draftM.presetFields({}) === null, 'no preset, no draft')
    ok(!('visibility' in draftM.presetFields(PRESETS['gen-water'])), 'a seeded tracker takes the account default visibility')
    // Workouts (D-28, P8.5, P8.7): one preset per sport, a form in workout
    // mode, its sport's columns and default metrics, no totals, no goal, and
    // never a pin on its distance, on either system.
    const sports = ['run', 'ride', 'swim', 'walk', 'hike', 'row']
    ok(JSON.stringify(sports.map((x) => PRESETS[`workout-${x}`]?.name)) === JSON.stringify(['Running', 'Cycling', 'Swimming', 'Walking', 'Hiking', 'Rowing']), 'a workout preset per sport, named for it')
    for (const system of ['metric', 'imperial']) {
      for (const x of sports) {
        const p = PRESETS[`workout-${x}`]
        const f = draftM.presetFields(p, { now: stamp, system })
        ok(f.inputMethod === 'form' && f.entryMode === 'workout' && f.sport === x, `${system}: ${p.id} is a ${x} workout`)
        ok(JSON.stringify(f.fields) === JSON.stringify(workoutColumns(x)), `${system}: ${p.id} writes its sport's columns exactly`)
        const dist = f.fields.find((c) => c.key === 'distance')
        ok(dist.dimension === 'distance' && dist.unit === 'm' && dist.scale === 3 && !('unitOverride' in dist), `${system}: ${p.id}'s distance in metres at scale 3, no pin`)
        ok(f.fields.every((c) => !('unitOverride' in c) && !('visibility' in c)), `${system}: ${p.id}: no column is pinned or hidden`)
        ok(JSON.stringify(f.metrics) === JSON.stringify(defaultMetrics(x)), `${system}: ${p.id} carries its sport's default metrics`)
        ok(!('rollups' in f) && !('goal' in f), `${system}: ${p.id}: no totals and no goal`)
        const d = draftM.draftFromPreset(p, { now: stamp, system })
        ok(d.config.entryMode === 'workout' && d.config.sport === x && d.metrics.length === 4 && d.presetId === 'multifield', `${system}: ${p.id}'s draft holds its mode, sport and metrics`)
        const pick = d.config.fields.find((c) => c.key === 'distance').unitPick
        ok(pick === (system === 'imperial' ? 'mi' : 'km'), `${system}: ${p.id}'s distance row picks the system's own unit (${pick}), so no pin is written`)
      }
    }
    const shelf = draftM.draftFromPreset(PRESETS['reader-shelf'])
    ok(!('entryMode' in shelf.config) && !('sport' in shelf.config) && !('metrics' in shelf), 'a plain form preset carries no mode, sport or metrics')
    ok(!('entryMode' in draftM.presetFields(PRESETS['athlete-strength'])) && !('sport' in draftM.presetFields(PRESETS['athlete-strength'])), 'nor does what it writes')
    const bike = PRESETS['cycling-maintenance']
    ok(bike.substrate === 'list' && bike.inputMethod === 'composer' && bike.name === 'Bike maintenance' && bike.color === 'kraft', 'Bike maintenance is a journal')
    ok(JSON.stringify(Object.keys(draftM.presetFields(bike)).sort()) === JSON.stringify(['color', 'description', 'icon', 'inputMethod', 'name']) && draftM.presetFields(bike).inputMethod === 'composer', 'with its description, as the garden log is made')
    // buildFields writes a workout's mode and sport, after the input method, only for a workout.
    const wd = draftM.draftFromPreset(PRESETS['workout-run'])
    ok(JSON.stringify(Object.keys(draftM.buildFields(wd)).slice(0, 7)) === JSON.stringify(['name', 'icon', 'color', 'inputMethod', 'entryMode', 'sport', 'fields']), 'a workout record reads name, icon, colour, input, mode, sport, columns')
    ok(draftM.buildFields({ ...wd, config: { ...wd.config, sport: 'kayak' } }).sport === 'kayak', 'a sport this app doesn’t know rides through a save')
    ok(!('sport' in draftM.buildFields({ ...wd, config: { ...wd.config, sport: 'Not a sport!' } })), 'one that isn’t a sport’s id is never written')
    ok(!('entryMode' in draftM.buildFields({ ...wd, config: { ...wd.config, entryMode: 'generic' } })), 'a generic form writes no mode')
    ok(!('sport' in draftM.buildFields({ ...shelf, config: { ...shelf.config, sport: 'run' } })), 'a plain form never writes a sport')
  }

  // A pasted spec without a visibility line inherits the account default.
  const noVis = draftM.draftFromSpec(spec.parseSpec('name: Run\nsubstrate: number\ninput: value\nunit: km'))
  ok(noVis.visibility === undefined && !('visibility' in draftM.buildFields(noVis, { now: T0 })), 'no visibility line, no visibility written (D-6)')
  ok(draftM.specReadBack(noVis).find(([k]) => k === 'who sees it')[1] === 'Your default', 'and the read-back says so')
  const unl = draftM.draftFromSpec(spec.parseSpec('name: Run\nsubstrate: number\ninput: value\nvisibility: unlisted'))
  ok(unl.visibility === 'unlisted' && draftM.specReadBack(unl).find(([k]) => k === 'who sees it')[1] === 'Off your profile', 'an unlisted line is kept')
  const rb = draftM.specReadBack(fromRun)
  ok(rb[0][1] === 'Run' && rb.find(([k]) => k === 'who sees it')[1] === 'Public' && rb.find(([k]) => k === 'colour')[1] === 'Brick', `specReadBack: ${JSON.stringify(rb)}`)
  ok(rb.every(([, v]) => noEmDash(v)), 'specReadBack has no em dash')

  // Read-backs.
  const drafts = [
    { ...fromRun, goal: { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week' } },
    { ...fromRun, goal: { type: 'reach', targetValue: 200, aggregation: 'sum' } },
    { ...fromRun, goal: { type: 'reach', targetValue: 55, aggregation: 'mean' } },
    { ...fromRun, goal: { type: 'limit', targetValue: 20, cadence: { frequency: 'daily' } } },
    { ...fromRun, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } },
    { ...fromRun, goal: { type: 'streak', cadence: { frequency: 'daily' } } },
    { ...fromRun, goal: { type: 'range', min: 1, max: 2 } },
    { ...fromRun, goal: { type: 'reach', targetValue: 0 } },
    { ...fromRun, goal: null },
    { ...fromRun, name: '', goal: null },
    { substrate: 'time', inputMethod: 'clock', name: 'Read', config: {}, goal: { type: 'reach', targetValue: 1800, aggregation: 'sum', period: 'day' } },
  ]
  ok(draftM.previewPace({ type: 'reach', targetValue: 200, aggregation: 'sum' }, 1, 'km') === null, 'an all-time total has no pace (the all-time rule)')
  ok(draftM.draftGoalPeriod({ type: 'reach', aggregation: 'sum' }) === null && draftM.draftGoalPeriod({ type: 'reach', aggregation: 'mean' }) === 'week' && draftM.draftGoalPeriod({ type: 'limit' }) === 'daily', 'draftGoalPeriod')
  ok(draftM.previewReading(drafts[0]) === '20 km a week' && draftM.previewReading(drafts[8]) === 'No goal yet' && draftM.previewReading(drafts[5]) === 'Every day', 'previewReading in sentences')
  ok(draftM.summaryLine(drafts[0]) === 'Run · km · Brick · reach 20 a week', `summaryLine: ${draftM.summaryLine(drafts[0])}`)
  ok(draftM.previewPace(drafts[10].goal, 0, '', 'time').label === '30m a day', 'a time pace reads as a duration')
})

/* ==========================================================================
   13. entryActions.js, timeEntry.js ⇐ LogEntryActions.jsx, LogDetailSheet.jsx, TimeEntrySheet.jsx
   ========================================================================== */

await groupAsync('entry actions and time entry', async () => {
  const e = (t, i = 0) => eOf(t)[i]
  ok(same(entryActions.editTargetFor(run, e(run, 2)), { kind: 'history', uri: run.uri, date: day(-4) }), 'a number entry edits its day')
  ok(same(entryActions.editTargetFor(run, null, { item: { date: day(-1) } }), { kind: 'history', uri: run.uri, date: day(-1) }), 'or the day of its line')
  ok(same(entryActions.editTargetFor(reading, e(reading)), { kind: 'timeEntry', uri: reading.uri, rkey: e(reading).rkey }), 'a session edits in the time entry')
  ok(same(entryActions.editTargetFor(darts, e(darts)), { kind: 'scorecard', uri: darts.uri, rkey: e(darts).rkey }), 'a match edits in the scorecard')
  ok(same(entryActions.editTargetFor(garden, e(garden)), { kind: 'logComposer', uri: garden.uri, rkey: e(garden).rkey }), 'a note edits in the composer')
  ok(same(entryActions.editTargetFor(strength, e(strength)), { kind: 'formComposer', uri: strength.uri, rkey: e(strength).rkey }), 'a row edits in the form')
  ok(entryActions.editTargetFor(garden, { value: {} }).kind === 'entry', 'no rkey: read it up close')
  ok(same(entryActions.editTargetFor(kitchen, null, { milestoneId: 'm1' }), { kind: 'tracker', uri: kitchen.uri }), 'a step opens its project')
  ok(same(entryActions.editTargetFor(garden, null), { kind: 'tracker', uri: garden.uri }), 'nothing to edit opens the tracker')

  for (const [t, want] of [[run, 'clearDay'], [reading, 'deleteTimeEntry'], [garden, 'deleteListEntry'], [strength, 'deleteRow'], [darts, 'deleteGameSession'], [kitchen, null]]) {
    ok(entryActions.deleteActionFor(t) === want, `deleteActionFor(${t.value.name}) → ${want}`)
  }
  const calls = []
  const actions = Object.fromEntries(['clearDay', 'deleteTimeEntry', 'deleteListEntry', 'deleteRow', 'deleteGameSession', 'toggleMilestone', 'restoreEntry'].map((n) => [n, async (...a) => calls.push([n, ...a])]))
  const toasts = []
  const toast = (...a) => toasts.push(a)
  ok((await entryActions.deleteEntry(run, e(run, 2), { actions, toast })) === true, 'a number day is deleted')
  ok(calls[0][0] === 'clearDay' && calls[0][2] === day(-4), 'by date')
  ok(toasts[0][0] === 'Entry deleted' && toasts[0][3].label === 'Undo', 'with Undo')
  await toasts[0][3].onAction()
  ok(calls[1][0] === 'restoreEntry' && calls[1][2] === e(run, 2), 'Undo puts the exact record back')
  // A day another app had written too (D-59): what the store says went is what Undo puts back.
  const second = { rkey: '3kother', value: { ...e(run, 2).value, value: 7 } }
  const back = []
  const said = []
  await entryActions.deleteEntry(run, e(run, 2), { actions: { ...actions, clearDay: async () => [second, e(run, 2)], restoreEntry: async (t, x) => back.push(x) }, toast: (...a) => said.push(a) })
  await said[0][3].onAction()
  ok(said[0][0] === '2 entries deleted' && back.length === 2 && back[0] === e(run, 2) && back[1] === second, 'and every other record of the day')
  await entryActions.deleteEntry(reading, e(reading), { actions, toast })
  ok(calls[2][0] === 'deleteTimeEntry' && calls[2][2] === e(reading), 'a session is deleted by record')
  await entryActions.deleteEntry(kitchen, null, { actions, toast, milestoneId: 'm2' })
  ok(calls[3][0] === 'toggleMilestone' && calls[3][2] === 'm2' && toasts.length === 2, 'a step is un-ticked, without an Undo toast')
  ok((await entryActions.deleteEntry(garden, null, { actions, toast })) === false && (await entryActions.deleteEntry(kitchen, e(garden), { actions, toast })) === false, 'nothing to delete')

  ok(entryActions.liveEntryFor(run, eOf(run), { date: day(-2) }) === e(run, 3), 'a number line finds its day')
  ok(entryActions.liveEntryFor(garden, eOf(garden), { rkey: e(garden, 1).rkey }) === e(garden, 1), 'a note finds its rkey')
  ok(entryActions.liveEntryFor(garden, eOf(garden), { rkey: 'gone' }) === null, 'a deleted one is gone')
  ok(entryActions.readingOf(reading, e(reading)) === '35m' && entryActions.readingOf(garden, e(garden)) === '' && entryActions.readingOf(kitchen, null, { milestone: true }) === 'Done', 'readingOf a session, a note, a step')
  ok(entryActions.readingOf(floss, e(floss)) === 'Done' && entryActions.readingOf(floss, e(floss, 1)) === 'Not done' && entryActions.readingOf(run, e(run, 2)) === '8 km', 'readingOf a yes and an amount')

  ok(timeEntry.fmtMin(0) === '00:00' && timeEntry.fmtMin(450) === '07:30' && timeEntry.fmtMin(1440) === '00:00' && timeEntry.fmtMin(-30) === '23:30', 'fmtMin wraps')
  for (const [raw, want] of [['7:30', 450], ['07:30', 450], ['730', 450], ['7h30', 450], ['7', 420], ['24', 1440], ['7:61', null], ['x', null], ['', null], ['99:00', 1440]]) {
    ok(timeEntry.parseMin(raw) === want, `parseMin(${raw}) → ${want}`)
  }
  ok(timeEntry.spanMinutes(1380, 60) === 120 && timeEntry.crossesMidnight(1380, 60) && !timeEntry.crossesMidnight(60, 120) && timeEntry.spanMinutes(60, 60) === 0, 'the past-midnight wrap')
  ok(timeEntry.dayBefore('2026-03-01') === '2026-02-28' && timeEntry.dayBefore('2026-10-26') === '2026-10-25', 'dayBefore, across a month and the DST change')
  const seed = timeEntry.seedFor(null, day(0), NOW)
  ok(same(seed, { date: day(0), startMin: 14 * 60 + 2, endMin: 14 * 60 + 32, category: '', note: '' }), 'a new session seeds the last half hour')
  const es = timeEntry.seedFor(e(reading, 1), day(0), NOW)
  ok(es.date === day(0) && es.startMin === 7 * 60 + 20 && es.endMin === 7 * 60 + 45 && es.category === 'Fiction', 'an edit seeds its own times')
  ok(timeEntry.timeLocked(true, false) && !timeEntry.timeLocked(true, true) && !timeEntry.timeLocked(false, false), 'timeLocked')
  ok(timeEntry.canSaveSession({ date: day(0), startMin: 60, endMin: 60 }) === false && timeEntry.canSaveSession({ date: day(0), startMin: 60, endMin: 60, locked: true }), 'canSaveSession')
  const st = timeEntry.sessionTimes('2026-09-19', 1380, 0)
  ok(st.durationSeconds === 3600 && st.startedAt === new Date(2026, 8, 19, 23, 0).toISOString() && st.endedAt === new Date(2026, 8, 20, 0, 0).toISOString(), 'a session past midnight belongs to its start day')
  ok(timeEntry.sessionTimes('nope', 0, 10) === null, 'no day, no times')
  ok(same(timeEntry.categoryOptions(['A', 'B'], 'Old'), ['Old', 'A', 'B']) && same(timeEntry.categoryOptions(['A'], 'A'), ['A']), 'a removed category stays pickable')
})

/* ==========================================================================
   12b. Units (P8.1, D-24, D-25): the draft model, columns, rollups, presets
   ========================================================================== */

group('units: columns, rollups, drafts and presets', () => {
  const pin = (system, did = null) => U.setUnitsViewer({ system, did })
  try {
    // ---- a rollup's dimension is inferred, never chosen ----
    const cols = [
      { key: 'lift', type: 'text' },
      { key: 'sets', type: 'number' },
      { key: 'reps', type: 'number', scale: 0 },
      { key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 },
      { key: 'dist', type: 'number', dimension: 'distance' },
      { key: 'temp', dimension: 'temperature' },
      { key: 'mins', type: 'duration', dimension: 'mass' },
    ]
    const inf = (e) => dataset.inferRollupDimension(e, cols)
    ok(inf('reps * weight') === 'mass' && inf('sets * reps * weight') === 'mass', 'reps × weight is a weight')
    ok(inf('weight') === 'mass' && inf('2 * weight') === 'mass' && inf('-weight') === 'mass' && inf('weight / 2') === 'mass' && inf('(reps + 1) * weight') === 'mass', 'one measured column times numbers and plain columns')
    ok(inf('weight / reps') === null && inf('reps / weight') === null, 'a division by a column, or by the measure, is not one figure of it')
    ok(inf('weight + 5') === null && inf('weight - reps') === null && inf('weight * dist') === null && inf('weight * weight') === null, 'a sum with a measure, or two measures multiplied, is none')
    ok(inf('reps * sets') === null && inf('temp * 2') === null && inf('mins * 2') === null, 'no measured column, temperature (affine), a duration with a dimension: none')
    ok(inf('reps *') === null && inf('') === null && inf('nope * weight') === null && dataset.inferRollupDimension('reps * weight', []) === null, 'nothing that parses against the columns, none')
    ok(dataset.inferRollupDimension('reps * weight', [{ key: '', label: 'Reps', type: 'number' }, { key: '', label: 'Weight', type: 'number', dimension: 'mass' }]) === 'mass', 'draft rows, keyed by their names')

    // ---- serializeFields ⇄ fieldsToRows for a measured column ----
    const row = (extra) => ({ id: 'w', key: '', label: 'Weight', type: 'number', unit: '', scale: 1, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: true, ...extra })
    for (const [system, pick, pinned] of [['metric', 'kg', null], ['metric', 'lb', 'lb'], ['imperial', 'lb', null], ['imperial', 'kg', 'kg'], ['metric', 'oz', 'oz']]) {
      const ser = dataset.serializeFields([row({ dimension: 'mass', unitPick: pick, unit: 'kg', scale: 3 })], { system })
      const want = { key: 'weight', label: 'Weight', type: 'number', required: true, dimension: 'mass', unit: 'g', scale: 1 }
      if (pinned) want.unitOverride = pinned
      ok(deq(ser, [want]), `${system} · ${pick}: serializeFields writes the base unit${pinned ? ' and the pin' : ''}: ${JSON.stringify(ser)}`)
      const back = dataset.fieldsToRows(ser, () => 'r', { system })
      ok(back[0].dimension === 'mass' && back[0].unitPick === pick && back[0].unit === '' && back[0].scale === U.decimalsFor(pick), `${system} · ${pick}: fieldsToRows reads the pick back: ${JSON.stringify(back[0])}`)
      ok(same(dataset.serializeFields(back, { system }), ser), `${system} · ${pick}: fields → rows → fields round-trips`)
    }
    pin('imperial')
    ok(dataset.fieldsToRows([{ key: 'w', label: 'W', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }], () => 'r')[0].unitPick === 'lb', 'the viewer system is the default')
    pin('metric')
    ok(dataset.fieldsToRows([{ key: 'w', label: 'W', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }], () => 'r')[0].unitPick === 'kg', 'on either system')
    const freeRows = dataset.fieldsToRows([{ key: 'w', label: 'W', type: 'number', unit: 'kg', scale: 1 }], () => 'r')
    ok(same(Object.keys(freeRows[0]), ['id', 'key', 'label', 'type', 'unit', 'scale', 'rating', 'vocabulary', 'required']), 'a free-text column gains no key')
    ok(same(dataset.serializeFields([row({ dimension: 'area', unit: 'm2', scale: 0 })]), [{ key: 'weight', label: 'Weight', type: 'number', required: true, unit: 'm2', scale: 0 }]), 'an unknown dimension is free text')
    ok(same(dataset.serializeFields([row({ type: 'duration', dimension: 'mass', unitPick: 'kg', unit: '', scale: 0 })]), [{ key: 'weight', label: 'Weight', type: 'duration', required: true, scale: 0 }]), 'only a number column measures')
    ok(!('dimension' in dataset.fieldsToRows([{ key: 'm', type: 'duration', dimension: 'mass' }], () => 'r')[0]), 'a stored duration with a dimension reads as it was')
    ok(dataset.detailOf(row({ dimension: 'mass', unitPick: 'lb' })) === 'lb · required' && dataset.detailOf(row({ dimension: 'distance', unitPick: 'km', required: false })) === 'km · optional', 'detailOf a measured row: its unit, no step')
    ok(dataset.detailOf({ type: 'number', unit: 'kg', scale: 1, required: true }) === 'kg · step 0.1 · required', 'a free-text one as before')

    // ---- rollups ----
    const fields = [
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 },
    ]
    const rolled = dataset.serializeRollups([{ label: 'Volume', expr: 'reps * weight', unit: 'kg', scale: 2 }, { label: 'Odd', expr: 'weight + 5', unit: 'kg' }], ['reps', 'weight'], fields)
    ok(same(rolled, [{ key: 'volume', expr: 'reps * weight', label: 'Volume', dimension: 'mass', unit: 'g' }, { key: 'odd', expr: 'weight + 5', label: 'Odd', unit: 'kg' }]), `a measured rollup writes its dimension and the base unit, no typed unit or scale: ${JSON.stringify(rolled)}`)
    ok(same(dataset.serializeRollups([{ label: 'Volume', expr: 'reps * weight' }], ['reps', 'weight']), [{ key: 'volume', expr: 'reps * weight', label: 'Volume' }]), 'without its columns, as before')
    const rr = dataset.rollupsToRows(rolled, () => 'r')
    ok(same(rr[0], { id: 'r', key: 'volume', label: 'Volume', expr: 'reps * weight' }) && rr[1].unit === 'kg', `a measured rollup's base unit stays out of its row: ${JSON.stringify(rr)}`)
    ok(same(dataset.serializeRollups([{ ...rr[0], expr: 'weight + reps' }], ['reps', 'weight'], fields), [{ key: 'volume', expr: 'weight + reps', label: 'Volume' }]), 'edited so it no longer measures, it writes no "g"')
    ok(same(dataset.serializeRollups(rr, ['reps', 'weight'], fields), rolled), 'rollups round-trip')

    // ---- the composer and the printers (a ride, 5230 m) ----
    const rides = tracker('dataset', 'rides', {
      name: 'Rides',
      inputMethod: 'form',
      fields: [
        { key: 'route', label: 'Route', type: 'text' },
        { key: 'dist', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3, required: true },
        { key: 'laps', label: 'Laps', type: 'number', scale: 0 },
      ],
      rollups: [{ key: 'total', label: 'Total', expr: 'laps * dist', dimension: 'distance', unit: 'm' }],
    })
    const F = rides.value.fields
    const e1 = entry(rides, { date: day(-5), fields: [{ key: 'route', text: 'Hill loop' }, { key: 'dist', value: 5230000 }, { key: 'laps', value: 2 }] })
    const e2 = entry(rides, { date: day(-3), fields: [{ key: 'route', text: 'Long way' }, { key: 'dist', value: 10000000 }] })
    const R = {
      metric: { fig: '5.23', unit: 'km', typed: '5.23', best: '10.00 km' },
      imperial: { fig: '3.25', unit: 'mi', typed: '3.25', best: '6.21 mi' },
    }
    for (const system of ['metric', 'imperial']) {
      pin(system)
      const r = R[system]
      ok(dataset.fieldDisplay(F[1], e1.value.fields[1], rides) === `${r.fig} ${r.unit}`, `${system}: fieldDisplay reads ${r.unit}: ${dataset.fieldDisplay(F[1], e1.value.fields[1], rides)}`)
      ok(dataset.fieldFigure(F[1], e1.value.fields[1], rides) === r.fig, `${system}: fieldFigure is bare`)
      ok(dataset.fieldHead(F[1], rides) === `Distance (${r.unit})` && dataset.fieldKeyLine(F[1], rides) === `Distance (${r.unit}) *`, `${system}: the head and the label name the reader's unit`)
      ok(dataset.rowLine(F, e1, { tracker: rides }) === `Hill loop · ${r.fig} ${r.unit} · 2`, `${system}: rowLine: ${dataset.rowLine(F, e1, { tracker: rides })}`)
      ok(dataset.fieldDisplay(F[2], e1.value.fields[2], rides) === '2' && dataset.fieldHead(F[2], rides) === 'Laps', `${system}: a free-text column beside it as before`)
      const d = dataset.rowToDraft(F, e1, { tracker: rides })
      ok(same(d, { route: 'Hill loop', dist: r.typed, laps: '2' }), `${system}: rowToDraft in the reader's unit: ${JSON.stringify(d)}`)
      ok(same(dataset.draftToFields(F, d, { tracker: rides, seed: e1 }), e1.value.fields), `${system}: saved unchanged, 5230 m stays 5230 m`)
      ok(same(dataset.missingRequired(F, { route: 'x', dist: '' }, { tracker: rides }), [{ key: 'dist', label: 'Distance' }]) && same(dataset.missingRequired(F, d, { tracker: rides }), []), `${system}: missingRequired`)
      ok(same(dataset.bestPerField(F, [e1, e2], rides), [`Distance ${r.best}`]), `${system}: bestPerField: ${dataset.bestPerField(F, [e1, e2], rides)}`)
      const bn = dataset.bestByName(F, [e1, e2], { tracker: rides })
      ok(bn.length === 2 && bn[0].startsWith(`Long way ${r.best} (`) && bn[1].startsWith(`Hill loop ${r.fig} ${r.unit} (`), `${system}: bestByName compares stored figures: ${JSON.stringify(bn)}`)
    }
    pin('imperial')
    ok(dataset.draftToFields(F, { dist: '3.3' }, { tracker: rides, seed: e1 })[0].value === 5310835, 'imperial: a typed 3.3 mi stores 5310835 (mm)')
    ok(dataset.draftToFields(F, { dist: '3.25' }, { tracker: rides })[0].value === 5230368, 'without the seed, 3.25 mi is 5230.368 m')
    pin('metric')
    ok(dataset.draftToFields(F, { dist: '5.23' }, { tracker: rides, seed: e1 })[0].value === 5230000, 'metric: 5.23 km')
    // Without a tracker (or for a free-text column): exactly the old words.
    ok(dataset.fieldDisplay(F[1], e1.value.fields[1]) === '5,230 m' && dataset.fieldHead(F[1]) === 'Distance (m)' && dataset.rowToDraft(F, e1).dist === '5230', 'no tracker, the record as it is')
    ok(same(dataset.draftToFields(F, { dist: '5230' }), [{ key: 'dist', value: 5230000 }]), 'and typed in its own unit')
    // The owner's pin: only the owner reads it.
    const lifts = tracker('dataset', 'lifts', { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb' }] })
    const lv = { key: 'weight', value: 800000 }
    pin('metric', 'did:plc:test')
    ok(dataset.fieldDisplay(lifts.value.fields[0], lv, lifts) === '176.4 lb' && dataset.fieldHead(lifts.value.fields[0], lifts) === 'Weight (lb)', 'the owner reads their pin')
    pin('metric', 'did:plc:someone')
    ok(dataset.fieldDisplay(lifts.value.fields[0], lv, lifts) === '80.0 kg', 'everyone else their own system (D-25)')
    pin('imperial', 'did:plc:someone')
    ok(dataset.fieldDisplay(lifts.value.fields[0], lv, lifts) === '176.4 lb', 'on either side')
    U.setUnitsViewer({ did: null })
    // The headline measure says how to print itself.
    const hm = dataset.headlineMeasure(F, rides.value.rollups)
    ok(hm.kind === 'rollup' && same(hm.opts, { field: { rollup: 'total' } }) && same(dataset.headlineMeasure(F, []).opts, { field: 'dist' }), 'headlineMeasure carries its figures opts')

    // ---- quick picks and buildFields for a measured amount ----
    const km = U.measureOfSpec({ dimension: 'distance' })
    for (const unit of ['km', 'mi', 'm', 'yd']) {
      const rows = draftM.deserializePresets([{ id: 'a', label: 'Easy', value: 5000000, op: 'set' }, { id: 'b', value: 1234567, op: 'add' }], 3, { measure: km, unit })
      const back = draftM.serializePresets(rows, 3, { measure: km, unit })
      ok(same(back.map((p) => p.value), [5000000, 1234567]) && back[0].label === 'Easy', `${unit}: picks read in the unit and come back to the same integer: ${JSON.stringify(rows.map((r) => r.value))}`)
    }
    // A °F pick that adds is a difference, one that sets a temperature.
    const heat = U.measureOfSpec({ dimension: 'temperature' })
    const inF = { measure: heat, unit: '°F' }
    const steps = draftM.serializePresets([{ id: 'a', value: '1', op: 'add' }, { id: 'b', value: '-1.8', op: 'add' }, { id: 'c', value: '68', op: 'set' }], 2, inF)
    ok(same(steps.map((p) => p.value), [56, -100, 2000]), `+1 °F is 0.56 °C more, 68 °F is 20 °C: ${JSON.stringify(steps.map((p) => p.value))}`)
    const kept = [...Array(601)].map((_, i) => ({ id: `p${i}`, value: i - 300, op: i % 2 ? 'add' : 'set' }))
    ok(same(draftM.serializePresets(draftM.deserializePresets(kept, 2, inF), 2, inF).map((p) => p.value), kept.map((p) => p.value)), 'and every stored one comes back to the same integer')
    ok(draftM.deserializePresets([{ value: 100, op: 'add' }], 2, inF).map((p) => Number(p.value).toFixed(1))[0] === '1.8', 'a stored degree more reads 1.8 °F, not 33.8')
    const bath = { ...draftM.EMPTY_DRAFT, substrate: 'number', inputMethod: 'value', name: 'Bath', config: { dimension: 'temperature', unitPick: '°F', presets: [{ id: 'a', value: '1', op: 'add' }, { id: 'c', value: '68', op: 'set' }] } }
    ok(draftM.specReadBack(bath).find(([k]) => k === 'quick picks')[1] === '1 · 68', 'read back as typed')
    ok(draftM.deserializePresets([{ value: 5000000 }], 3, { measure: km, unit: 'km' })[0].value === '5', 'a pick in km: "5"')
    ok(same(draftM.serializePresets([{ id: 'x', value: '30' }], 1), [{ id: 'x', value: 300, op: 'set' }]), 'without a measure, as before')
    const runDraft = (config, extra = {}) => ({ ...draftM.EMPTY_DRAFT, substrate: 'number', inputMethod: 'value', name: 'Run', config, ...extra })
    const mc = { dimension: 'distance', unitPick: 'mi', unit: 'km', scale: 2, presets: [{ id: 'p', label: 'Easy', value: '3.1', op: 'set' }] }
    const imp = draftM.buildFields(runDraft(mc), { now: NOW, system: 'imperial' })
    ok(deq(imp, { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, presets: [{ id: 'p', value: 4988966, op: 'set', label: 'Easy' }] }), `imperial, picked mi: no pin, picks in metres: ${JSON.stringify(imp)}`)
    const met = draftM.buildFields(runDraft(mc), { now: NOW, system: 'metric' })
    ok(met.unitOverride === 'mi' && met.unit === 'm' && met.scale === 3 && met.presets[0].value === 4988966, `metric, picked mi: pinned: ${JSON.stringify(met)}`)
    const nopick = draftM.buildFields(runDraft({ dimension: 'distance', unitPick: 'kg', presets: [{ id: 'p', value: '5', op: 'set' }] }), { now: NOW, system: 'metric' })
    ok(!('unitOverride' in nopick) && nopick.presets[0].value === 5000000, 'a pick that is not a unit of it falls back to the system\'s')
    const conn = draftM.buildFields(runDraft(mc, { connection: { collection: 'app.bsky.feed.post', metric: 'count' } }), { now: NOW, system: 'metric' })
    ok(!('dimension' in conn) && conn.unit === 'km' && conn.scale === 2, 'a connected draft never measures')
    for (const im of ['counter', 'toggle', 'rating']) ok(!('dimension' in draftM.buildFields(runDraft(mc, { inputMethod: im }), { now: NOW })), `a ${im} never measures`)
    const freeRun = draftM.buildFields(runDraft({ unit: ' km ', scale: '1', presets: [{ id: 'p', value: '3', op: 'set' }] }), { now: NOW })
    ok(same(freeRun, { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, presets: [{ id: 'p', value: 30, op: 'set' }] }), 'a free-text amount as before')
    const dsRec = draftM.buildFields(
      { ...draftM.EMPTY_DRAFT, substrate: 'dataset', name: 'Lifts', config: { fields: [{ label: 'Reps', type: 'number' }, row({ dimension: 'mass', unitPick: 'kg' })], rollups: [{ label: 'Volume', expr: 'reps * weight' }] } },
      { now: NOW, system: 'imperial' },
    )
    ok(deq(dsRec.fields[1], { key: 'weight', label: 'Weight', type: 'number', required: true, dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'kg' }) && same(dsRec.rollups, [{ key: 'volume', expr: 'reps * weight', label: 'Volume', dimension: 'mass', unit: 'g' }]), `a form's measured column and its rollup: ${JSON.stringify(dsRec)}`)

    // ---- the read-backs ----
    pin('imperial')
    const goalRun = runDraft({ dimension: 'distance', unitPick: 'mi' }, { goal: { type: 'reach', aggregation: 'sum', targetValue: 100000000 } })
    ok(draftM.previewReading(goalRun) === '62.14 mi' && draftM.summaryLine(goalRun) === 'Run · mi · reach 62.14', `imperial read-backs: ${draftM.previewReading(goalRun)} / ${draftM.summaryLine(goalRun)}`)
    ok(draftM.previewReading({ ...goalRun, config: { dimension: 'distance', unitPick: 'km' } }) === '100 km', 'in the pick')
    const rbk = draftM.specReadBack({ ...goalRun, config: { ...goalRun.config, presets: [{ id: 'a', value: '3.1', op: 'set' }] } })
    ok(rbk.find(([k]) => k === 'unit')[1] === 'mi · distance' && rbk.find(([k]) => k === 'quick picks')[1] === '3.1', `specReadBack: ${JSON.stringify(rbk)}`)
    const lgoal = { ...draftM.EMPTY_DRAFT, substrate: 'dataset', name: 'Lifts', config: { fields: [{ label: 'Reps', type: 'number' }, row({ dimension: 'mass', unitPick: 'kg' })], rollups: [{ label: 'Volume', expr: 'reps * weight' }] }, goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 4535924 } }
    ok(draftM.previewReading(lgoal) === '10,000 lb', `a measured rollup goal reads in the owner's unit: ${draftM.previewReading(lgoal)}`)
    pin('metric')

    // ---- a pasted spec carries the measure ----
    const mrun = tracker('number', 'mrun', { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, unitOverride: 'mi', presets: [{ id: 'a', label: 'Easy', value: 5000000, op: 'set' }], goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 100000000 } })
    const txt = spec.serializeSpec(mrun)
    ok(/\nmeasures: distance\n/.test(txt) && /\nunit pin: mi\n/.test(txt) && /\npreset: Easy = 5000\n/.test(txt), `the spec names the measure, figures in the base unit:\n${txt}`)
    const parsed = spec.parseSpec(txt)
    ok(parsed.ok && parsed.errors.length === 0 && parsed.value.config.dimension === 'distance' && parsed.value.config.unitOverride === 'mi', `it parses back: ${JSON.stringify(parsed.errors)}`)
    for (const system of ['metric', 'imperial']) {
      const dd = draftM.draftFromSpec(parsed, { system })
      ok(dd.config.dimension === 'distance' && dd.config.unitPick === 'mi' && !('unit' in dd.config), `${system}: a measured draft in the pin: ${JSON.stringify(dd.config)}`)
      const rebuilt = draftM.buildFields(dd, { now: NOW, system })
      const want = { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, presets: [{ value: 5000000, op: 'set', label: 'Easy' }] }
      if (system === 'metric') want.unitOverride = 'mi'
      ok(deq({ ...rebuilt, presets: rebuilt.presets.map(({ id, ...p }) => p), goal: undefined, visibility: undefined }, { ...want, goal: undefined, visibility: undefined }) && rebuilt.goal.targetValue === 100000000, `${system}: and rebuilds the record: ${JSON.stringify(rebuilt)}`)
    }
    const mcolTxt = spec.serializeSpec(tracker('dataset', 'l', { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb' }] }))
    ok(mcolTxt.includes('column: Weight - number g (1 dp) measures mass pin lb'), `a measured column's line: ${mcolTxt}`)
    const mcol = spec.parseSpec(mcolTxt).value.config.fields[0]
    ok(deq(mcol, { key: 'weight', label: 'Weight', type: 'number', unit: 'g', scale: 1, dimension: 'mass', unitOverride: 'lb' }), `and it parses back: ${JSON.stringify(mcol)}`)
    const dsd = draftM.draftFromSpec(spec.parseSpec(mcolTxt), { system: 'metric' })
    ok(dsd.config.fields[0].dimension === 'mass' && dsd.config.fields[0].unitPick === 'lb', 'a measured column comes back as a measured row')
    const bad = spec.parseSpec('name: x\ninput: value\nmeasures: area\nunit pin: mi').errors
    ok(bad.length === 2 && bad.every((e) => /^[A-Z]/.test(e) && noEmDash(e)), `an unknown measure is a sentence: ${JSON.stringify(bad)}`)
    ok(spec.parseSpec('name: x\ninput: counter\nmeasures: distance').errors.length === 1 && !('dimension' in spec.parseSpec('name: x\ninput: counter\nmeasures: distance').value.config), 'only an amount measures')
    ok(spec.parseSpec('name: x\ninput: value\nmeasures: weight\nunit: kg\ndecimals: 0\npreset: a = 5').value.config.presets[0].value === 50, 'a measure fixes the unit and decimals (weight: grams at 1 place)')
    ok(spec.parseSpec('column: Feel - rating measures mass').errors.length === 1, 'a rating column never measures')
    const connected = spec.parseSpec('name: x\ninput: value\nmeasures: distance\nunit: km\nconnection: app.bsky.feed.post count')
    ok(connected.errors.length === 1 && !('dimension' in connected.value.config) && connected.value.config.unit === 'km', 'a connected one never measures')

    // ---- presets: the explicit ones, on both systems ----
    for (const system of ['metric', 'imperial']) {
      pin(system)
      const runF = draftM.presetFields(PRESETS['athlete-run'], { now: NOW })
      ok(runF.dimension === 'distance' && runF.unit === 'm' && runF.scale === 3 && runF.goal.targetValue === 100000000 && !('unitOverride' in runF), `${system}: athlete-run: m at 3, 100 km stored in metres: ${JSON.stringify(runF)}`)
      const rain = draftM.presetFields(PRESETS['farmer-rain'], { now: NOW })
      ok(rain.dimension === 'length' && rain.unit === 'm' && rain.scale === 4 && (system === 'metric' ? rain.unitOverride === 'mm' : !('unitOverride' in rain)), `${system}: farmer-rain: millimetres pinned on metric only: ${JSON.stringify(rain)}`)
      // A goal for the year (D-60) is a round figure where its owner reads
      // it. NOW is 19 September: 104 of the year's 365 days are left. 500 kg
      // × 104/365 = 142.5, so 140 kg (1,400,000 at a tenth of a gram);
      // 1,102.3 lb × 104/365 = 314.1, so 310 lb, which is 140,613.6 g.
      const harvest = draftM.presetFields(PRESETS['farmer-harvest'], { now: NOW })
      ok(harvest.dimension === 'mass' && harvest.unit === 'g' && harvest.scale === 1 && harvest.name === 'Crop yield', `${system}: farmer-harvest: a weight in grams, its name as written`)
      ok(harvest.goal.targetValue === (system === 'metric' ? 1400000 : 1406136) && harvest.goal.deadline === dates.dayStamp('2026-12-31') && harvest.goal.startDate === dates.dayStamp('2026-09-19'), `${system}: its 500 kg a year as ${system === 'metric' ? '140 kg' : '310 lb'} by 31 December: ${JSON.stringify(harvest.goal)}`)
      ok(deq(buildPresetFields(PRESETS['farmer-harvest'], { now: NOW, system }).goal, harvest.goal), `${system}: the catalogue’s own builder writes the same goal`)
      // 50 kg a year: 14.2, so 14 kg; 110.2 lb × 104/365 = 31.4, so 31 lb, 14,061.4 g.
      const garden = draftM.presetFields(PRESETS['gardener-harvest'], { now: NOW })
      ok(garden.dimension === 'mass' && garden.goal.targetValue === (system === 'metric' ? 140000 : 140614), `${system}: gardener-harvest: ${garden.goal.targetValue}`)
      const str = draftM.presetFields(PRESETS['athlete-strength'], { now: NOW })
      const w = str.fields.find((f) => f.key === 'weight')
      ok(deq(w, { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }), `${system}: athlete-strength's weight column: ${JSON.stringify(w)}`)
      ok(same(str.rollups, [{ key: 'volume', expr: 'sets * reps * weight', label: 'Volume', dimension: 'mass', unit: 'g' }]), `${system}: its volume is a weight`)
      ok(deq(str.goal, { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }), `${system}: and its goal is three sessions a week: ${JSON.stringify(str.goal)}`)
      // A goal on a measured total (no catalogue preset has one now, so one
      // written here): 10,000 kg is grams at scale 0, from either builder.
      const lifts = { id: 'x-lifts', substrate: 'dataset', name: 'Lifts', fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'kg' }], rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight', dimension: 'mass' }], goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 10000 } }
      const lf = draftM.presetFields(lifts, { now: NOW })
      ok(lf.goal.basis === 'rollup' && lf.goal.targetValue === 10000000 && deq(buildPresetFields(lifts, { now: NOW, system }).goal, lf.goal), `${system}: a total’s 10,000 kg target in grams at scale 0: ${lf.goal.targetValue}`)
      const d = draftM.draftFromPreset(PRESETS['athlete-run'], { now: NOW })
      ok(d.config.dimension === 'distance' && d.config.unitPick === (system === 'metric' ? 'km' : 'mi') && !('unit' in d.config), `${system}: athlete-run's draft is measured in the owner's unit`)
      // Quick picks on a measured amount (none in the catalogue now: the
      // Running chip as it was before it became a workout, D-60).
      const kmPicks = { id: 'x-km', substrate: 'number', inputMethod: 'value', name: 'Running', dimension: 'distance', unit: 'km', presets: [{ id: 'easy', label: '5 km', value: 5, op: 'set' }, { id: 'long', label: '10 km', value: 10, op: 'set' }] }
      const ideaRun = draftM.draftFromPreset(kmPicks, { now: NOW })
      const pickRows = ideaRun.config.presets
      ok(same(pickRows.map((r) => r.label), ['5 km', '10 km']), `${system}: Running's labels stay as written`)
      ok(system === 'metric' ? same(pickRows.map((r) => r.value), ['5', '10']) : Math.abs(Number(pickRows[0].value) - 3.10686) < 1e-4, `${system}: its picks read in the owner's unit: ${JSON.stringify(pickRows.map((r) => r.value))}`)
      ok(same(draftM.buildFields(ideaRun, { now: NOW }).presets.map((p) => p.value), [5000000, 10000000]), `${system}: and store in metres`)
      for (const id of ['gen-sleep', 'gen-steps', 'writer-words', 'athlete-rhr', 'cook-grocery', 'musician-minutes', 'music-artists']) {
        ok(!('dimension' in draftM.presetFields(PRESETS[id], { now: NOW })), `${system}: ${id} keeps its own word`)
      }
    }
    ok(presetPickedUnit(PRESETS['farmer-rain'], 'imperial') === 'in' && presetPickedUnit(PRESETS['athlete-run'], 'metric') === 'km' && presetPickedUnit(PRESETS['gen-sleep']) === null, 'presetPickedUnit')
    ok(presetBaseStored(100, PRESETS['athlete-run']) === 100000000 && presetBaseStored(500, PRESETS['farmer-harvest']) === 5000000, 'presetBaseStored')
    // The first-run Running chip is the run workout, its distance a column.
    const chip = draftM.presetFields(IDEAS.find((i) => i.key === 'running').preset, { now: NOW })
    ok(chip.entryMode === 'workout' && chip.sport === 'run' && deq(chip.fields.find((f) => f.key === 'distance'), { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 }) && chip.goal.key === 'distance', 'the Running chip: a workout whose goal reads its distance')
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
})

/* ==========================================================================
   14. game.js ⇐ GameDetail.jsx, GameScorecardSheet.jsx
   ========================================================================== */

group('games', () => {
  ok(game.liveMatchRkey(eOf(darts)) === 'live1' && game.liveMatchRkey([]) === null, 'the match in play')
  ok(game.scoreScale(darts) === 0 && game.scoreScale({ value: { scoring: { key: 's', aggregation: 'count' }, roundFields: [{ key: 's', scale: 2 }] } }) === 0 && game.scoreScale({ value: { scoring: { key: 's' }, roundFields: [{ key: 's', scale: 2 }] } }) === 2, 'scoreScale')
  ok(game.resultModeOf(darts) === 'manual' && game.resultModeOf({ value: { format: 'versus' } }) === 'derived' && game.resultModeOf({ value: { format: 'solo' } }) === 'none', 'the result-mode default')
  ok(game.scoreWord(darts) === 'score' && game.scoreWord({ value: { scoring: { aggregation: 'count' } } }) === 'rounds', 'scoreWord')
  const rec = game.matchRecord(darts, eOf(darts))
  ok(rec.played === 3 && rec.unfinished === 1 && rec.wins === 1 && rec.losses === 1 && rec.draws === 0 && rec.winPct === 50, `the record: ${JSON.stringify(rec)}`)
  ok(rec.best === 301 && rec.bestText === '301 score', 'the best score')
  ok(rec.headToHead.length === 1 && rec.headToHead[0].opponent === 'Sam', 'head to head')
  const golf = { ...darts, value: { ...darts.value, scoring: { key: 'score', aggregation: 'sum', direction: 'low' } } }
  ok(game.matchRecord(golf, eOf(darts)).best === 90, 'a low game takes its lowest')
  ok(game.recordLine(3, 1) === '3–1' && game.recordLine(3, 1, 2) === '3–1–2', 'recordLine')
  ok(game.matchReading(darts, eOf(darts)[0]) === 'Won' && game.matchReading(darts, eOf(darts)[1]) === 'Lost', 'a finished match reads its result')
  ok(game.matchReading(darts, eOf(darts)[2]) === '121–98' && noEmDash(game.matchReading(darts, eOf(darts)[2])), 'an unfinished match reads its score, no em dash')
  ok(game.matchReading(darts, { ...eOf(darts)[2], rkey: 'live1' }, { liveRkey: 'live1' }) === 'In play · 121–98', 'the match in play says so, never like a finished one')
  ok(game.matchReading({ value: { format: 'versus' } }, { rkey: 'x', value: {} }, { liveRkey: 'x' }) === 'In play' && game.matchReading({ value: {} }, { rkey: 'y', value: {} }) === 'Unfinished', 'no score yet')
  ok(game.readingOf === game.matchReading, 'readingOf is matchReading')
  // Its rounds counted, which needs no column: read as the scorecard totals it.
  const counted = (scoring, format = 'solo') => ({ value: { format, scoring, roundFields: [] } })
  const three = { rkey: 'c', value: { date: '2026-10-18', rounds: [{ index: 0 }, { index: 1 }, { index: 2 }] } }
  const byCount = { aggregation: 'count' }
  ok(game.matchReading(counted(byCount), three) === '3' && gameScorecard.matchTotals(counted(byCount), three).mineText === '3', 'a match scored by its rounds reads them')
  ok(game.matchReading(counted(byCount, 'versus'), three) === '3–3' && game.matchReading(counted(byCount), three, { liveRkey: 'c' }) === 'In play · 3', '…against someone, and in play')
  ok(game.matchRecord(counted(byCount), [{ rkey: 'd', value: { ...three.value, endedAt: '2026-10-18T10:00:00Z' } }]).bestText === '3 rounds', '…and has a best')
  ok(game.matchReading(counted({ aggregation: 'sum' }), three) === 'Unfinished' && game.matchRecord(counted({}), [three]).best === null, 'with no column to add up it has no score')
  ok(game.derivedResult({ value: { ...counted(byCount, 'versus').value, resultMode: 'derived' } }, three) === null, 'and it still ends with no result of its own')
  ok(game.matchWho(darts, eOf(darts)[0]) === 'vs Sam · 2 rounds' && game.matchWho({ value: { format: 'solo' } }, { value: {} }) === 'Solo', 'matchWho')
  const derivedT = { ...darts, value: { ...darts.value, resultMode: 'derived' } }
  ok(game.derivedResult(derivedT, eOf(darts)[2]) === 'win' && game.derivedResult(derivedT, null) === null && game.derivedResult({ value: { format: 'solo' } }, eOf(darts)[2]) === null, 'derivedResult')
  ok(same(game.endButton('manual', null, null), { label: 'Pick a result', disabled: true, result: null }), 'a manual end needs a pick')
  ok(same(game.endButton('manual', 'draw', 'win'), { label: 'End as a draw', disabled: false, result: 'draw' }), 'a manual end records the pick')
  ok(game.endButton('derived', null, 'win').label === 'End as a win' && game.endButton('derived', null, null).label === 'End the match' && game.endButton('none').label === 'End the match', 'a derived end says what it records')
})

/* ==========================================================================
   15. charts.js ⇐ insightsView.js, WidgetSheet.jsx, DashboardWidget.jsx
   ========================================================================== */

group('charts', () => {
  ok(charts.computeStat('rate', charts.projectSeries('number', eOf(floss), floss).entries, 0, '', floss).sublabel === '2 of 3 days met', 'the rate in words')
  ok(charts.hasReading([{ empty: true }, { empty: false }]) && !charts.hasReading([{ empty: true }]), 'hasReading')
  // The re-tint: insightsView's four opacity steps, named as label roles.
  ok(same(charts.CELL_ROLES, ['solid', 'mark', 'mid', 'soft']), 'CELL_ROLES')
  ok(same([[0, 10], [null, 10], [5, 0], [10, 10], [8, 10], [6, 10], [3, 10], [1, 10]].map(([v, top]) => charts.cellTint(v, top)), [null, null, 'solid', 'solid', 'solid', 'mark', 'mid', 'soft']), 'cellTint by quarter of the busiest day; nothing is no tint')
  ok(same(charts.TYPE_WORDS('list', 'line').map((o) => o.id), ['heatmap', 'line', 'bar', 'stat', 'distribution']) && charts.TYPE_WORDS('number', 'area').some((o) => o.id === 'area'), 'TYPE_WORDS')
  ok(same(charts.datasetSources(strength).map((o) => o.id), ['count', 'field:reps', 'field:weight', 'rollup:volume']), 'datasetSources')
  ok(same(charts.chartableTrackers([...trackers, { ...run, space: 'at://x' }]).map((t) => t.value.name), live.filter((t) => ['number', 'time', 'list', 'dataset'].includes(t.substrate)).map((t) => t.value.name)), 'chartableTrackers leaves out games, projects, archived and space trackers')
  ok(same(charts.widgetConfig({ type: 'bar', rangeDays: 90, period: 'month', aggregation: 'mean', showGoal: true }), { rangeDays: 90, period: 'month', aggregation: 'mean', showGoal: true }), 'widgetConfig for bars')
  ok(same(charts.widgetConfig({ type: 'stat', stat: 'best', isDataset: true, source: 'field:weight' }), { stat: 'best', basis: 'field', fieldKey: 'weight' }), 'widgetConfig for a dataset figure')
  ok(same(charts.widgetConfig({ type: 'heatmap' }), { rangeDays: undefined }) && same(charts.widgetConfig({ type: 'distribution', isDataset: true }), {}), 'widgetConfig defaults')
  ok(charts.sourceOf({ basis: 'rollup', fieldKey: 'volume' }) === 'rollup:volume' && charts.sourceOf({}) === 'count', 'sourceOf')

  const w = (type, tr, config = {}, title) => ({ value: { type, tracker: tr?.uri, title, config } })
  const m1 = charts.widgetModel(w('stat', run, { stat: 'total' }), run, eOf(run))
  ok(m1.kindWord === 'Total' && m1.scope === null && m1.headline.value === '26.8' && m1.body === null && m1.share.valueText === '26.8 km', `a figure widget: ${JSON.stringify(m1.headline)}`)
  const m2 = charts.widgetModel(w('bar', water, { period: 'week', aggregation: 'sum', showGoal: true }), water, eOf(water))
  ok(m2.kindWord === 'Weekly bars' && m2.scope === null && m2.body.kind === 'bars' && m2.body.goal === 8, `a bar widget: ${JSON.stringify(m2.body).slice(0, 120)}`)
  ok(charts.widgetModel(w('bar', water, { rangeDays: 30 }), water, eOf(water)).scope === '30 days', 'a ranged widget names its range')
  const m3 = charts.widgetModel(w('distribution', reading), reading, eOf(reading))
  ok(m3.kindWord === 'Categories' && m3.body.kind === 'distribution' && m3.body.valueKey === 'seconds' && m3.isTime, 'a time split')
  ok(charts.widgetModel(w('distribution', meals), meals, eOf(meals)).body.data[0].label === 'Curry', 'a choice split')
  const m4 = charts.widgetModel(w('heatmap', garden, { rangeDays: 10 }), garden, eOf(garden))
  ok(m4.body.kind === 'heatmap' && m4.body.weeks === 4 && m4.kindWord === 'Calendar', 'a calendar widget')
  const m5 = charts.widgetModel(w('line', weight, {}, 'Body'), weight, eOf(weight))
  ok(m5.heading === 'Body' && m5.kindWord === 'Days' && m5.body.kind === 'days' && !m5.body.area, 'a line widget is a day series')
  ok(charts.widgetModel(w('area', oldOne), oldOne, []).body.kind === 'empty', 'nothing logged says so')
  const m6 = charts.widgetModel(w('line', null), null, [])
  ok(m6.missing && m6.body.kind === 'missing' && m6.body.text.includes('tracker') && noEmDash(m6.body.text), 'a deleted tracker says so')
  const m7 = charts.widgetModel(w('stat', reading, { stat: 'total' }), reading, eOf(reading))
  ok(m7.headline.value === '2h 06m' && m7.share.valueText === '2h 06m', `a time figure reads as a duration in the spec's voice: ${m7.headline.value}`)
  ok(m3.body.format(3960) === '1h 06m' && m3.fmt(3960) === '1h 06m', 'a time split and its axis say 1h 06m')
})

/* ==========================================================================
   16. completions.js ⇐ GoalWatcher.jsx
   ========================================================================== */

group('completions', () => {
  const s0 = completions.completionSnapshot(trackers, entriesByTracker)
  ok(completions.completionEvents(null, s0, trackers).length === 0, 'the first snapshot celebrates nothing')
  ok(completions.completionEvents(s0, s0, trackers).length === 0, 'nothing changed, nothing new')
  ok(!s0.met.has(oldOne.uri) && s0.streaks.has(floss.uri), 'archived trackers are skipped; yes-or-no streaks are watched')

  // Water reaches 8 today: its goal is met; the kitchen's linked step completes the project.
  const allDone = { ...kitchen, value: { ...kitchen.value, milestones: kitchen.value.milestones.map((m) => (m.trackerUri ? m : { ...m, done: true })) } }
  const before = [...trackers.filter((t) => t !== kitchen), allDone]
  const waterLow = { ...entriesByTracker, [water.uri]: [entry(water, { date: day(0), value: 3 })] }
  const waterHigh = { ...entriesByTracker, [water.uri]: [entry(water, { date: day(0), value: 8 })] }
  const a = completions.completionSnapshot(before, waterLow)
  const b = completions.completionSnapshot(before, waterHigh)
  const ev = completions.completionEvents(a, b, before)
  ok(ev.some((x) => x.kind === 'goal' && x.uri === water.uri), `a goal met is a completion: ${JSON.stringify(ev)}`)
  ok(ev.some((x) => x.kind === 'project' && x.uri === kitchen.uri), 'a linked step finishing the project is a completion')

  // A floss streak crossing 3 days (streaks read the real clock, so these are dated from it).
  const realDay = (n) => {
    const d = new Date()
    d.setDate(d.getDate() + n)
    return dates.dayKey(d)
  }
  const two = [entry(floss, { date: realDay(-2), value: 1 }), entry(floss, { date: realDay(-1), value: 1 })]
  const three = [...two, entry(floss, { date: realDay(0), value: 1 })]
  const sa = completions.completionSnapshot([floss], { [floss.uri]: two })
  const sb = completions.completionSnapshot([floss], { [floss.uri]: three })
  const se = completions.completionEvents(sa, sb, [floss])
  ok(se.some((x) => x.kind === 'streak' && x.milestone === 3), `a streak milestone is a completion: ${JSON.stringify(se)} (real clock: ${dates.dayKey()})`)
  // A tracker first seen already complete is not a transition.
  const fresh = completions.completionSnapshot([water], waterHigh)
  ok(completions.completionEvents({ met: new Map(), streaks: new Map() }, fresh, [water]).length === 0, 'first seen complete is not new')
  ok(completions.completionTitle({ kind: 'goal' }) === 'Goal reached' && completions.completionTitle({ kind: 'project' }) === 'Project complete' && completions.completionTitle({ kind: 'streak', milestone: 7 }) === '7-day streak', 'titles, no exclamation marks')
})

/* ==========================================================================
   17. import rules and the hooks, run against a stubbed store
   ========================================================================== */

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  esbuild = null
}

const PURE_TRACKER = ['dates', 'duration', 'num', 'clock', 'permalinks', 'project', 'kept', 'readings', 'trackers', 'folders', 'trackerSettings', 'goalText', 'goalForm', 'dataset', 'spec', 'trackerDraft', 'entryActions', 'timeEntry', 'game', 'charts', 'completions'].map((m) => `src/utils/${m}.js`)
const TRACKER_HOOKS = ['useTrackerDraft', 'useGoalForm', 'useArmedClock', 'useConnectionEditor', 'useCricketTurn', 'useStableRowIds', 'useImageDrafts', 'useRecordUri', 'useAppUpdater'].map((h) => `src/hooks/${h}.js`)
// The UI layers these models and hooks never reach: the primitives and the
// shell. For the utils that is architecture.md rule 10; for the hooks it is
// this script's own rule (other hooks may import src/app). The legacy UI they
// were salvaged from is gone.
const forbidden = (p) => p.startsWith('src/ui/') || p.startsWith('src/app/')

if (esbuild) {
  await groupAsync('import rules · the tracker models and hooks reach no UI layer', async () => {
    // permalinks reads the NSID table from trackerService (data-map §7.1), the
    // one kept import outside utils and constants a model may make; it brings
    // ownRepo.js, which it reads through.
    const allowed = (p) => p.startsWith('src/utils/') || p.startsWith('src/constants/') || p === 'src/services/trackerService.js' || p === 'src/services/ownRepo.js'
    for (const rel of [...PURE_TRACKER, ...TRACKER_HOOKS, 'src/utils/landingSample.js', 'src/utils/onboarding.js']) {
      let graph = {}
      try {
        const out = await esbuild.build({ entryPoints: [path.join(ROOT, rel)], bundle: true, write: false, format: 'esm', platform: 'browser', packages: 'external', metafile: true, logLevel: 'silent', absWorkingDir: ROOT })
        graph = out.metafile.inputs
      } catch (e) {
        ok(false, `${rel} bundles (${String(e?.message || e).slice(0, 300)})`)
        continue
      }
      // Walk the whole graph, the kept data layer (src/state) included: the
      // swap cut its couplings to the legacy UI (data-map §8).
      const seen = new Set([rel])
      const queue = [rel]
      while (queue.length) {
        const at = queue.shift()
        for (const imp of graph[at]?.imports || []) {
          if (imp.external || seen.has(imp.path)) continue
          seen.add(imp.path)
          queue.push(imp.path)
        }
      }
      const bad = [...seen].filter(forbidden)
      ok(bad.length === 0, `${rel} reaches nothing in src/ui or src/app${bad.length ? ` (${bad.join(', ')})` : ''}`)
      if (rel.startsWith('src/utils/')) {
        const impure = Object.keys(graph).filter((p) => !allowed(p))
        ok(impure.length === 0, `${rel} is pure${impure.length ? ` (${impure.join(', ')})` : ''}`)
      }
    }
  })
} else console.log('import rules  (skipped: esbuild is not installed)')

const HOOK_STORE = `
const G = () => globalThis.__hooks
const call = (name, ...args) => (G().calls.push([name, ...args]), G().returns[name] ? G().returns[name](...args) : undefined)
export const useTrackers = () => G().state
export const useClock = () => ({ running: G().state.runningTimer || null })
export const createTracker = async (...a) => call('createTracker', ...a)
export const refreshConnection = (...a) => call('refreshConnection', ...a)
export const backfillWithFeedback = async (...a) => call('backfillWithFeedback', ...a)
export const toggleFolderMember = (...a) => call('toggleFolderMember', ...a)
export const logNumber = async (...a) => call('logNumber', ...a)
export const applyPreset = async (...a) => call('applyPreset', ...a)
export const startClock = (...a) => call('startClock', ...a)
export const stopClock = async (...a) => call('stopClock', ...a)
export const connectTracker = async (...a) => call('connectTracker', ...a)
export const disconnectTracker = async (...a) => call('disconnectTracker', ...a)
export const updateTracker = async (...a) => call('updateTracker', ...a)
export const addLinkedMilestone = async (...a) => call('addLinkedMilestone', ...a)
export const addMilestone = async (...a) => call('addMilestone', ...a)
export const moveMilestone = async (...a) => call('moveMilestone', ...a)
export const relinkMilestone = async (...a) => call('relinkMilestone', ...a)
export const removeMilestone = async (...a) => call('removeMilestone', ...a)
export const renameMilestone = async (...a) => call('renameMilestone', ...a)
export const toggleMilestone = async (...a) => call('toggleMilestone', ...a)
export const trackerByUri = (uri) => (G().state.trackers || []).find((t) => t.uri === uri) || null
`
const HOOK_TOAST = 'export const pushToast = (...a) => ((globalThis.__hooks.action = a[3] || null), globalThis.__hooks.toasts.push(a[0]))'
const HOOK_AUTH = 'export const useAuth = () => globalThis.__hooks.auth'
const HOOK_IMAGES = `
export const MAX_ENTRY_IMAGES = 4
export async function uploadEntryImages(client, list) {
  globalThis.__hooks.calls.push(['uploadEntryImages', list.length])
  return list.map((d) => ({ alt: d.alt, image: { ref: d.id } }))
}
`

if (esbuild) {
  let H = null
  try {
    const custom = {
      'src/state/trackerStore.js': HOOK_STORE,
      'src/state/toastStore.js': HOOK_TOAST,
      'src/hooks/useAuth.js': HOOK_AUTH,
      'src/utils/images.js': HOOK_IMAGES,
    }
    const customAbs = Object.fromEntries(Object.entries(custom).map(([k, v]) => [path.join(ROOT, k), v]))
    const entry = `${['useTrackerDraft', 'useGoalForm', 'useArmedClock', 'useConnectionEditor', 'useCricketTurn', 'useStableRowIds', 'useImageDrafts', 'useProjectSteps'].map((h) => `export * from './${h}.js'`).join('\n')}\nexport { renderHook } from 'react'\n`
    const out = await esbuild.build({
      stdin: { contents: entry, loader: 'js', resolveDir: path.join(ROOT, 'src/hooks'), sourcefile: 'check-entry.js' },
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      plugins: [
        {
          name: 'mini-react-and-stubs',
          setup(build) {
            build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'mini' }))
            build.onLoad({ filter: /.*/, namespace: 'mini' }, () => ({ contents: MINI_REACT, loader: 'js' }))
            build.onResolve({ filter: /^\./ }, async (args) => {
              if (args.pluginData?.skip) return undefined
              const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
              if (customAbs[r.path] != null) return { path: r.path, namespace: 'custom' }
              return r
            })
            build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: customAbs[a.path], loader: 'js' }))
          },
        },
      ],
    })
    H = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  } catch (e) {
    ok(false, `the tracker hooks bundle for a run (${String(e?.message || e).replace(/data:text\S+/g, '<bundle>').slice(0, 400)})`)
  }

  if (H) {
    const G = (globalThis.__hooks = { calls: [], returns: {}, toasts: [], state: { trackers, entriesByTracker, folders: [] }, auth: { session: { did: 'did:plc:test', handle: 'me.test' }, oauthClient: { agent: { uploadBlob() {} } }, isAuthenticated: true } })
    const reset = () => {
      G.calls = []
      G.returns = {}
      G.toasts = []
    }
    const callsOf = (name) => G.calls.filter((c) => c[0] === name)

    await groupAsync('hooks · useStableRowIds', async () => {
      let list = ['a', 'b']
      const h = H.renderHook(() => H.useStableRowIds(list))
      h.render()
      const first = h.result.ids.slice()
      ok(first.length === 2 && first[0] !== first[1], 'a key per row')
      h.render()
      ok(same(h.result.ids, first), 'the same keys on the next render')
      h.result.onAdd()
      list = ['a', 'b', 'c']
      h.render()
      ok(h.result.ids[0] === first[0] && h.result.ids[1] === first[1] && !first.includes(h.result.ids[2]), 'an added row gets a new key, the rest keep theirs')
      const three = h.result.ids.slice()
      h.result.onRemove(0)
      list = ['b', 'c']
      h.render()
      ok(same(h.result.ids, three.slice(1)), 'a removed row takes its key with it')
      h.result.onMove(0, 1)
      list = ['c', 'b']
      h.render()
      ok(same(h.result.ids, [three[2], three[1]]), 'a moved row keeps its key')
      list = ['x']
      h.render()
      ok(h.result.ids.length === 1 && h.result.ids[0] === three[2], 'a shorter list keeps the keys that still line up')
    })

    await groupAsync('hooks · useProjectSteps: a removed step’s Undo', async () => {
      const step = (id, order) => ({ id, title: id, done: false, order })
      // Drawn a, b, c, d; the record holds them in another order.
      const shed = { uri: 'at://did:plc:test/app.ethogram.project/shed', rkey: 'shed', substrate: 'project', value: { name: 'Shed', milestones: [step('d', 3), step('b', 1), step('a', 0), step('c', 2)] } }
      const was = G.state.trackers
      const back = async (id, between) => {
        reset()
        G.state.trackers = [shed]
        const h = H.renderHook(() => H.useProjectSteps(shed))
        h.render()
        await h.result.remove(id)
        const left = { ...shed, value: { ...shed.value, milestones: shed.value.milestones.filter((m) => m.id !== id) } }
        G.state.trackers = [between ? between(left) : left]
        await G.action.onAction()
        const put = callsOf('updateTracker')[0]?.[2]?.milestones
        return put && [project.stepsInOrder(put).map((m) => m.id).join(''), put.map((m) => m.order).join('')]
      }
      for (const id of ['a', 'b', 'c', 'd']) ok(same(await back(id), ['abcd', '0123']), `${id} goes back where it was drawn, the steps numbered as drawn: ${JSON.stringify(await back(id))}`)
      const only = (left) => ({ ...left, value: { ...left.value, milestones: [step('a', 0)] } })
      ok(same(await back('d', only), ['ad', '01']), 'a shorter list since: at its end')
      G.state.trackers = was
    })

    await groupAsync('hooks · useCricketTurn', async () => {
      let session = { rkey: 'm1', value: { rounds: [] } }
      let busy = false
      const h = H.renderHook(() => H.useCricketTurn(session, { busy }))
      h.render()
      ok(h.result.thrower === 'mine' && h.result.pendingCount === 0 && h.result.state && typeof h.result.state === 'object', 'a fresh turn')
      h.result.bump('20')
      h.result.bump('20')
      h.result.bump('19')
      ok(h.result.pendingCount === 3 && same(h.result.pending, { 20: 2, 19: 1 }), `marks pile up this turn: ${JSON.stringify(h.result.pending)}`)
      let seen = null
      await h.result.commit(async (who, fields) => ((seen = [who, fields]), { ok: false }))
      const byKey = (list) => [...list].sort((x, y) => x.key.localeCompare(y.key))
      ok(seen[0] === 'mine' && same(byKey(seen[1]), [{ key: '19', value: 1 }, { key: '20', value: 2 }]) && h.result.pendingCount === 3 && h.result.thrower === 'mine', `a refused turn keeps its marks and its thrower: ${JSON.stringify(seen)}`)
      await h.result.commit(async () => ({ ok: true }))
      ok(h.result.pendingCount === 0 && h.result.thrower === 'opp', 'a scored turn clears and the darts change hands')
      busy = true
      h.render()
      h.result.bump('18')
      ok(h.result.pendingCount === 0, 'no marks while a write runs')
      busy = false
      h.render()
      h.result.bump('18')
      session = { rkey: 'm2', value: { rounds: [] } }
      h.render()
      ok(h.result.pendingCount === 0 && h.result.thrower === 'mine', 'a new match resets the turn')
      ok((await h.result.commit(async () => ({}))) === null, 'nothing pending, nothing to commit')
    })

    await groupAsync('hooks · useGoalForm', async () => {
      const emitted = []
      let ctx = goalForm.goalContext({ type: 'limit', substrate: 'number', inputMethod: 'value', scale: 0 })
      let goal = { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } }
      const h = H.renderHook(() => H.useGoalForm(ctx, goal, (g) => emitted.push(g)))
      h.render()
      ok(h.result.span.max === 4 && h.result.form.targetValue === '2', `a limit of 2 spans 0 to 4: ${JSON.stringify(h.result.span)}`)
      ok(emitted.length === 1 && emitted[0].type === 'limit' && emitted[0].targetValue === 2, `loading a kind emits a whole goal: ${JSON.stringify(emitted[0])}`)
      // The finding: limit 2 changed to reach. The legacy picker remounted the
      // form, so its span came from the fresh reach form: 0 to ten units.
      ctx = goalForm.goalContext({ type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0 })
      h.render()
      ok(h.result.span.max === goalForm.goalTargetSpan(goalForm.goalFormFrom(goal, ctx), ctx).max && h.result.span.max === 10, `a new kind's span comes from its own fresh form: ${JSON.stringify(h.result.span)}`)
      ok(h.result.form.targetValue === '' && emitted.length === 2 && emitted[1].type === 'reach', 'the form re-initialises and emits the new kind')
      goal = emitted[1]
      h.result.set({ targetValue: '5' })
      ok(emitted.length === 3 && emitted[2].targetValue === 5 && h.result.storedTarget === 5, `an edit emits a whole goal: ${JSON.stringify(emitted[2])}`)
      h.result.setQuiet({ targetValue: '7' })
      ok(emitted.length === 3 && h.result.form.targetValue === '7', 'a quiet edit (mid-drag) does not emit')
      goal = { ...emitted[2], targetValue: 7 }
      h.render()
      ok(h.result.span.max === 10 && emitted.length === 3, 'the parent echoing the goal changes neither the span nor the form')
      ok(same(h.result.fromPicker(30), { targetValue: '30' }), 'a picker value comes back as a typed figure')
      const tctx = goalForm.goalContext({ type: 'reach', substrate: 'time', inputMethod: 'clock' })
      const th = H.renderHook(() => H.useGoalForm(tctx, { type: 'reach', targetValue: 8100, aggregation: 'sum' }, () => {}))
      th.render()
      ok(th.result.isTime && th.result.durationWords === 'That is 2h 15m.', `a time goal reads its duration: ${th.result.durationWords}`)
    })

    await groupAsync('hooks · useArmedClock', async () => {
      reset()
      G.state = { trackers, entriesByTracker, folders: [], runningTimer: null }
      G.returns.stopClock = () => ({ ok: true })
      const h = H.renderHook(() => H.useArmedClock())
      h.render()
      ok(h.result.running === null && h.result.armed?.uri === reading.uri && h.result.category === 'Fiction' && h.result.timeTrackers.length === 1, 'with one time tracker, that one is armed with its first category')
      ok(h.result.start() === true && callsOf('startClock').length === 1 && callsOf('startClock')[0][1] === reading && same(callsOf('startClock')[0][2], { category: 'Fiction' }), 'Start starts it')
      ok(h.result.start({ type: 'click' }) === true && callsOf('startClock')[1][1] === reading, 'an event is not a tracker')
      G.state = { ...G.state, trackers: trackers.filter((x) => x.substrate !== 'time') }
      h.render()
      ok(h.result.armed === null && h.result.start() === false, 'no time tracker: nothing to start, the caller asks')
      G.state = { ...G.state, trackers, runningTimer: { trackerUri: reading.uri, startedAt: new Date(Date.now() - 66 * 60000).toISOString(), category: 'Papers' } }
      h.render()
      ok(h.result.runningTracker === reading && h.result.category === 'Papers' && h.result.seconds >= 3960 && h.result.seconds < 3970, `a running clock: ${h.result.seconds}s on Papers`)
      await h.result.stop()
      ok(callsOf('stopClock').length === 1 && G.toasts[0] === 'Logged 1h 06m', `Stop logs it and says so: ${G.toasts[0]}`)
      h.unmount()
    })

    await groupAsync('hooks · useConnectionEditor', async () => {
      reset()
      const h = H.renderHook(() => H.useConnectionEditor(posts))
      h.render()
      ok(h.result.connected && h.result.connection === posts.value.connection && !h.result.editing, 'a connected tracker')
      h.result.begin()
      ok(h.result.editing && same(connM.cleanConnection(h.result.draft), connM.cleanConnection(posts.value.connection)) && h.result.draft !== posts.value.connection && Array.isArray(h.result.draft.filters), 'editing starts on a copy of the stored config, conditions ready for rows')
      h.result.setDraft({ metric: 'count' })
      ok((await h.result.save()) === false && G.toasts[0] === 'Pick where it counts from.' && callsOf('connectTracker').length === 0, 'no collection, no save')
      h.result.setDraft({ collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' })
      h.result.setImportPast(true)
      ok((await h.result.save()) === true, 'a collection saves')
      const order = G.calls.map((c) => c[0])
      ok(same(order, ['connectTracker', 'backfillWithFeedback']) && callsOf('connectTracker')[0][1] === posts, `the config is written, THEN the import reads it: ${order}`)
      ok(!h.result.editing && !h.result.importPast && !h.result.saving && !h.result.backfilling && G.toasts[1] === 'Saved. Bringing in past history…', `the form closes and says so: ${G.toasts[1]}`)
      await h.result.disconnect()
      ok(callsOf('disconnectTracker').length === 1 && G.toasts[2] === 'Disconnected. What it counted stays.', 'disconnect keeps the data, and says so')
      const fresh = H.renderHook(() => H.useConnectionEditor(weight))
      fresh.render()
      fresh.result.begin()
      ok(!fresh.result.connected && same(fresh.result.draft, { metric: 'count', dateField: 'createdAt', filters: [] }), 'an unconnected tracker begins on a fresh count')
      // A first connection sets how it is counted: the source's words, whole numbers.
      ok(fresh.result.offer.can && fresh.result.shapes && fresh.result.unit === '', 'nothing logged: it can be connected, and the save sets its unit')
      fresh.result.pickSource('app.bsky.feed.post')
      fresh.render()
      ok(fresh.result.unit === 'posts' && fresh.result.dirty, `the unit follows the source: ${fresh.result.unit}`)
      fresh.result.pickMetric('distinct')
      fresh.render()
      ok(fresh.result.unit === '', 'new ones are not posts')
      fresh.result.pickMetric('count')
      fresh.render()
      fresh.result.setUnit('links')
      fresh.render()
      fresh.result.pickSource('fm.teal.feed.play')
      fresh.render()
      ok(fresh.result.unit === 'links', 'a typed unit stays')
      reset()
      ok((await fresh.result.save()) === true, 'it connects')
      const up = callsOf('updateTracker')[0]
      ok(same(G.calls.map((c) => c[0]), ['updateTracker', 'connectTracker']) && up[2].unit === 'links' && up[2].scale === 0, `the unit and whole numbers are written before the connection: ${JSON.stringify(up?.[2])}`)
      ok(callsOf('connectTracker')[0][2].collection === 'fm.teal.feed.play' && callsOf('connectTracker')[0][2].dateField === 'playedTime', 'teal.fm plays by playedTime')
      const logged = H.renderHook(() => H.useConnectionEditor(weight, { entryCount: 7 }))
      logged.render()
      ok(!logged.result.offer.can && logged.result.offer.why === 'logged', 'days logged: a new tracker instead')
      const counted = H.renderHook(() => H.useConnectionEditor(posts, { entryCount: 12 }))
      counted.render()
      ok(counted.result.locked && !counted.result.shapes, 'counted days fix the source')

      // Metrics (D-26, P8.2): connecting a measured amount re-writes a target
      // on the amount out of the base unit, as it does the main goal's; a
      // count's target is days and stays. On a device in the UK (metric).
      const nav = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
      Object.defineProperty(globalThis, 'navigator', { value: { onLine: true, language: 'en-GB' }, configurable: true, writable: true })
      try {
        const longest = { key: 'longest-day', label: 'Longest day', basis: 'value', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 10000000, direction: 'increase' } }
        const daysLogged = { key: 'days-logged', label: 'Days logged', basis: 'count', aggregation: 'count', period: 'month', goal: { type: 'reach', targetValue: 20, direction: 'increase' } }
        const measuredRun = (extra = {}) =>
          tracker('number', `mrun${++tid}`, {
            name: 'Run',
            inputMethod: 'value',
            dimension: 'distance',
            unit: 'm',
            scale: 3,
            goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 20000000, cadence: { frequency: 'weekly' } },
            ...extra,
          })
        // Connect it with the fewest steps: a source, then Save.
        const connectIt = async (t) => {
          reset()
          const saved = []
          const c = H.renderHook(() => H.useConnectionEditor(t, { onSaved: (conn, f) => saved.push([conn, f]) }))
          c.render()
          c.result.begin()
          c.result.pickSource('app.bsky.feed.post')
          c.render()
          const done = await c.result.save()
          const up = callsOf('updateTracker')[0]
          return { done, patch: up?.[2] || null, fields: saved[0]?.[1] || null }
        }

        const withMetrics = measuredRun({ metrics: [longest, daysLogged] })
        const m = await connectIt(withMetrics)
        ok(m.done && m.patch && m.patch.scale === 0 && m.patch.goal?.targetValue === 20, `connected at whole numbers, the main goal's 20 km reads 20: ${JSON.stringify(m.patch?.goal)}`)
        const [l, d] = m.patch?.metrics || []
        ok(l?.goal?.targetValue === 10, `Longest day's at least 10 km reads 10 at the new scale: ${JSON.stringify(l)}`)
        ok(deq({ ...l, goal: { ...l?.goal, targetValue: 10000000 } }, longest), 'only its target moves: the key, name, basis, how, over and direction stay')
        ok(d === daysLogged && d.goal.targetValue === 20, `Days logged's 20 days stay as stored: ${JSON.stringify(d)}`)
        ok(Array.isArray(m.fields?.metrics) && deq(m.fields.metrics, m.patch.metrics) && m.fields.goal?.targetValue === 20, 'onSaved hears the metrics written (fields.metrics), for the settings draft and its baseline')
        ok(withMetrics.value.metrics[0].goal.targetValue === 10000000, 'the stored tracker it was given is not mutated')

        // The amount counted (How 'count') is a whole number of days at
        // scale 0, as Days logged is: connecting never reads it as metres.
        const runsMonth = { key: 'runs', label: 'Days run this month', basis: 'value', aggregation: 'count', period: 'month', goal: { type: 'reach', targetValue: 12, direction: 'increase' } }
        const counted = await connectIt(measuredRun({ metrics: [longest, runsMonth] }))
        const [, rm] = counted.patch?.metrics || []
        ok(counted.done && rm === runsMonth && rm.goal.targetValue === 12, `the amount counted: its 12 days stay 12 (${JSON.stringify(rm)})`)
        const onlyCounted = await connectIt(measuredRun({ metrics: [runsMonth] }))
        ok(onlyCounted.done && !('metrics' in (onlyCounted.patch || {})) && !('metrics' in (onlyCounted.fields || {})), 'with nothing else to move, no metrics are written')

        // The owner's pin is the figure they read: miles. The metric follows
        // the very `read` the main goal does (the same stored target, the same figure).
        const pinned = await connectIt(measuredRun({ unitOverride: 'mi', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 10000000, cadence: { frequency: 'weekly' } }, metrics: [longest] }))
        ok(pinned.patch?.metrics?.[0]?.goal?.targetValue === pinned.patch?.goal?.targetValue && pinned.patch.goal.targetValue === 6, `pinned to miles, 10 km reads 6 for both: ${JSON.stringify([pinned.patch?.goal?.targetValue, pinned.patch?.metrics?.[0]?.goal])}`)

        // Nothing to re-write, nothing written: no metrics key in the patch or in fields.
        const bare = await connectIt(measuredRun())
        ok(bare.patch && !('metrics' in bare.patch) && bare.fields && !('metrics' in bare.fields), 'a tracker without metrics writes no metrics key')
        const countsOnly = await connectIt(measuredRun({ metrics: [daysLogged, { ...longest, goal: undefined }] }))
        ok(countsOnly.patch && !('metrics' in countsOnly.patch) && !('metrics' in countsOnly.fields), 'a count target and an amount without a target: nothing re-written, no metrics key')
        // A free-text amount has no base unit: its goal and its metrics stay as they are.
        const free = await connectIt(tracker('number', `free${++tid}`, { name: 'Pages', inputMethod: 'value', unit: 'pages', scale: 0, metrics: [{ ...longest, goal: { type: 'reach', targetValue: 40, direction: 'increase' } }] }))
        ok(free.patch && !('metrics' in free.patch) && !('goal' in free.patch) && !('metrics' in free.fields), `a free-text amount re-writes neither: ${JSON.stringify(free.patch)}`)
      } finally {
        if (nav) Object.defineProperty(globalThis, 'navigator', nav)
        else delete globalThis.navigator
      }
    })

    await groupAsync('hooks · useTrackerDraft', async () => {
      reset()
      const folder = { uri: 'at://did:plc:test/app.ethogram.folder/f1', value: { name: 'Body', members: [] } }
      G.state = { trackers, entriesByTracker, folders: [folder] }
      const made = (substrate, fields) => ({ uri: `at://did:plc:test/app.ethogram.${substrate}/new1`, substrate, value: fields })
      G.returns.createTracker = (substrate, fields) => made(substrate, fields)
      const h = H.renderHook(() => H.useTrackerDraft())
      h.render()
      ok(h.result.blocker === 'Name it to continue' && !h.result.canSubmit, 'a fresh draft is blocked on its name')
      ok((await h.result.submit()) === null && callsOf('createTracker').length === 0, 'a blocked draft writes nothing')
      h.result.pickPreset(draftM.presetFor('number', 'value'))
      h.result.patch({ name: ' Run ' })
      h.result.patchConfig({ unit: 'km', scale: 1 })
      ok(h.result.canSubmit && h.result.draft.config.unit === 'km', 'a named amount can be created')
      const draftNow = h.result.draft
      const t = await h.result.submit({ type: 'click' })
      const [, sub, fields, opts] = callsOf('createTracker')[0]
      ok(sub === 'number' && deq(fields, draftM.buildFields(draftNow)) && same(opts, { space: null }), `an event submits the current draft through buildFields: ${JSON.stringify(fields)}`)
      // Filing is the caller's (useCreateTracker: its folders, same repo only).
      ok(t?.uri && callsOf('toggleFolderMember').length === 0 && !('folderUri' in draftM.EMPTY_DRAFT), 'the draft never files the tracker in a folder')
      ok(!h.result.submitting, 'not submitting once done')
      reset()
      G.returns.createTracker = (substrate, fields) => made(substrate, fields)
      h.result.startConnect()
      h.result.patch({ connection: { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' }, connectionBackfill: false })
      await h.result.submit()
      ok(callsOf('refreshConnection').length === 1 && callsOf('backfillWithFeedback').length === 0, 'a connection refreshes forward')
      reset()
      G.returns.createTracker = (substrate, fields) => made(substrate, fields)
      h.result.patch({ connectionBackfill: true })
      ok(h.result.willImport, 'asking for the past is an import')
      await h.result.submit()
      ok(callsOf('backfillWithFeedback').length === 1 && callsOf('refreshConnection').length === 0 && G.toasts.includes('Bringing in past history…'), 'or imports the past, instead')
      reset()
      G.returns.createTracker = () => {
        throw new Error('offline')
      }
      ok((await h.result.submit()) === null && !h.result.submitting, 'a failed write resolves null')
      const toggle = H.renderHook(() => H.useTrackerDraft({ ...draftM.EMPTY_DRAFT, substrate: 'number', inputMethod: 'toggle', name: 'Floss' }))
      toggle.render()
      toggle.result.toGoal()
      ok(same(toggle.result.draft.goal, { type: 'streak', cadence: { frequency: 'daily' } }), 'the goal step gives a yes-or-no its habit goal')
    })

    await groupAsync('hooks · useImageDrafts', async () => {
      reset()
      const made = []
      const revoked = []
      const was = { create: URL.createObjectURL, revoke: URL.revokeObjectURL }
      URL.createObjectURL = (f) => {
        const u = `blob:${made.length}`
        made.push(u)
        return u
      }
      URL.revokeObjectURL = (u) => revoked.push(u)
      try {
        const img = (n) => ({ name: `p${n}.jpg`, size: n, type: 'image/jpeg' })
        const h = H.renderHook(() => H.useImageDrafts({ noun: 'a row' }))
        h.render()
        ok(h.result.canAttach && h.result.max === 4 && !h.result.full, 'signed in with an agent that uploads')
        ok((await h.result.upload()) === undefined, 'no drafts, no images')
        const input = { target: { files: [img(1), { name: 'a.txt', size: 1, type: 'text/plain' }, img(2), img(3), img(4), img(5)], value: 'C:/fake' } }
        h.result.add(input)
        ok(h.result.drafts.length === 4 && h.result.full && input.target.value === '', 'images only, at most four, and the input is cleared')
        ok(made.length === 4 && same(G.toasts, ['Up to 4 images a row.']), `one preview URL per draft and one toast: ${made.length} URLs, ${JSON.stringify(G.toasts)}`)
        h.result.add([img(6)])
        ok(made.length === 4 && G.toasts.length === 2 && h.result.drafts.length === 4, 'a full composer makes no URL, and says so again')
        const [a, b] = h.result.drafts
        h.result.setAlt(a.id, 'A bed')
        h.result.remove(b.id)
        ok(h.result.drafts.length === 3 && h.result.drafts[0].alt === 'A bed' && same(revoked, [b.previewUrl]), 'remove revokes its URL; alt text sticks')
        h.result.add([img(7)])
        ok(h.result.drafts.length === 4 && h.result.drafts[0].alt === 'A bed', 'adding after an edit keeps the edit')
        const up = await h.result.upload()
        ok(Array.isArray(up) && up.length === 4 && callsOf('uploadEntryImages').length === 1, 'upload sends every draft')
        h.result.clear()
        ok(h.result.drafts.length === 0 && revoked.length === 5, 'clear revokes the rest')
        h.result.add([img(8)])
        h.unmount()
        ok(revoked.length === 6 && revoked[5] === made[made.length - 1], 'unmount revokes what is left')
        const nav = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
        Object.defineProperty(globalThis, 'navigator', { value: { onLine: false }, configurable: true })
        try {
          const off = H.renderHook(() => H.useImageDrafts())
          off.render()
          off.result.add([img(9)])
          let threw = ''
          try {
            await off.result.upload()
          } catch (e) {
            threw = e.message
          }
          ok(!off.result.online && threw === 'Images need a connection. Remove them or reconnect.', `offline, images wait for a connection: ${threw}`)
          off.unmount()
        } finally {
          if (nav) Object.defineProperty(globalThis, 'navigator', nav)
          else delete globalThis.navigator
        }
        const editing = H.renderHook(() => H.useImageDrafts({ disabled: true }))
        editing.render()
        ok(!editing.result.canAttach, 'editing an entry takes no images')
      } finally {
        URL.createObjectURL = was.create
        URL.revokeObjectURL = was.revoke
      }
    })
  }
} else console.log('hooks  (skipped: esbuild is not installed)')

/* ==========================================================================
   Workouts in the store (D-28, P8.5): the store itself, bundled with its
   outbox, toasts and spaces stubbed, against a fake PDS that holds nothing.
   A workout stays a workout through every copy, clone and update:
   joinChallengeByClone makes one from a workout template (its sport, its
   sport's default metrics, no totals, no pins, no column visibility);
   Duplicate (copyTracker) and createTracker (every seed) keep entryMode,
   sport and metrics through cleanMeasure and cleanFieldPrivacy; an update
   never changes a form's entryMode. And a workout's XP is a form's: per
   active day.
   ========================================================================== */

group('workouts · XP per active day, as a form (D-28)', () => {
  const rows = (t) => [
    entry(t, { date: day(-2), fields: [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }] }),
    entry(t, { date: day(-2), fields: [{ key: 'distance', value: 5000000 }] }),
    entry(t, { date: day(-1), fields: [{ key: 'distance', value: 8000000 }] }),
    entry(t, { date: day(-1), backfill: true, fields: [{ key: 'distance', value: 1000 }] }),
  ]
  const wk = tracker('dataset', 'xpwk', { name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: workoutColumns('run'), metrics: defaultMetrics('run') })
  const form = tracker('dataset', 'xpform', { name: 'Log', inputMethod: 'form', fields: workoutColumns('run') })
  const lw = deriveLeveling({ trackers: [wk], entriesByTracker: { [wk.uri]: rows(wk) } })
  const lf = deriveLeveling({ trackers: [form], entriesByTracker: { [form.uri]: rows(form) } })
  ok(lw.stats.entries === 2 && lw.stats.activeDays === 2, `a workout's four rows over two days (one backfilled) score two days: ${JSON.stringify({ entries: lw.stats.entries, days: lw.stats.activeDays })}`)
  ok(lw.xp === lf.xp && same(lw.sources, lf.sources), `the same XP as a plain form's (${lw.xp} and ${lf.xp})`)
})

if (esbuild) {
  const OUTBOX_STUB = `
const ops = (globalThis.__wkOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export const isStored = () => true
export const letGo = () => {}
export const store = async () => true
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`
  const TOAST_STUB = `
const T = (globalThis.__wkToasts = [])
let n = 0
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export const useToasts = () => T
`
  const SPACES_STUB = `
export function getSpaceState() { return { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] } }
export function allSpaceUris() { return [] }
export function subscribeSpaces() { return () => {} }
export const personalKeeps = () => !!getSpaceState().keeps
export const ensurePersonalSpace = async () => (globalThis.__makeSpace ? globalThis.__makeSpace() : null)
`
  let store = null
  try {
    const custom = { 'src/state/outbox.js': OUTBOX_STUB, 'src/state/toastStore.js': TOAST_STUB, 'src/state/spaceStore.js': SPACES_STUB }
    const customAbs = Object.fromEntries(Object.entries(custom).map(([k, v]) => [path.join(ROOT, k), v]))
    const out = await esbuild.build({
      stdin: { contents: "export * from './trackerStore.js'\nexport { moveTile } from '../screens/trackers/moveTile.js'", loader: 'js', resolveDir: path.join(ROOT, 'src/state'), sourcefile: 'check-workouts-store.js' },
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
      plugins: [
        {
          name: 'store-stubs',
          setup(build) {
            build.onResolve({ filter: /^\./ }, async (args) => {
              if (args.pluginData?.skip) return undefined
              const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
              return customAbs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
            })
            build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: customAbs[a.path], loader: 'js', resolveDir: path.dirname(a.path) }))
          },
        },
      ],
    })
    store = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  } catch (e) {
    ok(false, `the store bundle for the workout cases (${String(e?.message || e).replace(/data:text\S+/g, '<bundle>').slice(0, 400)})`)
  }

  if (store) {
    await groupAsync('workouts · the store keeps a workout a workout (D-28)', async () => {
      const ME = 'did:plc:wkme'
      const notFound = async () => {
        throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
      }
      const agent = {
        com: {
          atproto: {
            repo: {
              listRecords: async () => ({ data: { records: [] } }),
              getRecord: notFound,
              describeRepo: async () => ({ data: { collections: [] } }),
              putRecord: async () => ({ data: {} }),
              createRecord: async () => ({ data: {} }),
              deleteRecord: async () => ({ data: {} }),
            },
          },
        },
      }
      const saved = {}
      for (const k of ['navigator', 'localStorage']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
      const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
      const net = { onLine: true }
      put('navigator', net)
      const mem = new Map()
      put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
      const ops = globalThis.__wkOps
      const S = () => store.getTrackerState()
      const until = async (fn, ms = 3000) => {
        const t0 = Date.now()
        while (!fn()) {
          if (Date.now() - t0 > ms) return false
          await new Promise((r) => setTimeout(r, 20))
        }
        return true
      }
      // What the outbox would send for a record (the op's record, as written).
      const sentFor = (t) => [...ops.values()].find((o) => o.type !== 'delete' && o.collection === C.dataset && o.rkey === t.rkey)?.record || null
      const keysOf = (o) => Object.keys(o || {})
      try {
        store.resetTrackers()
        ok(store.getDefaultVisibility() === 'unlisted', 'until the account’s own choice is read, nothing new is Public (D-35)')
        store.initTrackers(agent, ME, 'wk.test')
        ok(await until(() => S().settledAt), 'the store loads against the empty PDS')
        net.onLine = false

        // ---- joinChallengeByClone: a run workout template makes a run workout
        const owned = workoutColumns('run').map((f) => (f.key === 'distance' ? { ...f, unitOverride: 'mi' } : f.key === 'hr' ? { ...f, visibility: 'private' } : f))
        const mine = tracker('dataset', 'src', { name: 'Running', icon: '🏃', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: owned, metrics: defaultMetrics('run') })
        const tpl = buildTemplate({ tracker: mine })
        const challenge = (template, extra = {}) => ({
          uri: 'at://did:plc:mira/app.ethogram.challenge/' + rk(),
          value: { name: 'Autumn miles', substrate: 'dataset', visibility: 'public', goal: { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', targetValue: 100000000 }, template, ...extra },
        })
        const ch = challenge(tpl)
        const made = await store.joinChallengeByClone(ch, 'Alex')
        const clone = S().trackers.find((t) => t.uri === made?.uri) || made
        const cv = clone?.value || {}
        ok(clone?.substrate === 'dataset' && cv.entryMode === 'workout' && cv.sport === 'run', `the clone is a run workout: ${JSON.stringify({ substrate: clone?.substrate, entryMode: cv.entryMode, sport: cv.sport })}`)
        ok(same(cv.metrics, defaultMetrics('run')), `with its sport's default metrics: ${JSON.stringify(cv.metrics?.map((m) => m.key))}`)
        const heartOff = (fields) => fields.map((f) => (f.key === 'hr' ? { ...f, visibility: 'unlisted' } : f))
        ok(!('rollups' in cv) && same(cv.fields, heartOff(workoutColumns('run'))), `its columns as the sport's, no totals, heart rate off your profile (D-35): ${JSON.stringify(cv.fields)}`)
        ok(cv.fields.every((f) => !('unitOverride' in f) && f.visibility !== 'private'), 'no pin and no column visibility of the owner’s')
        const hearts = await store.joinChallengeByClone(challenge(tpl, { goal: { type: 'reach', basis: 'field', key: 'hr', aggregation: 'mean', targetValue: 140 } }), 'Alex')
        ok(hearts?.value?.fields?.every((f) => !('visibility' in f)), 'a challenge about heart rate shares it: joining says so')
        ok(same(keysOf(cv).slice(0, 9), ['$type', 'name', 'visibility', 'icon', 'inputMethod', 'entryMode', 'sport', 'fields', 'metrics']) && cv.icon === '🏃', `the mode and sport after the input method: ${JSON.stringify(keysOf(cv))}`)
        ok(cv.visibility === 'public' && same(cv.goal, ch.value.goal) && cv.source?.uri === ch.uri, 'public, with the challenge’s goal and a backlink to it')
        const sent = sentFor(clone)
        ok(sent && sent.entryMode === 'workout' && sent.sport === 'run' && same(sent.metrics, defaultMetrics('run')) && !('rollups' in sent), 'and that is what the outbox sends')
        ok(S().participations.some((pp) => pp.value?.challenge === ch.uri && pp.value?.tracker === clone.uri && pp.value?.joinedVia === 'clone'), 'joined with the clone')

        // An older template carrying a pin, a visibility and totals: none of them reach the clone.
        const dirty = { ...tpl, sport: 'swim', fields: workoutColumns('swim').map((f) => (f.key === 'distance' ? { ...f, unitOverride: 'yd', visibility: 'private' } : f)), rollups: [{ key: 'x', label: 'X', expr: 'distance * 2' }] }
        const sw = (await store.joinChallengeByClone(challenge(dirty), 'Alex'))?.value || {}
        ok(sw.sport === 'swim' && same(sw.metrics, defaultMetrics('swim')) && !('rollups' in sw) && same(sw.fields, workoutColumns('swim')), `a swim template: a swim, its metrics, no totals, no pin, no visibility: ${JSON.stringify(sw.fields)}`)
        const kayak = (await store.joinChallengeByClone(challenge({ ...tpl, sport: 'kayak' }), 'Alex'))?.value || {}
        ok(kayak.entryMode === 'workout' && !('sport' in kayak) && same(kayak.metrics, defaultMetrics(null)), `a sport this app doesn't know: a workout without one, the fallback's metrics (${JSON.stringify(kayak.metrics?.map((m) => m.key))})`)
        // A template with some columns off: a default over a column it lacks would start broken, so it is left out.
        const cloneOf = async (sport, keys) => {
          const src = tracker('dataset', 'tpl' + sport, { name: 'Mine', inputMethod: 'form', entryMode: 'workout', sport, fields: workoutColumns(sport, keys), metrics: defaultMetrics(sport) })
          const made = await store.joinChallengeByClone(challenge(templateFromTracker(src), { goal: { type: 'reach', basis: 'count' } }), 'Alex')
          return S().trackers.find((t) => t.uri === made?.uri) || made
        }
        const swimDist = await cloneOf('swim', ['distance'])
        const swimKeys = (swimDist?.value?.metrics || []).map((m) => m.label)
        ok(same(swimKeys, ['This week’s distance', 'Longest swim', 'Swims this week']), `a swim with only distance: no Pace this month (${JSON.stringify(swimKeys)})`)
        const rowTime = await cloneOf('row', ['moving', 'hr'])
        const rowKeys = (rowTime?.value?.metrics || []).map((m) => m.label)
        ok(same(rowKeys, ['Rows this week']), `a row with moving time and heart rate, no distance: only Rows this week (${JSON.stringify(rowKeys)})`)
        const runAll = await cloneOf('run', null)
        ok(same(runAll?.value?.metrics, defaultMetrics('run')), 'a run with every default column: all four defaults, as before')
        for (const c of [swimDist, rowTime, runAll]) {
          for (const m of c?.value?.metrics || []) ok(!isBrokenMetric(c, m), `${c.value.sport}: ${m.label} computes on the clone (never broken)`)
        }
        ok(same(sentFor(rowTime)?.metrics, rowTime?.value?.metrics), 'and the outbox sends the metrics it kept')
        // Anything else clones as it always did: no mode, no sport, no metrics.
        const formTpl = { inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], rollups: [{ key: 'vol', label: 'Volume', expr: 'reps * 2' }] }
        const plain = (await store.joinChallengeByClone(challenge(formTpl, { goal: { type: 'reach', basis: 'count' } }), 'Alex'))?.value || {}
        ok(!('entryMode' in plain) && !('sport' in plain) && !('metrics' in plain) && same(plain.rollups, formTpl.rollups), 'a plain form’s clone: its totals, no mode, no sport, no metrics')
        const numberTpl = (await store.joinChallengeByClone(challenge({ inputMethod: 'value', entryMode: 'workout', sport: 'run' }, { substrate: 'number', goal: { type: 'reach', aggregation: 'sum' } }), 'Alex'))?.value || {}
        ok(!('entryMode' in numberTpl) && !('sport' in numberTpl) && !('metrics' in numberTpl), 'a number challenge never clones a workout, whatever its template says')

        // ---- a challenge that fills itself in (D-57): the clone counts its owner's own records
        const counting = (collection, extra = {}) => ({ ...challenge({ inputMethod: 'value', unit: 'books', scale: 0, connection: { collection, metric: 'count', connectedAt: '2020-01-01T00:00:00.000Z', backfilledAt: '2020-01-01T00:00:00.000Z', ...extra } }, { substrate: 'number', goal: { type: 'reach', aggregation: 'sum' }, startDate: `${day(-3)}T12:00:00.000Z`, endDate: `${day(20)}T12:00:00.000Z` }) })
        const filled = (await store.joinChallengeByClone(counting('com.example.walk'), 'Alex'))?.value || {}
        ok(filled.connection?.collection === 'com.example.walk' && filled.connection.metric === 'count' && filled.connection.connectedAt > '2026' && !('backfilledAt' in filled.connection), `connected now, whatever the template says of when: ${JSON.stringify(filled.connection)}`)
        ok(filled.visibility === 'public' && filled.goal?.type === 'reach', 'public, with the challenge’s goal, like any other clone')
        const broken = (await store.joinChallengeByClone(counting('not a collection'), 'Alex'))?.value || {}
        ok(!('connection' in broken) && broken.inputMethod === 'value', 'a connection that names nothing is left off: logged by hand')
        const GRP = `at:space/${ME}/app.ethogram.group/3grp`
        const inGroup = (c) => ({ ...c, uri: `${GRP}/${ME}/app.ethogram.challenge/${rk()}`, space: GRP })
        const walks = inGroup(counting('com.example.walk'))
        const walker = await store.joinChallengeByClone(walks, 'Alex')
        ok(walker?.space === GRP && walker.value.visibility === 'unlisted' && walker.value.connection?.collection === 'com.example.walk', 'in a group, one from another app lands in the group')
        // Books and Films are never in a space (D-31): theirs is in the public repo, off the profile, and says nothing of the group.
        const shelf = inGroup(counting('buzz.bookhive.book', { dateField: 'finishedAt' }))
        shelf.value.template = { inputMethod: 'value', unit: 'books', scale: 0, connection: libraryConnection('books') }
        const reader = await store.joinChallengeByClone(shelf, 'Alex')
        ok(reader && !reader.space && reader.uri.startsWith(`at://${ME}/`) && reader.value.visibility === 'unlisted', `Books for a group: your public repo, off your profile (${reader?.uri})`)
        ok(reader.value.name === 'Books' && !('source' in reader.value) && !('goal' in reader.value) && !JSON.stringify(reader.value).includes('3grp') && !JSON.stringify(reader.value).includes('Autumn miles'), `a public record that names neither the group nor its challenge: ${JSON.stringify(reader?.value)}`)
        const took = S().participations.find((pp) => pp.value?.challenge === shelf.uri)
        ok(took?.space === GRP && took.value.tracker === reader.uri && took.value.joinedVia === 'clone', 'and the record that says you take part is the group’s')
        // Counting it with another of yours (D-57): the same record again, and the leak rule.
        const mineToo = await store.createTracker('number', { name: 'Pages', inputMethod: 'value', unit: 'books', visibility: 'public' })
        await store.joinChallenge({ challengeUri: shelf.uri, trackerUri: mineToo.uri, substrate: 'number', joinedVia: 'bind', displayName: 'Alex' })
        const now2 = S().participations.filter((pp) => pp.value?.challenge === shelf.uri)
        ok(now2.length === 1 && now2[0].uri === took.uri && now2[0].value.tracker === mineToo.uri && now2[0].value.createdAt === took.value.createdAt, 'switching writes the one record over')
        const openChal = counting('com.example.walk')
        ok((await store.joinChallenge({ challengeUri: openChal.uri, trackerUri: walker.uri, substrate: 'number', joinedVia: 'bind' })) === null && !S().participations.some((pp) => pp.value?.challenge === openChal.uri), 'a tracker in a space is never named by a public challenge')

        // ---- createTracker (every seed: a preset's fields) and copyTracker (Duplicate)
        for (const sport of ['run', 'ride', 'swim', 'walk', 'hike', 'row']) {
          const fields = buildPresetFields(PRESETS[`workout-${sport}`])
          const made = await store.createTracker('dataset', fields)
          const v = made.value
          ok(v.entryMode === 'workout' && v.sport === sport && same(v.metrics, fields.metrics) && same(v.fields, fields.fields), `createTracker keeps a ${sport} workout's mode, sport, metrics and columns`)
          ok(same(sentFor(made)?.fields, fields.fields), `…and the outbox sends its columns as built (${sport})`)
        }
        const original = await store.createTracker('dataset', { name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: owned, metrics: defaultMetrics('run'), visibility: 'public' })
        ok(original.value.fields.find((f) => f.key === 'distance').unitOverride === 'mi' && original.value.fields.find((f) => f.key === 'hr').visibility === 'private', 'the owner’s pin and a private column survive the backstops')
        const dup = await store.copyTracker('dataset', { ...original.value, name: 'Running copy' })
        ok(dup.value.entryMode === 'workout' && dup.value.sport === 'run' && same(dup.value.metrics, defaultMetrics('run')) && same(dup.value.fields, original.value.fields), 'Duplicate keeps the mode, the sport, the metrics and the columns as they are (the pin and the visibility too)')

        const open = { name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: workoutColumns('run') }
        const seen = (t) => t.value.fields.find((f) => f.key === 'hr').visibility
        const mira = { uri: 'at://did:plc:mira/app.ethogram.dataset/run', did: 'did:plc:mira' }
        ok(seen(await store.copyTracker('dataset', open, mira, { visibility: 'public' })) === 'unlisted', 'a copied workout’s heart rate is off your profile unasked (D-35)')
        ok(seen(await store.copyTracker('dataset', open, mira, { visibility: 'public', heart: 'public' })) === undefined, 'and Public once that was picked')

        // ---- who can see a new tracker (D-6, D-20, D-35)
        const vis = async (fields, opts) => (await store.createTracker('number', { inputMethod: 'value', ...fields }, opts)).value.visibility
        ok(store.getDefaultVisibility() === 'public', 'an account that never chose starts Public')
        ok((await vis({ name: 'Water' })) === 'public' && (await vis({ name: 'Sleep' })) === 'unlisted' && (await vis({ name: 'Pulse', unit: 'bpm' })) === 'unlisted', 'a health tracker nobody was asked about is never Public')
        ok((await vis({ name: 'Sleep', visibility: 'public' })) === 'public', 'the choice is kept')
        const steps = { name: 'Steps', inputMethod: 'value', health: { metric: 'steps' } }
        const theirs = await store.copyTracker('number', steps, { uri: 'at://did:plc:mira/app.ethogram.number/steps', did: 'did:plc:mira' }, { visibility: 'public' })
        ok(theirs.value.visibility === 'public' && !('health' in theirs.value), 'a copy is never linked to Apple Health')
        // ---- whose publications an articles tracker counts (D-79)
        const site = (equals, ...orEquals) => ({ path: 'site', op: 'eq', equals, ...(orEquals.length ? { orEquals } : {}) })
        const articles = { name: 'Articles', inputMethod: 'value', connection: { collection: 'site.standard.document', metric: 'count', connectedAt: 'x', filters: [site('at://did:plc:mira/site.standard.publication/a', 'https://mira.example'), { path: 'title', op: 'exists' }] } }
        const pubs = async (source) => (await store.copyTracker('number', articles, source, { visibility: 'public' })).value.connection.filters.map((f) => f.path).join()
        ok((await pubs({ uri: 'at://did:plc:mira/app.ethogram.number/a', did: 'did:plc:mira' })) === 'title' && (await pubs({ uri: `at://${ME}/app.ethogram.number/a`, did: ME })) === 'site,title', 'someone else’s copy counts every one of their own, and Duplicate keeps yours')
        ok((await store.copyTracker('number', { name: 'Pages', inputMethod: 'value', visibility: 'unlisted' })).value.visibility === 'unlisted', 'a copy of your own is never more visible than it')
        await store.savePreferences({ defaultVisibility: 'unlisted' })
        ok(store.getDefaultVisibility() === 'unlisted' && (await vis({ name: 'Water' })) === 'unlisted', 'New trackers start as still says')
        await store.savePreferences({ defaultVisibility: 'public' })

        // ---- updateTracker: a form's entryMode is fixed at create; its sport isn't
        await store.updateTracker(original, { entryMode: 'generic', name: 'Runs' })
        let cur = S().trackers.find((t) => t.uri === original.uri).value
        ok(cur.entryMode === 'workout' && cur.name === 'Runs', 'an update never makes a workout a plain form (the rest of it lands)')
        await store.updateTracker(original, { entryMode: undefined })
        cur = S().trackers.find((t) => t.uri === original.uri).value
        ok(cur.entryMode === 'workout' && sentFor(original)?.entryMode === 'workout', 'nor drops its mode')
        await store.updateTracker(original, { sport: 'ride', metrics: defaultMetrics('ride') })
        cur = S().trackers.find((t) => t.uri === original.uri).value
        ok(cur.sport === 'ride' && same(cur.metrics, defaultMetrics('ride')) && cur.entryMode === 'workout', 'the sport may change (Details), its stored figures untouched')
        const form = await store.createTracker('dataset', { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], visibility: 'public' })
        await store.updateTracker(form, { entryMode: 'workout', sport: 'run' })
        cur = S().trackers.find((t) => t.uri === form.uri).value
        ok(!('entryMode' in cur) && !('entryMode' in (sentFor(form) || {})), 'nor makes a plain form a workout')
        const before = JSON.stringify(S().trackers.find((t) => t.uri === form.uri).value)
        await store.updateTracker(form, { name: 'Lifts' })
        const after = S().trackers.find((t) => t.uri === form.uri).value
        ok(JSON.stringify({ ...after, updatedAt: null }) === JSON.stringify({ ...JSON.parse(before), updatedAt: null }), 'an update that says nothing of the mode writes the record as before')
      } finally {
        store.resetTrackers()
        for (const [k, d] of Object.entries(saved)) {
          if (d) Object.defineProperty(globalThis, k, d)
          else delete globalThis[k]
        }
      }
    })

    /* Routes (D-28, P8.6): a workout's `routes` setting is kept only on a
       workout outside a space, as exactly { visibility } (workout.js#cleanRoutes,
       run by createTracker and, after the entryMode lock, updateTracker).
       Duplicate keeps it; a challenge's template, and so its clone, never
       carries it; turning routes off leaves no `routes` key at all; a
       workout without routes writes what it always did. */
    await groupAsync('routes · the store keeps routes only on a workout (D-28)', async () => {
      const ME = 'did:plc:rtme'
      const PERS = `at:space/${ME}/app.ethogram.personal/self`
      const notFound = async () => {
        throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
      }
      const agent = { com: { atproto: { repo: { listRecords: async () => ({ data: { records: [] } }), getRecord: notFound, describeRepo: async () => ({ data: { collections: [] } }), putRecord: async () => ({ data: {} }), createRecord: async () => ({ data: {} }), deleteRecord: async () => ({ data: {} }) } } } }
      const saved = {}
      for (const k of ['navigator', 'localStorage']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
      const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
      const net = { onLine: true }
      put('navigator', net)
      const mem = new Map()
      put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
      const ops = globalThis.__wkOps
      const S = () => store.getTrackerState()
      const until = async (fn, ms = 3000) => {
        const t0 = Date.now()
        while (!fn()) {
          if (Date.now() - t0 > ms) return false
          await new Promise((r) => setTimeout(r, 20))
        }
        return true
      }
      const opFor = (t, collection = C.dataset) => [...ops.values()].find((o) => o.type !== 'delete' && o.collection === collection && o.rkey === t.rkey) || null
      const sentFor = (t, collection) => opFor(t, collection)?.record || null
      const valueOf = (t) => S().trackers.find((x) => x.uri === t.uri)?.value || null
      const workout = (extra = {}) => ({ name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: workoutColumns('run'), metrics: defaultMetrics('run'), visibility: 'public', ...extra })
      try {
        store.resetTrackers()
        store.initTrackers(agent, ME, 'rt.test')
        ok(await until(() => S().settledAt), 'the store loads against the empty PDS')
        net.onLine = false

        // ---- createTracker: kept on a workout, as exactly { visibility }
        const pub = await store.createTracker('dataset', workout({ routes: { visibility: 'public' } }))
        ok(same(pub.value.routes, { visibility: 'public' }) && same(sentFor(pub)?.routes, { visibility: 'public' }), `a workout keeps Public routes, and the outbox sends them: ${JSON.stringify(sentFor(pub)?.routes)}`)
        const priv = await store.createTracker('dataset', workout({ name: 'Cycling', sport: 'ride', fields: workoutColumns('ride'), routes: { visibility: 'private' } }))
        ok(same(priv.value.routes, { visibility: 'private' }), 'and A private space')
        const extra = await store.createTracker('dataset', workout({ routes: { visibility: 'public', trimmed: 900, points: [1, 2] } }))
        ok(same(extra.value.routes, { visibility: 'public' }), `anything beside the visibility goes: ${JSON.stringify(extra.value.routes)}`)
        const keysOf = (o) => Object.keys(o || {})
        ok(keysOf(pub.value).indexOf('routes') === keysOf(pub.value).indexOf('visibility') + 1, `kept where the caller put it: ${JSON.stringify(keysOf(pub.value))}`)

        // ---- …and dropped everywhere else
        const dropped = [
          ['a plain form', 'dataset', { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], visibility: 'public', routes: { visibility: 'public' } }, {}],
          ['a number tracker', 'number', { name: 'Steps', inputMethod: 'value', visibility: 'public', routes: { visibility: 'public' } }, {}],
          ['a time tracker', 'time', { name: 'Focus', inputMethod: 'clock', visibility: 'public', routes: { visibility: 'private' } }, {}],
          ['a workout in a space', 'dataset', workout({ routes: { visibility: 'private' } }), { space: PERS }],
          ['an unknown visibility', 'dataset', workout({ routes: { visibility: 'friends' } }), {}],
          ['a routes that isn’t an object', 'dataset', workout({ routes: 'public' }), {}],
          ['an undefined routes key', 'dataset', workout({ routes: undefined }), {}],
        ]
        for (const [what, substrate, fields, opts] of dropped) {
          const t = await store.createTracker(substrate, fields, opts)
          const sent = sentFor(t, C[substrate])
          ok(t && !('routes' in t.value) && sent && !('routes' in sent), `no routes on ${what}: ${JSON.stringify({ state: t?.value?.routes, sent: sent?.routes })}`)
        }

        // ---- a workout without routes writes the record it always did
        const fields = buildPresetFields(PRESETS['workout-run'])
        const plainWk = await store.createTracker('dataset', { ...fields, visibility: 'public' })
        const expected = { $type: C.dataset, ...fields, visibility: 'public', createdAt: null, updatedAt: null }
        ok(same({ ...sentFor(plainWk), createdAt: null, updatedAt: null }, expected), `a workout without routes: the record as built, nothing added: ${JSON.stringify(keysOf(sentFor(plainWk)))}`)
        ok(!('routes' in plainWk.value), 'no routes key')

        // ---- Duplicate keeps it; a copy into a space drops it
        const dup = await store.copyTracker('dataset', { ...pub.value, name: 'Running copy' })
        ok(same(dup.value.routes, { visibility: 'public' }) && same(sentFor(dup)?.routes, { visibility: 'public' }), 'Duplicate keeps Public routes')
        const dupPriv = await store.copyTracker('dataset', { ...priv.value, name: 'Cycling copy' })
        ok(same(dupPriv.value.routes, { visibility: 'private' }), 'and private ones')
        const own = await store.copyTracker('dataset', { ...pub.value, name: 'Running copy' }, { uri: pub.uri, did: ME })
        ok(same(own.value.routes, { visibility: 'public' }), 'a copy naming your own tracker keeps them')
        const theirs = await store.copyTracker('dataset', { ...pub.value, name: 'Running' }, { uri: 'at://did:plc:mira/app.ethogram.dataset/run', did: 'did:plc:mira' }, { visibility: 'public' })
        ok(!('routes' in theirs.value) && !('routes' in (sentFor(theirs) || {})) && theirs.value.entryMode === 'workout', 'Track this too (someone else’s workout): a workout with routes off')
        const intoSpace = await store.copyTracker('dataset', { ...priv.value, name: 'Cycling copy' }, undefined, { space: PERS })
        ok(!('routes' in intoSpace.value) && !('routes' in (sentFor(intoSpace) || {})), 'a copy kept in a space has none (routes aren’t offered there)')

        // ---- a challenge's template, and its clone, carry none
        const tpl = buildTemplate({ tracker: pub })
        ok(!('routes' in tpl), `the template has no routes: ${JSON.stringify(Object.keys(tpl))}`)
        const ch = { uri: 'at://did:plc:mira/app.ethogram.challenge/' + rk(), value: { name: 'Autumn miles', substrate: 'dataset', visibility: 'public', goal: { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', targetValue: 100000000 }, template: tpl } }
        const clone = await store.joinChallengeByClone(ch, 'Alex')
        ok(clone && !('routes' in (valueOf(clone) || {})) && !('routes' in (sentFor(clone) || {})), 'the clone keeps no routes (off for the joiner)')
        // An older template that says routes: the clone's whitelist never takes it.
        const dirty = await store.joinChallengeByClone({ ...ch, uri: 'at://did:plc:mira/app.ethogram.challenge/' + rk(), value: { ...ch.value, template: { ...tpl, routes: { visibility: 'public' } } } }, 'Alex')
        ok(dirty && !('routes' in (valueOf(dirty) || {})), 'nor from a template that names them')

        // ---- updateTracker: on, moved, off (no key), never on a plain form
        const wk = await store.createTracker('dataset', workout({ name: 'Walks', sport: 'walk', fields: workoutColumns('walk') }))
        await store.updateTracker(wk, { routes: { visibility: 'public' } })
        ok(same(valueOf(wk).routes, { visibility: 'public' }) && same(sentFor(wk)?.routes, { visibility: 'public' }), 'turned on: Public')
        await store.updateTracker(wk, { routes: { visibility: 'private', extra: 1 } })
        ok(same(valueOf(wk).routes, { visibility: 'private' }) && same(sentFor(wk)?.routes, { visibility: 'private' }), 'moved: exactly { visibility }')
        await store.updateTracker(wk, { routes: undefined })
        const offOp = opFor(wk)
        ok(!('routes' in valueOf(wk)) && offOp && !('routes' in offOp.record), `turned off: no routes key in the store or the op (never undefined): ${JSON.stringify(Object.keys(offOp?.record || {}))}`)
        await store.updateTracker(wk, { routes: { visibility: 'secret' } })
        ok(!('routes' in valueOf(wk)), 'an unknown visibility: off')
        await store.updateTracker(wk, { name: 'Walking', entryMode: 'generic', routes: { visibility: 'public' } })
        ok(valueOf(wk).entryMode === 'workout' && same(valueOf(wk).routes, { visibility: 'public' }), 'the entryMode lock holds, then routes are cleaned against it')
        const lifts = await store.createTracker('dataset', { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], visibility: 'public' })
        await store.updateTracker(lifts, { entryMode: 'workout', routes: { visibility: 'public' } })
        ok(!('routes' in valueOf(lifts)) && !('entryMode' in valueOf(lifts)) && !('routes' in (sentFor(lifts) || {})), 'a plain form never gains routes, even with an entryMode in the same update')
        const beforeOff = JSON.stringify({ ...valueOf(plainWk), updatedAt: null })
        await store.updateTracker(plainWk, { name: plainWk.value.name })
        ok(JSON.stringify({ ...valueOf(plainWk), updatedAt: null }) === beforeOff, 'an update of a workout without routes writes the record as before')
      } finally {
        store.resetTrackers()
        for (const [k, d] of Object.entries(saved)) {
          if (d) Object.defineProperty(globalThis, k, d)
          else delete globalThis[k]
        }
      }
    })

    await groupAsync('a day logged again, a step added, an entry put back: the store’s record writers', async () => {
      const ME = 'did:plc:rwme'
      const notFound = async () => {
        throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
      }
      const agent = { com: { atproto: { repo: { listRecords: async () => ({ data: { records: [] } }), getRecord: notFound, describeRepo: async () => ({ data: { collections: [] } }), putRecord: async () => ({ data: {} }), createRecord: async () => ({ data: {} }), deleteRecord: async () => ({ data: {} }) } } } }
      const saved = {}
      for (const k of ['navigator', 'localStorage']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
      const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
      const net = { onLine: true }
      put('navigator', net)
      const mem = new Map()
      put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
      const ops = globalThis.__wkOps
      const S = () => store.getTrackerState()
      const rowsOf = (t) => S().entriesByTracker[t.uri] || []
      const sentEntry = (rkey) => ops.get(`${ME}::${C.entry}::${rkey}`)?.record || null
      try {
        store.resetTrackers()
        store.initTrackers(agent, ME, 'rw.test')
        const t0 = Date.now()
        while (!S().settledAt && Date.now() - t0 < 3000) await new Promise((res) => setTimeout(res, 20))
        ok(!!S().settledAt, 'the store loads against the empty PDS')
        net.onLine = false

        // ---- a number logged again keeps the day's note
        const make = (over = {}) => store.createTracker('number', { name: 'Coffee', inputMethod: 'counter', visibility: 'unlisted', ...over })
        const day0 = (t, date) => rowsOf(t).find((e) => !date || e.value.date === date)
        const keeps = async (what, write, want = 'Legs sore', over = {}) => {
          const t = await make(over)
          await store.logNumber(t, 3, { note: 'Legs sore' })
          await write(t)
          const e = day0(t)
          ok(e?.value?.note === want && sentEntry(e?.rkey)?.note === want, `${what}: the day’s note stays, here and in what is sent: ${JSON.stringify(sentEntry(e?.rkey)?.note)}`)
          return e
        }
        const again = await keeps('logged again', (t) => store.logNumber(t, 5))
        ok(again.value.value === 5, 'with the new figure')
        await keeps('added to', (t) => store.logNumber(t, 1, { op: 'add' }))
        const tapped = await keeps('a counter’s +1 and −1', async (t) => {
          await Promise.all([store.stepCounter(t, 1), store.stepCounter(t, 1)])
          await store.stepCounter(t, -1)
        })
        ok(tapped.value.value === 4, `the count is the taps’ (${tapped.value.value})`)
        await keeps('a quick pick', (t) => store.applyPreset(t, { value: 2, op: 'set' }))
        await keeps('a quick pick with a note of its own', (t) => store.applyPreset(t, { value: 2, op: 'add', note: 'Espresso' }))
        await keeps('that pick from the page’s foot', (t) => { const w = presetWrite(t, { value: 2, op: 'add', note: 'Espresso' }); return store.logNumber(t, w.value, w.opts) })
        await keeps('a yes after a recorded miss', async (t) => {
          await store.logNumber(t, 0)
          await store.tapToggle(t, rowsOf(t))
        }, 'Legs sore', { inputMethod: 'toggle' })
        await keeps('a note given with it', (t) => store.logNumber(t, 5, { note: 'Fine now' }), 'Fine now')
        await keeps('a note given with a tap', (t) => store.stepCounter(t, 1, { note: 'Fine now' }), 'Fine now')
        const pick = await make()
        await store.applyPreset(pick, { value: 2, op: 'set', note: 'Espresso' })
        ok(day0(pick).value.note === 'Espresso', 'a quick pick’s own note on a day with none')
        await store.clearDay(pick)
        await store.logNumber(pick, 1)
        ok(!('note' in day0(pick).value), 'a day cleared starts with no note')
        await store.logNumber(pick, 2, { date: day(-1) })
        ok(!('note' in day0(pick, day(-1)).value), 'nor does another day take one')
        // When it was first written, which is what XP goes by (LATE_DAYS).
        const firstWritten = '2020-01-01T08:00:00.000Z'
        const past = () => day0(pick, day(-1)).value
        const today = () => rowsOf(pick).find((e) => e.value.date !== day(-1)).value
        for (const of of [past, today]) of().createdAt = firstWritten
        await store.logNumber(pick, 3, { date: day(-1) })
        await store.logNumber(pick, 3)
        ok(past().createdAt === firstWritten && past().value === 3, 'a past day logged again keeps when it was first written')
        ok(today().createdAt > firstWritten && today().value === 3, 'and today is written now')

        // ---- a step added goes after the last one drawn
        const drawn = (t) => project.stepsInOrder(S().trackers.find((x) => x.uri === t.uri).value.milestones).map((m) => m.title)
        const steps = (...list) => list.map(([title, order]) => ({ id: title, title, done: false, ...(order === undefined ? {} : { order }) }))
        const makeProject = (milestones) => store.createTracker('project', { name: 'Shed', visibility: 'unlisted', milestones })
        const shed = await makeProject(steps(['a', 0], ['b', 1], ['c', 2], ['d', 3]))
        await store.removeMilestone(shed, 'a')
        await store.removeMilestone(shed, 'b')
        await store.addMilestone(shed, 'e')
        ok(same(drawn(shed), ['c', 'd', 'e']), `two steps removed, one added: it is drawn last: ${JSON.stringify(drawn(shed))}`)
        await store.addLinkedMilestone(shed, { trackerUri: pick.uri, title: 'f' })
        ok(same(drawn(shed), ['c', 'd', 'e', 'f']), `and so is a linked one: ${JSON.stringify(drawn(shed))}`)
        const plainSteps = await makeProject(steps(['a', 0], ['b', 1]))
        await store.addMilestone(plainSteps, 'c')
        ok(S().trackers.find((x) => x.uri === plainSteps.uri).value.milestones[2].order === 2, 'steps in their places: the next number, as before')
        const bare = await makeProject(steps(['a'], ['b']))
        await store.addMilestone(bare, 'c')
        ok(same(drawn(bare), ['a', 'b', 'c']), 'steps with no number at all: last')
        const first = await makeProject([])
        await store.addMilestone(first, 'a')
        ok(S().trackers.find((x) => x.uri === first.uri).value.milestones[0].order === 0, 'the first step is 0')

        // ---- a copy's plan starts by the clock of the page that asked
        const plan = { type: 'reach', aggregation: 'sum', targetValue: 24, startDate: '2026-01-01T12:00:00.000Z', deadline: '2026-12-31T12:00:00.000Z', countFrom: 'start' }
        const copied = await store.copyTracker('number', { name: 'Books', inputMethod: 'counter', goal: plan, createdAt: '2026-01-01T08:00:00Z' }, undefined, { now: new Date('2031-03-05T10:00:00') })
        ok(copied.value.goal.startDate === '2031-03-05T12:00:00.000Z' && copied.value.goal.deadline > '2032-02', `a copy's plan runs from the page's day: ${JSON.stringify(copied.value.goal)}`)
        const since = await store.copyTracker('number', { name: 'Books', inputMethod: 'counter', goal: { type: 'reach', aggregation: 'sum', targetValue: 24, startDate: plan.startDate } }, undefined, { now: new Date('2031-03-05T10:00:00') })
        ok(since.value.goal.startDate === '2031-03-05T12:00:00.000Z', `…and one with a start alone: ${since.value.goal.startDate}`)
        const before = dates.dayKey(new Date())
        const undated = await store.copyTracker('number', { ...since.value }, undefined)
        ok([before, dates.dayKey(new Date())].includes(undated.value.goal.startDate.slice(0, 10)), `with no clock given, today: ${undated.value.goal.startDate}`)

        // ---- what a tracker reached (D-46): kept, not an edit, never copied
        const got = [{ kind: 'goal', value: 24, at: '2031-03-05T10:00:00.000Z' }]
        const held = () => S().trackers.find((x) => x.uri === copied.uri).value
        const wasAt = held().updatedAt
        await store.recordReached(copied.uri, got)
        ok(same(held().reached, got) && held().updatedAt === wasAt && same(held().goal, copied.value.goal), 'what was reached is kept, and moves nothing else')
        ok(same([...ops.values()].find((o) => o.rkey === copied.rkey && o.collection === C.number)?.record?.reached, got), 'and is on its way to the host')
        await store.updateTracker(copied, { name: 'Books read' })
        ok(same(held().reached, got), 'an edit from a page opened before it keeps it')
        ok((await store.copyTracker('number', { ...held() }, undefined)).value.reached === undefined, 'a copy has reached nothing')
        await store.recordReached(copied.uri, [])
        ok(!('reached' in held()), 'taken back, the field goes')
        const kept = S().trackers.length
        await store.recordReached('at://did:plc:wkme/app.ethogram.number/none', got)
        ok(S().trackers.length === kept, 'a tracker that is gone')

        // ---- how its tile is drawn (D-58): one word on the record, not an edit, never in someone else's copy
        const drawnAt = held().updatedAt
        const queued = () => [...ops.values()].find((o) => o.rkey === copied.rkey && o.collection === C.number)?.record
        await store.setTileView(copied.uri, 'year')
        ok(held().tile === 'year' && held().updatedAt === drawnAt && same(held().goal, copied.value.goal), 'a picked picture is kept, and moves nothing else')
        ok(queued()?.tile === 'year', 'and is on its way to the host')
        await store.updateTracker(copied, { name: 'Books this year' })
        ok(held().tile === 'year', 'an edit from a page opened before it keeps it')
        ok((await store.copyTracker('number', { ...held() }, undefined)).value.tile === 'year', 'Duplicate keeps it')
        ok(!('tile' in (await store.copyTracker('number', { ...held() }, { uri: 'at://did:plc:other/app.ethogram.number/x', did: 'did:plc:other', handle: 'o.test' })).value), 'Track this too drops it')
        ops.clear()
        await store.setTileView(copied.uri, 'year')
        ok(!ops.size, 'the picture it has already: nothing is written')
        await store.setTileView(copied.uri, '')
        ok(!('tile' in held()) && queued() && !('tile' in queued()), 'back to the one it starts with: the field goes')
        await store.setTileView('at://did:plc:wkme/app.ethogram.number/none', 'year')
        ok(ops.size === 1, 'a tracker that is gone')

        // ---- where its owner put it on the board (D-80): a number on the record, not an edit, in no copy
        const at = (t) => S().trackers.find((x) => x.uri === t.uri).value
        const [pa, pb, pc] = [await store.createTracker('number', { name: 'A', inputMethod: 'counter' }), await store.createTracker('time', { name: 'B', inputMethod: 'clock' }), await store.createTracker('list', { name: 'C', inputMethod: 'note' })]
        const edited = [pa, pb, pc].map((t) => at(t).updatedAt)
        const none = { kind: 'none', key: 'none', trackers: [pa, pb, pc] }
        ops.clear()
        await store.moveTile(none, 2, 0)
        ok(at(pc).position < at(pa).position && at(pa).position < at(pb).position, `C taken to the front: ${[pc, pa, pb].map((t) => at(t).position)}`)
        ok(ops.size === 3 && [...ops.values()].every((o) => Number.isSafeInteger(o.record?.position)), `the first move writes the three of them (${ops.size})`)
        ok(same([pa, pb, pc].map((t) => at(t).updatedAt), edited), 'and is an edit of none')
        ops.clear()
        await store.moveTile({ ...none, trackers: [pc, pa, pb] }, 1, 2)
        ok(at(pc).position < at(pb).position && at(pb).position < at(pa).position, 'A taken to the end')
        ok(same([...ops.values()].map((o) => o.rkey), [pa.rkey]), 'the next writes the one that moved')
        ops.clear()
        await store.moveTile({ ...none, trackers: [pc, pb, pa] }, 2, 2)
        ok(!ops.size, 'let go of where it was: nothing is written')
        await store.updateTracker(pa, { name: 'A again' })
        ok(Number.isSafeInteger(at(pa).position), 'an edit from a page opened before it keeps it')
        ok(!('position' in (await store.copyTracker('number', { ...at(pa) }, undefined)).value), 'Duplicate goes where a new tracker does')
        ok(!('position' in (await store.copyTracker('number', { ...at(pa) }, { uri: 'at://did:plc:other/app.ethogram.number/x', did: 'did:plc:other', handle: 'o.test' })).value), 'and so does Track this too')

        // In an area it is the members that say; one it holds but doesn't draw keeps its slot.
        const body = await store.createFolder({ name: 'Body', members: [pa.uri, pb.uri, pc.uri] })
        const held1 = [pa, pb, pc].map((t) => at(t).position)
        const membersNow = () => S().folders.find((f) => f.uri === body.uri).value.members
        ops.clear()
        await store.moveTile({ kind: 'folder', key: body.uri, trackers: [pa, pc] }, 1, 0)
        ok(same(membersNow(), [pc.uri, pb.uri, pa.uri]), `in an area: ${JSON.stringify(membersNow())}`)
        ok(same([...ops.values()].map((o) => o.collection), [C.folder]), 'the area is written and no tracker')
        // By check-in it is the order it asks in.
        const ci = await store.createCheckin({ name: 'Evening', trackers: [pa.uri, pb.uri, pc.uri], schedule: { kind: 'anytime' } })
        ops.clear()
        await store.moveTile({ kind: 'checkin', key: ci.id, checkinId: ci.id, trackers: [pa, pb, pc] }, 0, 2)
        ok(same(store.checkinById(ci.id).trackers, [pb.uri, pc.uri, pa.uri]), `in a check-in: ${JSON.stringify(store.checkinById(ci.id).trackers)}`)
        ok(same([pa, pb, pc].map((t) => at(t).position), held1), 'neither moves a tracker’s own place')

        // ---- an Undo puts an entry back in its day's place
        const list = async (substrate, over) => {
          const t = await store.createTracker(substrate, { name: 'Garden', visibility: 'unlisted', ...over })
          const add = (date, text) => (substrate === 'list' ? store.addListEntry(t, { text, date }) : store.addRow(t, { date, fields: [{ key: 'n', value: 1 }], note: text }))
          for (const [date, text] of [[day(0), 'today'], [day(-3), 'three days ago'], [day(-1), 'yesterday']]) {
            await add(date, text)
            await new Promise((res) => setTimeout(res, 3))
          }
          const inOrder = rowsOf(t).map((e) => e.value.date)
          ok(same(inOrder, [day(-3), day(-1), day(0)]), `${substrate}: logged out of order, kept by day: ${JSON.stringify(inOrder)}`)
          const gone = rowsOf(t)[1]
          await store.deleteListEntry(t, gone)
          await store.restoreEntry(t, gone)
          ok(same(rowsOf(t).map((e) => e.value.date), inOrder), `${substrate}: deleted and put back, still by day: ${JSON.stringify(rowsOf(t).map((e) => e.value.date))}`)
        }
        await list('list', { inputMethod: 'note' })
        await list('dataset', { inputMethod: 'form', fields: [{ key: 'n', label: 'N', type: 'number' }] })
      } finally {
        store.resetTrackers()
        for (const [k, d] of Object.entries(saved)) {
          if (d) Object.defineProperty(globalThis, k, d)
          else delete globalThis[k]
        }
      }
    })
  }
} else console.log('workouts · the store  (skipped: esbuild is not installed)')

console.log(`\n${checks - failures} of ${checks} checks passed`)
if (failures) {
  console.error(`${failures} failed`)
  process.exit(1)
}

#!/usr/bin/env node
/**
 * check-tracker-models — the salvaged tracker models' test bench
 * (data-map §7.1, plan P2.11).
 *
 * The legacy UI is being deleted, so the logic it carried was moved into kept
 * pure modules under src/utils/. While BOTH copies still exist, this script
 * runs them side by side on the same stored shapes and asserts the new one
 * says what the old one said: exactly where the behaviour is unchanged, the
 * same figures where only the copy was rewritten (spec §7), and the named
 * fixes where it was meant to change. Once the legacy files are gone, drop
 * the legacy imports and keep the pinned expectations.
 *
 *   node scripts/check-tracker-models.mjs     → exits 0, prints a line per group
 *   CHECK_WITHOUT_LEGACY=1 node scripts/check-tracker-models.mjs
 *       → the same run as if the legacy modules were deleted: every check
 *         that reads one is skipped, the pinned ones still pass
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
import * as goalForm from '../src/utils/goalForm.js'
import * as dataset from '../src/utils/dataset.js'
import * as spec from '../src/utils/spec.js'
import * as draftM from '../src/utils/trackerDraft.js'
import * as entryActions from '../src/utils/entryActions.js'
import * as timeEntry from '../src/utils/timeEntry.js'
import * as game from '../src/utils/game.js'
import * as charts from '../src/utils/charts.js'
import * as completions from '../src/utils/completions.js'

// ---- the legacy copies they were salvaged from (optional) ------------------
// P2.11 deletes these with the legacy UI (D-7), so none is a static import: a
// module that is gone (or no longer loads) becomes the GONE stand-in below,
// and every check that touches it counts as skipped while the pinned checks
// (the ones that never read legacy code) run on. The script keeps working
// through the deletion commit and after it.
let legacyTouched = false
let legacySkipped = 0
const legacyMissing = []
const NO_ITER = () => [][Symbol.iterator]()
// Any touch of a gone module (a property, a call, a loop, a string, JSON)
// flags the check being built and yields GONE again; a loop over it is empty.
const GONE = new Proxy(() => {}, {
  get(_, key) {
    legacyTouched = true
    if (key === 'then') return undefined
    if (key === Symbol.iterator) return NO_ITER
    if (key === Symbol.toPrimitive) return () => ''
    if (key === 'toJSON') return () => null
    return GONE
  },
  apply() {
    legacyTouched = true
    return GONE
  },
  has() {
    legacyTouched = true
    return false
  },
  ownKeys() {
    legacyTouched = true
    return []
  },
})
// `CHECK_WITHOUT_LEGACY=1 node scripts/check-tracker-models.mjs` runs as if
// the legacy UI were already deleted: the dry run for the P2.11 commit.
const WITHOUT_LEGACY = !!process.env.CHECK_WITHOUT_LEGACY
async function legacyModule(rel) {
  if (WITHOUT_LEGACY) {
    legacyMissing.push(rel)
    return GONE
  }
  try {
    return await import(rel)
  } catch {
    legacyMissing.push(rel)
    return GONE
  }
}
const L = await legacyModule('../src/utils/timeline.js')
const homeView = await legacyModule('../src/utils/homeView.js')
const soloView = await legacyModule('../src/utils/soloView.js')
const soloBody = await legacyModule('../src/utils/soloBodyView.js')
const tsView = await legacyModule('../src/utils/trackSettingsView.js')
const createView = await legacyModule('../src/utils/createView.js')
const insightsView = await legacyModule('../src/utils/insightsView.js')
const profileView = await legacyModule('../src/utils/profileView.js')
const sheetRoutes = await legacyModule('../src/utils/sheetRoutes.js')
const mtSpec = await legacyModule('../src/components/mt/spec.js')
const mtNum = await legacyModule('../src/components/mt/num.js')

import { deriveGoalStatus } from '../src/utils/goals.js'
import { PRESETS, buildPresetFields } from '../src/constants/onboardingPresets.js'
import { TRACKER_COLLECTIONS as C } from '../src/services/trackerService.js'

let failures = 0
let checks = 0

function ok(cond, what) {
  // A check that read a deleted legacy module compares against nothing.
  if (legacyTouched) {
    legacyTouched = false
    legacySkipped++
    return
  }
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}

function group(name, fn) {
  console.log(name)
  legacyTouched = false
  fn()
}

async function groupAsync(name, fn) {
  console.log(name)
  legacyTouched = false
  await fn()
}

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
// The figures a reading carries, in order: the arithmetic, without the words.
const digits = (s) => String(s ?? '').match(/\d+(?:[.,]\d+)*/g) || []
const sameDigits = (a, b) => same(digits(a), digits(b))
const noEmDash = (s) => !String(s ?? '').includes('—')
// Seconds out of a duration in either voice: '0:35', '1:31', '1h 06m', '35m', '2h'.
const secsOf = (s) => {
  const t = String(s ?? '')
  const clock = t.match(/(\d+):(\d{2})/)
  if (clock) return Number(clock[1]) * 3600 + Number(clock[2]) * 60
  const h = t.match(/(\d+)h/)
  const m = t.match(/(\d+)m\b/)
  return (h ? Number(h[1]) * 3600 : 0) + (m ? Number(m[1]) * 60 : 0)
}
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
   Fixtures: the stored shapes, not convenient ones (as check-timeline).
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
  uri: `at://did:plc:test/to.atpota.tracker.${substrate}/${rkey}`,
  cid: null,
  rkey,
  ...extra,
  value: { $type: `to.atpota.tracker.${substrate}`, visibility: 'public', createdAt: at(-90, 9), ...value },
})

const entry = (t, v) => ({
  rkey: v.rkey || rk(),
  value: {
    $type: 'to.atpota.tracker.entry',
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
const WEEK_L = L.windowFor('week', NOW, NOW)
const WEEK = dates.weekWindow(NOW, NOW)
const live = trackers.filter((t) => !t.value?.archivedAt)
const eOf = (t) => entriesByTracker[t.uri] || []

/* ==========================================================================
   1. dates.js ⇐ timeline.js, soloView.js, soloBodyView.js
   ========================================================================== */

group('dates', () => {
  for (let n = -400; n <= 400; n += 37) {
    const d = new Date(NOW)
    d.setDate(d.getDate() + n)
    ok(dates.dayKey(d) === L.dayKey(d), `dayKey ${n}`)
    ok(dates.dayName(d) === L.dayName(d), `dayName ${n}`)
    ok(dates.isoWeek(d) === L.isoWeek(d), `isoWeek ${n}`)
    const k = dates.dayKey(d)
    ok(dates.parseDayKey(k).getTime() === L.parseDayKey(k).getTime(), `parseDayKey ${k}`)
    ok(dates.dayName(k) === L.dayName(k), `dayName of a key ${k}`)
    const w = dates.weekWindow(d, NOW)
    const lw = L.windowFor('week', d, NOW)
    ok(w.start.getTime() === lw.start.getTime() && w.end.getTime() === lw.end.getTime(), `weekWindow span ${n}`)
    ok(
      same(
        w.cols,
        lw.cols.map((c) => ({ key: c.key, label: c.label, long: c.long, short: c.short, today: c.today, future: c.future })),
      ),
      `weekWindow cols ${n}`,
    )
    for (const delta of [-3, -1, 0, 2]) {
      ok(dates.shiftWeek(d, delta).getTime() === L.shiftAnchor('week', d, delta).getTime(), `shiftWeek ${n} ${delta}`)
    }
  }
  ok(dates.dayKey() === L.dayKey(), 'dayKey defaults to now')
  ok(WEEK.cols.length === 7 && WEEK.cols[0].short === 'Mon', 'a week runs Monday to Sunday')
  ok(WEEK.cols.filter((c) => c.today).length === 1 && WEEK.cols[5].today, 'Saturday is today in the pinned week')
  ok(WEEK.cols[6].future && !WEEK.cols[4].future, 'Sunday is still to come')
  ok(WEEK.cols[0].label === 'Mon 14' && WEEK.cols[1].label === 'Tue' && WEEK.cols[5].label === 'Sat 19', 'labels date the first column and today')

  // The week the clocks go back (Sunday 25 October 2026 in London): seven columns, local midnights.
  const dst = dates.weekWindow(new Date(2026, 9, 21, 12), NOW)
  ok(same(dst.cols.map((c) => c.key), ['2026-10-19', '2026-10-20', '2026-10-21', '2026-10-22', '2026-10-23', '2026-10-24', '2026-10-25']), 'the DST week keeps seven local days')
  ok(dst.end.getHours() === 0 && dst.end.getDate() === 26, 'it ends at local midnight after the change')

  ok(same(dates.weekDays(NOW), soloView.weekDays(NOW)), 'weekDays matches soloView')
  ok(dates.weekDays(NOW)[6].today && dates.weekDays(NOW)[0].key === day(-6), 'weekDays: today last, six days back first')

  const ordered = soloBody.newestFirst(eOf(strength))
  ok(same(dates.groupByDay(ordered, NOW), soloBody.groupByDay(ordered, NOW)), 'groupByDay matches soloBodyView')
  ok(same(dates.groupByDay(eOf(water), NOW).map((g) => g.sub), ['', '', 'today']), 'groupByDay marks today')

  for (const iso of [at(0, 9, 5), at(-3, 23, 59), '', null, 'nonsense', '2026-08-20']) {
    ok(dates.hhmm(iso) === soloBody.hhmm(iso), `hhmm(${iso}) matches soloBodyView`)
    ok(dates.shortDate(iso) === soloBody.shortDate(iso), `shortDate(${iso}) matches soloBodyView`)
  }
  ok(dates.hhmm(new Date(2026, 0, 1, 7, 3)) === '07:03', 'hhmm takes a Date')
  ok(dates.hhmm(new Date(2026, 0, 1, 7, 3)) === mtNum.hhmm(new Date(2026, 0, 1, 7, 3)), 'hhmm matches mt/num for a Date')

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
  for (const s of [0, 1, 29, 30, 59, 60, 61, 89, 90, 2520, 3599, 3600, 3660, 5520, 9840, 36000, 86399, -5, null, 'x']) {
    ok(duration.hoursMins(s) === L.hoursMins(s), `hoursMins(${s}) matches timeline`)
  }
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
  for (const s of [0, 59, 60, 2520, 3600, 3660, 3959, 5520, 7200, 86399, -5, null, 'x']) {
    ok(duration.hoursSpaced(s) === L.hoursSpaced(s), `hoursSpaced(${s}) matches timeline: ${duration.hoursSpaced(s)}`)
  }

  for (const [v, lo, hi] of [[5, 0, 10], [-1, 0, 10], [11, 0, 10]]) ok(num.clamp(v, lo, hi) === mtNum.clamp(v, lo, hi), `clamp(${v})`)
  for (const [raw, step, lo, hi] of [[13, 5, 0, 100], [0.123, 0.01, 0, 1], [150, 10, 0, 100], [-3, 2, 0, 9]]) {
    ok(num.snapToStep(raw, step, lo, hi) === mtNum.snapToStep(raw, step, lo, hi), `snapToStep(${raw}, ${step})`)
  }
  for (const [v, lo, hi] of [[5, 0, 10], [5, 5, 5], [20, 0, 10]]) {
    ok(num.ratio(v, lo, hi) === mtNum.ratio(v, lo, hi), `ratio(${v})`)
    ok(num.pct(v, lo, hi) === mtNum.pct(v, lo, hi), `pct(${v})`)
    ok(num.pctStr(v, lo, hi) === mtNum.pctStr(v, lo, hi), `pctStr(${v})`)
  }
  for (const n of ['', 'mira', 'Mira Okafor', '@jonas.berg', 'a-b-c', null]) ok(num.initials(n) === mtNum.initials(n), `initials(${n})`)

  ok(clock.LAST_CLOCK_KEY === homeView.LAST_CLOCK_KEY && clock.LAST_CLOCK_KEY === 'tracker-last-clock', 'the storage key is kept')
  for (const [s, nowMs] of [[at(0, 13, 50), NOW.getTime()], ['', NOW.getTime()], [at(0, 15, 0), NOW.getTime()]]) {
    ok(clock.elapsedSeconds(s, nowMs) === homeView.elapsedSeconds(s, nowMs), `elapsedSeconds(${s})`)
  }
  ok(clock.elapsedSeconds(at(0, 13, 50), NOW.getTime()) === 42 * 60, 'a clock started 42 minutes ago reads 2520 s')

  // Device memory, through a stand-in localStorage.
  const mem = new Map()
  globalThis.localStorage = { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) }
  ok(clock.readLastClock('did:plc:a') === null, 'nothing remembered yet')
  clock.writeLastClock('did:plc:a', reading.uri)
  clock.writeLastClock('did:plc:b', 'at://x/y/z')
  ok(clock.readLastClock('did:plc:a') === reading.uri && homeView.readLastClock('did:plc:a') === reading.uri, 'both copies read the same memory')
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
    'at://did:plc:auth/space/to.atpota.tracker.space.group/3kx/did:plc:me/to.atpota.tracker.time/3ky',
    'at://did:plc:auth/space/to.atpota.tracker.space.personal/self/did:plc:me/to.atpota.tracker.number/abc',
    'not-a-uri',
    '',
    null,
    'at://did:plc:x/only-two',
  ]
  for (const u of uris) {
    ok(same(permalinks.splitAtUri(u), sheetRoutes.splitAtUri(u)), `splitAtUri(${u})`)
    for (const suffix of [undefined, 'edit', 'edit/goal', 'history', 'log']) {
      ok(permalinks.recordPathForUri(u, suffix) === sheetRoutes.recordPathForUri(u, suffix), `recordPathForUri(${u}, ${suffix})`)
    }
  }
  ok(permalinks.recordPathForUri(run.uri) === '/profile/did:plc:test/to.atpota.tracker.number/run', 'the public permalink shape')
  ok(
    permalinks.recordPathForUri(uris[2]) === '/space/did:plc:auth/to.atpota.tracker.space.group/3kx/did:plc:me/to.atpota.tracker.time/3ky',
    'the space permalink shape',
  )
  const space = { authority: 'did:plc:auth', type: 'to.atpota.tracker.space.group', skey: '3kx' }
  ok(permalinks.recordUri('did:plc:me', C.time, '3ky', space) === sheetRoutes.recordUri('did:plc:me', C.time, '3ky', space), 'recordUri in a space')
  ok(permalinks.recordUri('did:plc:me', C.time, '3ky') === sheetRoutes.recordUri('did:plc:me', C.time, '3ky'), 'recordUri in public')
  ok(permalinks.recordUri('did:plc:me', C.time, '3ky', space) === uris[2], 'recordUri round-trips a space uri')

  const paths = [
    '/profile/did:plc:me',
    '/profile/alice.bsky.social/activity',
    '/profile/did:plc:me/people',
    '/profile/did:plc:me/to.atpota.tracker.number/run',
    '/profile/did:plc:me/to.atpota.tracker.number/run/edit',
    '/profile/did:plc:me/to.atpota.tracker.number/run/edit/goal',
    '/profile/did:plc:me/to.atpota.tracker.number/run/history',
    '/profile/did:plc:me/to.atpota.tracker.list/x/log',
    '/profile/did:plc:me/nsid',
    '/profile/edit',
    '/profile',
    '/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time/3ky',
    '/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time/3ky/edit/categories',
    '/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time',
    '/space/a%3Ab/t/k/d/n/r/log',
    '/trackers',
    '',
    null,
  ]
  for (const p of paths) ok(same(permalinks.parseRecordRoute(p), sheetRoutes.parseRecordRoute(p)), `parseRecordRoute(${p})`)
  for (const n of [C.dataset, C.time, C.game, C.list, C.number, C.project, 'x']) {
    ok(permalinks.composerForCollection(n) === sheetRoutes.composerForCollection(n), `composerForCollection(${n})`)
  }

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
    ['/profile/did:plc:me/to.atpota.tracker.number/run/edit', true],
    ['/profile/did:plc:me/to.atpota.tracker.number/run/edit/goal', true],
    ['/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time/3ky/edit', true],
    ['/profile/did:plc:me/to.atpota.tracker.number/run', false],
    ['/profile/did:plc:me/to.atpota.tracker.list/x/log', false],
    ['/quick-log', false],
    ['/compose', false],
    [null, false],
  ]
  for (const [p, want] of flows) ok(permalinks.isFlowPath(p) === want, `isFlowPath(${p}) → ${want}`)
  ok(permalinks.isFlowPath('/', { firstRun: true }) && permalinks.isFlowPath('/friends', { firstRun: true }), 'first run is a flow wherever it shows')
  ok(permalinks.isFlowPath('/friends/groups', { busy: true }) && !permalinks.isFlowPath('/friends/groups'), 'a screen holding a draft on an unnamed route says busy')

  // The legacy rule, kept beside it until the swap: the same answers as
  // sheetRoutes#isFlowPath for every path either UI routes.
  const legacyPaths = [
    ...flows.map(([p]) => p),
    ...paths,
    '/quick-log',
    '/quick-log/edit',
    '/folder/new',
    '/challenges/new',
    '/compose',
    '/moderate',
    '/report',
    '/insights/report',
    '/insights/chart',
    '/settings/groups/new',
    '/timer/reconcile',
    '/settings',
    '/feed',
    '/log',
    '/log/past',
  ]
  for (const p of legacyPaths) ok(permalinks.isLegacyFlowPath(p) === sheetRoutes.isFlowPath(p), `isLegacyFlowPath(${p}) matches the legacy rule`)
  ok(permalinks.isLegacyFlowPath('/compose') && permalinks.isLegacyFlowPath('/profile/did:plc:me/to.atpota.tracker.list/x/log'), 'pinned: the composer pages are legacy flows')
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

  for (const t of trackers) ok(kept.paceFor(t) === L.paceFor(t), `paceFor(${t.value.name})`)
  ok(Math.abs(kept.paceFor(run) - 20 / 7) < 1e-9, 'a weekly 20 km sum paces 2.86 a day')

  // keptOnDate: identical for everything but a project with linked steps.
  for (const t of trackers) {
    for (const c of WEEK.cols) {
      ok(kept.keptOnDate(t, eOf(t), c.key, NOW) === L.keptOnDate(t, eOf(t), c.key, NOW), `keptOnDate(${t.value.name}, ${c.key})`)
    }
    ok(kept.keptOnDate(t, eOf(t), NOW, NOW) === L.keptOnDate(t, eOf(t), NOW, NOW), `keptOnDate(${t.value.name}, a Date)`)
  }
  for (const c of WEEK.cols) {
    ok(same(kept.keptOn(trackers, entriesByTracker, c.key, NOW), L.keptOn(trackers, entriesByTracker, c.key, NOW)), `keptOn(${c.key})`)
  }

  // The fix: a goal-carrying project whose linked step's goal is met.
  const metWater = { ...water, uri: 'at://did:plc:test/to.atpota.tracker.number/w2' }
  const metEntries = { [metWater.uri]: [entry(metWater, { date: day(0), value: 9 })] }
  const proj = tracker('project', 'p2', {
    name: 'Linked',
    goal: { type: 'reach', targetValue: 1 },
    milestones: [{ id: 'a', title: 'A', order: 0, done: true }, { id: 'b', title: 'B', order: 1, trackerUri: metWater.uri }],
  })
  ok(deriveGoalStatus(metWater, metEntries[metWater.uri]).met === true, 'the linked goal is met')
  ok(L.keptOnDate(proj, [], day(0), NOW) === false, 'legacy: a linked step never reads done')
  ok(kept.keptOnDate(proj, [], day(0), NOW, { trackers: [metWater], entriesByTracker: metEntries }) === true, 'fixed: the linked step reads its goal')
  let noCtxKept
  const keptWarned = captureWarn(() => (noCtxKept = kept.keptOnDate(proj, [], day(0), NOW)))
  ok(noCtxKept === false, 'without the trackers it reads as before')
  ok(keptWarned.length === 1 && keptWarned[0].startsWith('kept.keptOnDate:'), `and warns that it needs them: ${keptWarned}`)
  ok(kept.keptOn([proj, metWater], metEntries, day(0), NOW).kept === 2, 'keptOn passes the trackers along')

  // ledgerRows, transposed: the same figures per cell as the legacy rows, in
  // the spec's voice (DD1): durations "1h 31m", "Done", "A note", hidden
  // "Nothing" and "Still to come tonight".
  const legacyRows = L.ledgerRows(trackers, entriesByTracker, { window: WEEK_L, now: NOW })
  const rows = kept.ledgerRows(trackers, entriesByTracker, { window: WEEK, now: NOW })
  ok(rows.length === trackers.length && rows.every((r) => r.cells.length === 7), 'one row per tracker, a cell per day')
  const COPY = { kept: 'Done', missed: 'Not done' }
  for (const lr of legacyRows) {
    for (const lc of lr.cells) {
      const row = rows.find((r) => r.trackerUri === lc.trackerUri)
      const t = trackers.find((x) => x.uri === lc.trackerUri)
      const cell = row.cells.find((c) => c.date === lr.key)
      const want = COPY[lc.text] || lc.text
      if (t.substrate === 'time') ok(secsOf(cell.text) === secsOf(want) && cell.text === cell.figure, `ledger ${row.name} ${lr.key}: ${cell.text} is ${want} as a duration`)
      else if (t.substrate === 'game') ok(sameDigits(cell.text, want), `ledger ${row.name} ${lr.key}: "${cell.text}" counts ${want || 'nothing'}`)
      else if (t.substrate === 'list' || t.substrate === 'dataset') ok(!want === !cell.text && (!want || Number(want) === (Number(digits(cell.text)[0]) || 1)), `ledger ${row.name} ${lr.key}: "${cell.text}" counts ${want || 'nothing'}`)
      else ok(cell.text === want, `ledger ${row.name} ${lr.key}: ${cell.text} = ${want}`)
      ok(cell.blank === lc.blank, `ledger blank ${row.name} ${lr.key}`)
      ok(noEmDash(cell.aria) && cell.aria.startsWith(`${dates.dayName(dates.parseDayKey(lr.key))}, ${row.name}: `), `ledger aria ${row.name} ${lr.key}: ${cell.aria}`)
    }
    // The legacy per-day kept count survives as ledgerDays.
    const d = kept.ledgerDays(trackers, entriesByTracker, { window: WEEK, now: NOW }).find((x) => x.key === lr.key)
    ok(d.text === lr.kept, `ledgerDays ${lr.key}: "${d.text}" = "${lr.kept}"`)
  }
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
  // data-map §7.1 fix); legacy counted hand-ticked steps only.
  const CTX = { trackers, entriesByTracker }
  const waterMet = deriveGoalStatus(water, eOf(water)).met === true
  const steps = `${waterMet ? 3 : 2} of 4`
  for (const t of trackers) {
    const legacy = L.formatReading(t, eOf(t), NOW)
    const fresh = readings.trackerReading(t, eOf(t), NOW, CTX)
    ok(noEmDash(fresh) && !/\bwk\b|\bsess\b/.test(fresh), `trackerReading(${t.value.name}) has no Multitrack words: ${fresh}`)
    if (t.substrate === 'project') ok(fresh === `${steps} steps` && legacy === '2 of 4 steps', `trackerReading(${t.value.name}) counts the linked step: "${fresh}" (legacy "${legacy}")`)
    else if (t.value.inputMethod !== 'rating' || eOf(t).some((e) => e.value.date === day(0))) {
      ok(sameDigits(fresh, legacy), `trackerReading(${t.value.name}) carries the legacy figures: "${fresh}" vs "${legacy}"`)
    }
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
  ok(readings.trackerReading(oldOne, [], NOW) === '0 this week', 'an empty amount reads 0 this week')

  for (const t of trackers) {
    for (const c of WEEK.cols.slice(0, 6)) {
      const lt = L.runningTotal(t, eOf(t), c.key, NOW)
      const nt = readings.runningTotal(t, eOf(t), c.key, NOW, CTX)
      if (t.substrate === 'project') ok(nt.text === `${steps} steps`, `runningTotal(${t.value.name}) counts the linked step: ${nt.text}`)
      else if (t.value.inputMethod === 'rating') ok(nt.text === '' && lt.text === '—', `runningTotal(${t.value.name}) is silent for a rating`)
      else if (t.substrate === 'time') ok(secsOf(nt.text) === secsOf(lt.text), `runningTotal(${t.value.name}, ${c.key}): "${nt.text}" vs "${lt.text}"`)
      else ok(sameDigits(nt.text, lt.text), `runningTotal(${t.value.name}, ${c.key}): "${nt.text}" vs "${lt.text}"`)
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

  // entryText: every line the legacy Log printed, through the new words.
  const ENTRY_COPY = { kept: 'Done', missed: 'Not done', 'a note': 'A note', '1 row': 'A row', 'a match': 'A match', 'step done': 'Step done', win: 'Won', loss: 'Lost', draw: 'Drew' }
  const days = L.logLines(trackers, entriesByTracker, { now: NOW })
  let lines = 0
  for (const d of days) {
    for (const line of d.lines) {
      if (line.live || line.backfill) continue
      const t = trackers.find((x) => x.uri === line.trackerUri)
      const fresh = readings.entryText(t, line.item)
      lines++
      if (t.substrate === 'time') ok(secsOf(fresh) === secsOf(line.entry), `entryText time "${fresh}" vs "${line.entry}"`)
      else ok(fresh === (ENTRY_COPY[line.entry] || line.entry), `entryText ${t.value.name}: "${fresh}" vs "${line.entry}"`)
    }
  }
  ok(lines > 15, `entryText checked over ${lines} lines`)
  ok(readings.entryText(reading, { substrate: 'time', value: 3960 }) === '1h 06m', 'a session reads as a duration')

  ok(same(readings.notYetToday(trackers, entriesByTracker, NOW), L.notYetToday(trackers, entriesByTracker, NOW)), 'notYetToday matches timeline')

  for (const t of trackers) {
    for (const liveSecs of [0, 1500]) {
      const lf = soloView.soloFigure(t, eOf(t), NOW, liveSecs)
      const nf = readings.soloFigure(t, eOf(t), NOW, liveSecs, CTX)
      ok((lf == null) === (nf == null), `soloFigure(${t.value.name}) presence`)
      if (t.substrate === 'project') ok(nf.fig === steps && nf.sub === lf.sub, `soloFigure(${t.value.name}) counts the linked step: ${nf.fig}`)
      else if (lf && nf) {
        ok(sameDigits(nf.fig, lf.fig), `soloFigure(${t.value.name}) figure "${nf.fig}" vs "${lf.fig}"`)
        ok(nf.sub === lf.sub, `soloFigure(${t.value.name}) scope`)
      }
    }
  }
  ok(same(readings.soloFigure(reading, eOf(reading), NOW, 0), { fig: '1h 31m', sub: 'today' }), 'a time head reads 1h 31m today')

  ok(readings.figureFor(floss, eOf(floss)[0]) === 'Done' && readings.figureFor(floss, eOf(floss)[1]) === 'Not done', 'figureFor a yes or no')
  ok(readings.figureFor(mood, eOf(mood)[1]) === 'good · 4' && readings.figureFor(run, eOf(run)[2]) === '8.0 km', 'figureFor a rating and an amount')

  for (const t of trackers.filter((x) => x.substrate === 'number')) {
    ok(same(readings.weekNumberFigures(t, eOf(t), WEEK, NOW), soloView.weekNumberFigures(t, eOf(t), WEEK_L, NOW)), `weekNumberFigures(${t.value.name})`)
  }
  for (const t of trackers) ok(readings.quickInputFor(t) === homeView.laneInputFor(t), `quickInputFor(${t.value.name})`)
  ok(readings.quickInputFor({ ...weight, value: { ...weight.value, inputMethod: 'timer' } }) === 'value', 'the retired timer input reads as an amount')
  ok(readings.quickInputFor(null) === null, 'quickInputFor(null)')

  // pickerBounds: the same as the legacy lane wherever the two targets agree.
  for (const t of [water, floss, mood, weight, oldOne, posts, garden, coffee]) {
    ok(same(readings.pickerBounds(t, eOf(t)) && { ...readings.pickerBounds(t, eOf(t)), logged: undefined, target: undefined }, homeView.laneScrub(t, eOf(t)) && { ...homeView.laneScrub(t, eOf(t)), target: undefined }), `pickerBounds(${t.value.name}) spans like the legacy lane`)
  }
  const wb = readings.pickerBounds(water, eOf(water), { now: NOW })
  ok(wb.target === 8 && wb.value === 3 && wb.logged && wb.step === 1, `a counter steps by one toward its daily 8: ${JSON.stringify(wb)}`)
  const rb = readings.pickerBounds(run, eOf(run), { now: NOW })
  ok(rb.target === 29 && rb.min === 0 && rb.max === 150 && rb.step === 2 && !rb.logged, `a weekly sum picks toward its daily pace, over ten units or more: ${JSON.stringify(rb)}`)
  ok(readings.pickerBounds(run, eOf(run), { ceiling: 500, now: NOW }).max === 500, 'a typed figure past the span grows it')
  ok(readings.pickerBounds(weight, eOf(weight), { ceiling: 5000, now: NOW }).max === 1200, 'never past a guardrail')
  ok(readings.pickerBounds(weight, eOf(weight), { now: NOW }).min === 400 && readings.pickerBounds(weight, eOf(weight), { now: NOW }).logged === false, 'the guardrails bound the span')
  ok(same(readings.pickerBounds(mood, eOf(mood), { now: NOW }), { input: 'rating', value: 4, logged: true, min: 1, max: 5, step: 1, target: null, scale: 0 }), 'a rating spans its points')
  ok(readings.typedStored('5.25 km', 2) === 525 && readings.typedStored('', 1) === null && readings.typedStored('abc', 0) === null, 'typedStored keeps the exact figure')
  ok(readings.nextCeiling(900, 600) === 1125 && readings.nextCeiling(500, 600) === 0, 'nextCeiling')
  ok(same(readings.numberWrite(run, eOf(run), 50, NOW), { value: 50, op: 'add' }), 'a sum goal adds (nothing logged today)')
  ok(same(readings.numberWrite(water, eOf(water), 5, NOW), { value: 2, op: 'add' }), 'a sum goal adds the difference to today')
  ok(same(readings.numberWrite(weight, eOf(weight), 700, NOW), { value: 700, op: 'set' }), 'anything else sets the day')

  ok(readings.fmtReal(14.2, 1) === soloView.fmtReal(14.2, 1) && readings.fmtShort(20, 1) === soloView.fmtShort(20, 1) && readings.fmtShort(20, 1) === '20', 'fmtReal and fmtShort')
  ok(readings.fmtReal(null) === '' && readings.fmtReal('x') === '', 'fmtReal of nothing')

  const items = [
    { substrate: 'list', note: 'Picked chard' },
    { substrate: 'list' },
    { substrate: 'dataset' },
    { substrate: 'time', value: 2400, choice: 'Fiction' },
    { substrate: 'time', value: 3960 },
    { substrate: 'project', title: 'Paint' },
    { substrate: 'project' },
    { substrate: 'number', inputMethod: 'toggle', value: 1 },
    { substrate: 'number', inputMethod: 'toggle', value: 0 },
    { substrate: 'number', inputMethod: 'value', value: 84, scale: 1, unit: 'km' },
  ]
  const ITEM_COPY = { kept: 'Done', missed: 'Not done', 'a note': 'A note', 'a row': 'A row', 'a step': 'A step' }
  for (const it of items) {
    const lr = profileView.itemReading(it)
    const nr = readings.itemReading(it)
    if (it.substrate === 'time') ok(sameDigits(nr, lr.replace(/(\d+)h (\d)m/, '$1h 0$2m')) || sameDigits(nr, lr), `itemReading time "${nr}" vs "${lr}"`)
    else ok(nr === (ITEM_COPY[lr] || lr), `itemReading "${nr}" vs "${lr}"`)
  }
  ok(readings.itemReading(null) === '', 'itemReading(null)')
})

/* ==========================================================================
   6. trackers.js, folders.js ⇐ homeView.js, FolderSheet.jsx
   ========================================================================== */

group('trackers and folders', () => {
  const challengeUri = `at://did:plc:test/${C.challenge}/c1`
  const fold = [
    { uri: 'at://did:plc:test/to.atpota.tracker.folder/f1', value: { name: 'Health', members: [water.uri, floss.uri, oldOne.uri, challengeUri] } },
    { uri: 'at://did:plc:test/to.atpota.tracker.folder/f2', value: { name: 'Empty', members: [] } },
    { uri: 'at://did:plc:test/to.atpota.tracker.folder/f3', value: { name: 'Gone', members: ['at://did:plc:test/to.atpota.tracker.number/nope'] } },
    { uri: 'at://did:plc:test/to.atpota.tracker.folder/f4', value: { members: [reading.uri, water.uri] } },
  ]
  for (const fu of [null, fold[0].uri, fold[1].uri, fold[3].uri, 'at://none']) {
    ok(same(trackersM.groupTracks(trackers, fold, fu), homeView.groupTracks(trackers, fold, fu)), `groupTracks(${fu})`)
  }
  ok(same(trackersM.groupTracks(trackers, []), homeView.groupTracks(trackers, [])), 'groupTracks without folders')
  const g = trackersM.groupTracks(trackers, fold)
  ok(g[0].name === 'Health' && g[0].tracks.length === 2 && g[g.length - 1].name === 'Everything else', 'folders first, then everything else')
  ok(!g.some((x) => x.tracks.some((t) => t.value.archivedAt)), 'archived trackers are not grouped')
  ok(same(trackersM.archivedTracks(trackers), homeView.archivedTracks(trackers)), 'archivedTracks matches')
  ok(trackersM.archivedTracks(trackers)[0] === oldOne, 'most recently archived first')
  for (const q of ['', 'gar', 'greenhouse beds', 'RUN', 'zzz', '  ']) {
    for (const t of trackers) ok(trackersM.matchesQuery(t, q) === homeView.matchesQuery(t, q), `matchesQuery(${t.value.name}, "${q}")`)
  }
  ok(same(trackersM.folderWords(fold), homeView.folderWords(fold)), 'folderWords matches')
  ok(same(trackersM.folderWords([]), []), 'no folders, no filter')
  // The descriptor fix: a group space's folder is never a tracker folder, members or not.
  const descriptor = { uri: 'at://did:plc:auth/space/to.atpota.tracker.space.group/3kx/did:plc:test/to.atpota.tracker.folder/d1', space: 'at://did:plc:auth/space/to.atpota.tracker.space.group/3kx', value: { name: 'Run crew', members: [water.uri] } }
  ok(homeView.folderWords([descriptor]).length === 2, 'legacy: a descriptor with a member shows')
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
  for (const a of variants) for (const b of variants) ok(settings.goalEquals(a, b) === tsView.goalEquals(a, b), `goalEquals ${JSON.stringify(a)} ${JSON.stringify(b)}`)
  ok(settings.goalEquals(variants[3], variants[4]) && settings.goalEquals(variants[3], variants[5]) && !settings.goalEquals(variants[3], variants[6]), 'goalEquals ignores what the engine ignores')

  const goalCases = [
    [strength, { type: 'reach', basis: 'field', key: 'weight', targetValue: 1000 }],
    [strength, { type: 'reach', basis: 'rollup', key: 'volume', targetValue: 1000 }],
    [strength, { type: 'reach', basis: 'count', targetValue: 3 }],
    [strength, { type: 'reach', basis: 'field', key: 'nope', targetValue: 3 }],
    [strength, { type: 'reach', basis: 'rollup', key: 'nope', targetValue: 3 }],
    [strength, { type: 'limit', basis: 'field', key: 'reps', targetValue: 50, cadence: { frequency: 'weekly' } }],
    [run, run.value.goal],
    [run, { type: 'reach', aggregation: 'sum', period: 'week', targetValue: 200 }],
    [run, { type: 'reach', aggregation: 'mean', period: 'rolling', targetValue: 30 }],
    [run, { type: 'reach', aggregation: 'latest', targetValue: 30, direction: 'decrease' }],
    [water, water.value.goal],
    [floss, floss.value.goal],
    [sleep, sleep.value.goal],
    [coffee, coffee.value.goal],
    [reading, reading.value.goal],
    [garden, { type: 'reach', basis: 'count', targetValue: 10, period: 'month' }],
    [darts, { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 2 } }],
    [mood, null],
  ]
  for (const [t, gl] of goalCases) {
    const name = `${t.value.name} ${JSON.stringify(gl)}`
    ok(settings.goalScaleOf(t.value, gl) === tsView.goalScaleOf(t.value, gl), `goalScaleOf ${name}`)
    const a = settings.goalMeasure(t, eOf(t), gl)
    const b = tsView.goalMeasure(t, eOf(t), gl)
    // A time measure prints in the spec's voice ('3h 25m'), the same seconds.
    const sameFmt = t.substrate === 'time' ? secsOf(a.fmt(12345)) === secsOf(b.fmt(12345)) && a.fmt(3960) === '1h 06m' : a.fmt(12345) === b.fmt(12345)
    ok(same(a.points, b.points) && a.unit === b.unit && a.scale === b.scale && sameFmt, `goalMeasure ${name}`)
    ok(settings.goalPeriod(gl) === tsView.goalPeriod(gl), `goalPeriod ${name}`)
    const pa = settings.goalPeriods(t, eOf(t), gl)
    const pb = tsView.goalPeriods(t, eOf(t), gl)
    ok(same({ ...pa, fmt: null }, { ...pb, fmt: null }), `goalPeriods ${name}`)
  }

  for (const f of [...strength.value.fields, { key: 'k', label: 'K', type: 'duration', scale: 2, unit: 'min' }, { key: 'r', type: 'rating', min: 0, max: 10 }, { key: 'c', type: 'choice', vocabulary: ['a', 'b'] }, { key: 'c2', type: 'choice' }, { key: 't', type: 'toggle' }, null]) {
    ok(settings.fieldDetail(f) === tsView.fieldDetail(f), `fieldDetail ${JSON.stringify(f)}`)
  }
  ok(settings.fieldTypeWord({ type: 'toggle' }) === 'Yes or no' && settings.fieldTypeWord({ type: 'text' }) === 'Text' && settings.fieldTypeWord(null) === 'Number', 'fieldTypeWord in sentence case')
  for (const r of [...strength.value.rollups, { expr: 'a / b + 2' }, null]) {
    ok(settings.rollupDetail(r, strength.value.fields) === tsView.rollupDetail(r, strength.value.fields), `rollupDetail ${JSON.stringify(r)}`)
  }
  ok(settings.rollupDetail(strength.value.rollups[0], strength.value.fields) === 'Reps × Weight', 'rollupDetail reads in names and signs')

  for (const t of trackers) {
    ok(settings.firstEntryDay(eOf(t)) === tsView.firstEntryDay(eOf(t)), `firstEntryDay(${t.value.name})`)
    const legacy = tsView.settingsSummary(t, eOf(t))
    const fresh = settings.settingsSummary(t, eOf(t))
    ok(fresh === legacy.replace(/ · unlisted$/, ' · off your profile'), `settingsSummary(${t.value.name}): ${fresh}`)
  }
  const unlisted = { ...garden, value: { ...garden.value, visibility: 'unlisted' } }
  ok(settings.settingsSummary(unlisted, []).endsWith('nothing logged yet · off your profile'), 'an unlisted tracker is off your profile')
  ok(settings.visibilityWords({ space: 'at://x', value: { visibility: 'public' } }) === 'a private space', 'a space tracker is in a private space')
  ok(settings.lockNote(71) === 'Fixed once you log: 71 entries already use it. Duplicate the tracker to start fresh.', 'lockNote')
  ok(settings.lockNote(1).includes('1 entry already'), 'lockNote counts one entry')
  ok(settings.plural(1250, 'entry', 'entries') === tsView.plural(1250, 'entry', 'entries'), 'plural')

  // The legacy copy reads the real clock; so does the new one when no `now` is passed.
  const realWeek = [0, -1, -3, -8].map((n) => {
    const d = new Date()
    d.setDate(d.getDate() + n)
    return entry(reading, { date: dates.dayKey(d), value: 600 * (2 - n), choice: n === -3 ? '' : n === -8 ? 'Papers' : 'Fiction' })
  })
  const cr0 = settings.categoryRows(reading, realWeek)
  const lc = tsView.categoryRows(reading, realWeek)
  ok(same(cr0.rows, lc.rows.map(({ tint, tintWord, ...r }) => r)), 'categoryRows: the same counts, no tints')
  ok(cr0.weekTotal === lc.weekTotal && cr0.uncategorised === lc.uncategorised && cr0.uncategorisedSeconds === lc.uncategorisedSeconds, 'categoryRows totals')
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
  const lines = [
    [{ type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3, rate: 80 } }, 0, 'number'],
    [{ type: 'streak' }, 0, 'number'],
    [{ type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' }, 1, 'number'],
    [{ type: 'reach', targetValue: 55, aggregation: 'mean', period: 'rolling', rollingWindowDays: 14, direction: 'decrease', startValue: 80 }, 1, 'number'],
    [{ type: 'reach', basis: 'field', key: 'weight', targetValue: 1000, scope: 'overall' }, 1, 'dataset'],
    [{ type: 'reach', basis: 'count', targetValue: 12 }, 0, 'list'],
    [{ type: 'range', min: 70, max: 90 }, 1, 'number'],
    [{ type: 'limit', basis: 'rollup', key: 'volume', targetValue: 5, cadence: { frequency: 'monthly' } }, 0, 'dataset'],
    [{ type: 'limit', targetValue: 0 }, 0, 'number'],
    [null, 0, 'number'],
  ]
  for (const [gl, sc, sub] of lines) ok(goalText.goalLine(gl, sc, sub) === mtSpec.goalLine(gl, sc, sub), `goalLine ${JSON.stringify(gl)}`)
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
    ok(mtSpec.parseSpec(text).value.goal.targetValue === secs, `the legacy parser reads the new voice for ${secs}s`)
  }

  for (const t of trackers) {
    const lg = soloView.goalClause(t)
    const ng = goalText.goalClause(t)
    ok((lg == null) === (ng == null), `goalClause(${t.value.name}) presence`)
    if (lg) ok(sameDigits(ng, lg), `goalClause(${t.value.name}): "${ng}" vs "${lg}"`)
  }
  ok(goalText.goalClause(reading) === 'goal 30m a day', 'a time goal clause')
  ok(goalText.goalClause(run) === 'goal 20 km a week', 'a weekly sum clause')
  ok(goalText.goalClause({ ...floss, value: { ...floss.value, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } } }) === 'goal 3 times a week', 'a streak clause in words')
  ok(goalText.goalClause(coffee) === 'goal under 2 a day' && goalText.goalClause(sleep) === 'goal 7 h to 9 h', 'limit and range clauses')

  for (const t of trackers) {
    const ls = soloView.specLine(t, { now: NOW })
    const ns = goalText.specLine(t, { now: NOW })
    ok(sameDigits(ns, ls), `specLine(${t.value.name}): "${ns}" vs "${ls}"`)
    ok(ns.split(' · ')[0] === ls.split(' · ')[0], `specLine(${t.value.name}) names the kind`)
  }
  ok(goalText.specLine(reading, { now: NOW }) === 'Time · a timer · goal 30m a day', 'specLine for a clock')
  ok(goalText.specLine(meals, { now: NOW }) === 'List · pick a word · Pasta, Curry, Soup and 2 more', 'specLine for a choice list')
  ok(goalText.specLine(run, { goal: false }) === 'Number · an amount · km', 'specLine without the goal')
  ok(goalText.specLine(null) === '', 'specLine(null)')

  for (const n of [-30, -1, 0, 1, 5, 13, 14, 40, 200]) {
    const target = new Date(NOW.getTime() + n * 864e5).toISOString()
    ok(goalText.runOut(target, NOW) === soloView.runOut(target, NOW), `runOut(${n})`)
  }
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
    const lw = tsView.goalWords(t, gl)
    const nw = goalText.goalWords(t, gl)
    ok(noEmDash(nw), `goalWords has no em dash: ${nw}`)
    if (!(gl && gl.deadline)) ok(sameDigits(nw, lw), `goalWords(${t.value.name}): "${nw}" vs "${lw}"`)
    ok(goalText.paceWords(t, gl) === tsView.paceWords(t, gl), `paceWords(${t.value.name})`)
  }
  ok(goalText.goalWords(run, null) === 'No goal, just a record', 'no goal')
  ok(goalText.goalWords(run, { type: 'reach', aggregation: 'sum', period: 'week', targetValue: 200 }) === 'Reach 20 km · in total · every week', 'a reach in words')
  ok(goalText.goalWords(floss, { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3, rate: 80 } }) === 'Streak · 3 times a week · 80% forgiving', 'a streak in words')
  ok(goalText.goalWords(reading, { type: 'limit', targetValue: 7200, cadence: { frequency: 'daily' } }) === 'Under 2h a day', 'a time limit in words')
  const dlWords = goalText.goalWords(run, { type: 'reach', aggregation: 'latest', targetValue: 650, direction: 'decrease', deadline })
  ok(dlWords === `Down to 65 km · latest · by ${dates.shortDate('2026-10-31')}`, `a deadline reads as the local date: ${dlWords}`)
  ok(goalText.paceWords(run, { type: 'reach', aggregation: 'sum', period: 'week', targetValue: 200 }) === '2.9 km a day', 'paceWords')
  const fmt = (v) => v.toFixed(1)
  ok(goalText.readTarget(fmt, 'km', 8) === tsView.readTarget(fmt, 'km', 8) && goalText.readTarget(fmt, '', null) === '', 'readTarget')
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
  ok(dl === new Date(2026, 9, 31).toISOString(), 'a deadline is local midnight')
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
  ok(goalForm.goalFormPace({ targetValue: '20', aggregation: 'sum', sumPeriod: 'all' }, ctxN) === '', 'no pace for all time')
  ok(goalForm.GOAL_KIND_WORDS.streak.long === 'Do it often' && goalForm.GOAL_KIND_WORDS.none.blurb === 'Just keep a record', 'kind labels follow D9')
})

/* ==========================================================================
   10. dataset.js ⇐ soloBodyView.js, the schema editors, StructuredDetail.jsx
   ========================================================================== */

group('dataset', () => {
  const fields = strength.value.fields
  const rows = eOf(strength)
  const allFields = [...fields, { key: 'ok', label: 'Done', type: 'toggle' }, { key: 'kind', label: 'Kind', type: 'choice', vocabulary: ['a'] }, { key: 'mins', label: 'Time', type: 'duration', unit: 'min', scale: 0 }]
  for (const e of rows) {
    for (const f of allFields) {
      const fv = (e.value.fields || []).find((x) => x.key === f.key)
      ok(dataset.fieldDisplay(f, fv) === soloBody.fieldDisplay(f, fv), `fieldDisplay ${f.key}`)
      ok(dataset.fieldFigure(f, fv) === soloBody.fieldFigure(f, fv), `fieldFigure ${f.key}`)
    }
    ok(same(dataset.rowToDraft(allFields, e), soloBody.rowToDraft(allFields, e)), 'rowToDraft')
    ok(dataset.rowLine(fields, e) === soloBody.rowLine(fields, e) && dataset.rowLine(fields, e, { skipKey: 'lift' }) === soloBody.rowLine(fields, e, { skipKey: 'lift' }), 'rowLine')
  }
  for (const f of allFields) {
    ok(dataset.fieldHead(f) === soloBody.fieldHead(f) && dataset.fieldKeyLine(f) === soloBody.fieldKeyLine(f), `fieldHead and fieldKeyLine ${f.key}`)
  }
  ok(same(dataset.blankDraft(allFields), soloBody.blankDraft(allFields)), 'blankDraft')
  const drafts = [
    { lift: ' Squat ', reps: '5', weight: '82.5', ok: true, kind: 'a', mins: '' },
    { lift: '', reps: 'x', weight: '', ok: false, kind: '', mins: '12' },
    {},
  ]
  for (const d of drafts) ok(same(dataset.draftToFields(allFields, d), soloBody.draftToFields(allFields, d)), `draftToFields ${JSON.stringify(d)}`)
  ok(same(dataset.draftToFields(fields, drafts[0]), [{ key: 'lift', text: 'Squat' }, { key: 'reps', value: 5 }, { key: 'weight', value: 825 }]), 'a row writes fields and no value')
  ok(!('value' in Object.fromEntries(dataset.draftToFields(fields, drafts[0]).map((f) => [f.key, 1]))), 'no top-level value')
  // Added: the required-field check.
  ok(same(dataset.missingRequired(fields, { lift: 'Chin-up', reps: '8', weight: '' }), [{ key: 'weight', label: 'Weight' }]), 'a required field left empty is named')
  ok(same(dataset.missingRequired(fields, drafts[0]), []), 'a complete row is fine')
  ok(same(dataset.missingRequired([{ key: 't', label: 'T', type: 'toggle', required: true }], {}), []), 'a yes or no always has an answer')

  const keys = fields.map((f) => f.key)
  const exprs = [{ key: 'v', expr: 'reps * weight' }, { key: 'bad', expr: 'reps *' }, { key: 'x', expr: 'nope + 1' }, { key: 'n', expr: '-(reps + 2) / 2' }]
  const na = dataset.rollupAstsFor(exprs, keys)
  const la = soloBody.rollupAstsFor(exprs, keys)
  ok(same(na, la), 'rollupAstsFor')
  for (let i = 0; i < na.length; i++) {
    ok(same(dataset.astVars(na[i].ast), soloBody.astVars(la[i].ast)), `astVars ${exprs[i].expr}`)
    for (const e of rows) ok(dataset.rowRollup(e, na[i].ast, { weight: 1 }) === soloBody.rowRollup(e, la[i].ast, { weight: 1 }), `rowRollup ${exprs[i].expr}`)
  }
  ok(dataset.rowRollup(rows[4], na[0].ast, { weight: 1 }) === null, 'a chin-up with no weight has no volume')
  ok(dataset.namingField(fields) === soloBody.namingField(fields), 'namingField')
  ok(same(dataset.bestPerField(fields, rows), soloBody.bestPerField(fields, rows)), 'bestPerField')
  ok(same(dataset.bestPerField(allFields, rows), soloBody.bestPerField(allFields, rows)), 'bestPerField ignores a yes or no')
  ok(same(dataset.bestByName(fields, rows), soloBody.bestByName(fields, rows)), 'bestByName')
  ok(dataset.bestByName(fields, rows)[0].startsWith('Squat 80 kg'), `bestByName: ${dataset.bestByName(fields, rows)[0]}`)
  ok(same(dataset.newestFirst(rows), soloBody.newestFirst(rows)), 'newestFirst')
  ok(same(dataset.NUMERIC_FIELD_TYPES, ['number', 'rating', 'duration', 'toggle']) && same(dataset.MEASURE_FIELD_TYPES, soloBody.NUMERIC_FIELD_TYPES), 'the two numeric lists, settled')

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

group('spec', () => {
  const norm = (s) => s.replace(/ — /g, ' - ')
  for (const t of trackers) {
    const legacy = mtSpec.serializeSpec(t)
    const fresh = spec.serializeSpec(t)
    if (t.substrate === 'time') ok(fresh.replace(/^goal: .*$/m, '') === legacy.replace(/^goal: .*$/m, ''), `serializeSpec(${t.value.name}) matches but the time goal`)
    else ok(fresh === norm(legacy), `serializeSpec(${t.value.name})`)
    ok(noEmDash(fresh), `serializeSpec(${t.value.name}) has no em dash`)
    ok(same(spec.specItems(t).map((i) => i.label), mtSpec.specItems(t).map((i) => i.label)), `specItems(${t.value.name})`)

    // The new parser reads every legacy spec as the legacy parser did.
    const lp = mtSpec.parseSpec(legacy)
    const np = spec.parseSpec(legacy)
    ok(same(np.value, lp.value) && np.ok === lp.ok && np.errors.length === lp.errors.length, `parseSpec(legacy ${t.value.name})`)
    // And its own text round-trips.
    const rp = spec.parseSpec(fresh)
    ok(rp.ok && rp.value.substrate === t.substrate && rp.value.name === (t.value.name || '') && same(spec.parseSpec(fresh), rp), `parseSpec(new ${t.value.name}) reads its own text: ${JSON.stringify(rp.errors)}`)
    ok(mtSpec.parseSpec && same(rp.value, np.value) && rp.errors.length === np.errors.length, `parseSpec(new ${t.value.name}) round-trips to what the legacy text parses to`)
  }
  const shareT = { ...run, space: 'at://did:plc:auth/space/to.atpota.tracker.space.group/3kx', value: { ...run.value, engagement: 'followers', share: { enabled: true, trigger: 'cadence', every: 3, includeStreak: false }, connection: { collection: 'app.bsky.feed.post', metric: 'distinct', field: 'embed.uri', dateField: 'createdAt', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }, { path: 'reply', op: 'absent' }] }, entry: { min: 0, max: 500, step: 5 } } }
  ok(spec.serializeSpec(shareT) === mtSpec.serializeSpec(shareT), 'serializeSpec with share, connection, space and bounds')
  ok(same(spec.parseSpec(spec.serializeSpec(shareT)).value, mtSpec.parseSpec(mtSpec.serializeSpec(shareT)).value), 'and parses the same')

  // The changes.
  const dl = spec.parseSpec('input: value\ngoal: reach 5 by 2026-10-31')
  ok(dl.value.goal.deadline === new Date(2026, 9, 31).toISOString(), 'a typed deadline is local midnight')
  ok(mtSpec.parseSpec('input: value\ngoal: reach 5 by 2026-10-31').value.goal.deadline === '2026-10-31T00:00:00.000Z', 'legacy: it was UTC midnight')
  ok(spec.parseSpec('input: value\ngoal: reach 5 by soon').errors.length === 1, 'a deadline that is not a date is reported')
  const errs = spec.parseSpec('nonsense\nwhat: ever\ninput: frob\nlabel: teal\ngoal: zoom 4\nrating: high\npreset: oops\nvisibility: secret\nconnection: notanid frob\ncolumn: X - wibble').errors
  ok(errs.length === 11 && errs.every((e) => noEmDash(e) && /^[A-Z]/.test(e)), `every error is a sentence: ${JSON.stringify(errs)}`)
  ok(spec.parseSpec('').ok === false && spec.parseSpec('').errors[0].startsWith('No kind of tracker'), 'no substrate')
  ok(spec.parseSpec('column: Weight - number kg (1 dp) required').value.config.fields[0].unit === 'kg', 'the spaced-hyphen column reads back')
  ok(spec.parseSpec('column: Weight — number kg').value.config.fields[0].unit === 'kg', 'the old em dash column still reads')
  ok(same(spec.specVerdict('a: 1\n# c\n\nb: 2', ['x']), createView.specVerdict('a: 1\n# c\n\nb: 2', ['x'])), 'specVerdict')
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
  const legacyIds = createView.OPTION_GROUPS.flatMap((g) => g.options.map((o) => o.preset.id)).sort()
  const ids = draftM.OPTION_GROUPS.flatMap((g) => g.options.map((o) => o.preset.id)).sort()
  ok(same(ids, legacyIds), 'the same kinds are offered')
  ok(same(draftM.OPTION_GROUPS.map((g) => g.name), createView.OPTION_GROUPS.map((g) => g.name)), 'in the same groups')
  ok(draftM.OPTION_GROUPS.every((g) => g.options.every((o) => !('mark' in o) && noEmDash(o.sub))), 'no Multitrack mark, no em dash')
  ok(draftM.OPTION_GROUPS[0].options[0].name === 'Yes or no' && draftM.optionForPreset('measurement').name === 'An amount', 'words follow D7')
  ok(draftM.optionForPreset('nope') === null && draftM.optionForPreset('note').preset === draftM.NOTE_PRESET, 'optionForPreset')
  ok(same(draftM.NOTE_PRESET, createView.NOTE_PRESET), 'NOTE_PRESET is unchanged')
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
  // out (both read the same everywhere), ids and clock stamps aside.
  {
    const stamp = new Date()
    const strip = (f) => JSON.parse(JSON.stringify(f, (k, v) => (k === 'id' || k === 'connectedAt' || k === 'startDate' || k === 'deadline' ? undefined : v)))
    let checked = 0
    for (const p of Object.values(PRESETS)) {
      const legacy = strip(buildPresetFields(p))
      if (p.substrate === 'number' && p.inputMethod === 'toggle') legacy.scale = 0
      if (p.substrate === 'project') legacy.milestones = legacy.milestones.map((m) => ({ done: false, ...m }))
      const fresh = draftM.presetFields(p, { now: stamp })
      ok(deq(strip(fresh), legacy), `presetFields(${p.id}) is buildPresetFields: ${JSON.stringify(strip(fresh)).slice(0, 160)}`)
      const lg = buildPresetFields(p).goal
      if (lg?.deadline) ok(Math.abs(Date.parse(fresh.goal.deadline) - Date.parse(lg.deadline)) < 60000, `presetFields(${p.id}) dates its deadline from now`)
      if (p.connection) ok(fresh.connection.connectedAt === stamp.toISOString(), `presetFields(${p.id}) connects from now`)
      checked++
    }
    ok(checked >= 60, `the whole catalogue (${checked} presets)`)
    const d = draftM.draftFromPreset(PRESETS['reader-shelf'])
    ok(d.substrate === 'dataset' && d.inputMethod === 'form' && d.config.fields.every((f) => f.id) && d.presetId === 'multifield', 'a preset becomes an editable draft')
    ok(draftM.draftFromPreset(null) === null && draftM.presetFields({}) === null, 'no preset, no draft')
    ok(!('visibility' in draftM.presetFields(PRESETS['gen-water'])), 'a seeded tracker takes the account default visibility')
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
  for (const d of drafts) {
    const lp = createView.previewPace(d.goal, d.substrate === 'number' ? 1 : 0, d.config?.unit || '', d.substrate)
    const np = draftM.previewPace(d.goal, d.substrate === 'number' ? 1 : 0, d.config?.unit || '', d.substrate)
    ok((lp == null) === (np == null), `previewPace presence ${JSON.stringify(d.goal)}`)
    if (lp && np) ok(np.pace === lp.pace && sameDigits(np.label, lp.label) && !('y' in np), `previewPace ${JSON.stringify(d.goal)}`)
    const ls = createView.summaryLine(d, { substrateLabel: 'Number' })
    const ns = draftM.summaryLine(d, { substrateLabel: 'Number' })
    ok(ns.toLowerCase() === ls.toLowerCase() || sameDigits(ns, ls), `summaryLine "${ns}" vs "${ls}"`)
    ok(sameDigits(draftM.previewReading(d), createView.previewReading(d)), `previewReading "${draftM.previewReading(d)}" vs "${createView.previewReading(d)}"`)
  }
  ok(draftM.previewPace({ type: 'reach', targetValue: 200, aggregation: 'sum' }, 1, 'km') === null, 'an all-time total has no pace (the all-time rule)')
  ok(draftM.draftGoalPeriod({ type: 'reach', aggregation: 'sum' }) === null && draftM.draftGoalPeriod({ type: 'reach', aggregation: 'mean' }) === 'week' && draftM.draftGoalPeriod({ type: 'limit' }) === 'daily', 'draftGoalPeriod')
  ok(draftM.previewReading(drafts[0]) === '20 km a week' && draftM.previewReading(drafts[8]) === 'No goal yet' && draftM.previewReading(drafts[5]) === 'Every day', 'previewReading in sentences')
  ok(draftM.summaryLine(drafts[0]) === 'Run · km · Brick · reach 20 a week', `summaryLine: ${draftM.summaryLine(drafts[0])}`)
  ok(draftM.previewPace(drafts[10].goal, 0, '', 'time').label === '30m a day', 'a time pace reads as a duration')
  for (const [s, m] of [['number', 'toggle'], ['list', 'note'], ['project', null], ['x', 'y'], ['game', 'scorecard']]) {
    const want = createView.namePlaceholder(s, m)
    ok(draftM.namePlaceholder(s, m) === (want === 'Track' ? 'Tracker' : want), `namePlaceholder(${s}, ${m})`)
  }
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
  ok(game.matchReading(darts, eOf(darts)[2], { liveRkey: 'live1' }) === '121–98' && noEmDash(game.matchReading(darts, eOf(darts)[2])), 'a match in play reads its score, no em dash')
  ok(game.matchReading({ value: { format: 'versus' } }, { rkey: 'x', value: {} }, { liveRkey: 'x' }) === 'Playing' && game.matchReading({ value: {} }, { rkey: 'y', value: {} }) === 'Unfinished', 'no score yet')
  ok(game.readingOf === game.matchReading, 'readingOf is matchReading')
  ok(game.matchWho(darts, eOf(darts)[0]) === 'vs Sam · 2 rounds' && game.matchWho({ value: { format: 'solo' } }, { value: {} }) === 'Solo', 'matchWho')
  const derivedT = { ...darts, value: { ...darts.value, resultMode: 'derived' } }
  ok(game.derivedResult(derivedT, eOf(darts)[2]) === 'win' && game.derivedResult(derivedT, null) === null && game.derivedResult({ value: { format: 'solo' } }, eOf(darts)[2]) === null, 'derivedResult')
  ok(same(game.endButton('manual', null, null), { label: 'Pick a result', disabled: true, result: null }), 'a manual end needs a pick')
  ok(same(game.endButton('manual', 'draw', 'win'), { label: 'End: drew', disabled: false, result: 'draw' }), 'a manual end records the pick')
  ok(game.endButton('derived', null, 'win').label === 'End: won' && game.endButton('derived', null, null).label === 'End the match' && game.endButton('none').label === 'End the match', 'a derived end says what it records')
})

/* ==========================================================================
   15. charts.js ⇐ insightsView.js, WidgetSheet.jsx, DashboardWidget.jsx
   ========================================================================== */

group('charts', () => {
  const cfgs = [{}, { basis: 'field', fieldKey: 'weight' }, { basis: 'rollup', fieldKey: 'volume' }, { basis: 'rollup', fieldKey: 'nope' }, { basis: 'count' }]
  for (const t of trackers) {
    for (const cfg of cfgs) {
      ok(same(charts.projectSeries(t.substrate, eOf(t), t, cfg), insightsView.projectSeries(t.substrate, eOf(t), t, cfg)), `projectSeries(${t.value.name}, ${JSON.stringify(cfg)})`)
    }
    for (const stat of ['total', 'average', 'current', 'best', 'days', 'streak', 'rate']) {
      const p = charts.projectSeries(t.substrate, eOf(t), t)
      const a = charts.computeStat(stat, p.entries, p.scale, p.unit, t)
      const b = insightsView.computeStat(stat, p.entries, p.scale, p.unit, t)
      if (stat === 'rate') ok(a.value === b.value && a.unit === b.unit && sameDigits(a.sublabel, b.sublabel), `computeStat rate(${t.value.name}): "${a.sublabel}" vs "${b.sublabel}"`)
      else ok(same(a, b), `computeStat ${stat}(${t.value.name})`)
    }
    ok(charts.emptyDayValue(t) === insightsView.emptyDayValue(t), `emptyDayValue(${t.value.name})`)
  }
  ok(charts.computeStat('rate', charts.projectSeries('number', eOf(floss), floss).entries, 0, '', floss).sublabel === '2 of 3 days met', 'the rate in words')
  for (const n of [0, 7, 30, 180, 365, undefined]) ok(charts.rangeWord(n) === insightsView.rangeWord(n), `rangeWord(${n})`)
  const bars = Array.from({ length: 20 }, (_, i) => ({ key: i }))
  ok(same(charts.capBars(bars), insightsView.capBars(bars)) && same(charts.capBars(bars.slice(0, 3)), insightsView.capBars(bars.slice(0, 3))) && same(charts.capBars(null), insightsView.capBars(null)), 'capBars')
  ok(charts.hasReading([{ empty: true }, { empty: false }]) && !charts.hasReading([{ empty: true }]), 'hasReading')
  for (const st of [null, { type: 'none' }, { type: 'reach', target: 20 }, { type: 'reach', indeterminate: true, target: 3 }, { type: 'streak' }]) {
    ok(charts.goalLineOf(st) === insightsView.goalLineOf(st), `goalLineOf(${JSON.stringify(st)})`)
  }
  ok(charts.splitWord('time') === insightsView.splitWord('time') && charts.splitWord('list') === insightsView.splitWord('list'), 'splitWord')
  ok(same(charts.STAT_WORD, insightsView.STAT_WORD) && same(charts.PERIOD_WORD, insightsView.PERIOD_WORD) && same(charts.TYPE_WORD, insightsView.TYPE_WORD), 'the words are unchanged')
  // The re-tint: the same four steps, named as label roles.
  for (const [v, top] of [[0, 10], [null, 10], [5, 0], [10, 10], [8, 10], [6, 10], [3, 10], [1, 10]]) {
    const lt = insightsView.cellTint(v, top)
    const nt = charts.cellTint(v, top)
    ok(lt == null ? nt == null : nt === charts.CELL_ROLES[insightsView.CELL_TINTS.indexOf(lt)], `cellTint(${v}, ${top}) → ${nt}`)
  }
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
const TRACKER_HOOKS = ['useTrackerDraft', 'useGoalForm', 'useNumberEntry', 'useArmedClock', 'useConnectionEditor', 'useCricketTurn', 'useStableRowIds', 'useImageDrafts', 'useRecordUri', 'useAppUpdater'].map((h) => `src/hooks/${h}.js`)
const LEGACY_UTILS = ['timeline', 'homeView', 'soloView', 'soloBodyView', 'profileView', 'leaguesView', 'insightsView', 'trackSettingsView', 'createView', 'feedTimeline', 'sheetRoutes', 'navConfig', 'navDirection']
const forbidden = (p) =>
  p.startsWith('src/components/') ||
  p.startsWith('src/ui/') ||
  p.startsWith('src/app/') ||
  p === 'src/state/chromeStore.js' ||
  p === 'src/state/timelineStore.js' ||
  LEGACY_UTILS.some((u) => p === `src/utils/${u}.js`)

if (esbuild) {
  await groupAsync('import rules · the tracker models and hooks reach no legacy UI', async () => {
    // permalinks reads the NSID table from trackerService (data-map §7.1), the
    // one kept import outside utils and constants a model may make.
    const allowed = (p) => p.startsWith('src/utils/') || p.startsWith('src/constants/') || p === 'src/services/trackerService.js'
    for (const rel of [...PURE_TRACKER, ...TRACKER_HOOKS, 'src/utils/landingSample.js', 'src/utils/onboarding.js']) {
      let graph = {}
      try {
        const out = await esbuild.build({ entryPoints: [path.join(ROOT, rel)], bundle: true, write: false, format: 'esm', platform: 'browser', packages: 'external', metafile: true, logLevel: 'silent', absWorkingDir: ROOT })
        graph = out.metafile.inputs
      } catch (e) {
        ok(false, `${rel} bundles (${String(e?.message || e).slice(0, 300)})`)
        continue
      }
      // Walk the graph, but not into the kept data layer (src/state, whose own
      // couplings are data-map §8's to cut at the swap).
      const seen = new Set([rel])
      const queue = [rel]
      while (queue.length) {
        const at = queue.shift()
        if (at !== rel && at.startsWith('src/state/')) continue
        for (const imp of graph[at]?.imports || []) {
          if (imp.external || seen.has(imp.path)) continue
          seen.add(imp.path)
          queue.push(imp.path)
        }
      }
      const bad = [...seen].filter(forbidden)
      ok(bad.length === 0, `${rel} imports no legacy UI${bad.length ? ` (${bad.join(', ')})` : ''}`)
      if (rel.startsWith('src/utils/')) {
        const impure = Object.keys(graph).filter((p) => !allowed(p))
        ok(impure.length === 0, `${rel} is pure${impure.length ? ` (${impure.join(', ')})` : ''}`)
      }
    }
  })
} else console.log('import rules  (skipped: esbuild is not installed)')

// A small React for the hooks: useState, useEffect, useMemo, useCallback and
// useRef with real re-renders, effect order, cleanups and unmount, so a check
// can call a hook's callbacks and read what it renders next. (react-dom's
// server renderer renders once and never runs an effect.)
const MINI_REACT = `
let current = null
function slot(init) {
  const inst = current
  if (!inst) throw new Error('a hook outside a render')
  const i = inst.i++
  if (!(i in inst.hooks)) inst.hooks[i] = init()
  return [inst.hooks[i], inst]
}
const changed = (a, b) => !a || !b || a.length !== b.length || a.some((x, i) => !Object.is(x, b[i]))
export function useState(init) {
  const [s, inst] = slot(() => ({ value: typeof init === 'function' ? init() : init }))
  if (!s.set) {
    s.set = (v) => {
      const next = typeof v === 'function' ? v(s.value) : v
      if (Object.is(next, s.value) || inst.dead) return
      s.value = next
      if (inst.busy) inst.dirty = true
      else inst.render()
    }
  }
  return [s.value, s.set]
}
export function useRef(init) {
  const [s] = slot(() => ({ current: init }))
  return s
}
export function useMemo(fn, deps) {
  const [s] = slot(() => ({ deps: null, value: undefined, init: true }))
  if (s.init || changed(s.deps, deps)) {
    s.value = fn()
    s.deps = deps
    s.init = false
  }
  return s.value
}
export function useCallback(fn, deps) {
  return useMemo(() => fn, deps)
}
export function useEffect(effect, deps) {
  const [s, inst] = slot(() => ({ deps: null, cleanup: null, init: true }))
  if (s.init || !deps || changed(s.deps, deps)) {
    s.init = false
    s.deps = deps
    inst.pending.push(s)
    s.effect = effect
  }
}
export const useLayoutEffect = useEffect
export function renderHook(fn) {
  const inst = { hooks: [], i: 0, pending: [], busy: false, dirty: false, dead: false, renders: 0 }
  inst.props = undefined
  inst.render = () => {
    inst.busy = true
    try {
      let guard = 0
      do {
        inst.dirty = false
        inst.i = 0
        inst.pending = []
        current = inst
        try {
          inst.result = fn(inst.props)
        } finally {
          current = null
        }
        inst.renders++
        for (const s of inst.pending) {
          if (typeof s.cleanup === 'function') s.cleanup()
          const c = s.effect()
          s.cleanup = typeof c === 'function' ? c : null
        }
        if (++guard > 50) throw new Error('a render loop')
      } while (inst.dirty)
    } finally {
      inst.busy = false
    }
  }
  inst.rerender = (props) => {
    inst.props = props
    inst.render()
  }
  inst.unmount = () => {
    inst.dead = true
    for (const s of inst.hooks) if (s && typeof s.cleanup === 'function') s.cleanup()
  }
  return inst
}
export default { useState, useRef, useMemo, useCallback, useEffect, useLayoutEffect }
`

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
`
const HOOK_TOAST = 'export const pushToast = (...a) => globalThis.__hooks.toasts.push(a[0])'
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
    const entry = `${['useTrackerDraft', 'useGoalForm', 'useNumberEntry', 'useArmedClock', 'useConnectionEditor', 'useCricketTurn', 'useStableRowIds', 'useImageDrafts'].map((h) => `export * from './${h}.js'`).join('\n')}\nexport { renderHook } from 'react'\n`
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

    await groupAsync('hooks · useNumberEntry', async () => {
      reset()
      G.returns.logNumber = () => ({ ok: true })
      let t = run
      const list = eOf(run)
      const h = H.renderHook(() => H.useNumberEntry(t, list))
      h.render()
      ok(same(h.result.bounds, readings.pickerBounds(run, list, { ceiling: 0 })), 'the bounds are readings.pickerBounds')
      ok(h.result.format(29) === '2.9' && h.result.presetLabel({ label: 'Easy', value: 30 }) === 'Easy' && h.result.presetLabel({ value: 50, op: 'add' }) === '+5 km', 'format and quick-pick words')
      ok(h.result.parse('3.14') === readings.typedStored('3.14', 1), 'a typed figure is kept exactly')
      await h.result.commit(0, { note: 'Canal' })
      const w = readings.numberWrite(run, list, readings.typedStored('3.14', 1))
      ok(same(callsOf('logNumber')[0].slice(2), [w.value, { op: w.op, note: 'Canal' }]) && callsOf('logNumber')[0][1] === run, `the commit writes what was typed, the sum-goal way: ${JSON.stringify(callsOf('logNumber')[0].slice(2))}`)
      const max = h.result.bounds.max
      await h.result.commit(max * 3)
      ok(h.result.bounds.max > max, `a figure past the span grows it: ${max} → ${h.result.bounds.max}`)
      await h.result.logPreset({ value: 30, op: 'set' }, '')
      ok(callsOf('applyPreset').length === 1 && callsOf('applyPreset')[0][3] === undefined, 'a quick pick goes through applyPreset')
      t = water
      h.render()
      ok(same(h.result.bounds, readings.pickerBounds(water, list, { ceiling: 0 })), 'another tracker starts with a fresh span')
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
      ok(h.result.editing && same(h.result.draft, posts.value.connection) && h.result.draft !== posts.value.connection, 'editing starts on a copy of the stored config')
      h.result.setDraft({ metric: 'count' })
      ok((await h.result.save()) === false && G.toasts[0] === 'Pick a collection to connect.' && callsOf('connectTracker').length === 0, 'no collection, no save')
      h.result.setDraft({ collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' })
      h.result.setImportPast(true)
      ok((await h.result.save()) === true, 'a collection saves')
      const order = G.calls.map((c) => c[0])
      ok(same(order, ['connectTracker', 'backfillWithFeedback']) && callsOf('connectTracker')[0][1] === posts, `the config is written, THEN the import reads it: ${order}`)
      ok(!h.result.editing && !h.result.importPast && !h.result.saving && !h.result.backfilling && G.toasts[1] === 'Connected. Importing history…', 'the form closes and says so')
      await h.result.disconnect()
      ok(callsOf('disconnectTracker').length === 1 && G.toasts[2] === 'Disconnected. Everything already logged stays.', 'disconnect keeps the data, and says so')
      const fresh = H.renderHook(() => H.useConnectionEditor(weight))
      fresh.render()
      fresh.result.begin()
      ok(!fresh.result.connected && same(fresh.result.draft, { metric: 'count', dateField: 'createdAt' }), 'an unconnected tracker begins on a fresh count')
    })

    await groupAsync('hooks · useTrackerDraft', async () => {
      reset()
      const folder = { uri: 'at://did:plc:test/to.atpota.tracker.folder/f1', value: { name: 'Body', members: [] } }
      // A store record in a space carries `space` (what sameRepo compares).
      const spaceFolder = { uri: 'at://did:plc:test/space/to.atpota.tracker.personal/self/did:plc:test/to.atpota.tracker.folder/f2', space: 'at://did:plc:test/space/to.atpota.tracker.personal/self', value: { name: 'Hidden' } }
      G.state = { trackers, entriesByTracker, folders: [folder, spaceFolder] }
      const made = (substrate, fields) => ({ uri: `at://did:plc:test/to.atpota.tracker.${substrate}/new1`, substrate, value: fields })
      G.returns.createTracker = (substrate, fields) => made(substrate, fields)
      const h = H.renderHook(() => H.useTrackerDraft())
      h.render()
      ok(h.result.blocker === 'Name it to continue' && !h.result.canSubmit, 'a fresh draft is blocked on its name')
      ok((await h.result.submit()) === null && callsOf('createTracker').length === 0, 'a blocked draft writes nothing')
      h.result.pickPreset(draftM.presetFor('number', 'value'))
      h.result.patch({ name: ' Run ', folderUri: folder.uri })
      h.result.patchConfig({ unit: 'km', scale: 1 })
      ok(h.result.canSubmit && h.result.draft.config.unit === 'km', 'a named amount can be created')
      const draftNow = h.result.draft
      const t = await h.result.submit({ type: 'click' })
      const [, sub, fields, opts] = callsOf('createTracker')[0]
      ok(sub === 'number' && deq(fields, draftM.buildFields(draftNow)) && same(opts, { space: null }), `an event submits the current draft through buildFields: ${JSON.stringify(fields)}`)
      ok(t?.uri && callsOf('toggleFolderMember').length === 1 && callsOf('toggleFolderMember')[0][1] === folder, 'filed in its folder, same repo')
      ok(!h.result.submitting, 'not submitting once done')
      reset()
      G.returns.createTracker = (substrate, fields) => made(substrate, fields)
      h.result.patch({ folderUri: spaceFolder.uri })
      await h.result.submit()
      ok(callsOf('toggleFolderMember').length === 0, 'a public tracker is never filed in a space folder')
      reset()
      G.returns.createTracker = (substrate, fields) => made(substrate, fields)
      h.result.startConnect()
      h.result.patch({ connection: { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' }, connectionBackfill: false, folderUri: '' })
      await h.result.submit()
      ok(callsOf('refreshConnection').length === 1 && callsOf('backfillWithFeedback').length === 0, 'a connection refreshes forward')
      reset()
      G.returns.createTracker = (substrate, fields) => made(substrate, fields)
      h.result.patch({ connectionBackfill: true })
      ok(h.result.willImport, 'asking for the past is an import')
      await h.result.submit()
      ok(callsOf('backfillWithFeedback').length === 1 && callsOf('refreshConnection').length === 0 && G.toasts.includes('Importing history…'), 'or imports the past, instead')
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

if (legacyMissing.length) console.log(`\nlegacy modules gone: ${legacyMissing.join(', ')}; ${legacySkipped} comparisons with them skipped`)
console.log(`\n${checks - failures} of ${checks} checks passed`)
if (failures) {
  console.error(`${failures} failed`)
  process.exit(1)
}

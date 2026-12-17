// ios/Tools/models-fixture.mjs: the fixture of scripts/check-tracker-models.mjs
// (F-models in docs/ios/port/05-utils-trackers.md §5.0), copied VERBATIM so the
// Swift tests read the same records without changing scripts/ (C-57 in
// docs/ios/port/00-conventions.md §7).
//
// Source: scripts/check-tracker-models.mjs lines 101–311 at web ddecb23 (the
// same block was lines 95–305 at 71efad6), from `const NOW` to `const eOf`.
// Everything between the BEGIN and END markers is that block byte for byte;
// the lines outside them only import what it uses and export what it defines.
// export-trackerkit-data.mjs compares the block with the script on every run
// and stops if they differ: re-copy it then, and update the line range above.
//
// The block reads the local zone (NOW is a local wall-clock time), so import
// this module only in a process started with TZ=Europe/London, as the script
// pins it.

import * as dates from '../../src/utils/dates.js'

// ---- BEGIN verbatim: scripts/check-tracker-models.mjs ----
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
const WEEK = dates.weekWindow(NOW, NOW)
const live = trackers.filter((t) => !t.value?.archivedAt)
const eOf = (t) => entriesByTracker[t.uri] || []
// ---- END verbatim ----

export { NOW, day, at, tracker, entry, trackers, entriesByTracker, runningTimer, WEEK, live, eOf }
export { run, water, floss, mood, weight, coffee, sleep, posts, reading, garden, meals, strength, darts, kitchen, oldOne, older }

#!/usr/bin/env node
/**
 * check-metrics — the metric model's test bench (src/utils/trackerMetrics.js,
 * D-26, P8.2): every basis, aggregation and window on hand-built entries at a
 * fixed moment, the Monday-start week, empty windows, broken metrics,
 * targets both ways, pace and speed in both systems, measured figures in the
 * viewer's units and the owner's pin, the series, cleaning for a write, the
 * names offered, and the lexicon's #metric against the model's vocabulary.
 *
 *   node scripts/check-metrics.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as X from '../src/utils/trackerMetrics.js'
import { deriveGoalStatus } from '../src/utils/goals.js'
import { TEMPLATE_KEYS, templateFromTracker } from '../src/utils/challenge.js'
import { figureSpec, metricTiles, metricYields, repeatsFigure } from '../src/utils/trackerPage.js'
import { defaultMetrics, timeUnitSeconds } from '../src/utils/workout.js'
import { metricShownToOthers, viewerRows } from '../src/utils/fieldPrivacy.js'
import { setUnitsViewer } from '../src/utils/units.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
function eq(a, b, what) {
  const same = JSON.stringify(a) === JSON.stringify(b)
  ok(same, `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
}
function group(name, fn) {
  const before = failures
  try {
    fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
const near = (a, b, eps = 1e-9) => a != null && b != null && Math.abs(a - b) <= eps

// Sunday 18 October 2026, 21:20 in London: this week is Mon 12 to Sun 18.
const NOW = new Date('2026-10-18T20:20:00Z')
// Tuesday 20 October: a new week with nothing in it yet.
const LATER = new Date('2026-10-20T09:00:00Z')
const ME = 'did:plc:me'
const M = { system: 'metric' }
const I = { system: 'imperial' }

const metric = (over = {}) => ({ key: 'm', label: 'A metric', basis: 'value', aggregation: 'sum', period: 'week', ...over })
const one = (t, entries, m, opts = {}) => X.deriveMetric(t, entries, m, { now: NOW, ...M, ...opts })

// ---- trackers --------------------------------------------------------------------

// A free-text amount, "km" at scale 1 (the default fixture's Run).
const run = (extra = {}) => ({
  uri: `at://${ME}/to.atpota.tracker.number/3krun`,
  substrate: 'number',
  value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, ...extra },
})
const day = (date, value, extra = {}) => ({ rkey: date, value: { date, value, createdAt: `${date}T07:00:00Z`, ...extra } })
const RUN_DAYS = [
  ['2025-12-31', 21.1],
  ['2026-09-30', 8],
  ['2026-10-05', 10],
  ['2026-10-11', 6], // Sunday: last week
  ['2026-10-12', 5], // Monday: this week
  ['2026-10-14', 4.5],
  ['2026-10-18', 7.2], // today
]
const runEntries = RUN_DAYS.map(([d, km]) => day(d, Math.round(km * 10)))

// The same in metres (a measured distance, base m at scale 3).
const runM = (extra = {}) => ({
  uri: `at://${ME}/to.atpota.tracker.number/3krunm`,
  substrate: 'number',
  value: { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, ...extra },
})
const runMEntries = RUN_DAYS.map(([d, km]) => day(d, Math.round(km * 1e6)))

// A time tracker with two categories.
const work = {
  uri: `at://${ME}/to.atpota.tracker.time/3kwork`,
  substrate: 'time',
  value: { name: 'Focus', inputMethod: 'clock', categories: ['Deep work', 'Admin'] },
}
const session = (date, hh, secs, choice) => ({
  rkey: `${date}${hh}`,
  value: { date, value: secs, choice, startedAt: `${date}T${hh}:00:00Z`, endedAt: `${date}T${hh}:59:00Z`, createdAt: `${date}T${hh}:59:00Z` },
})
const workEntries = [
  session('2026-10-10', '09', 7200, 'Deep work'), // last week
  session('2026-10-12', '09', 3600, 'Deep work'),
  session('2026-10-12', '14', 1800, 'Admin'),
  session('2026-10-14', '10', 5400, 'Deep work'),
  session('2026-10-18', '08', 2700, 'Deep work'),
  { rkey: 'novalue', value: { date: '2026-10-15', choice: 'Admin', createdAt: '2026-10-15T10:00:00Z' } }, // no value: skipped
]

// A form with a measured weight, a free-text column, a total over them, and
// one row that lacks the weight (a pull-up: no volume, never 0).
const gym = (extra = {}, fieldExtra = {}) => ({
  uri: `at://${ME}/to.atpota.tracker.dataset/3kgym`,
  substrate: 'dataset',
  value: {
    name: 'Strength',
    inputMethod: 'form',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text' },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, ...fieldExtra },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', dimension: 'mass', unit: 'g' }],
    ...extra,
  },
})
const lift = (date, hh, exercise, sets, reps, kg) => ({
  rkey: `${date}${hh}${exercise}`,
  value: {
    date,
    createdAt: `${date}T${hh}:00:00Z`,
    fields: [
      { key: 'exercise', text: exercise },
      { key: 'sets', value: sets },
      { key: 'reps', value: reps },
      ...(kg == null ? [] : [{ key: 'weight', value: Math.round(kg * 1000 * 10) }]),
    ],
  },
})
const gymEntries = [
  lift('2026-10-05', '18', 'Squat', 3, 5, 95), // last week
  lift('2026-10-12', '18', 'Squat', 3, 5, 100),
  lift('2026-10-12', '19', 'Bench', 3, 5, 60),
  lift('2026-10-15', '18', 'Squat', 3, 5, 105),
  lift('2026-10-15', '19', 'Pull-up', 3, 8, null),
]
// The default fixture's Strength: the same in free-text kg.
const gymFree = {
  uri: `at://${ME}/to.atpota.tracker.dataset/3kgymfree`,
  substrate: 'dataset',
  value: {
    name: 'Strength',
    inputMethod: 'form',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text' },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', unit: 'kg', scale: 0 }],
  },
}
const gymFreeEntries = gymEntries.map((e) => ({
  ...e,
  value: { ...e.value, fields: e.value.fields.map((f) => (f.key === 'weight' ? { key: 'weight', value: f.value / 1000 } : f)) },
}))

// A ride: a measured distance and a moving time in minutes.
const ride = (timeField = {}) => ({
  uri: `at://${ME}/to.atpota.tracker.dataset/3kride`,
  substrate: 'dataset',
  value: {
    name: 'Ride',
    inputMethod: 'form',
    fields: [
      { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
      { key: 'time', label: 'Moving time', type: 'duration', unit: 'min', scale: 0, ...timeField },
      { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0 },
    ],
  },
})
const trip = (date, km, min, extra = []) => ({
  rkey: `${date}${km}`,
  value: {
    date,
    createdAt: `${date}T08:00:00Z`,
    fields: [...(km == null ? [] : [{ key: 'distance', value: Math.round(km * 1e6) }]), ...(min == null ? [] : [{ key: 'time', value: min }]), ...extra],
  },
})
const PACE = X.deriveMetric // alias for readability below
const pace = metric({ key: 'pace', basis: 'ratio', field: 'time', over: 'distance', aggregation: 'sum', period: 'all' })
const speed = metric({ key: 'speed', basis: 'ratio', field: 'distance', over: 'time', aggregation: 'sum', period: 'all' })

// ---- groups ----------------------------------------------------------------------

group('the vocabulary matches the lexicon, and #metric is identical on number, time and dataset', () => {
  const root = fileURLToPath(new URL('..', import.meta.url))
  const lex = (n) => JSON.parse(readFileSync(`${root}lexicons/to.atpota.tracker.${n}.json`, 'utf8'))
  const defs = ['number', 'time', 'dataset'].map((n) => JSON.stringify(lex(n).defs.metric))
  ok(defs[0] && defs.every((d) => d === defs[0]), '#metric is byte-identical across the three')
  const def = lex('number').defs.metric
  eq(def.properties.basis.knownValues, [...X.METRIC_BASES], 'bases')
  eq(def.properties.aggregation.knownValues, [...X.METRIC_AGGREGATIONS], 'aggregations')
  eq(def.properties.period.knownValues, [...X.METRIC_PERIODS], 'periods')
  eq(def.required, ['key', 'label', 'basis', 'aggregation', 'period'], 'required')
  for (const n of ['number', 'time', 'dataset']) ok(lex(n).defs.main.record.properties.metrics.maxLength === X.MAX_METRICS, `${n}: at most ${X.MAX_METRICS}`)
  for (const n of ['list', 'game', 'project']) ok(!lex(n).defs.metric && !lex(n).defs.main.record.properties.metrics, `${n} carries no metrics`)
  eq(X.PERIOD_WORDS, { day: 'today', week: 'this week', month: 'this month', year: 'this year', all: 'all time' }, 'period words')
  eq(X.SERIES_LENGTH, { day: 7, week: 8, month: 6, year: 5, all: 12 }, 'series lengths')
  eq(X.AGGREGATION_OPTIONS.map((o) => o.label), ['Total', 'Average', 'Most', 'Least', 'Latest'], 'How')
  eq(X.PERIOD_OPTIONS.map((o) => o.label), ['Today', 'This week', 'This month', 'This year', 'All time'], 'Over')
})

group('which trackers carry metrics: metricsOf and offersMetrics', () => {
  ok(X.metricsOf(run()) === X.metricsOf(work), 'no metrics is one frozen []')
  ok(X.metricsOf(run()).length === 0 && Object.isFrozen(X.metricsOf(run())), 'a tracker with none yields []')
  ok(X.deriveMetrics(run(), runEntries, { now: NOW }).length === 0, 'deriveMetrics of a tracker with none is []')
  const list = [metric(), metric({ key: 'b' })]
  ok(X.metricsOf(run({ metrics: list })) === list, 'a clean list comes back as itself')
  for (const [sub, im] of [
    ['list', 'note'],
    ['game', 'scorecard'],
    ['project', undefined],
  ]) {
    ok(X.metricsOf({ substrate: sub, value: { inputMethod: im, metrics: list } }).length === 0, `${sub} takes none`)
  }
  for (const im of ['toggle', 'rating']) ok(X.metricsOf(run({ inputMethod: im, metrics: list })).length === 0, `a ${im} takes none`)
  for (const im of ['value', 'counter', 'timer', undefined]) ok(X.metricsOf(run({ inputMethod: im, metrics: list })).length === 2, `a number ${im ?? '(no input)'} takes them`)
  ok(X.metricsOf(run({ connection: { collection: 'app.bsky.feed.post', metric: 'count' }, metrics: list })).length === 2, 'a connected amount takes them')
  const ten = Array.from({ length: 10 }, (_, i) => metric({ key: `k${i}` }))
  ok(X.metricsOf(run({ metrics: ten })).length === 8, 'at most 8')
  ok(X.metricsOf(run({ metrics: [null, 'x', metric()] })).length === 1, 'objects only')
  ok(X.metricsOf(run({ metrics: 'nope' })).length === 0, 'a non-array is none')
  ok(X.metricsOfferedFor('dataset') && X.metricsOfferedFor('time') && !X.metricsOfferedFor('list'), 'metricsOfferedFor')
})

group('number, free text: every aggregation and window, the Monday-start week', () => {
  const t = run()
  const w = (agg, period, extra = {}) => one(t, runEntries, metric({ aggregation: agg, period, ...extra }))
  ok(near(w('sum', 'day').value, 7.2), 'today: 7.2')
  ok(near(w('sum', 'week').value, 16.7), 'this week is Mon 12 to Sun 18: 16.7 (Sunday 11 is last week)')
  ok(near(w('sum', 'month').value, 32.7), 'this month: 32.7')
  ok(near(w('sum', 'year').value, 40.7), 'this year: 40.7 (not last December)')
  ok(near(w('sum', 'all').value, 61.8), 'all time: 61.8')
  eq(w('sum', 'week').text, '16.7 km', 'a sum prints in the tracker’s voice')
  eq([w('sum', 'week').figure, w('sum', 'week').unit, w('sum', 'week').unitText], ['16.7', 'km', 'km'], 'figure and unit apart')
  ok(near(w('mean', 'week').value, 16.7 / 3), 'mean')
  eq(w('mean', 'week').text, '5.6 km', 'a mean rounds to a tenth')
  eq(w('max', 'week').text, '7.2 km', 'max this week')
  eq(w('min', 'week').text, '4.5 km', 'min this week')
  eq(w('max', 'all').text, '21.1 km', 'max all time')
  eq(w('latest', 'all').text, '7.2 km', 'latest is the last by day')
  eq(w('latest', 'month').text, '7.2 km', 'latest this month')
  eq(w('count', 'week').text, '3', 'aggregation count: entries carrying a value')
  eq(w('sum', 'week').periodWords, 'this week', 'period words')
  eq(w('sum', 'all').periodWords, 'all time', 'all time words')
  const days = one(t, runEntries, metric({ basis: 'count', aggregation: 'count', period: 'month' }))
  eq([days.value, days.text, days.kind], [5, '5', 'count'], 'count basis: days logged this month, a whole number')
  eq(one(t, runEntries, metric({ period: 'week' })).count, 3, 'count says how many entries the window holds')
  // Entries are read unsorted: latest still means the last by day.
  eq(one(t, [...runEntries].reverse(), metric({ aggregation: 'latest', period: 'all' })).text, '7.2 km', 'latest needs no sorted input')
  // A connected count names one record in the singular.
  const posts = { substrate: 'number', uri: `at://${ME}/to.atpota.tracker.number/3kp`, value: { inputMethod: 'value', unit: 'posts', scale: 0, connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  eq(one(posts, [day('2026-10-18', 1, { auto: true })], metric({ period: 'day' })).text, '1 post', 'a connected tracker’s unit through connection.unitFor')
  eq(one(posts, [day('2026-10-18', 3, { auto: true, backfill: true })], metric({ period: 'day' })).text, '3 posts', 'backfilled entries count')
})

group('empty windows: value null, met null without a goal, a sum read as 0 against a target', () => {
  const t = run()
  const empty = X.deriveMetric(t, runEntries, metric({ period: 'week' }), { now: LATER, ...M })
  eq([empty.value, empty.text, empty.figure, empty.count], [null, '', '', 0], 'nothing this week yet')
  eq([empty.status.type, empty.status.met, empty.status.indeterminate], ['none', null, false], 'no goal: open')
  const atLeast = X.deriveMetric(t, runEntries, metric({ period: 'week', goal: { type: 'reach', targetValue: 200, direction: 'increase' } }), { now: LATER, ...M })
  eq([atLeast.value, atLeast.status.met, atLeast.status.current, atLeast.status.progress], [null, false, 0, 0], 'at least 20 with nothing: not met')
  const atMost = X.deriveMetric(t, runEntries, metric({ period: 'week', goal: { type: 'reach', targetValue: 200, direction: 'decrease' } }), { now: LATER, ...M })
  eq([atMost.status.met, atMost.status.current], [true, 0], 'at most 20 with nothing: met (an honest cap)')
  const longest = X.deriveMetric(t, runEntries, metric({ aggregation: 'max', period: 'week', goal: { type: 'reach', targetValue: 100, direction: 'increase' } }), { now: LATER, ...M })
  eq([longest.value, longest.status.met, longest.status.progress, longest.status.indeterminate, longest.status.label], [null, null, 0, false, null], 'a max with nothing: open, not failed')
  const notLoaded = X.deriveMetric(t, null, metric(), { now: NOW, ...M })
  eq([notLoaded.value, notLoaded.status.indeterminate, notLoaded.broken], [null, true, false], 'entries not loaded: indeterminate')
  eq([notLoaded.target, notLoaded.targetText, notLoaded.targetWords, notLoaded.text], [null, '', '', ''], 'entries not loaded, no goal: no target words')
  // The target comes from the record, so a metric still loading keeps its target words.
  const pendingGoal = X.deriveMetric(t, undefined, metric({ aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 100, direction: 'increase' } }), { now: NOW, ...M })
  eq([pendingGoal.value, pendingGoal.text, pendingGoal.status.indeterminate, pendingGoal.target, pendingGoal.targetText, pendingGoal.targetWords, pendingGoal.direction], [null, '', true, 10, '10 km', 'at least 10 km', 'increase'], 'entries not loaded, a target: its words still read')
  const pendingImperial = X.deriveMetric(runM(), null, metric({ aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 10000000, direction: 'increase' } }), { now: NOW, ...I })
  eq(pendingImperial.targetWords, 'at least 6.21 mi', 'entries not loaded, measured: the target in the viewer’s units')
  const pendingPace = X.deriveMetric(ride(), null, { ...pace, goal: { type: 'reach', targetValue: 150000, direction: 'decrease' } }, { now: NOW, ...M })
  eq([pendingPace.kind, pendingPace.targetWords], ['pace', 'at most 2:30 /km'], 'entries not loaded, a pace: its target words still read')
  const pendingBroken = X.deriveMetric(gym(), null, metric({ basis: 'field', field: 'gone', aggregation: 'max', goal: { type: 'reach', targetValue: 100, direction: 'increase' } }), { now: NOW, ...M })
  eq([pendingBroken.broken, pendingBroken.target, pendingBroken.targetWords], [true, null, ''], 'a broken metric has no target words, loaded or not')
})

group('targets both ways: at least and at most, the status shape of goals.js', () => {
  const t = run()
  const g = (dir, targetValue = 200) => one(t, runEntries, metric({ goal: { type: 'reach', targetValue, direction: dir } }))
  const up = g('increase')
  eq([up.status.type, up.status.met, up.status.current, up.status.target], ['reach', false, 16.7, 20], 'at least 20: 16.7 is short')
  ok(near(up.status.progress, 16.7 / 20), 'progress is current over target')
  eq([up.status.label, up.targetText, up.targetWords, up.direction, up.target], ['16.7 / 20 km', '20 km', 'at least 20 km', 'increase', 20], 'words of an at-least target')
  const down = g('decrease')
  eq([down.status.met, down.targetWords, down.direction], [true, 'at most 20 km', 'decrease'], 'at most 20: met')
  eq(g('increase', 150).status.met, true, 'at least 15: met')
  eq(g('decrease', 150).status.met, false, 'at most 15: over')
  eq(Object.keys(up.status).sort(), Object.keys(deriveGoalStatus(t, runEntries, { now: NOW })).sort(), 'the same keys as deriveGoalStatus (R12)')
  // A goal of another type, or without a target, is no goal.
  eq(one(t, runEntries, metric({ goal: { type: 'streak' } })).status.type, 'none', 'a streak is not a metric goal')
  eq(one(t, runEntries, metric({ goal: { type: 'reach' } })).status.met, null, 'a reach without a target is none')
  // Never met:true without a goal, on every tracker here.
  const all = [
    [run({ metrics: X.AGGREGATION_OPTIONS.map((o, i) => metric({ key: `a${i}`, aggregation: o.id, period: 'all' })) }), runEntries],
    [{ ...work, value: { ...work.value, metrics: [metric(), metric({ key: 'c', basis: 'count', aggregation: 'count' })] } }, workEntries],
  ]
  for (const [tr, es] of all) for (const d of X.deriveMetrics(tr, es, { now: NOW, ...M })) ok(d.status.met === null, `${d.key}: met null without a goal`)
})

group('measured number: base units in, the viewer’s units out, the owner’s pin', () => {
  const t = runM()
  const wk = metric({ goal: { type: 'reach', targetValue: 20000000, direction: 'increase' } })
  const m = one(t, runMEntries, wk)
  ok(near(m.value, 16700), 'the value is in metres')
  eq([m.text, m.figure, m.unit, m.kind], ['16.70 km', '16.70', 'km', 'measure'], 'metric reads km')
  const i = one(t, runMEntries, wk, I)
  eq([i.text, i.unit, i.targetText], ['10.38 mi', 'mi', '12.43 mi'], 'imperial reads miles, the target too')
  eq([i.status.current, i.status.target, i.status.unit], [16700, 20000, 'm'], 'the status stays in base units')
  eq(i.status.label, '10.38 / 12.43 mi', 'its label reads in the viewer’s units')
  const pinned = runM({ unitOverride: 'mi' })
  eq(one(pinned, runMEntries, wk, { owner: true }).text, '10.38 mi', 'the owner reads their pin on a metric account')
  eq(one(pinned, runMEntries, wk, { owner: false }).text, '16.70 km', 'everyone else reads its counterpart')
  eq(one(t, runMEntries, metric({ aggregation: 'max', period: 'all' })).text, '21.10 km', 'max all time')
  eq(one(t, runMEntries, metric({ basis: 'count', aggregation: 'count', period: 'week' })).text, '3', 'a count never takes the unit')
  eq(one(t, runMEntries, metric({ aggregation: 'count', period: 'week' })).text, '3', 'nor does aggregation count')
})

group('time: seconds per session, categories, a running clock', () => {
  const t = work
  const w = (over) => one(t, workEntries, metric(over))
  eq([w({}).value, w({}).text, w({}).kind], [13500, '3h 45m', 'duration'], 'this week’s time (the valueless session skipped)')
  eq(w({ choice: 'Deep work' }).text, '3h 15m', 'a category narrows it')
  eq(w({ choice: 'Admin' }).text, '30m', 'the other category')
  eq(w({ aggregation: 'max' }).text, '1h 30m', 'the longest session this week (per session, not per day)')
  eq(w({ aggregation: 'max', period: 'all' }).text, '2h', 'the longest session all time')
  eq(w({ aggregation: 'mean' }).text, '56m', 'the average session this week')
  eq(w({ aggregation: 'latest' }).text, '45m', 'the latest session')
  eq(w({ aggregation: 'min', period: 'day' }).text, '45m', 'today')
  eq(w({ basis: 'count', aggregation: 'count' }).text, '4', 'sessions this week (a valueless entry is no session)')
  eq(w({ basis: 'count', aggregation: 'count', choice: 'Admin' }).text, '1', 'Admin sessions')
  const live = { seconds: 600, category: 'Deep work' }
  eq(one(t, workEntries, metric({ choice: 'Deep work' }), { live }).text, '3h 25m', 'a running clock adds to summed time')
  eq(one(t, workEntries, metric({ choice: 'Deep work' }), { live }).series.at(-1).text, '3h 25m', 'and to the current period’s bar')
  eq(one(t, workEntries, metric({ choice: 'Admin' }), { live }).text, '30m', 'only in its own category')
  eq(one(t, workEntries, metric({ aggregation: 'max' }), { live }).text, '1h 30m', 'never in a max')
  eq(one(run(), runEntries, metric(), { live }).text, '16.7 km', 'never on a number tracker')
  eq(X.metricCategories(t), ['Deep work', 'Admin'], 'the categories a metric may narrow to')
})

group('dataset: a column, a total, rows, measured and free text', () => {
  const t = gym()
  const w = (over, opts) => one(t, gymEntries, metric(over), opts)
  const vol = w({ basis: 'rollup', field: 'volume' })
  ok(near(vol.value, 3975000), 'this week’s volume in grams (the pull-up has none, not 0)')
  eq([vol.text, vol.kind], ['3,975.0 kg', 'measure'], 'a measured total reads kg')
  eq(w({ basis: 'rollup', field: 'volume' }, I).text, '8,763.4 lb', 'and lb on imperial')
  eq(w({ basis: 'field', field: 'weight', aggregation: 'max', period: 'all' }).text, '105.0 kg', 'the heaviest weight')
  eq(w({ basis: 'field', field: 'weight', aggregation: 'max', period: 'all' }, I).text, '231.5 lb', 'in lb')
  eq(w({ basis: 'field', field: 'sets' }).text, '12', 'a free-text column without a unit')
  eq(w({ basis: 'count', aggregation: 'count' }).text, '4', 'rows this week')
  eq(w({ basis: 'field', field: 'weight', aggregation: 'count' }).text, '3', 'rows carrying the weight')
  eq(w({ basis: 'field', field: 'weight', aggregation: 'latest' }).text, '105.0 kg', 'latest by day then time')
  // The owner's pin on a column.
  const pinned = gym({}, { unitOverride: 'lb' })
  eq(one(pinned, gymEntries, metric({ basis: 'field', field: 'weight', aggregation: 'max', period: 'all' }), { owner: true }).text, '231.5 lb', 'the owner reads the column’s pin')
  eq(one(pinned, gymEntries, metric({ basis: 'field', field: 'weight', aggregation: 'max', period: 'all' }), { owner: false }).text, '105.0 kg', 'others its counterpart')
  // Free text, as the default fixture's Strength.
  eq(one(gymFree, gymFreeEntries, metric({ basis: 'rollup', field: 'volume' })).text, '3,975 kg', 'a free-text total in its own unit')
  eq(one(gymFree, gymFreeEntries, metric({ basis: 'field', field: 'weight', aggregation: 'max', period: 'all' })).text, '105 kg', 'a free-text column in its own unit')
  eq(one(gymFree, gymFreeEntries, metric({ basis: 'field', field: 'weight', aggregation: 'mean' })).text, '88.33 kg', 'a free-text mean, two places')
})

group('duration columns: a time unit reads seconds, a blank or other unit does not', () => {
  eq([X.durationUnitSeconds('min'), X.durationUnitSeconds(' Mins '), X.durationUnitSeconds('h'), X.durationUnitSeconds('s'), X.durationUnitSeconds('hours')], [60, 60, 3600, 1, 3600], 'unit words')
  eq([X.durationUnitSeconds(''), X.durationUnitSeconds(null), X.durationUnitSeconds('km'), X.durationUnitSeconds('laps')], [null, null, null, null], 'not time units')
  // One word table: a duration column's unit and a typed moving time read the same words.
  for (const w of ['s', 'sec', 'secs', 'second', 'seconds', 'm', 'min', 'mins', 'minute', 'minutes', 'h', 'hr', 'hrs', 'hour', 'hours', 'Min.', ' H ', '', null, 'km', 'laps']) {
    ok(X.durationUnitSeconds(w) === timeUnitSeconds(w), `durationUnitSeconds(${JSON.stringify(w)}) is workout.js#timeUnitSeconds’s (${timeUnitSeconds(w)})`)
  }
  const rows = [trip('2026-10-12', 20, 45), trip('2026-10-14', 30, 66)]
  const t = ride()
  const time = one(t, rows, metric({ basis: 'field', field: 'time' }))
  eq([time.value, time.text, time.kind], [6660, '1h 51m', 'duration'], 'minutes read as seconds, printed as a duration')
  eq(one(t, rows, metric({ basis: 'field', field: 'time', aggregation: 'max' })).text, '1h 06m', 'padded minutes (spec §7)')
  const blank = ride({ unit: '' })
  eq(one(blank, rows, metric({ basis: 'field', field: 'time' })).text, '111', 'a blank unit prints the plain number')
  eq(one(blank, rows, metric({ basis: 'field', field: 'time' })).kind, 'number', 'and is no duration')
  ok(!X.metricOptions(blank).some((o) => o.basis === 'ratio'), 'and offers no pace or speed')
  const secs = ride({ unit: 's', scale: 0 })
  eq(one(secs, [trip('2026-10-12', 5, 1500)], metric({ basis: 'field', field: 'time' })).text, '25m', 'a seconds column')
})

group('pace and speed: totals over rows carrying both, in the viewer’s system', () => {
  const t = ride()
  const fiveK = [trip('2026-10-12', 5, 25)]
  const p = one(t, fiveK, pace)
  ok(near(p.value, 0.3), 'pace is seconds per metre')
  eq([p.text, p.figure, p.unit, p.kind], ['5:00 /km', '5:00', '/km', 'pace'], 'a 5 km run in 25:00 reads 5:00 /km')
  eq(one(t, fiveK, pace, I).text, '8:03 /mi', 'and 8:03 /mi')
  const s = one(t, fiveK, speed)
  ok(near(s.value, 5000 / 1500), 'speed is metres a second')
  eq([s.text, s.unit, s.kind], ['12.0 km/h', 'km/h', 'speed'], '12.0 km/h')
  eq(one(t, fiveK, speed, I).text, '7.5 mph', '7.5 mph')
  // Totals over totals, never a mean of per-row ratios; rows missing one side are left out.
  const mixed = [trip('2026-10-12', 5, 25), trip('2026-10-14', 10, 40), trip('2026-10-15', 3, null), trip('2026-10-16', null, 30)]
  ok(near(one(t, mixed, pace).value, (65 * 60) / 15000), 'pace = 65 min over 15 km (3 km without a time and 30 min without a distance left out)')
  eq(one(t, mixed, pace).text, '4:20 /km', '4:20 /km, not the mean of 5:00 and 4:00')
  eq(one(t, mixed, speed).text, '13.8 km/h', 'speed over the same rows')
  eq(X.ratioKind(t, pace), 'pace', 'pace by column types')
  eq(X.ratioKind(t, speed), 'speed', 'speed by column types')
  // A pace target: at most 5:30 /km; a speed target: at least 20 km/h.
  const pGoal = { ...pace, goal: { type: 'reach', targetValue: 330000, direction: 'decrease' } }
  const pg = one(t, fiveK, pGoal)
  eq([pg.status.met, pg.targetWords, pg.status.label], [true, 'at most 5:30 /km', '5:00 / 5:30 /km'], 'at most 5:30 /km: met')
  ok(near(pg.status.progress, 300 / 330), 'its bar is current over target')
  eq(one(t, fiveK, pGoal, I).targetWords, 'at most 8:51 /mi', 'the same target on imperial')
  const sGoal = { ...speed, goal: { type: 'reach', targetValue: 5555556, direction: 'increase' } }
  eq([one(t, fiveK, sGoal).status.met, one(t, fiveK, sGoal).targetWords], [false, 'at least 20 km/h'], 'at least 20 km/h: short')
  // A plain ratio: heart rate over minutes.
  const plain = metric({ basis: 'ratio', field: 'hr', over: 'time', aggregation: 'sum', period: 'all' })
  const hrRows = [trip('2026-10-12', 5, 25, [{ key: 'hr', value: 150 }])]
  // The denominator is read in seconds first (seconds come before any ratio): 150 over 1,500 s.
  eq([one(t, hrRows, plain).text, X.ratioKind(t, plain)], ['0.1', 'ratio'], 'any other ratio is a plain number')
  // Pace by week: each bar its own totals.
  const weeks = one(t, mixed, { ...pace, period: 'week' }).series
  eq(weeks.length, 8, 'eight weeks')
  eq(weeks.at(-1).text, '4:20 /km', 'this week’s bar')
  eq(weeks.at(-2).value, null, 'an empty week has no pace')
})

group('targets typed in the viewer’s units and stored at the metric’s scale', () => {
  const t = runM()
  const wk = metric()
  eq(X.metricTargetScale(t, wk), 3, 'a measured amount: its dimension’s scale')
  eq(X.metricTargetScale(run(), wk), 1, 'a free-text amount: the tracker’s scale')
  eq(X.metricTargetScale(work, wk), 0, 'time: seconds at 0')
  eq(X.metricTargetScale(gym(), metric({ basis: 'rollup', field: 'volume' })), 0, 'a total: 0 (the goal convention)')
  eq(X.metricTargetScale(gym(), metric({ basis: 'field', field: 'weight' })), 1, 'a measured column: its scale')
  eq(X.metricTargetScale(ride(), metric({ basis: 'field', field: 'time' })), 0, 'a duration column: seconds at 0')
  eq(X.metricTargetScale(ride(), pace), 6, 'a ratio: 6')
  eq(X.metricTargetScale(run(), metric({ basis: 'count', aggregation: 'count' })), 0, 'a count: 0')

  eq(X.metricTargetToStored(t, wk, 10, M), 10000000, '10 km → 10,000 m at scale 3')
  eq(X.metricTargetToStored(t, wk, 6.21, I), 9994026, '6.21 mi → metres')
  eq(X.metricTargetToStored(t, wk, 6.21, { ...I, seeds: [{ stored: 10000000 }] }), 10000000, 'a seed keeps an untouched target')
  eq(X.metricTargetToStored(t, wk, 6.3, { ...I, seed: 10000000 }), 10138867, 'a changed one converts')
  ok(near(X.metricTargetToDisplay(t, wk, 10000000, I), 10000 / 1609.344), 'stored → miles')
  eq([X.metricTargetText(t, wk, 10000000, M), X.metricTargetText(t, wk, 10000000, I)], ['10 km', '6.21 mi'], 'printed trimmed')
  eq(X.metricTargetInputText(t, wk, 10000000, I), '6.21', 'an input’s text')
  const spec = X.metricTargetSpec(t, wk, I)
  eq([spec.kind, spec.unit, spec.decimals, spec.scale, spec.direction], ['measure', 'mi', 2, 3, 'increase'], 'how a measured target is typed')
  eq(X.metricTargetToStored(run(), wk, 20, M), 200, 'free text: 20 km at scale 1')
  eq(X.metricTargetText(run(), wk, 200, M), '20 km', 'printed back')
  // A measured total at scale 0, never through the *Stored helpers.
  const vol = metric({ basis: 'rollup', field: 'volume' })
  eq(X.metricTargetToStored(gym(), vol, 4000, M), 4000000, '4,000 kg of volume → grams at scale 0')
  eq(X.metricTargetText(gym(), vol, 4000000, M), '4,000 kg', 'printed back')
  // Durations, counts, pace and speed.
  const dur = metric()
  eq([X.metricTargetToStored(work, dur, 36000), X.metricTargetText(work, dur, 36000), X.metricTargetSpec(work, dur).kind], [36000, '10h', 'duration'], 'a time target in seconds')
  const cnt = metric({ basis: 'count', aggregation: 'count' })
  eq([X.metricTargetToStored(run(), cnt, 12.4), X.metricTargetText(run(), cnt, 12)], [12, '12'], 'a count target is whole')
  const r = ride()
  eq(X.metricTargetToStored(r, pace, '5:30', M), 330000, '5:30 /km → s/m x 10^6')
  eq(X.metricTargetToStored(r, pace, 330, M), 330000, 'or as seconds per km')
  eq(X.metricTargetToStored(r, pace, '5:30', I), 205052, '5:30 /mi → 330 / 1609.344 s/m x 10^6')
  eq([X.metricTargetText(r, pace, 330000, M), X.metricTargetText(r, pace, 205052, I)], ['5:30 /km', '5:30 /mi'], 'pace targets read back')
  eq([X.metricTargetInputText(r, pace, 205052, I), X.metricTargetInputText(r, pace, 330000, I)], ['5:30', '8:51'], 'a pace input’s text')
  eq(X.metricTargetToStored(r, pace, '8:51', { ...I, seed: 330000 }), 330000, 'an untouched pace keeps its stored target')
  eq(X.metricTargetSpec(r, pace, I), { kind: 'pace', unit: '/mi', per: 'mi', step: 5, decimals: 0, scale: 6, direction: 'decrease' }, 'a pace target defaults to at most')
  eq(X.metricTargetToStored(r, speed, 20, M), 5555556, '20 km/h → m/s x 10^6')
  eq(X.metricTargetToStored(r, speed, 12, I), 5364480, '12 mph')
  eq([X.metricTargetText(r, speed, 5555556, M), X.metricTargetText(r, speed, 5364480, I)], ['20 km/h', '12 mph'], 'speed targets read back')
  eq(X.metricTargetSpec(r, speed, M).direction, 'increase', 'a speed target defaults to at least')
  eq([X.metricTargetToStored(t, wk, ''), X.metricTargetToStored(t, wk, null), X.metricTargetToStored(r, pace, 'soon')], [null, null, null], 'nothing typed is null')
})

group('parsePace and paceText', () => {
  eq(['5:30', '1:05:30', '5', '5.5', '5:30 /km', ' 8:03/mi ', '4:05 min/km'].map(X.parsePace), [330, 3930, 300, 330, 330, 483, 245], 'readable paces')
  eq(['5:75', '1:75:00', 'abc', '', '0:00', '-5:00', null].map(X.parsePace), [null, null, null, null, null, null, null], 'unreadable ones')
  eq([X.paceText(330), X.paceText(3930), X.paceText(0)], ['5:30', '1:05:30', ''], 'paceText')
})

group('series: the last periods for a small chart', () => {
  const t = run()
  const s = (period, agg = 'sum') => one(t, runEntries, metric({ period, aggregation: agg })).series
  eq(['day', 'week', 'month', 'year', 'all'].map((p) => s(p).length), [7, 8, 6, 5, 12], 'lengths')
  eq(['day', 'week', 'month', 'year', 'all'].map((p) => s(p).at(-1).key), ['2026-10-18', '2026-10-12', '2026-10-01', '2026-01-01', '2026-10-01'], 'the current period last')
  eq(s('day').map((b) => b.value), [5, 0, 4.5, 0, 0, 0, 7.2], 'seven days (a sum’s empty day is 0)')
  eq(s('day').map((b) => b.text), ['5.0 km', '0.0 km', '4.5 km', '0.0 km', '0.0 km', '0.0 km', '7.2 km'], 'their text')
  ok(near(s('week').at(-1).value, 16.7) && near(s('week').at(-2).value, 16) && near(s('week').at(-3).value, 8), 'weeks Monday-start: 16.7, 16, 8')
  ok(near(s('month').at(-1).value, 32.7) && near(s('month').at(-2).value, 8), 'months')
  ok(near(s('year').at(-2).value, 21.1), 'last year')
  eq(s('week', 'max').at(-4).value, null, 'a max’s empty week is a gap, not 0')
  eq(s('week', 'max').at(-4).empty, true, 'and says it is empty')
  const b = s('week').at(-1)
  ok(typeof b.label === 'string' && b.label && typeof b.long === 'string' && b.long.startsWith('Week of '), 'each bar has a label and a long label')
  eq(s('year').at(-1).long, '2026', 'a year’s long label')
  ok(one(t, runEntries, metric({ period: 'all', aggregation: 'max' })).series.at(-13) === undefined, 'all time charts twelve months')
})

group('broken metrics compute nothing and say why', () => {
  const g = gym()
  const cases = [
    [g, metric({ basis: 'field', field: 'hr' }), 'field', 'a column that is gone'],
    [g, metric({ basis: 'field', field: 'exercise' }), 'field', 'a column that is not a number'],
    [g, metric({ basis: 'rollup', field: 'tonnage' }), 'rollup', 'a total that is gone'],
    [{ ...g, value: { ...g.value, rollups: [{ key: 'volume', expr: 'sets * (' }] } }, metric({ basis: 'rollup', field: 'volume' }), 'rollup', 'a total that does not parse'],
    [g, metric(), 'basis', 'value on a form'],
    [ride(), { ...pace, over: 'cadence' }, 'over', 'a ratio’s denominator gone'],
    [work, metric({ choice: 'Reading' }), 'choice', 'a category no longer offered'],
    [run(), metric({ choice: 'Deep work' }), 'choice', 'a choice on a tracker without categories'],
    [run(), metric({ period: 'decade' }), 'period', 'an unknown period'],
    [run(), metric({ aggregation: 'median' }), 'aggregation', 'an unknown aggregation'],
    [run(), metric({ basis: 'field', field: 'x' }), 'basis', 'a column on a number tracker'],
    [run({ inputMethod: 'toggle' }), metric(), 'input', 'a yes/no takes none'],
  ]
  for (const [tr, m, code, what] of cases) {
    ok(X.isBrokenMetric(tr, m), `${what}: broken`)
    eq(X.metricProblem(tr, m)?.code, code, `${what}: code`)
    const d = X.deriveMetric(tr, gymEntries, { ...m, goal: { type: 'reach', targetValue: 1, direction: 'increase' } }, { now: NOW, ...M })
    eq([d.broken, d.value, d.text, d.status.met, d.status.indeterminate, d.series.length], [true, null, '', null, true, 0], `${what}: computes nothing`)
  }
  eq(X.metricProblem(g, metric({ basis: 'field', field: 'hr' })).name, 'hr', 'the problem names what is gone')
  ok(!X.isBrokenMetric(g, metric({ basis: 'count', aggregation: 'whatever' })), 'a count ignores its aggregation')
  ok(!X.isBrokenMetric(ride(), { ...pace, aggregation: 'max' }), 'so does a ratio')
  ok(!X.isBrokenMetric(work, metric({ choice: 'Admin' })), 'an offered category is fine')
})

group('cleanMetrics: what a record takes', () => {
  eq(X.cleanMetrics(undefined), [], 'nothing is []')
  eq(X.cleanMetrics([]), [], '[] is []')
  const out = X.cleanMetrics([
    { key: ' wk ', label: '  This   week  ', basis: 'value', field: 'x', over: 'y', aggregation: 'sum', period: 'week', extra: 1 },
    { key: 'wk', label: 'Again', basis: 'count', period: 'month' },
    { label: 'Pace', basis: 'ratio', field: 'time', over: 'distance', period: 'all' },
    { key: 'gone', label: 'Broken', basis: 'field', field: 'hr', aggregation: 'max' },
    { key: 'g', label: 'Goal', basis: 'value', aggregation: 'sum', period: 'week', goal: { type: 'reach', targetValue: 10.4, direction: 'down', deadline: '2026-12-01' } },
    { key: 's', label: 'Streak', basis: 'value', aggregation: 'sum', period: 'week', goal: { type: 'streak' } },
    { key: 'u', label: 'Unknown', basis: 'median-thing', aggregation: 'sum', period: 'week' },
    null,
    'x',
    { key: 'nb', label: 'No basis' },
  ])
  eq(out[0], { key: 'wk', label: 'This week', basis: 'value', aggregation: 'sum', period: 'week' }, 'trimmed, and a value drops field and over')
  eq(out[1], { key: 'wk-2', label: 'Again', basis: 'count', aggregation: 'count', period: 'month' }, 'a key made unique; a count’s aggregation filled')
  eq(out[2], { key: 'pace', label: 'Pace', basis: 'ratio', field: 'time', over: 'distance', aggregation: 'sum', period: 'all' }, 'a key from the label; a ratio’s aggregation filled')
  eq(out[3], { key: 'gone', label: 'Broken', basis: 'field', field: 'hr', aggregation: 'max', period: 'all' }, 'a broken metric is kept (a missing period filled)')
  eq(out[4].goal, { type: 'reach', targetValue: 10, direction: 'increase' }, 'a goal is reduced to reach, an integer target and a direction')
  ok(!('goal' in out[5]), 'a goal of another type is dropped')
  eq(out.map((m) => m.key), ['wk', 'wk-2', 'pace', 'gone', 'g', 's'], 'an unknown basis, a non-object and a basis-less one dropped')
  const kept = X.cleanMetrics([{ key: 'u', label: 'Unknown', basis: 'median-thing', field: 'a', aggregation: 'p50', period: 'fortnight' }], { keepUnknown: true })
  eq(kept, [{ key: 'u', label: 'Unknown', basis: 'median-thing', field: 'a', aggregation: 'p50', period: 'fortnight' }], 'keepUnknown keeps another client’s knownValue')
  eq(X.cleanMetrics(Array.from({ length: 10 }, (_, i) => ({ key: `k${i}`, label: `M${i}`, basis: 'count', aggregation: 'count', period: 'week' }))).length, 8, 'at most 8')
  eq(X.cleanMetrics([{ label: 'x'.repeat(100), basis: 'count', aggregation: 'count', period: 'week' }])[0].label.length, 64, 'a label is at most 64 graphemes')
  eq(X.cleanMetrics([{ key: 'c', label: 'C', basis: 'value', choice: '  Deep work ', aggregation: 'sum', period: 'week' }])[0].choice, 'Deep work', 'a choice is trimmed and kept')
  eq(X.cleanMetrics(X.cleanMetrics(out)), X.cleanMetrics(out), 'cleaning is idempotent')
  eq(X.cleanMetrics([{ key: '', label: '', basis: 'count', aggregation: 'count', period: 'week' }])[0].key, 'metric', 'a key even with no label')
})

group('what it counts: options, applying one, a new metric, keys', () => {
  eq(X.metricOptions(run()).map((o) => [o.id, o.label, o.kind]), [['value', 'The amount', 'number'], ['count', 'Days logged', 'count']], 'a number tracker')
  eq(X.metricOptions(runM()).map((o) => o.kind), ['measure', 'count'], 'a measured one')
  eq(X.metricOptions(work).map((o) => [o.id, o.label, o.categories]), [['value', 'Time', true], ['count', 'Sessions', true]], 'a time tracker')
  eq(
    X.metricOptions(ride()).map((o) => [o.id, o.label, o.kind]),
    [
      ['field:distance', 'Distance', 'measure'],
      ['field:time', 'Moving time', 'duration'],
      ['field:hr', 'Heart rate', 'number'],
      ['count', 'Rows', 'count'],
      ['ratio:time/distance', 'Pace', 'pace'],
      ['ratio:distance/time', 'Speed', 'speed'],
    ],
    'a ride',
  )
  eq(X.metricOptions(gym()).map((o) => o.id), ['field:sets', 'field:reps', 'field:weight', 'rollup:volume', 'count'], 'a form: numeric columns, totals, rows')
  eq(X.metricOptions(run()).find((o) => o.id === 'value').aggregations, ['sum', 'mean', 'max', 'min', 'latest'], 'How for an amount')
  eq(X.metricOptions(run()).find((o) => o.id === 'count').aggregations, [], 'no How for a count')
  eq(X.metricOptions(run({ inputMethod: 'toggle' })), [], 'a yes/no offers nothing')
  for (const o of X.metricOptions(ride())) ok(X.metricOptionId(o) === o.id, `${o.id} round-trips through metricOptionId`)
  const withGoal = { key: 'k', label: 'L', basis: 'field', field: 'distance', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 1, direction: 'increase' } }
  const toRows = X.withMetricOption(withGoal, X.metricOptions(ride()).find((o) => o.id === 'count'))
  eq(toRows, { key: 'k', label: 'L', basis: 'count', aggregation: 'count', period: 'all' }, 'to Rows: field and goal dropped')
  const same = X.withMetricOption(withGoal, X.metricOptions(ride()).find((o) => o.id === 'field:distance'))
  eq(same.goal, withGoal.goal, 'the same option keeps its target')
  const backToCol = X.withMetricOption(toRows, X.metricOptions(ride()).find((o) => o.id === 'field:hr'))
  eq([backToCol.basis, backToCol.field, backToCol.aggregation], ['field', 'hr', 'sum'], 'back to a column: a How again')
  const timed = X.withMetricOption({ key: 'k', basis: 'value', choice: 'Admin', aggregation: 'max', period: 'week' }, X.metricOptions(work)[1])
  eq([timed.choice, timed.aggregation], ['Admin', 'count'], 'a category rides along where it fits')
  eq(X.newMetric(run(), []), { key: 'this-weeks-total', label: 'This week’s total', basis: 'value', aggregation: 'sum', period: 'week' }, 'a new metric on an amount')
  eq(X.newMetric(runM(), ['this-weeks-distance']).key, 'this-weeks-distance-2', 'unique among the existing')
  eq(X.newMetric(ride(), []).label, 'This week’s distance', 'a new metric on a ride')
  eq(X.newMetric({ substrate: 'list', value: {} }), null, 'none on a list')
  eq([X.metricKeyFrom('This week’s distance'), X.metricKeyFrom('Café 5K!'), X.metricKeyFrom('')], ['this-weeks-distance', 'cafe-5k', ''], 'keys from labels')
  eq(X.newMetricKey('Pace', [{ key: 'pace' }, { key: 'pace-2' }]), 'pace-3', 'a third Pace')
})

group('the names offered', () => {
  const L = (t, over) => X.suggestedLabel(t, metric(over))
  eq(L(ride(), { basis: 'field', field: 'distance', period: 'week' }), 'This week’s distance', 'a ride’s week')
  eq(L(ride(), { basis: 'field', field: 'distance', aggregation: 'max', period: 'all' }), 'Longest ride', 'its longest')
  eq(L(ride(), pace), 'Pace', 'pace')
  eq(L(ride(), speed), 'Speed', 'speed')
  eq(L(ride(), { ...pace, period: 'week' }), 'Pace this week', 'pace this week')
  eq(L(gym(), { basis: 'rollup', field: 'volume', period: 'week' }), 'This week’s volume', 'a total')
  eq(L(gym(), { basis: 'field', field: 'weight', aggregation: 'max', period: 'all' }), 'Heaviest', 'the heaviest')
  eq(L(gymFree, { basis: 'field', field: 'reps', aggregation: 'max', period: 'week' }), 'Most reps this week', 'free text')
  eq(L(runM(), { aggregation: 'max', period: 'all' }), 'Longest day', 'a measured amount’s longest day')
  eq(L(runM(), { period: 'month' }), 'This month’s distance', 'its month')
  eq(L(run(), { period: 'month' }), 'This month’s total', 'free text sums')
  eq(L(run(), { period: 'all' }), 'Total', 'all time')
  eq(L(run(), { aggregation: 'mean', period: 'week' }), 'Daily average this week', 'a mean')
  eq(L(run(), { basis: 'count', aggregation: 'count', period: 'month' }), 'Days logged this month', 'days logged')
  eq(L(work, { period: 'week' }), 'This week’s time', 'time')
  eq(L(work, { choice: 'Deep work', period: 'week' }), 'This week’s deep work', 'a category')
  eq(L(work, { aggregation: 'max', period: 'all' }), 'Longest session', 'the longest session')
  eq(L(work, { basis: 'field', aggregation: 'max', period: 'all' }), 'Session', 'a session has no columns: no word for its most')
  eq(L(work, { basis: 'field', aggregation: 'min', choice: 'Deep work', period: 'week' }), 'Deep work session this week', '…nor its least')
  eq(L(work, { basis: 'count', aggregation: 'count', period: 'week' }), 'Sessions this week', 'sessions')
  eq(L(ride(), { basis: 'count', aggregation: 'count', period: 'all' }), 'Rows', 'rows')
  for (const t of [run(), runM(), work, gym(), gymFree, ride()]) {
    for (const o of X.metricOptions(t)) {
      for (const agg of o.aggregations.length ? o.aggregations : [o.aggregation]) {
        for (const period of X.METRIC_PERIODS) {
          const words = X.suggestedLabel(t, { ...o, aggregation: agg, period })
          ok(words && words[0] === words[0].toUpperCase() && !/—|undefined|null|\s\s/.test(words), `${t.value.name} ${o.id} ${agg} ${period}: "${words}"`)
        }
      }
    }
  }
  eq(one(ride(), [], metric({ label: '  ', basis: 'field', field: 'distance' })).label, 'This week’s distance', 'a blank label reads its suggestion')
})

// A workout (D-28, P8.5): a form with entryMode 'workout' and a sport, its
// moving time in whole seconds.
const workout = (sport, name, extra = {}) => ({
  uri: `at://${ME}/to.atpota.tracker.dataset/3k${sport}`,
  substrate: 'dataset',
  value: {
    name,
    inputMethod: 'form',
    entryMode: 'workout',
    ...(sport ? { sport } : {}),
    fields: [
      { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
      { key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 },
      { key: 'hr', label: 'Average heart rate', type: 'number', unit: 'bpm', scale: 0 },
    ],
    ...extra,
  },
})
const lap = (date, metres, secs) => ({ rkey: `${date}${metres}`, value: { date, createdAt: `${date}T07:00:00Z`, fields: [{ key: 'distance', value: metres * 1000 }, { key: 'moving', value: secs }] } })
const wpace = metric({ key: 'pace', basis: 'ratio', field: 'moving', over: 'distance', aggregation: 'sum', period: 'week' })

group('workouts (P8.5): a swim’s pace per 100 m or 100 yd, a row’s per 500 m, the sport’s names', () => {
  const swim = workout('swim', 'Pool swims')
  const swims = [lap('2026-10-12', 1500, 1680), lap('2026-10-14', 2000, 2400), lap('2026-10-18', 1000, 1150)]
  eq([one(swim, swims, wpace, M).text, one(swim, swims, wpace, I).text], ['1:56 /100 m', '1:46 /100 yd'], 'this week’s pace per 100 m, per 100 yd')
  eq([one(swim, swims, wpace, M).figure, one(swim, swims, wpace, M).unit], ['1:56', '/100 m'], 'split for a tile')
  eq(one(swim, [swims[0]], { ...wpace, period: 'all' }, M).text, '1:52 /100 m', '1,500 m in 28:00 is 1:52 /100 m')
  const wk = metric({ basis: 'field', field: 'distance', period: 'week' })
  eq([one(swim, swims, wk, M).text, one(swim, swims, wk, I).text], ['4,500 m', '4,921 yd'], 'a swim’s distance reads metres or yards')
  const row = workout('row', 'Rowing')
  const rows = [lap('2026-10-16', 5000, 1250)]
  eq([one(row, rows, wpace, M).text, one(row, rows, wpace, I).text], ['2:05 /500 m', '2:05 /500 m'], 'a row: per 500 m in both systems')
  eq(one(row, rows, wk, I).text, '5,468 yd', 'and its distance in yards on imperial')
  const runner = workout('run', 'Running')
  const runs = [lap('2026-10-13', 10200, 3130)]
  eq([one(runner, runs, wpace, M).text, one(runner, runs, wpace, I).text], ['5:07 /km', '8:14 /mi'], 'a run per km or mi')
  eq(one(runner, runs, wk, M).text, '10.2 km', 'a workout’s distance drops a trailing zero')
  eq(one(ride(), [trip('2026-10-13', 10.2, 52)], wk, M).text, '10.20 km', 'a plain form’s keeps its places')
  // Targets per 100 m or 500 m, stored in seconds per metre.
  eq(X.metricTargetSpec(swim, wpace, M), { kind: 'pace', unit: '/100 m', per: 'm', count: 100, step: 5, decimals: 0, scale: 6, direction: 'decrease' }, 'a swim’s pace target is typed per 100 m')
  eq(X.metricTargetSpec(swim, wpace, I), { kind: 'pace', unit: '/100 yd', per: 'yd', count: 100, step: 5, decimals: 0, scale: 6, direction: 'decrease' }, '…per 100 yd on imperial')
  eq(X.metricTargetSpec(row, wpace, I).unit, '/500 m', 'a row’s per 500 m')
  eq(X.metricTargetSpec(runner, wpace, M), { kind: 'pace', unit: '/km', per: 'km', step: 5, decimals: 0, scale: 6, direction: 'decrease' }, 'a run’s per km, no count')
  eq([X.metricTargetToStored(swim, wpace, '1:50', M), X.metricTargetToStored(swim, wpace, '1:50 /100 m', M), X.metricTargetToStored(swim, wpace, 110, M)], [1100000, 1100000, 1100000], '1:50 /100 m → 1.1 s/m x 10^6')
  eq(X.metricTargetToStored(swim, wpace, '1:40', I), 1093613, '1:40 /100 yd → s/m')
  eq(X.metricTargetToStored(row, wpace, '2:00', M), 240000, '2:00 /500 m → 0.24 s/m')
  ok(near(X.metricTargetToDisplay(swim, wpace, 1100000, M), 110) && near(X.metricTargetToDisplay(row, wpace, 240000, I), 120), 'stored → seconds per 100 m, per 500 m')
  eq([X.metricTargetText(swim, wpace, 1100000, M), X.metricTargetText(swim, wpace, 1093613, I), X.metricTargetText(row, wpace, 240000, M)], ['1:50 /100 m', '1:40 /100 yd', '2:00 /500 m'], 'read back')
  eq([X.metricTargetInputText(swim, wpace, 1100000, M), X.metricTargetInputText(swim, wpace, 1100000, I)], ['1:50', '1:41'], 'an input’s text in the viewer’s distance')
  eq(X.metricTargetToStored(swim, wpace, '1:41', { ...I, seed: 1100000 }), 1100000, 'an untouched target keeps its stored figure')
  const g = { ...wpace, goal: { type: 'reach', targetValue: 1100000, direction: 'decrease' } }
  eq([one(swim, swims, g, M).targetWords, one(swim, swims, g, M).status.met], ['at most 1:50 /100 m', false], 'a target on it')
  eq(['1:52 /100 m', '1:42 /100 yd', '2:05 per 500 m', '2:05/500m', '1:52 per 100 metres'].map(X.parsePace), [112, 102, 125, 125, 112], 'parsePace reads a per-100 and a per-500')
  // The sport's names.
  const L = (t, over) => X.suggestedLabel(t, metric(over))
  eq(L(runner, { basis: 'field', field: 'distance', aggregation: 'max', period: 'all' }), 'Longest run', 'a workout’s longest is its sport’s, not its name’s')
  eq(L(swim, { basis: 'field', field: 'distance', aggregation: 'min', period: 'month' }), 'Shortest swim this month', 'the shortest')
  eq(L(runner, { basis: 'count', aggregation: 'count', period: 'week' }), 'Runs this week', 'its count')
  eq(L(row, { basis: 'count', aggregation: 'count', period: 'all' }), 'Rows', 'a row’s count')
  eq(L(runner, { basis: 'field', field: 'hr', aggregation: 'count', period: 'all' }), 'Runs with average heart rate', 'rows with a value')
  eq(L(runner, { basis: 'field', field: 'moving', aggregation: 'max', period: 'all' }), 'Longest moving time', 'its longest time')
  eq(L(runner, { basis: 'field', field: 'hr', aggregation: 'max', period: 'week' }), 'Highest average heart rate this week', 'its highest heart rate')
  eq(L(runner, { basis: 'field', field: 'hr', aggregation: 'mean', period: 'week' }), 'Average heart rate this week', 'an average heart rate averaged')
  eq(L(runner, { basis: 'field', field: 'distance', period: 'week' }), 'This week’s distance', 'its week')
  eq(L(runner, wpace), 'Pace this week', 'its pace')
  eq(L(workout('kayak', 'Kayak'), { basis: 'field', field: 'distance', aggregation: 'max', period: 'all' }), 'Longest workout', 'a sport it doesn’t know')
  eq(L(workout(null, 'Training'), { basis: 'count', aggregation: 'count', period: 'week' }), 'Workouts this week', 'or none')
  for (const t of [runner, swim, row]) {
    for (const o of X.metricOptions(t)) {
      for (const agg of o.aggregations.length ? o.aggregations : [o.aggregation]) {
        for (const period of X.METRIC_PERIODS) {
          const words = X.suggestedLabel(t, { ...o, aggregation: agg, period })
          ok(words && words[0] === words[0].toUpperCase() && !/—|undefined|null|\s\s/.test(words), `${t.value.name} ${o.id} ${agg} ${period}: "${words}"`)
        }
      }
    }
  }
})

group('workouts on the page (P8.5): the head’s two figures, the month’s distance', () => {
  // A workout's head prints this week's distance and its count (trackerPage
  // figureSpec, an array), so its default tiles for those yield and Pace
  // this month and the longest show; a month's distance tile takes the
  // month heading's total (metricYields). check-trackers has the rest.
  setUnitsViewer({ system: 'metric', did: ME })
  try {
    const runner = workout('run', 'Running', { metrics: defaultMetrics('run') })
    const runs = [lap('2026-10-13', 10200, 3130), lap('2026-10-15', 7300, 2190), lap('2026-10-05', 21100, 6600)]
    const head = figureSpec(runner, runs, { now: NOW, where: 'head' })
    eq(head, [
      { basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', choice: null },
      { basis: 'count', aggregation: 'count', period: 'week', choice: null },
    ], 'the head: the week’s distance and its count')
    eq(figureSpec(runner, runs, { now: NOW, where: 'row' }), head[0], 'the row: the week’s distance')
    const byKey = Object.fromEntries(runner.value.metrics.map((m) => [m.key, m]))
    eq(Object.keys(byKey).map((k) => repeatsFigure(head, byKey[k])), [true, false, false, true], 'the distance and count defaults repeat it; pace and the longest don’t')
    ok(!repeatsFigure(head[0], { basis: 'field', field: 'hr', aggregation: 'sum', period: 'week' }), 'another column never repeats a column’s figure')
    ok(repeatsFigure(head[1], { basis: 'count', period: 'week' }), 'a count of rows is a count whatever its aggregation says')
    const tiles = metricTiles(runner, runs, { now: NOW, skip: head })
    eq(tiles.map((t) => [t.key, t.text]), [['pace-this-month', one(runner, runs, byKey['pace-this-month']).text], ['longest-run', '21.1 km']], 'the tiles left')
    eq(metricYields(runner, tiles), { monthTotal: false, weekRows: [] }, 'the defaults leave the month heading whole')
    const month = { key: 'km-month', label: 'This month’s distance', basis: 'field', field: 'distance', aggregation: 'sum', period: 'month' }
    const withMonth = workout('run', 'Running', { metrics: [...defaultMetrics('run'), month] })
    eq(metricYields(withMonth, metricTiles(withMonth, runs, { now: NOW, skip: head })).monthTotal, true, 'a month’s distance tile takes its total')
    eq(metricYields(ride(), metricTiles(ride(), [], { now: NOW })).monthTotal, false, 'a plain form’s heading has no total to give')
  } finally {
    setUnitsViewer({ system: null, did: null })
  }
})

group('readings that don’t add up, and targets at or below zero', () => {
  // A temperature (°C, base at scale 2): its scale is affine, so a Total of
  // readings means nothing and would misprint in °F (the 32° offset once,
  // not once a reading). No Total is offered, and a stored one computes nothing.
  const temp = (extra = {}) => ({ uri: `at://${ME}/to.atpota.tracker.number/3ktemp`, substrate: 'number', value: { name: 'Overnight', inputMethod: 'value', dimension: 'temperature', unit: '°C', scale: 2, ...extra } })
  const temps = [day('2026-10-16', 300), day('2026-10-17', 450), day('2026-10-18', -120)]
  eq(X.metricOptions(temp()).find((o) => o.id === 'value').aggregations, ['mean', 'max', 'min', 'latest'], 'no Total for a temperature')
  const total = metric({ aggregation: 'sum' })
  eq(X.metricProblem(temp(), total), { code: 'aggregation', name: 'sum' }, 'a stored Total of temperatures is broken')
  const tt = one(temp(), temps, total, I)
  eq([tt.broken, tt.value, tt.text, tt.status.indeterminate, tt.series.length], [true, null, '', true, 0], 'and computes nothing')
  eq([one(temp(), temps, metric({ aggregation: 'mean' }), M).text, one(temp(), temps, metric({ aggregation: 'mean' }), I).text], ['2.1 °C', '35.8 °F'], 'an average converts as one reading')
  eq(one(temp(), temps, metric({ aggregation: 'min' }), I).text, '29.8 °F', 'the coldest too')
  const brew = { uri: `at://${ME}/to.atpota.tracker.dataset/3kbrew`, substrate: 'dataset', value: { name: 'Brew', inputMethod: 'form', fields: [{ key: 'temp', label: 'Mash', type: 'number', dimension: 'temperature', unit: '°C', scale: 2 }, { key: 'litres', label: 'Volume', type: 'number', dimension: 'volume', unit: 'ml', scale: 0 }] } }
  eq(X.metricOptions(brew).find((o) => o.id === 'field:temp').aggregations, ['mean', 'max', 'min', 'latest'], 'nor for a temperature column')
  eq(X.metricOptions(brew).find((o) => o.id === 'field:litres').aggregations, ['sum', 'mean', 'max', 'min', 'latest'], 'a volume column keeps it')
  const toTemp = X.withMetricOption({ key: 'k', basis: 'field', field: 'litres', aggregation: 'sum', period: 'week' }, X.metricOptions(brew).find((o) => o.id === 'field:temp'))
  eq(toTemp.aggregation, 'mean', 'a Total moved onto a temperature becomes an Average')
  eq(X.withMetricOption({ key: 'k', basis: 'field', field: 'litres', aggregation: 'max', period: 'week' }, X.metricOptions(brew).find((o) => o.id === 'field:temp')).aggregation, 'max', 'a Most stays a Most')

  // A fresh metric on a reading that doesn't add up starts as an Average.
  eq([X.newMetric(temp(), []).aggregation, X.newMetric(temp(), []).label], ['mean', 'Daily average this week'], 'a temperature: an average')
  eq(X.newMetric(brew, []).aggregation, 'mean', 'a temperature column too')
  const weigh = (extra = {}) => ({ uri: `at://${ME}/to.atpota.tracker.number/3kweigh`, substrate: 'number', value: { name: 'Weight', inputMethod: 'value', dimension: 'mass', unit: 'g', scale: 1, ...extra } })
  eq(X.newMetric(weigh(), []).aggregation, 'mean', 'a weigh-in: an average')
  eq(X.newMetric(weigh({ goal: { type: 'reach', aggregation: 'sum', targetValue: 1000000, direction: 'increase' } }), []).aggregation, 'sum', 'a weight its goal totals: a total')
  eq(X.newMetric({ uri: `at://${ME}/to.atpota.tracker.number/3ksp`, substrate: 'number', value: { name: 'Top speed', inputMethod: 'value', dimension: 'speed', unit: 'm/s', scale: 3 } }, []).aggregation, 'mean', 'a speed: an average')
  eq([X.newMetric(runM(), []).aggregation, X.newMetric(run(), []).aggregation, X.newMetric(ride(), []).aggregation], ['sum', 'sum', 'sum'], 'a distance and a free-text amount still total')
  eq([X.freshAggregation(temp(), X.metricOptions(temp())[0]), X.freshAggregation(runM(), X.metricOptions(runM())[0]), X.freshAggregation(runM(), X.metricOptions(runM())[1])], ['mean', 'sum', 'count'], 'freshAggregation: the same rule for any option, a count’s own')

  // A target can be below zero where the figure can (signed).
  const cold = metric({ key: 'cold', aggregation: 'min', goal: { type: 'reach', targetValue: -500, direction: 'increase' } })
  const ts = X.metricTargetSpec(temp(), cold, M)
  eq([ts.kind, ts.dimension, ts.signed, ts.unit], ['measure', 'temperature', true, '°C'], 'a temperature target is signed')
  eq([X.metricTargetSpec(runM(), metric(), M).signed, X.metricTargetSpec(runM(), metric(), M).dimension], [false, 'distance'], 'a distance target is not')
  eq([X.metricTargetToStored(temp(), cold, -5, M), X.metricTargetToStored(temp(), cold, -5, I)], [-500, -2056], '-5 °C, and -5 °F, stored in °C')
  eq(X.metricTargetText(temp(), cold, -500, I), '23 °F', '-5 °C reads 23 °F')

  // A met target at or below zero fills its bar (never an empty bar while met).
  const coldest = one(temp(), temps, cold, M)
  eq([coldest.value, coldest.status.met, coldest.status.progress, coldest.targetWords], [-1.2, true, 1, 'at least -5 °C'], 'at least -5 °C at -1.2 °C: met, the bar full')
  const colder = one(temp(), temps, metric({ aggregation: 'min', goal: { type: 'reach', targetValue: 0, direction: 'increase' } }), M)
  eq([colder.status.met, colder.status.progress], [false, 0], 'at least 0 °C at -1.2 °C: short, the bar empty')
  const zero = one(work, workEntries, metric({ goal: { type: 'reach', targetValue: 0, direction: 'increase' } }))
  eq([zero.status.met, zero.status.progress, zero.targetWords], [true, 1, 'at least 0m'], 'at least 0m of time: met, the bar full')
  const under = one(temp(), temps, metric({ aggregation: 'max', goal: { type: 'reach', targetValue: -200, direction: 'decrease' } }), M)
  eq([under.status.met, under.status.progress], [false, 0], 'at most -2 °C at 4.5 °C: over')
  const up = one(runM(), runMEntries, metric({ goal: { type: 'reach', targetValue: 20000000, direction: 'increase' } }))
  ok(near(up.status.progress, up.status.current / 20000), `a positive target is still current over target (${up.status.progress})`)
})


group('copies: a challenge template carries no metrics', () => {
  ok(!TEMPLATE_KEYS.includes('metrics'), 'TEMPLATE_KEYS leaves metrics out')
  ok(!('metrics' in templateFromTracker(run({ metrics: [metric()] }))), 'templateFromTracker drops them')
})

group('tiles someone else sees (P8.3): a metric reading a private column is left out', () => {
  // trackerPage.js#metricTiles with RemoteTracker's `hide`: metricShownToOthers.
  setUnitsViewer({ system: 'metric', did: null })
  try {
    const withVis = (hr) => {
      const t = ride()
      const fields = t.value.fields.map((f) => (f.key === 'hr' && hr ? { ...f, visibility: hr } : f))
      const metrics = [
        metric({ key: 'week-km', label: 'This week’s distance', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week' }),
        metric({ key: 'avg-hr', label: 'Average heart rate', basis: 'field', field: 'hr', aggregation: 'mean', period: 'week' }),
        { ...pace, label: 'Pace' },
      ]
      return { ...t, value: { ...t.value, visibility: 'public', fields, metrics } }
    }
    const rows = [trip('2026-10-12', 5, 25, [{ key: 'hr', value: 150 }]), trip('2026-10-14', 10, 40, [{ key: 'hr', value: 140 }])]
    const hide = (t) => (m) => !metricShownToOthers(t, m)
    const keys = (tiles) => tiles.map((x) => x.key).join(',')
    // Unchanged without options, and with a hide that hides nothing.
    const pub = withVis(null)
    const plain = metricTiles(pub, rows, { now: NOW })
    eq(keys(plain), 'week-km,avg-hr,pace', 'no options: every tile')
    eq(JSON.stringify(metricTiles(pub, rows, { now: NOW, hide: hide(pub) })), JSON.stringify(plain), 'a form with no private column: hide changes nothing')
    // Heart rate private: its tile goes for anyone else, Pace stays with its own figure.
    const priv = withVis('private')
    eq(keys(metricTiles(priv, rows, { now: NOW })), 'week-km,avg-hr,pace', 'the owner (no options) sees every tile')
    const theirs = metricTiles(priv, viewerRows(priv, rows), { now: NOW, hide: hide(priv) })
    eq(keys(theirs), 'week-km,pace', 'someone else: the Average heart rate tile is gone')
    const pacePlain = plain.find((x) => x.key === 'pace')
    const paceTheirs = theirs.find((x) => x.key === 'pace')
    eq([paceTheirs.text, paceTheirs.metric === priv.value.metrics[2]], [pacePlain.text, true], 'the Pace tile stays, its own metric and figure')
    eq(theirs[0].text, plain[0].text, 'the distance tile too')
    ok(!JSON.stringify(theirs).includes('145'), 'no heart rate figure anywhere in their tiles')
    // Off your profile is shown on the tracker's page; in a group's space every column is.
    eq(keys(metricTiles(withVis('unlisted'), rows, { now: NOW, hide: hide(withVis('unlisted')) })), 'week-km,avg-hr,pace', 'an off-your-profile column’s metric stays')
    const GROUP = `at://${ME}/space/to.atpota.tracker.group/3kg`
    const grp = { ...priv, uri: `${GROUP}/${ME}/to.atpota.tracker.dataset/3kride`, space: GROUP }
    eq(keys(metricTiles(grp, viewerRows(grp, rows), { now: NOW, hide: hide(grp) })), 'week-km,avg-hr,pace', 'a tracker in a group space shows everything')
  } finally {
    setUnitsViewer({ system: null, did: null })
  }
})

group('pure: no state, hooks, ui or app; never sets the units viewer or reads the clock', () => {
  const src = readFileSync(new URL('../src/utils/trackerMetrics.js', import.meta.url), 'utf8')
  const imports = [...src.matchAll(/^import .* from '([^']+)'/gm)].map((m) => m[1])
  ok(imports.length > 0 && imports.every((p) => /^\.\/[a-zA-Z]+\.js$/.test(p) || p === '../constants/kinds.js'), `imports only utils and constants: ${imports.join(', ')}`)
  ok(!/setUnitsViewer\s*\(/.test(src), 'never calls setUnitsViewer')
  ok(!/Date\.now\(/.test(src), 'never reads Date.now()')
  ok(!/new Date\('\d{4}-\d{2}-\d{2}'\)/.test(src), 'never parses a day key as UTC')
})

console.log(`\n${failures ? `${failures} of ${checks} checks failed` : `All ${checks} checks pass`}.`)
process.exit(failures ? 1 : 0)

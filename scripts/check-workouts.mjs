#!/usr/bin/env node
/**
 * check-workouts — workouts (D-28, P8.5) and their templates (P8.7): the
 * sports model (src/utils/workout.js), its hooks in units.js and
 * trackerMetrics.js, the lexicon's entryMode and sport, the workout presets
 * (constants/onboardingPresets.js) and the Running and Cycling areas
 * (constants/areaTemplates.js), and that a form that isn't a workout is
 * untouched by every helper.
 *
 *   node scripts/check-workouts.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as W from '../src/utils/workout.js'
import * as U from '../src/utils/units.js'
import * as F from '../src/utils/figures.js'
import * as X from '../src/utils/trackerMetrics.js'
import { clockText, formatClock, parseClock } from '../src/utils/duration.js'
import { deriveGoalStatus } from '../src/utils/goals.js'
import { fieldsToRows, serializeFields } from '../src/utils/dataset.js'
import { PERSONAS, PRESETS, buildPresetFields } from '../src/constants/onboardingPresets.js'
import { AREA_TEMPLATES, getAreaTemplate } from '../src/constants/areaTemplates.js'
import { presetFields } from '../src/utils/trackerDraft.js'
import { itemTracker } from '../src/utils/figureHelpers.js'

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
  ok(JSON.stringify(a) === JSON.stringify(b), `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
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

const root = fileURLToPath(new URL('..', import.meta.url))
const lex = (n) => JSON.parse(readFileSync(`${root}lexicons/app.ethogram.${n}.json`, 'utf8'))

// Sunday 18 October 2026, 21:20 in London: this week is Mon 12 to Sun 18.
const NOW = new Date('2026-10-18T20:20:00Z')
const ME = 'did:plc:me'
const THEM = 'did:plc:them'
const M = { system: 'metric' }
const I = { system: 'imperial' }

// A workout record as the store holds it.
const workout = (sport, { did = ME, keys = null, name = null, extra = {}, fieldExtra = {} } = {}) => ({
  uri: `at://${did}/app.ethogram.dataset/3kw${sport || 'x'}`,
  substrate: 'dataset',
  value: {
    name: name || W.getSport(sport)?.name || 'Training',
    inputMethod: 'form',
    entryMode: 'workout',
    ...(sport ? { sport } : {}),
    fields: W.workoutColumns(sport || 'run', keys).map((f) => ({ ...f, ...(fieldExtra[f.key] || {}) })),
    visibility: 'public',
    createdAt: '2026-09-01T09:00:00Z',
    ...extra,
  },
})
// A row: metres, seconds and any other column's stored figure.
const row = (date, metres, secs, other = {}, at = '07:00') => ({
  rkey: `${date}-${metres}-${at}`,
  value: {
    date,
    createdAt: `${date}T${at}:00Z`,
    fields: [
      ...(metres == null ? [] : [{ key: 'distance', value: Math.round(metres * 1000) }]),
      ...(secs == null ? [] : [{ key: 'moving', value: secs }]),
      ...Object.entries(other).map(([key, value]) => ({ key, value })),
    ],
  },
})
// A plain form with the same columns (no entryMode): never a workout.
const plain = (sport = 'run') => {
  const t = workout(sport)
  const { entryMode, sport: _s, ...value } = t.value
  return { ...t, value }
}

const RUNS = [
  row('2026-09-28', 8000, 2520),
  row('2026-10-05', 21100, 6900, { hr: 151 }),
  row('2026-10-11', 6000, 1860), // Sunday: last week
  row('2026-10-12', 10200, 3130, { hr: 148, elevation: 85000 }), // Monday: this week
  row('2026-10-14', 5000, 1500),
  row('2026-10-14', 3000, 960, {}, '18:00'), // two on one day
  row('2026-10-17', 9300, 2950),
]

// ---- the vocabulary ----------------------------------------------------------------

group('the sports: their order, words and figures', () => {
  eq(W.SPORT_IDS, ['run', 'ride', 'swim', 'walk', 'hike', 'row'], 'six, in order')
  eq(W.SPORTS.map((s) => s.label), ['Run', 'Ride', 'Swim', 'Walk', 'Hike', 'Row'], 'labels')
  eq(W.SPORTS.map((s) => s.name), ['Running', 'Cycling', 'Swimming', 'Walking', 'Hiking', 'Rowing'], 'template names')
  eq(W.SPORTS.map((s) => s.noun), ['run', 'ride', 'swim', 'walk', 'hike', 'row'], 'nouns')
  eq(W.SPORTS.map((s) => s.plural), ['runs', 'rides', 'swims', 'walks', 'hikes', 'rows'], 'plurals')
  eq(W.SPORTS.map((s) => s.past), ['Ran', 'Rode', 'Swam', 'Walked', 'Hiked', 'Rowed'], 'what you did')
  eq(
    W.SPORTS.map((s) => s.question),
    ['Did you run today?', 'Did you ride today?', 'Did you swim today?', 'Did you walk today?', 'Did you hike today?', 'Did you row today?'],
    'the check-in questions',
  )
  eq(W.SPORTS.map((s) => s.none), ['No run today', 'No ride today', 'No swim today', 'No walk today', 'No hike today', 'No row today'], 'the skips')
  eq(W.SPORTS.map((s) => s.figure), ['pace', 'speed', 'pace', 'pace', 'pace', 'pace'], 'a ride reads speed, the rest a pace')
  eq(
    W.SPORTS.map((s) => [s.paceDistance.metric, s.paceDistance.imperial].map((p) => `${p.count} ${p.unit}`).join(' | ')),
    ['1 km | 1 mi', '1 km | 1 mi', '100 m | 100 yd', '1 km | 1 mi', '1 km | 1 mi', '500 m | 500 m'],
    'what a pace is per',
  )
  eq(
    W.SPORTS.map((s) => `${s.distanceDisplay.metric}/${s.distanceDisplay.imperial}`),
    ['km/mi', 'km/mi', 'm/yd', 'km/mi', 'km/mi', 'm/yd'],
    'what a distance reads in',
  )
  eq(W.SPORTS.map((s) => s.cadenceUnit), ['spm', 'rpm', null, 'spm', 'spm', 'spm'], 'cadence: steps, revolutions, none for a swim, strokes')
  eq(
    W.SPORTS.map((s) => s.defaultColumns.join(' ')),
    ['distance moving elevation hr', 'distance moving elevation hr cadence', 'distance moving', 'distance moving', 'distance moving elevation', 'distance moving hr'],
    'default columns',
  )
  ok(Object.isFrozen(W.SPORTS) && W.SPORTS.every((s) => Object.isFrozen(s) && Object.isFrozen(s.paceDistance.metric) && Object.isFrozen(s.defaultColumns)), 'frozen')
  for (const s of W.SPORTS) {
    ok(Object.values(s).filter((v) => typeof v === 'string').every((v) => !/—|!/.test(v)), `${s.id}: no em dash, no exclamation mark`)
    ok(s.question === `Did you ${s.noun} today?` && s.none === `No ${s.noun} today`, `${s.id}: the question and the skip use its noun`)
    ok(s.defaultColumns.every((k) => W.columnsOffered(s.id).includes(k)), `${s.id}: its defaults are offered`)
    ok(s.weekly.metric > 0 && s.weekly.imperial > 0, `${s.id}: a weekly distance worth suggesting`)
  }
  eq(
    [W.getSport('swim')?.label, W.getSport('kayak'), W.getSport(null), W.isSport('row'), W.isSport('Run'), W.isSport(undefined)],
    ['Swim', null, null, true, false, false],
    'getSport and isSport',
  )
  eq([W.WORKOUT_FALLBACK.noun, W.WORKOUT_FALLBACK.question, W.WORKOUT_FALLBACK.none, W.WORKOUT_FALLBACK.known], ['workout', 'Did you work out today?', 'No workout today', false], 'the words for a sport it doesn’t know')
  eq([W.countWords(3, 'run'), W.countWords(1, 'ride'), W.countWords(0, 'swim'), W.countWords(1200, 'row'), W.countWords(2, 'kayak'), W.countWords(2, workout('hike'))], ['3 runs', '1 ride', '0 swims', '1,200 rows', '2 workouts', '2 hikes'], 'countWords')
})

group('the lexicon: entryMode and sport are the model’s, on the form and the challenge’s template', () => {
  const ds = lex('dataset').defs.main.record.properties
  eq(ds.entryMode.knownValues, [...W.ENTRY_MODES], 'the dataset’s entryMode')
  eq(ds.sport.knownValues, [...W.SPORT_IDS], 'the dataset’s sport')
  const tpl = lex('challenge').defs.template.properties
  eq([tpl.entryMode.knownValues, tpl.sport.knownValues], [[...W.ENTRY_MODES], [...W.SPORT_IDS]], 'the challenge template’s')
  ok(!ds.entryMode.enum && !ds.sport.enum, 'open sets (knownValues, never an enum)')
  const keys = Object.keys(ds)
  ok(keys.indexOf('entryMode') === keys.indexOf('inputMethod') + 1 && keys.indexOf('sport') === keys.indexOf('entryMode') + 1, 'after inputMethod, in the lexicon as in a record')
  eq(lex('game').defs.main.record.properties.entryMode.enum, ['generic', 'cricket'], 'the game’s entryMode is its own')
})

group('units.js’s sport table is workout.js’s', () => {
  const fromSports = Object.fromEntries(W.SPORTS.filter((s) => s.distanceDisplay.metric !== 'km' || s.distanceDisplay.imperial !== 'mi').map((s) => [s.id, { ...s.distanceDisplay }]))
  eq(U.SPORT_DISTANCE_UNITS, fromSports, 'SPORT_DISTANCE_UNITS: a swim and a row, metres or yards')
  for (const s of W.SPORTS) {
    for (const system of U.SYSTEMS) {
      eq(F.figureUnit(workout(s.id, { did: THEM }), { field: 'distance', system }), s.distanceDisplay[system], `${s.id} on ${system}: a distance reads ${s.distanceDisplay[system]}`)
    }
  }
})

// ---- the columns ---------------------------------------------------------------------

group('the columns: fixed keys and types, as the record writes them', () => {
  eq(W.WORKOUT_KEYS, ['distance', 'moving', 'elevation', 'hr', 'hrMax', 'cadence', 'calories'], 'the keys, in order')
  eq(W.WORKOUT_FIELDS.map((f) => f.key), [...W.WORKOUT_KEYS], 'WORKOUT_FIELDS in that order')
  eq(
    W.WORKOUT_FIELDS.map((f) => `${f.key}:${f.type}:${f.dimension || ''}:${f.unit ?? ''}:${f.scale}`),
    ['distance:number:distance:m:3', 'moving:duration::s:0', 'elevation:number:elevation:m:3', 'hr:number::bpm:0', 'hrMax:number::bpm:0', 'cadence:number:::0', 'calories:number::kcal:0'],
    'types, dimensions, units and scales',
  )
  eq(W.WORKOUT_FIELDS.map((f) => f.label), ['Distance', 'Moving time', 'Elevation gain', 'Average heart rate', 'Maximum heart rate', 'Cadence', 'Calories'], 'the fixed labels')
  ok(['distance', 'moving', 'hr', 'calories'].every(W.isWorkoutKey) && !W.isWorkoutKey('time') && !W.isWorkoutKey(null), 'the metrics fixture’s Ride keys are workout keys')
  ok(Object.isFrozen(W.WORKOUT_FIELDS) && W.WORKOUT_FIELDS.every(Object.isFrozen), 'frozen')
  eq([W.workoutField('cadence', 'ride').unit, W.workoutField('cadence', 'run').unit, W.workoutField('cadence', 'row').unit, W.workoutField('cadence', 'swim')], ['rpm', 'spm', 'spm', null], 'cadence by sport, none for a swim')
  eq([W.workoutField('nope', 'run'), W.workoutField('distance', 'kayak')?.unit], [null, 'm'], 'an unknown key is null; an unknown sport still has columns')
  eq(Object.keys(W.workoutField('distance', 'run')), ['key', 'label', 'type', 'dimension', 'unit', 'scale'], 'a measured column’s keys, in serializeFields’s order')
  eq(Object.keys(W.workoutField('moving', 'run')), ['key', 'label', 'type', 'unit', 'scale'], 'and an unmeasured one’s')
  ok(W.workoutField('hr', 'run') !== W.workoutField('hr', 'run'), 'a fresh object each call')
  eq(W.columnsOffered('swim'), ['distance', 'moving', 'elevation', 'hr', 'hrMax', 'calories'], 'a swim offers no cadence')
  eq(W.columnsOffered('ride'), [...W.WORKOUT_KEYS], 'a ride offers every column')
  eq(W.workoutColumns('swim').map((f) => f.key), ['distance', 'moving'], 'a swim’s defaults')
  eq(W.workoutColumns('ride', ['calories', 'distance', 'nope', 'cadence']).map((f) => f.key), ['distance', 'cadence', 'calories'], 'chosen keys, in WORKOUT_KEYS order')
  eq(W.workoutColumns('swim', ['cadence', 'distance']).map((f) => f.key), ['distance'], 'never one the sport doesn’t offer')
  // Each column passes the lexicon's #field shape, and reads back through the form's editor unchanged.
  const field = lex('dataset').defs.field
  for (const s of W.SPORTS) {
    for (const f of W.workoutColumns(s.id, W.columnsOffered(s.id))) {
      ok(field.required.every((k) => k in f), `${s.id} ${f.key}: the required keys`)
      ok(Object.keys(f).every((k) => k in field.properties), `${s.id} ${f.key}: only the #field’s keys`)
      ok(field.properties.type.enum.includes(f.type) && f.key.length <= 64 && f.label.length <= 40 && (f.unit || '').length <= 32, `${s.id} ${f.key}: type and lengths`)
      ok(Number.isInteger(f.scale) && f.scale >= 0 && f.scale <= 6, `${s.id} ${f.key}: scale 0..6`)
      ok(!f.dimension || field.properties.dimension.knownValues.includes(f.dimension), `${s.id} ${f.key}: a known dimension`)
    }
    for (const system of U.SYSTEMS) {
      const cols = W.workoutColumns(s.id, W.columnsOffered(s.id))
      eq(serializeFields(fieldsToRows(cols, undefined, { system }), { system, withVisibility: true }), cols, `${s.id} on ${system}: the editor reads its columns back exactly (no pin)`)
    }
  }
})

group('isWorkout, sportOf, orderedColumns and isMovingField', () => {
  const run = workout('run')
  ok(W.isWorkout(run) && W.isWorkout(run.value), 'a store record or its value')
  ok(W.isWorkout({ substrate: 'dataset', config: { entryMode: 'workout', sport: 'swim' } }), 'a draft (its config)')
  ok(W.isWorkout(itemTracker({ trackerUri: run.uri, entryMode: 'workout', sport: 'ride', fieldSchema: run.value.fields })), 'a feed item’s holder')
  ok(!W.isWorkout({ substrate: 'game', value: { entryMode: 'workout' } }) && !W.isWorkout({ substrate: 'game', value: { entryMode: 'cricket' } }), 'another substrate never is')
  ok(!W.isWorkout(plain()) && !W.isWorkout({ value: { entryMode: 'generic' } }) && !W.isWorkout(null) && !W.isWorkout('workout'), 'a plain form, generic, nothing')
  eq([W.sportOf(run).id, W.sportOf(workout('swim')).noun, W.sportOf({ substrate: 'dataset', config: { entryMode: 'workout', sport: 'row' } }).id], ['run', 'swim', 'row'], 'sportOf')
  ok(W.sportOf(workout('kayak')) === W.WORKOUT_FALLBACK && W.sportOf(workout(null)) === W.WORKOUT_FALLBACK, 'an unknown sport, or none, reads as a workout')
  ok(W.sportOf(plain()) === null, 'a plain form has no sport')
  eq([W.storedSportOf(workout('kayak')), W.storedSportOf(workout(null)), W.storedSportOf(plain())], ['kayak', null, null], 'the stored sport rides as it came')
  const shuffled = workout('ride', { extra: { fields: [...W.workoutColumns('ride', ['calories', 'distance', 'hr']).reverse(), { key: 'gear', label: 'Gear', type: 'text' }] } })
  eq(W.orderedColumns(shuffled).map((f) => f.key), ['distance', 'hr', 'calories', 'gear'], 'known columns in their order, another client’s after')
  const p = plain()
  ok(W.orderedColumns(p).map((f) => f.key).join() === p.value.fields.map((f) => f.key).join(), 'a plain form’s are as they are')
  const moving = run.value.fields.find((f) => f.key === 'moving')
  ok(W.isMovingField(run, moving) && !W.isMovingField(p, moving) && !W.isMovingField(run, { key: 'moving', type: 'number' }) && !W.isMovingField(run, run.value.fields[0]), 'isMovingField: a workout’s moving duration alone')
})

// ---- moving time ---------------------------------------------------------------------

group('parseMoving: its forms and its refusals', () => {
  const read = ['52', '52.5', '5:30', '05:30', '52:10', '1:02:05', '1:2:5', '0:45', ' 52:10 ', '1h 05m', '1h', '52 min', '45s', '1 hour 2 minutes 5 seconds', '90m', '1.5h', '2:00:00']
  eq(read.map(W.parseMoving), [3120, 3150, 330, 330, 3130, 3725, 3725, 45, 3130, 3900, 3600, 3120, 45, 3725, 5400, 5400, 7200], 'readable moving times')
  const refused = ['', '   ', null, undefined, '0', '0:00', '-5', '-5:00', '5:75', '1:75:00', '5:', ':30', '1:2:3:4', 'abc', '5 km', '10m 1h', '1h 1h', '100:00:00', '6000', 'Infinity', '52,10', '5::30']
  eq(refused.map(W.parseMoving), refused.map(() => null), 'refused')
  eq(W.parseMoving('99:59:59'), W.MAX_MOVING, 'up to 99:59:59')
  for (const secs of [1, 45, 59, 60, 330, 3130, 3599, 3600, 3725, 86399, 359999]) {
    eq(W.parseMoving(W.movingText(secs)), secs, `${secs} s reads back from movingText (${W.movingText(secs)})`)
    eq(W.parseMoving(formatClock(secs)), secs, `${secs} s reads back from formatClock (${formatClock(secs)})`)
  }
  eq([W.movingText(3130), W.movingText(330), W.movingText(3725), W.movingText(0), W.movingText(null), W.movingText(59.6)], ['52:10', '5:30', '1:02:05', '', '', '1:00'], 'movingText: unpadded')
  eq([clockText(3130), clockText(-1), parseClock('5:30'), parseClock('5'), parseClock('5:30 /km'), parseClock('0')], ['52:10', '', 330, 300, null, null], 'duration.js: clockText and parseClock')
  eq([X.paceText(3930), X.parsePace('5:30 /km')], [clockText(3930), parseClock('5:30')], 'trackerMetrics’s pace text and parsing share them')
})

group('timeUnitSeconds and movingUnitSeconds: the one word table a moving time reads', () => {
  eq(['min', 'm', ' Mins ', 'min.'].map(W.timeUnitSeconds), [60, 60, 60, 60], 'minutes ("m" is minutes, case, spaces and a trailing "." ignored)')
  eq(['hrs.', 'h'].map(W.timeUnitSeconds), [3600, 3600], 'hours')
  eq(W.timeUnitSeconds('s'), 1, 'seconds')
  eq(['', null, 'km', 'laps'].map(W.timeUnitSeconds), [null, null, null, null], 'a blank word or one that isn’t a time unit: null')
  eq([{ unit: 's' }, { unit: 'min' }, { unit: 'm' }, { unit: '' }, { unit: 'laps' }, {}].map(W.movingUnitSeconds), [1, 60, 60, 1, 1, 1], 'a moving column: its word’s seconds, else whole seconds')
  const inM = workout('run', { fieldExtra: { moving: { unit: 'm' } } })
  eq(W.rowFigure(inM, row('2026-10-12', 10000, 52), M), '10 km · 52:00 · 5:12 /km', 'another client’s moving time in "m" reads as minutes')
  // A blank moving unit reads as seconds in its row and in its metrics alike.
  const blank = workout('run', { fieldExtra: { moving: { unit: '' } }, extra: { metrics: W.defaultMetrics('run') } })
  const r = row('2026-10-12', 10000, 3120)
  eq(W.rowFigure(blank, r, M), '10 km · 52:00 · 5:12 /km', 'a blank moving unit: its row reads seconds')
  const paceMetric = blank.value.metrics.find((m) => m.basis === 'ratio')
  eq([X.ratioKind(blank, paceMetric), X.metricKind(blank, paceMetric)], ['pace', 'pace'], 'a blank moving unit: its pace metric is a pace')
  const derived = X.deriveMetrics(blank, [r], { now: NOW, ...M, owner: true }).find((m) => m.key === paceMetric.key)
  eq([derived?.kind, derived?.text], ['pace', W.rowReading(blank, r, M).figureText], 'and prints the pace its row prints, never the raw ratio')
  eq(X.columnSeconds(blank.value.fields.find((f) => f.key === 'moving')), null, 'a plain form’s blank duration still reads as no time (no tracker given)')
  eq(X.columnSeconds(blank.value.fields.find((f) => f.key === 'moving'), plain()), null, 'nor on a form that isn’t a workout')
})

// ---- pace and speed --------------------------------------------------------------------

group('paceOf and speedOf, every sport, metric and imperial', () => {
  // 10.2 km in 52:10; a 1,500 m swim in 28:00; a 5,000 m row in 20:50; 24.3 km in an hour.
  const want = {
    run: ['5:07 /km', '8:14 /mi'],
    ride: ['5:07 /km', '8:14 /mi'],
    walk: ['5:07 /km', '8:14 /mi'],
    hike: ['5:07 /km', '8:14 /mi'],
  }
  for (const [sport, [m, i]] of Object.entries(want)) eq([W.paceOf(3130, 10200, { sport, ...M }), W.paceOf(3130, 10200, { sport, ...I })], [m, i], `${sport}: a pace per km or mi`)
  eq([W.paceOf(1680, 1500, { sport: 'swim', ...M }), W.paceOf(1680, 1500, { sport: 'swim', ...I })], ['1:52 /100 m', '1:42 /100 yd'], 'swim: per 100 m or 100 yd')
  eq([W.paceOf(1250, 5000, { sport: 'row', ...M }), W.paceOf(1250, 5000, { sport: 'row', ...I })], ['2:05 /500 m', '2:05 /500 m'], 'row: per 500 m in both systems')
  eq([W.paceOf(1680, 1500, { sport: W.getSport('swim'), ...M, bare: true }), W.paceOf(1680, 1500, { sport: workout('swim'), ...M })], ['1:52', '1:52 /100 m'], 'a SPORTS entry or a tracker names the sport; bare')
  eq([W.paceOf(3130, 10200, M), W.paceOf(3130, 10200, { sport: 'kayak', ...M })], ['5:07 /km', '5:07 /km'], 'no sport, or one it doesn’t know: per km')
  eq([W.paceOf(0, 1000, M), W.paceOf(100, 0, M), W.paceOf(null, 1000, M)], ['', '', ''], 'no time or no distance, no pace')
  eq([W.speedOf(3600, 24300, M), W.speedOf(3600, 24300, I), W.speedOf(3600, 24300, { ...M, bare: true }), W.speedOf(3600, 30000, { ...M, trim: true })], ['24.3 km/h', '15.1 mph', '24.3', '30 km/h'], 'speedOf')
  eq([W.speedOf(0, 1000, M), W.speedOf(3600, null, M)], ['', ''], 'no speed from nothing')
  for (const s of W.SPORTS) {
    for (const system of U.SYSTEMS) {
      const p = W.paceDistanceFor(s.id, system)
      eq(p, { unit: s.paceDistance[system].unit, count: s.paceDistance[system].count }, `${s.id} on ${system}: paceDistanceFor`)
      eq(W.paceUnitText(workout(s.id), system), `/${p.count !== 1 ? `${p.count} ` : ''}${p.unit}`, `${s.id} on ${system}: paceUnitText`)
    }
  }
  eq([W.paceDistanceFor(plain(), 'imperial'), W.paceDistanceFor(null, 'metric'), W.paceUnitText(plain(), 'metric')], [{ unit: 'mi', count: 1 }, { unit: 'km', count: 1 }, '/km'], 'anything else per km or mi')
})

// ---- a row -----------------------------------------------------------------------------

group('rowFigure and rowReading: a row in one line, in the viewer’s units', () => {
  const run = workout('run')
  const r = row('2026-10-12', 10200, 3130, { hr: 148, elevation: 85000 })
  eq([W.rowFigure(run, r, M), W.rowFigure(run, r, I)], ['10.2 km · 52:10 · 5:07 /km', '6.34 mi · 52:10 · 8:14 /mi'], 'a run')
  eq(W.rowFigure(run, row('2026-10-12', 10000, 3000), M), '10 km · 50:00 · 5:00 /km', 'a round 10 km')
  eq(W.rowFigure(workout('ride'), row('2026-10-12', 24300, 3600), M), '24.3 km · 1:00:00 · 24.3 km/h', 'a ride reads its speed')
  eq([W.rowFigure(workout('swim'), row('2026-10-12', 1500, 1680), M), W.rowFigure(workout('swim'), row('2026-10-12', 1500, 1680), I)], ['1,500 m · 28:00 · 1:52 /100 m', '1,640 yd · 28:00 · 1:42 /100 yd'], 'a swim in metres or yards')
  eq(W.rowFigure(workout('row'), row('2026-10-12', 5000, 1250), I), '5,468 yd · 20:50 · 2:05 /500 m', 'a row')
  eq([W.rowFigure(run, row('2026-10-12', 10200, null), M), W.rowFigure(run, row('2026-10-12', null, 3130), M)], ['10.2 km', '52:10'], 'only what the row carries, no pace from half of it')
  eq(W.rowFigure(run, row('2026-10-12', null, null, { hr: 148, calories: 420 }), M), 'Average heart rate 148 bpm · Calories 420 kcal', 'neither distance nor time: its other columns')
  eq(W.rowFigure(run, row('2026-10-12', null, null), M), '', 'an empty row')
  eq(W.rowFigure(run, r.value.fields, M), W.rowFigure(run, r, M), 'an entry, its value or its fields')
  eq(W.rowFigure(run, r.value, M), W.rowFigure(run, r, M), 'its value')
  // P8.3: a row with its private value taken out reads no pace from it.
  const broadcast = { ...r, value: { ...r.value, fields: r.value.fields.filter((f) => f.key !== 'moving') } }
  eq(W.rowFigure(run, broadcast, M), '10.2 km', 'a private moving time taken out: no time, no pace')
  const read = W.rowReading(run, r, M)
  eq([read.distance, read.moving, read.figure, read.distanceText, read.movingText, read.figureText], [10200, 3130, 'pace', '10.2 km', '52:10', '5:07 /km'], 'rowReading’s parts')
  eq(read.others, [{ key: 'elevation', label: 'Elevation gain', text: '85 m' }, { key: 'hr', label: 'Average heart rate', text: '148 bpm' }], 'and its other columns, in order')
  eq(W.rowReading(run, r, I).others[0].text, '279 ft', 'an elevation in feet on imperial')
  // A column turned off still prints an old row's figure; an owner's pin reads for the owner only.
  const off = workout('run', { keys: ['distance'] })
  eq(W.rowFigure(off, r, M), '10.2 km · 52:10 · 5:07 /km', 'a column turned off still prints an old row’s figure')
  const pinned = workout('swim', { fieldExtra: { distance: { unitOverride: 'yd' } } })
  U.setUnitsViewer({ system: 'metric', did: ME })
  eq(W.rowFigure(pinned, row('2026-10-12', 1500, 1680)), '1,640 yd · 28:00 · 1:52 /100 m', 'the owner reads their pin (the pace stays the viewer’s system’s)')
  U.setUnitsViewer({ system: 'metric', did: THEM })
  eq(W.rowFigure(pinned, row('2026-10-12', 1500, 1680)), '1,500 m · 28:00 · 1:52 /100 m', 'others read its counterpart')
  U.setUnitsViewer({ system: null, did: null })
  eq(W.rowFigure(workout('kayak'), row('2026-10-12', 10200, 3130), M), '10.2 km · 52:10 · 5:07 /km', 'a sport it doesn’t know: km and a pace')
  const minutes = workout('run', { fieldExtra: { moving: { unit: 'min' } } })
  eq(W.rowFigure(minutes, row('2026-10-12', 10200, 52), M), '10.2 km · 52:00 · 5:06 /km', 'another client’s moving time in minutes still reads true')
  const b = W.workoutBests(run, RUNS, M)
  eq([b.longest.text, b.longest.date, b.fastest.text, b.fastest.date, b.fastest.figure], ['21.1 km', '2026-10-05', '5:00 /km', '2026-10-14', 'pace'], 'workoutBests: the longest and the fastest')
  eq(W.workoutBests(workout('ride'), [row('2026-10-12', 24300, 3600), row('2026-10-13', 30000, 3600)], I).fastest.text, '18.6 mph', 'a ride’s fastest is its speed')
  eq(W.workoutBests(run, [], M), { longest: null, fastest: null }, 'no rows, no bests')
  const tied = [row('2026-10-01', null, 1800), row('2026-10-02', 10200, null), row('2026-10-03', 5000, 1500), row('2026-10-04', 10200, 3060), row('2026-10-05', 0, 60)]
  const t = W.workoutBests(run, tied, M)
  eq([t.longest.date, t.fastest.date], ['2026-10-02', '2026-10-03'], 'the first of equal rows; a row with no time can be the longest, never the fastest')
  ok(t.longest.entry === tied[1] && t.fastest.entry === tied[2] && t.longest.metres === 10200, 'each names its row')
})

// ---- metrics and goals --------------------------------------------------------------------

group('defaultMetrics: P8.2’s metrics, computing real figures on sample rows', () => {
  for (const s of W.SPORTS) {
    const list = W.defaultMetrics(s.id)
    const t = workout(s.id, { extra: { metrics: list } })
    eq(X.cleanMetrics(list), list, `${s.id}: already as cleanMetrics writes them`)
    ok(list.length <= X.MAX_METRICS && new Set(list.map((m) => m.key)).size === list.length, `${s.id}: at most 8, keys unique`)
    for (const m of list) {
      eq(m.label, X.suggestedLabel(t, { ...m, label: '' }), `${s.id}: "${m.label}" is the name offered`)
      eq(m.key, X.metricKeyFrom(m.label), `${s.id}: its key comes from its name`)
      eq(X.metricProblem(t, m), null, `${s.id}: "${m.label}" computes on its columns`)
    }
    eq(X.metricKind(t, list[1]), s.figure, `${s.id}: its second metric is its ${s.figure}`)
    ok(W.defaultMetrics(s.id) !== list && W.defaultMetrics(s.id)[0] !== list[0], `${s.id}: fresh objects each call`)
  }
  eq(W.defaultMetrics('run').map((m) => m.label), ['This week’s distance', 'Pace this month', 'Longest run', 'Runs this week'], 'a run’s')
  eq(W.defaultMetrics('ride').map((m) => m.label), ['This week’s distance', 'Speed this month', 'Longest ride', 'Rides this week'], 'a ride’s')
  eq(W.defaultMetrics('kayak').map((m) => m.key), ['this-weeks-distance', 'pace-this-month', 'longest-workout', 'workouts-this-week'], 'an unknown sport’s')
  const run = workout('run', { extra: { metrics: W.defaultMetrics('run') } })
  const d = X.deriveMetrics(run, RUNS, { now: NOW, ...M })
  eq(d.map((m) => m.text), ['27.5 km', '5:17 /km', '21.1 km', '4'], 'a run: 27.5 km this week, October’s pace (54.6 km in 4:48:20), the longest, 4 runs')
  eq(X.deriveMetrics(run, RUNS, { now: NOW, ...I }).map((m) => m.text), ['17.09 mi', '8:30 /mi', '13.11 mi', '4'], 'on imperial')
  ok(near(d[0].value, 27500) && near(d[2].value, 21100) && d[3].value === 4, 'record numbers: metres and a count')
  const swim = workout('swim', { extra: { metrics: W.defaultMetrics('swim') } })
  const laps = [row('2026-10-12', 1500, 1680), row('2026-10-15', 2000, 2400), row('2026-10-03', 2500, 2900)]
  eq(X.deriveMetrics(swim, laps, { now: NOW, ...M }).map((m) => m.text), ['3,500 m', '1:56 /100 m', '2,500 m', '2'], 'a swim in metres, its pace per 100 m')
  eq(X.deriveMetrics(swim, laps, { now: NOW, ...I }).map((m) => m.text), ['3,828 yd', '1:46 /100 yd', '2,734 yd', '2'], 'and in yards')
  const ride = workout('ride', { extra: { metrics: W.defaultMetrics('ride') } })
  eq(X.deriveMetrics(ride, [row('2026-10-13', 24300, 3600)], { now: NOW, ...M })[1].text, '24.3 km/h', 'a ride’s speed this month')
})

group('metricsForSport: a sport change re-words its defaults, never what was made by hand', () => {
  const mine = W.defaultMetrics('run')
  mine[2] = { ...mine[2], goal: { type: 'reach', targetValue: 21097000, direction: 'increase' } }
  mine[1] = { ...mine[1], goal: { type: 'reach', targetValue: 300000, direction: 'decrease' } }
  const renamed = { ...W.defaultMetrics('run')[0], key: 'k', label: 'My week' }
  const out = W.metricsForSport([...mine, renamed], 'run', 'ride')
  eq(out.map((m) => m.label), ['This week’s distance', 'Pace this month', 'Longest run', 'Rides this week', 'My week'], 'the untouched defaults take the ride’s words')
  eq(out.map((m) => m.key), ['this-weeks-distance', 'pace-this-month', 'longest-run', 'runs-this-week', 'k'], 'keys never change')
  ok(out[1] === mine[1] && out[2] === mine[2], 'a default given a target is kept as it is: a pace stays a pace with its target, the longest keeps its words')
  eq(W.metricsForSport(W.defaultMetrics('run'), 'run', 'ride')[1], { key: 'pace-this-month', label: 'Speed this month', basis: 'ratio', field: 'distance', over: 'moving', aggregation: 'sum', period: 'month' }, 'an untouched pace becomes a speed, its key kept')
  ok(out[4] === renamed, 'one renamed by hand is kept as it is')
  eq(W.metricsForSport(W.defaultMetrics('run'), 'run', 'walk').map((m) => m.label), ['This week’s distance', 'Pace this month', 'Longest walk', 'Walks this week'], 'a run to a walk keeps its pace')
  eq(W.metricsForSport(null, 'run', 'ride'), [], 'none')
})

group('weeklyDistanceGoal: a reach on this week’s distance, stored in metres', () => {
  eq(W.weeklyDistanceGoal('run', 'metric'), { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', direction: 'increase', period: 'week', scope: 'current', targetValue: 20000000 }, '20 km a week')
  eq([W.weeklyDistanceGoal('run', 'imperial').targetValue, W.weeklyDistanceGoal('ride', 'metric').targetValue, W.weeklyDistanceGoal('swim', 'metric').targetValue, W.weeklyDistanceGoal('swim', 'imperial').targetValue], [19312128, 100000000, 5000000, 4572000], '12 mi, 100 km, 5,000 m, 5,000 yd')
  const run = workout('run', { extra: { goal: W.weeklyDistanceGoal('run', 'metric') } })
  const st = deriveGoalStatus(run, RUNS, { now: NOW })
  ok(st.type === 'reach' && st.met === true, `this week’s 27.5 km meets 20 km (${JSON.stringify({ met: st.met, current: st.current, target: st.target })})`)
  const short = deriveGoalStatus(workout('run', { extra: { goal: W.weeklyDistanceGoal('ride', 'metric') } }), RUNS, { now: NOW })
  ok(short.met === false, `and falls short of 100 km (${JSON.stringify({ met: short.met, current: short.current })})`)
})

// ---- presets and areas ----------------------------------------------------------------------

group('the workout presets (P8.7): valid dataset records, on either system', () => {
  const field = lex('dataset').defs.field
  const record = lex('dataset').defs.main.record
  for (const s of W.SPORTS) {
    const p = PRESETS[`workout-${s.id}`]
    ok(p && p.substrate === 'dataset' && p.entryMode === 'workout' && p.sport === s.id && p.name === s.name, `workout-${s.id}: ${s.name}, a ${s.id} workout`)
    ok(p.color && p.icon && p.blurb && !/—|&/.test(p.blurb), `workout-${s.id}: a colour, an emoji (never drawn) and a plain blurb`)
    ok(!/water|sleep|read/i.test(p.blurb), `workout-${s.id}: its blurb stays out of the water, sleep and read searches`)
    eq(p.metrics, W.defaultMetrics(s.id), `workout-${s.id}: its sport’s default metrics`)
    ok(!p.goal && !p.rollups, `workout-${s.id}: no goal, no totals`)
    ok(p.fields.filter((f) => f.dimension).every((f) => !('unit' in f) && !('scale' in f)), `workout-${s.id}: a measured column names no unit (so no pin)`)
    for (const system of U.SYSTEMS) {
      const f = buildPresetFields(p, { system })
      eq(f.fields, W.workoutColumns(s.id), `workout-${s.id} on ${system}: its sport’s columns as the record writes them`)
      ok(record.required.filter((k) => k !== 'visibility' && k !== 'createdAt').every((k) => k in f), `workout-${s.id} on ${system}: the record’s required keys (visibility and createdAt are createTracker’s)`)
      ok(Object.keys(f).every((k) => k in record.properties), `workout-${s.id} on ${system}: only the record’s keys`)
      ok(f.fields.length >= 1 && f.fields.length <= 32 && f.fields.every((c) => Object.keys(c).every((k) => k in field.properties)), `workout-${s.id} on ${system}: columns in the lexicon’s shape`)
      ok(f.metrics.length <= X.MAX_METRICS && JSON.stringify(X.cleanMetrics(f.metrics)) === JSON.stringify(f.metrics), `workout-${s.id} on ${system}: metrics within P8.2’s limits`)
      const t = { uri: `at://${ME}/app.ethogram.dataset/3kp`, substrate: 'dataset', value: f }
      ok(f.metrics.every((m) => !X.isBrokenMetric(t, m)), `workout-${s.id} on ${system}: every metric computes`)
      eq(presetFields(p, { system }), f, `workout-${s.id} on ${system}: New tracker writes the same`)
    }
  }
  ok(!PERSONAS.some((x) => x.presetIds.some((id) => id.startsWith('workout-') || id === 'cycling-maintenance')), 'in no persona: first run never offers them')
  const bike = PRESETS['cycling-maintenance']
  ok(bike.substrate === 'list' && bike.inputMethod === 'composer' && bike.name === 'Bike maintenance' && !/🔧|🛠/.test(bike.icon || ''), 'Bike maintenance: a journal, never wearing the project’s spanner')
})

group('the Running and Cycling areas: their members', () => {
  const running = getAreaTemplate('running')
  const cycling = getAreaTemplate('cycling')
  eq(running.presetIds.map((id) => PRESETS[id].name), ['Running', 'Resting heart rate', 'Sleep', 'Race training plan'], 'Running: the workout, resting heart rate, sleep, a race plan')
  eq(cycling.presetIds.map((id) => PRESETS[id].name), ['Cycling', 'Resting heart rate', 'Sleep', 'Bike maintenance'], 'Cycling: the workout, resting heart rate, sleep, bike maintenance')
  eq([running.persona, cycling.persona], [null, null], 'from no persona')
  eq(AREA_TEMPLATES.slice(-2).map((t) => t.id), ['running', 'cycling'], 'after the persona templates')
  eq(PERSONAS.find((p) => p.id === 'athlete').presetIds, ['fit-run', 'athlete-strength', 'athlete-timer', 'gen-steps', 'fit-ride', 'fit-swim', 'fit-walk', 'athlete-workout', 'fit-stretch', 'athlete-race'], 'first run’s Fitness: its four sports are workouts (D-60), never the templates')
})

// D-60: the ideas first run and New tracker offer for a sport are workouts
// too, each with a goal, and with no heart rate column: first run has no
// place to ask who sees one (D-35), and settings turn it on.
group('the workout ideas: a sport, a goal, no heart rate (D-60)', () => {
  const IDEAS = { 'fit-run': 'run', 'fit-ride': 'ride', 'fit-swim': 'swim', 'fit-walk': 'walk', 'fit-hike': 'hike', 'pets-walk': 'walk' }
  eq(Object.values(PRESETS).filter((p) => p.entryMode === 'workout' && !p.id.startsWith('workout-')).map((p) => p.id), Object.keys(IDEAS), 'six of them: five sports, and the dog’s walks')
  const now = new Date(2026, 9, 18, 20, 20)
  for (const [id, sport] of Object.entries(IDEAS)) {
    const p = PRESETS[id]
    ok(p.substrate === 'dataset' && p.sport === sport && p.name === (id === 'pets-walk' ? 'Dog walks' : W.getSport(sport).name) && p.icon, `${id}: ${p.name}, a ${sport} workout`)
    eq(p.metrics, W.defaultMetrics(sport), `${id}: its sport’s default metrics`)
    ok(!p.fields.some((f) => f.key === 'hr' || f.key === 'hrMax'), `${id}: no heart rate column`)
    ok(p.fields.some((f) => f.key === 'distance') && p.fields.some((f) => f.key === 'moving'), `${id}: distance and moving time, which its metrics read`)
    ok(p.goal && !p.rollups && !p.prompt, `${id}: a goal, no totals, and the sport’s own question`)
    for (const system of U.SYSTEMS) {
      const f = buildPresetFields(p, { system, now })
      const keys = p.fields.map((c) => c.key)
      eq(f.fields, W.workoutColumns(sport, keys), `${id} on ${system}: its columns are the sport’s own, as the record writes them`)
      const t = { uri: `at://${ME}/app.ethogram.dataset/3kp`, substrate: 'dataset', value: f }
      ok(f.metrics.every((m) => !X.isBrokenMetric(t, m)), `${id} on ${system}: every metric computes`)
      eq(presetFields(p, { system, now }), f, `${id} on ${system}: New tracker writes the same`)
    }
  }
  // The goals, on 18 October (75 of 365 days left): 500 km a year is
  // 102.7, so 100 km; in miles 310.7 × 75/365 = 63.8, so 64 mi
  // (102,998.016 m). 2,000 km is 411, so 410 km; 1,242.7 mi is 255.4, so
  // 260 mi (418,429.44 m). Twelve hikes a year is 2.5, so 2.
  const goal = (id, system) => buildPresetFields(PRESETS[id], { system, now }).goal
  const dates = { startDate: '2026-10-18T12:00:00.000Z', deadline: '2026-12-31T12:00:00.000Z' }
  eq(goal('fit-run', 'metric'), { type: 'reach', basis: 'field', aggregation: 'sum', direction: 'increase', key: 'distance', targetValue: 100000000, ...dates }, 'Running: 100 km by 31 December, on its distance')
  eq([goal('fit-run', 'imperial').targetValue, goal('fit-ride', 'metric').targetValue, goal('fit-ride', 'imperial').targetValue], [102998016, 410000000, 418429440], 'a round figure where its owner reads it: 64 mi, 410 km, 260 mi')
  eq(goal('fit-hike', 'metric'), { type: 'reach', basis: 'count', aggregation: 'sum', direction: 'increase', targetValue: 2, ...dates }, 'Hiking: a count of hikes')
  eq([goal('fit-swim', 'metric'), goal('fit-walk', 'imperial'), goal('pets-walk', 'metric')], [{ type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 2 } }, { type: 'streak', cadence: { frequency: 'daily' } }, { type: 'streak', cadence: { frequency: 'daily' } }], 'Swimming twice a week, Walking and Dog walks every day')
})

// ---- nothing else moves ----------------------------------------------------------------------

group('a form that isn’t a workout is untouched by every helper', () => {
  const p = plain()
  const r = row('2026-10-12', 10200, 3130)
  eq([W.isWorkout(p), W.sportOf(p), W.storedSportOf(p), W.rowFigure(p, r), W.rowReading(p, r), W.workoutBests(p, RUNS)], [false, null, null, null, null, null], 'no workout, no workout readings')
  eq(W.paceDistanceFor(p, 'metric'), { unit: 'km', count: 1 }, 'its pace per km')
  // Its measures, its pace metric and its names are what they were.
  eq(U.measureOf(p, 'distance'), U.measureOfSpec({ dimension: 'distance' }, ME), 'its distance measure')
  const pace = { key: 'pace', label: '', basis: 'ratio', field: 'moving', over: 'distance', aggregation: 'sum', period: 'all' }
  eq(X.deriveMetric(p, [r], pace, { now: NOW, ...M }).text, '5:07 /km', 'its pace')
  eq(X.metricTargetSpec(p, pace, M), { kind: 'pace', unit: '/km', per: 'km', step: 5, decimals: 0, scale: 6, direction: 'decrease' }, 'its pace target')
  eq(X.suggestedLabel(p, { basis: 'field', field: 'distance', aggregation: 'max', period: 'all' }), 'Longest running', 'its longest still takes its one-word name')
  eq(X.suggestedLabel(p, { basis: 'count', aggregation: 'count', period: 'week' }), 'Rows this week', 'its count is rows')
  eq(X.deriveMetric(p, [r], { key: 'w', label: '', basis: 'field', field: 'distance', aggregation: 'sum', period: 'all' }, { now: NOW, ...M }).text, '10.20 km', 'its distance keeps its places')
  const item = { trackerUri: p.uri, dimension: undefined, fieldSchema: p.value.fields }
  ok(!('entryMode' in itemTracker(item).value) && !('sport' in itemTracker(item).value), 'a feed item that isn’t a workout gains no key')
  ok(!('entryMode' in itemTracker({ ...item, entryMode: 'generic', sport: 'run' }).value), 'nor a generic one')
  eq(itemTracker({ ...item, entryMode: 'workout', sport: 'swim' }).value.sport, 'swim', 'a workout’s does')
})

group('pure (architecture rule 10): workout.js imports only what imports nothing of its own', () => {
  const src = readFileSync(`${root}src/utils/workout.js`, 'utf8')
  const imports = [...src.matchAll(/^import .* from '([^']+)'/gm)].map((m) => m[1])
  eq(imports, ['./scale.js', './format.js', './duration.js', './figures.js', './units.js'], 'its imports')
  for (const banned of ['trackerMetrics', 'dataset', 'trackerDraft', 'trackerForm', 'onboardingPresets', 'areas', 'react', '/state/', '/hooks/', '/services/', '/ui/', '/app/']) ok(!imports.some((p) => p.includes(banned)), `never ${banned}`)
  ok(!/new Date\(\)|Date\.now\(/.test(src), 'never reads the clock')
  ok(!/setUnitsViewer/.test(src), 'never sets the units viewer')
  const units = readFileSync(`${root}src/utils/units.js`, 'utf8')
  ok(!/workout\.js/.test(units.split('\n').filter((l) => l.startsWith('import')).join('\n')), 'units.js never imports it')
})

console.log(`\n${checks - failures}/${checks} checks passed`)
if (failures) process.exit(1)

#!/usr/bin/env node
/**
 * check-units — the units model's test bench (src/utils/units.js, D-24 and
 * D-25: base units on the way in and out, each viewer's own system, the
 * owner's pin, pace and speed, the device default, the record fields), the
 * signs its figures print in, and the copies that must match it
 * (mcp/src/units.js, the consumer, sql/025).
 *
 *   node scripts/check-units.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { spawnSync } from 'node:child_process'
import { readFileSync, readdirSync } from 'node:fs'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import * as U from '../src/utils/units.js'
import * as F from '../src/utils/figures.js'
import { plainFigure, typedDigits, typedNumber } from '../src/utils/scale.js'
import { inputText, typedInputMode, typedPlaces, typedToStored } from '../src/utils/figureHelpers.js'
import * as MCP from '../mcp/src/units.js'
import { buildSpaceUri, buildSpaceRecordUri } from '../src/utils/spaceUri.js'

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
  const before = failures
  try {
    fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
const near = (a, b, eps = 1e-9) => Math.abs(a - b) <= eps

const ME = 'did:plc:me'
const THEM = 'did:plc:them'
const run = (did, extra = {}) => ({
  uri: `at://${did}/app.ethogram.number/3krun`,
  value: { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, ...extra },
})

group('every dimension: base, scale, both systems, pins and counterparts are units of it', () => {
  for (const id of U.DIMENSION_ORDER) {
    const d = U.DIMENSIONS[id]
    ok(d && d.id === id, `${id} is listed`)
    ok(Number.isInteger(d.scale) && d.scale >= 0 && d.scale <= 6, `${id} scale fits the lexicon (0..6)`)
    ok(d.units.includes(d.metric) && d.units.includes(d.imperial), `${id} offers both systems' units`)
    ok(U.UNITS[d.metric].system === 'metric' && U.UNITS[d.imperial].system === 'imperial', `${id} defaults sit in their systems`)
    for (const u of d.units) {
      ok(!!U.UNITS[u], `${id}: ${u} is a unit`)
      const c = d.counterpart[u]
      ok(c && d.units.includes(c), `${id}: ${u} has a counterpart in the dimension`)
      ok(U.UNITS[c].system !== U.UNITS[u].system, `${id}: ${u}'s counterpart ${c} is in the other system`)
      ok(U.UNITS[u].family === U.UNITS[c].family, `${id}: ${u} and ${c} are one family`)
    }
    ok(!/—/.test(d.label), `${id} label has no em dash`)
  }
  ok(Object.keys(U.DIMENSIONS).length === U.DIMENSION_ORDER.length, 'the order lists every dimension')
})

group('conversions round-trip and match the definitions', () => {
  ok(near(U.toBase(1, 'mi'), 1609.344), '1 mi = 1609.344 m')
  ok(near(U.toBase(1, 'lb'), 453.59237), '1 lb = 453.59237 g')
  ok(near(U.toDisplay(100, '°C'), 100), '°C is the base')
  ok(near(U.toDisplay(100, '°F'), 212), '100 °C = 212 °F')
  ok(near(U.toBase(32, '°F'), 0), '32 °F = 0 °C')
  ok(near(U.toDisplay(10, 'km/h'), 36, 1e-9), '10 m/s = 36 km/h')
  for (const id of Object.keys(U.UNITS)) {
    for (const x of [0, 1, 3.1, 26.2, 1650, -40]) {
      ok(near(U.toDisplay(U.toBase(x, id), id), x, 1e-9), `${id}: ${x} round-trips`)
    }
  }
  ok(U.toDisplay(5, 'furlong') === null && U.toBase('x', 'km') === null, 'an unknown unit or a non-number is null')
})

group('stored integers: typed in the reader’s unit, read back the same at its places', () => {
  const m = U.measureOf(run(ME))
  ok(m && m.dimension === 'distance' && m.base === 'm' && m.scale === 3, 'a distance measure stores metres at scale 3')
  // A typed figure in each unit of each dimension reads back unchanged at the unit's places.
  for (const id of U.DIMENSION_ORDER) {
    const meas = U.measureOfSpec({ dimension: id })
    for (const unit of U.DIMENSIONS[id].units) {
      const d = U.decimalsFor(unit)
      // Figures someone can type at the unit's places.
      for (const typed of [0.5, 3.1, 25, 26.2, 98.6, 1650, 180.4].map((x) => Number(x.toFixed(d)))) {
        const stored = U.displayToStored(typed, meas, { unit })
        ok(Number.isInteger(stored), `${id}/${unit}: ${typed} stores as an integer`)
        const back = U.storedToDisplay(stored, meas, { unit })
        ok(back.toFixed(d) === typed.toFixed(d), `${id}/${unit}: ${typed} reads back as ${typed.toFixed(d)} (got ${back})`)
      }
    }
  }
  ok(U.displayToStored(5.23, m, { unit: 'km' }) === 5230000, '5.23 km is 5,230,000 mm at scale 3')
  ok(U.formatStoredMeasure(5230000, m, { unit: 'km' }) === '5.23 km', 'and prints as 5.23 km')
  ok(U.formatStoredMeasure(5230000, m, { unit: 'mi' }) === '3.25 mi', 'or 3.25 mi')
})

group('whose units (D-25): the viewer’s system; the owner’s pin for the owner only', () => {
  U.setUnitsViewer({ system: 'imperial', did: ME })
  const mine = U.measureOf(run(ME))
  const theirs = U.measureOf(run(THEM))
  ok(U.displayUnit(mine) === 'mi' && U.displayUnit(theirs) === 'mi', 'imperial reads miles, mine or theirs')
  U.setUnitsViewer({ system: 'metric' })
  ok(U.displayUnit(mine) === 'km', 'metric reads km')
  // A swimmer's pin.
  const pool = U.measureOf(run(THEM, { unitOverride: 'yd' }))
  ok(U.displayUnit(pool) === 'm', "someone else's yards read as metres on metric")
  ok(U.displayUnit(pool, { system: 'imperial' }) === 'yd', '…and as yards on imperial')
  ok(U.displayUnit(pool, { owner: true }) === 'yd', 'the owner reads their own pin whatever their system')
  const myPool = U.measureOf(run(ME, { unitOverride: 'yd' }))
  ok(U.displayUnit(myPool) === 'yd', 'ownership comes from the uri’s DID by default')
  const bogus = U.measureOf(run(ME, { unitOverride: 'kg' }))
  ok(bogus.override === null && U.displayUnit(bogus) === 'km', 'a pin from another dimension is ignored')
  ok(U.measureOf({ value: { name: 'Water', unit: 'glasses', scale: 0 } }) === null, 'a free-text unit has no measure')
  ok(U.measureOf({ value: { dimension: 'parsecs', unit: 'pc' } }) === null, 'an unknown dimension has no measure')
  U.setUnitsViewer({ system: null, did: null })
})

group('whose units in a space: the record’s author is its owner, not the space’s', () => {
  const v = { inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, unitOverride: 'yd' }
  const g = buildSpaceUri('did:plc:alex', 'app.ethogram.group', '3abc')
  const personal = buildSpaceUri('did:plc:mira', 'app.ethogram.personal', 'self')
  const uri = buildSpaceRecordUri(g, 'did:plc:mira', 'app.ethogram.number', 'r1')
  ok(U.measureOf({ uri, value: v }).ownerDid === 'did:plc:mira', 'a group space record’s owner is its author')
  ok(U.measureOf({ uri: buildSpaceRecordUri(personal, 'did:plc:mira', 'app.ethogram.number', 'r1'), value: v }).ownerDid === 'did:plc:mira', 'and a personal space record’s')
  ok(U.measureOf({ uri: g, value: v }).ownerDid === null, 'a bare space uri names no owner')
  U.setUnitsViewer({ system: 'metric', did: 'did:plc:mira' })
  ok(F.figureUnit({ uri, value: v }) === 'yd', 'the author reads their pin')
  U.setUnitsViewer({ system: 'metric', did: 'did:plc:alex' })
  ok(F.figureUnit({ uri, value: v }) === 'm', 'the space’s creator, on metric, reads metres')
  U.setUnitsViewer({ system: null, did: null })
})

group('form columns and rollups carry their own measure', () => {
  const t = {
    uri: `at://${ME}/app.ethogram.dataset/3kx`,
    value: {
      fields: [
        { key: 'exercise', type: 'text' },
        { key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb' },
        { key: 'reps', type: 'number', unit: 'reps', scale: 0 },
      ],
      rollups: [{ key: 'volume', expr: 'reps * weight', dimension: 'mass' }],
    },
  }
  const w = U.measureOf(t, 'weight')
  ok(w && w.dimension === 'mass' && w.override === 'lb' && w.ownerDid === ME, 'a column’s measure and its pin')
  ok(U.measureOf(t, 'reps') === null, 'a free-text column has none')
  ok(U.measureOf(t, 'nope') === null, 'a missing column has none')
  const v = U.measureOf(t, { rollup: 'volume' })
  ok(v && v.dimension === 'mass', 'a rollup can carry a dimension')
})

group('printing: places, grouping, trimming, bare', () => {
  const m = U.measureOfSpec({ dimension: 'distance' })
  ok(U.formatMeasure(42195, m, { unit: 'km' }) === '42.20 km', 'a marathon in km')
  ok(U.formatMeasure(42195, m, { unit: 'mi' }) === '26.22 mi', 'and in miles')
  ok(U.formatMeasure(100000, m, { unit: 'km', trim: true }) === '100 km', 'a target trims its zeros')
  ok(U.formatMeasure(1508.76, m, { unit: 'yd' }) === '1,650 yd', 'yards group thousands')
  ok(U.formatMeasure(5000, m, { unit: 'km', bare: true }) === '5.00', 'bare drops the unit')
  ok(U.formatMeasure(null, m) === '' && U.formatMeasure(NaN, m) === '', 'nothing prints nothing')
  ok(U.formatMeasure(-0.0001, U.measureOfSpec({ dimension: 'temperature' }), { unit: '°C' }) === '0.0 °C', 'no negative zero')
  const kg = U.measureOfSpec({ dimension: 'mass' })
  ok(U.formatMeasure(82400, kg, { unit: 'kg' }) === '82.4 kg', 'body weight in kg')
  ok(U.formatMeasure(82400, kg, { unit: 'lb' }) === '181.7 lb', 'and in lb')
})

group('pace and speed are worked out, per km or per mile', () => {
  ok(U.formatPace(1650, 5000, { system: 'metric' }) === '5:30 /km', '27:30 for 5 km is 5:30 /km')
  ok(U.formatPace(1650, 5000, { system: 'imperial' }) === '8:51 /mi', '…and 8:51 /mi')
  ok(U.formatPace(3 * 3600 + 30, 42195, { system: 'metric', bare: true }) === '4:17', 'bare drops the per')
  ok(U.formatPace(7200, 1000, { system: 'metric' }) === '2:00:00 /km', 'an hour-plus pace shows hours')
  ok(U.formatPace(0, 5000) === '' && U.formatPace(100, 0) === '', 'no time or no distance, no pace')
  ok(U.formatSpeed(3600, 30000, { system: 'metric' }) === '30.0 km/h', 'a 30 km hour is 30.0 km/h')
  ok(U.formatSpeed(3600, 30000, { system: 'imperial' }) === '18.6 mph', '…and 18.6 mph')
})

group('pace per a workout’s distance (P8.5): per 100 m, 100 yd or 500 m with a count', () => {
  ok(U.formatPace(112, 100, { per: 'm', count: 100 }) === '1:52 /100 m', 'a swim: 1:52 /100 m')
  ok(U.formatPace(112, 100, { per: 'yd', count: 100 }) === '1:42 /100 yd', '…and 1:42 /100 yd')
  ok(U.formatPace(125, 500, { per: 'm', count: 500 }) === '2:05 /500 m', 'a row: 2:05 /500 m')
  ok(U.formatPace(125, 500, { per: 'm', count: 500, bare: true }) === '2:05', 'bare drops the per')
  ok(U.formatPace(1650, 5000, { system: 'metric', count: 1 }) === '5:30 /km' && U.formatPace(1650, 5000, { system: 'imperial', per: 'mi' }) === '8:51 /mi', 'a count of 1 (or none) reads as before')
  ok(U.formatPace(1650, 5000, { system: 'metric', per: 'furlong' }) === '5:30 /km', 'an unknown per falls back to the system’s')
  ok(U.formatPace(1650, 5000, { system: 'metric', count: 0 }) === '5:30 /km' && U.formatPace(1650, 5000, { system: 'metric', count: 'x' }) === '5:30 /km', 'a count that isn’t one is 1')
})

group('a workout’s distance (D-28): a swim or a row in metres or yards for every viewer, trimmed', () => {
  const work = (did, sport, extra = {}, mode = 'workout') => ({
    uri: `at://${did}/app.ethogram.dataset/3kw`,
    value: {
      ...(mode ? { entryMode: mode } : {}),
      sport,
      fields: [
        { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3, ...extra },
        { key: 'elevation', label: 'Elevation gain', type: 'number', dimension: 'elevation', unit: 'm', scale: 3 },
        { key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 },
      ],
    },
  })
  ok(JSON.stringify(U.SPORT_DISTANCE_UNITS) === JSON.stringify({ swim: { metric: 'm', imperial: 'yd' }, row: { metric: 'm', imperial: 'yd' } }) && Object.isFrozen(U.SPORT_DISTANCE_UNITS), 'the table: a swim and a row read metres or yards')
  for (const sport of ['swim', 'row']) {
    const theirs = U.measureOf(work(THEM, sport), 'distance')
    const mine = U.measureOf(work(ME, sport), 'distance')
    ok(JSON.stringify(theirs.reads) === JSON.stringify({ metric: 'm', imperial: 'yd' }) && theirs.trim === true, `${sport}: the column says how it reads`)
    ok(U.displayUnit(theirs, { system: 'metric' }) === 'm' && U.displayUnit(theirs, { system: 'imperial' }) === 'yd', `${sport}: metres on metric, yards on imperial, for others`)
    ok(U.displayUnit(mine, { system: 'metric', owner: true }) === 'm' && U.displayUnit(mine, { system: 'imperial', owner: true }) === 'yd', `${sport}: and for the owner`)
    const pinned = U.measureOf(work(ME, sport, { unitOverride: 'km' }), 'distance')
    ok(U.displayUnit(pinned, { system: 'imperial', owner: true }) === 'km', `${sport}: the owner’s pin still wins for the owner (D-25)`)
    ok(U.displayUnit(pinned, { system: 'imperial', owner: false }) === 'mi' && U.displayUnit(pinned, { system: 'metric', owner: false }) === 'km', `${sport}: others read the pin’s counterpart`)
    ok(U.formatStoredMeasure(1500000, theirs, { system: 'metric' }) === '1,500 m' && U.formatStoredMeasure(1500000, theirs, { system: 'imperial' }) === '1,640 yd', `${sport}: 1,500 m reads 1,640 yd`)
    ok(U.displayToStored(1500, theirs, { system: 'metric' }) === 1500000 && U.displayToStored(1640, theirs, { system: 'imperial' }) === 1499616, `${sport}: typed in the unit it reads`)
    ok(F.figureUnit(work(THEM, sport), { field: 'distance', system: 'imperial' }) === 'yd' && F.figureDecimals(work(THEM, sport), { field: 'distance', system: 'metric' }) === 0, `${sport}: the figures adapter follows`)
  }
  for (const sport of ['run', 'ride', 'walk', 'hike', undefined, 'kayak']) {
    const m = U.measureOf(work(THEM, sport), 'distance')
    ok(!('reads' in m) && m.trim === true, `${sport ?? 'no sport'}: no reads of its own, trimmed`)
    ok(U.displayUnit(m, { system: 'metric' }) === 'km' && U.displayUnit(m, { system: 'imperial' }) === 'mi', `${sport ?? 'no sport'}: km or mi`)
  }
  const run = U.measureOf(work(THEM, 'run'), 'distance')
  ok(U.formatStoredMeasure(10200000, run, { system: 'metric' }) === '10.2 km' && U.formatStoredMeasure(10000000, run, { system: 'metric' }) === '10 km', 'a workout’s distance drops trailing zeros')
  ok(U.formatStoredMeasure(10250000, run, { system: 'metric' }) === '10.25 km' && U.formatStoredMeasure(10200000, run, { system: 'metric', trim: false }) === '10.20 km', 'keeps its places, and opts.trim still decides')
  ok(F.displayNumberText(work(THEM, 'run'), 27.5, { field: 'distance', system: 'metric' }) === '27.5' && F.displayNumberText(work(THEM, 'run'), 27.5, { field: 'distance', system: 'metric', trim: false }) === '27.50', 'displayNumberText trims it too')
  // Nothing else moves: elevation, a plain form's distance, a game, an amount.
  const elev = U.measureOf(work(THEM, 'swim'), 'elevation')
  ok(JSON.stringify(elev) === JSON.stringify(U.measureOfSpec({ dimension: 'elevation' }, THEM)), 'a workout’s elevation is an ordinary measure')
  ok(U.measureOf(work(THEM, 'swim'), 'moving') === null, 'its moving time measures nothing')
  for (const mode of ['generic', null, 'cricket']) {
    const m = U.measureOf(work(THEM, 'swim', {}, mode), 'distance')
    ok(JSON.stringify(m) === JSON.stringify(U.measureOfSpec({ dimension: 'distance' }, THEM)), `a form with entryMode ${mode ?? '(none)'}: the distance measure is what it was`)
    ok(U.formatStoredMeasure(10200000, m, { system: 'metric' }) === '10.20 km', `entryMode ${mode ?? '(none)'}: still prints its places`)
  }
  const swimAmount = { uri: `at://${THEM}/app.ethogram.number/3ka`, value: { entryMode: 'workout', sport: 'swim', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 } }
  ok(JSON.stringify(U.measureOf(swimAmount)) === JSON.stringify(U.measureOfSpec({ dimension: 'distance' }, THEM)), 'a tracker-level measure never reads a sport')
})

group('the device default and the account choice', () => {
  ok(U.defaultSystem('en-US') === 'imperial', 'en-US is imperial')
  ok(U.defaultSystem('en-GB') === 'metric', 'en-GB is metric')
  ok(U.defaultSystem('fr-FR') === 'metric', 'fr-FR is metric')
  ok(U.defaultSystem('es-US') === 'imperial', 'es-US is imperial')
  ok(U.defaultSystem('my-MM') === 'imperial', 'Myanmar is imperial')
  ok(U.defaultSystem('') === 'metric' && U.defaultSystem('nonsense!!') === 'metric', 'an unreadable locale is metric')
  ok(U.resolveSystem('metric', 'en-US') === 'metric', 'the account’s choice wins')
  ok(U.resolveSystem(undefined, 'en-US') === 'imperial', 'absent, the locale decides')
  ok(U.resolveSystem('furlongs', 'en-GB') === 'metric', 'a bad choice falls back to the locale')
  U.setUnitsViewer({ system: 'imperial' })
  ok(U.viewerSystem() === 'imperial', 'the viewer’s system is the one set')
  U.setUnitsViewer({ system: null })
  ok(U.SYSTEMS.includes(U.viewerSystem()), 'unset, it is the device’s')
})

group('record fields: base unit and scale, a pin only when it differs from the owner’s system', () => {
  const metric = U.measureFields('distance', 'km', 'metric')
  ok(metric.dimension === 'distance' && metric.unit === 'm' && metric.scale === 3 && !('unitOverride' in metric), 'km on metric needs no pin')
  ok(U.measureFields('distance', 'mi', 'metric').unitOverride === 'mi', 'mi on metric is pinned')
  ok(U.measureFields('distance', 'mi', 'imperial').unitOverride === undefined, 'mi on imperial is not')
  ok(U.measureFields('distance', 'yd', 'imperial').unitOverride === 'yd', 'yards are always a pin')
  ok(U.measureFields('distance', 'kg', 'metric').unitOverride === undefined, 'a pin from another dimension is dropped')
  ok(U.measureFields('nope') === null, 'an unknown dimension writes nothing')
  ok(U.pickedUnit({ dimension: 'distance' }, 'imperial') === 'mi', 'unpinned, the owner sees their system’s unit picked')
  ok(U.pickedUnit({ dimension: 'distance', unitOverride: 'yd' }, 'metric') === 'yd', 'pinned, the pin')
  ok(U.unitsForDimension('mass').join() === 'kg,lb,g,oz', 'mass pins in picker order')
})

group('how precise (D-54): the owner’s places, for the unit they were chosen in and no other', () => {
  for (const id of U.DIMENSION_ORDER) {
    const d = U.DIMENSIONS[id]
    for (const u of d.units) {
      const offered = U.placesOffered(u, id)
      ok(offered[0] === 0 && offered.length >= 2 && offered.includes(U.decimalsFor(u)), `${u} (${id}): whole is offered, and its own places (${offered})`)
      // Never finer than one stored step: a figure typed at the places reads back as typed.
      for (const places of offered) {
        const m = U.measureOfSpec({ dimension: id, precision: U.precisionFor(u, places, id) })
        ok(U.decimalsOf(m, u) === places, `${u} (${id}) reads at the ${places} places chosen`)
        let back = true
        for (let n = 1; n < 400; n++) {
          const typed = Number((n * 10 ** -places).toFixed(places))
          if (Number(U.storedToDisplay(U.displayToStored(typed, m, { unit: u }), m, { unit: u }).toFixed(places)) !== typed) back = false
        }
        ok(back, `${u} (${id}) at ${places}: what is typed is what is read`)
      }
    }
  }
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
  ok(same(U.precisionFor('fl oz', 0, 'volume'), { unit: 'fl oz', places: 0 }), 'whole fl oz is written')
  ok(U.precisionFor('fl oz', 1, 'volume') === null && U.precisionFor('ml', 0, 'volume') === null, 'a unit’s own places are never written')
  for (const bad of [null, 0, 'fl oz', [], {}, { unit: 'fl oz' }, { unit: 'km', places: 0 }, { unit: 'fl oz', places: 3 }, { unit: 'fl oz', places: -1 }, { unit: 'fl oz', places: 0.5 }, { unit: 'fl oz', places: '0' }, { unit: 'ml', places: 2 }, { unit: 'furlong', places: 0 }]) {
    ok(U.cleanPrecision(bad, 'volume') === null, `${JSON.stringify(bad)} says nothing about a volume`)
    ok(U.decimalsOf(U.measureOfSpec({ dimension: 'volume', precision: bad }), 'fl oz') === 1, `and ${JSON.stringify(bad)} in a record changes nothing`)
  }
  ok(same(U.cleanPrecision({ unit: 'fl oz', places: 0, more: 1 }, 'volume'), { unit: 'fl oz', places: 0 }), 'only the two keys are kept')

  const water = { uri: `at://${ME}/app.ethogram.number/3kwater`, value: { name: 'Water', inputMethod: 'value', dimension: 'volume', unit: 'ml', scale: 1, precision: { unit: 'fl oz', places: 0 } } }
  const plain = { ...water, value: { ...water.value, precision: undefined } }
  try {
    U.setUnitsViewer({ system: 'imperial', did: ME })
    ok(F.measuredFigureStored(water, 3697) === '13 fl oz' && F.measuredFigureStored(plain, 3697) === '12.5 fl oz', 'whole fl oz reads 13 where a tenth reads 12.5')
    const ride = (precision) => ({ uri: `at://${ME}/app.ethogram.number/3kride`, value: { ...run(ME).value, unitOverride: 'km', precision } })
    ok(F.figureDecimals(water) === 0 && F.figureStep(water) === 1, 'and steps by one')
    ok(F.figureStep(ride()) === 0.1 && F.figureStep(ride({ unit: 'km', places: 0 })) === 1 && F.figureStep(ride({ unit: 'km', places: 1 })) === 0.1, 'a step is never finer than what is kept: whole km step by one')
    ok(typedToStored(water, 12.4) === U.displayToStored(12, U.measureOf(water)) && typedToStored(plain, 12.4) === 3667, '12.4 typed is kept as 12, and as 12.4 where nothing was chosen')
    ok(typedToStored(water, 13, { seeds: [{ stored: 3697 }] }) === 3697, 'a figure already logged, left as it reads, is kept exactly as it was')
    ok(typedPlaces(water) === 0 && typedPlaces(plain) === null && typedInputMode(water) === 'numeric' && typedInputMode(plain) === 'decimal', 'whole figures take the number pad')
    ok(typedPlaces({ value: { inputMethod: 'value', unit: 'kg', scale: 0 } }) === 0 && typedPlaces({ value: { inputMethod: 'value', unit: 'kg', scale: 2 } }) === 2, 'a typed unit’s places are its scale’s')
    U.setUnitsViewer({ system: 'imperial', did: THEM })
    ok(F.measuredFigureStored(water, 3697) === '13 fl oz', 'someone else who reads fl oz reads it as its owner does')
    U.setUnitsViewer({ system: 'metric', did: THEM })
    ok(F.measuredFigureStored(water, 3697) === '370 ml' && F.figureStep(water) === F.figureStep(plain), 'someone who reads ml is as they were')
    const litres = { ...water, value: { ...water.value, unitOverride: 'L', precision: { unit: 'L', places: 1 } } }
    U.setUnitsViewer({ system: 'metric', did: ME })
    ok(F.measuredFigureStored(litres, 3697) === '0.4 L', 'a pin’s places for the owner')
    U.setUnitsViewer({ system: 'metric', did: THEM })
    ok(F.measuredFigureStored(litres, 3697) === '0.4 L', 'and for a reader who reads that unit too')
    U.setUnitsViewer({ system: 'imperial', did: THEM })
    ok(F.measuredFigureStored(litres, 3697) === F.measuredFigureStored(plain, 3697), 'not for one who never sees it')
    // A form's column, and a total worked out from it.
    const lift = { uri: `at://${ME}/app.ethogram.dataset/3klift`, value: { inputMethod: 'form', fields: [{ key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, precision: { unit: 'kg', places: 0 } }, { key: 'reps', type: 'number', scale: 0 }], rollups: [{ key: 'volume', expr: 'reps * weight', dimension: 'mass' }] } }
    U.setUnitsViewer({ system: 'metric', did: ME })
    ok(F.measuredFigureStored(lift, 825000, { field: 'weight' }) === '83 kg' && typedPlaces(lift, { field: 'weight' }) === 0, 'a column reads and types at its places')
    ok(F.measuredFigureStored(lift, 825000, { field: { rollup: 'volume' } }) === '82.5 kg', 'a total keeps its unit’s own')
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
})

group('recognising a typed unit: offered, never applied', () => {
  const r = (t, h) => U.recogniseUnit(t, h)
  ok(r('km')?.dimension === 'distance' && r('Kilometres')?.unit === 'km', 'km and its words')
  ok(r('miles')?.unit === 'mi' && r('lbs')?.unit === 'lb' && r('kg')?.dimension === 'mass', 'miles, lbs, kg')
  ok(r('L')?.unit === 'L' && r('fl oz')?.unit === 'fl oz' && r('ml')?.dimension === 'volume', 'volumes')
  ok(r('m')?.dimension === 'distance' && r('m', 'elevation')?.dimension === 'elevation', 'm is distance unless hinted')
  ok(r('ft')?.dimension === 'elevation' && r('in')?.dimension === 'length', 'feet and inches')
  for (const t of ['glasses', '$', 'pages', 'min', 'hrs', 'steps', 'bpm', 'k', 'c', '']) ok(r(t) === null, `"${t}" is not converted`)
})


group('measureOf: only an amount or a number column measures, never a connection', () => {
  ok(U.measureOf({ value: { inputMethod: 'counter', dimension: 'distance' } }) === null, 'a counter never measures')
  ok(U.measureOf({ value: { inputMethod: 'rating', dimension: 'mass' } }) === null, 'a rating never measures')
  ok(U.measureOf({ value: { inputMethod: 'value', dimension: 'distance', connection: { collection: 'x.y.z' } } }) === null, 'a connected tracker keeps its source units')
  ok(!!U.measureOf({ value: { dimension: 'distance' } }), 'no input method (a draft or a spec) still measures')
  const t = { value: { fields: [{ key: 'd', type: 'duration', dimension: 'distance' }, { key: 'w', type: 'number', dimension: 'mass' }] } }
  ok(U.measureOf(t, 'd') === null && !!U.measureOf(t, 'w'), 'a duration column never measures; a number column does')
})

group('figures: the one adapter; free text untouched, measured converts', () => {
  U.setUnitsViewer({ system: 'imperial', did: ME })
  const water = { uri: `at://${ME}/app.ethogram.number/3kw`, value: { inputMethod: 'counter', unit: 'glasses', scale: 0 } }
  const sleep = { uri: `at://${ME}/app.ethogram.number/3ks`, value: { inputMethod: 'value', unit: 'hrs', scale: 1 } }
  ok(!F.isMeasured(water) && !F.isMeasured(sleep), 'free-text trackers are not measured')
  ok(F.figureUnit(sleep) === 'hrs' && F.recordScale(sleep) === 1 && F.figureDecimals(sleep) === 1, 'free text keeps its unit and scale')
  ok(F.recordToDisplay(sleep, 7.5) === 7.5 && F.displayToRecord(sleep, 7.5) === 7.5, 'free text: display is the record number')
  ok(F.displayToStoredNumber(sleep, 7.5) === 75 && F.storedToDisplayNumber(sleep, 75) === 7.5, 'free text: stored at its scale')
  ok(F.measuredFigure(sleep, 7.5) === null, 'free text: no measured figure (the caller keeps its own)')
  ok(F.figureStep(sleep) === 0.1, 'free text: a step of one place')

  const r = run(ME)
  ok(F.isMeasured(r) && F.recordScale(r) === 3, 'a measured tracker stores at its dimension’s scale')
  ok(F.figureUnit(r) === 'mi' && F.figureDecimals(r) === 2 && F.figureStep(r) === 0.1, 'imperial reads miles at two places, a tenth a nudge')
  const stored = F.displayToStoredNumber(r, 3.1)
  ok(stored === Math.round(3.1 * 1609.344 * 1000), '3.1 mi typed stores metres at scale 3')
  ok(F.storedToDisplayNumber(r, stored).toFixed(2) === '3.10', 'and reads back 3.10 mi')
  ok(F.measuredFigureStored(r, stored) === '3.10 mi', 'printed with its unit')
  ok(F.measuredFigure(r, 5000, { system: 'metric' }) === '5.00 km', 'a record number of 5000 m is 5.00 km on metric')
  ok(F.measuredFigure(r, 5000, { system: 'metric', trim: true }) === '5 km', 'trimmed for a target')
  ok(F.displayNumberText(r, 3.1) === '3.10' && F.displayNumberText(sleep, 7.5) === '7.5', 'bare display text at the reader’s places')
  ok(F.figureUnit(r, { system: 'metric' }) === 'km', 'an explicit system wins over the registry')

  const lift = { uri: `at://${THEM}/app.ethogram.dataset/3kl`, value: { fields: [{ key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb' }, { key: 'reps', type: 'number', unit: 'reps', scale: 0 }] } }
  U.setUnitsViewer({ system: 'metric', did: ME })
  ok(F.figureUnit(lift, { field: 'weight' }) === 'kg', "someone else's pounds read as kg on metric")
  ok(F.figureUnit(lift, { field: 'reps' }) === 'reps', 'a free-text column keeps its unit')
  ok(F.displayToStoredNumber(lift, 100, { field: 'weight' }) === 1000000, '100 kg typed stores 100,000 g at scale 1')
  U.setUnitsViewer({ system: null, did: null })
})

group('a quick pick: a name is kept, a figure written as text converts', () => {
  const r = run(ME)
  const sleep = { uri: `at://${ME}/app.ethogram.number/3ks`, value: { inputMethod: 'value', unit: 'hrs', scale: 1 } }
  ok(F.pickName(r, { label: '5 km', value: 5000000 }) === null, '"5 km" on a measured tracker is a figure: the caller prints it in the reader’s unit')
  ok(F.pickName(r, { label: '5k' }) === null && F.pickName(r, { label: '+2.5' }) === null && F.pickName(r, { label: ' 10 mi ' }) === null, '"5k", "+2.5" and "10 mi" are figures too')
  ok(F.pickName(r, { label: 'Short loop' }) === 'Short loop' && F.pickName(r, { label: '10 km loop' }) === '10 km loop', 'a name is never rewritten (D-25)')
  ok(F.pickName(r, { label: '' }) === null && F.pickName(r, {}) === null, 'no label: the figure')
  ok(F.pickName(sleep, { label: '8 hrs' }) === '8 hrs', 'free text keeps any label, as before')
})

// Seeded random numbers (mulberry32), the same on every run.
function random(seed) {
  let a = seed
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

group('a typed figure: grouped as its locale groups, else a comma is a decimal comma', () => {
  const reads = (locale, places, cases) => {
    for (const [text, n] of cases) ok(Object.is(typedNumber(text, { locale, places }), n), `${locale || 'no locale'}, ${places ?? 'any'} places: ${JSON.stringify(text)} is ${n}, not ${typedNumber(text, { locale, places })}`)
  }
  const same = [['1500', 1500], ['71.4', 71.4], ['7,5', 7.5], ['10,25', 10.25], ['0,500', 0.5], [' 12 ', 12], ['-4', -4], ['', 0], ['lots', NaN], ['1,2,3', NaN], ['1e400', Infinity]]
  for (const l of ['en-US', 'en-GB', 'de-DE', 'fr-FR', 'hi-IN', undefined]) reads(l, 1, same)
  for (const l of ['en-US', 'en-GB', 'hi-IN']) reads(l, 3, [['1,500', 1500], ['12,000', 12000], ['1,234.5', 1234.5], ['1,234,567', 1234567], ['-1,500', -1500], ['1,500.', 1500], ['1.500', 1.5]])
  reads('en-US', 0, [['12,34,567', NaN], ['01,500', 1.5], ['1,50', 1.5]])
  reads('hi-IN', 2, [['12,34,567', 1234567], ['12,34,567.25', 1234567.25], ['1,00,000', 100000]])
  // German: a comma is the decimal sign, a point the thousands where it can only be.
  reads('de-DE', 2, [['1,500', 1.5], ['1.500', 1500], ['12.000', 12000], ['1.234,5', 1234.5], ['1.234.567', 1234567], ['71.4', 71.4], ['0.500', 0.5]])
  for (const places of [3, 6, undefined]) reads('de-DE', places, [['1.500', 1.5], ['1.500,5', 1500.5], ['1.234.567', 1234567]])
  for (const space of [' ', '\u00a0', '\u202f', '\u2009']) reads('fr-FR', 2, [[`1${space}500`, 1500], [`1${space}234${space}567,5`, 1234567.5], [`12${space}000.5`, 12000.5]])
  reads('fr-FR', 2, [['1,500', 1.5]])
  reads('de-CH', 2, [["1'500.5", 1500.5], ['1’500', 1500]])
  reads('sv-SE', 0, [['\u22121 500', -1500]])
  reads('ar-EG', 2, [['١٬٥٠٠٫٥', 1500.5], ['٧٫٥', 7.5]])
  reads('mr-IN', 2, [['१,५००', 1500]])
  reads(undefined, 2, [['1,500', 1.5]])
  reads('not a locale', 2, [['1,500', 1.5]])
  ok(typedNumber(5.5) === 5.5 && typedNumber(null) === 0 && Number.isNaN(typedNumber(undefined)), 'what isn’t text is what Number() has it as')
  ok(typedDigits('1.250 km', { locale: 'de-DE', places: 0 }) === '1250' && typedDigits('1,5a', { places: 1 }) === '1,5' && typedDigits('٢٥', { locale: 'ar-EG' }) === '25', 'a stepper takes digits, and a sign where it has places')
})

group('a typed figure: what a field is filled with reads back, whoever reads it', () => {
  const next = random(17)
  const bad = []
  let n = 0
  for (const locale of ['en-US', 'en-GB', 'de-DE', 'fr-FR', 'hi-IN', 'de-CH', 'sv-SE', 'ar-EG']) {
    const printed = (v, places) => v.toLocaleString(locale, { maximumFractionDigits: places })
    for (let i = 0; i < 2000; i++) {
      const places = Math.floor(next() * 7)
      const v = Number(((next() < 0.2 ? -1 : 1) * next() * 10 ** Math.floor(next() * 8)).toFixed(places))
      const fills = [plainFigure(v, places), v.toFixed(places)]
      // And as the language writes it, but for the one text German has two ways ("1.500").
      if (!(locale === 'de-DE' && places >= 3 && /^-?\d+\.\d{3}$/.test(printed(v, places)))) fills.push(printed(v, places))
      if (/^(en|hi)/.test(locale)) fills.push(v.toLocaleString('en-US', { maximumFractionDigits: places }))
      for (const text of fills) {
        n++
        if (typedNumber(text, { locale, places }) !== v) bad.push(`${locale} ${places}: ${text} for ${v}`)
      }
    }
    for (const id of U.DIMENSION_ORDER) {
      for (const unit of U.DIMENSIONS[id].units) {
        const t = { uri: `at://${ME}/app.ethogram.number/3kd`, value: { inputMethod: 'value', dimension: id, unitOverride: unit } }
        U.setUnitsViewer({ did: ME })
        for (let i = 0; i < 40; i++) {
          const text = inputText(t, next() * 10 ** Math.floor(next() * 7))
          n++
          if (typedNumber(text, { locale, places: F.figureDecimals(t) }) !== Number(text)) bad.push(`${locale} ${unit}: ${text}`)
        }
      }
    }
  }
  U.setUnitsViewer({ did: null })
  ok(!bad.length, `${bad.length} of ${n} read as another number: ${bad.slice(0, 5).join('; ')}`)
})

group('every number field goes through utils/scale.js#typedNumber', () => {
  const root = new URL('../src/', import.meta.url)
  const own = readdirSync(root, { recursive: true })
    .filter((f) => /\.jsx?$/.test(f) && f !== 'utils/scale.js')
    .filter((f) => /\.replace\((?:',', ?'\.'|\/,\/g?, ?'\.')\)/.test(readFileSync(new URL(f, root), 'utf8')))
  ok(!own.length, `a decimal comma is read by hand in ${own.join(', ')}`)
  // A figure at more places than its control's own is filled in at its own:
  // read at fewer, German's "1.126" would be 1126.
  for (const [f, places] of [['ui/Stepper.jsx', /places = Math\.max\(decimals, decimalsOf\(plain\)\)/], ['ui/AmountInput.jsx', /setDraft\(seed \?\? current\.toFixed\(decimals\)\)[\s\S]* places: decimals \}/]])
    ok(places.test(readFileSync(new URL(f, root), 'utf8')), `${f}: what is typed is read at the places its field was filled with`)
})

group('the formatters format.js keeps write what toLocaleString does, and follow a device whose language or time zone changes', () => {
  // Each in a process of its own, in its language. `bad` is what differs.
  const code = `
    const F = await import('./src/utils/format.js')
    const D = await import('./src/utils/dates.js')
    const random = (seed) => () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647 }
    const next = random(41)
    const bad = []
    let n = 0
    const same = (got, want, what) => { n++; if (got !== want && bad.length < 8) bad.push(what + ': ' + got + ' for ' + want) }
    const figures = [0, -0, 1, -1, 0.0004, 999.9995, 1e21, NaN, Infinity]
    for (let i = 0; i < 1500; i++) figures.push((next() < 0.3 ? -1 : 1) * next() * 10 ** Math.floor(next() * 9))
    for (const v of figures) {
      same(F.formatNum(v), Number.isNaN(v) ? '0' : v.toLocaleString(undefined, { maximumFractionDigits: 3 }), 'formatNum ' + v)
      same(F.forOthers(() => F.formatNum(v)), Number.isNaN(v) ? '0' : v.toLocaleString('en-US', { maximumFractionDigits: 3 }), 'for others ' + v)
      for (const places of [0, 1, 2, 3]) for (const trim of [false, true]) for (const grouped of [false, true]) {
        const shown = Math.abs(v) < 0.5 / 10 ** places ? 0 : v
        const o = { minimumFractionDigits: trim ? 0 : places, maximumFractionDigits: places, useGrouping: grouped }
        same(F.formatPlaces(v, places, { trim, grouped }), shown.toLocaleString(undefined, o), 'places ' + v)
        same(F.forOthers(() => F.formatPlaces(v, places, { trim, grouped })), shown.toLocaleString('en-US', o), 'places for others ' + v)
      }
    }
    // A day in every zone, the device moving from one to the next: a day the clocks skip midnight, one the calendar skipped, and the years before zones were in whole minutes.
    const forms = [{ month: 'short', day: 'numeric' }, { month: 'short', year: '2-digit' }, { month: 'long', year: 'numeric' }, { weekday: 'long', day: 'numeric', month: 'long' }, { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }]
    const days = ['2026-12-31', '2027-01-01', '2026-03-29', '2011-12-30', '2011-12-31', '1937-06-30', '1899-12-31', '0099-02-01', 'not a day']
    for (let i = 0; i < 120; i++) days.push(D.dayKey(new Date(1900 + Math.floor(next() * 200), Math.floor(next() * 12), 1 + Math.floor(next() * 28), 12)))
    for (const zone of ['Europe/London', 'Pacific/Apia', 'America/Sao_Paulo', 'Asia/Tehran', 'Europe/Amsterdam', 'America/Los_Angeles', 'Asia/Kolkata', 'Pacific/Kiritimati', 'Europe/London']) {
      process.env.TZ = zone
      for (const day of days) for (const at of ['00:00:00', '23:59:59']) {
        const d = new Date(day + 'T' + at)
        for (const o of forms) same(F.dateInWords(d, o), d.toLocaleDateString(undefined, o), zone + ' ' + day + ' ' + at)
        same(F.dateInWords(d, forms[0], 'en-GB'), d.toLocaleDateString('en-GB', forms[0]), zone + ' in English ' + day)
      }
    }
    // The language changes under the app: a second later every figure and day is in the new one, typed ones too.
    const { NumberFormat, DateTimeFormat } = Intl
    const clock = Date.now
    const own = F.viewerLocale()
    let device = 'fr-FR'
    Intl.NumberFormat = function (l, o) { return new NumberFormat(l ?? device, o) }
    Intl.DateTimeFormat = function (l, o) { return new DateTimeFormat(l ?? device, o) }
    const day = new Date(2026, 9, 20)
    // Within that second a form of day never written before is already in the new language; it must not be what the old one reads once the device goes back.
    const at = clock() + 1500
    Date.now = () => at
    device = own
    F.formatNum(1)
    device = 'fr-FR'
    const unseen = { month: 'long' }
    F.dateInWords(day, unseen)
    device = own
    Date.now = () => at + 1500
    same(F.dateInWords(day, unseen), day.toLocaleDateString(own, unseen), 'a day after the language went back')
    device = 'fr-FR'
    Date.now = () => at + 3000
    same(F.viewerLocale(), 'fr-FR', 'the locale')
    same(F.formatNum(1234.5), (1234.5).toLocaleString('fr-FR'), 'a figure in the new language')
    same(F.formatFixed(1234.5, 1), '1234,5', 'a fixed figure in the new language')
    same(F.dateInWords(day, forms[3]), day.toLocaleDateString('fr-FR', forms[3]), 'a day in the new language')
    console.log(JSON.stringify({ n, bad }))
  `
  for (const l of ['en_US', 'de_DE', 'ar_EG', 'fa_IR', 'ja_JP']) {
    const r = spawnSync(process.execPath, ['--input-type=module', '-e', code], { cwd: fileURLToPath(new URL('..', import.meta.url)), env: { ...process.env, LC_ALL: `${l}.UTF-8` }, encoding: 'utf8', timeout: 60000 })
    ok(r.status === 0, `${l}: ${r.stderr || r.error}`)
    const { n, bad } = JSON.parse(r.stdout)
    ok(n > 30000 && !bad.length, `${l}: ${bad.length} or more of ${n} differ: ${bad.join('; ')}`)
  }
})

group('a reader’s figures are in the reader’s signs on every screen, and a post, a shared chart and a CSV read the same from everywhere', () => {
  // Each in a process of its own: a device's language is fixed when it starts.
  const code = `
    const { buildFixture, ARTBOARD_NOW, PREVIEW_DID } = await import('./scripts/preview/fixture.mjs')
    const [B, P, H, G, L, S, X, U, F, R, D, T, O, J, A] = await Promise.all(['boardTiles', 'trackerPage', 'homeModel', 'goalText', 'shareLog', 'shareBoard', 'exportData', 'units', 'format', 'figureHelpers', 'readings', 'goals', 'oneTap', 'groups', 'goalPace'].map((f) => import('./src/utils/' + f + '.js')))
    const now = new Date(ARTBOARD_NOW)
    const texts = (x) => (typeof x === 'string' ? [x] : x && typeof x === 'object' ? Object.entries(x).flatMap(([k, y]) => (k === 'entry' || k === 'tracker' ? [] : texts(y))) : [])
    const screens = [], others = []
    for (const variant of ['measured,metrics', 'workouts', 'dashboards']) {
      const { trackers, entriesByTracker, widgets } = buildFixture(PREVIEW_DID, now, { variant }).snapshot
      U.setUnitsViewer({ did: PREVIEW_DID, system: 'metric' })
      const ctx = { trackers, entriesByTracker }
      for (const t of trackers) {
        const e = entriesByTracker[t.uri] || []
        screens.push(...texts([B.tileModel(t, e, { now, ctx }), B.rowReading(t, e, { now, ctx }), P.heroModel(t, e, { now, ctx }), P.metricTiles(t, e, { now }), P.monthModel(t, e, now, now, { ctx }), P.historyItems(t, e, { now }), G.goalClause(t, { now }), G.specLine(t, { now })]))
        others.push(L.logShareFigure(t, e, { now }).valueText, X.trackerCsv(t, e))
      }
      screens.push(...texts([H.newWeekReadings({ ...ctx, now }), H.weekLedger({ ...ctx, now })]))
      for (const w of widgets || []) {
        const t = trackers.find((x) => x.uri === w.value.tracker)
        if (t) others.push(S.chartLine(w, t, entriesByTracker[t.uri] || [], now))
      }
    }
    const km = { uri: 'at://x/app.ethogram.number/a', value: { inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 } }
    const m = U.measureOfSpec(km.value)
    const some = [U.formatMeasure(5230, m), U.formatMeasure(1234560, m), U.formatMeasure(20000, m, { trim: true }), U.formatMeasure(-1, m), D.fmtReal(1500.25, 2), D.fmtShort(20, 1), F.formatCompact(1500), F.forOthers(() => U.formatMeasure(5230, m)), R.measuredChange(km, 1000, 1001).zero, R.measuredChange(km, 1000, 2000).zero, U.formatPace(3130, 10200, { system: 'metric' })]
    const run = { uri: 'at://x/app.ethogram.number/b', substrate: 'number', value: { name: 'Run', inputMethod: 'counter', unit: 'km', scale: 1, entry: { step: 0.5 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 205, cadence: { frequency: 'weekly' } } } }
    const pace = (behindBy) => A.paceShort({ pace: { state: 'behind', behindBy }, t: 5, whole: false, direction: 'increase', end: { day: '2026-12-31', value: 20.5, checkpoint: null } }, P.goalFigureWords(run), now)
    const week = (targetValue) => H.newWeekReadings({ trackers: [{ ...run, value: { ...run.value, goal: { ...run.value.goal, targetValue } } }], entriesByTracker: { [run.uri]: [{ value: { date: '2026-10-19', value: 50 } }] }, now: new Date('2026-10-19T08:00') })[0].value
    others.push(L.logShareFigure({ ...run, value: { ...run.value, unit: 'steps', scale: 0 } }, [], { valueScaled: 1250 }).valueText)
    const steps = [T.deriveGoalStatus(run, [{ value: { date: '2026-10-18', value: 141 } }], new Date('2026-10-18T20:20')).label, O.oneTapFor(run, []).label, J.joinedCount(1250), J.joinedCount(1000), pace(3.5), pace(0.01), week(200), week(205)]
    console.log(JSON.stringify({ screens, others, some, steps }))
  `
  const read = (l) => {
    const r = spawnSync(process.execPath, ['--input-type=module', '-e', code], { cwd: fileURLToPath(new URL('..', import.meta.url)), env: { ...process.env, LC_ALL: `${l}.UTF-8` }, encoding: 'utf8', timeout: 60000, maxBuffer: 1 << 26 })
    if (r.status !== 0) throw new Error(r.stderr || String(r.error))
    return JSON.parse(r.stdout)
  }
  const [en, de, ar] = ['en_US', 'de_DE', 'ar_EG'].map(read)
  const same = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: ${JSON.stringify(a)}`)
  same(en.some, ['5.23 km', '1,234.56 km', '20 km', '0.00 km', '1500.25', '20', '1.5k', '5.23 km', true, false, '5:07 /km'], 'English')
  same(de.some, ['5,23 km', '1.234,56 km', '20 km', '0,00 km', '1500,25', '20', '1,5k', '5.23 km', true, false, '5:07 /km'], 'German')
  same(ar.some, ['٥٫٢٣ km', '١٬٢٣٤٫٥٦ km', '٢٠ km', '٠٫٠٠ km', '١٥٠٠٫٢٥', '٢٠', '١٫٥k', '5.23 km', true, false, '5:07 /km'], 'Arabic')
  // A linked step's goal, a button's step, how many joined, behind the pace and by less than prints, a new week's line.
  const steps = [
    ['14.1 / 20.5 km', '+0.5', '1.3k', '1k', '3.5 km behind the pace', 'on pace', '5.0 of 20 km · last week 0.0', '5.0 of 20.5 km · last week 0.0'],
    ['14,1 / 20,5 km', '+0,5', '1,3k', '1k', '3,5 km behind the pace', 'on pace', '5,0 of 20 km · last week 0,0', '5,0 of 20,5 km · last week 0,0'],
    ['١٤٫١ / ٢٠٫٥ km', '+٠٫٥', '١٫٣k', '١k', '٣٫٥ km behind the pace', 'on pace', '٥٫٠ of ٢٠ km · last week ٠٫٠', '٥٫٠ of ٢٠٫٥ km · last week ٠٫٠'],
  ]
  same([en, de, ar].map((x) => x.steps), steps, 'a step')
  // A point before anything but three digits is a decimal one; a stamp ("T20:20:00.000Z") has three.
  const points = de.screens.filter((x) => /\d\.(?!\d{3}(?!\d))\d/.test(x))
  ok(de.screens.length > 5000 && de.screens.some((x) => /\d,\d/.test(x)) && !points.length, `${points.length} of ${de.screens.length} German texts have a decimal point: ${points.slice(0, 5).join('; ')}`)
  const latin = ar.screens.filter((x) => /[0-9][.,][0-9]/.test(x) && !/T\d\d:/.test(x))
  ok(!latin.length, `${latin.length} Arabic texts have an American figure: ${latin.slice(0, 5).join('; ')}`)
  // Numbers in those digits with no word between them are drawn from the right:
  // "51:50 · 5:08 /km" would read as 5:08 at 51:50 /km.
  const clocks = ar.screens.filter((x) => /[٠-٩]:[٠-٩]/.test(x))
  ok(ar.screens.some((x) => /[٠-٩] km · \d+:\d\d · \d+:\d\d \/km/.test(x)) && !clocks.length, `${clocks.length} Arabic clocks aren’t in 0 to 9: ${clocks.slice(0, 5).join('; ')}`)
  // A post, a chart shared and a CSV read the same wherever they are written.
  ok(['14.10 of 20 km', '71.4 kg', '1,250 steps'].every((x) => en.others.includes(x)), 'measured, free text and a thousand among them')
  for (const [from, x] of [['Germany', de], ['Egypt', ar]]) {
    const strays = x.others.filter((text, i) => text !== en.others[i])
    ok(x.others.length === en.others.length && !strays.length, `written for others, from ${from}: ${strays.slice(0, 5).join('; ')}`)
  }
})

// The units change under an open screen (the Units setting, set on another
// device) and every record stays the object it was: a memo that puts figures
// into words names who reads them, or it goes on in the old units. So with the
// Time format setting (D-61) and a memo that prints a time.
group('a memo that words figures or times is keyed on who reads them', () => {
  const WORDS = new Set(['checkinGroups', 'checkinRow', 'goalPlanSections', 'historyItems', 'homeCheckins', 'importCandidates', 'latestRoute', 'metricLines', 'metricTiles', 'newWeekReadings', 'nextCheckinSummary', 'rowReading', 'soFarToday', 'tileModel', 'todayTrackers', 'validateDraft', 'weekLedger'])
  const { parseSync, traverse } = createRequire(createRequire(import.meta.url).resolve('@vitejs/plugin-react'))('@babel/core')
  const memos = (code) => {
    const out = []
    traverse(parseSync(code, { sourceType: 'module', configFile: false, babelrc: false, parserOpts: { plugins: ['jsx'] } }), {
      CallExpression(at) {
        if (!at.get('callee').isIdentifier({ name: 'useMemo' })) return
        const called = []
        at.get('arguments.0').traverse({
          CallExpression(c) {
            if (WORDS.has(c.node.callee.name)) called.push(c.node.callee.name)
          },
        })
        if (called.length) out.push({ line: at.node.loc.start.line, called, keyed: (at.node.arguments[1]?.elements || []).some((d) => d.name === 'reader' || d.name === 'units') })
      },
    })
    return out
  }
  ok(memos('const a = useMemo(() => metricTiles(t, e), [t, e])').some((m) => !m.keyed) && memos('const a = useMemo(() => metricTiles(t, e), [t, e, reader])').every((m) => m.keyed), 'one without is seen')
  const src = new URL('../src/', import.meta.url)
  const files = ['hooks/', 'screens/', 'app/'].flatMap((d) => readdirSync(new URL(d, src), { recursive: true }).filter((f) => /\.jsx?$/.test(f)).map((f) => d + f))
  const found = files.flatMap((f) => {
    const code = readFileSync(new URL(f, src), 'utf8')
    return /useMemo/.test(code) ? memos(code).map((m) => ({ ...m, f })) : []
  })
  ok(found.length >= 8, `${found.length} memos word figures or times`)
  for (const m of found) ok(m.keyed, `src/${m.f}:${m.line} (${m.called.join(', ')}) is keyed on the reader (hooks/useReader.js) or the units`)
})

// The parity copies (CLAUDE.md Conventions): the MCP server's conversion
// table, the consumer's dimension set and sql/025's lists copy units.js.
group('parity: mcp/src/units.js, the consumer and sql/025 copy units.js', () => {
  const ids = Object.keys(U.DIMENSIONS).sort()
  ok(JSON.stringify(Object.keys(MCP.DIMENSIONS).sort()) === JSON.stringify(ids), 'the MCP server knows the same dimensions')
  for (const [id, d] of Object.entries(U.DIMENSIONS)) {
    const m = MCP.DIMENSIONS[id] || {}
    ok(JSON.stringify([m.label, m.base, m.scale, m.units]) === JSON.stringify([d.label, d.base, d.scale, d.units]), `MCP ${id}: the label, base, scale and units in order`)
  }
  const samples = [0, 1, 2.5, 3.1, 5, 21.0975, 42.195, 80, 98.6, 123.456, -40, 1e6]
  let same = true
  for (const id of Object.keys(U.UNITS)) for (const x of samples) if (MCP.toBaseIn(id, x) !== U.toBase(x, id)) same = false
  ok(same, 'every unit converts to its base exactly as the app does')
  let stored = true
  for (const [id, d] of Object.entries(U.DIMENSIONS)) {
    const am = U.measureOfSpec({ dimension: id })
    const mm = MCP.measureOfTracker({ dimension: id, inputMethod: 'value' })
    for (const u of d.units) for (const x of samples) if (MCP.toStoredIn(mm, x, u) !== U.displayToStored(x, am, { unit: u })) stored = false
  }
  ok(stored, 'and stores the same integer for every unit')
  for (const v of [{ dimension: 'distance' }, { dimension: 'distance', inputMethod: 'counter' }, { dimension: 'distance', connection: { collection: 'x' } }, { dimension: 'money' }, { unit: 'km' }]) {
    ok((MCP.measureOfTracker(v)?.dimension ?? null) === (U.measureOf(v)?.dimension ?? null), `MCP measures ${JSON.stringify(v)} as the app does`)
  }
  const reg = readFileSync(new URL('../jetstream-consumer/src/collections.js', import.meta.url), 'utf8')
  const set = reg.match(/const DIMENSIONS = new Set\((\[[^\]]*\])\)/)
  ok(!!set && JSON.stringify(JSON.parse(set[1].replace(/'/g, '"')).sort()) === JSON.stringify(ids), 'the consumer promotes the same dimensions')
  const sql = readFileSync(new URL('../sql/025_units.sql', import.meta.url), 'utf8')
  const lists = [...sql.matchAll(/IN \(('distance'[^)]*)\)/g)]
  ok(lists.length > 0 && lists.every((m) => JSON.stringify(m[1].replace(/'/g, '').split(/,\s*/).sort()) === JSON.stringify(ids)), `sql/025's dimension lists name the same ids (${lists.length})`)
})

console.log(`\n${checks - failures}/${checks} checks passed`)
if (failures) process.exit(1)

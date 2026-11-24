// F-readers (05 §4.2 step 3, §5.4, §5.16, §5.17; unit 2i): what the web's
// own spec.js, oneTap.js and agentInstructions.js answer, so their Swift
// ports are checked against the JS row by row.
//
//   js-readers-spec.json    spec.js: serializeSpec and specItems over records
//                           (05 §5.4's four, check-tracker-models' sixteen, and
//                           generated ones), specVerdict
//   js-readers-spec-parse.json  parseSpec over §5.4's texts, the round trips
//                           and generated texts
//   js-readers-onetap.json  oneTap.js: oneTapFor over §5.17's cases and
//                           generated trackers, entries, clocks and moments
//   js-readers-agent.json   agentInstructions.js: §5.16's documents (length,
//                           SHA-256 and, for one, the text), and the lists and
//                           table rows of generated tracker sets
//   js-readers-connectionform.json  connectionForm.js (§5.15): every export over
//                           generated collections, samples, connections, drafts,
//                           previews and settings, and the two exports of
//                           ConnectionFields.jsx it reads as text
//   js-readers-charts.json  charts.js (§5.10): the constants and words, and
//                           widgetModel, projectSeries, computeStat and
//                           goalLineOf over generated trackers, entries, widgets
//                           and moments; readings.js#fmtReal for ChartFormat
//
// Every generated case is drawn from a seeded generator (mulberry32), so a
// second run writes the same bytes, and the clock is pinned for oneTapFor
// (which reads it through metrics.todayValueScaled). A case the JS throws on
// (a record no writer makes: a list that is a number) is not drawn; the run
// stops if one is.
//
// How values are spelled: a key the JS left `undefined` is left out (so a
// parsed spec with no visibility line has no `visibility`), a moment is an
// ISO instant, and -0, which JSON cannot hold, is written 0 (a record
// cannot tell them apart either). No drawn text holds half a surrogate
// pair, which a Swift string cannot hold.
//
// The Swift suites that read these are SpecTests, OneTapTests,
// AgentInstructionsTests, ConnectionFormTests and ChartModelsTests
// (JSReadersFixture.swift).

import { createHash } from 'node:crypto'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')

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
  return { next, int, pick, chance: (p) => next() < p }
}

// A value from the list, or (one time in five) a key left out or a null.
const ABSENT = Symbol('absent')
const maybe = (r, list, p = 0.2) => (r.chance(p) ? r.pick([ABSENT, ABSENT, null]) : r.pick(list))
// An object from [key, value] pairs, the absent ones left out.
const obj = (pairs) => Object.fromEntries(pairs.filter(([, v]) => v !== ABSENT))

// -0 as 0, all the way down; undefined keys left out (JSON.stringify's own).
function clean(v) {
  if (typeof v === 'number') return Object.is(v, -0) ? 0 : v
  if (Array.isArray(v)) return v.map(clean)
  if (v && typeof v === 'object') {
    const out = {}
    for (const [k, x] of Object.entries(v)) if (x !== undefined) out[k] = clean(x)
    return out
  }
  return v
}

const ONCE = { times: 1, seed: 0 }
const LONE = /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/
const sha256 = (s) => createHash('sha256').update(s).digest('hex')

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which readers.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

// Runs the JS on one case: a throw stops the run, naming the case.
function run(fail, what, fn) {
  try {
    return fn()
  } catch (err) {
    return fail(`${what} threw (${err?.message || err}): the generator drew a case no writer makes`)
  }
}

/* ---- spec.js --------------------------------------------------------------- */

const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const METHODS = {
  number: ['toggle', 'counter', 'value', 'rating'],
  time: ['clock'],
  list: ['note', 'composer', 'choice'],
  dataset: ['form'],
  game: ['scorecard'],
  project: [],
}
const SPACE_SELF = `at://${DID}/space/${NS}.personal/self`
const SPACE_GROUP = `at://${DID}/space/${NS}.group/3kgrp7xyzab2c`

// §5.4's four records.
function specRecords() {
  const T = (substrate, rkey, value, space) => obj([
    ['substrate', substrate],
    ['uri', space ? `${space}/${DID}/${NS}.${substrate}/${rkey}` : `at://${DID}/${NS}.${substrate}/${rkey}`],
    ['space', space || ABSENT],
    ['value', value],
  ])
  return {
    run: T('number', 'run', {
      name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', visibility: 'public',
      presets: [{ label: 'Easy', value: 30, op: 'set' }, { value: 50, op: 'add' }], entry: { min: 0, max: 1000, step: 5 },
      goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, cadence: { frequency: 'weekly' } },
      share: { enabled: true, trigger: 'cadence', every: 3, includeStreak: false },
    }),
    strength: T('dataset', 'strength', {
      name: 'Strength', inputMethod: 'form', description: 'Lifts\nand more',
      fields: [
        { key: 'lift', label: 'Lift', type: 'text' },
        { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
        { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1, required: true },
        { key: 'feel', label: 'Feel', type: 'rating', min: 1, max: 10 },
        { key: 'where', label: 'Where', type: 'choice', vocabulary: ['Gym', 'Home'] },
      ],
      rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight' }],
      goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', targetValue: 1000 },
      engagement: 'mutuals',
    }),
    posts: T('number', 'posts', {
      name: 'Posts', inputMethod: 'counter', scale: 0,
      connection: {
        collection: 'app.bsky.feed.post', metric: 'distinct', field: 'langs', dateField: 'indexedAt',
        filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }, { path: 'reply', op: 'absent' }],
      },
    }, SPACE_SELF),
    reading: T('time', 'reading', {
      name: 'Reading', inputMethod: 'clock', categories: ['Fiction', 'Papers'],
      goal: { type: 'limit', targetValue: 8100, cadence: { frequency: 'daily' } },
    }),
  }
}

const NAMES = ['Run', '', 'Mood|B', 'A\nB', 'Café', 'Cafe\u0301', '😀 Walk', 'K\u212a', 'trailing\n', ' spaced ', 'Ünïcode', 'İstanbul']
const LABELS = ['brick', 'MOSS ', '#c0392b', '#888', 'grey', 'none', '', 'teal', 'Kraft', 'slate']

function randomGoal(r, substrate) {
  const type = r.pick(['streak', 'reach', 'reach', 'range', 'limit', 'zoom', ABSENT, null])
  const n = () => r.pick([0, 5, 30, 200, 8100, 36000, 3960, -50, 12345, 7, 1, 2.5, '9', null])
  return obj([
    ['type', type],
    ['basis', substrate === 'dataset' ? maybe(r, ['field', 'count', 'rollup', 'value']) : maybe(r, ['value', 'count'], 0.7)],
    ['key', maybe(r, ['weight', 'reps', 'volume', 'Missing', ''], 0.4)],
    ['targetValue', maybe(r, [n()])],
    ['min', maybe(r, [n()], 0.5)],
    ['max', maybe(r, [n()], 0.5)],
    ['aggregation', maybe(r, ['latest', 'sum', 'mean', ''], 0.5)],
    ['direction', maybe(r, ['increase', 'decrease', 'sideways'], 0.5)],
    ['startValue', maybe(r, [0, 3, 718, null], 0.6)],
    ['deadline', maybe(r, ['2026-10-30T23:00:00.000Z', '2026-03-29T00:00:00.000Z', '2026-10-31T10:00:00Z', 'soon', ''], 0.6)],
    ['period', maybe(r, ['day', 'week', 'month', 'rolling', ''], 0.5)],
    ['rollingWindowDays', maybe(r, [14, 0, 30], 0.7)],
    ['scope', maybe(r, ['current', 'overall'], 0.5)],
    ['cadence', maybe(r, [{ frequency: 'weekly', timesPerPeriod: 3, rate: 80 }, { frequency: 'daily' }, {}, { timesPerPeriod: 1, rate: 0 }, { frequency: '' }], 0.4)],
  ])
}

function randomField(r) {
  const type = maybe(r, ['number', 'text', 'choice', 'rating', 'duration', 'toggle', 'mystery'], 0.1)
  return obj([
    ['key', maybe(r, ['weight', 'reps', 'f1', ''], 0.1)],
    ['label', maybe(r, ['Weight', 'Reps', '', 'Note|s', 'Ünïcode'], 0.2)],
    ['type', type],
    ['unit', maybe(r, ['kg', '', 'min'], 0.5)],
    ['scale', maybe(r, [0, 1, 2, '3', 7], 0.4)],
    ['min', maybe(r, [0, 1, -3, null], 0.5)],
    ['max', maybe(r, [5, 10, null], 0.5)],
    ['vocabulary', maybe(r, [['Gym', 'Home'], [], ['a', null, 5]], 0.4)],
    ['required', maybe(r, [true, false, 1, ''], 0.5)],
  ])
}

function randomFilter(r) {
  return obj([
    ['path', maybe(r, ['embed.$type', 'reply', '', 'langs', 'a b'], 0.2)],
    ['op', maybe(r, ['eq', 'neq', 'contains', 'exists', 'absent', 'like', '', 5], 0.2)],
    ['equals', maybe(r, ['app.bsky.embed.external', '', 0, 'x y', true], 0.3)],
  ])
}

function randomRecord(r, i) {
  const substrate = r.pick(SUBSTRATES)
  const space = r.pick([ABSENT, ABSENT, ABSENT, SPACE_SELF, SPACE_GROUP, 'not a space uri', ''])
  const rkey = `g${i}`
  const value = obj([
    ['name', maybe(r, NAMES, 0.1)],
    ['description', maybe(r, ['Lifts\nand more', '  a \n\n b  ', 'one\r\ntwo', 'plain', '', 'x\u2028y', 'tab\t\n\tend'], 0.4)],
    ['inputMethod', maybe(r, [...METHODS[substrate], ...METHODS[substrate], 'hologram', 'timer', 'toggle'], 0.2)],
    ['unit', maybe(r, ['km', '', 'kg', 'steps'], 0.4)],
    ['color', maybe(r, [...LABELS, { value: { color: 'plum' } }, 123456], 0.3)],
    ['scale', maybe(r, [0, 1, 2, 3, 6, 7, '2', -1, 2.5], 0.4)],
    ['rating', maybe(r, [{ min: 0, max: 10 }, {}, { min: null }, { max: '7' }, 'x'], 0.6)],
    ['entry', maybe(r, [{ min: 0, max: 1000, step: 5 }, { step: '5' }, { min: null, max: 3 }, {}, { min: -25, step: 0.5 }, 'x'], 0.5)],
    ['presets', maybe(r, [
      [{ label: 'Easy', value: 30, op: 'set' }, { value: 50, op: 'add' }],
      [null, { value: null }, { label: '', value: '25' }, { value: 7, op: 'ADD' }, { label: 'Big|one', value: 12345 }],
      'ab', [],
    ], 0.5)],
    ['categories', maybe(r, [['Deep', 'Shallow'], [], 'ab', ['', null, 'x', 5]], 0.5)],
    ['vocabulary', maybe(r, [['Pasta', 'Curry'], [], 'é', ['a|b', '']], 0.5)],
    ['fields', maybe(r, [[randomField(r), randomField(r)], [randomField(r)], []], 0.4)],
    ['rollups', maybe(r, [[{ key: 'volume', label: 'Volume', expr: 'reps * weight' }, { key: 'k' }], [{ label: '', key: 'x', expr: '' }], 'ab'], 0.5)],
    ['goal', maybe(r, [randomGoal(r, substrate), randomGoal(r, substrate), {}], 0.2)],
    ['connection', maybe(r, [
      { collection: 'app.bsky.feed.post', metric: 'distinct', field: 'langs', dateField: 'indexedAt', filters: [randomFilter(r), randomFilter(r)] },
      {}, { collection: '' }, { collection: 'x.y.z', metric: 'sum' }, { collection: 'a.b.c', metric: '', field: '', filters: 'ab' },
    ], 0.5)],
    ['visibility', maybe(r, ['public', 'unlisted', 'PUBLIC'], 0.3)],
    ['engagement', maybe(r, ['mutuals', '', 'weird', 'everyone'], 0.4)],
    ['share', maybe(r, [
      { enabled: true, trigger: 'goal' }, { enabled: true, every: 3, includeStreak: false }, { enabled: false, every: 2 },
      { trigger: 'record' }, { enabled: 1, trigger: 'nope', every: '4' }, { enabled: true, every: 0.5 }, 'x', {},
    ], 0.4)],
  ])
  return obj([
    ['substrate', substrate],
    ['uri', space !== ABSENT && space.startsWith('at://') ? `${space}/${DID}/${NS}.${substrate}/${rkey}` : `at://${DID}/${NS}.${substrate}/${rkey}`],
    ['space', space],
    ['value', value],
  ])
}

// §5.4's parse texts, each as written there.
const GOALS_54 = [
  'reach 2.5 h', 'reach 5 m', 'reach 30s', 'range 7-9 h', 'reach 1h30', 'reach 8 mean', 'limit 3 weekly', 'streak weekly x3 80%',
  'reach count 10', 'range field weight 60-70', 'reach 5 by 2026-10-31', 'reach 5 by 2026-10-31T10:00:00Z', 'open', 'none', 'reach', 'limit daily',
]
const TEXTS_54 = [
  ...GOALS_54.map((g) => `substrate: number\ndecimals: 1\ncolumn: Weight - number kg (2 dp)\ngoal: ${g}`),
  'substrate: number\ngoal: reach 2h 15m per 14d overall from 3 down mean',
  'substrate: time\ngoal: reach 10 h sum per week',
  ...['min 1 · max 10 · step 0.5', 'min 1, max 2', 'MAX 4', 'min x'].map((b) => `substrate: number\ndecimals: 2\nbounds: ${b}`),
  ...['Weight: number kg', 'Weight', 'Mood — rating [0 – 10]', 'Kind – choice [a, b | c]', 'Time - duration min (1 dp)', 'Done - toggle required', 'A - number kg lbs', '!!! - text'].map((c) => `column: ${c}\ncolumn: ${c}`),
  ...['a.b is not x y', 'reply is empty', 'langs contains en', 'x exists', 'path value here', 'text is', ' is x', 'my isbn is x', 'this is x'].map((f) => `substrate: number\nconnection: a.b.c\nfilter: ${f}`),
  ...['off', 'on goal', 'every 400 logs', 'on streak, name only', 'just the name', 'weird'].map((s) => `substrate: number\nshare: ${s}`),
  'categories: a, b\nc\nchoices: x,y\nvocabulary: z\nsubstrate: list\nlabel: Grey\ncolour: moss\nengagement: default',
  'substrate: list\nlabel: plum\ncolour: moss',
  'substrate: list\ncolour: MOSS',
  'input: note\nrollup: Total = a + b\nrollup: = a\nrollup: bad\npreset: = 5\npreset: Big = +2.5',
  'nonsense\nwhat: ever\ninput: frob\nlabel: teal\ngoal: zoom 4\nrating: high\npreset: oops\nvisibility: secret\nconnection: notanid frob\ncolumn: X - wibble',
  '',
  'column: Weight - number kg (1 dp) required',
  'column: Weight — number kg',
  'input: value\ngoal: reach 5 by 2026-10-31',
  'input: value\ngoal: reach 5 by soon',
  'name: Run\nsubstrate: number\ninput: value\nunit: km',
  'name: Run\nsubstrate: number\ninput: value\nvisibility: unlisted',
  'name: x',
  'input: scorecard\nname: Darts',
  'name: Read\nsubstrate: time\ninput: clock\ncategory: Novel\ncategory: Novel\ncategory: ' + 'y'.repeat(60),
  // check-tracker-models' time goals that round-trip (1800, 3600, 3960, 8100, 36000 seconds).
  ...['30m', '1h', '1h 06m', '2h 15m', '10h'].map((d) => `name: T\nsubstrate: time\ngoal: reach ${d} sum per week`),
  // The JS quirks this port keeps.
  'substrate: number\ngoal: reach 10 hours',
  'input: constructor',
  'input: __proto__\nsubstrate: list',
  'input: toString',
  'input: timer',
  'share:',
  'decimals:\nscale: 3\nbounds: step 2',
  // A filter's words are found in the lowered text and the text is cut at
  // the same place: a capital İ lowers to two code units.
  ...['A IS NOT b', 'Path.X Contains Y', 'İs is x', 'İİ.a is b', 'K\u212a exists'].map((f) => `substrate: number\nconnection: a.b.c\nfilter: ${f}`),
]

// Pieces of generated spec texts.
const KEYS = ['name', 'about', 'description', 'substrate', 'input', 'unit', 'label', 'colour', 'color', 'decimals', 'scale', 'rating',
  'bounds', 'goal', 'visibility', 'engagement', 'share', 'connection', 'dates', 'column', 'columns', 'rollup', 'preset', 'filter',
  'category', 'categories', 'choice', 'choices', 'vocabulary', 'saved in', 'what']
const WS = [' ', ' ', ' ', '\t', '\u00a0', '\u3000', '\ufeff', '  ']
const VALUES = {
  name: NAMES.filter((n) => !n.includes('\n')),
  about: ['Lifts and more', '', 'x\u2028y', 'tab\tinside'],
  description: ['Desc', ''],
  substrate: ['number', 'time', 'list', 'dataset', 'game', 'project', 'NUMBER', 'List', 'frob', ''],
  input: ['toggle', 'counter', 'value', 'rating', 'clock', 'note', 'composer', 'choice', 'form', 'scorecard', 'timer', 'constructor', '__proto__', 'TOGGLE', 'frob', ''],
  unit: ['km', 'kg', '', 'steps'],
  label: ['brick', 'MOSS', 'plum', 'grey', 'gray', 'none', 'teal', '', 'Kraft', 'NONE', 'Teal', 'Navy Blue'],
  decimals: ['0', '1', '2.9', '-1', '7', 'x', '', '3', '1e1', '0x2', '.5'],
  rating: ['1-5', '0 – 10', '-3 to 3', '1 TO 5', 'high', '5-', '--1--2', '1-2-3', 'a-5-6', '99999999999999999999-1', '7 to9', '2\u3000-\u30008'],
  bounds: ['min 1 · max 10 · step 0.5', 'min 1, max 2', 'MAX 4', 'min x', 'max 4, min 1', 'step -0.25', 'min 1.2.3', 'min  2', 'min\t3', 'max 1e3', 'Step 0.125 · min 0', 'min 1,max 9', ''],
  visibility: ['public', 'unlisted', 'PUBLIC', 'secret', ''],
  engagement: ['everyone', 'followers', 'following', 'mutuals', 'nobody', 'default', 'DEFAULT', 'weird', ''],
  share: ['off', 'none', 'no', '', 'on goal', 'every 400 logs', 'every 0 logs', 'on streak, name only', 'just the name', 'weird', 'everyday 3',
    'cotton goal', 'every  12', 'ON RECORD', 'Every 5 logs, Name Only', 'on cadence every 2', 'onrecord'],
  connection: ['app.bsky.feed.post', 'app.bsky.feed.post unique langs', 'a.b.c sum value.x', 'notanid frob', 'app.bsky COUNT', 'A.B.C Distinct f', '1app.b.c', 'a.b.c count x y', ''],
  dates: ['indexedAt', 'createdAt', ''],
  column: ['Weight: number kg', 'Weight', 'Mood — rating [0 – 10]', 'Kind – choice [a, b | c]', 'Time - duration min (1 dp)', 'Done - toggle required',
    'A - number kg lbs', '!!! - text', 'X - wibble', 'a - b - c', 'Weight—number', 'Reps-number', 'Lift : text', '(2 dp) - number (3 dp)',
    'Score - rating [1-10] required', 'K - number (9 dp)', 'Notes - text [x]', 'Café - number', 'İstanbul - number', '', 'Pick - choice [] ',
    'Feel - rating [5 to 9]', 'Mixed - TEXT Required kg', 'W - number (2 DP) kg', 'Q - number ( 4  dp )', 'Br - choice [a] [b]', 'Sl - choice [a|b',
    'Tab\t-\tnumber', 'Num - number text', 'x\u2028y - number'],
  columns: ['Weight, Reps', 'A - text, B - number', ''],
  rollup: ['Total = a + b', '= a', 'bad', 'Volume = reps * weight', 'a=b=c', 'Ünïcode = x', '  = ', 'p\u2028q = r', 'x = y\u2028z', 'Sum = '],
  preset: ['= 5', 'Big = +2.5', 'Easy = 3', 'x = -1', 'a = b = 4', 'oops', 'p = +-2', 'q = 1.', 'r = .5', 'Half = 0.5', 's =\t7', 'x\u2028y = 5', 'Huge = 123456789012345678901', 'n = 2 '],
  filter: ['a.b is not x y', 'reply is empty', 'langs contains en', 'x exists', 'path value here', 'text is', ' is x', 'my isbn is x', 'this is x',
    'İs is x', 'A IS NOT b', 'is', 'only', 'a contains', 'p\tis\tq', 'x Is Empty y'],
  category: ['Deep', '', ' spaced ', 'a, b'],
  categories: ['a, b', 'x,,y', '', 'one'],
  choice: ['Pasta', '', 'a|b'],
  choices: ['x,y', 'z', ''],
  vocabulary: ['a, b, c', ''],
  'saved in': ['personal', 'group · abc'],
  what: ['ever'],
}
const GOAL_WORDS = {
  types: ['streak', 'reach', 'reach', 'range', 'limit', 'zoom', 'Reach', 'LIMIT'],
  bases: ['', '', '', 'value ', 'count ', 'field weight ', 'rollup volume ', 'FIELD Weight ', 'field ', 'Count '],
  numbers: ['5', '2.5', '-3', '0', '1e2', '0x10', '12', '7-9', '7 to 9', '7–9', '7—9', '60-70', '1.5-2.5', '99999999999999999999999'],
  durations: ['2h 15m', '10h', '10 hours', '1h30', '30s', '5 m', '5 min', '5mins', '2.5 h', '3 H', '45 M', '90S', '7-9 h', '8 mean', '8 sum',
    '1h 2m3s', '2h15', '1 h 30 min', 'x5h', '5hrs', '_5m', '5m_', '3 S', '4h 10mins'],
  extras: ['latest', 'sum', 'mean', 'down', 'up', 'decrease', 'increase', 'from 3', 'from x', 'by 2026-10-31', 'by 2026-02-30', 'by 2026-13-01',
    'by soon', 'by 2026-10-31T10:00:00Z', 'by Tomorrow', 'per day', 'per week', 'per month', 'per 14d', 'per 0d', 'per 400d', 'per fortnight',
    'overall', 'current', 'daily', 'weekly', 'monthly', 'yearly', 'x3', '×2', 'X4', 'x0', '80%', '150%', '0%', 'by', 'per', 'from'],
}

function randomGoalText(r) {
  if (r.chance(0.08)) return r.pick(['none', 'open', 'None.', 'OPEN today', 'nonesuch', 'opened', 'none_x', ''])
  const words = [r.pick(GOAL_WORDS.types)]
  let text = `${words[0]} ${r.pick(GOAL_WORDS.bases)}`
  const n = r.int(0, 4)
  for (let i = 0; i < n; i++) {
    text += r.pick([r.pick(GOAL_WORDS.numbers), r.pick(GOAL_WORDS.durations), r.pick(GOAL_WORDS.extras), r.pick(GOAL_WORDS.extras)])
    text += r.pick(WS)
  }
  return text
}

function randomSpecText(r) {
  const lines = []
  // Most texts say what kind of tracker they are, so the rest is read.
  if (r.chance(0.7)) {
    const [key, list] = r.pick([['substrate', SUBSTRATES], ['input', VALUES.input], ['substrate', VALUES.substrate]])
    lines.push(`${key}: ${r.pick(list)}`)
  }
  if (r.chance(0.5)) lines.push(`${r.pick(['decimals', 'scale', 'Decimals'])}: ${r.pick(VALUES.decimals)}`)
  if (r.chance(0.6)) lines.push(`goal: ${randomGoalText(r)}`)
  // A filter is read only beside a connection.
  if (r.chance(0.25)) {
    lines.push(`connection: ${r.pick(VALUES.connection.filter(Boolean))}`)
    for (let k = r.int(1, 3); k > 0; k--) lines.push(`filter: ${r.pick(VALUES.filter)}`)
  }
  const n = r.int(1, 8)
  for (let i = 0; i < n; i++) {
    const roll = r.next()
    if (roll < 0.05) {
      lines.push(r.pick(['nonsense', '# a comment', '', '   ', 'no colon here at all and it is long enough to be cut at forty code units']))
      continue
    }
    const key = r.pick(KEYS)
    let value = key === 'goal' ? randomGoalText(r) : r.pick(VALUES[key] || [''])
    const shown = r.chance(0.15) ? (r.chance(0.5) ? key.toUpperCase() : key[0].toUpperCase() + key.slice(1)) : key
    const pad = () => (r.chance(0.2) ? r.pick(WS) : '')
    lines.push(`${pad()}${shown}${pad()}:${r.chance(0.8) ? ' ' : ''}${value}${pad()}`)
  }
  return lines.join(r.chance(0.15) ? '\r\n' : '\n')
}

// Lines made for spec.js's regular expressions rather than for meaning: the
// units each one turns on (the separators, the classes' edges, whitespace
// runs, a pair, a capital İ), in any order, so Spec.swift's matcher is held
// to V8's backtracking, captures included.
const PATTERN_KEYS = ['column', 'column', 'preset', 'preset', 'rollup', 'rating', 'bounds', 'goal', 'goal', 'share', 'filter']
const PATTERN_UNITS = ['a', 'Kg', 'x', '_', 'é', 'İ', '😀', '=', '+', '-', '–', '—', ':', '[', ']', '(', ')', 'dp', 'DP', '0', '1', '25', '.',
  '-3', '2.5', 'to', 'TO', 'h', 'H', 'm', 'min', 'mins', 's', '|', ',', '·', 'number', 'rating', 'choice', 'duration', 'required',
  'step', 'max', 'MIN', 'every', 'on', 'goal', 'streak', 'reach', 'range', 'limit', 'field', 'count', 'rollup', 'none', 'is', 'not',
  'empty', ' ', ' ', ' ', '\t', '\u00a0', '\u3000', '\ufeff', '\u2028']
function randomPatternText(r) {
  const lines = [r.pick(['substrate: number', 'substrate: dataset', 'input: value', 'substrate: number\nconnection: a.b.c'])]
  for (let k = r.int(1, 3); k > 0; k--) {
    let value = ''
    for (let n = r.int(1, 9); n > 0; n--) value += r.chance(0.12) ? ' '.repeat(r.int(2, 24)) : r.pick(PATTERN_UNITS)
    lines.push(`${r.pick(PATTERN_KEYS)}: ${value}`)
  }
  return lines.join('\n')
}
// Descriptions for serializeSpec's `about:` line, whose runs of whitespace
// holding a line feed become one space.
const DESCRIPTION_UNITS = ['a', 'b', ' ', '  ', '\n', '\n', '\r\n', '\t', '\u00a0', '\u2028', '\u2029', '\u3000', '\ufeff', '\u0085', '\u200b', '😀', 'é']
function randomDescription(r) {
  let text = ''
  for (let n = r.int(1, 12); n > 0; n--) text += r.chance(0.1) ? ' '.repeat(r.int(2, 30)) : r.pick(DESCRIPTION_UNITS)
  return text
}

function specFixture(load, fail, { times, seed } = ONCE) {
  return (async () => {
    const S = await load('src/utils/spec.js')
    // `goalLine` is goalText.js's own, re-exported (goals.mjs has its rows).
    readsAll(fail, 'spec.js', S, ['goalLine', 'serializeSpec', 'specItems', 'parseSpec', 'specVerdict'])
    if (S.goalLine !== (await load('src/utils/goalText.js')).goalLine) fail('spec.js#goalLine is no longer goalText.js#goalLine')
    const models = await load('ios/Tools/models-fixture.mjs')
    const r = random(9101 + seed)

    const serialize = []
    // specItems is written for the named records and the first 30 drawn
    // ones: it only cuts serializeSpec's lines.
    const addRecord = (name, tracker, hint, withItems = true) => {
      const text = run(fail, `serializeSpec(${name})`, () => S.serializeSpec(tracker, hint))
      serialize.push(clean({ name, tracker, hint, text, items: withItems ? S.specItems(tracker, hint) : undefined }))
    }
    for (const [name, t] of Object.entries(specRecords())) addRecord(name, t)
    for (const t of models.trackers) addRecord(`models ${t.value.name}`, t)
    addRecord('run as a list', specRecords().run, 'list')
    for (let i = 0; i < 120 * times; i++) addRecord(`generated ${i}`, randomRecord(r, i), undefined, i < 30)
    // Drawn from a stream of their own, so the rows above stay as they were.
    const rp = random(9111 + seed)
    for (let i = 0; i < 40 * times; i++) {
      addRecord(`description ${i}`, { substrate: 'number', uri: `at://${DID}/${NS}.number/d${i}`, value: { name: 'D', description: randomDescription(rp) } }, undefined, false)
    }
    // A bare value and a substrate (no `value` key, no space).
    const bare = []
    for (const [name, t] of Object.entries(specRecords())) {
      bare.push(clean({ name, value: t.value, hint: t.substrate, text: S.serializeSpec(t.value, t.substrate) }))
      bare.push(clean({ name: `${name} without a hint`, value: t.value, text: S.serializeSpec(t.value) }))
    }

    const parse = []
    const addText = (name, text) => {
      if (LONE.test(text)) fail(`${name}: a text with half a surrogate pair`)
      const res = run(fail, `parseSpec(${name})`, () => S.parseSpec(text))
      parse.push(clean({ name, text, ok: res.ok, errors: res.errors, value: res.value }))
    }
    TEXTS_54.forEach((text, i) => addText(`5.4 #${i}`, text))
    // The round trips of the named records and of the first 40 drawn ones.
    const drawn = serialize.filter((x) => x.name.startsWith('generated'))
    for (const row of serialize.filter((x) => !drawn.includes(x)).concat(drawn.slice(0, 40))) addText(`round trip of ${row.name}`, row.text)
    for (let i = 0; i < 260 * times; i++) addText(`generated ${i}`, randomSpecText(r))
    for (let i = 0; i < 160 * times; i++) addText(`pattern ${i}`, randomPatternText(rp))

    const verdicts = [
      ['a: b\n# c\n\nd: e', ['x']], ['', []], ['   \n\t\n# only a comment', []], ['a: b\nc: d', ['x', 'y', 'z']],
      ['line\r\nline: two', ['e']], ['x\u2028y: z', []],
    ].map(([text, errors]) => ({ text, errors, result: S.specVerdict(text, errors) }))
    for (const row of parse.slice(0, 40)) verdicts.push({ text: row.text, errors: row.errors, result: S.specVerdict(row.text, row.errors) })

    return {
      serialize: {
        about:
          'spec.js in Europe/London. serialize: { name, tracker ({ substrate, uri, space?, value }), hint?, text: serializeSpec(tracker, hint), items: specItems(tracker, hint) (for the named records and the first 30 drawn) }; the description rows draw whitespace runs for the about line. bare: serializeSpec(value, hint) for a bare record value. verdicts: { text, errors, result: specVerdict(text, errors) }. -0 is written 0.',
        zone: 'Europe/London',
        serialize,
        bare,
        verdicts,
      },
      parse: {
        about:
          "spec.js in Europe/London. parse: { name, text, ok, errors, value } of parseSpec(text), with value.visibility left out where it is undefined: 05 §5.4's texts, the round trips of js-readers-spec.json's named records and of its first 40 drawn ones, drawn texts, and the pattern rows: lines drawn from the units spec.js's regular expressions turn on. -0 is written 0.",
        zone: 'Europe/London',
        parse,
      },
    }
  })()
}

/* ---- oneTap.js -------------------------------------------------------------- */

const MOMENTS = ['2026-10-18T20:20', '2026-10-18T00:00', '2026-10-17T23:59', '2026-03-29T01:30', '2026-10-25T00:30', '2026-01-01T12:00']

function localDay(iso) {
  const d = new Date(iso)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
function plusDays(iso, n) {
  const d = new Date(iso)
  d.setDate(d.getDate() + n)
  return localDay(d.toISOString())
}

function oneTapCases(r, i) {
  const substrate = r.pick([...SUBSTRATES, 'number', 'number', 'time'])
  const rkey = `t${i}`
  const uri = r.chance(0.04) ? '' : `at://${DID}/${NS}.${substrate}/${rkey}`
  const value = obj([
    ['name', maybe(r, ['Floss', 'Water', '', 'Run', 'Café', 'A|B'], 0.15)],
    ['inputMethod', maybe(r, [...METHODS[substrate], ...METHODS[substrate], ...METHODS[substrate], 'hologram', 'timer'], 0.15)],
    ['scale', maybe(r, [0, 1, 2, '1', 7, -1, 2.5], 0.4)],
    ['entry', maybe(r, [{ step: 2.5 }, { step: '3' }, { step: 0 }, { step: -1 }, { step: null }, {}, { step: 'abc' }, { step: 1e-7 }, { step: 0.1 }, 'x'], 0.4)],
    ['archivedAt', maybe(r, ['2026-01-01T00:00:00Z', '', null], 0.85)],
    ['connection', maybe(r, [{ collection: 'app.bsky.feed.post' }, {}, { collection: '' }], 0.8)],
  ])
  const now = r.pick(MOMENTS)
  const nowIso = new Date(now).toISOString()
  const today = localDay(nowIso)
  const entries = []
  const nEntries = r.int(0, 3)
  for (let k = 0; k < nEntries; k++) {
    const date = r.pick([today, today, plusDays(nowIso, -1), plusDays(nowIso, 1), today])
    entries.push({ uri: `at://${DID}/${NS}.entry/e${i}x${k}`, value: obj([['date', date], ['value', maybe(r, [0, 1, 2, 10, -1, 0.5], 0.2)]]) })
  }
  const running = r.pick([null, null, { trackerUri: uri || 'at://x', startedAt: '2026-10-18T19:00:00.000Z', category: null, note: null },
    { trackerUri: `at://${DID}/${NS}.time/other`, startedAt: '2026-10-18T19:00:00.000Z', category: 'Deep', note: null }])
  return { tracker: { substrate, uri, rkey, value }, entries, running, now }
}

function onetapFixture(load, fail, atClock, { times, seed } = ONCE) {
  return (async () => {
    const oneTap = await load('src/utils/oneTap.js')
    readsAll(fail, 'oneTap.js', oneTap, ['oneTapFor'])
    const { oneTapFor } = oneTap
    const r = random(9202 + seed)
    const rows = []
    const add = async (name, { tracker, entries, running, now }) => {
      const result = await atClock(now, () => run(fail, `oneTapFor(${name})`, () => oneTapFor(tracker, entries, running)))
      rows.push(clean({ name, tracker, entries, running, now: new Date(now).toISOString(), result }))
    }
    // §5.17's table.
    const NOW = '2026-10-18T20:20'
    const E = (date, v) => ({ uri: `at://${DID}/${NS}.entry/${date}`, value: { date, value: v } })
    const T = (substrate, rkey, value) => ({ substrate, uri: `at://${DID}/${NS}.${substrate}/${rkey}`, rkey, value })
    const floss = T('number', 'floss', { name: 'Floss', inputMethod: 'toggle' })
    const water = T('number', 'water', { name: 'Water', inputMethod: 'counter', scale: 1, entry: { step: 2.5 } })
    const reading = T('time', 'reading', { name: 'Reading', inputMethod: 'clock' })
    const clock = (uri) => ({ trackerUri: uri, startedAt: '2026-10-18T19:00:00.000Z', category: null, note: null })
    const table = [
      ['toggle, none', floss, []],
      ['toggle, today 1', floss, [E('2026-10-18', 1)]],
      ['toggle, yesterday 1, today 0', floss, [E('2026-10-17', 1), E('2026-10-18', 0)]],
      ['toggle, no name', T('number', 'nameless', { inputMethod: 'toggle' }), []],
      ['counter, step 2.5, today 10', water, [E('2026-10-18', 10)]],
      ['counter, no step', T('number', 'water2', { name: 'Water', inputMethod: 'counter' }), []],
      ['value, today 0', T('number', 'run', { name: 'Run', inputMethod: 'value' }), [E('2026-10-18', 0)]],
      ['connected counter', T('number', 'posts', { name: 'Posts', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post' } }), []],
      ['time, idle', reading, [], null],
      ['time, its clock running', reading, [], clock(reading.uri)],
      ['time, another clock running', reading, [], clock(`at://${DID}/${NS}.time/other`)],
      ['list, no name', T('list', 'l', { inputMethod: 'note' }), []],
      ['project', T('project', 'reno', { name: 'Reno' }), []],
      ['archived', T('number', 'old', { name: 'Old', inputMethod: 'toggle', archivedAt: '2026-01-01T00:00:00Z' }), []],
      ['no uri', { substrate: 'number', uri: '', rkey: 'x', value: { name: 'X', inputMethod: 'toggle' } }, []],
    ]
    for (const [name, tracker, entries, running = null] of table) await add(`5.17 ${name}`, { tracker, entries, running, now: NOW })
    for (let i = 0; i < 300 * times; i++) await add(`generated ${i}`, oneTapCases(r, i))
    return {
      about:
        'oneTap.js in Europe/London: { name, tracker ({ substrate, uri, rkey, value }), entries, running, now, result: oneTapFor(tracker, entries, running) } with the clock pinned at now. An empty uri stands for none.',
      zone: 'Europe/London',
      rows,
    }
  })()
}

/* ---- agentInstructions.js ---------------------------------------------------- */

function agentSets(r, times) {
  const T = (coll, rkey, value) => ({ uri: `at://did:plc:abc/${NS}.${coll}/${rkey}`, substrate: coll, value })
  const spec = [
    T('number', 'w1', { name: 'Water', inputMethod: 'counter' }),
    T('number', 'm1', { name: 'Mood', inputMethod: 'rating', rating: { min: 0, max: 10 } }),
    T('number', 'm2', { name: 'Mood|B', inputMethod: 'rating' }),
    T('number', 'r1', { name: 'Run', inputMethod: 'value', unit: 'km', scale: 2 }),
    T('number', 'r2', { name: 'Steps', inputMethod: 'value', unit: 'steps' }),
    T('number', 'r3', { name: '', inputMethod: 'value' }),
    T('number', 'g1', { name: 'Gym', inputMethod: 'toggle' }),
    T('number', 'n1', { name: 'NoInput' }),
    T('number', 'c1', { name: 'Posts', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post' } }),
    T('number', 'a1', { name: 'Old', inputMethod: 'toggle', archivedAt: '2026-01-01T00:00:00Z' }),
    T('time', 't1', { name: 'Focus', inputMethod: 'clock', categories: ['Deep'] }),
    T('time', 't2', { name: 'Clock', inputMethod: 'clock', categories: [] }),
    T('list', 'l1', { name: 'Journal', inputMethod: 'note' }),
    T('list', 'l2', { name: 'Coffee', inputMethod: 'choice', vocabulary: ['a'] }),
    T('dataset', 'd1', { name: 'Lifts', inputMethod: 'form' }),
    T('project', 'p1', { name: 'Book' }),
  ]
  const space = 'at://did:plc:x/space/to.atpota.tracker.personal/self'
  const spaces = [
    { substrate: 'number', uri: 'at://did:plc:x/to.atpota.tracker.number/a', value: { name: 'Water' } },
    { substrate: 'number', uri: `${space}/did:plc:x/to.atpota.tracker.number/b`, value: { name: 'Resting pulse' } },
    { substrate: 'list', uri: 'at://did:plc:x/to.atpota.tracker.list/c', space, value: { name: 'Group notes' } },
    { substrate: 'number', uri: `${space}/did:plc:x/to.atpota.tracker.number/d`, value: { name: 'Archived pulse', archivedAt: '2026-10-01' } },
    { substrate: 'project', uri: `${space}/did:plc:x/to.atpota.tracker.project/e`, value: { name: 'Space project' } },
    { substrate: 'number', uri: `${space}/did:plc:x/to.atpota.tracker.number/f`, value: { name: 'Space posts', connection: { collection: 'app.bsky.feed.post' } } },
  ]
  // Whole scales past 10^22, where V8's `10 ** n` is its own pow's: the
  // nearest double at 22, 23, 308, one ulp off it at 26 and 29, Infinity
  // past 308 (AgentInstructions.swift#v8Pow10).
  const scales = [22, 23, 26, 29, 308, 309, 1e21].map((scale, k) =>
    T('number', `s${k}`, { name: `Scale ${scale}`, inputMethod: 'value', unit: 'km', scale }))
  const sets = { spec, spaces, scales }
  for (let i = 0; i < 40 * times; i++) {
    const list = []
    const n = r.int(0, 8)
    for (let k = 0; k < n; k++) {
      const substrate = r.pick(SUBSTRATES)
      const inSpace = r.chance(0.15)
      const rkey = `x${i}y${k}`
      list.push(obj([
        ['substrate', substrate],
        ['uri', inSpace && r.chance(0.5) ? `${space}/did:plc:x/${NS}.${substrate}/${rkey}` : `at://did:plc:x/${NS}.${substrate}/${rkey}`],
        ['space', inSpace && r.chance(0.5) ? space : r.pick([ABSENT, ABSENT, ABSENT, ''])],
        ['value', obj([
          ['name', maybe(r, ['Water', '', 'A|B|C', 'Café', 'Cafe\u0301|', '|\u0301x', '😀', 'Run'], 0.1)],
          ['inputMethod', maybe(r, [...METHODS[substrate], ...METHODS[substrate], 'hologram', 'timer', 5], 0.2)],
          ['rating', maybe(r, [{ min: 0, max: 10 }, {}, { min: null, max: '7' }, { min: '2' }, 'x'], 0.6)],
          // Whole scales only: `10 ** 2.5` is V8's own pow, which can differ
          // from the platform's in the last place (AgentInstructions.swift).
          ['scale', maybe(r, [0, 1, 2, 3, 6, 7, 12, '2', '1.0', -1, true, null], 0.4)],
          ['unit', maybe(r, ['km', '', 'steps', 'kg'], 0.4)],
          ['categories', maybe(r, [['Deep'], [], 'ab', [null]], 0.6)],
          ['archivedAt', maybe(r, ['2026-01-01T00:00:00Z', ''], 0.85)],
          ['connection', maybe(r, [{ collection: 'app.bsky.feed.post' }, {}, { collection: '' }], 0.8)],
        ])],
      ]))
    }
    sets[`generated ${i}`] = list
  }
  return sets
}

// The table body of a document: the lines after its header row's rule.
function tableRows(doc) {
  const lines = doc.split('\n')
  const at = lines.indexOf('| --- | --- | --- | --- | --- |')
  const out = []
  for (let i = at + 1; i < lines.length && lines[i] !== ''; i++) out.push(lines[i])
  return out.join('\n')
}

function agentFixture(load, fail, { times, seed } = ONCE) {
  return (async () => {
    const AI = await load('src/utils/agentInstructions.js')
    readsAll(fail, 'agentInstructions.js', AI, ['loggableTrackers', 'spaceTrackersLeftOut', 'buildAgentInstructions', 'buildSkillFile'])
    const r = random(9303 + seed)
    const sets = agentSets(r, times)
    const docs = []
    const doc = (name, call, ctx, withText = false) => {
      const text = call === 'skill' ? AI.buildSkillFile(ctx) : AI.buildAgentInstructions(ctx)
      const { trackers, ...rest } = ctx
      docs.push(clean({ name, call, ctx: rest, length: text.length, lines: text.split('\n').length, sha256: sha256(text), text: withText ? text : undefined }))
    }
    const ctxOf = (set, extra = {}) => ({ ...extra, trackers: sets[set], set })
    doc('alice', 'instructions', ctxOf('spec', { handle: 'alice.test', did: 'did:plc:abc' }), true)
    doc('empty', 'instructions', {})
    doc('alice skill', 'skill', { handle: 'alice.test' })
    doc('pds', 'instructions', { pdsEndpoint: 'https://pds.example' })
    doc('alice skill with trackers', 'skill', ctxOf('spec', { handle: 'alice.test', did: 'did:plc:abc', pdsEndpoint: 'https://pds.example' }))
    doc('spaces', 'skill', ctxOf('spaces', { handle: 'x.test', did: 'did:plc:x' }))
    doc('empty strings', 'instructions', { handle: '', did: '', pdsEndpoint: '' })
    for (const set of Object.keys(sets).filter((s) => s.startsWith('generated')).slice(0, 10)) doc(set, 'instructions', ctxOf(set, { handle: 'g.test', did: 'did:plc:x' }))

    const lists = Object.entries(sets).map(([set, trackers]) => ({
      set,
      loggable: AI.loggableTrackers(trackers).map((t) => t.uri),
      spaceLeftOut: AI.spaceTrackersLeftOut(trackers).map((t) => t.uri),
      rows: tableRows(AI.buildAgentInstructions({ trackers })),
    }))
    // `10 ** n` as the JS's table prints it (`String`), for every whole n
    // up to past the last finite power.
    const pow10 = Array.from({ length: 331 }, (_, n) => String(10 ** n))
    return {
      about:
        'agentInstructions.js. sets: tracker lists by name ({ substrate, uri, space?, value }). docs: { name, call (instructions | skill), ctx (handle, did, pdsEndpoint, set: the trackers, by set name), length (UTF-16 units), lines, sha256 (of the UTF-8 bytes), text (alice only) }. lists: per set, the uris of loggableTrackers and spaceTrackersLeftOut, and rows: the table body of buildAgentInstructions({ trackers }). pow10: String(10 ** n) for n = 0 to 330, the factor valueGuidance prints.',
      sets: clean(sets),
      docs,
      lists: clean(lists),
      pow10,
    }
  })()
}

/* ---- connectionForm.js -------------------------------------------------------- */

const COLLECTIONS = [
  'app.bsky.feed.post', 'fm.teal.alpha.feed.play', 'app.bsky.feed.like', 'app.bsky.feed.repost', 'app.bsky.graph.follow',
  ' app.bsky.feed.post ', '\tfm.teal.alpha.feed.play\u00a0', 'xyz.statusphere.status', 'com.example.app.record', 'x-y.z1.w-2',
  'to.atpota.tracker', 'to.atpota.tracker.entry', 'to.atpota.trackerx.y', 'TO.atpota.tracker.entry', 'app.bsky.actor.profile',
  'chat.bsky.actor.declaration', 'app.bsky.notification.declaration', 'a.b', 'a.b.c', 'A.B.C', '1app.bsky.x', 'app.bsky',
  'app..bsky.post', 'app.bsky.feed.post.', 'com.example.café', 'app.bsky.feed.Post', 'constructor', '__proto__.a.b', '', ' ',
]

// The text of an export of the screen file ConnectionFields.jsx, which
// imports React and cannot be loaded here: the string, and the function run
// over connectionForm.js's own sourceOf.
function connectionFields(fail, sourceOf) {
  const text = fs.readFileSync(path.join(ROOT, 'src/screens/tracker/settings/ConnectionFields.jsx'), 'utf8')
  const honesty = /^export const CONNECTION_HONESTY = '([^'\\]*)'$/m.exec(text)
  const hint = /^export function autoUnitHint\(connection\) \{\n  (return [^\n]+)\n\}$/m.exec(text)
  if (!honesty || !hint) fail('ConnectionFields.jsx: CONNECTION_HONESTY or autoUnitHint is no longer written the way readers.mjs reads it')
  // eslint-disable-next-line no-new-func
  return { honesty: honesty[1], autoUnitHint: new Function('sourceOf', 'connection', hint[1]).bind(null, sourceOf) }
}

function randomConditionRow(r) {
  return obj([
    ['id', r.pick([ABSENT, ABSENT, 'r1', 'r2', 'r3', ''])],
    ['path', maybe(r, ['langs', 'embed.$type', 'reply', ' trackName ', '', ' ', 'artists.artistName'], 0.15)],
    ['op', maybe(r, ['eq', 'eq', 'neq', 'contains', 'exists', 'absent', '', 'startsWith'], 0.25)],
    ['equals', maybe(r, ['en', 'app.bsky.embed.external', '', ' ', 'Live', 'fr'], 0.3)],
  ])
}

function randomConnection(r) {
  if (r.chance(0.06)) return null
  const n = r.pick([0, 0, 1, 1, 2, 3])
  const ids = ['r1', 'r2', 'r3']
  const filters = []
  for (let k = 0; k < n; k++) {
    const f = randomConditionRow(r)
    // Ids are unique in a list, as the editor makes them.
    if (f.id && filters.some((x) => x.id === f.id)) f.id = ids.find((id) => !filters.some((x) => x.id === id)) || ''
    filters.push(f)
  }
  return obj([
    ['collection', maybe(r, COLLECTIONS, 0.1)],
    ['metric', maybe(r, ['count', 'count', 'distinct', 'sum', '', 'nonsense'], 0.25)],
    ['field', maybe(r, ['artistName', ' langs ', '', ' ', 'duration'], 0.5)],
    ['dateField', maybe(r, ['createdAt', 'playedTime', 'indexedAt', 'endedAt', '', ' '], 0.4)],
    ['filters', r.chance(0.15) ? ABSENT : filters],
    ['connectedAt', maybe(r, ['2026-10-06T09:00:00.000Z', '2026-10-05T23:30:00.000Z', '2026-03-29T00:30:00.000Z', '', 'soon', '2026-10-06'], 0.5)],
    ['backfilledAt', maybe(r, ['2026-10-07T09:00:00.000Z', '', '2026-01-01T00:00:00Z'], 0.6)],
  ])
}

// New row ids are the JS's own (`Date.now()` and a counter): those not in
// the input are written `*`, as the Swift's injected `newId` writes them.
function maskIds(input, out) {
  if (!out) return out
  const known = new Set((input?.filters || []).map((f) => f.id).filter(Boolean))
  return { ...out, filters: (out.filters || []).map((f) => ({ ...f, id: known.has(f.id) ? f.id : '*' })) }
}

// A connection the form answers with, short: [collection, metric, field,
// dateField, connectedAt, backfilledAt, [[id, path, op, equals]]], a key it
// lacks (or holds null) written null. Its key set is the draft's own.
const DRAFT_KEYS = ['collection', 'metric', 'field', 'dateField', 'connectedAt', 'backfilledAt']
function short(input, out) {
  const c = maskIds(input, out)
  if (!c) return c
  for (const k of Object.keys(c)) if (![...DRAFT_KEYS, 'filters'].includes(k)) throw new Error(`short(): a draft with a key ${k}`)
  return [...DRAFT_KEYS.map((k) => c[k] ?? null), (c.filters || []).map((f) => [f.id ?? null, f.path ?? null, f.op ?? null, f.equals ?? null])]
}

function randomFacts(r) {
  const days = r.pick([0, 1, 1, 2, 5, 12, 1500])
  const records = r.pick([0, 1, 8, 4000, 1234567, days])
  const dates = ['2026-10-12', '2026-10-13', '2026-10-14', '2026-10-15', '2026-10-16', '2026-10-17', '2026-10-18']
  const shown = r.chance(0.2) ? dates.slice(r.int(0, 6)) : dates
  const last7 = shown.slice(0, r.chance(0.15) ? r.int(0, shown.length) : shown.length).map(() => r.pick([null, null, 0, 1, 2, 3.5, 1234.5, 245]))
  return {
    records,
    capped: r.chance(0.2),
    days,
    total: r.pick([0, 1, 8, 57, 1234.5, 0.1 + 0.2, 1e21, days]),
    past: r.pick([0, 0, 1, 2, days, Math.max(0, days - 1)]),
    today: r.pick([null, 0, 1, 3, 2.5, 1234.5]),
    last7,
    dates: shown,
    firstDate: r.pick(['', '2026-09-08']),
  }
}

function connectionFormFixture(load, fail, { times, seed } = ONCE) {
  return (async () => {
    const C = await load('src/utils/connectionForm.js')
    const { deriveEntries } = await load('src/utils/connection.js')
    readsAll(fail, 'connectionForm.js', C, [
      'KNOWN_SOURCES', 'isHiddenSource', 'hiddenWhy', 'authorityOf', 'sourceOf', 'recordsWords', 'namePlaceholderFor', 'sourceChoices',
      'typedError', 'METRICS', 'needsField', 'metricOptions', 'metricTitle', 'isDateLike', 'fieldChoices', 'dateChoices',
      'editableConnection', 'chooseSource', 'chooseMetric', 'addCondition', 'updateCondition', 'removeCondition', 'conditionError',
      'connectionBlocker', 'readyConnection', 'conditionWords', 'refineMeta', 'followUnit', 'withSource', 'withMetric', 'previewFacts',
      'previewWords', 'last7Label', 'connectOffer', 'keptDays', 'metricChanged', 'shapeScale', 'sourceLocked', 'definitionChanged',
      'changesSource', 'recountWords', 'checkinStopWords', 'summaryRows', 'connectedDay',
    ])
    const fields = connectionFields(fail, C.sourceOf)
    const r = random(9404 + seed)
    const at = (name, fn) => run(fail, name, fn)

    // Where it counts from, one collection at a time.
    const sources = [...COLLECTIONS, null].map((c) => ({
      c,
      hidden: C.isHiddenSource(c),
      why: C.hiddenWhy(c),
      authority: C.authorityOf(c),
      source: C.sourceOf(c),
      typed: C.typedError(c),
      placeholder: C.namePlaceholderFor(c == null ? null : { collection: c }),
      metrics: C.metricOptions(C.sourceOf(c)),
      hint: fields.autoUnitHint({ collection: c, metric: 'count' }),
    }))
    const records = []
    for (const c of ['app.bsky.feed.post', 'fm.teal.alpha.feed.play', 'xyz.statusphere.status', null]) {
      for (const n of [0, 1, 2, 1200, 1.5, -1, 1e21, 0.1 + 0.2, 1234567.891]) records.push({ n, c, words: C.recordsWords(n, c == null ? undefined : C.sourceOf(c)) })
    }
    const choices = []
    const QUERIES = ['', '', 'teal', 'BLUESKY', ' like ', 'statusphere', 'x', 'é', 'posts', 'Each', 'from', 'ΟΔΟΣ']
    for (let i = 0; i < 40 * times; i++) {
      const list = Array.from({ length: r.int(0, 12) }, () => r.pick([...COLLECTIONS, 'zz.example.thing', 'aa.example.thing', 'Zz.example.thing']))
      const query = r.pick(QUERIES)
      choices.push({ list, query, result: C.sourceChoices(list, { query }) })
    }

    // The fields a sample offers.
    const PATHS = ['$type', 'a.$type', 'x$type', '$typed', 'createdAt', 'playedTime', 'indexedAt', 'embed.$type.uri', 'artistName', 'duration',
      'text', 'langs', 'artists.artistName', '', 'trackName', 'n']
    const PREVIEWS = ['', '245', '-1', '1.5', '-0.25', '1.', '.5', '12a', '٣', '1e5', ' 5', '2026-10-18T19:02:00.000Z', '2026-10-18T19:0',
      '2026-10-18', '2026-1-18T19:02', '2026-10-18 19:02:00.123456+00', '2026-10-18t19:02', '2026-10-18T19-02', 'Nick Drake', 'A very long track name that goes on and on', '[3]', 'Café au lait, très bien, merci beaucoup',
      // A cut inside a surrogate pair keeps half of it in JS, which a Swift
      // string cannot hold (JSText.utf16Prefix): the pairs here end before the cut.
      'x😀😀😀😀😀😀😀😀😀😀😀😀😀', 'true', 'null']
    const sampleRows = []
    for (let i = 0; i < 60 * times; i++) {
      const list = Array.from({ length: r.int(0, 9) }, () => obj([['path', r.pick(PATHS)], ['preview', r.pick(PREVIEWS)], ['array', r.chance(0.15) ? true : ABSENT]]))
      const metric = r.pick(['sum', 'distinct', 'count', 'nonsense', null])
      const max = r.pick([undefined, undefined, 10, 2, 1, 0, -1])
      const dmax = r.pick([undefined, undefined, 6, 1, 0, -1, 2])
      sampleRows.push(clean({ fields: list, metric, max, dmax, choices: C.fieldChoices(list, metric, max), dates: C.dateChoices(list, dmax) }))
    }
    const dateLike = PREVIEWS.map((p) => ({ p, r: C.isDateLike(p) }))

    // Drafts: what the form does to a connection, and what it reads of one.
    const drafts = []
    for (let i = 0; i < 110 * times; i++) {
      const c = randomConnection(r)
      const coll = r.pick([...COLLECTIONS, null])
      const metric = r.pick(['count', 'distinct', 'sum', 'nonsense', null])
      const id = r.pick(['r1', 'r2', 'r3', 'nope'])
      // A patch sets a part or leaves it (the editor never sets one to null).
      const part = (list, p) => (r.chance(p) ? ABSENT : r.pick(list))
      const patch = obj([['path', part(['langs', '', ' reply '], 0.3)], ['op', part(['eq', 'exists', 'startsWith'], 0.4)], ['equals', part(['en', ''], 0.4)]])
      const filters = c?.filters || []
      drafts.push(clean({
        c, coll, metric, id, patch,
        editable: short(c, at('editableConnection', () => C.editableConnection(c))),
        chosen: short(c, at('chooseSource', () => C.chooseSource(c, coll))),
        metricChosen: short(c, at('chooseMetric', () => C.chooseMetric(c, metric))),
        added: short(c, at('addCondition', () => C.addCondition(c))),
        updated: short(c, at('updateCondition', () => C.updateCondition(c, id, patch))),
        removed: short(c, at('removeCondition', () => C.removeCondition(c, id))),
        blocker: C.connectionBlocker(c),
        ready: C.readyConnection(c),
        title: C.metricTitle(c),
        refine: C.refineMeta(c),
        refineWith: C.refineMeta(c, C.sourceOf(coll)),
        summary: C.summaryRows(c).map((x) => [x.id, x.title, x.value]),
        day: C.connectedDay(c),
        hint: fields.autoUnitHint(c),
        placeholder: C.namePlaceholderFor(c),
        errors: filters.map(C.conditionError),
        words: filters.map(C.conditionWords),
      }))
    }

    // Two connections: what an edit changes.
    const pairs = []
    for (let i = 0; i < 70 * times; i++) {
      const stored = randomConnection(r)
      const roll = r.next()
      const draft = roll < 0.3 ? C.editableConnection(stored) : roll < 0.5 && stored ? { ...stored, metric: r.pick(['sum', 'distinct', 'count']), field: 'x' } : randomConnection(r)
      const unit = r.pick(['', ' ', 'posts', 'plays', 'links', 'records', null])
      pairs.push(clean({
        stored, draft: short(stored, draft), unit,
        definitionChanged: C.definitionChanged(stored, draft),
        metricChanged: C.metricChanged(stored, draft),
        changesSource: C.changesSource(stored, draft),
        recount: C.recountWords(stored, draft),
        followUnit: C.followUnit(unit, stored, draft),
      }))
    }

    // A tracker draft after a source or a metric.
    const trackerDrafts = []
    for (let i = 0; i < 60 * times; i++) {
      const d = obj([
        ['name', maybe(r, ['', ' ', 'Songs', 'Bluesky posts', 'teal.fm plays', 'Bluesky likes'], 0.2)],
        ['config', r.chance(0.2) ? ABSENT : obj([['unit', maybe(r, ['', 'posts', 'plays', 'likes', 'artists', 'records'], 0.2)]])],
        ['connection', r.chance(0.2) ? ABSENT : randomConnection(r)],
      ])
      const coll = r.pick([...COLLECTIONS.slice(0, 9), null])
      const metric = r.pick(['count', 'distinct', 'sum', 'nonsense', null])
      const sourced = at('withSource', () => C.withSource(d, coll))
      const metered = at('withMetric', () => C.withMetric(d, metric))
      trackerDrafts.push(clean({
        d, coll, metric,
        source: { name: sourced.name, unit: sourced.config?.unit, connection: short(d.connection, sourced.connection) },
        metered: { name: metered.name, unit: metered.config?.unit, connection: short(d.connection, metered.connection) },
      }))
    }

    // The preview's figures over records a deriveEntries makes days of.
    const facts = []
    for (let i = 0; i < 50 * times; i++) {
      const now = r.pick(MOMENTS)
      const base = new Date(now)
      const recs = Array.from({ length: r.int(0, 14) }, () => {
        const d = new Date(base)
        d.setDate(d.getDate() - r.pick([0, 0, 0, 1, 2, 3, 5, 6, 7, 10, 40, -1]))
        d.setHours(r.int(0, 23), r.int(0, 59))
        return { text: 'x', createdAt: d.toISOString(), n: r.pick([1, 2, 2.5, '3', null]) }
      })
      const connection = r.pick([{ collection: 'app.bsky.feed.post', metric: 'count' }, { collection: 'a.b.c', metric: 'sum', field: 'n' }])
      const scale = r.pick([0, 0, 1, 2])
      const res = { records: r.pick([recs.length, recs.length, 0, 4000]), entries: deriveEntries(recs, connection, scale), capped: r.chance(0.2) }
      const connectedAt = r.pick([null, null, base.toISOString(), new Date(base.getTime() - 3 * 864e5).toISOString(), 'soon'])
      facts.push(clean({ res, scale, connectedAt, now: base.toISOString(), facts: C.previewFacts(res, { scale, connectedAt, now: base }) }))
    }
    // ... and in words.
    const words = []
    for (let i = 0; i < 90 * times; i++) {
      const f = randomFacts(r)
      const connection = r.chance(0.1) ? null : randomConnection(r)
      const opts = obj([
        ['unit', maybe(r, ['posts', 'kg', 'artists', 'seconds', ''], 0.3)],
        ['connectedAt', maybe(r, ['2026-10-06T08:00:00.000Z', '', '2026-03-29T00:30:00.000Z'], 0.4)],
        ['backfilledAt', maybe(r, ['2026-10-07T08:00:00.000Z', ''], 0.5)],
        ['changed', r.chance(0.3)],
        ['counted', r.chance(0.2)],
      ])
      words.push(clean({
        facts: f, connection, opts,
        words: C.previewWords(f, { connection, ...opts }),
        last7: C.last7Label(f, { connection, unit: opts.unit }),
        last7Bare: C.last7Label(f),
      }))
    }

    const none = { words: C.previewWords(null, {}), last7: C.last7Label(null), facts: C.previewFacts(null) }

    // A tracker's settings.
    const offers = []
    for (let i = 0; i < 40 * times; i++) {
      const tracker = r.chance(0.05) ? null : { uri: `at://${DID}/${NS}.number/t${i}`, substrate: 'number', value: obj([['name', 'X'], ['inputMethod', maybe(r, ['counter', 'value', 'rating', 'toggle', ''], 0.2)]]) }
      const entryCount = r.pick([0, 0, 1, 7])
      const handCount = r.pick([undefined, undefined, 0, 1, 7])
      offers.push(clean({ tracker, entryCount, handCount, result: C.connectOffer(tracker, entryCount, handCount) }))
    }
    const kept = []
    for (let i = 0; i < 40 * times; i++) {
      const now = r.pick(MOMENTS)
      const entries = Array.from({ length: r.int(0, 6) }, (_, k) => ({ rkey: `e${k}`, value: obj([['date', maybe(r, ['2026-09-30', '2026-10-05', '2026-10-06', '2026-10-18', '2026-10-17', '', '2026-03-29'], 0.1)], ['value', 1]]) }))
      const connection = randomConnection(r)
      kept.push(clean({ entries, connection, now: new Date(now).toISOString(), result: C.keptDays(entries, connection, new Date(now)) }))
    }
    const scales = []
    for (const metric of ['sum', 'count', 'distinct', null, 'nonsense']) {
      for (const [chosen, storedScale, kept] of [[2, 0, 0], [2, 0, 4], [0, 2, 1], [1, 0, 0], [3, -1, 1], [-2, 0, 0], [4, 3, 0]]) {
        scales.push({ metric, chosen, storedScale, kept, result: C.shapeScale(metric, chosen, { storedScale, kept }) })
      }
    }
    const locked = [-1, 0, 1, 3].map((n) => ({ n, result: C.sourceLocked(n) }))
    const NAMES = ['Morning', 'Morning check-in', 'Evening checkin', 'Evening CHECK-IN', 'Night Check-In', ' Lunch  check-in ', 'check-in', 'checkin',
      'Weekly\u00a0check-in', 'Weekend check in', 'Daily check-ins', 'Kcheck-in', '', ' ', 'Mid\u2028check-in', 'Big check-in check-in']
    const stops = []
    for (let i = 0; i < 40 * times; i++) {
      const names = Array.from({ length: r.int(0, 4) }, () => r.pick(NAMES))
      stops.push({ names, result: C.checkinStopWords(names) })
    }
    for (const n of NAMES) stops.push({ names: [n], result: C.checkinStopWords([n]) })

    return {
      form: {
        about:
          "connectionForm.js in Europe/London, en-US. A connection going in is the JS object; one coming out of an edit is short: [collection, metric, field, dateField, connectedAt, backfilledAt, [[id, path, op, equals]]] (null for a key it lacks), and a row id the JS made is written '*' (the Swift's injected newId writes the same). sources: per collection, what is said of it. records: recordsWords. choices: sourceChoices(list, { query }). samples: fieldChoices(fields, metric, max) and dateChoices(fields, dmax). drafts: per connection, the form's edits and readings (summary rows as [id, title, value]). pairs: a stored connection and a draft. trackerDrafts: withSource and withMetric (the name and unit they leave).",
        zone: 'Europe/London',
        constants: { known: C.KNOWN_SOURCES, metrics: C.METRICS, honesty: fields.honesty },
        sources: clean(sources),
        records: clean(records),
        choices: clean(choices),
        samples: sampleRows,
        dateLike,
        drafts,
        pairs,
        trackerDrafts,
      },
      preview: {
        about:
          'connectionForm.js in Europe/London, en-US. facts: previewFacts(res, { scale, connectedAt, now }) over deriveEntries of generated records. words: previewWords(facts, { connection, ...opts }), last7Label(facts, { connection, unit }) and last7Label(facts). none: the three with nothing. Then connectOffer, keptDays, shapeScale, sourceLocked, checkinStopWords.',
        zone: 'Europe/London',
        facts,
        words,
        none,
        offers,
        kept,
        scales,
        locked,
        stops,
      },
    }
  })()
}

/* ---- charts.js ------------------------------------------------------------------ */

const CATEGORIES = ['Deep', 'Papers', 'Fiction']
const VOCAB = ['Pasta', 'Curry', 'Soup']
const DS_FIELDS = [
  { key: 'lift', label: 'Lift', type: 'text' },
  { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
  { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
  { key: 'feel', type: 'rating' },
  { key: 'mins', label: '', type: 'duration', unit: 'min' },
  { key: 'done', label: 'Done', type: 'toggle' },
  { key: 'where', label: 'Where', type: 'choice' },
]
const DS_ROLLUPS = [
  { key: 'volume', label: 'Volume', expr: 'reps * weight', unit: 'kg' },
  { key: 'double', expr: 'reps * 2' },
  { key: 'broken', label: 'Broken', expr: 'reps *' },
]

function randomChartTracker(r, i) {
  const substrate = r.pick(['number', 'number', 'number', 'number', 'time', 'time', 'list', 'list', 'dataset', 'dataset', 'game', 'project'])
  const rkey = `c${i}`
  const goal = r.pick([
    ABSENT, ABSENT,
    { type: 'streak', basis: 'count', cadence: { frequency: r.pick(['daily', 'weekly']), timesPerPeriod: r.pick([1, 2]) } },
    { type: 'reach', basis: 'value', aggregation: r.pick(['sum', 'latest', 'mean']), direction: 'increase', targetValue: r.pick([8, 200, 1800, 30]), cadence: { frequency: r.pick(['daily', 'weekly']) } },
    { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } },
    { type: 'range', min: 70, max: 90 },
    { type: 'nonsense' },
    { type: null },
  ])
  const base = [
    ['name', maybe(r, ['Run', 'Water', '', 'Reading', 'Café'], 0.1)],
    ['goal', goal],
    ['archivedAt', r.chance(0.1) ? '2026-09-01T00:00:00Z' : ABSENT],
  ]
  const extra = {
    number: [['inputMethod', maybe(r, ['toggle', 'counter', 'value', 'rating'], 0.15)], ['scale', maybe(r, [0, 0, 1, 2], 0.2)], ['unit', maybe(r, ['km', 'gl', ''], 0.3)]],
    time: [['inputMethod', 'clock'], ['categories', CATEGORIES]],
    list: [['inputMethod', r.pick(['note', 'choice'])], ['vocabulary', VOCAB]],
    dataset: [['inputMethod', 'form'], ['fields', r.chance(0.1) ? ABSENT : DS_FIELDS.filter(() => r.chance(0.8))], ['rollups', r.chance(0.2) ? ABSENT : DS_ROLLUPS.filter(() => r.chance(0.7))]],
    game: [['inputMethod', 'scorecard']],
    project: [],
  }[substrate]
  return obj([
    ['substrate', substrate],
    ['uri', `at://${DID}/${NS}.${substrate}/${rkey}`],
    ['rkey', rkey],
    ['space', r.chance(0.06) ? SPACE_SELF : ABSENT],
    ['value', obj([...base, ...extra])],
  ])
}

function randomChartEntries(r, tracker, nowIso, i) {
  const n = r.pick([0, 1, 3, 6, 6, 10, 10, 16])
  const out = []
  for (let k = 0; k < n; k++) {
    const date = plusDays(nowIso, -r.pick([0, 0, 1, 2, 3, 5, 6, 8, 13, 20, 35, 60, 120, -1]))
    const sub = tracker?.substrate
    const value =
      sub === 'time' ? [['value', r.pick([60, 1500, 2100, 3960, 7200])], ['choice', maybe(r, CATEGORIES, 0.3)]]
        : sub === 'list' ? [['value', 1], ['choice', maybe(r, VOCAB, 0.3)]]
          : sub === 'dataset' ? [['fields', DS_FIELDS.filter(() => r.chance(0.6)).map((f) => (f.type === 'text' || f.type === 'choice' ? { key: f.key, text: 'x' } : { key: f.key, value: r.pick([0, 1, 5, 8, 450, 800]) }))]]
            : [['value', maybe(r, [0, 1, 1, 3, 8, 61, 712, 4], 0.1)]]
    out.push({ rkey: `e${i}x${k}`, value: obj([['date', date], ...value]) })
  }
  return out
}

function randomWidget(r, tracker) {
  return {
    value: obj([
      ['type', maybe(r, ['heatmap', 'line', 'area', 'bar', 'bar', 'stat', 'stat', 'distribution', 'nonsense'], 0.1)],
      ['tracker', tracker?.uri || 'at://gone'],
      ['title', maybe(r, ['Body', '', 'Run km'], 0.6)],
      ['config', r.chance(0.05) ? ABSENT : obj([
        // Whole numbers of days only: a fraction or a string is read as all
        // time (ChartModels.swift says why).
        ['rangeDays', maybe(r, [0, 7, 10, 30, 90, 180, 365, -7, 3], 0.4)],
        ['period', maybe(r, ['day', 'week', 'week', 'month', 'year', 'fortnight'], 0.3)],
        ['aggregation', maybe(r, ['sum', 'sum', 'mean', 'max', 'min', 'last', 'count', 'median'], 0.3)],
        ['stat', maybe(r, ['total', 'average', 'current', 'streak', 'best', 'days', 'rate', 'nonsense'], 0.2)],
        ['showGoal', maybe(r, [true, false, 1, 0], 0.4)],
        ['basis', maybe(r, ['count', 'field', 'field', 'rollup', 'rollup', 'xyz'], 0.3)],
        ['fieldKey', maybe(r, ['reps', 'weight', 'volume', 'double', 'broken', 'mins', 'nope', ''], 0.2)],
      ])],
    ]),
  }
}

// A series as [key, value] pairs; a filled one as its first key, its values
// and the indexes of its empty days (the keys run on, day by day).
const pairsOf = (entries) => entries.map((e) => [e.value.date ?? null, e.value.value ?? null])
const emptiesOf = (list) => list.flatMap((p, i) => (p.empty ? [i] : []))

function bodyOut(b, formatDurationPadded) {
  if (!b) return null
  switch (b.kind) {
    case 'distribution':
      return { kind: b.kind, valueKey: b.valueKey, format: b.format === formatDurationPadded ? 'duration' : 'number', data: b.data }
    case 'heatmap':
      return {
        kind: b.kind, weeks: b.weeks, n: b.cells.length, first: b.cells[0]?.key, last: b.cells.at(-1)?.key, weekday: b.cells[0]?.weekday,
        today: b.cells.findIndex((c) => c.today), future: b.cells.filter((c) => c.future).length,
        values: b.cells.flatMap((c, i) => (c.value == null ? [] : [[i, c.value]])),
      }
    case 'bars':
      return { kind: b.kind, period: b.period, goal: b.goal, n: b.bars.length, first: b.bars[0]?.key, labels: [b.bars[0]?.label, b.bars.at(-1)?.label], values: b.bars.map((x) => x.value), empty: emptiesOf(b.bars) }
    case 'days':
      return { kind: b.kind, area: b.area, goal: b.goal, n: b.points.length, first: b.points[0]?.key, last: b.points.at(-1)?.key, values: b.points.map((p) => p.value), empty: emptiesOf(b.points) }
    default:
      return { kind: b.kind, text: b.text }
  }
}

function chartsFixture(load, fail, { times, seed } = ONCE) {
  return (async () => {
    const CH = await load('src/utils/charts.js')
    const { fmtReal } = await load('src/utils/readings.js')
    const { formatNum } = await load('src/utils/format.js')
    const { formatDurationPadded } = await load('src/utils/duration.js')
    const { deriveGoalStatus } = await load('src/utils/goals.js')
    readsAll(fail, 'charts.js', CH, [
      'NO_ENTRIES', 'NO_CONFIG', 'CHARTABLE', 'TYPE_WORD', 'PERIOD_WORD', 'STAT_WORD', 'splitWord', 'TYPE_WORDS', 'WIDGET_OPTIONS',
      'datasetSources', 'chartableTrackers', 'widgetConfig', 'sourceOf', 'rangeWord', 'emptyDayValue', 'hasReading', 'projectSeries',
      'computeStat', 'capBars', 'CELL_ROLES', 'cellTint', 'goalLineOf', 'widgetModel',
    ])
    if (CH.NO_ENTRIES.length || Object.keys(CH.NO_CONFIG).length) fail('charts.js: NO_ENTRIES or NO_CONFIG is no longer empty')
    const r = random(9505 + seed)
    const SUBS = [...SUBSTRATES, null]
    const TYPES = ['heatmap', 'line', 'area', 'bar', 'stat', 'distribution', null]

    const constants = {
      // The word maps as [key, word] in their order (the Swift's enums' order).
      chartable: CH.CHARTABLE, typeWord: Object.entries(CH.TYPE_WORD), periodWord: Object.entries(CH.PERIOD_WORD), statWord: Object.entries(CH.STAT_WORD),
      options: CH.WIDGET_OPTIONS, cellRoles: CH.CELL_ROLES,
    }
    const words = {
      split: SUBS.map((s) => [s, CH.splitWord(s)]),
      types: SUBS.flatMap((s) => TYPES.map((t) => ({ s, t, ids: CH.TYPE_WORDS(s, t).map((o) => [o.id, o.label]) }))),
      ranges: [7, 30, 90, 180, 365, 0, null, 45, -7, 1, 364].map((n) => [n, CH.rangeWord(n)]),
      emptyDay: ['counter', 'toggle', 'value', 'rating', 'clock', '', null].map((m) => [m, CH.emptyDayValue({ value: m == null ? {} : { inputMethod: m } })]),
    }
    const tints = []
    for (const v of [0, null, 5, 10, 8, 6, 3, 1, -2, 7.5, 2.5, 0.1]) for (const top of [10, 0, null, -1, 4, 7.5]) tints.push([v, top, CH.cellTint(v, top)])
    const caps = []
    for (const n of [0, 1, 11, 12, 13, 14, 20]) for (const cap of [12, 0, 1, 5, -1, 20, undefined]) {
      const res = CH.capBars(Array.from({ length: n }, (_, i) => i), cap)
      caps.push(clean({ n, cap, rows: res.rows, of: res.of }))
    }
    const configs = []
    for (let i = 0; i < 60 * times; i++) {
      const args = obj([
        ['type', r.pick([...TYPES.filter(Boolean), ABSENT])],
        ['rangeDays', maybe(r, [0, 30, 90, 365, 7], 0.4)],
        ['period', maybe(r, ['day', 'week', 'month', 'year'], 0.5)],
        ['aggregation', maybe(r, ['sum', 'mean', 'max', 'min', 'last', 'count'], 0.5)],
        ['stat', maybe(r, ['total', 'average', 'current', 'streak', 'best', 'days', 'rate'], 0.5)],
        ['showGoal', r.pick([ABSENT, true, false])],
        ['isDataset', r.pick([ABSENT, true, false])],
        ['source', maybe(r, ['count', 'field:weight', 'rollup:volume', 'field:', ':x', 'a:b:c', ''], 0.4)],
      ])
      // null is not a default: the JS writes it as it is. Nothing passes it.
      for (const k of Object.keys(args)) if (args[k] === null) delete args[k]
      configs.push(clean({ args, config: CH.widgetConfig(args) }))
    }
    const sources = [{}, { basis: 'rollup', fieldKey: 'volume' }, { basis: 'field', fieldKey: 'weight' }, { basis: 'field' }, { basis: 'count', fieldKey: 'x' },
      { basis: 'xyz', fieldKey: 'x' }, { basis: 'rollup', fieldKey: '' }, null].map((c) => [c, CH.sourceOf(c)])

    const trackers = []
    const ds = []
    const projections = []
    const stats = []
    const goals = []
    const widgets = []
    const STATS = ['total', 'average', 'current', 'streak', 'best', 'days', 'rate', 'nonsense', null]
    // A pool of trackers, each with its entries (drawn about one of the
    // moments); the widgets name one by its place in the pool.
    const pool = []
    for (let k = 0; k < 60 * times; k++) {
      const tracker = k === 0 ? null : randomChartTracker(r, k)
      pool.push({ tracker, entries: randomChartEntries(r, tracker, new Date(r.pick(MOMENTS)).toISOString(), k) })
    }
    for (let i = 0; i < 300 * times; i++) {
      const t = r.chance(0.04) ? 0 : r.int(1, pool.length - 1)
      const { tracker, entries } = pool[t]
      const now = r.pick(MOMENTS)
      const nowIso = new Date(now).toISOString()
      const widget = randomWidget(r, tracker)
      const m = run(fail, `widgetModel ${i}`, () => CH.widgetModel(widget, tracker, entries, new Date(now)))
      if (m.fmt !== formatNum && m.fmt !== formatDurationPadded) fail(`widgetModel ${i}: fmt is neither formatNum nor formatDurationPadded`)
      widgets.push(clean({
        name: `generated ${i}`, t, widget, now: nowIso,
        model: {
          ...m,
          fmt: m.fmt === formatDurationPadded ? 'duration' : 'number',
          // A rate's value is a number in the JS; StatFigure holds its text.
          headline: m.headline && { ...m.headline, value: String(m.headline.value) },
          body: bodyOut(m.body, formatDurationPadded),
        },
      }))
      if (i < 80 * times && tracker) {
        const cfg = widget.value.config || {}
        const p = CH.projectSeries(tracker.substrate, entries, tracker, cfg)
        projections.push(clean({ i, cfg, entries: pairsOf(p.entries), scale: p.scale, unit: p.unit }))
        const stat = r.pick(STATS)
        const duration = tracker.substrate === 'time'
        const streak = r.chance(0.5) ? CH.projectSeries(tracker.substrate, entries, tracker, cfg).entries : undefined
        const s = CH.computeStat(stat, p.entries, p.scale, p.unit, tracker, duration ? formatDurationPadded : undefined, streak, new Date(now))
        stats.push(clean({ i, stat, duration, withStreak: streak !== undefined, value: String(s.value), unit: s.unit, sublabel: s.sublabel }))
        goals.push({ i, line: CH.goalLineOf(deriveGoalStatus(tracker, entries, { now: new Date(now) })) })
      }
    }
    for (const [t, { tracker }] of pool.entries()) {
      if (!tracker) continue
      trackers.push(tracker)
      if (tracker.substrate === 'dataset') ds.push({ t, ids: CH.datasetSources(tracker).map((o) => [o.id, o.label]) })
    }
    // A success rate over a toggle's days: a percentage that is no whole
    // number rounds as Math.round does.
    const rates = []
    for (let k = 0; k < 40 * times; k++) {
      const frequency = r.pick(['daily', 'daily', 'weekly'])
      const tracker = { substrate: 'number', uri: `at://${DID}/${NS}.number/rate${k}`, rkey: `rate${k}`, value: { name: 'Floss', inputMethod: 'toggle', goal: { type: 'streak', basis: 'count', cadence: { frequency, timesPerPeriod: r.pick([1, 1, 2]) } } } }
      const now = r.pick(MOMENTS)
      const entries = Array.from({ length: r.int(1, 9) }, (_, d) => ({ rkey: `r${k}x${d}`, value: { date: plusDays(new Date(now).toISOString(), -d * r.pick([1, 1, 2, 4])), value: r.pick([0, 1, 1, 2]) } }))
      const s = CH.computeStat('rate', CH.projectSeries('number', entries, tracker).entries, 0, '', tracker, undefined, undefined, new Date(now))
      rates.push({ tracker, entries, now: new Date(now).toISOString(), value: String(s.value), sublabel: s.sublabel })
    }
    const statuses = [null, { type: 'none', target: 5 }, { type: 'reach', target: 8 }, { type: 'reach', indeterminate: true, target: 8 }, { type: 'streak', target: null }, { type: 'limit', target: 0 }]
      .map((s) => [s, CH.goalLineOf(s)])
    const chartable = { uris: trackers.map((t) => t.uri), kept: CH.chartableTrackers(trackers).map((t) => t.uri) }
    const formats = []
    for (const x of [0, 1, 1.5, 3960, 61.25, 1234567.891, -2.5, 0.0005, 59.5]) {
      for (const scale of [0, 1, 2, 4]) formats.push([x, scale, fmtReal(x, scale), formatNum(x), formatDurationPadded(x), formatDurationPadded(x * 60)])
    }

    return {
      widgets: {
        about:
          "charts.js#widgetModel in Europe/London, en-US. pool: { tracker ({ substrate, uri, rkey, space?, value }, or none for the first), entries }. widgets: { name, t (the tracker's place in the pool), widget ({ value: { type, tracker, title, config } }), now, model: widgetModel(widget, tracker, entries, now) } with fmt and a split's format written 'number' or 'duration', a headline's value as text, and the body compact: a heatmap's first and last keys, the weekday of the first, the index of today, how many are future and its [index, value] cells with a value; bars' and days' first key, values and the indexes of empty ones (the keys run on).",
        zone: 'Europe/London',
        pool: clean(pool),
        widgets,
      },
      charts: {
      about:
        "charts.js in Europe/London, en-US: the constants and words, cellTint, capBars, widgetConfig, sourceOf, goalLineOf of handmade statuses, computeStat('rate') over drawn toggles (rates), chartableTrackers of the pool's trackers (by uri) and datasetSources of its datasets (by t); projections, stats and goals are projectSeries, computeStat and goalLineOf(deriveGoalStatus) over the first widgets' trackers and configs (by i, in js-readers-chart-widgets.json). formats: [x, scale, fmtReal, formatNum, formatDurationPadded(x), formatDurationPadded(x * 60)].",
      zone: 'Europe/London',
      constants,
      words,
      tints,
      caps,
      configs,
      sources: clean(sources),
      statuses,
      rates,
      chartable,
      datasets: ds,
      projections,
      stats,
      goals,
      formats,
      },
    }
  })()
}

/* ---- registration ---------------------------------------------------------------- */

const FIXTURES = {
  'js-readers-spec': { run: async (load, fail, atClock, more) => (await specFixture(load, fail, more)).serialize, depth: 2 },
  'js-readers-spec-parse': { run: async (load, fail, atClock, more) => (await specFixture(load, fail, more)).parse, depth: 2 },
  'js-readers-onetap': { run: (load, fail, atClock, more) => onetapFixture(load, fail, atClock, more), depth: 2 },
  'js-readers-agent': { run: (load, fail, atClock, more) => agentFixture(load, fail, more), depth: 2 },
  'js-readers-connectionform': { run: async (load, fail, atClock, more) => (await connectionFormFixture(load, fail, more)).form, depth: 2 },
  'js-readers-connectionform-preview': { run: async (load, fail, atClock, more) => (await connectionFormFixture(load, fail, more)).preview, depth: 2 },
  'js-readers-charts': { run: async (load, fail, atClock, more) => (await chartsFixture(load, fail, more)).charts, depth: 2 },
  'js-readers-chart-widgets': { run: async (load, fail, atClock, more) => (await chartsFixture(load, fail, more)).widgets, depth: 2 },
}

export default function register({ fixture, load, fail, atClock, LONDON }) {
  for (const [name, { run: build, zone = LONDON, depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, atClock), { zone, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_READERS_FIXTURES naming that folder (JSReadersFixture.swift).
 * Run it with TZ=Europe/London. `load` is import() of a path from the repo
 * root, `fail` throws, and `atClock` pins the clock as the tool's does.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, atClock, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, atClock, { times, seed })
}

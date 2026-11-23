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
// The Swift suites that read these are SpecTests, OneTapTests and
// AgentInstructionsTests (JSReadersFixture.swift). The rest of unit 2i
// (ConnectionForm, ChartModels) may add its own files here.

import { createHash } from 'node:crypto'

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

    const verdicts = [
      ['a: b\n# c\n\nd: e', ['x']], ['', []], ['   \n\t\n# only a comment', []], ['a: b\nc: d', ['x', 'y', 'z']],
      ['line\r\nline: two', ['e']], ['x\u2028y: z', []],
    ].map(([text, errors]) => ({ text, errors, result: S.specVerdict(text, errors) }))
    for (const row of parse.slice(0, 40)) verdicts.push({ text: row.text, errors: row.errors, result: S.specVerdict(row.text, row.errors) })

    return {
      serialize: {
        about:
          'spec.js in Europe/London. serialize: { name, tracker ({ substrate, uri, space?, value }), hint?, text: serializeSpec(tracker, hint), items: specItems(tracker, hint) (for the named records and the first 30 drawn) }. bare: serializeSpec(value, hint) for a bare record value. verdicts: { text, errors, result: specVerdict(text, errors) }. -0 is written 0.',
        zone: 'Europe/London',
        serialize,
        bare,
        verdicts,
      },
      parse: {
        about:
          "spec.js in Europe/London. parse: { name, text, ok, errors, value } of parseSpec(text), with value.visibility left out where it is undefined: 05 §5.4's texts, the round trips of js-readers-spec.json's named records and of its first 40 drawn ones, and drawn texts. -0 is written 0.",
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
  const sets = { spec, spaces }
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
    return {
      about:
        'agentInstructions.js. sets: tracker lists by name ({ substrate, uri, space?, value }). docs: { name, call (instructions | skill), ctx (handle, did, pdsEndpoint, set: the trackers, by set name), length (UTF-16 units), lines, sha256 (of the UTF-8 bytes), text (alice only) }. lists: per set, the uris of loggableTrackers and spaceTrackersLeftOut, and rows: the table body of buildAgentInstructions({ trackers }).',
      sets: clean(sets),
      docs,
      lists: clean(lists),
    }
  })()
}

/* ---- registration ---------------------------------------------------------------- */

const FIXTURES = {
  'js-readers-spec': { run: async (load, fail, atClock, more) => (await specFixture(load, fail, more)).serialize, depth: 2 },
  'js-readers-spec-parse': { run: async (load, fail, atClock, more) => (await specFixture(load, fail, more)).parse, depth: 2 },
  'js-readers-onetap': { run: (load, fail, atClock, more) => onetapFixture(load, fail, atClock, more), depth: 2 },
  'js-readers-agent': { run: (load, fail, atClock, more) => agentFixture(load, fail, more), depth: 2 },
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

// F-project-steps (04 §2.18.2, §3.8, §5.17; build unit 2g, its third
// builder): what the web's own projectSteps.js answers, for the Swift port in
// Util/Project/ProjectSteps.swift to be held against.
//
//   js-project-steps-titles.json   clampStepTitle and renameStep's clamp of awkward and drawn titles; the goal
//                                  label a linked step's line rewrites (goalWords, through linkedLine)
//   js-project-steps-model.json    stepsModel, stepsMeta, finishByWords and paceLine over drawn projects, each
//                                  against a pool of trackers the steps link to, with parts of the pool and of its
//                                  entries left out, at several moments, with and without a ctx.now
//   js-project-steps-links.json    linkCandidates over drawn pools, from a public project and from two spaces,
//                                  with linkedTitle of each candidate; canLinkFrom of pairs
//   js-project-steps-drafts.json   the draft edits (addStep, renameStep, removeStep, restoreStep, moveStep,
//                                  linkStep, untitled) as drawn sequences of edits
//
// stepsModel without a ctx.now and paceLine's projectProgress hand the goal
// engine no moment, so the JS reads its own clock there; each case runs with
// the clock pinned to its moment (`pinned`), which the Swift port takes as
// `now`.
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes.
//
// How values are spelled. A tracker is in its persisted form ({ uri, rkey,
// substrate, value }, with `space` when it has one); an entry is { rkey,
// value }. A moment is whole milliseconds since 1970.
//
// A row is only ever an input the Swift port is meant to answer as the JS
// does. Left out, as the Swift is narrower there on purpose:
// - a `null` step (resolveMilestones throws on one), and a `milestones` that
//   is truthy and no list;
// - a stored date V8 reads in a form JSDate.parse does not (01 §3.6), and a
//   number of milliseconds past the year 9999;
// - a candidate name that is no string (the JS's sort throws on one);
// - a draft row whose `id` or `title` is no string (the lexicon's are
//   strings: the port reads them as their text), and a draft edit's `dir` or
//   `index` that is no whole number.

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

const two = (n) => String(n).padStart(2, '0')
const keyOf = (d) => `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`

function pinned(at, fn) {
  const Real = Date
  class Pinned extends Real {
    constructor(...a) {
      super(...(a.length ? a : [at]))
    }
    static now() {
      return at
    }
  }
  globalThis.Date = Pinned
  try {
    return fn()
  } finally {
    globalThis.Date = Real
  }
}

const KNOWN = [
  'MAX_STEPS', 'STEP_TITLE_MAX', 'STEP_TITLE_MAX_BYTES', 'addStep', 'canLinkFrom', 'clampStepTitle', 'finishByWords', 'linkCandidates',
  'linkStep', 'linkedLine', 'linkedTitle', 'moveStep', 'paceLine', 'removeStep', 'renameStep', 'restoreStep', 'stepNote', 'stepsMeta',
  'stepsModel', 'untitled',
]

// Every export is read by a builder below; a new one stops the run.
async function steps(load, fail) {
  const P = await load('src/utils/projectSteps.js')
  const added = Object.keys(P).filter((k) => !KNOWN.includes(k))
  const gone = KNOWN.filter((k) => !(k in P))
  if (added.length) fail(`projectSteps.js exports ${added.join(', ')}, which this exporter does not read: add it here, to the Swift port and to its suite`)
  if (gone.length) fail(`projectSteps.js no longer exports ${gone.join(', ')}`)
  if (P.MAX_STEPS !== 100 || P.STEP_TITLE_MAX !== 200 || P.STEP_TITLE_MAX_BYTES !== 400) fail('projectSteps.js changed its limits')
  return P
}

/* ---- records ---------------------------------------------------------------- */

const DID = 'did:plc:test'
const NS = 'to.atpota.tracker'
const SPACE_A = `at://${DID}/space/${NS}.personal/self`
const SPACE_B = `at://${DID}/space/${NS}.group/3kgroup`
const uriOf = (substrate, rkey, space = null) => (space ? `${space}/${DID}/${NS}.${substrate}/${rkey}` : `at://${DID}/${NS}.${substrate}/${rkey}`)
function trackerOf(substrate, rkey, value, { space = null, field = true } = {}) {
  const t = { substrate, uri: uriOf(substrate, rkey, space), rkey, value: { $type: `${NS}.${substrate}`, ...value } }
  if (space && field) t.space = space
  return t
}
let entrySeq = 0
const entryOf = (tracker, value) => ({ rkey: `e${++entrySeq}`, value: { $type: `${NS}.entry`, tracker: tracker.uri, trackerKind: tracker.substrate, ...value } })
const persisted = (t) => ({ uri: t.uri, rkey: t.rkey, substrate: t.substrate, ...(t.space ? { space: t.space } : {}), value: t.value })

function dayFrom(now, n) {
  const d = new Date(now.getTime())
  d.setDate(d.getDate() + n)
  return keyOf(d)
}

// Stored dates in forms both V8 and JSDate.parse read (or both refuse), and
// values that are no string (milliseconds, a boolean, a list, an object).
const DATES = [
  '2026-10-01T09:00:00.000Z',
  '2026-10-25T00:30:00.000Z',
  '2026-11-28T00:00:00.000Z',
  '2026-07-13T23:00:00.000Z',
  '2026-10-18T19:00:00.000Z',
  '2026-10-18T23:30:00.000Z',
  '2026-12-31T23:59:59.999Z',
  '2026-10-05',
  '2026-10-27',
  '2026-10-03T10:00',
  '2026-10-03T10:00:00',
  '2026-10-25T01:30',
  '2026-03-29T01:30',
  '2026-10-04 08:15:00',
  '2026-10-02T12:00:00+02:00',
  '2026-10-02T12:00:00.5-0130',
  '2027-01-01T00:00:00Z',
  '2025-06-01T12:00:00.000Z',
  'garbage',
  '',
  5,
  0,
  1.5e12,
  1792800000000.7,
  true,
  false,
  ['2026-10-03T10:00:00.000Z'],
  ['a', 'b'],
  {},
  null,
]
const TITLES = ['Demo', 'Paint', 'Worktop', '', '  ', 'Électrics', '漢字', 'Splashback', 'Run it']
const DONES = [true, false, 1, 0, 'yes', '', null, undefined]

// The trackers a step may link to (as project.js's bench has them), and one
// URI held by two records (the first is read).
function pool(now) {
  const day = (n) => dayFrom(now, n)
  const daily = (target) => ({ type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: target, cadence: { frequency: 'daily' } })
  const t = {
    run: trackerOf('number', 'run', { name: 'Run', unit: 'km', scale: 1, inputMethod: 'value', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } } }),
    waterMet: trackerOf('number', 'water-met', { name: 'Water', inputMethod: 'counter', unit: 'gl', scale: 0, goal: daily(8) }),
    waterShort: trackerOf('number', 'water-short', { name: 'Water', inputMethod: 'counter', unit: 'gl', scale: 0, goal: daily(8) }),
    floss: trackerOf('number', 'floss', { name: 'Floss', inputMethod: 'toggle', scale: 0, goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } } }),
    weight: trackerOf('number', 'weight', { name: 'Weight', inputMethod: 'value', unit: 'kg', scale: 1, goal: { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 700, startValue: 800 } }),
    garden: trackerOf('list', 'garden', { name: 'Garden', inputMethod: 'note', goal: { type: 'reach', basis: 'count', aggregation: 'sum', targetValue: 3, cadence: { frequency: 'weekly' } } }),
    reading: trackerOf('time', 'reading', { name: 'Reading', inputMethod: 'clock', goal: { type: 'limit', targetValue: 3600, cadence: { frequency: 'daily' } } }),
    sleep: trackerOf('number', 'sleep', { name: 'Sleep', inputMethod: 'value', unit: 'h', scale: 1, goal: { type: 'range', min: 70, max: 90 } }),
    open: trackerOf('number', 'open', { name: 'Open', inputMethod: 'value', scale: 0 }),
    leftover: trackerOf('number', 'leftover', { name: '', inputMethod: 'value', scale: 0, goal: {} }),
    named: trackerOf('number', 'named', { name: 5, inputMethod: 'counter', scale: 0, goal: daily(2) }),
    pulse: trackerOf('number', 'pulse', { name: 'Pulse', goal: { type: 'streak', cadence: { frequency: 'daily' } } }, { space: SPACE_A }),
  }
  const twin = { ...trackerOf('number', 'water-met', { name: 'Twin', inputMethod: 'counter', scale: 0 }), uri: t.waterMet.uri }
  const entries = {
    [t.run.uri]: [entryOf(t.run, { date: day(-1), value: 141 }), entryOf(t.run, { date: day(0), value: 52 })],
    [t.waterMet.uri]: [entryOf(t.waterMet, { date: day(-1), value: 8 }), entryOf(t.waterMet, { date: day(0), value: 9 })],
    [t.waterShort.uri]: [entryOf(t.waterShort, { date: day(0), value: 3 })],
    [t.floss.uri]: [1, 2, 3].map((n) => entryOf(t.floss, { date: day(-n), value: 1 })).concat([entryOf(t.floss, { date: day(0), value: 1 })]),
    [t.weight.uri]: [entryOf(t.weight, { date: day(-3), value: 712 }), entryOf(t.weight, { date: day(-1), value: 698 })],
    [t.garden.uri]: [entryOf(t.garden, { date: day(0), value: 1, note: 'Beds' })],
    [t.reading.uri]: [entryOf(t.reading, { date: day(0), value: 1500 })],
    [t.sleep.uri]: [],
    [t.open.uri]: [entryOf(t.open, { date: day(0), value: 4 })],
    [t.leftover.uri]: [],
    [t.named.uri]: [entryOf(t.named, { date: day(0), value: 2 })],
    [t.pulse.uri]: [entryOf(t.pulse, { date: day(0), value: 1 })],
  }
  return { trackers: [...Object.values(t), twin], entries, missing: uriOf('number', 'gone-for-good') }
}

/* ---- js-project-steps-titles ------------------------------------------------- */

const PIECES = ['a', 'B', ' ', '  ', ' ', '\t', '\n', ' ', '﻿', '​', '\u0085', '漢', 'é', 'é', '😀', '👩‍👩‍👧', '🇬🇧', '🏃🏽‍♀️', 'ស្រី', 'क्ष', 'ا', '.', '/', 'Paint']

function titlesFixture(P, fail, { times = 1 } = {}) {
  const r = random(2711)
  const inputs = [
    '漢'.repeat(200),
    '  Paint  ',
    'a'.repeat(250),
    'a'.repeat(199),
    'a'.repeat(200),
    'a'.repeat(201),
    ` ${'a'.repeat(200)} `,
    `${'a'.repeat(199)} b`,
    `${'a'.repeat(199)}  `,
    '😀'.repeat(101),
    '😀'.repeat(100),
    `${'a'.repeat(398)}é`,
    `${'a'.repeat(397)}é`,
    `${'a'.repeat(397)}😀`,
    `${'漢'.repeat(132)}ab`,
    '👩‍👩‍👧'.repeat(30),
    'ស្រី'.repeat(60),
    ' Paint ',
    '﻿Paint​',
    '\u0085Paint',
    '',
    ' ',
    null,
  ]
  for (let i = 0; i < 100 * times; i++) {
    const n = r.pick([1, 5, 30, 120, 199, 200, 201, 230, 260])
    let s = ''
    const heavy = r.chance(0.3)
    for (let k = 0; k < n; k++) s += heavy ? r.pick(PIECES) : r.chance(0.85) ? 'abcdefg'[r.int(0, 6)] : r.pick(PIECES)
    inputs.push(s)
  }
  const run = { uri: 'u1', value: { name: 'Run' } }
  const labels = [
    '14.1 / 20 km',
    '13 day streak',
    '1 week streak',
    '2 month streak',
    '5 days streak',
    '13 day streaks',
    'x13 day streak',
    '_13 day streak',
    '13 day streak!',
    '13 day streak_',
    '(13 day streak)',
    '١٣ day streak',
    '13 day streak',
    '13  day streak',
    '1 day streak and 2 week streak',
    '14.1 / 20 km · 3 day streak',
    'a/b / c d',
    ' / x',
    'x / ',
    'x /  y',
    'x / y',
    '  14.1 / 20 km  ',
    '6 / 8 glasses',
    '0 day streak',
    '007 day streak',
    '1h 06m / 2h',
    '漢 / 字',
    '😀 / 😀 3 week streak',
    '',
    null,
  ]
  const TOKENS = ['13', '1', '007', ' ', '/', ' / ', 'day', 'week', 'month', 'streak', ' streak', 'km', 'x', '_', '!', '.', ' ', '١٣', 'é', '😀', 'days', '-']
  for (let i = 0; i < 90 * times; i++) {
    let s = ''
    const n = r.int(1, 9)
    for (let k = 0; k < n; k++) s += r.pick(TOKENS) + (r.chance(0.5) ? ' ' : '')
    labels.push(s)
  }
  return {
    about:
      'projectSteps.js: titles, each [s, clampStepTitle(s), renameStep([{ id: "a", title: "" }], "a", s)[0].title] (s null is null); labels, each [label, linkedLine({ linked: true, trackerUri: "u1", goalStatus: { label } }, [{ uri: "u1", value: { name: "Run" } }]), the same with done: true].',
    titles: inputs.map((s) => [s, P.clampStepTitle(s), P.renameStep([{ id: 'a', title: '' }], 'a', s)[0].title]),
    labels: labels.map((label) => [
      label,
      P.linkedLine({ linked: true, trackerUri: 'u1', goalStatus: { label } }, [run]),
      P.linkedLine({ linked: true, done: true, trackerUri: 'u1', goalStatus: { label } }, [run]),
    ]),
  }
}

/* ---- js-project-steps-model -------------------------------------------------- */

// check-timeprojgame's PROJECT, and moments around its dates.
const MOMENTS = [
  [2026, 9, 18, 20, 20],
  [2026, 9, 25, 1, 30],
  [2026, 10, 28, 9, 0],
  [2026, 11, 3, 12, 0],
  [2026, 6, 11, 0, 0],
  [2026, 2, 29, 1, 30],
]

function drawStep(r, i, uris) {
  if (r.chance(0.05)) return r.pick([5, 'str', [], true, 0, ''])
  const m = {}
  if (r.chance(0.92)) m.id = `s${i}`
  if (r.chance(0.85)) m.title = r.pick(TITLES)
  if (r.chance(0.6)) m.order = r.pick([0, 1, 2, 3, 5, -1, 1.5, '2', '', null, 'x'])
  const done = r.pick(DONES)
  if (done !== undefined) m.done = done
  if (r.chance(0.45)) m.trackerUri = r.chance(0.85) ? r.pick(uris) : r.pick(['', null, 5, ['x'], {}])
  if (r.chance(0.2)) m.weight = r.pick([1, 2, 3, 0, '2'])
  if (r.chance(0.45)) m.doneAt = r.pick(DATES)
  if (r.chance(0.45)) m.dueDate = r.pick(DATES)
  return m
}

function modelFixture(P, fail, { times = 1 } = {}) {
  const r = random(2712)
  const base = new Date(2026, 9, 18, 20, 20)
  const B = pool(base)
  const uris = [...new Set(B.trackers.map((t) => t.uri)), B.missing]
  const PROJECT = {
    name: 'Kitchen',
    startDate: new Date(2026, 6, 11).toISOString(),
    targetDate: new Date(2026, 10, 28).toISOString(),
    milestones: [
      { id: 'b', title: 'Electrics', order: 1, done: false, dueDate: new Date(2026, 9, 27).toISOString() },
      { id: 'a', title: 'Demo', order: 0, done: true, doneAt: new Date(2026, 6, 13).toISOString() },
      { id: 'c', title: 'Run it', order: 2, trackerUri: B.trackers[0].uri },
      { id: 'd', title: 'Gone', order: 3, trackerUri: 'at://me/to.atpota.tracker.number/gone' },
    ],
  }
  const cases = [
    { name: 'check-timeprojgame PROJECT', value: PROJECT, ctx: 'run only', moment: 0, ctxNow: null },
    { name: 'no start', value: { ...PROJECT, startDate: undefined }, ctx: 'run only', moment: 0, ctxNow: null },
    { name: 'past its date', value: PROJECT, ctx: 'run only', moment: 3, ctxNow: null },
    { name: 'all done', value: { ...PROJECT, milestones: [{ id: 'a', done: true }, { id: 'b', done: true }] }, ctx: 'all', moment: 0, ctxNow: null },
    { name: 'no steps', value: { name: 'Empty', startDate: PROJECT.startDate, targetDate: PROJECT.targetDate }, ctx: 'all', moment: 0, ctxNow: null },
    { name: 'store order', value: { name: 'P', milestones: [{ id: 'A', title: 'A', order: 2 }, { id: 'B', title: 'B', order: 0 }, { id: 'C', title: 'C', order: 1 }] }, ctx: 'none', moment: 0, ctxNow: null },
    { name: 'not objects', value: { name: 'P', milestones: [5, 'ab', [], { id: 'a', done: true, doneAt: '2026-10-01T09:00:00.000Z' }, true, 0] }, ctx: 'all', moment: 0, ctxNow: null },
    { name: 'empty', value: {}, ctx: 'all', moment: 0, ctxNow: null },
  ]
  for (let i = 0; i < 120 * times; i++) {
    const count = r.pick([0, 1, 2, 3, 4, 5, 6, 8])
    const value = { name: `P${i}`, milestones: Array.from({ length: count }, (_, k) => drawStep(r, k, uris)) }
    if (r.chance(0.6)) value.startDate = r.pick(DATES)
    if (r.chance(0.7)) value.targetDate = r.pick(DATES)
    cases.push({ name: `drawn ${i}`, value, ctx: 'drawn', moment: r.int(0, MOMENTS.length - 1), ctxNow: r.chance(0.3) ? r.int(0, MOMENTS.length - 1) : null })
  }

  const out = []
  for (const c of cases) {
    const list = c.value.milestones
    if (Array.isArray(list) && list.includes(null)) fail(`${c.name}: a null step, which resolveMilestones throws on`)
    for (const d of [c.value.startDate, c.value.targetDate, ...(Array.isArray(list) ? list.flatMap((m) => [m?.doneAt, m?.dueDate]) : [])]) {
      if (typeof d === 'number' && Math.abs(d) > 253402300799999) fail(`${c.name}: a date past the year 9999`)
    }
    const now = new Date(...MOMENTS[c.moment])
    let drop = []
    let unloaded = []
    if (c.ctx === 'run only') {
      drop = B.trackers.map((_, k) => k).filter((k) => k !== 0)
    } else if (c.ctx === 'none') {
      drop = B.trackers.map((_, k) => k)
      unloaded = Object.keys(B.entries)
    } else if (c.ctx === 'drawn') {
      drop = B.trackers.map((_, k) => k).filter(() => r.chance(0.15))
      unloaded = Object.keys(B.entries).filter(() => r.chance(0.15))
    }
    const trackers = B.trackers.filter((_, k) => !drop.includes(k))
    const entriesByTracker = Object.fromEntries(Object.entries(B.entries).filter(([uri]) => !unloaded.includes(uri)))
    if (c.ctx === 'run only') for (const k of Object.keys(entriesByTracker)) if (k !== B.trackers[0].uri) delete entriesByTracker[k]
    const ctx = { trackers, entriesByTracker }
    if (c.ctxNow != null) ctx.now = new Date(...MOMENTS[c.ctxNow])
    const project = trackerOf('project', 'p0', c.value)
    const model = pinned(now.getTime(), () => P.stepsModel(project, ctx))
    const finish = P.finishByWords(project, now)
    const pace = pinned(now.getTime(), () => P.paceLine(project, ctx, now))
    out.push({
      name: c.name,
      value: c.value,
      now: now.getTime(),
      ctxNow: ctx.now ? ctx.now.getTime() : null,
      drop,
      unloaded: Object.keys(B.entries).filter((u) => !(u in entriesByTracker)),
      rows: model.rows.map((m) => [m.id ?? null, m.state, m.note, m.done]),
      counts: [model.done, model.total, P.stepsMeta(model)],
      finish: [finish.value, finish.set],
      pace,
    })
  }
  return {
    about:
      'projectSteps.js#stepsModel, #stepsMeta, #finishByWords and #paceLine of projects (the first eight named, the rest drawn), in London. pool: the trackers a step may link to (persisted form; the last shares the second one\'s URI), entries: their entries by URI. Each case: value, the project record\'s value; now, the moment (ms) the clock is pinned to; ctxNow, the ctx.now handed over (ms) or null; drop, the indexes of pool trackers left out of the context; unloaded, the URIs whose entries are left out. rows: stepsModel(project, ctx).rows, each [id, state, note, done]; counts: [done, total, stepsMeta(model)]; finish: finishByWords(project, now) as [value, set]; pace: paceLine(project, ctx, now).',
    pool: B.trackers.map(persisted),
    entries: B.entries,
    cases: out,
  }
}

/* ---- js-project-steps-links -------------------------------------------------- */

const NAMES = ['Run', 'run', 'Reading', 'Éclair', 'apple', 'Zebra', 'Water', 'Water', '', 'Ötzi', 'b', 'B', '10 km', '2 km', 'Floss', 'Meditate']
const GOALS = [
  undefined,
  null,
  {},
  { type: null },
  { type: 'streak', cadence: { frequency: 'daily' } },
  { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
  { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } },
  { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } },
  { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 700 },
  { type: 'reach', aggregation: 'sum', targetValue: 4000 },
  { type: 'reach', aggregation: 'mean', targetValue: 7, cadence: { frequency: 'daily' } },
  { type: 'range', min: 70, max: 90 },
  { type: 'limit', targetValue: 2, cadence: { frequency: 'daily' } },
  { type: 'hologram' },
  'reach',
]
const SUBSTRATES = ['number', 'number', 'number', 'time', 'list', 'dataset', 'game', 'project']

function linksFixture(P, fail, { times = 1 } = {}) {
  const r = random(2713)
  const pools = []
  // check-timeprojgame's own.
  const RUN = { substrate: 'number', uri: 'at://me/to.atpota.tracker.number/run', value: { name: 'Run', unit: 'km', scale: 1, inputMethod: 'value', goal: GOALS[6] } }
  const MOOD = { substrate: 'number', uri: 'at://me/to.atpota.tracker.number/mood', value: { name: 'Mood', inputMethod: 'rating' } }
  const OLD = { substrate: 'number', uri: 'at://me/to.atpota.tracker.number/old', value: { name: 'Old', archivedAt: 'x', goal: GOALS[4] } }
  const SPACE_T = { substrate: 'number', uri: 'at://me/space/to.atpota.tracker.personal/self/me/to.atpota.tracker.number/p', space: 'at://me/space/to.atpota.tracker.personal/self', value: { name: 'Pulse', goal: GOALS[4] } }
  const PROJECT = { substrate: 'project', uri: 'at://me/to.atpota.tracker.project/k', value: { name: 'Kitchen', milestones: [] } }
  pools.push({ trackers: [RUN, MOOD, OLD, SPACE_T, PROJECT], wheres: [{ projectUri: PROJECT.uri }, { space: SPACE_T.space }, {}] })
  for (let i = 0; i < 45 * times; i++) {
    const n = r.int(0, 9)
    const trackers = []
    for (let k = 0; k < n; k++) {
      const substrate = r.pick(SUBSTRATES)
      const space = r.chance(0.25) ? r.pick([SPACE_A, SPACE_B]) : null
      const value = { name: r.pick(NAMES) }
      if (substrate === 'number') value.inputMethod = r.pick(['value', 'counter', 'toggle', 'rating'])
      if (r.chance(0.6)) value.unit = r.pick(['km', 'gl', 'kg', ''])
      if (r.chance(0.5)) value.scale = r.pick([0, 1, 2])
      const goal = r.pick(GOALS)
      if (goal !== undefined) value.goal = goal
      if (r.chance(0.15)) value.archivedAt = r.pick(['2026-09-01T00:00:00.000Z', '', null, 0])
      if (r.chance(0.6)) value.color = r.pick(['brick', 'moss', '', 5, null])
      trackers.push(trackerOf(substrate, `t${k}`, value, { space, field: r.chance(0.7) }))
    }
    const wheres = [{}, { projectUri: trackers.length ? r.pick(trackers).uri : null }, { space: SPACE_A }, { space: SPACE_B, projectUri: null }, { space: '' }]
    pools.push({ trackers, wheres })
  }
  const cases = []
  pools.forEach((p, i) => {
    for (const w of p.wheres) {
      const got = P.linkCandidates(p.trackers, w)
      if (got.some((c) => typeof c.name !== 'string')) fail('a candidate name that is no string')
      cases.push({
        pool: i,
        projectUri: w.projectUri ?? null,
        space: w.space ?? null,
        candidates: got.map((c) => [c.uri, c.name, c.goal, c.color ?? null, P.linkedTitle(c)]),
      })
    }
  })
  const dests = [null, '', SPACE_A, SPACE_B, `${SPACE_A}/`, 'at://did:plc:other/space/to.atpota.tracker.personal/self']
  const targets = [uriOf('number', 'run'), uriOf('number', 'p', SPACE_A), uriOf('number', 'p', SPACE_B), SPACE_A, 'at://did:plc:other/space/to.atpota.tracker.personal/self/did:plc:other/to.atpota.tracker.number/q', '', 'garbage', 'at://x']
  const pairs = []
  for (const d of dests) for (const u of targets) pairs.push([d, u, P.canLinkFrom(d, u)])
  return {
    about:
      'projectSteps.js#linkCandidates of drawn pools of trackers (persisted form; check-timeprojgame\'s first), each case: pool, the index of its pool; projectUri and space (null for none); candidates [uri, name, goal, color (null for none), linkedTitle(candidate)] in order. pairs: [dest, uri, canLinkFrom(dest, uri)].',
    pools: pools.map((p) => p.trackers.map(persisted)),
    cases,
    pairs,
  }
}

/* ---- js-project-steps-drafts ------------------------------------------------- */

function drawRow(r, id) {
  const row = { id }
  if (r.chance(0.9)) row.title = r.pick(TITLES.concat(['A step', '漢'.repeat(12)]))
  if (r.chance(0.5)) row.done = r.pick([true, false, 'yes', 1])
  if (r.chance(0.3)) row.doneAt = r.pick(['2026-10-01T09:00:00.000Z', 'x', 5])
  if (r.chance(0.35)) row.trackerUri = r.pick([uriOf('number', 'run'), uriOf('list', 'garden'), '', null, 5])
  if (r.chance(0.4)) row.order = r.int(0, 5)
  if (r.chance(0.3)) row.weight = r.pick([1, 2])
  if (r.chance(0.3)) row.dueDate = '2026-11-01T09:00:00.000Z'
  if (r.chance(0.1)) row.extra = { kept: true }
  return row
}

function draftsFixture(P, fail, { times = 1 } = {}) {
  const r = random(2714)
  const sequences = []
  // check-timeprojgame's sequence first.
  {
    const ops = []
    let steps = [{ id: 'a', title: 'A', done: true, doneAt: 'x' }, { id: 'b', title: 'B', done: false }]
    const start = steps
    const step = (op, next, extra = {}) => {
      steps = next
      ops.push({ op, ...extra, steps: next, untitled: next.map((m) => P.untitled(m)) })
    }
    step(['add', 'c', '', null], P.addStep(steps, { id: 'c', title: '' }))
    step(['rename', 'c', 'C'], P.renameStep(steps, 'c', 'C'))
    const removed = P.removeStep(steps, 'b')
    step(['remove', 'b'], removed.steps, { removed: removed.removed, index: removed.index })
    step(['restore', removed.index], P.restoreStep(steps, removed.removed, removed.index), { with: removed.removed })
    step(['restore', 0], P.restoreStep(steps, steps[0], 0), { with: steps[0] })
    step(['move', 'a', 1], P.moveStep(steps, 'a', 1))
    step(['link', 'a', uriOf('number', 'run')], P.linkStep(steps, 'a', uriOf('number', 'run')))
    step(['link', 'a', ''], P.linkStep(steps, 'a', ''))
    sequences.push({ start, ops })
  }
  {
    const start = new Array(100).fill({ id: 'x' })
    sequences.push({ start, ops: [{ op: ['add', 'y', '', null], steps: P.addStep(start, { id: 'y' }), untitled: null }] })
  }
  const IDS = ['a', 'b', 'c', 'd', 'e', 'zz']
  for (let i = 0; i < 70 * times; i++) {
    const n = r.int(0, 5)
    const start = Array.from({ length: n }, () => drawRow(r, r.pick(IDS)))
    let steps = start
    const ops = []
    const count = r.int(1, 8)
    let lastRemoved = null
    for (let k = 0; k < count; k++) {
      const kind = r.pick(['add', 'rename', 'remove', 'restore', 'move', 'link', 'unlink'])
      const id = r.pick(IDS)
      if (kind === 'add') {
        const title = r.pick(['', 'New', '  ', '漢'.repeat(140)])
        const uri = r.pick([null, '', uriOf('number', 'run')])
        steps = P.addStep(steps, { id, title, trackerUri: uri || undefined })
        ops.push({ op: ['add', id, title, uri], steps, untitled: steps.map((m) => P.untitled(m)) })
      } else if (kind === 'rename') {
        const title = r.pick(['', 'Renamed', '  spaced  ', '漢'.repeat(201), null])
        steps = P.renameStep(steps, id, title)
        ops.push({ op: ['rename', id, title], steps, untitled: steps.map((m) => P.untitled(m)) })
      } else if (kind === 'remove') {
        const got = P.removeStep(steps, id)
        steps = got.steps
        if (got.removed) lastRemoved = got
        ops.push({ op: ['remove', id], steps, removed: got.removed, index: got.index, untitled: steps.map((m) => P.untitled(m)) })
      } else if (kind === 'restore') {
        const removed = lastRemoved && r.chance(0.8) ? lastRemoved.removed : r.chance(0.5) ? null : drawRow(r, r.pick(IDS))
        const index = r.pick([lastRemoved?.index ?? 0, 0, 1, -1, 99, null])
        steps = P.restoreStep(steps, removed, index ?? undefined)
        ops.push({ op: ['restore', index], with: removed, steps, untitled: steps.map((m) => P.untitled(m)) })
      } else if (kind === 'move') {
        const dir = r.pick([-1, 1, -2, 2, 0])
        steps = P.moveStep(steps, id, dir)
        ops.push({ op: ['move', id, dir], steps, untitled: steps.map((m) => P.untitled(m)) })
      } else {
        const uri = kind === 'link' ? r.pick([uriOf('number', 'run'), uriOf('time', 'reading')]) : r.pick(['', null])
        steps = P.linkStep(steps, id, uri)
        ops.push({ op: ['link', id, uri], steps, untitled: steps.map((m) => P.untitled(m)) })
      }
    }
    sequences.push({ start, ops })
  }
  for (const s of sequences) {
    for (const row of [...s.start, ...s.ops.flatMap((o) => [...o.steps, o.removed, o.with].filter(Boolean))]) {
      if (typeof row.id !== 'string' || (row.title !== undefined && typeof row.title !== 'string')) fail('a draft row whose id or title is no string')
    }
  }
  return {
    about:
      'projectSteps.js\'s draft edits as sequences: start, the draft; each op in order, op [kind, ...args] (add [id, title, trackerUri], rename [id, title], remove [id], restore [index] with `with` the step put back, move [id, dir], link [id, trackerUri]), steps the draft after it, untitled the untitled() of each of its rows (null: not asked), and for remove the step removed (absent for none) and its index.',
    sequences,
  }
}

/* ---- registration ------------------------------------------------------------ */

const LONDON_ZONE = 'Europe/London'
const FIXTURES = {
  'js-project-steps-titles': { run: titlesFixture },
  'js-project-steps-model': { run: modelFixture, depth: 3 },
  'js-project-steps-links': { run: linksFixture, depth: 3 },
  'js-project-steps-drafts': { run: draftsFixture, depth: 3 },
}

async function run(name, load, fail, more) {
  const P = await steps(load, fail)
  entrySeq = 0
  return FIXTURES[name].run(P, fail, more)
}

export default function register({ fixture, load, fail }) {
  for (const [name, { zone = LONDON_ZONE, locale = 'en_US', depth = 2 }] of Object.entries(FIXTURES)) {
    fixture(name, () => run(name, load, fail), { zone, locale, depth })
  }
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws. Nothing here writes a file. A script outside the repo
 * imports this, writes each answer as `<name>.json` into a scratch folder,
 * and runs the suite with TRACKERKIT_PROJECT_STEPS_FIXTURES naming that
 * folder (ProjectStepsTests.swift), each in a process whose TZ is London.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1 }) {
  return run(name, load, fail, { times })
}

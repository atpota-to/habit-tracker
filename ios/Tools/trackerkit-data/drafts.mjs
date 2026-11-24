// F-drafts (05 §4.2 step 4, §5.2; unit 2j): what the web's own
// trackerDraft.js answers, so Drafts (Util/Forms/TrackerDraft.swift) is held
// to the JS row by row.
//
//   js-drafts-build.json    drafts (the bench's twelve buildFields cases, its
//                           other drafts, and drawn ones) with buildFields,
//                           blockerFor, withDefaultGoal, summaryLine,
//                           previewReading, specReadBack, namePlaceholder,
//                           previewPace, draftGoalPeriod and the glyph
//                           draftAsTracker gives
//   js-drafts-spec.json     spec texts (the bench's, and the lines
//                           serializeSpec writes for drawn drafts, cut and
//                           added to) through parseSpec, draftFromSpec,
//                           buildFields and specReadBack
//   js-drafts-presets.json  draftFromPreset and presetFields over every
//                           preset of the catalogue, every first-run idea's,
//                           and drawn presets
//   js-drafts-parts.json    the smaller exports: clampText, graphemesOf,
//                           cleanRating, the category helpers, the quick-pick
//                           and step serializers, the kinds (OPTION_GROUPS,
//                           presetFor, optionForPreset, NOTE_PRESET),
//                           applyPreset, pickPreset, withConnection, the limits
//
// Every drawn case comes from a seeded generator (mulberry32), so a second
// run writes the same bytes. `now` is the bench's T0 (19 September 2026,
// 09:00 London) for drafts and specs, and §2.33.4's moment (18 October 2026,
// 20:20 London) for presets.
//
// How values are spelled: a key the JS left undefined is left out (a draft
// with no visibility has no `visibility`). A record key the JS made with
// generateRkey() (a TID, 13 base32 characters) is written `*new*`, the id
// the Swift side's `newId` hands out: the drawn rows' own ids are `id-…`,
// which no TID looks like. -0 is written 0. A drawn value is one a Swift
// draft can hold (05 §2.2's notes on where the port is narrower): no scale
// with a fraction, no input method, entry mode or result mode this app does
// not know, text where the JS would throw on anything else.
//
// The Swift suite that reads these is TrackerDraftTests
// (JSDraftsFixture.swift).

const DID = 'did:plc:test'
const NS = 'to.atpota.tracker'
const T0 = [2026, 8, 19, 9, 0]
const PINNED = [2026, 9, 18, 20, 20]
const NEW = '*new*'
const TID = /^[234567a-z]{13}$/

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

// A key left out of an object.
const ABSENT = Symbol('absent')
const obj = (pairs) => Object.fromEntries(pairs.filter(([, v]) => v !== ABSENT))
const ONCE = { times: 1, seed: 0 }

// A JS answer as JSON holds it: undefined keys left out, -0 as 0, and the
// ids generateRkey made as `*new*`.
function renew(v) {
  if (typeof v === 'number') return Object.is(v, -0) ? 0 : v
  if (Array.isArray(v)) return v.map(renew)
  if (v && typeof v === 'object') {
    const out = {}
    for (const [k, x] of Object.entries(v)) {
      if (x === undefined) continue
      out[k] = k === 'id' && typeof x === 'string' && TID.test(x) ? NEW : renew(x)
    }
    return out
  }
  return v
}

// Runs the JS on one case: a throw stops the run, naming the case.
function run(fail, what, fn) {
  try {
    return fn()
  } catch (err) {
    return fail(`${what} threw (${err?.message || err}): the generator drew a case no writer makes`)
  }
}

// Stops when trackerDraft.js exports a name this file does not read, so a
// new function cannot go unported unnoticed.
const READ = [
  'EMPTY_DRAFT', 'emptyPreset', 'deserializePresets', 'serializePresets', 'graphemesOf', 'clampText', 'MAX_RATING_LABELS',
  'RATING_LABEL_MAX_GRAPHEMES', 'RATING_LABEL_MAX_BYTES', 'cleanRating', 'serializeMilestones', 'MAX_CATEGORIES',
  'CATEGORY_MAX_CHARS', 'CATEGORY_MAX_BYTES', 'clampCategory', 'addCategory', 'cleanCategories', 'cleanChoices',
  'buildFields', 'blockerFor', 'withDefaultGoal', 'NOTE_PRESET', 'OPTION_GROUPS', 'optionForPreset', 'presetFor',
  'applyPreset', 'pickPreset', 'withConnection', 'draftFromSpec', 'specReadBack', 'draftFromPreset', 'presetFields',
  'draftGoalPeriod', 'previewPace', 'summaryLine', 'previewReading', 'namePlaceholder',
]
function readsAll(fail, module) {
  for (const name of Object.keys(module)) if (!READ.includes(name)) fail(`trackerDraft.js exports ${name}, which drafts.mjs does not read: add its rows, and its port`)
  for (const name of READ) if (!(name in module)) fail(`trackerDraft.js no longer exports ${name}`)
}

/* ---- drawn drafts ---------------------------------------------------------- */

const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const METHODS = {
  number: ['toggle', 'counter', 'value', 'rating'],
  time: ['clock'],
  list: ['note', 'composer', 'choice'],
  dataset: ['form'],
  game: ['scorecard'],
  project: [],
}
const ALL_METHODS = ['toggle', 'counter', 'value', 'rating', 'timer', 'clock', 'note', 'composer', 'choice', 'form', 'scorecard']
const SPACE = `at://${DID}/space/${NS}.personal/self`
const WATER = `at://${DID}/${NS}.number/water`

const NAMES = [' Run ', 'Run', '', '  ', 'Évening walk', 'Water', 'Meditate', 'Reading', 'x'.repeat(70), 'Garden log', '読書', 'Darts', 'Kitchen reno', 'Mood', 'Weight', 'Sleep']
const TEXTS = ['', '', ' ', ' Out the door ', 'A line\nand more', 'How far did you run?', ' Tabs\t']
const ICONS = ['', '', '', '🏃', '💧', '📚', '✍️']
const COLORS = ['', '', 'grey', 'brick', 'Slate', ' moss ', '#3E6CA0', 'teal', 'Grey', 'kraft', 'none', 'plum']
const DIRTY = [' Papers ', 'Papers', '', '   ', 'x'.repeat(50), '読'.repeat(40), ...Array.from({ length: 70 }, (_, i) => `c${i % 66}`)]
const LISTS = [
  [], [' Fiction ', '', 'Papers'], [' Pasta', ''], DIRTY, [null, 0, 'Solo', ' Co-op﻿', 'solo', 'Solo'], ['x'.repeat(50)], ['読'.repeat(40)],
  ['😀'.repeat(45)], ['👨‍👩‍👧'.repeat(6)], Array.from({ length: 70 }, (_, i) => `c${i}`), ['Deep work', 'Admin', 'deep work'], ['ស្រី'.repeat(30)],
]
const UNITS = [ABSENT, ABSENT, ' km ', 'km', '', '  ', 'glasses', '$']
const SCALES = [ABSENT, ABSENT, 0, 1, 2, 3, 6, '1', '2', 9, -2, null]
const STEPS = [ABSENT, ABSENT, 1, 2, 2.7, '3', '2.7', 0, -4, 'x', null, 1000, 0.5]
const FIGURES = ['3', '', ' 2.5 ', 'x', '0x10', '1e2', '-1.5', '2.675', '1.005', '0', '12', '  ', '7.25', 'Infinity', '2.']
const RATINGS = [
  ABSENT, { min: 1, max: 5 }, { min: '1', max: '5', labels: ['', ' low ', ''] }, { min: '1.7', max: 5, labels: ['', ''] }, { min: 3, max: 1 },
  { min: 0, max: 20, labels: Array.from({ length: 21 }, (_, i) => `s${i}`) }, { min: 1, max: 3, labels: ['x'.repeat(30), '読'.repeat(20), 'ok'] },
  { min: null, max: 4 }, { max: 5 }, {}, { min: 1, max: 5, labels: [' a ', '😀'.repeat(15), '👨‍👩‍👧'.repeat(3)] }, { min: -2, max: 2, labels: [] },
]
const FIELD_TYPES = ['number', 'text', 'choice', 'rating', 'duration', 'toggle']
const EXPRS = ['reps * weight', 'reps * done', 'lift * 2', '', '  ', 'reps +', '(reps + sets) / 2', 'weight * 1.5', 'x', 'score - par', 'reps * reps']
const CONNECTIONS = [
  {}, { collection: '' }, { collection: '   ' }, { collection: ' app.bsky.feed.post ', metric: 'count' }, { collection: 'fm.teal.alpha.feed.play' },
  { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: ' artistName ', dateField: 'playedTime' },
  { collection: 'com.example.thing', metric: 'sum', field: 'amount', dateField: ' when ' },
  { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ id: 'id-c1', path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }, { id: 'id-c2', path: ' ', op: 'eq', equals: 'x' }, { path: 'reply', op: 'absent' }, { path: 'langs', equals: '' }, { path: 'text', op: 'contains', equals: 'run' }] },
  { metric: 'count', dateField: 'createdAt' }, { collection: 'app.bsky.feed.like', connectedAt: '2020-01-01T00:00:00.000Z', backfilledAt: '2020-01-02T00:00:00.000Z' },
  { collection: 'app.bsky.feed.post', metric: '' }, { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' },
]
const TARGETS = [200, 0, -5, '30', 2.5, 1800, 55, 20, null, ABSENT, 1e21, 7, 3600, 12345]

function drawGoal(r) {
  switch (r.int(0, 12)) {
    case 0: case 1: case 2:
      return null
    case 3:
      return r.pick([{ type: null }, {}, { type: 'mystery', targetValue: 5 }, { type: '' }])
    case 4: case 5: case 6:
      return obj([
        ['type', 'reach'],
        ['targetValue', r.pick(TARGETS)],
        ['aggregation', r.pick([ABSENT, 'sum', 'mean', 'latest'])],
        ['period', r.pick([ABSENT, ABSENT, 'week', 'day', 'month', 'rolling'])],
        ['scope', r.pick([ABSENT, 'current'])],
        ['basis', r.pick([ABSENT, 'value', 'count'])],
        ['direction', r.pick([ABSENT, 'decrease'])],
      ])
    case 7: case 8:
      return { type: 'streak', cadence: obj([['frequency', r.pick([ABSENT, 'daily', 'weekly', 'monthly', 'yearly'])], ['timesPerPeriod', r.pick([ABSENT, 1, 3, '2', 0, 2.5])]]) }
    case 9: case 10:
      return obj([['type', 'limit'], ['targetValue', r.pick(TARGETS)], ['direction', r.pick([ABSENT, 'decrease'])], ['cadence', { ...obj([['frequency', r.pick([ABSENT, 'daily', 'weekly'])]]) }]])
    case 11:
      return { type: 'range', min: 1, max: 2 }
    default:
      return { type: 'reach', targetValue: r.pick([1800, 3600, 900]), aggregation: 'sum', period: r.pick(['day', 'week']) }
  }
}

function drawField(r, k) {
  return {
    id: r.pick(['', `id-f${k}`]),
    key: r.pick(['', '', 'reps', ' weight ', 'score', 'done']),
    label: r.pick(['', ' Reps ', 'Lift', 'Rep Max (kg)', 'Größe', '読み', 'Reps', 'Done', '  ', 'Weight', 'Score']),
    type: r.pick(FIELD_TYPES),
    unit: r.pick(['', ' kg ', 'min']),
    scale: r.pick([0, 0, 1, '2', 9, -1]),
    rating: r.pick([{ min: 1, max: 5, labels: [] }, { min: '0', max: '10', labels: ['', 'bad', ''] }, { min: null, max: 3, labels: [' x '] }, { min: 2, max: 4, labels: [] }]),
    vocabulary: r.pick([[], ['A', ' B ', '', '  '], ['Red']]),
    required: r.chance(0.3),
  }
}

function drawRollup(r, k) {
  return obj([
    ['id', r.pick(['', `id-r${k}`])],
    ['key', r.pick(['', '', 'volume', ' load '])],
    ['label', r.pick(['', 'Volume', ' Load ', '% complete'])],
    ['expr', r.pick(EXPRS)],
    ['unit', r.pick([ABSENT, ABSENT, ' kg ', 'k'.repeat(40)])],
    ['scale', r.pick([ABSENT, ABSENT, 1, '2', 9, -1, 'x', null])],
  ])
}

function drawConfig(r, substrate) {
  const c = {}
  const put = (k, v) => {
    if (v !== ABSENT) c[k] = v
  }
  const parts = new Set([substrate || r.pick(SUBSTRATES)])
  if (r.chance(0.15)) parts.add(r.pick(SUBSTRATES))
  const rows = (draw, max) => Array.from({ length: r.int(0, max) }, (_, k) => draw(r, k))
  for (const part of parts) {
    if (part === 'number') {
      put('unit', r.pick(UNITS))
      put('scale', r.pick(SCALES))
      put('step', r.pick(STEPS))
      if (r.chance(0.6)) {
        put('presets', rows((rr, k) => obj([
          ['id', rr.pick(['', `id-p${k}`])],
          ['label', rr.pick([ABSENT, '', ' Easy ', 'Long'])],
          ['value', rr.pick(FIGURES)],
          ['op', rr.pick(['set', 'add', 'x'])],
          ['note', rr.pick([ABSENT, ABSENT, ' n ', ''])],
        ]), 4))
      }
      put('rating', r.pick(RATINGS))
      put('polarity', r.pick([ABSENT, ABSENT, 'good', 'bad']))
    } else if (part === 'time') {
      put('categories', r.pick([ABSENT, ...LISTS]))
    } else if (part === 'list') {
      put('vocabulary', r.pick([ABSENT, ...LISTS]))
    } else if (part === 'dataset') {
      if (r.chance(0.9)) put('fields', rows(drawField, 4))
      if (r.chance(0.7)) put('rollups', rows(drawRollup, 3))
    } else if (part === 'game') {
      put('format', r.pick([ABSENT, 'solo', 'versus', 'Solo', '']))
      put('entryMode', r.pick([ABSENT, 'generic', 'cricket', '']))
      if (r.chance(0.9)) put('roundFields', rows(drawField, 3))
      if (r.chance(0.5)) put('rollups', rows(drawRollup, 2))
      put('scoring', r.pick([ABSENT, { key: 'score' }, { key: 'score', aggregation: 'mean', direction: 'low' }, { key: '' }, {}, { aggregation: 'sum' }, { key: 'strokes', aggregation: 'max' }, { key: 'score', aggregation: '', direction: null }]))
      put('resultMode', r.pick([ABSENT, 'derived', 'manual', 'none', '']))
    } else {
      put('milestones', rows((rr, k) => obj([
        ['id', rr.pick(['', `id-m${k}`])],
        ['title', rr.pick(['', ' Demo ', '  ', 'Paint', '漢'.repeat(200), 'a'.repeat(250), 'Type "The End"'])],
        ['trackerUri', rr.pick([ABSENT, ABSENT, '', WATER])],
      ]), 4))
      put('targetDate', r.pick([ABSENT, '2026-12-01', '2026-03-29', '2026-10-25', '']))
    }
  }
  return c
}

function drawDraft(r, i) {
  const substrate = r.chance(0.04) ? null : SUBSTRATES[i % SUBSTRATES.length]
  let inputMethod
  if (substrate == null) inputMethod = r.pick([null, 'value'])
  else if (r.chance(0.8)) inputMethod = METHODS[substrate].length ? r.pick(METHODS[substrate]) : null
  else inputMethod = r.pick([null, ...ALL_METHODS])
  return obj([
    ['substrate', substrate],
    ['inputMethod', inputMethod],
    ['presetId', r.pick([null, null, 'measurement', 'counter', 'note', 'project'])],
    ['name', r.pick(NAMES)],
    ['description', r.pick(TEXTS)],
    ['prompt', r.pick(TEXTS)],
    ['icon', r.pick(ICONS)],
    ['color', r.pick(COLORS)],
    ['visibility', r.pick([ABSENT, ABSENT, 'public', 'unlisted', 'private'])],
    ['engagement', r.pick(['', '', 'followers', 'nobody', 'everyone'])],
    ['space', r.pick([null, null, SPACE])],
    ['config', drawConfig(r, substrate)],
    ['connection', r.chance(substrate === 'number' ? 0.4 : 0.1) ? r.pick(CONNECTIONS) : null],
    ['connectionBackfill', r.chance(0.3)],
    ['goal', drawGoal(r)],
  ])
}

/* ---- js-drafts-build ------------------------------------------------------- */

// The bench's drafts (check-tracker-models "tracker draft"): the twelve
// buildFields cases, then the other drafts it asks about.
function benchDrafts(D) {
  const base = (p) => ({ ...D.EMPTY_DRAFT, name: ' Run ', ...p })
  const run = [
    ['1 number value', base({ substrate: 'number', inputMethod: 'value', visibility: 'public', color: 'brick', icon: '🏃', description: ' Out the door ', engagement: 'followers', config: { unit: ' km ', scale: '1', presets: [{ id: 'p', label: ' Easy ', value: '3', op: 'set' }, { id: 'q', value: '', op: 'add' }] }, goal: { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' } })],
    ['2 number counter', base({ substrate: 'number', inputMethod: 'counter', visibility: 'unlisted', color: 'grey', config: { unit: 'gl', step: '2.7', scale: 3, presets: [{ id: 'a', value: '2', op: 'add' }] } })],
    ['3 number toggle', base({ substrate: 'number', inputMethod: 'toggle', visibility: 'public', goal: { type: null } })],
    ['4 number rating', base({ substrate: 'number', inputMethod: 'rating', config: { rating: { min: '1', max: '5', labels: ['', ' low ', ''] } } })],
    ['5 time clock', base({ substrate: 'time', inputMethod: 'clock', config: { categories: [' Fiction ', '', 'Papers'] } })],
    ['6 list choice', base({ substrate: 'list', inputMethod: 'choice', config: { vocabulary: [' Pasta', ''] } })],
    ['7 list note', base({ substrate: 'list', inputMethod: 'note', config: { vocabulary: ['ignored'] } })],
    ['8 dataset', base({ substrate: 'dataset', inputMethod: null, config: { fields: [{ label: 'Lift', type: 'text' }, { label: 'Reps', type: 'number' }, { label: 'Done', type: 'toggle' }], rollups: [{ label: 'Load', expr: 'reps * done' }, { label: 'Bad', expr: 'lift * 2' }] } })],
    ['9 game solo', base({ substrate: 'game', inputMethod: 'scorecard', config: { format: 'solo', entryMode: 'generic', roundFields: [{ label: 'Score', type: 'number' }], scoring: { key: 'score' }, resultMode: 'none' } })],
    ['10 game cricket', base({ substrate: 'game', inputMethod: 'scorecard', config: { entryMode: 'cricket', roundFields: [] } })],
    ['11 project', base({ substrate: 'project', inputMethod: null, goal: { type: 'reach' }, config: { targetDate: '2026-12-01', milestones: [{ id: 'a', title: ' Demo ' }, { id: 'b', title: '', trackerUri: WATER }, { id: 'c', title: '  ' }] } })],
    ['12 number connection', base({ substrate: 'number', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' }, connectionBackfill: true })],
    ['no visibility', base({ substrate: 'number', inputMethod: 'toggle' })],
    ['only a number connects', base({ substrate: 'time', inputMethod: 'clock', connection: { collection: 'app.bsky.feed.post' } })],
    ['blank name', base({ name: ' ' })],
    ['dataset no columns', base({ substrate: 'dataset', config: { fields: [] } })],
    ['dataset unnamed column', base({ substrate: 'dataset', config: { fields: [{ label: '' }] } })],
    ['game no columns', base({ substrate: 'game', config: { roundFields: [] } })],
    ['game unnamed column', base({ substrate: 'game', config: { roundFields: [{ label: ' ' }] } })],
    ['named amount', base({ substrate: 'number', inputMethod: 'value' })],
    ['toggle no goal', base({ substrate: 'number', inputMethod: 'toggle', config: {} })],
    ['toggle bad', base({ substrate: 'number', inputMethod: 'toggle', config: { polarity: 'bad' } })],
    ['toggle with goal', base({ substrate: 'number', inputMethod: 'toggle', goal: { type: 'reach' } })],
    ['time categories', base({ substrate: 'time', inputMethod: 'clock', config: { categories: DIRTY } })],
    ['list choices', base({ substrate: 'list', inputMethod: 'choice', config: { vocabulary: DIRTY } })],
    ['timeprojgame linked step', { substrate: 'project', name: 'K', config: { milestones: [{ id: 'x', title: '', trackerUri: 'at://did:plc:test/to.atpota.tracker.number/run' }] } }],
    ['timeprojgame CJK step', base({ substrate: 'project', config: { milestones: [{ id: 'a', title: '漢'.repeat(200) }] } })],
    ['empty draft', { ...D.EMPTY_DRAFT }],
  ]
  return run.map(([name, draft]) => ({ name, draft: { ...D.EMPTY_DRAFT, ...draft } }))
}

// What each export answers for one draft. `label` is summaryLine's
// substrateLabel; `pace` is previewPace over the draft's goal with the
// arguments in `paceArgs`.
function answers(fail, D, G, name, draft, label, paceArgs) {
  const now = new Date(...T0)
  const withGoal = run(fail, `withDefaultGoal(${name})`, () => D.withDefaultGoal(draft))
  const pace = run(fail, `previewPace(${name})`, () => D.previewPace(draft.goal, ...paceArgs))
  return {
    name,
    draft,
    fields: renew(run(fail, `buildFields(${name})`, () => D.buildFields(draft, { now }))),
    blocker: run(fail, `blockerFor(${name})`, () => D.blockerFor(draft)),
    defaultGoal: withGoal === draft ? 'same' : renew(withGoal.goal),
    label,
    summary: run(fail, `summaryLine(${name})`, () => D.summaryLine(draft, { substrateLabel: label })),
    reading: run(fail, `previewReading(${name})`, () => D.previewReading(draft)),
    readBack: run(fail, `specReadBack(${name})`, () => D.specReadBack(draft)),
    placeholder: D.namePlaceholder(draft.substrate, draft.inputMethod),
    paceArgs,
    pace: pace && { pace: pace.pace, label: pace.label },
    period: D.draftGoalPeriod(draft.goal),
    glyph: G.glyphNameFor(G.draftAsTracker(draft)),
  }
}

function buildFixture(load, fail, { times, seed } = ONCE) {
  return async () => {
    const D = await load('src/utils/trackerDraft.js')
    const G = await load('src/utils/trackerGlyph.js')
    readsAll(fail, D)
    const r = random(0x2d0a + seed)
    const rows = benchDrafts(D).map(({ name, draft }) => answers(fail, D, G, name, draft, '', [0, '', '']))
    for (let i = 0; i < 170 * times; i++) {
      const draft = drawDraft(r, i)
      const label = r.pick(['', '', 'Number', 'A tracker'])
      const paceArgs = [r.pick([0, 0, 1, 2, 3]), r.pick(['', 'km']), r.pick(['', 'time', draft.substrate || ''])]
      rows.push(answers(fail, D, G, `drawn ${i}`, draft, label, paceArgs))
    }
    return {
      zone: 'Europe/London',
      about:
        'trackerDraft.js over drafts: the bench\'s, then drawn ones. now is T0, 19 September 2026 09:00 London. fields: buildFields(draft, { now }). blocker: blockerFor. defaultGoal: "same" when withDefaultGoal answered the draft itself, else its goal. summary: summaryLine(draft, { substrateLabel: label }). reading: previewReading. readBack: specReadBack. placeholder: namePlaceholder(substrate, inputMethod). pace: previewPace(draft.goal, ...paceArgs) (scale, unit, substrate). period: draftGoalPeriod(draft.goal). glyph: glyphNameFor(draftAsTracker(draft)). An id generateRkey made is *new*.',
      now: new Date(...T0),
      rows,
    }
  }
}

/* ---- js-drafts-spec -------------------------------------------------------- */

const BENCH_TEXTS = [
  'name: Read\nsubstrate: time\ninput: clock\ncategory: Novel\ncategory: Novel\ncategory: ' + 'y'.repeat(60),
  'name: x',
  'input: scorecard\nname: Darts',
  'name: Run\nsubstrate: number\ninput: value\nunit: km',
  'name: Run\nsubstrate: number\ninput: value\nvisibility: unlisted',
  'name: Run\nsubstrate: number\ninput: constructor\nunit: km\nbounds: min 0 · max 100 · step 5\ndecimals: 1',
  'name: Count\nsubstrate: number\ninput: counter\nbounds: step 2.6',
  'name: Lifts\nsubstrate: dataset\ncolumn: Lift (text, required)\ncolumn: Reps (number)\ncolumn: Weight (number, kg, 1 decimal)\nrollup: Volume = reps * weight\nrollup: Bad = lift * 2',
  'name: Mood\nsubstrate: number\ninput: rating\nrating: 1-5\nlabel: plum\nvisibility: public\nengagement: followers',
  'name: Kitchen\nsubstrate: project\ngoal: reach 5',
  'name: Darts\nsubstrate: game\ncolumn: Points (number)\ncolumn: Darts (number)',
  'name: Posts\nsubstrate: number\ninput: value\nconnection: app.bsky.feed.post count\nfilter: embed.$type is app.bsky.embed.external',
  'name: Words\nsubstrate: list\ninput: choice\nchoice: Pasta\nchoice: Rice\nchoice: Pasta',
  'name: Notes\nsubstrate: list\ninput: composer\nlabel: grey',
  'name: Sleep\nsubstrate: time\ngoal: reach 8 h sum per day',
  'name: Hours\nsubstrate: number\ninput: value\ndecimals: 2\npreset: Short = 0.5\npreset: Long = +1.25\ngoal: reach 2.5 h sum per week',
  'substrate: number\nname: Steps\ngoal: streak weekly ×3',
]

function drawText(fail, D, S, r, i) {
  const draft = drawDraft(r, i)
  if (!draft.substrate) draft.substrate = 'number'
  const fields = run(fail, `buildFields(spec ${i})`, () => D.buildFields(draft, { now: new Date(...T0) }))
  let lines = S.serializeSpec({ substrate: draft.substrate, value: fields }).split('\n')
  if (r.chance(0.5)) lines = lines.filter((l) => !l.startsWith('visibility:'))
  if (r.chance(0.2)) lines = lines.filter(() => r.chance(0.8))
  if (r.chance(0.3)) lines.push(`bounds: ${r.pick(['step 5', 'min 0 · step 2.5', 'step x', 'max 10', 'step 0.004'])}`)
  if (r.chance(0.15)) lines.push(`decimals: ${r.pick(['0', '2', '6', '9'])}`)
  if (r.chance(0.1)) lines = lines.map((l) => (l.startsWith('input:') ? `input: ${r.pick(['constructor', 'value', 'note', 'scorecard', ''])}` : l))
  if (r.chance(0.1)) lines.push(`category: ${r.pick(['Novel', 'Novel', 'y'.repeat(60), '   '])}`)
  if (r.chance(0.05)) lines = lines.map((l) => (l.startsWith('substrate:') ? 'substrate: hologram' : l))
  if (r.chance(0.1)) lines.push(`label: ${r.pick(['brick', 'grey', 'none', 'teal'])}`)
  return lines.join('\n')
}

function specFixture(load, fail, { times, seed } = ONCE) {
  return async () => {
    const D = await load('src/utils/trackerDraft.js')
    const S = await load('src/utils/spec.js')
    const r = random(0x5bec + seed)
    const texts = [...BENCH_TEXTS]
    for (let i = 0; i < 150 * times; i++) texts.push(drawText(fail, D, S, r, i))
    const now = new Date(...T0)
    const rows = texts.map((text, i) => {
      const draft = run(fail, `draftFromSpec(${i})`, () => D.draftFromSpec(S.parseSpec(text)))
      return {
        text,
        draft: draft && renew(draft),
        fields: draft && renew(run(fail, `buildFields(spec ${i})`, () => D.buildFields(draft, { now }))),
        readBack: draft && run(fail, `specReadBack(spec ${i})`, () => D.specReadBack(draft)),
      }
    })
    return {
      zone: 'Europe/London',
      about: 'trackerDraft.js over spec texts (the bench\'s, then serializeSpec of drawn drafts\' fields, cut and added to). draft: draftFromSpec(parseSpec(text)), null without a substrate. fields: buildFields(draft, { now }) at T0. readBack: specReadBack(draft). An id generateRkey made is *new*.',
      now,
      rows,
    }
  }
}

/* ---- js-drafts-presets ----------------------------------------------------- */

// Drawn presets of the kinds a Swift draft can hold (see the header).
function drawPreset(r, i) {
  const substrate = SUBSTRATES[i % SUBSTRATES.length]
  const p = { substrate }
  const put = (k, v) => {
    if (v !== ABSENT) p[k] = v
  }
  put('name', r.pick([ABSENT, 'Run', 'Water', '', null, 'Évening walk', 0, 'x'.repeat(70)]))
  put('icon', r.pick([ABSENT, '💧', '🏃', '', null, 0]))
  put('color', r.pick([ABSENT, 'brick', 'slate', '', null, 'teal', '#3E6CA0']))
  if (substrate === 'number') {
    put('inputMethod', r.pick([ABSENT, 'toggle', 'counter', 'value', 'rating', 'rating', 'timer', null, '']))
    put('unit', r.pick([ABSENT, 'km', 'glasses', '', null, 0, '$']))
    put('scale', r.pick([ABSENT, 0, 1, 2, 3, 6, 7, -1, 2.9, '2', '1.5', ' 3 ', null, true, 'x', [3], 'Infinity', '0x2']))
    put('rating', r.pick([ABSENT, { min: 1, max: 5, labels: ['a', 'b', 'c', 'd', 'e'] }, { min: 0, max: 10 }, {}, { min: null, max: null }, { labels: [] }, { labels: '' }, { labels: null }, { max: 3, labels: ['x'] }, null, { min: '2', max: '4' }]))
    put('presets', r.pick([ABSENT, [], [{ id: 'id-easy', label: '5 km', value: 50, op: 'set' }], [{ value: 1 }, { value: 2, op: 'add' }, { value: null }], 'abc', {}, null, [{ value: '2.5', label: 'Half', note: ' n ' }]]))
    if (r.chance(0.4)) put('connection', r.pick([null, ...CONNECTIONS, 'app.bsky.feed.post', ['x'], 0, '']))
  } else if (substrate === 'time') {
    put('inputMethod', r.pick([ABSENT, 'clock', 'value']))
    put('categories', r.pick([ABSENT, [], ['Fiction', 'Non-fiction'], [' Deep work ', '', '  ', 'Admin'], [null, 0, false, 'Solo', ' Co-op﻿'], null, 0, '']))
  } else if (substrate === 'list') {
    put('inputMethod', r.pick([ABSENT, 'note', 'composer', 'choice', '', null, 'value']))
    put('description', r.pick([ABSENT, 'What went in the ground.', '', null, 0]))
    put('vocabulary', r.pick([ABSENT, ['Sunny', 'Rain'], [], 'abc', null, [''], { a: 1 }, [null, 0, ' x ']]))
  } else if (substrate === 'dataset') {
    put('inputMethod', r.pick([ABSENT, 'form', 'value']))
    const FIELDS = [{ key: 'title', label: 'Title', type: 'text', required: true }, { key: 'sets', label: 'Sets', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }, { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 }, { key: 'kind', label: 'Kind', type: 'choice', vocabulary: ['A', 'B'] }, {}, { key: '' }, 5, true, { id: 'id-col', key: 'reps', label: 'Reps', type: 'number' }]
    put('fields', r.pick([ABSENT, null, [], Array.from({ length: r.int(1, 4) }, () => r.pick(FIELDS))]))
    put('rollups', r.pick([ABSENT, null, [], [{ key: 'volume', label: 'Volume', expr: 'reps * weight', unit: 'kg', scale: 1 }], [{ key: 'percent', label: '% complete', expr: 'page / total * 100' }, {}, 0]]))
  } else if (substrate === 'game') {
    put('format', r.pick([ABSENT, 'solo', 'versus', 'Solo', '', null]))
    const COLS = [{ key: 'score', label: 'Score', type: 'number', scale: 0 }, { key: 'strokes', label: 'Strokes', type: 'number' }, { key: 'par', label: 'Par', type: 'number' }, {}, { key: 'mark', label: 'Mark', type: 'rating', min: 0, max: 3 }]
    put('roundFields', r.pick([ABSENT, null, [], Array.from({ length: r.int(1, 3) }, () => r.pick(COLS))]))
    put('entryMode', r.pick([ABSENT, 'cricket', 'generic', '', null]))
    put('rollups', r.pick([ABSENT, null, [], [{ key: 'diff', label: 'Over par', expr: 'strokes - par' }]]))
    put('scoring', r.pick([ABSENT, { key: 'score', aggregation: 'sum', direction: 'high' }, { key: 'score' }, { key: 'strokes', aggregation: 'max', direction: 'low' }, { key: '' }, {}, { aggregation: 'sum' }, 'abc', null, ['score']]))
    put('resultMode', r.pick([ABSENT, 'derived', 'manual', 'none', '', null]))
  } else {
    put('milestones', r.pick([ABSENT, [], ['Outline', 'Act I', 'Type "The End"'], [null, 'x', ''], null, 0, '']))
  }
  const goal = r.int(0, 9)
  if (goal >= 2 && goal <= 4) {
    put('goal', obj([['type', 'streak'], ['frequency', r.pick([ABSENT, 'daily', 'weekly', ''])], ['timesPerPeriod', r.pick([ABSENT, 8, 3, 1, 0, '2'])], ['rate', r.pick([ABSENT, ABSENT, 0, 80])]]))
  } else if (goal >= 5) {
    put('goal', obj([
      ['type', 'reach'],
      ['basis', r.pick([ABSENT, 'value', 'count', 'field', 'rollup', ''])],
      ['key', r.pick([ABSENT, 'volume', 'weight', ''])],
      ['aggregation', r.pick([ABSENT, 'sum', 'mean', 'latest'])],
      ['direction', r.pick([ABSENT, 'increase', 'decrease'])],
      ['targetValue', r.pick([ABSENT, 8, 8.5, 2.675, 1.005, -1.5, 2.5, 0, 10000, '5.5', null])],
      ['dueInDays', r.pick([ABSENT, ABSENT, 30, 365, 0, '7'])],
      ['scale', r.pick([ABSENT, 0, 1, 2, '2', 7])],
    ]))
  } else if (goal === 1) {
    put('goal', r.pick([null, {}, { type: null }, { type: 'limit', targetValue: 5 }, { type: 'range', min: 1, max: 2 }]))
  }
  return p
}

function presetsFixture(load, fail, { times, seed } = ONCE) {
  return async () => {
    const D = await load('src/utils/trackerDraft.js')
    const { PRESETS } = await load('src/constants/onboardingPresets.js')
    const { IDEAS } = await load('src/utils/firstRunIdeas.js')
    const now = new Date(...PINNED)
    const row = (what, p) => {
      const draft = run(fail, `draftFromPreset(${what})`, () => D.draftFromPreset(p, { now }))
      return { draft: draft && renew(draft), fields: renew(run(fail, `presetFields(${what})`, () => D.presetFields(p, { now }))) }
    }
    const r = random(0x9e5e + seed)
    const drawn = []
    for (let i = 0; i < 120 * times; i++) {
      const p = drawPreset(r, i)
      drawn.push({ preset: renew(p), ...row(`drawn ${i}`, p) })
    }
    return {
      zone: 'Europe/London',
      about: 'trackerDraft.js over onboarding presets, now 18 October 2026 20:20 London. catalogue: each of PRESETS by id; ideas: each first-run idea\'s preset, as it is; drawn: drawn presets. draft: draftFromPreset(p, { now }) (null without a substrate). fields: presetFields(p, { now }). An id generateRkey made is *new*.',
      now,
      catalogue: Object.values(PRESETS).map((p) => ({ id: p.id, ...row(p.id, p) })),
      ideas: IDEAS.map((idea) => ({ idea: idea.id, preset: renew(idea.preset), ...row(idea.id, idea.preset) })),
      drawn,
      none: { null: D.draftFromPreset(null), empty: D.presetFields({}) },
    }
  }
}

/* ---- js-drafts-parts ------------------------------------------------------- */

const CLAMP_TEXTS = [
  '', 'abcdef', ' padded ', '読'.repeat(40), '😀'.repeat(45), '👨‍👩‍👧'.repeat(6), '👨‍👩‍👧ab', 'é'.repeat(30), 'ស្រី'.repeat(20),
  'क्षत्रिय'.repeat(8), '🇬🇧🇫🇷🇩🇪'.repeat(10), 'x'.repeat(50), 'Ünïcödé wörds hère', ' nbsp﻿', 'a\r\nb\r\nc', '1️⃣2️⃣3️⃣', 'ⓐⓑⓒ'.repeat(20),
]
const CLAMP_LIMITS = [[3, null], [10, 4], [40, 80], [20, 40], [200, 400], [1, null], [0, null], [5, 3], [64, null]]

function partsFixture(load, fail, { times, seed } = ONCE) {
  return async () => {
    const D = await load('src/utils/trackerDraft.js')
    const r = random(0x9a27 + seed)

    const clamps = []
    for (const s of CLAMP_TEXTS) {
      for (const [g, b] of CLAMP_LIMITS) clamps.push({ s, g, b, out: b == null ? D.clampText(s, g) : D.clampText(s, g, b) })
    }
    const graphemes = CLAMP_TEXTS.map((s) => ({ s, count: D.graphemesOf(s).length }))

    const RATING_INPUTS = [
      null, {}, { min: 3, max: 1 }, { min: '1.7', max: 5, labels: ['', ''] }, { min: '1', max: '5', labels: ['', ' low ', ''] },
      { min: 0, max: 20, labels: Array.from({ length: 21 }, (_, i) => `s${i}`) }, { min: 1, max: 3, labels: ['x'.repeat(30), '読'.repeat(20), 'ok'] },
      { min: null, max: 3 }, { min: '', max: '2' }, { min: 'x', max: 5 }, { min: -1.5, max: -0.5 }, { min: 1, max: 1 }, { min: 1, max: 5, labels: [null, ' b '] },
      { min: 1, max: 5, labels: ['👨‍👩‍👧'.repeat(3), 'é'.repeat(25)] }, { min: 1e21, max: 1e22 }, { min: 2, max: 'Infinity' },
    ]
    const ratings = RATING_INPUTS.map((rating) => ({ rating, out: D.cleanRating(rating) ?? null }))

    const categories = [...LISTS, ['A', 'A', ' A', 'a'], ['é', 'é']].map((list) => ({ list, out: D.cleanCategories(list) }))
    const ADD_TEXTS = [' B ', 'A', '  ', '', 'x'.repeat(50), '読'.repeat(40), 'é', 'é', 'More']
    const adds = []
    for (const list of [['A'], [], Array.from({ length: 64 }, (_, i) => `c${i}`), Array.from({ length: 63 }, (_, i) => `c${i}`), ['é']]) {
      for (const text of ADD_TEXTS) adds.push({ list, text, out: D.addCategory(list, text) })
    }

    const presetsOut = []
    for (let i = 0; i < 60 * times; i++) {
      const rows = Array.from({ length: r.int(0, 4) }, (_, k) => obj([
        ['id', r.pick(['', `id-p${k}`])],
        ['label', r.pick([ABSENT, '', ' Easy ', 'Long'])],
        ['value', r.pick(FIGURES)],
        ['op', r.pick(['set', 'add', 'x'])],
        ['note', r.pick([ABSENT, ' n ', '', '  '])],
      ]))
      const scale = r.pick([0, 1, 2, 3, 6])
      presetsOut.push({ rows, scale, out: renew(D.serializePresets(rows, scale)) ?? null })
    }
    const STORED = [
      [{ id: 'p', label: 'Easy', value: 30, op: 'set', note: 'n' }, { value: 25, op: 'add' }], [], [{ value: null }, { label: 'x' }], [{ value: '30', op: 'x' }],
      [{ id: '', value: 1005 }, { value: -15 }, { value: 2675, label: '' }], [{ value: 1e21 }], [{ value: 7, op: 'add', note: ' keep ' }],
    ]
    const presetsIn = []
    for (const presets of STORED) for (const scale of [0, 1, 2, 3]) presetsIn.push({ presets, scale, out: renew(D.deserializePresets(presets, scale)) })

    const STEPS_IN = [
      [{ id: 'a', title: ' Demo ' }, { id: 'b', title: '', trackerUri: WATER }, { id: 'c', title: '  ' }],
      [{ id: 'a', title: '漢'.repeat(200) }], [{ id: '', title: 'a'.repeat(250) }, { title: 'No id' }], [], [{ id: 'x', title: '', trackerUri: '' }],
      [{ id: 'd', title: 'Done', done: true }, { id: 'e', title: 'Linked', trackerUri: WATER, done: true }],
    ]
    const milestones = STEPS_IN.map((rows) => ({ rows, out: renew(D.serializeMilestones(rows)) }))

    const KIND_PAIRS = []
    for (const s of [...SUBSTRATES, null, 'x']) for (const m of [null, ...ALL_METHODS, 'y']) KIND_PAIRS.push([s, m])
    const kinds = {
      groups: D.OPTION_GROUPS.map((g) => ({ name: g.name, options: g.options.map((o) => ({ id: o.id, name: o.name, sub: o.sub, preset: o.preset.id })) })),
      notePreset: D.NOTE_PRESET,
      presetFor: KIND_PAIRS.map(([substrate, inputMethod]) => ({ substrate, inputMethod, out: D.presetFor(substrate, inputMethod)?.id ?? null })),
      optionForPreset: ['yesno', 'counter', 'measurement', 'rating', 'stopwatch', 'note', 'choice', 'multifield', 'game', 'project', 'textlog', 'nope', ''].map((id) => ({ id, out: D.optionForPreset(id)?.id ?? null })),
    }

    const PRESET_IDS = ['yesno', 'counter', 'measurement', 'rating', 'stopwatch', 'note', 'choice', 'multifield', 'game', 'project']
    const applied = []
    const connected = []
    for (let i = 0; i < 40 * times; i++) {
      const draft = drawDraft(r, i)
      const id = r.pick(PRESET_IDS)
      const p = id === 'note' ? D.NOTE_PRESET : D.OPTION_GROUPS.flatMap((g) => g.options).find((o) => o.preset.id === id).preset
      if (r.chance(0.3)) draft.presetId = id
      const picked = D.pickPreset(draft, p)
      applied.push({ draft, preset: id, applied: renew(D.applyPreset(draft, p)), picked: picked === draft ? 'same' : renew(picked) })
      connected.push({ draft, out: renew(D.withConnection(draft)) })
    }

    return {
      zone: 'Europe/London',
      about: 'trackerDraft.js\'s smaller exports. clamps: clampText(s, g, b), b null for none (Infinity). graphemes: graphemesOf(s).length. ratings: cleanRating (null for undefined). categories: cleanCategories(list). adds: addCategory(list, text). presetsOut: serializePresets(rows, scale) (null for undefined). presetsIn: deserializePresets(presets, scale). milestones: serializeMilestones(rows). kinds: OPTION_GROUPS (each option\'s preset by id), NOTE_PRESET, presetFor(substrate, inputMethod) and optionForPreset(id), each by id or null. applied: applyPreset(draft, preset) and pickPreset ("same" when it answered the draft itself). connected: withConnection(draft). limits: the constants. An id generateRkey made is *new*.',
      clamps,
      graphemes,
      ratings,
      categories,
      adds,
      presetsOut,
      presetsIn,
      milestones,
      kinds,
      applied,
      connected,
      limits: {
        MAX_RATING_LABELS: D.MAX_RATING_LABELS,
        RATING_LABEL_MAX_GRAPHEMES: D.RATING_LABEL_MAX_GRAPHEMES,
        RATING_LABEL_MAX_BYTES: D.RATING_LABEL_MAX_BYTES,
        MAX_CATEGORIES: D.MAX_CATEGORIES,
        CATEGORY_MAX_CHARS: D.CATEGORY_MAX_CHARS,
        CATEGORY_MAX_BYTES: D.CATEGORY_MAX_BYTES,
        cleanChoicesIsCleanCategories: D.cleanChoices === D.cleanCategories,
        emptyPreset: D.emptyPreset('e'),
        emptyPresetKeys: Object.keys(D.emptyPreset('e')),
        emptyDraft: D.EMPTY_DRAFT,
      },
    }
  }
}

/* ---- the registry ---------------------------------------------------------- */

const FIXTURES = {
  'js-drafts-build': { run: buildFixture, depth: 2 },
  'js-drafts-spec': { run: specFixture, depth: 2 },
  'js-drafts-presets': { run: presetsFixture, depth: 2 },
  'js-drafts-parts': { run: partsFixture, depth: 2 },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run: build, depth }] of Object.entries(FIXTURES)) fixture(name, build(load, fail), { zone: LONDON, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs TrackerDraftTests with
 * TRACKERKIT_DRAFTS_FIXTURES naming that folder (JSDraftsFixture.swift).
 * Run it with TZ=Europe/London. `load` is import() of a path from the repo
 * root, and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })()
}

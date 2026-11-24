// F-tracker-form (05 §4.2 step 4, §5.3; unit 2j2): what the web's own
// trackerForm.js answers, so TrackerForm (Util/Forms/TrackerForm.swift) is
// held to the JS row by row.
//
//   js-tracker-form-drafts.json    drafts (New tracker's kinds as pickKind
//                                  makes them, check-tracker-form's drafts,
//                                  drawn ones) with kindOf, inputWords, the
//                                  blockers, the steps, shapeOf, questionFor,
//                                  previewModel, projectStepsWords, and what
//                                  pickKind, setNoteStyle, setPrecision and
//                                  setPolarity make of them
//   js-tracker-form-settings.json  stored trackers (check-tracker-form's, then
//                                  drawn) with draftFromTracker, locksFor, a
//                                  drawn edit of the draft and its
//                                  settingsPatch, draftChanged, previewTracker
//                                  and removedParts, and keepRowIds of the
//                                  draft read again after a drawn stored change
//   js-tracker-form-parts.json     the smaller exports: the constants,
//                                  precisionOptions, rescaleGoal, goalLineFor,
//                                  defaultGoal, copyName, folderChoices, the
//                                  step paths, searchIdeas, draftFromIdea and
//                                  ideaWords over the catalogue, the check-in
//                                  rows, mergeMilestones, setColumns,
//                                  setTotals, autoPreviewTile, sameValue
//
// Every drawn case comes from a seeded generator (mulberry32), so a second
// run writes the same bytes. Zone Europe/London, locale en-US.
//
// How values are spelled: a key the JS left undefined is left out. A record
// key generateRkey() made (a TID) is written `*new*`, the id the Swift
// side's `newId` hands out, except in draftFromTracker's draft: there each
// minted id is `tid-1`, `tid-2`, ... in the order the JS minted them (quick
// picks, then columns, then round columns, then totals), which a counting
// `newId` reproduces, so the drafts keep rows apart. A settingsPatch is
// `{ set, removed }`: the keys it sets, and the keys it holds as undefined
// (a removal). shapeOf's connection has no `connectedAt` (the JS stamps the
// real clock there; the port reads none). -0 is written 0.
//
// A drawn value is one a Swift draft can hold (TrackerDraft.swift's header):
// no input method, entry mode or result mode this app does not know where a
// draft holds it, text where the JS would throw on anything else. A step row
// always has its `trackerUri` key (05 §2.3.21's Build correction), and a
// device window is `{ from, to }`, as the device store writes it.
//
// The Swift suite that reads these is TrackerFormTests
// (TrackerFormTests+JS.swift).

const DID = 'did:plc:test'
const NS = 'to.atpota.tracker'
const PINNED = [2026, 9, 18, 20, 20]
const NEW = '*new*'
const TID = /^[234567a-z]{13}$/
const WATER = `at://${DID}/${NS}.number/water`
const RUN = `at://${DID}/${NS}.number/run`
const SPACE = `at://${DID}/space/${NS}.personal/self`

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

const ABSENT = Symbol('absent')
const obj = (pairs) => Object.fromEntries(pairs.filter(([, v]) => v !== ABSENT))
const ONCE = { times: 1, seed: 0 }
const copy = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))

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

// draftFromTracker's minted ids as `<prefix>1`, `<prefix>2`, ... in the order
// the JS minted them. The rows keep their other keys as they are.
function relabel(draft, prefix = 'tid-') {
  let n = 0
  const config = { ...draft.config }
  for (const k of ['presets', 'fields', 'roundFields', 'rollups']) {
    if (!Array.isArray(config[k])) continue
    config[k] = config[k].map((r) => (typeof r?.id === 'string' && TID.test(r.id) ? { ...r, id: `${prefix}${++n}` } : r))
  }
  return { ...draft, config }
}

function run(fail, what, fn) {
  try {
    return fn()
  } catch (err) {
    return fail(`${what} threw (${err?.message || err}): the generator drew a case no writer makes`)
  }
}

// Stops when trackerForm.js exports a name this file does not read, so a new
// function cannot go unported unnoticed.
const READ = [
  'AUTO_KIND', 'KINDS', 'NOTE_STYLES', 'NUMBER_INPUTS', 'ONE_PAGE', 'STEPS', 'VISIBILITY', 'autoPreviewTile', 'checkinTitle',
  'checkinWhen', 'checkinsWith', 'copyName', 'createBlocker', 'defaultGoal', 'draftChanged', 'draftFromIdea', 'draftFromTracker',
  'folderChoices', 'goalLineFor', 'ideaWords', 'inputWords', 'keepRowIds', 'kindById', 'kindOf', 'locksFor', 'membershipToggles',
  'mergeMilestones', 'pathForStep', 'pickKind', 'precisionOptions', 'previewModel', 'previewTracker', 'projectStepsWords', 'questionFor',
  'reachableStep', 'removedParts', 'rescaleGoal', 'sameValue', 'searchIdeas', 'setColumns', 'setNoteStyle', 'setPolarity',
  'setPrecision', 'setTotals', 'settingsBlocker', 'settingsPatch', 'shapeOf', 'stepBlocker', 'stepForPath', 'stepValue',
]
function readsAll(fail, module) {
  for (const name of Object.keys(module)) if (!READ.includes(name)) fail(`trackerForm.js exports ${name}, which tracker-form.mjs does not read: add its rows, and its port`)
  for (const name of READ) if (!(name in module)) fail(`trackerForm.js no longer exports ${name}`)
}

/* ---- drawn values ---------------------------------------------------------- */

const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const METHODS = { number: ['toggle', 'counter', 'value', 'rating'], time: ['clock'], list: ['note', 'composer', 'choice'], dataset: ['form'], game: ['scorecard'], project: [] }
const KIND_IDS = ['yesno', 'count', 'amount', 'rating', 'time', 'notes', 'form', 'project', 'game', 'auto']
const NAMES = ['Run', ' Run ', '', '  ', 'Évening walk', 'Water', 'Meditate', 'BJJ', 'x'.repeat(70), 'Garden log', '読書', 'Darts', 'Kitchen reno', 'Mood', 'Strength']
const UNITS = ['', '', ' km ', 'km', 'glasses', '  ', '$', 'kg']
const COLORS = ['', '', 'grey', 'brick', 'Slate', ' moss ', '#3E6CA0', 'teal', 'none', 'plum']
const PROMPTS = ['', '', ' ', 'How far did you run?', 'Out today?', 'Anything today, Today and TODAY?']
const EXPRS = ['reps * weight', 'sets * reps', 'lift * 2', '', '  ', 'reps +', '(reps + sets) / 2', 'weight * 1.5', 'x', 'score - par', 'reps * reps', '2reps + reps_2']
const FIELD_KEYS = ['', '', 'reps', ' weight ', 'sets', 'score', 'lift', 'done']
const FIELD_LABELS = ['', 'Reps', ' Weight ', 'Sets', 'Score', 'Lift', 'Rep Max (kg)', 'Größe', '  ', 'Done']
const FIELD_TYPES = ['number', 'text', 'choice', 'rating', 'duration', 'toggle']
const COLLECTIONS = [ABSENT, '', '  ', 'posts', 'app.bsky.feed.post', ' app.bsky.feed.like ', 'fm.teal.alpha.feed.play', 'to.atpota.tracker.entry', 'com.example.thing']

function drawField(r, k) {
  return {
    id: r.pick(['', `id-f${k}`, `id-f${k}`]),
    key: r.pick(FIELD_KEYS),
    label: r.pick(FIELD_LABELS),
    type: r.pick(FIELD_TYPES),
    unit: r.pick(['', ' kg ', 'min']),
    scale: r.pick([0, 0, 1, '2', 9]),
    rating: r.pick([{ min: 1, max: 5, labels: [] }, { min: 0, max: 10, labels: ['', 'bad'] }]),
    vocabulary: r.pick([[], ['A', ' B ', '']]),
    required: r.chance(0.3),
  }
}

function drawRollup(r, k) {
  return obj([
    ['id', r.pick(['', `id-r${k}`, `id-r${k}`])],
    ['key', r.pick(['', '', 'volume', ' load ', 'vol'])],
    ['label', r.pick(['', 'Volume', ' Load ', '% complete', 'Vol'])],
    ['expr', r.pick(EXPRS)],
    ['unit', r.pick([ABSENT, ABSENT, ' kg '])],
    ['scale', r.pick([ABSENT, ABSENT, 1, 9])],
  ])
}

function drawGoal(r, keys = []) {
  switch (r.int(0, 14)) {
    case 0: case 1: case 2:
      return null
    case 3:
      return r.pick([{ type: null }, {}, { type: 'mystery', targetValue: 5 }, { type: '' }])
    case 4: case 5: case 6: case 7:
      return obj([
        ['type', 'reach'],
        ['targetValue', r.pick([200, 0, -5, '30', 2.5, 1800, 55, 8, 10, null, ABSENT, 1e21, 1, 18000, 12345, 715])],
        ['aggregation', r.pick([ABSENT, 'sum', 'mean', 'latest', 'latest'])],
        ['period', r.pick([ABSENT, ABSENT, 'week', 'day', 'month', 'rolling', 'year'])],
        ['scope', r.pick([ABSENT, 'current'])],
        ['basis', r.pick([ABSENT, ABSENT, 'value', 'count', 'field', 'rollup'])],
        ['key', keys.length && r.chance(0.6) ? r.pick(keys) : r.pick([ABSENT, 'weight', 'volume'])],
        ['direction', r.pick([ABSENT, 'increase', 'decrease'])],
        ['cadence', r.pick([ABSENT, ABSENT, { frequency: 'daily' }, { frequency: 'weekly' }, {}])],
        ['startValue', r.pick([ABSENT, ABSENT, 700, '5'])],
      ])
    case 8: case 9:
      return { type: 'streak', cadence: obj([['frequency', r.pick([ABSENT, 'daily', 'weekly', 'monthly', 'yearly', 'hourly'])], ['timesPerPeriod', r.pick([ABSENT, 1, 3, '2', 0, 2.5])]]) }
    case 10: case 11:
      return obj([['type', 'limit'], ['targetValue', r.pick([20, 0, '0', 2, 3600, null, ABSENT, 'x'])], ['direction', 'decrease'], ['cadence', obj([['frequency', r.pick([ABSENT, 'daily', 'weekly', ''])]])]])
    case 12:
      return obj([['type', 'range'], ['min', r.pick([1, 70, ABSENT, null, '2'])], ['max', r.pick([2, 90, ABSENT, 10])]])
    default:
      return { type: 'reach', targetValue: r.pick([1800, 3600, 900, 18000]), aggregation: 'sum', period: r.pick(['day', 'week']), scope: 'current' }
  }
}

function drawConfig(r, substrate) {
  const c = {}
  const put = (k, v) => {
    if (v !== ABSENT) c[k] = v
  }
  const rows = (draw, max) => Array.from({ length: r.int(0, max) }, (_, k) => draw(r, k))
  if (substrate === 'number') {
    put('unit', r.pick([ABSENT, ...UNITS]))
    put('scale', r.pick([ABSENT, ABSENT, 0, 1, 2, 3, 6, '1', 9, null]))
    put('step', r.pick([ABSENT, ABSENT, 1, 2, 3, '2']))
    if (r.chance(0.6)) {
      put('presets', rows((rr, k) => obj([
        ['id', rr.pick(['', `id-p${k}`, `id-p${k}`])],
        ['label', rr.pick(['', ' Easy ', 'Long'])],
        ['value', rr.pick(['3', '', ' 2.5 ', 'x', '1e2', '-1.5', '2.675', '0', '12', '1234.5'])],
        ['op', rr.pick(['set', 'add'])],
      ]), 4))
    }
    put('rating', r.pick([ABSENT, { min: 1, max: 5 }, { min: '1', max: '5', labels: ['', ' low ', ''] }, { min: 5, max: 1 }, { min: 0, max: 20, labels: ['a', 'b'] }, { min: 1, max: 3, labels: ['Bad', 'Fine', 'Good'] }, { max: 4 }]))
    put('polarity', r.pick([ABSENT, ABSENT, 'good', 'bad']))
  } else if (substrate === 'time') {
    put('categories', r.pick([ABSENT, [], ['Fiction', ' Papers '], ['Deep work', 'Admin', 'Calls', '']]))
  } else if (substrate === 'list') {
    put('vocabulary', r.pick([ABSENT, [], ['Pasta', 'Rice', 'Soup', 'Salad'], [' Sunny', '']]))
  } else if (substrate === 'dataset') {
    if (r.chance(0.9)) put('fields', rows(drawField, 4))
    if (r.chance(0.7)) put('rollups', rows(drawRollup, 3))
  } else if (substrate === 'game') {
    put('format', r.pick([ABSENT, 'solo', 'versus']))
    put('entryMode', r.pick([ABSENT, 'generic', 'cricket']))
    if (r.chance(0.9)) put('roundFields', rows(drawField, 3))
    if (r.chance(0.4)) put('rollups', rows(drawRollup, 2))
    put('scoring', r.pick([ABSENT, { key: 'score', aggregation: 'sum', direction: 'high' }, { key: '' }]))
    put('resultMode', r.pick([ABSENT, 'derived', 'manual', 'none']))
  } else if (substrate === 'project') {
    put('milestones', rows((rr, k) => ({
      id: rr.pick(['', `id-m${k}`]),
      title: rr.pick(['', ' Demo ', '  ', 'Paint', 'Tiles']),
      trackerUri: rr.pick([undefined, undefined, '', WATER]),
      ...(rr.chance(0.4) ? { done: rr.chance(0.5) } : {}),
    }), 5))
    put('targetDate', r.pick([ABSENT, '2026-12-01', '']))
  }
  return c
}

function drawDraft(r, i) {
  const substrate = r.chance(0.04) ? null : SUBSTRATES[i % SUBSTRATES.length]
  let inputMethod = null
  if (substrate && METHODS[substrate].length) inputMethod = r.chance(0.9) ? r.pick(METHODS[substrate]) : null
  const config = drawConfig(r, substrate)
  const keys = [...(config.fields || []), ...(config.roundFields || [])].map((f) => f.key.trim()).filter(Boolean)
    .concat((config.rollups || []).map((x) => (x.key || '').trim()).filter(Boolean))
  return obj([
    ['substrate', substrate],
    ['inputMethod', inputMethod],
    ['presetId', r.pick([null, null, 'measurement', 'counter', 'note', 'project'])],
    ['name', r.pick(NAMES)],
    ['description', r.pick(['', ' A line '])],
    ['prompt', r.pick(PROMPTS)],
    ['icon', r.pick(['', '', '🏃', '💧'])],
    ['color', r.pick(COLORS)],
    ['visibility', r.pick([ABSENT, ABSENT, 'public', 'unlisted'])],
    ['engagement', r.pick(['', '', 'followers'])],
    ['space', r.pick([null, null, null, SPACE])],
    ['config', config],
    ['connection', r.chance(substrate === 'number' ? 0.3 : 0.05) ? obj([['collection', r.pick(COLLECTIONS)], ['metric', r.pick([ABSENT, 'count', 'distinct', 'sum', ''])], ['field', r.pick([ABSENT, '', 'artistName'])], ['dateField', 'createdAt']]) : null],
    ['connectionBackfill', r.chance(0.2)],
    ['goal', drawGoal(r, keys)],
  ])
}

/* ---- js-tracker-form-drafts ------------------------------------------------ */

// check-tracker-form's drafts, as its groups build them.
function benchDrafts(F, D) {
  const E = D.EMPTY_DRAFT
  const amount = F.pickKind(E, 'amount')
  const auto = { ...F.pickKind(E, 'auto'), name: 'Posts' }
  const strengthRows = [
    { id: 'r1', key: 'exercise', label: 'Exercise', type: 'text' },
    { id: 'r2', key: 'sets', label: 'Sets', type: 'number', scale: 0 },
    { id: 'r3', key: 'reps', label: 'Reps', type: 'number', scale: 0 },
  ]
  const strength = { ...E, substrate: 'dataset', inputMethod: 'form', name: 'Strength', config: { fields: strengthRows, rollups: [{ id: 't1', key: 'volume', label: 'Volume', expr: 'sets * reps', unit: 'kg', scale: 0 }] } }
  const p = { ...E, substrate: 'project', name: 'Reno', config: { milestones: [{ id: 'a', title: 'Demo', done: true }, { id: 'b', title: 'Paint' }, { id: 'c', title: '' }] } }
  const run = { ...amount, name: 'Run', color: 'brick', prompt: 'How far did you run?', config: { unit: 'km', scale: 1, presets: [{ id: 'a', value: '5', op: 'set' }, { id: 'b', value: '10', op: 'set' }] } }
  const count = { ...F.pickKind(E, 'count'), name: 'Water', config: { unit: 'glasses' } }
  const list = [
    ['empty', { ...E }],
    ...KIND_IDS.map((id) => [`picked ${id}`, F.pickKind(E, id)]),
    ['amount named', { ...amount, name: 'Run' }],
    ['amount km', { ...amount, name: 'Run', config: { unit: 'km', scale: 1 } }],
    ['amount km goal', { ...amount, name: 'Run', config: { unit: 'km', scale: 1 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' } }],
    ['form Strength', { ...F.pickKind(E, 'form'), name: 'Strength' }],
    ['rating upside down', { ...F.pickKind(E, 'rating'), name: 'Mood', config: { rating: { min: 5, max: 1 } } }],
    ['auto', auto],
    ['auto posts', { ...auto, connection: { ...auto.connection, collection: 'posts' } }],
    ['auto bluesky', { ...auto, connection: { ...auto.connection, collection: 'app.bsky.feed.post' } }],
    ['run', run],
    ['run no prompt', { ...run, prompt: '' }],
    ['meditate', { ...F.pickKind(E, 'yesno'), name: 'Meditate' }],
    ['mood', { ...F.pickKind(E, 'rating'), name: 'Mood' }],
    ['water count', { ...F.pickKind(E, 'count'), name: 'Water' }],
    ['garden log', { ...F.pickKind(E, 'notes'), name: 'Garden log' }],
    ['strength', strength],
    ['strength blank sets', { ...strength, config: { ...strength.config, fields: strengthRows.map((x) => (x.key === 'sets' ? { ...x, label: '' } : x)) } }],
    ['strength blank name', { ...strength, name: ' ' }],
    ['form one blank column', { ...strength, config: { fields: [{ id: 'x', key: 'a', label: '', type: 'number' }] } }],
    ['strength goal gone', { ...strength, goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'sum', targetValue: 10 } }],
    ['smoking', { ...E, substrate: 'number', inputMethod: 'toggle', name: 'Smoking', config: {} }],
    ['smoking own goal', { ...E, substrate: 'number', inputMethod: 'toggle', name: 'Smoking', config: {}, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } }],
    ['reno', p],
    ['reno no steps', { ...p, config: { milestones: [] } }],
    ['water count unit', count],
    ['water count goal', { ...count, goal: { type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } } }],
  ]
  return list.map(([name, draft]) => ({ name, draft }))
}

const SHAPE_KEYS = ['substrate', 'inputMethod', 'name', 'unit', 'scale', 'rating', 'fields', 'rollups', 'presets', 'categories', 'vocabulary', 'milestones', 'connection', 'step']

// A shape as the port holds it: every key, the connection with no connectedAt.
function shapeOut(s) {
  const out = {}
  for (const k of SHAPE_KEYS) out[k] = s[k] === undefined ? (k === 'substrate' ? null : undefined) : s[k]
  if (out.connection) {
    const { connectedAt, ...rest } = out.connection
    out.connection = rest
  }
  return renew(out)
}

function draftAnswers(fail, F, D, r, name, draft) {
  const storedKeys = [...(draft.config?.fields || []), ...(draft.config?.roundFields || [])].map((f) => f.key).filter((k) => k && r.chance(0.7))
  const opts = r.pick([{}, {}, { visibility: 'public' }, { visibility: 'unlisted' }, { space: SPACE }, { space: '' }])
  const shape = run(fail, `shapeOf(${name})`, () => F.shapeOf(draft))
  const subtitle = r.pick(['No goal yet', '20 km a week', ''])
  const kind = r.pick(KIND_IDS)
  const picked = run(fail, `pickKind(${name}, ${kind})`, () => F.pickKind(draft, kind))
  const method = r.pick(['note', 'composer', 'choice', 'clock', 'value'])
  const styled = F.setNoteStyle(draft, method)
  const scale = r.pick([0, 1, 2, 3, 6, 9, -1])
  const precise = run(fail, `setPrecision(${name})`, () => F.setPrecision(draft, scale))
  const polarity = Object.fromEntries(['good', 'bad'].map((p) => {
    const out = run(fail, `setPolarity(${name}, ${p})`, () => F.setPolarity(draft, p))
    return [p, { goal: renew(out.goal), polarity: out.config.polarity }]
  }))
  return {
    name,
    draft: renew(draft),
    kind: F.kindOf(draft),
    inputWords: F.inputWords(draft),
    createBlocker: run(fail, `createBlocker(${name})`, () => F.createBlocker(draft)),
    storedKeys,
    settingsBlocker: run(fail, `settingsBlocker(${name})`, () => F.settingsBlocker(draft, { storedKeys: new Set(storedKeys) })),
    stepBlocker: F.STEPS.map((s) => F.stepBlocker(s.id, draft)),
    reachable: F.STEPS.map((s) => F.reachableStep(s.id, draft)),
    opts,
    stepValue: F.STEPS.map((s) => run(fail, `stepValue(${name})`, () => F.stepValue(s.id, draft, opts))),
    shape: shapeOut(shape),
    question: F.questionFor(shape),
    subtitle,
    preview: run(fail, `previewModel(${name})`, () => F.previewModel(draft, { subtitle })),
    projectWords: F.projectStepsWords(draft),
    pick: { kind, out: picked === draft ? 'same' : renew(picked) },
    noteStyle: { method, out: styled === draft ? 'same' : renew(styled) },
    precision: { scale, out: precise === draft ? 'same' : { goal: renew(precise.goal), scale: precise.config.scale } },
    polarity,
  }
}

function draftsFixture(load, fail, { times, seed } = ONCE) {
  return async () => {
    const F = await load('src/utils/trackerForm.js')
    const D = await load('src/utils/trackerDraft.js')
    readsAll(fail, F)
    const r = random(0x2f0a + seed)
    const rows = benchDrafts(F, D).map(({ name, draft }) => draftAnswers(fail, F, D, r, name, draft))
    for (let i = 0; i < 105 * times; i++) {
      const draft = { ...D.EMPTY_DRAFT, ...drawDraft(r, i) }
      rows.push(draftAnswers(fail, F, D, r, `drawn ${i}`, draft))
    }
    return {
      zone: 'Europe/London',
      about:
        'trackerForm.js over drafts: check-tracker-form\'s, then drawn ones. kind: kindOf. createBlocker; settingsBlocker(draft, { storedKeys }). stepBlocker, reachable and stepValue (with opts): one a STEPS id, in order. shape: shapeOf, every key, its connection with no connectedAt. question: questionFor(shape). preview: previewModel(draft, { subtitle }). projectWords: projectStepsWords. pick: pickKind(draft, kind) ("same" when it answered the draft itself). noteStyle: setNoteStyle(draft, method). precision: setPrecision(draft, scale), its goal and scale. polarity: setPolarity(draft, p), its goal and config.polarity. An id generateRkey made is *new*.',
      rows,
    }
  }
}

/* ---- js-tracker-form-settings ---------------------------------------------- */

function benchTrackers() {
  const goal = { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } }
  return [
    { substrate: 'number', uri: 'at://did:plc:me/to.atpota.tracker.number/run', rkey: 'run', value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', prompt: 'How far did you run?', visibility: 'public', presets: [{ id: 'p1', value: 50, op: 'set' }, { id: 'p2', value: 100, op: 'set' }], entry: { step: 1, min: 0, max: 1000 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' } } },
    { substrate: 'number', uri: 'at://x/to.atpota.tracker.number/z', rkey: 'z', value: { name: 'Water', inputMethod: 'counter', scale: 0, entry: { step: 1, max: 30 } } },
    { substrate: 'number', uri: 'at://x/to.atpota.tracker.number/m', rkey: 'm', value: { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 } } },
    { substrate: 'dataset', uri: 'at://x/to.atpota.tracker.dataset/s', rkey: 's', value: { name: 'Strength', inputMethod: 'form', fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }], rollups: [{ key: 'volume', label: 'Volume', expr: 'weight * 2' }] } },
    { substrate: 'project', uri: 'at://x/to.atpota.tracker.project/p', rkey: 'p', value: { name: 'Reno', milestones: [{ id: 'a', title: 'Plan', done: true, order: 0 }], targetDate: '2026-12-01T00:00:00.000Z' } },
    { substrate: 'game', uri: 'at://x/to.atpota.tracker.game/g', rkey: 'g', value: { name: 'Darts', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }] } },
    { uri: 'at://me/to.atpota.tracker.number/water', rkey: 'water', substrate: 'number', value: { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, createdAt: '2026-08-19T11:00:00.000Z', goal } },
  ]
}

const STORED_FIELDS = [
  { key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'sets', label: 'Sets', type: 'number' }, { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
  { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }, { key: 'mood', label: 'Mood', type: 'rating', min: 1, max: 5, labels: ['Low', '', 'High'] },
  { key: 'kind', label: 'Kind', type: 'choice', vocabulary: ['A', 'B'] }, { key: 'done', label: '', type: 'toggle' }, { key: 'note', label: 'Note', type: 'text', required: true },
]
const STORED_ROLLUPS = [{ key: 'volume', label: 'Volume', expr: 'sets * reps', unit: 'kg', scale: 0 }, { key: 'load', expr: 'reps * weight' }, { key: 'bad', label: 'Bad', expr: 'nope * 2' }]
const STORED_ROUNDS = [{ key: 'score', label: 'Score', type: 'number', scale: 0 }, { key: 'strokes', label: 'Strokes', type: 'number' }, { key: 'par', label: 'Par', type: 'number' }]

function drawTracker(r, i) {
  const substrate = SUBSTRATES[i % SUBSTRATES.length]
  const v = {}
  const put = (k, x) => {
    if (x !== ABSENT) v[k] = x
  }
  put('name', r.pick(['Run', 'Water', '', 'Évening walk', 'Strength', 'Darts', 'Reno', ' Spaced ']))
  put('description', r.pick([ABSENT, '', 'About it']))
  put('prompt', r.pick([ABSENT, '', 'How was it?']))
  put('icon', r.pick([ABSENT, '', '🏃']))
  put('color', r.pick([ABSENT, '', 'brick', 'Slate', '#3E6CA0', 'grey', 'teal', null]))
  put('visibility', r.pick([ABSENT, 'public', 'unlisted', 'private']))
  put('engagement', r.pick([ABSENT, '', 'followers', 'nobody']))
  put('goal', r.chance(0.6) ? drawGoal(r, ['sets', 'reps', 'weight', 'volume', 'score']) : ABSENT)
  const sub = (list, max) => list.filter(() => r.chance(0.6)).slice(0, max)
  if (substrate === 'number') {
    put('inputMethod', r.pick(['toggle', 'counter', 'value', 'value', 'rating', 'timer', 'mystery', ABSENT]))
    put('unit', r.pick([ABSENT, '', 'km', 'glasses']))
    put('scale', r.pick([ABSENT, 0, 1, 2, 3, '2', 9, -1, 2.5, null]))
    put('entry', r.pick([ABSENT, { step: 1, min: 0, max: 1000 }, { step: 2 }, { step: '3', max: 30 }, { max: 30 }, { step: 0 }, { step: null, min: 1 }, { step: 2.6 }]))
    put('presets', r.pick([ABSENT, [], [{ id: 'p1', value: 50, op: 'set' }, { id: 'p2', value: 100, op: 'add', label: 'Long', note: 'n' }], [{ value: 25 }, { value: null, op: 'add' }], [{ id: 'p3', value: 1005 }]]))
    put('rating', r.pick([ABSENT, { min: 1, max: 5 }, { min: 0, max: 10, labels: ['Awful', '', 'Fine'] }, { max: 3 }, { min: null, max: 4 }, {}]))
    if (r.chance(0.25)) put('connection', r.pick([{ collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt', connectedAt: '2026-10-01T09:00:00.000Z' }, { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName' }, {}]))
  } else if (substrate === 'time') {
    put('inputMethod', r.pick(['clock', ABSENT, 'value']))
    put('categories', r.pick([ABSENT, [], ['Fiction', 'Papers'], ['Deep work', null, ' Admin ']]))
  } else if (substrate === 'list') {
    put('inputMethod', r.pick(['note', 'composer', 'choice', ABSENT, 'clock']))
    put('vocabulary', r.pick([ABSENT, [], ['Pasta', 'Rice'], ['Sunny', '', 'Rain']]))
  } else if (substrate === 'dataset') {
    put('inputMethod', 'form')
    put('fields', sub(STORED_FIELDS, 5))
    put('rollups', r.pick([ABSENT, [], sub(STORED_ROLLUPS, 2)]))
  } else if (substrate === 'game') {
    put('inputMethod', 'scorecard')
    put('format', r.pick([ABSENT, 'solo', 'versus', 'Solo']))
    put('entryMode', r.pick([ABSENT, '', 'generic', 'cricket']))
    put('roundFields', sub(STORED_ROUNDS, 3))
    put('rollups', r.pick([ABSENT, [{ key: 'diff', label: 'Over par', expr: 'strokes - par' }]]))
    put('scoring', r.pick([ABSENT, { key: 'score', aggregation: 'sum', direction: 'high' }, { key: 'strokes', direction: 'low' }, { key: '' }, { key: 'score', aggregation: null }]))
    put('resultMode', r.pick([ABSENT, '', 'derived', 'manual', 'none']))
  } else {
    put('milestones', r.pick([ABSENT, [], [
      { id: 'a', title: 'Plan', done: true, doneAt: '2026-10-01T10:00:00.000Z', order: 0 },
      { id: 'b', title: 'Tiles', trackerUri: WATER, order: 1, weight: 2 },
      { id: 'c', title: 'Paint', done: false, order: 2, dueDate: '2026-11-01T00:00:00.000Z' },
    ], [{ id: 'd', title: '', trackerUri: '', done: true }, { title: 'No id' }]]))
    put('targetDate', r.pick([ABSENT, '', '2026-12-01T00:00:00.000Z', '2026-03-29T00:30:00.000Z', '2026-10-24T23:30:00.000Z', 'nope']))
  }
  const space = substrate !== 'project' && r.chance(0.12)
  const rkey = `t${i}`
  const uri = space ? `${SPACE}/${DID}/${NS}.${substrate}/${rkey}` : `at://${DID}/${NS}.${substrate}/${rkey}`
  return { substrate, uri, rkey, ...(space ? { space: SPACE } : {}), value: v }
}

// One to three edits of a settings draft, as the editors make them.
function drawEdit(r, d) {
  const e = copy(d)
  e.visibility = d.visibility
  const c = e.config
  const edits = r.int(2, 4)
  for (let n = 0; n < edits; n++) {
    // The kind's own settings come up more often than the shared ones.
    const own = { number: [5, 6, 7, 8, 13], time: [8], list: [5, 8], dataset: [9, 10], game: [9, 10, 11], project: [12] }[e.substrate] || []
    switch (r.chance(0.6) && own.length ? r.pick(own) : r.int(0, 13)) {
      case 0: e.name = r.pick(['Morning run', '  ', '', ' Renamed ', 'Run']); break
      case 1: e.prompt = r.pick(['', 'New question?']); e.description = r.pick(['', 'More', e.description]); break
      case 2: e.color = r.pick(['moss', '', 'grey', 'Brick']); e.icon = r.pick(['', '💧']); break
      case 3: e.visibility = r.pick(['public', 'unlisted', undefined]); e.engagement = r.pick(['', 'followers', 'mutuals']); break
      case 4: e.goal = r.pick([null, { type: null }, drawGoal(r, ['sets', 'reps', 'weight', 'volume', 'score'])]); break
      case 5:
        if (METHODS[e.substrate]?.length) e.inputMethod = r.pick(METHODS[e.substrate])
        break
      case 6:
        c.unit = r.pick(['mi', '', ' km ', undefined])
        c.scale = r.pick([0, 1, 2, 3, c.scale])
        c.step = r.pick([2, 1, 5, undefined, c.step])
        break
      case 7:
        if (Array.isArray(c.presets)) {
          if (c.presets.length && r.chance(0.5)) c.presets[0] = { ...c.presets[0], value: r.pick(['7', '', '2.5']) }
          else c.presets.push({ id: r.pick(['', 'e-p1']), label: r.pick(['', 'New']), value: r.pick(['4', '1.25']), op: r.pick(['set', 'add']) })
          if (r.chance(0.2)) c.presets.shift()
        }
        break
      case 8:
        if (c.rating) c.rating = r.pick([{ min: 0, max: 10, labels: ['Awful'] }, { ...c.rating, labels: ['Low', 'High'] }, { min: 3, max: 2 }])
        if (c.categories) c.categories = r.pick([[...c.categories, 'New'], c.categories.slice(1), [' Dirty ', '', 'Dirty']])
        if (c.vocabulary) c.vocabulary = r.pick([[...c.vocabulary, 'Soup'], []])
        break
      case 9: {
        const k = Array.isArray(c.fields) ? 'fields' : Array.isArray(c.roundFields) ? 'roundFields' : null
        if (!k) break
        const rows = c[k]
        const what = r.int(0, 4)
        if (what === 0 && rows.length) rows[0] = { ...rows[0], type: r.pick(['text', 'number', 'duration']), scale: r.pick([0, 2]), label: r.pick(['Load', rows[0].label]) }
        else if (what === 1) rows.push({ id: 'e-f1', key: '', label: r.pick(['New col', 'Reps', '']), type: 'number', unit: '', scale: 0, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: false })
        else if (what === 2 && rows.length) rows.splice(r.int(0, rows.length - 1), 1)
        else if (what === 3 && rows.length) rows[rows.length - 1] = { ...rows[rows.length - 1], label: '' }
        else if (rows.length > 1) rows.reverse()
        break
      }
      case 10:
        if (Array.isArray(c.rollups)) {
          if (c.rollups.length && r.chance(0.5)) c.rollups[0] = { ...c.rollups[0], expr: r.pick(['sets * 2', 'nope', '', 'reps * reps']) }
          else c.rollups.push({ id: 'e-r1', key: '', label: 'Total', expr: r.pick(['sets * reps', 'strokes - par', 'x']) })
        }
        break
      case 11:
        if (e.substrate === 'game') {
          c.format = r.pick(['solo', 'versus'])
          c.entryMode = r.pick([undefined, 'cricket', 'generic'])
          c.scoring = r.pick([{ key: 'score', aggregation: 'sum', direction: 'low' }, { key: 'strokes', aggregation: 'mean', direction: 'high' }, undefined])
          c.resultMode = r.pick([undefined, 'manual', 'none'])
        }
        break
      case 12:
        if (Array.isArray(c.milestones)) {
          const ms = c.milestones
          const what = r.int(0, 3)
          if (what === 0) ms.push({ id: r.pick(['', 'e-m1']), title: r.pick([' New step ', '', 'Grout']), trackerUri: r.pick([undefined, RUN]) })
          else if (what === 1 && ms.length) ms[0] = { ...ms[0], title: r.pick(['', ' Renamed ', 'x'.repeat(210)]) }
          else if (what === 2 && ms.length) ms[ms.length - 1] = { ...ms[ms.length - 1], trackerUri: r.pick([null, RUN, WATER, undefined]) }
          else ms.reverse()
          c.targetDate = r.pick(['2027-01-15', '', c.targetDate])
        }
        break
      default:
        if (e.substrate === 'number') e.connection = r.pick([null, { collection: 'app.bsky.feed.like', metric: 'count' }, e.connection])
    }
  }
  // A row always says whether it is linked (05 §2.3.21's Build correction).
  if (Array.isArray(c.milestones)) c.milestones = c.milestones.map((m) => ('trackerUri' in m ? m : { ...m, trackerUri: undefined }))
  return e
}

// A change another device made to the stored columns.
function drawStoredChange(r, t) {
  const v = copy(t.value)
  for (const k of ['fields', 'roundFields', 'rollups']) {
    if (!Array.isArray(v[k]) || !v[k].length) continue
    const what = r.int(0, 3)
    if (what === 0) v[k][0] = { ...v[k][0], label: 'Lift' }
    else if (what === 1) v[k].push(k === 'rollups' ? { key: 'extra', label: 'Extra', expr: 'reps * 2' } : { key: 'reps2', label: 'Reps', type: 'number' })
    else if (what === 2) v[k].splice(0, 1)
    else v[k].reverse()
  }
  if (r.chance(0.3)) v.name = 'Darts night'
  return { ...t, value: v }
}

function patchOut(patch) {
  const set = {}
  const removed = []
  for (const [k, x] of Object.entries(patch)) {
    if (x === undefined) removed.push(k)
    else set[k] = x
  }
  return { set: renew(set), removed }
}

const lockOut = (l) => ({ ...l, fieldKeys: [...l.fieldKeys].filter((k) => typeof k === 'string') })

function settingsRow(fail, F, r, name, t, count, edit) {
  const shown = run(fail, `draftFromTracker(${name})`, () => F.draftFromTracker(t))
  const initial = relabel(shown)
  const locks = F.locksFor(t, count)
  const edited = edit(initial)
  const patch = run(fail, `settingsPatch(${name})`, () => F.settingsPatch(initial, edited, t, locks))
  const row = {
    name,
    tracker: t,
    initial: renew(initial),
    count,
    locks: lockOut(locks),
    edited: renew(edited),
    patch: patchOut(patch),
    changed: run(fail, `draftChanged(${name})`, () => F.draftChanged(initial, edited)),
    preview: renew(run(fail, `previewTracker(${name})`, () => F.previewTracker(t, edited, patch)).value),
    removed: F.removedParts(t, edited),
  }
  if (['dataset', 'game'].includes(t.substrate) || r.chance(0.1)) {
    const next = relabel(F.draftFromTracker(drawStoredChange(r, t)), 'n-')
    row.keep = { next: renew(next), out: renew(F.keepRowIds(initial, next)) }
  }
  return row
}

function settingsFixture(load, fail, { times, seed } = ONCE) {
  return async () => {
    const F = await load('src/utils/trackerForm.js')
    const r = random(0x5e77 + seed)
    const rows = []
    // check-tracker-form's own edits first.
    const [run0, count, mood, strength, proj, game, water] = benchTrackers()
    const bench = [
      ['run unchanged', run0, 3, (d) => d],
      ['run edited locked', run0, 3, (d) => ({ ...d, name: 'Morning run', prompt: '', config: { ...d.config, unit: 'mi', scale: 2 } })],
      ['run edited free', run0, 0, (d) => ({ ...d, name: 'Morning run', prompt: '', config: { ...d.config, unit: 'mi', scale: 2 } })],
      ['run name of spaces', run0, 0, (d) => ({ ...d, name: '  ' })],
      ['water step 2', count, 0, (d) => ({ ...d, config: { ...d.config, step: 2 } })],
      ['mood range locked', mood, 4, (d) => ({ ...d, config: { ...d.config, rating: { min: 0, max: 10, labels: ['Awful'] } } })],
      ['strength weight locked', strength, 2, (d) => ({ ...d, config: { ...d.config, fields: d.config.fields.map((f) => (f.key === 'weight' ? { ...f, type: 'text', scale: 0, label: 'Load' } : f)) } })],
      ['reno renamed', proj, 0, (d) => ({ ...d, name: 'Kitchen' })],
      ['darts solo free', game, 0, (d) => ({ ...d, config: { ...d.config, format: 'solo' } })],
      ['darts locked', game, 3, (d) => ({ ...d, config: { ...d.config, format: 'solo', scoring: { key: 'score', aggregation: 'sum', direction: 'low' }, roundFields: d.config.roundFields.map((x) => ({ ...x, type: 'text', label: 'Points' })) } })],
      ['water goal unchanged', water, 0, (d) => d],
      ['water renamed', water, 0, (d) => ({ ...d, name: 'Fluids', color: 'moss', config: { ...d.config, unit: 'cups' } })],
      ['water no goal', water, 0, (d) => ({ ...d, goal: null })],
      ['water public', water, 0, (d) => ({ ...d, visibility: 'public' })],
      ['water in a space public', { ...water, space: SPACE, uri: `${SPACE}/${DID}/${NS}.number/water` }, 0, (d) => ({ ...d, visibility: 'public' })],
    ]
    for (const [name, t, n, edit] of bench) rows.push(settingsRow(fail, F, r, name, t, n, edit))
    for (let i = 0; i < 80 * times; i++) {
      const t = drawTracker(r, i)
      rows.push(settingsRow(fail, F, r, `drawn ${i}`, t, r.pick([0, 0, 1, 3]), (d) => drawEdit(r, d)))
    }
    // keepRowIds of drafts that are not stored ones (check-tracker-form's).
    const keep = [
      [{ config: { fields: [{ id: 'x1', label: 'A' }, { id: 'x2', key: 'b' }] } }, { config: { fields: [{ id: 'n1', key: 'b' }, { id: 'n2', key: 'a' }], rollups: [{ id: 'r1', key: 'v' }] }, name: 'N' }],
      [{ config: { fields: [{ id: 'a', key: 'k' }, { id: 'b', key: 'k' }], rollups: [{ id: '', key: 'v' }] } }, { config: { fields: [{ id: 'z', key: 'k' }, { id: 'y', key: '' }], rollups: [{ id: 'r', key: 'v' }] } }],
      [{ config: { roundFields: [{ id: 'g1', key: 'score' }] } }, { config: { roundFields: [{ id: 'g2', key: 'score' }, { id: 'g3', key: 'par' }], fields: [{ id: 'f', key: 'x' }] } }],
    ].map(([prev, next]) => ({ prev, next, out: F.keepRowIds(prev, next) }))
    return {
      zone: 'Europe/London',
      about:
        'trackerForm.js over stored trackers: check-tracker-form\'s, then drawn ones. initial: draftFromTracker(tracker), each id it minted written tid-1, tid-2, ... in order. locks: locksFor(tracker, count), fieldKeys as a list. edited: an edit of initial. patch: settingsPatch(initial, edited, tracker, locks) as { set, removed }. changed: draftChanged(initial, edited). preview: previewTracker(tracker, edited, patch).value. removed: removedParts(tracker, edited). keep: keepRowIds(initial, next), next being draftFromTracker of the tracker after a drawn stored change, its minted ids n-1, n-2, .... keepDrafts: keepRowIds(prev, next) of hand-made drafts. Any other id generateRkey made is *new*.',
      rows,
      keepDrafts: keep,
    }
  }
}

/* ---- js-tracker-form-parts ------------------------------------------------- */

const IDEA_QUERIES = [
  'water', 'Water', 'sleep', 'w', 'wa', ' ', '', 'read', 'guitar', 'café', 'Cafe', 'méditation', 'run', 'steps', 'km', 'mood', 'book', 'ice cream',
  'GYM', 'x', 'zz', 'journal', 'pages', 'push', 'coffee', 'garden', 'ⓦater', 'ﬁt', 'naïve', 'spend', 'weight', 'walk', 'kg', 'minutes', 'darts',
]

function partsFixture(load, fail, { times, seed } = ONCE) {
  return async () => {
    const F = await load('src/utils/trackerForm.js')
    const { PRESETS } = await load('src/constants/onboardingPresets.js')
    const { IDEAS } = await load('src/utils/firstRunIdeas.js')
    const r = random(0x9a2f + seed)

    const constants = {
      KINDS: F.KINDS, AUTO_KIND: F.AUTO_KIND, NOTE_STYLES: F.NOTE_STYLES, NUMBER_INPUTS: F.NUMBER_INPUTS, STEPS: F.STEPS, ONE_PAGE: F.ONE_PAGE, VISIBILITY: F.VISIBILITY,
      kindById: [...KIND_IDS, 'nope', ''].map((id) => ({ id, out: F.kindById(id)?.id ?? null })),
    }
    const precision = [0, 1, 2, 3, 4, 5, 6, 7, -1, 2.9].map((current) => ({ current, out: F.precisionOptions(current) }))

    const rescale = []
    for (let i = 0; i < 40 * times; i++) {
      const goal = r.pick([drawGoal(r), { type: 'range', min: 70, max: 90 }, { type: 'reach', targetValue: '20', startValue: 3 }, { targetValue: true, min: '', max: [5] }])
      const from = r.int(0, 3)
      const to = r.pick([0, 1, 2, 3, from])
      rescale.push({ goal, from, to, out: renew(F.rescaleGoal(goal, from, to)) ?? null })
    }

    const SHAPES = [
      {}, { substrate: 'number', inputMethod: 'value', scale: 1, unit: 'km' }, { substrate: 'number', inputMethod: 'counter', unit: 'glasses' },
      { substrate: 'number', inputMethod: 'toggle' }, { substrate: 'number', inputMethod: 'rating' }, { substrate: 'number', inputMethod: 'value', scale: 3, unit: 'kg' },
      { substrate: 'time' }, { substrate: 'list' }, { substrate: 'game' }, { substrate: 'project' },
      { substrate: 'dataset', fields: [{ key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }, { key: 'reps', label: 'Reps', type: 'number' }, { label: 'No key', type: 'number', unit: 'm', scale: 2 }] },
      { substrate: 'dataset' }, { substrate: 'number', inputMethod: 'value', scale: 2, unit: '' },
    ]
    const goalLines = []
    for (let i = 0; i < 160 * times; i++) {
      const goal = r.chance(0.3)
        ? r.pick([{ type: 'reach', basis: 'field', key: r.pick(['weight', 'reps', 'nope', undefined]), aggregation: r.pick(['latest', 'sum', 'mean']), targetValue: r.pick([1000, 55, 3]) }, { type: 'reach', basis: 'count', targetValue: r.pick([1, 10, 0, 2.7, '3']) }, { type: 'reach', basis: 'rollup', key: 'v', targetValue: 1234567 }])
        : drawGoal(r)
      const shape = r.pick(SHAPES)
      goalLines.push({ goal, shape, out: F.goalLineFor(goal, shape) })
    }
    const defaults = []
    for (const type of ['streak', 'reach', 'range', 'limit']) for (const shape of SHAPES) defaults.push({ type, shape, out: F.defaultGoal(type, shape) })

    const copyNames = ['Run', '', '  ', ' Run ', 'x'.repeat(100), 'x'.repeat(94) + '  y', '読'.repeat(70), '😀'.repeat(60), '👨‍👩‍👧'.repeat(30), 'a '.repeat(50), 'ab'.repeat(48) + '  ']
      .map((name) => ({ name, out: F.copyName(name) }))

    const FOLDERS = [
      { uri: `at://${DID}/${NS}.folder/a`, rkey: 'a', value: { name: 'Body' } },
      { uri: `${SPACE}/${DID}/${NS}.folder/d`, rkey: 'd', space: SPACE, value: { name: 'Crew' } },
      { uri: `at://${DID}/${NS}.folder/b`, rkey: 'b', value: { name: 'Mind' } },
      { uri: '', rkey: 'c', value: { name: 'No uri' } },
    ]
    const folders = [
      [{}, 'none'], [{ inSpace: true }, 'inSpace'], [{ tracker: { uri: RUN, space: null } }, 'public tracker'],
      [{ tracker: { uri: `${SPACE}/${DID}/${NS}.number/x`, space: SPACE } }, 'space tracker'], [{ tracker: { uri: RUN, space: '' } }, 'blank space'],
    ].map(([opts, what]) => ({ what, opts, out: F.folderChoices(FOLDERS, opts).map((f) => f.rkey) }))

    const paths = {
      forPath: ['', '/', 'details', '/who/', '//goal//', 'all', '/all/', 'nope', 'kind', 'Details', 'who/x', ' who'].map((rest) => ({ rest, out: F.stepForPath(rest) })),
      forStep: ['kind', 'details', 'goal', 'who', 'all', 'nope', ''].map((id) => ({ id, out: F.pathForStep(id) })),
    }

    const presetList = Object.values(PRESETS)
    const ideas = []
    for (const q of IDEA_QUERIES) for (const limit of [6, 20]) ideas.push({ q, limit, out: F.searchIdeas(q, PRESETS, limit).map((p) => p.id) })
    const now = new Date(...PINNED)
    const fromIdeas = [...presetList.map((p) => ({ id: p.id, preset: p })), ...IDEAS.map((idea) => ({ id: `idea ${idea.id}`, preset: idea.preset })), { id: 'none', preset: null }]
      .map(({ id, preset }) => ({ id, preset: renew(preset), draft: renew(F.draftFromIdea(preset, { now })) ?? null, words: F.ideaWords(preset) }))

    const checkins = []
    const LIST = [
      { id: 'morning', name: 'Morning', trackers: ['a', 'b'] }, { id: 'evening', name: 'Evening', trackers: ['b', 'c'] },
      { id: 'noon', name: ' ', trackers: ['c', 5] }, { id: 'late', trackers: [] },
    ]
    for (const uri of ['a', 'b', 'c', 'x', '', '5']) checkins.push({ list: LIST, uri, out: F.checkinsWith(LIST, uri) })
    const toggles = [[['morning'], ['evening']], [['morning'], ['morning']], [[], ['a', 'b']], [['a', 'b', 'c'], ['c', 'd']], [['é'], ['é']]]
      .map(([before, after]) => ({ before, after, out: F.membershipToggles(before, after) }))
    const titles = [{ name: 'Evening' }, { name: ' Morning ' }, { name: '' }, {}, { name: '  ' }].map((c) => ({ c, out: F.checkinTitle(c) }))
    const whens = []
    for (let i = 0; i < 60 * times; i++) {
      const schedule = obj([
        ['kind', r.pick(['times', 'random', 'count', 'anytime', 'weekly', ABSENT])],
        ['count', r.pick([ABSENT, 1, 2, 3, '2', 2.7, 0, -1, 30, null, 'x'])],
        ['period', r.pick([ABSENT, 'week', 'day', 'month'])],
      ])
      const c = obj([['id', 'c'], ['schedule', r.chance(0.9) ? schedule : ABSENT], ['paused', r.pick([ABSENT, ABSENT, true, false, 1, 'yes', 0])]])
      const device = obj([
        ['times', r.pick([ABSENT, [], ['20:30'], ['07:00', '12:30']])],
        ['window', r.pick([ABSENT, null, { from: '10:00', to: '20:00' }, { from: '', to: '20:00' }, { from: '22:00', to: '02:00' }])],
      ])
      whens.push({ c, device, out: F.checkinWhen(c, device) })
    }
    whens.push(
      { c: { schedule: { kind: 'times', count: 1 } }, device: { times: ['20:30'] }, out: F.checkinWhen({ schedule: { kind: 'times', count: 1 } }, { times: ['20:30'] }) },
      { c: { schedule: { kind: 'count', count: 2, period: 'week' } }, device: {}, out: F.checkinWhen({ schedule: { kind: 'count', count: 2, period: 'week' } }) },
    )

    const STORED_STEPS = [
      { id: 'a', title: 'Plan', done: true, doneAt: '2026-10-01T10:00:00.000Z', order: 0 },
      { id: 'b', title: 'Tiles', trackerUri: 'at://x/y/z', order: 1, weight: 3 },
      { id: 'c', title: 'Paint', done: false, order: 2, dueDate: '2026-11-01T00:00:00.000Z' },
      { id: 'd', title: '', trackerUri: '', order: 3 }, { title: 'No id' }, { id: 'e', title: 7 },
    ]
    const merges = []
    // check-tracker-form's two cases first.
    merges.push({ stored: STORED_STEPS.slice(0, 3), rows: [{ id: 'c', title: 'Paint walls' }, { id: 'a', title: 'Plan' }, { id: 'b', title: 'Tiles', trackerUri: 'at://x/y/z' }, { id: 'n', title: ' Grout ' }, { id: 'blank', title: '  ' }] })
    merges.push({ stored: STORED_STEPS.slice(0, 3), rows: [{ id: 'a', title: '' }] })
    for (let i = 0; i < 40 * times; i++) {
      const stored = STORED_STEPS.filter(() => r.chance(0.7))
      const rows = Array.from({ length: r.int(0, 6) }, () => ({
        id: r.pick(['a', 'b', 'c', 'd', 'e', 'n', '', 'blank']),
        title: r.chance(0.08) ? r.pick(['漢'.repeat(201), 'a'.repeat(401)]) : r.pick(['', ' Plan ', 'New', '  ']),
        trackerUri: r.pick([undefined, undefined, null, '', 'at://x/y/z', RUN]),
      }))
      merges.push({ stored, rows })
    }
    const mergeOut = merges.map(({ stored, rows }) => ({ stored, rows: rows.map((x) => ('trackerUri' in x ? x : { ...x, trackerUri: undefined })), out: renew(F.mergeMilestones(stored, rows.map((x) => ('trackerUri' in x ? x : { ...x, trackerUri: undefined })))) }))

    const columns = []
    const ROWS = [
      { id: 'n1', key: 'sets', label: 'Sets', type: 'number' }, { id: 'n2', key: 'reps', label: 'Reps', type: 'number' },
      { id: 'n3', key: '', label: 'Weight kg', type: 'number' }, { id: '', key: '', label: 'Loose', type: 'number' },
    ]
    for (let i = 0; i < 28 * times; i++) {
      const fields = ROWS.filter(() => r.chance(0.8))
      const d = {
        substrate: 'dataset', inputMethod: 'form', name: 'S',
        config: obj([['fields', fields], ['rollups', r.pick([ABSENT, [], [{ id: 't', key: '', label: 'Vol', expr: 'sets * reps + weight_kg' }, { id: 'u', key: 'load', label: 'Load', expr: 'reps*reps-sets2' }]])]]),
        goal: r.pick([null, { type: 'reach', basis: 'field', key: r.pick(['sets', 'weight_kg', 'reps']), aggregation: 'sum', targetValue: 3 }, { type: 'reach', basis: 'rollup', key: r.pick(['vol', 'load']), aggregation: 'sum', targetValue: 1 }]),
      }
      const rows = fields.map((f) => (r.chance(0.5) ? { ...f, key: r.pick(['', f.key, 'rounds']), label: r.pick(['Rounds', f.label, 'Kilos']) } : f))
      if (r.chance(0.3)) rows.push({ id: 'n9', key: '', label: 'Extra', type: 'number' })
      const totals = (d.config.rollups || []).map((x) => (r.chance(0.6) ? { ...x, key: r.pick(['', x.key, 'heavy']), label: r.pick(['Heavy', x.label]) } : x))
      columns.push({ draft: d, rows, totals, columns: renew(F.setColumns(d, rows)), totalsOut: renew(F.setTotals(d, totals)) })
    }

    const auto = []
    const FACTS = [
      { records: 40, capped: false, days: 11, total: 21, past: 9, today: 2, last7: [1, null, 3, 2, 2, 1, 2], dates: [], firstDate: '' },
      { records: 40, days: 11, total: 21, past: 9, today: 1, last7: [1, null, 3, 2, 2, 1, 1] },
      { records: 0, days: 11, today: 2, last7: [] }, { records: 3, days: 0, today: 2, last7: [] },
      { records: 5000, days: 300, today: 1234.5, last7: [1000, 2000.25, null, 0, 3, null, 1234.5] },
      { records: 2, days: 1, today: null, last7: [null, null, null, null, null, null, null] }, { records: 1, days: 1, today: 0, last7: [0] },
    ]
    const CONNS = [
      { collection: 'app.bsky.feed.post', metric: 'count' }, { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName' },
      { collection: 'com.example.thing', metric: 'sum', field: 'amount' }, null, { collection: 'app.bsky.feed.like', metric: '' },
    ]
    for (const facts of FACTS) {
      for (const connection of CONNS) {
        for (const unit of ['', 'artists']) for (const importPast of [false, true]) auto.push({ facts, connection, unit, importPast, out: F.autoPreviewTile(facts, { connection, unit, importPast }) })
      }
    }
    auto.push({ facts: null, connection: null, unit: '', importPast: false, out: F.autoPreviewTile(null) })

    const same = []
    const VALUES = [
      undefined, null, 0, 1, '1', 'a', 'é', 'é', true, false, [], [1, 2], [2, 1], {}, { a: 1, b: 2 }, { b: 2, a: 1 }, { a: 1, b: undefined },
      { a: null }, { a: [1, { c: 'x', b: 'y' }] }, { a: [1, { b: 'y', c: 'x' }] }, { 'b': 1, 'B': 1 }, 1.5, 1e21, 'x"y', ' ',
    ]
    for (let i = 0; i < 120 * times; i++) {
      const a = r.pick(VALUES)
      const b = r.chance(0.3) ? a : r.pick(VALUES)
      same.push({ ...(a === undefined ? {} : { a }), ...(b === undefined ? {} : { b }), out: F.sameValue(a, b) })
    }

    return {
      zone: 'Europe/London',
      about:
        'trackerForm.js\'s smaller exports, in Europe/London and en-US. constants: KINDS, AUTO_KIND, NOTE_STYLES, NUMBER_INPUTS, STEPS, ONE_PAGE, VISIBILITY, and kindById(id).id. precision: precisionOptions(current). rescale: rescaleGoal(goal, from, to) (null for none). goalLines: goalLineFor(goal, shape). defaults: defaultGoal(type, shape). copyNames: copyName. folders: folderChoices(FOLDERS, opts), by rkey. paths: stepForPath and pathForStep. ideas: searchIdeas(q, PRESETS, limit), by id. fromIdeas: draftFromIdea(preset, { now }) at 18 October 2026 20:20 London and ideaWords(preset), over PRESETS, the first-run ideas and null. checkins: checkinsWith, membershipToggles, checkinTitle, checkinWhen(c, device). merges: mergeMilestones(stored, rows); each row has its trackerUri key. columns: setColumns(draft, rows) and setTotals(draft, totals). auto: autoPreviewTile(facts, { connection, unit, importPast }). same: sameValue(a, b), a key left out being undefined. An id generateRkey made is *new*.',
      constants,
      precision,
      rescale,
      goalLines,
      defaults,
      copyNames,
      folders,
      paths,
      ideas,
      fromIdeas,
      checkins: { with: checkins, toggles, titles, whens },
      merges: mergeOut,
      columns,
      auto,
      same,
    }
  }
}

/* ---- the registry ---------------------------------------------------------- */

const FIXTURES = {
  'js-tracker-form-drafts': { run: draftsFixture, depth: 2 },
  'js-tracker-form-settings': { run: settingsFixture, depth: 2 },
  'js-tracker-form-parts': { run: partsFixture, depth: 3 },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run: build, depth }] of Object.entries(FIXTURES)) fixture(name, build(load, fail), { zone: LONDON, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs TrackerFormTests with
 * TRACKERKIT_TRACKER_FORM_FIXTURES naming that folder. Run it with
 * TZ=Europe/London. `load` is import() of a path from the repo root, and
 * `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })()
}

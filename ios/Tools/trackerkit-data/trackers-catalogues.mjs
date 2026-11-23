// F-catalogues (05 §4.2 step 2, §5.7, §5.12, §5.13; unit 2e): what the web's
// own code answers for the catalogues of 05, so their Swift ports are
// checked against the JS row by row.
//
//   js-catalogues-presets.json   constants/onboardingPresets.js (every export) and presetShape.js
//   js-catalogues-emoji.json     emojiSearch.js: searchEmojis, suggestEmojis
//   js-catalogues-glyphs.json    trackerGlyph.js: every export but colorIdOf (labels.js's, js-small-labels.json)
//   js-catalogues-ideas.json     firstRunIdeas.js: every export, and the tracker each idea makes
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the real clock or Math.random: the two functions that read the
// clock themselves (buildPresetFields, generateRkey) run with it pinned,
// and the random ids they make are left out.
//
// How values are spelled, because JSON cannot hold them all:
// - an argument or a key the JS was not given (`undefined`) is a key left out;
// - an answer that is `null` is `null`;
// - a moment is whole milliseconds since 1970.
// The Swift suites that read these are OnboardingPresetsTests,
// PresetShapeTests, EmojiSearchTests, TrackerGlyphTests and
// FirstRunIdeasTests (JSCataloguesFixture.swift).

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

// How much is drawn. The committed files are one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

// A row with the keys whose value is undefined left out, in the order given.
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which trackers-catalogues.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

const isPlain = (v) => v !== null && typeof v === 'object' && !Array.isArray(v)
const clone = (v) => JSON.parse(JSON.stringify(v))

// The moment 05 §2.33.4 and §5.13.1 pin, and preset-fields.json with them:
// Sunday 18 October 2026, 20:20 in London.
const PINNED = [2026, 9, 18, 20, 20]

// `fn`'s answer with the global clock held at `ms`, for the JS that reads
// `new Date()` and `Date.now()` itself.
function atClock(ms, fn) {
  const Real = Date
  class Pinned extends Real {
    constructor(...a) {
      super(...(a.length ? a : [ms]))
    }
    static now() {
      return ms
    }
  }
  globalThis.Date = Pinned
  try {
    return fn()
  } finally {
    globalThis.Date = Real
  }
}

// A list of records without the `id` each carries (a step's, a quick
// pick's: generateRkey makes them, at random).
const withoutIds = (rows) => rows.map(({ id, ...rest }) => rest)

/* ---- onboardingPresets.js, presetShape.js -------------------------------------- */

const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const INPUTS = ['toggle', 'counter', 'value', 'rating', 'timer', 'clock', 'note', 'composer', 'choice', 'form', 'scorecard']

async function presetsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const O = await load('src/constants/onboardingPresets.js')
  const S = await load('src/utils/presetShape.js')
  const I = await load('src/utils/firstRunIdeas.js')
  const { LABEL_IDS } = await load('src/utils/labels.js')
  readsAll(fail, 'onboardingPresets.js', O, ['buildPresetFields', 'PERSONAS', 'getPersona', 'ESSENTIALS', 'PRESETS', 'getPreset'])
  readsAll(fail, 'presetShape.js', S, ['shapeOf', 'personaShape'])
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone
  const now = new Date(...PINNED).getTime()
  const r = random(801 + seed)

  /* -- getPreset, getPersona -- */

  const ids = [
    ...Object.keys(O.PRESETS), ...O.PERSONAS.map((p) => p.id), 'essentials', 'nope', '', ' ', 'GEN-WATER', 'gen-water ', ' gen-water', 'gen-wate\u0301r', 'athlete ', 'Athlete',
    // What every JS object inherits: PRESETS[id] finds these, and they are no preset.
    'toString', 'constructor', '__proto__', 'hasOwnProperty', 'valueOf',
  ]
  const lookups = ids.map((id) => {
    const preset = O.getPreset(id)
    const own = Object.prototype.hasOwnProperty.call(O.PRESETS, id)
    if (preset && own && preset.id !== id) fail(`onboardingPresets.js: PRESETS[${JSON.stringify(id)}] has the id ${preset.id}`)
    return row({ id, preset: own ? preset.id : null, inherited: preset && !own ? true : undefined, persona: O.getPersona(id)?.id ?? null })
  })

  /* -- shapeOf, personaShape -- */

  const shapes = [{ none: true, r: S.shapeOf(null) }]
  for (const substrate of [...SUBSTRATES, undefined, 'mystery', '', 'Number']) {
    for (const inputMethod of [...INPUTS, undefined, 'x', '', 'Toggle']) {
      shapes.push(row({ substrate, inputMethod, r: S.shapeOf(row({ substrate, inputMethod })) }))
    }
  }
  const everyId = Object.keys(O.PRESETS)
  const personaShapes = [...O.PERSONAS, O.ESSENTIALS].map((p) => ({ id: p.id, r: S.personaShape(p) }))
  const drawn = [{ none: true, r: S.personaShape(null) }, { presetIds: [], r: S.personaShape({ presetIds: [] }) }]
  for (let i = 0; i < 60 * times; i++) {
    const presetIds = Array.from({ length: r.int(1, 5) }, () => (r.chance(0.12) ? r.pick(['nope', '', 'essentials']) : r.pick(everyId)))
    drawn.push({ presetIds, r: S.personaShape({ presetIds }) })
  }

  /* -- buildPresetFields -- */

  // One build, with the clock pinned. The step ids are random and left out;
  // `steps` says how many were made. A target that is no number is NaN in
  // the JS, which JSON cannot hold: the row says `nanTarget` and the answer
  // leaves the key out.
  const built = (preset) => {
    let fields
    try {
      fields = atClock(now, () => O.buildPresetFields(preset))
    } catch (err) {
      return fail(`onboardingPresets.js#buildPresetFields threw for ${JSON.stringify(preset)}: ${err.message}. The port does not throw: keep that input out.`)
    }
    const out = { r: fields }
    if (Array.isArray(fields.milestones)) {
      out.steps = fields.milestones.length
      if (fields.milestones.some((m) => typeof m.id !== 'string' || !m.id)) fail('onboardingPresets.js#buildPresetFields: a step without an id')
      fields.milestones = withoutIds(fields.milestones)
    }
    if (typeof fields.goal?.targetValue === 'number' && Number.isNaN(fields.goal.targetValue)) {
      delete fields.goal.targetValue
      out.nanTarget = true
    }
    return out
  }

  const fromCatalogue = Object.values(O.PRESETS).map((p) => ({ id: p.id, ...built(p) }))
  const fromIdeas = I.IDEAS.map((i) => ({ idea: i.id, preset: clone(i.preset), ...built(i.preset) }))

  const absent = (list, p = 0.25) => (r.chance(p) ? undefined : r.pick(list))
  const NAMES = ['Run', 'Water', '', null, 'Évening walk', 0, 'x'.repeat(70)]
  const ICONS = ['💧', '🏃', '', null, '✍️', 0]
  const COLORS = ['brick', 'slate', '', null, 'teal', '#3E6CA0']
  const SCALES = [0, 1, 2, 3, 6, 7, -1, 2.9, '2', '1.5', ' 3 ', null, true, 'x', [3], 'Infinity', '-Infinity', '0x2']
  const base = () => row({ name: absent(NAMES, 0.1), icon: absent(ICONS, 0.4), color: absent(COLORS, 0.4), blurb: absent(['A blurb'], 0.7) })

  const TARGETS = [8, 8.5, 2.675, 1.005, -1.5, -2.5, 2.5, 0, 0.004, 10000, '5.5', ' 7 ', '', true, false, [7], null, 1e25, 'abc', {}, [1, 2]]
  const goal = () => {
    switch (r.int(0, 11)) {
      case 0:
        return undefined
      case 1:
        return r.pick([null, {}, { type: null }, { type: '' }, { type: 'limit', targetValue: 5 }, { type: 'range', min: 1, max: 2 }, 'streak', ['reach'], 0, { type: 'Streak' }])
      case 2: case 3: case 4:
        return row({
          type: 'streak',
          frequency: absent(['daily', 'weekly', 'monthly', '', null, 0, 'fortnightly']),
          timesPerPeriod: absent([8, 3, 2, 1, 0, 1.5, 1.0001, '8', '1', ' 2 ', [5], true, null, 'x', -3], 0.3),
          rate: absent([0, 5, 0.8, null, 'x', false], 0.6),
          targetValue: absent([5], 0.9),
        })
      default:
        return row({
          type: 'reach',
          basis: absent(['value', 'count', 'field', 'rollup', '', null], 0.4),
          key: absent(['volume', 'score', '', null, 0], 0.6),
          aggregation: absent(['sum', 'mean', 'latest', '', null], 0.3),
          direction: absent(['increase', 'decrease', '', null], 0.5),
          targetValue: absent(TARGETS, 0.1),
          dueInDays: absent([30, 365, 0, null, '7', 0.5, -3, 1, 1.25, true, 36500, ' 2 '], 0.5),
          scale: absent([0, 1, 2, '2', 7, null, 'x'], 0.5),
        })
    }
  }
  const FIELD_ROWS = [
    { key: 'title', label: 'Title', type: 'text', required: true }, { key: 'sets', label: 'Sets', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
    { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 }, { key: 'kind', label: 'Kind', type: 'choice', vocabulary: ['A', 'B'] }, {}, { key: '' }, null, 5, true,
  ]
  const ROLLUP_ROWS = [{ key: 'volume', label: 'Volume', expr: 'reps * weight' }, { key: 'percent', label: '% complete', expr: 'page / total * 100' }, {}, null, 0]
  const rowsOf = (pool) => r.pick([undefined, null, [], Array.from({ length: r.int(1, 4) }, () => r.pick(pool))])
  const CONNECTIONS = [
    null, {}, { collection: '' }, { collection: '   ' }, { collection: ' app.bsky.feed.post ', metric: 'count' }, { collection: 'fm.teal.alpha.feed.play' },
    { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: ' artistName ', dateField: 'playedTime' }, { collection: 'com.example.thing', metric: 'sum', field: 'amount', dateField: ' when ' },
    { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }, { path: ' ', op: 'eq', equals: 'x' }, { path: 'reply', op: 'absent' }, { path: 'langs', equals: '' }] },
    { collection: 'app.bsky.feed.like', connectedAt: '2020-01-01T00:00:00.000Z', backfilledAt: '2020-01-02T00:00:00.000Z' }, 'app.bsky.feed.post', ['x'], 0, '',
  ]

  const variant = (substrate) => {
    const p = { substrate, ...base() }
    const put = (key, value) => {
      if (value !== undefined) p[key] = value
    }
    if (substrate === 'number') {
      put('inputMethod', absent(['toggle', 'counter', 'value', 'rating', 'rating', 'timer', null, ''], 0.1))
      put('unit', absent(['km', 'glasses', '', null, 0, '$']))
      put('scale', absent(SCALES, 0.3))
      put('rating', absent([{ min: 1, max: 5, labels: ['a', 'b', 'c', 'd', 'e'] }, { min: 0, max: 10 }, {}, { min: null, max: null }, { labels: [] }, { labels: '' }, { labels: null }, { max: 3, labels: ['x'] }, null, 5, 'abc', [1, 5]], 0.3))
      put('presets', absent([[], [{ id: 'easy', label: '5 km', value: 50, op: 'set' }], [{ value: 1 }, { value: 2, op: 'add' }], 'abc', {}, null]))
      put('connection', absent(CONNECTIONS, 0.6))
    } else if (substrate === 'time') {
      put('inputMethod', absent(['clock', 'value'], 0.7))
      put('categories', absent([[], ['Fiction', 'Non-fiction'], [' Deep work ', '', '  ', 'Admin'], [null, 0, false, 'Solo', '\u00a0Co-op\ufeff'], null, 0, '']))
    } else if (substrate === 'list') {
      put('inputMethod', absent(['note', 'composer', 'choice', '', null, 'value'], 0.3))
      put('description', absent(['What went in the ground.', '', null, 0]))
      put('vocabulary', absent([['Sunny', 'Rain'], [], 'abc', null, [''], { a: 1 }]))
    } else if (substrate === 'dataset') {
      put('inputMethod', absent(['form', 'value'], 0.7))
      put('fields', rowsOf(FIELD_ROWS))
      put('rollups', r.chance(0.2) ? r.pick(['abc', {}, 0]) : rowsOf(ROLLUP_ROWS))
    } else if (substrate === 'game') {
      put('format', absent(['solo', 'versus', 'Solo', '', null]))
      put('roundFields', rowsOf(FIELD_ROWS))
      put('entryMode', absent(['cricket', 'generic', '', null]))
      put('rollups', r.chance(0.2) ? r.pick(['abc', {}, 0]) : rowsOf(ROLLUP_ROWS))
      put('scoring', absent([{ key: 'score', aggregation: 'sum', direction: 'high' }, { key: 'score' }, { key: 'strokes', aggregation: 'max', direction: 'low' }, { key: '' }, {}, { aggregation: 'sum' }, { key: 'score', aggregation: '', direction: null }, 'abc', null, ['score']]))
      put('resultMode', absent(['derived', 'manual', 'none', '', null]))
    } else {
      put('milestones', absent([[], ['Outline', 'Act I', 'Type "The End"'], [null, 5, { a: 1 }, 'x', ''], null, 0, ''], 0.15))
    }
    put('goal', goal())
    return p
  }
  // Targets and deadlines whose rounding tells Math.round from a tie away
  // from zero, and a cut to the millisecond from a rounding.
  const goalCases = [
    ...[-2.5, -1.5, 2.5, 0.5, 1.5, -3.5, '7.5', 2.4999, 1e21].flatMap((targetValue) => [
      { substrate: 'number', inputMethod: 'value', goal: { type: 'reach', basis: 'count', targetValue } },
      { substrate: 'number', inputMethod: 'value', scale: 1, goal: { type: 'reach', targetValue } },
      { substrate: 'list', goal: { type: 'reach', targetValue } },
    ]),
    ...[0.123456789, 1.0000000123, 2.9999999999, -0.123456789, -1.0000000077, 1e-9, 365.25, '0.3333333333', 100000].map((dueInDays) => ({
      substrate: 'number', inputMethod: 'value', goal: { type: 'reach', targetValue: 1, dueInDays },
    })),
  ]
  const variants = goalCases.map((preset) => ({ preset: clone(preset), ...built(preset) }))
  for (let i = 0; i < 300 * times; i++) {
    const preset = variant(SUBSTRATES[i % SUBSTRATES.length])
    variants.push({ preset: clone(preset), ...built(preset) })
  }

  // The label a preset wears is its place in the first group that names it.
  const colour = {}
  for (const group of [...O.PERSONAS, O.ESSENTIALS]) group.presetIds.forEach((id, i) => (colour[id] ??= LABEL_IDS[i % LABEL_IDS.length]))
  for (const p of Object.values(O.PRESETS)) if (p.color !== (colour[p.id] || '')) fail(`onboardingPresets.js: ${p.id} is ${p.color}, not the label of its place`)

  return {
    about:
      'constants/onboardingPresets.js and utils/presetShape.js. order: Object.keys(PRESETS). presets: PRESETS. personas, essentials: PERSONAS, ESSENTIALS. labels: LABEL_IDS (a preset wears the label of its place in the first group that names it). lookups: for an `id`, the id of getPreset(id) (`preset`; `inherited` where the JS found something every object inherits, which is no preset) and of getPersona(id) (`persona`). shapes: shapeOf({ substrate, inputMethod }), `none` being shapeOf(null). catalogueShapes: shapeOf of each preset. personaShapes: personaShape of each persona and of ESSENTIALS; drawnShapes: of { presetIds } (`none`: of null). built: buildPresetFields(preset) with the clock at `now`: of each catalogue preset (`id`), of each first-run idea\'s (`idea`), then of drawn presets; the random id of each step is left out and `steps` counts them; `nanTarget` says the goal\'s targetValue was NaN (a target that is no number), which the answer leaves out.',
    zone,
    now,
    order: Object.keys(O.PRESETS),
    presets: O.PRESETS,
    personas: O.PERSONAS,
    essentials: O.ESSENTIALS,
    labels: LABEL_IDS,
    lookups,
    shapes,
    catalogueShapes: Object.values(O.PRESETS).map((p) => ({ id: p.id, r: S.shapeOf(p) })),
    personaShapes,
    drawnShapes: drawn,
    built: [...fromCatalogue, ...fromIdeas, ...variants],
  }
}

/* ---- emojiSearch.js --------------------------------------------------------------- */

async function emojiFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const E = await load('src/utils/emojiSearch.js')
  const M = await load('src/constants/emojis.js')
  const O = await load('src/constants/onboardingPresets.js')
  readsAll(fail, 'emojiSearch.js', E, ['SEARCH_LIMIT', 'searchEmojis', 'suggestEmojis'])
  const r = random(811 + seed)

  const all = M.ALL_EMOJIS
  const wordsOf = (i) => all[i][1].split(' ').filter(Boolean)
  const someWord = () => r.pick(wordsOf(r.int(0, all.length - 1)))
  const someEmoji = () => all[r.int(0, all.length - 1)][0]
  const recase = (w) => (r.chance(0.2) ? w.toUpperCase() : r.chance(0.2) ? w[0].toUpperCase() + w.slice(1) : w)

  // searchEmojis(q, limit, minScore): an argument left out is left to its default.
  const search = []
  const searched = (q, limit, minScore, { whole = false } = {}) => {
    const args = [q]
    if (limit !== undefined || minScore !== undefined) args.push(limit === undefined ? E.SEARCH_LIMIT : limit)
    if (minScore !== undefined) args.push(minScore)
    const { emojis, total } = E.searchEmojis(...args)
    // A long answer is asked for again with a limit, to keep the file small.
    if (emojis.length > 40 && !whole) return searched(q, 12, minScore)
    return search.push(row({ q: q === undefined ? undefined : q, limit, minScore, total, emojis }))
  }

  // 05 §5.12, with every limit left to its default.
  for (const q of ['run', 'water', 'money', 'zin', 'high five', 'sad', '💧', '🏃‍♀️', 'x', '  ', "don't", 'café']) searched(q)
  // What a query can be besides words.
  const ODD = [
    undefined, null, '', ' ', '\t', 'RUN', ' Run ', 'rün', 'ru', 'r', 'running shoe', 'shoe running', 'run run', 'run  shirt', 'run,shirt', 'run-shirt', "run'shirt", 'run_shirt', 'run.shirt', 'run+shirt', 'c++', '100', '1st', '#1', '1', '8ball',
    't-shirt', "rock'n'roll", '-', "'", "'-", '- -', 'é', 'e\u0301', 'ñ', 'ΟΔΟΣ', 'ΣΑΣ', 'İstanbul', 'i\u0307', 'ǅ', 'ß', 'straße', 'ＲＵＮ', 'ｒｕｎ', '日本', 'にほん', '한', '\u1112\u1161\u11ab', 'мир', 'time', 'Time!', 'time?', 'clock time',
    'flag', 'flag: united kingdom', 'united kingdom', 'kingdom united flag', 'heart', 'red heart', 'heart red', 'smile', 'smiling face', 'face', 'person', 'man', 'woman', 'a', 's', 'th', 'the', 'and',
    '🏃', '🏃‍♀️‍➡️', '♀', '♀️', '\u200d', '\ufe0f', '🏽', '🏃🏽', '🏃 ', ' 🏃 ', '🏃🙂', '🙂🏃', 'run 🏃', '🏃 run', '🇬🇧', '🇬', '🇧', '🏴󠁧󠁢󠁳󠁣󠁴󠁿', '🏴', '1\ufe0f\u20e3', '\u20e3', '©', '©\ufe0f', '™', '❤', '❤️', '❤️‍🔥', '🔥', '✍', '✍️', '✍🏽',
    '👨‍👩‍👧', '👨‍👩', '👩‍👧', '🧑‍🌾', '🌾', '!', '?', '.', '…', '—', '_', '$', '€', '%', '😀😀', '🦄', '🫨', '\u00a0', 'run\u00a0shirt', 'run\u3000shirt', 'run\ufeffshirt', 'run\u200bshirt', 'run\nshirt',
  ]
  for (const q of ODD) searched(q)
  for (const [limit, minScore] of [[0], [1], [3], [-1], [-2], [-100], [1000], [8, 4], [8, 6], [8, 7], [8, 1], [8, 0], [8, 2], [8, 3], [8, 5], [8, -5], [undefined, 4], [undefined, 6], [5, 12]]) {
    for (const q of ['run', 'water', 'sad', 'time', 'high five']) searched(q, limit, minScore)
  }
  // Two queries wide enough to pass the limit, in full.
  for (const q of ['a', 's']) searched(q, undefined, undefined, { whole: true })
  if (!search.some((s) => s.total > E.SEARCH_LIMIT && s.emojis.length === E.SEARCH_LIMIT)) fail('emojiSearch.js: no query here passes SEARCH_LIMIT any more')

  const LIMITS = [1, 3, 8, 12, 20]
  const SCORES = [undefined, undefined, undefined, undefined, undefined, 0, 1, 2, 3, 4, 4, 5, 6, 7]
  for (let i = 0; i < 420 * times; i++) {
    const kind = r.int(0, 11)
    const words = wordsOf(r.int(0, all.length - 1))
    const cut = (w) => w.slice(0, r.int(1, Math.max(1, w.length - 1)))
    let q
    if (kind <= 2) q = recase(r.pick(words))
    else if (kind === 3) q = cut(r.pick(words))
    else if (kind <= 5) {
      // Two words of one emoji: both match it.
      q = `${recase(r.pick(words))}${r.pick([' ', '  ', ', ', '-', "'"])}${r.pick(words)}`
    } else if (kind === 6) q = `${cut(r.pick(words))} ${cut(r.pick(words))} ${r.pick(words)}`
    else if (kind === 7) q = `${someWord()} ${someWord()}`
    else if (kind <= 9) q = someEmoji()
    else if (kind === 10) {
      // A piece of an emoji: one code point of it, or it with its end lost.
      const cps = Array.from(someEmoji())
      q = r.chance(0.5) ? r.pick(cps) : cps.slice(0, r.int(1, cps.length)).join('')
    } else q = `${someEmoji()}${r.pick(['', ' ', 'x', someEmoji()])}`
    searched(q, r.pick(LIMITS), r.pick(SCORES))
  }

  // suggestEmojis(text, limit).
  const suggest = []
  const suggested = (text, limit) => suggest.push(row({ text: text === undefined ? undefined : text, limit, r: limit === undefined ? E.suggestEmojis(text) : E.suggestEmojis(text, limit) }))
  for (const text of ['Zine Time · how much time I spend on zine work', 'Water', 'Daily habit tracker log', '', 'Morning run and swim', 'Guitar practice']) suggested(text)
  for (const text of [undefined, null, ' ', 'a an the', 'Go', 'TV', 'Run', 'RUN run Run', 'run run run swim', 'run run run run run run swim', 'run swim run swim run swim run swim bike', 'zine zine zine time time time work spend', 'Read 20 minutes', "Don't break the chain", 'Zoë’s yoga', 'time time time', 'İstanbul', 'ΟΔΟΣ ΣΑΣ', 'sad happy angry', 'Morning coffee, evening tea', 'one two three four five six seven eight', 'dog cat bird fish horse cow pig sheep', 'water.water,water', 'water-bottle', 'work', 'workout', 'log logs logged', 'daily water goal streak', 'habit', '123', '100 push-ups', '5k run', 'café', '💧 water', '한국어 공부']) {
    suggested(text)
  }
  for (const limit of [0, 1, 2, 3, 7, 12, 20, 100, -1, -2, -20]) for (const text of ['Morning run and swim', 'Daily habit tracker log', 'Water']) suggested(text, limit)
  const texts = [...Object.values(O.PRESETS).flatMap((p) => [p.name, `${p.name} · ${p.blurb}`, p.description].filter(Boolean))]
  for (const text of texts) suggested(text, r.pick([undefined, undefined, 7, 12]))
  for (let i = 0; i < 120 * times; i++) {
    const n = r.int(1, 7)
    const text = Array.from({ length: n }, () => (r.chance(0.2) ? r.pick(['daily', 'the', 'log', 'my', 'of', 'tracker']) : recase(someWord()))).join(r.pick([' ', ' ', ', ', ' · ', '-']))
    suggested(text, r.pick([undefined, undefined, 7, 12, 4]))
  }

  return {
    about:
      'utils/emojiSearch.js. limit: SEARCH_LIMIT. search: searchEmojis(q, limit, minScore) as { total, emojis }; an argument a row leaves out was left to its default. The rows are 05 §5.12\'s, queries that are not plain words (capitals, accents, scripts, punctuation, emoji and pieces of emoji), limits and scores no caller passes, two queries wider than SEARCH_LIMIT, then draws from the catalogue\'s own words and emoji. suggest: suggestEmojis(text, limit): 05 §5.12\'s, awkward texts, every preset\'s name and blurb, then draws.',
    limit: E.SEARCH_LIMIT,
    search,
    suggest,
  }
}

/* ---- trackerGlyph.js ------------------------------------------------------------------ */

const CARD_KINDS = ['rating', 'amount', 'count', 'yesno', 'note', 'choice', 'workout', 'time', 'game', 'project']

// What the glyph rule reads of a tracker's value.
const glyphValue = (v) => row({ name: v?.name, icon: v?.icon, inputMethod: v?.inputMethod, connection: v?.connection, color: v?.color })
// What draftAsTracker reads of a draft.
const draftBits = (d) => (d == null ? d : row({ substrate: d.substrate ?? undefined, name: d.name, icon: d.icon, inputMethod: d.inputMethod ?? undefined, connection: d.connection ?? undefined }))

async function glyphsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const G = await load('src/utils/trackerGlyph.js')
  const M = await load('src/constants/emojis.js')
  const F = await load('scripts/preview/fixture.mjs')
  const { buildSocialFixture } = await load('scripts/preview/socialFixture.mjs')
  const { cardKindFor } = await load('src/utils/checkinFlow.js')
  const D = await load('src/utils/trackerDraft.js')
  const T = await load('src/utils/trackerForm.js')
  const O = await load('src/constants/onboardingPresets.js')
  const I = await load('src/utils/firstRunIdeas.js')
  readsAll(fail, 'trackerGlyph.js', G, [
    'TRACKER_GLYPHS', 'FALLBACK_GLYPH', 'EMOJI_GLYPH', 'NAME_GLYPH', 'INPUT_GLYPH', 'SUBSTRATE_GLYPH', 'emojiParts', 'glyphForEmoji', 'glyphForName', 'glyphNameFor', 'draftAsTracker', 'challengeAsTracker', 'colorIdOf',
  ])
  const r = random(821 + seed)
  const pinned = new Date(...PINNED)

  /* -- emojiParts, glyphForEmoji -- */

  const keys = Object.keys(G.EMOJI_GLYPH)
  for (const key of keys) if (Array.from(key).length !== 1) fail(`trackerGlyph.js: the EMOJI_GLYPH key ${key} is not one code point`)
  const VS = ['\ufe0f', '\ufe0e']
  const TONES = ['🏻', '🏼', '🏽', '🏾', '🏿']
  const JOINED = ['♀', '♂', '➡', '🌾', '🍳', '🔥', '🦰']
  const OTHERS = ['🧑', '👩', '👨', '🦄', '🎯', '💬', '🐄', 'R', '1', '#', '🇬', '🇧', '❤']
  const icons = [
    // 05 §5.7's emoji cases.
    '🏋️', '🏋', '🏋\ufe0e', '⚖️', '⚖', '🕯️', '✏️', '⏱️', '♟️', '☮️', '🏃‍♀️', '🏃‍♂️', '🏃‍♀️‍➡️', '🏋️‍♀️', '🧘‍♂️', '🧑‍🌾', '👩‍🌾', '👩‍🍳', '👨‍👩‍👧', '🏃🏽', '💪🏿', '🧘🏻‍♀️', '🤸🏾‍♂️', '🚴🏼', ' 🏃', '🙂🏃', '🏃🙂', '🙂 🏃',
    '1\ufe0f\u20e3', '🇬🇧', '🏴󠁧󠁢󠁳󠁣󠁴󠁿', 'R', '', '🏃🏽‍♀️', 'constructor', 'toString', '5',
    // Space of every kind at either end, and what is no emoji at all.
    '\u00a0🏃\u00a0', '\ufeff💧', '\t📖\n', '\u200b🏃', '🏃\u200b', '\u0085🏃', ' ', '\u200d', '\u200d🏃', '🏃\u200d', '🏃\u200d\u200d🌾', '\ufe0f', '\ufe0f🏃', '🏽', '🏽🏃', '\u20e3', '\u20e3🏃', '🏃\u20e3🌾', 'Run', 'r🏃', '-🏃', '🏃-', '🌾🧑', '🧑🌾', '🧑 🌾',
    '🧑\u200d \u200d🌾', '🧑‍🏽🌾', '🧑🏽‍🌾', '🧑\u200d\ufe0f🌾', '🦄‍🏃', '🦄‍🦄‍📖', '👨‍👩‍👧‍👦', '🧑‍🤝‍🧑', '🏳️‍🌈', '🏴‍☠️', '❤️‍🔥', '👁️‍🗨️', '🐕‍🦺', '🧑🏽‍🦰', '👩🏿‍🚀', '🫱🏻‍🫲🏿',
    // The ends of each range of modifiers, and what lies just outside them: only a modifier is skipped.
    '\u{e0020}🏃', '\u{e007f}🏃', '🏃\u{e0020}🌾', '🏃\u{e007f}\u{200d}🌾', '\u{e001f}🏃', '\u{e0080}🏃', '\u{e0001}🏃', '\u{1f3fb}🏃', '\u{1f3ff}🏃', '\u{1f3fa}🏃', '\u{1f400}🏃',
    '\u{fe0d}🏃', '\u{fe0e}🏃', '\u{fe0f}🏃', '\u{fe10}🏃', '\u{20e2}🏃', '\u{20e3}🏃', '\u{20e4}🏃', '🧑\u{200c}🌾', '🧑\u{200e}🌾', '🧑\u{2060}🌾', '\u{200c}🏃', '🏃\u{200d}\u{e0020}🌾',
    ...keys, ...keys.map((k) => `${k}\ufe0f`), ...keys.map((k) => ` ${k} `),
  ]
  for (let i = 0; i < 260 * times; i++) {
    const bits = []
    const n = r.int(1, 4)
    for (let j = 0; j < n; j++) {
      bits.push(r.chance(0.6) ? r.pick(keys) : r.pick([...OTHERS, ...JOINED]))
      if (r.chance(0.3)) bits.push(r.pick(VS))
      if (r.chance(0.25)) bits.push(r.pick(TONES))
      if (j < n - 1) bits.push(r.pick(['\u200d', '\u200d', '', '', ' ', '\ufe0f\u200d']))
    }
    icons.push(`${r.pick(['', '', '', ' ', '\u00a0'])}${bits.join('')}${r.pick(['', '', ' '])}`)
  }
  const parts = [{ none: true, parts: G.emojiParts(null), glyph: G.glyphForEmoji(null) }, ...icons.map((icon) => ({ icon, parts: G.emojiParts(icon), glyph: G.glyphForEmoji(icon) }))]
  if (G.emojiParts(undefined).length || G.glyphForEmoji(undefined) !== null) fail('trackerGlyph.js: an undefined icon no longer reads as none')

  // Every emoji of the picker: the ones that pick a glyph, and how many pick none.
  const answered = []
  let unanswered = 0
  for (const [emoji] of M.ALL_EMOJIS) {
    const g = G.glyphForEmoji(emoji)
    if (g) answered.push([emoji, g])
    else unanswered++
  }

  /* -- glyphForName -- */

  const names = [
    // 05 §5.7's names, and check-glyphs' fixture names.
    'Build raised beds', 'Beds to weed', 'Weed the flower bed', 'In bed by 11', 'Bed by 10:30', 'Bedtime', 'Naps', 'Make the bed', 'Made my bed', 'Making the bed', 'Bedroom tidy', 'Read before bed', 'Workouts', 'Workout', 'Focus hours', 'Darts',
    'Run', 'Reading', 'Lift', 'Evening jog', 'Garden log', 'Sleep', 'Read every day', 'Lift weights', 'Brunch', 'Already', 'Morning run', 'Cycling', 'Cycle to work', 'Cyclists', 'Bike rides', 'Biking', 'Swimming', 'Swims', 'Night walks',
    'Walk the dog', 'Walking', 'Hiking', 'Hikes', 'Hike miles', 'Sleep cycles', 'Cycle tracking', 'Menstrual cycle', 'Cycle day', 'Walkthroughs', 'Swimwear', 'Posts', 'Runs', 'Songs played', 'Thing', 'Did it', 'Pages', 'Km', 'Old', 'Energy',
    'Practice', 'Diary', 'Weather', 'Meals', 'Chess', 'Family dinner', 'Family run', 'Bread baking', 'Water', 'Stretch', 'Mood', 'Strength', 'Meditate', 'Weight', 'Kitchen reno', 'Cribbage', 'Game night', 'Links shared', 'Sky', 'Resting pulse',
    'Crew km', 'Guitar practice', 'Push-ups', 'Steps', 'Climbing', '100 km in November', 'Yoga', '8 glasses, 30 days', 'Cold plunges', 'Evening walk', 'Evening distance', 'Meditate daily', 'Every day', 'Stretch daily', 'Morning stretch',
    // The edges of each pattern.
    '', ' ', '\t', '\u00a0', 'run', 'RUN', 'rUn', 'runs', 'runner', 'runners', 'running', 'runny', 'rerun', 'run-club', 'run_club', 'run.club', 'run2', '2run', 'run!', '(run)', 'Rún', 'rün', 'ｒｕｎ', 'ru n',
    '5k', '5K', '10k', '10K', '15k', '5km', 'x5k', '5 k', '5k.', 'a 5k!', 'jog', 'jogs', 'jogging', 'jogger', 'ajog', 'marathon', 'Marathons', 'half-marathon', 'ultramarathon', 'walk', 'walks', 'walked', 'walker', 'walkers', 'walking', 'walkies',
    'sidewalk', 'hike', 'hikes', 'hiked', 'hiker', 'hikers', 'hiking', 'hikey', 'swim', 'swims', 'swimming', 'swimmer', 'swimmers', 'swimmy', 'bike ride', 'bike rides', 'bike rider', 'Bike  ride', 'bike\tride', 'bike\u00a0ride', 'bike-ride', 'bikeride',
    'ebike ride', 'bike riding', 'biking', 'bike', 'bikes sold', 'mountain biking',
    'cycle', 'cycles', 'cycled', 'cycling', 'cyclist', 'cyclists', 'cyclic', 'cycler', 'bicycle', 'recycle', 'recycling', 'motorcycle', 'cycle!', 'Cycle', 'CYCLING',
    'sleep cycle', 'Sleep Cycle', 'SLEEP CYCLES', 'sleep  cycle', 'sleep\tcycle', 'sleep\ncycle', 'sleep\u00a0cycle', 'sleep\u3000cycle', 'sleep\ufeffcycle', 'sleep\u200bcycle', 'sleep-cycle', 'sleep/cycle', 'sleep, cycle', 'asleep cycle', 'sleeps cycle',
    'my sleep cycle', 'no-sleep cycle', '_sleep cycle', 'ésleep cycle', 'menstrual cycles', 'period cycle', 'moon cycling', 'life cycle', 'lifecycle', 'spin cycle', 'wash cycle', 'wash cycles', 'washing cycle', 'rinse cycle', 'water cycle',
    'cycle track', 'cycle tracking', 'cycle tracker', 'cycle  tracking', 'cycle\ttracking', 'cycle\u00a0tracking', 'cycle-tracking', 'cycle, tracking', 'cycle trail', 'cycle length', 'cycle lengths', 'cycle day', 'cycle days', 'cycle daily',
    'cycle phase', 'cycle phases', 'cycle sync', 'cycle syncing', 'cycles sync', 'cycling day', 'cyclist day', 'cycle to work day', 'cycle Day 3', 'cycle TRACKING', 'cycle xday', 'cycle  \t day', 'cycle\n\nlength', 'moon cycle day', 'run cycle day',
    'cycle day run', 'sleep cycle run', 'cycle and cycle day', 'cycle day and cycle', 'sleep cycle and cycle', 'cycle sleep cycle',
    'water', 'Water the garden', 'waters', 'watering', 'waterfall', 'underwater', 'hydrate', 'hydration', 'Hydrated', 'dehydrate', 'drink', 'drinks', 'drinking', 'Drinkable', 'undrink',
    'mood', 'moods', 'moody', 'feel', 'feeling', 'feelings', 'felt', 'happiness', 'happy', 'unhappiness', 'stretch', 'stretches', 'stretching', 'stretchy', 'outstretch', 'yoga', 'yogas', 'yogi', 'mobility', 'immobility',
    'strength', 'strengths', 'strengthen', 'lift', 'lifts', 'lifting', 'uplift', 'gym', 'gyms', 'gymnastics', 'workout', 'workouts', 'workoutss', 'work out', 'weights', 'weight', 'weighted', 'training', 'train', 'trainings', 'squat', 'squats', 'squatting',
    'garden', 'gardens', 'gardening', 'gardener', 'plant', 'plants', 'planted', 'planting', 'plantain', 'implant', 'allotment', 'allotments', 'beds', 'bed', 'Beds', 'bedsit', 'flower bed', 'flower beds', 'Flower Bed', 'flower  bed', 'flower\tbed',
    'flower\u00a0bed', 'flower-bed', 'flowers bed', 'sunflower bed', 'raised bed', 'raised bedding', 'seed bed', 'seeds bed', 'veg bed', 'veggie bed', 'vegetable bed', 'vegbed', 'veg beds', 'a veg bed.', 'veg_bed',
    'read', 'reads', 'reading', 'reader', 'ready', 'reread', 'bread', 'book', 'books', 'booking', 'bookshelf', 'notebook', 'ebook', 'e-book',
    'meditate', 'meditation', 'meditating', 'meditated', 'premeditated', 'mindful', 'mindfulness', 'mindfully', 'mind', 'breath', 'breathe', 'breathing', 'breathwork', 'breaths',
    'weigh', 'weighs', 'weighing', 'weigh-in', 'Weigh in', 'outweigh', 'overweight',
    'sleeps', 'sleeping', 'sleepy', 'asleep', 'oversleep', 'bedtime', 'bedtimes', 'bed time', 'nap', 'naps', 'napping', 'snap', 'napkin',
    'in bed', 'to bed', 'bed.', 'bed!', '(bed)', 'Bed', 'BED', 'my bed', 'the bed', 'make the bed', 'Make The Bed', 'MAKE THE BED', 'makes the bed', 'making the bed', 'made the bed', 'make my bed', 'make your bed', 'make our bed', 'make their bed',
    'make a bed', 'make bed', 'make the  bed', 'make  the bed', 'make\tthe bed', 'make the\tbed', 'make\u00a0the bed', 'make the\u00a0bed', 'make-the bed', 'make the-bed', 'remake the bed', 'unmake the bed', 'maker the bed', 'make them bed',
    'make the bed and go to bed', 'go to bed and make the bed', 'make the bedtime', 'make the beds', 'make the flower bed', 'lifemake the bed', '_make the bed', 'émake the bed', 'do make the bed', 'make the bed bed',
    // Letters that are not ASCII never stand for one that is.
    'ſleep', 'wal\u212a', 'ſwim', 'boo\u212a', 'Caféwalk', 'caférun', 'éread', 'readé', 'naïve walk', 'ｗalk', 'wa\u200blk', 'r\u0301un', 'run\u0301', 'ru\u0301n', 'İrun', 'ırun', 'runı', 'ΡΥΝ', 'бег', '走る run', 'run走る', '🏃run', 'run🏃', '🏃 run',
    // Whitespace that is not the JS's, and more than one glyph's word.
    'sleep\u0085cycle', 'sleep\u180ecycle', 'Lift weights and run', 'run and lift weights', 'weights lift', 'water the garden beds', 'read in bed', 'bed read', 'walk and water', 'mood walk', 'gym run', 'book run', 'sleep run', 'weight run', 'meditate run',
    'yoga water', 'garden book', 'breath weight', 'weigh sleep', 'nap bed', 'x'.repeat(200), `${'run '.repeat(40)}`, `${'a'.repeat(300)} run`,
  ]
  const WORDS = [
    'run', 'runs', 'running', 'jog', 'marathon', '5k', '10k', 'walk', 'walks', 'hike', 'hiking', 'swim', 'swims', 'bike', 'ride', 'rides', 'biking', 'cycle', 'cycles', 'cycling', 'cyclist', 'sleep', 'menstrual', 'period', 'moon', 'life', 'spin',
    'wash', 'track', 'tracking', 'length', 'day', 'days', 'phase', 'sync', 'water', 'hydrate', 'drink', 'mood', 'feel', 'happiness', 'stretch', 'yoga', 'mobility', 'strength', 'lift', 'gym', 'workout', 'workouts', 'weights', 'training', 'squat',
    'garden', 'plant', 'allotment', 'beds', 'bed', 'flower', 'raised', 'seed', 'veg', 'veggie', 'read', 'book', 'meditate', 'mindful', 'breath', 'weight', 'weigh', 'sleeping', 'bedtime', 'nap', 'naps', 'make', 'makes', 'making', 'made', 'the', 'my',
    'your', 'our', 'a', 'to', 'in', 'by', 'and', 'daily', 'thing', 'x', '11', 'é', '🏃',
  ]
  const SEPS = [' ', ' ', ' ', ' ', '  ', '\t', '\u00a0', '-', '_', ', ', '.', '/', '', ': ', '\n', '\u3000', ' & ']
  const AFFIX = ['', '', '', '', 's', 'ing', 'ed', 'er', 'x', '1', '_', 'é']
  for (let i = 0; i < 900 * times; i++) {
    let name = ''
    const n = r.int(1, 4)
    for (let j = 0; j < n; j++) {
      let w = `${r.chance(0.08) ? r.pick(['a', 're', 'un', 'x', '_', 'é']) : ''}${r.pick(WORDS)}${r.pick(AFFIX)}`
      if (r.chance(0.25)) w = w[0].toUpperCase() + w.slice(1)
      else if (r.chance(0.08)) w = w.toUpperCase()
      name += w + (j < n - 1 ? r.pick(SEPS) : '')
    }
    names.push(name)
  }
  const forName = [{ none: true, r: G.glyphForName(null) }, ...names.map((name) => ({ name, r: G.glyphForName(name) }))]
  if (G.glyphForName(undefined) !== null) fail('trackerGlyph.js: an undefined name no longer reads as none')

  /* -- the syntax of NAME_GLYPH -- */

  // The port matches a name by hand: its `NamePattern` reads a pattern's own source, with nothing of ICU in it. These hold that
  // matcher to V8 on the syntax it reads, in patterns smaller than the ten: every source against every text, with NAME_GLYPH's flag.
  const PATTERN_SOURCES = [
    'bed', '\\bbed', 'bed\\b', '\\bbed\\b', '\\b(run|runs|running)\\b', '\\b(?:run|runs|running)\\b', 'run|bed', '\\brun|bed\\b', '5k', '\\b10k\\b',
    'jog\\w*', '\\bjog\\w*\\b', 'a\\w*b', 'a\\w+b', 'ab?c', 'ab*c', 'ab+c', 'a\\s*b', 'a\\s+b', 'a\\s?b', 'a b', 'a  b', '\\w', '\\s', '\\b', '\\b\\b', '\\w\\b\\w', 'x\\b y', '\\w\\s\\w', '\\s\\s',
    '\\bcycl(?:e|es|ed|ing)\\b', '\\bcycl(e|es|ed|ing)', 'cycl(?:es|e)\\b', '(?:flower|raised|seed|veg\\w*) bed', '\\b(?:a|ab)(?:c|bcd)(?:d|)\\b', '(a|ab)(c|bcd)',
    '(?<!a)b', '(?<!\\w)x', '(?<!\\s)x', '(?<!a|bc)d', '(?<!\\bsleep\\s)\\bcycle\\b', '(?<!sleep\\s?)cycle', '(?<!\\b(?:make|made) (?:the|my) )\\bbed\\b', '(?<!x)(?<!y)z', '(?<!(?<!a)b)c', '(?<!\\b)x',
    'x(?!y)', 'x(?!\\s+y)', 'x(?!\\w)', '\\bcycle\\b(?!\\s+(?:track\\w*|day\\w*))', '(?!a)\\w', 'x(?!y(?!z))', '(?!\\b)x', 'a(?!b|c)\\w',
    'a|', '|a', '', '()', '(?:)', '(a)(b)', '((a|b)c)d', 'a||b', '(|a)b', '(?<!)x', '(?!)x', 'x(?!)',
  ]
  const PATTERN_TEXTS = [
    '', ' ', 'bed', 'Bed', 'BED', 'beds', 'a bed', 'bed_', '_bed', 'bed-time', 'b\u00e9d', 'the bed', 'make the bed', 'Made My Bed', 'make  the bed', 'remake the bed', 'made my bedtime', 'in bed', 'run', 'RUN', 'runs', 'running', 'brunch', 'run_club',
    'run-club', 'Caf\u00e9run', '5k', '5K', '10k', '110k', '10km', 'a 10K!', 'jog', 'jogging', 'jogs!', 'ajog', 'jog_', 'ab', 'axxb', 'axb', 'a b', 'a  b', 'a\tb', 'a\nb', 'a\u00a0b', 'a\ufeffb', 'a\u0085b', 'a\u200bb', 'a\u3000b', 'abc',
    'ac', 'abbc', 'abbbbc', 'xy', 'x y', 'x  y', 'x\ty', 'x', 'y', 'xz', 'xyz', 'ax', ' x', '_x', '\u00e9x', 'z', 'xz yz', 'az', 'c', 'bc', 'abc d', 'd', 'ad', 'bcd', 'abcd', 'cd', 'acd', 'abbcd',
    'sleep cycle', 'Sleep Cycle', 'sleep  cycle', 'sleep\tcycle', 'sleep\u00a0cycle', 'sleepcycle', 'asleep cycle', 'cycle', 'cycles', 'cycled', 'cycling', 'cyclist', 'recycle', 'cycle_', 'cycle tracker', 'cycle day', 'cycle  days',
    'cycle\u00a0day', 'cycle daily', 'cycle to work', 'cycle-day', 'flower bed', 'raised bed', 'veggie bed', 'veg bed', 'seed  bed', 'flower beds', 'sunflower bed',
    '\u017fleep', 'wal\u212a', '\u212a', '\u0131', '\u0130', 'x\ud83d\ude00y', '\ud83d\ude00', 'a\ud83d\ude00b', '\u00e9', 'e\u0301x', 'w', '9', '_', '-', '\n', 'ww', 'w w', ' w ', '  ',
  ]
  for (const text of PATTERN_TEXTS) if (!text.isWellFormed()) fail(`${JSON.stringify(text)} is not well-formed UTF-16, so no Swift String holds it`)
  if (new Set(PATTERN_SOURCES).size !== PATTERN_SOURCES.length || new Set(PATTERN_TEXTS).size !== PATTERN_TEXTS.length) fail('a pattern or a text of the syntax rows is there twice')
  const patterns = {
    sources: PATTERN_SOURCES,
    texts: PATTERN_TEXTS,
    // One line a source: '1' where `new RegExp(source, 'i').test(text)`, text by text.
    matches: PATTERN_SOURCES.map((source) => {
      const re = new RegExp(source, 'i')
      return PATTERN_TEXTS.map((text) => (re.test(text) ? '1' : '0')).join('')
    }),
  }
  // Each of the ten is written with that syntax alone, and with the flag the rows are made with.
  for (const [re] of G.NAME_GLYPH) if (re.flags !== 'i') fail(`trackerGlyph.js: a name pattern has the flags "${re.flags}"; the port matches with "i" alone`)

  /* -- glyphNameFor -- */

  const CONNECTED = { collection: 'app.bsky.feed.post', metric: 'count' }
  const N = (name, inputMethod = 'toggle', substrate = 'number', icon) => ({ substrate, value: row({ name, inputMethod, icon }) })
  const Tr = (value = {}, substrate = 'number') => row({ substrate, value })
  const Em = (icon, name = 'Thing') => Tr({ name, icon, inputMethod: 'value' })
  // check-glyphs.mjs's cases, in its order: [tracker, kind].
  const cases = [
    [N('Build raised beds', undefined, 'project', '🪵')], [N('Build raised beds', undefined, 'project')], [N('Beds to weed')], [N('Weed the flower bed')], [N('In bed by 11')], [N('Bed by 10:30')], [N('Bedtime')], [N('Naps', 'counter')],
    [N('Make the bed')], [N('Made my bed')], [N('Making the bed', 'counter')], [N('Bedroom tidy')], [N('Read before bed')], [N('Workouts', undefined, 'dataset')], [N('Workout', undefined, 'dataset')], [N('Focus hours', 'value', 'number', '🎯')],
    [N('Darts', 'scorecard', 'game', '🎯')],
    [Tr({ name: 'Run', icon: '📖' })], [Tr({ name: 'Reading', icon: '🏃' }, 'time')], [Tr({ name: 'Lift', icon: '🏋️' })],
    [Tr({ name: 'Evening jog', inputMethod: 'toggle' })], [Tr({ name: 'Garden log', inputMethod: 'note' }, 'list')], [Tr({ name: 'Sleep', inputMethod: 'clock' }, 'time')], [Tr({ name: 'Read every day' })], [Tr({ name: 'Lift weights' })],
    [Tr({ name: 'Read before bed' })], [Tr({ name: 'Brunch', inputMethod: 'counter' })], [Tr({ name: 'Already', inputMethod: 'toggle' })], [Tr({ name: 'Morning run', icon: '🦄' })],
    ...['Cycling', 'Cycle to work', 'Cyclists', 'Bike rides', 'Biking', 'Swimming', 'Swims', 'Night walks', 'Walk the dog', 'Walking', 'Hiking', 'Hikes', 'Hike miles'].map((name) => [Tr({ name, inputMethod: 'value' })]),
    [Tr({ name: 'Run', icon: '🚶' })], [Tr({ name: 'Sleep cycles', inputMethod: 'value' })], [Tr({ name: 'Cycle tracking', inputMethod: 'toggle' })], [Tr({ name: 'Menstrual cycle', inputMethod: 'toggle' })], [Tr({ name: 'Cycle day', inputMethod: 'counter' })],
    [Tr({ name: 'Walkthroughs', inputMethod: 'counter' })], [Tr({ name: 'Swimwear', inputMethod: 'value' })],
    [Tr({ name: 'Posts', icon: '💬', inputMethod: 'value', connection: CONNECTED })], [Tr({ name: 'Runs', inputMethod: 'value', connection: CONNECTED })], [Tr({ name: 'Songs played', icon: '💧', inputMethod: 'counter', connection: CONNECTED })],
    [Tr({ name: 'Thing', connection: CONNECTED }, 'list')], [Tr({ name: 'Did it', inputMethod: 'toggle' })], [Tr({ name: 'Pages', inputMethod: 'counter' })], [Tr({ name: 'Km', inputMethod: 'value' })], [Tr({ name: 'Old', inputMethod: 'timer' })],
    [Tr({ name: 'Energy', inputMethod: 'rating' })], [Tr({ name: 'Practice', inputMethod: 'clock' }, 'time')], [Tr({ name: 'Diary', inputMethod: 'composer' }, 'list')], [Tr({ name: 'Weather', inputMethod: 'choice' }, 'list')],
    [Tr({ name: 'Meals', inputMethod: 'form' }, 'dataset')], [Tr({ name: 'Chess', inputMethod: 'scorecard' }, 'game')],
    [Tr({ name: 'Pages', inputMethod: 'counter' }), 'rating'], [Tr({ name: 'Thing' }, undefined), 'rating'], [null, 'yesno'], [null, 'workout'], [null, 'choice'], [undefined, 'game'],
    ...SUBSTRATES.map((s) => [Tr({ name: 'Thing' }, s)]), [{ kind: 'project', value: { name: 'Thing' } }], [Tr({ name: 'Thing' }, 'mystery')], [null], [undefined], [{}], [Tr({ name: 'Thing', inputMethod: 'unknown' })], [null, 'nonsense'],
    [Tr({ name: 'Thing', inputMethod: 'toString' })], [Tr({ name: 'Thing', icon: 'constructor' })],
    ...['🏋️', '🏋', '🏋\ufe0e', '⚖️', '⚖', '🕯️', '✏️', '⏱️', '♟️', '☮️', '🏃‍♀️', '🏃‍♂️', '🏃‍♀️‍➡️', '🏋️‍♀️', '🧘‍♂️', '🧑‍🌾', '👩‍🌾', '👩‍🍳'].map((icon) => [Em(icon)]),
    [Em('👩‍🍳', 'Bread baking')], [Em('👨‍👩‍👧', 'Family dinner')], [Em('👨‍👩‍👧', 'Family run')],
    ...['🏃🏽', '💪🏿', '🧘🏻‍♀️', '🤸🏾‍♂️', '🚴🏼', ' 🏃', '🙂🏃', '🏃🙂', '🙂 🏃', '1\ufe0f\u20e3', '🇬🇧', '🏴󠁧󠁢󠁳󠁣󠁴󠁿'].map((icon) => [Em(icon)]), [Em('R', 'Run')], [Em('')], [Em(null)], [Em(5)],
    // A caller's kind that is no card's, and one every object inherits.
    [null, 'toString'], [Tr({ name: 'Thing' }, 'toString')], [Tr({ name: 'Thing' }, 'constructor'), 'constructor'], [Tr({ name: 'Thing' }, ''), ''], [{ substrate: null, kind: 'time', value: { name: 'Thing' } }], [{ substrate: 'list', kind: 'time', value: {} }],
    [{ substrate: 'number' }], [{ substrate: 'time', value: null }], [{ value: { name: 'Run' } }], [{ value: { inputMethod: 'clock' } }, 'rating'],
    // A record whose keys are not text: read as String(x) reads them.
    [Tr({ name: 5 })], [Tr({ name: ['Run'] })], [Tr({ name: ['Run', 'x'] })], [Tr({ name: true })], [Tr({ name: { a: 1 } })], [Tr({ name: null, icon: null, inputMethod: null })], [Tr({ name: 0 })], [Tr({ name: '' })], [Tr({ name: '   ', inputMethod: 'rating' })],
    [Tr({ icon: ['🏃'] })], [Tr({ icon: ['🙂', '🏃'] })], [Tr({ icon: [null, '🏃'] })], [Tr({ icon: true })], [Tr({ icon: { a: 1 } })], [Tr({ icon: 0 })], [Tr({ inputMethod: ['toggle'] })], [Tr({ inputMethod: ['toggle', 'x'] })], [Tr({ inputMethod: 5 })],
    [Tr({ inputMethod: true })], [Tr({ inputMethod: '' }), 'rating'], [Tr({ inputMethod: 0 }), 'rating'], [Tr({ inputMethod: 'Toggle' })], [Tr({ inputMethod: 'toggle ' })],
    // A connection of every kind, on a number tracker and off one.
    ...[CONNECTED, {}, { collection: '' }, { collection: 0 }, { collection: 'a' }, { collection: ['x'] }, { collection: true }, { collection: null }, { metric: 'count' }, null, 'app.bsky.feed.post', ['x'], 5, true].flatMap((connection) => [
      [Tr({ name: 'Thing', inputMethod: 'value', connection })], [Tr({ name: 'Thing', inputMethod: 'value', connection }, 'time')], [{ kind: 'number', value: { connection } }],
    ]),
  ]
  const VALUES_NAME = [undefined, 'Thing', 'Thing', 'Run', 'Sleep cycles', 'Make the bed', 'Garden log', '', null, 5]
  const VALUES_ICON = [undefined, undefined, undefined, '🏃', '📖', '🎯', '🦄', '', null, '🧑‍🌾', '💧️', 'R']
  const VALUES_INPUT = [undefined, ...INPUTS, 'unknown', 'toString', '', null]
  for (let i = 0; i < 320 * times; i++) {
    const value = row({ name: r.pick(VALUES_NAME), icon: r.pick(VALUES_ICON), inputMethod: r.pick(VALUES_INPUT), connection: r.chance(0.25) ? r.pick([CONNECTED, {}, { collection: '' }]) : undefined })
    const t = r.chance(0.04) ? r.pick([null, undefined, {}]) : row({ substrate: r.pick([...SUBSTRATES, ...SUBSTRATES, undefined, 'mystery']), kind: r.chance(0.1) ? r.pick(SUBSTRATES) : undefined, value: r.chance(0.05) ? undefined : value })
    cases.push([t, r.chance(0.5) ? r.pick([...CARD_KINDS, 'nonsense', 'toString', '']) : undefined])
  }
  const trackers = cases.map(([t, kind]) => row({ t: t === undefined ? undefined : t, kind, r: kind === undefined ? G.glyphNameFor(t) : G.glyphNameFor(t, { kind }) }))
  for (const g of trackers) if (!G.TRACKER_GLYPHS.includes(g.r)) fail(`trackerGlyph.js#glyphNameFor answered ${g.r}, which is not in TRACKER_GLYPHS`)

  /* -- the preview's trackers, as check-glyphs.mjs gathers them -- */

  const nsids = new Map([F.C.number, F.C.time, F.C.list, F.C.dataset, F.C.game, F.C.project].filter(Boolean).map((nsid) => [nsid, nsid.split('.').pop()]))
  const trackersIn = (obj, out = [], seen = new Set()) => {
    if (!obj || typeof obj !== 'object' || seen.has(obj)) return out
    seen.add(obj)
    if (obj.value && nsids.has(obj.value.$type) && (typeof obj.uri === 'string' || typeof obj.rkey === 'string')) {
      out.push({ uri: obj.uri || `at://space/${obj.value.$type}/${obj.rkey}`, substrate: obj.substrate || nsids.get(obj.value.$type), value: obj.value })
      return out
    }
    for (const v of Array.isArray(obj) ? obj : Object.values(obj)) trackersIn(v, out, seen)
    return out
  }
  const artboard = new Date(F.ARTBOARD_NOW)
  const variants = F.FIXTURE_VARIANTS.filter((v) => !v.includes('<')).concat(['evening:3'])
  const built = variants.map((variant) => F.buildFixture(F.PREVIEW_DID, artboard, { variant }))
  const world = [
    ...built.flatMap((f) => f.snapshot.trackers.map((t) => ({ ...t, from: 'alex' }))),
    ...trackersIn(F.buildSpaceFixture(F.PREVIEW_DID, artboard)).map((t) => ({ ...t, from: 'space' })),
    ...trackersIn(buildSocialFixture(built[0], artboard).repos).filter((t) => !t.uri.startsWith(`at://${F.PREVIEW_DID}/`)).map((t) => ({ ...t, from: 'social' })),
  ]
  const fixtures = []
  const known = new Set()
  const alexDrafts = []
  for (const t of world) {
    const g = G.glyphNameFor(t)
    // The same tracker, the same glyph, whichever screen asks.
    for (const kind of [cardKindFor(t), ...CARD_KINDS]) if (G.glyphNameFor(t, { kind }) !== g) fail(`trackerGlyph.js: ${t.value.name} wears another glyph with the card kind ${kind}`)
    const entry = { from: t.from, substrate: t.substrate, value: glyphValue(t.value), cardKind: cardKindFor(t), r: g, color: G.colorIdOf(t) }
    const key = JSON.stringify(entry)
    if (known.has(key)) continue
    known.add(key)
    fixtures.push(entry)
    // Its settings draft, as it would save (check-glyphs: "its draft, as it would save").
    if (t.from === 'alex') {
      const draft = T.draftFromTracker(t)
      if (G.glyphNameFor(G.draftAsTracker(draft)) !== g) fail(`trackerGlyph.js: the settings draft of ${t.value.name} wears another glyph than its page`)
      alexDrafts.push([draft, undefined, `settings: ${t.value.name}`])
    }
  }
  if (fixtures.length < 30) fail(`the preview holds only ${fixtures.length} different trackers`)

  /* -- draftAsTracker -- */

  const amount = T.pickKind(D.EMPTY_DRAFT, 'amount')
  const auto = T.pickKind(D.EMPTY_DRAFT, 'auto')
  const draftCases = [
    // check-glyphs.mjs: New tracker's preview (DD4).
    [{ ...amount, name: 'Run' }], [{ ...amount, name: 'Run' }, 'amount'], [{ ...amount, name: '' }], [{ ...amount, name: 'Thing', icon: '🏃' }], [{ ...T.pickKind(D.EMPTY_DRAFT, 'yesno'), name: 'Meditate' }], [{ ...T.pickKind(D.EMPTY_DRAFT, 'yesno'), name: 'Vitamins' }],
    [{ ...T.pickKind(D.EMPTY_DRAFT, 'time'), name: 'Reading' }], [{ ...T.pickKind(D.EMPTY_DRAFT, 'notes'), name: 'Garden log' }], [{ ...T.pickKind(D.EMPTY_DRAFT, 'form'), name: 'Meals' }], [{ ...T.pickKind(D.EMPTY_DRAFT, 'project'), name: 'Kitchen reno' }],
    [{ ...T.pickKind(D.EMPTY_DRAFT, 'game'), name: 'Darts' }], [{ ...auto, name: '' }], [{ ...auto, name: 'Posts', connection: { ...auto.connection, collection: 'app.bsky.feed.post' } }], [{ ...auto, name: 'Runs' }], [D.EMPTY_DRAFT], [null],
    ...['rating', 'count'].map((id) => [{ ...T.pickKind(D.EMPTY_DRAFT, id), name: 'Thing' }]),
    ...alexDrafts,
    // An idea's row in New tracker's search: the draft the idea makes.
    ...Object.values(O.PRESETS).map((p) => [T.draftFromIdea(p, { now: pinned }), undefined, `preset: ${p.id}`]),
    ...I.IDEAS.map((i) => [T.draftFromIdea(i.preset, { now: pinned }), undefined, `idea: ${i.id}`]),
  ]
  const DRAFT_CONNECTIONS = [undefined, undefined, undefined, null, {}, { collection: '' }, { collection: 'app.bsky.feed.post', metric: 'count' }, { metric: 'distinct', field: 'x' }, { collection: 'fm.teal.alpha.feed.play', filters: [] }]
  for (let i = 0; i < 160 * times; i++) {
    draftCases.push([
      row({
        substrate: r.pick([...SUBSTRATES, ...SUBSTRATES, undefined, null, '']),
        name: r.pick([undefined, null, '', 'Thing', 'Run', 'Posts', 'Sleep cycles', ' ']),
        icon: r.pick([undefined, undefined, null, '', '🏃', '📖', '🎯']),
        inputMethod: r.pick([undefined, null, '', ...INPUTS]),
        connection: r.pick(DRAFT_CONNECTIONS),
      }),
      r.chance(0.3) ? r.pick(CARD_KINDS) : undefined,
    ])
  }
  const drafts = draftCases.map(([draft, kind, of]) => {
    const subject = G.draftAsTracker(draft)
    return row({ of, draft: draftBits(draft), kind, subject, r: kind === undefined ? G.glyphNameFor(subject) : G.glyphNameFor(subject, { kind }) })
  })
  if (G.draftAsTracker(undefined) !== null) fail('trackerGlyph.js#draftAsTracker(undefined) is no longer null')
  // The idea's row is the tracker it makes (check-glyphs).
  for (const p of [...Object.values(O.PRESETS), ...I.IDEAS.map((i) => i.preset)]) {
    const made = G.glyphNameFor({ substrate: p.substrate, value: D.presetFields(p, { now: pinned }) })
    if (G.glyphNameFor(G.draftAsTracker(T.draftFromIdea(p, { now: pinned }))) !== made) fail(`trackerGlyph.js: the idea row of ${p.name} wears another glyph than the tracker it makes`)
  }

  /* -- challengeAsTracker -- */

  const challengeCases = [
    // check-glyphs.mjs: a streak you don't count yet.
    { name: 'Meditate daily', substrate: 'number', template: { inputMethod: 'toggle' } }, { name: 'Every day', substrate: 'number', template: { inputMethod: 'toggle' } }, { name: 'Every day', substrate: 'number', icon: '💧', template: { inputMethod: 'counter' } },
    { name: 'Every day', substrate: 'number', template: { icon: '🏃', inputMethod: 'value' } }, { name: 'Every day', substrate: 'number', template: {} }, { name: 'Every day', substrate: 'time' }, { name: 'Every day', substrate: 'dataset' },
    { name: 'Every day', substrate: 'list', template: { inputMethod: 'note' } }, { substrate: 'number' }, { name: 'Read every day' }, null, undefined,
    { name: 'Pages', substrate: 'number', icon: '📖', template: { icon: '🏃', inputMethod: 'counter', unit: 'pages' } }, { name: 'Kitchen', substrate: 'project', template: { inputMethod: 'value' } }, { name: 'X' },
    { name: 'Stretch daily', substrate: 'number', goal: { type: 'streak' }, template: { inputMethod: 'toggle' } }, { name: 'Crew streak', substrate: 'number', goal: { type: 'streak' }, template: { inputMethod: 'toggle' } },
    {}, { substrate: '' }, { substrate: null }, { substrate: 'mystery' }, { substrate: 'mystery', template: { inputMethod: 'clock' } }, { substrate: 'game' }, { substrate: 'game', template: { inputMethod: 'scorecard' } }, { substrate: 'project', icon: '🔨' },
    { substrate: 'number', name: '' }, { substrate: 'number', name: 0 }, { substrate: 'number', name: 5 }, { substrate: 'number', name: null }, { substrate: 'number', icon: '', template: { icon: '🏃' } }, { substrate: 'number', icon: 0, template: { icon: '' } },
    { substrate: 'number', template: null }, { substrate: 'number', template: 'x' }, { substrate: 'number', template: ['toggle'] }, { substrate: 'number', template: 5 }, { substrate: 'number', template: { inputMethod: '' } },
    { substrate: 'number', template: { inputMethod: null } }, { substrate: 'number', template: { inputMethod: 'unknown' } }, { substrate: 'time', template: { inputMethod: 'value' } }, { substrate: 'dataset', template: { inputMethod: 0 } },
  ]
  for (let i = 0; i < 120 * times; i++) {
    challengeCases.push(
      row({
        name: r.pick([undefined, 'Every day', 'Read every day', 'Run club', '', 'Thing']),
        substrate: r.pick([...SUBSTRATES, ...SUBSTRATES, undefined, 'mystery']),
        icon: r.pick([undefined, undefined, '🏃', '📖', '', '🎯']),
        template: r.pick([undefined, {}, null, row({ icon: r.pick([undefined, '💧', '']), inputMethod: r.pick([undefined, ...INPUTS, '']), unit: r.pick([undefined, 'km']) })]),
        goal: r.pick([undefined, { type: 'streak' }, { type: 'reach', targetValue: 5 }]),
      }),
    )
  }
  const challenges = challengeCases.map((v) => {
    const subject = G.challengeAsTracker(v)
    if (subject && typeof subject.substrate !== 'string') fail('trackerGlyph.js#challengeAsTracker: a substrate here is not text; the port writes it as text')
    return row({ v: v === undefined ? undefined : v, subject, r: subject ? G.glyphNameFor(subject) : null })
  })

  return {
    about:
      'utils/trackerGlyph.js. glyphs: TRACKER_GLYPHS. fallback: FALLBACK_GLYPH. emoji: EMOJI_GLYPH as [emoji, glyph] pairs, in order. names: NAME_GLYPH as [source, flags, glyph]. patterns: the syntax NAME_GLYPH is written with, in smaller patterns: `matches[i]` has a 1 or a 0 for each of `texts`, 1 where new RegExp(sources[i], \'i\').test(text). input, substrate: INPUT_GLYPH, SUBSTRATE_GLYPH. parts: emojiParts(icon) and glyphForEmoji(icon) (`glyph`), `none` being a null icon. picker: glyphForEmoji over every emoji of ALL_EMOJIS: `answered` as [emoji, glyph], and how many answer none. forName: glyphForName(name). trackers: glyphNameFor(t, { kind }), `t` as { substrate?, kind?, value? }: check-glyphs.mjs\'s cases in its order, then records whose keys are not text, connections of every kind, then draws. fixtures: every different tracker of the preview account (every variant), its space and the people around it, as check-glyphs gathers them: what the glyph rule reads of its value, `cardKind` (checkinFlow.js#cardKindFor), its glyph `r` and colorIdOf (`color`); the exporter stopped if a card kind changed a glyph. drafts: for what draftAsTracker reads of a draft (`draft`: substrate, name, icon, inputMethod, connection; `of` says where a real one came from), the tracker it makes (`subject`, null for none) and glyphNameFor(subject, { kind }). challenges: challengeAsTracker(v) (`subject`) and its glyph, null where there is no tracker.',
    glyphs: G.TRACKER_GLYPHS,
    fallback: G.FALLBACK_GLYPH,
    emoji: Object.entries(G.EMOJI_GLYPH),
    names: G.NAME_GLYPH.map(([re, glyph]) => [re.source, re.flags, glyph]),
    input: G.INPUT_GLYPH,
    substrate: G.SUBSTRATE_GLYPH,
    parts,
    picker: { answered, none: unanswered },
    forName,
    patterns,
    trackers,
    fixtures,
    drafts,
    challenges,
  }
}

/* ---- firstRunIdeas.js ----------------------------------------------------------------- */

async function ideasFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const I = await load('src/utils/firstRunIdeas.js')
  const D = await load('src/utils/trackerDraft.js')
  const R = await load('src/utils/firstRun.js')
  const G = await load('src/utils/trackerGlyph.js')
  const S = await load('src/utils/presetShape.js')
  readsAll(fail, 'firstRunIdeas.js', I, ['IDEAS', 'ideaGroups', 'customName', 'customIdea', 'findIdea', 'ideaIndex'])
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone
  const pinned = new Date(...PINNED)
  const r = random(831 + seed)

  // The tracker each chip makes (05 §5.13.1): its fields through presetFields
  // and through firstRun.js#seedItemsFor (which adds the name and the
  // question), and the glyph and shape it wears.
  const strip = (fields) => {
    const out = clone(fields)
    if (out.milestones) out.milestones = withoutIds(out.milestones)
    if (out.presets) out.presets = withoutIds(out.presets)
    return out
  }
  const made = I.IDEAS.map((i) => {
    const fields = D.presetFields(i.preset, { now: pinned })
    const [seeded] = R.seedItemsFor([i], {}, { now: pinned })
    return {
      id: i.id,
      shape: S.shapeOf(i.preset),
      glyph: G.glyphNameFor({ substrate: i.preset.substrate, value: fields }),
      seededGlyph: G.glyphNameFor({ substrate: seeded.substrate, value: seeded.fields }),
      fields: strip(fields),
      seeded: strip(seeded.fields),
    }
  })

  /* -- customName, customIdea -- */

  const texts = [
    undefined, null, '', ' ', '   ', '\t\n', '  pottery   class ', 'Pottery class', 'pottery', 'x'.repeat(70), 'x'.repeat(64), 'x'.repeat(65), `${'ab '.repeat(30)}`, `  ${'a  '.repeat(40)}`, '😀'.repeat(70), `a${'😀'.repeat(70)}`, `${'é'.repeat(63)}zz`,
    `${'e\u0301'.repeat(40)}`, 'water', '  WATER ', 'Water', 'guitar   practice', 'GUITAR PRACTICE', 'Guitar\tpractice', 'guitar\u00a0practice', 'guitar\u3000practice', 'guitar\ufeffpractice', 'guitar\u200bpractice', 'bluesky posts', 'mood',
    // A first letter whose capital is not one letter, or is no letter of the BMP.
    'ßeta', 'ﬁsh', 'ǆungla', 'ǅungla', 'ŉa', 'ǰ', 'ᾳ', 'ῃdos', 'ıstanbul', 'i\u0307stanbul', 'İstanbul', 'éclair', 'e\u0301clair', 'ñandú', 'σοφία', 'ςοφία', 'ΣΟΦΊΑ', 'ａbc', 'ⓐbc', 'աբգ', 'ꙁemlja', 'ӏ', 'ǳ', 'ǲ', 'ʼn', '𐐨𐐩', '𝒶bc', '😀 smiles',
    '1 thing', '-dash', "'quoted'", '“curly”', 'a', 'A', ' a ', 'á', 'æ', 'ǣ', 'ÿ', 'µ', 'ſ', 'ΐ', 'ϐ', 'ᲀ', 'ᵹ', 'ɐ', 'ꭰ', 'ⰰ', 'ꞌ',
    'Zoë’s  yoga', 'line\nbreak', 'tab\ttab', ' \u00a0 nbsp \u00a0 ', '\ufeffbom', '\u200bzero', 'a\u0085b', 'two  spaces', 'trailing ', ' leading',
  ]
  for (let i = 0; i < 60 * times; i++) {
    const n = r.int(1, 4)
    texts.push(`${r.pick(['', ' ', '  '])}${Array.from({ length: n }, () => r.pick(['water', 'Water', 'WATER', 'guitar', 'practice', 'pottery', 'class', 'Mood', 'sleep', 'éa', 'ßx', 'ǆ', '😀', 'x'.repeat(r.int(1, 30))])).join(r.pick([' ', '  ', '\t', ' \u00a0']))}${r.pick(['', ' '])}`)
  }
  const names = texts.map((text) => {
    const idea = I.customIdea(text)
    if (idea) {
      const want = { id: idea.id, label: idea.label, slot: 'evening', custom: true, asked: true, preset: { substrate: 'number', inputMethod: 'toggle', name: idea.label } }
      if (JSON.stringify(idea) !== JSON.stringify(want)) fail(`firstRunIdeas.js#customIdea no longer makes a yes or no: ${JSON.stringify(idea)}`)
    }
    return row({ text: text === undefined ? undefined : text, name: I.customName(text), id: idea ? idea.id : null })
  })

  /* -- ideaIndex, findIdea -- */

  const indexRows = [[], ['Pottery class'], ['Pottery class', 'pottery class', 'POTTERY  CLASS'], ['water', 'Water'], ['e\u0301clair', 'éclair'], ['', '   ', 'x'], ['Journal', 'journal', 'Garden log']].map((typed) => {
    const extra = typed.map((t) => I.customIdea(t)).filter(Boolean)
    return { typed, ids: [...I.ideaIndex(extra).keys()] }
  })
  // An idea handed in under an id the index already has does not replace it.
  const again = I.ideaIndex([{ ...I.IDEAS[0], label: 'Another' }, null, undefined, I.customIdea('Pottery')])
  if (again.get(I.IDEAS[0].id) !== I.IDEAS[0] || !again.has('custom:pottery')) fail('firstRunIdeas.js#ideaIndex no longer keeps the first idea under an id')

  const finds = []
  const found = (text, typed = []) => {
    const index = I.ideaIndex(typed.map((t) => I.customIdea(t)).filter(Boolean))
    finds.push(row({ text: text === undefined ? undefined : text, typed: typed.length ? typed : undefined, r: I.findIdea(text, index)?.id ?? null }))
  }
  for (const text of ['water', '  WATER ', 'guitar   practice', 'pottery', '', undefined, null, 'Water', 'WATER', 'wáter', 'waters', 'mood', 'Bluesky posts', 'bluesky  posts', 'Bluesky\tPosts', 'guitar\u00a0practice', 'Guitar practice ', 'guitar', 'practice']) found(text)
  for (const text of ['pottery class', 'Pottery class', ' POTTERY   CLASS ', 'pottery', 'éclair', 'e\u0301clair', 'water']) found(text, ['Pottery class', 'éclair'])
  // Every chip and every catalogue idea is found by its own label, however it is typed.
  const everyIdea = [...I.ideaIndex().values()]
  for (const idea of everyIdea) found(r.pick([idea.label, idea.label.toUpperCase(), ` ${idea.label.toLowerCase()} `, idea.label.replace(/ /g, '  ')]))
  for (let i = 0; i < 80 * times; i++) {
    const idea = r.pick(everyIdea)
    const words = idea.label.split(' ')
    found(r.pick([words[0], words.slice(1).join(' '), `${idea.label}s`, `${idea.label} x`, idea.label.slice(0, -1), idea.label.replace(/ /g, '\t'), `\u00a0${idea.label}\u00a0`, idea.label.replace(/a/g, 'á')]))
  }
  if (I.findIdea('water', null) !== null || I.findIdea('water', undefined) !== null) fail('firstRunIdeas.js#findIdea no longer answers null without an index')

  return {
    about:
      'utils/firstRunIdeas.js. ideas: IDEAS. groups: ideaGroups(). made: for each chip, the tracker it makes at `now`: `fields` is trackerDraft.js#presetFields(idea.preset), `seeded` firstRun.js#seedItemsFor([idea])\'s fields (05 §5.13.1), each with the random ids of its steps and quick picks left out; `glyph` and `seededGlyph` are glyphNameFor of a tracker with those fields, `shape` is shapeOf(idea.preset). names: customName(text) (`name`) and the id of customIdea(text), null for none (the exporter checked the rest of the idea: a yes or no named for the words, in the evening). index: the ids of ideaIndex(extra), `extra` being customIdea of each of `typed`. finds: the id of findIdea(text, ideaIndex(extra)), null for none.',
    zone,
    now: pinned.getTime(),
    ideas: I.IDEAS,
    groups: I.ideaGroups(),
    made,
    names,
    index: indexRows,
    finds,
  }
}

/* ---- registration -------------------------------------------------------------------- */

const FIXTURES = {
  'js-catalogues-presets': { run: presetsFixture, depth: 2 },
  'js-catalogues-emoji': { run: emojiFixture, depth: 2 },
  'js-catalogues-glyphs': { run: glyphsFixture, depth: 2 },
  'js-catalogues-ideas': { run: ideasFixture, depth: 2 },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, zone = LONDON, depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_CATALOGUES_FIXTURES naming that folder
 * (JSCataloguesFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it with TZ=Europe/London, as the tool runs this module. `load` is
 * import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = () => 'Europe/London'
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}

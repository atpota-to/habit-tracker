// F-games (04 §2.19, §5.18; build unit 2c): what the web's own cricket.js,
// game.js, gameScorecard.js and constants/gamePresets.js answer, for the
// Swift ports in Util/Games (Cricket, Game, GameScorecard) and
// Model/GamePresets.swift to be held against.
//
//   js-games-cricket.json      cricket.js whole: the tables, faceValue and markGlyph over awkward
//                              inputs, and Cricket matches played turn by turn, through legal and
//                              illegal throws: both sides' marks and points after every turn, whether
//                              it is decided and who wins, the turns in words and the grid at the end;
//                              with gameScorecard.js's marksWords and pendingWords
//   js-games-matches.json      game.js and gameScorecard.js over game trackers of every format, entry
//                              mode, result mode and scoring rule (sum, last, mean, count, a word it
//                              does not know, a key that names no column), each with matches played
//                              round by round: the totals, the reading, who and how long, and the
//                              result after every round, the rounds as rows at the end; and over each
//                              tracker's matches the match in play, the record, its rows, head to
//                              head and the opponents named before; and endButton whole
//   js-games-matches-de.json   what of the file above prints a number, built in de-DE
//   js-games-form.json         the round form: parseNumber, blankRound, roundFromDraft and
//                              roundErrors over drawn columns and typed drafts, each round back into
//                              the form and into words, and stored rounds read the same way;
//                              restoreRoundOps; resultModes, draftResultMode and scoreFieldOptions
//   js-games-presets.json      GAME_TEMPLATES whole (each config made, its row ids by the order they
//                              were made) and toDraftRoundFields over stored columns and editor rows,
//                              with dataset.js's serializeFields and detailOf of what it gives
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes. Nothing reads the real
// clock or Math.random: GAME_TEMPLATES' factories and toDraftRoundFields
// mint row ids with tid.js#generateRkey, which is run with the clock pinned,
// and every id it made is written as `#` and its place in the order made.
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string.
// A key the JS left undefined is absent, or null where the row is a list.
//
// A row is only ever an input the Swift ports are meant to answer as the JS
// does. Where they are narrower on purpose the input is left out, and the
// exporter stops if one slips in:
// - a round column's `key` is a non-empty string or missing (the ports
//   leave out a column with any other key, where the JS keeps a truthy one);
// - a cell's `key` is not a list (the JS reads `["n20"]` as `n20` in
//   Cricket);
// - a round's `index` is a number, text that reads as one, a flag, null or
//   missing (one that reads as NaN sorts by V8's own steps);
// - `rounds`, `fields` and `oppFields` are lists, null or missing, and an
//   entry's `opponent`, `date`, `createdAt` and `startedAt` strings or
//   missing;
// - a result is not a member of Object.prototype (`constructor`);
// - two rounds restoreRoundOps compares hold their cells' keys in one order;
// - a typed figure is one JSON can hold once stored, and a cut text holds no
//   lone surrogate;
// - an editor row's words (`id`, `key`, `label`, `type`, `unit`, a word of
//   `labels` or `vocabulary`) are strings, and a `rating` object holds no
//   key but `min`, `max` and `labels`.
// And it never asks what the JS does not answer: a record it throws on.
//
// `build` at the foot gives the same rows with more draws, for a comparison
// too large to commit (JSGamesFixture.swift says how it is read).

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

// How much is drawn. The committed files are one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
// A number as the fixtures spell it; null for null and undefined.
const num = (x) => (x == null ? null : Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : Number.isNaN(x) ? '7ff8000000000000' : bitsOf(x))
// As a record is: plain data, every object its own, no key that is undefined.
const json = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))
const orNull = (v) => (v === undefined ? null : v)
const LONE = /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/
const inherited = (word) => typeof word === 'string' && word in {}

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which games.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

const CRICKET = ['CRICKET_TARGETS', 'CRICKET_KEYS', 'MARKS_TO_CLOSE', 'faceValue', 'cricketState', 'cricketDecided', 'deriveCricketResult', 'markGlyph']
const GAME = ['RESULT_WORD', 'liveMatchRkey', 'scoreScale', 'resultModeOf', 'scoreWord', 'matchRecord', 'recordLine', 'matchReading', 'readingOf', 'matchWho', 'derivedResult', 'endButton']
const SCORECARD = [
  'RESULTS', 'resultModes', 'isVersus', 'isCricket', 'roundFieldsOf', 'blankRound', 'parseNumber', 'roundFromDraft', 'roundErrors', 'roundToDraft', 'sideWords', 'roundRows', 'matchTotals', 'totalUnit',
  'cricketTurnWords', 'marksWords', 'cricketGrid', 'pendingWords', 'recordRows', 'headToHeadRows', 'recentOpponents', 'matchHead', 'oppName', 'gameLocks', 'scoreFieldOptions', 'draftResultMode', 'restoreRoundOps',
]
const PRESETS = ['GAME_TEMPLATES', 'toDraftRoundFields']

async function modules(load, fail) {
  const C = await load('src/utils/cricket.js')
  const G = await load('src/utils/game.js')
  const S = await load('src/utils/gameScorecard.js')
  const P = await load('src/constants/gamePresets.js')
  const D = await load('src/utils/dataset.js')
  readsAll(fail, 'cricket.js', C, CRICKET)
  readsAll(fail, 'game.js', G, GAME)
  readsAll(fail, 'gameScorecard.js', S, SCORECARD)
  readsAll(fail, 'gamePresets.js', P, PRESETS)
  if (G.readingOf !== G.matchReading) fail('game.js#readingOf is no longer matchReading')
  return { C, G, S, P, D }
}

// `fn`'s answer with the global clock held at `ms`, for tid.js#generateRkey,
// which reads `Date.now()` itself.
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
const PINNED = Date.UTC(2026, 9, 18, 19, 20)
const TID = /^[234567a-z]{13}$/

/* ---- checks on an input ------------------------------------------------------ */

function checkColumns(fail, columns) {
  for (const f of columns || []) {
    if (!f || typeof f !== 'object' || Array.isArray(f)) fail(`a round column of ${JSON.stringify(f)} is no object: the JS throws on it`)
    if (f.key !== undefined && typeof f.key !== 'string') fail(`a round column keyed ${JSON.stringify(f.key)}: the Swift port reads a key that is a string`)
  }
}

function checkRounds(fail, rounds) {
  if (rounds == null) return
  if (!Array.isArray(rounds)) fail(`rounds of ${JSON.stringify(rounds)} is no list`)
  for (const r of rounds) {
    if (!r || typeof r !== 'object' || Array.isArray(r)) continue
    if (r.index != null && Number.isNaN(Number(r.index))) fail(`a round's index of ${JSON.stringify(r.index)} is NaN to the JS, whose sort then follows its own steps`)
    for (const side of ['fields', 'oppFields']) {
      if (r[side] != null && !Array.isArray(r[side])) fail(`a round's ${side} of ${JSON.stringify(r[side])} is no list`)
      for (const c of r[side] || []) if (c && typeof c === 'object' && Array.isArray(c.key)) fail(`a cell keyed ${JSON.stringify(c.key)}: the JS reads a list as its text`)
    }
  }
}

function checkEntry(fail, e) {
  const v = e.value
  for (const k of ['opponent', 'date', 'createdAt', 'startedAt']) if (v[k] != null && typeof v[k] !== 'string') fail(`an entry's ${k} of ${JSON.stringify(v[k])} is not a string`)
  if (inherited(String(v.result))) fail(`a result of ${JSON.stringify(v.result)} is a member of Object.prototype`)
  checkRounds(fail, v.rounds)
}

/* ==========================================================================
   cricket.js
   ========================================================================== */

const CK = ['n20', 'n19', 'n18', 'n17', 'n16', 'n15', 'bull']

// A legal turn: up to three darts, each a miss, a single, a double or a
// treble (the bull has no treble), gathered by target as the turn commits
// them (useCricketTurn: one cell per target with the marks added).
function legalTurn(r, spread = false) {
  const marks = new Map()
  for (let dart = 0; dart < 3; dart++) {
    if (r.chance(0.3)) continue
    const key = !spread && r.chance(0.7) ? r.pick(CK.slice(0, 3)) : r.pick(CK)
    marks.set(key, (marks.get(key) || 0) + (key === 'bull' ? r.int(1, 2) : r.int(1, 3)))
  }
  return [...marks].map(([key, value]) => ({ key, value }))
}

// What no turn the app commits holds, and a record still can.
const ILLEGAL_CELLS = [
  { key: 'n14', value: 2 }, { key: 'N20', value: 1 }, { key: 'bull ', value: 1 }, { key: 'n20', value: -2 }, { key: 'n20', value: 2.7 }, { key: 'n19', value: '2' }, { key: 'n18', value: 'x' },
  { key: 'n17', value: null }, { key: 'n16' }, { value: 3 }, { key: null, value: 3 }, { key: 25, value: 1 }, { key: 'n15', value: true }, { key: 'n20', value: [2] }, { key: 'bull', value: 12 },
  { key: 'n20', value: 1e15 }, { key: 'n19', value: 2 ** 53 + 2 }, { key: 'n18', value: 1e300 }, { key: 'n17', value: 'Infinity' }, { key: 'n16', value: '-Infinity' },
  { key: 'constructor', value: 4 }, { key: 'toString', value: 4 }, { key: '__proto__', value: 4 }, null, 5, 'n20', [], { key: 'n20', value: 0 }, { key: 'n20', value: ' 3 ' },
  { key: 'n20', value: '0x2' }, { key: 'n15', value: -0.5 }, { key: 'n15', value: 3.9999 }, { key: 'n19', value: 9 }, { key: 'bull', value: 3 }, { key: 'n20', value: false },
]

// A round's index as the generator writes one: its place, or something a
// record can hold there instead.
function indexFor(r, place) {
  if (!r.chance(0.12)) return place
  return r.pick([undefined, null, place + 1, place - 1, 0, String(place), ` ${place} `, true, false, 7, place + 0.5, -1, ''])
}

function cricketRound(r, place, illegal, spread = false) {
  const side = r.chance(0.5) ? 'fields' : 'oppFields'
  let cells = legalTurn(r, spread)
  if (illegal && r.chance(0.35)) cells = [...cells, ...Array.from({ length: r.int(1, 2) }, () => json(r.pick(ILLEGAL_CELLS)) ?? null)]
  const round = {}
  const index = indexFor(r, place)
  if (index !== undefined) round.index = index
  if (side === 'fields') round.fields = cells
  else {
    // As the store writes an opponent's turn: an empty `fields` beside it.
    round.fields = []
    round.oppFields = cells
  }
  if (illegal && r.chance(0.08)) round.fields = legalTurn(r) // both sides in one round
  if (illegal && r.chance(0.04)) return r.pick([null, 5, 'x', {}, { index: place }, { index: place, fields: null, oppFields: null }])
  return round
}

// A turn that closes a target the other side has not: as fast as play goes.
function closingMatch(r, length) {
  return Array.from({ length }, (_, place) => {
    const key = CK[Math.floor(place / 2) % 7]
    return place % 2 ? { index: place, fields: [], oppFields: [{ key, value: r.int(1, 3) }] } : { index: place, fields: [{ key, value: r.int(2, 5) }] }
  })
}

const sideRow = (s) => [CK.map((k) => s.marks[k]), num(s.points), s.closedCount, s.allClosed]

async function cricketFixture(load, fail, more = ONCE) {
  const { C, S } = await modules(load, fail)
  const r = random(0x2c0c + more.seed)
  if (JSON.stringify(C.CRICKET_KEYS) !== JSON.stringify(CK)) fail(`cricket.js#CRICKET_KEYS is ${C.CRICKET_KEYS}`)

  const keys = [...CK, 'n14', 'n21', 'n1', 'n', '', 'x', 'N20', 'bull ', 'Bull', '20', 'n2.5', 'n-5', 'n1e3', 'n0x10', 'nInfinity', 'n 7 ', 'nn20', 'ñ20', 'constructor']
  const glyphs = [-3, -1, 0, 1, 2, 3, 4, 7, 9, 1000, 2 ** 31, Number.MAX_SAFE_INTEGER]
  const marks = [-5, -1, 0, 1, 2, 3, 4, 9, 100]

  // 04 §5.18's match (check-timeprojgame's), then the bench's two-marks, then
  // hand-made matches at the edges of the rules.
  const bench = [
    { index: 0, fields: [{ key: 'n20', value: 3 }, { key: 'n19', value: 1 }] },
    { index: 1, fields: [], oppFields: [{ key: 'n20', value: 2 }] },
    { index: 2, fields: [{ key: 'n20', value: 1 }] },
  ]
  const allClosed = (extra) => [{ index: 0, fields: CK.map((key) => ({ key, value: 3 })) }, ...extra]
  const hand = [
    bench,
    [{ index: 0, fields: [{ key: 'n20', value: 2 }] }],
    [],
    allClosed([]),
    allClosed([{ index: 1, fields: [], oppFields: CK.map((key) => ({ key, value: 3 })) }]),
    allClosed([{ index: 1, fields: [], oppFields: [...CK.map((key) => ({ key, value: 3 })), { key: 'n15', value: 4 }] }]),
    [{ index: 0, fields: [], oppFields: [{ key: 'n20', value: 5 }] }, { index: 1, fields: CK.map((key) => ({ key, value: 3 })) }],
    [{ index: 0, fields: [{ key: 'bull', value: 6 }], oppFields: [{ key: 'bull', value: 3 }] }, { index: 1, fields: [{ key: 'bull', value: 2 }] }],
    [{ index: 2, fields: [{ key: 'n20', value: 1 }] }, { index: 0, fields: [], oppFields: [{ key: 'n20', value: 3 }] }, { index: 1, fields: [{ key: 'n20', value: 5 }] }],
    [{ index: 1, fields: [{ key: 'n20', value: 3 }] }, { fields: [{ key: 'n20', value: 1 }] }, { index: null, fields: [], oppFields: [{ key: 'n20', value: 3 }] }, { index: '0', fields: [{ key: 'n20', value: 4 }] }],
    [{ index: 0, fields: [{ key: 'n20', value: 2 }, { key: 'n20', value: 2 }, { key: 'n20', value: 2 }] }],
    [{ index: 0, fields: [{ key: 'n18', value: 'Infinity' }] }, { index: 1, fields: [], oppFields: [{ key: 'n17', value: 'Infinity' }] }],
    closingMatch(r, 14),
    closingMatch(r, 20),
  ]
  const matches = hand.map((rounds) => ({ rounds: json(rounds) }))
  for (let i = 0; i < 46 * more.times; i++) {
    const illegal = i % 3 === 2
    // Every fourth is a whole game: darts at every target, long enough for
    // a side to close them all.
    const spread = i % 4 === 0
    const length = spread ? r.int(30, 44) : r.int(1, illegal ? 10 : 22)
    matches.push({ rounds: Array.from({ length }, (_, place) => json(cricketRound(r, place, illegal, spread)) ?? null) })
  }

  const turnBags = [[], [{ key: 'n17', value: 2 }], [{ key: 'n20', value: 2 }, { key: 'bull', value: 1 }], json(ILLEGAL_CELLS.filter((c) => c !== null)), [{ key: 'n20', value: 2.5 }, { key: 'n19', value: '3' }, { key: 'n18', value: 1e21 }]]
  const pendings = [{}, { n20: 2, bull: 1 }, { n19: 2 }, { n20: 1, n19: 1, bull: 1 }, { n15: -1, n16: 0, n17: 3 }, { x: 4, n14: 2, bull: 2 }, Object.fromEntries(CK.map((k, i) => [k, i + 1]))]

  const rows = matches.map((m, at) => {
    checkRounds(fail, m.rounds)
    const steps = []
    for (let k = 0; k <= m.rounds.length; k++) {
      const s = { value: { rounds: m.rounds.slice(0, k) } }
      const st = C.cricketState(s)
      if (JSON.stringify(st.keys) !== JSON.stringify(CK)) fail('cricketState no longer gives CRICKET_KEYS as its keys')
      // The bare value reads the same: cricketState takes either.
      if (JSON.stringify(C.cricketState(s.value).mine) !== JSON.stringify(st.mine)) fail('cricketState of a bare value no longer reads its rounds')
      steps.push([sideRow(st.mine), sideRow(st.opp), C.cricketDecided(s), C.deriveCricketResult(s)])
    }
    const whole = { value: { rounds: m.rounds } }
    const pending = pendings[at % pendings.length]
    const thrower = at % 2 ? 'opp' : 'mine'
    const grid = S.cricketGrid(whole, pending, thrower)
    return {
      rounds: m.rounds,
      steps,
      turns: m.rounds.map((round) => [S.cricketTurnWords(round?.fields), S.cricketTurnWords(round?.oppFields)]),
      grid: {
        pending,
        thrower,
        rows: grid.rows.map((x) => [x.key, x.label, x.mine.marks, x.mine.glyph, x.mine.closed, x.mine.words, x.opp.marks, x.opp.glyph, x.opp.closed, x.opp.words, x.pending, x.scores]),
        mine: [num(grid.mine.points), grid.mine.closed, grid.mine.allClosed],
        opp: [num(grid.opp.points), grid.opp.closed, grid.opp.allClosed],
      },
    }
  })
  // With no pending turn and no thrower, the grid is the player's to throw.
  const plain = S.cricketGrid({ value: { rounds: bench } })
  if (JSON.stringify(plain) !== JSON.stringify(S.cricketGrid({ value: { rounds: bench } }, {}, 'mine'))) fail('cricketGrid: the defaults are no longer {} and mine')

  return {
    about:
      'cricket.js whole. targets, keys, marksToClose: the tables. face: [key, faceValue]. glyphs: [count, markGlyph]. marksWords, pendingWords: [input, answer] (gameScorecard.js). turnWords: [cells, cricketTurnWords]. matches: each with its rounds, and steps: after 0, 1, … rounds, [mine, opp, cricketDecided, deriveCricketResult], a side being [marks on n20 … bull, points, closedCount, allClosed]; turns: cricketTurnWords of each round\'s fields and oppFields; grid: cricketGrid of the whole match for that pending turn and thrower, rows as [key, label, mine marks, glyph, closed, words, opp marks, glyph, closed, words, pending, scores].',
    targets: C.CRICKET_TARGETS,
    keys: C.CRICKET_KEYS,
    marksToClose: C.MARKS_TO_CLOSE,
    face: keys.map((k) => [k, num(C.faceValue(k))]),
    glyphs: glyphs.map((c) => [c, C.markGlyph(c)]),
    marksWords: marks.map((n) => [n, S.marksWords(n)]),
    pendingWords: pendings.map((p) => [p, S.pendingWords(p)]),
    turnWords: turnBags.map((bag) => [bag, S.cricketTurnWords(bag)]),
    matches: rows,
  }
}

/* ==========================================================================
   game.js and gameScorecard.js over trackers and their matches
   ========================================================================== */

const uriOf = (substrate, rkey) => `at://${DID}/${NS}.${substrate}/${rkey}`
const trackerOf = ({ k, v }) => ({ substrate: 'game', uri: uriOf('game', k), cid: null, rkey: k, value: json(v) })

// The bench's scorecards: check-timeprojgame's three and check-tracker-models' darts.
const BENCH_TRACKERS = [
  { k: 'n', v: { name: 'Game night', format: 'versus', roundFields: [{ key: 'points', label: 'Points', type: 'number', scale: 0 }], scoring: { key: 'points', aggregation: 'sum', direction: 'high' }, resultMode: 'derived' } },
  {
    k: 'g',
    v: {
      name: 'Golf',
      format: 'solo',
      roundFields: [{ key: 'hole', label: 'Hole', type: 'number', scale: 0 }, { key: 'strokes', label: 'Strokes', type: 'number', scale: 1 }, { key: 'note', label: 'Note', type: 'text' }, { key: 'water', label: 'In the water', type: 'toggle' }],
      scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' },
    },
  },
  { k: 'd', v: { name: 'Darts', format: 'versus', entryMode: 'cricket', resultMode: 'derived' } },
  { k: 'darts', v: { name: 'Darts', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }], scoring: { key: 'score', aggregation: 'sum', direction: 'high' }, resultMode: 'manual' } },
]

const COLUMN_KEYS = ['points', 'score', 'hole', 'strokes', 'par', 'note', 'water', 'pick', 'sets', 'time', 'mood', 'Points']
const COLUMN_TYPES = ['number', 'number', 'number', 'duration', 'rating', 'toggle', 'text', 'choice', undefined, 'banana', 'Number']
const SCALES = [undefined, 0, 0, 1, 2, 3, 6, 7, -1, 2.5, '2', null, true]
const UNITS = [undefined, undefined, '', 'pts', 'km', ' kg ', 0, 5]
const LABELS = (key) => [key[0].toUpperCase() + key.slice(1), key, 'Number reached', '', undefined, 7, 'In the water']

function drawColumns(r, cricket) {
  if (cricket && r.chance(0.8)) return r.chance(0.5) ? undefined : [...CK.map((k) => ({ key: k, label: k === 'bull' ? 'Bull' : k.slice(1), type: 'number', scale: 0 }))]
  const n = r.int(r.chance(0.1) ? 0 : 1, 4)
  return Array.from({ length: n }, () => {
    const key = r.chance(0.06) ? r.pick([undefined, '']) : r.pick(COLUMN_KEYS)
    const col = {}
    if (key !== undefined) col.key = key
    const label = r.pick(LABELS(key || 'col'))
    if (label !== undefined) col.label = label
    const type = r.pick(COLUMN_TYPES)
    if (type !== undefined) col.type = type
    const scale = r.pick(SCALES)
    if (scale !== undefined) col.scale = scale
    const unit = r.pick(UNITS)
    if (unit !== undefined) col.unit = unit
    return col
  })
}

const AGGREGATIONS = [undefined, 'sum', 'sum', 'last', 'mean', 'count', 'max', '']
const DIRECTIONS = [undefined, 'high', 'low', 'low', 'banana', '']

function drawScoring(r, columns) {
  if (r.chance(0.15)) return r.pick([undefined, null, {}, 'sum', { aggregation: 'count' }, { aggregation: 'count', direction: 'low' }])
  const keys = (columns || []).map((c) => c.key).filter((k) => k !== undefined)
  const key = keys.length && r.chance(0.85) ? r.pick(keys) : r.pick(['vspar', 'missing', '', undefined])
  const s = {}
  if (key !== undefined) s.key = key
  const agg = r.pick(AGGREGATIONS)
  if (agg !== undefined) s.aggregation = agg
  const dir = r.pick(DIRECTIONS)
  if (dir !== undefined) s.direction = dir
  return s
}

function drawTracker(r, i) {
  const v = { name: `Game ${i}` }
  const format = r.pick([undefined, 'versus', 'versus', 'solo', 'solo', 'Solo', 'x'])
  if (format !== undefined) v.format = format
  const entryMode = r.pick([undefined, undefined, 'generic', 'cricket', 'cricket', 'Cricket'])
  if (entryMode !== undefined) v.entryMode = entryMode
  const resultMode = r.pick([undefined, 'derived', 'manual', 'none', 'x', '', 'derived'])
  if (resultMode !== undefined) v.resultMode = resultMode
  const columns = drawColumns(r, entryMode === 'cricket')
  if (columns !== undefined) v.roundFields = columns
  if (r.chance(0.2)) v.rollups = [{ key: 'vspar', label: 'vs Par', expr: 'strokes - par' }]
  const scoring = drawScoring(r, columns)
  if (scoring !== undefined) v.scoring = scoring
  return { k: `t${i}`, v }
}

const OPPONENTS = ['Sam', ' Sam ', 'sam', 'SAM', 'Ada', 'ada ', 'Bo', 'Zoë', 'zoë', '', '  ', null, undefined, 'Jonas', 'Ana']
const RESULTS_DRAWN = [undefined, undefined, 'win', 'loss', 'draw', 'x', '', 'Win']

// A cell of a points game: by the column's type, with what a record can hold.
function cellFor(r, col) {
  const cell = { key: col.key }
  if (r.chance(0.05)) delete cell.key
  if (col.type === 'text') cell.text = r.pick(['Windy', ' calm ', '', 0, 'x'.repeat(3)])
  else if (col.type === 'choice') cell.choice = r.pick(['Red', 'Blue', '', 'Red '])
  // Another client can write a yes or no as any number: 0.5 and -1 are below the `>= 1` line.
  else if (col.type === 'toggle') cell.value = r.pick([0, 1, 1, 2, '1', true, null, 0.5, '0.5', -1])
  else if (r.chance(0.9)) cell.value = r.pick([0, 1, 3, 12, 44, 38, 140, 161, -3, 100, 1505, 7, 29, 35])
  else cell.value = r.pick([null, '45', 2.5, 'x', 'Infinity', true, 2 ** 53 + 2])
  return cell
}

function pointsRound(r, place, columns, versus) {
  const usable = (columns || []).filter((c) => c.key)
  const side = () => {
    if (r.chance(0.05)) return r.pick([null, []])
    const cells = usable.filter(() => r.chance(0.85)).map((c) => cellFor(r, c))
    if (r.chance(0.08)) cells.push(r.pick([{ key: 'other', value: 9 }, { key: 5, value: 9 }, null, 5, { value: 4 }]))
    if (r.chance(0.05) && cells.length) cells.push(json(cells[0]))
    return cells
  }
  const round = {}
  const index = indexFor(r, place)
  if (index !== undefined) round.index = index
  round.fields = side()
  if (versus ? r.chance(0.9) : r.chance(0.1)) round.oppFields = side()
  if (r.chance(0.03)) return r.pick([null, 5, 'x', {}])
  return round
}

let rkeys = 0
const stamp = (day, h, m) => `2026-10-${String(day).padStart(2, '0')}T${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}:00.000Z`

function drawMatches(r, t, A, C) {
  const v = t.value
  const cricket = v.entryMode === 'cricket'
  const versus = v.format !== 'solo'
  const n = r.int(0, 5)
  return Array.from({ length: n }, () => {
    const length = r.int(0, cricket ? 12 : 6)
    const rounds = Array.from({ length }, (_, place) => (cricket ? cricketRound(r, place, r.chance(0.3)) : pointsRound(r, place, v.roundFields, versus)))
    const day = r.int(1, 18)
    const value = { $type: `${NS}.entry`, tracker: t.uri, trackerKind: 'game', rounds }
    if (r.chance(0.92)) value.date = r.chance(0.95) ? `2026-10-${String(day).padStart(2, '0')}` : r.pick(['', 'junk'])
    if (r.chance(0.92)) value.createdAt = stamp(day, r.int(8, 22), r.pick([0, 15, 30]))
    if (r.chance(0.8)) value.startedAt = r.chance(0.9) ? value.createdAt || stamp(day, 19, 40) : r.pick(['', stamp(day, 23, 59)])
    const opponent = r.pick(OPPONENTS)
    if (opponent !== undefined) value.opponent = opponent
    const end = r.next()
    if (end < 0.35) {
      value.endedAt = stamp(day, 23, 0)
      // A finished match carries the result its scores gave, as the store stamps it.
      const derived = cricket ? C.deriveCricketResult({ value }) : A.deriveGameResult({ value }, v.scoring, { scale: 0 })
      if (derived) value.result = derived
    } else if (end < 0.5) {
      value.result = r.pick(RESULTS_DRAWN.filter(Boolean))
      if (r.chance(0.5)) value.endedAt = stamp(day, 23, 0)
    } else if (end < 0.55) {
      value.endedAt = r.pick([stamp(day, 23, 0), ''])
    }
    if (r.chance(0.1)) value.value = r.pick([301, 0, null])
    const rkey = r.chance(0.04) ? '' : `m${String(++rkeys).padStart(4, '0')}`
    return { rkey, value: json(value) }
  })
}

// The bench's own matches: check-tracker-models' darts entries and the
// check-timeprojgame ones, as those scripts build them.
function benchMatches(t) {
  const m = (rkey, rounds, extra = {}) => ({ rkey, value: { $type: `${NS}.entry`, tracker: t.uri, trackerKind: 'game', rounds, startedAt: '2026-10-18T19:40:00.000Z', createdAt: '2026-10-18T19:40:00.000Z', ...extra } })
  const won = (rkey, opp, a, b, i) =>
    m(rkey, [{ index: 0, fields: [{ key: 'points', value: a }], oppFields: [{ key: 'points', value: b }] }], { opponent: opp, endedAt: 'x', result: a > b ? 'win' : a < b ? 'loss' : 'draw', startedAt: `2026-10-1${i}T10:00:00Z` })
  if (t.rkey === 'n') {
    return [
      m('m', [{ index: 0, fields: [{ key: 'points', value: 44 }], oppFields: [{ key: 'points', value: 38 }] }, { index: 1, fields: [{ key: 'points', value: 29 }], oppFields: [{ key: 'points', value: 35 }] }], { opponent: 'Sam' }),
      won('1', 'Sam', 131, 108, 0),
      won('2', 'Ada', 66, 85, 1),
      won('3', 'Sam', 70, 70, 2),
      m('live', [], { opponent: 'Sam', startedAt: '2026-10-13T10:00:00Z' }),
    ]
  }
  if (t.rkey === 'g') return [m('g', [{ index: 0, fields: [{ key: 'hole', value: 3 }, { key: 'strokes', value: 45 }, { key: 'note', text: 'Windy' }, { key: 'water', value: 1 }] }])]
  if (t.rkey === 'd') {
    return [
      m('c', [{ index: 0, fields: [{ key: 'n20', value: 3 }, { key: 'n19', value: 1 }] }, { index: 1, fields: [], oppFields: [{ key: 'n20', value: 2 }] }, { index: 2, fields: [{ key: 'n20', value: 1 }] }], { opponent: 'Jonas' }),
    ]
  }
  const e = (rkey, extra) => ({ rkey, value: { $type: `${NS}.entry`, tracker: t.uri, trackerKind: 'game', visibility: 'public', ...extra } })
  return [
    e('tid0032', { createdAt: '2026-09-17T19:00:00.000Z', date: '2026-09-17', startedAt: '2026-09-17T19:00:00.000Z', endedAt: '2026-09-17T20:00:00.000Z', result: 'win', opponent: 'Sam', value: 301, rounds: [{ index: 0, fields: [{ key: 'score', value: 140 }], oppFields: [{ key: 'score', value: 100 }] }, { index: 1, fields: [{ key: 'score', value: 161 }], oppFields: [{ key: 'score', value: 120 }] }] }),
    e('tid0033', { createdAt: '2026-09-18T19:00:00.000Z', date: '2026-09-18', startedAt: '2026-09-18T19:00:00.000Z', endedAt: '2026-09-18T20:00:00.000Z', result: 'loss', opponent: 'Sam', rounds: [{ index: 0, fields: [{ key: 'score', value: 90 }], oppFields: [{ key: 'score', value: 130 }] }] }),
    e('live1', { createdAt: '2026-09-19T12:00:00.000Z', date: '2026-09-19', startedAt: '2026-09-19T12:00:00.000Z', opponent: 'Ana', rounds: [{ index: 0, fields: [{ key: 'score', value: 121 }], oppFields: [{ key: 'score', value: 98 }] }] }),
  ]
}

const totalsRow = (x) => [num(x.mine), num(x.opp), x.mineText, x.oppText, x.line]
const rowsOf = (rows) => rows.map((x) => [orNull(x.index), x.n, x.mine, x.opp])

function trackerRows({ G, S }, t, entries, wordsOnly) {
  const rec = G.matchRecord(t, entries)
  const words = {
    bestText: rec.bestText,
    recordRows: S.recordRows(t, entries).map((x) => [x.label, x.value]),
    matches: entries.map((e) => {
      const steps = []
      const rounds = e.value.rounds || []
      for (let k = 0; k <= rounds.length; k++) {
        const s = { ...e, value: { ...e.value, rounds: rounds.slice(0, k) } }
        const row = [totalsRow(S.matchTotals(t, s)), G.matchReading(t, s), G.matchReading(t, s, { liveRkey: e.rkey })]
        if (!wordsOnly) row.push(G.matchWho(t, s), G.derivedResult(t, s))
        steps.push(row)
      }
      return { steps, rows: rowsOf(S.roundRows(t, e)) }
    }),
  }
  if (wordsOnly) return words
  for (const [i, e] of entries.entries()) {
    words.matches[i].head = S.matchHead(t, e)
    words.matches[i].oppName = S.oppName(e)
    words.matches[i].reading = G.readingOf(t, e)
  }
  // scoreScale hands the column's `scale || 0` on as it is (`'2'`, 2.5, 9);
  // every reader clamps it (scale.js#clampScale), and the port answers that.
  const scale = G.scoreScale(t)
  return {
    scoreScale: Math.max(0, Math.min(6, Number.isFinite(scale) ? Math.trunc(scale) : 0)),
    resultMode: G.resultModeOf(t),
    // A unit that is no string is handed on as it is (`f.unit || …`); every
    // reader prints it, and the Swift port answers that text.
    scoreWord: String(G.scoreWord(t)),
    totalUnit: String(S.totalUnit(t)),
    versus: S.isVersus(t),
    cricket: S.isCricket(t),
    roundFields: S.roundFieldsOf(t).map((f) => f.key),
    blank: S.blankRound(S.roundFieldsOf(t)),
    locks: [0, 1, 2, 5, -1].map((n) => {
      const l = S.gameLocks(t, n)
      return [n, l.count, l.format, l.cricket, l.words]
    }),
    noSession: [G.derivedResult(t, null), totalsRow(S.matchTotals(t, null)), S.matchHead(t, null), S.oppName(null), rowsOf(S.roundRows(t, null))],
    live: G.liveMatchRkey(entries),
    record: [rec.played, rec.unfinished, rec.wins, rec.losses, rec.draws, rec.decisive, rec.winPct, num(rec.best), rec.headToHead.map((h) => [h.opponent, h.wins, h.losses, h.draws, h.games])],
    headToHeadRows: S.headToHeadRows(t, entries).map((x) => [x.label, x.value, x.games]),
    opponents: [4, 1, 0, 10].map((limit) => S.recentOpponents(entries, limit)),
    ...words,
  }
}

async function matchesFixture(load, fail, more = ONCE, { wordsOnly = false } = {}) {
  const { C, G, S } = await modules(load, fail)
  const A = await load('src/utils/analytics.js')
  const r = random(0x2c0d + more.seed)
  rkeys = 0
  const trackers = BENCH_TRACKERS.map(trackerOf)
  for (let i = 0; i < 40 * more.times; i++) trackers.push(trackerOf(drawTracker(r, i)))
  const cases = trackers.map((t) => {
    checkColumns(fail, t.value.roundFields)
    const entries = BENCH_TRACKERS.some((b) => b.k === t.rkey) ? benchMatches(t).map(json) : drawMatches(r, t, A, C)
    for (const e of entries) checkEntry(fail, e)
    return { tracker: { k: t.rkey, v: t.value }, entries, ...trackerRows({ G, S }, t, entries, wordsOnly) }
  })
  if (wordsOnly) {
    return {
      about: 'What of js-games-matches.json prints a number, built with LC_ALL=de_DE.UTF-8, for the same cases in their order: bestText, recordRows, and for each match its steps as [matchTotals, matchReading, matchReading with liveRkey its own rkey] and its roundRows.',
      cases: cases.map(({ bestText, recordRows, matches }) => ({ bestText, recordRows, matches })),
    }
  }

  // endButton whole.
  const modes = ['manual', 'derived', 'none', 'x', '']
  const results = [null, 'win', 'loss', 'draw']
  const ends = []
  for (const mode of modes) for (const picked of results) for (const derived of results) {
    const b = G.endButton(mode, picked, derived)
    ends.push([mode, picked, derived, b.label, b.disabled, b.result === undefined ? 'byGame' : b.result === null ? 'needsPick' : b.result])
  }
  if (G.endButton('none').label !== 'End the match') fail('endButton with no pick and no result no longer ends the match')

  return {
    about:
      'game.js and gameScorecard.js over game trackers. cases: a tracker ({ k, v }), its matches ({ rkey, value }), and scoreScale (as clampScale reads it: every reader clamps it), resultModeOf, scoreWord, totalUnit, isVersus, isCricket, the keys of roundFieldsOf, blankRound of them, gameLocks as [count asked, count, format, cricket, words], noSession: [derivedResult, matchTotals, matchHead, oppName, roundRows] of no match, live: liveMatchRkey, record: matchRecord as [played, unfinished, wins, losses, draws, decisive, winPct, best, headToHead], recordRows, headToHeadRows, opponents: recentOpponents at limits 4, 1, 0 and 10, bestText; and for each match: steps, after 0, 1, … of its rounds in the order the record holds them, [matchTotals as [mine, opp, mineText, oppText, line], matchReading, matchReading with liveRkey its own rkey, matchWho, derivedResult]; rows: roundRows of the whole match as [index, n, mine, opp]; head, oppName and reading (readingOf) of the whole match. ends: endButton(resultMode, picked, derived) as [resultMode, picked, derived, label, disabled, result], result byGame for undefined and needsPick for null.',
    results: G.RESULT_WORD,
    recordLines: [[3, 1, 0], [3, 1, 2], [0, 0, 0], [12, 7, 1]].map(([w, l, d]) => [w, l, d, G.recordLine(w, l, d)]),
    cases,
    ends,
  }
}

/* ==========================================================================
   The round form
   ========================================================================== */

const TYPED = [
  '', ' ', '12', '7.5', '7,5', ' 4,5 ', '1e3', 'abc', '-3', '.5', '5.', '+2', '1,000', '1,000.5', '00012', '-0', '١٢', '12 ', ' 12', '1.2.3', '-.5', '0x10', 'Infinity',
  'Windy', '  Windy  ', 'Red', 'true', '9'.repeat(25), 'é'.repeat(320), '😀'.repeat(160), ` ${'a'.repeat(310)}`, true, false,
]

function drawDraft(r, columns) {
  const side = () => {
    const out = {}
    for (const c of columns) {
      if (!c.key || r.chance(0.12)) continue
      out[c.key] = c.type === 'toggle' && r.chance(0.7) ? r.chance(0.5) : r.pick(TYPED)
    }
    if (r.chance(0.08)) out.other = '5'
    return out
  }
  return { mine: side(), opp: side() }
}

function restoreCase(r) {
  const cell = (key, value) => ({ key, value })
  const round = (index, ...cells) => {
    const out = { fields: cells }
    if (index !== undefined) out.index = index
    if (r.chance(0.3)) out.oppFields = [cell('p', r.int(0, 9))]
    return out
  }
  const n = r.int(0, 4)
  let current = Array.from({ length: n }, (_, i) => round(i, cell('p', r.int(0, 9))))
  if (r.chance(0.2)) current = current.reverse()
  if (r.chance(0.1) && current.length) current[0].fields.push(r.pick([null, 5, { value: 3 }, { key: null, value: 2 }, { key: 'q' }, { key: 5, value: 1 }]))
  const removed = r.chance(0.08) ? r.pick([null, undefined]) : round(r.pick([undefined, r.int(0, 4)]), cell('p', r.int(0, 9)))
  const index = r.chance(0.1) ? r.pick([null, undefined]) : r.int(-2, 6)
  return { current: json(current), removed: json(removed), index }
}

function draftRows(r) {
  const types = ['number', 'rating', 'duration', 'toggle', 'text', 'choice', '', 'banana']
  return Array.from({ length: r.int(0, 5) }, (_, i) => ({
    id: `r${i}`,
    key: r.pick(['', 'points', 'score', 'Strokes', ' hole ']),
    label: r.pick(['Points', 'Score', '', '  ', 'Hole', 'Rep Max (kg)']),
    type: r.pick(types),
    unit: r.pick(['', 'pts']),
    scale: r.pick([0, 1, '2', 9]),
    rating: { min: 1, max: 5, labels: [] },
    vocabulary: [],
    required: r.chance(0.2),
  }))
}

async function formFixture(load, fail, more = ONCE) {
  const { S } = await modules(load, fail)
  const r = random(0x2c0f + more.seed)

  const parse = [...TYPED, null, undefined].map((raw) => [orNull(raw), num(S.parseNumber(raw))])

  // Check-timeprojgame's NIGHT and GOLF columns first.
  const tables = [BENCH_TRACKERS[0].v.roundFields, BENCH_TRACKERS[1].v.roundFields, [], [{ key: 'only', label: 'Only', type: 'number', unit: 'pts' }], [{ key: 'flag', label: 'Flag', type: 'toggle', unit: 'x' }]]
  for (let i = 0; i < 46 * more.times; i++) tables.push(drawColumns(r, false) || [])
  const benchDrafts = [
    [{ mine: { points: '' }, opp: { points: '' } }, { mine: { points: '44' }, opp: { points: '38' } }, { mine: { points: '44' }, opp: { points: '' } }, { mine: { points: 'abc' }, opp: { points: '3' } }],
    [{ mine: { hole: '3', strokes: '4,5', note: ' Windy ', water: true } }],
  ]
  const forms = tables.map((roundFields, at) => {
    checkColumns(fail, roundFields)
    const fields = S.roundFieldsOf({ value: { roundFields } })
    const drafts = benchDrafts[at] || [0, 1, 2].map(() => drawDraft(r, roundFields))
    return {
      roundFields: json(roundFields),
      blank: S.blankRound(fields),
      drafts: drafts.map((draft) => {
        const out = { draft: json(draft) }
        for (const versus of [true, false]) {
          const round = S.roundFromDraft(fields, draft, { versus })
          const errors = S.roundErrors(fields, draft, { versus })
          const back = round ? S.roundToDraft(fields, round) : null
          const words = round ? [S.sideWords(fields, round.fields), S.sideWords(fields, round.oppFields)] : null
          for (const cell of [...(round?.fields || []), ...(round?.oppFields || [])]) {
            if (cell.value !== undefined && (!Number.isFinite(cell.value) || Object.is(cell.value, -0))) {
              if (!Number.isFinite(cell.value)) fail(`roundFromDraft stored ${cell.value}, which JSON cannot hold`)
            }
            if (typeof cell.text === 'string' && LONE.test(cell.text)) fail('roundFromDraft cut a text inside a surrogate pair')
          }
          out[versus ? 'versus' : 'solo'] = { round: json(round) ?? null, errors, back, words }
        }
        // With no options a round is against someone.
        if (JSON.stringify(S.roundFromDraft(fields, draft)) !== JSON.stringify(S.roundFromDraft(fields, draft, { versus: true }))) fail('roundFromDraft: the default is no longer versus')
        return out
      }),
    }
  })

  // Stored rounds, read back into the form and into words, cells and all.
  const stored = []
  for (let i = 0; i < 30 * more.times; i++) {
    const roundFields = tables[i % tables.length]
    const fields = S.roundFieldsOf({ value: { roundFields } })
    const round = pointsRound(r, i, roundFields, true)
    if (!round || typeof round !== 'object') continue
    const rd = json(round)
    checkRounds(fail, [rd])
    stored.push({ at: i % tables.length, round: rd, back: S.roundToDraft(fields, rd), words: [S.sideWords(fields, rd.fields), S.sideWords(fields, rd.oppFields)] })
  }

  const restores = [
    // check-timeprojgame's three.
    { current: [{ index: 0, fields: [{ key: 'p', value: 1 }] }, { index: 1, fields: [{ key: 'p', value: 3 }] }], removed: { index: 1, fields: [{ key: 'p', value: 2 }] }, index: 1 },
    { current: [{ index: 0, fields: [{ key: 'p', value: 1 }] }], removed: { index: 1, fields: [{ key: 'p', value: 2 }] }, index: 1 },
    { current: [{ index: 0, fields: [{ key: 'p', value: 1 }] }], removed: null, index: 0 },
  ]
  for (let i = 0; i < 40 * more.times; i++) restores.push(restoreCase(r))
  // Two rounds the same but for the order of a cell's keys are told apart by
  // the JS (it compares texts) and not by the port.
  const sorted = (v) => (Array.isArray(v) ? v.map(sorted) : v && typeof v === 'object' ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, sorted(v[k])])) : v)
  const restoreRows = restores.map((c) => {
    for (const rd of [...c.current, c.removed]) if (rd) checkRounds(fail, [rd])
    const bodies = [...c.current, c.removed].filter(Boolean).map((rd) => ({ fields: (rd.fields || []).filter((f) => f && f.key != null), oppFields: (rd.oppFields || []).filter((f) => f && f.key != null) }))
    for (const a of bodies) for (const b of bodies) if (JSON.stringify(sorted(a)) === JSON.stringify(sorted(b)) && JSON.stringify(a) !== JSON.stringify(b)) fail('two rounds differ only in the order of their keys')
    const ops = S.restoreRoundOps(c.current, c.removed, c.index)
    return { current: c.current, removed: orNull(c.removed), index: orNull(c.index), ops: ops.map((o) => (o.op === 'edit' ? ['edit', o.index, o.round] : ['add', o.round])) }
  })

  const formats = ['versus', 'solo', 'x', '']
  const modes = [undefined, '', 'derived', 'manual', 'none', 'x']
  const draftModes = []
  for (const format of [undefined, ...formats]) for (const resultMode of modes) draftModes.push([orNull(format), orNull(resultMode), S.draftResultMode({ format, resultMode })])
  if (S.draftResultMode() !== 'derived') fail('draftResultMode with no config is no longer derived')
  if (JSON.stringify(S.resultModes()) !== JSON.stringify(S.resultModes('versus'))) fail('resultModes: the default is no longer versus')

  const scoreOptions = [BENCH_TRACKERS[1].v.roundFields.map((f, i) => ({ id: `g${i}`, ...f, unit: '', scale: f.scale ?? 0, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: false }))]
  for (let i = 0; i < 20 * more.times; i++) scoreOptions.push(draftRows(r))

  return {
    about:
      'The round form of gameScorecard.js. results: RESULTS. resultModes: [format, resultModes(format)]. draftModes: [format, resultMode, draftResultMode({ format, resultMode })] (null: undefined). parse: [typed, parseNumber]. forms: round columns as a tracker stores them (roundFieldsOf picks those a round asks for), blankRound of those, and for each draft, versus and solo: roundFromDraft (null: none), roundErrors, roundToDraft of the round and sideWords of its two sides. stored: a stored round of forms[at]\'s columns, roundToDraft and sideWords of it. restores: restoreRoundOps(current, removed, index) as [edit, index, round] or [add, round] (null: undefined). scoreOptions: editor rows and scoreFieldOptions of them.',
    results: S.RESULTS,
    resultModes: formats.map((f) => [f, S.resultModes(f)]),
    draftModes,
    parse,
    forms,
    stored,
    restores: restoreRows,
    scoreOptions: scoreOptions.map((rows) => ({ rows, options: S.scoreFieldOptions(rows) })),
  }
}

/* ==========================================================================
   constants/gamePresets.js
   ========================================================================== */

// The ids a call made, as `#` and their place in the order they were made;
// an id the input held is kept.
function renumber(fail, rows, held = []) {
  const seen = new Map()
  return rows.map((row, i) => {
    if (held[i]) {
      if (row.id !== held[i]) fail(`toDraftRoundFields changed the id ${held[i]} to ${row.id}`)
      return row
    }
    if (!TID.test(row.id) || seen.has(row.id)) fail(`a minted id ${row.id} is not a fresh TID`)
    seen.set(row.id, true)
    return { ...row, id: `#${seen.size}` }
  })
}

const configRow = (fail, cfg) => ({ ...cfg, roundFields: renumber(fail, cfg.roundFields) })

// A rating's bound the object lacks is undefined in the JS row; every
// reader of a row (serializeFields, detailOf) takes it for the default, and
// the Swift row holds the default. Checked here, then written so.
function ratingRow(fail, D, row) {
  const { min, max, labels } = row.rating && typeof row.rating === 'object' ? row.rating : {}
  const extra = row.rating && typeof row.rating === 'object' ? Object.keys(row.rating).filter((k) => !['min', 'max', 'labels'].includes(k)) : []
  if (extra.length) fail(`a rating holds ${extra.join(', ')}, which the Swift row has no place for`)
  const filled = { ...row, rating: { min: min === undefined ? 1 : min, max: max === undefined ? 5 : max, labels: labels === undefined ? [] : labels } }
  for (const type of ['rating', row.type]) {
    const a = { ...row, type }
    const b = { ...filled, type }
    if (JSON.stringify(D.serializeFields([a])) !== JSON.stringify(D.serializeFields([b])) || D.detailOf(a) !== D.detailOf(b)) fail(`a rating of ${JSON.stringify(row.rating)} does not read as its defaults`)
  }
  return filled
}

function checkWords(fail, f) {
  for (const k of ['id', 'key', 'label', 'type', 'unit']) if (f[k] != null && typeof f[k] !== 'string') fail(`a column's ${k} of ${JSON.stringify(f[k])}: the Swift row reads words that are strings`)
  const lists = [f.vocabulary, f.labels, f.rating?.labels]
  for (const list of lists) if (Array.isArray(list) && list.some((w) => typeof w !== 'string')) fail(`a word list of ${JSON.stringify(list)}: the Swift row reads words that are strings`)
}

async function presetsFixture(load, fail, more = ONCE) {
  const { P, D } = await modules(load, fail)
  const r = random(0x2c10 + more.seed)

  const templates = atClock(PINNED, () =>
    P.GAME_TEMPLATES.map((t) => {
      const out = { id: t.id, label: t.label, blurb: t.blurb }
      if (t.variants) out.variants = t.variants.map((v) => ({ id: v.id, label: v.label, blurb: v.blurb, config: configRow(fail, v.config()) }))
      if (t.config) out.config = configRow(fail, t.config())
      for (const k of Object.keys(t)) if (!['id', 'label', 'blurb', 'variants', 'config'].includes(k)) fail(`a game template holds ${k}`)
      return out
    }),
  )
  // A factory makes rows of its own each time.
  atClock(PINNED, () => {
    const c = P.GAME_TEMPLATES[0].config
    if (c().roundFields[0] === c().roundFields[0]) fail('a template config no longer makes fresh rows')
  })

  const tables = [
    [],
    BENCH_TRACKERS[1].v.roundFields,
    [{ key: 'reps', label: 'Reps', type: 'number', scale: 0, unit: '' }, { key: 'feel', label: 'Feel', type: 'rating', min: 1, max: 10, labels: ['bad', '', 'ok'] }, { key: 'lift', label: 'Lift', type: 'choice', vocabulary: ['Squat', 'Bench'] }],
    [{ id: 'kept', key: 'a', label: 'A', type: 'rating', rating: { min: 2, max: 7, labels: ['x'] } }, { id: '', key: 'b', label: 'B', rating: { min: null } }, { key: 'c', label: 'C', rating: { labels: ['p', 'q'] } }],
    [{ key: 'w', label: 'W', type: 'number', scale: '2', required: 'yes' }, { label: 'No key' }, {}, { key: 'z', label: 'Z', type: '', scale: 3, min: null, max: '9', required: 0 }],
    // Golf's editor rows as a template makes them, with ids of their own (a minted one moves with the clock's id).
    atClock(PINNED, () => P.GAME_TEMPLATES[4].variants[0].config().roundFields).map((row, i) => ({ ...row, id: `golf${i}` })),
  ]
  const words = ['', 'Points', 'pts', 'km']
  for (let i = 0; i < 20 * more.times; i++) {
    tables.push(
      Array.from({ length: r.int(0, 4) }, (_, k) => {
        const f = {}
        if (r.chance(0.3)) f.id = r.pick(['', `id${k}`])
        if (r.chance(0.9)) f.key = r.pick(['', 'points', 'hole', 'feel'])
        if (r.chance(0.9)) f.label = r.pick(words)
        if (r.chance(0.8)) f.type = r.pick(['number', 'rating', 'choice', 'toggle', 'text', 'duration', ''])
        if (r.chance(0.5)) f.unit = r.pick(words)
        if (r.chance(0.6)) f.scale = r.pick([0, 1, 2, '3', null, 8])
        if (r.chance(0.2)) f.min = r.pick([0, 1, 2, null, '3'])
        if (r.chance(0.2)) f.max = r.pick([5, 10, null, '7'])
        if (r.chance(0.15)) f.labels = r.pick([[], ['a', 'b'], ['', 'x']])
        if (r.chance(0.15)) f.rating = r.pick([{ min: 1, max: 3, labels: ['lo', 'mid', 'hi'] }, { min: 0, max: 4 }, { max: 9 }, { labels: [] }, true, 0])
        if (r.chance(0.2)) f.vocabulary = r.pick([[], ['Red', 'Blue'], ['', ' x ']])
        if (r.chance(0.3)) f.required = r.pick([true, false, 1, 0, ''])
        return f
      }),
    )
  }
  const draftRowsOf = tables.map((fields) => {
    for (const f of fields) {
      checkWords(fail, f)
      // detailOf's step of a scale with a fraction is Math.pow's to the last digit.
      const s = Number(f.scale)
      if (['number', 'duration', '', undefined].includes(f.type) && Number.isFinite(s) && s > 0 && s < 6 && !Number.isInteger(s)) fail(`a scale of ${f.scale}: detailOf's step is Math.pow's to the last digit`)
    }
    const rows = atClock(PINNED, () => P.toDraftRoundFields(fields))
    const out = renumber(fail, rows, fields.map((f) => (typeof f.id === 'string' && f.id ? f.id : null))).map((row) => ratingRow(fail, D, row))
    return { fields: json(fields), rows: out, serialized: D.serializeFields(rows), details: rows.map((row) => D.detailOf(row)) }
  })
  if (P.toDraftRoundFields(undefined).length !== 0) fail('toDraftRoundFields of nothing is no longer empty')

  return {
    about:
      'constants/gamePresets.js. templates: GAME_TEMPLATES, each config made with its row ids written as # and their place in the order made. rows: toDraftRoundFields of stored columns (or of editor rows), each id it made written the same way and a held id kept, a rating\'s missing bound written as the default every reader takes it for; and dataset.js\'s serializeFields of the rows and detailOf of each.',
    templates,
    rows: draftRowsOf,
  }
}

/* ---- registration -------------------------------------------------------------------- */

const LONDON_ZONE = 'Europe/London'
const FIXTURES = {
  'js-games-cricket': { run: (load, fail, more) => cricketFixture(load, fail, more) },
  'js-games-matches': { run: (load, fail, more) => matchesFixture(load, fail, more) },
  'js-games-matches-de': { run: (load, fail, more) => matchesFixture(load, fail, more, { wordsOnly: true }), locale: 'de_DE' },
  'js-games-form': { run: (load, fail, more) => formFixture(load, fail, more) },
  'js-games-presets': { run: (load, fail, more) => presetsFixture(load, fail, more) },
}

export default function register({ fixture, load, fail }) {
  for (const [name, { run, zone = LONDON_ZONE, locale = 'en_US', depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone, locale, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the three Swift suites with
 * TRACKERKIT_GAMES_FIXTURES naming that folder (JSGamesFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run each with the TZ and LC_ALL its file is written in (`zoneOf`,
 * `localeOf`), as the tool runs this module. `load` is import() of a path
 * from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = (name) => FIXTURES[name].zone || LONDON_ZONE
export const localeOf = (name) => FIXTURES[name].locale || 'en_US'
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}

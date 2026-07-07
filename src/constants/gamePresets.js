// Ready-made game scorecards for the create flow's "Game / score" step.
//
// Two levels: a top-level GAME TYPE (Darts, Racket sports, Card/board, Golf) either
// applies directly (a leaf like Custom) or opens a row of VARIANTS. Each leaf/variant
// carries a `config()` factory returning the create-draft `config` bag:
//   { format, roundFields (DRAFT rows w/ ids), rollups[], scoring?, resultMode, entryMode? }
// `config()` is a factory so every application mints fresh field ids (no shared
// mutable rows).
//
// Most variants are generic single-column score sheets tuned by aggregation/direction.
// The Darts → Cricket variant is special: it sets `entryMode:'cricket'`, seeds the
// 15–20 + bull target columns, and is rendered/scored by the dedicated Cricket engine
// (utils/cricket.js) + grid (components/CricketGrid.jsx) — its `scoring` is omitted
// because Cricket points aren't a single-column aggregation.

import { generateRkey } from '../utils/tid.js'
import { CRICKET_TARGETS } from '../utils/cricket.js'

// A StructuredFieldBuilder draft row (mirrors newField() there).
const rf = (key, label, extra = {}) => ({
  id: generateRkey(),
  key,
  label,
  type: 'number',
  unit: '',
  scale: 0,
  rating: { min: 1, max: 5, labels: [] },
  vocabulary: [],
  required: false,
  ...extra,
})

// --- config factories reused across variants ---

// A single-score-column versus sheet (higher total wins). `agg` = 'sum' (cumulative)
// or 'last' (latest reading, e.g. "sets won so far").
const scoreConfig = (key, label, { agg = 'sum', direction = 'high' } = {}) => () => ({
  format: 'versus',
  roundFields: [rf(key, label)],
  rollups: [],
  scoring: { key, aggregation: agg, direction },
  resultMode: 'derived',
})

// Golf: hole / strokes / par, lower total wins, with a vs-par rollup.
const golfConfig = () => ({
  format: 'solo',
  roundFields: [rf('hole', 'Hole'), rf('strokes', 'Strokes'), rf('par', 'Par')],
  rollups: [{ key: 'vspar', label: 'vs Par', expr: 'strokes - par' }],
  scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' },
  resultMode: 'none',
})

// Cricket: standard darts Cricket. Targets 20→15 + bull as numeric mark columns
// (CRICKET_TARGETS owned by utils/cricket.js); the Cricket engine derives closing +
// points + the winner, so no generic `scoring`.
const cricketConfig = () => ({
  format: 'versus',
  entryMode: 'cricket',
  roundFields: [
    ...CRICKET_TARGETS.map((n) => rf(`n${n}`, String(n))),
    rf('bull', 'Bull'),
  ],
  rollups: [],
  resultMode: 'derived',
})

export const GAME_TEMPLATES = [
  {
    id: 'custom',
    label: 'Custom',
    blurb: 'Build your own scorecard',
    config: () => ({
      format: 'versus',
      roundFields: [rf('score', 'Score')],
      rollups: [],
      scoring: { key: 'score', aggregation: 'sum', direction: 'high' },
      resultMode: 'derived',
    }),
  },
  {
    id: 'darts',
    label: 'Darts',
    blurb: '501, Cricket & more',
    variants: [
      { id: 'darts-501', label: '501', blurb: 'Points per visit', config: scoreConfig('score', 'Score') },
      { id: 'darts-301', label: '301', blurb: 'Shorter game', config: scoreConfig('score', 'Score') },
      { id: 'darts-cricket', label: 'Cricket', blurb: 'Close 15–20 + bull', config: cricketConfig },
      { id: 'darts-atc', label: 'Around the Clock', blurb: 'Hit 1→20 in order', config: scoreConfig('number', 'Number reached', { agg: 'last' }) },
    ],
  },
  {
    id: 'racket',
    label: 'Racket sports',
    blurb: 'Tennis, table tennis…',
    variants: [
      { id: 'tennis', label: 'Tennis', blurb: 'Sets won', config: scoreConfig('sets', 'Sets') },
      { id: 'tabletennis', label: 'Table tennis', blurb: 'Games won', config: scoreConfig('games', 'Games') },
      { id: 'pickleball', label: 'Pickleball', blurb: 'Games won', config: scoreConfig('games', 'Games') },
      { id: 'badminton', label: 'Badminton', blurb: 'Games won', config: scoreConfig('games', 'Games') },
    ],
  },
  {
    id: 'cards',
    label: 'Card / board',
    blurb: 'Points-based games',
    variants: [
      { id: 'rummy', label: 'Rummy', blurb: 'Total points', config: scoreConfig('points', 'Points') },
      { id: 'cribbage', label: 'Cribbage', blurb: 'First to 121', config: scoreConfig('points', 'Points') },
      { id: 'cards-generic', label: 'Generic points', blurb: 'Any point game', config: scoreConfig('points', 'Points') },
    ],
  },
  {
    id: 'golf',
    label: 'Golf',
    blurb: 'Strokes vs par',
    variants: [
      { id: 'golf-18', label: '18 holes', blurb: 'Full round', config: golfConfig },
      { id: 'golf-9', label: '9 holes', blurb: 'Short round', config: golfConfig },
    ],
  },
]

// Hydrate a possibly-serialized roundFields array (e.g. from a PRESET_CATALOG
// tile default, which has no `id`) into editable StructuredFieldBuilder draft rows.
export function toDraftRoundFields(fields) {
  return (fields || []).map((f) => ({
    id: f.id || generateRkey(),
    key: f.key || '',
    label: f.label || '',
    type: f.type || 'number',
    unit: f.unit || '',
    scale: f.scale || 0,
    rating: f.rating || { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] },
    vocabulary: f.vocabulary || [],
    required: !!f.required,
  }))
}

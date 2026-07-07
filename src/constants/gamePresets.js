// Ready-made game scorecards for the create flow's "Game / score" step.
//
// Each template applies a `format`, `roundFields` (as StructuredFieldBuilder DRAFT
// rows — they carry an `id` so the builder can edit/reorder them), an optional
// `rollups[]`, a `scoring` rule (which round field aggregates into a session total
// + who wins), and a `resultMode` into the create draft's `config` bag. `config()`
// is a factory so every application mints fresh field ids (no shared mutable rows).
//
// Custom = start from the generic template and edit the fields. The four sport
// templates are deliberately minimal (one score column) so they're easy to tune;
// the custom builder covers everything else (golf ships a couple of columns + a
// vs-par rollup to demonstrate the multi-field shape).

import { generateRkey } from '../utils/tid.js'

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
    blurb: '501 · points per round',
    config: () => ({
      format: 'versus',
      roundFields: [rf('score', 'Score')],
      rollups: [],
      scoring: { key: 'score', aggregation: 'sum', direction: 'high' },
      resultMode: 'derived',
    }),
  },
  {
    id: 'racket',
    label: 'Racket sports',
    blurb: 'Tennis · games / sets won',
    config: () => ({
      format: 'versus',
      roundFields: [rf('games', 'Games')],
      rollups: [],
      scoring: { key: 'games', aggregation: 'sum', direction: 'high' },
      resultMode: 'derived',
    }),
  },
  {
    id: 'twoplayer',
    label: '2-player',
    blurb: 'Chess · cards · board games',
    config: () => ({
      format: 'versus',
      roundFields: [rf('points', 'Points')],
      rollups: [],
      scoring: { key: 'points', aggregation: 'sum', direction: 'high' },
      resultMode: 'derived',
    }),
  },
  {
    id: 'golf',
    label: 'Golf / solo',
    blurb: 'Strokes vs par (lower wins)',
    config: () => ({
      format: 'solo',
      roundFields: [rf('hole', 'Hole'), rf('strokes', 'Strokes'), rf('par', 'Par')],
      rollups: [{ key: 'vspar', label: 'vs Par', expr: 'strokes - par' }],
      scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' },
      resultMode: 'none',
    }),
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

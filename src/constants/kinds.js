// Substrate / input-method / goal vocabulary for the tracker framework recut.
// (Filename kept as kinds.js by design decision R1 — export names replaced.)
//
// A tracker is now: substrate · input method · optional goal.
//   - substrate: what shape the data has (number | list | dataset | project)
//   - inputMethod: how you record it (per-substrate)
//   - goal: an optional embedded #goal object (streak | reach | range | limit)
//
// Colors reference --kind-* tokens from public/theme.css so cards stay
// theme-correct; never hardcode a hex. Icon strings are resolved by
// components/SubstrateIcon.jsx.

export const SUBSTRATES = {
  NUMBER: 'number',
  TIME: 'time',
  LIST: 'list',
  DATASET: 'dataset',
  GAME: 'game',
  PROJECT: 'project',
}

export const SUBSTRATE_ORDER = ['number', 'time', 'list', 'dataset', 'game', 'project']

export const SUBSTRATE_META = {
  number: {
    label: 'Number',
    color: 'var(--kind-number)',
    soft: 'var(--kind-number-soft)',
    blurb: 'A number per day',
  },
  time: {
    label: 'Time',
    color: 'var(--kind-time)',
    soft: 'var(--kind-time-soft)',
    blurb: 'Start / stop the clock',
  },
  list: {
    label: 'List',
    color: 'var(--kind-list)',
    soft: 'var(--kind-list-soft)',
    blurb: 'A running log',
  },
  dataset: {
    label: 'Multi-field',
    color: 'var(--kind-dataset)',
    soft: 'var(--kind-dataset-soft)',
    blurb: 'A form / table',
  },
  game: {
    label: 'Games',
    color: 'var(--kind-game)',
    soft: 'var(--kind-game-soft)',
    blurb: 'Scores & matches',
  },
  project: {
    label: 'Project',
    color: 'var(--kind-project)',
    soft: 'var(--kind-project-soft)',
    blurb: 'Milestones & goals',
  },
}

// Input methods available per substrate. Project has none (milestones only).
export const INPUT_METHODS = {
  number: ['toggle', 'counter', 'value', 'rating', 'timer'],
  time: ['clock'],
  list: ['note', 'composer', 'choice'],
  dataset: ['form'],
  game: ['scorecard'],
  project: [],
}

// Per-input presentation metadata — keyed by input-method name (unique across
// substrates). Drives the Step-1/Step-2 grids. Icons are lucide names resolved
// by SubstrateIcon.jsx.
export const INPUT_METHOD_META = {
  toggle: {
    substrate: 'number',
    label: 'Yes / No',
    blurb: 'Did I do it',
    icon: 'ToggleLeft',
  },
  counter: {
    substrate: 'number',
    label: 'Counter',
    blurb: 'Tap to count',
    icon: 'Plus',
  },
  value: {
    substrate: 'number',
    label: 'Measurement',
    blurb: 'A number + unit',
    icon: 'Ruler',
  },
  rating: {
    substrate: 'number',
    label: 'Rating',
    blurb: '1–5 / mood',
    icon: 'Star',
  },
  timer: {
    substrate: 'number',
    label: 'Timer',
    blurb: 'Time spent',
    icon: 'Timer',
  },
  clock: {
    substrate: 'time',
    label: 'Stopwatch',
    blurb: 'Start / stop the clock',
    icon: 'Clock',
  },
  note: {
    substrate: 'list',
    label: 'Note',
    blurb: 'Quick lines',
    icon: 'PenLine',
  },
  composer: {
    substrate: 'list',
    label: 'Text log',
    blurb: 'A journal',
    icon: 'NotebookPen',
  },
  choice: {
    substrate: 'list',
    label: 'Choice',
    blurb: 'Pick from a list',
    icon: 'Tags',
  },
  form: {
    substrate: 'dataset',
    label: 'Multi-field',
    blurb: 'A form / table',
    icon: 'Table2',
  },
  scorecard: {
    substrate: 'game',
    label: 'Scorecard',
    blurb: 'Rounds & results',
    icon: 'Trophy',
  },
}

export const GOAL_TYPES = {
  NONE: 'none',
  STREAK: 'streak',
  REACH: 'reach',
  RANGE: 'range',
  LIMIT: 'limit',
}

// Per-(substrate,inputMethod) goal matrix — EXPLICIT (UX fix). Keyed
// `${substrate}:${inputMethod}` for number/list/dataset; project keyed 'project'.
export const GOALS_FOR_INPUT = {
  'number:toggle': ['none', 'streak', 'reach', 'limit'], // no range; reach agg locked to sum
  'number:counter': ['none', 'streak', 'reach', 'range', 'limit'],
  'number:value': ['none', 'streak', 'reach', 'range', 'limit'],
  'number:rating': ['none', 'streak', 'reach', 'range', 'limit'], // reach agg: latest|mean only
  'number:timer': ['none', 'streak', 'reach', 'range', 'limit'], // reach agg: all three
  'time:clock': ['none', 'streak', 'reach', 'limit'], // no range; value = summed daily seconds
  'list:note': ['none', 'streak', 'reach'], // reach basis forced to count
  'list:composer': ['none', 'streak', 'reach'],
  'list:choice': ['none', 'streak', 'reach'],
  'dataset:form': ['none', 'streak', 'reach', 'range', 'limit'], // reach/range/limit require basis=field|rollup|count
  'game:scorecard': ['none', 'streak', 'reach'], // v1: streak (play on cadence) or reach on match count (basis forced to count)
  project: [],
}

// Reach aggregation allowed per input method (drives GoalParamsForm segmented
// control). List keys 'list' (basis=count, no agg picker); dataset keys 'dataset'.
export const REACH_AGG_FOR_INPUT = {
  'number:toggle': ['sum'],
  'number:counter': ['latest', 'sum', 'mean'],
  'number:value': ['latest', 'sum', 'mean'],
  'number:rating': ['latest', 'mean'],
  'number:timer': ['latest', 'sum', 'mean'],
  time: ['sum', 'mean'], // summed daily duration or average per day
  list: ['count'], // basis=count, no agg picker
  dataset: ['latest', 'sum', 'mean'],
  game: ['count'], // basis=count (matches played), no agg picker — like list
}

// Step-1 preset tiles: recognizable starting points that pre-fill
// (substrate, inputMethod) + a `defaults` bag merged into the create draft's
// config. Icons are lucide names resolved by SubstrateIcon.jsx.
export const PRESET_CATALOG = [
  {
    id: 'yesno',
    label: 'Yes / No',
    blurb: 'Did I do it',
    icon: 'ToggleLeft',
    substrate: 'number',
    inputMethod: 'toggle',
    defaults: { polarity: 'good' },
  },
  {
    id: 'counter',
    label: 'Counter',
    blurb: 'Tap to count',
    icon: 'Plus',
    substrate: 'number',
    inputMethod: 'counter',
    defaults: { step: 1, scale: 0 },
  },
  {
    id: 'measurement',
    label: 'Measurement',
    blurb: 'A number + unit',
    icon: 'Ruler',
    substrate: 'number',
    inputMethod: 'value',
    defaults: { scale: 0 },
  },
  {
    id: 'rating',
    label: 'Rating',
    blurb: '1–5 / mood',
    icon: 'Star',
    substrate: 'number',
    inputMethod: 'rating',
    defaults: { rating: { min: 1, max: 5 } },
  },
  {
    id: 'timer',
    label: 'Timer',
    blurb: 'Time spent',
    icon: 'Timer',
    substrate: 'number',
    inputMethod: 'timer',
    defaults: { unit: 'min', scale: 0 },
  },
  {
    id: 'stopwatch',
    label: 'Stopwatch',
    blurb: 'Start / stop the clock',
    icon: 'Clock',
    substrate: 'time',
    inputMethod: 'clock',
    defaults: { categories: [] },
  },
  {
    id: 'choice',
    label: 'Choice',
    blurb: 'Pick from a list',
    icon: 'Tags',
    substrate: 'list',
    inputMethod: 'choice',
    defaults: { vocabulary: [] },
  },
  {
    id: 'textlog',
    label: 'Text log',
    blurb: 'A journal',
    icon: 'NotebookPen',
    substrate: 'list',
    inputMethod: 'composer',
    defaults: {},
  },
  {
    id: 'multifield',
    label: 'Multi-field',
    blurb: 'A form / table',
    icon: 'Table2',
    substrate: 'dataset',
    inputMethod: 'form',
    defaults: { fields: [], rollups: [] },
  },
  {
    id: 'game',
    label: 'Game / score',
    blurb: 'Darts, tennis, golf…',
    icon: 'Trophy',
    substrate: 'game',
    inputMethod: 'scorecard',
    // A blank scorecard; the create sheet offers ready-made game templates
    // (darts / racket / 2-player / golf) that pre-fill these on top.
    defaults: {
      format: 'versus',
      roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }],
      scoring: { key: 'score', aggregation: 'sum', direction: 'high' },
      resultMode: 'derived',
      rollups: [],
    },
  },
  {
    id: 'project',
    label: 'Project',
    blurb: 'Tasks & goals',
    icon: 'ListChecks',
    substrate: 'project',
    inputMethod: null,
    defaults: { milestones: [] },
  },
]

// ---- accessors + predicates ----

// Tolerant substrate read during the sweep: prefer the renamed field, fall back
// to the legacy `kind` field on not-yet-migrated in-memory objects.
export const substrateOf = (t) => t?.substrate ?? t?.kind

export const inputMethodOf = (t) => t?.value?.inputMethod ?? null

export const goalOf = (t) => t?.value?.goal ?? null

// A goal object with an absent `type` is OPEN (no active goal), NOT active.
export const hasActiveGoal = (t) => goalOf(t)?.type != null

// Number entries use the deterministic per-day rkey (upsert); time/list/dataset
// append with fresh TID rkeys (many per day).
export const usesDayRkey = (t) => substrateOf(t) === 'number'
export const usesTidRkey = (t) =>
  ['time', 'list', 'dataset', 'game'].includes(substrateOf(t))

// Connections stay Number-only (R7): time/list/dataset are TID-many-per-day and
// a day-rkey reconcile would corrupt them.
export const isConnectable = (t) => substrateOf(t) === 'number'
// Challenges are goal-driven and rank via deriveGoalStatus, which supports every
// substrate: number/time/list/dataset compete on their goal; project competes on
// milestone completion. Time sessions carry a real duration `value`, so they
// contribute to SUM(value) leaderboards like number. (Cross-user leaderboard SQL
// is goal-driven for the SUM-feasible cases — number/list in sql/020, + time in
// sql/022; dataset/project standings are on-device self-progress until a later
// migration.)
export const isChallengeEligible = (t) =>
  ['number', 'time', 'list', 'dataset', 'game', 'project'].includes(substrateOf(t))

// Images attach to list + dataset entries only (NOT time — a session's payload
// is its interval + category; keep the composer surface out of the clock flow).
export const canAttachImages = (t) =>
  ['list', 'dataset'].includes(substrateOf(t))

export function goalsForInput(substrate, inputMethod) {
  return (
    GOALS_FOR_INPUT[
      substrate === 'project' ? 'project' : `${substrate}:${inputMethod}`
    ] ?? ['none']
  )
}

// Inline style that sets a card's --k / --k-soft custom properties.
export function substrateStyle(substrate) {
  const m = SUBSTRATE_META[substrate] || SUBSTRATE_META.number
  return { '--k': m.color, '--k-soft': m.soft }
}

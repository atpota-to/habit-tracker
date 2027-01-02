// Substrate / input-method / goal vocabulary for the tracker framework recut.
// (Filename kept as kinds.js by design decision R1 — export names replaced.)
//
// A tracker is now: substrate · input method · optional goal.
//   - substrate: what shape the data has (number | time | list | dataset |
//     game | project)
//   - inputMethod: how you record it (per-substrate)
//   - goal: an optional embedded #goal object (streak | reach | range | limit)
//
// No colour and no icons live here. A tracker's colour is its own `color`
// label id (`utils/labels.js`, spec §3.3), and its glyph is chosen by
// `utils/trackerGlyph.js` (its emoji, its name, how it is logged, then its
// substrate).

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
    blurb: 'A number per day',
  },
  time: {
    label: 'Time',
    blurb: 'Start / stop the clock',
  },
  list: {
    label: 'List',
    blurb: 'A running log',
  },
  dataset: {
    label: 'Dataset',
    blurb: 'A form / table',
  },
  game: {
    label: 'Games',
    blurb: 'Scores & matches',
  },
  project: {
    label: 'Project',
    blurb: 'Milestones & goals',
  },
}

// Input methods available per substrate. Project has none (milestones only).
export const INPUT_METHODS = {
  number: ['toggle', 'counter', 'value', 'rating'],
  time: ['clock'],
  list: ['note', 'composer', 'choice'],
  dataset: ['form'],
  game: ['scorecard'],
  project: [],
}

// Per-input presentation metadata — keyed by input-method name (unique across
// substrates): its substrate, a label and a blurb, both words.
export const INPUT_METHOD_META = {
  toggle: {
    substrate: 'number',
    label: 'Yes / No',
    blurb: 'Did I do it',
  },
  counter: {
    substrate: 'number',
    label: 'Counter',
    blurb: 'Tap to count',
  },
  value: {
    substrate: 'number',
    label: 'Value',
    blurb: 'A number + unit',
  },
  rating: {
    substrate: 'number',
    label: 'Rating',
    blurb: '1–5 / mood',
  },
  clock: {
    substrate: 'time',
    label: 'Clock',
    blurb: 'Start / stop the clock',
  },
  note: {
    substrate: 'list',
    label: 'Note',
    blurb: 'Quick lines',
  },
  composer: {
    substrate: 'list',
    label: 'Text log',
    blurb: 'A journal',
  },
  choice: {
    substrate: 'list',
    label: 'Choice',
    blurb: 'Pick from a list',
  },
  form: {
    substrate: 'dataset',
    label: 'Form',
    blurb: 'A form / table',
  },
  scorecard: {
    substrate: 'game',
    label: 'Scorecard',
    blurb: 'Rounds & results',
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
  'time:clock': ['none', 'streak', 'reach', 'limit'], // no range; value = summed daily seconds
  'list:note': ['none', 'streak', 'reach'], // reach basis forced to count
  'list:composer': ['none', 'streak', 'reach'],
  'list:choice': ['none', 'streak', 'reach'],
  'dataset:form': ['none', 'streak', 'reach', 'range', 'limit'], // reach/range/limit require basis=field|rollup|count
  'game:scorecard': ['none', 'streak', 'reach'], // v1: streak (play on cadence) or reach on match count (basis forced to count)
  project: [],
}

// Reach aggregation allowed per input method (the goal form's choice, read
// through utils/goalForm.js#reachAggFor). List keys 'list' (basis=count, no agg
// picker); dataset keys 'dataset'.
export const REACH_AGG_FOR_INPUT = {
  'number:toggle': ['sum'],
  'number:counter': ['latest', 'sum', 'mean'],
  'number:value': ['latest', 'sum', 'mean'],
  'number:rating': ['latest', 'mean'],
  time: ['sum', 'mean'], // summed daily duration or average per day
  list: ['count'], // basis=count, no agg picker
  dataset: ['latest', 'sum', 'mean'],
  game: ['count'], // basis=count (matches played), no agg picker — like list
}

// The presets New tracker's kinds apply (utils/trackerForm.js#KINDS, each
// found through utils/trackerDraft.js#presetFor, whose OPTION_GROUPS hold all
// of these but `textlog`, plus a Note of its own): each pre-fills (substrate,
// inputMethod) + a `defaults` bag merged into the draft's config.
export const PRESET_CATALOG = [
  {
    id: 'yesno',
    label: 'Yes / No',
    blurb: 'Did I do it',
    substrate: 'number',
    inputMethod: 'toggle',
    defaults: { polarity: 'good' },
  },
  {
    id: 'counter',
    label: 'Counter',
    blurb: 'Tap to count',
    substrate: 'number',
    inputMethod: 'counter',
    defaults: { step: 1, scale: 0 },
  },
  {
    id: 'measurement',
    label: 'Measurement',
    blurb: 'A number + unit',
    substrate: 'number',
    inputMethod: 'value',
    defaults: { scale: 0 },
  },
  {
    id: 'rating',
    label: 'Rating',
    blurb: '1–5 / mood',
    substrate: 'number',
    inputMethod: 'rating',
    defaults: { rating: { min: 1, max: 5 } },
  },
  {
    id: 'stopwatch',
    label: 'Timer',
    blurb: 'Start / stop the clock',
    substrate: 'time',
    inputMethod: 'clock',
    defaults: { categories: [] },
  },
  {
    id: 'choice',
    label: 'Choice',
    blurb: 'Pick from a list',
    substrate: 'list',
    inputMethod: 'choice',
    defaults: { vocabulary: [] },
  },
  {
    id: 'textlog',
    label: 'Text log',
    blurb: 'A journal',
    substrate: 'list',
    inputMethod: 'composer',
    defaults: {},
  },
  {
    id: 'multifield',
    label: 'Multi-field',
    blurb: 'A form / table',
    substrate: 'dataset',
    inputMethod: 'form',
    defaults: { fields: [], rollups: [] },
  },
  {
    id: 'game',
    label: 'Game / score',
    blurb: 'Darts, tennis, golf…',
    substrate: 'game',
    inputMethod: 'scorecard',
    // A blank scorecard; New tracker offers ready-made game templates
    // (constants/gamePresets.js: darts, racket sports, card and board games,
    // golf) that pre-fill these on top.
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
// contribute to SUM(value) leaderboards like number. (What the public board
// scores is sql/038: totals, averages, a form's rows or one of its columns, a
// project's steps, and runs of days, weeks or months; a game is left out of challenges by their lexicon.)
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


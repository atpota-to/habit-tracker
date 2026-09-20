// The New track wizard's pure view layer — MULTITRACK §G "New track".
//
// No React, no store, no service. Three jobs:
//   1. the OPTION CATALOGUE step 1 shows (New-1-Kind.dc.html), each option
//      bound to a real PRESET_CATALOG object so `onPick(preset)` is unchanged;
//   2. the SYNTHETIC MARKS its two preview lanes draw — the 96×32 mini lane on
//      an option row and the 72px week lane at the top of steps 2 and 3. They
//      are ordinary `utils/timeline.js` marks (fractions of the lane, never
//      pixels) so the wizard previews a track with the same renderer the home
//      screen draws it with;
//   3. the sentences the feet and heads print.
//
// Marks arrive as FRACTIONS and `components/mt/timeline/Mark.jsx` adds a fixed
// per-kind inset in px. The helpers below take the artboard's pixel geometry
// and undo that inset, so what lands on screen is the artboard's own figure.

import { PRESET_CATALOG } from '../constants/kinds.js'
import { fromStored } from './scale.js'
import { formatNum } from './format.js'
import { formatDuration } from './duration.js'
import { labelName, labelOf } from './labels.js'

const byId = (id) => PRESET_CATALOG.find((p) => p.id === id)

/**
 * `list · note` has no catalog tile (the catalog ships the composer flavour),
 * but it is the simplest list there is, so the wizard carries its own preset
 * object — the same shape every other option hands to `onPick`.
 */
export const NOTE_PRESET = {
  id: 'note',
  label: 'Note',
  blurb: 'Quick lines',
  icon: 'PenLine',
  substrate: 'list',
  inputMethod: 'note',
  defaults: {},
}

const PRESET_FOR = {
  counter: byId('counter'),
  measurement: byId('measurement'),
  yesno: byId('yesno'),
  rating: byId('rating'),
  stopwatch: byId('stopwatch'),
  note: NOTE_PRESET,
  choice: byId('choice'),
  multifield: byId('multifield'),
  game: byId('game'),
  project: byId('project'),
}

/**
 * Step 1, grouped by substrate exactly as New-1-Kind draws it. `mark` names the
 * mini lane's shape; `name`/`sub` are the artboard's own words.
 *
 * Two options the artboard does not draw are here because rule 5 says every
 * configuration is reachable from the first second: `game` (the scorecard
 * substrate is fully wired) and, inside List, the page-or-line choice, which
 * step 2 asks as a word row rather than a second option.
 */
export const OPTION_GROUPS = [
  {
    name: 'Number',
    options: [
      { id: 'counter', name: 'Count', sub: 'Tap once per rep · glasses, pushups, pages', mark: 'tick' },
      { id: 'measurement', name: 'Measure', sub: 'A figure with a unit · km, kg, words', mark: 'bar' },
      { id: 'yesno', name: 'Yes or no', sub: 'Kept or not · a mark per day', mark: 'yes' },
      { id: 'rating', name: 'Rate', sub: '1 to 5, in words · mood, sleep quality', mark: 'step' },
    ],
  },
  {
    name: 'Time',
    options: [
      { id: 'stopwatch', name: 'Clock', sub: 'Start and stop, by category · reading, practice', mark: 'clip' },
    ],
  },
  {
    name: 'List',
    options: [
      { id: 'note', name: 'Notes', sub: 'A line or a page, with photos · a garden log', mark: 'flag' },
      { id: 'choice', name: 'Pick from a list', sub: 'One of your own words · what you cooked', mark: 'choice' },
    ],
  },
  { name: 'Dataset', options: [{ id: 'multifield', name: 'Rows', sub: 'A small form each time · exercise, sets, reps', mark: 'row' }] },
  { name: 'Games', options: [{ id: 'game', name: 'Scores', sub: 'A match at a time · darts, tennis, golf', mark: 'game' }] },
  { name: 'Project', options: [{ id: 'project', name: 'Steps', sub: 'Milestones toward a finish · a renovation', mark: 'region' }] },
]
  .map((g) => ({ ...g, options: g.options.map((o) => ({ ...o, preset: PRESET_FOR[o.id] })).filter((o) => o.preset) }))
  .filter((g) => g.options.length)

/** The option row whose preset is currently chosen, for the foot's "Chosen: …". */
export function optionForPreset(presetId) {
  for (const g of OPTION_GROUPS) for (const o of g.options) if (o.preset.id === presetId) return o
  return null
}

/* ==========================================================================
   The 96×32 mini lane on an option row
   ========================================================================== */

const MW = 96
const MH = 32
// The inset Mark.jsx adds inside a column, per kind (its own INSET table).
const INSET = { bar: 6, clip: 3, row: 6, step: 4, game: 3, region: 0, 'region-plan': 0 }

// A horizontal span given in px of the mini lane, with the kind's inset undone.
function sp(kind, left, width) {
  const i = INSET[kind] ?? 0
  const x0 = (left - i) / MW
  return { x0, x1: x0 + (width + i * 2) / MW }
}
// A vertical band given in px from the BOTTOM of the mini lane.
function vb(bottom, height) {
  const y1 = (MH - bottom) / MH
  return { y0: y1 - height / MH, y1 }
}

function mini(kind) {
  const m = []
  const push = (o) => m.push({ id: `o${m.length}`, ...o })

  if (kind === 'bar') {
    const h = [10, 20, 14, 24, 8]
    h.forEach((height, i) => push({ kind: 'bar', ...sp('bar', 4 + i * 18, 14), ...vb(4, height) }))
  } else if (kind === 'tick') {
    for (let k = 0; k < 8; k++) {
      push({ kind: 'tick', x0: (6 + k * 8 - 4) / MW, x1: (6 + k * 8 - 4) / MW, y0: (MH - 10 - 14) / MH, index: 0, ghost: k >= 5 })
    }
  } else if (kind === 'yes') {
    const on = [true, true, false, true, true]
    on.forEach((yes, i) => {
      const c = (4 + i * 18 + 5) / MW
      push({ kind: yes ? 'yes' : 'no', x0: c, x1: c, y0: (MH - 11 - 10) / MH })
    })
  } else if (kind === 'step') {
    const b = [12, 20, 8, 16, 24]
    b.forEach((bottom, i) => push({ kind: 'step', ...sp('step', 4 + i * 18, 14), y0: (MH - bottom - 3) / MH }))
  } else if (kind === 'clip') {
    const clips = [
      [4, 22, 0],
      [30, 34, 1],
      [68, 16, 2],
    ]
    clips.forEach(([left, width, tint]) => push({ kind: 'clip', ...sp('clip', left, width), ...vb(10, 12), tint }))
  } else if (kind === 'flag' || kind === 'choice') {
    for (const stem of [14, 52]) {
      push({ kind: 'flag', x0: (stem + 6 - 5) / MW, x1: (stem + 6 - 5) / MW, ...vb(6, 22) })
      const c = (stem + 4) / MW
      push({ kind: kind === 'flag' ? 'yes' : 'no', x0: c, x1: c, y0: (MH - 6 - 22) / MH })
    }
  } else if (kind === 'row') {
    for (let i = 0; i < 3; i++) push({ kind: 'row', ...sp('row', 4, 88), y0: 5 / MH, index: i })
  } else if (kind === 'game') {
    push({ kind: 'game', ...sp('game', 6, 40), y0: 5 / MH, count: 2 })
    push({ kind: 'game', ...sp('game', 54, 40), y0: 5 / MH, count: 4 })
  } else if (kind === 'region') {
    push({ kind: 'region', x0: 0, x1: 44 / MW, ...vb(13, 6) })
    push({ kind: 'region-plan', x0: 44 / MW, x1: 1, ...vb(13, 6) })
    // The diamond's own box is 14px; centre it on the band and let Mark's
    // -7px offset do the rest.
    const dy = (MH - 13 - 3 - 7) / MH
    push({ kind: 'diamond', x0: 27.5 / MW, x1: 27.5 / MW, y0: dy })
    push({ kind: 'diamond-plan', x0: 75.5 / MW, x1: 75.5 / MW, y0: dy })
  }
  return m
}

const MINI = {}
/** The fixed synthetic marks an option row's mini lane draws, memoised. */
export function optionMarks(kind) {
  if (!MINI[kind]) MINI[kind] = mini(kind)
  return MINI[kind]
}

/* ==========================================================================
   The 72px week lane at the top of steps 2 and 3
   ========================================================================== */

const COLS = 7
// The lane's own geometry, in fractions of its 72px height: a bar stands on a
// 10px plinth and a full-scale one is 44px tall (New-2-Tune.dc.html).
const FLOOR = (72 - 10) / 72
const ZONE = 44 / 72

const col = (i) => ({ x0: i / COLS, x1: (i + 1) / COLS })
const height = (v, max) => ({ y0: FLOOR - Math.max(0, Math.min(1, v / (max || 1))) * ZONE, y1: FLOOR })

// The artboard's own sample week, Mon…Sun.
const SAMPLE_VALUE = [0, 5, 0, 6.2, 0, 8, 0]
const SAMPLE_COUNT = [6, 8, 7, 8, 3, 8, 5]
const SAMPLE_KEPT = [true, true, false, true, true, true, false]
const SAMPLE_RATE = [3, 4, 2, 4, 5, 3, 0]
const SAMPLE_MINUTES = [0, 35, 52, 0, 41, 66, 24]
const SAMPLE_NOTES = [0, 1, 0, 1, 0, 2, 0]
const SAMPLE_ROWS = [0, 3, 0, 2, 0, 4, 0]

/**
 * The sample marks the preview lane draws for a substrate + input method. They
 * are the artboard's figures, not the user's — the caption says so.
 *
 * @param {string} substrate @param {string} inputMethod
 * @param {number} [pace]  the goal's per-day figure, so the bars scale against it
 */
export function previewMarks(substrate, inputMethod, pace = 0) {
  const m = []
  const push = (o) => m.push({ id: `p${m.length}`, ...o })

  if (substrate === 'number' && inputMethod === 'value') {
    const max = Math.max(10, pace * 3.5)
    SAMPLE_VALUE.forEach((v, i) => v && push({ kind: 'bar', ...col(i), ...height(v, max) }))
  } else if (substrate === 'number' && inputMethod === 'counter') {
    SAMPLE_COUNT.forEach((n, i) => {
      for (let k = 0; k < Math.min(8, n); k++) push({ kind: 'tick', ...col(i), y0: 0.42, index: k })
    })
  } else if (substrate === 'number' && inputMethod === 'toggle') {
    SAMPLE_KEPT.forEach((kept, i) => push({ kind: kept ? 'yes' : 'no', ...col(i), y0: 0.46 }))
  } else if (substrate === 'number' && inputMethod === 'rating') {
    SAMPLE_RATE.forEach((v, i) => v && push({ kind: 'step', ...col(i), y0: FLOOR - (v / 5) * ZONE }))
  } else if (substrate === 'time') {
    SAMPLE_MINUTES.forEach((mins, i) => {
      if (!mins) return
      const c = col(i)
      const w = Math.min(1, mins / 90) * (c.x1 - c.x0)
      push({ kind: 'clip', x0: c.x0, x1: c.x0 + w, y0: 0.38, y1: 0.62, tint: i % 3 })
    })
  } else if (substrate === 'list') {
    SAMPLE_NOTES.forEach((n, i) => {
      for (let k = 0; k < n; k++) {
        const x = col(i).x0 + (k + 1) / (COLS * 3)
        push({ kind: 'flag', x0: x, x1: x, y0: 0.2, y1: 0.62 })
      }
    })
  } else if (substrate === 'dataset') {
    SAMPLE_ROWS.forEach((n, i) => {
      for (let k = 0; k < n; k++) push({ kind: 'row', ...col(i), y0: 0.2, index: k })
    })
  } else if (substrate === 'game') {
    ;[1, 3, 5].forEach((i, k) => push({ kind: 'game', ...col(i), y0: 0.3, count: k + 1 }))
  } else if (substrate === 'project') {
    push({ kind: 'region', x0: 0, x1: 4 / COLS, y0: 0.42, y1: 0.58 })
    push({ kind: 'region-plan', x0: 4 / COLS, x1: 1, y0: 0.42, y1: 0.58 })
    push({ kind: 'diamond', x0: 1.2 / COLS, x1: 1.2 / COLS, y0: 0.36 })
    push({ kind: 'diamond-plan', x0: 4.6 / COLS, x1: 4.6 / COLS, y0: 0.36 })
  }
  return m
}

/** How many days a goal's period spans, for the pace line and its sentence. */
const PERIOD_DAYS = { day: 1, daily: 1, week: 7, weekly: 7, month: 30, monthly: 30, year: 365, yearly: 365 }

/**
 * The period a goal is counted over, or null when it has none — a `sum` or
 * `latest` reach goal with no `period` is an ALL-TIME total
 * (`GoalParamsForm`'s "All time" leaves the field off, and `utils/goals.js`
 * reads it that way). Nothing may quietly call that "a week": there is no
 * per-day pace in an open-ended total, so no line is drawn and no period is
 * printed.
 */
function goalPeriod(goal) {
  if (!goal) return null
  if (goal.period) return goal.period
  if (goal.type === 'streak' || goal.type === 'limit') return goal.cadence?.frequency || 'daily'
  if (goal.type === 'reach' && goal.aggregation === 'mean') return 'week'
  return null
}

/**
 * The pace line for the goal being written: the per-day figure a reach goal
 * asks for, as a fraction down the lane plus the words for the caption.
 * Returns null when the goal draws no line (no goal, a streak, a range, or an
 * all-time total, which has no per-day pace at all).
 *
 * @param {object|null} goal @param {number} [scale] @param {string} [unit]
 * @param {string} [substrate]  so a time target reads as a duration
 */
export function previewPace(goal, scale = 0, unit = '', substrate = '') {
  if (!goal || (goal.type !== 'reach' && goal.type !== 'limit')) return null
  if (goal.targetValue == null) return null
  const target = fromStored(goal.targetValue, scale)
  if (!Number.isFinite(target) || target <= 0) return null
  const period = goalPeriod(goal)
  if (!period) return null
  // A `mean` target is ALREADY a per-day figure (utils/metrics.js#meanScaled
  // averages the logged days inside the period), so it is the line itself —
  // only a summed total is spread across the period's days.
  const days = goal.aggregation === 'mean' ? 1 : PERIOD_DAYS[period] || 7
  const per = target / days
  const max = Math.max(10, per * 3.5)
  const y = FLOOR - Math.min(1, per / max) * ZONE
  // Seconds read as a duration; everything else as its own figure and unit.
  const label =
    substrate === 'time'
      ? `${formatDuration(Math.round(per))} a day`
      : `${formatNum(Math.round(per * 10) / 10)}${unit ? ` ${unit}` : ''} a day`
  return { y, pace: per, label, max }
}

/* ==========================================================================
   Sentences
   ========================================================================== */

const PERIOD_WORD = { day: 'a day', daily: 'a day', week: 'a week', weekly: 'a week', month: 'a month', monthly: 'a month', year: 'a year', yearly: 'a year' }

/**
 * One goal figure in the words its own substrate reads it in: a time target is
 * whole seconds, so it prints as a duration ("30m"), never as 1800.
 */
function goalFigure(draft, value) {
  if (draft.substrate === 'time') return formatDuration(value)
  const scale = draft.substrate === 'number' ? Math.max(0, Math.min(6, Number(draft.config?.scale) || 0)) : 0
  return formatNum(fromStored(value, scale))
}

/**
 * A target only counts once it is a real, positive figure: a half-written goal
 * (the picker's own 0) must not make the preview or the foot claim
 * "reach 0 a week".
 */
function realTarget(goal) {
  if (!goal || goal.targetValue == null) return null
  const v = Number(goal.targetValue)
  return Number.isFinite(v) && v > 0 ? v : null
}

/** "Run · km · brick · reach 20 a week" — the foot's read-back of the draft. */
export function summaryLine(draft, { substrateLabel = '' } = {}) {
  const parts = []
  if (draft.name?.trim()) parts.push(draft.name.trim())
  else if (substrateLabel) parts.push(substrateLabel)
  const unit = (draft.config?.unit || '').trim()
  if (unit) parts.push(unit)
  const lab = labelOf(draft.color)
  if (lab) parts.push(labelName(lab).toLowerCase())
  const g = draft.goal
  const target = realTarget(g)
  if (g?.type === 'streak') {
    parts.push(`streak ${PERIOD_WORD[g.cadence?.frequency || 'daily'] || 'a day'}`)
  } else if (g?.type === 'reach' && target != null) {
    // A mean target is a per-day average, not a period total.
    if (g.aggregation === 'mean') parts.push(`average ${goalFigure(draft, target)} a day`)
    else {
      const per = PERIOD_WORD[goalPeriod(g)]
      parts.push(`reach ${goalFigure(draft, target)}${per ? ` ${per}` : ''}`)
    }
  } else if (g?.type === 'limit' && target != null) {
    parts.push(`under ${goalFigure(draft, target)}`)
  } else if (g?.type === 'range') {
    parts.push('a range')
  }
  return parts.join(' · ')
}

/**
 * The dim line under the preview's name: what the track will read as. Before a
 * goal it says the figures are samples; with one it reads the goal the way a
 * lane does ("20 km a week").
 */
export function previewReading(draft) {
  const unit = (draft.config?.unit || '').trim()
  const sample = unit ? `sample · ${unit}` : 'sample'
  const g = draft.goal
  if (!g?.type) return sample
  if (g.type === 'streak') {
    const every = PERIOD_WORD[g.cadence?.frequency || 'daily'] || 'a day'
    const times = Number(g.cadence?.timesPerPeriod) || 1
    return times > 1 ? `${times} times ${every}` : `every ${every.replace(/^an? /, '')}`
  }
  const target = realTarget(g)
  if ((g.type === 'reach' || g.type === 'limit') && target != null) {
    const fig = goalFigure(draft, target)
    // A duration already carries its unit.
    const u = draft.substrate === 'time' || !unit ? '' : ` ${unit}`
    if (g.type === 'reach' && g.aggregation === 'mean') return `${fig}${u} a day on average`
    const per = PERIOD_WORD[goalPeriod(g)]
    return `${g.type === 'limit' ? 'under ' : ''}${fig}${u}${per ? ` ${per}` : ''}`
  }
  if (g.type === 'range') return unit ? `inside a range · ${unit}` : 'inside a range'
  return sample
}

/**
 * The name the preview lane wears while the Name field is empty, which is the
 * same word the field offers as its placeholder — so the two read as one
 * sentence and the 84px label column never has to truncate "New track".
 * New-2-Tune.dc.html draws the lane with a name in it.
 */
const NAME_PLACEHOLDER = {
  toggle: 'Floss',
  counter: 'Water',
  value: 'Run',
  rating: 'Mood',
  clock: 'Reading',
  note: 'Garden log',
  composer: 'Journal',
  choice: 'Workout',
  form: 'Strength',
  scorecard: 'Darts',
}

export function namePlaceholder(substrate, inputMethod) {
  return NAME_PLACEHOLDER[inputMethod] || (substrate === 'project' ? 'Kitchen reno' : 'Track')
}

/** "9 of 10 lines understood" — how much of a pasted spec was read. */
export function specVerdict(text, errors = []) {
  const lines = String(text || '')
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#'))
  const total = lines.length
  const understood = Math.max(0, total - errors.length)
  return { total, understood, text: total ? `${understood} of ${total} lines understood` : 'Nothing pasted yet' }
}

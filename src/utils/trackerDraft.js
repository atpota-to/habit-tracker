// New tracker's draft (pure): the editable draft, the kinds to start from,
// and `buildFields`, THE producer of `trackerStore.createTracker` fields.
//
// Salvaged from the legacy `components/CreateTrackerSheet.jsx`,
// `PresetEditor.jsx`, `RatingRangeEditor.jsx`, `ProjectMilestoneBuilder.jsx`,
// `TimeInputConfig.jsx`, `TimeConfigSettings.jsx` and `utils/createView.js`.
// `buildFields` writes exactly what the legacy one wrote. Changes:
//   - `EMPTY_DRAFT.visibility` is undefined, and `buildFields` leaves
//     `visibility` off when the draft has none, so `createTracker` stamps the
//     account's default (D-6, data-map §2.4). A draft that sets one keeps it.
//   - `buildFields` holds every list it writes to the lexicon's limits, so a
//     pasted spec or an editor that skipped the helpers can't write a record
//     the PDS would refuse (a permanent 4xx drops the op and the tracker
//     vanishes on reload): categories and choices are trimmed, unique, at
//     most 64, each at most 40 graphemes and 80 UTF-8 bytes
//     (`cleanCategories`, `cleanChoices`); a rating keeps at most 16 step
//     names of at most 20 graphemes and 40 bytes (`cleanRating`).
//   - a pasted spec without a visibility line leaves it unset, like a typed
//     draft, so `createTracker` stamps the account default (D-6).
//   - the option catalogue drops the legacy `mark` and its words follow
//     the new-tracker artboard (D7); the read-backs follow spec §7.
//   - `previewPace` returns `{ pace, label }` (the lane geometry is gone).
//   - merged with `constants/onboardingPresets.js#buildPresetFields`: an
//     onboarding preset becomes a draft (`draftFromPreset`) and goes through
//     `buildFields` like any other (`presetFields`), so first-run trackers
//     and hand-made ones have one producer. Nothing in the app calls
//     `buildPresetFields` now; it stays as the reference check-tracker-models
//     compares `presetFields` against.
//   - Units (D-24, D-25, P8.1): an amount's draft may measure:
//     `config.dimension` (a units.DIMENSIONS id; absent = Something else)
//     and `config.unitPick` (the unit its owner types and reads, always set
//     with a dimension). A form column's draft row holds `dimension` and
//     `unitPick` the same way. The free-text `unit` and `scale` are kept,
//     hidden, while it measures. `buildFields` (and `dataset.serializeFields`
//     for a column) is the only place a pick becomes record fields
//     (`units.measureFields`); quick picks are typed in the pick and stored in
//     the base unit. A free-text draft never gains a key. How precise a
//     measured one is read (D-54) is `precision` ({ unit, places }) beside
//     them, only once its owner chose other places than the unit's own, and
//     is written as the record keeps it.
//   - Metrics (D-26, P8.2): a settings draft holds the tracker's `metrics`
//     (trackerForm.draftFromTracker; edited through utils/metricForm.js).
//     `buildFields` writes them for a number (any input method, so a
//     hand-made yes or no's can still be removed), time or dataset tracker,
//     through `trackerMetrics.cleanMetrics` (keeping another client's
//     unknown basis, and a broken one: a save never silently drops one); a
//     blank name saves as the name it offered (`suggestedLabel`). None, or
//     none left, writes no `metrics` key (never `metrics: []`). New tracker's
//     drafts, presets and first-run seeds never carry the key, so what they
//     create is unchanged (EMPTY_DRAFT has no `metrics`), except a workout
//     preset's (below).
//   - Workouts (D-28, P8.5): a form's draft may hold `config.entryMode`
//     ('workout') and `config.sport`; `buildFields` writes them, after
//     `inputMethod`, only for a workout (a plain form's record is what it
//     was), and a stored sport this app doesn't know rides through a save.
//     A workout preset (constants/onboardingPresets.js) becomes a draft
//     with its mode, sport, columns and its sport's default `metrics`. The
//     read-backs say a workout's distance goal in its sport's units (a
//     swim's "5,000 m a week").
//   - Private fields (D-26, P8.3): a form column's draft row may hold
//     `visibility` ('unlisted' or 'private'; absent is public), set by its
//     Who can see it (trackerForm.withColumnVisibility). `buildFields`
//     writes it for a form outside a space (`dataset.serializeFields`'s
//     `withVisibility`: never 'public', never on a game's round fields, never
//     with `draft.space` set, where every column is private already).
//     Presets, first-run seeds and pasted specs never carry visibility, so
//     what they create is unchanged.
//   - Routes (D-28, P8.6): a workout's settings draft may hold
//     `config.routes` ({ visibility: 'public' | 'private' }; absent is
//     off), set by its Routes choice (trackerForm.setRoutes). `buildFields`
//     writes it last, after `metrics`, only for a workout with routes on
//     outside a space (routes are not offered there). New tracker's drafts,
//     presets and first-run seeds never carry it, so what they create is
//     unchanged.

import { INPUT_METHODS, INPUT_METHOD_META, PRESET_CATALOG, isConnectable } from '../constants/kinds.js'
import { cleanConnection } from './connection.js'
import { toDraftRoundFields } from '../constants/gamePresets.js'
import { generateRkey } from './tid.js'
import { fromStored, toStored } from './scale.js'
import { dayKey, dayStamp } from './dates.js'
import { formatFixed, formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { labelName, labelOf } from './labels.js'
import { NUMERIC_FIELD_TYPES, serializeFields, serializeRollups, inferRollupDimension } from './dataset.js'
import { goalLine } from './goalText.js'
import { utf8Len } from './richtext.js'
import * as U from './units.js'
import { presetBaseStored, presetPickedUnit } from '../constants/onboardingPresets.js'
import { cleanMetrics, suggestedLabel } from './trackerMetrics.js'
import { ROUTE_VISIBILITIES } from './workout.js'
import { mapGoalFigures } from './goalPace.js'

/**
 * A fresh draft. `config` holds the per-kind settings as the editors keep
 * them (real-valued strings, draft rows); `connectionBackfill` is UI intent
 * (import history once created), never part of the record; `space` is the
 * destination, fixed at create (null = the public repo).
 */
export const EMPTY_DRAFT = {
  substrate: null,
  inputMethod: null,
  presetId: null,
  name: '',
  description: '',
  // The question a check-in asks (D-1); blank leaves it off the record.
  prompt: '',
  icon: '',
  color: '',
  visibility: undefined,
  engagement: '',
  space: null,
  config: {},
  connection: null,
  connectionBackfill: false,
  goal: null,
}

const clamp6 = (n) => Math.max(0, Math.min(6, Math.trunc(Number(n) || 0)))

/* ---- quick picks (number presets) ------------------------------------------ */

/** A blank quick-pick row: `{ id, label, value: '', op: 'set' }`. */
export function emptyPreset(id = generateRkey()) {
  return { id, label: '', value: '', op: 'set' }
}

// A measured pick's figure: stored (base unit, the dimension's scale) ↔ the
// REAL figure in the picked unit, at full precision, so a pick nobody edits
// comes back to the same integer. `measured` is `{ measure, unit }`. An add
// pick is a difference, so it converts from the unit's 0 ("+1 °F" is 0.56 °C
// more, not 1 °F).
function pickFromStored(stored, op, scale, measured) {
  if (!measured) return fromStored(stored, scale)
  const read = (n) => U.storedToDisplay(n, measured.measure, { unit: measured.unit })
  return op === 'add' ? read(stored) - read(0) : read(stored)
}
function pickToStored(real, op, scale, measured) {
  if (!measured) return toStored(real, scale)
  const write = (n) => U.displayToStored(n, measured.measure, { unit: measured.unit })
  return op === 'add' ? write(real) - write(0) : write(real)
}

/**
 * Stored presets (scaled ints) → editable rows (real-valued strings). A
 * measured tracker's picks pass `measured` (`{ measure, unit }`: its
 * units.measureOfSpec and the unit its owner types in) and read in that unit.
 */
export function deserializePresets(presets, scale = 0, measured = null) {
  return (presets || []).map((p) => ({
    id: p.id || generateRkey(),
    label: p.label || '',
    value: p.value == null ? '' : String(pickFromStored(p.value, p.op, scale, measured)),
    op: p.op === 'add' ? 'add' : 'set',
    note: p.note,
  }))
}

/**
 * Editable rows → stored presets (scaled ints), rows without a figure
 * dropped; undefined when none. With `measured`, a figure typed in its unit
 * is stored in the base unit. A label is never rewritten (D-25).
 */
export function serializePresets(rows, scale = 0, measured = null) {
  const out = (rows || [])
    .filter((r) => String(r.value).trim() !== '' && Number.isFinite(Number(r.value)))
    .map((r) => {
      const p = { id: r.id || generateRkey(), value: pickToStored(Number(r.value), r.op, scale, measured), op: r.op === 'add' ? 'add' : 'set' }
      if (r.label && r.label.trim()) p.label = r.label.trim()
      if (r.note && r.note.trim()) p.note = r.note.trim()
      return p
    })
  return out.length ? out : undefined
}

/* ---- rating, steps, categories -------------------------------------------- */

const segmenter = typeof Intl !== 'undefined' && Intl.Segmenter ? new Intl.Segmenter(undefined, { granularity: 'grapheme' }) : null

/** A string's graphemes (user-perceived characters; code points where Intl.Segmenter is missing). */
export function graphemesOf(s) {
  const t = String(s ?? '')
  return segmenter ? Array.from(segmenter.segment(t), (x) => x.segment) : Array.from(t)
}

/**
 * A string held to a lexicon string's two limits: at most `maxGraphemes`
 * graphemes AND at most `maxBytes` UTF-8 bytes, cut on a grapheme boundary
 * (so never mid-emoji). 40 CJK characters are 120 bytes, so the byte limit
 * can bite first.
 */
export function clampText(s, maxGraphemes, maxBytes = Infinity) {
  const out = []
  let bytes = 0
  for (const g of graphemesOf(s)) {
    if (out.length >= maxGraphemes) break
    const b = utf8Len(g)
    if (bytes + b > maxBytes) break
    out.push(g)
    bytes += b
  }
  return out.join('')
}

/** The most step names a rating carries (the lexicon's `labels` limit). */
export const MAX_RATING_LABELS = 16
/** A step name's limits (lexicon `#rating.labels` items). */
export const RATING_LABEL_MAX_GRAPHEMES = 20
export const RATING_LABEL_MAX_BYTES = 40

/**
 * A rating `{ min, max, labels? }` trimmed for storing: whole numbers, max at
 * least min, labels kept only when one is set (at most 16, each at most 20
 * graphemes and 40 bytes). undefined when the range is not usable.
 */
export function cleanRating(rating) {
  if (!rating) return undefined
  const min = Math.floor(Number(rating.min))
  const max = Math.floor(Number(rating.max))
  if (!Number.isFinite(min) || !Number.isFinite(max) || max < min) return undefined
  const labels = (rating.labels || [])
    .slice(0, MAX_RATING_LABELS)
    .map((l) => clampText((l || '').trim(), RATING_LABEL_MAX_GRAPHEMES, RATING_LABEL_MAX_BYTES).trim())
  const out = { min, max }
  if (labels.some((l) => l)) out.labels = labels
  return out
}

/**
 * Draft steps `{ id, title, trackerUri? }` → the lexicon `#milestone[]`, in
 * order. A manual step stores `done: false`; a linked step NEVER carries
 * `done` (its completion is derived from the linked goal).
 */
export function serializeMilestones(rows) {
  return (rows || [])
    .filter((m) => (m.title || '').trim() || m.trackerUri)
    .map((m, i) => {
      // The lexicon's two limits (200 graphemes, 400 bytes), or the PDS refuses the project.
      const base = { id: m.id || generateRkey(), title: clampText((m.title || '').trim(), 200, 400).trim() || 'Milestone', order: i }
      if (m.trackerUri) return { ...base, trackerUri: m.trackerUri }
      return { ...base, done: false }
    })
}

/** A time tracker holds at most this many categories (a choice list, as many choices)... */
export const MAX_CATEGORIES = 64
/** ...each at most this many graphemes (never cut mid-emoji)... */
export const CATEGORY_MAX_CHARS = 40
/** ...and at most this many UTF-8 bytes (the lexicon item's `maxLength`). */
export const CATEGORY_MAX_BYTES = 80

/** A category (or choice) name clamped to 40 graphemes and 80 bytes. */
export function clampCategory(s) {
  return clampText(s, CATEGORY_MAX_CHARS, CATEGORY_MAX_BYTES)
}

/**
 * Add a typed category: the next list, or null when it cannot go in (blank,
 * already there, or the list is full).
 */
export function addCategory(list, text) {
  const items = list || []
  const t = clampCategory(String(text || '').trim()).trim()
  if (!t || items.includes(t) || items.length >= MAX_CATEGORIES) return null
  return [...items, t]
}

/** A category list ready to store: trimmed, clamped, no blanks, no repeats, at most 64. */
export function cleanCategories(list) {
  const out = []
  for (const c of list || []) {
    const t = clampCategory(String(c ?? '').trim()).trim()
    if (t && !out.includes(t)) out.push(t)
    if (out.length >= MAX_CATEGORIES) break
  }
  return out
}

/** A choice list's words (`vocabulary`), held to the same limits as categories. */
export const cleanChoices = cleanCategories

/* ---- the fields ------------------------------------------------------------ */

// A draft amount's measure, or null: `{ dim, pick, measure }`, the pick its
// owner's unit (their `system`'s when none is set or it isn't one of the
// dimension's). Never while the draft counts another app's records.
function draftMeasure(draft, system = U.viewerSystem()) {
  const c = draft?.config || {}
  if (draft?.substrate !== 'number' || draft?.inputMethod !== 'value' || draft?.connection) return null
  if (!U.isDimension(c.dimension)) return null
  const dim = c.dimension
  const pinned = U.isUnitOf(c.unitPick, dim) ? c.unitPick : null
  const pick = pinned || U.DIMENSIONS[dim][system === 'imperial' ? 'imperial' : 'metric']
  return { dim, pinned, pick, measure: U.measureOfSpec({ dimension: dim, precision: c.precision }) }
}

/**
 * The draft → the tracker record's fields for `createTracker(substrate,
 * fields, { space })`: the shared fields, the input method, the per-kind
 * config and the goal. Datetimes are full ISO and every figure is a scaled
 * integer. `now` dates a project's start and a connection's `connectedAt`;
 * `system` is the owner's (what a measured pick is a pin against).
 */
export function buildFields(draft, { now = new Date(), system = U.viewerSystem() } = {}) {
  const { substrate, inputMethod } = draft
  const config = draft.config || {}
  const scale = clamp6(config.scale)
  const base = { name: (draft.name || '').trim() }
  if (draft.visibility === 'public' || draft.visibility === 'unlisted') base.visibility = draft.visibility
  if ((draft.description || '').trim()) base.description = draft.description.trim()
  // The store clamps it to the lexicon's 120 (trackerStore.cleanPrompt).
  if ((draft.prompt || '').trim()) base.prompt = draft.prompt.trim()
  if (draft.icon) base.icon = draft.icon
  if (draft.color && draft.color !== 'grey') base.color = draft.color
  if (draft.engagement) base.engagement = draft.engagement

  if (substrate === 'project') {
    base.milestones = serializeMilestones(config.milestones || [])
    base.startDate = now.toISOString()
    if (config.targetDate) base.targetDate = new Date(`${config.targetDate}T00:00:00`).toISOString()
    return base
  }

  base.inputMethod = substrate === 'dataset' ? 'form' : inputMethod

  if (isConnectable({ substrate }) && draft.connection) {
    const conn = cleanConnection(draft.connection)
    if (conn) base.connection = { ...conn, connectedAt: now.toISOString() }
  }

  if (substrate === 'number') {
    if (inputMethod === 'toggle') {
      base.scale = 0
    } else if (inputMethod === 'counter') {
      base.scale = 0
      if ((config.unit || '').trim()) base.unit = config.unit.trim()
      const step = Math.max(1, Math.floor(Number(config.step) || 1))
      if (step > 1) base.entry = { step }
      const presets = serializePresets(config.presets, 0)
      if (presets) base.presets = presets
    } else if (inputMethod === 'value') {
      const m = draftMeasure(draft, system)
      if (m) {
        // Measured: the dimension, the base unit and scale, the owner's pin.
        Object.assign(base, U.measureFields(m.dim, m.pinned, system))
        if (m.measure.precision) base.precision = m.measure.precision
        const presets = serializePresets(config.presets, U.DIMENSIONS[m.dim].scale, { measure: m.measure, unit: m.pick })
        if (presets) base.presets = presets
      } else {
        if ((config.unit || '').trim()) base.unit = config.unit.trim()
        base.scale = scale
        const presets = serializePresets(config.presets, scale)
        if (presets) base.presets = presets
      }
    } else if (inputMethod === 'rating') {
      base.scale = 0
      const r = cleanRating(config.rating)
      if (r) base.rating = r
    }
  } else if (substrate === 'time') {
    base.categories = cleanCategories(config.categories)
  } else if (substrate === 'list') {
    if (inputMethod === 'choice') {
      const vocab = cleanChoices(config.vocabulary)
      if (vocab.length) base.vocabulary = vocab
    }
  } else if (substrate === 'dataset') {
    // A workout (D-28): its mode and its sport, fixed keys a plain form never gains.
    if (config.entryMode === 'workout') {
      base.entryMode = 'workout'
      const sport = typeof config.sport === 'string' ? config.sport.trim() : ''
      if (/^[a-z][a-z0-9-]{0,31}$/.test(sport)) base.sport = sport
    }
    // A column's Who can see it (P8.3), never in a space: every column is private there already.
    const fields = serializeFields(config.fields || [], { system, withVisibility: !draft.space })
    base.fields = fields
    const numericKeys = fields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key)
    const rollups = serializeRollups(config.rollups || [], numericKeys, fields)
    if (rollups) base.rollups = rollups
  } else if (substrate === 'game') {
    base.format = config.format === 'solo' ? 'solo' : 'versus'
    if (config.entryMode && config.entryMode !== 'generic') base.entryMode = config.entryMode
    const roundFields = serializeFields(config.roundFields || [])
    base.roundFields = roundFields
    const numericKeys = roundFields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key)
    const rollups = serializeRollups(config.rollups || [], numericKeys)
    if (rollups) base.rollups = rollups
    if (config.scoring?.key) {
      base.scoring = {
        key: config.scoring.key,
        aggregation: config.scoring.aggregation || 'sum',
        direction: config.scoring.direction || 'high',
      }
    }
    if (config.resultMode) base.resultMode = config.resultMode
  }

  if (draft.goal && draft.goal.type) base.goal = draft.goal
  const metrics = draftMetrics(draft, base)
  if (metrics.length) base.metrics = metrics
  // A workout's routes (D-28, P8.6), last: only once turned on, never in a space.
  if (base.entryMode === 'workout' && !draft.space && draft.visibility !== 'space') {
    const rv = config.routes?.visibility
    if (ROUTE_VISIBILITIES.includes(rv)) base.routes = { visibility: rv }
  }
  return base
}

// The substrates whose records carry metrics (trackerMetrics.METRIC_SUBSTRATES).
const METRIC_SUBSTRATES = new Set(['number', 'time', 'dataset'])

// A settings draft's metrics as the record takes them (cleanMetrics, unknown
// bases kept), a blank name filled with the one it offered over the fields
// just built; [] for none, or a substrate that doesn't carry them.
function draftMetrics(draft, base) {
  if (!METRIC_SUBSTRATES.has(draft.substrate) || !Array.isArray(draft.metrics) || !draft.metrics.length) return []
  const spec = { substrate: draft.substrate, value: base }
  const filled = draft.metrics.map((m) => (m && typeof m === 'object' && !Array.isArray(m) && !String(m.label ?? '').trim() ? { ...m, label: suggestedLabel(spec, m) } : m))
  return cleanMetrics(filled, { keepUnknown: true })
}

/**
 * What stops Create, in words for the button ('' when nothing does): a name,
 * and for a dataset or a game at least one named column.
 */
export function blockerFor(d) {
  if (!d?.name?.trim()) return 'Name it to continue'
  const c = d.config || {}
  if (d.substrate === 'dataset' && serializeFields(c.fields || []).length === 0) {
    return (c.fields || []).length ? 'Name your column to continue' : 'Add a column to continue'
  }
  if (d.substrate === 'game' && serializeFields(c.roundFields || []).length === 0) {
    return (c.roundFields || []).length ? 'Name your score column to continue' : 'Add a score column to continue'
  }
  return ''
}

/**
 * A yes-or-no with no goal yet gets a habit goal when the goal step opens: a
 * daily streak, or (for something to break) a daily limit of 0. Still
 * removable. Any other draft comes back unchanged.
 */
export function withDefaultGoal(d) {
  if (d.goal || d.substrate !== 'number' || d.inputMethod !== 'toggle') return d
  const goal =
    ((d.config || {}).polarity || 'good') === 'bad'
      ? { type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }
      : { type: 'streak', cadence: { frequency: 'daily' } }
  return { ...d, goal }
}

/* ---- the kinds to start from ----------------------------------------------- */

const byId = (id) => PRESET_CATALOG.find((p) => p.id === id)

/** `list · note` has no catalogue tile, so New tracker carries its own preset. */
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
 * The kinds New tracker offers, grouped by substrate: `[{ name, options:
 * [{ id, name, sub, preset }] }]`. `preset` is the PRESET_CATALOG object a
 * pick applies.
 */
export const OPTION_GROUPS = [
  {
    name: 'Number',
    options: [
      { id: 'yesno', name: 'Yes or no', sub: 'Meditated, vitamins' },
      { id: 'counter', name: 'A count', sub: 'Glasses of water, pages' },
      { id: 'measurement', name: 'An amount', sub: 'Km run, kg, money' },
      { id: 'rating', name: 'A rating', sub: 'Mood, energy, pain' },
    ],
  },
  { name: 'Time', options: [{ id: 'stopwatch', name: 'Time spent', sub: 'Sleep, practice, a clock' }] },
  {
    name: 'List',
    options: [
      { id: 'note', name: 'Notes', sub: 'A garden log, a journal' },
      { id: 'choice', name: 'Pick from a list', sub: 'One of your own words, like what you cooked' },
    ],
  },
  { name: 'Dataset', options: [{ id: 'multifield', name: 'A form', sub: 'Workouts, meals' }] },
  { name: 'Games', options: [{ id: 'game', name: 'Scores', sub: 'A match at a time: darts, tennis, golf' }] },
  { name: 'Project', options: [{ id: 'project', name: 'A project', sub: 'Steps to a finish line' }] },
]
  .map((g) => ({ ...g, options: g.options.map((o) => ({ ...o, preset: PRESET_FOR[o.id] })).filter((o) => o.preset) }))
  .filter((g) => g.options.length)

/** The option whose preset is chosen, or null. */
export function optionForPreset(presetId) {
  for (const g of OPTION_GROUPS) for (const o of g.options) if (o.preset.id === presetId) return o
  return null
}

/** The preset for a substrate + input (the first of the substrate when the input has none), or null. */
export function presetFor(substrate, inputMethod) {
  for (const g of OPTION_GROUPS) {
    for (const o of g.options) {
      if (o.preset.substrate === substrate && (o.preset.inputMethod || null) === (inputMethod || null)) return o.preset
    }
  }
  for (const g of OPTION_GROUPS) for (const o of g.options) if (o.preset.substrate === substrate) return o.preset
  return null
}

/**
 * Apply a kind: re-seed the config from its defaults and drop a goal or a
 * connection tuned for the old kind, never touching what was typed.
 */
export function applyPreset(d, p) {
  return {
    ...d,
    substrate: p.substrate,
    inputMethod: p.inputMethod,
    presetId: p.id,
    config: { ...(p.defaults || {}) },
    connection: null,
    connectionBackfill: false,
    goal: null,
  }
}

/** Pick a kind: re-picking the kind already chosen keeps the tuned draft. */
export function pickPreset(d, p) {
  return d.presetId === p.id ? d : applyPreset(d, p)
}

/**
 * Start counting a collection: the draft becomes a number amount (unless it
 * already is a number) with a default connection to fill in. A connected
 * tracker never measures (its figures are in the source's own units), so a
 * dimension and its pick are dropped, and a goal stored in the base unit
 * moves to the free precision, reading the same figure in the unit it was
 * read in (trackerForm.js#pickKind un-measures first, so this is the net).
 */
export function withConnection(d) {
  const base = d.substrate === 'number' ? d : applyPreset(d, presetFor('number', 'value'))
  const out = { ...base, connection: d.connection || { metric: 'count', dateField: 'createdAt' } }
  const c = base.config
  if (c && ('dimension' in c || 'unitPick' in c)) {
    const { dimension, unitPick, precision, ...rest } = c
    out.config = rest
    if (U.isDimension(dimension)) {
      const pick = U.isUnitOf(unitPick, dimension) ? unitPick : U.pickedUnit({ dimension }, U.viewerSystem())
      const measure = U.measureOfSpec({ dimension })
      if (!String(rest.unit || '').trim()) rest.unit = pick
      const to = clamp6(rest.scale ?? U.decimalsFor(pick))
      rest.scale = to
      const g = base.goal
      if (g?.type && g.basis !== 'count') {
        out.goal = { ...mapGoalFigures(g, (v) => toStored(U.storedToDisplay(v, measure, { unit: pick }), to)) }
      }
    }
  }
  return out
}

// A stored measured column → its draft row's measure: the dimension, the
// unit its owner reads (their pin, else their system's), the typed unit blank
// and the step that unit's places (both hidden while it measures).
function measuredRow(row, field, system) {
  if (!field || (field.type && field.type !== 'number') || !U.isDimension(field.dimension)) return row
  const pick = U.pickedUnit(field, system)
  return { ...row, dimension: field.dimension, unitPick: pick, unit: '', scale: U.decimalsFor(pick) }
}

/**
 * A parsed spec (`spec.js#parseSpec`) → an editable draft: figures back to
 * real-valued strings, columns back to editor rows. null without a substrate.
 * A spec that measures (`measures:`, a column's `measures`) becomes a
 * measured draft in its owner's unit (their pin, else their `system`'s).
 */
export function draftFromSpec(res, { system = U.viewerSystem() } = {}) {
  const v = res?.value
  if (!v?.substrate) return null
  const substrate = v.substrate
  const methods = INPUT_METHODS[substrate] || []
  const inputMethod = v.inputMethod && methods.includes(v.inputMethod) ? v.inputMethod : methods[0] || null
  const c = v.config || {}
  const scale = clamp6(c.scale)
  const measures = substrate === 'number' && inputMethod === 'value' && !c.connection && U.isDimension(c.dimension)

  const config = {}
  if (measures) {
    const pick = U.pickedUnit({ dimension: c.dimension, unitOverride: c.unitOverride }, system)
    config.dimension = c.dimension
    config.unitPick = pick
    if (U.decimalsFor(pick)) config.scale = U.decimalsFor(pick)
  } else {
    if (c.unit) config.unit = c.unit
    if (scale) config.scale = scale
  }
  if (c.rating) config.rating = { ...c.rating, labels: c.rating.labels || [] }
  if (c.categories) config.categories = c.categories
  if (c.vocabulary) config.vocabulary = c.vocabulary
  if (c.presets) {
    config.presets = measures
      ? deserializePresets(c.presets, U.DIMENSIONS[c.dimension].scale, { measure: U.measureOfSpec({ dimension: c.dimension }), unit: config.unitPick })
      : deserializePresets(c.presets, scale)
  }
  if (c.entry?.step != null) config.step = Math.max(1, Math.round(fromStored(c.entry.step, scale)))
  if (substrate === 'dataset') {
    config.fields = toDraftRoundFields(c.fields || []).map((row, i) => measuredRow(row, (c.fields || [])[i], system))
    config.rollups = (c.rollups || []).map((r) => ({ id: generateRkey(), key: r.key || '', label: r.label || '', expr: r.expr || '' }))
  }
  if (substrate === 'game') {
    Object.assign(config, presetFor('game', 'scorecard')?.defaults || {})
    config.roundFields = c.fields?.length ? toDraftRoundFields(c.fields) : toDraftRoundFields(config.roundFields || [])
  }
  if (substrate === 'project') config.milestones = []

  const preset = presetFor(substrate, inputMethod)
  return {
    ...EMPTY_DRAFT,
    substrate,
    inputMethod,
    presetId: preset?.id || null,
    name: v.name || '',
    description: v.description || '',
    color: v.color || '',
    // No visibility line leaves it unset, as a typed draft does (D-6).
    visibility: v.visibility === 'public' || v.visibility === 'unlisted' ? v.visibility : undefined,
    engagement: v.engagement || '',
    config,
    connection: c.connection || null,
    goal: v.goal || null,
  }
}

/** A pasted spec read back as `[key, value]` pairs, for the person to check. */
export function specReadBack(d) {
  const m = draftMeasure(d)
  const scale = m ? U.DIMENSIONS[m.dim].scale : clamp6(d.config?.scale)
  const unit = (d.config?.unit || '').trim()
  const method = INPUT_METHOD_META[d.inputMethod]?.label
  const out = [
    ['name', d.name || 'Unnamed'],
    ['kind', `${d.substrate}${method ? ` · ${method.toLowerCase()}` : ''}`],
  ]
  if (m) out.push(['unit', `${m.pick} · ${U.DIMENSIONS[m.dim].label.toLowerCase()}`])
  else if (unit || scale) out.push(['unit', `${unit || 'none'}${scale ? ` · step ${formatFixed(1 / 10 ** scale, scale)}` : ''}`])
  const measured = m ? { measure: m.measure, unit: m.pick } : null
  const presets = serializePresets(d.config?.presets, scale, measured)
  if (presets) {
    const fig = (p) => (m ? U.formatNumberIn(pickFromStored(p.value, p.op, scale, measured), m.pick, { trim: true, places: U.decimalsOf(m.measure, m.pick) }) : formatNum(fromStored(p.value, scale)))
    out.push(['quick picks', presets.map(fig).join(' · ')])
  }
  if ((d.config?.categories || []).length) out.push(['categories', d.config.categories.join(' · ')])
  if ((d.config?.vocabulary || []).length) out.push(['choices', d.config.vocabulary.join(' · ')])
  const columns = serializeFields(d.config?.fields || [])
  if (columns.length) out.push(['columns', columns.map((f) => f.label).join(' · ')])
  if (d.goal) out.push(['goal', goalLine(d.goal, scale, d.substrate)])
  if (d.connection?.collection) out.push(['connection', `${d.connection.collection} · ${d.connection.metric || 'count'}`])
  const lab = labelOf(d.color)
  out.push(['colour', lab ? labelName(lab) : 'None'])
  out.push(['who sees it', d.visibility === 'public' ? 'Public' : d.visibility === 'unlisted' ? 'Off your profile' : 'Your default'])
  return out
}

/* ---- onboarding presets (merged with onboardingPresets#buildPresetFields) --- */

// A preset's goal descriptor (REAL figures: `{ type, frequency,
// timesPerPeriod, rate, basis, key, aggregation, direction, targetValue,
// period, scope, dueInDays }`) → the stored #goal, as `buildPresetFields`
// builds it: the target scaled into the record's units (a count target
// stays a whole number), a deadline `dueInDays` from `now` and the plan's
// start today, as day stamps (noon UTC of the local day, D-30).
// `storeTarget` turns a REAL target into the stored integer (a measuring
// preset's converts its metric figure to the base unit first).
function presetGoal(g, scale, now, storeTarget = (x) => toStored(x, scale)) {
  if (!g || !g.type) return undefined
  if (g.type === 'streak') {
    const cadence = { frequency: g.frequency || 'daily' }
    if (g.timesPerPeriod > 1) cadence.timesPerPeriod = g.timesPerPeriod
    if (g.rate != null) cadence.rate = g.rate
    return { type: 'streak', cadence }
  }
  if (g.type === 'reach') {
    const basis = g.basis || 'value'
    const goal = { type: 'reach', basis, aggregation: g.aggregation || 'sum', direction: g.direction || 'increase' }
    if (g.key) goal.key = g.key
    if (g.targetValue != null) goal.targetValue = basis === 'count' ? Math.round(g.targetValue) : storeTarget(g.targetValue)
    if (g.period) goal.period = g.period
    if (g.scope) goal.scope = g.scope
    if (g.dueInDays) {
      goal.deadline = dayStamp(dayKey(new Date(now.getTime() + g.dueInDays * 86400000)))
      goal.startDate = dayStamp(dayKey(now))
    }
    return goal
  }
  return undefined
}

// A measuring preset's REAL figure in its metric `unit` → the same figure in
// `pick`, at full precision (never through rounded display text).
const presetInPick = (real, spec, pick) => U.toDisplay(U.toBase(real, U.isUnitOf(spec.unit, spec.dimension) ? spec.unit : U.DIMENSIONS[spec.dimension].metric), pick)

// A measuring dataset goal's stored target: on a measured column its base
// unit at the dimension's scale, on a measured rollup its base unit at scale
// 0 (goals.js reads a rollup's target at 0), from the goal's metric `unit`.
function datasetGoalStore(p, fields) {
  const g = p.goal
  if (!g || (g.basis !== 'field' && g.basis !== 'rollup')) return null
  let dim = null
  let scale = 0
  if (g.basis === 'field') {
    const col = (p.fields || []).find((f) => f && f.key === g.key)
    if (!col || (col.type && col.type !== 'number') || !U.isDimension(col.dimension)) return null
    dim = col.dimension
    scale = U.DIMENSIONS[dim].scale
  } else {
    const r = (p.rollups || []).find((x) => x && x.key === g.key)
    dim = r ? inferRollupDimension(r.expr, fields) : null
    if (!dim) return null
  }
  const unit = U.isUnitOf(g.unit, dim) ? g.unit : U.DIMENSIONS[dim].metric
  return (x) => Math.round(U.toBase(x, unit) * 10 ** scale)
}

/**
 * An onboarding preset (`constants/onboardingPresets.js`, REAL figures, its
 * dataset and game columns in their stored shape) → a New tracker draft, so
 * it is serialized by `buildFields` like a tracker made by hand. A list or a
 * game reach counts entries (`basis: 'count'`); a dataset goal's target is
 * scaled by the bound column's `scale`; a game's result defaults to derived.
 * A measuring preset (`dimension`) starts measured in its owner's unit (its
 * metric unit on metric, the counterpart on imperial): its quick picks read
 * in that unit, its target and a measuring column's goal are stored in the
 * base unit, and its labels stay as written.
 *
 * @param {object} p  a preset (`getPreset(id)`)
 * @param {{ now?: Date, system?: string }} [opts]  dates a goal deadline; the owner's system
 */
export function draftFromPreset(p, { now = new Date(), system = U.viewerSystem() } = {}) {
  if (!p?.substrate) return null
  const substrate = p.substrate
  const measures = substrate === 'number' && p.inputMethod === 'value' && !p.connection && U.isDimension(p.dimension)
  const scale = substrate === 'number' && p.inputMethod !== 'rating' && !measures ? clamp6(Math.trunc(Number(p.scale) || 0)) : 0
  const config = {}
  let inputMethod = p.inputMethod || null
  let storeTarget
  if (measures) {
    const pick = presetPickedUnit(p, system)
    config.dimension = p.dimension
    config.unitPick = pick
    if (U.decimalsFor(pick)) config.scale = U.decimalsFor(pick)
    if (Array.isArray(p.presets) && p.presets.length) {
      config.presets = p.presets.map((q) => ({
        id: q.id || generateRkey(),
        label: q.label || '',
        value: q.value == null ? '' : String(presetInPick(q.value, p, pick)),
        op: q.op === 'add' ? 'add' : 'set',
        note: q.note,
      }))
    }
    storeTarget = (x) => presetBaseStored(x, p)
  } else if (substrate === 'number') {
    if (p.unit) config.unit = p.unit
    if (scale) config.scale = scale
    if (p.inputMethod === 'rating' && p.rating) config.rating = { min: p.rating.min ?? 1, max: p.rating.max ?? 5, labels: p.rating.labels || [] }
    if (Array.isArray(p.presets) && p.presets.length) config.presets = deserializePresets(p.presets, scale)
  } else if (substrate === 'time') {
    inputMethod = 'clock'
    config.categories = p.categories || []
  } else if (substrate === 'list') {
    inputMethod = p.inputMethod || 'composer'
    if (Array.isArray(p.vocabulary) && p.vocabulary.length) config.vocabulary = p.vocabulary
  } else if (substrate === 'dataset') {
    inputMethod = 'form'
    // A workout preset (D-28): its mode and sport ride the config, as a game's entryMode does.
    if (p.entryMode === 'workout') {
      config.entryMode = 'workout'
      if (p.sport) config.sport = p.sport
    }
    config.fields = toDraftRoundFields(p.fields || []).map((row, i) => {
      const col = (p.fields || [])[i]
      if (!col || (col.type && col.type !== 'number') || !U.isDimension(col.dimension)) return row
      const pick = presetPickedUnit(col, system)
      return { ...row, dimension: col.dimension, unitPick: pick, unit: '', scale: U.decimalsFor(pick) }
    })
    config.rollups = (p.rollups || []).map((r) => ({ id: generateRkey(), key: r.key || '', label: r.label || '', expr: r.expr || '' }))
    storeTarget = datasetGoalStore(p, p.fields || []) || undefined
  } else if (substrate === 'game') {
    inputMethod = 'scorecard'
    config.format = p.format === 'solo' ? 'solo' : 'versus'
    if (p.entryMode) config.entryMode = p.entryMode
    config.roundFields = toDraftRoundFields(p.roundFields || [])
    config.rollups = (p.rollups || []).map((r) => ({ id: generateRkey(), key: r.key || '', label: r.label || '', expr: r.expr || '' }))
    if (p.scoring?.key) config.scoring = { ...p.scoring }
    config.resultMode = p.resultMode || 'derived'
  } else if (substrate === 'project') {
    inputMethod = null
    config.milestones = (p.milestones || []).map((title) => ({ id: generateRkey(), title }))
  }

  const goalScale = substrate === 'number' ? scale : substrate === 'dataset' ? clamp6(Math.trunc(Number(p.goal?.scale) || 0)) : 0
  let goal = substrate === 'project' ? undefined : presetGoal(p.goal, goalScale, now, storeTarget)
  if (goal && goal.type === 'reach' && (substrate === 'list' || substrate === 'game')) goal = { ...goal, basis: 'count' }

  return {
    ...EMPTY_DRAFT,
    substrate,
    inputMethod,
    presetId: presetFor(substrate, inputMethod)?.id || null,
    name: p.name || '',
    description: substrate === 'list' ? p.description || '' : '',
    icon: p.icon || '',
    color: p.color || '',
    config,
    connection: substrate === 'number' && p.connection ? p.connection : null,
    goal: goal || null,
    // Only a preset that carries metrics (a workout's defaults) gains the key.
    ...(Array.isArray(p.metrics) && p.metrics.length ? { metrics: p.metrics.map((m) => ({ ...m })) } : {}),
  }
}

/**
 * An onboarding preset's `createTracker` fields through the one producer:
 * `buildFields(draftFromPreset(p))`. What `buildPresetFields` wrote, with two
 * defaults now explicit (a yes-or-no stores `scale: 0`, a manual step
 * `done: false`) and the list limits applied. Visibility is left to
 * `createTracker` (the account default), as before. `system` is the owner's.
 */
export function presetFields(p, { now = new Date(), system = U.viewerSystem() } = {}) {
  const d = draftFromPreset(p, { now, system })
  return d ? buildFields(d, { now, system }) : null
}

/* ---- read-backs ------------------------------------------------------------ */

const PERIOD_DAYS = { day: 1, daily: 1, week: 7, weekly: 7, month: 30, monthly: 30, year: 365, yearly: 365 }
const PERIOD_WORD = { day: 'a day', daily: 'a day', week: 'a week', weekly: 'a week', month: 'a month', monthly: 'a month', year: 'a year', yearly: 'a year' }

/**
 * The period a draft goal counts over, or null for none. A `sum` or `latest`
 * reach with no `period` is an ALL-TIME total: it has no per-day pace and
 * nothing may call it "a week".
 */
export function draftGoalPeriod(goal) {
  if (!goal) return null
  if (goal.period) return goal.period
  if (goal.type === 'streak' || goal.type === 'limit') return goal.cadence?.frequency || 'daily'
  if (goal.type === 'reach' && goal.aggregation === 'mean') return 'week'
  return null
}

/**
 * The per-day figure a reach or limit goal asks for, `{ pace, label }`
 * ("2.9 km a day", "30m a day"), or null when there is none (no goal, a
 * streak, a range, an all-time total, no real target). A mean is already
 * per day; a sum is spread over its period.
 */
export function previewPace(goal, scale = 0, unit = '', substrate = '') {
  if (!goal || (goal.type !== 'reach' && goal.type !== 'limit')) return null
  if (goal.targetValue == null) return null
  const target = fromStored(goal.targetValue, scale)
  if (!Number.isFinite(target) || target <= 0) return null
  const period = draftGoalPeriod(goal)
  if (!period) return null
  const days = goal.aggregation === 'mean' ? 1 : PERIOD_DAYS[period] || 7
  const per = target / days
  const label =
    substrate === 'time'
      ? `${formatDurationPadded(Math.round(per))} a day`
      : `${formatNum(Math.round(per * 10) / 10)}${unit ? ` ${unit}` : ''} a day`
  return { pace: per, label }
}

// What a draft goal's figures measure, or null: `{ measure, unit, scale }`,
// the unit its owner reads and the scale the goal is stored at (an amount's
// and a column's at the dimension's, a rollup's at 0).
function measuredGoal(draft, system = U.viewerSystem()) {
  const m = draftMeasure(draft, system)
  if (m) return { measure: m.measure, unit: m.pick, scale: U.DIMENSIONS[m.dim].scale }
  const g = draft?.goal
  if (draft?.substrate !== 'dataset' || !g) return null
  const rows = draft.config?.fields || []
  if (g.basis === 'field') {
    const row = rows.find((r) => r && (String(r.key || '').trim() || slugOf(r.label)) === g.key)
    if (!row || (row.type && row.type !== 'number') || !U.isDimension(row.dimension)) return null
    // A workout's distance (D-28) reads in its sport's units (a swim's
    // metres or yards), its owner's pin winning: the record's own reading.
    if (draft.config?.entryMode === 'workout') {
      const holder = { entryMode: 'workout', sport: draft.config.sport, fields: serializeFields(rows, { system }) }
      const measure = U.measureOf(holder, g.key)
      if (measure) return { measure, unit: U.displayUnit(measure, { owner: true, system }), scale: measure.scale }
    }
    const unit = U.isUnitOf(row.unitPick, row.dimension) ? row.unitPick : U.DIMENSIONS[row.dimension][system === 'imperial' ? 'imperial' : 'metric']
    return { measure: U.measureOfSpec(row), unit, scale: U.DIMENSIONS[row.dimension].scale }
  }
  if (g.basis === 'rollup') {
    const r = (draft.config?.rollups || []).find((x) => x && (String(x.key || '').trim() || slugOf(x.label)) === g.key)
    const dim = r ? inferRollupDimension(r.expr, rows) : null
    if (!dim) return null
    return { measure: U.measureOfSpec({ dimension: dim }), unit: U.DIMENSIONS[dim][system === 'imperial' ? 'imperial' : 'metric'], scale: 0 }
  }
  return null
}

const slugOf = (s) =>
  String(s || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 64)

// A goal figure in its substrate's words: a time target is seconds, read as a
// duration; a measured one in its owner's unit, trimmed ("100", "62.14").
function goalFigure(draft, value) {
  if (draft.substrate === 'time') return formatDurationPadded(value)
  const mg = measuredGoal(draft)
  if (mg) return U.formatMeasure(fromStored(value, mg.scale), mg.measure, { unit: mg.unit, trim: true, bare: true })
  const scale = draft.substrate === 'number' ? clamp6(draft.config?.scale) : 0
  return formatNum(fromStored(value, scale))
}

// The unit a draft's read-backs name: a measured amount's pick, else the typed unit.
function draftUnit(draft) {
  const m = draftMeasure(draft)
  return m ? m.pick : (draft.config?.unit || '').trim()
}

// A target counts only once it is a real, positive figure.
function realTarget(goal) {
  if (!goal || goal.targetValue == null) return null
  const v = Number(goal.targetValue)
  return Number.isFinite(v) && v > 0 ? v : null
}

/** "Run · km · Brick · reach 20 a week": the draft read back in one line. */
export function summaryLine(draft, { substrateLabel = '' } = {}) {
  const parts = []
  if (draft.name?.trim()) parts.push(draft.name.trim())
  else if (substrateLabel) parts.push(substrateLabel)
  const unit = draftUnit(draft)
  if (unit) parts.push(unit)
  const lab = labelOf(draft.color)
  if (lab) parts.push(labelName(lab))
  const g = draft.goal
  const target = realTarget(g)
  if (g?.type === 'streak') {
    parts.push(`streak ${PERIOD_WORD[g.cadence?.frequency || 'daily'] || 'a day'}`)
  } else if (g?.type === 'reach' && target != null) {
    if (g.aggregation === 'mean') parts.push(`average ${goalFigure(draft, target)} a day`)
    else {
      const per = PERIOD_WORD[draftGoalPeriod(g)]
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
 * The line a preview prints under the name: the goal as the tracker will
 * read it ("20 km a week", "Every day", "8 a day on average"), or
 * "No goal yet".
 */
export function previewReading(draft) {
  const mg = measuredGoal(draft)
  const unit = mg ? mg.unit : draftUnit(draft)
  const g = draft.goal
  if (!g?.type) return 'No goal yet'
  if (g.type === 'streak') {
    const every = PERIOD_WORD[g.cadence?.frequency || 'daily'] || 'a day'
    const times = Number(g.cadence?.timesPerPeriod) || 1
    return times > 1 ? `${times} times ${every}` : `Every ${every.replace(/^an? /, '')}`
  }
  const target = realTarget(g)
  if ((g.type === 'reach' || g.type === 'limit') && target != null) {
    const fig = goalFigure(draft, target)
    const u = draft.substrate === 'time' || !unit ? '' : ` ${unit}`
    if (g.type === 'reach' && g.aggregation === 'mean') return `${fig}${u} a day on average`
    const per = PERIOD_WORD[draftGoalPeriod(g)]
    return `${g.type === 'limit' ? 'Under ' : ''}${fig}${u}${per ? ` ${per}` : ''}`
  }
  if (g.type === 'range') return unit ? `Inside a range · ${unit}` : 'Inside a range'
  return 'No goal yet'
}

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

/** The example name the Name field offers for a kind ("Run", "Garden log"). */
export function namePlaceholder(substrate, inputMethod) {
  return NAME_PLACEHOLDER[inputMethod] || (substrate === 'project' ? 'Kitchen reno' : 'Tracker')
}

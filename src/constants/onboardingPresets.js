// The catalogue of tracker ideas (D-60): ready-made trackers, grouped by
// interest.
//
// First run offers a few of them as chips and the rest under "More ideas", a
// group at a time (utils/firstRunIdeas.js); New tracker lists the ones of the
// kind picked and finds any of them by a typed word
// (utils/trackerForm.js#ideasForKind, searchIdeas); New area's templates are
// made of them (constants/areaTemplates.js). Presets are referenced by id, so
// one that several groups name (Sleep, Water, Mood) is defined once, belongs
// to the first group that names it, and is one tracker however it was picked.
//
// Each preset carries REAL (unscaled) numbers; buildPresetFields() converts
// them to the scaled-integer record shape createTracker() expects, as New
// tracker's own producer does (trackerDraft.js#draftFromPreset, which
// scripts/check-tracker-models.mjs holds to this one for every preset).
// Numbers stay unscaled here so a preset's `scale` can change without its
// values.
//
// A tracker is substrate · inputMethod · optional goal:
//   - number  → toggle | counter | value | rating  (+ a goal)
//              (+ optional `connection`: it counts another app's records;
//              Books, Films and Coffee are the three that write them too,
//              D-31, D-82)
//   - time    → clock (start/stop sessions bucketed into `categories`)
//   - list    → note | composer | choice
//   - dataset → form (fields[] + rollups[]); a workout is a form with a sport
//   - game    → scorecard (roundFields[] + scoring)
//   - project → milestones[]
//
// What a preset shows off is the point of it (D-60): the groups between them
// use every kind, a goal of every type, workouts, forms with totals, clocks
// with categories, scorecards, trackers that count themselves and the two
// that keep their records in another app.
//
// Names never carry a target ("Books", not "Read 24 books in a year"): the
// goal is the goal's, and it can change while the name stays. What a preset
// will be is said beside it (utils/presetNotes.js).
//
// Goals (utils/presetGoal.js has the descriptor): a habit is a streak, a
// reading an average or a range, something to cut back a limit. What adds up
// over a year (books, kilometres, hours of practice) is a goal for the year:
// `perYear`, which becomes a total by 31 December, a share of the figure when
// the year is part gone (utils/yearGoal.js). A time tracker's goal figures
// are hours.
//
// Dataset/game field & rollup rows are written in their FINAL serialized shape
// (matching dataset.js#serializeFields): text/toggle carry no config,
// number/duration carry unit+scale, rating carries flat min/max/labels, choice
// carries vocabulary. buildPresetFields spreads them through unchanged.
//
// Units (D-24, D-25): a preset that measures a physical quantity (an amount,
// a form's number column, the rollup over it) names its `dimension` and
// writes its figures (targets, quick picks) as REAL numbers in `unit`, its
// METRIC unit, with no `scale`. buildPresetFields (and trackerDraft's
// draftFromPreset, through `presetPickedUnit`, `presetBaseStored` and
// `presetOwnerFigures`, one rule for both) picks the owner's unit (the metric
// unit on metric, its counterpart on imperial), writes `units.measureFields`,
// and converts the figures to the dimension's base unit at its scale. Names,
// labels and the blurb stay as written (D-25). Hours, minutes, words, steps
// and bpm are not measures: they keep a free-text unit. Money has no unit at
// all: no preset can know its owner's currency.
//
// Workouts (D-28, P8.5, P8.7): a workout preset (`workout-run` …
// `workout-row`) is a dataset with `entryMode: 'workout'` and a `sport`, its
// columns the sport's default workout columns (utils/workout.js, in this
// file's preset shape: a measured column names its dimension and no unit, so
// its owner never gets a pin) and its `metrics` the sport's defaults
// (workout.defaultMetrics, already as trackerMetrics.cleanMetrics writes
// them). No goal, and in no group: New tracker's sport step and the Running
// and Cycling areas (constants/areaTemplates.js) use them, and ask who can
// see the heart rate column a run, a ride and a row start with (D-35).
//
// The workouts among the ideas (`fit-run`, `fit-ride` …, D-60) are the same
// trackers without a heart rate column, since first run has nowhere to ask
// that question, and with a goal.

import { toStored } from '../utils/scale.js'
import { generateRkey } from '../utils/tid.js'
import { cleanConnection } from '../utils/connection.js'
import { LINK_SOURCES } from '../utils/linkSources.js'
import { LABEL_IDS } from '../utils/labels.js'
import { DIMENSIONS, isDimension, isUnitOf, measureFields, toBase, toDisplay, viewerSystem } from '../utils/units.js'
import { SPORT_IDS, defaultMetrics, getSport, workoutColumns } from '../utils/workout.js'
import { LIBRARIES, libraryConnection } from '../utils/library.js'
import { CRICKET_TARGETS } from '../utils/cricket.js'
import { presetGoal } from '../utils/presetGoal.js'

/**
 * The unit a measuring preset (or one of its columns) is read in for an owner
 * on `system`: its metric unit on metric, that unit's counterpart on imperial
 * (km → mi, mm → in). null when it doesn't measure.
 */
export function presetPickedUnit(spec, system = viewerSystem()) {
  if (!spec || !isDimension(spec.dimension)) return null
  const dim = DIMENSIONS[spec.dimension]
  const metric = isUnitOf(spec.unit, spec.dimension) ? spec.unit : dim.metric
  if (system === 'imperial') return dim.counterpart[metric] || dim.imperial
  return metric
}

/**
 * A measuring preset's REAL figure in its metric `unit` → the stored integer:
 * the dimension's base unit at its scale (100 km → 100000000 m at scale 3).
 */
export function presetBaseStored(real, spec) {
  const dim = DIMENSIONS[spec.dimension]
  const unit = isUnitOf(spec.unit, spec.dimension) ? spec.unit : dim.metric
  return Math.round(toBase(real, unit) * 10 ** dim.scale)
}

// A measuring preset's columns, `{ key: column }`, and the dimension a rollup
// over them measures (its own `dimension` when the columns bear it out).
function measuredColumnsOf(p) {
  const out = {}
  for (const f of p.fields || []) if (f && (!f.type || f.type === 'number') && isDimension(f.dimension)) out[f.key] = f
  return out
}

const clampScale = (n) => Math.max(0, Math.min(6, Math.trunc(Number(n) || 0)))

/**
 * How a measured preset's goal reads for an owner whose unit isn't the one it
 * is written in (km, read by someone in miles): `{ to, store }` for
 * presetGoal's `owner`, or null when the owner reads the preset's own unit.
 * `metric` is the unit the preset writes, `pick` the owner's, `scale` the
 * scale the figure is stored at.
 */
export function presetOwnerFigures(metric, pick, scale) {
  if (!pick || pick === metric) return null
  return { to: (x) => toDisplay(toBase(x, metric), pick), store: (x) => Math.round(toBase(x, pick) * 10 ** scale) }
}

/** A time tracker's goal figure, written in hours, as it is stored: whole seconds. */
export const presetHoursStored = (hours) => Math.round((Number(hours) || 0) * 3600)

// A preset -> a clean field set ready for createTracker(substrate, fields).
// createTracker() supplies $type, visibility (the account's default) and the
// timestamps, so we only return the per-substrate configuration.
export function buildPresetFields(p, { system = viewerSystem(), now = new Date() } = {}) {
  const base = { name: p.name }
  if (p.icon) base.icon = p.icon
  if (p.color) base.color = p.color

  // An amount that measures (never a connected one: its figures are the source's).
  if (p.substrate === 'number' && p.inputMethod === 'value' && !p.connection && isDimension(p.dimension)) {
    const dim = DIMENSIONS[p.dimension]
    const fields = { ...base, inputMethod: p.inputMethod }
    Object.assign(fields, measureFields(p.dimension, presetPickedUnit(p, system), system))
    if (Array.isArray(p.presets) && p.presets.length) fields.presets = p.presets.map((q) => ({ ...q, value: presetBaseStored(q.value, p) }))
    const metric = isUnitOf(p.unit, p.dimension) ? p.unit : dim.metric
    const goal = presetGoal(p.goal, { now, store: (x) => presetBaseStored(x, p), owner: presetOwnerFigures(metric, presetPickedUnit(p, system), dim.scale) })
    if (goal) fields.goal = goal
    return fields
  }

  if (p.substrate === 'number') {
    const s = clampScale(p.scale)
    const fields = { ...base, inputMethod: p.inputMethod }
    if (p.unit) fields.unit = p.unit
    // toggle is strictly 1/0 and needs no scale; every other input method is a
    // scaled integer, so record scale (0 is meaningful — counter/steps).
    if (p.inputMethod !== 'toggle') fields.scale = s
    if (p.inputMethod === 'rating' && p.rating) {
      fields.rating = {
        min: p.rating.min ?? 1,
        max: p.rating.max ?? 5,
        ...(p.rating.labels ? { labels: p.rating.labels } : {}),
      }
    }
    if (Array.isArray(p.presets) && p.presets.length) fields.presets = p.presets
    // Auto-tracking: pull datapoints from another collection in the user's repo
    // (e.g. fm.teal.feed.play → scrobbles). connectedAt stamps "track from
    // now" so the first sync doesn't import history as live entries.
    if (p.connection) {
      const conn = cleanConnection(p.connection)
      if (conn) fields.connection = { ...conn, connectedAt: now.toISOString() }
    }
    // rating targets are plain integers on the rating scale (scale 0).
    const goalScale = p.inputMethod === 'rating' ? 0 : s
    const goal = presetGoal(p.goal, { now, store: (x) => toStored(x, goalScale) })
    if (goal) fields.goal = goal
    return fields
  }

  if (p.substrate === 'time') {
    // Session buckets only — a time entry's value is whole seconds (scale 0).
    const fields = {
      ...base,
      inputMethod: 'clock',
      categories: (p.categories || []).map((c) => (c || '').trim()).filter(Boolean),
    }
    // A time goal's figures are hours, stored as the seconds a day's sessions sum to.
    const goal = presetGoal(p.goal, { now, store: presetHoursStored })
    if (goal) fields.goal = goal
    return fields
  }

  if (p.substrate === 'list') {
    const fields = { ...base, inputMethod: p.inputMethod || 'composer' }
    if (p.description) fields.description = p.description
    if (Array.isArray(p.vocabulary) && p.vocabulary.length) fields.vocabulary = p.vocabulary
    // A list goal is only meaningful as streak or reach(basis:count).
    const goal = presetGoal(p.goal, { now, count: true })
    if (goal) fields.goal = goal
    return fields
  }

  if (p.substrate === 'dataset') {
    const measured = measuredColumnsOf(p)
    const fields = {
      ...base,
      inputMethod: 'form',
      // A workout (D-28): its mode and sport, right after the input method.
      ...(p.entryMode === 'workout' ? { entryMode: 'workout', ...(p.sport ? { sport: p.sport } : {}) } : {}),
      fields: (p.fields || []).map((f) => {
        if (!measured[f.key]) return { ...f }
        // A measuring column: what serializeFields writes for its owner's pick.
        const { unit, scale, dimension, ...rest } = f
        return { ...rest, ...measureFields(dimension, presetPickedUnit(f, system), system) }
      }),
    }
    const rollupDim = {}
    if (Array.isArray(p.rollups) && p.rollups.length) {
      fields.rollups = p.rollups.map((r) => {
        if (!isDimension(r.dimension)) return { ...r }
        // A measuring rollup: its dimension and the base unit, never a scale.
        const { unit, scale, dimension, ...rest } = r
        rollupDim[r.key] = dimension
        return { ...rest, dimension, unit: DIMENSIONS[dimension].base }
      })
    }
    // A dataset goal binds to a field/rollup/row-count; targetValue is scaled by
    // the bound key's own scale (carried on the goal descriptor, default 0).
    // On a measuring column it is in the column's base unit at the dimension's
    // scale; on a measuring rollup in the base unit at scale 0 (a rollup goal
    // is read at 0, goals.js), from the goal's own metric `unit`.
    let goal
    const g = p.goal
    const col = g?.basis === 'field' ? measured[g.key] : null
    const rdim = g?.basis === 'rollup' ? rollupDim[g.key] : null
    if (col) {
      const unit = isUnitOf(g.unit, col.dimension) ? g.unit : presetPickedUnit(col, 'metric')
      const scale = DIMENSIONS[col.dimension].scale
      goal = presetGoal(g, { now, store: (x) => Math.round(toBase(x, unit) * 10 ** scale), owner: presetOwnerFigures(unit, presetPickedUnit({ ...col, unit }, system), scale) })
    } else if (rdim) {
      const unit = isUnitOf(g.unit, rdim) ? g.unit : DIMENSIONS[rdim].metric
      goal = presetGoal(g, { now, store: (x) => Math.round(toBase(x, unit)) })
    } else {
      const scale = clampScale(g?.scale)
      goal = presetGoal(g, { now, store: (x) => toStored(x, scale) })
    }
    if (goal) fields.goal = goal
    // A workout's sport's default metrics (P8.2), as a record writes them.
    if (Array.isArray(p.metrics) && p.metrics.length) fields.metrics = p.metrics.map((m) => ({ ...m }))
    return fields
  }

  if (p.substrate === 'game') {
    const fields = {
      ...base,
      inputMethod: 'scorecard',
      format: p.format === 'solo' ? 'solo' : 'versus',
      roundFields: (p.roundFields || []).map((f) => ({ ...f })),
    }
    if (p.entryMode) fields.entryMode = p.entryMode
    if (Array.isArray(p.rollups) && p.rollups.length) fields.rollups = p.rollups.map((r) => ({ ...r }))
    if (p.scoring?.key) {
      fields.scoring = {
        key: p.scoring.key,
        aggregation: p.scoring.aggregation || 'sum',
        direction: p.scoring.direction || 'high',
      }
    }
    fields.resultMode = p.resultMode || 'derived'
    // A game goal is streak (play on cadence) or reach on match count.
    const goal = presetGoal(p.goal, { now, count: true })
    if (goal) fields.goal = goal
    return fields
  }

  // project
  return {
    ...base,
    milestones: (p.milestones || []).map((title, i) => ({ id: generateRkey(), title, order: i })),
    startDate: now.toISOString(),
  }
}

// A workout preset's columns: the sport's default columns in this file's
// preset shape (a measured column's dimension, never its base unit, which
// presetPickedUnit would read as a pinned "m").
function workoutPresetColumns(sport, keys = null) {
  return workoutColumns(sport, keys).map((f) => {
    if (!isDimension(f.dimension)) return f
    const { unit, scale, ...rest } = f
    return rest
  })
}

// The workout presets (D-28, P8.7), one per sport, in the sports' order.
const WORKOUT_LOOK = {
  run: { icon: '🏃', color: 'brick', blurb: 'Distance, time and pace for every run' },
  ride: { icon: '🚴', color: 'mustard', blurb: 'Bike rides with distance, time and speed' },
  swim: { icon: '🏊', color: 'slate', blurb: 'Laps and lengths with distance, time and pace' },
  walk: { icon: '🚶', color: 'moss', blurb: 'Distance and time for every walk' },
  hike: { icon: '🥾', color: 'kraft', blurb: 'Trails with distance, time and climbing' },
  row: { icon: '🚣', color: 'plum', blurb: 'Erg or boat with distance, time and split' },
}
const WORKOUT_PRESETS = Object.fromEntries(
  SPORT_IDS.map((sport) => [
    `workout-${sport}`,
    {
      substrate: 'dataset',
      entryMode: 'workout',
      sport,
      name: getSport(sport).name,
      ...WORKOUT_LOOK[sport],
      fields: workoutPresetColumns(sport),
      metrics: defaultMetrics(sport),
    },
  ]),
)

// ---- preset catalog (id -> definition) ----
// Shared presets (gen-*) are named by several groups, so picking Sleep under
// Health and again in an area template yields one Sleep tracker, not two.
//
// substrate + inputMethod set the data shape; `goal` (REAL figures,
// utils/presetGoal.js) is optional. `slot: 'morning'` puts one in first run's
// morning check-in when there is one (Sleep, Weight); anything else is asked
// in the evening.

// A form's columns, in their stored shape.
const text = (key, label, extra = {}) => ({ key, label, type: 'text', ...extra })
const num = (key, label, extra = {}) => ({ key, label, type: 'number', scale: 0, ...extra })
const pick = (key, label, vocabulary) => ({ key, label, type: 'choice', vocabulary })
const stars = (key = 'rating', label = 'Rating') => ({ key, label, type: 'rating', min: 1, max: 5 })

// A workout among the ideas (D-60): the sport's workout with the columns
// named (never a heart rate: first run can't ask who sees it, D-35), its
// default metrics, and a goal.
const workoutIdea = (sport, keys, extra = {}) => ({
  substrate: 'dataset',
  entryMode: 'workout',
  sport,
  name: getSport(sport).name,
  icon: WORKOUT_LOOK[sport].icon,
  fields: workoutPresetColumns(sport, keys),
  metrics: defaultMetrics(sport),
  ...extra,
})

// Books and Films (D-31): a tracker over the records Bookhive and Popfeed
// keep, which this app writes too. The goal counts from the day it is made.
// Coffee (D-82), over Arabica's, has none: nobody is asked to drink more of it.
const libraryIdea = (id, icon, perYear, blurb, name = LIBRARIES[id].name) => ({
  substrate: 'number',
  inputMethod: 'value',
  name,
  icon,
  unit: LIBRARIES[id].many,
  connection: libraryConnection(id),
  ...(perYear ? { goal: { type: 'reach', aggregation: 'sum', perYear, fromStart: true } } : {}),
  blurb,
})

// One that counts Bluesky's records: the account's own, or the ones in other
// people's that name it (a `linkPath`, D-69).
const bluesky = (name, icon, unit, connection, blurb, extra = {}) => ({ substrate: 'number', inputMethod: 'value', name, icon, unit, connection, blurb, ...extra })

const MENTIONS = LINK_SOURCES.find((s) => s.many === 'mentions')

const daily = { type: 'streak', frequency: 'daily' }
const weekly = (timesPerPeriod = 1) => ({ type: 'streak', frequency: 'weekly', ...(timesPerPeriod > 1 ? { timesPerPeriod } : {}) })
const aYear = (perYear, extra = {}) => ({ type: 'reach', aggregation: 'sum', perYear, ...extra })

const RAW_PRESETS = {
  // --- shared ---
  'gen-water': { substrate: 'number', inputMethod: 'counter', name: 'Water', icon: '💧', unit: 'glasses', goal: { type: 'streak', frequency: 'daily', timesPerPeriod: 8 }, blurb: 'Tap a glass each time, eight a day' },
  'gen-sleep': { substrate: 'number', inputMethod: 'value', name: 'Sleep', icon: '😴', unit: 'hrs', scale: 1, slot: 'morning', goal: { type: 'range', min: 7, max: 9 }, blurb: 'Hours of sleep a night, between seven and nine' },
  'gen-mood': { substrate: 'number', inputMethod: 'rating', name: 'Mood', icon: '🙂', rating: { min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] }, blurb: 'Rate each day 1 to 5' },
  'gen-meditate': { substrate: 'number', inputMethod: 'toggle', name: 'Meditation', icon: '🧘', goal: daily, blurb: 'A few quiet minutes a day' },
  'gen-steps': { substrate: 'number', inputMethod: 'value', name: 'Steps', icon: '👟', unit: 'steps', goal: { type: 'reach', aggregation: 'mean', targetValue: 8000 }, blurb: 'Daily step count' },

  // --- fitness ---
  'fit-run': workoutIdea('run', ['distance', 'moving', 'elevation'], { goal: aYear(500, { basis: 'field', key: 'distance' }), blurb: 'Every run with its distance, time and pace' }),
  'fit-ride': workoutIdea('ride', ['distance', 'moving', 'elevation'], { goal: aYear(2000, { basis: 'field', key: 'distance' }), blurb: 'Bike rides with distance, time and speed' }),
  'fit-swim': workoutIdea('swim', ['distance', 'moving'], { goal: weekly(2), blurb: 'Lengths with distance, time and pace' }),
  'fit-walk': workoutIdea('walk', ['distance', 'moving'], { goal: daily, blurb: 'A walk a day, with how far and how long' }),
  'athlete-strength': {
    substrate: 'dataset',
    name: 'Strength log',
    icon: '🏋️',
    fields: [text('exercise', 'Exercise', { required: true }), num('sets', 'Sets'), num('reps', 'Reps'), { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'kg' }],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', dimension: 'mass' }],
    goal: weekly(3),
    blurb: 'Sets, reps and weight per lift, with the volume added up',
  },
  'athlete-workout': { substrate: 'number', inputMethod: 'toggle', name: 'Workout', icon: '💪', goal: weekly(4), blurb: 'Did you train? Four days a week' },
  'athlete-timer': { substrate: 'time', name: 'Training time', icon: '⏱️', categories: ['Strength', 'Cardio', 'Mobility', 'Sport'], goal: aYear(150), blurb: 'Clock each session by type' },
  'fit-stretch': { substrate: 'number', inputMethod: 'toggle', name: 'Stretching', icon: '🤸', goal: daily, blurb: 'Ten minutes on the floor' },
  'athlete-race': { substrate: 'project', name: 'Race training plan', icon: '🏅', milestones: ['Base building', 'Build phase', 'Peak week', 'Taper', 'Race day'], blurb: 'The weeks up to race day' },
  // A plain amount for runs, for New tracker's An amount: a total for the month.
  'athlete-run': { substrate: 'number', inputMethod: 'value', name: 'Distance run', icon: '🏃', dimension: 'distance', unit: 'km', goal: { type: 'reach', aggregation: 'sum', targetValue: 100, period: 'month', scope: 'current' }, blurb: 'Just the kilometres, added up each month' },

  // --- health and body ---
  'health-weight': { substrate: 'number', inputMethod: 'value', name: 'Weight', icon: '⚖️', dimension: 'mass', unit: 'kg', slot: 'morning', blurb: 'A weigh-in, as often as you like' },
  'athlete-rhr': { substrate: 'number', inputMethod: 'value', name: 'Resting heart rate', icon: '❤️', unit: 'bpm', slot: 'morning', blurb: 'How recovered you are' },
  'health-pressure': {
    substrate: 'dataset',
    name: 'Blood pressure',
    icon: '🩺',
    slot: 'morning',
    fields: [num('systolic', 'Systolic', { unit: 'mmHg' }), num('diastolic', 'Diastolic', { unit: 'mmHg' }), num('pulse', 'Pulse', { unit: 'bpm' })],
    blurb: 'Both numbers and your pulse, each reading a row',
  },
  'health-medication': { substrate: 'number', inputMethod: 'toggle', name: 'Medication', icon: '💊', slot: 'morning', goal: daily, blurb: 'Taken today?' },
  'health-vitamins': { substrate: 'number', inputMethod: 'toggle', name: 'Vitamins', icon: '🍊', slot: 'morning', goal: daily, blurb: 'Taken today?' },
  'health-symptoms': {
    substrate: 'dataset',
    name: 'Symptoms',
    icon: '🤒',
    fields: [pick('symptom', 'Symptom', ['Headache', 'Tiredness', 'Nausea', 'Pain', 'Other']), { key: 'severity', label: 'How bad', type: 'rating', min: 1, max: 5 }, text('note', 'Note')],
    blurb: 'What it was and how bad, to show a doctor later',
  },
  'health-energy': { substrate: 'number', inputMethod: 'rating', name: 'Energy', icon: '⚡', rating: { min: 1, max: 5, labels: ['Drained', 'Low', 'Okay', 'Good', 'Full'] }, blurb: 'How much you had in the tank' },
  'health-floss': { substrate: 'number', inputMethod: 'toggle', name: 'Floss', icon: '🦷', goal: daily, blurb: 'Every night' },

  // --- mind ---
  'mind-journal': { substrate: 'list', inputMethod: 'composer', name: 'Journal', icon: '📓', description: 'Whatever is worth writing down today.', blurb: 'A page whenever there is something to say' },
  'mind-gratitude': { substrate: 'list', inputMethod: 'note', name: 'Gratitude', icon: '🙏', goal: daily, blurb: 'One good thing, each day' },
  'mind-dreams': { substrate: 'list', inputMethod: 'composer', name: 'Dream journal', icon: '🌙', slot: 'morning', description: 'What you remember, before it goes.', blurb: 'Written down before it goes' },
  'mind-outside': { substrate: 'number', inputMethod: 'toggle', name: 'Time outside', icon: '🌳', goal: daily, blurb: 'Out of the house, every day' },
  'mind-therapy': { substrate: 'list', inputMethod: 'composer', name: 'Therapy notes', icon: '💭', description: 'What came up, and what to take into the week.', blurb: 'What came up in each session' },

  // --- reading ---
  'reader-books': libraryIdea('books', '📚', 24, 'Every book you finish, kept in Bookhive, two a month'),
  'reader-timer': { substrate: 'time', name: 'Reading time', icon: '⏳', categories: ['Fiction', 'Non-fiction', 'Audiobook', 'Comics'], goal: daily, blurb: 'Time spent reading, by kind' },
  'reader-daily': { substrate: 'number', inputMethod: 'toggle', name: 'Read 20 minutes', icon: '📖', goal: daily, blurb: 'A little every day' },
  'reader-pages': { substrate: 'number', inputMethod: 'value', name: 'Pages read', icon: '📄', unit: 'pages', goal: aYear(10000), blurb: 'Pages, added up over the year' },
  'reader-quotes': { substrate: 'list', inputMethod: 'note', name: 'Quotes', icon: '🔖', blurb: 'Lines worth keeping' },
  'reader-articles': { substrate: 'number', inputMethod: 'counter', name: 'Articles read', icon: '📰', unit: 'articles', blurb: 'Tap one for each long read' },
  'reader-progress': {
    substrate: 'dataset',
    name: 'Reading progress',
    icon: '📑',
    fields: [text('book', 'Book', { required: true }), num('page', 'Current page'), num('total', 'Total pages')],
    rollups: [{ key: 'percent', label: '% complete', expr: 'page / total * 100' }],
    blurb: 'Where you are in each book, as a percentage',
  },
  // A shelf of your own, for New tracker's A form (Books is the one kept in Bookhive).
  'reader-shelf': {
    substrate: 'dataset',
    name: 'Bookshelf',
    icon: '📚',
    fields: [text('title', 'Title', { required: true }), text('author', 'Author'), pick('status', 'Status', ['Reading', 'Finished', 'Did not finish', 'Want to read']), stars(), num('pages', 'Pages')],
    blurb: 'Every book your own way: author, rating and status',
  },

  // --- film and TV ---
  'film-count': libraryIdea('films', '🎬', 52, 'Every film you watch, kept in Popfeed, one a week'),
  'tv-log': {
    substrate: 'dataset',
    name: 'TV shows',
    icon: '📺',
    fields: [text('title', 'Show', { required: true }), pick('status', 'Status', ['Watching', 'Finished', 'Dropped', 'Want to watch']), stars()],
    blurb: 'What you are watching, with its status and rating',
  },
  'film-cinema': { substrate: 'number', inputMethod: 'value', name: 'Cinema trips', icon: '🎟️', unit: 'trips', goal: aYear(12), blurb: 'Once a month on the big screen' },
  'tv-time': { substrate: 'time', name: 'Watching time', icon: '🍿', categories: ['Films', 'Series', 'Sport', 'Video'], blurb: 'Where the evenings go, by kind' },
  // A film log of your own, for New tracker's A form (Films is the one kept in Popfeed).
  'film-log': {
    substrate: 'dataset',
    name: 'Film log',
    icon: '🎞️',
    fields: [text('title', 'Title', { required: true }), stars(), num('year', 'Year'), pick('format', 'Watched on', ['Cinema', 'Streaming', 'Blu-ray / DVD', 'TV'])],
    blurb: 'Every film your own way: rating and where you saw it',
  },

  // --- listening (teal.fm scrobbles) ---
  // On `fm.teal.feed.play`, the collection teal.fm's scrobblers write now
  // (utils/connection.js#KNOWN_SOURCES); an account whose scrobbler still
  // writes only the older `fm.teal.alpha.feed.play` picks that source in
  // From another app instead.
  'music-scrobbles': {
    substrate: 'number', inputMethod: 'value', name: 'Songs played', icon: '🎵', unit: 'plays',
    connection: { collection: 'fm.teal.feed.play', metric: 'count', dateField: 'playedTime' },
    blurb: 'Counts your teal.fm scrobbles each day',
  },
  'music-artists': {
    substrate: 'number', inputMethod: 'value', name: 'New artists', icon: '🎧', unit: 'artists',
    connection: { collection: 'fm.teal.feed.play', metric: 'distinct', field: 'artists.artistName', dateField: 'playedTime' },
    goal: aYear(100, { fromStart: true }),
    blurb: 'Artists you had not played before, counted from teal.fm',
  },
  'music-albums': {
    substrate: 'dataset',
    name: 'Albums heard',
    icon: '💿',
    fields: [text('album', 'Album', { required: true }), text('artist', 'Artist'), stars()],
    goal: aYear(52, { basis: 'count' }),
    blurb: 'A record a week, front to back',
  },
  'music-gigs': {
    substrate: 'dataset',
    name: 'Gigs',
    icon: '🎤',
    fields: [text('artist', 'Artist', { required: true }), text('venue', 'Venue'), stars()],
    goal: aYear(12, { basis: 'count' }),
    blurb: 'Who you saw, where, and how it was',
  },
  'music-podcasts': { substrate: 'number', inputMethod: 'counter', name: 'Podcast episodes', icon: '🎙️', unit: 'episodes', blurb: 'Tap one for each episode' },

  // --- writing ---
  'writer-daily': { substrate: 'number', inputMethod: 'toggle', name: 'Writing', icon: '✍️', goal: daily, blurb: 'Something written, every day' },
  'writer-words': { substrate: 'number', inputMethod: 'value', name: 'Words written', icon: '📝', unit: 'words', goal: aYear(100000), blurb: 'A book’s worth over the year' },
  'writer-timer': { substrate: 'time', name: 'Writing time', icon: '⏱️', categories: ['Drafting', 'Editing', 'Research', 'Admin'], goal: aYear(200), blurb: 'Hours at the desk, by what they went on' },
  'writer-log': { substrate: 'list', inputMethod: 'composer', name: 'Writing log', icon: '📓', description: 'What you worked on, ideas, snags: a page per session.', blurb: 'Notes from every session' },
  'writer-submissions': {
    substrate: 'dataset',
    name: 'Submissions',
    icon: '📮',
    fields: [text('piece', 'Piece', { required: true }), text('to', 'Sent to'), pick('status', 'Status', ['Sent', 'Accepted', 'Declined', 'No reply'])],
    goal: aYear(24, { basis: 'count' }),
    blurb: 'What went where, and what came back',
  },
  'writer-draft': { substrate: 'project', name: 'First draft', icon: '📖', milestones: ['Outline', 'Act I', 'Act II', 'Act III', 'Type "The End"'], blurb: 'From outline to the end' },
  // An average to hold, for New tracker's An amount.
  'writer-wpd': { substrate: 'number', inputMethod: 'value', name: 'Words per day', icon: '📈', unit: 'words', goal: { type: 'reach', aggregation: 'mean', targetValue: 1000 }, blurb: 'Keep your pace up' },

  // --- art and making ---
  'artist-sketch': { substrate: 'number', inputMethod: 'toggle', name: 'Sketching', icon: '✏️', goal: daily, blurb: 'A drawing a day' },
  'artist-timer': { substrate: 'time', name: 'Studio time', icon: '🖌️', categories: ['Drawing', 'Painting', 'Digital', 'Admin'], goal: aYear(200), blurb: 'Hours at the easel, by medium' },
  'artist-pieces': { substrate: 'number', inputMethod: 'value', name: 'Finished pieces', icon: '🖼️', unit: 'pieces', goal: aYear(24), blurb: 'Two finished a month' },
  'artist-sketchbook': { substrate: 'number', inputMethod: 'value', name: 'Sketchbook', icon: '📒', unit: 'pages', goal: { type: 'reach', aggregation: 'sum', targetValue: 100 }, blurb: 'Fill one: 100 pages' },
  'artist-photo': { substrate: 'number', inputMethod: 'toggle', name: 'Photo a day', icon: '📷', goal: daily, blurb: 'One picture worth keeping' },
  'artist-makes': { substrate: 'list', inputMethod: 'composer', name: 'Making log', icon: '🧶', description: 'What you made and how it went, with a photo.', blurb: 'Knitting, wood, clay: what you made, with photos' },
  'artist-series': { substrate: 'project', name: 'Finish a series', icon: '🎨', milestones: ['Concept', 'Studies', 'Piece 1', 'Piece 2', 'Piece 3'], blurb: 'A body of work' },

  // --- playing music ---
  'musician-practice': { substrate: 'number', inputMethod: 'toggle', name: 'Practice', icon: '🎸', goal: daily, blurb: 'Picked it up today?' },
  'musician-timer': { substrate: 'time', name: 'Practice time', icon: '🎹', categories: ['Scales', 'Repertoire', 'Technique', 'Improv'], goal: aYear(150), blurb: 'Time your practice, by focus' },
  'musician-songs': { substrate: 'number', inputMethod: 'value', name: 'Songs learned', icon: '🎵', unit: 'songs', goal: aYear(12), blurb: 'One a month into the set' },
  'musician-shows': { substrate: 'number', inputMethod: 'value', name: 'Shows played', icon: '🎷', unit: 'shows', goal: aYear(6), blurb: 'Out of the practice room' },
  'musician-ep': { substrate: 'project', name: 'Record an EP', icon: '🎚️', milestones: ['Write the songs', 'Demo', 'Track', 'Mix', 'Master'], blurb: 'Studio to release' },
  // Minutes typed in, for New tracker's An amount.
  'musician-minutes': { substrate: 'number', inputMethod: 'value', name: 'Practice minutes', icon: '⏲️', unit: 'min', goal: { type: 'reach', aggregation: 'mean', targetValue: 30 }, blurb: 'Minutes a day' },

  // --- learning ---
  'student-study': { substrate: 'number', inputMethod: 'toggle', name: 'Studying', icon: '📖', goal: daily, blurb: 'Show up daily' },
  'student-timer': { substrate: 'time', name: 'Study time', icon: '⏱️', categories: ['Lectures', 'Reading', 'Problem sets', 'Revision'], goal: { type: 'reach', aggregation: 'sum', targetValue: 10, period: 'week', scope: 'current' }, blurb: 'Ten hours a week, by what they went on' },
  'learn-language': { substrate: 'number', inputMethod: 'toggle', name: 'Language practice', icon: '🗣️', goal: daily, blurb: 'A lesson, a chat or a page' },
  'learn-words': { substrate: 'number', inputMethod: 'value', name: 'New words', icon: '🔤', unit: 'words', goal: aYear(1000), blurb: 'Vocabulary, three a day' },
  'learn-courses': { substrate: 'number', inputMethod: 'value', name: 'Courses finished', icon: '🎓', unit: 'courses', goal: aYear(4), blurb: 'One a season' },
  'engineer-problems': { substrate: 'number', inputMethod: 'value', name: 'Practice problems', icon: '🧩', unit: 'problems', goal: aYear(200), blurb: 'Reps, a few a week' },
  'student-paper': { substrate: 'project', name: 'Term paper', icon: '🧾', milestones: ['Pick a topic', 'Research', 'Outline', 'Draft', 'Final edit'], blurb: 'From topic to turn-in' },
  // Hours typed in, for New tracker's An amount.
  'student-hours': { substrate: 'number', inputMethod: 'value', name: 'Study hours', icon: '🕰️', unit: 'hrs', scale: 1, goal: { type: 'reach', aggregation: 'mean', targetValue: 3 }, blurb: 'Keep a steady pace' },

  // --- work and focus ---
  'engineer-focus-timer': { substrate: 'time', name: 'Focus time', icon: '🎯', categories: ['Deep work', 'Meetings', 'Admin', 'Learning'], goal: { type: 'reach', aggregation: 'sum', targetValue: 20, period: 'week', scope: 'current' }, blurb: 'Where your day actually goes' },
  'engineer-ship': { substrate: 'number', inputMethod: 'toggle', name: 'Ship something', icon: '🚀', goal: daily, blurb: 'One thing out of the door' },
  'engineer-log': { substrate: 'list', inputMethod: 'composer', name: 'Work log', icon: '🛠️', description: 'Decisions, progress and dead ends: a running journal of the work.', blurb: 'A journal of the work' },
  'work-inbox': { substrate: 'number', inputMethod: 'toggle', name: 'Inbox zero', icon: '📥', goal: weekly(5), blurb: 'Cleared by the end of the day' },
  'work-applications': {
    substrate: 'dataset',
    name: 'Job applications',
    icon: '💼',
    fields: [text('company', 'Company', { required: true }), text('role', 'Role'), pick('status', 'Status', ['Applied', 'Interview', 'Offer', 'Declined', 'No reply'])],
    blurb: 'Where you applied and where each one stands',
  },
  'engineer-side': { substrate: 'project', name: 'Side project', icon: '💡', milestones: ['Idea', 'Scope the first version', 'Build it', 'Ship it', 'Tell people'], blurb: 'From an idea to something people can use' },
  // Hours typed in, for New tracker's An amount.
  'engineer-focus': { substrate: 'number', inputMethod: 'value', name: 'Focus hours', icon: '🧠', unit: 'hrs', scale: 1, goal: { type: 'reach', aggregation: 'mean', targetValue: 4 }, blurb: 'Deep-work time a day' },

  // --- money ---
  'money-spending': { substrate: 'number', inputMethod: 'value', name: 'Spending', icon: '💸', scale: 2, blurb: 'What went out today' },
  'money-nospend': { substrate: 'number', inputMethod: 'toggle', name: 'No-spend day', icon: '🪙', goal: weekly(3), blurb: 'Three days a week with the wallet shut' },
  'money-savings': { substrate: 'number', inputMethod: 'value', name: 'Savings', icon: '🏦', scale: 2, goal: aYear(5000), blurb: 'What you put away, added up over the year' },
  'money-subscriptions': {
    substrate: 'dataset',
    name: 'Subscriptions',
    icon: '🔁',
    fields: [text('name', 'Name', { required: true }), num('cost', 'Cost', { scale: 2 }), pick('renews', 'Renews', ['Monthly', 'Yearly'])],
    blurb: 'What you pay for, and when it renews',
  },
  'money-worth': { substrate: 'number', inputMethod: 'value', name: 'Net worth', icon: '📈', blurb: 'One number, once a month' },

  // --- home ---
  'home-tidy': { substrate: 'number', inputMethod: 'toggle', name: 'Tidy up', icon: '🧹', goal: daily, blurb: 'Ten minutes, every day' },
  'home-chores': { substrate: 'list', inputMethod: 'choice', name: 'Chores', icon: '🧽', vocabulary: ['Laundry', 'Dishes', 'Vacuum', 'Bathroom', 'Bins', 'Bedding'], blurb: 'Tap the one you did' },
  'home-plants': { substrate: 'number', inputMethod: 'toggle', name: 'Water the plants', icon: '🪴', goal: weekly(), blurb: 'Once a week' },
  'home-declutter': { substrate: 'number', inputMethod: 'value', name: 'Decluttered', icon: '📦', unit: 'things', goal: aYear(365), blurb: 'One thing out of the house a day' },
  'home-upkeep': { substrate: 'list', inputMethod: 'composer', name: 'Home upkeep', icon: '🔧', description: 'Filters, boilers, gutters: what was done and when.', blurb: 'What was fixed or serviced, and when' },
  'home-room': { substrate: 'project', name: 'Room makeover', icon: '🛋️', milestones: ['Plan and budget', 'Clear the room', 'Paint', 'Furnish', 'Finishing touches'], blurb: 'One room, start to finish' },

  // --- family and friends ---
  'parent-read': { substrate: 'number', inputMethod: 'toggle', name: 'Bedtime story', icon: '📚', goal: daily, blurb: 'Read to the kids' },
  'parent-dinner': { substrate: 'number', inputMethod: 'toggle', name: 'Family dinner', icon: '🍽️', goal: weekly(5), blurb: 'Round one table' },
  'parent-outings': { substrate: 'number', inputMethod: 'value', name: 'Family outings', icon: '🎡', unit: 'outings', goal: aYear(12), blurb: 'One a month' },
  'social-call': { substrate: 'number', inputMethod: 'toggle', name: 'Call a friend', icon: '📞', goal: weekly(), blurb: 'Once a week, properly' },
  'social-letters': { substrate: 'number', inputMethod: 'value', name: 'Letters sent', icon: '✉️', unit: 'letters', goal: aYear(12), blurb: 'One a month, by post' },
  'family-journal': { substrate: 'list', inputMethod: 'composer', name: 'Family journal', icon: '📸', description: 'Firsts, things they said, days out.', blurb: 'Firsts, funny things they said, days out' },
  'parent-party': { substrate: 'project', name: 'Birthday party', icon: '🎉', milestones: ['Guest list', 'Book the venue', 'Order the cake', 'Send invites', 'Decorate'], blurb: 'Party planning' },

  // --- garden ---
  'gardener-log': { substrate: 'list', inputMethod: 'composer', name: 'Garden log', icon: '🌱', description: 'What went in the ground, what came up, what the weather did.', blurb: 'A running record of the garden' },
  'gardener-water': { substrate: 'number', inputMethod: 'toggle', name: 'Water the garden', icon: '🚿', goal: daily, blurb: 'Keep the beds watered' },
  'gardener-harvest': { substrate: 'number', inputMethod: 'value', name: 'Harvest', icon: '🥕', dimension: 'mass', unit: 'kg', goal: aYear(50), blurb: 'Weigh what you pick' },
  'gardener-seedlings': { substrate: 'number', inputMethod: 'value', name: 'Seedlings planted', icon: '🌿', unit: 'seedlings', goal: aYear(50), blurb: 'Count as you go' },
  'gardener-timer': { substrate: 'time', name: 'Garden time', icon: '🌻', categories: ['Planting', 'Weeding', 'Watering', 'Harvest'], blurb: 'Hours outside, by job' },
  'gardener-beds': { substrate: 'project', name: 'Build raised beds', icon: '🪵', milestones: ['Design the layout', 'Buy lumber', 'Assemble frames', 'Fill with soil', 'Plant them out'], blurb: 'A one-time build' },

  // --- farm and land ---
  'farmer-chores': { substrate: 'number', inputMethod: 'toggle', name: 'Livestock check', icon: '🐄', goal: daily, blurb: 'Daily rounds done' },
  'farmer-rain': { substrate: 'number', inputMethod: 'value', name: 'Rainfall', icon: '🌧️', dimension: 'length', unit: 'mm', blurb: 'Log the gauge daily' },
  'farmer-harvest': { substrate: 'number', inputMethod: 'value', name: 'Crop yield', icon: '🧺', dimension: 'mass', unit: 'kg', goal: aYear(500), blurb: 'Weigh in each haul' },
  'farmer-eggs': { substrate: 'number', inputMethod: 'counter', name: 'Eggs', icon: '🥚', unit: 'eggs', blurb: 'Tap one for each you collect' },
  'farmer-notes': { substrate: 'list', inputMethod: 'composer', name: 'Field notes', icon: '🚜', description: 'Fields, stock, weather and what was done.', blurb: 'Fields, stock and weather, day by day' },
  'farmer-planting': { substrate: 'project', name: 'Spring planting', icon: '🌾', milestones: ['Prep the soil', 'Order seed', 'Plant the field', 'First irrigation', 'First sprouts'], blurb: 'The season’s start, step by step' },

  // --- kitchen ---
  'cook-home': { substrate: 'number', inputMethod: 'toggle', name: 'Cook at home', icon: '🍳', goal: weekly(5), blurb: 'Five nights a week' },
  'cook-recipes': { substrate: 'number', inputMethod: 'value', name: 'New recipes', icon: '🥘', unit: 'recipes', goal: aYear(24), blurb: 'Two a month' },
  'cook-veg': { substrate: 'number', inputMethod: 'counter', name: 'Fruit and veg', icon: '🥦', unit: 'portions', goal: { type: 'streak', frequency: 'daily', timesPerPeriod: 5 }, blurb: 'Five a day' },
  'cook-prep': { substrate: 'number', inputMethod: 'toggle', name: 'Meal prep', icon: '🥗', goal: weekly(), blurb: 'The week’s lunches, sorted' },
  'cook-bakes': {
    substrate: 'dataset',
    name: 'Bakes',
    icon: '🍞',
    fields: [text('bake', 'What', { required: true }), stars(), text('note', 'Next time')],
    blurb: 'What came out of the oven, and what to change',
  },
  'cook-grocery': { substrate: 'number', inputMethod: 'value', name: 'Grocery spend', icon: '🧾', scale: 2, blurb: 'Watch the budget' },
  'cook-preserve': { substrate: 'project', name: 'Preserve the harvest', icon: '🫙', milestones: ['Plan', 'Buy jars', 'Can tomatoes', 'Make jam', 'Label and store'], blurb: 'Put food up' },

  // --- food and drink ---
  'coffee-cups': { substrate: 'number', inputMethod: 'counter', name: 'Coffee', icon: '☕', unit: 'cups', blurb: 'Tap a cup each time' },
  // "Coffee" is the count of cups above; an idea's name is its own (check-presets).
  'coffee-brews': libraryIdea('coffee', '☕', null, 'Brews with their beans, recipe and rating, kept in Arabica', 'Coffee brews'),
  'coffee-log': {
    substrate: 'dataset',
    name: 'Coffee log',
    icon: '☕',
    fields: [pick('drink', 'Drink', ['Espresso', 'Latte', 'Cappuccino', 'Pour-over', 'Cold brew', 'Drip', 'Americano']), text('origin', 'Beans / origin'), stars()],
    blurb: 'What you brewed and how it tasted',
  },
  'wine-journal': {
    substrate: 'dataset',
    name: 'Wine journal',
    icon: '🍷',
    fields: [text('wine', 'Wine', { required: true }), pick('kind', 'Type', ['Red', 'White', 'Rosé', 'Sparkling', 'Dessert', 'Fortified']), text('region', 'Region'), stars()],
    blurb: 'Bottles tasted, with their type, region and rating',
  },
  'taste-restaurants': {
    substrate: 'dataset',
    name: 'Restaurants',
    icon: '🍴',
    fields: [text('place', 'Place', { required: true }), text('dish', 'What you had'), stars()],
    blurb: 'Where you ate and whether to go back',
  },
  'taste-new': { substrate: 'number', inputMethod: 'value', name: 'New foods tried', icon: '🍜', unit: 'foods', goal: aYear(24), blurb: 'Two a month you had never had' },

  // --- outdoors ---
  'fit-hike': workoutIdea('hike', ['distance', 'moving', 'elevation'], { goal: aYear(12, { basis: 'count' }), blurb: 'A hike a month, with distance, time and climbing' }),
  'out-nights': { substrate: 'number', inputMethod: 'value', name: 'Nights outdoors', icon: '⛺', unit: 'nights', goal: aYear(12), blurb: 'Under canvas or the stars' },
  'out-birds': { substrate: 'list', inputMethod: 'note', name: 'Birds seen', icon: '🐦', goal: aYear(100), blurb: 'A note for each new species' },
  'out-places': {
    substrate: 'dataset',
    name: 'Places visited',
    icon: '🗺️',
    fields: [text('place', 'Place', { required: true }), text('country', 'Country'), stars()],
    blurb: 'Towns, parks and countries, with a rating',
  },
  'out-trip': { substrate: 'project', name: 'Plan a trip', icon: '✈️', milestones: ['Pick the dates', 'Book travel', 'Book somewhere to stay', 'Plan the days', 'Pack'], blurb: 'From dates to a packed bag' },

  // --- pets ---
  'pets-walk': workoutIdea('walk', ['distance', 'moving'], { name: 'Dog walks', icon: '🐕', goal: daily, blurb: 'Every walk, with how far and how long' }),
  'pets-feed': { substrate: 'number', inputMethod: 'counter', name: 'Pet meals', icon: '🥣', unit: 'meals', goal: { type: 'streak', frequency: 'daily', timesPerPeriod: 2 }, blurb: 'So nobody feeds the cat twice' },
  'pets-training': { substrate: 'number', inputMethod: 'toggle', name: 'Dog training', icon: '🦴', goal: daily, blurb: 'Five minutes of practice' },
  'pets-vet': { substrate: 'list', inputMethod: 'composer', name: 'Vet visits', icon: '🐾', description: 'Jabs, check-ups and what the vet said.', blurb: 'Jabs, check-ups and what the vet said' },

  // --- games ---
  'games-score': {
    substrate: 'game',
    name: 'Game night',
    icon: '🎲',
    format: 'versus',
    roundFields: [num('score', 'Score')],
    scoring: { key: 'score', aggregation: 'sum', direction: 'high' },
    resultMode: 'derived',
    blurb: 'Scores for board and card games, and who won',
  },
  'games-darts': {
    substrate: 'game',
    name: 'Darts',
    icon: '🎯',
    format: 'versus',
    entryMode: 'cricket',
    roundFields: [...CRICKET_TARGETS.map((n) => num(`n${n}`, String(n))), num('bull', 'Bull')],
    resultMode: 'derived',
    blurb: 'Cricket: close 15 to 20 and the bull',
  },
  'games-tennis': {
    substrate: 'game',
    name: 'Tennis',
    icon: '🎾',
    format: 'versus',
    roundFields: [num('games', 'Games')],
    scoring: { key: 'games', aggregation: 'sum', direction: 'high' },
    resultMode: 'derived',
    goal: weekly(),
    blurb: 'Games won each set, and your record against each opponent',
  },
  'games-golf': {
    substrate: 'game',
    name: 'Golf',
    icon: '⛳',
    format: 'solo',
    roundFields: [num('hole', 'Hole'), num('strokes', 'Strokes'), num('par', 'Par')],
    rollups: [{ key: 'vspar', label: 'vs Par', expr: 'strokes - par' }],
    scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' },
    resultMode: 'none',
    goal: aYear(12),
    blurb: 'Strokes against par, hole by hole',
  },
  'games-backlog': {
    substrate: 'dataset',
    name: 'Games played',
    icon: '🎮',
    fields: [text('title', 'Title', { required: true }), pick('platform', 'Platform', ['PC', 'PlayStation', 'Xbox', 'Switch', 'Mobile', 'Board game']), pick('status', 'Status', ['Playing', 'Beaten', 'Completed', 'Dropped', 'Backlog']), stars()],
    blurb: 'Your backlog, with its platform, status and rating',
  },
  'games-playtime': { substrate: 'time', name: 'Play time', icon: '🕹️', categories: ['Solo', 'Co-op', 'Multiplayer'], blurb: 'Time spent gaming, by mode' },
  'games-puzzle': { substrate: 'number', inputMethod: 'toggle', name: 'Daily puzzle', icon: '🧩', goal: daily, blurb: 'The crossword, the word game, the sudoku' },
  'games-chess': { substrate: 'number', inputMethod: 'value', name: 'Chess rating', icon: '♟️', unit: 'Elo', blurb: 'Where your rating stands' },

  // --- online: they count themselves ---
  'online-posts': bluesky('Bluesky posts', '🦋', 'posts', { collection: 'app.bsky.feed.post', metric: 'count' }, 'Counts what you post, replies included'),
  'online-followers': bluesky(
    'New followers', '🎉', 'followers',
    { collection: 'app.bsky.graph.follow', linkPath: '.subject', metric: 'distinct', field: 'did' },
    'Counts the people who follow you on Bluesky',
    { goal: aYear(100, { fromStart: true }) },
  ),
  'online-mentions': bluesky(
    'Mentions', '📣', 'mentions',
    { collection: 'app.bsky.feed.post', linkPath: MENTIONS.linkPath, metric: 'count' },
    'Counts the Bluesky posts that mention you',
  ),
  'online-photos': bluesky(
    'Photos posted', '📷', 'posts',
    { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.images' }] },
    'Counts your Bluesky posts with a picture',
    { goal: aYear(100, { fromStart: true }) },
  ),
  'online-links': bluesky(
    'Links shared', '🔗', 'posts',
    { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }] },
    'Counts your Bluesky posts with a link card',
  ),
  'online-replies': bluesky('Replies', '💬', 'replies', { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ path: 'reply', op: 'exists' }] }, 'Counts your Bluesky replies'),
  'online-likes': bluesky('Likes given', '💙', 'likes', { collection: 'app.bsky.feed.like', metric: 'count' }, 'Counts the posts you like on Bluesky'),
  'online-follows': bluesky('New follows', '👥', 'follows', { collection: 'app.bsky.graph.follow', metric: 'count' }, 'Counts the accounts you follow on Bluesky'),

  // --- cutting back: limits ---
  'less-alcohol': { substrate: 'number', inputMethod: 'counter', name: 'Alcohol', icon: '🍺', unit: 'drinks', goal: { type: 'limit', targetValue: 7, frequency: 'weekly' }, blurb: 'A drink at a time, against a limit for the week' },
  'less-screen': { substrate: 'time', name: 'Screen time', icon: '📱', categories: ['Social', 'Video', 'Games'], goal: { type: 'limit', targetValue: 2, frequency: 'daily' }, blurb: 'Clock it, against a limit for the day' },
  'less-smoking': { substrate: 'number', inputMethod: 'counter', name: 'Cigarettes', icon: '🚬', unit: 'cigarettes', goal: { type: 'limit', targetValue: 0, frequency: 'daily' }, blurb: 'Days without one, counted' },
  'less-takeaway': { substrate: 'number', inputMethod: 'counter', name: 'Takeaways', icon: '🥡', unit: 'orders', goal: { type: 'limit', targetValue: 2, frequency: 'weekly' }, blurb: 'Orders in, against a limit for the week' },
  'less-sweets': { substrate: 'number', inputMethod: 'counter', name: 'Sweets', icon: '🍬', unit: 'treats', goal: { type: 'limit', targetValue: 3, frequency: 'weekly' }, blurb: 'Treats, against a limit for the week' },
  'less-phone': { substrate: 'number', inputMethod: 'toggle', name: 'Phone-free evening', icon: '📵', goal: weekly(5), blurb: 'Phone away after dinner' },

  // --- personal care ---
  // Someone asked for these on the feedback board (2027-01-02). A shower has no
  // goal: how often is its owner's to say.
  'care-teeth': { substrate: 'number', inputMethod: 'counter', name: 'Brush teeth', icon: '🪥', goal: { type: 'streak', frequency: 'daily', timesPerPeriod: 2 }, blurb: 'Morning and night' },
  'care-shower': { substrate: 'number', inputMethod: 'toggle', name: 'Shower', icon: '🚿', blurb: 'A bath counts too' },
  'care-hair': { substrate: 'number', inputMethod: 'toggle', name: 'Brush hair', icon: '🪮', goal: daily, blurb: 'Once a day' },
  'care-wash': { substrate: 'number', inputMethod: 'toggle', name: 'Wash hair', icon: '🧼', goal: weekly(2), blurb: 'So you know when you last did' },
  'care-skin': { substrate: 'list', inputMethod: 'choice', name: 'Skincare', icon: '🧴', vocabulary: ['Cleanser', 'Moisturiser', 'Sunscreen', 'Mask', 'Other'], blurb: 'Pick what you put on, morning or night' },
  'care-nails': { substrate: 'number', inputMethod: 'toggle', name: 'Cut nails', icon: '💅', goal: { type: 'streak', frequency: 'monthly', timesPerPeriod: 2 }, blurb: 'Fingers and toes, twice a month' },
  'care-haircut': { substrate: 'list', inputMethod: 'composer', name: 'Haircuts', icon: '💇', description: 'Where you went, who cut it and what you asked for.', blurb: 'What you asked for, ready for next time' },

  // --- workouts (D-28, P8.7): Running, Cycling, Swimming, Walking, Hiking, Rowing ---
  ...WORKOUT_PRESETS,

  // --- the Cycling area's (D-27, P8.7) ---
  'cycling-maintenance': {
    substrate: 'list',
    inputMethod: 'composer',
    name: 'Bike maintenance',
    icon: '🚲',
    color: 'kraft',
    description: 'Chains, tyres, brakes: what you did to the bike and when.',
    blurb: 'Every repair and service',
  },
}

// ---- groups ----
// Ordered; each names preset ids (its own and shared ones). The order of ids
// is the order they are offered in, and the first `starter` of them are the
// ones New area ticks when the group is made an area (constants/areaTemplates.js):
// a few to begin with, never the whole list. The export keeps its first name,
// PERSONAS, from when these were kinds of people (Athlete, Writer): the ids
// that were are kept, since area templates and tests are keyed by them.
export const PERSONAS = [
  { id: 'athlete', label: 'Fitness', emoji: '🏃', blurb: 'Runs, rides, lifts and training', starter: 4, presetIds: ['fit-run', 'athlete-strength', 'athlete-timer', 'gen-steps', 'fit-ride', 'fit-swim', 'fit-walk', 'athlete-workout', 'fit-stretch', 'athlete-race'] },
  { id: 'health', label: 'Health and body', emoji: '🩺', blurb: 'Sleep, water, weight and how you feel', starter: 4, presetIds: ['gen-sleep', 'gen-water', 'health-weight', 'health-energy', 'athlete-rhr', 'health-pressure', 'health-medication', 'health-vitamins', 'health-symptoms', 'health-floss'] },
  { id: 'care', label: 'Personal care', emoji: '🧼', blurb: 'Teeth, skin, hair and nails', starter: 3, presetIds: ['care-teeth', 'care-shower', 'health-floss', 'care-hair', 'care-wash', 'care-skin', 'care-nails', 'care-haircut'] },
  { id: 'mind', label: 'Mind', emoji: '🧘', blurb: 'Mood, calm and a place to think', starter: 3, presetIds: ['gen-mood', 'gen-meditate', 'mind-journal', 'mind-gratitude', 'mind-dreams', 'mind-outside', 'mind-therapy'] },
  { id: 'reader', label: 'Reading', emoji: '📖', blurb: 'Books, pages and time with them', starter: 3, presetIds: ['reader-books', 'reader-timer', 'reader-quotes', 'reader-daily', 'reader-pages', 'reader-articles', 'reader-progress'] },
  { id: 'cinephile', label: 'Film and TV', emoji: '🎬', blurb: 'Films, series and the big screen', starter: 2, presetIds: ['film-count', 'tv-log', 'film-cinema', 'tv-time'] },
  { id: 'musiclover', label: 'Listening', emoji: '🎧', blurb: 'Plays, albums and gigs', starter: 3, presetIds: ['music-scrobbles', 'music-artists', 'music-albums', 'music-gigs', 'music-podcasts'] },
  { id: 'writer', label: 'Writing', emoji: '✍️', blurb: 'Words, hours and drafts', starter: 3, presetIds: ['writer-daily', 'writer-words', 'writer-timer', 'writer-log', 'writer-submissions', 'writer-draft'] },
  { id: 'artist', label: 'Art and making', emoji: '🎨', blurb: 'Practice and finished work', starter: 3, presetIds: ['artist-sketch', 'artist-timer', 'artist-pieces', 'artist-sketchbook', 'artist-photo', 'artist-makes', 'artist-series'] },
  { id: 'musician', label: 'Playing music', emoji: '🎸', blurb: 'Practice, songs and shows', starter: 3, presetIds: ['musician-practice', 'musician-timer', 'musician-songs', 'musician-shows', 'musician-ep'] },
  { id: 'student', label: 'Learning', emoji: '📚', blurb: 'Study, languages and courses', starter: 2, presetIds: ['student-study', 'student-timer', 'learn-language', 'learn-words', 'learn-courses', 'engineer-problems', 'student-paper'] },
  { id: 'engineer', label: 'Work and focus', emoji: '🎯', blurb: 'Deep work and what shipped', starter: 3, presetIds: ['engineer-focus-timer', 'engineer-ship', 'engineer-log', 'work-inbox', 'work-applications', 'engineer-side'] },
  { id: 'money', label: 'Money', emoji: '💸', blurb: 'Spending, saving and what renews', starter: 3, presetIds: ['money-spending', 'money-nospend', 'money-savings', 'money-subscriptions', 'money-worth'] },
  { id: 'home', label: 'Home', emoji: '🏠', blurb: 'Chores, plants and upkeep', starter: 3, presetIds: ['home-tidy', 'home-chores', 'home-plants', 'home-declutter', 'home-upkeep', 'home-room'] },
  { id: 'parent', label: 'Family and friends', emoji: '👪', blurb: 'Time with your people', starter: 3, presetIds: ['parent-read', 'parent-dinner', 'parent-outings', 'social-call', 'social-letters', 'family-journal', 'parent-party'] },
  { id: 'gardener', label: 'Garden', emoji: '🪴', blurb: 'Beds, seedlings and harvest', starter: 3, presetIds: ['gardener-log', 'gardener-water', 'gardener-harvest', 'gardener-seedlings', 'gardener-timer', 'gardener-beds'] },
  { id: 'farmer', label: 'Farm and land', emoji: '🌾', blurb: 'Land, animals and seasons', starter: 3, presetIds: ['farmer-chores', 'farmer-rain', 'farmer-harvest', 'farmer-eggs', 'farmer-notes', 'farmer-planting'] },
  { id: 'cook', label: 'Kitchen', emoji: '🍳', blurb: 'Home cooking and the food bill', starter: 3, presetIds: ['cook-home', 'cook-recipes', 'cook-veg', 'cook-prep', 'cook-bakes', 'cook-grocery', 'cook-preserve'] },
  { id: 'taster', label: 'Food and drink', emoji: '🍷', blurb: 'Coffee, wine and eating out', starter: 3, presetIds: ['coffee-cups', 'coffee-log', 'wine-journal', 'taste-restaurants', 'taste-new', 'coffee-brews'] },
  { id: 'outdoors', label: 'Outdoors', emoji: '⛰️', blurb: 'Hikes, nights out and trips', starter: 3, presetIds: ['fit-hike', 'out-nights', 'out-birds', 'out-places', 'out-trip', 'mind-outside'] },
  { id: 'pets', label: 'Pets', emoji: '🐾', blurb: 'Walks, meals and the vet', starter: 3, presetIds: ['pets-walk', 'pets-feed', 'pets-vet', 'pets-training'] },
  { id: 'gamer', label: 'Games', emoji: '🎮', blurb: 'Scorecards, play time and a backlog', starter: 3, presetIds: ['games-score', 'games-backlog', 'games-playtime', 'games-darts', 'games-tennis', 'games-golf', 'games-puzzle', 'games-chess'] },
  { id: 'online', label: 'Online', emoji: '🦋', blurb: 'Trackers that count themselves', starter: 3, presetIds: ['online-posts', 'online-photos', 'online-likes', 'online-followers', 'online-mentions', 'online-links', 'online-replies', 'online-follows', 'music-scrobbles'] },
  { id: 'less', label: 'Cutting back', emoji: '📉', blurb: 'Limits, and days without', starter: 3, presetIds: ['less-alcohol', 'less-screen', 'less-sweets', 'less-takeaway', 'less-smoking', 'less-phone', 'money-nospend'] },
]

export function getPersona(id) {
  return PERSONAS.find((p) => p.id === id) || null
}

// A small set for someone who isn't sure yet.
export const ESSENTIALS = {
  id: 'essentials',
  label: 'Essentials',
  emoji: '✨',
  blurb: 'A simple starter set',
  presetIds: ['gen-water', 'gen-sleep', 'gen-mood', 'gen-meditate', 'gen-steps'],
}

// ---- labels ----------------------------------------------------------------
// A seeded tracker carries a label like any other (spec §3.3): they cycle
// through the six within each group, so a group's set reads as a set and no
// board comes out all grey. The first group that names a shared preset gives
// it its label, so the same tracker is the same colour however it was
// picked; one in no group takes its place in the catalogue.
const PRESET_COLOR = (() => {
  const out = {}
  for (const group of [...PERSONAS, ESSENTIALS]) {
    ;(group.presetIds || []).forEach((id, i) => {
      if (!out[id]) out[id] = LABEL_IDS[i % LABEL_IDS.length]
    })
  }
  Object.keys(RAW_PRESETS).forEach((id, i) => {
    if (!out[id]) out[id] = LABEL_IDS[i % LABEL_IDS.length]
  })
  return out
})()

// Freeze each preset with its own id and its label baked in.
export const PRESETS = Object.fromEntries(
  Object.entries(RAW_PRESETS).map(([id, p]) => [id, { id, color: PRESET_COLOR[id] || '', ...p }]),
)

export function getPreset(id) {
  return PRESETS[id] || null
}

// The presets New tracker offers as ideas (trackerForm.js#searchIdeas by a
// typed word, ideasForKind under the kind picked), in the catalogue's order:
// every one but the six workouts New tracker's sport step stands for (the
// workouts among the ideas, `fit-run` and the rest, are found instead) and
// the Cycling area's own.
const OFF_SEARCH = new Set([...Object.keys(WORKOUT_PRESETS), 'cycling-maintenance'])
export const SEARCH_PRESETS = Object.freeze(Object.values(PRESETS).filter((p) => !OFF_SEARCH.has(p.id)))

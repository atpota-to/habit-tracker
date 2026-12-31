// Persona-based starter trackers for onboarding.
//
// A new user picks one or more personas; we recommend a small set of ready-made
// trackers per persona that they can add individually or as a group (folder).
// Presets are referenced by id, so a preset shared across personas (e.g. Sleep,
// Water, Mood) is defined once and collapses to a single tracker when several
// matching personas are selected (see trackerStore.seedOnboarding).
//
// Each preset carries REAL (unscaled) numbers; buildPresetFields() converts them
// to the scaled-integer record shape createTracker() expects, mirroring
// CreateTrackerSheet.buildFields so seeded trackers behave exactly like
// hand-made ones. Numbers stay unscaled here so tweaking a preset's `scale`
// never corrupts its values.
//
// Framework recut: a tracker is now substrate · inputMethod · optional goal.
//   - number  → toggle | counter | value | rating  (+ streak/reach/… goal)
//              (+ optional `connection` for auto-tracking off another collection)
//   - time    → clock (start/stop sessions bucketed into `categories`)
//   - list    → note | composer | choice
//   - dataset → form (fields[] + rollups[])
//   - game    → scorecard (roundFields[] + scoring)
//   - project → milestones[]
//
// Dataset/game field & rollup rows are written in their FINAL serialized shape
// (matching StructuredFieldBuilder.serializeFields): text/toggle carry no config,
// number/duration carry unit+scale, rating carries flat min/max/labels, choice
// carries vocabulary. buildPresetFields spreads them through unchanged.
//
// Units (D-24, D-25): a preset that measures a physical quantity (an amount,
// a form's number column, the rollup over it) names its `dimension` and
// writes its figures (targets, quick picks) as REAL numbers in `unit`, its
// METRIC unit, with no `scale`. buildPresetFields (and trackerDraft's
// draftFromPreset, through `presetPickedUnit` and `presetBaseStored`, one
// rule for both) picks the owner's unit (the metric unit on metric, its
// counterpart on imperial), writes `units.measureFields`, and converts the
// figures to the dimension's base unit at its scale. Names, labels and the
// blurb stay as written (D-25). Hours, minutes, words, steps, bpm and money
// are not measures: they keep a free-text unit.
//
// Workouts (D-28, P8.5, P8.7): a workout preset (`workout-run` …
// `workout-row`) is a dataset with `entryMode: 'workout'` and a `sport`, its
// columns the sport's default workout columns (utils/workout.js, in this
// file's preset shape: a measured column names its dimension and no unit, so
// its owner never gets a pin) and its `metrics` the sport's defaults
// (workout.defaultMetrics, already as trackerMetrics.cleanMetrics writes
// them). No goal: a weekly distance goal needs a period a preset's goal
// can't carry (New tracker's Goal step suggests one). In no persona, so first
// run never offers them; New tracker's sport step and the Running and
// Cycling areas (constants/areaTemplates.js) use them.

import { toStored } from '../utils/scale.js'
import { dayKey, dayStamp } from '../utils/dates.js'
import { generateRkey } from '../utils/tid.js'
import { cleanConnection } from '../utils/connection.js'
import { LABEL_IDS } from '../utils/labels.js'
import { DIMENSIONS, isDimension, isUnitOf, measureFields, toBase, viewerSystem } from '../utils/units.js'
import { SPORT_IDS, defaultMetrics, getSport, workoutColumns } from '../utils/workout.js'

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
const isoNow = () => new Date().toISOString()
// A day `days` from today as a day stamp (noon UTC of the local day, D-30).
const dayInDays = (days) => dayStamp(dayKey(new Date(Date.now() + days * 86400000)))

// Build the embedded #goal object from a preset's (unscaled) goal descriptor.
// targetValue is scaled into the record's units via toStored (using `scale`);
// count/rollup-count targets are plain integers. A deadline and the plan's
// start are day stamps, FULL ISO datetimes (never a bare YYYY-MM-DD), per
// the datetime-writer contract.
// `toBaseReal` turns a measuring preset's metric figure into its base unit
// first (identity for everything else).
function buildGoal(g, scale = 0, toBaseReal = (x) => x) {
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
    if (g.targetValue != null) {
      // count-based reach (list rows / dataset row-count) is a plain integer;
      // value/field/rollup targets are scaled into the bound units.
      goal.targetValue = basis === 'count' ? Math.round(g.targetValue) : toStored(toBaseReal(g.targetValue), scale)
    }
    // A total over a period ("100 km this month") is that period's; one due
    // in so many days is a plan from today to then (D-30).
    if (g.period) goal.period = g.period
    if (g.scope) goal.scope = g.scope
    if (g.dueInDays) {
      goal.deadline = dayInDays(g.dueInDays)
      goal.startDate = dayInDays(0)
    }
    return goal
  }

  return undefined
}

// A preset -> a clean field set ready for createTracker(substrate, fields).
// createTracker() supplies $type, visibility (the account's default) and the
// timestamps, so we only return the per-substrate configuration.
export function buildPresetFields(p, { system = viewerSystem() } = {}) {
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
    const goal = buildGoal(p.goal, dim.scale, (x) => toBase(x, metric))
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
      if (conn) fields.connection = { ...conn, connectedAt: isoNow() }
    }
    // rating targets are plain integers on the rating scale (scale 0).
    const goal = buildGoal(p.goal, p.inputMethod === 'rating' ? 0 : s)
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
    // time goals: streak (play on cadence) or reach on summed daily seconds.
    const goal = buildGoal(p.goal, 0)
    if (goal) fields.goal = goal
    return fields
  }

  if (p.substrate === 'list') {
    const fields = { ...base, inputMethod: p.inputMethod || 'composer' }
    if (p.description) fields.description = p.description
    if (Array.isArray(p.vocabulary) && p.vocabulary.length) fields.vocabulary = p.vocabulary
    // A list goal is only meaningful as streak or reach(basis:count).
    const goal = buildGoal(p.goal, 0)
    if (goal) {
      if (goal.type === 'reach') goal.basis = 'count'
      fields.goal = goal
    }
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
      goal = buildGoal(g, DIMENSIONS[col.dimension].scale, (x) => toBase(x, unit))
    } else if (rdim) {
      const unit = isUnitOf(g.unit, rdim) ? g.unit : DIMENSIONS[rdim].metric
      goal = buildGoal(g, 0, (x) => toBase(x, unit))
    } else goal = buildGoal(g, clampScale(g?.scale))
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
    const goal = buildGoal(p.goal, 0)
    if (goal) {
      if (goal.type === 'reach') goal.basis = 'count'
      fields.goal = goal
    }
    return fields
  }

  // project
  return {
    ...base,
    milestones: (p.milestones || []).map((title, i) => ({ id: generateRkey(), title, order: i })),
    startDate: isoNow(),
  }
}

// A workout preset's columns: the sport's default columns in this file's
// preset shape (a measured column's dimension, never its base unit, which
// presetPickedUnit would read as a pinned "m").
function workoutPresetColumns(sport) {
  return workoutColumns(sport).map((f) => {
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
// Shared "essentials" (gen-*) are referenced by multiple personas so selecting,
// say, athlete + parent + student yields one Sleep tracker, not three.
//
// substrate + inputMethod set the data shape; `goal` (unscaled) is optional and
// scaled at build time. Habits are number/toggle + a streak; measurable targets
// are number/value + reach(sum|latest); averages are number/value + reach(mean);
// a multi-per-day habit is number/counter + streak(timesPerPeriod); mood is
// number/rating; journals are list/composer; the strength log is a dataset/form.
const RAW_PRESETS = {
  // --- shared essentials ---
  'gen-water': { substrate: 'number', inputMethod: 'counter', name: 'Water', icon: '💧', unit: 'glasses', goal: { type: 'streak', frequency: 'daily', timesPerPeriod: 8 }, blurb: 'Tap a glass each time; aim for 8 a day' },
  'gen-sleep': { substrate: 'number', inputMethod: 'value', name: 'Sleep', icon: '😴', unit: 'hrs', scale: 1, goal: { type: 'reach', aggregation: 'mean', targetValue: 8 }, blurb: 'Hours of sleep a night' },
  'gen-mood': { substrate: 'number', inputMethod: 'rating', name: 'Mood', icon: '🙂', rating: { min: 1, max: 5, labels: ['awful', 'bad', 'ok', 'good', 'great'] }, goal: { type: 'reach', aggregation: 'mean', direction: 'increase', targetValue: 4 }, blurb: 'Rate each day 1 to 5' },
  'gen-meditate': { substrate: 'number', inputMethod: 'toggle', name: 'Meditate', icon: '🧘', goal: { type: 'streak', frequency: 'daily' }, blurb: 'A few mindful minutes daily' },
  'gen-steps': { substrate: 'number', inputMethod: 'value', name: 'Steps', icon: '👟', unit: 'steps', goal: { type: 'reach', aggregation: 'mean', targetValue: 8000 }, blurb: 'Daily step count' },

  // --- farmer ---
  'farmer-chores': { substrate: 'number', inputMethod: 'toggle', name: 'Morning livestock check', icon: '🐄', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Daily rounds done' },
  'farmer-harvest': { substrate: 'number', inputMethod: 'value', name: 'Harvest 500 kg', icon: '🧺', dimension: 'mass', unit: 'kg', goal: { type: 'reach', aggregation: 'sum', targetValue: 500 }, blurb: 'Weigh in each haul' },
  'farmer-rain': { substrate: 'number', inputMethod: 'value', name: 'Rainfall', icon: '🌧️', dimension: 'length', unit: 'mm', blurb: 'Log the gauge daily' },
  'farmer-planting': { substrate: 'project', name: 'Spring planting', icon: '🌱', milestones: ['Prep the soil', 'Order seed', 'Plant the field', 'First irrigation', 'First sprouts'], blurb: 'Season kickoff checklist' },

  // --- gardener ---
  'gardener-log': { substrate: 'list', inputMethod: 'composer', name: 'Garden log', icon: '🌱', description: 'What went in the ground, what came up, what the weather did.', blurb: 'A running record of the garden' },
  'gardener-water': { substrate: 'number', inputMethod: 'toggle', name: 'Water the garden', icon: '🚿', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Keep the beds watered' },
  'gardener-seedlings': { substrate: 'number', inputMethod: 'value', name: 'Plant 50 seedlings', icon: '🌿', unit: 'seedlings', goal: { type: 'reach', aggregation: 'sum', targetValue: 50 }, blurb: 'Count as you go' },
  'gardener-harvest': { substrate: 'number', inputMethod: 'value', name: 'Daily harvest', icon: '🥕', dimension: 'mass', unit: 'kg', blurb: 'Weigh what you pick' },
  'gardener-beds': { substrate: 'project', name: 'Build raised beds', icon: '🪵', milestones: ['Design the layout', 'Buy lumber', 'Assemble frames', 'Fill with soil', 'Plant them out'], blurb: 'One-time build' },

  // --- writer ---
  'writer-log': { substrate: 'list', inputMethod: 'composer', name: 'Writing log', icon: '📓', description: 'What you worked on, ideas, snags: a page per session.', blurb: 'Notes from every session' },
  'writer-daily': { substrate: 'number', inputMethod: 'toggle', name: 'Write every day', icon: '✍️', goal: { type: 'streak', frequency: 'daily' }, blurb: "Don't break the chain" },
  'writer-words': { substrate: 'number', inputMethod: 'value', name: 'Write 50,000 words', icon: '📝', unit: 'words', goal: { type: 'reach', aggregation: 'sum', targetValue: 50000 }, blurb: 'Novel-length goal' },
  'writer-wpd': { substrate: 'number', inputMethod: 'value', name: 'Words per day', icon: '📈', unit: 'words', goal: { type: 'reach', aggregation: 'mean', targetValue: 1000 }, blurb: 'Keep your pace up' },
  'writer-draft': { substrate: 'project', name: 'Finish the first draft', icon: '📖', milestones: ['Outline', 'Act I', 'Act II', 'Act III', 'Type "The End"'], blurb: 'Draft milestones' },

  // --- artist ---
  'artist-sketch': { substrate: 'number', inputMethod: 'toggle', name: 'Sketch daily', icon: '✏️', goal: { type: 'streak', frequency: 'daily' }, blurb: 'A drawing a day' },
  'artist-sketchbook': { substrate: 'number', inputMethod: 'value', name: 'Fill a sketchbook', icon: '📓', unit: 'pages', goal: { type: 'reach', aggregation: 'sum', targetValue: 100 }, blurb: '100 pages to go' },
  'artist-hours': { substrate: 'number', inputMethod: 'value', name: 'Studio hours', icon: '🖌️', unit: 'hrs', scale: 1, goal: { type: 'reach', aggregation: 'mean', targetValue: 10 }, blurb: 'Time at the easel' },
  'artist-series': { substrate: 'project', name: 'Finish a series', icon: '🖼️', milestones: ['Concept', 'Studies', 'Piece 1', 'Piece 2', 'Piece 3'], blurb: 'A body of work' },

  // --- engineer ---
  'engineer-log': { substrate: 'list', inputMethod: 'composer', name: 'Build log', icon: '🛠️', description: 'Decisions, progress, and dead ends: a running project journal.', blurb: 'A journal of the work' },
  'engineer-ship': { substrate: 'number', inputMethod: 'toggle', name: 'Ship something', icon: '🚀', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Commit / push daily' },
  'engineer-problems': { substrate: 'number', inputMethod: 'value', name: 'Solve 100 problems', icon: '🧩', unit: 'problems', goal: { type: 'reach', aggregation: 'sum', targetValue: 100 }, blurb: 'Practice reps' },
  'engineer-focus': { substrate: 'number', inputMethod: 'value', name: 'Focus hours', icon: '🎯', unit: 'hrs', scale: 1, goal: { type: 'reach', aggregation: 'mean', targetValue: 4 }, blurb: 'Deep-work time a day' },
  'engineer-side': { substrate: 'project', name: 'Launch a side project', icon: '💡', milestones: ['Idea', 'Scope the MVP', 'Build it', 'Ship v1', 'Tell people'], blurb: '0 → launch' },

  // --- parent ---
  'parent-read': { substrate: 'number', inputMethod: 'toggle', name: 'Read to my kid', icon: '📚', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Bedtime story' },
  'parent-dinner': { substrate: 'number', inputMethod: 'toggle', name: 'Family dinner', icon: '🍽️', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Eat together' },
  'parent-outings': { substrate: 'number', inputMethod: 'value', name: '12 family outings', icon: '🎡', unit: 'outings', goal: { type: 'reach', aggregation: 'sum', targetValue: 12, dueInDays: 365 }, blurb: 'One a month' },
  'parent-party': { substrate: 'project', name: 'Plan a birthday party', icon: '🎉', milestones: ['Guest list', 'Book the venue', 'Order the cake', 'Send invites', 'Decorate'], blurb: 'Party planning' },

  // --- athlete ---
  'athlete-workout': { substrate: 'number', inputMethod: 'toggle', name: 'Workout', icon: '💪', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Move your body' },
  'athlete-run': { substrate: 'number', inputMethod: 'value', name: 'Run 100 km this month', icon: '🏃', dimension: 'distance', unit: 'km', goal: { type: 'reach', aggregation: 'sum', targetValue: 100, period: 'month', scope: 'current' }, blurb: 'Log every run' },
  'athlete-strength': {
    substrate: 'dataset',
    name: 'Strength log',
    icon: '🏋️',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text', required: true },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'kg' },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight', dimension: 'mass' }],
    goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', direction: 'increase', targetValue: 10000, unit: 'kg' },
    blurb: 'Log sets, reps & weight per lift',
  },
  'athlete-rhr': { substrate: 'number', inputMethod: 'value', name: 'Resting heart rate', icon: '❤️', unit: 'bpm', blurb: 'Track recovery' },
  'athlete-race': { substrate: 'project', name: 'Race training plan', icon: '🏅', milestones: ['Base building', 'Build phase', 'Peak week', 'Taper', 'Race day'], blurb: 'Peak for the day' },

  // --- student ---
  'student-study': { substrate: 'number', inputMethod: 'toggle', name: 'Study session', icon: '📖', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Show up daily' },
  'student-books': { substrate: 'number', inputMethod: 'value', name: 'Read 30 books in a year', icon: '📚', unit: 'books', goal: { type: 'reach', aggregation: 'sum', targetValue: 30, dueInDays: 365 }, blurb: 'Year-long goal' },
  'student-hours': { substrate: 'number', inputMethod: 'value', name: 'Study hours per day', icon: '⏱️', unit: 'hrs', scale: 1, goal: { type: 'reach', aggregation: 'mean', targetValue: 3 }, blurb: 'Keep a steady pace' },
  'student-paper': { substrate: 'project', name: 'Term paper', icon: '🧾', milestones: ['Pick a topic', 'Research', 'Outline', 'Draft', 'Final edit'], blurb: 'From topic to turn-in' },

  // --- musician ---
  'musician-practice': { substrate: 'number', inputMethod: 'toggle', name: 'Practice', icon: '🎸', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Daily reps' },
  'musician-minutes': { substrate: 'number', inputMethod: 'value', name: 'Practice minutes', icon: '⏲️', unit: 'min', goal: { type: 'reach', aggregation: 'mean', targetValue: 30 }, blurb: 'Minutes a day' },
  'musician-songs': { substrate: 'number', inputMethod: 'value', name: 'Learn 12 songs', icon: '🎵', unit: 'songs', goal: { type: 'reach', aggregation: 'sum', targetValue: 12 }, blurb: 'Grow your set' },
  'musician-ep': { substrate: 'project', name: 'Record an EP', icon: '🎚️', milestones: ['Write the songs', 'Demo', 'Track', 'Mix', 'Master'], blurb: 'Studio to release' },

  // --- cook / homesteader ---
  'cook-home': { substrate: 'number', inputMethod: 'toggle', name: 'Cook at home', icon: '🍳', goal: { type: 'streak', frequency: 'daily' }, blurb: 'Skip the takeout' },
  'cook-recipes': { substrate: 'number', inputMethod: 'value', name: 'Try 24 new recipes', icon: '🥘', unit: 'recipes', goal: { type: 'reach', aggregation: 'sum', targetValue: 24, dueInDays: 365 }, blurb: 'Two a month' },
  'cook-grocery': { substrate: 'number', inputMethod: 'value', name: 'Weekly grocery spend', icon: '🧾', unit: '$', scale: 2, blurb: 'Watch the budget' },
  'cook-preserve': { substrate: 'project', name: 'Preserve the harvest', icon: '🫙', milestones: ['Plan', 'Buy jars', 'Can tomatoes', 'Make jam', 'Label & store'], blurb: 'Put food up' },

  // --- reader ---
  'reader-daily': { substrate: 'number', inputMethod: 'toggle', name: 'Read 20 minutes', icon: '📖', goal: { type: 'streak', frequency: 'daily' }, blurb: 'A little every day' },
  'reader-books': { substrate: 'number', inputMethod: 'value', name: 'Read 24 books in a year', icon: '📚', unit: 'books', goal: { type: 'reach', aggregation: 'sum', targetValue: 24, dueInDays: 365 }, blurb: 'Two a month' },
  'reader-pages': { substrate: 'number', inputMethod: 'value', name: 'Pages per day', icon: '📄', unit: 'pages', goal: { type: 'reach', aggregation: 'mean', targetValue: 30 }, blurb: 'Keep turning pages' },
  'reader-shelf': {
    substrate: 'dataset',
    name: 'Bookshelf',
    icon: '📚',
    fields: [
      { key: 'title', label: 'Title', type: 'text', required: true },
      { key: 'author', label: 'Author', type: 'text' },
      { key: 'status', label: 'Status', type: 'choice', vocabulary: ['Reading', 'Finished', 'Did not finish', 'Want to read'] },
      { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 },
      { key: 'pages', label: 'Pages', type: 'number', scale: 0 },
    ],
    blurb: 'Every book you read — author, rating & status',
  },
  'reader-progress': {
    substrate: 'dataset',
    name: 'Reading progress',
    icon: '🔖',
    fields: [
      { key: 'book', label: 'Book', type: 'text', required: true },
      { key: 'page', label: 'Current page', type: 'number', scale: 0 },
      { key: 'total', label: 'Total pages', type: 'number', scale: 0 },
    ],
    rollups: [{ key: 'percent', label: '% complete', expr: 'page / total * 100' }],
    blurb: 'Log where you are in each book (% done)',
  },
  'reader-timer': { substrate: 'time', name: 'Reading time', icon: '⏳', categories: ['Fiction', 'Non-fiction', 'Audiobook', 'Comics'], goal: { type: 'streak', frequency: 'daily' }, blurb: 'Time spent reading, by kind' },

  // --- film buff ---
  'film-log': {
    substrate: 'dataset',
    name: 'Films watched',
    icon: '🎬',
    fields: [
      { key: 'title', label: 'Title', type: 'text', required: true },
      { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 },
      { key: 'year', label: 'Year', type: 'number', scale: 0 },
      { key: 'format', label: 'Watched on', type: 'choice', vocabulary: ['Cinema', 'Streaming', 'Blu-ray / DVD', 'TV'] },
    ],
    blurb: 'Log every film — rating & where you saw it',
  },
  'film-count': { substrate: 'number', inputMethod: 'value', name: 'Watch 52 films in a year', icon: '🍿', unit: 'films', goal: { type: 'reach', aggregation: 'sum', targetValue: 52, dueInDays: 365 }, blurb: 'One a week' },
  'tv-log': {
    substrate: 'dataset',
    name: 'TV shows',
    icon: '📺',
    fields: [
      { key: 'title', label: 'Show', type: 'text', required: true },
      { key: 'status', label: 'Status', type: 'choice', vocabulary: ['Watching', 'Finished', 'Dropped', 'Want to watch'] },
      { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 },
    ],
    blurb: 'What you’re watching — status & rating',
  },

  // --- music lover (teal.fm auto-scrobbling) ---
  // On `fm.teal.feed.play`, the collection teal.fm's scrobblers write now
  // (utils/connection.js#KNOWN_SOURCES); an account whose scrobbler still
  // writes only the older `fm.teal.alpha.feed.play` picks that source in
  // From another app instead.
  'music-scrobbles': {
    substrate: 'number', inputMethod: 'value', name: 'Songs played', icon: '🎵', unit: 'plays',
    connection: { collection: 'fm.teal.feed.play', metric: 'count', dateField: 'playedTime' },
    blurb: 'Auto-counts your teal.fm scrobbles each day',
  },
  'music-artists': {
    substrate: 'number', inputMethod: 'value', name: 'Discover 100 new artists', icon: '🎧', unit: 'artists',
    connection: { collection: 'fm.teal.feed.play', metric: 'distinct', field: 'artists.artistName', dateField: 'playedTime' },
    goal: { type: 'reach', aggregation: 'sum', targetValue: 100 },
    blurb: 'Unique artists, tallied automatically via teal.fm',
  },
  'music-albums': {
    substrate: 'dataset',
    name: 'Albums heard',
    icon: '💿',
    fields: [
      { key: 'album', label: 'Album', type: 'text', required: true },
      { key: 'artist', label: 'Artist', type: 'text' },
      { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 },
    ],
    blurb: 'Log the records you spin, front to back',
  },

  // --- food & drink (taster) ---
  'wine-journal': {
    substrate: 'dataset',
    name: 'Wine journal',
    icon: '🍷',
    fields: [
      { key: 'wine', label: 'Wine', type: 'text', required: true },
      { key: 'kind', label: 'Type', type: 'choice', vocabulary: ['Red', 'White', 'Rosé', 'Sparkling', 'Dessert', 'Fortified'] },
      { key: 'region', label: 'Region', type: 'text' },
      { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 },
    ],
    blurb: 'Bottles tasted — type, region & rating',
  },
  'coffee-cups': { substrate: 'number', inputMethod: 'counter', name: 'Coffee', icon: '☕', unit: 'cups', blurb: 'Tap a cup each time' },
  'coffee-log': {
    substrate: 'dataset',
    name: 'Coffee log',
    icon: '☕',
    fields: [
      { key: 'drink', label: 'Drink', type: 'choice', vocabulary: ['Espresso', 'Latte', 'Cappuccino', 'Pour-over', 'Cold brew', 'Drip', 'Americano'] },
      { key: 'origin', label: 'Beans / origin', type: 'text' },
      { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 },
    ],
    blurb: 'What you brewed and how it tasted',
  },

  // --- gamer ---
  'games-backlog': {
    substrate: 'dataset',
    name: 'Games played',
    icon: '🎮',
    fields: [
      { key: 'title', label: 'Title', type: 'text', required: true },
      { key: 'platform', label: 'Platform', type: 'choice', vocabulary: ['PC', 'PlayStation', 'Xbox', 'Switch', 'Mobile', 'Board game'] },
      { key: 'status', label: 'Status', type: 'choice', vocabulary: ['Playing', 'Beaten', 'Completed', 'Dropped', 'Backlog'] },
      { key: 'rating', label: 'Rating', type: 'rating', min: 1, max: 5 },
    ],
    blurb: 'Your backlog — platform, status & rating',
  },
  'games-score': {
    substrate: 'game',
    name: 'Game night scores',
    icon: '🎲',
    format: 'versus',
    roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }],
    scoring: { key: 'score', aggregation: 'sum', direction: 'high' },
    resultMode: 'derived',
    blurb: 'Score board & card game nights',
  },
  'games-playtime': { substrate: 'time', name: 'Play time', icon: '🕹️', categories: ['Solo', 'Co-op', 'Multiplayer'], blurb: 'Time spent gaming, by mode' },

  // --- time-substrate timers shared into activity personas ---
  'athlete-timer': { substrate: 'time', name: 'Workout timer', icon: '⏱️', categories: ['Strength', 'Cardio', 'Mobility', 'Sport'], goal: { type: 'streak', frequency: 'daily' }, blurb: 'Clock each session by type' },
  'musician-timer': { substrate: 'time', name: 'Practice timer', icon: '⏱️', categories: ['Scales', 'Repertoire', 'Technique', 'Improv'], goal: { type: 'streak', frequency: 'daily' }, blurb: 'Time your practice, by focus' },
  'engineer-focus-timer': { substrate: 'time', name: 'Focus timer', icon: '⏱️', categories: ['Deep work', 'Meetings', 'Admin', 'Learning'], blurb: 'Where your day actually goes' },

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


// ---- personas ----
// Ordered; each references preset ids (its own + shared essentials). The order
// of ids is the order shown in the review step.
export const PERSONAS = [
  { id: 'athlete', label: 'Athlete', emoji: '🏃', blurb: 'Training, runs & recovery', presetIds: ['athlete-workout', 'athlete-timer', 'athlete-run', 'athlete-strength', 'athlete-rhr', 'gen-sleep', 'athlete-race'] },
  { id: 'writer', label: 'Writer', emoji: '✍️', blurb: 'Daily words & drafts', presetIds: ['writer-daily', 'writer-log', 'writer-wpd', 'writer-words', 'writer-draft'] },
  { id: 'artist', label: 'Artist', emoji: '🎨', blurb: 'Practice & finished work', presetIds: ['artist-sketch', 'artist-hours', 'artist-sketchbook', 'artist-series', 'gen-mood'] },
  { id: 'engineer', label: 'Engineer', emoji: '🛠️', blurb: 'Shipping & deep work', presetIds: ['engineer-ship', 'engineer-log', 'engineer-focus-timer', 'engineer-problems', 'engineer-side'] },
  { id: 'parent', label: 'Parent', emoji: '👶', blurb: 'Family rhythms', presetIds: ['parent-read', 'parent-dinner', 'parent-outings', 'gen-sleep', 'parent-party'] },
  { id: 'student', label: 'Student', emoji: '📚', blurb: 'Study & coursework', presetIds: ['student-study', 'student-hours', 'student-books', 'student-paper', 'gen-sleep'] },
  { id: 'gardener', label: 'Gardener', emoji: '🪴', blurb: 'Beds, seedlings & harvest', presetIds: ['gardener-log', 'gardener-water', 'gardener-seedlings', 'gardener-harvest', 'gardener-beds'] },
  { id: 'farmer', label: 'Farmer', emoji: '🌾', blurb: 'Land, animals & seasons', presetIds: ['farmer-chores', 'farmer-harvest', 'farmer-rain', 'farmer-planting', 'gen-water'] },
  { id: 'cook', label: 'Cook / homesteader', emoji: '🍳', blurb: 'Home cooking & putting food up', presetIds: ['cook-home', 'cook-recipes', 'cook-grocery', 'cook-preserve', 'gen-water'] },
  { id: 'musician', label: 'Musician', emoji: '🎸', blurb: 'Practice & recording', presetIds: ['musician-practice', 'musician-timer', 'musician-songs', 'musician-ep'] },
  { id: 'reader', label: 'Reader', emoji: '📖', blurb: 'Books, pages & progress', presetIds: ['reader-daily', 'reader-shelf', 'reader-progress', 'reader-books', 'reader-timer', 'reader-pages'] },
  { id: 'cinephile', label: 'Film buff', emoji: '🎬', blurb: 'Movies, TV & watchlist', presetIds: ['film-log', 'film-count', 'tv-log', 'gen-mood'] },
  { id: 'musiclover', label: 'Music lover', emoji: '🎧', blurb: 'Listening & discovery', presetIds: ['music-scrobbles', 'music-artists', 'music-albums', 'gen-mood'] },
  { id: 'taster', label: 'Food & drink', emoji: '🍷', blurb: 'Wine, coffee & tasting notes', presetIds: ['wine-journal', 'coffee-cups', 'coffee-log'] },
  { id: 'gamer', label: 'Gamer', emoji: '🎮', blurb: 'Play, scores & backlog', presetIds: ['games-backlog', 'games-score', 'games-playtime'] },
]

export function getPersona(id) {
  return PERSONAS.find((p) => p.id === id) || null
}

// A lightweight "not sure yet" starter set surfaced on the persona step so a
// user who skips personas can still leave with a useful handful of trackers.
export const ESSENTIALS = {
  id: 'essentials',
  label: 'Essentials',
  emoji: '✨',
  blurb: 'A simple starter set',
  presetIds: ['gen-water', 'gen-sleep', 'gen-mood', 'gen-meditate', 'gen-steps'],
}

// ---- labels ----------------------------------------------------------------
// A seeded tracker carries a label like any other (spec §3.3): they cycle
// through the six within each persona, so a persona's set reads as a set and
// no board comes out all grey. The first persona that names a shared preset
// gives it its label, so the same essential is the same colour whoever
// picked it.
const PRESET_COLOR = (() => {
  const out = {}
  for (const group of [...PERSONAS, ESSENTIALS]) {
    ;(group.presetIds || []).forEach((id, i) => {
      if (!out[id]) out[id] = LABEL_IDS[i % LABEL_IDS.length]
    })
  }
  return out
})()

// Freeze each preset with its own id and its label baked in.
export const PRESETS = Object.fromEntries(
  Object.entries(RAW_PRESETS).map(([id, p]) => [id, { id, color: PRESET_COLOR[id] || '', ...p }]),
)

export function getPreset(id) {
  return PRESETS[id] || null
}

// The presets New tracker's typed ideas search (trackerForm.js#searchIdeas),
// in the catalogue's order: every one but the workouts and the Cycling
// area's own (P8.7). Those are found through New tracker's A workout and its
// sports, and through New area's Running and Cycling, so a typed word ("li",
// "every") finds the ideas it found before them.
const OFF_SEARCH = new Set([...Object.keys(WORKOUT_PRESETS), 'cycling-maintenance'])
export const SEARCH_PRESETS = Object.freeze(Object.values(PRESETS).filter((p) => !OFF_SEARCH.has(p.id)))

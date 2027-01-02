// The tracker form (pure): what New tracker and a tracker's settings share.
//
// New tracker (D7 to D10, DD4) and the settings page (P4.5) edit the same
// thing, a `trackerDraft.js` draft, with the same editors. This module holds
// the rules around that draft that are not about serializing it (that is
// `trackerDraft.buildFields`, the one producer of tracker fields):
//
//   - the kinds New tracker offers, in plain words (spec §2.6: substrates and
//     input methods are code words and never appear in the UI), and how
//     picking one shapes the draft;
//   - the four steps, what each one shows once it is done, and what stops Next;
//   - the ideas search (D7 "Or search ideas: water, sleep, guitar") over the
//     onboarding presets;
//   - the live preview's model (DD4 "How it will look"), and the question a
//     check-in asks when the tracker has no prompt of its own;
//   - a goal in one line for its card (D9 "20 km a week, in total"), the
//     goal a kind starts on, and rescaling a goal when the precision changes;
//   - what an amount or a form's number column measures (D-24, P8.1: the
//     Measures control), and moving its goal and picks with it;
//   - settings: a stored tracker back into a draft (read again, its column
//     rows keep their ids), what is fixed once you log (spec §7), the
//     `updateTracker` patch an edited draft makes, and the tracker that
//     patch would leave (the settings preview reads it);
//   - who can see it, in the three words (spec §7), and check-in membership;
//   - metrics (D-26, P8.2): a settings draft carries the tracker's `metrics`
//     (draftFromTracker), and every edit here that re-reads a figure moves
//     their targets the way it moves the main goal's: a renamed new column
//     or total, a column or amount that measures otherwise, a precision.
//     The Metrics editor's own model is utils/metricForm.js.
//   - private fields (D-26, P8.3): a form column's Who can see it, in the
//     tracker's three words (`COLUMN_VISIBILITY`), what it offers and shows
//     for one column (`columnVisibilityChoice`, over utils/fieldPrivacy.js,
//     which owns "never more visible than its tracker"), a choice made
//     (`withColumnVisibility`, `pickColumnVisibility`) and the columns a
//     draft keeps in the personal space (`privateColumns`). A column's
//     visibility is never fixed once you log (`locksFor` leaves it open):
//     a change applies to rows written from then on. A column with no
//     choice of its own follows its tracker, so one drawn Off your profile
//     only by an unlisted tracker goes public when the tracker does, and
//     the tracker's Who can see it says so (`columnsFollowingTracker`,
//     `columnsFollowWords`: "Calories will be public too.").
//   - areas (D-27, P8.4): the areas a tracker can be in (`folderChoices`,
//     over utils/areas.js: a public tracker, or one kept in the personal
//     space where its area's private part can be written; never one in a
//     group's space), the kind of space it is in (`areaSpaceKind`) and the
//     words when it can't be in one (`AREA_CHOICE_NOTES`).
//   - workouts (D-28, P8.5): A workout is the tenth kind, after A form (a
//     form with `config.entryMode: 'workout'` and a `config.sport`, read
//     by `kindOf` from the mode, never from the preset). Picking it asks
//     the sport first (`pickSport`, still inside step 1: Next waits for
//     one), which seeds the sport's template (constants/onboardingPresets
//     `workout-<sport>`): its name, its default columns measured in the
//     owner's system and its default metrics. Its columns are the known
//     workout fields, turned on and off (`workoutColumnChoices`,
//     `setWorkoutColumn`), never retyped, renamed or added to; it has no
//     totals. In settings the sport stays editable (`setSport`: it changes
//     words, the pace or speed figure and an unlogged cadence's unit, never
//     a stored figure), and `entryMode` is fixed at create (`locksFor`).
//     Its count reads in the sport's nouns ("10 runs in all"), its Reach
//     starts on a weekly distance (`defaultGoal`) and its preview reads
//     the week's distance in the sport's units (a swim's metres).
//   - routes (D-28, P8.6): off until a workout's owner turns them on in its
//     settings (How you log it; New tracker offers none), then Public or A
//     private space (`routeChoice`, `setRoutes`; `config.routes` is the
//     record's `{ visibility }`), never offered on a tracker in a space.
//     Public says it is for good and that the ends are cut, in the
//     reader's units (`routePublicWords`); A private space carries the
//     not-encrypted sentence. A change applies to workouts written from
//     then on, so it is never fixed once you log, and the routes already
//     saved stay where they are (`routesMovedNote`). Stored private where
//     spaces don't work, it keeps A private space, marked unavailable
//     (`ROUTES_UNAVAILABLE_NOTE`), so it never reads as public.

import { INPUT_METHODS, substrateOf } from '../constants/kinds.js'
import { toDraftRoundFields } from '../constants/gamePresets.js'
import { formatDurationPadded } from './duration.js'
import { formatFixed, formatNum } from './format.js'
import { fromStored, toStored } from './scale.js'
import { labelOf } from './labels.js'
import { isoToDate } from './dates.js'
import { clockSpan, clockTime } from './timeOfDay.js'
import { unitFor } from './connection.js'
import { connectionBlocker, figureWords, sourceOf } from './connectionForm.js'
import { NUMERIC_FIELD_TYPES, fieldsToRows, inferRollupDimension, isValidExpr, numericFieldKeys, rollupsToRows, serializeFields, serializeRollups, slug } from './dataset.js'
import {
  EMPTY_DRAFT,
  applyPreset,
  blockerFor,
  buildFields,
  clampText,
  cleanRating,
  deserializePresets,
  draftFromPreset,
  presetFor,
  withConnection,
  withDefaultGoal,
} from './trackerDraft.js'
import { goalEquals, goalScaleOf } from './trackerSettings.js'
import { stepsInOrder } from './project.js'
import { paceFor } from './kept.js'
import { generateRkey } from './tid.js'
import { questionFor as cardQuestion } from './checkinFlow.js'
import * as U from './units.js'
import { displayToRecord, figureDecimals, figureUnit, isMeasured, measuredFigure, pickName } from './figures.js'
import { goalFigure, pickReading } from './figureHelpers.js'
import { checkpointProblemCount, dayText, mapGoalFigures } from './goalPace.js'
import { countFromDay } from './goals.js'
import { countNouns, goalSpan } from './goalText.js'
import { isBrokenMetric } from './trackerMetrics.js'
import { FIELD_PRIVACY_NOTES, FIELD_VISIBILITY_WORDS, fieldVisibility, isPersonalSpaceUri, ownFieldVisibility, visibilityChoicesFor } from './fieldPrivacy.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { areaFolders, canJoinArea } from './areas.js'
import { getPreset } from '../constants/onboardingPresets.js'
import { askHeart, isHeartKey, pickHeartWords } from './healthData.js'
import {
  SPORTS,
  WORKOUT_FIELDS,
  WORKOUT_KEYS,
  columnsOffered,
  countWords,
  defaultMetrics,
  getSport,
  isSport,
  isMovingField,
  isWorkout,
  isWorkoutKey,
  metricsForSport,
  orderedColumns,
  storedSportOf,
  weeklyDistanceGoal,
  workoutField,
  ROUTE_VISIBILITIES,
  routesOf,
} from './workout.js'
import { ROUTE_TRIM_METRES } from './route.js'
import { LIBRARIES, LIBRARY_IDS, LIBRARY_WORDS, libraryById, libraryConnection, libraryOf } from './library.js'
import { GLYPH_EMOJI, SPORT_EMOJI, emojiOf } from './trackerGlyph.js'

const clamp6 = (n) => Math.max(0, Math.min(6, Math.trunc(Number(n) || 0)))
const isObject = (x) => !!x && typeof x === 'object' && !Array.isArray(x)

/* ==========================================================================
   Kinds
   ========================================================================== */

/**
 * What New tracker offers, in the words D7 draws. `presetId` is the
 * `trackerDraft` preset a pick applies; `icon` is a key of `ui/icons.jsx`.
 * The substrate and input method stay behind the words. A workout (D-28)
 * is a form with a mode and a sport, its own kind after A form, wearing
 * the run glyph (never an emoji); its preset is the sport's template,
 * picked in step 1 (`pickSport`).
 */
export const KINDS = [
  { id: 'yesno', title: 'Yes or no', sub: 'Meditation, vitamins', icon: 'yesNo', presetId: 'yesno' },
  { id: 'count', title: 'A count', sub: 'Glasses of water, coffees', icon: 'count', presetId: 'counter' },
  { id: 'amount', title: 'An amount', sub: 'Weight, steps, savings', icon: 'amount', presetId: 'measurement' },
  { id: 'rating', title: 'A rating', sub: 'Mood, energy', icon: 'rating', presetId: 'rating' },
  { id: 'time', title: 'Time spent', sub: 'Reading, practice, focus', icon: 'time', presetId: 'stopwatch' },
  { id: 'notes', title: 'Notes', sub: 'A journal, a garden log', icon: 'notes', presetId: 'note' },
  { id: 'form', title: 'A form', sub: 'Lifts, wines, places', icon: 'form', presetId: 'multifield' },
  { id: 'workout', title: 'A workout', sub: 'Runs, rides, swims', icon: 'run', presetId: 'workout' },
  { id: 'project', title: 'A project', sub: 'Steps to a finish line', icon: 'project', presetId: 'project' },
  { id: 'game', title: 'A game', sub: 'Darts, tennis, golf', icon: 'trophy', presetId: 'game' },
  // Kept in another app (D-31, D-82): a number tracker whose connection is
  // fixed at create, with a page and a form of its own (utils/library.js).
  { id: 'books', title: 'Books', sub: 'Kept in Bookhive', icon: 'book', library: 'books' },
  { id: 'films', title: 'Films', sub: 'Kept in Popfeed', icon: 'film', library: 'films' },
  { id: 'coffee', title: 'Coffee', sub: 'Kept in Arabica', icon: 'cup', library: 'coffee' },
]

/** Auto-tracking: a number tracker that counts records from another app (D7). */
export const AUTO_KIND = {
  id: 'auto',
  title: 'From another app',
  sub: 'Logs itself: new followers, Bluesky posts, songs played',
  icon: 'plug',
}

const KIND_BY_ID = Object.fromEntries([...KINDS, AUTO_KIND].map((k) => [k.id, k]))

/** A kind by id, or null. */
export function kindById(id) {
  return KIND_BY_ID[id] || null
}

/** Is a kind one that logs itself from another app: From another app, Books, Films or Coffee? */
export function logsItself(kind) {
  return kind === 'auto' || LIBRARY_IDS.includes(kind)
}

/** Which kind a draft (or a stored tracker's draft) is: a KINDS id, 'auto', or null. */
export function kindOf(draft) {
  if (!draft?.substrate) return null
  const { substrate, inputMethod } = draft
  if (substrate === 'number') {
    // One built by hand stays in From another app's form, whatever it comes to count.
    if (draft.connection) return (!draft.connection.byHand && libraryOf(draft)) || 'auto'
    if (inputMethod === 'toggle') return 'yesno'
    if (inputMethod === 'counter') return 'count'
    if (inputMethod === 'rating') return 'rating'
    return 'amount'
  }
  if (substrate === 'time') return 'time'
  if (substrate === 'list') return 'notes'
  // A workout by its mode (D-28), never by the preset it came from.
  if (substrate === 'dataset') return draft.config?.entryMode === 'workout' ? 'workout' : 'form'
  if (substrate === 'project') return 'project'
  if (substrate === 'game') return 'game'
  return null
}

// A form starts with one column to fill in, a project with one step, and a
// game's columns become editor rows (the catalogue's defaults are stored-shape).
function seedConfig(d) {
  const c = { ...(d.config || {}) }
  if (d.substrate === 'dataset' && !(c.fields || []).length) c.fields = [blankField()]
  if (d.substrate === 'game') c.roundFields = toDraftRoundFields(c.roundFields || [])
  if (d.substrate === 'project' && !(c.milestones || []).length) c.milestones = [{ id: generateRkey(), title: '' }]
  return { ...d, config: c }
}

function blankField() {
  return {
    id: generateRkey(),
    key: '',
    label: '',
    type: 'number',
    unit: '',
    scale: 0,
    rating: { min: 1, max: 5, labels: [] },
    vocabulary: [],
    required: false,
  }
}

/**
 * Pick a kind. Picking the kind already chosen keeps the draft as it is, so
 * coming back to step 1 never loses what was typed; another kind re-seeds the
 * per-kind settings and drops a goal or a connection tuned for the old one,
 * keeping the name, colour and question.
 */
/** What stops a tracker with no emoji being created (D-37), in the button's words. */
export const EMOJI_BLOCKER = 'Pick an emoji to continue'

// The emoji a kind that names itself starts with (a workout's sport, Books,
// Films, Coffee): offered, never held against one the person picked.
const TEMPLATE_EMOJI = new Set([...Object.values(SPORT_EMOJI), ...LIBRARY_IDS.map((id) => GLYPH_EMOJI[LIBRARIES[id].glyph])])
/** A draft's emoji once a template offers `emoji` ('' for none): the template's, unless the person picked their own. */
const seededIcon = (draft, emoji) => (!emojiOf(draft?.icon) || TEMPLATE_EMOJI.has(draft.icon) ? emoji || '' : draft.icon)

export function pickKind(draft, kindId) {
  const from = draft || EMPTY_DRAFT
  if (kindOf(from) === kindId) return from
  // A sport's or a library's own emoji goes with it; one the person picked stays.
  const d0 = kindOf(from) === 'workout' || libraryOf(from) ? { ...from, icon: seededIcon(from, '') } : from
  // A workout's metrics are its sport's defaults: another kind drops them
  // (its mode and sport go with its config).
  const d = kindOf(d0) === 'workout' ? withoutMetrics(d0) : d0
  // A workout asks its sport next (pickSport), so it starts with none: no
  // columns (never seedConfig's blank one) and no metrics yet.
  if (kindId === 'workout') return { ...withoutMetrics(applyPreset(d, presetFor('dataset', 'form'))), config: { entryMode: 'workout' } }
  if (kindId === 'auto') {
    // Counting records is an amount a day, whatever the draft was before; a
    // connection's figures are in the source's own units, so it measures
    // nothing. A measured amount goes back to Something else first, so its
    // goal (stored in the base unit) and picks come back at the free
    // precision the connected tracker stores at, reading the same figures.
    // Books' or Films' fixed connection doesn't come along: it starts empty.
    const amount = d.substrate === 'number' && d.inputMethod === 'value' ? d : applyPreset(d, presetFor('number', 'value'))
    const base = setMeasure(amount, '')
    const plain = libraryOf(base) ? { ...base, connection: null, connectionBackfill: false } : base
    const auto = withConnection(plain.config?.dimension !== undefined || plain.config?.unitPick !== undefined ? { ...plain, config: dropMeasureKeys(plain.config) } : plain)
    // `byHand` is the draft's alone: cleanConnection leaves it out of the record.
    return { ...auto, connection: { ...auto.connection, byHand: true } }
  }
  if (LIBRARY_IDS.includes(kindId)) return pickLibrary(d, kindId)
  const kind = KIND_BY_ID[kindId]
  if (!kind) return d
  const preset = presetById(kind.presetId)
  return preset ? seedConfig(applyPreset(d, preset)) : d
}

/**
 * Books, Films or Coffee (D-31, D-82): a count a day, never measured, connected to its
 * app's records by the library's own connection (fixed: settings never
 * offer to change it), named for the library unless a name was typed, and
 * starting with the past brought in (the books you've already finished
 * count), which step 2 can turn off. Quick picks don't come along: nothing
 * logs one by hand.
 */
function pickLibrary(d, id) {
  const lib = libraryById(id)
  const amount = d.substrate === 'number' && d.inputMethod === 'value' && !d.connection ? d : applyPreset(d, presetFor('number', 'value'))
  const base = setMeasure(amount, '')
  const clean = base.config?.dimension !== undefined || base.config?.unitPick !== undefined ? { ...base, config: dropMeasureKeys(base.config) } : base
  const { presets: _picks, ...config } = clean.config || {}
  const typed = String(d.name || '').trim()
  const named = !typed || LIBRARY_IDS.some((x) => libraryById(x).name === typed)
  return {
    ...clean,
    name: named ? lib.name : d.name,
    icon: seededIcon(d, GLYPH_EMOJI[lib.glyph]),
    config: { ...config, unit: lib.many, scale: 0 },
    connection: libraryConnection(id),
    connectionBackfill: true,
    goal: null,
  }
}

function presetById(id) {
  const pairs = {
    yesno: ['number', 'toggle'],
    counter: ['number', 'counter'],
    measurement: ['number', 'value'],
    rating: ['number', 'rating'],
    stopwatch: ['time', 'clock'],
    note: ['list', 'note'],
    multifield: ['dataset', 'form'],
    workout: ['dataset', 'form'],
    project: ['project', null],
    game: ['game', 'scorecard'],
  }
  const p = pairs[id]
  return p ? presetFor(p[0], p[1]) : null
}

// A draft without the `metrics` key (the same draft when it has none).
function withoutMetrics(d) {
  if (!d || !('metrics' in d)) return d
  const { metrics: _m, ...rest } = d
  return rest
}

/* ==========================================================================
   Workouts (D-28, P8.5): the sport and the known columns
   ========================================================================== */

// What stops a workout draft before anything else ('' when nothing): a
// sport to pick (step 1), then a column to log (Details: `columns`, so
// turning the last one off there never sends you back to step 1).
function workoutBlocker(d, { columns = true } = {}) {
  if (!isWorkout(d)) return ''
  if (!storedSportOf(d)) return 'Pick a sport to continue'
  if (columns && !serializeFields(d.config?.fields || []).length) return 'Pick a column to continue'
  return ''
}

/**
 * New tracker's sport (step 1, after A workout): the sport's template
 * (constants/onboardingPresets `workout-<sport>`, through draftFromPreset)
 * seeds the draft: its default columns, distance and elevation measured in
 * the owner's `system` unit (km or mi, m or ft: never a pin, D-25), no
 * totals, and its default metrics. A name left blank, or still another
 * sport's template name, becomes this one's ("Running", "Swimming"); a typed
 * one is kept, as are the question, emoji and description; the colour is
 * kept, else the template's; a goal stays while what it is on is still a
 * column. Only on a workout draft and a sport the app knows; the same sport
 * returns the same draft.
 */
export function pickSport(draft, sport, { system = U.viewerSystem() } = {}) {
  if (!isWorkout(draft) || !isSport(sport)) return draft
  if (draft.config?.sport === sport) return draft
  const preset = getPreset(`workout-${sport}`)
  const seeded = preset ? draftFromPreset(preset, { system }) : null
  if (!seeded) return draft
  const fields = seeded.config.fields || []
  const keys = new Set(fields.map((r) => r?.key).filter(Boolean))
  const g = draft.goal
  const goal = g?.type && (g.basis === 'field' || g.basis === 'rollup') && !keys.has(g.key) ? null : g || null
  const name = String(draft.name || '').trim()
  const template = !name || SPORTS.some((x) => x.name === name)
  return {
    ...draft,
    name: template ? seeded.name : draft.name,
    icon: seededIcon(draft, seeded.icon || SPORT_EMOJI[sport]),
    color: draft.color || seeded.color || '',
    config: { entryMode: 'workout', sport, fields: askHeart(fields), rollups: [] },
    goal,
    metrics: defaultMetrics(sport),
  }
}

/**
 * A workout's sport changed in its settings (Details): the words, the
 * figure a row reads (a pace or a speed) and the defaults offered follow
 * it; no stored figure changes. A cadence column not logged yet (not in
 * `locks.fieldKeys`) takes the new sport's unit (a ride's rpm); a logged one
 * keeps its own, and a swim (no cadence of its own) leaves it as it is, so
 * it can still be turned off. Its metrics that are still exactly the old
 * sport's defaults are re-worded for the new one (workout.metricsForSport:
 * an untouched pace becomes a speed); one renamed, given a target or edited
 * by hand is kept as it is.
 * The goal is untouched. Only on a workout draft and a sport the app knows.
 */
export function setSport(draft, sport, { locks = null } = {}) {
  if (!isWorkout(draft) || !isSport(sport)) return draft
  const from = draft.config?.sport ?? null
  if (from === sport) return draft
  const unit = getSport(sport).cadenceUnit
  const logged = locks?.fieldKeys instanceof Set ? locks.fieldKeys : new Set()
  const rows = draft.config?.fields || []
  let moved = false
  const fields = rows.map((r) => {
    if (!unit || r?.key !== 'cadence' || logged.has('cadence') || (r.type || 'number') !== 'number' || r.unit === unit) return r
    moved = true
    return { ...r, unit }
  })
  const config = { ...(draft.config || {}), sport, ...(moved ? { fields } : {}) }
  return { ...draft, config, ...(Array.isArray(draft.metrics) ? { metrics: metricsForSport(draft.metrics, from, sport) } : {}) }
}

/**
 * A workout's columns as its editor lists them: `[{ key, label, on }]` in
 * WORKOUT_KEYS order, the fixed words for each (never renamed). Each column
 * the sport offers (a swim has no cadence), and any it doesn't that is on
 * (a swim's stored cadence, so it can be turned off) or stored (`storedKeys`,
 * settings: so the box stays under the finger once it is turned off).
 * Another client's own columns are not listed (they ride through a Save).
 */
export function workoutColumnChoices(draft, { storedKeys = null } = {}) {
  if (!isWorkout(draft)) return []
  const rows = draft.config?.fields || []
  const on = new Set(rows.map((r) => r?.key).filter(Boolean))
  const offered = new Set(columnsOffered(draft.config?.sport ?? null))
  const kept = storedKeys instanceof Set ? storedKeys : new Set()
  return WORKOUT_FIELDS.filter((f) => offered.has(f.key) || on.has(f.key) || kept.has(f.key)).map((f) => ({ key: f.key, label: f.label, on: on.has(f.key) }))
}

const workoutRank = (key) => {
  const i = WORKOUT_KEYS.indexOf(key)
  return i < 0 ? WORKOUT_KEYS.length : i
}

/**
 * Turn a workout column on or off. On inserts the known column at its place
 * in WORKOUT_KEYS order (dataset.fieldsToRows of workout.workoutField, so a
 * measured one reads in the owner's `system`): in settings a stored column
 * turned back on is its stored self (`storedFields`, else its stored
 * visibility from `storedVisibility`), so off then on saves nothing (but an
 * unlogged cadence, not in `locks.fieldKeys`, counts in the sport's unit, as
 * setSport has it). Off
 * removes it. Both go through setColumns (a goal on it, its metrics' targets).
 * In New tracker (`create`) its metrics are the sport's defaults less those
 * the columns now break (no distance: no pace), so a column turned off and
 * on again brings them back; in settings metrics are never touched (Save
 * says what stops counting). Every other row keeps its id.
 */
export function setWorkoutColumn(draft, key, on, { create = false, storedVisibility = null, storedFields = null, locks = null, system = U.viewerSystem() } = {}) {
  if (!isWorkout(draft) || !isWorkoutKey(key)) return draft
  const sport = draft.config?.sport ?? null
  const rows = draft.config?.fields || []
  const has = rows.some((r) => r?.key === key)
  if (!!on === has) return draft
  let next
  if (on) {
    const stored = Array.isArray(storedFields) ? storedFields.find((f) => f && f.key === key) : null
    const def = stored || workoutField(key, sport)
    if (!def) return draft
    let row = fieldsToRows([def], undefined, { system })[0]
    const unit = key === 'cadence' && stored && !(locks?.fieldKeys instanceof Set && locks.fieldKeys.has(key)) ? getSport(sport)?.cadenceUnit : null
    if (unit && row.unit !== unit) row = { ...row, unit }
    const was = !stored && storedVisibility instanceof Map ? storedVisibility.get(key) : undefined
    if (was === 'unlisted' || was === 'private') row = { ...row, visibility: was }
    // A heart rate column that isn't stored has no answer yet (D-35).
    if (!stored && was === undefined) row = askHeart([row])[0]
    const at = rows.findIndex((r) => workoutRank(r?.key) > workoutRank(key))
    next = at < 0 ? [...rows, row] : [...rows.slice(0, at), row, ...rows.slice(at)]
  } else {
    next = rows.filter((r) => r?.key !== key)
  }
  const d = setColumns(draft, next, { system })
  if (!create) return d
  const holder = { substrate: 'dataset', value: buildFields({ ...d, metrics: undefined }, { system }) }
  return { ...d, metrics: defaultMetrics(sport).filter((m) => !isBrokenMetric(holder, m)) }
}

/** How a list is written, in words (the Notes kind's three inputs). */
export const NOTE_STYLES = [
  { value: 'note', label: 'A line' },
  { value: 'composer', label: 'A page' },
  { value: 'choice', label: 'Pick a word' },
]

/** Switch a list between a line, a page and a word, keeping its choices. */
export function setNoteStyle(draft, method) {
  if (draft?.substrate !== 'list' || !INPUT_METHODS.list.includes(method)) return draft
  const config = { ...(draft.config || {}) }
  if (method === 'choice' && !config.vocabulary) config.vocabulary = []
  return { ...draft, inputMethod: method, presetId: presetFor('list', method)?.id || draft.presetId, config }
}

/** The four number inputs, in words, for a tracker's settings ("How it's logged"). */
export const NUMBER_INPUTS = [
  { value: 'toggle', label: 'Yes or no' },
  { value: 'counter', label: 'A count' },
  { value: 'value', label: 'An amount' },
  { value: 'rating', label: 'A rating' },
]

/** "How it's logged" in words, for a read-only settings row. */
export function inputWords(draft) {
  const k = kindOf(draft)
  if (k === 'notes') return NOTE_STYLES.find((s) => s.value === draft.inputMethod)?.label || 'A line'
  if (k === 'auto') return 'Counted from another app'
  if (LIBRARY_IDS.includes(k)) return `Kept in ${libraryById(k).app}`
  return KIND_BY_ID[k]?.title || 'A tracker'
}

/* ==========================================================================
   Precision
   ========================================================================== */

/**
 * "How precise" as D8 draws it: 5 | 5.2 | 5.25 (scale 0, 1, 2). `offered`
 * names the places a measured unit takes (units.placesOffered, D-54).
 */
export function precisionOptions(current = 0, offered = null) {
  const opts = [
    { value: 0, label: '5' },
    { value: 1, label: formatNum(5.2) },
    { value: 2, label: formatNum(5.25) },
  ].filter((o) => !offered || offered.includes(o.value))
  const s = clamp6(current)
  if (s > 2) opts.push({ value: s, label: formatFixed(5.25, s) })
  return opts
}

/**
 * Change an amount's precision: the quick picks are real-valued strings in
 * the draft, so they stay as typed; a goal is stored scaled, so it is
 * rescaled to read the same figure at the new precision. A measured amount's
 * is another choice (`setPlaces`) and its goal is in the base unit, so only
 * the hidden free-text precision moves.
 */
export function setPrecision(draft, scale) {
  const from = clamp6(draft?.config?.scale)
  const to = clamp6(scale)
  if (from === to) return draft
  if (draftMeasure(draft)) return { ...draft, config: { ...(draft.config || {}), scale: to } }
  // Its goal and the metrics on the amount are stored at its precision (a count of entries is not).
  const move = (v) => toStored(fromStored(v, from), to)
  const goal = moveGoal(draft.goal, move)
  const metrics = moveMetricGoals(draft.metrics, onAmount, move)
  return { ...draft, goal, config: { ...(draft.config || {}), scale: to }, ...withMetrics(draft, metrics) }
}

/* ==========================================================================
   What it measures (D-24, P8.1: the Measures control)
   ========================================================================== */

// The draft shape (utils/trackerDraft.js): an amount's `config`, or a form's
// number column row, names `dimension` and the owner's `unitPick` when it
// measures; its `unit`/`scale` keep the free-text unit and precision, hidden
// meanwhile, so going back to Something else gives them back. A free-text
// draft never carries either key. A draft has no uri: only its owner edits
// it, so every figure here reads as the owner's (`owner: true`).

// A spec's measure ({ dimension, unitPick, precision } → { dimension, unit,
// scale, places, measure }): the pick, else the system's unit; null for free text.
function measureState(spec, system) {
  const dim = spec?.dimension
  if (!U.isDimension(dim)) return null
  const unit = U.isUnitOf(spec.unitPick, dim) ? spec.unitPick : U.pickedUnit({ dimension: dim }, system)
  const measure = U.measureOfSpec({ dimension: dim, precision: spec.precision })
  return { dimension: dim, unit, scale: U.DIMENSIONS[dim].scale, places: U.decimalsOf(measure, unit), measure }
}

/**
 * What an amount draft measures, or null (free text, or not an amount: a
 * count, a toggle, a rating, one that logs itself never measure).
 *
 * @returns {null | { dimension, unit, scale, places, measure }}
 *   unit: the unit the owner types and reads (their pick, else their
 *   system's); scale: the base scale the record stores at; places: how
 *   precise they read and type it (their choice, else the unit's own)
 */
export function draftMeasure(d, { system = U.viewerSystem() } = {}) {
  if (!d || d.substrate !== 'number' || d.inputMethod !== 'value' || d.connection) return null
  return measureState(d.config, system)
}

/** What a form's column row measures, as `draftMeasure` (a number column only). */
export function columnMeasure(row, { system = U.viewerSystem() } = {}) {
  if (!row || (row.type && row.type !== 'number')) return null
  return measureState(row, system)
}

// A goal with each stored figure (its checkpoints' too, D-30) re-written by
// `fn`; the same goal when nothing moves (a count of rows never moves).
function moveGoal(goal, fn) {
  if (!goal?.type || goal.basis === 'count' || !fn) return goal
  return mapGoalFigures(goal, fn)
}

/* ---- metric targets (D-26, P8.2) --------------------------------------------
   A metric's target (`metric.goal.targetValue`, trackerMetrics
   .metricTargetScale) is stored like the main goal it sits beside: on the
   amount at the tracker's scale or base unit, on a column at the column's,
   on a total at 0. So whatever moves a main goal's figures moves theirs.
   A metric goal has no basis of its own: the metric's basis says what it
   reads. A count (basis count, or How 'count') never moves; a ratio's target
   (seconds per metre, metres per second) never moves either, and goes when
   a column it divides changes what it is. */

const countsOnly = (m) => m.basis === 'count' || m.aggregation === 'count'
const onAmount = (m) => m.basis === 'value'

// Metrics with each target that `test` picks re-written by `fn(stored, metric)`
// (null or the same figure leaves it); the same array when nothing moves.
function moveMetricGoals(metrics, test, fn) {
  if (!Array.isArray(metrics) || !metrics.length || !fn) return metrics
  let changed = false
  const out = metrics.map((m) => {
    if (!isObject(m) || !isObject(m.goal) || countsOnly(m) || !test(m)) return m
    const t = m.goal.targetValue
    if (t == null || t === '' || !Number.isFinite(Number(t))) return m
    const next = fn(Number(t), m)
    if (next == null || !Number.isFinite(next) || next === Number(t)) return m
    changed = true
    return { ...m, goal: { ...m.goal, targetValue: next } }
  })
  return changed ? out : metrics
}

// Metrics with the target of each one `test` picks removed; the same array when none.
function dropMetricGoals(metrics, test) {
  if (!Array.isArray(metrics) || !metrics.length) return metrics
  let changed = false
  const out = metrics.map((m) => {
    if (!isObject(m) || !('goal' in m) || !test(m)) return m
    changed = true
    const { goal, ...rest } = m
    return rest
  })
  return changed ? out : metrics
}

// A draft's `metrics` key for a spread: only when they changed, so a draft
// without the key (New tracker's) never gains one.
const withMetrics = (draft, metrics) => (metrics === draft?.metrics ? {} : { metrics })

// Draft quick picks typed in `from`, re-expressed in `to` at full precision
// (the editor rounds on screen; serializing reads them back exactly). An
// add pick is a step, so it moves as a difference (a °F step is right).
function repickPresets(rows, from, to) {
  if (!Array.isArray(rows) || from === to) return rows
  return rows.map((p) => {
    const t = String(p?.value ?? '').trim()
    const n = Number(t)
    if (!t || !Number.isFinite(n)) return p
    let v = U.toDisplay(U.toBase(n, from), to)
    if (p.op === 'add') v -= U.toDisplay(U.toBase(0, from), to)
    return { ...p, value: String(v) }
  })
}

// Draft quick picks at `scale` places (a measured amount's come back to free text).
function roundPresets(rows, scale) {
  return rows.map((p) => {
    const t = String(p?.value ?? '').trim()
    const n = Number(t)
    if (!t || !Number.isFinite(n)) return p
    return { ...p, value: String(Math.round(n * 10 ** scale) / 10 ** scale) }
  })
}

const dropMeasureKeys = (spec) => {
  if (!spec || (spec.dimension === undefined && spec.unitPick === undefined && spec.precision === undefined)) return spec
  const { dimension, unitPick, precision, ...rest } = spec
  return rest
}

// A spec (an amount's config, a column's row) moved to measure `dimension`
// in `unit` ('' or unknown: Something else). Returns { spec, move, repick,
// roundTo }: `move` re-writes a goal's stored figures (what they read stays
// what they read), `repick` the [from, to] units its picks move between,
// `roundTo` the free precision its picks (full precision while measured)
// come back at; null when nothing changes.
function remeasure(spec, dimension, unit, system) {
  const old = measureState(spec, system)
  if (!U.isDimension(dimension)) {
    if (!old) return spec.dimension === undefined && spec.unitPick === undefined ? null : { spec: dropMeasureKeys(spec), move: null }
    const out = dropMeasureKeys(spec)
    // The free-text unit typed before it measured comes back, unless it
    // names another unit than the figures are now in: then the pick does.
    const typed = String(spec.unit || '').trim()
    const known = typed ? U.recogniseUnit(typed) : null
    out.unit = typed && (!known || known.unit === old.unit) ? spec.unit : old.unit
    // As precise as they chose while it measured, if they did.
    out.scale = clamp6(old.places !== U.decimalsFor(old.unit) ? old.places : spec.scale ?? old.places)
    const to = out.scale
    return { spec: out, move: (v) => toStored(U.storedToDisplay(v, old.measure, { unit: old.unit }), to), roundTo: to }
  }
  if (old && old.dimension === dimension) {
    // The same quantity in another unit: stored figures are base, so a goal
    // stays put; only the picks, typed in the old unit, move.
    const pick = U.isUnitOf(unit, dimension) ? unit : old.unit
    if (pick === old.unit) return null
    return { spec: { ...spec, unitPick: pick }, move: null, repick: [old.unit, pick] }
  }
  const pick = U.isUnitOf(unit, dimension) ? unit : U.pickedUnit({ dimension }, system)
  const next = U.measureOfSpec({ dimension })
  // What a stored figure read before, as a number in the new pick, to base.
  const read = old ? (v) => U.storedToDisplay(v, old.measure, { unit: old.unit }) : (v) => fromStored(v, clamp6(spec.scale))
  return { spec: { ...dropMeasureKeys(spec), dimension, unitPick: pick }, move: (v) => U.displayToStored(read(v), next, { unit: pick }) }
}

/**
 * Measures (D-24): an amount draft set to measure `dimension` in `unit`
 * (the system's when none), or back to Something else ('' or an unknown
 * dimension: its free-text unit and precision return, the old pick when
 * none was typed). Its goal moves with it, so it reads the same figure in
 * the new unit and is stored as the record will be (base units, measured);
 * quick picks stay as typed. Never applied without a choice: a typed unit
 * is only offered (`units.recogniseUnit`).
 */
export function setMeasure(d, dimension, unit = null, { system = U.viewerSystem() } = {}) {
  if (!d || d.substrate !== 'number' || d.inputMethod !== 'value' || d.connection) return d
  const r = remeasure(d.config || {}, dimension, unit, system)
  if (!r) return d
  let config = r.spec
  if (r.repick) config = { ...config, presets: repickPresets(config.presets, ...r.repick) }
  else if (r.roundTo != null && Array.isArray(config.presets)) config = { ...config, presets: roundPresets(config.presets, r.roundTo) }
  // A metric on the amount reads the same figure, as the goal does.
  const metrics = moveMetricGoals(d.metrics, onAmount, r.move)
  return { ...d, config, goal: moveGoal(d.goal, r.move), ...withMetrics(d, metrics) }
}

/**
 * The owner's unit on a measured amount (a pin when it isn't their
 * system's). Its goal is in base units and stays; the quick picks, typed in
 * the old unit, are re-expressed in the new one.
 */
export function setMeasureUnit(d, unit, { system = U.viewerSystem() } = {}) {
  const dm = draftMeasure(d, { system })
  if (!dm || !U.isUnitOf(unit, dm.dimension) || unit === dm.unit) return d
  return setMeasure(d, dm.dimension, unit, { system })
}

/**
 * The same for a form's number column (`rowId`): its measure and unit, and
 * a goal bound to it (basis `field`) moving with it, as does a goal on a
 * total whose inferred dimension the change moves (basis `rollup`).
 */
export function setColumnMeasure(d, rowId, dimension, unit = null, { system = U.viewerSystem() } = {}) {
  const rows = d?.config?.fields
  const i = Array.isArray(rows) ? rows.findIndex((r) => r && r.id === rowId) : -1
  if (i < 0) return d
  const row = rows[i]
  if (row.type && row.type !== 'number') return d
  const r = remeasure(row, dimension, unit, system)
  if (!r) return d
  const key = String(row.key || '').trim() || slug(row.label)
  const g = d.goal
  const fields = rows.map((x, j) => (j === i ? r.spec : x))
  let goal = r.move && g?.basis === 'field' && key && g.key === key ? moveGoal(g, r.move) : g
  const before = { rollups: d.config?.rollups, fields: rows }
  const after = { rollups: d.config?.rollups, fields }
  if (g?.basis === 'rollup') goal = moveRollupGoal(g, before, after, system)
  // Metrics: one on the column, or on a total worked out from it, moves as
  // the goal would; a ratio dividing it loses its target when what it
  // measures changes (a pace is no longer a pace); counts stay.
  let metrics = d.metrics
  if (r.move && key) metrics = moveMetricGoals(metrics, (m) => m.basis === 'field' && m.field === key, r.move)
  metrics = moveMetricGoals(metrics, (m) => m.basis === 'rollup', rollupMove(before, after, system))
  if (key && (columnMeasure(row, { system })?.dimension || null) !== (columnMeasure(r.spec, { system })?.dimension || null)) {
    metrics = dropMetricGoals(metrics, (m) => m.basis === 'ratio' && (m.field === key || m.over === key))
  }
  return { ...d, config: { ...d.config, fields }, goal, ...withMetrics(d, metrics) }
}

/* ---- how precise a measured one is (D-54) -------------------------------------
   Its owner's choice of places, for reading and typing alone: no entry ever
   changes, so it stays open once logged. Fewer places round what is set in
   the form itself (the goal, its targets, the quick picks), as a typed
   unit's precision does, so a goal never reads as one figure and asks for
   another ("2.5 L" read as 3). */

// A spec (an amount's config, a column's row) with `places` chosen for its
// unit: no `precision` key for the unit's own.
function withPlaces(spec, { unit, dimension }, places) {
  const { precision: _was, ...rest } = spec
  const precision = U.precisionFor(unit, places, dimension)
  return precision ? { ...rest, precision } : rest
}

// A stored figure → the one it reads as at `places`, the same integer when it
// reads so already. One that would read 0 goes to the smallest it can show.
function roundedTo({ unit, measure, places: from }, places) {
  const at = (n, p) => Number(n.toFixed(p))
  return (v) => {
    const read = U.storedToDisplay(v, measure, { unit })
    if (read == null) return v
    const shown = at(read, from)
    const next = at(read, places) || (shown ? Math.sign(shown) * 10 ** -places : 0)
    return next === shown ? v : U.displayToStored(next, measure, { unit })
  }
}

// Quick picks at `places`: one that reads 0 there goes, and one that reads as
// another before it does.
function picksAt(rows, places) {
  const seen = new Set()
  return roundPresets(rows, places).filter((p) => {
    const n = Number(p?.value)
    if (String(p?.value ?? '').trim() === '' || !Number.isFinite(n)) return true
    const id = `${p.op}|${n}`
    if (n === 0 || seen.has(id)) return false
    seen.add(id)
    return true
  })
}

/**
 * How precise a measured amount is read and typed (`places`, one of
 * units.placesOffered), in the unit it is picked in.
 */
export function setPlaces(d, places, { system = U.viewerSystem() } = {}) {
  const dm = draftMeasure(d, { system })
  if (!dm || places === dm.places || !U.placesOffered(dm.unit, dm.dimension).includes(places)) return d
  const config = withPlaces(d.config, dm, places)
  if (places > dm.places) return { ...d, config }
  const round = roundedTo(dm, places)
  if (Array.isArray(config.presets)) config.presets = picksAt(config.presets, places)
  return { ...d, config, goal: moveGoal(d.goal, round), ...withMetrics(d, moveMetricGoals(d.metrics, onAmount, round)) }
}

/** The same for a form's number column (`rowId`), and a goal or a metric's target on it. */
export function setColumnPlaces(d, rowId, places, { system = U.viewerSystem() } = {}) {
  const rows = d?.config?.fields
  const row = Array.isArray(rows) ? rows.find((r) => r && r.id === rowId) : null
  const cm = columnMeasure(row, { system })
  if (!cm || places === cm.places || !U.placesOffered(cm.unit, cm.dimension).includes(places)) return d
  const config = { ...d.config, fields: rows.map((r) => (r === row ? withPlaces(row, cm, places) : r)) }
  const key = rowKey(row)
  if (places > cm.places || !key) return { ...d, config }
  const round = roundedTo(cm, places)
  const goal = d.goal?.basis === 'field' && d.goal.key === key ? moveGoal(d.goal, round) : d.goal
  return { ...d, config, goal, ...withMetrics(d, moveMetricGoals(d.metrics, (m) => m.basis === 'field' && m.field === key, round)) }
}

const rowKey = (r) => String(r?.key || '').trim() || slug(r?.label)

// The places a free-text column's figures are stored at: its own for a
// number or a duration, whole for the rest (their rows keep a hidden one).
const columnPlaces = (r) => (!r?.type || r.type === 'number' || r.type === 'duration' ? clamp6(r?.scale) : 0)
const storesFigures = (r) => NUMERIC_FIELD_TYPES.includes(r?.type || 'number')

// A goal on a total, re-written from what the total measured (`was`, a
// dimension or null) to what it measures now, so it reads the same figure.
// A rollup goal is stored at scale 0 (trackerSettings.js#goalScaleOf): the
// total itself for free text, its base unit (grams) once it measures, read
// in the owner's system (a total never carries a pin).
function moveTotalGoal(goal, was, now, system) {
  if (was === now) return goal
  const read = was ? (v) => U.toDisplay(v, U.pickedUnit({ dimension: was }, system)) : (v) => v
  const write = now ? (x) => Math.round(U.toBase(x, U.pickedUnit({ dimension: now }, system))) : (x) => Math.round(x)
  return moveGoal(goal, (v) => write(read(v)))
}

// A goal on a total whose inferred dimension (dataset.js#inferRollupDimension)
// changes between `before` and `after` (each `{ rollups, fields }`: a
// column's measure, type or removal, or the total's own expression), moved
// with it. A total that doesn't work out measures nothing.
function moveRollupGoal(goal, before, after, system) {
  const find = (side) => (side.rollups || []).find((x) => x && rowKey(x) === goal.key)
  const a = find(before)
  const b = find(after)
  if (!a || !b) return goal
  return moveTotalGoal(goal, inferRollupDimension(a.expr, before.fields), inferRollupDimension(b.expr, after.fields), system)
}

// moveMetricGoals' `fn` for a metric on a total: its target moved as a main
// goal on that total would be (both are stored at scale 0).
const rollupMove = (before, after, system) => (v, m) => moveRollupGoal({ type: 'reach', key: m.field, targetValue: v }, before, after, system).targetValue

/**
 * What a stored free amount (`value`, its record) needs re-written when it
 * goes from `from` to `to` decimals, so everything stored at its precision
 * reads the same: `{ goal?, metrics?, presets?, entry? }`, only what moves.
 * A count's figures stay, and a figure that isn't a number is left as it is.
 */
export function rescaleAmount(value, from, to) {
  const v = value || {}
  const out = {}
  const move = (n) => toStored(fromStored(n, from), to)
  if (from === to) return out
  const goal = moveGoal(v.goal, move)
  if (!sameValue(goal, v.goal)) out.goal = goal
  const metrics = moveMetricGoals(v.metrics, onAmount, move)
  if (metrics !== v.metrics) out.metrics = metrics
  const presets = moveStoredPicks(v.presets, move)
  if (!sameValue(presets, v.presets)) out.presets = presets
  const entry = moveEntry(v.entry, move)
  if (!sameValue(entry, v.entry)) out.entry = entry
  return out
}

/** A goal's scaled figures read at `from` decimals, written at `to`. */
export function rescaleGoal(goal, from, to) {
  if (!goal || from === to) return goal
  return { ...mapGoalFigures(goal, (v) => toStored(fromStored(v, from), to)) }
}

/* ==========================================================================
   What stops Next, and the steps
   ========================================================================== */

/** The toast once a tracker is made; one whose past waits for a connection names the control in its settings. */
export function madeWords(tracker, { deferredImport = false } = {}) {
  const ready = `${tracker?.value?.name || 'Your tracker'} is ready.`
  if (!deferredImport) return ready
  const library = libraryOf(tracker)
  return `${ready} ${library ? LIBRARY_WORDS[library].importLabel : 'Bring in past history'} from its settings once you’re back online.`
}

/**
 * What stops the tracker being created, in words for the button ('' when
 * nothing does): `trackerDraft.blockerFor`, plus what the editors here can
 * leave half done (a rating whose top is not above its bottom, a connection
 * with nothing to count). `privacy` (what a column's Who can see it reads):
 * a workout's heart rate column offered there waits for its answer (D-35).
 *
 * `emoji: false` leaves out the emoji a new tracker has to have (D-37): a
 * tracker's settings, where one made before it, or by another app, saves
 * as it is.
 */
export function createBlocker(d, { goal = true, emoji = true, privacy = null } = {}) {
  // A workout: its sport, then a column, before anything else.
  const w = workoutBlocker(d)
  if (w) return w
  // From another app: where it counts from comes first on its step (choosing
  // one names it), so it is asked before the name, in the form's own words.
  if (kindOf(d) === 'auto') {
    const why = connectionBlocker(d.connection || {})
    if (why) return `${why} to continue`
  }
  // One kept in another app is public there (D-31: its app's records are,
  // and a space tracker could never name them).
  if (libraryOf(d) && d.space) return `${libraryOf(d) === 'coffee' ? 'Coffee' : 'Books and films'} can’t go in a private space`
  const base = blockerFor(d)
  if (base) return base
  // Every new tracker has an emoji of its own (D-37); asked after its name,
  // whose words the picker suggests from.
  if (emoji && !emojiOf(d?.icon)) return EMOJI_BLOCKER
  if (d?.substrate === 'number' && d.inputMethod === 'rating') {
    const r = d.config?.rating
    if (r && !cleanRating(r)) return 'Make the top of the range higher than the bottom'
  }
  if (d?.substrate === 'dataset') {
    const rows = d.config?.fields || []
    const keys = numericFieldKeys(rows)
    // A total that no longer works out would be dropped without a word.
    for (const r of d.config?.rollups || []) {
      const label = String(r.label || '').trim()
      const expr = String(r.expr || '').trim()
      if (!label && !expr) continue
      if (!expr || !isValidExpr(expr, keys)) return `Fix how ${label || 'the total'} is worked out, or remove it`
    }
    // A goal bound to a column or a total that is gone measures nothing.
    const g = d.goal
    if (g?.type && (g.basis === 'field' || g.basis === 'rollup')) {
      const live = g.basis === 'field' ? keys : (serializeRollups(d.config?.rollups || [], keys) || []).map((r) => r.key)
      if (!live.includes(g.key)) return 'Choose what the goal measures'
    }
  }
  const heart = heartToPick(d, privacy)
  if (heart) return pickHeartWords(heart.label)
  // A checkpoint has to come before the goal and its date (D-30); New
  // tracker asks it on the goal step, after Details.
  if (goal && checkpointProblemCount(d?.goal)) return checkpointBlocker(d.goal)
  return ''
}

/** What stops Next or Save while a checkpoint is marked (D-30). */
export const CHECKPOINT_BLOCKER = 'Fix the marked checkpoint to continue'

/** The blocker for a goal's marked checkpoints, by how many ('' for none). */
export function checkpointBlocker(goal) {
  const n = checkpointProblemCount(goal)
  if (!n) return ''
  return n === 1 ? CHECKPOINT_BLOCKER : `Fix the ${n} marked checkpoints to continue`
}

/**
 * What stops Save on a tracker's settings ('' when nothing): the create
 * rules, worded for saving, and a column that holds data left without a
 * name (a blank name would delete it, and what it holds with it).
 *
 * @param {object} d  the edited draft
 * @param {{ storedKeys?: Set<string>, privacy?: object }} [ctx]  the keys of
 *   the stored columns, and what a column's Who can see it reads
 */
export function settingsBlocker(d, { storedKeys = new Set(), privacy = null } = {}) {
  if (!String(d?.name || '').trim()) return 'Name it to save'
  // The cause first: a blank name would delete the column (and break what
  // is worked out from it).
  const rows = d?.substrate === 'dataset' ? d.config?.fields || [] : d?.substrate === 'game' ? d.config?.roundFields || [] : []
  if (rows.some((r) => r.key && storedKeys.has(r.key) && !String(r.label || '').trim())) return 'Name every column that holds data'
  return createBlocker(d, { emoji: false, privacy }).replace(/ to continue$/, ' to save')
}

/**
 * The stored columns and totals a settings Save would remove (their names),
 * so the page can say so before it writes. A total goes when it is removed
 * or when a column it is worked out from goes. `metrics` names the stored
 * metrics the Save would break (D-26: a column, a total or a time category
 * one reads is going), for any substrate; [] when none.
 *
 * @returns {{ columns: string[], totals: string[], metrics: string[] }}
 */
export function removedParts(tracker, draft) {
  const v = tracker?.value || {}
  const metrics = brokenMetrics(tracker, draft)
  if (draft?.substrate === 'game') {
    // A game's score columns: matches scored in a removed one keep it, but it shows nowhere.
    const keys = new Set(serializeFields(draft.config?.roundFields || []).map((f) => f.key))
    return { columns: (v.roundFields || []).filter((f) => f?.key && !keys.has(f.key)).map((f) => f.label || f.key), totals: [], metrics }
  }
  if (draft?.substrate !== 'dataset') return { columns: [], totals: [], metrics }
  const rows = draft.config?.fields || []
  const keys = new Set(serializeFields(rows).map((f) => f.key))
  const totals = new Set((serializeRollups(draft.config?.rollups || [], numericFieldKeys(rows)) || []).map((r) => r.key))
  return {
    columns: (v.fields || []).filter((f) => !keys.has(f.key)).map((f) => f.label || f.key),
    totals: (v.rollups || []).filter((r) => !totals.has(r.key)).map((r) => r.label || r.key),
    metrics,
  }
}

// The names of the stored metrics a Save would break: each one the draft
// still holds (by key) that computes on the stored tracker and wouldn't on
// the tracker the draft saves (a column, a total or a time category it reads
// is going). It is saved as it is (never silently dropped); its row says so.
function brokenMetrics(tracker, draft) {
  const stored = Array.isArray(tracker?.value?.metrics) ? tracker.value.metrics.filter(isObject) : []
  if (!stored.length || !Array.isArray(draft?.metrics) || !draft.metrics.length) return []
  const built = buildFields(draft)
  if (!built.metrics) return []
  // The record as Save leaves it: a list the draft no longer writes (no totals left) is gone.
  const value = { ...(tracker.value || {}), ...built }
  if (!('rollups' in built)) delete value.rollups
  const after = { ...tracker, value }
  const now = new Map(built.metrics.map((m) => [m.key, m]))
  const out = []
  for (const s of stored) {
    const key = String(s.key ?? '').trim()
    const m = key ? now.get(key) : null
    if (!m || isBrokenMetric(tracker, s) || !isBrokenMetric(after, m)) continue
    out.push(m.label || String(s.label || '').trim() || key)
  }
  return out
}

const IDENT = /[A-Za-z_][A-Za-z0-9_]*/g

/**
 * New columns for a form, keeping what points at them: a new column's key
 * follows its name, so when one is renamed the totals worked out from it and
 * a goal bound to it follow the new key (a stored column keeps its key).
 *
 * What a column measures (D-24) changes through `setColumnMeasure`, except
 * when its type changes or it goes (the editor then drops its measure): a
 * goal bound to it, or to a total worked out from it, moves the way the
 * Measures control's Something else would move it, so it reads the same
 * figure, and the column's free-text unit comes back as Something else
 * gives it. A free-text column at another precision keeps what a goal or a
 * target on it reads, stored at the new one.
 */
export function setColumns(draft, rows, { system = U.viewerSystem() } = {}) {
  const prev = draft?.config?.fields || []
  const before = new Map(prev.filter((r) => r.id).map((r) => [r.id, rowKey(r)]))
  const moved = new Map()
  for (const r of rows || []) {
    const was = before.get(r.id)
    const now = rowKey(r)
    if (was && now && was !== now) moved.set(was, now)
  }
  const g0 = draft?.goal || null
  let goal = g0
  // A column that measured and doesn't now: what Something else gives it.
  const prevById = new Map(prev.filter((r) => r?.id).map((r) => [r.id, r]))
  let goalMove = null
  // The same move for a metric on such a column, by the column's old key.
  const columnMoves = new Map()
  let lost = false
  const moves = (old, fn) => {
    const key = rowKey(old)
    if (!fn || !key) return
    columnMoves.set(key, fn)
    if (g0?.basis === 'field' && g0.key === key) goalMove = fn
  }
  const mapped = (rows || []).map((r) => {
    const old = r?.id ? prevById.get(r.id) : null
    if (!old || columnMeasure(r, { system })) return r
    if (!columnMeasure(old, { system })) {
      // Free text at another precision: what a goal on it reads stays.
      const from = columnPlaces(old)
      const to = columnPlaces(r)
      if (from !== to && storesFigures(old) && storesFigures(r)) moves(old, (v) => toStored(fromStored(v, from), to))
      return r
    }
    const back = remeasure(old, '', null, system)
    if (!back) return r
    lost = true
    const places = columnPlaces(r.scale == null ? { ...r, scale: back.spec.scale } : r)
    moves(old, places === back.roundTo ? back.move : (v) => toStored(fromStored(back.move(v), back.roundTo), places))
    let out = r
    if (r.scale == null) out = { ...out, scale: back.spec.scale }
    // A duration column has a unit of its own; the others read none until they are a number again.
    if (r.type !== 'duration' && !String(r.unit || '').trim()) out = { ...out, unit: back.spec.unit }
    return out
  })
  const next = lost ? mapped : rows
  let config = { ...(draft?.config || {}), fields: next }
  if (moved.size) {
    if (Array.isArray(config.rollups)) {
      config.rollups = config.rollups.map((r) => ({ ...r, expr: String(r.expr || '').replace(IDENT, (w) => moved.get(w) || w) }))
    }
    if (goal?.basis === 'field' && moved.has(goal.key)) goal = { ...goal, key: moved.get(goal.key) }
  }
  if (goalMove) goal = moveGoal(goal, goalMove)
  const totalsBefore = { rollups: draft?.config?.rollups, fields: prev }
  const totalsAfter = { rollups: config.rollups, fields: next }
  if (goal?.basis === 'rollup') goal = moveRollupGoal(goal, totalsBefore, totalsAfter, system)
  const metrics = columnsMetrics(draft?.metrics, { prev, next, moved, columnMoves, before: totalsBefore, after: totalsAfter, system })
  return { ...draft, config, goal, ...withMetrics(draft, metrics) }
}

// What a type or a measure is, for a ratio's target: it is seconds per metre
// or metres per second only while both columns stay what they were.
const columnIs = (row, system) => `${row?.type || 'number'}|${columnMeasure(row, { system })?.dimension || ''}`

// setColumns for metrics: a ratio dividing a column whose type or measure
// changed loses its target; one on a column that stopped measuring moves as
// the main goal does; renamed new columns are followed (a column's metric
// and a ratio's two columns); one on a total moves as a goal on it would.
function columnsMetrics(metrics, { prev, next, moved, columnMoves, before, after, system }) {
  if (!Array.isArray(metrics) || !metrics.length) return metrics
  const nextById = new Map((next || []).filter((r) => r?.id).map((r) => [r.id, r]))
  const changed = new Set()
  for (const old of prev) {
    const now = old?.id ? nextById.get(old.id) : null
    if (now && rowKey(old) && columnIs(old, system) !== columnIs(now, system)) changed.add(rowKey(old))
  }
  let out = dropMetricGoals(metrics, (m) => m.basis === 'ratio' && (changed.has(m.field) || changed.has(m.over)))
  for (const [key, fn] of columnMoves) out = moveMetricGoals(out, (m) => m.basis === 'field' && m.field === key, fn)
  if (moved.size) {
    let renamed = false
    const list = out.map((m) => {
      if (!isObject(m) || (m.basis !== 'field' && m.basis !== 'ratio')) return m
      const field = moved.get(m.field)
      const over = m.basis === 'ratio' ? moved.get(m.over) : undefined
      if (!field && !over) return m
      renamed = true
      return { ...m, ...(field ? { field } : {}), ...(over ? { over } : {}) }
    })
    if (renamed) out = list
  }
  return moveMetricGoals(out, (m) => m.basis === 'rollup', rollupMove(before, after, system))
}

/**
 * New totals for a form; a goal bound to a renamed new total follows its
 * key, and one whose total now measures otherwise (its expression changed
 * what `dataset.inferRollupDimension` reads, D-24) moves with it, so it
 * reads the same figure.
 */
export function setTotals(draft, rows, { system = U.viewerSystem() } = {}) {
  const prev = draft?.config?.rollups || []
  const before = new Map(prev.filter((r) => r.id).map((r) => [r.id, rowKey(r)]))
  let goal = draft?.goal || null
  if (goal?.basis === 'rollup') {
    const wasRow = prev.find((r) => r && rowKey(r) === goal.key)
    for (const r of rows || []) {
      const was = before.get(r.id)
      const now = rowKey(r)
      if (was && was === goal.key && now && now !== was) goal = { ...goal, key: now }
    }
    const nowRow = (wasRow?.id && (rows || []).find((r) => r && r.id === wasRow.id)) || (rows || []).find((r) => r && rowKey(r) === goal.key)
    if (wasRow && nowRow) {
      const fields = draft?.config?.fields || []
      goal = moveTotalGoal(goal, inferRollupDimension(wasRow.expr, fields), inferRollupDimension(nowRow.expr, fields), system)
    }
  }
  const metrics = totalsMetrics(draft, prev, rows, before, system)
  return { ...draft, config: { ...(draft?.config || {}), rollups: rows }, goal, ...withMetrics(draft, metrics) }
}

// setTotals for metrics: a metric on a renamed new total follows its key,
// and its target moves as a goal on that total would (moveTotalGoal) when
// the total now measures otherwise.
function totalsMetrics(draft, prev, rows, before, system) {
  const metrics = draft?.metrics
  if (!Array.isArray(metrics) || !metrics.some((m) => isObject(m) && m.basis === 'rollup')) return metrics
  const fields = draft?.config?.fields || []
  let changed = false
  const out = metrics.map((m) => {
    if (!isObject(m) || m.basis !== 'rollup') return m
    const wasRow = prev.find((r) => r && rowKey(r) === m.field)
    let key = m.field
    for (const r of rows || []) {
      const was = before.get(r?.id)
      const now = rowKey(r)
      if (was && was === m.field && now && now !== was) key = now
    }
    let next = key !== m.field ? { ...m, field: key } : m
    const nowRow = (wasRow?.id && (rows || []).find((r) => r && r.id === wasRow.id)) || (rows || []).find((r) => r && rowKey(r) === key)
    if (wasRow && nowRow) {
      const [moved] = moveMetricGoals([next], () => true, (v) => moveTotalGoal({ type: 'reach', targetValue: v }, inferRollupDimension(wasRow.expr, fields), inferRollupDimension(nowRow.expr, fields), system).targetValue)
      next = moved
    }
    if (next !== m) changed = true
    return next
  })
  return changed ? out : metrics
}

/**
 * A yes or no's direction (create): something to do or to stop. It is not
 * stored; it seeds the habit goal, so a goal still at the other direction's
 * default (or none yet) moves with it: a daily streak to do, a daily limit
 * of 0 to stop.
 */
export function setPolarity(draft, polarity) {
  const p = polarity === 'bad' ? 'bad' : 'good'
  const d = { ...draft, config: { ...(draft?.config || {}), polarity: p } }
  const defaults = ['good', 'bad'].map((x) => withDefaultGoal({ ...draft, goal: null, config: { ...(draft?.config || {}), polarity: x } }).goal)
  if (!draft?.goal || defaults.some((g) => g && sameValue(g, draft.goal))) return withDefaultGoal({ ...d, goal: null })
  return d
}

/** A copy's name: "Run copy", held to the lexicon's 100 graphemes (200 bytes). */
export function copyName(name) {
  const base = String(name || '').trim() || 'Tracker'
  return `${clampText(base, 95, 195).trimEnd()} copy`
}

/**
 * The kind of space a tracker (its `space`, or New tracker's destination)
 * is in, for its areas (D-27): null (the public repo), 'personal' (the
 * account's private space, Just you) or 'group' (a group's).
 */
export function areaSpaceKind(space) {
  if (!space) return null
  return isPersonalSpaceUri(typeof space === 'string' ? space : space?.space) ? 'personal' : 'group'
}

/**
 * Why a tracker in a space can't be in an area (D-27), drawn in place of
 * the choices: one in a group's space (no record of an area may name it;
 * the store's refusal says the same), and one in the personal space where
 * its area's private part can't be written.
 */
export const AREA_CHOICE_NOTES = Object.freeze({
  group: 'A tracker in a group or circle can’t be in an area.',
  personal: 'Your private space isn’t available here, so this tracker can’t join an area.',
})

/**
 * The areas a tracker can be in (D-27; the record is a folder): the
 * account's own areas, never a group's descriptor folder (a space's name,
 * not an area) nor any folder kept in a space. A public tracker gets them
 * all; one kept in the personal space gets them only where its area's
 * private part can be written (`partSpace`: the store's privatePartSpace(),
 * null where it can't; utils/areas.js#canJoinArea); one in a group's space
 * gets none. New tracker has no tracker yet and passes its destination's
 * kind as `inSpace` (false, 'personal' or 'group'; true is a space of
 * unknown kind, so none).
 */
export function folderChoices(folders, { tracker = null, inSpace = false, partSpace = null } = {}) {
  const areas = areaFolders(folders).filter((f) => f?.uri && !f.space)
  if (tracker) return canJoinArea(tracker, { partSpace }) ? areas : []
  if (!inSpace) return areas
  return inSpace === 'personal' && !!partSpace && isPersonalSpaceUri(partSpace) ? areas : []
}

/** The four steps (DD4's StepList; the FocusBar's "2 of 4" on a phone). */
export const STEPS = [
  { id: 'kind', path: '', title: 'What kind', hint: '' },
  { id: 'details', path: 'details', title: 'Details', hint: '' },
  { id: 'goal', path: 'goal', title: 'Goal', hint: 'Optional' },
  { id: 'who', path: 'who', title: 'When and who', hint: 'Check-in and sharing' },
]

/** The one page with every setting (D-15). */
export const ONE_PAGE = 'all'

/** The step a `/trackers/new/<rest>` path is on: a STEPS id, 'all', or null for an unknown path. */
export function stepForPath(rest) {
  const r = String(rest || '').replace(/^\/+|\/+$/g, '')
  if (r === ONE_PAGE) return ONE_PAGE
  const st = STEPS.find((x) => x.path === r)
  return st ? st.id : null
}

/** The path under `/trackers/new` for a step id ('' for the first). */
export function pathForStep(id) {
  if (id === ONE_PAGE) return ONE_PAGE
  return STEPS.find((x) => x.id === id)?.path ?? ''
}

/** What stops a step's Next ('' when nothing). The last step never blocks; the goal step only on a marked checkpoint. */
export function stepBlocker(stepId, d, { privacy = null } = {}) {
  // A workout's sport is asked in step 1 too (its columns are Details').
  if (stepId === 'kind') return d?.substrate ? workoutBlocker(d, { columns: false }) : 'Pick a kind to continue'
  if (stepId === 'details') return createBlocker(d, { goal: false, privacy })
  if (stepId === 'goal') return checkpointBlocker(d?.goal)
  return ''
}

/**
 * The furthest step a draft may open: the first one whose Next is blocked,
 * so a cold link to "/trackers/new/goal" with no kind chosen starts at the
 * beginning instead of on a page with nothing to show.
 */
export function reachableStep(stepId, d, { privacy = null } = {}) {
  const want = STEPS.findIndex((x) => x.id === stepId)
  if (want < 0) return 'kind'
  for (let i = 0; i < want; i++) if (stepBlocker(STEPS[i].id, d, { privacy })) return STEPS[i].id
  return stepId
}

/** The words under a done step ("An amount", "A workout · Run", "Run", "20 km a week, in total", "Off your profile"). */
export function stepValue(stepId, d, { visibility, space } = {}) {
  if (stepId === 'kind') {
    const title = kindById(kindOf(d))?.title || ''
    const sport = kindOf(d) === 'workout' ? getSport(d.config?.sport) : null
    return sport ? `${title} · ${sport.label}` : title
  }
  if (stepId === 'details') return (d?.name || '').trim()
  if (stepId === 'goal') return d?.goal?.type ? goalLineFor(d.goal, shapeOf(d)) : 'No goal'
  if (stepId === 'who') return space ? 'A private space' : VISIBILITY[visibility || d?.visibility || 'unlisted']?.title || ''
  return ''
}

/* ==========================================================================
   Ideas (the onboarding presets, searched by name)
   ========================================================================== */

const norm = (s) =>
  String(s || '')
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[̀-ͯ]/g, '')

/**
 * Presets matching a typed idea ("water", "sleep", "guitar"), best first:
 * a name that starts with the word, then one that contains it, then a match
 * in its unit, blurb or categories. Each preset appears once.
 *
 * @param {string} query
 * @param {Record<string, object>|object[]} presets  `onboardingPresets.PRESETS`
 * @returns {object[]} presets (at most `limit`)
 */
export function searchIdeas(query, presets, limit = 6) {
  const q = norm(query).trim()
  if (q.length < 2) return []
  const list = Array.isArray(presets) ? presets : Object.values(presets || {})
  const seen = new Set()
  const scored = []
  for (const p of list) {
    if (!p?.name || !p.substrate) continue
    const name = norm(p.name)
    if (seen.has(name)) continue
    const words = name.split(/[^a-z0-9]+/)
    let score = 0
    if (name.startsWith(q)) score = 4
    else if (words.some((w) => w.startsWith(q))) score = 3
    else if (name.includes(q)) score = 2
    else {
      const rest = norm([p.unit, p.blurb, p.description, ...(p.categories || []), ...(p.vocabulary || [])].filter(Boolean).join(' '))
      if (rest.includes(q)) score = 1
    }
    if (!score) continue
    seen.add(name)
    scored.push({ p, score })
  }
  scored.sort((a, b) => b.score - a.score || a.p.name.length - b.p.name.length || a.p.name.localeCompare(b.p.name))
  return scored.slice(0, limit).map((x) => x.p)
}

/** An idea → a draft to carry on from (its name, colour, settings and goal). */
export function draftFromIdea(preset, { now = new Date() } = {}) {
  const d = draftFromPreset(preset, { now })
  return d ? seedConfig(d) : null
}

/** "An amount · km": what an idea is, in the kinds' words, for its row. */
export function ideaWords(preset) {
  const d = draftFromPreset(preset)
  if (!d) return ''
  const kind = kindById(kindOf(d))?.title || ''
  // A measured idea names the unit its owner will type ("· km", "· mi"), never the base one.
  const dm = draftMeasure(d)
  const unit = dm ? dm.unit : (d.config?.unit || '').trim()
  return unit ? `${kind} · ${unit}` : kind
}

/**
 * What an idea will be, in a line (D-60): its kind and its goal, "A count ·
 * 8 times a day", "A workout · 500 km in all by 31 Dec", "Kept in Bookhive ·
 * 24 books from 1 Jan to 31 Dec" (Books and Films say where they are kept:
 * their records are public there whatever else is picked). With no goal it
 * is `ideaWords` ("An amount · kg", "Notes"). `kind: false` leaves the kind
 * out, under a heading that names it: "8 times a day", and '' with no goal,
 * where the row says what the idea is for instead (its `blurb`).
 *
 * @param {object} preset  a catalogue preset (REAL figures)
 * @param {{ now?: Date, kind?: boolean }} [opts]  `now` dates a goal for the year
 */
export function ideaLine(preset, { now = new Date(), kind = true } = {}) {
  const d = draftFromPreset(preset, { now })
  if (!d) return ''
  const k = kindOf(d)
  const goal = d.goal ? goalLineFor(d.goal, shapeOf(d), { now }) : ''
  if (!goal) return kind ? ideaWords(preset) : ''
  if (!kind) return goal
  const lead = LIBRARY_IDS.includes(k) ? kindById(k)?.sub : kindById(k)?.title
  return lead ? `${lead} · ${goal}` : goal
}

// Which of New tracker's kinds a catalogue preset is, without building it.
function presetKind(p) {
  if (!p?.substrate) return null
  if (p.substrate === 'number') {
    if (p.connection) return libraryOf({ substrate: 'number', connection: p.connection }) || 'auto'
    return p.inputMethod === 'toggle' ? 'yesno' : p.inputMethod === 'counter' ? 'count' : p.inputMethod === 'rating' ? 'rating' : 'amount'
  }
  if (p.substrate === 'time') return 'time'
  if (p.substrate === 'list') return 'notes'
  if (p.substrate === 'dataset') return p.entryMode === 'workout' ? 'workout' : 'form'
  return p.substrate === 'project' || p.substrate === 'game' ? p.substrate : null
}

// A workout asks its sport and Books, Films and Coffee are one tracker each, so
// those kinds list no ideas of their own.
const KINDS_WITHOUT_IDEAS = new Set(['workout', ...LIBRARY_IDS])

/** How many of a kind's ideas New tracker lists before "Show n more". */
export const IDEAS_SHOWN = 5

/**
 * The catalogue's ideas of a kind (D-60), for New tracker to list under the
 * kind picked: `presets` (`onboardingPresets.SEARCH_PRESETS`) of that kind,
 * in the catalogue's order, each name once. [] for a kind that lists none
 * (a workout, Books, Films) or an unknown one.
 */
export function ideasForKind(kindId, presets) {
  if (!kindId || KINDS_WITHOUT_IDEAS.has(kindId)) return []
  const list = Array.isArray(presets) ? presets : Object.values(presets || {})
  const seen = new Set()
  const out = []
  for (const p of list) {
    if (!p?.name || presetKind(p) !== kindId) continue
    const name = norm(p.name)
    if (seen.has(name)) continue
    seen.add(name)
    out.push(p)
  }
  return out
}

/** "Ideas for a count": the heading over a kind's ideas. */
export function kindIdeasTitle(kindId) {
  const k = kindById(kindId)
  if (!k) return 'Ideas'
  return kindId === 'auto' ? 'Ideas that log themselves' : `Ideas for ${k.title.replace(/^(A|An|Yes|Time|Notes)\b/, (w) => w.toLowerCase())}`
}

/** "Show 12 more": the button under a kind's first ideas. */
export const moreIdeasWords = (n) => `Show ${n} more`

/* ==========================================================================
   The shape the editors and the preview read
   ========================================================================== */

/**
 * What a count's tap does, as its settings say it: "Each tap adds 1", "Each
 * tap adds 5 pages". A sentence, never a figure on its own beside the unit:
 * under a tracker's name that read as its goal ("rides 26"). A unit is its
 * owner's word, so beside a 1 it is left out (addSheet.loggedWords).
 */
export function tapAddsWords(draft) {
  const step = tapStep(draft)
  const unit = (draft?.config?.unit || '').trim()
  return `Each tap adds ${formatNum(step)}${unit && step !== 1 ? ` ${unit}` : ''}`
}

/** What a count's tap adds, as the record will hold it: a whole number, 1 or more. */
export const tapStep = (draft) => Math.max(1, Math.floor(Number(draft?.config?.step) || 1))

/**
 * What a draft serializes to, as the goal editor and the preview read it:
 * `{ substrate, inputMethod, name, unit, scale, rating, fields, rollups,
 * presets, categories, vocabulary, milestones, connection }` (stored shapes,
 * scaled presets).
 */
export function shapeOf(d) {
  if (!d?.substrate) return { substrate: null }
  const v = buildFields(d)
  return {
    substrate: d.substrate,
    inputMethod: d.substrate === 'dataset' ? 'form' : d.inputMethod || null,
    name: v.name || '',
    unit: v.unit || '',
    scale: v.scale || 0,
    rating: v.rating || (d.inputMethod === 'rating' ? { min: 1, max: 5 } : null),
    fields: v.fields || v.roundFields || [],
    rollups: v.rollups || [],
    presets: v.presets || [],
    categories: v.categories || [],
    vocabulary: v.vocabulary || [],
    milestones: v.milestones || [],
    connection: v.connection || null,
    step: v.entry?.step || 1,
    // A measured amount (D-24): what it measures and the owner's pin, as the record will hold them.
    ...(v.dimension ? { dimension: v.dimension } : {}),
    ...(v.unitOverride ? { unitOverride: v.unitOverride } : {}),
    ...(v.precision ? { precision: v.precision } : {}),
    // A workout (D-28): its mode and sport, which its words and its distance's units read.
    ...(v.entryMode === 'workout' ? { entryMode: 'workout', ...(v.sport ? { sport: v.sport } : {}) } : {}),
  }
}

// A workout shape's distance unit as its owner reads it ("km", "mi"; a swim's
// or a row's "m" or "yd"), whether or not its distance column is on.
function workoutDistanceUnit(s) {
  const fields = (s.fields || []).some((f) => f?.key === 'distance') ? s.fields : [...(s.fields || []), workoutField('distance', s.sport ?? null)]
  return figureUnit({ entryMode: 'workout', sport: s.sport, fields }, { field: 'distance', owner: true })
}

/**
 * The question a check-in asks when the tracker has no prompt of its own
 * ("How far did you run?" is typed; this is the stand-in from the name), in
 * the check-in card's own words (`checkinFlow.questionFor`), so the preview
 * says what the card will.
 */
export function questionFor(shape) {
  const value = {
    name: (shape?.name || '').trim() || 'It',
    // A measured amount asks in its owner's unit ("How many km today?").
    unit: figureUnit(shape || {}, { owner: true }),
    inputMethod: shape?.inputMethod || undefined,
    vocabulary: shape?.vocabulary || [],
    // A workout asks in its sport's words ("Did you run today?").
    ...(shape?.entryMode === 'workout' ? { entryMode: 'workout', ...(shape.sport ? { sport: shape.sport } : {}) } : {}),
  }
  return cardQuestion({ substrate: shape?.substrate, value })
}

const zero = (scale) => formatFixed(0, clamp6(scale))

/**
 * The live preview (DD4 "How it will look"): the card the check-in will show,
 * the row in your list and the tile on your board, as plain values.
 *
 * @returns {{ name, color, question, card: { kind, value?, unit?, picks?, words?, rows? },
 *   row: { subtitle, action }, tile: { value, unit, note?, chart, max?, steps?, done? } }}
 *   tile.max: a count's ring target, the day's (none: the tile draws bars)
 */
export function previewModel(d, { subtitle = 'No goal yet' } = {}) {
  const s = shapeOf(d)
  const name = s.name || 'Your tracker'
  const color = labelOf(d?.color) || 'grey'
  const question = (d?.prompt || '').trim() || questionFor({ ...s, name })
  // A measured amount reads in its owner's unit ("5 km", "0.00 km"). A pick
  // the owner named reads its name, as the real card does
  // (checkinFlow.amountPicks), so the preview never shows other words.
  const unit = figureUnit(s, { owner: true })
  const pickWords = (s.presets || [])
    .slice(0, 2)
    .map((p) => pickName(s, p, { owner: true }) || (measuredFigure(s, fromStored(pickReading(s, p, { owner: true }), s.scale), { owner: true, trim: true }) ?? `${formatNum(fromStored(p.value, s.scale))}${unit ? ` ${unit}` : ''}`))
  const open = isMeasured(s) ? zero(figureDecimals(s, { owner: true })) : zero(s.scale)
  let card = { kind: 'yesno' }
  let action = 'Log'
  let tile = { value: '0', unit: 'this week', chart: 'bars' }
  const k = kindOf(d)
  if (k === 'yesno') {
    card = { kind: 'yesno' }
    action = 'Done'
    tile = { value: '0', unit: 'day streak', chart: 'boxes' }
  } else if (k === 'count') {
    card = { kind: 'count', value: '0', unit, picks: pickWords }
    action = `+${formatNum(s.step || 1)}`
    // The board's rule (boardTiles.tileModel): a ring against the day's
    // target when the goal sets one, else the week's bars.
    const target = paceFor({ substrate: 'number', value: { inputMethod: 'counter', scale: s.scale, goal: d.goal?.type ? d.goal : undefined } })
    tile = target
      ? { value: '0', unit: unit ? `${unit} today` : 'today', chart: 'ring', max: Math.round(target * 10) / 10 }
      : { value: '0', unit: unit ? `${unit} today` : 'today', chart: 'bars' }
  } else if (k === 'amount' || logsItself(k)) {
    const auto = logsItself(k)
    card = auto ? { kind: 'auto', source: s.connection?.collection ? sourceOf(s.connection).name : '' } : { kind: 'amount', value: open, unit, picks: pickWords }
    // Books, Films and Coffee are logged through their sheet: Add, Log
    // (oneTap.js); a book's or a film's tile is the year's count, no chart.
    action = auto && !LIBRARY_WORDS[k] ? '' : LIBRARY_WORDS[k]?.tap || 'Log'
    // One that counts records has nothing to show until it is made and has
    // read them (the connection's own preview has the figures meanwhile).
    tile = auto ? { value: '', unit: '', note: 'Fills in once it’s made', chart: LIBRARIES[k] && !LIBRARIES[k].daily ? 'none' : 'bars' } : { value: open, unit: unit ? `${unit} this week` : 'this week', chart: 'bars' }
  } else if (k === 'rating') {
    const min = Number(s.rating?.min ?? 1)
    const max = Number(s.rating?.max ?? 5)
    const labels = s.rating?.labels || []
    const words = []
    for (let n = min; n <= max && words.length < 10; n++) words.push(labels[n - min] || String(n))
    card = { kind: 'rating', words }
    action = 'Rate'
    tile = { value: '–', unit: 'this week', chart: 'line' }
  } else if (k === 'time') {
    card = { kind: 'time', value: '0:00', picks: (s.categories || []).slice(0, 2) }
    action = 'Start'
    tile = { value: '0m', unit: 'this week', chart: 'bars' }
  } else if (k === 'notes') {
    card = d.inputMethod === 'choice' ? { kind: 'choice', picks: (s.vocabulary || []).slice(0, 3) } : { kind: 'note' }
    action = 'Log'
    tile = { value: '', unit: 'Nothing written yet', chart: 'quote' }
  } else if (k === 'form') {
    card = { kind: 'form', rows: (s.fields || []).slice(0, 4).map((f) => f.label) }
    action = 'Log'
    tile = { value: '0', unit: 'this week', chart: 'session' }
  } else if (k === 'workout') {
    // Its columns in the order every screen draws them; the board reads the
    // week's distance in the sport's units ("0 km this week", a swim's "m").
    card = { kind: 'form', rows: orderedColumns(s).slice(0, 4).map((f) => f.label) }
    action = 'Log'
    tile = { value: '0', unit: `${workoutDistanceUnit(s)} this week`, chart: 'bars' }
  } else if (k === 'game') {
    card = { kind: 'game', rows: (s.fields || []).slice(0, 3).map((f) => f.label) }
    action = 'Open'
    tile = { value: '0', unit: 'played', chart: 'none' }
  } else if (k === 'project') {
    const steps = draftSteps(d)
    const done = steps.filter((m) => m.done).length
    // What is next, not the first three: done steps are behind you.
    card = { kind: 'project', rows: steps.filter((m) => !m.done).slice(0, 3).map((m) => m.title) }
    action = 'Open'
    // No steps yet: the board's own empty tile (boardTiles.tileModel), no figure and no boxes.
    tile = steps.length ? { value: String(done), unit: `of ${steps.length} steps`, chart: 'steps', steps: steps.length, done } : { value: '', unit: '', note: 'No steps yet', chart: 'none' }
  }
  return { name, color, question, card, row: { subtitle, action }, tile }
}

/**
 * New tracker's board tile and list row for one that will log itself, from
 * its connection's preview (connectionForm.previewFacts), so "How it will
 * look" shows what it will count instead of a blank: today's figure, the
 * last seven days as bars, and the row's line ("2 posts today ·
 * automatic"). Without an import it starts counting today (the days before
 * arrive only with "Bring in past history"), so only today's bar is drawn
 * and the note says so. null with no facts yet, or nothing that counts
 * (the tile then says it fills in once it's made).
 *
 * @param {object|null} facts  previewFacts(...)
 * @param {{ connection?: object, unit?: string, importPast?: boolean }} [opts]
 * @returns {null | { value, unit, note, values: (number|null)[], subtitle, summary }}
 */
export function autoPreviewTile(facts, { connection = null, unit = '', importPast = false } = {}) {
  if (!facts || !facts.records || !facts.days) return null
  const words = (n) => figureWords(n, { connection, unit })
  const today = Number(facts.today) || 0
  const last = (facts.last7 || []).length - 1
  const values = (facts.last7 || []).map((v, i) => (importPast || i === last ? (v == null ? null : Number(v) || 0) : null))
  const week = values.reduce((n, v) => n + (v || 0), 0)
  const todayWords = words(today)
  const unitWord = todayWords.slice(formatNum(today).length).trim()
  return {
    value: formatNum(today),
    unit: unitWord,
    note: importPast ? `Today. ${words(week)} in the last 7 days` : 'Today, its first day',
    values,
    subtitle: `${todayWords} today · automatic`,
    summary: importPast ? `${todayWords} today, ${words(week)} in the last 7 days` : `${todayWords} today`,
  }
}

/** A project's line in your list: "9 steps", "5 of 9 steps done", "No steps yet" (its goal is its steps). */
// The draft's own step rows (serializing drops `done`), named ones only.
const draftSteps = (d) => (d?.config?.milestones || []).map((m) => ({ ...m, title: String(m.title || '').trim() })).filter((m) => m.title)

export function projectStepsWords(d) {
  const steps = draftSteps(d)
  if (!steps.length) return 'No steps yet'
  const done = steps.filter((m) => m.done).length
  return done ? `${done} of ${steps.length} steps done` : `${steps.length} ${steps.length === 1 ? 'step' : 'steps'}`
}

/* ==========================================================================
   Goals
   ========================================================================== */

const PERIOD_A = { __proto__: null, day: 'a day', week: 'a week', month: 'a month', year: 'a year', daily: 'a day', weekly: 'a week', monthly: 'a month', yearly: 'a year' }

/**
 * A goal in one line, for the chosen card (D9 "20 km a week, in total") and
 * the step list: "Every day", "3 times a week", "20 km a week, in total",
 * "8 hrs a day on average", "71.5 kg, the latest one", "8 glasses a day"
 * (a count's latest), "100 km in all", "7 to 9 hrs", "Under 2 a day",
 * "10 entries in all". '' without a goal. A workout's goal on its moving
 * time reads as a time tracker's does ("5h a week, in total", "Under 1h a
 * day", "30m to 1h"), its figures whole seconds (D-28).
 *
 * @param {object} goal  a stored #goal (scaled figures)
 * @param {{ substrate, scale?, unit?, fields?, createdAt? }} shape
 *   `createdAt` the tracker's own, which a goal counting from its start with
 *   no start of its own counts from (goals.js#countFromDay)
 */
export function goalLineFor(goal, shape = {}, { now = new Date() } = {}) {
  if (!goal?.type) return ''
  const time = shape.substrate === 'time'
  const scale = shape.substrate === 'dataset' ? goalScaleOf({ fields: shape.fields }, goal) : goal.basis === 'count' ? 0 : shape.scale || 0
  let unit = time ? '' : shape.unit || ''
  if (shape.substrate === 'dataset' && goal.basis === 'field') unit = (shape.fields || []).find((f) => f.key === goal.key)?.unit || ''
  // A workout (D-28) reads its distance in its sport's units (a swim's metres),
  // and its moving time as a time (whole seconds, no unit).
  const workout = isWorkout(shape)
  const moving = workout && goal.basis === 'field' && isMovingField(shape, (shape.fields || []).find((f) => f?.key === goal.key))
  // A measured amount or column reads in its owner's unit ("20 km a week",
  // "12.43 mi a week", "7 to 9 km"); goalFigure is null for free text.
  const spec =
    shape.substrate === 'number'
      ? shape
      : shape.substrate === 'dataset' && goal.basis === 'field'
        ? workout
          ? { entryMode: 'workout', sport: shape.sport, fields: shape.fields }
          : { fields: shape.fields }
        : shape.substrate === 'dataset' && goal.basis === 'rollup'
          ? { rollups: shape.rollups }
          : null
  const measured = (raw, bareFig) => (spec ? goalFigure(spec, goal, raw, { owner: true, trim: true, bare: bareFig }) : null)
  const bare = (raw) => {
    if (time || moving) return formatDurationPadded(Math.max(0, Math.round(Number(raw) || 0)))
    return measured(raw, true) ?? formatNum(Math.round(fromStored(Number(raw) || 0, scale) * 1000) / 1000)
  }
  // One of what a source counts reads singular ("1 post a week").
  const word = (raw) => (shape.connection ? unitFor({ value: shape }, fromStored(Number(raw) || 0, scale)) : unit)
  const fig = (raw) => (moving ? bare(raw) : measured(raw, false) ?? (word(raw) ? `${bare(raw)} ${word(raw)}` : bare(raw)))
  if (goal.type === 'streak') {
    const freq = goal.cadence?.frequency || 'daily'
    const times = Number(goal.cadence?.timesPerPeriod) || 1
    const per = PERIOD_A[freq] || 'a day'
    return times > 1 ? `${times} times ${per}` : `Every ${per.replace(/^an? /, '')}`
  }
  if (goal.type === 'range') return `${bare(goal.min ?? 0)} to ${fig(goal.max ?? 0)}`
  if (goal.type === 'limit') {
    const per = PERIOD_A[goal.cadence?.frequency || 'daily'] || 'a day'
    // A cap of 0 is breaking a habit: "Not once a day", not "Under 0 a day".
    if (!Number(goal.targetValue)) return `Not once ${per}`
    return `Under ${fig(goal.targetValue ?? 0)} ${per}`
  }
  // reach: one that builds over time ends with when it runs (D-30), "24
  // books in all by 31 Dec", "24 books from 1 Jan to 31 Dec".
  const tracker = { substrate: shape.substrate, value: shape }
  const count = goal.basis === 'count' || shape.substrate === 'list' || shape.substrate === 'game'
  const agg = count ? 'sum' : goal.aggregation || 'latest'
  const span = goalSpan(tracker, goal, agg, now)
  if (!span) return reachLine(goal, shape, { workout, fig })
  return `${reachLine(goal, shape, { workout, fig, dated: true, counted: !!dayText(countFromDay(goal, agg, tracker), now) })} ${span}`
}

// A reach goal's words before its date ("24 books in all", "20 km a week,
// in total"). `dated`: a date follows, so a latest reading drops ", the
// latest one" ("70 kg by 31 Dec"); `counted`: it counts from its start, so
// "in all" goes ("24 books from 1 Jan to 31 Dec").
function reachLine(goal, shape, { workout, fig, dated = false, counted = false }) {
  const all = counted ? '' : ' in all'
  if (goal.basis === 'count' || shape.substrate === 'list' || shape.substrate === 'game') {
    const n = Math.max(0, Math.floor(Number(goal.targetValue) || 0))
    // A workout counts in its sport's nouns ("10 runs in all"); a journal its notes, a game its matches.
    if (workout) return `${countWords(n, shape.sport ?? null)}${all}`
    const w = countNouns(shape)
    return `${formatNum(n)} ${n === 1 ? w.one : w.many}${all}`
  }
  const t = fig(goal.targetValue ?? 0)
  if (goal.aggregation === 'mean') return `${t} a day on average`
  if (goal.aggregation === 'latest') {
    // The latest reading against a target: a count's reading is the day's
    // own ("8 glasses a day"), as is one stored with a cadence or a period;
    // a measurement's is just the latest one ("71.5 kg, the latest one").
    const per = PERIOD_A[goal.period] || PERIOD_A[goal.cadence?.frequency] || (shape.inputMethod === 'counter' ? 'a day' : '')
    return per ? `${t} ${per}` : dated ? t : `${t}, the latest one`
  }
  return goal.period && PERIOD_A[goal.period] ? `${t} ${PERIOD_A[goal.period]}, in total` : `${t}${all}`
}

/**
 * The goal a kind starts on when it is picked (so a fresh "Reach an amount"
 * reads 10 km, not 0): stored figures at the shape's scale. A rating's reach
 * starts at its top and its range at its bounds (the goal form does that
 * itself, so they are left to it).
 */
export function defaultGoal(type, shape = {}) {
  const sub = shape.substrate
  const scale = sub === 'number' ? shape.scale || 0 : 0
  const isRating = sub === 'number' && shape.inputMethod === 'rating'
  // A measured amount starts in its owner's unit: 10 km, or 10 mi (stored in metres).
  const measured = sub === 'number' && isMeasured(shape)
  const real = (n) => (measured ? toStored(displayToRecord(shape, n, { owner: true }), scale) : toStored(n, scale))
  if (type === 'streak') return { type: 'streak', cadence: { frequency: sub === 'dataset' || sub === 'game' ? 'weekly' : 'daily' } }
  if (type === 'reach') {
    if (sub === 'list' || sub === 'game') return { type: 'reach', basis: 'count', targetValue: 10 }
    if (sub === 'time') return { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 5 * 3600, period: 'week', scope: 'current' }
    if (isRating) return null
    if (shape.inputMethod === 'toggle') return { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 5, period: 'week', scope: 'current' }
    // A workout with a distance: a weekly distance in its owner's units (20 km, 12 mi, a swim's 5,000 m).
    if (sub === 'dataset') return isWorkout(shape) && (shape.fields || []).some((f) => f?.key === 'distance') ? weeklyDistanceGoal(shape.sport ?? null, U.viewerSystem()) : null
    return { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: real(shape.inputMethod === 'counter' ? 8 : 10), period: shape.inputMethod === 'counter' ? 'day' : 'week', scope: 'current' }
  }
  if (type === 'range') {
    if (isRating || sub === 'dataset') return null
    return { type: 'range', min: real(1), max: real(10) }
  }
  if (type === 'limit') {
    if (sub === 'time') return { type: 'limit', targetValue: 3600, direction: 'decrease', cadence: { frequency: 'daily' } }
    if (isRating || sub === 'dataset') return null
    return { type: 'limit', targetValue: real(shape.inputMethod === 'toggle' ? 0 : 2), direction: 'decrease', cadence: { frequency: 'daily' } }
  }
  return null
}

/* ==========================================================================
   Who can see it (spec §7: the three visibility words, exactly)
   ========================================================================== */

export const VISIBILITY = {
  public: {
    title: 'Public',
    description: 'On your profile and in the feed. Like a Bluesky post, anyone can read it.',
  },
  unlisted: {
    title: 'Off your profile',
    description: 'Kept out of the feed and off your profile. Still public data, like an unlisted link.',
  },
  space: {
    title: 'A private space',
    description: "Only you, or a group or circle you pick. It can't be moved out later.",
  },
}

/** What the first two mean, said once over a list of trackers (first run's last step, New area). */
export const VISIBILITY_MEANS =
  'Public puts it on your profile, like a Bluesky post. Off your profile keeps it out of the feed here, but it’s still public data, like an unlisted link.'

/* ==========================================================================
   A form column's Who can see it (D-26, P8.3)
   ========================================================================== */

/**
 * A column's three choices, keyed by the lexicon's values, in the tracker's
 * words (fieldPrivacy.FIELD_VISIBILITY_WORDS). What each one means for a
 * column: off your profile says its values are still in the public record;
 * a private space says its name and goal are (the editor adds
 * SPACE_COPY.notEncrypted after it, so these never say "encrypted").
 */
export const COLUMN_VISIBILITY = {
  public: { title: FIELD_VISIBILITY_WORDS.public, description: VISIBILITY.public.description },
  unlisted: {
    title: FIELD_VISIBILITY_WORDS.unlisted,
    description: `Kept out of the feed, off your profile and out of posts. ${FIELD_PRIVACY_NOTES.unlisted}`,
  },
  private: {
    title: FIELD_VISIBILITY_WORDS.private,
    description: `Kept in your private space. ${FIELD_PRIVACY_NOTES.private}`,
  },
}

// The tracker a column's choice is read against: its visibility (a draft's
// 'public', 'unlisted' or 'space'), whether it is in a space, and the column.
const columnHolder = (row, { visibility, inSpace = false } = {}) => ({ space: inSpace ? 'x' : null, value: { visibility, fields: [row] } })

/**
 * One form column's Who can see it: `{ value, options, unavailable }`, or
 * null when it is not offered (a tracker in a space, or an unlisted tracker
 * where spaces don't work: one choice is no choice). `privacy` is `{
 * visibility, inSpace, privateOffered, stored? }`: the tracker's visibility
 * as edited, whether it is in a space, whether A private space can be offered
 * here (spaces work), and the column's stored visibility (settings). `options`
 * are fieldPrivacy.visibilityChoicesFor's, so a column is never offered more
 * than its tracker shows; `value` is the column's effective visibility
 * (fieldPrivacy.fieldVisibility). A column stored private where spaces
 * don't work keeps A private space, marked `unavailable` (and `unavailable`
 * is true while it is the value), so it never silently reads public.
 */
export function columnVisibilityChoice(row, privacy) {
  if (!row || !privacy) return null
  const holder = columnHolder(row, privacy)
  // A column stored private keeps its (unavailable) choice after moving off it.
  const field = privacy.stored === 'private' && ownFieldVisibility(row) !== 'private' ? { ...row, visibility: 'private' } : row
  const options = visibilityChoicesFor(holder, { spacesWork: !!privacy.privateOffered, field })
  if (!options.length) return null
  // Nobody has picked yet: nothing is chosen, and Save or Next waits (D-35).
  const value = row.undecided ? null : fieldVisibility(holder, row)
  const unavailable = options.some((o) => o.id === value && o.unavailable)
  return { value, options, unavailable }
}

/**
 * What one column's Who can see it reads. New tracker asks about columns a
 * step or two before it asks who can see the tracker, so until that is picked
 * (`privacy.open`) a workout's heart rate is asked as for a Public one: its
 * answer can't lean on a default it was never shown (D-35).
 */
export function columnPrivacy(privacy, key) {
  return privacy?.open && isHeartKey(key) ? { ...privacy, visibility: 'public', inSpace: false } : privacy
}

/** The first heart rate column still to be picked, where the choice is offered; null when none is. */
export function heartToPick(d, privacy) {
  if (!privacy || d?.substrate !== 'dataset') return null
  return (d.config?.fields || []).find((r) => r?.undecided && columnVisibilityChoice(r, columnPrivacy(privacy, r.key))) || null
}

/** A column row with its own visibility: 'public' removes the key (absent is public); 'unlisted' or 'private' sets it. Any of them answers an undecided one. */
export function withColumnVisibility(row, v) {
  if (row?.undecided) {
    const { undecided: _asked, ...picked } = row
    return withColumnVisibility(picked, v)
  }
  if (v === 'unlisted' || v === 'private') return row?.visibility === v ? row : { ...row, visibility: v }
  if (!row || !('visibility' in row)) return row
  const { visibility: _v, ...rest } = row
  return rest
}

/**
 * A choice made in a column's Who can see it (`v`, an option's id). In
 * settings, choosing what the stored column already reads puts back what
 * was stored (`privacy.stored`: absent on an unlisted tracker reads off your
 * profile), so going there and back leaves nothing to save; anything else
 * is `withColumnVisibility`.
 */
export function pickColumnVisibility(row, v, privacy = {}) {
  const stored = privacy?.stored
  if (stored === 'public' || stored === 'unlisted' || stored === 'private') {
    const was = withColumnVisibility(row, stored)
    if (fieldVisibility(columnHolder(was, privacy), was) === v) return was
  }
  return withColumnVisibility(row, v)
}

/** Said under a logged column moved between Public and Off your profile: every value stays in the public record. */
export const COLUMN_MOVED_NOTE = 'Rows already logged keep their values where they are.'
// Where it came from isn't known (no `from`): nothing more can be said.
export const COLUMN_MOVED_UNKNOWN = 'Rows already logged keep their values where they are until you edit one.'

/**
 * Said under a column whose rows are logged once its Who can see it changes,
 * from its own visibility as stored (`from`) to the one chosen (`to`). A
 * row's values move only when the row is edited (an edit splits it by the
 * column's choice then), so a move into or out of A private space says where
 * the logged values stay, how many rows that is (`rows`, the tracker's
 * entries; left out when not known), and what editing one does, by the
 * column's name (`name`):
 *
 *   into it    "The 15 rows already logged keep their Distance in the public
 *              record. Editing a row moves its Distance to your private space."
 *   out of it  "The 15 rows already logged keep their Heart rate in your
 *              private space. Editing a row puts its Heart rate in the public
 *              record."
 *   between Public and Off your profile   COLUMN_MOVED_NOTE
 *   from unknown (no `from`)              COLUMN_MOVED_UNKNOWN
 */
export function columnMovedNote(from, to, { rows = 0, name = '' } = {}) {
  const into = to === 'private' && from !== 'private'
  const out = from === 'private' && to !== 'private'
  if (!into && !out) return from === 'public' || from === 'unlisted' ? COLUMN_MOVED_NOTE : COLUMN_MOVED_UNKNOWN
  const n = Number(rows) > 0 ? Math.floor(Number(rows)) : 0
  const label = String(name || '').trim()
  const one = n === 1
  const what = label || (one ? 'value' : 'values')
  const its = label || 'value'
  const kept = into ? 'in the public record' : 'in your private space'
  const lead = one ? `The row already logged keeps its ${what}` : `${n ? `The ${n} rows` : 'Rows'} already logged keep their ${what}`
  const edit = `Editing ${one ? 'it' : 'a row'} ${into ? `moves its ${its} to your private space` : `puts its ${its} in the public record`}.`
  return `${lead} ${kept}. ${edit}`
}

/** Said under a column kept in a private space where spaces don't work. */
export const COLUMN_UNAVAILABLE_NOTE = 'Private spaces aren’t available here, so its values can’t be logged on this device.'

/**
 * What a column's choice card says (`id`, a COLUMN_VISIBILITY key). Every
 * form column carries a Who can see it, so a card says what it means only
 * once chosen (spec §7: one privacy sentence, where the decision is made):
 * Off your profile that its values are still in the public record, A
 * private space that its name and goal stay there. Public, the tracker's
 * own word, needs none. A private space always carries the not-encrypted
 * sentence, chosen or not, since it is offered beside it (CLAUDE.md,
 * Privacy). '' for an unknown id.
 */
export function columnChoiceWords(id, chosen = false) {
  const words = COLUMN_VISIBILITY[id]
  if (!words) return ''
  if (id === 'private') return chosen ? `${words.description} ${SPACE_COPY.notEncrypted}` : SPACE_COPY.notEncrypted
  return id === 'unlisted' && chosen ? words.description : ''
}

/**
 * The columns a draft keeps in the personal space: its serialized columns
 * (dataset.serializeFields with visibility) whose own visibility is
 * private. [] unless the draft is a form outside a space.
 */
export function privateColumns(draft) {
  if (draft?.substrate !== 'dataset' || draft.space || draft.visibility === 'space') return []
  return serializeFields(draft.config?.fields || [], { withVisibility: true }).filter((f) => f.visibility === 'private')
}

/**
 * The form columns that follow the tracker's Who can see it (D-26, P8.3):
 * the names of the named columns whose choice was drawn reading Off your
 * profile only because the tracker was (no choice of their own), so making
 * the tracker Public makes them public too. `rows` are the draft's column
 * rows; `privacy` is what their choices were drawn against
 * (`columnVisibilityChoice`'s): `{ visibility, inSpace, privateOffered }`,
 * the visibility being New tracker's account default (its columns are drawn
 * in Details, before When and who picks the tracker's) or, in settings, the
 * tracker's as stored. [] for anything else: a tracker drawn Public, a
 * column with a choice of its own, a choice not drawn (an unlisted tracker
 * where spaces don't work, or a tracker in a space), so every other
 * tracker's Who can see it reads as before.
 */
export function columnsFollowingTracker(rows, privacy) {
  if (!Array.isArray(rows) || !privacy) return []
  return rows
    .filter((r) => isObject(r) && !r.undecided && ownFieldVisibility(r) === 'public' && String(r.label || '').trim())
    .filter((r) => columnVisibilityChoice(r, { ...privacy, stored: undefined })?.value === 'unlisted')
    .map((r) => String(r.label).trim())
}

const COUNT_WORDS = ['No', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten']
const andList = (xs) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`)

/**
 * The line under the tracker's Who can see it while it is Public
 * (`visibility`) and columns follow it (`names`, columnsFollowingTracker):
 * "Calories will be public too." ("Calories and Notes", up to three by
 * name, then "Four columns"); '' otherwise. Their own cards are a section
 * or a step away, so this is the one place the move is said.
 */
export function columnsFollowWords(names, visibility) {
  const list = Array.isArray(names) ? names.filter(Boolean) : []
  if (visibility !== 'public' || !list.length) return ''
  const who = list.length <= 3 ? andList(list) : `${COUNT_WORDS[list.length] || list.length} columns`
  return `${who} will be public too.`
}

/* ==========================================================================
   A workout's routes (D-28, P8.6)
   ========================================================================== */

/**
 * The Routes choice's three options, by the lexicon's values (`off` is no
 * `routes` at all), in the tracker's own words: Public and A private space.
 */
export const ROUTE_CHOICES = Object.freeze({
  off: { title: 'Off' },
  public: { title: VISIBILITY.public.title },
  private: { title: VISIBILITY.space.title },
})

/**
 * The trim (utils/route.js#ROUTE_TRIM_METRES) in the reader's units: "500 m",
 * or "0.3 mi" on the imperial system. One place at most, rounded down, so
 * the words never say more is cut than is.
 */
export function routeTrimWords(system = U.viewerSystem()) {
  const unit = system === 'imperial' ? 'mi' : 'm'
  const shown = Math.floor(U.toDisplay(ROUTE_TRIM_METRES, unit) * 10 + 1e-9) / 10
  return `${U.formatNumberIn(shown, unit, { trim: true })} ${unit}`
}

/**
 * What Public means for a route, the one thing the choice can't show: once
 * written it is on the firehose for good, and its ends are cut before it is.
 */
export function routePublicWords(system = U.viewerSystem()) {
  const trim = routeTrimWords(system)
  return `Routes are public for good once saved. The first and last ${trim} are cut off before saving.`
}

/** What A private space means for a route (the card adds SPACE_COPY.notEncrypted). */
export const ROUTE_PRIVATE_WORDS = 'Kept in your private space.'

/** Said under Routes kept in a private space where spaces don't work. */
export const ROUTES_UNAVAILABLE_NOTE = 'Private spaces aren’t available here, so no route is saved on this device.'

/** Said under Routes moved off where they were: the routes already saved stay there. */
export const ROUTES_MOVED_NOTES = Object.freeze({
  public: 'Routes already saved stay in the public record.',
  private: 'Routes already saved stay in your private space.',
})

// A workout draft outside a space (a settings draft's `space`, New tracker's 'space').
const isWorkoutDraft = (d) => d?.substrate === 'dataset' && d.config?.entryMode === 'workout'
const draftInSpace = (d, privacy) => !!(d?.space || d?.visibility === 'space' || privacy?.inSpace)

/**
 * A workout's Routes (D-28, P8.6), or null when it isn't offered: a draft
 * that isn't a workout, or one in a space (routes are not offered there;
 * workout.js#cleanRoutes drops them). `{ value, options, unavailable }`:
 * `value` is 'off', 'public' or 'private' (the draft's `config.routes`);
 * `options` are `[{ id, title, description?, unavailable? }]`, Off and
 * Public always, A private space where spaces work (`privacy.privateOffered`)
 * with the not-encrypted sentence, chosen or not. Routes stored private
 * (`stored`, workout.js#routesOf of the stored tracker) where spaces don't
 * work keep A private space, marked `unavailable`, and `unavailable` is true
 * while it is the value, so a private setting never reads as public.
 */
export function routeChoice(draft, privacy, { stored = null } = {}) {
  if (!isWorkoutDraft(draft) || draftInSpace(draft, privacy)) return null
  const value = routesOf(draft.config) || 'off'
  const spacesWork = !!privacy?.privateOffered
  const options = [
    { id: 'off', title: ROUTE_CHOICES.off.title },
    { id: 'public', title: ROUTE_CHOICES.public.title, description: routePublicWords() },
  ]
  if (spacesWork || stored === 'private' || value === 'private') {
    options.push({
      id: 'private',
      title: ROUTE_CHOICES.private.title,
      description: `${ROUTE_PRIVATE_WORDS} ${SPACE_COPY.notEncrypted}`,
      ...(spacesWork ? {} : { unavailable: true }),
    })
  }
  return { value, options, unavailable: value === 'private' && !spacesWork }
}

/**
 * A Routes choice made (`v`: 'off', 'public' or 'private'): `config.routes`
 * as `{ visibility }`, removed for Off. The same draft when nothing changes,
 * for a draft that isn't a workout, or for a value it doesn't know.
 */
export function setRoutes(draft, v) {
  if (!isWorkoutDraft(draft)) return draft
  const cur = draft.config.routes
  if (ROUTE_VISIBILITIES.includes(v)) {
    if (isObject(cur) && cur.visibility === v && Object.keys(cur).length === 1) return draft
    return { ...draft, config: { ...draft.config, routes: { visibility: v } } }
  }
  if (v !== 'off' || !('routes' in draft.config)) return draft
  const { routes: _routes, ...config } = draft.config
  return { ...draft, config }
}

/**
 * Said under Routes once they move off where they were stored (`from`, the
 * stored setting, 'off' for none; `to`, the one chosen) and some are saved
 * (`routed`, how many of its rows hold a route): the ones saved stay where
 * they are, since a change applies to workouts written from then on. ''
 * otherwise, and from Off (nothing was kept anywhere).
 */
export function routesMovedNote(from, to, { routed = 0 } = {}) {
  if (!(Number(routed) > 0) || from === to) return ''
  return ROUTES_MOVED_NOTES[from] || ''
}

/* ==========================================================================
   Check-ins
   ========================================================================== */

/** The ids of the check-ins that ask about `uri`, in the user's order. */
export function checkinsWith(checkins, uri) {
  if (!uri) return []
  return (checkins || []).filter((c) => (c?.trackers || []).includes(uri)).map((c) => c.id)
}

/** The check-ins whose membership must flip to go from `before` to `after` (ids, in the order given). */
export function membershipToggles(before = [], after = []) {
  const a = new Set(before)
  const b = new Set(after)
  return [...after.filter((id) => !a.has(id)), ...before.filter((id) => !b.has(id))]
}

/** "Evening check-in": a check-in's name as the app prints it. */
export function checkinTitle(c) {
  const name = String(c?.name || '').trim()
  return name ? `${name} check-in` : 'Check-in'
}

/* ==========================================================================
   Settings: a stored tracker as a draft, the locks, the patch
   ========================================================================== */

/**
 * A stored tracker → a draft the editors can work on, as `trackerDraft`
 * builds one: figures back to real-valued strings, columns to editor rows.
 * `buildFields(draftFromTracker(t))` reads back the tracker's own settings.
 */
export function draftFromTracker(tracker) {
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  if (!substrate) return { ...EMPTY_DRAFT }
  const methods = INPUT_METHODS[substrate] || []
  const inputMethod = substrate === 'dataset' ? 'form' : substrate === 'project' ? null : methods.includes(v.inputMethod) ? v.inputMethod : methods[0] || null
  const scale = clamp6(v.scale)
  const config = {}
  if (substrate === 'number') {
    // A measured amount (D-24) opens in its owner's unit: their pin, else
    // their system's. Its picks are figures in that unit; the free-text unit
    // and precision Something else would give back start as the pick's.
    const measure = inputMethod === 'value' && isMeasured(tracker) ? U.measureOfSpec(v) : null
    const pick = measure ? U.pickedUnit(v, U.viewerSystem()) : null
    if (measure) {
      config.dimension = v.dimension
      config.unitPick = pick
      config.unit = ''
      config.scale = U.decimalsFor(pick)
      const precision = U.cleanPrecision(v.precision, v.dimension)
      if (precision) config.precision = precision
    } else {
      if (v.unit) config.unit = v.unit
      config.scale = scale
    }
    if (v.entry?.step != null) config.step = Math.max(1, Math.round(Number(v.entry.step) || 1))
    config.presets = measure ? deserializePresets(v.presets, measure.scale, { measure, unit: pick }) : deserializePresets(v.presets, scale)
    if (inputMethod === 'rating') config.rating = { min: v.rating?.min ?? 1, max: v.rating?.max ?? 5, labels: [...(v.rating?.labels || [])] }
  } else if (substrate === 'time') {
    config.categories = [...(v.categories || [])]
  } else if (substrate === 'list') {
    config.vocabulary = [...(v.vocabulary || [])]
  } else if (substrate === 'dataset') {
    // A workout's mode and sport (D-28); a plain form's config never gains them.
    if (v.entryMode === 'workout') {
      config.entryMode = 'workout'
      if (typeof v.sport === 'string' && v.sport) config.sport = v.sport
      // Its routes (P8.6), once turned on; one this app doesn't know rides through a save untouched.
      if (isObject(v.routes) && ROUTE_VISIBILITIES.includes(v.routes.visibility)) config.routes = { visibility: v.routes.visibility }
    }
    config.fields = fieldsToRows(v.fields, undefined, { system: U.viewerSystem() })
    config.rollups = rollupsToRows(v.rollups)
  } else if (substrate === 'game') {
    config.format = v.format === 'solo' ? 'solo' : 'versus'
    if (v.entryMode) config.entryMode = v.entryMode
    config.roundFields = fieldsToRows(v.roundFields)
    config.rollups = rollupsToRows(v.rollups)
    if (v.scoring?.key) config.scoring = { ...v.scoring }
    if (v.resultMode) config.resultMode = v.resultMode
  } else if (substrate === 'project') {
    config.milestones = stepsInOrder(v.milestones || []).map((m) => ({ id: m.id, title: m.title || '', trackerUri: m.trackerUri, done: m.trackerUri ? undefined : !!m.done }))
    config.targetDate = isoToDate(v.targetDate)
  }
  return {
    ...EMPTY_DRAFT,
    substrate,
    inputMethod,
    presetId: presetFor(substrate, inputMethod)?.id || null,
    name: v.name || '',
    description: v.description || '',
    prompt: v.prompt || '',
    icon: v.icon || '',
    color: labelOf(v.color) || '',
    visibility: v.visibility === 'public' ? 'public' : 'unlisted',
    engagement: v.engagement || '',
    space: tracker.space || null,
    config,
    connection: v.connection || null,
    goal: v.goal || null,
    // Its metrics as the record holds them (D-26), each a copy the editor may
    // change; buildFields writes them back as they came.
    metrics: Array.isArray(v.metrics) ? v.metrics.filter(isObject).map((m) => ({ ...m, ...(m.goal ? { goal: { ...m.goal } } : {}) })) : [],
  }
}

// A dataset's fields, a game's round fields and their totals: draft rows that
// draftFromTracker gives a fresh id on every read (the stored record has none).
const COLUMN_ROWS = ['fields', 'roundFields', 'rollups']

/**
 * `next` (a draft read again from the same tracker) with each column row that
 * `prev` already showed keeping its id, matched by its stored key, so a real
 * stored change (another device's edit, a reverted write) never remounts the
 * rows it didn't touch, nor takes the focus out of one. A row `prev` didn't
 * have gets the new id; nothing else changes.
 */
export function keepRowIds(prev, next) {
  if (!prev?.config || !next?.config) return next
  let config = null
  for (const k of COLUMN_ROWS) {
    const was = prev.config[k]
    const now = next.config[k]
    if (!Array.isArray(was) || !Array.isArray(now)) continue
    const ids = new Map(was.filter((r) => r?.key && r.id).map((r) => [r.key, r.id]))
    if (!ids.size) continue
    config = config || { ...next.config }
    config[k] = now.map((r) => (r?.key && ids.has(r.key) ? { ...r, id: ids.get(r.key) } : r))
  }
  return config ? { ...next, config } : next
}

/**
 * What is fixed once a tracker has entries (spec §7 "fixed once you log",
 * data-map §2.4): the input method, a number's precision and what it
 * measures (D-24: its entries are stored in that dimension's base unit, or
 * in its free-text unit), a rating's range, and the type, precision and
 * measure of a dataset column that already holds data. The unit a measured
 * one is read in (its pin) and how precise (D-54) never change a stored
 * figure, so they stay open.
 * `count` is how many entries fix them (0 frees everything). A form's
 * `entryMode` (a workout's, D-28) is fixed at create, whatever the count.
 */
export function locksFor(tracker, count = 0) {
  const n = Math.max(0, Number(count) || 0)
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  const on = n > 0
  return {
    count: n,
    entryMode: substrate === 'dataset',
    inputMethod: on,
    scale: on && substrate === 'number',
    dimension: on && substrate === 'number',
    ratingRange: on && substrate === 'number' && v.inputMethod === 'rating',
    fieldKeys: on && (substrate === 'dataset' || substrate === 'game') ? new Set(((substrate === 'game' ? v.roundFields : v.fields) || []).map((f) => f.key)) : new Set(),
    // A game with matches keeps its format and a cricket scorecard (past
    // matches were played that way) and its stored score columns' type and
    // precision; its other settings stay open (utils/gameScorecard.js#gameLocks).
    game: on && substrate === 'game',
  }
}

const stable = (o) => {
  if (o === undefined) return 'undefined'
  if (o == null) return 'null'
  if (typeof o !== 'object') return JSON.stringify(o)
  if (Array.isArray(o)) return `[${o.map(stable).join(',')}]`
  return `{${Object.keys(o)
    .sort()
    .filter((k) => o[k] !== undefined)
    .map((k) => `${k}:${stable(o[k])}`)
    .join(',')}}`
}

/** Are two values the same once serialized (key order and undefined keys ignored)? */
export const sameValue = (a, b) => stable(a) === stable(b)

/* ---- What a Save stores its figures in ---------------------------------------
   A quick pick, a goal's figures and a metric's target are stored at the
   precision and the measure of the amount or the column they are on, so a
   Save writes them at the ones it leaves the record with. Those are the
   record's own where they are locked (a first entry can arrive while the
   form is open) or where the person left them alone (another device may have
   changed them), else the draft's. */

// A number that starts or stops measuring stays the number it was, in one
// unit: `via` says which, the one its typed unit names ("km", the default),
// the one picked, or the system's.
const VIA = ['unit', 'pick', 'system']
function viaUnit(via, typed, dimension, pick, system) {
  if (via === 'system') return U.pickedUnit({ dimension }, system)
  const known = via === 'unit' ? U.recogniseUnit(String(typed || '').trim()) : null
  return known && U.isUnitOf(known.unit, dimension) ? known.unit : pick
}

// `d` with its figures at the terms `to` names: a dimension and the unit its
// owner reads, or free text (`unit`, `scale`). What they read stays.
function inNumberTerms(d, to, system, via = 'unit') {
  const now = draftMeasure(d, { system })
  if (!U.isDimension(to.dimension)) {
    if (!now) return setPrecision(d, to.scale)
    const read = setMeasureUnit(d, viaUnit(via, to.unit, now.dimension, now.unit, system), { system })
    return setPrecision(setMeasure(read, '', null, { system }), to.scale)
  }
  const pick = U.isUnitOf(to.unitPick, to.dimension) ? to.unitPick : U.pickedUnit({ dimension: to.dimension }, system)
  const unit = now?.dimension === to.dimension ? now.unit : viaUnit(via, d.config?.unit, to.dimension, pick, system)
  return setMeasureUnit(setMeasure(d, to.dimension, unit, { system }), pick, { system })
}

// A form's column (`row`, as a draft) with its type, precision and measure as `like` has them.
function inColumnTerms(d, row, like, system, via = 'unit') {
  const type = (r) => r.type || 'number'
  const set = (from, p) => setColumns(from, from.config.fields.map((r) => (r.id === row.id ? { ...r, ...p } : r)), { system })
  if (type(row) !== type(like)) {
    const { id: _id, key: _key, label: _label, required: _required, visibility: _visibility, ...terms } = like
    return setColumns(d, d.config.fields.map((r) => (r.id === row.id ? { ...dropMeasureKeys(r), ...terms } : r)), { system })
  }
  if (type(row) === 'duration') return set(d, { unit: like.unit, scale: like.scale })
  if (type(row) !== 'number') return set(d, { scale: like.scale })
  const now = columnMeasure(row, { system })
  const want = columnMeasure(like, { system })
  if (want) return setColumnMeasure(d, row.id, want.dimension, viaUnit(via, row.unit, want.dimension, want.unit, system), { system })
  if (!now) return set(d, { scale: like.scale })
  const read = setColumnMeasure(d, row.id, now.dimension, viaUnit(via, like.unit, now.dimension, now.unit, system), { system })
  return set(setColumnMeasure(read, row.id, '', null, { system }), { scale: like.scale })
}

const columnTerms = (r, system) => {
  const type = r?.type || 'number'
  const m = columnMeasure(r, { system })
  return `${type}|${m ? m.dimension : columnPlaces(r)}|${type === 'duration' ? r.unit || '' : ''}`
}

const columnsByKey = (d) => new Map((d?.config?.fields || []).filter((r) => r?.key).map((r) => [r.key, r]))

// `d` with each column `likes` holds (by key) in that column's terms.
function inFormTerms(d, likes, system, via = 'unit') {
  let out = d
  for (const [key, like] of likes) {
    const row = columnsByKey(out).get(key)
    if (row && columnTerms(row, system) !== columnTerms(like, system)) out = inColumnTerms(out, row, like, system, via)
  }
  return out
}

const NUMBER_TERMS = ['dimension', 'unitPick', 'unit', 'scale', 'presets']

/**
 * An edited settings draft as a Save writes it, and the record it is written
 * over in the same shape: `{ base, draft, carry }`. A figure the person left
 * alone (a pick, the goal, a metric's target) is the record's own, moved
 * only when its precision or measure moves; one they changed is written at
 * the terms the Save leaves (above). `carry(stored)` moves a figure of the
 * record's amount the same way, or is null when nothing moves.
 *
 * @param {object} initial  the draft the page opened on
 * @param {object} draft    the edited draft
 * @param {object} tracker  the tracker as the store holds it now
 * @param {ReturnType<typeof locksFor>} locks
 * @param {{ goalBase?: object|null }} [opts]  the goal the draft's is an edit
 *   of, as the goal form read it (`initial.goal` when it never did)
 */
export function settleDraft(initial, draft, tracker, locks = locksFor(tracker, 0), { goalBase = initial?.goal, system = U.viewerSystem() } = {}) {
  if (!tracker?.value || !initial || !draft) return { base: initial, draft, carry: null }
  const stored = draftFromTracker(tracker)
  const opened = { ...initial, goal: goalBase || null }
  const base = { ...initial, goal: stored.goal, ...withStoredMetrics(initial, stored) }
  // What the person left alone: what the opened draft reads in the edited one's terms.
  const alone = (was) => ({
    presets: sameValue(was.config?.presets || [], draft.config?.presets || []),
    goal: goalEquals(was.goal, draft.goal),
    metrics: sameValue(was.metrics || [], draft.metrics || []),
  })
  // The unit its numbers went through, by how much of the draft it explains.
  const through = (read) => {
    const kept = VIA.map((via) => ({ via, same: alone(read(via)) }))
    const count = (x) => Object.values(x.same).filter(Boolean).length
    return kept.reduce((best, x) => (count(x) > count(best) ? x : best))
  }
  const figures = (same, mine, theirs) => ({
    goal: (same.goal ? theirs.goal : mine.goal) || null,
    ...(Array.isArray(draft.metrics) ? { metrics: same.metrics ? theirs.metrics || [] : mine.metrics } : {}),
  })
  if (draft.substrate === 'dataset') {
    const theirs = keepRowIds(draft, stored)
    const storedRows = columnsByKey(theirs)
    const openedRows = columnsByKey(opened)
    const mineRows = columnsByKey(draft)
    const to = new Map()
    for (const [key, like] of storedRows) {
      const mine = mineRows.get(key)
      if (!mine) continue
      const was = openedRows.get(key)
      const edited = !was || columnTerms(was, system) !== columnTerms(mine, system)
      to.set(key, edited && !locks?.fieldKeys?.has(key) ? mine : like)
    }
    const { via, same } = through((v) => inFormTerms(opened, mineRows, system, v))
    const next = inFormTerms(draft, to, system, via)
    return {
      base: { ...base, config: { ...base.config, fields: inFormTerms({ ...initial, goal: null, metrics: undefined }, storedRows, system).config.fields } },
      draft: { ...next, ...figures(same, next, inFormTerms(theirs, to, system, via)) },
      carry: null,
    }
  }
  if (draft.substrate !== 'number') return { base, draft: { ...draft, ...figures(alone(opened), draft, stored) }, carry: null }

  const methodEdited = draft.inputMethod !== initial.inputMethod
  const own = { ...base, inputMethod: stored.inputMethod, config: { ...base.config } }
  if (draft.inputMethod !== stored.inputMethod && (locks?.inputMethod || !methodEdited)) {
    // Another way of logging it: this one's picks, goal and targets fit nothing here.
    return { base: { ...own, config: stored.config }, draft: { ...draft, inputMethod: stored.inputMethod, config: stored.config, goal: stored.goal, ...withStoredMetrics(draft, stored) }, carry: null }
  }
  for (const k of NUMBER_TERMS) {
    if (stored.config[k] === undefined) delete own.config[k]
    else own.config[k] = stored.config[k]
  }
  const mine = draft.config || {}
  const was = opened.config || {}
  const measureEdited = (draftMeasure(draft, { system })?.dimension || null) !== (draftMeasure(opened, { system })?.dimension || null)
  const like = !locks?.dimension && (measureEdited || methodEdited) ? mine : stored.config
  const to = { dimension: like.dimension, unitPick: like.unitPick, unit: like.unit, scale: like.scale }
  if (U.isDimension(to.dimension) && to.dimension === mine.dimension && (mine.unitPick !== was.unitPick || measureEdited)) to.unitPick = mine.unitPick
  if (!U.isDimension(to.dimension) && !locks?.scale && clamp6(mine.scale) !== clamp6(was.scale)) to.scale = mine.scale
  const { via, same } = through((v) => inNumberTerms(opened, mine, system, v))
  const next = inNumberTerms(draft, to, system, via)
  const theirs = inNumberTerms(stored, to, system, via)
  const config = { ...next.config, presets: (same.presets ? theirs : next).config.presets }
  if (!U.isDimension(to.dimension) && (was.unit || '') === (mine.unit || '')) {
    if (theirs.config.unit) config.unit = theirs.config.unit
    else delete config.unit
  }
  const amount = (d) => `${clamp6(d.config?.scale)}|${draftMeasure(d, { system })?.dimension || ''}`
  return {
    base: own,
    draft: { ...next, config, ...figures(same, next, theirs) },
    carry: amount(stored) === amount(theirs) ? null : (v) => inNumberTerms({ ...stored, goal: { type: 'range', min: Number(v) || 0 }, metrics: undefined }, to, system, via).goal.min,
  }
}

// `d`'s metrics key as the record holds them, where `d` has one.
const withStoredMetrics = (d, stored) => (Array.isArray(d.metrics) ? { metrics: stored.metrics } : {})

/** Stored entry bounds (`#entryConfig`) with each figure re-written by `carry`; a tap's step is a difference. */
export function moveEntry(entry, carry) {
  if (!isObject(entry) || !carry) return entry
  const figure = (v) => (v == null || !Number.isFinite(Number(v)) ? v : carry(Number(v)))
  const out = { ...entry }
  for (const k of ['min', 'max']) if (k in out) out[k] = figure(out[k])
  if (Number.isFinite(Number(out.step)) && out.step != null) out.step = Math.max(1, Math.abs(carry(Number(out.step)) - carry(0)))
  if (Array.isArray(out.options)) out.options = out.options.map((o) => (isObject(o) && 'value' in o ? { ...o, value: figure(o.value) } : o))
  return out
}

/** Stored quick picks with each figure re-written by `carry`; an add pick is a difference (a °F step is right). */
export function moveStoredPicks(presets, carry) {
  if (!Array.isArray(presets) || !carry) return presets
  return presets.map((p) => (p?.value == null || !Number.isFinite(Number(p.value)) ? p : { ...p, value: p.op === 'add' ? carry(Number(p.value)) - carry(0) : carry(Number(p.value)) }))
}

/**
 * The goal a settings Save writes: `{ changed, goal }`, its figures at the
 * precision and measure the Save leaves (`settleDraft`); null removes it.
 */
export function settingsGoal(initial, draft, tracker, locks, { goalBase = initial?.goal } = {}) {
  const now = tracker?.value?.goal || null
  const goal = settleDraft(initial, draft, tracker, locks, { goalBase }).draft?.goal || null
  return { changed: !goalEquals(now, goal), goal: goal?.type ? goal : null }
}

/**
 * The draft with what is now fixed put back as the record has it, its goal,
 * targets and picks moved with it: a first entry can arrive while the form is
 * open. The same draft when it already is.
 */
export function lockedDraft(initial, draft, tracker, locks, { goalBase = initial?.goal, system = U.viewerSystem() } = {}) {
  if (!locks?.count || !tracker?.value || !draft) return draft
  const stored = draftFromTracker(tracker)
  const range = (r) => `${Number(r?.min ?? 1)}|${Number(r?.max ?? 5)}`
  const rated = (r) => (r.type === 'rating' ? range(r.rating) : '')
  const list = draft.substrate === 'game' ? 'roundFields' : 'fields'
  const was = new Map((stored.config[list] || []).filter((r) => locks.fieldKeys.has(r.key)).map((r) => [r.key, r]))
  const strays = (d) => {
    if (locks.inputMethod && d.inputMethod !== stored.inputMethod) return true
    const a = draftMeasure(d, { system })?.dimension || null
    const b = draftMeasure(stored, { system })?.dimension || null
    if (locks.dimension && a !== b) return true
    if (locks.scale && !a && clamp6(d.config?.scale) !== clamp6(stored.config.scale)) return true
    if (locks.ratingRange && range(d.config?.rating) !== range(stored.config.rating)) return true
    return (d.config?.[list] || []).some((r) => was.has(r?.key) && (columnTerms(r, system) !== columnTerms(was.get(r.key), system) || rated(r) !== rated(was.get(r.key))))
  }
  if (!strays(draft)) return draft
  let next = settleDraft(initial, draft, tracker, locks, { goalBase, system }).draft
  if (locks.ratingRange && next.config?.rating) next = { ...next, config: { ...next.config, rating: { ...next.config.rating, min: stored.config.rating.min, max: stored.config.rating.max } } }
  if (was.size) {
    const rows = next.config[list].map((r) => {
      const old = was.get(r?.key)
      if (!old || (columnTerms(r, system) === columnTerms(old, system) && rated(r) === rated(old))) return r
      const like = list === 'roundFields' ? { ...r, type: old.type, unit: old.unit, scale: old.scale } : r
      return old.type === 'rating' ? { ...like, rating: { ...like.rating, min: old.rating.min, max: old.rating.max } } : like
    })
    next = { ...next, config: { ...next.config, [list]: rows } }
  }
  return strays(next) ? draft : next
}

// Handled by their own setters, or by the project's step actions.
const NOT_IN_PATCH = new Set(['goal', 'visibility', 'engagement', 'connection', 'milestones', 'startDate'])
// What a game's first match fixes (the rest of its settings stay open).
const GAME_KEYS = new Set(['format', 'entryMode'])

/**
 * The `updateTracker` fields an edited draft makes, against the draft it was
 * opened from: only what the person changed, so a field another device wrote
 * meanwhile is never put back. A key the edit removes is `undefined` (the
 * store drops it). Locked settings are held to the stored record, the
 * counter step keeps the guardrails stored beside it in `entry`, and a name
 * is never cleared. Goal, visibility, engagement, connection and project
 * steps have their own setters and are left out. Quick picks, metrics'
 * targets and the entry bounds are written at the precision and measure the
 * record is left with (`settleDraft`).
 *
 * @param {object} initial  `draftFromTracker(tracker)` when the page opened
 * @param {object} draft    the edited draft
 * @param {object} tracker  the tracker as the store holds it now
 * @param {ReturnType<typeof locksFor>} locks
 */
export function settingsPatch(initial, draft, tracker, locks = locksFor(tracker, 0)) {
  const now = new Date(0)
  const settled = settleDraft(initial, draft, tracker, locks)
  const a = buildFields(settled.base, { now })
  const b = buildFields(settled.draft, { now })
  const cur = tracker?.value || {}
  const patch = {}
  // What it measures is fixed once you log (D-24): a measured record keeps
  // its dimension and base unit and scale (its pin and how precise stay
  // open); a free-text one keeps its unit and never takes one of those.
  const curMeasured = U.isDimension(cur.dimension)
  const heldByMeasure = (k) => {
    if (!locks.dimension) return false
    if (k === 'dimension') return true
    // Picks are stored in the record's own unit: never from a draft that measures otherwise.
    if (k === 'presets' && curMeasured !== U.isDimension(b.dimension)) return true
    if (curMeasured) return k === 'unit' || k === 'scale'
    return k === 'unitOverride' || k === 'precision' || (k === 'unit' && U.isDimension(b.dimension))
  }
  for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
    if (NOT_IN_PATCH.has(k)) continue
    if (locks.game && GAME_KEYS.has(k)) continue
    // A form's mode (a workout's) is fixed at create; its sport is not.
    if (k === 'entryMode' && locks.entryMode) continue
    if (sameValue(a[k], b[k])) continue
    if (k === 'inputMethod' && locks.inputMethod) continue
    if (k === 'scale' && locks.scale) continue
    if (heldByMeasure(k)) continue
    patch[k] = b[k]
  }
  if ('name' in patch && !String(patch.name || '').trim()) delete patch.name
  const bounds = moveEntry(cur.entry, settled.carry)
  if (!('entry' in patch) && !sameValue(bounds, cur.entry)) patch.entry = bounds
  else if ('entry' in patch) {
    const keep = { ...(bounds || {}) }
    delete keep.step
    const next = { ...keep, ...(patch.entry || {}) }
    patch.entry = Object.keys(next).length ? next : undefined
  }
  if ('rating' in patch && locks.ratingRange && cur.rating) {
    patch.rating = { ...(patch.rating || {}), min: cur.rating.min, max: cur.rating.max }
  }
  for (const k of ['fields', 'roundFields']) {
    if (!(k in patch) || !locks.fieldKeys?.size) continue
    const stored = new Map((cur[k] || []).map((f) => [f.key, f]))
    patch[k] = (patch[k] || []).map((f) => {
      const old = locks.fieldKeys.has(f.key) ? stored.get(f.key) : null
      if (!old) return f
      const out = { ...f, type: old.type }
      if (old.scale != null) out.scale = old.scale
      else delete out.scale
      // Its rows are answers within this range (its answers' words stay open).
      if (old.type === 'rating') {
        for (const end of ['min', 'max']) {
          if (old[end] != null) out[end] = old[end]
          else delete out[end]
        }
      }
      if (U.isDimension(old.dimension)) {
        // A measured column keeps what it measures and its base unit; the
        // owner's pin and how precise they read it are the draft's (neither
        // changes a stored figure).
        out.dimension = old.dimension
        if (old.unit != null) out.unit = old.unit
        const own = f.dimension === old.dimension ? f : old
        for (const mine of ['unitOverride', 'precision']) {
          if (own[mine]) out[mine] = own[mine]
          else delete out[mine]
        }
      } else {
        // A free-text column stays free text, with its own unit.
        if (U.isDimension(f.dimension)) {
          if (old.unit != null) out.unit = old.unit
          else delete out.unit
        }
        delete out.dimension
        delete out.unitOverride
        delete out.precision
      }
      return out
    })
  }
  // A game with matches keeps the column its score adds up and how: every
  // match stores its total from it (charts and leaderboards read that), so
  // a new column would mix two scores. Who wins stays open.
  if ('scoring' in patch && locks.game && cur.scoring?.key) {
    const next = { ...(patch.scoring || cur.scoring), key: cur.scoring.key }
    if (cur.scoring.aggregation !== undefined) next.aggregation = cur.scoring.aggregation
    else delete next.aggregation
    if (sameValue(next, cur.scoring)) delete patch.scoring
    else patch.scoring = next
  }
  return patch
}

/**
 * The tracker as Save would leave it (pure): the stored record with the
 * settings draft's edits over it, for the preview's row and tile. `fields`
 * is `settingsPatch` (what the person changed, record-shaped); the goal, who sees it and a
 * project's steps have their own setters, so they are read from the draft
 * here the way `useTrackerSettings.save` writes them.
 *
 * @param {object} tracker  the stored tracker
 * @param {object} draft    the settings draft
 * @param {object} [fields] `settingsPatch(initial, draft, tracker, locks)`
 * @param {{ goal?: object|null, opened?: object[] }} [opts]  the goal the
 *   Save writes (`settingsGoal`; the draft's own when left out), and a
 *   project's steps as the page opened (`mergeMilestones`)
 */
export function previewTracker(tracker, draft, fields = {}, { goal = draft?.goal, opened = null } = {}) {
  if (!tracker || !draft) return tracker || null
  const stored = tracker.value || {}
  const value = { ...stored, ...(fields || {}) }
  value.goal = goal?.type ? goal : undefined
  if (!tracker.space && (draft.visibility || 'unlisted') !== (stored.visibility || 'unlisted')) {
    value.visibility = draft.visibility === 'public' ? 'public' : 'unlisted'
  }
  if (tracker.substrate === 'project') value.milestones = mergeMilestones(stored.milestones, draft.config?.milestones, opened)
  return { ...tracker, value }
}

/** Does a draft differ from the one it was opened from, in anything `settingsPatch` or the goal would save? */
export function draftChanged(initial, draft) {
  const now = new Date(0)
  const a = buildFields(initial, { now })
  const b = buildFields(draft, { now })
  for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
    if (k === 'startDate' || k === 'milestones' || k === 'connection') continue
    if (!sameValue(a[k], b[k])) return true
  }
  return false
}

const TIMES_WORD = { 1: 'Once', 2: 'Twice' }

/**
 * When a check-in asks, as the row beside it says it ("8:30 PM"): this
 * device's times for a `times` check-in, its window for a `random` one, the
 * count for a `count` one ("Twice a week"), "When you start it" for
 * `anytime`. Times live on the device (D-1), so a second device that has
 * none yet says "Times not set here".
 *
 * @param {object} checkin  a check-in from the setup record
 * @param {{ times?: string[], window?: { from, to } | null }} device  this device's settings for it
 */
export function checkinWhen(checkin, device = {}) {
  const sc = checkin?.schedule || {}
  const kind = ['anytime', 'times', 'random', 'count'].includes(sc.kind) ? sc.kind : 'anytime'
  const count = Math.max(1, Math.trunc(Number(sc.count) || 1))
  const howMany = `${TIMES_WORD[count] || `${count} times`}`
  if (checkin?.paused) return 'Paused'
  if (kind === 'times') return (device.times || []).length ? device.times.map((t) => clockTime(t)).join(' · ') : 'Times not set here'
  if (kind === 'random') {
    const { from, to } = clockSpan(device.window?.from, device.window?.to)
    return from && to ? `${howMany} between ${from} and ${to}` : `${howMany} a day`
  }
  if (kind === 'count') return `${howMany} a ${sc.period === 'week' ? 'week' : 'day'}`
  return 'When you start it'
}

/**
 * A project's edited steps → the stored `#milestone[]`: a step that was
 * there keeps everything it had (done, doneAt, a link, its weight and due
 * date) with its new title and place; a new step starts not done; a blank
 * new step is dropped. A row that names a different link (its own
 * `trackerUri` key: a tracker, or null to unlink) is relinked, losing any
 * `done`, or becomes a step you tick, not done. The store strips `done` off
 * linked steps.
 *
 * `opened` is the rows as the page opened them: then only what the person
 * changed since is written over what is stored now, step by step. A step
 * linked, renamed, added, moved or removed elsewhere meanwhile stays so,
 * unless they changed the same thing of it here.
 *
 * @param {object[]} stored  the tracker's milestones now
 * @param {Array<{ id, title, trackerUri? }>} rows  the editor's rows, in order
 * @param {Array<{ id, title, trackerUri? }>|null} [opened]  the rows they were edited from
 */
export function mergeMilestones(stored = [], rows = [], opened = null) {
  const byId = new Map((stored || []).filter((m) => m?.id).map((m) => [m.id, m]))
  const before = new Map((opened || []).filter((r) => r?.id).map((r) => [r.id, r]))
  const text = (r) => String(r?.title || '').trim()
  const renamed = (r) => !before.has(r.id) || text(r) !== text(before.get(r.id))
  const relinked = (r) => 'trackerUri' in r && (!before.has(r.id) || (r.trackerUri || null) !== (before.get(r.id).trackerUri || null))
  const kept = (rows || []).filter((r) => {
    if (byId.has(r.id)) return true
    // One removed elsewhere comes back only when it was changed here.
    if (before.has(r.id) && !renamed(r) && !relinked(r)) return false
    return text(r) || r.trackerUri
  })
  return (opened ? mergedRows(stored || [], rows, kept, before) : kept).map((r, i) => {
    const old = byId.get(r.id)
    // The lexicon's two limits (200 graphemes, 400 bytes), or the PDS refuses the project.
    const title = clampText(text(r), 200, 400).trim()
    if (old) {
      const named = (renamed(r) && title) || old.title || 'Milestone'
      if (relinked(r) && (r.trackerUri || null) !== (old.trackerUri || null)) {
        const { done, doneAt, trackerUri, ...keep } = old
        const base = { ...keep, title: named, order: i }
        return r.trackerUri ? { ...base, trackerUri: r.trackerUri } : { ...base, done: false }
      }
      return { ...old, title: named, order: i }
    }
    const m = { id: r.id || generateRkey(), title: title || 'Milestone', order: i }
    return r.trackerUri ? { ...m, trackerUri: r.trackerUri } : { ...m, done: false }
  })
}

// The rows a Save leaves a project's steps as, in order: those stored now, as
// drawn, less the ones removed here and with each new one after the row it
// follows; or, when the person moved any, their own order with each step
// added elsewhere after the one it follows.
function mergedRows(stored, rows, kept, before) {
  const listed = new Map((rows || []).filter((r) => r?.id).map((r) => [r.id, r]))
  const there = stepsInOrder(stored)
    .filter((m) => m?.id && (listed.has(m.id) || !before.has(m.id)))
    .map((m) => listed.get(m.id) || { id: m.id, title: m.title })
  const now = kept.filter((r) => before.has(r.id)).map((r) => r.id)
  const was = [...before.keys()].filter((id) => now.includes(id))
  return now.some((id, i) => id !== was[i]) ? woven(kept, there) : woven(there, kept)
}

// `list` with each row only `other` has set after the one it follows there.
function woven(list, other) {
  const out = [...list]
  other.forEach((r, i) => {
    if (!out.includes(r)) out.splice(out.indexOf(other[i - 1]) + 1, 0, r)
  })
  return out
}

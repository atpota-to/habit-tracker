// Workouts (pure, D-28, P8.5): runs, rides, swims, walks, hikes and rows.
//
// A workout is a FORM, not a kind of its own: an app.ethogram.dataset with
// `entryMode: 'workout'` and a `sport` (as Cricket is a mode of games). Its
// entries are form rows (`fields[]`, no `value`), so everything a form does a
// workout does: TID rkeys, many a day, XP per active day, challenges as
// on-device self-progress, P8.3's private columns. What makes it a workout
// is that its columns are the KNOWN workout fields, with fixed keys and types
// so metrics, imports (P8.6) and a companion app can find them:
//
//   distance   number, measured (distance: metres at scale 3)
//   moving     duration in whole seconds (unit s, scale 0)
//   elevation  number, measured (elevation: metres at scale 3)
//   hr         number, bpm, "Average heart rate"
//   hrMax      number, bpm, "Maximum heart rate"
//   cadence    number, spm (run, walk, hike, row) or rpm (ride); none for a swim
//   calories   number, kcal
//
// Each is optional; the sport picks which start on (`defaultColumns`). The
// labels are fixed words (never renamed or retyped), a workout takes no
// custom columns and no totals (its figures are metrics, P8.2).
//
// The sport sets the words ("Did you run today?", "No run today", "3 runs"),
// whether a row reads a pace or a speed, what a pace is per (km or mi; a
// swim's 100 m or 100 yd; a row's 500 m) and the units a distance reads in
// (a swim's and a row's metres or yards for every viewer, by their system;
// the rest km or mi). That last one lives in utils/units.js (its
// SPORT_DISTANCE_UNITS, the same table as `distanceDisplay` here), so every
// figure printed or typed through utils/figures.js follows it. The sport
// never changes a stored figure, so it may be edited; `entryMode` is fixed
// at create.
//
// NUMBERS as in utils/figures.js: a stored integer, a record number (metres,
// seconds) and a display number. Everything here computes on record numbers
// and prints in the viewer's units (`opts.system`, `opts.owner` override the
// units viewer, as everywhere).
//
// ROUTES (P8.6, D-28) are off unless the owner turns them on: `routes:
// { visibility: 'public' | 'private' }` on the record (absent = off).
// `routesOf` is the one reading of it; `cleanRoutes` the write's backstop;
// `importFields` maps an imported workout's figures (utils/routeParse.js#summarise)
// onto the tracker's columns, `importSportLine` says when a file's workout is
// another sport, and `routeLabel` names a route's drawing. Where a route goes (the public entry, trimmed,
// or the private part) is utils/fieldPrivacy.js's; the line itself is
// utils/route.js's.
//
// Pure (architecture rule 10). It must not import trackerMetrics.js,
// dataset.js, trackerDraft.js, trackerForm.js, constants/onboardingPresets.js
// or areas.js, which build on it; utils/units.js must not import it either.
// scripts/check-workouts.mjs asserts it (and scripts/check-routes.mjs the
// route parts). Frozen after P8.6's core.

import { fromStored, toStored } from './scale.js'
import { formatNum } from './format.js'
import { clockText, parseClock } from './duration.js'
import { measuredFigureStored } from './figures.js'
import { SYSTEMS, formatPace, formatSpeed, paceUnit, toBase, viewerSystem } from './units.js'

// ---- the vocabulary -------------------------------------------------------------

/** The two entry modes a form takes (the lexicon's knownValues; absent = generic). */
export const ENTRY_MODES = Object.freeze(['generic', 'workout'])

/** The workout's column keys, in the order every screen draws them. */
export const WORKOUT_KEYS = Object.freeze(['distance', 'moving', 'elevation', 'hr', 'hrMax', 'cadence', 'calories'])

const freezeDeep = (o) => {
  for (const v of Object.values(o)) if (v && typeof v === 'object' && !Object.isFrozen(v)) freezeDeep(v)
  return Object.freeze(o)
}

const KM_MI = { metric: { unit: 'km', count: 1 }, imperial: { unit: 'mi', count: 1 } }

/**
 * The sports, in picker order. Each:
 *   id, label ("Run"), name (its template's: "Running"), noun ("run"),
 *   plural ("runs"), past ("Ran"), question ("Did you run today?"),
 *   none ("No run today": the check-in's skip), figure ('pace' | 'speed':
 *   what a row reads), paceDistance ({ metric, imperial }: { unit, count },
 *   what a pace is per), distanceDisplay ({ metric, imperial }: the unit a
 *   distance reads in), cadenceUnit ('spm', 'rpm', or null: not offered),
 *   defaultColumns (the keys a new one starts with), weekly ({ metric,
 *   imperial }: a weekly distance worth suggesting, in distanceDisplay's
 *   unit).
 */
export const SPORTS = freezeDeep([
  {
    id: 'run',
    label: 'Run',
    name: 'Running',
    noun: 'run',
    plural: 'runs',
    past: 'Ran',
    question: 'Did you run today?',
    none: 'No run today',
    figure: 'pace',
    paceDistance: KM_MI,
    distanceDisplay: { metric: 'km', imperial: 'mi' },
    cadenceUnit: 'spm',
    defaultColumns: ['distance', 'moving', 'elevation', 'hr'],
    weekly: { metric: 20, imperial: 12 },
  },
  {
    id: 'ride',
    label: 'Ride',
    name: 'Cycling',
    noun: 'ride',
    plural: 'rides',
    past: 'Rode',
    question: 'Did you ride today?',
    none: 'No ride today',
    figure: 'speed',
    paceDistance: KM_MI,
    distanceDisplay: { metric: 'km', imperial: 'mi' },
    cadenceUnit: 'rpm',
    defaultColumns: ['distance', 'moving', 'elevation', 'hr', 'cadence'],
    weekly: { metric: 100, imperial: 60 },
  },
  {
    id: 'swim',
    label: 'Swim',
    name: 'Swimming',
    noun: 'swim',
    plural: 'swims',
    past: 'Swam',
    question: 'Did you swim today?',
    none: 'No swim today',
    figure: 'pace',
    paceDistance: { metric: { unit: 'm', count: 100 }, imperial: { unit: 'yd', count: 100 } },
    distanceDisplay: { metric: 'm', imperial: 'yd' },
    cadenceUnit: null,
    defaultColumns: ['distance', 'moving'],
    weekly: { metric: 5000, imperial: 5000 },
  },
  {
    id: 'walk',
    label: 'Walk',
    name: 'Walking',
    noun: 'walk',
    plural: 'walks',
    past: 'Walked',
    question: 'Did you walk today?',
    none: 'No walk today',
    figure: 'pace',
    paceDistance: KM_MI,
    distanceDisplay: { metric: 'km', imperial: 'mi' },
    cadenceUnit: 'spm',
    defaultColumns: ['distance', 'moving'],
    weekly: { metric: 20, imperial: 12 },
  },
  {
    id: 'hike',
    label: 'Hike',
    name: 'Hiking',
    noun: 'hike',
    plural: 'hikes',
    past: 'Hiked',
    question: 'Did you hike today?',
    none: 'No hike today',
    figure: 'pace',
    paceDistance: KM_MI,
    distanceDisplay: { metric: 'km', imperial: 'mi' },
    cadenceUnit: 'spm',
    defaultColumns: ['distance', 'moving', 'elevation'],
    weekly: { metric: 20, imperial: 12 },
  },
  {
    id: 'row',
    label: 'Row',
    name: 'Rowing',
    noun: 'row',
    plural: 'rows',
    past: 'Rowed',
    question: 'Did you row today?',
    none: 'No row today',
    figure: 'pace',
    paceDistance: { metric: { unit: 'm', count: 500 }, imperial: { unit: 'm', count: 500 } },
    distanceDisplay: { metric: 'm', imperial: 'yd' },
    cadenceUnit: 'spm',
    defaultColumns: ['distance', 'moving', 'hr'],
    weekly: { metric: 20000, imperial: 20000 },
  },
])

/** The sports' ids, in order (the lexicon's knownValues). */
export const SPORT_IDS = Object.freeze(SPORTS.map((s) => s.id))

/**
 * The words for a workout whose sport this app doesn't know (another
 * client's knownValue) or that has none: a workout, read per km or mi, its
 * row a pace. `known` is false here and true on every SPORTS entry.
 */
export const WORKOUT_FALLBACK = freezeDeep({
  id: null,
  label: 'Workout',
  name: 'Workout',
  noun: 'workout',
  plural: 'workouts',
  past: null,
  question: 'Did you work out today?',
  none: 'No workout today',
  figure: 'pace',
  paceDistance: KM_MI,
  distanceDisplay: { metric: 'km', imperial: 'mi' },
  cadenceUnit: 'spm',
  defaultColumns: ['distance', 'moving'],
  weekly: { metric: 20, imperial: 12 },
  known: false,
})

const BY_ID = new Map(SPORTS.map((s) => [s.id, s]))

/** Is this a sport the app knows? */
export function isSport(id) {
  return typeof id === 'string' && BY_ID.has(id)
}

/** The sport with this id, or null. */
export function getSport(id) {
  return (typeof id === 'string' && BY_ID.get(id)) || null
}

// A sport id, a SPORTS entry (or the fallback), or a tracker → its words.
function sportEntry(x) {
  if (x && typeof x === 'object' && typeof x.noun === 'string' && x.paceDistance) return x
  if (typeof x === 'string') return getSport(x) || WORKOUT_FALLBACK
  if (x && typeof x === 'object') return sportOf(x) || WORKOUT_FALLBACK
  return WORKOUT_FALLBACK
}

// ---- which trackers are workouts ------------------------------------------------

const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)

// A tracker's record value: a store record ({ uri, value }), a bare record
// value, a draft ({ substrate, config }, whose mode and sport ride `config`)
// or a feed item's holder (figureHelpers.itemTracker).
function modeHolder(t) {
  if (!isObj(t)) return {}
  if (isObj(t.value)) return t.value
  if (isObj(t.config) && t.config.entryMode !== undefined) return t.config
  return t
}

/**
 * Is this tracker a workout (a form with `entryMode: 'workout'`)? Takes a
 * store record, a bare record value, a New tracker or settings draft (its
 * `config.entryMode`) or a feed item's holder. A tracker that says another
 * substrate is never one.
 */
export function isWorkout(t) {
  if (!isObj(t)) return false
  if (t.substrate && t.substrate !== 'dataset') return false
  return modeHolder(t).entryMode === 'workout'
}

/**
 * A workout's sport: its SPORTS entry, else WORKOUT_FALLBACK (a sport this
 * app doesn't know, or none); null for anything that isn't a workout.
 */
export function sportOf(t) {
  if (!isWorkout(t)) return null
  return getSport(modeHolder(t).sport) || WORKOUT_FALLBACK
}

/** The sport id a workout names, as stored (a known one or another client's); null for none. */
export function storedSportOf(t) {
  if (!isWorkout(t)) return null
  const s = modeHolder(t).sport
  return typeof s === 'string' && s.trim() ? s.trim() : null
}

/** "3 runs", "1 ride", "0 swims": a count in the sport's nouns. */
export function countWords(n, sport) {
  const s = sportEntry(sport)
  const k = Math.max(0, Math.round(Number(n) || 0))
  return `${formatNum(k)} ${k === 1 ? s.noun : s.plural}`
}

// ---- the columns ------------------------------------------------------------------

/**
 * The workout's columns in their record shape (#field), in WORKOUT_KEYS
 * order. Cadence's unit is the sport's (`workoutField`), so here it is null.
 */
export const WORKOUT_FIELDS = freezeDeep([
  { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
  { key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 },
  { key: 'elevation', label: 'Elevation gain', type: 'number', dimension: 'elevation', unit: 'm', scale: 3 },
  { key: 'hr', label: 'Average heart rate', type: 'number', unit: 'bpm', scale: 0 },
  { key: 'hrMax', label: 'Maximum heart rate', type: 'number', unit: 'bpm', scale: 0 },
  { key: 'cadence', label: 'Cadence', type: 'number', unit: null, scale: 0 },
  { key: 'calories', label: 'Calories', type: 'number', unit: 'kcal', scale: 0 },
])

const FIELD_BY_KEY = new Map(WORKOUT_FIELDS.map((f) => [f.key, f]))

/** Is this one of the workout's column keys? */
export function isWorkoutKey(key) {
  return typeof key === 'string' && FIELD_BY_KEY.has(key)
}

/** The column keys a sport offers, in order: every one, but no cadence for a swim. */
export function columnsOffered(sport) {
  const s = sportEntry(sport)
  return WORKOUT_KEYS.filter((k) => k !== 'cadence' || !!s.cadenceUnit)
}

/**
 * One workout column for a sport as the record writes it (#field, the key
 * order dataset.serializeFields writes: key, label, type, then dimension,
 * unit and scale), or null for a key the sport doesn't offer (a swim's
 * cadence) or that isn't a workout column. A fresh object each call.
 */
export function workoutField(key, sport) {
  const def = FIELD_BY_KEY.get(key)
  if (!def) return null
  const s = sportEntry(sport)
  if (key === 'cadence' && !s.cadenceUnit) return null
  const out = { key: def.key, label: def.label, type: def.type }
  if (def.dimension) out.dimension = def.dimension
  out.unit = key === 'cadence' ? s.cadenceUnit : def.unit
  out.scale = def.scale
  return out
}

/**
 * A sport's columns as the record writes them, in WORKOUT_KEYS order: its
 * `defaultColumns`, or the `keys` given (unknown ones and ones the sport
 * doesn't offer left out).
 */
export function workoutColumns(sport, keys = null) {
  const s = sportEntry(sport)
  const want = new Set(Array.isArray(keys) ? keys : s.defaultColumns)
  return WORKOUT_KEYS.filter((k) => want.has(k))
    .map((k) => workoutField(k, s))
    .filter(Boolean)
}

/**
 * A workout's own columns in the order every screen draws them: the known
 * ones in WORKOUT_KEYS order, then any other (another client's) in record
 * order. A form that isn't a workout gets its columns as they are.
 */
export function orderedColumns(t) {
  const fields = (modeHolder(t).fields || []).filter(isObj)
  if (!isWorkout(t)) return fields
  const known = WORKOUT_KEYS.map((k) => fields.find((f) => f.key === k)).filter(Boolean)
  return [...known, ...fields.filter((f) => !isWorkoutKey(f.key))]
}

/**
 * Is this column a workout's moving time (typed as a clock, printed
 * "52:10", stored in whole seconds)? The one gate the form's typing and
 * printing take, so a plain form's duration column reads as it always has.
 */
export function isMovingField(t, field) {
  return isWorkout(t) && field?.key === 'moving' && (field.type || 'number') === 'duration'
}

// ---- moving time ------------------------------------------------------------------

/** The longest moving time a workout takes (99:59:59). */
export const MAX_MOVING = 100 * 3600 - 1

const SECONDS_PER_WORD = new Map([
  ...['h', 'hr', 'hrs', 'hour', 'hours'].map((w) => [w, 3600]),
  ...['m', 'min', 'mins', 'minute', 'minutes'].map((w) => [w, 60]),
  ...['s', 'sec', 'secs', 'second', 'seconds'].map((w) => [w, 1]),
])

/**
 * Seconds in one of a duration's unit words ("min" and "m" → 60, "Hrs." →
 * 3600: case, spaces and one trailing "." ignored), or null for a word that
 * isn't a time unit, a blank one too: the words
 * trackerMetrics.js#durationUnitSeconds reads. A typed moving time and
 * movingUnitSeconds read them here.
 */
export function timeUnitSeconds(word) {
  const k = String(word ?? '')
    .trim()
    .toLowerCase()
    .replace(/\.$/, '')
  if (!k) return null
  return SECONDS_PER_WORD.get(k) ?? null
}

/**
 * Seconds per stored unit of a workout's moving column (isMovingField): its
 * unit word's (timeUnitSeconds), else 1. A workout writes whole seconds
 * (unit s), so a blank or unknown word reads as seconds, and another
 * client's minutes or hours still read true. The one rule for what a
 * moving column's stored figure is in (rowReading reads it).
 */
export function movingUnitSeconds(col) {
  return timeUnitSeconds(col?.unit) ?? 1
}

/**
 * A typed moving time → whole seconds, or null when it doesn't read: whole
 * or decimal minutes ("52", "52.5"), m:ss or mm:ss ("5:30", "05:30",
 * "52:10"), h:mm:ss ("1:02:05"), or words ("1h 05m", "52 min", "45s").
 * Refused: nothing, zero, a negative, seconds or minutes past 59 after a
 * colon, a unit twice or out of order, anything longer than MAX_MOVING.
 * movingText's output and duration.formatClock's read back.
 */
export function parseMoving(text) {
  const s = String(text ?? '')
    .trim()
    .toLowerCase()
  if (!s) return null
  let secs = parseClock(s)
  if (secs == null && /[a-z]/.test(s)) {
    const parts = s.match(/\d+(?:\.\d+)?\s*[a-z]+/g)
    if (!parts || parts.join('').replace(/\s+/g, '') !== s.replace(/\s+/g, '')) return null
    let total = 0
    let last = Infinity
    for (const p of parts) {
      const [, num, word] = /^(\d+(?:\.\d+)?)\s*([a-z]+)$/.exec(p) || []
      const per = timeUnitSeconds(word)
      if (per == null || per >= last) return null
      last = per
      total += Number(num) * per
    }
    secs = Math.round(total)
    if (!(secs > 0)) return null
  }
  if (secs == null || !Number.isFinite(secs) || secs <= 0 || secs > MAX_MOVING) return null
  return secs
}

/** Whole seconds as a moving time's text ("52:10", "1:02:05"); '' for none. */
export function movingText(seconds) {
  return clockText(seconds)
}

// ---- pace and speed -----------------------------------------------------------------

const systemOf = (opts = {}) => (SYSTEMS.includes(opts.system) ? opts.system : viewerSystem())

/**
 * What a pace is read per, for a tracker (or a sport id) and a system:
 * { unit, count } ("per 100 m" is { unit: 'm', count: 100 }). A workout's
 * sport decides; anything else is per km or mi (units.paceUnit), count 1.
 */
export function paceDistanceFor(t, system = viewerSystem()) {
  const sys = SYSTEMS.includes(system) ? system : 'metric'
  const s = typeof t === 'string' ? getSport(t) : isObj(t) && typeof t.noun === 'string' && t.paceDistance ? t : sportOf(t)
  if (!s) return { unit: paceUnit(sys), count: 1 }
  const p = s.paceDistance[sys]
  return { unit: p.unit, count: p.count }
}

/** "/km", "/100 m", "/500 m": a pace's unit words for a tracker (or sport) and a system. */
export function paceUnitText(t, system = viewerSystem()) {
  const { unit, count } = paceDistanceFor(t, system)
  return `/${count !== 1 ? `${count} ` : ''}${unit}`
}

/**
 * A pace from record numbers (seconds and metres) in the viewer's units:
 * "5:07 /km", "8:14 /mi", "1:52 /100 m", "2:05 /500 m"; '' when either is
 * missing or zero. opts: { sport (an id, a SPORTS entry or a tracker),
 * system, bare }; no sport reads per km or mi.
 */
export function paceOf(seconds, metres, opts = {}) {
  const system = systemOf(opts)
  const { unit, count } = paceDistanceFor(opts.sport ?? null, system)
  return formatPace(seconds, metres, { system, per: unit, count, bare: !!opts.bare })
}

/** A speed from record numbers (seconds and metres): "24.3 km/h", "15.1 mph"; '' when either is missing. opts: { system, bare, trim }. */
export function speedOf(seconds, metres, opts = {}) {
  if (seconds == null || metres == null || seconds === '' || metres === '') return ''
  const system = systemOf(opts)
  return formatSpeed(seconds, metres, { system, ...(opts.bare ? { bare: true } : {}), ...(opts.trim ? { trim: true } : {}) })
}

// ---- reading a row --------------------------------------------------------------------

const round2 = (n) => Math.round(n * 100) / 100

// A row's #fieldValue[]: an entry ({ value: { fields } }), its value, or the array.
function fieldsOfRow(row) {
  if (Array.isArray(row)) return row
  if (isObj(row?.value) && Array.isArray(row.value.fields)) return row.value.fields
  if (Array.isArray(row?.fields)) return row.fields
  return []
}

// The tracker as the figures adapter reads it, every known column present
// (the tracker's own where it has one, so its owner's pin reads; else the
// workout's), so an old row's figure still prints after a column was turned off.
function holderOf(t) {
  const v = modeHolder(t)
  const own = (v.fields || []).filter(isObj)
  const s = sportOf(t)
  const fields = [...own]
  for (const k of WORKOUT_KEYS) if (!own.some((f) => f.key === k)) fields.push(workoutField(k, s) || workoutField(k, 'run'))
  const value = { ...v, entryMode: 'workout', fields }
  return isObj(t?.value) ? { ...t, value } : { uri: t?.uri, did: t?.did, value }
}

function columnIn(holder, key) {
  return (holder.value.fields || []).find((f) => f && f.key === key) || null
}

function storedOf(fields, key) {
  const fv = fields.find((x) => x && x.key === key)
  const n = fv?.value
  return n == null || !Number.isFinite(Number(n)) ? null : Number(n)
}

// A moving time's stored figure → seconds (movingUnitSeconds).
function secondsOf(col, stored) {
  if (stored == null) return null
  return fromStored(stored, col?.scale || 0) * movingUnitSeconds(col)
}

// What a row's figures come from: { distance (metres), moving (seconds) },
// null for one it doesn't carry. `movingCol` is the moving time's column.
function numbersIn(fields, movingCol) {
  const d = storedOf(fields, 'distance')
  return { distance: d == null ? null : fromStored(d, 3), moving: secondsOf(movingCol, storedOf(fields, 'moving')) }
}

function plainText(col, stored) {
  const real = fromStored(stored, col?.scale || 0)
  return `${formatNum(round2(real))}${col?.unit ? ` ${col.unit}` : ''}`
}

/**
 * A workout row read: { distance, moving, figure, distanceText, movingText,
 * figureText, others, text }. `distance` is metres and `moving` seconds
 * (record numbers, null when the row doesn't carry them); `figure` is the
 * sport's ('pace' or 'speed') when the row carries both, else null;
 * `others` the other columns the row carries, in order, as { key, label,
 * text } ("148 bpm"); `text` is rowFigure's line. Only what the row given
 * holds is read, so a row with a private value taken out (P8.3) prints no
 * pace from it. null for a tracker that isn't a workout.
 * opts: { system, owner }.
 */
export function rowReading(t, row, opts = {}) {
  if (!isWorkout(t)) return null
  const h = holderOf(t)
  const s = sportOf(t)
  const fields = fieldsOfRow(row)
  const vo = {}
  if (SYSTEMS.includes(opts.system)) vo.system = opts.system
  if (typeof opts.owner === 'boolean') vo.owner = opts.owner
  const dStored = storedOf(fields, 'distance')
  const { distance, moving } = numbersIn(fields, columnIn(h, 'moving'))
  const distanceText = dStored == null ? '' : measuredFigureStored(h, dStored, { field: 'distance', ...vo }) || ''
  const movingTxt = moving == null ? '' : clockText(moving)
  let figure = null
  let figureText = ''
  if (distance > 0 && moving > 0) {
    figure = s.figure
    figureText = figure === 'speed' ? speedOf(moving, distance, vo) : paceOf(moving, distance, { ...vo, sport: s })
  }
  const others = []
  for (const k of WORKOUT_KEYS) {
    if (k === 'distance' || k === 'moving') continue
    const stored = storedOf(fields, k)
    if (stored == null) continue
    const col = columnIn(h, k)
    const text = col?.dimension ? measuredFigureStored(h, stored, { field: k, ...vo }) || '' : plainText(col, stored)
    if (text) others.push({ key: k, label: col?.label || k, text })
  }
  const lead = [distanceText, movingTxt, figureText].filter(Boolean)
  const text = lead.length ? lead.join(' · ') : others.map((o) => `${o.label} ${o.text}`).join(' · ')
  return { distance, moving, figure, distanceText, movingText: movingTxt, figureText, others, text }
}

/**
 * A workout row as one line: its distance, moving time and pace or speed
 * ("10.2 km · 52:10 · 5:07 /km", "1,500 m · 28:00 · 1:52 /100 m",
 * "24.3 km · 1:00:00 · 24.3 km/h"), whichever of them it carries; a row
 * with neither distance nor time reads its other columns ("Average heart
 * rate 148 bpm"); '' for an empty row. null for a tracker that isn't a
 * workout (the caller keeps its own line). opts: { system, owner }.
 */
export function rowFigure(t, row, opts = {}) {
  const r = rowReading(t, row, opts)
  return r ? r.text : null
}

/**
 * A workout's bests over its rows: { longest, fastest }, each null when no
 * row says. longest = { metres, text, date, entry }; fastest = the row with
 * the best pace (both distance and time, the most metres a second): {
 * figure ('pace' | 'speed', the sport's), text, date, entry }. null for a
 * tracker that isn't a workout. opts: { system, owner }.
 *
 * The rows are compared by their numbers, and only the two that win are put
 * into words: the first of equal rows, as the rows come.
 */
export function workoutBests(t, entries, opts = {}) {
  if (!isWorkout(t)) return null
  const movingCol = columnIn(holderOf(t), 'moving')
  let longest = null
  let fastest = null
  for (const e of entries || []) {
    const { distance, moving } = numbersIn(fieldsOfRow(e), movingCol)
    if (!(distance > 0)) continue
    if (!longest || distance > longest.metres) longest = { metres: distance, entry: e }
    if (moving > 0 && (!fastest || distance / moving > fastest.mps)) fastest = { mps: distance / moving, entry: e }
  }
  const dateOf = (e) => e?.value?.date || null
  const read = (best) => best && rowReading(t, best.entry, opts)
  const far = read(longest)
  const fast = read(fastest)
  return {
    longest: far && { metres: far.distance, text: far.distanceText, date: dateOf(longest.entry), entry: longest.entry },
    fastest: fast && { figure: fast.figure, text: fast.figureText, date: dateOf(fastest.entry), entry: fastest.entry },
  }
}

// ---- metrics and goals ------------------------------------------------------------------

const capFirst = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s)

/**
 * The metrics (P8.2 #metric) a new workout of this sport carries, as
 * trackerMetrics.cleanMetrics writes them: this week's distance, the
 * sport's pace (or a ride's speed) this month, the longest, and the count
 * this week. Labels are trackerMetrics.suggestedLabel's for a workout of
 * the sport; keys come from them (trackerMetrics.metricKeyFrom). Fresh
 * objects each call.
 */
export function defaultMetrics(sport) {
  const s = sportEntry(sport)
  const figure =
    s.figure === 'speed'
      ? { key: 'speed-this-month', label: 'Speed this month', basis: 'ratio', field: 'distance', over: 'moving', aggregation: 'sum', period: 'month' }
      : { key: 'pace-this-month', label: 'Pace this month', basis: 'ratio', field: 'moving', over: 'distance', aggregation: 'sum', period: 'month' }
  return [
    { key: 'this-weeks-distance', label: 'This week’s distance', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week' },
    figure,
    { key: `longest-${s.noun}`, label: `Longest ${s.noun}`, basis: 'field', field: 'distance', aggregation: 'max', period: 'all' },
    { key: `${s.plural}-this-week`, label: `${capFirst(s.plural)} this week`, basis: 'count', aggregation: 'count', period: 'week' },
  ]
}

const SHAPE = ['basis', 'field', 'over', 'aggregation', 'period']
const sameShape = (a, b) => SHAPE.every((k) => (a?.[k] ?? null) === (b?.[k] ?? null))

/**
 * A workout's metrics after its sport changes from `from` to `to`: each one
 * still exactly a default of `from` (its shape and its label, and no target:
 * a default has none) becomes the same default of `to`, keeping its key;
 * every other metric (renamed, given a target, or added by hand) is kept as
 * it is, so a target the owner set is never dropped or carried into a
 * figure where it means something else (a pace's into a speed). Stored
 * figures never change. Returns a new array.
 */
export function metricsForSport(metrics, from, to) {
  const before = defaultMetrics(from)
  const after = defaultMetrics(to)
  return (Array.isArray(metrics) ? metrics : []).map((m) => {
    if (!isObj(m) || m.goal != null) return m
    const i = before.findIndex((d) => sameShape(d, m) && String(m.label ?? '') === d.label)
    if (i < 0) return m
    const next = after[i]
    return { ...next, key: m.key ?? next.key }
  })
}

/**
 * A weekly distance goal worth suggesting for a sport in its owner's
 * system (New tracker's Goal step; a preset can't carry a period): a reach
 * on the distance column's sum over the current Monday-start week, its
 * target stored in metres at scale 3 ("20 km a week", "5,000 m a week").
 */
export function weeklyDistanceGoal(sport, system = viewerSystem()) {
  const s = sportEntry(sport)
  const sys = SYSTEMS.includes(system) ? system : 'metric'
  const metres = toBase(s.weekly[sys], s.distanceDisplay[sys])
  return {
    type: 'reach',
    basis: 'field',
    key: 'distance',
    aggregation: 'sum',
    direction: 'increase',
    period: 'week',
    scope: 'current',
    targetValue: Math.round(metres * 1000),
  }
}

// ---- routes and imports (P8.6) ----------------------------------------------------------

/** Where a workout's routes may go (the lexicon's #routeSettings knownValues; absent = off). */
export const ROUTE_VISIBILITIES = Object.freeze(['public', 'private'])

/**
 * A workout's routes setting: 'public', 'private', or null (off: no
 * `routes`, one this app doesn't know, or a tracker that isn't a workout).
 * Takes what isWorkout takes (a store record, a bare value, a draft's
 * config). It knows nothing of spaces: utils/fieldPrivacy.js#routeVisibility
 * is the effective reading (null in a space), which every privacy decision
 * reads; this is the stored setting a settings screen shows.
 */
export function routesOf(t) {
  if (!isWorkout(t)) return null
  const v = modeHolder(t).routes?.visibility
  return ROUTE_VISIBILITIES.includes(v) ? v : null
}

/**
 * A tracker record's `routes` made fit to write (DELETES ONLY, never adds):
 * kept only on a workout (substrate 'dataset', entryMode 'workout') outside
 * a space with a visibility it knows, as exactly { visibility }; dropped
 * everywhere else (a key whose value is undefined included). The same record
 * when there is nothing to drop. Run it after the entryMode lock.
 */
export function cleanRoutes(substrate, record, { inSpace = false } = {}) {
  if (!isObj(record) || !('routes' in record)) return record
  const r = record.routes
  const v = isObj(r) ? r.visibility : undefined
  if (substrate === 'dataset' && record.entryMode === 'workout' && !inSpace && ROUTE_VISIBILITIES.includes(v)) {
    return Object.keys(r).length === 1 ? record : { ...record, routes: { visibility: v } }
  }
  const { routes: _routes, ...rest } = record
  return rest
}

/**
 * The line an import sheet shows under a workout found in a file whose
 * source says it is another sport than the tracker's (the row starts
 * unchecked): "This is a ride." when it names a sport the app knows,
 * "This isn’t a run." when it names one the app has no words for (a FIT
 * transition). null when it is the tracker's sport, names none, or the
 * tracker's own sport is one this app doesn't know (nothing to compare).
 * `summary` is utils/routeParse.js#summarise's ({ sport, sportNamed }).
 */
export function importSportLine(t, summary) {
  const own = getSport(storedSportOf(t))
  if (!own || !isObj(summary)) return null
  const other = getSport(summary.sport)
  if (other) return other.id === own.id ? null : `This is a ${other.noun}.`
  return summary.sportNamed ? `This isn’t a ${own.noun}.` : null
}

/**
 * A route drawing's accessible name: "Route of the run on Saturday, 10.2 km"
 * ("Route of the ride today"; "Route of the workout" for a sport the app
 * doesn't know). `day` is the day's words as a screen prints them (a weekday,
 * a date, or Today or Yesterday, which read without "on"); `distance` the
 * row's distance as printed. `t` is a tracker or a sport id.
 */
export function routeLabel(t, { day = '', distance = '' } = {}) {
  const s = sportEntry(t)
  const d = String(day || '').trim()
  const km = String(distance || '').trim()
  const when = !d ? '' : /^(today|yesterday)$/i.test(d) ? ` ${d.toLowerCase()}` : ` on ${d}`
  return `Route of the ${s.noun}${when}${km ? `, ${km}` : ''}`
}

const realOf = (x) => (typeof x === 'number' && Number.isFinite(x) ? x : null)

// One imported figure for a column, as the record stores it, or null when
// the summary doesn't hold it or the column isn't the workout's own shape
// (its fixed type and unit: never write a figure under another unit).
function importValue(key, col, s) {
  const def = FIELD_BY_KEY.get(key)
  if ((col.type || 'number') !== def.type) return null
  const scale = Number.isInteger(col.scale) ? col.scale : def.scale
  const unit = key === 'cadence' ? s.cadenceUnit : def.unit
  if (!unit || col.unit !== unit) return null
  const real = realOf(key === 'cadence' ? s.cadence : s[key])
  if (real == null) return null
  if (key === 'elevation' ? real < 0 : !(real > 0)) return null
  if (key === 'moving') {
    const secs = Math.round(real)
    return secs > 0 && secs <= MAX_MOVING ? toStored(secs, scale) : null
  }
  return toStored(real, scale)
}

/**
 * An imported workout's row (#fieldValue[], in WORKOUT_KEYS order) from its
 * figures in base units (utils/routeParse.js#summarise: distance and elevation in
 * metres, moving in seconds, hr, hrMax, cadence with its cadenceUnit,
 * calories): only the columns the tracker has on, each at its stored scale
 * (distance 10200.4 m → 10200400), a moving time over MAX_MOVING dropped, a
 * cadence only into a column of its unit (a ride's rpm never into a run's
 * spm), nothing the summary doesn't hold. Never a `value` key (R15). [] for
 * a tracker that isn't a workout.
 */
export function importFields(t, summary) {
  if (!isWorkout(t) || !isObj(summary)) return []
  const cols = (modeHolder(t).fields || []).filter(isObj)
  const out = []
  for (const key of WORKOUT_KEYS) {
    const col = cols.find((f) => f.key === key)
    if (!col) continue
    const v = importValue(key, col, summary)
    if (v != null) out.push({ key, value: v })
  }
  return out
}

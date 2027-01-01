// Units (D-24, D-25): km or miles, kg or lb, for every tracker that measures
// a physical quantity.
//
// The model, in one paragraph. A number tracker (input `value`) or a form's
// number column may name a `dimension` (distance, elevation, length, mass,
// volume, temperature, speed). When it does, every stored figure is in that
// dimension's BASE unit at a fixed scale (distance in metres at scale 3, mass
// in grams at scale 1…), and the record's own `unit`/`scale` hold that base
// unit and scale, so a reader that knows nothing about dimensions (another
// app, an agent, an older build) still reads a true figure ("5230 m").
// Nothing else changes: goals, sums, comparisons, streaks and challenge
// totals all run in base units, so rounding never decides whether a goal is
// met. Conversion happens only at the edges: a typed figure converts to the
// base unit on the way in (`displayToStored`), and a printed one converts on
// the way out (`formatMeasure`, `storedToDisplay`).
//
// Whose units: each viewer's own (D-25). The account picks Metric or Imperial
// (`preferences.units`; absent, the device's region decides). A tracker or a
// column may pin its OWNER's unit (`unitOverride`: a swimmer's yards); the
// owner types and reads in the pin, and everyone else reads the pin's
// counterpart in their own system (yards read as metres on metric).
//
// A free-text unit (glasses, pages, $) has no dimension and never converts;
// `measureOf` returns null for it and callers keep their old path.
//
// Workouts (D-28, P8.5): a workout's distance column (a form with
// `entryMode: 'workout'`) reads by its SPORT, not a pin: a swim's or a row's
// in metres or yards for every viewer (by their system), every other
// sport's in km or mi, and all of them print with trailing zeros dropped
// ("10.2 km", "5 km"). `measureOf` says so on that column alone (`reads`,
// `trim`), so every other measure is what it was. An owner's pin still wins
// for the owner (D-25), and others read its counterpart.
//
// How precise (D-54): a unit has places of its own (`decimals`), and a
// tracker's or a column's owner may choose others with `precision`
// ({ unit, places }: water in whole fl oz). It is for reading and typing
// alone, never a stored figure, and it names the unit it was chosen in, so
// it holds for everyone who reads that unit and for nobody else ("0 fl oz"
// beside "355 ml"). `decimalsOf` and `stepOf` read a measure's places and
// nudge; `decimalsFor` and `stepFor` are the unit's own.
//
// Pure, except the viewer registry (`setUnitsViewer`), which the app fills
// from the preferences record and the session the way `utils/haptics.js`'s
// `setHapticsEnabled` is filled: app/effects/PreferencesSync.jsx. Every
// function takes an explicit `system` (and `owner`) when a caller has one;
// the registry is only the default. scripts/check-units.mjs asserts it.

import { isSpaceUri, parseSpaceUri } from './spaceUri.js'
import { clockText } from './duration.js'
import { formatPlaces } from './format.js'

/** The two measurement systems (D-24). */
export const SYSTEMS = ['metric', 'imperial']

export const SYSTEM_WORDS = { metric: 'Metric', imperial: 'Imperial' }

// ---- units -------------------------------------------------------------------
// Every unit converts to its family's base: metres, grams, millilitres, °C or
// metres a second. `factor` multiplies a display figure into base; temperature
// is affine and carries its own pair of functions. `decimals` is how many
// places a figure shows; `step` is one nudge of a picker.

const lin = (factor) => ({
  toBase: (x) => x * factor,
  fromBase: (x) => x / factor,
})

export const UNITS = {
  km: { id: 'km', family: 'm', system: 'metric', decimals: 2, step: 0.1, words: 'kilometres', ...lin(1000) },
  m: { id: 'm', family: 'm', system: 'metric', decimals: 0, step: 1, words: 'metres', ...lin(1) },
  cm: { id: 'cm', family: 'm', system: 'metric', decimals: 1, step: 0.5, words: 'centimetres', ...lin(0.01) },
  mm: { id: 'mm', family: 'm', system: 'metric', decimals: 1, step: 0.5, words: 'millimetres', ...lin(0.001) },
  mi: { id: 'mi', family: 'm', system: 'imperial', decimals: 2, step: 0.1, words: 'miles', ...lin(1609.344) },
  yd: { id: 'yd', family: 'm', system: 'imperial', decimals: 0, step: 1, words: 'yards', ...lin(0.9144) },
  ft: { id: 'ft', family: 'm', system: 'imperial', decimals: 0, step: 1, words: 'feet', ...lin(0.3048) },
  in: { id: 'in', family: 'm', system: 'imperial', decimals: 1, step: 0.5, words: 'inches', ...lin(0.0254) },
  kg: { id: 'kg', family: 'g', system: 'metric', decimals: 1, step: 0.1, words: 'kilograms', ...lin(1000) },
  g: { id: 'g', family: 'g', system: 'metric', decimals: 0, step: 1, words: 'grams', ...lin(1) },
  lb: { id: 'lb', family: 'g', system: 'imperial', decimals: 1, step: 0.1, words: 'pounds', ...lin(453.59237) },
  oz: { id: 'oz', family: 'g', system: 'imperial', decimals: 1, step: 0.1, words: 'ounces', ...lin(28.349523125) },
  ml: { id: 'ml', family: 'ml', system: 'metric', decimals: 0, step: 10, words: 'millilitres', ...lin(1) },
  L: { id: 'L', family: 'ml', system: 'metric', decimals: 2, step: 0.1, words: 'litres', ...lin(1000) },
  'fl oz': { id: 'fl oz', family: 'ml', system: 'imperial', decimals: 1, step: 1, words: 'fluid ounces', ...lin(29.5735295625) },
  '°C': { id: '°C', family: 'C', system: 'metric', decimals: 1, step: 0.1, words: 'degrees Celsius', ...lin(1) },
  '°F': {
    id: '°F',
    family: 'C',
    system: 'imperial',
    decimals: 1,
    step: 0.1,
    words: 'degrees Fahrenheit',
    toBase: (f) => ((f - 32) * 5) / 9,
    fromBase: (c) => (c * 9) / 5 + 32,
  },
  'km/h': { id: 'km/h', family: 'mps', system: 'metric', decimals: 1, step: 0.1, words: 'kilometres an hour', ...lin(1 / 3.6) },
  mph: { id: 'mph', family: 'mps', system: 'imperial', decimals: 1, step: 0.1, words: 'miles an hour', ...lin(0.44704) },
}

// ---- dimensions --------------------------------------------------------------
// What a tracker or a column can measure. `base`/`scale` are what the record
// stores (`unit`/`scale`); `metric`/`imperial` are the units a viewer reads
// when nothing is pinned; `units` are the pins an owner may choose, in picker
// order; `counterpart` maps a pin to the unit a viewer on the other system
// reads (D-25: yards read as metres on metric, not as kilometres).

export const DIMENSIONS = {
  distance: {
    id: 'distance',
    label: 'Distance',
    base: 'm',
    scale: 3,
    metric: 'km',
    imperial: 'mi',
    units: ['km', 'mi', 'm', 'yd'],
    counterpart: { km: 'mi', mi: 'km', m: 'yd', yd: 'm' },
  },
  elevation: {
    id: 'elevation',
    label: 'Elevation',
    base: 'm',
    scale: 3,
    metric: 'm',
    imperial: 'ft',
    units: ['m', 'ft'],
    counterpart: { m: 'ft', ft: 'm' },
  },
  length: {
    id: 'length',
    label: 'Length',
    base: 'm',
    scale: 4,
    metric: 'cm',
    imperial: 'in',
    units: ['cm', 'in', 'mm', 'm', 'ft'],
    counterpart: { cm: 'in', in: 'cm', mm: 'in', m: 'ft', ft: 'm' },
  },
  mass: {
    id: 'mass',
    label: 'Weight',
    base: 'g',
    scale: 1,
    metric: 'kg',
    imperial: 'lb',
    units: ['kg', 'lb', 'g', 'oz'],
    counterpart: { kg: 'lb', lb: 'kg', g: 'oz', oz: 'g' },
  },
  volume: {
    id: 'volume',
    label: 'Volume',
    base: 'ml',
    scale: 1,
    metric: 'ml',
    imperial: 'fl oz',
    units: ['ml', 'L', 'fl oz'],
    counterpart: { ml: 'fl oz', L: 'fl oz', 'fl oz': 'ml' },
  },
  temperature: {
    id: 'temperature',
    label: 'Temperature',
    base: '°C',
    scale: 2,
    metric: '°C',
    imperial: '°F',
    units: ['°C', '°F'],
    counterpart: { '°C': '°F', '°F': '°C' },
  },
  speed: {
    id: 'speed',
    label: 'Speed',
    base: 'm/s',
    scale: 3,
    metric: 'km/h',
    imperial: 'mph',
    units: ['km/h', 'mph'],
    counterpart: { 'km/h': 'mph', mph: 'km/h' },
  },
}

/** Picker order of the dimensions. */
export const DIMENSION_ORDER = ['distance', 'mass', 'volume', 'length', 'elevation', 'temperature', 'speed']

/** Is this a dimension id the app knows? */
export function isDimension(id) {
  return typeof id === 'string' && Object.prototype.hasOwnProperty.call(DIMENSIONS, id)
}

/** Is `unitId` a unit `dimension` may pin? */
export function isUnitOf(unitId, dimension) {
  return isDimension(dimension) && DIMENSIONS[dimension].units.includes(unitId)
}

/** The pins an owner may choose for a dimension, in picker order ([] for an unknown one). */
export function unitsForDimension(dimension) {
  return isDimension(dimension) ? [...DIMENSIONS[dimension].units] : []
}

// ---- the viewer ----------------------------------------------------------------
// Who is reading, and in which system. Filled by app/effects/PreferencesSync.jsx
// (the preferences record, else the device's region) and the session's DID.
// Signed out (a public page), the DID is null and the system is the device's.

const viewer = { system: null, did: null }

/** Set who is reading. Either key may be omitted to keep it. */
export function setUnitsViewer({ system, did } = {}) {
  if (system !== undefined) viewer.system = SYSTEMS.includes(system) ? system : null
  if (did !== undefined) viewer.did = typeof did === 'string' && did ? did : null
}

/** The reader's system: the one set, else the device's region. */
export function viewerSystem() {
  return viewer.system || defaultSystem(deviceLocale())
}

/** The reader's DID, or null signed out. */
export function viewerDid() {
  return viewer.did
}

function deviceLocale() {
  try {
    if (typeof navigator !== 'undefined' && navigator.language) return navigator.language
  } catch {
    /* no navigator (a check script) */
  }
  try {
    return Intl.DateTimeFormat().resolvedOptions().locale || 'en-GB'
  } catch {
    return 'en-GB'
  }
}

// Regions that use US customary units day to day (D-24): the US, Liberia and
// Myanmar. Everyone else reads metric unless they choose otherwise.
const IMPERIAL_REGIONS = new Set(['US', 'LR', 'MM', 'PR', 'GU', 'VI', 'AS', 'MP', 'UM'])

/** The system a device's locale suggests ("en-US" → imperial, "en-GB" → metric). */
export function defaultSystem(locale) {
  const tag = String(locale || '').trim()
  if (!tag) return 'metric'
  let region = ''
  try {
    const loc = new Intl.Locale(tag)
    region = loc.region || (typeof loc.maximize === 'function' ? loc.maximize().region : '') || ''
  } catch {
    const m = /[-_]([A-Za-z]{2})\b/.exec(tag)
    region = m ? m[1] : ''
  }
  return IMPERIAL_REGIONS.has(String(region).toUpperCase()) ? 'imperial' : 'metric'
}

/** The system to read in: the account's choice, else the locale's. */
export function resolveSystem(pref, locale) {
  return SYSTEMS.includes(pref) ? pref : defaultSystem(locale)
}

/** The system to read in on this device: the account's choice, else the device's region. */
export function systemFromPreference(pref) {
  return resolveSystem(pref, deviceLocale())
}

// ---- a measure -----------------------------------------------------------------

// Whose record a uri names: its author. A public uri's authority is its repo,
// but a space record's authority is whoever made the space; its author is the
// DID after the skey (spaceUri.js), so a member's pin in someone else's group
// space reads as theirs and not the group creator's.
function didOfUri(uri) {
  const s = String(uri || '')
  if (isSpaceUri(s)) {
    const author = parseSpaceUri(s)?.did || ''
    return author.startsWith('did:') ? author : null
  }
  if (!s.startsWith('at://')) return null
  const authority = s.slice(5).split('/')[0]
  return authority.startsWith('did:') ? authority : null
}

/**
 * The units a workout's distance reads in, by sport, where it isn't the
 * dimension's own (km or mi): a swim's and a row's in metres or yards. The
 * same table as utils/workout.js's SPORTS[*].distanceDisplay (this file must
 * not import that one; scripts/check-workouts.mjs asserts they agree).
 */
export const SPORT_DISTANCE_UNITS = Object.freeze({
  swim: Object.freeze({ metric: 'm', imperial: 'yd' }),
  row: Object.freeze({ metric: 'm', imperial: 'yd' }),
})

/**
 * What a tracker (or one of its form columns) measures, or null when it has a
 * free-text unit. `tracker` is a store record ({ uri, value }) or its value;
 * `fieldKey` picks a dataset column, a rollup (`{ rollup: key }`) or nothing.
 *
 *   { dimension, base, scale, override, ownerDid }
 *
 * `base`/`scale` are the dimension's, whatever the record says, so a hand-made
 * record with a wrong scale still reads as the contract says it is stored.
 * A workout's distance column (D-28) adds `trim: true` (its figures drop
 * trailing zeros) and, for a swim or a row, `reads` ({ metric, imperial }:
 * the units its viewers read without a pin, SPORT_DISTANCE_UNITS); no other
 * measure carries either key. One whose owner chose how precise it is (D-54)
 * adds `precision` ({ unit, places }); without one there is no such key.
 */
export function measureOf(tracker, fieldKey = null) {
  if (!tracker) return null
  const value = tracker.value && typeof tracker.value === 'object' ? tracker.value : tracker
  const ownerDid = didOfUri(tracker.uri) || (typeof tracker.did === 'string' ? tracker.did : null)
  let holder = value
  if (fieldKey && typeof fieldKey === 'object' && fieldKey.rollup) {
    holder = (value.rollups || []).find((r) => r && r.key === fieldKey.rollup) || null
  } else if (fieldKey) {
    holder = (value.fields || []).find((f) => f && f.key === fieldKey) || null
    // Only a number column measures; a duration, a rating or a toggle never does.
    if (holder && holder.type && holder.type !== 'number') return null
    const m = measureOfSpec(holder, ownerDid)
    if (m && m.dimension === 'distance' && value.entryMode === 'workout') {
      const reads = SPORT_DISTANCE_UNITS[value.sport]
      return reads ? { ...m, reads, trim: true } : { ...m, trim: true }
    }
    return m
  } else {
    // A tracker measures only as an amount (input `value`), and never while it
    // counts another app's records: a connection's figures are in the source's
    // own units, which the app can't know.
    if (value.inputMethod && value.inputMethod !== 'value') return null
    if (value.connection) return null
  }
  return measureOfSpec(holder, ownerDid)
}

/**
 * The same for a bare spec carrying `dimension`, `unitOverride` and
 * `precision` (a field, a rollup, a challenge's template, a draft).
 * `ownerDid` says whose pin it is.
 */
export function measureOfSpec(spec, ownerDid = null) {
  if (!spec || !isDimension(spec.dimension)) return null
  const dim = DIMENSIONS[spec.dimension]
  const override = isUnitOf(spec.unitOverride, spec.dimension) ? spec.unitOverride : null
  const precision = cleanPrecision(spec.precision, spec.dimension)
  return { dimension: dim.id, base: dim.base, scale: dim.scale, override, ownerDid: ownerDid || null, ...(precision ? { precision } : {}) }
}

// ---- how precise (D-54) ----------------------------------------------------------

// The most places offered, as for a typed unit (5, 5.2, 5.25).
const MAX_PLACES = 2

/**
 * The places a unit of a dimension may be read and typed at, fewest first:
 * up to two, and never finer than the record can tell apart (a tenth of a
 * gram is the smallest weight stored, so grams go to one place). [] for a
 * unit the dimension hasn't got.
 */
export function placesOffered(unitId, dimension) {
  if (!isUnitOf(unitId, dimension)) return []
  const { scale } = DIMENSIONS[dimension]
  const one = (UNITS[unitId].toBase(1) - UNITS[unitId].toBase(0)) * 10 ** scale
  const out = []
  for (let p = 0; p <= MAX_PLACES; p++) if (one / 10 ** p >= 1 - 1e-9) out.push(p)
  return out
}

/** A record's or a draft's `precision` as `{ unit, places }`, or null when it isn't one of this dimension's. */
export function cleanPrecision(precision, dimension) {
  const { unit, places } = precision && typeof precision === 'object' ? precision : {}
  return placesOffered(unit, dimension).includes(places) ? { unit, places } : null
}

/**
 * The `precision` a record or a draft keeps once `places` is chosen for
 * `unit`: null for the unit's own, which needs none.
 */
export function precisionFor(unitId, places, dimension) {
  return places === decimalsFor(unitId) ? null : cleanPrecision({ unit: unitId, places }, dimension)
}

/** How many places a measure's figures show in `unitId`: its owner's choice for that unit, else the unit's own. */
export function decimalsOf(measure, unitId) {
  const p = measure?.precision
  return p && p.unit === unitId ? p.places : decimalsFor(unitId)
}

/** One nudge of a picker for a measure in `unitId`: the unit's own, and never less than its places show. */
export function stepOf(measure, unitId) {
  return Math.max(stepFor(unitId), 10 ** -decimalsOf(measure, unitId))
}

/**
 * The unit a measure is read in.
 *   opts.system  the reader's system (default: the viewer's)
 *   opts.owner   true when the reader owns it, so a pin is read as pinned
 *                (default: the measure's owner is the viewer)
 */
export function displayUnit(measure, opts = {}) {
  if (!measure || !isDimension(measure.dimension)) return null
  const dim = DIMENSIONS[measure.dimension]
  const system = SYSTEMS.includes(opts.system) ? opts.system : viewerSystem()
  const owner = typeof opts.owner === 'boolean' ? opts.owner : !!measure.ownerDid && measure.ownerDid === viewerDid()
  const pin = measure.override
  if (pin && owner) return pin
  // A workout's sport may read its distance in its own units (a swim's metres).
  const own = (measure.reads && UNITS[measure.reads[system]] && measure.reads[system]) || dim[system]
  if (pin) return UNITS[pin].system === system ? pin : dim.counterpart[pin] || own
  return own
}

// ---- converting ----------------------------------------------------------------

/** A base figure (metres, grams…) in `unitId` (a REAL number). */
export function toDisplay(realBase, unitId) {
  const u = UNITS[unitId]
  const n = Number(realBase)
  if (!u || !Number.isFinite(n)) return null
  return u.fromBase(n)
}

/** A figure in `unitId` back to the base unit (a REAL number). */
export function toBase(realDisplay, unitId) {
  const u = UNITS[unitId]
  const n = Number(realDisplay)
  if (!u || !Number.isFinite(n)) return null
  return u.toBase(n)
}

/** A stored integer (base unit, the dimension's scale) → a REAL figure in the reader's unit. */
export function storedToDisplay(stored, measure, opts = {}) {
  if (!measure) return null
  const n = Number(stored)
  if (!Number.isFinite(n)) return null
  const unit = opts.unit || displayUnit(measure, opts)
  return toDisplay(n / 10 ** measure.scale, unit)
}

/** A REAL figure typed in the reader's unit → the stored integer (base unit, the dimension's scale). */
export function displayToStored(realDisplay, measure, opts = {}) {
  if (!measure) return null
  const unit = opts.unit || displayUnit(measure, opts)
  const base = toBase(realDisplay, unit)
  if (base == null) return null
  return Math.round(base * 10 ** measure.scale)
}

/** A stored integer → a REAL base figure (metres, grams…). */
export function storedToBase(stored, measure) {
  const n = Number(stored)
  if (!measure || !Number.isFinite(n)) return null
  return n / 10 ** measure.scale
}

/** How many places a unit shows of its own (a measure's: `decimalsOf`). */
export function decimalsFor(unitId) {
  return UNITS[unitId]?.decimals ?? 0
}

/** One nudge of a picker in a unit, of its own (a measure's: `stepOf`). */
export function stepFor(unitId) {
  return UNITS[unitId]?.step ?? 1
}

/** The unit's words for a screen reader or a settings row ("kilometres"). */
export function unitWords(unitId) {
  return UNITS[unitId]?.words || unitId || ''
}

// ---- printing ------------------------------------------------------------------

/**
 * A REAL display figure as text: thousands grouped, the unit's places
 * ("5.23", "1,650"), in the reader's signs (format.js#formatPlaces). `trim`
 * drops trailing zeros ("100" not "100.00"), for targets and picks; `places`
 * are a measure's own (`decimalsOf`) where there is one.
 */
export function formatNumberIn(realDisplay, unitId, { trim = false, places = decimalsFor(unitId) } = {}) {
  const n = Number(realDisplay)
  if (realDisplay == null || !Number.isFinite(n)) return ''
  return formatPlaces(n, places, { trim })
}

/**
 * A REAL base figure (metres, grams…) as the reader reads it: "5.23 km",
 * "3.25 mi", "82.4 kg". opts: system, owner, unit (force one), trim,
 * bare (no unit), places (in place of the measure's: a rate's). A measure
 * that says `trim` (a workout's distance) trims unless opts.trim says
 * otherwise ("10.2 km").
 */
export function formatMeasure(realBase, measure, opts = {}) {
  if (!measure || realBase == null || !Number.isFinite(Number(realBase))) return ''
  const unit = opts.unit || displayUnit(measure, opts)
  const trim = opts.trim != null ? !!opts.trim : !!measure.trim
  const s = formatNumberIn(toDisplay(realBase, unit), unit, { trim, places: opts.places ?? decimalsOf(measure, unit) })
  return opts.bare ? s : `${s} ${unit}`
}

/** A stored integer as the reader reads it ("5.23 km"). */
export function formatStoredMeasure(stored, measure, opts = {}) {
  return formatMeasure(storedToBase(stored, measure), measure, opts)
}

// ---- pace and speed (worked out, never stored) ---------------------------------

/** "min/km" or "min/mi": what pace is read per, for a system. */
export function paceUnit(system = viewerSystem()) {
  return system === 'imperial' ? 'mi' : 'km'
}

/**
 * A pace from a time and a distance: "5:30 /km", "8:51 /mi". `seconds` and
 * `metres` are REAL base figures; '' when either is missing or zero.
 * `opts.per` reads it per another unit and `opts.count` per that many of it
 * (a swim's "1:52 /100 m", a row's "2:05 /500 m"); without them it is per km
 * or mi by the system.
 */
export function formatPace(seconds, metres, opts = {}) {
  const s = Number(seconds)
  const m = Number(metres)
  if (!Number.isFinite(s) || !Number.isFinite(m) || s <= 0 || m <= 0) return ''
  const per = (UNITS[opts.per] && opts.per) || paceUnit(SYSTEMS.includes(opts.system) ? opts.system : viewerSystem())
  const count = Number.isFinite(Number(opts.count)) && Number(opts.count) > 0 ? Number(opts.count) : 1
  const clock = clockText(s / (m / (UNITS[per].toBase(1) * count))) || '0:00'
  return opts.bare ? clock : `${clock} /${count !== 1 ? `${count} ` : ''}${per}`
}

/** A speed from a time and a distance: "24.3 km/h", "15.1 mph". */
export function formatSpeed(seconds, metres, opts = {}) {
  const s = Number(seconds)
  const m = Number(metres)
  if (!Number.isFinite(s) || !Number.isFinite(m) || s <= 0 || m < 0) return ''
  const system = SYSTEMS.includes(opts.system) ? opts.system : viewerSystem()
  const unit = DIMENSIONS.speed[system]
  return formatMeasure(m / s, measureOfSpec({ dimension: 'speed' }), { ...opts, unit })
}

// ---- writing a measure -----------------------------------------------------------

/**
 * The record fields a create or a settings save writes for a measured tracker
 * or column: `dimension`, the base `unit` and `scale`, and `unitOverride` only
 * when the owner picked a unit their own system wouldn't give them. `picked`
 * is a unit id from `unitsForDimension` (or null for the system's own).
 */
export function measureFields(dimension, picked = null, system = viewerSystem()) {
  if (!isDimension(dimension)) return null
  const dim = DIMENSIONS[dimension]
  const out = { dimension: dim.id, unit: dim.base, scale: dim.scale }
  const sys = SYSTEMS.includes(system) ? system : 'metric'
  if (picked && isUnitOf(picked, dimension) && picked !== dim[sys]) out.unitOverride = picked
  return out
}

/** The unit an owner sees picked in a settings row (their pin, else their system's). */
export function pickedUnit(spec, system = viewerSystem()) {
  if (!spec || !isDimension(spec.dimension)) return null
  if (isUnitOf(spec.unitOverride, spec.dimension)) return spec.unitOverride
  return DIMENSIONS[spec.dimension][SYSTEMS.includes(system) ? system : 'metric']
}

// ---- recognising a typed unit ------------------------------------------------------
// A free-text unit someone types or a preset carries, read as a unit the app
// can convert: "km", "Kms", "kilometres", "miles", "lbs", "litres". Used to
// offer a measured unit in place of a typed one; never applied silently.

const UNIT_WORDS = {
  km: ['km', 'kms', 'kilometer', 'kilometers', 'kilometre', 'kilometres'],
  mi: ['mi', 'mile', 'miles'],
  m: ['m', 'meter', 'meters', 'metre', 'metres'],
  yd: ['yd', 'yds', 'yard', 'yards'],
  ft: ['ft', 'foot', 'feet'],
  cm: ['cm', 'cms', 'centimeter', 'centimeters', 'centimetre', 'centimetres'],
  mm: ['mm', 'millimeter', 'millimeters', 'millimetre', 'millimetres'],
  in: ['in', 'inch', 'inches'],
  kg: ['kg', 'kgs', 'kilo', 'kilos', 'kilogram', 'kilograms'],
  g: ['g', 'gram', 'grams', 'gramme', 'grammes'],
  lb: ['lb', 'lbs', 'pound', 'pounds'],
  oz: ['oz', 'ounce', 'ounces'],
  ml: ['ml', 'milliliter', 'milliliters', 'millilitre', 'millilitres'],
  L: ['l', 'liter', 'liters', 'litre', 'litres'],
  'fl oz': ['fl oz', 'floz', 'fl. oz', 'fluid ounce', 'fluid ounces'],
  '°C': ['°c', 'celsius', 'degc', 'deg c'],
  '°F': ['°f', 'fahrenheit', 'degf', 'deg f'],
  'km/h': ['km/h', 'kmh', 'kph', 'kmph'],
  mph: ['mph', 'mi/h'],
}

const WORD_TO_UNIT = (() => {
  const out = new Map()
  for (const [id, words] of Object.entries(UNIT_WORDS)) for (const w of words) out.set(w, id)
  return out
})()

// A typed unit's dimension when its family has one obvious dimension.
const FAMILY_DIMENSION = { km: 'distance', mi: 'distance', yd: 'distance', m: 'distance', ft: 'elevation', cm: 'length', mm: 'length', in: 'length' }

/**
 * A typed unit as `{ dimension, unit }`, or null when it isn't one the app
 * converts ("glasses", "$", "pages"). `hint` picks the dimension when a unit
 * belongs to several ("m" is distance by default, elevation with a hint).
 */
export function recogniseUnit(text, hint = null) {
  const key = String(text || '').trim().toLowerCase().replace(/\s+/g, ' ')
  if (!key) return null
  const unit = WORD_TO_UNIT.get(key)
  if (!unit) return null
  if (hint && isUnitOf(unit, hint)) return { dimension: hint, unit }
  const family = UNITS[unit].family
  let dimension = null
  if (family === 'm') dimension = FAMILY_DIMENSION[unit] || 'distance'
  else if (family === 'g') dimension = 'mass'
  else if (family === 'ml') dimension = 'volume'
  else if (family === 'C') dimension = 'temperature'
  else if (family === 'mps') dimension = 'speed'
  return dimension && isUnitOf(unit, dimension) ? { dimension, unit } : null
}

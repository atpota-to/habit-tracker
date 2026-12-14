// Units (D-24, D-25) for the MCP server: what a measured tracker or dataset
// column stores, and how a figure in any unit of its dimension converts to it.
//
// A tracker that measures a physical quantity (a number tracker entered as an
// amount, not connected) or a dataset number column names a `dimension`. Its
// stored values are then in that dimension's BASE unit at a fixed scale
// (distance in metres at scale 3, mass in grams at scale 1…), and the record's
// own `unit`/`scale` hold that base unit and scale. The server converts a
// figure given in any unit of the dimension into that base on the way in, and
// reads stored values back as base-unit figures (a true figure, "5230 m").
//
// A PARITY CONTRACT, like TRACKER_COLLECTIONS: src/utils/units.js (DIMENSIONS
// and UNITS) in the app is the source of truth. This package can't import the
// app's src/, so this is a copy of what the server needs: each dimension's
// base unit, stored scale and units (in the app's picker order), and every
// unit's conversion into its base. Change one, change both.

// display figure → base figure, per unit (the app's UNITS[id].toBase)
const lin = (factor) => (x) => x * factor

const TO_BASE = {
  km: lin(1000),
  mi: lin(1609.344),
  m: lin(1),
  yd: lin(0.9144),
  ft: lin(0.3048),
  cm: lin(0.01),
  in: lin(0.0254),
  mm: lin(0.001),
  kg: lin(1000),
  lb: lin(453.59237),
  g: lin(1),
  oz: lin(28.349523125),
  ml: lin(1),
  L: lin(1000),
  'fl oz': lin(29.5735295625),
  '°C': lin(1),
  '°F': (f) => ((f - 32) * 5) / 9,
  'km/h': lin(1 / 3.6),
  mph: lin(0.44704),
  'm/s': lin(1), // speed's base, accepted as given
}

/** Each dimension's label, stored base unit and scale, and the units it takes. */
export const DIMENSIONS = {
  distance: { label: 'Distance', base: 'm', scale: 3, units: ['km', 'mi', 'm', 'yd'] },
  elevation: { label: 'Elevation', base: 'm', scale: 3, units: ['m', 'ft'] },
  length: { label: 'Length', base: 'm', scale: 4, units: ['cm', 'in', 'mm', 'm', 'ft'] },
  mass: { label: 'Weight', base: 'g', scale: 1, units: ['kg', 'lb', 'g', 'oz'] },
  volume: { label: 'Volume', base: 'ml', scale: 1, units: ['ml', 'L', 'fl oz'] },
  temperature: { label: 'Temperature', base: '°C', scale: 2, units: ['°C', '°F'] },
  speed: { label: 'Speed', base: 'm/s', scale: 3, units: ['km/h', 'mph'] },
}

const isDimension = (id) => typeof id === 'string' && Object.prototype.hasOwnProperty.call(DIMENSIONS, id)

function measureOf(dimension) {
  const d = DIMENSIONS[dimension]
  return { dimension, label: d.label, base: d.base, scale: d.scale, units: [...d.units] }
}

/**
 * What a tracker record measures, or null for a free-text unit. Mirrors the
 * app's units.js#measureOf: only an amount (inputMethod absent or 'value') that
 * isn't connected to another app (a connection counts in the source's units).
 */
export function measureOfTracker(v) {
  if (!v || !isDimension(v.dimension)) return null
  if (v.inputMethod && v.inputMethod !== 'value') return null
  if (v.connection) return null
  return measureOf(v.dimension)
}

/** The same for a dataset column (#field): only a number column measures. */
export function measureOfColumn(f) {
  if (!f || !isDimension(f.dimension)) return null
  if (f.type && f.type !== 'number') return null
  return measureOf(f.dimension)
}

/** A pin (unitOverride) when it is one of the measure's units, else null. */
export function pinOf(measure, unitOverride) {
  return measure && measure.units.includes(unitOverride) ? unitOverride : null
}

/**
 * A unit someone passed, as one of the measure's unit ids (case-insensitive and
 * exact: 'KM' → 'km', 'l' → 'L'; the base, e.g. 'm/s', is accepted too), or null.
 */
export function unitIdFor(measure, text) {
  if (!measure || text == null) return null
  const key = String(text).trim().replace(/\s+/g, ' ').toLowerCase()
  if (!key) return null
  const ids = measure.units.includes(measure.base) ? measure.units : [...measure.units, measure.base]
  return ids.find((id) => id.toLowerCase() === key) || null
}

/** A figure in `unitId` → a REAL base figure (metres, grams…), or null for an unknown unit. */
export function toBaseIn(unitId, value) {
  const toBase = Object.prototype.hasOwnProperty.call(TO_BASE, unitId) ? TO_BASE[unitId] : null
  const n = Number(value)
  if (!toBase || value == null || !Number.isFinite(n)) return null
  return toBase(n)
}

/** A figure in `unitId` → the stored integer (the base unit, at the DIMENSION's scale). */
export function toStoredIn(measure, value, unitId) {
  const base = measure ? toBaseIn(unitId, value) : null
  if (base == null) return null
  return Math.round(base * 10 ** measure.scale)
}

/** The units a measure takes, as words: "km, mi, m or yd". */
export function unitList(measure) {
  const u = measure?.units || []
  return u.length > 1 ? `${u.slice(0, -1).join(', ')} or ${u[u.length - 1]}` : u.join('')
}

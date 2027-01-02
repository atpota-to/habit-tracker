// Figure helpers (pure, P8.1): the shapes several screens build over the
// figures adapter (utils/figures.js), kept in one place so a measured
// tracker reads the same way on every screen.
//
// Every helper returns null (or '' for an input's text) for a free-text
// tracker, so a caller keeps its own formatting for it:
//
//   const m = measuredOf(t, cur, target)
//   return m ?? `${fmtReal(cur, scale)} of ${fmtReal(target, scale)} ${unit}`
//
// `t` is a store record ({ uri, value }) or a bare value/spec, as in
// figures.js; pass the record whenever there is one, so its owner reads their
// pin and everyone else its counterpart (D-25). Numbers are named as in
// figures.js: stored (the record's integer), record (stored / 10^scale, the
// base unit for a measured tracker) and display (what a person reads).
//
// Imports only ./scale.js and ./figures.js: goals.js and trackerSettings.js
// import this file, so importing them here would cycle.

import { fromStored, toStored } from './scale.js'
import {
  displayNumberText,
  displayToRecord,
  displayToStoredNumber,
  figureDecimals,
  figureUnit,
  isMeasured,
  measureFor,
  measuredFigure,
  recordScale,
  recordToDisplay,
  storedToDisplayNumber,
} from './figures.js'

function valueOf(t) {
  return t?.value && typeof t.value === 'object' ? t.value : t || {}
}

function finite(x) {
  return x != null && x !== '' && Number.isFinite(Number(x))
}

/**
 * "14.10 of 20 km": a running figure against a target, the target trimmed.
 * Null for free text.
 */
export function measuredOf(t, curRecord, targetRecord, opts = {}) {
  if (!isMeasured(t, opts)) return null
  return `${measuredFigure(t, curRecord, { ...opts, bare: true })} of ${measuredFigure(t, targetRecord, { ...opts, trim: true })}`
}

/**
 * The change from one record number to another as a reader reads it:
 * { zero, sign, text, display }. The difference is of DISPLAY numbers, so a
 * °F change is right (never recordToDisplay(to - from)). `zero` is true when
 * the change prints as nothing at the reader's places (20 g reads "0.0").
 * `sign` is '+' or '−' (U+2212); `text` is the magnitude with its unit.
 * Null for free text.
 */
export function measuredChange(t, fromRecord, toRecord, opts = {}) {
  if (!isMeasured(t, opts)) return null
  const display = (recordToDisplay(t, toRecord ?? 0, opts) ?? 0) - (recordToDisplay(t, fromRecord ?? 0, opts) ?? 0)
  const mag = displayNumberText(t, Math.abs(display), opts)
  return {
    zero: mag === displayNumberText(t, 0, opts),
    sign: display < 0 ? '−' : '+',
    text: `${mag} ${figureUnit(t, opts)}`,
    display,
  }
}

/**
 * The figures holder for a feed item: its tracker record when the item
 * carries one, else a spec built from the item's denormalised tracker
 * fields under the tracker's uri (whose DID is the owner). Never pass the
 * item itself to the figures adapter: its `value` is the entry's figure.
 * A workout's item (D-28) carries `entryMode` and `sport`, so its holder
 * does too (a swim's distance reads metres; utils/workout.js reads it). What
 * a tracker that counts itself counts comes off the record the item carries
 * (`trackerRecord`), for its unit beside one (connection.js#unitFor). Nothing
 * else gains a key.
 */
export function itemTracker(item) {
  if (item?.tracker?.value) return item.tracker
  return {
    uri: item?.trackerUri || item?.uri || null,
    value: {
      inputMethod: item?.inputMethod || undefined,
      unit: item?.unit || '',
      scale: item?.scale || 0,
      dimension: item?.dimension,
      unitOverride: item?.unitOverride,
      ...(item?.precision ? { precision: item.precision } : {}),
      fields: item?.fieldSchema || undefined,
      ...(item?.entryMode === 'workout' ? { entryMode: 'workout', ...(item.sport ? { sport: item.sport } : {}) } : {}),
      ...(item?.trackerRecord?.connection ? { connection: item.trackerRecord.connection } : {}),
    },
  }
}

/**
 * The figures opts for a goal's figures (its target, min, max and what is
 * counted toward it), or null when they don't convert: no goal, a streak, a
 * count of rows, or a free-text basis. A field basis reads that column, a
 * rollup basis the rollup.
 */
export function goalFigureOpts(t, goal = valueOf(t).goal) {
  if (!goal || !['reach', 'range', 'limit'].includes(goal.type)) return null
  if (goal.basis === 'count') return null
  let opts = {}
  if (goal.basis === 'field') opts = { field: goal.key }
  else if (goal.basis === 'rollup') opts = { field: { rollup: goal.key } }
  return isMeasured(t, opts) ? opts : null
}

/**
 * The same for a derived goal status (utils/goals.js#deriveGoalStatus): null
 * for a streak, the limit-0 "days clean" shape and a project's percentage,
 * whose figures are never in the tracker's unit.
 */
export function statusFigureOpts(t, status, goal = valueOf(t).goal) {
  if (!status || status.type === 'streak') return null
  if (status.unit === 'days' || status.unit === '%') return null
  return goalFigureOpts(t, goal)
}

/**
 * The scale a goal's figures are stored at. The same rule as
 * utils/trackerSettings.js#goalScaleOf (copied: importing it would cycle):
 * a field basis at that column's scale, a count or a rollup at 0, else the
 * tracker's. A measured rollup goal is stored at scale 0 while
 * figures.js#recordScale says the dimension's, so a goal figure never goes
 * through figures.js's *Stored helpers.
 */
export function goalStoredScale(t, goal) {
  const v = valueOf(t)
  if (goal?.basis === 'field' && goal.key) return (v.fields || []).find((f) => f && f.key === goal.key)?.scale || 0
  if (goal?.basis === 'count' || goal?.basis === 'rollup') return 0
  return v.scale || 0
}

/** A goal's stored figure (targetValue, min, max) as its reader reads it; null for a free-text goal. */
export function goalFigure(t, goal, raw, opts = {}) {
  const o = goalFigureOpts(t, goal)
  if (!o) return null
  return measuredFigure(t, fromStored(Number(raw) || 0, goalStoredScale(t, goal)), { ...o, ...opts })
}

/** A goal figure typed in display units → the integer the goal stores; null for a free-text goal or nothing typed. */
export function goalTyped(t, goal, display, opts = {}) {
  const o = goalFigureOpts(t, goal)
  if (!o) return null
  const record = displayToRecord(t, finite(display) ? display : null, { ...o, ...opts })
  if (record == null) return null
  return toStored(record, goalStoredScale(t, goal))
}

/**
 * A display number as an input field's text, at the reader's places and
 * ungrouped ("1650", "3.25"): displayNumberText groups thousands, and
 * Number('1,650') is NaN. '' for nothing.
 */
export function inputText(t, display, opts = {}) {
  if (!finite(display)) return ''
  return String(Number(Number(display).toFixed(figureDecimals(t, opts))))
}

/**
 * The places a figure typed here is rounded to, or null when it is kept as it
 * was typed. A free-text one's are its scale's; a measured one's only those
 * its owner chose for the unit being typed in (D-54: whole fl oz), since a
 * unit's own places are for reading ("82.35 kg" is kept, and reads 82.4).
 */
export function typedPlaces(t, opts = {}) {
  const m = measureFor(t, opts)
  if (!m) return recordScale(t, opts)
  return m.precision && m.precision.unit === figureUnit(t, opts) ? m.precision.places : null
}

/** The keyboard a figure is typed with: digits alone where it keeps no places. */
export const typedInputMode = (t, opts = {}) => (typedPlaces(t, opts) === 0 ? 'numeric' : 'decimal')

// A typed display number at the places its owner chose (typedPlaces).
function asChosen(t, display, opts) {
  const places = isMeasured(t, opts) ? typedPlaces(t, opts) : null
  return places == null ? Number(display) : Number(Number(display).toFixed(places))
}

/**
 * A typed display number → the stored integer, keeping a seed's stored figure
 * when the typed text is what that seed printed (5230 m read as 3.25 mi and
 * saved unchanged stays 5230 m, not 5230.4). `seeds` are { stored, display? }.
 * Anything else typed is rounded to the places its owner chose, if they did.
 * Null when nothing is typed.
 */
export function typedToStored(t, display, { seeds = [], ...opts } = {}) {
  if (!finite(display)) return null
  const typed = inputText(t, display, opts)
  for (const seed of seeds || []) {
    if (!seed || !Number.isInteger(seed.stored)) continue
    const shown = seed.display ?? storedToDisplayNumber(t, seed.stored, opts)
    if (inputText(t, shown, opts) === typed) return seed.stored
  }
  return displayToStoredNumber(t, asChosen(t, display, opts), opts)
}

/**
 * A typed amount to ADD (a "+0.5 km" pick) → the stored delta. The
 * difference from zero, so an affine unit (°F) adds a true step.
 */
export function storedDelta(t, display, opts = {}) {
  if (!finite(display)) return null
  return displayToStoredNumber(t, asChosen(t, display, opts), opts) - storedZero(t, opts)
}

/** The stored integer a reader's 0 is: 0, but for a unit that starts elsewhere (0 °F is -17.78 °C). */
export const storedZero = (t, opts = {}) => displayToStoredNumber(t, 0, opts)

/**
 * A quick pick's stored figure as the reading its figure prints from. An add
 * pick stores a difference, so it is counted from the reader's own 0: "+1 °F"
 * reads 1 °F, never the 33 °F its half a degree Celsius would be.
 */
export function pickReading(t, pick, opts = {}) {
  const stored = Number(pick?.value) || 0
  return pick?.op === 'add' ? stored + storedZero(t, opts) : stored
}

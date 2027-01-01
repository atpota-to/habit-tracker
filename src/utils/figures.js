// Figures (pure): a tracker's (or a form column's) numbers as its reader
// reads them, and a typed number back into what the record stores (D-24,
// D-25, P8.1).
//
// The one adapter every screen and model uses between a record and a person,
// so a measured tracker converts the same way everywhere. Three kinds of
// number meet here; never mix them:
//
//   stored   the integer in the record (`entry.value`, `goal.targetValue`,
//            a `#fieldValue.value`): realValue * 10^scale.
//   record   stored / 10^scale: what utils/scale.js#fromStored and the
//            analytics series give. For a measured tracker this is the BASE
//            unit (metres, grams…); for a free-text one, the tracker's unit.
//   display  the number a person reads or types: km or miles, kg or lb.
//            For a free-text tracker it is the record number unchanged.
//
// A free-text tracker (glasses, pages, $) is untouched: `isMeasured` is false,
// the display number IS the record number, and callers keep their own
// formatting for it so nothing they printed before changes. Only a measured
// tracker takes the converting path.
//
// `opts` everywhere: { field, system, owner }. `field` names a dataset column
// key or `{ rollup: key }`; `system`/`owner` override the viewer registry
// (utils/units.js#setUnitsViewer), which the store keeps current.

import { fromStored, toStored } from './scale.js'
import { formatPlaces } from './format.js'
import * as U from './units.js'

function holderOf(tracker, field) {
  const v = tracker?.value && typeof tracker.value === 'object' ? tracker.value : tracker || {}
  if (field && typeof field === 'object' && field.rollup) return (v.rollups || []).find((r) => r && r.key === field.rollup) || {}
  if (field) return (v.fields || []).find((f) => f && f.key === field) || {}
  return v
}

/** What a tracker or column measures (utils/units.js#measureOf), or null for a free-text unit. */
export function measureFor(tracker, opts = {}) {
  return U.measureOf(tracker, opts.field || null)
}

/** Is this tracker (or column) measured, so its figures convert? */
export function isMeasured(tracker, opts = {}) {
  return !!measureFor(tracker, opts)
}

/** The record's own scale (the dimension's for a measured one). */
export function recordScale(tracker, opts = {}) {
  const m = measureFor(tracker, opts)
  if (m) return m.scale
  const s = Number(holderOf(tracker, opts.field).scale)
  return Number.isFinite(s) ? Math.max(0, Math.min(6, Math.trunc(s))) : 0
}

/** The unit a reader sees beside the figure: "km", "mi", or the free-text unit ("glasses"). */
export function figureUnit(tracker, opts = {}) {
  const m = measureFor(tracker, opts)
  if (m) return U.displayUnit(m, opts)
  return holderOf(tracker, opts.field).unit || ''
}

/** How many places a reader sees: the unit's for a measured tracker (or its owner's choice for that unit, D-54), the scale's (at most 3) otherwise. */
export function figureDecimals(tracker, opts = {}) {
  const m = measureFor(tracker, opts)
  if (m) return U.decimalsOf(m, U.displayUnit(m, opts))
  return Math.min(recordScale(tracker, opts), 3)
}

/** One nudge of a picker, in display units. */
export function figureStep(tracker, opts = {}) {
  const m = measureFor(tracker, opts)
  if (m) return U.stepOf(m, U.displayUnit(m, opts))
  return 1 / 10 ** recordScale(tracker, opts)
}

/** A record number → the display number (identity for free text). */
export function recordToDisplay(tracker, record, opts = {}) {
  const n = Number(record)
  if (record == null || !Number.isFinite(n)) return null
  const m = measureFor(tracker, opts)
  if (!m) return n
  return U.toDisplay(n, U.displayUnit(m, opts))
}

/** A display number → the record number (identity for free text). */
export function displayToRecord(tracker, display, opts = {}) {
  const n = Number(display)
  if (display == null || !Number.isFinite(n)) return null
  const m = measureFor(tracker, opts)
  if (!m) return n
  return U.toBase(n, U.displayUnit(m, opts))
}

/** A stored integer → the display number. */
export function storedToDisplayNumber(tracker, stored, opts = {}) {
  const n = Number(stored)
  if (stored == null || !Number.isFinite(n)) return null
  return recordToDisplay(tracker, fromStored(n, recordScale(tracker, opts)), opts)
}

/**
 * A typed display number → the stored integer the record takes. The ONE way
 * a typed figure enters a record (a log, an edit, a goal's target, a pick, a
 * guardrail), so a measured tracker always stores its base unit.
 */
export function displayToStoredNumber(tracker, display, opts = {}) {
  const n = Number(display)
  if (display == null || !Number.isFinite(n)) return null
  const m = measureFor(tracker, opts)
  if (m) return U.displayToStored(n, m, opts)
  return toStored(n, recordScale(tracker, opts))
}

/**
 * A record number as a measured tracker's reader reads it: "5.23 km",
 * "3.25 mi". opts.trim drops trailing zeros (a target, a pick), opts.bare
 * drops the unit. For a free-text tracker it returns null: the caller keeps
 * its own formatting, so free-text figures print exactly as before.
 */
export function measuredFigure(tracker, record, opts = {}) {
  const m = measureFor(tracker, opts)
  if (!m) return null
  return U.formatMeasure(record, m, opts)
}

/** The same from a stored integer. */
export function measuredFigureStored(tracker, stored, opts = {}) {
  const m = measureFor(tracker, opts)
  if (!m) return null
  return U.formatStoredMeasure(stored, m, opts)
}

// A label that is only a figure: a number and at most one unit word ("5 km",
// "+2.5", "5k", "10 mi"). "10 km loop" or "Short loop" is a name.
const FIGURE_TEXT = /^[+\-−]?\s*\d[\d.,]*\s*[^\s\d]*$/u

/**
 * A quick pick's own words, or null when the caller should print its figure.
 * A free-text tracker's pick keeps any label, exactly as before. A measured
 * tracker's keeps only a name ("Short loop"): a label that is just a figure
 * ("5 km") is the figure's old text, and would read kilometres to a reader in
 * miles, so the caller prints the figure in the reader's unit instead (D-25:
 * a written name is never rewritten; a figure always converts).
 */
export function pickName(tracker, pick, opts = {}) {
  const label = String(pick?.label || '').trim()
  if (!label) return null
  if (!isMeasured(tracker, opts)) return label
  return FIGURE_TEXT.test(label) ? null : label
}

/**
 * A display number at the reader's places, no unit ("5.23"); '' for nothing.
 * A workout's distance (its measure says `trim`, D-28) trims unless
 * opts.trim says otherwise, as utils/units.js#formatMeasure does; opts.places
 * stand in for a measure's own (a rate's).
 */
export function displayNumberText(tracker, display, opts = {}) {
  const n = Number(display)
  if (display == null || !Number.isFinite(n)) return ''
  const m = measureFor(tracker, opts)
  if (m) return U.formatNumberIn(n, U.displayUnit(m, opts), { trim: opts.trim == null ? !!m.trim : opts.trim, places: opts.places ?? figureDecimals(tracker, opts) })
  return formatPlaces(n, figureDecimals(tracker, opts), { trim: opts.trim })
}

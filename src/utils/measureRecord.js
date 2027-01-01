// The measured keys a tracker record may carry (D-24, P8.1 rule 3), kept only
// where they mean something.
//
// Only an amount (a number tracker whose input is `value`, with no
// connection) or a form's number column measures. Counters, toggles, ratings,
// durations, time, list, game and project never do, and a connected tracker
// never does: a connection's figures are in the source's own units, which the
// app can't know. Where a measure survives, the record's `unit` and `scale`
// are the dimension's base unit and scale (D-24: a reader that knows nothing
// about dimensions still reads a true figure, "5230 m"), and the owner's pin
// (`unitOverride`) survives only when it is a unit of that dimension, as does
// how precise they chose to read it (`precision`, D-54). A rollup's dimension
// is worked out from its expression, never pinned.
//
// The store runs it as a backstop on every tracker it creates (copies,
// challenge clones, first-run seeds) and every update it writes
// (state/trackerStore.js#createTracker, #updateTracker), so connecting a
// tracker or making it a counter drops its measure.
//
// Pure. `cleanMeasure` returns the SAME object when nothing changes, so a
// free-text record is written exactly as before; otherwise a shallow copy.
// scripts/check-you.mjs asserts it.

import { DIMENSIONS, cleanPrecision, isDimension, isUnitOf } from './units.js'

const isObject = (o) => !!o && typeof o === 'object' && !Array.isArray(o)

// The measured keys off a spec, or the spec itself when it has none.
function withoutMeasure(spec) {
  if (spec.dimension === undefined && spec.unitOverride === undefined && spec.precision === undefined) return spec
  const out = { ...spec }
  delete out.dimension
  delete out.unitOverride
  delete out.precision
  return out
}

// A spec that may measure (a number tracker's value, a form column): with a
// known dimension and `allowed`, its base unit and scale forced and a pin or a
// precision from another dimension dropped; otherwise the measured keys go.
function cleanSpec(spec, allowed) {
  if (!isObject(spec)) return spec
  if (!allowed || !isDimension(spec.dimension)) return withoutMeasure(spec)
  const dim = DIMENSIONS[spec.dimension]
  const badPin = spec.unitOverride !== undefined && !isUnitOf(spec.unitOverride, spec.dimension)
  const badPrecision = spec.precision !== undefined && !cleanPrecision(spec.precision, spec.dimension)
  if (spec.unit === dim.base && spec.scale === dim.scale && !badPin && !badPrecision) return spec
  const out = { ...spec, unit: dim.base, scale: dim.scale }
  if (badPin) delete out.unitOverride
  if (badPrecision) delete out.precision
  return out
}

// A rollup never carries a pin or a precision, and only a dimension the app knows.
function cleanRollup(r) {
  if (!isObject(r)) return r
  const dropPin = r.unitOverride !== undefined || r.precision !== undefined
  const dropDim = r.dimension !== undefined && !isDimension(r.dimension)
  if (!dropPin && !dropDim) return r
  const out = { ...r }
  if (dropPin) {
    delete out.unitOverride
    delete out.precision
  }
  if (dropDim) delete out.dimension
  return out
}

// `fn` over an array, the same array back when no element changed.
function mapSame(list, fn) {
  if (!Array.isArray(list)) return list
  let changed = false
  const out = list.map((x) => {
    const y = fn(x)
    if (y !== x) changed = true
    return y
  })
  return changed ? out : list
}

// A form column measures only as a number (a column with no type is one).
const numberColumn = (f) => isObject(f) && (f.type == null || f.type === 'number')
// A number tracker measures only as an amount, never while connected.
const amount = (v) => (v.inputMethod == null || v.inputMethod === 'value') && !v.connection

/**
 * A tracker record's value (`substrate` is its collection's: number, time,
 * list, dataset, game, project) with `dimension`, `unitOverride` and
 * `precision` kept only where they measure. The same object when nothing changes.
 */
export function cleanMeasure(substrate, value) {
  if (!isObject(value) || !substrate) return value
  if (substrate === 'number') return cleanSpec(value, amount(value))

  // Nothing but a number tracker measures at the top level.
  let out = withoutMeasure(value)
  const put = (key, next) => {
    if (next === out[key]) return
    if (out === value) out = { ...value }
    out[key] = next
  }
  if (substrate === 'dataset') {
    put('fields', mapSame(out.fields, (f) => cleanSpec(f, numberColumn(f))))
    put('rollups', mapSame(out.rollups, cleanRollup))
  } else if (substrate === 'game') {
    put('roundFields', mapSame(out.roundFields, (f) => (isObject(f) ? withoutMeasure(f) : f)))
  }
  return out
}

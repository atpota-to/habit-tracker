// Datasets (pure): a dataset's schema (fields and rollups) as it is edited
// and stored, and its rows as they are composed, read and summed.
//
// Salvaged from the legacy `StructuredFieldBuilder.jsx`, `RollupEditor.jsx`,
// `StructuredSchemaSettings.jsx`, `FormComposerSheet.jsx`,
// `StructuredDetail.jsx` and `soloBodyView.js`. Rules kept:
//
//   - a field's `key` is derived from its name once and made unique, because
//     entries, rollups and goal bindings all point at it;
//   - a rollup is arithmetic over numeric field keys, checked by the one
//     whitelisted parser (`analytics.parseRollupExpr`), never `eval`;
//   - a dataset row NEVER carries a top-level `value` (R15): every datum rides
//     `fields[]`, and a yes/no field always writes 0 or 1;
//   - a rollup over a row that lacks one of its fields has no value (null),
//     not 0.
//
// Settled (data-map §7.1, "settle toggle"): `NUMERIC_FIELD_TYPES` includes
// `toggle`, because a yes/no is stored as 0/1 and the legacy create flow,
// rollup editor and goal binding all treated it as a number a rollup or a
// goal can read. The "best" readings (`bestPerField`, `bestByName`, the
// headline measure) use `MEASURE_FIELD_TYPES`, without `toggle`, as the
// legacy dataset page did: a best "1" for a yes/no says nothing.
// Added: `missingRequired`, the required-field check the legacy composer
// never made.
//
// Units (D-24, D-25, P8.1): a number column may measure (`dimension`); its
// stored figures are then in the dimension's base unit at its scale, and a
// draft row holds `dimension` and `unitPick` (the unit its owner reads) in
// place of a typed unit and step. `serializeFields` is where a pick becomes
// record fields (`units.measureFields`); a rollup's dimension is never
// chosen, it is inferred from its expression (`inferRollupDimension`) on
// every save. Every printed figure of a measured column goes through the
// figures adapter (utils/figures.js) with `{ field: key }`, and a typed one
// back through `figureHelpers.typedToStored`, so a reader sees their own
// units. The functions that read or print a measured column take the
// tracker (any holder whose `uri` names the owner and whose `value.fields`
// holds the column); without one, or for a free-text column, they print
// exactly what they printed before.
//
// Private fields (D-26, P8.3): a form column's `#field` may carry
// `visibility` ('unlisted' or 'private'; absent means public, so 'public'
// is never written). It is opt-in here: `serializeFields(rows, {
// withVisibility: true })` writes it, as the column's last key, and only a
// form's settings and New tracker ask for it (trackerDraft.buildFields, for
// a form outside a space). Every other caller (a game's round fields, a
// challenge's template, the key and name checks) gets the columns exactly as
// before. `fieldsToRows` carries a stored 'unlisted' or 'private' onto the
// row and nothing else, so a row without it keeps today's shape; `newField`
// never has the key. What the visibility means is utils/fieldPrivacy.js.
//
// Workouts (D-28, P8.5): a workout's moving time (workout.js#isMovingField:
// its `moving` duration column) is typed and read as a clock ("52:10",
// "1:02:05"), never as "3,130 s". This file is its one chokepoint:
// `rowToDraft` gives the clock text (workout.movingText), `draftToFields`
// reads it back with workout.parseMoving, `movingError` says when it
// doesn't read, and `fieldDisplay`, `fieldFigure`, `fieldHead`,
// `fieldKeyLine` and `bestPerField` print it without a unit. Every one of
// them takes the tracker for it, as for a measured column; without one, and
// for every column that isn't a workout's moving time (a plain form's 's'
// duration included), they read exactly as before.

import { fromStored, latinDigits, toStored, typedNumber } from './scale.js'
import { formatFixed, formatNum } from './format.js'
import { parseRollupExpr, evalRollup } from './analytics.js'
import { dayKey, shortDate } from './dates.js'
import { generateRkey } from './tid.js'
import { DIMENSIONS, cleanPrecision, decimalsFor, isDimension, isUnitOf, measureFields, pickedUnit, viewerSystem } from './units.js'
import { figureDecimals, figureUnit, isMeasured, measuredFigure, measuredFigureStored, storedToDisplayNumber } from './figures.js'
import { inputText, typedToStored } from './figureHelpers.js'
import { isMovingField, movingText, movingUnitSeconds, parseMoving } from './workout.js'

/** The field types a rollup or a goal can read as a number. */
export const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']
/** The field types a "best" figure or a headline measure reads. */
export const MEASURE_FIELD_TYPES = ['number', 'rating', 'duration']

/** The six field types, with a label and a one-line note. */
export const FIELD_TYPES = [
  { id: 'number', label: 'Number', note: 'A figure you can chart and add up' },
  { id: 'text', label: 'Text', note: 'Free words, never charted' },
  { id: 'choice', label: 'Choice', note: 'One of a fixed set' },
  { id: 'rating', label: 'Rating', note: 'A number inside a range' },
  { id: 'duration', label: 'Duration', note: 'A length of time' },
  { id: 'toggle', label: 'Yes or no', note: 'Counts as 1 or 0' },
]
const TYPE_NOTE = Object.fromEntries(FIELD_TYPES.map((t) => [t.id, t.note]))

/** Past this many choices a row of words becomes a select. */
export const SELECT_AT = 12

const round2 = (n) => Math.round(n * 100) / 100

// The column visibilities a record writes (P8.3): absent means public.
const HIDDEN_VISIBILITIES = new Set(['unlisted', 'private'])

// A workout's moving time (P8.5) is whole seconds (unit s, scale 0); another
// client's column in minutes or hours still reads and writes true
// (workout.js#movingUnitSeconds, the one rule the row and metrics read).
const movingSeconds = (f, stored) => fromStored(Number(stored) || 0, f?.scale || 0) * movingUnitSeconds(f)
const movingStored = (f, seconds) => toStored(seconds / movingUnitSeconds(f), f?.scale || 0)

/** The words under a moving time that doesn't read (movingError). */
export const MOVING_ERROR = 'Moving time needs h:mm:ss, mm:ss or minutes.'

/** A field's stored key from its name: lowercase, underscores, at most 64 characters. */
export function slug(s) {
  return String(s || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 64)
}

/**
 * A blank field row for the schema editor, the same draft row
 * `constants/gamePresets.js` emits:
 * `{ id, key, label, type, unit, scale, rating: { min, max, labels }, vocabulary, required }`.
 */
export function newField(id = generateRkey()) {
  return {
    id,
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

const stepWord = (scale) => {
  const places = Math.max(0, Math.min(6, Number(scale) || 0))
  return formatFixed(1 / 10 ** places, places)
}

/** What a draft field row holds, in words: "kg · step 0.5 · required", "3 choices · optional". */
export function detailOf(f) {
  const bits = []
  if (f.type === 'number' && isDimension(f.dimension)) {
    // A measured column reads in its picked unit, at that unit's own places.
    if (f.unitPick) bits.push(f.unitPick)
  } else if (f.type === 'number' || f.type === 'duration') {
    if ((f.unit || '').trim()) bits.push(f.unit.trim())
    bits.push(`step ${stepWord(f.scale)}`)
  } else if (f.type === 'rating') {
    bits.push(`${f.rating?.min ?? 1} to ${f.rating?.max ?? 5}`)
  } else if (f.type === 'choice') {
    const n = (f.vocabulary || []).filter(Boolean).length
    bits.push(n ? `${n} choice${n === 1 ? '' : 's'}` : 'no choices yet')
  } else {
    bits.push(TYPE_NOTE[f.type] || '')
  }
  bits.push(f.required ? 'required' : 'optional')
  return bits.filter(Boolean).join(' · ')
}

/**
 * Draft field rows → the lexicon `#field[]`. Unnamed rows are dropped, keys
 * are made unique, decimals clamp to 0..6, a rating's labels and a choice's
 * vocabulary are trimmed. A measured number row (`dimension` + `unitPick`)
 * writes `units.measureFields` (the dimension, the base unit and scale, and
 * the owner's pin when their `system` wouldn't give them that unit), and how
 * precise its owner chose to read it (D-54), in place of its typed unit and
 * step. With `withVisibility` (a form outside a space,
 * P8.3) a row's 'unlisted' or 'private' is written as the column's last key;
 * 'public', and anything unknown, never is (absent means public).
 */
export function serializeFields(rows, { system = viewerSystem(), withVisibility = false } = {}) {
  const seen = new Set()
  const out = []
  for (const f of rows || []) {
    const label = (f.label || '').trim()
    if (!label) continue
    let key = (f.key || '').trim() || slug(label)
    if (!key) key = `f${out.length + 1}`
    let uniq = key
    let n = 2
    while (seen.has(uniq)) uniq = `${key}_${n++}`
    seen.add(uniq)
    const field = { key: uniq, label, type: f.type || 'number' }
    if (f.required) field.required = true
    if (f.type === 'number' && isDimension(f.dimension)) {
      Object.assign(field, measureFields(f.dimension, isUnitOf(f.unitPick, f.dimension) ? f.unitPick : null, system))
      const precision = cleanPrecision(f.precision, f.dimension)
      if (precision) field.precision = precision
    } else if (f.type === 'number' || f.type === 'duration') {
      if ((f.unit || '').trim()) field.unit = f.unit.trim()
      field.scale = Math.max(0, Math.min(6, Math.floor(Number(f.scale) || 0)))
    }
    if (f.type === 'rating') {
      const min = Math.floor(Number(f.rating?.min))
      const max = Math.floor(Number(f.rating?.max))
      field.min = Number.isFinite(min) ? min : 1
      field.max = Number.isFinite(max) ? max : 5
      const labels = (f.rating?.labels || []).map((l) => (l || '').trim())
      if (labels.some((l) => l)) field.labels = labels
    }
    if (f.type === 'choice') {
      const vocab = (f.vocabulary || []).map((v) => (v || '').trim()).filter(Boolean)
      if (vocab.length) field.vocabulary = vocab
    }
    if (withVisibility && HIDDEN_VISIBILITIES.has(f.visibility)) field.visibility = f.visibility
    // Nobody has picked yet (a workout's heart rate, D-35): never public unasked.
    else if (withVisibility && f.undecided) field.visibility = 'unlisted'
    out.push(field)
  }
  return out
}

/** The keys a rollup or a goal can bind to (the numeric fields), from draft rows. */
export function numericFieldKeys(rows) {
  return serializeFields(rows)
    .filter((f) => NUMERIC_FIELD_TYPES.includes(f.type))
    .map((f) => f.key)
}

/**
 * Stored `#field[]` → editable draft rows (each with a fresh row id). A
 * measured number column comes back with its `dimension` and the unit its
 * owner reads (`unitPick`: their pin, else their `system`'s), its typed unit
 * blank and its step that unit's places (both hidden while it measures). A
 * column's stored 'unlisted' or 'private' (P8.3) rides along as the row's
 * `visibility`; a public one's row has no such key.
 */
export function fieldsToRows(fields, makeId = generateRkey, { system = viewerSystem() } = {}) {
  return (fields || []).map((f) => {
    const row = {
      id: makeId(),
      key: f.key || '',
      label: f.label || '',
      type: f.type || 'number',
      unit: f.unit || '',
      scale: f.scale || 0,
      rating: { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] },
      vocabulary: f.vocabulary || [],
      required: !!f.required,
    }
    if ((!f.type || f.type === 'number') && isDimension(f.dimension)) {
      row.dimension = f.dimension
      row.unitPick = pickedUnit(f, system)
      row.unit = ''
      row.scale = decimalsFor(row.unitPick)
      const precision = cleanPrecision(f.precision, f.dimension)
      if (precision) row.precision = precision
    }
    if (HIDDEN_VISIBILITIES.has(f.visibility)) row.visibility = f.visibility
    return row
  })
}

/**
 * Stored `#rollup[]` → editable draft rows (a stored unit and scale ride
 * along, so an edit keeps them). A measured rollup's base unit does not: its
 * dimension is inferred again on save, and an expression edited so it no
 * longer measures must not write the base unit ("g") back as a typed one.
 */
export function rollupsToRows(rollups, makeId = generateRkey) {
  return (rollups || []).map((r) => {
    const row = { id: makeId(), key: r.key || '', label: r.label || '', expr: r.expr || '' }
    if (isDimension(r.dimension)) return row
    if (r.unit) row.unit = r.unit
    if (r.scale != null) row.scale = r.scale
    return row
  })
}

/** Does a rollup expression parse against these field keys? */
export function isValidExpr(expr, fieldKeys) {
  if (!expr || !String(expr).trim()) return false
  try {
    return !!parseRollupExpr(expr, fieldKeys)
  } catch {
    return false
  }
}

// The columns that measure, `{ key: dimension }`: number columns (a type
// absent or 'number') naming a known dimension. `fields` may be stored
// `#field[]` or draft rows (whose key may still be blank: their name's slug).
function measuredColumns(fields = []) {
  const out = new Map()
  for (const f of fields || []) {
    if (!f || (f.type && f.type !== 'number') || !isDimension(f.dimension)) continue
    const key = String(f.key || '').trim() || slug(f.label)
    if (key) out.set(key, f.dimension)
  }
  return out
}

/**
 * What a rollup measures, read from its expression, or null. It measures
 * when it multiplies exactly one measured column by unmeasured columns or
 * numbers (`reps * weight`, `sets * reps * weight` → 'mass'), so its figure
 * is still that quantity in the base unit and converts as the column does.
 * Anything else is null: two measured columns multiplied (an area is no
 * dimension the app knows), a division by the measured column or by another
 * column (`weight / reps`), a + or - touching a measured column (`weight + 5`
 * adds 5 base units nobody typed), and temperature, whose units are affine
 * (twice 20 °C is not twice 68 °F).
 */
export function inferRollupDimension(expr, fields = []) {
  const measured = measuredColumns(fields)
  if (!measured.size || !expr || !String(expr).trim()) return null
  const keys = (fields || []).map((f) => String(f?.key || '').trim() || slug(f?.label)).filter(Boolean)
  let ast
  try {
    ast = parseRollupExpr(expr, keys)
  } catch {
    return null
  }
  const BAD = { bad: true }
  const readsColumn = (n) => astVars(n).length > 0
  const walk = (n) => {
    if (!n) return BAD
    if (n.type === 'num') return { deg: 0 }
    if (n.type === 'var') return measured.has(n.name) ? { deg: 1, dim: measured.get(n.name) } : { deg: 0 }
    if (n.type === 'neg') return walk(n.operand)
    if (n.type !== 'op') return BAD
    const a = walk(n.left)
    if (a.bad) return a
    const b = walk(n.right)
    if (b.bad) return b
    if (n.op === '*') return a.deg && b.deg ? BAD : a.deg ? a : b
    if (n.op === '/') {
      if (b.deg) return BAD
      // A measured figure shared out over another column is no longer one figure of it.
      if (a.deg && readsColumn(n.right)) return BAD
      return a
    }
    return a.deg || b.deg ? BAD : { deg: 0 }
  }
  const r = walk(ast)
  if (r.bad || r.deg !== 1 || r.dim === 'temperature') return null
  return r.dim
}

/**
 * Draft rollup rows → the lexicon `#rollup[]`; a row that does not parse is
 * dropped. undefined when none remain. With the columns it reads (`fields`,
 * stored or draft rows), a rollup that measures (`inferRollupDimension`)
 * writes its `dimension` and the base `unit`, never a typed unit or scale;
 * any other keeps what was typed.
 */
export function serializeRollups(rows, fieldKeys = [], fields = []) {
  const out = (rows || [])
    .map((r) => ({ key: (r.key || '').trim() || slug(r.label), label: (r.label || '').trim(), expr: (r.expr || '').trim(), unit: (r.unit || '').trim(), scale: r.scale }))
    .filter((r) => r.key && r.expr && isValidExpr(r.expr, fieldKeys))
    .map((r) => {
      const o = { key: r.key, expr: r.expr }
      if (r.label) o.label = r.label
      const dim = inferRollupDimension(r.expr, fields)
      if (dim) {
        o.dimension = dim
        o.unit = DIMENSIONS[dim].base
        return o
      }
      if (r.unit) o.unit = r.unit.slice(0, 32)
      if (r.scale != null && Number.isFinite(Number(r.scale))) o.scale = Math.max(0, Math.min(6, Math.floor(Number(r.scale))))
      return o
    })
  return out.length ? out : undefined
}

/** A rating field's choices, `[{ id, label }]` from min to max (its labels, else its numbers; at most 20). */
export function ratingOptions(f) {
  const min = Number.isFinite(Number(f?.min)) ? Number(f.min) : 1
  const max = Number.isFinite(Number(f?.max)) ? Number(f.max) : 5
  const labels = Array.isArray(f?.labels) ? f.labels : []
  const out = []
  for (let n = min; n <= max && out.length < 20; n++) out.push({ id: String(n), label: labels[n - min] || String(n) })
  return out
}

/* ---- rows ---------------------------------------------------------------- */

/** A blank composer draft for a schema (`false` for a yes/no, '' otherwise). */
export function blankDraft(fields = []) {
  const d = {}
  for (const f of fields) d[f.key] = f.type === 'toggle' ? false : ''
  return d
}

/**
 * A stored row → the composer draft (figures as real-valued strings). A
 * measured column's figure is in the reader's unit at its places (`tracker`
 * holds the column), ungrouped so it reads back as a number. A workout's
 * moving time is its clock text ("52:10", "1:02:05").
 */
export function rowToDraft(fields = [], entry, { tracker = null } = {}) {
  const byKey = {}
  for (const fv of entry?.value?.fields || []) byKey[fv.key] = fv
  const d = {}
  for (const f of fields) {
    const fv = byKey[f.key]
    if (f.type === 'toggle') d[f.key] = !!fv?.value
    else if (f.type === 'text') d[f.key] = fv?.text || ''
    else if (f.type === 'choice') d[f.key] = fv?.choice || ''
    else if (fv?.value == null) d[f.key] = ''
    else if (isMovingField(tracker, f)) d[f.key] = movingText(movingSeconds(f, fv.value))
    else if (isMeasured(tracker, { field: f.key })) {
      d[f.key] = inputText(tracker, storedToDisplayNumber(tracker, fv.value, { field: f.key }), { field: f.key })
    } else d[f.key] = String(fromStored(Number(fv.value) || 0, f.scale || 0))
  }
  return d
}

/**
 * The composer draft → the lexicon `fields[]` of one row. Empty text, unset
 * choices and blank figures are left out; a yes/no is always 0 or 1. A
 * measured column's figure is typed in the reader's unit and stored in the
 * base unit (`tracker` holds the column); `seed` is the entry the draft came
 * from, so a figure left as it read keeps its exact stored value. A
 * workout's moving time is read with workout.parseMoving ("52:10" → 3130
 * seconds) and left out when it doesn't read (movingError says so). A figure
 * that doesn't read, or is too large for a record to hold, is left out too
 * (unheldFigures names it).
 * `locale` is the viewer's, which a typed figure is read by (typedNumber).
 */
export function draftToFields(fields = [], draft = {}, { tracker = null, seed = null, locale } = {}) {
  const out = []
  for (const f of fields) {
    const val = draft[f.key]
    if (isMovingField(tracker, f)) {
      const secs = parseMoving(latinDigits(val, locale))
      if (secs == null) continue
      const seedFv = (seed?.value?.fields || []).find((x) => x && x.key === f.key)
      // A time left as it read keeps its exact stored figure (another client's minutes).
      const kept = seedFv && seedFv.value != null && movingText(movingSeconds(f, seedFv.value)) === String(val).trim() ? Number(seedFv.value) : null
      out.push({ key: f.key, value: kept ?? movingStored(f, secs) })
    } else if (f.type === 'toggle') out.push({ key: f.key, value: val ? 1 : 0 })
    else if (f.type === 'text') {
      if (String(val ?? '').trim()) out.push({ key: f.key, text: String(val).trim() })
    } else if (f.type === 'choice') {
      if (val) out.push({ key: f.key, choice: val })
    } else {
      const n = typedFigure(tracker, f, val, { locale })
      if (n == null) continue
      let stored = null
      if (isMeasured(tracker, { field: f.key })) {
        const seedFv = (seed?.value?.fields || []).find((x) => x && x.key === f.key)
        const seeds = seedFv && seedFv.value != null ? [{ stored: Number(seedFv.value) }] : []
        stored = typedToStored(tracker, n, { field: f.key, seeds })
      } else stored = toStored(n, f.scale || 0)
      if (Number.isSafeInteger(stored)) out.push({ key: f.key, value: stored })
    }
  }
  return out
}

// What is typed in a column, as a number of any size; null where it is none.
function typedFigure(tracker, f, val, { locale, system } = {}) {
  if (String(val ?? '').trim() === '') return null
  const field = { field: f.key }
  const places = isMeasured(tracker, field) ? figureDecimals(tracker, system === undefined ? field : { ...field, system }) : f.scale || 0
  const n = typedNumber(val, { locale, places })
  return Number.isNaN(n) ? null : n
}

/**
 * A draft whose reader changed units while it was open: each measured cell
 * `from` one system (`{ system }`) `to` the other, one left as it was filled
 * going through the stored figure it came from (`seed`, as draftToFields).
 * `from` carries the viewer's `locale` too. The same draft when nothing moves.
 */
export function draftInSystem(tracker, defs, draft, seed, { locale, ...from } = {}, to) {
  let next = null
  for (const f of defs || []) {
    const field = { field: f.key }
    if (!isMeasured(tracker, field)) continue
    const n = typedFigure(tracker, f, draft?.[f.key], { locale, ...from })
    if (n == null) continue
    const seedFv = (seed?.value?.fields || []).find((x) => x && x.key === f.key)
    const seeds = seedFv && seedFv.value != null ? [{ stored: Number(seedFv.value) }] : []
    const stored = typedToStored(tracker, n, { ...field, ...from, seeds })
    if (stored == null) continue
    next = next || { ...draft }
    next[f.key] = inputText(tracker, storedToDisplayNumber(tracker, stored, { ...field, ...to }), { ...field, ...to })
  }
  return next || draft
}

/**
 * The columns typed with what no record can hold, as `[{ key, label }]`: words
 * no figure is read from ("5 km"), or one too large ("1e400", past 2^53 once
 * stored). `opts` as `draftToFields`, which leaves them out: a row holding
 * only one isn't a blank row.
 */
export function unheldFigures(fields = [], draft = {}, opts = {}) {
  const written = new Set(draftToFields(fields, draft, opts).map((fv) => fv.key))
  return (fields || [])
    .filter((f) => !['toggle', 'text', 'choice'].includes(f.type) && !isMovingField(opts.tracker, f) && String(draft[f.key] ?? '').trim() !== '' && !written.has(f.key))
    .map((f) => ({ key: f.key, label: f.label || f.key }))
}

/**
 * The columns to fill in before the row can be saved, as `[{ key, label }]`
 * (empty when it can): the required ones a draft leaves empty, and any
 * typed with what can't be kept (unheldFigures). A yes/no always has an answer. `opts`
 * as `draftToFields`.
 */
export function missingRequired(fields = [], draft = {}, opts = {}) {
  const written = new Set(draftToFields(fields, draft, opts).map((fv) => fv.key))
  const unheld = new Set(unheldFigures(fields, draft, opts).map((f) => f.key))
  return (fields || [])
    .filter((f) => (f.required && f.type !== 'toggle' && !written.has(f.key)) || unheld.has(f.key))
    .map((f) => ({ key: f.key, label: f.label || f.key }))
}

/** "Weight and Load need a number, like 12 or 7.5.": what `unheldFigures`' columns, filled in already, are asked for; '' for none. */
export function unheldWords(unheld = []) {
  return unheld.length ? `${unheld.map((f) => f.label).join(' and ')} ${unheld.length === 1 ? 'needs' : 'need'} a number, like 12 or ${formatNum(7.5)}.` : ''
}

/**
 * Why a row can't be logged yet, for the log sheet: "Fill in Reps to log this
 * row." of what is empty, unheldWords of what is there and can't be read, or
 * both; '' when it can. `missing` is missingRequired's list, `unheld`
 * unheldFigures', `noun` what the row is called ("run").
 */
export function rowNeeds(missing = [], unheld = [], noun = 'row') {
  const empty = missing.filter((f) => !unheld.some((u) => u.key === f.key))
  const fill = empty.length ? `Fill in ${empty.map((f) => f.label).join(' and ')} to log this ${noun}.` : ''
  return [fill, unheldWords(unheld)].filter(Boolean).join(' ')
}

/**
 * A workout's moving time typed so it doesn't read ("5:75", "fast"):
 * MOVING_ERROR; '' when it reads, is blank, or the tracker isn't a workout
 * (`tracker` holds the column and `locale` is the viewer's, as draftToFields).
 */
export function movingError(fields = [], draft = {}, { tracker = null, locale } = {}) {
  for (const f of fields || []) {
    if (!isMovingField(tracker, f)) continue
    const text = String(draft?.[f.key] ?? '').trim()
    if (text && parseMoving(latinDigits(text, locale)) == null) return MOVING_ERROR
  }
  return ''
}

// The unit a column's head names: the reader's for a measured column, none
// for a workout's moving time (it reads as a clock), else its own.
function columnUnit(field, tracker) {
  if (isMovingField(tracker, field)) return ''
  return isMeasured(tracker, { field: field.key }) ? figureUnit(tracker, { field: field.key }) : field.unit
}

/**
 * One stored `#fieldValue` as text with its unit ("82.5 kg", "Yes"); '' when
 * unset. A measured column reads in the reader's unit (`tracker` holds it),
 * a workout's moving time as a clock ("52:10").
 */
export function fieldDisplay(field, fv, tracker = null) {
  if (!fv) return ''
  if (field.type === 'toggle') return fv.value ? 'Yes' : 'No'
  if (field.type === 'text') return fv.text || ''
  if (field.type === 'choice') return fv.choice || ''
  if (fv.value == null) return ''
  if (isMovingField(tracker, field)) return movingText(movingSeconds(field, fv.value))
  const m = measuredFigureStored(tracker, fv.value, { field: field.key })
  if (m != null) return m
  const real = fromStored(Number(fv.value) || 0, field.scale || 0)
  return `${formatNum(round2(real))}${field.unit ? ` ${field.unit}` : ''}`
}

/** The same datum without its unit, for a table column whose head names the unit once. */
export function fieldFigure(field, fv, tracker = null) {
  if (!fv) return ''
  if (field.type === 'toggle') return fv.value ? 'Yes' : 'No'
  if (field.type === 'text') return fv.text || ''
  if (field.type === 'choice') return fv.choice || ''
  if (fv.value == null) return ''
  if (isMovingField(tracker, field)) return movingText(movingSeconds(field, fv.value))
  const m = measuredFigureStored(tracker, fv.value, { field: field.key, bare: true })
  if (m != null) return m
  return formatNum(round2(fromStored(Number(fv.value) || 0, field.scale || 0)))
}

/** "Weight (kg)": a column head, the name and the unit once (the reader's for a measured column). */
export function fieldHead(field, tracker = null) {
  const unit = columnUnit(field, tracker)
  return `${field.label || field.key}${unit ? ` (${unit})` : ''}`
}

/** "Sets (3) *": a composer field's label, with its unit and a mark when required. */
export function fieldKeyLine(f, tracker = null) {
  const unit = columnUnit(f, tracker)
  return `${f.label || f.key}${unit ? ` (${unit})` : ''}${f.required ? ' *' : ''}`
}

/** Parse every rollup once: `[{ def, ast }]`, a null ast where the expression does not parse. */
export function rollupAstsFor(rollups = [], fieldKeys = []) {
  return rollups.map((def) => {
    try {
      return { def, ast: parseRollupExpr(def.expr, fieldKeys) }
    } catch {
      return { def, ast: null }
    }
  })
}

/** Every field key a parsed rollup reads. */
export function astVars(ast, out = []) {
  if (!ast) return out
  if (ast.type === 'var') {
    if (!out.includes(ast.name)) out.push(ast.name)
  } else if (ast.type === 'neg') astVars(ast.operand, out)
  else if (ast.type === 'op') {
    astVars(ast.left, out)
    astVars(ast.right, out)
  }
  return out
}

/**
 * One row's value for a parsed rollup, through the same whitelisted engine.
 * null when the row lacks any field the expression reads (a bodyweight
 * chin-up did volume nobody recorded, not "0 kg").
 */
export function rowRollup(entry, ast, fieldScales = {}) {
  if (!ast) return null
  const vals = {}
  for (const fv of entry?.value?.fields || []) {
    if (fv?.key == null || fv.value == null) continue
    vals[fv.key] = fromStored(Number(fv.value) || 0, fieldScales[fv.key] || 0)
  }
  for (const key of astVars(ast)) if (vals[key] == null) return null
  const n = evalRollup(ast, vals)
  return Number.isFinite(n) ? n : null
}

/** A row as one line, "3 · 8 · 82.5 kg": every set field but `skipKey`, joined. */
export function rowLine(fields = [], entry, { skipKey = null, tracker = null } = {}) {
  const byKey = {}
  for (const fv of entry?.value?.fields || []) byKey[fv.key] = fv
  return fields
    .filter((f) => f.key !== skipKey)
    .map((f) => fieldDisplay(f, byKey[f.key], tracker))
    .filter(Boolean)
    .join(' · ')
}

/** The first text field of a schema, the one that names a row ("Deadlift"), or null. */
export function namingField(fields = []) {
  return fields.find((f) => f.type === 'text') || null
}

/**
 * "Weight 120 kg": the best each measured field has held. When any field
 * carries a unit only those count ("Sets 3" is a fact about the schema). The
 * best is found on the stored figures; a measured column prints in the
 * reader's unit (`tracker` holds it).
 */
export function bestPerField(fields = [], entries = [], tracker = null) {
  const numeric = fields.filter((f) => MEASURE_FIELD_TYPES.includes(f.type))
  const united = numeric.filter((f) => f.unit)
  const pool = united.length ? united : numeric
  const out = []
  for (const f of pool) {
    let best = null
    for (const e of entries) {
      for (const fv of e?.value?.fields || []) {
        if (fv.key !== f.key || fv.value == null) continue
        const real = fromStored(Number(fv.value) || 0, f.scale || 0)
        if (best == null || real > best) best = real
      }
    }
    if (best == null) continue
    // A workout's moving time: its longest, as a clock ("Moving time 1:02:05").
    if (isMovingField(tracker, f)) {
      out.push(`${f.label || f.key} ${movingText(best * movingUnitSeconds(f))}`)
      continue
    }
    const m = measuredFigure(tracker, best, { field: f.key })
    out.push(`${f.label || f.key} ${m ?? `${formatNum(round2(best))}${f.unit ? ` ${f.unit}` : ''}`}`)
  }
  return out
}

/**
 * "Squat 85 kg (Aug 28)": the best each NAMED row has reached on the first
 * measured field with a unit, best first, at most `limit`. [] when the
 * schema has no naming field and such a measure (fall back to `bestPerField`).
 * Compared on the stored figures; a measured column prints in the reader's
 * unit (`tracker` holds it).
 */
export function bestByName(fields = [], entries = [], { limit = 3, tracker = null } = {}) {
  const namer = namingField(fields)
  const measure = fields.filter((f) => MEASURE_FIELD_TYPES.includes(f.type)).find((f) => f.unit) || null
  if (!namer || !measure) return []
  const byName = new Map()
  for (const e of entries) {
    let name = null
    let real = null
    for (const fv of e?.value?.fields || []) {
      if (fv.key === namer.key) name = (fv.text || '').trim()
      else if (fv.key === measure.key && fv.value != null) real = fromStored(Number(fv.value) || 0, measure.scale || 0)
    }
    if (!name || real == null) continue
    const seen = byName.get(name)
    if (!seen || real > seen.value) byName.set(name, { name, value: real, date: e?.value?.date || '' })
  }
  return [...byName.values()]
    .sort((a, b) => b.value - a.value)
    .slice(0, limit)
    .map((b) => {
      const fig = measuredFigure(tracker, b.value, { field: measure.key }) ?? `${formatNum(round2(b.value))}${measure.unit ? ` ${measure.unit}` : ''}`
      return `${b.name} ${fig}${b.date ? ` (${shortDate(b.date)})` : ''}`
    })
}

/** Entries newest first, by day then by time written (the store keeps them ascending). */
export function newestFirst(entries = []) {
  return [...entries].sort((a, b) => {
    const d = String(b.value?.date || '').localeCompare(String(a.value?.date || ''))
    return d !== 0 ? d : String(b.value?.createdAt || '').localeCompare(String(a.value?.createdAt || ''))
  })
}

/** `{ [fieldKey]: scale }` for a schema, what `rowRollup` and `rollupSeries` read. */
export function fieldScalesOf(fields = []) {
  const m = {}
  for (const f of fields || []) if (f) m[f.key] = f.scale || 0
  return m
}

/**
 * What a dataset's rows add up to: its first rollup that parses, else its
 * first measured field. `{ kind: 'rollup', key, label, unit, ast, opts }` or
 * `{ kind: 'field', key, label, unit, scale, opts }`, or null. Its values
 * (`measureValue`, `weeklyVolume`) are record numbers; `opts` is what the
 * figures adapter takes to print one (`{ field: key }` or
 * `{ field: { rollup: key } }`), so a measured one reads in the reader's unit.
 */
export function headlineMeasure(fields = [], rollups = []) {
  const asts = rollupAstsFor(rollups || [], Object.keys(fieldScalesOf(fields)))
  const r = asts.find((a) => a.ast)
  if (r) return { kind: 'rollup', key: r.def.key, label: r.def.label || r.def.key, unit: r.def.unit || '', ast: r.ast, opts: { field: { rollup: r.def.key } } }
  const f = (fields || []).find((x) => MEASURE_FIELD_TYPES.includes(x.type))
  if (f) return { kind: 'field', key: f.key, label: f.label || f.key, unit: f.unit || '', scale: f.scale || 0, opts: { field: f.key } }
  return null
}

/** One row's value for a headline measure (null when the row does not carry it). */
export function measureValue(measure, entry, fieldScales = {}) {
  if (!measure) return null
  if (measure.kind === 'rollup') return rowRollup(entry, measure.ast, fieldScales)
  for (const fv of entry?.value?.fields || []) {
    if (fv.key === measure.key && fv.value != null) return fromStored(Number(fv.value) || 0, measure.scale || 0)
  }
  return null
}

/**
 * A week's volume of the headline measure: one bar per day with rows, its
 * share of the week's biggest day, the week's total and the week before's.
 * null when the week has nothing to sum.
 *
 * @param {string[]} weekKeys  the week's day keys, oldest first
 * @returns {{ rows: Array<{ date, value, pct }>, total: number, prev: number } | null}
 */
export function weeklyVolume(entries = [], weekKeys = [], measure, fieldScales = {}) {
  if (!measure || !weekKeys.length) return null
  const first = weekKeys[0]
  const last = weekKeys[weekKeys.length - 1]
  const prevFrom = dayKey(new Date(new Date(`${first}T00:00:00`).getTime() - 7 * 864e5))
  const byDay = new Map()
  let prev = 0
  for (const e of entries) {
    const d = e?.value?.date
    if (!d) continue
    const n = measureValue(measure, e, fieldScales)
    if (n == null) continue
    if (d >= first && d <= last) byDay.set(d, (byDay.get(d) || 0) + n)
    else if (d >= prevFrom && d < first) prev += n
  }
  const rows = [...byDay.entries()].sort((a, b) => a[0].localeCompare(b[0]))
  if (!rows.length) return null
  const max = rows.reduce((m, [, n]) => Math.max(m, n), 0) || 1
  const total = rows.reduce((s, [, n]) => s + n, 0)
  return { rows: rows.map(([date, value]) => ({ date, value, pct: (value / max) * 100 })), total, prev }
}

/** The last day with rows: `{ date, rows }`, the rows in the order they were written. */
export function lastSession(entries = []) {
  const ordered = newestFirst(entries)
  const date = ordered[0]?.value?.date || null
  return { date, rows: date ? ordered.filter((e) => e.value?.date === date).reverse() : [] }
}

/**
 * How the last session's rows are laid out: the naming field at the left,
 * then one column per other field and the measure, as a TABLE while that is
 * at most four columns, else one joined line per row.
 *
 * @returns {{ namer: object|null, cols: Array, asTable: boolean }}
 */
export function tableLayout(fields = [], measure = null) {
  const namer = namingField(fields)
  const cols = (fields || []).filter((f) => f.key !== namer?.key)
  return { namer, cols, asTable: cols.length > 0 && cols.length + (measure ? 1 : 0) <= 4 }
}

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

import { fromStored, toStored } from './scale.js'
import { formatNum } from './format.js'
import { parseRollupExpr, evalRollup } from './analytics.js'
import { dayKey, shortDate } from './dates.js'
import { generateRkey } from './tid.js'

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

const stepWord = (scale) => String(1 / 10 ** Math.max(0, Math.min(6, Number(scale) || 0)))

/** What a draft field row holds, in words: "kg · step 0.5 · required", "3 choices · optional". */
export function detailOf(f) {
  const bits = []
  if (f.type === 'number' || f.type === 'duration') {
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
 * vocabulary are trimmed.
 */
export function serializeFields(rows) {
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
    if (f.type === 'number' || f.type === 'duration') {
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

/** Stored `#field[]` → editable draft rows (each with a fresh row id). */
export function fieldsToRows(fields, makeId = generateRkey) {
  return (fields || []).map((f) => ({
    id: makeId(),
    key: f.key || '',
    label: f.label || '',
    type: f.type || 'number',
    unit: f.unit || '',
    scale: f.scale || 0,
    rating: { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] },
    vocabulary: f.vocabulary || [],
    required: !!f.required,
  }))
}

/** Stored `#rollup[]` → editable draft rows (a stored unit and scale ride along, so an edit keeps them). */
export function rollupsToRows(rollups, makeId = generateRkey) {
  return (rollups || []).map((r) => {
    const row = { id: makeId(), key: r.key || '', label: r.label || '', expr: r.expr || '' }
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

/** Draft rollup rows → the lexicon `#rollup[]`; a row that does not parse is dropped. undefined when none remain. */
export function serializeRollups(rows, fieldKeys = []) {
  const out = (rows || [])
    .map((r) => ({ key: (r.key || '').trim() || slug(r.label), label: (r.label || '').trim(), expr: (r.expr || '').trim(), unit: (r.unit || '').trim(), scale: r.scale }))
    .filter((r) => r.key && r.expr && isValidExpr(r.expr, fieldKeys))
    .map((r) => {
      const o = { key: r.key, expr: r.expr }
      if (r.label) o.label = r.label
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

/** A stored row → the composer draft (figures as real-valued strings). */
export function rowToDraft(fields = [], entry) {
  const byKey = {}
  for (const fv of entry?.value?.fields || []) byKey[fv.key] = fv
  const d = {}
  for (const f of fields) {
    const fv = byKey[f.key]
    if (f.type === 'toggle') d[f.key] = !!fv?.value
    else if (f.type === 'text') d[f.key] = fv?.text || ''
    else if (f.type === 'choice') d[f.key] = fv?.choice || ''
    else d[f.key] = fv?.value == null ? '' : String(fromStored(Number(fv.value) || 0, f.scale || 0))
  }
  return d
}

/**
 * The composer draft → the lexicon `fields[]` of one row. Empty text, unset
 * choices and blank figures are left out; a yes/no is always 0 or 1.
 */
export function draftToFields(fields = [], draft = {}) {
  const out = []
  for (const f of fields) {
    const val = draft[f.key]
    if (f.type === 'toggle') out.push({ key: f.key, value: val ? 1 : 0 })
    else if (f.type === 'text') {
      if (String(val ?? '').trim()) out.push({ key: f.key, text: String(val).trim() })
    } else if (f.type === 'choice') {
      if (val) out.push({ key: f.key, choice: val })
    } else if (String(val ?? '').trim() !== '' && !Number.isNaN(Number(val))) {
      out.push({ key: f.key, value: toStored(Number(val), f.scale || 0) })
    }
  }
  return out
}

/**
 * The required fields a draft leaves empty, as `[{ key, label }]` (empty when
 * the row can be saved). A yes/no always has an answer.
 */
export function missingRequired(fields = [], draft = {}) {
  const written = new Set(draftToFields(fields, draft).map((fv) => fv.key))
  return (fields || [])
    .filter((f) => f.required && f.type !== 'toggle' && !written.has(f.key))
    .map((f) => ({ key: f.key, label: f.label || f.key }))
}

/** One stored `#fieldValue` as text with its unit ("82.5 kg", "Yes"); '' when unset. */
export function fieldDisplay(field, fv) {
  if (!fv) return ''
  if (field.type === 'toggle') return fv.value ? 'Yes' : 'No'
  if (field.type === 'text') return fv.text || ''
  if (field.type === 'choice') return fv.choice || ''
  if (fv.value == null) return ''
  const real = fromStored(Number(fv.value) || 0, field.scale || 0)
  return `${formatNum(round2(real))}${field.unit ? ` ${field.unit}` : ''}`
}

/** The same datum without its unit, for a table column whose head names the unit once. */
export function fieldFigure(field, fv) {
  if (!fv) return ''
  if (field.type === 'toggle') return fv.value ? 'Yes' : 'No'
  if (field.type === 'text') return fv.text || ''
  if (field.type === 'choice') return fv.choice || ''
  if (fv.value == null) return ''
  return formatNum(round2(fromStored(Number(fv.value) || 0, field.scale || 0)))
}

/** "Weight (kg)": a column head, the name and the unit once. */
export function fieldHead(field) {
  return `${field.label || field.key}${field.unit ? ` (${field.unit})` : ''}`
}

/** "Sets (3) *": a composer field's label, with its unit and a mark when required. */
export function fieldKeyLine(f) {
  return `${f.label || f.key}${f.unit ? ` (${f.unit})` : ''}${f.required ? ' *' : ''}`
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
export function rowLine(fields = [], entry, { skipKey = null } = {}) {
  const byKey = {}
  for (const fv of entry?.value?.fields || []) byKey[fv.key] = fv
  return fields
    .filter((f) => f.key !== skipKey)
    .map((f) => fieldDisplay(f, byKey[f.key]))
    .filter(Boolean)
    .join(' · ')
}

/** The first text field of a schema, the one that names a row ("Deadlift"), or null. */
export function namingField(fields = []) {
  return fields.find((f) => f.type === 'text') || null
}

/**
 * "Weight 120 kg": the best each measured field has held. When any field
 * carries a unit only those count ("Sets 3" is a fact about the schema).
 */
export function bestPerField(fields = [], entries = []) {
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
    out.push(`${f.label || f.key} ${formatNum(round2(best))}${f.unit ? ` ${f.unit}` : ''}`)
  }
  return out
}

/**
 * "Squat 85 kg (Aug 28)": the best each NAMED row has reached on the first
 * measured field with a unit, best first, at most `limit`. [] when the
 * schema has no naming field and such a measure (fall back to `bestPerField`).
 */
export function bestByName(fields = [], entries = [], { limit = 3 } = {}) {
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
    .map((b) => `${b.name} ${formatNum(round2(b.value))}${measure.unit ? ` ${measure.unit}` : ''}${b.date ? ` (${shortDate(b.date)})` : ''}`)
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
  for (const f of fields || []) m[f.key] = f.scale || 0
  return m
}

/**
 * What a dataset's rows add up to: its first rollup that parses, else its
 * first measured field. `{ kind: 'rollup', key, label, unit, ast }` or
 * `{ kind: 'field', key, label, unit, scale }`, or null.
 */
export function headlineMeasure(fields = [], rollups = []) {
  const asts = rollupAstsFor(rollups || [], Object.keys(fieldScalesOf(fields)))
  const r = asts.find((a) => a.ast)
  if (r) return { kind: 'rollup', key: r.def.key, label: r.def.label || r.def.key, unit: r.def.unit || '', ast: r.ast }
  const f = (fields || []).find((x) => MEASURE_FIELD_TYPES.includes(x.type))
  if (f) return { kind: 'field', key: f.key, label: f.label || f.key, unit: f.unit || '', scale: f.scale || 0 }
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

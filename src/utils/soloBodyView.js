// Solo BODY helpers for the list / dataset / game / project screens —
// MULTITRACK §G "Solo".
//
// PURE. Nothing here reads a store, a service or the DOM. It only composes the
// existing pure utils (`timeline`, `analytics`, `scale`, `format`) into the
// handful of shapes those four bodies and their composers need, so the reading
// and the writing sides of a dataset row can never drift apart. No derivation
// is invented here: rollups are still evaluated by `analytics.js`, figures are
// still scaled integers through `utils/scale.js`.

import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { fromStored, toStored } from './scale.js'
import { formatNum } from './format.js'
import { parseRollupExpr, evalRollup } from './analytics.js'
import { dayKey, dayName, parseDayKey } from './timeline.js'

export const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration']
const round2 = (n) => Math.round(n * 100) / 100

/* ---- days ----------------------------------------------------------------- */

/** Entries newest first — the stored order is ascending, so this always sorts. */
export function newestFirst(entries = []) {
  return [...entries].sort((a, b) => {
    const d = String(b.value?.date || '').localeCompare(String(a.value?.date || ''))
    return d !== 0 ? d : String(b.value?.createdAt || '').localeCompare(String(a.value?.createdAt || ''))
  })
}

/**
 * Group already-ordered entries into day blocks for the Log's `LogDay` heads.
 * @returns {Array} [{ date, label, sub, count, items }]
 */
export function groupByDay(entries = [], now = new Date()) {
  const today = dayKey(now)
  const out = []
  const byDate = {}
  for (const e of entries) {
    const d = e?.value?.date
    if (!d) continue
    if (!byDate[d]) {
      byDate[d] = { date: d, label: dayName(parseDayKey(d)), sub: d === today ? 'today' : '', count: 0, items: [] }
      out.push(byDate[d])
    }
    byDate[d].items.push(e)
    byDate[d].count += 1
  }
  return out
}

/** 'HH:MM' of an ISO stamp — the Log's time column. Empty when there is none. */
export function hhmm(iso) {
  const d = iso ? new Date(iso) : null
  if (!d || Number.isNaN(d.getTime())) return ''
  const two = (n) => String(n).padStart(2, '0')
  return `${two(d.getHours())}:${two(d.getMinutes())}`
}

/**
 * A month-by-month window between two moments — the project solo's ruler
 * (Solo-Project.dc.html). `utils/timeline.js#windowFor` only cuts day / week /
 * year windows, and a project runs over an arbitrary span, so this builds the
 * same shape by hand: `xOf`, `nowX`, `marksFor` and `Ruler` all read it.
 */
export function monthWindow(start, end, now = new Date()) {
  const a = start instanceof Date ? start : new Date(start)
  const b = end instanceof Date ? end : new Date(end)
  const s = new Date(a.getFullYear(), a.getMonth(), 1)
  const e = new Date(b.getFullYear(), b.getMonth() + 1, 1)
  const cols = []
  let cur = new Date(s)
  // 60 months is five years — past that the ruler is a smear, and a project
  // that long is a programme.
  while (cur < e && cols.length < 60) {
    const next = new Date(cur.getFullYear(), cur.getMonth() + 1, 1)
    cols.push({
      key: `${cur.getFullYear()}-${String(cur.getMonth() + 1).padStart(2, '0')}`,
      index: cols.length,
      start: new Date(cur),
      end: next,
      label: cur.toLocaleDateString(undefined, { month: 'short' }),
      short: cur.toLocaleDateString(undefined, { month: 'short' }),
      today: now >= cur && now < next,
      future: cur > now,
      major: true,
    })
    cur = next
  }
  if (!cols.length) return { zoom: 'year', start: s, end: e, cols: [] }
  return { zoom: 'year', start: cols[0].start, end: cols[cols.length - 1].end, cols }
}

/**
 * 'Aug 20' — a milestone's date in the steps table. A bare 'YYYY-MM-DD' day
 * key is read as a LOCAL civil day (`new Date(key)` would read it as UTC and
 * slip a day west of Greenwich).
 */
export function shortDate(iso) {
  if (!iso) return ''
  const d = /^\d{4}-\d{2}-\d{2}$/.test(iso) ? parseDayKey(iso) : new Date(iso)
  if (Number.isNaN(d.getTime())) return ''
  return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
}

/* ---- dataset fields -------------------------------------------------------- */

/** One stored `#fieldValue` as the text a row prints. Empty string when unset. */
export function fieldDisplay(field, fv) {
  if (!fv) return ''
  if (field.type === 'toggle') return fv.value ? 'Yes' : 'No'
  if (field.type === 'text') return fv.text || ''
  if (field.type === 'choice') return fv.choice || ''
  if (fv.value == null) return ''
  const real = fromStored(Number(fv.value) || 0, field.scale || 0)
  return `${formatNum(round2(real))}${field.unit ? ` ${field.unit}` : ''}`
}

/**
 * The same datum WITHOUT its unit — a table column names the unit once in its
 * head, so the cells under it are bare figures (Solo-Dataset.dc.html: the "kg"
 * column reads 120, 82.5, bw).
 */
export function fieldFigure(field, fv) {
  if (!fv) return ''
  if (field.type === 'toggle') return fv.value ? 'Yes' : 'No'
  if (field.type === 'text') return fv.text || ''
  if (field.type === 'choice') return fv.choice || ''
  if (fv.value == null) return ''
  return formatNum(round2(fromStored(Number(fv.value) || 0, field.scale || 0)))
}

/** "Weight (kg)" — a column head: the name, and the unit once. */
export function fieldHead(field) {
  return `${field.label || field.key}${field.unit ? ` (${field.unit})` : ''}`
}

/** A stored row → the editable draft the composer holds. */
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

/** A blank draft for a schema. */
export function blankDraft(fields = []) {
  const d = {}
  for (const f of fields) d[f.key] = f.type === 'toggle' ? false : ''
  return d
}

/**
 * The editable draft → a lexicon `fields[]`. R15: a dataset row NEVER carries a
 * top-level `value`; every datum rides `fields[]`, and a toggle always emits
 * 0 or 1 so an unticked box is a recorded "no", not a gap.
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

/** "Sets (3)" — a field's key line, with its unit and the required mark. */
export function fieldKeyLine(f) {
  return `${f.label || f.key}${f.unit ? ` (${f.unit})` : ''}${f.required ? ' *' : ''}`
}

/** Parse every rollup once; an expression that will not parse keeps a null ast. */
export function rollupAstsFor(rollups = [], fieldKeys = []) {
  return rollups.map((def) => {
    try {
      return { def, ast: parseRollupExpr(def.expr, fieldKeys) }
    } catch {
      return { def, ast: null }
    }
  })
}

/** Every field key a parsed rollup reads. Used to tell 0 from "not recorded". */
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
 * One row's value for a parsed rollup. `rollupSeries` is per-DATE and cannot be
 * mapped back to an rkey when a day holds several rows, so a per-row read has
 * to evaluate the same ast itself — through the same whitelisted engine, never
 * `eval`.
 *
 * A row that does not carry EVERY column the expression reads has no value for
 * it: `evalRollup` resolves a missing var to 0 so a chart never breaks, but a
 * bodyweight chin-up did not do "0 kg of volume", it did volume nobody
 * recorded. Such a row returns null and the table prints an em dash
 * (Solo-Dataset.dc.html).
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

/** A dataset row read as one line: "3×5 · 82.5 kg" — every field but the first text one. */
export function rowLine(fields = [], entry, { skipKey = null } = {}) {
  const byKey = {}
  for (const fv of entry?.value?.fields || []) byKey[fv.key] = fv
  return fields
    .filter((f) => f.key !== skipKey)
    .map((f) => fieldDisplay(f, byKey[f.key]))
    .filter(Boolean)
    .join(' · ')
}

/** The first text field of a schema — the one that names a row ("Deadlift"). */
export function namingField(fields = []) {
  return fields.find((f) => f.type === 'text') || null
}

/**
 * "Weight 120 kg" — the best figure each numeric field has held. When ANY
 * numeric field carries a unit the line keeps only those: "Sets 3 · Reps 8" is
 * a fact about the schema, not a personal best.
 */
export function bestPerField(fields = [], entries = []) {
  const numeric = fields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type))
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
 * "Squat 85 kg (Aug 28)" — the best figure each NAMED row has reached, newest
 * first, at most `limit` of them (Solo-Dataset.dc.html's "Best lifts" line).
 *
 * The naming field is the schema's own grouping key (the first text column),
 * and the measure is the first numeric column carrying a unit — the one a
 * personal best is actually about. Returns [] when the schema has no such
 * pair, and the caller falls back to `bestPerField`.
 */
export function bestByName(fields = [], entries = [], { limit = 3 } = {}) {
  const namer = namingField(fields)
  const numeric = fields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type))
  const measure = numeric.find((f) => f.unit) || null
  if (!namer || !measure) return []

  const byName = new Map()
  for (const e of entries) {
    let name = null
    let real = null
    for (const fv of e?.value?.fields || []) {
      if (fv.key === namer.key) name = (fv.text || '').trim()
      else if (fv.key === measure.key && fv.value != null) {
        real = fromStored(Number(fv.value) || 0, measure.scale || 0)
      }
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

/* ---- the feed-shaped item a Log line opens --------------------------------- */

/**
 * One entry as the row `utils/feed.js#buildFeed` would have produced — the
 * shape `LogDetailSheet` reads. Built here so a solo body can hand the Log
 * detail sheet the same item a feed line would, without importing the feed.
 */
export function logItemFor(tracker, entry) {
  const ev = entry?.value || {}
  return {
    id: `${tracker.uri}-${entry?.rkey || ev.date}`,
    type: 'entry',
    uri: tracker.uri,
    rkey: entry?.rkey,
    substrate: substrateOf(tracker),
    inputMethod: inputMethodOf(tracker),
    icon: tracker.value?.icon || '',
    name: tracker.value?.name || 'Untitled',
    date: ev.date,
    createdAt: ev.createdAt || `${ev.date}T12:00:00`,
    value: ev.value,
    title: ev.title || '',
    note: ev.note || '',
    choice: ev.choice || '',
    images: ev.images || [],
    scale: tracker.value?.scale || 0,
    unit: tracker.value?.unit || '',
  }
}

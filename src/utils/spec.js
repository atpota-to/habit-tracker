// SPEC TEXT (pure): a tracker's whole configuration as a dozen `key: value`
// lines, and the parser that reads them back, so a tracker can be copied,
// pasted, mailed to a friend, and pasted into New tracker to build the same
// one again.
//
// Salvaged from the legacy `components/mt/spec.js`. Changes:
//   - the goal line comes from `goalText.js#goalLine`, which writes a time
//     goal's figures in the spec's duration voice ("10h", "2h 15m"); the
//     parser reads that voice, the compact one and the older spaced one
//     ("10 h", "2 h 15", "30 min");
//   - a column is written "Weight - number kg" (a spaced hyphen, no em dash);
//     "—", "–", " - " and ":" all still separate a name from its type;
//   - a typed deadline ("by 2026-10-31") is read as LOCAL midnight, not UTC
//     midnight, so it is that day for its writer (the goal editor writes noon
//     UTC, dates.js#dayStamp; stampDay reads either back as its day);
//   - every message in `errors` is a sentence a person can act on (spec §7);
//   - a spec without a visibility line parses to `visibility: undefined`
//     (the account default, D-6), not 'unlisted'.
//   - Units (D-24, P8.1): a tracker that measures says so (`measures:
//     distance`, and `unit pin: mi` for its owner's pin), and so does a
//     column (`Weight - number g (1 dp) measures mass pin lb`). Its figures
//     stay in the base unit the record holds ("unit: m", "decimals: 3"), so
//     a pasted spec stores exactly what was copied; a measure line makes the
//     unit and decimals the dimension's whatever else the spec says.
// Known lossy (data-map §7.1): games, projects, share details beyond the
// trigger, and the entry guardrails other than min, max and step.
//
// THE GRAMMAR. One `key: value` per line; the FIRST colon splits it; keys are
// case-insensitive; blank lines and lines starting with `#` are ignored; an
// unknown key is reported and skipped. `parseSpec` never throws.
//
//   name, about, substrate (number|time|list|dataset|game|project),
//   input (toggle|counter|value|rating|clock|note|composer|choice|form|scorecard),
//   unit, measures (a dimension id), unit pin (one of its units),
//   label (a colour id, or none), decimals (0..6), rating (low-high),
//   bounds (min n · max n · step n), saved in (read-only), visibility
//   (public|unlisted), engagement (everyone|followers|following|mutuals|nobody|default),
//   share (off · every n logs · on goal|record|streak, optionally ", name only"),
//   connection (<nsid> <count|unique|sum> [field]), dates (the connection's date field),
//   goal (none · streak <freq> [×n] [n%] · reach [basis] <n> [latest|sum|mean]
//         [down] [from n] [by YYYY-MM-DD] [per day|week|month|<n>d] [overall] ·
//         range [basis] <lo>-<hi> · limit [basis] <n> [freq])
//   repeatable: category(ies), choice(s), column, rollup (<name> = <expr>),
//   preset (<label> = [+]<value>), filter (<path> <is|is not|contains|exists|is empty> [value])
//
// Every number is a real value; it becomes a scaled integer through `decimals`
// (or a bound column's own `(n dp)`).

import { fromStored, toStored } from './scale.js'
import { shortSpaceLabel } from './spaceUri.js'
import { INPUT_METHOD_META, SUBSTRATE_ORDER } from '../constants/kinds.js'
import { LABEL_IDS, labelOf } from './labels.js'
import { dateToIso } from './dates.js'
import { goalLine } from './goalText.js'
import { DIMENSIONS, DIMENSION_ORDER, isDimension, isUnitOf } from './units.js'

export { goalLine }

// A typed measure ("distance", "Weight", "mass") → its dimension id, or null.
function dimensionOf(word) {
  const low = String(word || '').trim().toLowerCase()
  if (!low) return null
  return DIMENSION_ORDER.find((id) => id === low || DIMENSIONS[id].label.toLowerCase() === low) || null
}
const MEASURE_WORDS = DIMENSION_ORDER.join(', ').replace(/, (\w+)$/, ' or $1')

const COLUMN_TYPES = ['number', 'text', 'choice', 'rating', 'duration', 'toggle']
const FREQUENCIES = ['daily', 'weekly', 'monthly', 'yearly']
const AGGREGATIONS = ['latest', 'sum', 'mean']
const BASES = ['value', 'count', 'field', 'rollup']
const VISIBILITIES = ['public', 'unlisted']
const ENGAGEMENTS = ['everyone', 'followers', 'following', 'mutuals', 'nobody']
const SHARE_TRIGGERS = ['cadence', 'goal', 'record', 'streak']

// `is not` before `is`: longest label first, so `is not` never matches as `is`.
const FILTER_LABELS = [
  ['is not', 'neq'],
  ['is empty', 'absent'],
  ['contains', 'contains'],
  ['exists', 'exists'],
  ['is', 'eq'],
]
const FILTER_OP_LABEL = { eq: 'is', neq: 'is not', contains: 'contains', exists: 'exists', absent: 'is empty' }

const slug = (s) =>
  String(s || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 64)

// Real numbers read cleanly: 2, 2.5, 1250, never 2.0000 and never 1.25e3.
const num = (n) => {
  const x = Number(n)
  if (!Number.isFinite(x)) return '0'
  return String(Math.round(x * 1e6) / 1e6)
}
const real = (stored, scale = 0) => num(fromStored(stored, scale))
const isNum = (s) => String(s).trim() !== '' && Number.isFinite(Number(s))

/* ---- serialize ----------------------------------------------------------- */

function columnLine(f) {
  const bits = [`${f.label || f.key} - ${f.type || 'number'}`]
  if (f.unit) bits.push(f.unit)
  if (f.scale) bits.push(`(${f.scale} dp)`)
  if ((!f.type || f.type === 'number') && isDimension(f.dimension)) {
    bits.push(`measures ${f.dimension}`)
    if (isUnitOf(f.unitOverride, f.dimension)) bits.push(`pin ${f.unitOverride}`)
  }
  if (f.type === 'rating') bits.push(`[${f.min ?? 1}-${f.max ?? 5}]`)
  if (f.type === 'choice' && (f.vocabulary || []).length) bits.push(`[${f.vocabulary.join(' | ')}]`)
  if (f.required) bits.push('required')
  return bits.join(' ')
}

// The scale a goal's numbers are written in: a goal bound to a dataset field
// reads that field's own decimals, a count or a rollup none.
function goalScale(v) {
  const g = v.goal
  if (g?.basis === 'field' && g.key) return (v.fields || []).find((x) => x.key === g.key)?.scale || 0
  if (g?.basis === 'count' || g?.basis === 'rollup') return 0
  return v.scale || 0
}

/**
 * A tracker's whole configuration as `key: value` lines. Takes a store
 * record (`{ substrate, value, space? }`), or a bare record value plus a
 * substrate.
 */
export function serializeSpec(tracker, substrateHint) {
  const v = tracker?.value || tracker || {}
  const substrate = substrateHint || tracker?.substrate || tracker?.kind || INPUT_METHOD_META[v.inputMethod]?.substrate || ''
  const s = v.scale || 0
  const out = []
  const put = (k, val) => {
    if (val == null || val === '') return
    out.push(`${k}: ${val}`)
  }

  put('name', v.name)
  if (v.description) put('about', String(v.description).replace(/\s*\n\s*/g, ' '))
  put('substrate', substrate)
  put('input', v.inputMethod)
  put('unit', v.unit)
  if (substrate === 'number' && isDimension(v.dimension)) {
    put('measures', v.dimension)
    if (isUnitOf(v.unitOverride, v.dimension)) put('unit pin', v.unitOverride)
  }
  put('label', labelOf(v.color))
  if (substrate === 'number' && v.scale) put('decimals', String(v.scale))
  if (v.rating) put('rating', `${v.rating.min ?? 1}-${v.rating.max ?? 5}`)

  const e = v.entry || {}
  const bounds = [
    e.min != null ? `min ${real(e.min, s)}` : null,
    e.max != null ? `max ${real(e.max, s)}` : null,
    e.step != null ? `step ${real(e.step, s)}` : null,
  ].filter(Boolean)
  if (bounds.length) put('bounds', bounds.join(' · '))

  for (const p of v.presets || []) {
    if (p?.value == null) continue
    put('preset', `${p.label || real(p.value, s)} = ${p.op === 'add' ? '+' : ''}${real(p.value, s)}`)
  }
  for (const c of v.categories || []) put('category', c)
  for (const c of v.vocabulary || []) put('choice', c)
  for (const f of v.fields || []) put('column', columnLine(f))
  for (const r of v.rollups || []) put('rollup', `${r.label || r.key} = ${r.expr}`)

  put('goal', goalLine(v.goal, goalScale(v), substrate))

  if (v.connection?.collection) {
    const c = v.connection
    const metric = c.metric === 'distinct' ? 'unique' : c.metric || 'count'
    put('connection', [c.collection, metric, c.field || ''].filter(Boolean).join(' '))
    if (c.dateField) put('dates', c.dateField)
    for (const f of c.filters || []) {
      const label = FILTER_OP_LABEL[f.op || 'eq'] || 'is'
      put('filter', [f.path, label, f.op === 'exists' || f.op === 'absent' ? '' : f.equals ?? ''].filter((x) => x !== '').join(' '))
    }
  }

  // Where the record lives comes off the tracker, not its value; only printed
  // for a space (the public repo is the default for everyone).
  const space = tracker?.space || null
  if (space) put('saved in', shortSpaceLabel(space) || 'a private space')
  put('visibility', v.visibility === 'public' ? 'public' : 'unlisted')
  if (v.engagement) put('engagement', v.engagement)

  const sh = v.share || {}
  if (sh.enabled) {
    const trigger = SHARE_TRIGGERS.includes(sh.trigger) ? sh.trigger : 'cadence'
    const line = trigger === 'cadence' ? `every ${Math.max(1, Number(sh.every) || 1)} logs` : `on ${trigger}`
    put('share', sh.includeStreak === false ? `${line}, name only` : line)
  } else if (sh.trigger || sh.every) {
    put('share', 'off')
  }

  return out.join('\n')
}

/** The same lines as `[{ key, label, value }]` items, for a screen that lists them. */
export function specItems(tracker, substrateHint) {
  return serializeSpec(tracker, substrateHint)
    .split('\n')
    .filter(Boolean)
    .map((line, i) => {
      const at = line.indexOf(':')
      const label = line.slice(0, at)
      return { key: `${label}-${i}`, label, value: line.slice(at + 1).trim() }
    })
}

/* ---- parse --------------------------------------------------------------- */

const splitList = (s) =>
  String(s || '')
    .split(/[,\n]/)
    .map((x) => x.trim())
    .filter(Boolean)

function parseColumn(text, errors) {
  const raw = String(text || '').trim()
  if (!raw) return null
  const m = raw.match(/^(.*?)\s*(?:—|–|:|\s-\s)\s*(.*)$/)
  const label = (m ? m[1] : raw).trim()
  let rest = (m ? m[2] : '').trim()
  if (!label) return null

  const field = { key: slug(label), label, type: 'number' }

  // `[a | b]` (choice vocabulary) or `[1-5]` (rating range)
  const bracket = rest.match(/\[([^\]]*)\]/)
  let inner = ''
  if (bracket) {
    inner = bracket[1].trim()
    rest = `${rest.slice(0, bracket.index)} ${rest.slice(bracket.index + bracket[0].length)}`.trim()
  }

  // `(2 dp)` comes out in one bite so the word scan cannot read it as a unit.
  let scale = 0
  const dp = rest.match(/\(\s*(\d+)\s*dp\s*\)/i)
  if (dp) {
    scale = Math.max(0, Math.min(6, parseInt(dp[1], 10)))
    rest = `${rest.slice(0, dp.index)} ${rest.slice(dp.index + dp[0].length)}`.trim()
  }

  let unit = ''
  let required = false
  let type = ''
  let measures = null
  let pin = null
  const words = rest.split(/\s+/).filter(Boolean)
  for (let i = 0; i < words.length; i++) {
    const w = words[i]
    const low = w.toLowerCase()
    if (!type && COLUMN_TYPES.includes(low)) {
      type = low
      continue
    }
    if (low === 'required') {
      required = true
      continue
    }
    if (low === 'measures' && words[i + 1]) {
      measures = words[++i]
      continue
    }
    if (low === 'pin' && words[i + 1]) {
      pin = words[++i]
      continue
    }
    if (!unit) unit = w
  }
  if (!type) {
    type = 'number'
    if (rest) errors.push(`Column "${label}" has a type this can't read, so it is a number.`)
  }
  field.type = type
  if (required) field.required = true
  if (type === 'number' || type === 'duration') {
    if (unit) field.unit = unit
    field.scale = scale
  }
  if (measures != null) {
    const dim = type === 'number' ? dimensionOf(measures) : null
    if (type !== 'number') errors.push(`Column "${label}" is a ${type}, and only a number column measures.`)
    else if (!dim) errors.push(`Column "${label}": "${measures}" is not something this app measures. Use ${MEASURE_WORDS}.`)
    else {
      // Its figures are in the base unit at the dimension's scale.
      field.dimension = dim
      field.unit = DIMENSIONS[dim].base
      field.scale = DIMENSIONS[dim].scale
      if (pin != null) {
        if (isUnitOf(pin, dim)) field.unitOverride = pin
        else errors.push(`Column "${label}": "${pin}" is not a unit of ${DIMENSIONS[dim].label.toLowerCase()}.`)
      }
    }
  } else if (pin != null) errors.push(`Column "${label}": only a column that measures can pin a unit.`)
  if (type === 'rating') {
    const r = inner.match(/(-?\d+)\s*[-–]\s*(-?\d+)/)
    field.min = r ? parseInt(r[1], 10) : 1
    field.max = r ? parseInt(r[2], 10) : 5
  }
  if (type === 'choice') {
    const vocab = inner
      .split(/\||,/)
      .map((x) => x.trim())
      .filter(Boolean)
    if (vocab.length) field.vocabulary = vocab
  }
  return field
}

function parseFilter(text) {
  const raw = String(text || '').trim()
  if (!raw) return null
  for (const [label, op] of FILTER_LABELS) {
    const at = raw.toLowerCase().indexOf(` ${label}`)
    if (at < 0) continue
    const path = raw.slice(0, at).trim()
    const value = raw.slice(at + label.length + 1).trim()
    if (!path) continue
    const f = { path, op }
    if (op !== 'exists' && op !== 'absent') f.equals = value
    return f
  }
  const [path, ...rest] = raw.split(/\s+/)
  return path ? { path, op: 'eq', equals: rest.join(' ') } : null
}

// A TIME goal's durations → seconds, so `goalLine` round-trips. Reads the
// spec voice ("10h", "2h 15m", "30m"), the older spaced one ("10 h",
// "2 h 15", "30 min") and seconds ("30s"); the lookahead keeps "8 mean" and
// "8 sum" from reading as minutes and seconds.
function secondsWords(text) {
  return String(text || '')
    .replace(/\b(\d+)\s*h(?:\s*(\d+)\s*(?:mins|min|m)?(?!\w))?/gi, (_, h, m) => String(Number(h) * 3600 + (Number(m) || 0) * 60))
    .replace(/\b(\d+)\s*(?:mins|min|m)(?!\w)/gi, (_, m) => String(Number(m) * 60))
    .replace(/\b(\d+)\s*s(?!\w)/gi, (_, x) => String(Number(x)))
}

function parseGoal(text, scale, errors) {
  const raw = secondsWords(String(text || '')).trim()
  if (!raw || /^none\b/i.test(raw) || /^open\b/i.test(raw)) return null
  const words = raw.split(/\s+/)
  const type = words.shift().toLowerCase()
  if (!['streak', 'reach', 'range', 'limit'].includes(type)) {
    errors.push(`Goal: "${type}" is not a kind of goal. Use streak, reach, range or limit.`)
    return null
  }

  let basis = null
  let key = null
  if (words[0] && BASES.includes(words[0].toLowerCase())) {
    basis = words.shift().toLowerCase()
    if ((basis === 'field' || basis === 'rollup') && words[0]) key = words.shift()
  }
  const bind = basis ? { basis, ...(key ? { key } : {}) } : {}

  if (type === 'streak') {
    const c = { frequency: 'daily' }
    for (const w of words) {
      const low = w.toLowerCase()
      if (FREQUENCIES.includes(low)) c.frequency = low
      else if (/^[x×]\d+$/i.test(low)) c.timesPerPeriod = Math.max(1, parseInt(low.slice(1), 10))
      else if (/^\d+%$/.test(low)) c.rate = Math.max(0, Math.min(100, parseInt(low, 10)))
    }
    return { type: 'streak', cadence: c }
  }

  if (type === 'range') {
    const m = words.join(' ').match(/(-?\d+(?:\.\d+)?)\s*(?:-|–|—|to)\s*(-?\d+(?:\.\d+)?)/)
    if (!m) {
      errors.push('Goal: a range needs a low and a high, like 7-9.')
      return null
    }
    return { type: 'range', ...bind, min: toStored(Number(m[1]), scale), max: toStored(Number(m[2]), scale) }
  }

  if (type === 'limit') {
    const target = words.find((w) => isNum(w))
    const freq = words.map((w) => w.toLowerCase()).find((w) => FREQUENCIES.includes(w))
    if (target == null) errors.push('Goal: a limit needs a number.')
    return {
      type: 'limit',
      ...bind,
      targetValue: toStored(Number(target) || 0, scale),
      direction: 'decrease',
      cadence: { frequency: freq || 'daily' },
    }
  }

  const g = { type: 'reach', ...bind }
  let target = null
  for (let i = 0; i < words.length; i++) {
    const w = words[i]
    const low = w.toLowerCase()
    if (low === 'from' && isNum(words[i + 1])) {
      g.startValue = toStored(Number(words[++i]), scale)
      continue
    }
    if (low === 'by' && words[i + 1]) {
      const d = words[++i]
      const iso = /T/.test(d) ? d : dateToIso(d)
      if (iso) g.deadline = iso
      else errors.push(`Goal: "${d}" is not a date. Write it like 2026-10-31.`)
      continue
    }
    if (low === 'per' && words[i + 1]) {
      const p = words[++i].toLowerCase()
      if (/^\d+d$/.test(p)) {
        g.period = 'rolling'
        g.rollingWindowDays = Math.max(1, Math.min(365, parseInt(p, 10)))
      } else if (['day', 'week', 'month'].includes(p)) g.period = p
      continue
    }
    if (AGGREGATIONS.includes(low)) {
      g.aggregation = low
      continue
    }
    if (low === 'down' || low === 'decrease') {
      g.direction = 'decrease'
      continue
    }
    if (low === 'up' || low === 'increase') {
      g.direction = 'increase'
      continue
    }
    if (low === 'overall') {
      g.scope = 'overall'
      continue
    }
    if (low === 'current') {
      g.scope = 'current'
      continue
    }
    if (target == null && isNum(w)) {
      target = Number(w)
      continue
    }
  }
  if (target == null) errors.push('Goal: reach needs a number.')
  g.targetValue = toStored(target || 0, scale)
  if (g.aggregation === 'mean' && !g.scope) g.scope = 'current'
  return g
}

function parseShare(text) {
  const raw = String(text || '').trim().toLowerCase()
  if (!raw || raw === 'off' || raw === 'none' || raw === 'no') return { enabled: false }
  const share = { enabled: true, trigger: 'cadence', every: 1 }
  const every = raw.match(/every\s+(\d+)/)
  if (every) share.every = Math.max(1, Math.min(365, parseInt(every[1], 10)))
  const on = raw.match(/on\s+(goal|record|streak|cadence)/)
  if (on) share.trigger = on[1]
  if (/name only|just the name/.test(raw)) share.includeStreak = false
  return share
}

function parseConnection(text, errors) {
  const words = String(text || '').trim().split(/\s+/).filter(Boolean)
  if (!words.length) return null
  const collection = words[0]
  if (!/^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i.test(collection)) {
    errors.push(`Connection: "${collection}" doesn't look like a collection id, like app.bsky.feed.post.`)
  }
  const conn = { collection, metric: 'count' }
  const raw = (words[1] || '').toLowerCase()
  if (raw === 'unique' || raw === 'distinct') conn.metric = 'distinct'
  else if (raw === 'sum') conn.metric = 'sum'
  else if (raw && raw !== 'count') errors.push(`Connection: "${words[1]}" is not a way to count. Use count, unique or sum.`)
  if (words[2]) conn.field = words[2]
  return conn
}

const SINGLE_KEYS = [
  'name',
  'about',
  'description',
  'substrate',
  'input',
  'unit',
  'measures',
  'unit pin',
  'label',
  'colour',
  'color',
  'decimals',
  'scale',
  'rating',
  'bounds',
  'goal',
  'visibility',
  'engagement',
  'share',
  'connection',
  'dates',
]

/**
 * Spec text → `{ ok, value, errors }`. Total and forgiving: every problem is
 * a sentence in `errors`, and whatever was understood still comes back.
 * `ok` is false only when no substrate could be found. `value` is shaped for
 * the create flow: `{ name, description, substrate, inputMethod, visibility,
 * engagement, goal, share, color, config: { unit, scale, rating, presets,
 * vocabulary, categories, fields, rollups, entry, connection, color } }`,
 * with lexicon-shaped (scaled) figures.
 */
export function parseSpec(text) {
  const errors = []
  const lines = String(text || '').split(/\r?\n/)
  const single = {}
  const many = { column: [], rollup: [], preset: [], filter: [], category: [], choice: [] }

  for (const rawLine of lines) {
    const line = rawLine.trim()
    if (!line || line.startsWith('#')) continue
    const at = line.indexOf(':')
    if (at < 0) {
      errors.push(`Skipped "${line.slice(0, 40)}": every line is a key, a colon, then a value.`)
      continue
    }
    const key = line.slice(0, at).trim().toLowerCase()
    const value = line.slice(at + 1).trim()
    if (key === 'column' || key === 'rollup' || key === 'preset' || key === 'filter') many[key].push(value)
    else if (key === 'category' || key === 'choice') many[key].push(value)
    else if (key === 'categories') many.category.push(...splitList(value))
    else if (key === 'choices' || key === 'vocabulary') many.choice.push(...splitList(value))
    else if (key === 'columns') many.column.push(...splitList(value))
    else if (SINGLE_KEYS.includes(key)) single[key] = value
    else if (key === 'saved in') {
      // Recognised so a copied spec round-trips, and deliberately inert: a
      // pasted line must never write into a space. Where a tracker is saved
      // is chosen in the create flow.
    } else {
      errors.push(`Unknown line "${key}".`)
    }
  }

  const inputMethod = (single.input || '').trim().toLowerCase() || null
  if (inputMethod && !INPUT_METHOD_META[inputMethod]) errors.push(`Input: "${inputMethod}" is not an input this app knows.`)
  let substrate = (single.substrate || '').trim().toLowerCase() || ''
  if (substrate && !SUBSTRATE_ORDER.includes(substrate)) {
    errors.push(`Substrate: "${substrate}" is not a kind of tracker.`)
    substrate = ''
  }
  if (!substrate && inputMethod) substrate = INPUT_METHOD_META[inputMethod]?.substrate || ''
  if (!substrate && many.column.length) substrate = 'dataset'
  if (!substrate) errors.push('No kind of tracker yet. Add a substrate: or an input: line.')

  // A measure resolves first: its figures are in the base unit at the
  // dimension's scale, whatever the unit and decimals lines say.
  let dimension = null
  if (single.measures) {
    dimension = dimensionOf(single.measures)
    if (!dimension) errors.push(`Measures: "${single.measures}" is not something this app measures. Use ${MEASURE_WORDS}.`)
    else if (substrate && substrate !== 'number') {
      errors.push(`Measures: a ${substrate} tracker doesn't measure; its columns can.`)
      dimension = null
    } else if (inputMethod && inputMethod !== 'value') {
      errors.push('Measures: only an amount (input: value) measures.')
      dimension = null
    } else if (single.connection) {
      // A connection's figures are in the source's own units.
      errors.push("Measures: a tracker that counts another app's records doesn't measure.")
      dimension = null
    }
  }
  if (single['unit pin'] && !dimension) errors.push('Unit pin: only a tracker that measures can pin a unit.')

  // Decimals resolve before any number is read: every value in a spec is real.
  const scaleRaw = single.decimals ?? single.scale
  const scale = dimension
    ? DIMENSIONS[dimension].scale
    : scaleRaw != null && isNum(scaleRaw)
      ? Math.max(0, Math.min(6, Math.floor(Number(scaleRaw))))
      : 0

  const config = {}
  if (dimension) {
    const base = DIMENSIONS[dimension].base
    if (single.unit && single.unit !== base) errors.push(`Unit: a tracker that measures ${DIMENSIONS[dimension].label.toLowerCase()} keeps its figures in ${base}, so "${single.unit}" was left out.`)
    config.unit = base
    config.dimension = dimension
    const pin = single['unit pin']
    if (pin) {
      if (isUnitOf(pin, dimension)) config.unitOverride = pin
      else errors.push(`Unit pin: "${pin}" is not a unit of ${DIMENSIONS[dimension].label.toLowerCase()}.`)
    }
  } else if (single.unit) config.unit = single.unit
  const labelRaw = (single.label ?? single.colour ?? single.color ?? '').trim().toLowerCase()
  if (labelRaw && labelRaw !== 'none' && labelRaw !== 'grey' && labelRaw !== 'gray') {
    if (LABEL_IDS.includes(labelRaw)) config.color = labelRaw
    // A colour of the writer's own (D-35), as labelOf reads one.
    else if (labelRaw.startsWith('#') && labelOf(labelRaw)) config.color = labelOf(labelRaw)
    else errors.push(`Label: "${single.label || labelRaw}" is not one of the colours.`)
  }
  if (scale) config.scale = scale

  if (single.rating) {
    const m = single.rating.match(/(-?\d+)\s*(?:-|–|to)\s*(-?\d+)/)
    if (m) config.rating = { min: parseInt(m[1], 10), max: parseInt(m[2], 10) }
    else errors.push('Rating: write it as low-high, like 1-5.')
  }

  if (single.bounds) {
    const entry = {}
    for (const part of single.bounds.split(/[·,]/)) {
      const m = part.trim().match(/^(min|max|step)\s+(-?\d+(?:\.\d+)?)$/i)
      if (m) entry[m[1].toLowerCase()] = toStored(Number(m[2]), scale)
    }
    if (Object.keys(entry).length) config.entry = entry
  }

  const presets = []
  for (const p of many.preset) {
    const m = p.match(/^(.*?)\s*=\s*(\+?)(-?\d+(?:\.\d+)?)\s*$/)
    if (!m) {
      errors.push(`Preset "${p}": write it as a name, =, then a number.`)
      continue
    }
    const preset = { value: toStored(Number(m[3]), scale) }
    if (m[1].trim()) preset.label = m[1].trim()
    if (m[2] === '+') preset.op = 'add'
    presets.push(preset)
  }
  if (presets.length) config.presets = presets

  if (many.category.length) config.categories = many.category
  if (many.choice.length) config.vocabulary = many.choice

  const fields = []
  for (const c of many.column) {
    const f = parseColumn(c, errors)
    if (!f) continue
    const key = f.key || `f${fields.length + 1}`
    let uniq = key
    let n = 2
    while (fields.some((x) => x.key === uniq)) uniq = `${key}_${n++}`
    fields.push({ ...f, key: uniq })
  }
  if (fields.length) config.fields = fields

  const rollups = []
  for (const r of many.rollup) {
    const m = r.match(/^(.*?)\s*=\s*(.+)$/)
    if (!m) {
      errors.push(`Rollup "${r}": write it as a name, =, then a sum of columns.`)
      continue
    }
    const label = m[1].trim()
    const o = { key: slug(label) || `r${rollups.length + 1}`, expr: m[2].trim() }
    if (label) o.label = label
    rollups.push(o)
  }
  if (rollups.length) config.rollups = rollups

  if (single.connection) {
    const conn = parseConnection(single.connection, errors)
    if (conn) {
      if (single.dates) conn.dateField = single.dates
      const filters = many.filter.map(parseFilter).filter(Boolean)
      if (filters.length) conn.filters = filters
      config.connection = conn
    }
  }

  // A goal bound to a dataset column reads that column's decimals.
  let gScale = scale
  const goalText = single.goal || ''
  const bound = goalText.match(/^\s*\w+\s+field\s+(\S+)/i)
  if (bound) gScale = fields.find((f) => f.key === bound[1])?.scale || 0
  else if (/^\s*\w+\s+(count|rollup)\b/i.test(goalText)) gScale = 0
  const goal = goalText ? parseGoal(goalText, gScale, errors) : null

  // No visibility line leaves it unset, so the tracker gets the account's
  // default when it is created (D-6); the legacy parser said 'unlisted'.
  let visibility
  if (single.visibility) {
    const vis = single.visibility.toLowerCase()
    if (VISIBILITIES.includes(vis)) visibility = vis
    else errors.push(`Visibility: "${single.visibility}" should be public or unlisted.`)
  }

  let engagement = ''
  if (single.engagement) {
    const eng = single.engagement.toLowerCase()
    if (ENGAGEMENTS.includes(eng)) engagement = eng
    else if (eng !== 'default') errors.push(`Engagement: "${single.engagement}" is not one of the choices.`)
  }

  const share = single.share != null ? parseShare(single.share) : null

  return {
    ok: !!substrate,
    errors,
    value: {
      name: single.name || '',
      description: single.about || single.description || '',
      substrate,
      inputMethod,
      visibility,
      engagement,
      goal,
      share,
      color: config.color || '',
      config,
    },
  }
}

/**
 * How much of a pasted spec was understood: `{ total, understood, text }`,
 * "9 of 10 lines understood", or "Nothing pasted yet".
 */
export function specVerdict(text, errors = []) {
  const lines = String(text || '')
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#'))
  const total = lines.length
  const understood = Math.max(0, total - errors.length)
  return { total, understood, text: total ? `${understood} of ${total} lines understood` : 'Nothing pasted yet' }
}

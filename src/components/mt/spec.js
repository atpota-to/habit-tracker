// MULTITRACK — SPEC TEXT. A tracker's entire configuration as a dozen readable
// lines, and the parser that reads them back. Pure: no React, no store, no
// services.
//
// Moved here from the retired GRAIN library (docs/multitrack.md §0.1: spec
// text is data logic, not looks). That copy is gone; this is the only one.
//
// Spec text is the signature move of this design. Because a tracker is only ever
// a handful of decisions, its whole configuration fits on one screen as words —
// which means it can be copied, pasted, diffed, mailed to a friend, and pasted
// into the create flow to build the same tracker again.
//
// ─────────────────────────────────────────────────────────────────────────────
// THE GRAMMAR
//
// A spec is a list of `key: value` lines, one per line. The FIRST colon splits
// the line. Keys are case-insensitive and may contain spaces. Blank lines and
// lines beginning with `#` are ignored. Order does not matter. An unknown key is
// reported in `errors` and otherwise skipped — parseSpec never throws.
//
// SINGLE-VALUE KEYS
//   name        Free text. The tracker's name.
//   about       Free text. The description.
//   substrate   number | time | list | dataset | game | project
//   input       toggle | counter | value | rating | clock | note | composer |
//               choice | form | scorecard    (each implies its substrate)
//   unit        Free text shown next to every value, e.g. `ml`.
//   label       The tape label: brick | slate | mustard | moss | plum | kraft
//               (omit it, or write `none`, for grey).
//   decimals    0–6. How many decimal places a stored integer carries (the
//               lexicon's `scale`). ALL numbers in a spec are written as real
//               values and converted with this.
//   rating      `<low>-<high>`, e.g. `1-5`.
//   bounds      Any of `min <n>`, `max <n>`, `step <n>`, separated by `·` or `,`.
//   saved in    Where the record lives: `public network`, or the space it's in
//               (atproto Spaces). READ-ONLY — a pasted spec never moves a
//               tracker into a space; see the parse note below.
//   visibility  public | unlisted
//   engagement  everyone | followers | following | mutuals | nobody | default
//   share       `off` · `every <n> logs` · `on goal` · `on record` · `on streak`
//               (append `, name only` to drop the streak/value detail)
//   connection  `<nsid> <count|unique|sum> [<field>]`
//   dates       The connection's date field, e.g. `createdAt`.
//   goal        See GOAL below.
//
// REPEATABLE KEYS — one line each; the plural form also takes a comma list
//   category / categories   A time tracker's session buckets.
//   choice   / choices      A Choice list's vocabulary.
//   column                  A dataset field:
//                             `<name> — <type> [<unit>] [(<n> dp)] [required]`
//                           <type> ∈ number|text|choice|rating|duration|toggle.
//                           A choice column may add `[a | b | c]`;
//                           a rating column may add `[1-5]`.
//                           `—`, `–`, `-` and `:` all separate name from type.
//   rollup                  `<name> = <expression>` over numeric column keys.
//   preset                  `<label> = <value>`; write `= +<value>` for a preset
//                           that ADDS to the day instead of setting it.
//   filter                  `<path> <is|is not|contains|exists|is empty> [value]`
//                           — a connection condition; all of them must pass.
//
// GOAL
//   goal: none
//   goal: streak <daily|weekly|monthly|yearly> [×<times>] [<rate>%]
//   goal: reach [<basis>] <number> [latest|sum|mean] [down] [from <n>]
//                                  [by <YYYY-MM-DD>] [per <day|week|month|<n>d>]
//                                  [overall]
//   goal: range [<basis>] <low>-<high>
//   goal: limit [<basis>] <number> [daily|weekly|monthly|yearly]
//
//   <basis> is `count`, `field <key>` or `rollup <key>` (dataset trackers).
//   A TIME goal's figures are durations — `10h`, `2h 15m`, `30m` — and read
//   back as seconds.
//   Numbers are real values; they become scaled integers via `decimals`, or via
//   the bound column's own `dp` when the goal binds to a dataset field.
//
// ─────────────────────────────────────────────────────────────────────────────
// parseSpec(text) -> { ok, value, errors[] }   — total and forgiving.
//   `value` is shaped for the create flow / a record write:
//     { name, description, substrate, inputMethod, visibility, engagement,
//       goal, share, config: { unit, scale, rating, presets, vocabulary,
//       categories, fields, rollups, entry, connection } }
//   `fields`/`rollups`/`presets`/`goal`/`connection` are LEXICON-shaped (scaled
//   integers, `#field` / `#rollup` / `#goal` objects), so they can go straight
//   onto a record. `ok` is false only when no substrate could be determined.

import { fromStored, toStored } from '../../utils/scale.js'
import { shortSpaceLabel } from '../../utils/spaceUri.js'
import { INPUT_METHOD_META, SUBSTRATE_ORDER } from '../../constants/kinds.js'
import { LABEL_IDS, labelOf } from '../../utils/labels.js'
import { hoursSpaced } from '../../utils/timeline.js'

const COLUMN_TYPES = ['number', 'text', 'choice', 'rating', 'duration', 'toggle']
const FREQUENCIES = ['daily', 'weekly', 'monthly', 'yearly']
const AGGREGATIONS = ['latest', 'sum', 'mean']
const BASES = ['value', 'count', 'field', 'rollup']
const VISIBILITIES = ['public', 'unlisted']
const ENGAGEMENTS = ['everyone', 'followers', 'following', 'mutuals', 'nobody']
const SHARE_TRIGGERS = ['cadence', 'goal', 'record', 'streak']

// `is not` before `is` — longest label first, so `is not` never matches as `is`.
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

// Real numbers read cleanly: 2, 2.5, 1250 — never 2.0000 and never 1.25e3.
const num = (n) => {
  const x = Number(n)
  if (!Number.isFinite(x)) return '0'
  return String(Math.round(x * 1e6) / 1e6)
}
const real = (stored, scale = 0) => num(fromStored(stored, scale))
const isNum = (s) => String(s).trim() !== '' && Number.isFinite(Number(s))

// ─── serialize ──────────────────────────────────────────────────────────────

function columnLine(f) {
  const bits = [`${f.label || f.key} — ${f.type || 'number'}`]
  if (f.unit) bits.push(f.unit)
  if (f.scale) bits.push(`(${f.scale} dp)`)
  if (f.type === 'rating') bits.push(`[${f.min ?? 1}-${f.max ?? 5}]`)
  if (f.type === 'choice' && (f.vocabulary || []).length) bits.push(`[${f.vocabulary.join(' | ')}]`)
  if (f.required) bits.push('required')
  return bits.join(' ')
}

function basisWords(goal) {
  if (!goal?.basis || goal.basis === 'value') return ''
  if (goal.basis === 'count') return 'count '
  return `${goal.basis} ${goal.key || ''} `.replace(/\s+/g, ' ')
}

// A #goal object → one readable line. `scale` is the tracker's (or the bound
// field's) scale, so every number in the line is a real value.
//
// A TIME track's figures are seconds (scale 0), so its target is written as a
// duration — "reach 10 h a week", never "reach 36000 sum" (§I: a reading is a
// figure with a unit). Pass the substrate to get that reading.
export function goalLine(goal, scale = 0, substrate = '') {
  if (!goal || !goal.type) return 'none'
  const b = basisWords(goal)
  // A time target is written in the artboards' duration voice — '10 h',
  // '2 h 15', '30 min' — not the compact '2h 15m'. `parseGoal` reads both.
  const num = (n) => (substrate === 'time' ? hoursSpaced(Math.max(0, Math.round(n))) : real(n, scale))
  if (goal.type === 'streak') {
    const c = goal.cadence || {}
    const bits = ['streak', c.frequency || 'daily']
    if (c.timesPerPeriod > 1) bits.push(`×${c.timesPerPeriod}`)
    if (c.rate > 0) bits.push(`${c.rate}%`)
    return bits.join(' ')
  }
  if (goal.type === 'range') return `range ${b}${num(goal.min ?? 0)}-${num(goal.max ?? 0)}`
  if (goal.type === 'limit') {
    return `limit ${b}${num(goal.targetValue ?? 0)} ${goal.cadence?.frequency || 'daily'}`.trim()
  }
  // reach
  const bits = [`reach ${b}${num(goal.targetValue ?? 0)}`.trim()]
  if (goal.aggregation) bits.push(goal.aggregation)
  if (goal.direction === 'decrease') bits.push('down')
  if (goal.startValue != null) bits.push(`from ${num(goal.startValue)}`)
  if (goal.deadline) bits.push(`by ${String(goal.deadline).slice(0, 10)}`)
  if (goal.period) bits.push(`per ${goal.period === 'rolling' ? `${goal.rollingWindowDays || 7}d` : goal.period}`)
  if (goal.scope === 'overall') bits.push('overall')
  return bits.join(' ')
}

// The scale a goal's numbers are written in: a dataset goal bound to a field
// reads that field's own `dp`, everything else the tracker's own scale.
function goalScale(v) {
  const g = v.goal
  if (g?.basis === 'field' && g.key) {
    const f = (v.fields || []).find((x) => x.key === g.key)
    return f?.scale || 0
  }
  if (g?.basis === 'count' || g?.basis === 'rollup') return 0
  return v.scale || 0
}

/**
 * serializeSpec(tracker) -> string
 *
 * The whole configuration as `key: value` lines. Accepts a store record
 * (`{ substrate, value }`), or a bare record value plus an optional
 * `{ substrate }` override.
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

  // Where the record actually lives comes off the tracker, not its value — a
  // record in a permissioned repo is otherwise indistinguishable from a public
  // one, and "unlisted" alone would understate it by a mile.
  // Only printed when it says something: the public repo is the default and
  // the only possibility for most accounts, so a "saved in: public network"
  // line on every spec would be a line of noise.
  const space = tracker?.space || null
  if (space) put('saved in', shortSpaceLabel(space) || 'a private space')
  put('visibility', v.visibility === 'public' ? 'public' : 'unlisted')
  if (v.engagement) put('engagement', v.engagement)

  const sh = v.share || {}
  if (sh.enabled) {
    const trigger = SHARE_TRIGGERS.includes(sh.trigger) ? sh.trigger : 'cadence'
    const line =
      trigger === 'cadence' ? `every ${Math.max(1, Number(sh.every) || 1)} logs` : `on ${trigger}`
    put('share', sh.includeStreak === false ? `${line}, name only` : line)
  } else if (sh.trigger || sh.every) {
    put('share', 'off')
  }

  return out.join('\n')
}

/** The same lines as `SpecList` items, for a screen that wants to render them. */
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

// ─── parse ──────────────────────────────────────────────────────────────────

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

  // `(2 dp)` / `(2dp)` comes out in one bite so the word scan can't mistake it
  // for a unit.
  let scale = 0
  const dp = rest.match(/\(\s*(\d+)\s*dp\s*\)/i)
  if (dp) {
    scale = Math.max(0, Math.min(6, parseInt(dp[1], 10)))
    rest = `${rest.slice(0, dp.index)} ${rest.slice(dp.index + dp[0].length)}`.trim()
  }

  let unit = ''
  let required = false
  let type = ''
  for (const w of rest.split(/\s+/).filter(Boolean)) {
    const low = w.toLowerCase()
    if (!type && COLUMN_TYPES.includes(low)) {
      type = low
      continue
    }
    if (low === 'required') {
      required = true
      continue
    }
    if (!unit) unit = w
  }
  if (!type) {
    type = 'number'
    if (rest) errors.push(`column "${label}": unknown type, defaulted to number`)
  }
  field.type = type
  if (required) field.required = true
  if (type === 'number' || type === 'duration') {
    if (unit) field.unit = unit
    field.scale = scale
  }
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

// `goal:` line → a #goal object (or null for "none"). Tokens are matched by
// shape, so an unrecognized word is skipped rather than failing the whole spec.
// A duration a TIME goal was written with → seconds, so goalLine's reading
// round-trips through parseSpec. BOTH voices are accepted: the artboards'
// spaced one that goalLine now writes ("10 h", "2 h 15", "30 min") and the
// compact one older specs carry ("10h", "2h 15m", "30m"). Nothing else in a
// spec writes a bare figure with an h/m/s suffix, and the negative lookahead
// keeps "8 mean" and "8 sum" from reading as minutes and seconds.
function secondsWords(text) {
  return String(text || '')
    .replace(/\b(\d+)\s*h(?:\s*(\d+)\s*(?:mins|min|m)?(?!\w))?/gi, (_, h, m) =>
      String(Number(h) * 3600 + (Number(m) || 0) * 60),
    )
    .replace(/\b(\d+)\s*(?:mins|min|m)(?!\w)/gi, (_, m) => String(Number(m) * 60))
    .replace(/\b(\d+)\s*s(?!\w)/gi, (_, x) => String(Number(x)))
}

function parseGoal(text, scale, errors) {
  const raw = secondsWords(String(text || '')).trim()
  if (!raw || /^none\b/i.test(raw) || /^open\b/i.test(raw)) return null
  const words = raw.split(/\s+/)
  const type = words.shift().toLowerCase()
  if (!['streak', 'reach', 'range', 'limit'].includes(type)) {
    errors.push(`goal: unknown type "${type}"`)
    return null
  }

  // basis first — `count`, `field <key>`, `rollup <key>`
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
      errors.push('goal: range needs a low-high pair')
      return null
    }
    return { type: 'range', ...bind, min: toStored(Number(m[1]), scale), max: toStored(Number(m[2]), scale) }
  }

  if (type === 'limit') {
    const target = words.find((w) => isNum(w))
    const freq = words.map((w) => w.toLowerCase()).find((w) => FREQUENCIES.includes(w))
    if (target == null) errors.push('goal: limit needs a number')
    return {
      type: 'limit',
      ...bind,
      targetValue: toStored(Number(target) || 0, scale),
      direction: 'decrease',
      cadence: { frequency: freq || 'daily' },
    }
  }

  // reach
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
      g.deadline = /T/.test(d) ? d : `${d}T00:00:00.000Z`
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
  if (target == null) errors.push('goal: reach needs a number')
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
    errors.push(`connection: "${collection}" doesn't look like a collection id`)
  }
  const conn = { collection, metric: 'count' }
  const raw = (words[1] || '').toLowerCase()
  if (raw === 'unique' || raw === 'distinct') conn.metric = 'distinct'
  else if (raw === 'sum') conn.metric = 'sum'
  else if (raw && raw !== 'count') errors.push(`connection: unknown metric "${words[1]}"`)
  if (words[2]) conn.field = words[2]
  return conn
}

/**
 * parseSpec(text) -> { ok, value, errors[] }
 *
 * Total and forgiving: every failure is a string in `errors`, nothing throws,
 * and whatever WAS understood still comes back in `value`. `ok` is false only
 * when no substrate could be determined — everything else is recoverable.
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
      errors.push(`skipped "${line.slice(0, 40)}" — every line is \`key: value\``)
      continue
    }
    const key = line.slice(0, at).trim().toLowerCase()
    const value = line.slice(at + 1).trim()
    if (key === 'column' || key === 'rollup' || key === 'preset' || key === 'filter') {
      many[key].push(value)
    } else if (key === 'category' || key === 'choice') {
      many[key].push(value)
    } else if (key === 'categories') {
      many.category.push(...splitList(value))
    } else if (key === 'choices' || key === 'vocabulary') {
      many.choice.push(...splitList(value))
    } else if (key === 'columns') {
      many.column.push(...splitList(value))
    } else if (
      [
        'name',
        'about',
        'description',
        'substrate',
        'input',
        'unit',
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
      ].includes(key)
    ) {
      single[key] = value
    } else if (key === 'saved in') {
      // Recognised so a copied spec round-trips without an error, and
      // deliberately inert: a spec is text anyone can paste, and honouring it
      // would let a pasted line write into a space the pasting user may not
      // even be in. Where a tracker is saved is chosen in the create flow.
    } else {
      errors.push(`unknown line "${key}"`)
    }
  }

  const inputMethod = (single.input || '').trim().toLowerCase() || null
  if (inputMethod && !INPUT_METHOD_META[inputMethod]) {
    errors.push(`unknown input "${inputMethod}"`)
  }
  let substrate = (single.substrate || '').trim().toLowerCase() || ''
  if (substrate && !SUBSTRATE_ORDER.includes(substrate)) {
    errors.push(`unknown substrate "${substrate}"`)
    substrate = ''
  }
  if (!substrate && inputMethod) substrate = INPUT_METHOD_META[inputMethod]?.substrate || ''
  if (!substrate && many.column.length) substrate = 'dataset'
  if (!substrate) errors.push('no substrate — add a `substrate:` or `input:` line')

  // Decimals resolve before any number is read: every value in a spec is real.
  const scaleRaw = single.decimals ?? single.scale
  const scale = scaleRaw != null && isNum(scaleRaw) ? Math.max(0, Math.min(6, Math.floor(Number(scaleRaw)))) : 0

  const config = {}
  if (single.unit) config.unit = single.unit
  const labelRaw = (single.label ?? single.colour ?? single.color ?? '').trim().toLowerCase()
  if (labelRaw && labelRaw !== 'none' && labelRaw !== 'grey' && labelRaw !== 'gray') {
    if (LABEL_IDS.includes(labelRaw)) config.color = labelRaw
    else errors.push(`label: unknown tape label "${single.label || labelRaw}"`)
  }
  if (scale) config.scale = scale

  if (single.rating) {
    const m = single.rating.match(/(-?\d+)\s*(?:-|–|to)\s*(-?\d+)/)
    if (m) config.rating = { min: parseInt(m[1], 10), max: parseInt(m[2], 10) }
    else errors.push('rating: expected `low-high`')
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
      errors.push(`preset "${p}": expected \`label = value\``)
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
    let key = f.key || `f${fields.length + 1}`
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
      errors.push(`rollup "${r}": expected \`name = expression\``)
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

  // A goal bound to a dataset column reads that column's decimals, not the
  // tracker's — the same rule serializeSpec writes with.
  let gScale = scale
  const goalText = single.goal || ''
  const bound = goalText.match(/^\s*\w+\s+field\s+(\S+)/i)
  if (bound) gScale = fields.find((f) => f.key === bound[1])?.scale || 0
  else if (/^\s*\w+\s+(count|rollup)\b/i.test(goalText)) gScale = 0
  const goal = goalText ? parseGoal(goalText, gScale, errors) : null

  let visibility = 'unlisted'
  if (single.visibility) {
    const vis = single.visibility.toLowerCase()
    if (VISIBILITIES.includes(vis)) visibility = vis
    else errors.push(`visibility: unknown "${single.visibility}"`)
  }

  let engagement = ''
  if (single.engagement) {
    const eng = single.engagement.toLowerCase()
    if (ENGAGEMENTS.includes(eng)) engagement = eng
    else if (eng !== 'default') errors.push(`engagement: unknown "${single.engagement}"`)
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

export default { serializeSpec, parseSpec, specItems, goalLine }

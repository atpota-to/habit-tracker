// Pure transforms from a tracker's entries into series the analytics charts
// consume. Entries are { value: { date:'YYYY-MM-DD', value:<scaled int>, ... } };
// everything here returns REAL (unscaled) numbers via utils/scale so the charts
// draw human values. Day bucketing is LOCAL, matching utils/metrics + connection.

import { fromStored } from './scale.js'

export function localKey(d) {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

// Parse a 'YYYY-MM-DD' key to a local Date at midnight.
export function parseDay(key) {
  return new Date(`${key}T00:00:00`)
}

// Collapse many-per-day records (list pages / dataset rows) into one
// count-per-day entry so the numeric pipeline below (series/buckets/
// calendarCells/stats) reads a List/Dataset as "items written per day". Values
// are real counts (scale 0). Returns the standard entry shape
// [{ value:{ date, value } }] so it drops straight into series/metrics. An
// entry whose date isn't text (another app's) has no day to count on.
export function dailyItemCounts(entries) {
  const byDate = new Map()
  for (const e of entries || []) {
    const d = e.value?.date
    if (!d || typeof d !== 'string') continue
    byDate.set(d, (byDate.get(d) || 0) + 1)
  }
  return [...byDate.entries()].sort((a, b) => a[0].localeCompare(b[0])).map(([date, n]) => ({ value: { date, value: n } }))
}

// Back-compat alias (old name) — identical behavior.
export const dailyCountEntries = dailyItemCounts

// Filter entries to the last `rangeDays` days (0/absent = all history),
// ending on `now`'s day (the real clock when absent).
export function withinRange(entries, rangeDays, now = new Date()) {
  if (!rangeDays) return entries || []
  const cutoff = new Date(now)
  cutoff.setHours(0, 0, 0, 0)
  cutoff.setDate(cutoff.getDate() - (Number(rangeDays) - 1))
  const cutoffKey = localKey(cutoff)
  return (entries || []).filter((e) => String(e.value?.date) >= cutoffKey)
}

// Time-series points (oldest→newest) of real values for each logged day.
// [{ key, date, value }]. `fill` densifies the window — see fillDays.
export function series(entries, { rangeDays = 0, scale = 0, fill = false, empty = 0, now = new Date() } = {}) {
  const pts = withinRange(entries, rangeDays, now)
    .filter((e) => e.value?.date != null)
    .map((e) => ({ key: e.value.date, date: parseDay(e.value.date), value: fromStored(Number(e.value.value) || 0, scale) }))
    .sort((a, b) => a.key.localeCompare(b.key))
  return fill ? fillDays(pts, { rangeDays, empty, now }) : pts
}

/* ==========================================================================
   DENSE WINDOWS — a chart that claims a window has to DRAW that window.

   Two logged days inside "last 30 days" are two marks and twenty-eight
   empties, not two bars each half the strip wide: the days a series misses
   are as much of its shape as the days it has.

   `empty` is what an unlogged day is worth, and it is not the same question
   for every tracker. A COUNT (glasses drunk, sessions, rows written) is a
   real zero on a day nothing happened. A MEASURE (body weight, a mood
   rating) is a GAP — you didn't step on the scale, and calling that 0 kg
   would drag the chart's floor to zero and flatten every real reading into
   one identical full-height block. Pass 0 for the first, null for the
   second.

   Synthesized points carry `empty: true`, so a caller can still tell "nothing
   logged in this range" from a logged zero — an empty range must say so
   rather than draw a flat chart of nothing.
   ========================================================================== */

const MAX_DENSE_DAYS = 1830 // ~5y of slots; an unbounded window still has to render

// Points (from `series`) → one point per day across the window. `rangeDays`
// mirrors withinRange: N days ending today, or 0 = the span the data covers.
export function fillDays(points, { rangeDays = 0, empty = 0, now = new Date() } = {}) {
  const pts = [...(points || [])].filter((p) => p?.key != null).sort((a, b) => a.key.localeCompare(b.key))
  const todayKey = localKey(now)
  const firstKey = pts.length ? pts[0].key : todayKey
  const lastKey = pts.length ? pts[pts.length - 1].key : todayKey

  // A bounded window runs to today even when the last log is a week old (that
  // trailing emptiness IS the reading), and never clips a datum past it.
  const end = parseDay(rangeDays > 0 && todayKey > lastKey ? todayKey : lastKey)
  let start = parseDay(firstKey)
  if (rangeDays > 0) {
    const cutoff = startOfDay(now)
    cutoff.setDate(cutoff.getDate() - (Number(rangeDays) - 1))
    if (cutoff < start) start = cutoff
  }
  // DST makes a day 23 or 25 hours long, so round the span rather than floor it.
  if (Math.round((end - start) / 864e5) + 1 > MAX_DENSE_DAYS) {
    start = new Date(end)
    start.setDate(start.getDate() - (MAX_DENSE_DAYS - 1))
  }

  const known = new Map()
  for (const p of pts) known.set(p.key, p)
  const out = []
  for (let d = new Date(start); d <= end; d.setDate(d.getDate() + 1)) {
    const key = localKey(d)
    out.push(known.get(key) || { key, date: new Date(d), value: empty, empty: true })
  }
  return out
}

// ---- period bucketing (bar charts) ----

function startOfDay(d) {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}
function startOfWeek(d) {
  const x = startOfDay(d)
  const diff = (x.getDay() + 6) % 7 // Monday-start
  x.setDate(x.getDate() - diff)
  return x
}
function bucketStart(d, period) {
  if (period === 'week') return startOfWeek(d)
  if (period === 'month') return new Date(d.getFullYear(), d.getMonth(), 1)
  if (period === 'year') return new Date(d.getFullYear(), 0, 1)
  return startOfDay(d)
}
export function bucketLabel(d, period) {
  if (period === 'year') return String(d.getFullYear())
  if (period === 'month') return d.toLocaleDateString(undefined, { month: 'short', year: '2-digit' })
  if (period === 'week') return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
  return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
}

function reduce(vals, aggregation) {
  if (!vals.length) return 0
  switch (aggregation) {
    case 'mean':
      return vals.reduce((s, v) => s + v, 0) / vals.length
    case 'max':
      return Math.max(...vals)
    case 'min':
      return Math.min(...vals)
    case 'last':
      return vals[vals.length - 1]
    case 'count':
      return vals.length
    default:
      return vals.reduce((s, v) => s + v, 0) // sum
  }
}

// Per-period bars: [{ key, date, value, label }], oldest→newest. `fill` densifies
// the window (a month with nothing logged is still a bar's worth of space) —
// see fillDays for what `empty` means.
export function buckets(entries, { period = 'week', aggregation = 'sum', rangeDays = 0, scale = 0, fill = false, empty = 0, now = new Date() } = {}) {
  const groups = new Map()
  for (const e of withinRange(entries, rangeDays, now)) {
    const date = e.value?.date
    if (date == null) continue
    const start = bucketStart(parseDay(date), period)
    const key = localKey(start)
    let g = groups.get(key)
    if (!g) {
      g = { date: start, values: [] }
      groups.set(key, g)
    }
    g.values.push(fromStored(Number(e.value.value) || 0, scale))
  }
  const out = [...groups.entries()]
    .map(([key, g]) => ({ key, date: g.date, value: reduce(g.values, aggregation), label: bucketLabel(g.date, period) }))
    .sort((a, b) => a.key.localeCompare(b.key))
  return fill ? fillBuckets(out, { period, rangeDays, empty, now }) : out
}

const MAX_DENSE_BUCKETS = 520 // ~10y of weeks

// One period back or forward from a bucket start.
function stepBucket(d, period, dir) {
  const x = new Date(d)
  if (period === 'week') x.setDate(x.getDate() + 7 * dir)
  else if (period === 'month') x.setMonth(x.getMonth() + dir)
  else if (period === 'year') x.setFullYear(x.getFullYear() + dir)
  else x.setDate(x.getDate() + dir)
  return x
}

// The bucketed twin of fillDays: one bar per period across the window, empty
// periods included.
export function fillBuckets(list, { period = 'week', rangeDays = 0, empty = 0, now = new Date() } = {}) {
  const bars = [...(list || [])].filter((b) => b?.key != null).sort((a, b) => a.key.localeCompare(b.key))
  const today = startOfDay(now)
  const last = bars.length ? bars[bars.length - 1].date : today
  const end = bucketStart(rangeDays > 0 && today > last ? today : last, period)
  let start = bucketStart(bars.length ? bars[0].date : end, period)
  if (rangeDays > 0) {
    const cutoff = startOfDay(now)
    cutoff.setDate(cutoff.getDate() - (Number(rangeDays) - 1))
    const cutoffStart = bucketStart(cutoff, period)
    if (cutoffStart < start) start = cutoffStart
  }

  const known = new Map()
  for (const b of bars) known.set(b.key, b)
  // Walked backwards, so an over-long window keeps its NEWEST end.
  const out = []
  for (let d = end; d >= start && out.length < MAX_DENSE_BUCKETS; d = stepBucket(d, period, -1)) {
    const key = localKey(d)
    out.push(known.get(key) || { key, date: new Date(d), value: empty, label: bucketLabel(d, period), empty: true })
  }
  return out.reverse()
}

// ---- calendar heatmap grid ----

function endOfWeek(d) {
  const x = startOfWeek(d)
  x.setDate(x.getDate() + 6)
  return x
}

// One cell per day for the last `weeks` weeks, column-major (each column a
// Mon→Sun week). value is the real logged number, or null when unlogged.
// [{ key, date, value, today, future, weekday }]
export function calendarCells(entries, { weeks = 26, scale = 0, now = new Date() } = {}) {
  const map = {}
  for (const e of entries || []) {
    if (e.value?.date != null) map[e.value.date] = fromStored(Number(e.value.value) || 0, scale)
  }
  const today = startOfDay(now)
  const end = endOfWeek(today)
  const start = new Date(end)
  start.setDate(start.getDate() - (weeks * 7 - 1))
  const todayKey = localKey(now)
  const cells = []
  for (let d = new Date(start); d <= end; d.setDate(d.getDate() + 1)) {
    const key = localKey(d)
    cells.push({
      key,
      date: new Date(d),
      value: key in map ? map[key] : null,
      today: key === todayKey,
      future: key > todayKey,
      weekday: (d.getDay() + 6) % 7, // 0 = Monday
    })
  }
  return cells
}

// Max logged value across cells/points (for intensity/axis scaling).
export function maxValue(items) {
  let m = 0
  for (const it of items || []) {
    const v = Number(it?.value)
    if (Number.isFinite(v) && v > m) m = v
  }
  return m
}

// ---- Choice distribution (List / choice input) ----

// Category tally over each entry's `choice` label. [{ label, count, pct }],
// most-frequent first; `pct` is a 0..1 fraction of all choice-bearing entries.
export function distributionByChoice(entries) {
  const counts = new Map()
  let total = 0
  for (const e of entries || []) {
    const ch = e.value?.choice
    if (ch == null || ch === '') continue
    counts.set(ch, (counts.get(ch) || 0) + 1)
    total++
  }
  return [...counts.entries()]
    .map(([label, count]) => ({ label, count, pct: total ? count / total : 0 }))
    .sort((a, b) => b.count - a.count || a.label.localeCompare(b.label))
}

// ---- Time substrate (durations) ----

// Collapse time sessions into one summed-seconds-per-day entry so the numeric
// pipeline (series/buckets/stats/goals) reads a Time tracker as "seconds
// tracked per day". Values are REAL whole seconds (scale 0). Returns the
// standard entry shape [{ value:{ date, value } }], oldest→newest. Entries
// missing a value, or whose date isn't text, are skipped.
export function dailyDurationTotals(entries) {
  const byDate = new Map()
  for (const e of entries || []) {
    const d = e.value?.date
    if (!d || typeof d !== 'string' || e.value?.value == null) continue
    byDate.set(d, (byDate.get(d) || 0) + (Number(e.value.value) || 0))
  }
  return [...byDate.entries()].sort((a, b) => a[0].localeCompare(b[0])).map(([date, v]) => ({ value: { date, value: v } }))
}

// Where-the-time-went tally over each session's `choice` bucket:
// [{ label, seconds, count, pct }], biggest share first. `label` is null for
// uncategorized sessions; `pct` is a 0..1 fraction of total seconds (0 when
// nothing is logged). `rangeDays` windows like the other analytics helpers.
export function durationByCategory(entries, { rangeDays = 0, now = new Date() } = {}) {
  const groups = new Map()
  let total = 0
  for (const e of withinRange(entries, rangeDays, now)) {
    const ch = e.value?.choice
    const label = ch == null || ch === '' ? null : ch
    const secs = Number(e.value?.value) || 0
    const g = groups.get(label) || { label, seconds: 0, count: 0 }
    g.seconds += secs
    g.count++
    total += secs
    groups.set(label, g)
  }
  return [...groups.values()]
    .map((g) => ({ ...g, pct: total ? g.seconds / total : 0 }))
    .sort((a, b) => b.seconds - a.seconds || String(a.label).localeCompare(String(b.label)))
}

// One local day's sessions, flattened for the day timeline / session list:
// [{ rkey, startedAt, endedAt, seconds, category, note, entry }] sorted by
// start. startedAt falls back to createdAt; endedAt falls back to
// startedAt + seconds (a session crossing midnight stays on startedAt's day).
export function sessionsForDay(entries, dateKey) {
  const out = []
  for (const e of entries || []) {
    if (e.value?.date !== dateKey) continue
    const seconds = Number(e.value?.value) || 0
    const startedAt = e.value?.startedAt || e.value?.createdAt || null
    let endedAt = e.value?.endedAt || null
    if (!endedAt && startedAt) {
      const t = Date.parse(startedAt)
      if (Number.isFinite(t)) endedAt = new Date(t + seconds * 1000).toISOString()
    }
    const ch = e.value?.choice
    out.push({
      rkey: e.rkey,
      startedAt,
      endedAt,
      seconds,
      category: ch == null || ch === '' ? null : ch,
      note: e.value?.note || null,
      entry: e,
    })
  }
  return out.sort((a, b) => String(a.startedAt || '').localeCompare(String(b.startedAt || '')))
}

// Detect multi-device double-stops: when the same running clock is stopped on two
// devices, each writes a completed time session sharing the singleton's EXACT
// startedAt (but a distinct rkey and its own endedAt/duration). Group completed
// time sessions by (tracker, startedAt); any group with >1 is a conflict the user
// must resolve (pick the official stop time; the others get deleted). Pure over
// the store's entriesByTracker map. Returns
// [{ trackerUri, startedAt, sessions: [{ rkey, endedAt, seconds }] }] (sessions
// oldest stop first).
export function findSessionConflicts(entriesByTracker) {
  const conflicts = []
  for (const [trackerUri, list] of Object.entries(entriesByTracker || {})) {
    const byStart = new Map()
    for (const e of list || []) {
      const v = e.value || {}
      // Time sessions only: a game match and an imported workout row (P8.6:
      // a form row, its `fields`) carry startedAt and endedAt too, and two of
      // those sharing a start (a GPX and a FIT of one run) are no double stop.
      if ((v.trackerKind && v.trackerKind !== 'time') || Array.isArray(v.fields)) continue
      // Only COMPLETED time sessions carry both startedAt and endedAt.
      if (!v.startedAt || !v.endedAt) continue
      const arr = byStart.get(v.startedAt) || []
      arr.push({ rkey: e.rkey, endedAt: v.endedAt, seconds: Number(v.value) || 0 })
      byStart.set(v.startedAt, arr)
    }
    for (const [startedAt, sessions] of byStart) {
      if (sessions.length > 1) {
        conflicts.push({
          trackerUri,
          startedAt,
          sessions: sessions.sort((a, b) => String(a.endedAt).localeCompare(String(b.endedAt))),
        })
      }
    }
  }
  return conflicts
}

// ---- Dataset field / rollup projection ----

// Project each row's value for one dataset field into the standard entry shape
// [{ value:{ date, value } }] with REAL numbers (fromStored at the field scale).
// One point per row that carries the field; rows missing it are skipped. The
// downstream metrics/goal logic runs at outputScale 0 (values already real).
export function fieldSeries(entries, fieldKey, scale = 0) {
  const out = []
  for (const e of entries || []) {
    const date = e.value?.date
    if (date == null) continue
    const fv = (e.value?.fields || []).find((f) => f?.key === fieldKey)
    if (!fv || fv.value == null) continue
    out.push({ value: { date, value: fromStored(Number(fv.value) || 0, scale) } })
  }
  return out.sort((a, b) => a.value.date.localeCompare(b.value.date))
}

// Evaluate a rollup definition ({ key, expr, ... }) per row over REAL field
// values → [{ value:{ date, value } }] (REAL, scale 0). `fieldScales` maps each
// field key to its scale so scaled ints become real before the expression runs.
export function rollupSeries(entries, rollupDef, fieldScales = {}) {
  if (!rollupDef?.expr) return []
  let ast
  try {
    ast = parseRollupExpr(rollupDef.expr, Object.keys(fieldScales))
  } catch {
    return []
  }
  const out = []
  for (const e of entries || []) {
    const date = e.value?.date
    if (date == null) continue
    const vals = {}
    for (const fv of e.value?.fields || []) {
      if (fv?.key == null || fv.value == null) continue
      vals[fv.key] = fromStored(Number(fv.value) || 0, fieldScales[fv.key] || 0)
    }
    out.push({ value: { date, value: evalRollup(ast, vals) } })
  }
  return out.sort((a, b) => a.value.date.localeCompare(b.value.date))
}

// ---- Rollup expression engine (hand-rolled, CSP-safe: no eval/new Function) ----
//
// The ONE parser/evaluator for dataset rollup expressions. Grammar is a strict
// whitelist — field-key identifiers, numeric literals, `+ - * /`, parentheses,
// and unary +/-. `RollupEditor` (C1) imports `parseRollupExpr` to validate user
// input; `rollupSeries`/`deriveGoalStatus` evaluate the resulting AST per row.

function tokenizeRollup(expr) {
  const s = String(expr || '')
  const tokens = []
  let i = 0
  const isDigit = (c) => c >= '0' && c <= '9'
  const isIdStart = (c) => /[A-Za-z_]/.test(c)
  const isIdPart = (c) => /[A-Za-z0-9_]/.test(c)
  while (i < s.length) {
    const c = s[i]
    if (c === ' ' || c === '\t' || c === '\n' || c === '\r') {
      i++
      continue
    }
    if (c === '(' || c === ')') {
      tokens.push({ t: c })
      i++
      continue
    }
    if (c === '+' || c === '-' || c === '*' || c === '/') {
      tokens.push({ t: 'op', op: c })
      i++
      continue
    }
    if (isDigit(c) || c === '.') {
      let j = i + 1
      while (j < s.length && (isDigit(s[j]) || s[j] === '.')) j++
      const num = s.slice(i, j)
      if (!/^\d*\.?\d+$/.test(num)) throw new Error(`Invalid number "${num}"`)
      tokens.push({ t: 'num', value: parseFloat(num) })
      i = j
      continue
    }
    if (isIdStart(c)) {
      let j = i + 1
      while (j < s.length && isIdPart(s[j])) j++
      tokens.push({ t: 'id', name: s.slice(i, j) })
      i = j
      continue
    }
    throw new Error(`Unexpected character "${c}"`)
  }
  return tokens
}

// Parse a rollup expression into an AST. Throws on malformed input or on an
// identifier not in `fieldKeys` (when a non-empty key list is supplied).
export function parseRollupExpr(expr, fieldKeys = []) {
  const tokens = tokenizeRollup(expr)
  let pos = 0
  const peek = () => tokens[pos]
  const eat = () => tokens[pos++]

  function parseExpr() {
    let node = parseTerm()
    while (peek() && peek().t === 'op' && (peek().op === '+' || peek().op === '-')) {
      const op = eat().op
      node = { type: 'op', op, left: node, right: parseTerm() }
    }
    return node
  }
  function parseTerm() {
    let node = parseFactor()
    while (peek() && peek().t === 'op' && (peek().op === '*' || peek().op === '/')) {
      const op = eat().op
      node = { type: 'op', op, left: node, right: parseFactor() }
    }
    return node
  }
  function parseFactor() {
    const tk = peek()
    if (!tk) throw new Error('Unexpected end of expression')
    if (tk.t === 'op' && tk.op === '-') {
      eat()
      return { type: 'neg', operand: parseFactor() }
    }
    if (tk.t === 'op' && tk.op === '+') {
      eat()
      return parseFactor()
    }
    if (tk.t === '(') {
      eat()
      const node = parseExpr()
      if (!peek() || peek().t !== ')') throw new Error('Expected ")"')
      eat()
      return node
    }
    if (tk.t === 'num') {
      eat()
      return { type: 'num', value: tk.value }
    }
    if (tk.t === 'id') {
      eat()
      if (fieldKeys && fieldKeys.length && !fieldKeys.includes(tk.name)) {
        throw new Error(`Unknown field "${tk.name}"`)
      }
      return { type: 'var', name: tk.name }
    }
    throw new Error('Unexpected token')
  }

  const ast = parseExpr()
  if (!ast) throw new Error('Empty expression')
  if (pos !== tokens.length) throw new Error('Unexpected trailing input')
  return ast
}

// Evaluate a parsed rollup AST against a { fieldKey: realNumber } map. Missing
// vars and division by zero resolve to 0 so charts never show NaN/Infinity.
export function evalRollup(ast, values = {}) {
  if (!ast) return 0
  switch (ast.type) {
    case 'num':
      return ast.value
    case 'var': {
      const v = Number(values[ast.name])
      return Number.isFinite(v) ? v : 0
    }
    case 'neg':
      return -evalRollup(ast.operand, values)
    case 'op': {
      const a = evalRollup(ast.left, values)
      const b = evalRollup(ast.right, values)
      let r
      switch (ast.op) {
        case '+':
          r = a + b
          break
        case '-':
          r = a - b
          break
        case '*':
          r = a * b
          break
        case '/':
          r = b === 0 ? 0 : a / b
          break
        default:
          r = 0
      }
      return Number.isFinite(r) ? r : 0
    }
    default:
      return 0
  }
}

// ---- Game substrate (score sessions / matches) ----
//
// A game session (a to.atpota.tracker.entry with trackerKind 'game') holds an
// ordered `rounds[]`, each `{ fields:#fieldValue[], oppFields?:#fieldValue[] }`.
// The game tracker's `scoring` ({ key, aggregation, direction }) says which
// roundField aggregates into a session total and who wins. These helpers are
// pure and return REAL numbers, mirroring the dataset field/rollup helpers.

// Pull one round's REAL value for a scoring key from a #fieldValue[] bag.
function roundFieldReal(fieldValues, key, scale = 0) {
  const fv = (fieldValues || []).find((f) => f?.key === key)
  if (!fv || fv.value == null) return null
  return fromStored(Number(fv.value) || 0, scale)
}

// Aggregate one match's rounds into a session total for `side` ('mine' | 'opp'),
// per the tracker's `scoring` rule. Rounds missing the scored field are skipped
// (except `count`, which counts rounds). Returns a REAL number, or null when the
// match has no scorable data. `scale` is the scored roundField's scale.
export function gameSessionTotal(session, scoring, { side = 'mine', scale = 0 } = {}) {
  const rounds = session?.value?.rounds || session?.rounds || []
  const key = scoring?.key
  const agg = scoring?.aggregation || 'sum'
  if (agg === 'count') return rounds.length
  if (!key) return null
  const vals = []
  for (const r of rounds) {
    const bag = side === 'opp' ? r?.oppFields : r?.fields
    const v = roundFieldReal(bag, key, scale)
    if (v != null) vals.push(v)
  }
  if (!vals.length) return null
  if (agg === 'last') return vals[vals.length - 1]
  if (agg === 'mean') return vals.reduce((a, b) => a + b, 0) / vals.length
  return vals.reduce((a, b) => a + b, 0) // sum
}

// Derive a match outcome ('win' | 'loss' | 'draw') from my vs the opponent's
// session totals and the scoring direction ('high' = higher wins). Returns null
// when it can't be derived (no scoring, solo, or missing opponent total).
export function deriveGameResult(session, scoring, { scale = 0 } = {}) {
  if (!scoring?.key) return null
  const mine = gameSessionTotal(session, scoring, { side: 'mine', scale })
  const opp = gameSessionTotal(session, scoring, { side: 'opp', scale })
  if (mine == null || opp == null) return null
  if (mine === opp) return 'draw'
  const iAmHigher = mine > opp
  const higherWins = (scoring.direction || 'high') === 'high'
  return iAmHigher === higherWins ? 'win' : 'loss'
}

// A finished match is one that has ended (endedAt) and carries a result. In-
// progress / abandoned sessions are excluded from stats and win/loss math.
export function isFinishedMatch(session) {
  const v = session?.value || session || {}
  return !!v.result || !!v.endedAt
}

// Win / loss / draw tally over finished sessions. Shaped like
// distributionByChoice: [{ label, count, pct }], ordered win→loss→draw.
export function winLossRecord(entries) {
  const order = ['win', 'loss', 'draw']
  const counts = { win: 0, loss: 0, draw: 0 }
  let total = 0
  for (const e of entries || []) {
    const r = e.value?.result
    if (r !== 'win' && r !== 'loss' && r !== 'draw') continue
    counts[r]++
    total++
  }
  return order
    .filter((k) => counts[k] > 0)
    .map((label) => ({ label, count: counts[label], pct: total ? counts[label] / total : 0 }))
}

// Group finished sessions by opponent → per-opponent { wins, losses, draws,
// games }, most-played first. Sessions with no opponent are bucketed under ''.
export function headToHead(entries) {
  const by = new Map()
  for (const e of entries || []) {
    if (!isFinishedMatch(e)) continue
    const opp = (e.value?.opponent || '').trim()
    if (!by.has(opp)) by.set(opp, { opponent: opp, wins: 0, losses: 0, draws: 0, games: 0 })
    const rec = by.get(opp)
    rec.games++
    if (e.value?.result === 'win') rec.wins++
    else if (e.value?.result === 'loss') rec.losses++
    else if (e.value?.result === 'draw') rec.draws++
  }
  return [...by.values()].sort((a, b) => b.games - a.games || a.opponent.localeCompare(b.opponent))
}

// Per-session score series ([{ value:{ date, value } }], REAL, sorted by date) of
// MY session totals — for a Sparkline and best-score stat. Uses each session's
// denormalized `value` when present, else recomputes from rounds via `scoring`.
export function sessionScoreSeries(entries, scoring, { scale = 0 } = {}) {
  const out = []
  for (const e of entries || []) {
    if (!isFinishedMatch(e)) continue
    const date = e.value?.date
    if (date == null) continue
    let total = e.value?.value != null ? fromStored(Number(e.value.value) || 0, scale) : null
    if (total == null) total = gameSessionTotal(e, scoring, { side: 'mine', scale })
    if (total == null) continue
    out.push({ value: { date, value: total } })
  }
  return out.sort((a, b) => a.value.date.localeCompare(b.value.date))
}

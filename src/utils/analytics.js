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

// Filter entries to the last `rangeDays` days (0/absent = all history).
export function withinRange(entries, rangeDays) {
  if (!rangeDays) return entries || []
  const cutoff = new Date()
  cutoff.setHours(0, 0, 0, 0)
  cutoff.setDate(cutoff.getDate() - (Number(rangeDays) - 1))
  const cutoffKey = localKey(cutoff)
  return (entries || []).filter((e) => String(e.value?.date) >= cutoffKey)
}

// Time-series points (oldest→newest) of real values for each logged day.
// [{ key, date, value }]
export function series(entries, { rangeDays = 0, scale = 0 } = {}) {
  return withinRange(entries, rangeDays)
    .filter((e) => e.value?.date != null)
    .map((e) => ({ key: e.value.date, date: parseDay(e.value.date), value: fromStored(Number(e.value.value) || 0, scale) }))
    .sort((a, b) => a.key.localeCompare(b.key))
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

// Per-period bars: [{ key, date, value, label }], oldest→newest.
export function buckets(entries, { period = 'week', aggregation = 'sum', rangeDays = 0, scale = 0 } = {}) {
  const groups = new Map()
  for (const e of withinRange(entries, rangeDays)) {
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
  return [...groups.entries()]
    .map(([key, g]) => ({ key, date: g.date, value: reduce(g.values, aggregation), label: bucketLabel(g.date, period) }))
    .sort((a, b) => a.key.localeCompare(b.key))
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
export function calendarCells(entries, { weeks = 26, scale = 0 } = {}) {
  const map = {}
  for (const e of entries || []) {
    if (e.value?.date != null) map[e.value.date] = fromStored(Number(e.value.value) || 0, scale)
  }
  const today = startOfDay(new Date())
  const end = endOfWeek(today)
  const start = new Date(end)
  start.setDate(start.getDate() - (weeks * 7 - 1))
  const todayKey = localKey(new Date())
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

// ---- unified heatmap grid (daily / weekly / monthly cells) ----

const MONTH_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
const MONTH_INITIAL = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D']
const WEEKDAY_LABELS = ['Mon', '', 'Wed', '', 'Fri', '', '']

// Zero-based week-of-year for a date (0..52), aligned to Jan 1.
function weekOfYear(d) {
  const start = new Date(d.getFullYear(), 0, 1)
  return Math.floor((startOfDay(d) - startOfDay(start)) / 86400000 / 7)
}

// Build a row/col grid of heatmap cells at the chosen granularity, sized to fit.
// Returns { granularity, cells:[{row,col,key,value,today,future}], rows, cols,
//   rowLabels:[], colTicks:[{col,label}] }.
//   daily   → 7 rows (weekday) × week columns (classic contribution calendar)
//   weekly  → rows = years, cols = week-of-year (each cell one week, aggregated)
//   monthly → rows = years, cols = 12 months (each cell one month, aggregated)
export function heatmapGrid(entries, { granularity = 'daily', rangeDays = 0, aggregation = 'sum', scale = 0 } = {}) {
  if (granularity === 'daily') {
    // Cap "all time" daily to ~1 year of columns so it stays legible; longer
    // spans are what weekly/monthly are for.
    const weeks = rangeDays ? Math.max(4, Math.ceil(rangeDays / 7)) : 53
    const cells0 = calendarCells(entries, { weeks, scale })
    const cols = Math.ceil(cells0.length / 7)
    const cells = cells0.map((c, i) => ({
      row: i % 7,
      col: Math.floor(i / 7),
      key: c.key,
      value: c.value,
      today: c.today,
      future: c.future,
    }))
    const colTicks = []
    let prev = -1
    for (let col = 0; col < cols; col++) {
      const top = cells0[col * 7]
      if (!top) continue
      const mo = top.date.getMonth()
      if (mo !== prev) {
        colTicks.push({ col, label: MONTH_SHORT[mo] })
        prev = mo
      }
    }
    return { granularity, cells, rows: 7, cols, rowLabels: WEEKDAY_LABELS, colTicks }
  }

  // weekly / monthly: aggregate into period buckets, then place on a year grid.
  const period = granularity === 'weekly' ? 'week' : 'month'
  const b = buckets(entries, { period, aggregation, rangeDays, scale })
  const years = [...new Set(b.map((x) => x.date.getFullYear()))].sort((a, z) => a - z)
  const rowOf = new Map(years.map((y, i) => [y, i]))
  const cols = granularity === 'monthly' ? 12 : 53
  const colOf = (d) => (granularity === 'monthly' ? d.getMonth() : weekOfYear(d))
  const now = new Date()
  const todayKey = localKey(granularity === 'monthly' ? new Date(now.getFullYear(), now.getMonth(), 1) : startOfWeek(now))
  const cells = b.map((x) => ({
    row: rowOf.get(x.date.getFullYear()),
    col: colOf(x.date),
    key: x.key,
    value: x.value,
    today: x.key === todayKey,
    future: false,
  }))
  const rowLabels = years.map((y) => `’${String(y).slice(2)}`)
  const colTicks =
    granularity === 'monthly'
      ? MONTH_INITIAL.map((label, col) => ({ col, label }))
      : MONTH_SHORT.map((label, m) => ({ col: weekOfYear(new Date(2001, m, 1)), label }))
  return { granularity, cells, rows: years.length || 1, cols, rowLabels, colTicks }
}

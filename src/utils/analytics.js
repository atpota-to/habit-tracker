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

// Collapse many-per-day records (logbook pages) into one count-per-day entry so
// the numeric pipeline below (series/buckets/calendarCells/stats) reads a
// logbook as "entries written per day". Values are real counts (scale 0).
export function dailyCountEntries(entries) {
  const byDate = new Map()
  for (const e of entries || []) {
    const d = e.value?.date
    if (!d) continue
    byDate.set(d, (byDate.get(d) || 0) + 1)
  }
  return [...byDate.entries()].sort((a, b) => a[0].localeCompare(b[0])).map(([date, n]) => ({ value: { date, value: n } }))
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

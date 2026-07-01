// Pure metric helpers derived from a tracker's entries. Entries are
// { value: { date:'YYYY-MM-DD', value:<scaled int>, ... } }.

function localKey(d) {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

export function valuesByDate(entries) {
  const map = {}
  for (const e of entries || []) {
    if (e.value?.date != null) map[e.value.date] = e.value.value
  }
  return map
}

// ---- schedule-aware periods (habit cadence: daily/weekly/monthly/yearly) ----

// The cadence a habit is measured in; defaults to daily for legacy records.
export function habitPeriod(tracker) {
  return tracker?.value?.schedule?.type || 'daily'
}

export const PERIOD_LABEL = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }
export const PERIOD_THIS = { daily: 'today', weekly: 'this week', monthly: 'this month', yearly: 'this year' }

// First local day of the period containing `d`, as a Date.
function periodStart(d, period) {
  const x = startOfDay(d)
  if (period === 'weekly') return startOfWeek(x)
  if (period === 'monthly') return new Date(x.getFullYear(), x.getMonth(), 1)
  if (period === 'yearly') return new Date(x.getFullYear(), 0, 1)
  return x
}
// A stable key identifying a period (its start date, YYYY-MM-DD).
function periodKey(d, period) {
  return localKey(periodStart(d, period))
}
// Start of the period immediately before the one containing `d`.
function prevPeriodStart(d, period) {
  const s = periodStart(d, period)
  if (period === 'weekly') s.setDate(s.getDate() - 7)
  else if (period === 'monthly') s.setMonth(s.getMonth() - 1)
  else if (period === 'yearly') s.setFullYear(s.getFullYear() - 1)
  else s.setDate(s.getDate() - 1)
  return s
}

// Roll a habit's daily entries up into per-period states. A period is 'hit' if
// any day in it was a success (value 1), else 'miss' if any day was an explicit
// miss (value 0), else absent (unlogged). A hit always wins over a miss.
export function statesByPeriod(entries, period = 'daily') {
  const map = {}
  for (const e of entries || []) {
    const date = e.value?.date
    if (date == null) continue
    const k = periodKey(new Date(`${date}T00:00:00`), period)
    if (e.value.value === 1) map[k] = 'hit'
    else if (e.value.value === 0 && map[k] !== 'hit') map[k] = 'miss'
  }
  return map
}

// Habit: streak = consecutive successful periods ending at the current period
// (or the previous one if the current period isn't logged yet, so an un-acted
// period doesn't break it). An explicit miss in the current period breaks it.
// `period` is the habit's cadence (daily/weekly/monthly/yearly).
export function habitStreak(entries, period = 'daily') {
  const map = statesByPeriod(entries, period)
  let d = new Date()
  let key = periodKey(d, period)
  if (map[key] === undefined) {
    d = prevPeriodStart(d, period)
    key = periodKey(d, period)
  }
  let streak = 0
  while (map[key] === 'hit') {
    streak++
    d = prevPeriodStart(d, period)
    key = periodKey(d, period)
  }
  return streak
}

// Number of successful periods (for daily, this is days done).
export function successCount(entries, period = 'daily') {
  const map = statesByPeriod(entries, period)
  let n = 0
  for (const k in map) if (map[k] === 'hit') n++
  return n
}

// How many periods carry any entry (hit or miss) — the denominator for a rate.
export function loggedPeriodCount(entries, period = 'daily') {
  return Object.keys(statesByPeriod(entries, period)).length
}

// Last n periods (oldest→newest), each { key, state:'hit'|'miss'|'none', current }.
export function lastNPeriods(entries, period = 'daily', n = 7) {
  const map = statesByPeriod(entries, period)
  const keys = []
  let d = periodStart(new Date(), period)
  for (let i = 0; i < n; i++) {
    keys.push(localKey(d))
    d = prevPeriodStart(d, period)
  }
  keys.reverse()
  return keys.map((key, i) => ({ key, state: map[key] || 'none', current: i === n - 1 }))
}

// Last n days (oldest→newest), each { date, state:'hit'|'miss'|'none', today }.
export function lastNDays(entries, n = 7) {
  const map = valuesByDate(entries)
  const out = []
  for (let i = n - 1; i >= 0; i--) {
    const dd = new Date()
    dd.setDate(dd.getDate() - i)
    const k = localKey(dd)
    const v = map[k]
    out.push({ date: k, state: v === 1 ? 'hit' : v === 0 ? 'miss' : 'none', today: i === 0 })
  }
  return out
}

// Heatmap cells for the last `weeks` weeks (column-major 7-row grid).
export function heatmapDays(entries, weeks = 14) {
  return lastNDays(entries, weeks * 7)
}

// State of the current period ('hit' | 'miss' | 'none'). For daily habits this
// is just today; for weekly/monthly/yearly it reflects the whole period.
export function todayState(entries, period = 'daily') {
  return statesByPeriod(entries, period)[periodKey(new Date(), period)] || 'none'
}

// Target current value (scaled int): latest entry, or sum, else startValue.
export function targetCurrentScaled(entries, aggregation, startValueScaled = 0) {
  const vals = (entries || []).map((e) => e.value?.value || 0)
  if (aggregation === 'sum') return vals.reduce((s, v) => s + v, 0)
  return vals.length ? vals[vals.length - 1] : startValueScaled
}

export function meanScaled(entries) {
  const vals = (entries || []).map((e) => e.value?.value || 0)
  return vals.length ? vals.reduce((s, v) => s + v, 0) / vals.length : 0
}

// Last n numeric values (scaled) for a sparkline, oldest→newest.
export function recentValues(entries, n = 14) {
  return (entries || []).slice(-n).map((e) => e.value?.value || 0)
}

// Today's logged value (scaled), or undefined if not logged.
export function todayValueScaled(entries) {
  return valuesByDate(entries)[localKey(new Date())]
}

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

// Entries within the current period window (for average scope='current').
export function entriesInScope(entries, { period, scope, rollingWindowDays } = {}) {
  if (scope !== 'current') return entries || []
  const now = new Date()
  let start
  if (period === 'day') start = startOfDay(now)
  else if (period === 'week') start = startOfWeek(now)
  else if (period === 'month') start = new Date(now.getFullYear(), now.getMonth(), 1)
  else if (period === 'rolling') {
    start = startOfDay(now)
    start.setDate(start.getDate() - (Number(rollingWindowDays) || 7) + 1)
  } else return entries || []
  const startKey = localKey(start)
  return (entries || []).filter((e) => String(e.value?.date) >= startKey)
}

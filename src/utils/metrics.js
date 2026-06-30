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

// Habit: success = value 1. Streak = consecutive success days ending today (or
// yesterday if today isn't logged yet, so an unlogged "today" doesn't break it).
export function habitStreak(entries) {
  const map = valuesByDate(entries)
  const d = new Date()
  let key = localKey(d)
  if (map[key] === undefined) {
    d.setDate(d.getDate() - 1)
    key = localKey(d)
  }
  let streak = 0
  while (map[key] === 1) {
    streak++
    d.setDate(d.getDate() - 1)
    key = localKey(d)
  }
  return streak
}

export function successCount(entries) {
  return (entries || []).filter((e) => e.value?.value === 1).length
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

export function todayState(entries) {
  const map = valuesByDate(entries)
  const k = localKey(new Date())
  return map[k] === 1 ? 'hit' : map[k] === 0 ? 'miss' : 'none'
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

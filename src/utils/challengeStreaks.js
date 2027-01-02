// A challenge won on days (D-67): everyone logs each day, and what counts is
// the longest run of days, weeks or months without a miss, or how many weeks
// or months had enough days. Pure; but for what wins (`streakWords`), the
// words are utils/groups.js'.
//
//   streakRule(v)                     → { by: 'run' | 'periods', freq, need } | null
//   streakWords(v)                    → "Longest streak", "Most 3-day weeks"
//   doneDays(v, entries)              → Set of day keys
//   streakStanding(v, days, now)      → what one person has, and their week now
//   streakStatus(v, days, now)        → the same in deriveGoalStatus's shape
//   runningFigures(v, days, list)     → the figure at the end of each day of `list`
//   periodColumns(v, { now, max })    → the weeks (or months) of the window
//
// THE RULES, which sql/039 repeats for the public board
// (scripts/check-challenge-board.mjs holds the two together):
//   - a day is done when something is logged on it: a No, a 0, is not, and a
//     day logged twice is one day;
//   - a period is the goal's cadence: a day, a week from Monday, a calendar
//     month, a year. It counts once `need` of its days inside the
//     challenge's dates are done;
//   - 'run' is the most periods in a row that count, anywhere inside the
//     dates, so it never drops back; 'periods' is how many count, in a row or
//     not. A challenge that says neither is a run, as every one from before
//     the field was promised to be ("The longest run of days wins.").

const DAY_MS = 86400000
const FREQS = ['daily', 'weekly', 'monthly', 'yearly']
/** The most days a period can ask for: a month's is what every month has. */
export const NEED_MAX = { daily: 1, weekly: 7, monthly: 28, yearly: 365 }

const DAY_RE = /^(\d{4})-(\d{2})-(\d{2})/
const keyOf = (iso) => DAY_RE.exec(String(iso || ''))?.[0] || ''
const two = (n) => String(n).padStart(2, '0')

// A day key as whole days since 1970-01-01, and back. Civil days, no zone.
const dayNumber = (key) => {
  const m = DAY_RE.exec(key)
  return m ? Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3])) / DAY_MS : NaN
}
const keyAt = (n) => new Date(n * DAY_MS).toISOString().slice(0, 10)
const todayKey = (now) => `${now.getFullYear()}-${two(now.getMonth() + 1)}-${two(now.getDate())}`

// Which period a day is in, counted so that the next one is always one more.
// 1970-01-05 was a Monday.
function periodOf(key, freq) {
  const n = dayNumber(key)
  if (freq === 'weekly') return Math.floor((n - 4) / 7)
  if (freq === 'monthly') return Number(key.slice(0, 4)) * 12 + Number(key.slice(5, 7)) - 1
  if (freq === 'yearly') return Number(key.slice(0, 4))
  return n
}

// A period's first and last day.
function spanOf(index, freq) {
  if (freq === 'weekly') return [keyAt(index * 7 + 4), keyAt(index * 7 + 10)]
  if (freq === 'monthly') {
    const year = Math.floor(index / 12)
    return [keyAt(Date.UTC(year, index % 12, 1) / DAY_MS), keyAt(Date.UTC(year, (index % 12) + 1, 0) / DAY_MS)]
  }
  if (freq === 'yearly') return [`${index}-01-01`, `${index}-12-31`]
  return [keyAt(index), keyAt(index)]
}

/** How a challenge won on days is scored, or null for one that isn't. */
export function streakRule(v) {
  const g = v?.goal
  if (g?.type !== 'streak') return null
  const freq = FREQS.includes(g.cadence?.frequency) ? g.cadence.frequency : 'daily'
  const times = typeof g.cadence?.timesPerPeriod === 'number' ? Math.trunc(g.cadence.timesPerPeriod) || 1 : 1
  return { by: v.winBy === 'periods' ? 'periods' : 'run', freq, need: Math.max(1, Math.min(NEED_MAX[freq], times)) }
}

/** A period in a word. */
export const PERIOD = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

/** What wins: "Longest streak", "Longest run of 3-day weeks", "Most full weeks"; '' for one that isn't won on days. */
export function streakWords(v) {
  const rule = streakRule(v)
  if (!rule) return ''
  const { by, freq, need } = rule
  const many = `${PERIOD[freq]}s`
  const name = need === 1 ? many : freq === 'weekly' && need === NEED_MAX.weekly ? `full ${many}` : `${need}-day ${many}`
  if (by === 'periods') return `Most ${name}`
  return freq === 'daily' ? 'Longest streak' : `Longest run of ${name}`
}

/** The days inside the challenge's dates that someone did it: entries as the store keeps them, or `{ date, value }`. */
export function doneDays(v, entries) {
  const start = keyOf(v?.startDate) || '0000-00-00'
  const end = keyOf(v?.endDate) || '9999-12-31'
  const days = new Set()
  for (const e of entries || []) {
    const at = e?.value && typeof e.value === 'object' ? e.value : e
    const day = keyOf(at?.date)
    if (!day || day < start || day > end) continue
    // A No is an entry too. A form's row and a note have no figure to be 0.
    if (at.value != null && !(Number(at.value) > 0)) continue
    days.add(day)
  }
  return days
}

// Adds one day at a time (oldest first) and says the figure so far.
function tally(rule) {
  const counts = new Map()
  const runTo = new Map()
  let met = 0
  let run = 0
  return {
    add(day) {
      const p = periodOf(day, rule.freq)
      const n = (counts.get(p) || 0) + 1
      counts.set(p, n)
      if (n !== rule.need) return
      met += 1
      const long = (runTo.get(p - 1) || 0) + 1
      runTo.set(p, long)
      if (long > run) run = long
    },
    figure: () => (rule.by === 'periods' ? met : run),
    counts,
    runTo,
  }
}

/**
 * What one person has: `{ rule, value, going, now, total }`.
 *   value  the longest run, or the periods that count
 *   going  the run still alive today (0 when it has been broken); today or
 *          this week not being done yet doesn't break it. null once it is over
 *   now    while it runs: `{ done, need, met, left }`, this period's days done
 *          and how many more could be (`left`, today included while it isn't
 *          done); else null
 *   total  the periods in the dates that can count at all (a first week of two
 *          days can't hold three); null where the dates don't say
 */
export function streakStanding(v, days, now = new Date()) {
  const rule = streakRule(v)
  if (!rule) return null
  const t = tally(rule)
  for (const d of [...(days || [])].sort()) t.add(d)
  const today = todayKey(now)
  const start = keyOf(v.startDate)
  const end = keyOf(v.endDate)
  const active = (!start || today >= start) && (!end || today <= end)
  let going = null
  let current = null
  if (active) {
    const p = periodOf(today, rule.freq)
    going = t.runTo.get(p) || t.runTo.get(p - 1) || 0
    const done = t.counts.get(p) || 0
    const last = spanOf(p, rule.freq)[1]
    const until = end && end < last ? end : last
    const left = dayNumber(until) - dayNumber(today) + (days?.has?.(today) ? 0 : 1)
    current = { done, need: rule.need, met: done >= rule.need, left }
  }
  return { rule, value: t.figure(), going, now: current, total: start && end ? windowPeriods(v, rule).count : null }
}

/**
 * That in utils/goals.js#deriveGoalStatus's shape, as every reader of a
 * standing takes it: `current` the figure, `progress` how much of what there
 * is to have, `met` whether this period is done (null once it isn't running),
 * and `streak` the standing above.
 */
export function streakStatus(v, days, now = new Date()) {
  const s = streakStanding(v, days, now)
  if (!s) return null
  return {
    type: 'streak',
    met: s.now ? s.now.met : null,
    progress: s.total ? Math.min(1, s.value / s.total) : s.value > 0 ? 1 : 0,
    current: s.value,
    target: null,
    min: null,
    max: null,
    unit: '',
    direction: null,
    label: '',
    indeterminate: false,
    streak: s,
  }
}

/** The figure at the end of each of `list`'s days (day keys, oldest first), for a challenge's lines. */
export function runningFigures(v, days, list) {
  const t = tally(streakRule(v))
  return list.map((d) => {
    if (days?.has?.(d)) t.add(d)
    return t.figure()
  })
}

// The window's periods that hold enough days to count: `{ first, count, span }`,
// `span(p)` a period's days inside the dates. Only the first and the last can be
// cut short (`need` is never more than a whole one holds), so they are counted
// and never listed: someone else's dates may run to the year 9999, and a year
// being typed passes through 0002.
function windowPeriods(v, rule) {
  const start = keyOf(v?.startDate)
  const end = keyOf(v?.endDate)
  const none = { first: 0, count: 0, span: null }
  if (!start || !end || end < start || Number.isNaN(dayNumber(start)) || Number.isNaN(dayNumber(end))) return none
  const span = (p) => {
    const [a, b] = spanOf(p, rule.freq)
    return [a < start ? start : a, b > end ? end : b]
  }
  const holds = (p) => {
    const [from, to] = span(p)
    return dayNumber(to) - dayNumber(from) + 1 >= rule.need
  }
  let first = periodOf(start, rule.freq)
  let last = periodOf(end, rule.freq)
  if (!holds(first)) first += 1
  if (last >= first && !holds(last)) last -= 1
  return last < first ? none : { first, count: last - first + 1, span }
}

/** How many periods of a window can count: 0 when its dates are too short for even one. */
export const periodsIn = (v) => {
  const rule = streakRule(v)
  return rule ? windowPeriods(v, rule).count : 0
}

/**
 * The window's periods for a grid, at most `max`: the ones up to now where
 * there are more, so the one running is always there. `[{ n, from, to, state }]`,
 * `n` which of them it is (from 1), `state` 'past' | 'now' | 'ahead'.
 */
export function periodColumns(v, { now = new Date(), max = 8 } = {}) {
  const rule = streakRule(v)
  if (!rule) return []
  const today = todayKey(now)
  const { first, count, span } = windowPeriods(v, rule)
  if (!count) return []
  // How many have begun: the one today is in, and every one before it.
  const begun = span(first)[0] > today ? 0 : Math.max(0, Math.min(count, periodOf(today, rule.freq) - first + 1))
  const skip = count <= max ? 0 : Math.max(0, begun - max)
  return Array.from({ length: Math.min(count, max) }, (_, i) => {
    const [from, to] = span(first + skip + i)
    return { n: skip + i + 1, from, to, state: to < today ? 'past' : from > today ? 'ahead' : 'now' }
  })
}

/** How many of someone's days are in a period's `from` to `to`. */
export function daysWithin(days, { from, to }) {
  let n = 0
  for (const d of days || []) if (d >= from && d <= to) n += 1
  return n
}

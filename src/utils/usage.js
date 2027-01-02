// How much the app is used, for its admins (pure; plan P45, D-71; spec §6
// "Admin"). The server counts (sql/040, backend/api/admin/usage.js); this file
// says what its answer reads as and every word of the page: the tiles of
// Settings' Admin page, one measure's own page, and who logged the most.
//
//   readUsage(answer)              the server's answer, checked, or null
//   usagePeriod(word)              'day' | 'week' | 'month', from an address
//   usageSeries(usage, id, by, n)  a measure's last n periods, oldest first
//   usageTiles(usage, by)          the tiles: a figure, the one before, its bars
//   usageHead(usage, id, by)       one measure's page: its head
//   usageTrend(usage, id, by)      its chart, in the shape tracker/Trends.jsx draws
//   topPeople(usage, by)           who logged the most in the period
//   totalsLine, usageFoot          the lines under it all
//
// Each measure is drawn as a tracker is: an emoji, a colour, a figure and its
// bars. None of them is a record, and nothing here is kept on the device.
//
// A period nothing was counted in is a zero only where it could have been
// counted: opens began to be counted on `counted` and everything else on
// `first`, so an earlier period is "Not counted then", never none. Days are the
// server's (`today`, in `timeZone`), not this device's.
import { formatNum } from './format.js'
import { dayKey, parseDayKey } from './dates.js'
import { niceTicks, tickWords, whenWords } from './trend.js'

const measure = (id, emoji, color, title, one, many, about, more = {}) => Object.freeze({ id, emoji, color, title, one, many, about, ...more })

/**
 * What is counted, in the order the tiles go. `people` counts accounts, each
 * once in a period, so its periods never add up to a longer one.
 */
export const USAGE_MEASURES = Object.freeze([
  measure('opened', '👋', 'brick', 'Active people', 'person', 'people', 'Accounts that opened the app. Each is counted once in a day, a week or a month.', { people: true }),
  measure('logging', '✍️', 'mustard', 'People logging', 'person', 'people', 'Accounts that logged something by hand. Logs in a private space aren’t counted.', { people: true }),
  measure('logs', '📝', 'moss', 'Logs', 'log', 'logs', 'Logs made by hand. Those in a private space aren’t counted.'),
  measure('auto', '🔄', 'slate', 'Automatic logs', 'log', 'logs', 'Logs filled in by a connected app, Apple Health or a file. Past history brought in isn’t counted.'),
  measure('people', '🌱', 'plum', 'New people', 'person', 'people', 'Accounts that signed in for the first time. One that deletes its data is no longer counted.'),
  measure('trackers', '📋', 'kraft', 'New trackers', 'tracker', 'trackers', 'Trackers made. Those in a private space, and those deleted since, aren’t counted.'),
  measure('social', '💬', 'slate', 'Interactions', 'interaction', 'interactions', 'Follows, likes and replies made here, not on Bluesky.'),
  measure('challenges', '🏁', 'brick', 'Challenges', 'made or joined', 'made or joined', 'Challenges made, and every time someone joined one. Those in a private space aren’t counted.', { bare: true }),
])
const BY_ID = Object.fromEntries(USAGE_MEASURES.map((m) => [m.id, m]))
export const usageMeasure = (id) => (Object.hasOwn(BY_ID, id) ? BY_ID[id] : null)

/**
 * The periods: how many a tile's bars and the page's chart go back, and their
 * words. A chart is no longer than the tile's while there is less than that to show.
 */
const PERIODS = Object.freeze({
  day: Object.freeze({ label: 'Day', now: 'Today', said: 'today', before: 'yesterday', one: 'day', tile: 7, chart: 28, scope: 'The last 4 weeks' }),
  week: Object.freeze({ label: 'Week', now: 'This week', said: 'this week', before: 'last week', one: 'week', tile: 8, chart: 13, scope: 'The last 3 months' }),
  month: Object.freeze({ label: 'Month', now: 'This month', said: 'this month', before: 'last month', one: 'month', tile: 6, chart: 12, scope: 'The last year' }),
})
export const USAGE_PERIODS = Object.freeze(Object.entries(PERIODS).map(([value, p]) => Object.freeze({ value, label: p.label })))
export const usagePeriod = (word) => (typeof word === 'string' && Object.hasOwn(PERIODS, word) ? word : 'week')
export const periodNow = (by) => PERIODS[usagePeriod(by)].now

/* ==========================================================================
   The server's answer
   ========================================================================== */

const DAY = /^\d{4}-\d{2}-\d{2}$/
const isDay = (v) => typeof v === 'string' && DAY.test(v)
const count = (v) => (Number.isFinite(v) && v >= 0 ? Math.floor(v) : 0)

/** `{ timeZone, today, first, counted, totals, day, week, month, top }`, or null for anything else: never an empty one. */
export function readUsage(data) {
  const u = data?.success === true ? data.usage : null
  if (!u || typeof u !== 'object' || !isDay(u.today) || !isDay(u.first)) return null
  const out = {
    timeZone: typeof u.timeZone === 'string' && u.timeZone ? u.timeZone : 'UTC',
    today: u.today,
    first: u.first,
    counted: isDay(u.counted) ? u.counted : null,
    totals: { people: count(u.totals?.people), trackers: count(u.totals?.trackers), logs: count(u.totals?.logs) },
    top: {},
  }
  for (const by of Object.keys(PERIODS)) {
    if (!Array.isArray(u[by])) return null
    out[by] = new Map()
    for (const r of u[by]) {
      if (!isDay(r?.d)) continue
      const row = {}
      for (const m of USAGE_MEASURES) row[m.id] = count(r[m.id])
      if (!Number.isFinite(r.opened)) row.opened = null
      out[by].set(r.d, row)
    }
    out.top[by] = (Array.isArray(u.top?.[by]) ? u.top[by] : [])
      .filter((p) => typeof p?.did === 'string' && p.did.startsWith('did:'))
      .map((p) => ({ did: p.did, logs: count(p.logs), trackers: count(p.trackers) }))
  }
  return out
}

/* ==========================================================================
   Periods
   ========================================================================== */

// The start of the period `back` before the one `today` is in, and its last day.
function spanOf(today, by, back) {
  const d = parseDayKey(today)
  if (by === 'month') return [new Date(d.getFullYear(), d.getMonth() - back, 1), new Date(d.getFullYear(), d.getMonth() - back + 1, 0)]
  const from = by === 'week' ? d.getDate() - ((d.getDay() + 6) % 7) - 7 * back : d.getDate() - back
  return [new Date(d.getFullYear(), d.getMonth(), from), new Date(d.getFullYear(), d.getMonth(), from + (by === 'week' ? 6 : 0))]
}

/**
 * A measure's last `n` periods, oldest first, the last the one today is in:
 * `{ key, start, bucket, value, now }`. `value` is null where the period ended
 * before the measure began to be counted.
 */
export function usageSeries(usage, id, by, n) {
  const since = id === 'opened' ? usage.counted : usage.first
  const out = []
  for (let back = n - 1; back >= 0; back -= 1) {
    const [start, end] = spanOf(usage.today, by, back)
    const key = dayKey(start)
    const value = usage[by].get(key)?.[id] ?? null
    out.push({ key, start, bucket: by, value: value ?? (since && dayKey(end) >= since ? 0 : null), now: back === 0 })
  }
  return out
}

const counted = (n, one, many) => `${formatNum(n)} ${n === 1 ? one : many}`
const figure = (m, n) => counted(n, m.one, m.many)
const todayOf = (usage) => parseDayKey(usage.today)
const shortDay = (key, usage) => {
  const d = parseDayKey(key)
  return `${d.getDate()} ${whenWords({ start: d, bucket: 'month' }, d).slice(0, 3)}${d.getFullYear() === todayOf(usage).getFullYear() ? '' : ` ${d.getFullYear()}`}`
}

// What stands beside the figure: the period before, or since when it has been counted.
function beforeWords(usage, id, by, series) {
  const prev = series[series.length - 2]?.value
  if (prev != null) return `${formatNum(prev)} ${PERIODS[by].before}`
  if (id !== 'opened') return ''
  return usage.counted ? `Counted since ${shortDay(usage.counted, usage)}` : 'Not counted yet'
}

// A picked bar from before the measure began to be counted.
const UNCOUNTED = 'Not counted then'

/* ==========================================================================
   The tiles
   ========================================================================== */

/**
 * The tiles, one a measure: `{ id, title, emoji, color, value, note, label,
 * chart }`. `label` names the tile's link whole, and `chart` is ui/charts'
 * MiniBars' props, `chart.label` its text alternative.
 */
export function usageTiles(usage, by) {
  const p = PERIODS[by]
  const now = todayOf(usage)
  return USAGE_MEASURES.map((m) => {
    const series = usageSeries(usage, m.id, by, p.tile)
    const last = series[series.length - 1].value
    const note = beforeWords(usage, m.id, by, series)
    return {
      id: m.id,
      title: m.title,
      emoji: m.emoji,
      color: m.color,
      value: last == null ? '–' : formatNum(last),
      note,
      label: [m.title, last == null ? '' : `${formatNum(last)} ${p.said}`, note].filter(Boolean).join(', '),
      chart: {
        values: series.map((x) => x.value),
        labels: by === 'week' ? undefined : series.map((x) => (by === 'day' ? 'SMTWTFS'[x.start.getDay()] : whenWords(x, x.start)[0])),
        todayIndex: series.length - 1,
        label: `${m.title} by ${p.one}. ${series.map((x) => `${whenWords(x, now)}: ${x.value == null ? 'not counted then' : formatNum(x.value)}`).join(', ')}.`,
      },
    }
  })
}

/* ==========================================================================
   One measure
   ========================================================================== */

/** The head of a measure's page: `{ label, value, unit, note }`. */
export function usageHead(usage, id, by) {
  const m = usageMeasure(id)
  const series = usageSeries(usage, id, by, 2)
  const last = series[1].value
  const note = beforeWords(usage, id, by, series)
  return { label: PERIODS[by].now, value: last == null ? '–' : formatNum(last), unit: last == null ? '' : last === 1 ? m.one : m.many, note: note ? `${note}.` : '' }
}

// A round figure for an average: a decimal only while it is small enough to matter.
const mean = (n) => formatNum(n < 10 ? Math.round(n * 10) / 10 : Math.round(n))

/**
 * A measure's chart in the shape tracker/Trends.jsx#TrendsSection draws: bars
 * by day, week or month, the three figures over them (the total where periods
 * add up, the average of the periods that are over, the highest) and the
 * picked bar's words.
 */
export function usageTrend(usage, id, by) {
  const m = usageMeasure(id)
  const p = PERIODS[by]
  const now = todayOf(usage)
  const since = id === 'opened' ? usage.counted : usage.first
  const all = usageSeries(usage, id, by, p.chart)
  const from = all.findIndex((x) => x.value != null)
  const series = all.slice(from < 0 ? -p.tile : Math.min(from, p.chart - p.tile))
  const points = series.map((x, i) => ({
    key: x.key,
    value: x.value,
    text: x.value == null ? UNCOUNTED : figure(m, x.value),
    when: whenWords(x, now),
    note: x.now ? 'so far' : '',
    said: '',
    tick: tickWords(x, i, series),
    now: x.now,
    before: x.value == null,
    empty: !x.value,
  }))
  const known = series.filter((x) => x.value != null)
  const over = known.filter((x) => !x.now)
  const total = known.reduce((n, x) => n + x.value, 0)
  const best = known.reduce((a, x) => (x.value > (a?.value ?? 0) ? x : a), null)
  const unitOf = (n) => (m.bare ? '' : n === 1 ? m.one : m.many)
  const stats = []
  // With this period alone there is nothing the head doesn't say.
  if (!m.people && over.length) stats.push({ label: all[0].value == null ? `Since ${shortDay(since, usage)}` : p.scope, value: formatNum(total), unit: unitOf(total) })
  if (over.length) {
    const avg = over.reduce((n, x) => n + x.value, 0) / over.length
    stats.push({ label: `Average ${p.one}`, value: mean(avg), unit: unitOf(Number(mean(avg))) })
  }
  if (best && over.length) stats.push({ label: `Highest, ${whenWords(best, now).replace(/^Week/, 'week')}`, value: formatNum(best.value), unit: unitOf(best.value) })
  const t = niceTicks(0, best ? best.value : 1, { count: 4, integer: true })
  return {
    range: by,
    ranges: USAGE_PERIODS,
    kind: 'bars',
    mode: 'sum',
    bucket: by,
    points,
    axis: { min: 0, max: t.max, ticks: t.ticks.map((x) => ({ value: x, label: formatNum(x) })) },
    reference: null,
    stats,
    pick: points.length - 1,
    unit: m.many,
    label: `${m.title} by ${p.one}`,
    empty: !total,
  }
}

/* ==========================================================================
   Who logged the most, and the lines under it all
   ========================================================================== */

/** Rows first shown, before Show all. */
export const TOP_SHOWN = 5

/** Who logged the most by hand in the period today is in: `[{ did, logs, trackers, value, sub }]`. */
export const topPeople = (usage, by) =>
  usage.top[by].map((p) => ({ ...p, value: counted(p.logs, 'log', 'logs'), sub: counted(p.trackers, 'tracker', 'trackers') }))

export const topTitle = (by) => `Most logs ${PERIODS[by].said}`
export const topEmpty = (by) => `Nobody has logged by hand ${PERIODS[by].said} yet.`

/** Everything there is: "In all, 36 people · 412 trackers · 1,204 logs". */
export const totalsLine = ({ totals: t }) => `In all, ${[counted(t.people, 'person', 'people'), counted(t.trackers, 'tracker', 'trackers'), counted(t.logs, 'log', 'logs')].join(' · ')}`

/** 'America/New_York' as "New York time"; UTC as it is. */
export function zoneWords(timeZone) {
  if (!timeZone || timeZone === 'UTC' || timeZone === 'Etc/UTC') return 'UTC'
  return `${timeZone.split('/').pop().replace(/_/g, ' ')} time`
}

export const usageFoot = (usage) => `Logs, trackers and challenges are counted from public records, so nothing kept in a private space is in them. Days start at midnight, ${zoneWords(usage.timeZone)}.`

export const USAGE_OFF = Object.freeze({ title: 'Usage isn’t set up yet', body: 'The server’s database needs the latest migration, sql/040.' })
export const USAGE_FAILED = Object.freeze({ title: 'The usage didn’t load', offline: 'It loads when you’re back online.', online: 'Check the connection and try again.' })

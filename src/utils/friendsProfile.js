// Someone's profile (spec §6, D15; data-map §6.10): its tabs, the words in
// its head, and a tile for each of their public trackers.
//
// PURE. Nothing here reads a store, a service or the DOM. The figures come
// from what is public: a tracker row from the AppView's discovery view
// (`feedService.loadPublicTrackers`, data-map §3.15) and the entries their
// public activity carries (`feedItem.entriesFromItems`), so a tile only ever
// sums what anyone could read.

import { fromStored } from './scale.js'
import { formatDurationPadded } from './duration.js'
import { labelOf } from './labels.js'
import { weekWindow } from './dates.js'
import { levelWords } from './levelText.js'
import { levelingFromXp } from './leveling.js'
import { streak as checkinStreak } from './checkin.js'

/* ==========================================================================
   Tabs
   ========================================================================== */

/** The three views of a profile (D15), in order; the first is the default. */
export const PROFILE_TABS = [
  { value: 'trackers', label: 'Trackers' },
  { value: 'check-ins', label: 'Check-ins' },
  { value: 'badges', label: 'Badges' },
]

/** The two people lists a profile's counts open. */
export const PEOPLE_TABS = ['followers', 'following']

// Older links named the tabs differently (data-map §5.6: activity, trackers, people).
const LEGACY_TAB = { activity: 'check-ins', people: 'followers', checkins: 'check-ins' }

/**
 * A `:tab` route param as one of 'trackers' | 'check-ins' | 'badges' |
 * 'followers' | 'following'; no tab is 'trackers'; anything unknown is null
 * (not found).
 */
export function profileTab(param) {
  if (param == null || param === '') return 'trackers'
  const t = String(param).toLowerCase()
  const known = LEGACY_TAB[t] || t
  if (PROFILE_TABS.some((x) => x.value === known) || PEOPLE_TABS.includes(known)) return known
  return null
}

/** Is a tab one of the people lists (a sub-page, not a view of the profile)? */
export const isPeopleTab = (tab) => PEOPLE_TABS.includes(tab)

/* ==========================================================================
   The head
   ========================================================================== */

/**
 * "212 followers" as `{ figure, noun }` ("212", "followers"); with the
 * count unknown (the AppView is dark) the figure is '' and the noun is
 * capitalised, so the link reads "Followers" rather than a false 0.
 */
export function countWords(n, known, noun) {
  if (!known) return { figure: '', noun: noun.charAt(0).toUpperCase() + noun.slice(1) }
  const count = Math.max(0, Number(n) || 0)
  const word = count === 1 ? noun.replace(/s$/, '') : noun
  // "following" never takes an s off.
  return { figure: count.toLocaleString(), noun: noun === 'following' ? noun : word }
}

/**
 * Someone's level chip, "Level 14 · Dedicated", from their AppView level row
 * (`{ xp, equippedBadge }`), or '' when there is none (dark, or no activity).
 */
export function levelChip(row) {
  const xp = Number(row?.xp)
  if (!Number.isFinite(xp) || xp <= 0) return ''
  const l = levelingFromXp(xp)
  return `Level ${levelWords(l).head}`
}

/** "23-day streak", "6-week streak" (spec §10.11), or '' with none. */
export function streakWords(s) {
  const n = Number(s?.length)
  if (!Number.isFinite(n) || n <= 0) return ''
  return `${n}-${s.unit === 'week' ? 'week' : 'day'} streak`
}

/**
 * The streak a profile shows, only when its owner chose to show it (their
 * `preferences.showStreak`, D-16), from their public check-in records: the
 * longest current streak across their check-ins, `{ length, unit }`, or null.
 * `config` is their check-ins singleton value, `records` their occurrence
 * records.
 */
export function bestStreak(showStreak, config, records = [], now = new Date()) {
  if (showStreak !== true) return null
  const list = Array.isArray(config?.checkins) ? config.checkins : []
  let best = null
  for (const c of list) {
    if (!c || typeof c.id !== 'string') continue
    let st
    try {
      st = checkinStreak(c, records, now, { pausedUntil: config.pausedUntil, pauses: config.pauses })
    } catch {
      continue
    }
    if (st && st.length > 0 && (!best || st.length > best.length)) best = { length: st.length, unit: st.unit }
  }
  return best
}

/* ==========================================================================
   Tiles
   ========================================================================== */

function inputMethodOfRecord(v) {
  return v?.inputMethod || (Array.isArray(v?.categories) ? 'clock' : null)
}

function weekKeys(now) {
  const w = weekWindow(now, now)
  const today = w.cols.find((c) => c.today)?.key || w.cols[6].key
  return { from: w.cols[0].key, to: today }
}

const inWeek = (entries, { from, to }) =>
  (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d >= from && d <= to
  })

const round = (n, digits) => {
  const f = 10 ** digits
  return Math.round(n * f) / f
}
function fmt(real, scale) {
  const digits = Math.min(Math.max(0, scale || 0), 2)
  return round(real, digits).toLocaleString(undefined, { minimumFractionDigits: digits, maximumFractionDigits: digits })
}

/**
 * One of someone's public trackers as a tile (D15): `{ uri, color, title,
 * value, unit, note, quote }`. `row` is a discovery row (`{ uri, kind, name,
 * unit, record }`); `entries` are that tracker's public entries in the
 * store's entry shape (`feedItem.entriesFromItems`), which may be few or none.
 *
 * - a time tracker: the week's total ("5h 05m", "this week");
 * - an amount or count: the week's total when its goal adds up, its average
 *   when the goal averages ("average this week"), else the latest;
 * - a rating: the week's average ("3.4", "of 5");
 * - a yes/no: the days done this week ("5", "days this week");
 * - a list: its latest note as a quote; a workout: the rows this week;
 * - a project: the steps done ("5", "of 9 steps").
 * With nothing to read, the tile shows the tracker's description, if any.
 */
export function trackerTile(row, entries = [], now = new Date()) {
  const v = row?.record || {}
  const substrate = row?.kind || v.substrate || 'number'
  const base = {
    uri: row?.uri || null,
    color: labelOf(v.color) || 'grey',
    title: v.name || row?.name || 'A tracker',
    value: null,
    unit: '',
    note: '',
    quote: null,
  }
  const describe = () => ({ ...base, note: String(v.description || row?.description || '').trim() })
  const wk = weekKeys(now)
  const week = inWeek(entries, wk)

  if (substrate === 'project') {
    const steps = Array.isArray(v.milestones) ? v.milestones : []
    if (!steps.length) return describe()
    const done = steps.filter((m) => m && m.done && !m.trackerUri).length
    return { ...base, value: String(done), unit: `of ${steps.length} steps` }
  }
  if (substrate === 'list') {
    const last = [...(entries || [])].reverse().find((e) => String(e?.value?.note || e?.value?.title || '').trim())
    if (!last) return describe()
    const text = String(last.value.note || last.value.title).trim()
    return { ...base, quote: { text, date: last.value.date || null } }
  }
  if (!week.length) return describe()
  if (substrate === 'time') {
    const secs = week.reduce((a, e) => a + (Number(e.value?.value) || 0), 0)
    return { ...base, value: formatDurationPadded(secs), note: 'this week' }
  }
  if (substrate === 'dataset') {
    return { ...base, value: String(week.length), unit: week.length === 1 ? 'row' : 'rows', note: 'this week' }
  }
  if (substrate === 'game') {
    return { ...base, value: String(week.length), unit: week.length === 1 ? 'match' : 'matches', note: 'this week' }
  }

  // number
  const method = inputMethodOfRecord(v)
  const scale = v.scale || 0
  const vals = week.map((e) => fromStored(Number(e.value?.value) || 0, scale))
  if (method === 'toggle') {
    const days = new Set(week.filter((e) => (Number(e.value?.value) || 0) >= 1).map((e) => e.value.date)).size
    return { ...base, value: String(days), unit: days === 1 ? 'day' : 'days', note: 'this week' }
  }
  if (method === 'rating') {
    const mean = vals.reduce((a, b) => a + b, 0) / vals.length
    const max = Number(v.rating?.max)
    return { ...base, value: fmt(mean, 1), unit: Number.isFinite(max) ? `of ${max}` : '', note: 'average this week' }
  }
  const agg = v.goal?.type === 'reach' ? v.goal.aggregation || 'latest' : null
  const unit = v.unit || row?.unit || ''
  if (agg === 'sum') {
    return { ...base, value: fmt(vals.reduce((a, b) => a + b, 0), scale), unit, note: 'this week' }
  }
  if (agg === 'mean') {
    return { ...base, value: fmt(vals.reduce((a, b) => a + b, 0) / vals.length, scale), unit, note: 'average this week' }
  }
  const latest = [...week].sort((a, b) => (a.value.date < b.value.date ? -1 : a.value.date > b.value.date ? 1 : 0)).pop()
  return { ...base, value: fmt(fromStored(Number(latest.value?.value) || 0, scale), scale), unit, note: 'latest' }
}

/** A tile's accessible name: "Run, 32.1 km this week". */
export function tileLabel(tile) {
  if (!tile) return ''
  const fig = [tile.value, tile.unit, tile.note].filter(Boolean).join(' ')
  return fig ? `${tile.title}, ${fig}` : tile.title
}

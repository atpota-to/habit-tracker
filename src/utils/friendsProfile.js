// Someone's profile (spec §6, D15; data-map §6.10): its tabs, the words in
// its head, and a tile for each of their public trackers.
//
// PURE. Nothing here reads a store, a service or the DOM. The figures come
// from what is public: a tracker row from the AppView's discovery view
// (`feedService.loadPublicTrackers`, data-map §3.15) and the entries their
// public activity carries (`feedItem.entriesFromItems`), so a tile only ever
// sums what anyone could read. A workout (P8.5, D-28) reads its week's
// public distance as its page's head does (trackerPage.js#workoutWeek), in
// the reader's units, else its count in its sport's nouns ("3 runs").

import { fromStored } from './scale.js'
import { unitFor } from './connection.js'
import { formatDurationPadded } from './duration.js'
import { labelOf } from './labels.js'
import { weekWindow } from './dates.js'
import { levelWords } from './levelText.js'
import { levelingFromXp } from './leveling.js'
import { streak as checkinStreak } from './checkin.js'
import { figureUnit, isMeasured, measuredFigure } from './figures.js'
import { goalFigure } from './figureHelpers.js'
import { fieldOnBroadcast } from './fieldPrivacy.js'
import { goalRowWords, visibilityOf, workoutWeek } from './trackerPage.js'
import { isWorkout, sportOf } from './workout.js'
import { emojiFor } from './trackerGlyph.js'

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
   Your own profile (You)
   ========================================================================== */

/**
 * Your trackers as your profile shows them to others, from the store:
 * `{ rows, offProfile, inSpaces }`. `rows` are discovery rows
 * (`{ uri, kind, name, unit, description, record }`) of the public trackers
 * outside any space, newest first, the archived ones left out, as the
 * AppView's view of someone else's leaves them (`sql/014`). The two counts are
 * the live trackers it doesn't show, and why.
 */
export function ownPublicTrackers(trackers = []) {
  const rows = []
  let offProfile = 0
  let inSpaces = 0
  for (const t of trackers || []) {
    if (!t?.uri || t.value?.archivedAt) continue
    const { kind } = visibilityOf(t)
    if (kind === 'space') inSpaces += 1
    else if (kind === 'off-profile') offProfile += 1
    else rows.push({ uri: t.uri, kind: t.substrate, name: t.value?.name || '', unit: t.value?.unit || '', description: t.value?.description || '', record: t.value || {} })
  }
  const at = (r) => Date.parse(r.record.createdAt || '') || 0
  rows.sort((a, b) => at(b) - at(a))
  return { rows, offProfile, inSpaces }
}

/** "Not shown here: 2 off your profile and 1 in a private space.", or '' when everything is. */
export function notShownWords({ offProfile = 0, inSpaces = 0 } = {}) {
  const parts = [offProfile ? `${offProfile} off your profile` : '', inSpaces ? `${inSpaces} in a private space` : ''].filter(Boolean)
  return parts.length ? `Not shown here: ${parts.join(' and ')}.` : ''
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

/** The latest of some entries, whatever order they came in: by day, then by `createdAt`, then rkey. */
export function latestEntry(entries = []) {
  let best = null
  for (const e of entries || []) {
    if (!e?.value) continue
    if (!best || compareEntries(e, best) > 0) best = e
  }
  return best
}
function compareEntries(a, b) {
  const da = String(a.value.date || '')
  const db = String(b.value.date || '')
  if (da !== db) return da < db ? -1 : 1
  const ca = Date.parse(a.value.createdAt || '') || 0
  const cb = Date.parse(b.value.createdAt || '') || 0
  if (ca !== cb) return ca - cb
  return String(a.rkey || '') < String(b.rkey || '') ? -1 : String(a.rkey || '') > String(b.rkey || '') ? 1 : 0
}

const round = (n, digits) => {
  const f = 10 ** digits
  return Math.round(n * f) / f
}
function fmt(real, scale) {
  const digits = Math.min(Math.max(0, scale || 0), 2)
  return round(real, digits).toLocaleString(undefined, { minimumFractionDigits: digits, maximumFractionDigits: digits })
}
// A target with no decimals where they are all zeros, in any locale: "20", "20,5", "1.000".
const fmtShort = (real, scale) => fmt(real, Number.isInteger(round(real, Math.min(Math.max(0, scale || 0), 2))) ? 0 : scale)

/**
 * One of someone's public trackers as a tile (D15): `{ uri, color, title,
 * value, unit, note, quote }`. `row` is a discovery row (`{ uri, kind, name,
 * unit, record }`); `entries` are that tracker's public entries in the
 * store's entry shape (`feedItem.entriesFromItems`), which may be few or none.
 *
 * - a time tracker: the week's total ("5h 05m", "this week"), or the
 *   average day when its goal averages ("7h 20m", "average this week");
 * - an amount or count: the week's total when its goal adds up, its average
 *   when the goal averages ("average this week"), else the latest ("today",
 *   or "last logged" when that was an earlier day this week);
 * - a rating: the week's average ("3.4", "of 5");
 * - a yes/no: the days done this week ("5", "days this week");
 * - a list: its latest note as a quote; a form: the rows this week; a
 *   workout: the week's distance ("27.5", "km", "this week") when its
 *   distance column is public, else its rows in its sport's nouns ("3",
 *   "runs", "this week");
 * - a project: the steps done ("5", "of 9 steps").
 * With nothing to read, the tile shows the tracker's description, if any.
 *
 * `partial: true` says `entries` may not reach back to Monday (a reader that
 * stopped before the week was covered): the figures then read "lately", not
 * "this week", so an undercount is never presented as the week's total.
 */
export function trackerTile(row, entries = [], now = new Date(), { partial = false } = {}) {
  const tile = weekTile(row, entries, now)
  if (!partial || !tile.note) return tile
  return { ...tile, note: tile.note.replace(/this week$/, 'lately') }
}

/**
 * The head of someone else's tracker's page (RemoteTracker): what its tile
 * on their profile and its link preview's card say, so the three never
 * disagree: `{ label, value, unit, quote }`, or null with nothing public to
 * read (the page then says only how it is set up). `label` is the tile's
 * note as a heading ("This week", "Average this week", "Last logged",
 * "Lately"; '' for a project, whose unit says it: "of 9 steps"); `quote` is
 * a notes tracker's latest note (`{ text, date }`), with no figure.
 * Same arguments as trackerTile, and the same entries: public ones only.
 */
export function trackerHead(row, entries = [], now = new Date(), { partial = false } = {}) {
  const tile = trackerTile(row, entries, now, { partial })
  if (tile.value != null) {
    const note = String(tile.note || '')
    return { label: note ? note[0].toUpperCase() + note.slice(1) : '', value: tile.value, unit: tile.unit || '', quote: null }
  }
  if (tile.quote) return { label: '', value: null, unit: '', quote: tile.quote }
  return null
}

/**
 * Does this tracker's week say more than its latest log does: a total, an
 * average, a count of days or rows? Not where `trackerHead` would say the
 * latest reading or note again (an amount with no total or average for a goal,
 * notes), nor for a project, which has no entries.
 */
export function weekAddsUp(row) {
  const v = row?.record || {}
  const substrate = row?.kind || v.substrate || 'number'
  if (substrate !== 'number') return substrate === 'time' || substrate === 'dataset' || substrate === 'game'
  const method = inputMethodOfRecord(v)
  return method === 'toggle' || method === 'rating' || (v.goal?.type === 'reach' && ['sum', 'mean'].includes(v.goal.aggregation))
}

// What every tile of someone's tracker starts from: its colour, its emoji
// and its name, and nothing to read yet.
function tileBase(row) {
  const v = row?.record || {}
  const substrate = row?.kind || v.substrate || 'number'
  return {
    uri: row?.uri || null,
    color: labelOf(v.color) || 'grey',
    // The emoji it wears on every screen (D-37): its own, else its stand-in.
    emoji: emojiFor({ substrate, value: v.name ? v : { ...v, name: row?.name } }),
    title: v.name || row?.name || 'A tracker',
    value: null,
    unit: '',
    note: '',
    quote: null,
  }
}

function weekTile(row, entries, now) {
  const v = row?.record || {}
  const substrate = row?.kind || v.substrate || 'number'
  const base = tileBase(row)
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
    // The latest by its day, then by when it was written: the store keeps
    // entries oldest first, the AppView sends them newest first, and the tile
    // must quote the same note either way.
    const last = latestEntry((entries || []).filter((e) => String(e?.value?.note || e?.value?.title || '').trim()))
    if (!last) return describe()
    const text = String(last.value.note || last.value.title).trim()
    return { ...base, quote: { text, date: last.value.date || null } }
  }
  if (!week.length) return describe()
  if (substrate === 'time') {
    const secs = week.reduce((a, e) => a + (Number(e.value?.value) || 0), 0)
    // A goal that averages reads the average day, as the goal does (summed
    // seconds per day with time logged): Sleep "7h 20m", "average this week".
    if (v.goal?.type === 'reach' && v.goal.aggregation === 'mean') {
      const days = new Set(week.map((e) => e.value.date)).size
      return { ...base, value: formatDurationPadded(Math.round(secs / days)), note: 'average this week' }
    }
    return { ...base, value: formatDurationPadded(secs), note: 'this week' }
  }
  if (substrate === 'dataset' && isWorkout({ substrate, value: v })) return workoutTile(row, v, entries, week, now, base)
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
  // A measured amount reads in the reader's units (D-25): the row's uri says
  // whose tracker it is, so its owner reads their pin and everyone else their
  // own system. A free-text amount prints as it always has, one of what a
  // source counts in the singular ("1 post", connection.js#unitFor).
  const t = { uri: row?.uri, value: v }
  const measured = isMeasured(t)
  const show = (real) => (measured ? measuredFigure(t, real, { bare: true }) : fmt(real, scale))
  const named = { value: { ...v, unit: v.unit || row?.unit || '' } }
  // By the figure it prints: an average of 1.2 posts reads "1 post" on whole numbers.
  const filled = (real, note) => ({ ...base, value: show(real), unit: measured ? figureUnit(t) : unitFor(named, round(real, Math.min(scale, 2))), note })
  if (agg === 'sum') return filled(vals.reduce((a, b) => a + b, 0), 'this week')
  if (agg === 'mean') return filled(vals.reduce((a, b) => a + b, 0) / vals.length, 'average this week')
  const latest = latestEntry(week)
  return filled(fromStored(Number(latest.value?.value) || 0, scale), latest.value.date === wk.to ? 'today' : 'last logged')
}

// weekTile's workout branch: the week's public distance (its page's
// reading, in the reader's units: a swim's metres or yards), only when the
// distance column is public (an unlisted or private one never reads on a
// profile, whatever an entry holds); else the week's rows in the sport's
// nouns (also when none of them says how far). The entries are public ones
// already.
function workoutTile(row, v, entries, week, now, base) {
  const t = { uri: row?.uri, substrate: 'dataset', value: v }
  const sport = sportOf(t)
  const col = (Array.isArray(v.fields) ? v.fields : []).find((f) => f && f.key === 'distance')
  const far = week.some((e) => (e?.value?.fields || []).some((f) => f && f.key === 'distance' && f.value != null))
  if (col && far && fieldOnBroadcast(t, col)) {
    const w = workoutWeek(t, entries || [], { now })
    if (w?.distance) return { ...base, value: w.distance.value, unit: w.distance.unit, note: 'this week' }
  }
  return { ...base, value: String(week.length), unit: week.length === 1 ? sport.noun : sport.plural, note: 'this week' }
}

/* ==========================================================================
   Discover
   ========================================================================== */

/** What kind of tracker it is, in D7's words (never the code words, spec §2.6). */
export function kindWords(row) {
  const v = row?.record || {}
  const substrate = row?.kind || v.substrate || 'number'
  switch (substrate) {
    case 'time':
      return 'Time spent'
    case 'list':
      return 'Notes'
    case 'dataset':
      return isWorkout({ substrate, value: v }) ? 'A workout' : 'A form'
    case 'project':
      return 'A project'
    case 'game':
      return 'A game'
    default:
      break
  }
  const method = inputMethodOfRecord(v)
  if (method === 'toggle') return 'Yes or no'
  if (method === 'counter') return 'A count'
  if (method === 'rating') return 'A rating'
  return 'An amount'
}

const PER = { day: 'a day', daily: 'a day', week: 'a week', weekly: 'a week', month: 'a month', monthly: 'a month', year: 'a year', yearly: 'a year' }

/**
 * A tracker's goal as a short phrase with its unit: "20 km a week",
 * "8 glasses a day", "every day", "3 times a week", "under 2 a day",
 * "7h to 9h", "9 steps"; '' without one (or one this can't say plainly).
 * A link preview's tracker card says it (pagePreview.js, D-44); a Discover
 * tile no longer does (spec §10.46).
 */
export function goalPhrase(row) {
  const v = row?.record || {}
  const substrate = row?.kind || v.substrate || 'number'
  if (substrate === 'project') {
    const n = Array.isArray(v.milestones) ? v.milestones.length : 0
    return n ? `${n} ${n === 1 ? 'step' : 'steps'}` : ''
  }
  const g = v.goal
  if (!g || !g.type) return ''
  if (g.basis && g.basis !== 'value' && g.basis !== 'count') return ''
  const time = substrate === 'time'
  const scale = substrate === 'number' ? v.scale || 0 : 0
  const unit = substrate === 'number' ? v.unit || row?.unit || '' : ''
  // A measured amount's goal reads in the reader's units, trimmed as a target
  // is ("20 km a week", "12.43 mi a week"); the row's uri names its owner.
  const t = { uri: row?.uri, value: v }
  const amount = (raw) => {
    if (time) return formatDurationPadded(Math.max(0, Math.round(Number(raw) || 0)))
    if (substrate === 'list' || g.basis === 'count') {
      const n = fmtShort(fromStored(Number(raw) || 0, scale), scale)
      return `${n} ${Number(raw) === 1 ? 'entry' : 'entries'}`
    }
    const m = substrate === 'number' ? goalFigure(t, g, Number(raw) || 0, { trim: true }) : null
    if (m != null) return m
    const real = fromStored(Number(raw) || 0, scale)
    const word = unitFor({ value: { ...v, unit } }, real)
    return word ? `${fmtShort(real, scale)} ${word}` : fmtShort(real, scale)
  }
  const freq = g.cadence?.frequency || 'daily'
  if (g.type === 'streak') {
    const times = Number(g.cadence?.timesPerPeriod) || 1
    const per = PER[freq] || 'a day'
    return times > 1 ? `${times} times ${per}` : `every ${per.replace(/^a /, '')}`
  }
  if (g.type === 'range') return `${amount(g.min ?? 0)} to ${amount(g.max ?? 0)}`
  if (g.type === 'limit') return `under ${amount(g.targetValue ?? 0)} ${PER[freq] || 'a day'}`
  // reach
  const agg = g.aggregation || 'latest'
  const target = amount(g.targetValue ?? 0)
  if (agg === 'latest') return !g.period || g.period === 'day' ? `${target} a day` : target
  if (agg === 'mean') return `${target} on average`
  if (g.period === 'rolling') return `${target} over ${Number(g.rollingWindowDays) || 7} days`
  return g.period && PER[g.period] ? `${target} ${PER[g.period]}` : `${target} in all`
}

/**
 * A Discover tile: the tracker's colour, emoji and name, and what kind it
 * is ("An amount", "A form", "Notes"), as the tile's note. Nothing of how its
 * owner set it up or how they are doing: no goal, no description, no
 * columns, no steps done. Those are on the tracker once you track it.
 */
export function discoverTile(row) {
  return { ...tileBase(row), note: kindWords(row) }
}

// The names in a list a record keeps (a form's columns, a clock's
// categories), as written, less the empty ones.
const namesOf = (list, nameOf = (x) => x) =>
  (Array.isArray(list) ? list : []).map((x) => String(nameOf(x) ?? '').trim()).filter(Boolean)

/**
 * The sheet a tile opens, on Discover and on a profile (spec §10.46): what
 * Track this too would copy, said before you copy it. The tile's colour,
 * emoji and name, the tracker's `description`, and `rows`, each
 * `{ key, label, value, wide? }`:
 *
 *   kind        "An amount" (kindWords, as the tile says it)
 *   goal        "20 km a week", "No goal" (trackerPage.js#goalRowWords, as
 *               someone else's tracker page says it; a project has none)
 *   columns     a form's or a workout's columns, by name
 *   categories  what a clock's time is filed under
 *   choices     what a notes tracker picks from
 *   steps       how many steps a project has
 *
 * `wide` marks a list of names, which reads under its label rather than
 * beside it. Everything is the public record's: nothing of the owner's
 * entries, and a column kept in their private space is named, as its name is
 * in the record and comes with the copy (fieldPrivacy.js#FIELD_PRIVACY_NOTES).
 */
export function discoverDetails(row, { now = new Date() } = {}) {
  const v = row?.record || {}
  const substrate = row?.kind || v.substrate || 'number'
  const rows = [{ key: 'kind', label: 'Kind', value: kindWords(row) }]
  const goal = goalRowWords({ uri: row?.uri || null, substrate, value: v }, { now })
  if (goal != null) rows.push({ key: 'goal', label: 'Goal', value: goal })
  const list = (key, label, names) => {
    if (names.length) rows.push({ key, label, value: names.join(', '), wide: true })
  }
  if (substrate === 'dataset') list('columns', 'Columns', namesOf(v.fields, (f) => f?.label || f?.key))
  if (substrate === 'time') list('categories', 'Categories', namesOf(v.categories))
  if (substrate === 'list') list('choices', 'Choices', namesOf(v.vocabulary))
  if (substrate === 'project') {
    const steps = Array.isArray(v.milestones) ? v.milestones.length : 0
    if (steps) rows.push({ key: 'steps', label: 'Steps', value: String(steps) })
  }
  return { ...tileBase(row), description: String(v.description || row?.description || '').trim(), rows }
}

/**
 * The kinds Discover can narrow to, in D7's order:
 * `{ value, label, substrate, method?, mode? }`. A workout (D-28) is a form
 * with `entryMode: 'workout'`: its own kind after A form, as in New
 * tracker, so A form and A workout each list only what kindWords calls them.
 */
export const DISCOVER_KINDS = [
  { value: 'all', label: 'Any kind', substrate: 'all' },
  { value: 'toggle', label: 'Yes or no', substrate: 'number', method: 'toggle' },
  { value: 'counter', label: 'A count', substrate: 'number', method: 'counter' },
  { value: 'value', label: 'An amount', substrate: 'number', method: 'value' },
  { value: 'rating', label: 'A rating', substrate: 'number', method: 'rating' },
  { value: 'time', label: 'Time spent', substrate: 'time' },
  { value: 'list', label: 'Notes', substrate: 'list' },
  { value: 'dataset', label: 'A form', substrate: 'dataset', mode: 'generic' },
  { value: 'workout', label: 'A workout', substrate: 'dataset', mode: 'workout' },
  { value: 'project', label: 'A project', substrate: 'project' },
  { value: 'game', label: 'A game', substrate: 'game' },
]

/**
 * Does a discovery row match a Discover kind? The AppView filters by
 * substrate; the four number kinds are told apart here by input method
 * (an amount also takes the old timer input, which logs an amount), and a
 * form from a workout by the record's `entryMode`.
 */
export function matchesKind(row, kindValue) {
  const k = DISCOVER_KINDS.find((x) => x.value === kindValue)
  if (!k || k.value === 'all') return true
  const substrate = row?.kind || row?.record?.substrate || 'number'
  if (substrate !== k.substrate) return false
  if (k.mode) return isWorkout({ substrate, value: row?.record || {} }) === (k.mode === 'workout')
  if (!k.method) return true
  const method = inputMethodOfRecord(row?.record) || 'value'
  return k.method === 'value' ? method === 'value' || method === 'timer' : method === k.method
}

/** A tile's accessible name: "Run, 32.1 km this week". */
export function tileLabel(tile) {
  if (!tile) return ''
  const fig = [tile.value, tile.unit, tile.note].filter(Boolean).join(' ')
  return fig ? `${tile.title}, ${fig}` : tile.title
}

/**
 * Names that tell tiles apart for a screen reader (the Track this too and
 * More buttons carry them): each tile's title, with whose it is when
 * `ownerOf(row)` gives words ("Run by @jonasberg.bsky.social", for Discover,
 * where four people's Run sit side by side), then a count where two still
 * read the same ("Run (2)"). Aligned with `rows`.
 */
export function tileNames(rows = [], { titleOf = (r) => r?.record?.name || r?.name || 'A tracker', ownerOf = null } = {}) {
  const base = (rows || []).map((r) => {
    const title = String(titleOf(r) || 'A tracker').trim() || 'A tracker'
    const owner = ownerOf ? String(ownerOf(r) || '').trim() : ''
    return owner ? `${title} by ${owner}` : title
  })
  const total = new Map()
  for (const n of base) total.set(n, (total.get(n) || 0) + 1)
  const seen = new Map()
  return base.map((n) => {
    if (total.get(n) < 2) return n
    const k = (seen.get(n) || 0) + 1
    seen.set(n, k)
    return k === 1 ? n : `${n} (${k})`
  })
}

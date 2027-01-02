// Groups and challenges (pure): the words and decisions behind D12 (Groups and
// challenges), D13 (a challenge), D14 (joining one) and starting one (plan
// P5.3, P5.4, P6.10).
//
// Nothing here derives a goal: `utils/goals.js` (through the store's
// `challengeSelfProgress` and `utils/challenge.js#challengeProgressFor`) owns
// that. This module turns a challenge record, a goal status and a board of
// statuses into what the screens print, and builds the record a new challenge
// writes:
//
//   - when it runs, in local days ("13 days left", "Ends Saturday 31 October");
//   - its rule in words ("Most km in October", "Reach 100 km between 1 and 30
//     November", "Longest streak in October", "Most 3-day weeks in October");
//   - ranks, never names (spec 2.5): "3rd of 6", "4.4 km to 2nd";
//   - your standing when there is no board yet ("47.6 km", "12 days in a row");
//   - joining (decision D-3): your compatible tracker by default, else a copy,
//     each with why, and the one public sentence;
//   - a group's combined total without a target (decision D-9);
//   - starting one: what it can be made of (a tracker of yours, or any kind but
//     a game), what a form or a workout is raced on, how it is won, the dates,
//     the `createChallenge` fields, and what you count it with.
//
// Copy follows spec §7: sentence case, no em dashes, units after values,
// durations as "1h 06m", dates in the reader's locale.

import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { LABEL_IDS, labelOf } from './labels.js'
import { TROPHY_EMOJI } from './trackerGlyph.js'
import { formatFixed, formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, parseDayKey } from './dates.js'
import { fromStored, toStored, typedNumber } from './scale.js'
import { CHALLENGE_SUBSTRATES, compatibleTrackers, dayTrackers, templateConnection, templateFromTracker } from './challenge.js'
import { connectionDefinition, knownSource } from './connection.js'
import { NEED_MAX, PERIOD, periodsIn, streakRule, streakWords } from './challengeStreaks.js'
import { challengeCountProblem } from './fieldPrivacy.js'
import { libraryById, libraryOfConnection } from './library.js'
import { NAMELESS_CIRCLE, kindTitle, kindWord } from './groupKind.js'
import { isLinked } from './linkSources.js'
import { spaceOfUri } from './spaceUri.js'
import { DIMENSIONS, isDimension, measureFields } from './units.js'
import { countWords, isMovingField, isWorkout, sportOf, storedSportOf } from './workout.js'
import {
  displayNumberText,
  displayToStoredNumber,
  figureDecimals,
  figureStep,
  figureUnit,
  isMeasured,
  measureFor,
  measuredFigure,
  recordScale,
  recordToDisplay,
} from './figures.js'
import { goalFigure, goalFigureOpts, goalStoredScale } from './figureHelpers.js'
import { isReadOnly } from './limits.js'

/* ==========================================================================
   Small words
   ========================================================================== */

/** 1 → "1st", 2 → "2nd", 11 → "11th", 23 → "23rd". */
export function ordinal(n) {
  const i = Math.trunc(Number(n))
  if (!Number.isFinite(i)) return ''
  const t = i % 100
  if (t >= 11 && t <= 13) return `${i}th`
  const last = i % 10
  return `${i}${last === 1 ? 'st' : last === 2 ? 'nd' : last === 3 ? 'rd' : 'th'}`
}

const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`

/** "6 people", "1 person". */
export const peopleWords = (n) => plural(n, 'person', 'people')

/** "3 members". */
export const memberWords = (n) => plural(n, 'member')

/** "1.2k" for a joined count on a card; exact below a thousand. */
export function joinedCount(n) {
  const x = Math.max(0, Math.trunc(Number(n) || 0))
  if (x < 1000) return String(x)
  const k = x / 1000
  return `${formatFixed(k >= 10 ? Math.round(k) : Math.round(k * 10) / 10, 1, { trim: true })}k`
}

/* ==========================================================================
   When it runs (local days)
   ========================================================================== */

/**
 * The day a challenge's datetime names, 'YYYY-MM-DD', or '': the date part as
 * written. A challenge's window is calendar days, the same for everyone ("1 to
 * 31 October"), and every reader takes the date part: the scoring
 * (utils/challenge.js#challengeProgressFor slices it) and the AppView's board
 * (sql/020 casts it with `::date`). Reading it as an instant in the viewer's
 * zone would move it a day in UTC+12 and beyond.
 */
export const dayOf = (iso) => {
  const m = /^(\d{4}-\d{2}-\d{2})/.exec(String(iso || ''))
  return m ? m[1] : ''
}

/** A day key as the datetime a challenge stores: noon UTC on that date, so its date part is the day in every reader and every zone. */
export function dayIso(key) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(key || ''))) return undefined
  const d = new Date(`${key}T12:00:00.000Z`)
  return Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== key ? undefined : d.toISOString()
}

/**
 * 'upcoming' | 'active' | 'ended', by local days: a challenge runs all of its
 * first and last day (what it stores is noon UTC on each: compared as an
 * instant, it would end at noon on its last day).
 */
export function phaseOf(v, now = new Date()) {
  const today = dayKey(now)
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  if (start && today < start) return 'upcoming'
  if (end && today > end) return 'ended'
  return 'active'
}

/** The uris of a challenge list's (hooks/useChallengeList.js) that are over, or gone (D-43). */
export const challengesOver = (items, now = new Date()) =>
  (items || []).filter((it) => it.state === 'missing' || (it.challenge && phaseOf(it.challenge.value, now) === 'ended')).map((it) => it.uri)

/** A window's day as it can be said: '' for one that names no date ("2026-13-45", another app's). */
export const saidDay = (iso) => {
  const key = dayOf(iso)
  return Number.isNaN(parseDayKey(key).getTime()) ? '' : key
}

const MS_DAY = 86400000
// null when either day names no date.
const daysBetween = (a, b) => {
  const n = Math.round((parseDayKey(b) - parseDayKey(a)) / MS_DAY)
  return Number.isNaN(n) ? null : n
}

/**
 * The window in whole local days: `{ total, elapsed, left, startsIn }`. `left`
 * counts the days after today ("13 days left" on the 18th of a month ending
 * on the 31st); `elapsed` includes today, clamped to the window.
 */
export function windowDays(v, now = new Date()) {
  const today = dayKey(now)
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  const startsIn = start && today < start ? daysBetween(today, start) : null
  if (!start || !end || end < start) return { total: null, elapsed: null, left: end && today <= end ? daysBetween(today, end) : null, startsIn }
  const span = daysBetween(start, end)
  const gone = daysBetween(start, today)
  const toEnd = daysBetween(today, end)
  return {
    total: span == null ? null : span + 1,
    elapsed: span == null ? null : Math.max(0, Math.min(span + 1, gone + 1)),
    left: toEnd == null ? null : Math.max(0, toEnd),
    startsIn,
  }
}

/** "13 days left", "Ends today", "Starts tomorrow", "Starts in 2 days", "Ended"; '' when the window can't say. */
export function whenWords(v, now = new Date()) {
  const phase = phaseOf(v, now)
  const w = windowDays(v, now)
  if (phase === 'upcoming') return w.startsIn === 1 ? 'Starts tomorrow' : w.startsIn != null ? `Starts in ${plural(w.startsIn, 'day')}` : 'Starts soon'
  if (phase === 'ended') return 'Ended'
  if (w.left == null) return ''
  return w.left === 0 ? 'Ends today' : `${plural(w.left, 'day')} left`
}

const fmtDay = (key, opts) => {
  if (!key) return ''
  try {
    return parseDayKey(key).toLocaleDateString(undefined, opts)
  } catch {
    return key
  }
}
/** "Saturday 31 October" (the reader's locale). */
export const longDay = (key) => fmtDay(key, { weekday: 'long', day: 'numeric', month: 'long' })
const DAY_MONTH = { day: 'numeric', month: 'long' }
/** "31 October". */
export const dayMonth = (key) => fmtDay(key, DAY_MONTH)
/** "October". */
export const monthOf = (key) => fmtDay(key, { month: 'long' })

/**
 * Two days as a range reads them, `[from, to]`: "1" and "30 November". Inside
 * one month the month is said once, on the side the reader's locale writes
 * it, so where the month comes first it is "November 1" and "30". The short
 * one is cut from `dayMonth`'s own parts (the day, and what the locale writes
 * on its far side from the month: "30日"), so it is in the same digits and the
 * same calendar. Both are whole across two months, where the locale's
 * calendar names the two days' months differently, or where it writes a date
 * some other way.
 */
export function dayRange(start, end) {
  const whole = [dayMonth(start), dayMonth(end)]
  if (!start || !end || start.slice(0, 7) !== end.slice(0, 7)) return whole
  try {
    const format = new Intl.DateTimeFormat(undefined, DAY_MONTH)
    const [a, b] = [start, end].map((key) => format.formatToParts(parseDayKey(key)))
    const at = (parts, type) => parts.findIndex((p) => p.type === type)
    const day = at(a, 'day')
    const month = at(a, 'month')
    if (day < 0 || month < 0 || at(b, 'day') !== day || at(b, 'month') !== month || a[month].value !== b[month].value) return whole
    const said = (parts) => parts.map((p) => p.value).join('')
    return month < day ? [whole[0], said(b.slice(day))] : [said(a.slice(0, day + 1)), whole[1]]
  } catch {
    return whole
  }
}

/** Does the window cover exactly one calendar month (1 October to 31 October)? */
export function wholeMonth(v) {
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  if (!start || !end || start.slice(0, 7) !== end.slice(0, 7) || !start.endsWith('-01')) return false
  const d = parseDayKey(end)
  const next = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1)
  return next.getDate() === 1
}

/* ==========================================================================
   The rule in words
   ========================================================================== */

const clamp6 = (s) => Math.max(0, Math.min(6, Math.trunc(Number(s) || 0)))
const tpl = (v) => v?.template || {}

/**
 * The figures opts (utils/figures.js) a challenge's amounts read through, or
 * null when they don't convert (D-24, D-25). A challenge's figures read
 * through its TEMPLATE, a bare spec with no uri, so every viewer reads their
 * own system and never a pin. A number template that measures (a reach,
 * range or limit on its value, or no goal) reads `{}`; a dataset goal bound
 * to a measured column or rollup reads that column. Null for free text, a
 * streak's days, a count of entries or rows, time and projects.
 */
function measure(v) {
  const t = tpl(v)
  const o = goalFigureOpts(t, v?.goal)
  if (o) return o
  return v?.substrate === 'number' && isMeasured(t) ? {} : null
}

// A limit of 0 reads the days clean, never an amount (utils/goals.js).
const daysClean = (v) => v?.goal?.type === 'limit' && !hasTarget(v)

/** Do a challenge's figures read in the viewer's unit (a measured amount, not a count of days)? */
export const challengeMeasured = (v) => !!measure(v) && !daysClean(v)

/**
 * The unit a challenge's figures read in: the viewer's for a measured
 * template ("km" or "mi"), else the template's own words ("pages"); '' for
 * time, whose figures are durations.
 */
export function challengeUnit(v) {
  if (v?.substrate === 'time' || movingGoal(v)) return ''
  const o = measure(v)
  return o ? figureUnit(tpl(v), o) : String((boundColumn(v) ? boundColumn(v).unit : tpl(v).unit) || '').trim()
}

/**
 * How a challenge's figures are written: time as a duration ("1h 06m"),
 * a number at its template's decimals ("52.0"), a measured amount in the
 * viewer's unit at its places ("14.10" km, "8.76" mi), counts plainly.
 * `kind` is the status type the figure belongs to; a streak's figure is a
 * count of days, weeks or months (`streakFigure` says which). Figures are
 * record numbers (base units when measured).
 */
export function fmtFor(v, kind) {
  const substrate = v?.substrate
  if (kind === 'streak' || kind === 'days') return (n) => formatNum(Math.round(Number(n) || 0))
  if (substrate === 'time' || movingGoal(v)) return (n) => formatDurationPadded(Number(n) || 0)
  const o = measure(v)
  if (o && daysClean(v)) return (n) => formatNum(Math.round(Number(n) || 0))
  if (o) return (n) => (Number.isFinite(Number(n)) ? measuredFigure(tpl(v), Number(n), { ...o, bare: true }) : '')
  if (substrate === 'number') {
    // An average falls between the whole numbers it is of: one place more ("4.3").
    const scale = Math.min(3, clamp6(tpl(v).scale) + (averages(v) ? 1 : 0))
    return (n) => (Number.isFinite(Number(n)) ? Number(n).toLocaleString(undefined, { minimumFractionDigits: scale, maximumFractionDigits: scale }) : '')
  }
  return (n) => formatNum(Number(n) || 0)
}

// A form's goal bound to a column or a total (basis field or rollup) reads
// that column's figure, never a count of rows: the template's column (or {}
// when it is gone), else null.
function boundColumn(v) {
  const g = v?.goal
  if (v?.substrate !== 'dataset' || !g?.key || (g.basis !== 'field' && g.basis !== 'rollup')) return null
  const list = g.basis === 'field' ? tpl(v).fields : tpl(v).rollups
  return (Array.isArray(list) && list.find((f) => f && f.key === g.key)) || {}
}

// Is it won on an average (a rating's "Highest average")?
const averages = (v) => v?.goal?.type === 'reach' && v.goal.aggregation === 'mean' && !countsEntries(v)

const countsEntries = (v) => !boundColumn(v) && (v?.substrate === 'list' || v?.substrate === 'dataset' || v?.goal?.basis === 'count')

// A workout's goal on its moving time (D-28): its figures are whole seconds,
// read as a time challenge's are ("Reach 5h", "Under 1h a day", "3h 59m").
function movingGoal(v) {
  const col = boundColumn(v)
  return !!col && v.goal.basis === 'field' && isMovingField(tpl(v), col)
}

// A workout's sport (D-28) when the challenge counts one, through its
// template's entryMode and sport, so a count reads "12 runs", never rows; null
// for anything else.
const workoutSport = (v) => (v?.substrate === 'dataset' ? sportOf(tpl(v)) : null)

// What a count is of, one and many: a workout's own noun, a form's rows, else entries.
function entryNouns(v) {
  const sport = workoutSport(v)
  if (sport) return [sport.noun, sport.plural]
  return v?.substrate === 'dataset' ? ['row', 'rows'] : ['entry', 'entries']
}
const cap = (s) => s.charAt(0).toUpperCase() + s.slice(1)

/**
 * A challenge's figure with its unit, for the pace's words (D-30,
 * challengeView.js#paceLine), as the rule and the board write it: a count in
 * the same nouns ("12 runs", "1 entry", "3 rows"; a rate with `places`
 * keeps them, "1.1 runs"), a time or a workout's
 * moving time as a duration ("3h 20m"), a measured amount in the viewer's
 * unit, anything else in its own unit; past 100 a whole number, else one
 * place unless `places` says. `fig.amount(real)` is the number it prints (a
 * time's in hours), so a rate's period is picked by what the reader reads.
 * Figures are REAL record numbers (base units when measured).
 */
export function challengeFigure(v) {
  const abs = (n) => Math.abs(Number(n) || 0)
  const at = (x, p) => Math.round(x * 10 ** p) / 10 ** p
  let fig
  if (countsEntries(v) || v?.substrate === 'game') {
    const sport = workoutSport(v)
    const [one, many] = v?.substrate === 'game' ? ['match', 'matches'] : v?.substrate === 'dataset' ? ['row', 'rows'] : ['entry', 'entries']
    fig = (n, x = {}) => {
      const k = x.places != null ? at(abs(n), x.places) : Math.round(abs(n))
      if (Number.isInteger(k)) return sport ? countWords(k, sport) : plural(k, one, many)
      // A rate keeps its place ("1.1 runs a day"): a whole one would promise too little.
      return `${formatNum(k)} ${sport ? countWords(2, sport).replace(/^\S+ /, '') : many}`
    }
    fig.amount = abs
    return fig
  }
  if (v?.substrate === 'time' || movingGoal(v)) {
    fig = (n) => formatDurationPadded(Math.round(abs(n)))
    fig.amount = (n) => abs(n) / 3600
    return fig
  }
  // The days a yes or no is done, which only a target everyone reaches together adds up (`asOne`).
  // `alone`, or as a rate, the number by itself: "4.2 days done a day" says day twice over.
  if (daysDone(v) && hasTarget(v)) {
    fig = (n, x = {}) => {
      const k = at(abs(n), x.places ?? 0)
      return x.alone || x.places != null ? formatNum(k) : doneWords(k)
    }
    fig.amount = abs
    return fig
  }
  const o = measure(v)
  const amount = o && !daysClean(v) ? (n) => recordToDisplay(tpl(v), abs(n), o) ?? abs(n) : abs
  const unit = o && !daysClean(v) ? figureUnit(tpl(v), o) : challengeUnit(v)
  fig = (n, x = {}) => {
    const d = amount(n)
    const text = formatNum(at(d, x.places ?? (d >= 100 ? 0 : 1)))
    return unit ? `${text} ${unit}` : text
  }
  fig.amount = amount
  return fig
}

// A stored target as words: "100 km", "10h", "30 entries".
function targetWords(v) {
  const g = v?.goal || {}
  const raw = Number(g.targetValue)
  if (!Number.isFinite(raw) || raw <= 0) return ''
  if (countsEntries(v) && workoutSport(v)) return countWords(Math.trunc(raw), workoutSport(v))
  if (countsEntries(v)) return plural(Math.trunc(raw), v?.substrate === 'dataset' ? 'row' : 'entry', v?.substrate === 'dataset' ? 'rows' : 'entries')
  if (v?.substrate === 'time' || movingGoal(v)) return formatDurationPadded(raw)
  const m = measure(v) ? goalFigure(tpl(v), v.goal, raw, { trim: true }) : null
  if (m != null) return m
  const real = fromStored(raw, boundColumn(v) ? goalStoredScale(tpl(v), v.goal) : clamp6(tpl(v).scale))
  const u = challengeUnit(v)
  return `${formatNum(real)}${u ? ` ${u}` : ''}`
}

/** Do a challenge's figures read as a time (a time challenge, a workout's moving time)? */
export const readsAsTime = (v) => v?.substrate === 'time' || movingGoal(v)

/** Does a challenge count whole things (entries, rows, matches), never an amount? */
export const countsWhole = (v) => countsEntries(v) || v?.substrate === 'game'

/**
 * A challenge's target as a REAL record number (base units when measured,
 * whole seconds for a time), as a goal status's `target` is; null with none.
 */
export function targetNumber(v) {
  const raw = Number(v?.goal?.targetValue)
  if (!Number.isFinite(raw) || raw <= 0) return null
  if (countsEntries(v)) return Math.trunc(raw)
  if (readsAsTime(v)) return raw
  return fromStored(raw, boundColumn(v) ? goalStoredScale(tpl(v), v.goal) : clamp6(tpl(v).scale))
}

/** Has the goal a real target (a reach or a limit with a figure above 0)? */
export const hasTarget = (v) => Number(v?.goal?.targetValue) > 0

/* A target everyone reaches together (D-81 §14): the record's `sharedTarget`,
   beside a goal that adds up and has no target of its own. */

/** Is it one everyone reaches together? */
export const hasShared = (v) => Number(v?.sharedTarget) > 0 && v.goal?.type === 'reach' && v.goal.direction !== 'decrease' && v.substrate !== 'project' && !hasTarget(v) && boardMeasure(v) === 'total'

/** The same challenge as if everyone in it were one person, its target theirs: what the words, the pace and the edit of a target read. */
export function asOne(v) {
  const { sharedTarget, ...rest } = v
  return { ...rest, goal: { ...v.goal, targetValue: sharedTarget } }
}

const daysDone = (v) => v?.substrate === 'number' && tpl(v).inputMethod === 'toggle'

/** What a yes or no adds up in, for everyone together: "days" alone reads as how long the challenge lasts. */
export const DAYS_DONE = 'days done'
const doneWords = (n) => `${plural(n, 'day')} done`

// What everyone adds to is often past a thousand: "10,000 runs", "1,200h".
const grouped = (words) => words.replace(/^\d{4,}(?=[ h])/, (n) => formatNum(Number(n)))

// That target in words: "10,000 km", "1,000 days done" for a yes or no.
const sharedWords = (v) => grouped(daysDone(v) ? doneWords(targetNumber(asOne(v))) : targetWords(asOne(v)))

/**
 * What everyone has added up so far against it, `total` a real record number:
 * `{ strong: "3,412", rest: "of 10,000 km", full: "3,412 km", met, value, max }`.
 * Whole from 100 on, else one place, and never rounded up: a total just short
 * doesn't read as there.
 */
export function sharedFigure(v, total) {
  const max = targetNumber(asOne(v))
  const value = Math.max(0, Number(total) || 0)
  const at = { rest: `of ${sharedWords(v)}`, met: value >= max, value, max }
  if (readsAsTime(v)) {
    const strong = grouped(formatDurationPadded(value))
    return { strong, full: strong, ...at }
  }
  const o = measure(v)
  const shown = o ? (recordToDisplay(tpl(v), value, o) ?? 0) : value
  const places = shown >= 100 ? 1 : 10
  const n = Math.floor(shown * places + 1e-6) / places
  const strong = formatNum(n)
  const noun = daysDone(v) ? (n === 1 ? 'day done' : DAYS_DONE) : countsEntries(v) ? challengeFigure(v)(n).replace(/^\S+ /, '') : challengeUnit(v)
  return { strong, full: noun ? `${strong} ${noun}` : strong, ...at }
}

/**
 * What a target in days done asks of people, said under it as it is typed:
 * "About 4 people doing it every day." for 100 over 30 days. Each of them adds
 * 1 a day, so it is rounded up, and one that a single person could fill reads
 * as too small for a crowd. `start` and `end` are day keys, both counted.
 * '' for anything but days done, a target that isn't a whole number yet, or
 * dates that couldn't start one.
 */
export function doersNote(v, { target, start, end, now = new Date(), locale } = {}) {
  if (!daysDone(v) || datesProblem(null, { start, end, now })) return ''
  const n = typedNumber(target, { locale, places: 0 })
  const days = Math.round((parseDayKey(end) - parseDayKey(start)) / 86400000) + 1
  if (!Number.isInteger(n) || n < 1 || !(days >= 1)) return ''
  if (n < days) return 'One person could reach it alone.'
  if (n === days) return 'One person doing it every day.'
  const people = Math.ceil(n / days)
  return `${n % days ? 'About ' : ''}${formatNum(people)} people doing it every day.`
}

// The most of an amount or a column: "Most km", "Most reps" for a column with no
// unit to say; a climb by its name, since "Most m" reads as the distance.
function mostWords(col, unit) {
  const label = String(col?.label || '').trim()
  if (label && (!unit || col.dimension === 'elevation')) return `Most ${/^.[A-Z]/.test(label) ? label : label.charAt(0).toLowerCase() + label.slice(1)}`
  return unit ? `Most ${unit}` : 'Most in total'
}

/* A challenge won on days (D-67; the rules are utils/challengeStreaks.js'). */

/** What its figures count, with the word: "1 day", "5 weeks"; null for a challenge that isn't won on days. */
export function streakFigure(v) {
  const rule = streakRule(v)
  return rule && ((n) => plural(Math.round(Number(n) || 0), PERIOD[rule.freq]))
}

/** Your own figure as it is said alone: "12 days in a row", "3 weeks"; null for a challenge that isn't won on days. */
export function streakReading(v) {
  const fig = streakFigure(v)
  return fig && ((n) => (streakRule(v).by === 'run' && Math.round(Number(n)) > 1 ? `${fig(n)} in a row` : fig(n)))
}

/** When a week or a month counts: "A week counts with 3 days done."; '' for days, which say it themselves. */
export function periodRule(v) {
  const rule = streakRule(v)
  return !rule || rule.freq === 'daily' ? '' : `A ${PERIOD[rule.freq]} counts with ${plural(rule.need, 'day')} done.`
}

/**
 * How your own run stands while it goes on, under your figure: "5 days in a
 * row now.", "5 days in a row so far. Today is still to do.", "2 of 3 days
 * this week.", "This week counts.". '' where the figure has said it, and once
 * it is over.
 */
export function streakNote(status) {
  const st = status?.streak
  if (!st?.now) return ''
  const { rule, now } = st
  const noun = PERIOD[rule.freq]
  const run = rule.by === 'run' && st.going > 0 ? `${plural(st.going, noun)} in a row` : ''
  if (rule.freq === 'daily') {
    if (!run || rule.by !== 'run') return now.met ? '' : 'Today is still to do.'
    // The run that is going is the longest: the figure says how long.
    if (now.met) return st.going === st.value ? 'Still going.' : `${run} now.`
    return st.going === st.value ? 'Still going. Today is still to do.' : `${run} so far. Today is still to do.`
  }
  const here = `this ${noun}`
  if (now.met) return `T${here.slice(1)} counts${run && st.going < st.value ? `, ${run} now` : ''}.`
  const got = `${now.done} of ${plural(now.need, 'day')} ${here}`
  return now.done + now.left < now.need ? `${got}, with too few left for it to count.` : `${got}.`
}

/**
 * What wins, in words: "Most km", "Reach 100 km", "Reach 10,000 km together",
 * "Longest streak", "Most 3-day weeks", "Most time", "Most entries", "Highest average", "Most steps
 * done", "Track together".
 */
export function whatWords(v) {
  if (!v) return 'Track together'
  if (v.substrate === 'project') return 'Most steps done'
  const g = v.goal
  if (!g?.type) return 'Track together'
  const u = challengeUnit(v)
  if (g.type === 'streak') return streakWords(v)
  if (g.type === 'reach') {
    const down = g.direction === 'decrease'
    if (hasShared(v)) return `Reach ${sharedWords(v)} together`
    if (hasTarget(v)) return `${down ? 'Get down to' : 'Reach'} ${targetWords(v)}`
    if (g.aggregation === 'mean' && !countsEntries(v)) return down ? 'Lowest average' : 'Highest average'
    if (down) return u ? `Least ${u}` : 'Lowest total'
    if (countsEntries(v)) return workoutSport(v) ? `Most ${workoutSport(v).plural}` : v.substrate === 'dataset' ? 'Most rows' : 'Most entries'
    if (v.substrate === 'time' || movingGoal(v)) return 'Most time'
    if (tpl(v).inputMethod === 'toggle') return 'Most days'
    return mostWords(boundColumn(v), u)
  }
  if (g.type === 'limit') {
    if (!hasTarget(v)) return 'Most days without'
    const per = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }[g.cadence?.frequency] || 'day'
    return `Under ${targetWords(v)} a ${per}`
  }
  if (g.type === 'range') return 'Stay in range'
  return 'Track together'
}

/**
 * The rule with its window: "Most km in October", "Reach 100 km between 1 and
 * 30 November" (a target reads its bounds, as D14 draws it; "between November
 * 1 and 30" where the reader's locale puts the month first, `dayRange`),
 * "Longest streak between 3 and 17 October", "Most km until 31 October".
 */
export function ruleLine(v) {
  const what = whatWords(v)
  const start = saidDay(v?.startDate)
  const end = saidDay(v?.endDate)
  if (start && end) {
    if (wholeMonth(v) && !hasTarget(v)) return `${what} in ${monthOf(start)}`
    const [from, to] = dayRange(start, end)
    return `${what} between ${from} and ${to}`
  }
  if (end) return `${what} until ${dayMonth(end)}`
  if (start) return `${what} from ${dayMonth(start)}`
  return what
}

/**
 * D13's line under the name: "Most km in October. Ends Saturday 31 October."
 * Each date is said once (spec 7): the second sentence carries the day that
 * matters now (when it starts, ends or ended), so the rule names only the
 * other end: "Reach 400 km from 20 September. Ends Tuesday 20 October.",
 * "Reach 100 km in November. Starts Sunday 1 November."
 */
export function ruleSentence(v, now = new Date()) {
  const phase = phaseOf(v, now)
  const start = saidDay(v?.startDate)
  const end = saidDay(v?.endDate)
  const what = whatWords(v)
  const month = start && end && wholeMonth(v) ? ` in ${monthOf(start)}` : ''
  if (phase === 'upcoming' && start) return `${what}${month || (end ? ` until ${dayMonth(end)}` : '')}. Starts ${longDay(start)}.`
  if (end) return `${what}${month || (start ? ` from ${dayMonth(start)}` : '')}. ${phase === 'ended' ? 'Ended' : 'Ends'} ${longDay(end)}.`
  return `${ruleLine(v)}.`
}

/**
 * D12's row subtitle, "Most km in October · 13 days left", in its two parts
 * (screens/groups/ChallengeLine.jsx keeps the time whole on its line):
 * `{ rule, when, words }`, `words` being the line as it reads.
 */
export function rowLine(v, now = new Date()) {
  const rule = ruleLine(v)
  const when = whenWords(v, now)
  return { rule, when, words: [rule, when].filter(Boolean).join(' · ') }
}

/* ==========================================================================
   Colour and icon
   ========================================================================== */

// A stable label for a challenge nobody's tracker colours: the same challenge
// always reads the same.
function hashLabel(key) {
  let h = 0
  for (const ch of String(key || '')) h = (h * 31 + ch.charCodeAt(0)) >>> 0
  return LABEL_IDS[h % LABEL_IDS.length]
}

/**
 * The label a challenge paints with: its own `color` (or its template's),
 * else the tracker you count it with (D12, D13: Autumn kilometres wears Run's
 * brick), else a stable pick from its address.
 */
export function challengeColor(challenge, tracker = null) {
  const v = challenge?.value || {}
  return labelOf(v.color) || labelOf(tpl(v).color) || (tracker ? labelOf(tracker) || 'grey' : hashLabel(challenge?.uri || v.name))
}

/**
 * The tracker a challenge takes its colour from: the one you count it with,
 * else the first of yours that could count (so it keeps its colour when you
 * leave), else none.
 */
export function colorTrackerFor(challenge, tracker, trackers, spaceOf) {
  if (tracker) return tracker
  if (!challenge?.value?.substrate) return null
  return compatibleTrackers(challenge, trackers, spaceOf)[0] || null
}

/** The emoji a challenge row leads with: the trophy for a race, the tracker's own for a streak (D12, D-37) or one everyone reaches together. */
export function challengeEmoji(v, trackerEmoji = null) {
  return (v?.goal?.type === 'streak' || hasShared(v)) && trackerEmoji ? trackerEmoji : TROPHY_EMOJI
}

/* ==========================================================================
   Ranks, not names (spec 2.5)
   ========================================================================== */

/** How a board orders: 'desc' (most first), 'asc' (least first) or 'progress'. */
export function rankOrder(v) {
  const g = v?.goal
  if (!g?.type || v?.substrate === 'project') return 'desc'
  if (g.type === 'limit') return hasTarget(v) ? 'asc' : 'desc'
  if (g.type === 'reach' && g.direction === 'decrease') return 'asc'
  if (g.type === 'range') return 'progress'
  return 'desc'
}

const num = (x) => (Number.isFinite(Number(x)) && x !== null && x !== '' ? Number(x) : null)

/**
 * Rank a board: rows `[{ id, current, progress?, you? }]` (real numbers) →
 * a sorted copy, each with `rank` (ties share one, as "1, 2, 2, 4"). Rows
 * with nothing to read go last.
 */
export function rankRows(rows, v) {
  const order = rankOrder(v)
  const key = (r) => (order === 'progress' ? num(r.progress) : num(r.current))
  const sorted = (rows || [])
    .map((r, i) => ({ r, i }))
    .sort((a, b) => {
      const ka = key(a.r)
      const kb = key(b.r)
      if (ka == null && kb == null) return a.i - b.i
      if (ka == null) return 1
      if (kb == null) return -1
      if (ka === kb) return a.i - b.i
      return order === 'asc' ? ka - kb : kb - ka
    })
    .map((x) => x.r)
  let rank = 0
  let prev
  return sorted.map((r, i) => {
    const k = key(r)
    if (i === 0 || k !== prev || k == null) rank = i + 1
    prev = k
    return { ...r, rank }
  })
}

/**
 * Rank a board of which only the top was read (services/challengeService.js):
 * `of` is how many are on the whole of it, `place` where you stand when you
 * are past the ones read. Your row says both (`rank`, `of`), and stays off
 * where your place couldn't be read: last of the ones read isn't last of all.
 * A board read whole is rankRows'.
 */
export function rankPage(rows, v, { of = 0, place = null } = {}) {
  const ranked = rankRows(rows, v)
  const others = ranked.filter((r) => !r.you).length
  if (!(of > others + 1)) return ranked
  const i = ranked.findIndex((r) => r.you)
  if (i < 0) return ranked
  const you = ranked[i]
  // Someone who was read stands after you, or level: your rank is the board's.
  const among = i < ranked.length - 1 || (i > 0 && ranked[i - 1].rank === you.rank)
  if (!among && place == null) return ranked.filter((r) => !r.you)
  return ranked.map((r) => (r.you ? { ...r, rank: among ? r.rank : Math.max(r.rank, place), of } : r))
}

/**
 * A board's ranked rows as ui/Standings rows: rank, name (yours is "You"),
 * the figure, the bar's fraction of the leader. A figure that couldn't be read
 * has no value and no bar (`fraction` null), and never counts as the leader's.
 * `hrefFor(did, row)` links a member's row (none for yours); `notes`, a
 * Map(id → words), puts a line under a row's figure (where each stands
 * against the pace, utils/challengeLines.js#paceStandings). A count of days,
 * weeks or months has its word as the row's `unit`, for who hears the board.
 */
export function boardRows(ranked, v, { hrefFor = null, notes = null } = {}) {
  const rows = ranked || []
  const order = rankOrder(v)
  const vals = rows.map((r) => num(r.current)).filter((n) => n != null)
  const top = vals.length ? (order === 'asc' ? Math.min(...vals) : Math.max(...vals)) : 0
  const counted = streakFigure(v)
  const fmt = fmtFor(v, counted ? 'streak' : 'reach')
  return rows.map((r) => {
    const cur = num(r.current)
    const fraction = cur == null ? null : order === 'asc' ? (cur > 0 ? top / cur : 1) : top > 0 ? cur / top : 0
    return {
      id: r.id || r.did,
      rank: r.rank,
      name: r.you ? 'You' : r.name || 'A member',
      value: cur == null ? '' : fmt(cur),
      fraction: fraction == null ? null : Math.max(0, Math.min(1, fraction)),
      you: !!r.you,
      href: r.you || !r.did || !hrefFor ? undefined : hrefFor(r.did, r),
      ...(counted && cur != null ? { unit: counted(cur).replace(/^\S+ /, '') } : null),
      ...(notes?.get(r.id || r.did) ? { note: notes.get(r.id || r.did) } : null),
    }
  })
}

/** How a board's figures read in a sentence: `{ fmt, unit }`, one that counts days, weeks or months with its word in the figure ("3 weeks"). */
export function boardFormat(v) {
  const fmt = streakFigure(v) || (daysClean(v) ? (n) => plural(Math.round(Number(n) || 0), 'day') : null)
  return fmt ? { fmt, unit: '' } : { fmt: fmtFor(v, 'reach'), unit: challengeUnit(v) }
}

/**
 * The gap in ranks, never names: "4.4 km to 2nd", "6.3 km ahead of 2nd",
 * "Level with 2nd", "Level with 1st" when everyone shares 1st; '' alone or not
 * on the board. It is to the nearest figure that could be read. `over`: it has
 * ended, so there is no getting there: "4.4 km behind 2nd".
 */
export function gapWords(ranked, v, { over = false } = {}) {
  // Nobody is ahead of anybody in one everyone reaches together.
  if (hasShared(v)) return ''
  const { fmt, unit } = boardFormat(v)
  const rows = (ranked || []).filter((r) => num(r.current) != null)
  const i = rows.findIndex((r) => r.you)
  if (i < 0) return ''
  const mine = num(rows[i].current)
  const u = unit && v?.substrate !== 'time' ? ` ${unit}` : ''
  // A measured gap is the difference of what each figure reads as, never a
  // base gap converted (°F is affine: a 2 °C gap reads 3.6 °F). Whether two
  // are level is still the record figures'.
  const o = u && !daysClean(v) ? measure(v) : null
  const gapText = (a, b) => {
    if (!o) return fmt(Math.abs(a - b))
    const t = tpl(v)
    return displayNumberText(t, Math.abs((recordToDisplay(t, a, o) ?? 0) - (recordToDisplay(t, b, o) ?? 0)), o)
  }
  if (rows[i].rank === 1) {
    const next = rows.find((r, j) => j !== i && r.rank > 1) || rows.find((r, j) => j !== i)
    if (!next) return ''
    const other = num(next.current)
    const gap = Math.abs(mine - other)
    return gap > 0 && next.rank > 1 ? `${gapText(mine, other)}${u} ahead of ${ordinal(next.rank)}` : `Level with ${ordinal(next.rank)}`
  }
  const above = [...rows.slice(0, i)].reverse().find((r) => r.rank < rows[i].rank)
  if (!above) return ''
  const other = num(above.current)
  const gap = Math.abs(other - mine)
  return gap > 0 ? `${gapText(other, mine)}${u} ${over ? 'behind' : 'to'} ${ordinal(above.rank)}` : `Level with ${ordinal(above.rank)}`
}

/* ==========================================================================
   Your standing without a board
   ========================================================================== */

/**
 * What a row and the hero read for you: `{ strong, rest }`.
 *   - on a board: your rank, "3rd" "of 6" (never in one everyone reaches
 *     together, which reads what you have added: "47.6" "km");
 *   - won on days: "12" "days in a row", or "3" "of 5 weeks" where the most
 *     of them wins;
 *   - a target: "47.6" "of 100 km"; no target: "47.6" "km".
 * Null when there is nothing to read (not joined, nothing loaded), and for
 * a tracker that stopped counting (P8.3: its column went private,
 * challenge.js#challengeProgressFor's `stopped`), which reads no figure.
 */
export function standingFor({ v, status = null, board = null } = {}) {
  if (status?.stopped) return null
  const you = (board || []).find((r) => r.you)
  if (you && board.length > 1 && !hasShared(v)) return { strong: ordinal(you.rank), rest: `of ${you.of ?? board.length}`, kind: 'rank' }
  if (!status || status.indeterminate) return null
  if (status.streak) {
    const { rule, value, total } = status.streak
    const noun = PERIOD[rule.freq]
    const [strong, rest] = plural(value, noun).split(' ')
    if (rule.by === 'run') return { strong, rest: value > 1 ? `${rest} in a row` : rest, kind: 'run' }
    return { strong, rest: total ? `of ${plural(total, noun)}` : rest, kind: 'periods' }
  }
  if (v?.substrate === 'project') {
    if (!Number.isFinite(Number(status.current))) return null
    return { strong: String(status.current), rest: `of ${plural(Number(status.target) || 0, 'step')}`, kind: 'steps' }
  }
  const cur = num(status.current)
  if (cur == null) return null
  const o = measure(v)
  // A measured challenge's days-clean figure is a count of days, not an amount.
  const days = !!o && status.unit === 'days'
  const fmt = fmtFor(v, days ? 'days' : status.type)
  const unit =
    v?.substrate === 'time' ? '' : days ? 'days' : challengeUnit(v) || (countsEntries(v) ? entryNouns(v)[1] : '')
  if (hasTarget(v) && status.type === 'reach') {
    // The target as the rule writes it ("of 400 km", not "of 400.0 km"): a
    // figure you reach shows its decimals, the round goal doesn't.
    const tgt = num(status.target) ?? 0
    const target = o ? measuredFigure(tpl(v), tgt, { ...o, bare: true, trim: true }) : v?.substrate === 'number' ? formatNum(tgt) : fmt(tgt)
    return { strong: fmt(cur), rest: `of ${target}${unit ? ` ${unit}` : ''}`, kind: 'target' }
  }
  return { strong: fmt(cur), rest: averages(v) ? `${unit} on average`.trim() : unit, kind: 'total' }
}

/**
 * What the AppView's public board (sql/039) measures for a challenge, when it
 * measures what this app scores you by:
 *   - 'total': what adds up over the window (an amount, a time, a list's
 *     entries, a form's rows or one of its columns, a project's steps done);
 *   - 'mean': the average (a rating's "Highest average");
 *   - 'run' and 'periods': one won on days, by the longest run or by how many
 *     days, weeks or months count (utils/challengeStreaks.js);
 *   - null: a latest value, a limit, a range, a form's worked-out total, a
 *     time's average, no goal. The view would rank a different figure than
 *     yours, so the challenge shows your own.
 */
export function boardMeasure(v) {
  const g = v?.goal
  if (v?.substrate === 'project') return 'total'
  if (!g?.type || !['number', 'time', 'list', 'dataset'].includes(v.substrate)) return null
  if (g.type === 'streak') return streakRule(v).by
  if (g.type !== 'reach') return null
  if (v.substrate === 'list') return !g.aggregation || g.aggregation === 'sum' || g.basis === 'count' ? 'total' : null
  if (v.substrate === 'dataset') return g.basis === 'count' || (g.basis === 'field' && g.aggregation === 'sum') ? 'total' : null
  if (g.basis === 'count') return null
  if (g.aggregation === 'mean') return v.substrate === 'number' ? 'mean' : null
  return g.aggregation === 'sum' ? 'total' : null
}

const WON_ON_DAYS = new Set(['run', 'periods'])

/**
 * Does a challenge's board need a view newer than the first (sql/036 for a
 * form, a project and an average, sql/039 for one won on days)? The read then
 * asks for the `measure` column only those have, and where there is none the
 * board reads as not online.
 */
export const newerBoard = (v) => !!boardMeasure(v) && (v.substrate === 'dataset' || v.substrate === 'project' || boardMeasure(v) === 'mean' || WON_ON_DAYS.has(boardMeasure(v)))

/**
 * Do a board's rows say what this challenge is won by? The view before sql/039
 * counts the days logged where a run belongs (`measure` 'days'), which nobody
 * should be ranked by: that board isn't online yet.
 */
export function boardSays(rows, v) {
  const m = boardMeasure(v)
  return !WON_ON_DAYS.has(m) || (rows || []).every((r) => r?.measure === m)
}

/**
 * One row of that board as a real figure: the days, weeks or months it is won
 * by, or the total (or the average) in the units its records are stored in,
 * read at their scale: a number's, or the form column's that is added up. A
 * record number (the base unit when the template measures, D-24): the figures
 * convert where they print.
 */
export function boardFigure(row, v) {
  if (!row) return null
  const total = Number(row.total) || 0
  if (WON_ON_DAYS.has(boardMeasure(v))) return total
  if (v?.substrate === 'number') return fromStored(total, recordScale(tpl(v)))
  const col = boundColumn(v)
  return col ? fromStored(total, goalStoredScale(tpl(v), v.goal)) : total
}

/**
 * Your figure on the AppView's board, measured the way it measures everyone:
 * your goal status's `current`. Null when there is no board measure or nothing
 * to read, and for a tracker that stopped counting (`status.stopped`, P8.3).
 */
export function boardSelfValue(v, status = null) {
  return boardMeasure(v) && status && !status.stopped && !status.indeterminate ? num(status.current) : null
}

/** A board row's figure ("47.6", "1h 06m", "12"), from its status. */
export function boardValue(v, status) {
  const cur = num(status?.current)
  if (cur == null) return ''
  return fmtFor(v, measure(v) && status?.unit === 'days' ? 'days' : status?.type)(cur)
}

/** D13's eyebrow: "Public challenge · 6 people", "Circle · 3 people", "Community challenge · 214 people" (`community`: community.js#isCommunity). `kind` is which space it is in (utils/groupKind.js), null for none. */
export function eyebrowFor({ kind = null, community = false, visibility, count = null } = {}) {
  const what = kind ? kindTitle(kind) : community ? 'Community challenge' : visibility === 'unlisted' ? 'Challenge by link' : 'Public challenge'
  return count ? `${what} · ${peopleWords(count)}` : what
}

// What a board won on days counts: "Each person’s longest run of days", "Weeks with 3 days done".
function streakNoun({ by, freq, need }) {
  const noun = PERIOD[freq]
  const done = freq === 'daily' ? `${noun}s` : `${noun}s with ${plural(need, 'day')} done`
  return by === 'periods' ? cap(done) : `The longest run of ${done}`
}

/** The note under a board: "Totals in km, from each person's tracker for this challenge." */
export function boardNote(v) {
  const u = challengeUnit(v)
  const what =
    v?.substrate === 'project'
      ? 'Steps done'
      : streakRule(v)
        ? streakNoun(streakRule(v))
        : v?.substrate === 'time' || movingGoal(v)
          ? 'Totals in hours and minutes'
          : countsEntries(v)
            ? cap(entryNouns(v)[1])
            : `${averages(v) ? 'Averages' : 'Totals'}${u ? ` in ${u}` : ''}`
  return `${what}, from each person’s tracker for this challenge.`
}

/* ==========================================================================
   A group's combined total (D-9)
   ========================================================================== */

/** "361 km together", "12h 40m together", "48 entries together"; '' when it can't be summed. */
export function togetherWords(rows, v) {
  if (!v || v.goal?.type === 'streak' || v.goal?.type === 'range' || v.goal?.aggregation === 'mean' || v.substrate === 'project') return ''
  const vals = (rows || []).map((r) => num(r.status?.current ?? r.current)).filter((n) => n != null)
  if (!vals.length) return ''
  const sum = vals.reduce((a, b) => a + b, 0)
  const fmt = fmtFor(v, 'reach')
  const u = v.substrate === 'time' ? '' : challengeUnit(v) || (countsEntries(v) ? entryNouns(v)[1] : '')
  // A measured sum is read in the viewer's unit, whole ("224 mi together").
  const o = daysClean(v) ? null : measure(v)
  const figure = o ? formatNum(Math.round(recordToDisplay(tpl(v), sum, o) ?? 0)) : v.substrate === 'number' ? formatNum(Math.round(sum)) : fmt(sum)
  return `${figure}${u ? ` ${u}` : ''} together`
}

/* ==========================================================================
   Naming a group to choose it
   ========================================================================== */

const TID_CHARS = '234567abcdefghijklmnopqrstuvwxyz'

/** When a TID record key was made (ms since 1970), or null for anything that isn't one. */
export function tidTime(key) {
  const k = String(key || '')
  if (!/^[2-7a-z]{13}$/.test(k)) return null
  let n = 0n
  for (const c of k) n = (n << 5n) | BigInt(TID_CHARS.indexOf(c))
  const ms = Number(n >> 10n) / 1000
  return Number.isFinite(ms) && ms > 0 ? Math.floor(ms) : null
}

/**
 * Your groups as choices, each named so no two read the same: its name, else
 * "A circle"; where two would read the same, the day each was made
 * ("Crew, made 3 October", from its TID key), else a number.
 *   groups: [{ uri, name, skey? }] → [{ value: uri, label }]
 */
export function groupChoices(groups = []) {
  const base = (g) => String(g?.name || '').trim() || NAMELESS_CIRCLE
  const counts = new Map()
  for (const g of groups) counts.set(base(g), (counts.get(base(g)) || 0) + 1)
  const made = (g) => {
    const t = tidTime(g?.skey ?? String(g?.uri || '').split('/').pop())
    return t ? `made ${new Date(t).toLocaleDateString(undefined, { day: 'numeric', month: 'long' })}` : ''
  }
  const labels = groups.map((g) => (counts.get(base(g)) > 1 && made(g) ? `${base(g)}, ${made(g)}` : base(g)))
  // Still alike (made the same day, or no date): number them in order.
  const seen = new Map()
  const total = new Map()
  for (const l of labels) total.set(l, (total.get(l) || 0) + 1)
  return groups.map((g, i) => {
    const l = labels[i]
    if (total.get(l) < 2) return { value: g.uri, label: l }
    const n = (seen.get(l) || 0) + 1
    seen.set(l, n)
    return { value: g.uri, label: `${l} (${n})` }
  })
}

/** D12's group row: "3 members · 361 km together". */
export function groupLine({ members = null, together = '', running = '' } = {}) {
  return [members ? memberWords(members) : '', together || running].filter(Boolean).join(' · ')
}

/* ==========================================================================
   Joining (decision D-3)
   ========================================================================== */

const nameOf = (t) => t?.value?.name || 'this tracker'

/** Is the challenge open to join today (not over)? */
export const joinable = (v, now = new Date()) => !!v?.substrate && phaseOf(v, now) !== 'ended' && v.substrate !== 'game'

/**
 * Is a public challenge invite only, without you on its list? Its board
 * counts only the people on the allowlist (sql/020), so joining would put you
 * on no board. A group's challenge is its members (no allowlist check).
 */
export function notInvited(challenge, viewerDid) {
  if (spaceOfUri(challenge?.uri)) return false
  const allow = Array.isArray(challenge?.value?.allowlist) ? challenge.value.allowlist : []
  return allow.length > 0 && !(viewerDid && allow.includes(viewerDid))
}

/**
 * The main action's words on a challenge page, naming the tracker where the
 * tracker page's own words don't (its name is that page's title): "Start
 * Reading", "Stop Reading", "Add a note to Garden log", "Unarchive Run".
 * "Log Run", "Mark Tiles done", "Add a book" and "Log a film" already say
 * what they act on.
 */
export function actionWords(main, name) {
  if (!main?.label) return ''
  const n = String(name || '').trim()
  if (!n || main.label.includes(n) || main.kind === 'milestone' || main.kind === 'support' || main.kind === 'library') return main.label
  if (main.kind === 'start' || main.kind === 'stop' || main.kind === 'unarchive') return `${main.label} ${n}`
  if (main.label === 'Add a note') return `Add a note to ${n}`
  if (main.label === 'Pick one') return `Pick one for ${n}`
  if (main.label === 'Write an entry') return `Write in ${n}`
  return `${main.label}: ${n}`
}

/**
 * Why your tracker can count (D14): "What you log in Run from 1 October
 * counts, so you log once. It’s public and uses km, so it qualifies." A
 * measured challenge matches on what is measured, whatever unit each person
 * reads ("It’s public and measures distance"). `kind` is which space the
 * challenge is in, where it is in one (utils/groupKind.js).
 */
export function qualifyWords(challenge, tracker, { kind } = {}) {
  const v = challenge?.value || {}
  const o = measure(v)
  const dim = o ? measureFor(tpl(v), o)?.dimension : null
  const u = challengeUnit(v)
  const counts = countsWords(v, tracker)
  // One of yours from outside the group (D-57): it keeps who can see it.
  if (homeOf(challenge) && !spaceOfUri(tracker?.uri)) return `${counts} ${staysWords(tracker)}`
  const where = homeOf(challenge) ? `It’s in this ${kindWord(kind)}` : 'It’s public'
  const how = dim ? ` and measures ${DIMENSIONS[dim].label.toLowerCase()}` : u ? ` and uses ${u}` : ' and is set up the same way'
  return `${counts} ${where}${how}, so it qualifies.`
}

// Two that fill themselves in from the same records.
const countsSame = (a, b) => !!a?.collection && !!b?.collection && connectionDefinition(a) === connectionDefinition(b)

// Those that count what the challenge counts first, the rest as they come.
const sameFirst = (list, connection) => (connection?.collection ? [...list.filter((t) => countsSame(t.value?.connection, connection)), ...list.filter((t) => !countsSame(t.value?.connection, connection))] : list)

// May it be picked for you? Not one you keep off your profile; one in the group is the group's already.
const offered = (t, spaceOf) => !!spaceOf?.(t) || t.value?.visibility === 'public'

// Your other trackers, for a yes or no won on days (D-67): one card for all of
// them, `others` what it picks from. null where there are none.
function otherOption(challenge, trackers, spaceOf) {
  const others = dayTrackers(challenge, trackers, spaceOf).map((t) => ({ value: t.uri, label: nameOf(t), tracker: t }))
  return others.length ? { value: OTHER, title: 'Another of your trackers', description: 'A day counts when anything is logged in it.', others } : null
}

/** That card's value; what it stands for is the address of the tracker picked in it. */
export const OTHER = 'other'

/** The tracker a pick names among `options` (an option's own, or one of an option's `others`), or null. */
export function pickedTracker(options, value) {
  for (const o of options || []) {
    const t = o.others ? o.others.find((x) => x.value === value)?.tracker : o.value === value ? o.tracker : null
    if (t) return t
  }
  return null
}

/** The card a pick is on: its own, or the one that holds it. */
export const cardOf = (options, value) => (options || []).find((o) => o.value === value || o.others?.some((x) => x.value === value))?.value ?? value

/** What picking a card picks: what it stands for, or the first of the ones it holds. */
export const pickOn = (options, card) => (options || []).find((o) => o.value === card)?.others?.[0].value ?? card

// The space a challenge is in (a draft's has no uri yet, only its `space`), or null.
const homeOf = (challenge) => challenge?.space || spaceOfUri(challenge?.uri) || null

// "What you log in Run from 1 October counts, so you log once."
function countsWords(v, tracker) {
  const start = saidDay(v?.startDate)
  const from = start ? ` from ${dayMonth(start)}` : ''
  // One that fills itself in is never logged.
  if (tracker?.value?.connection?.collection) return `What’s in ${nameOf(tracker)}${from} counts.`
  return `What you log in ${nameOf(tracker)}${from} counts, so you log once.`
}

// A group is private and the tracker isn't: what it logs stays where it is.
const staysWords = (tracker) => (tracker?.value?.visibility === 'public' ? 'It stays public, not only for members.' : 'It stays off your profile, not only for members.')

/** Where a template's connection counts from, as a place of yours: "your Bookhive", "your Bluesky posts", "your own records", "records that name you" (D-69); '' without one. */
export function countsFrom(connection) {
  if (!connection?.collection) return ''
  const lib = libraryById(libraryOfConnection(connection))
  if (lib) return `your ${lib.app}`
  const known = knownSource(connection)
  return known ? `your ${known.name}` : isLinked(connection) ? 'records that name you' : 'your own records'
}

/**
 * "Starts empty, set up exactly like everyone else’s." plus the check-in it
 * would join (D14). One that counts another app's records fills itself in
 * from your own instead, from the day the challenge starts (D-57).
 */
export function copyWords({ alsoAsks = '', connection = null, group = false } = {}) {
  // Books, Films and Coffee are never kept in a group's space (D-31), so a new one is yours, off your profile.
  if (connection?.collection) return `Fills itself in from ${countsFrom(connection)}${group && libraryOfConnection(connection) ? ', off your profile' : ''}.`
  const base = 'Starts empty, set up exactly like everyone else’s.'
  return alsoAsks ? `${base} Your check-in would ask for it as well as ${alsoAsks}.` : base
}

// What the board shows of you, in a few words: "October km", "your km".
function boardScope(v) {
  const u = challengeUnit(v)
  if (streakRule(v)) return `your ${PERIOD[streakRule(v).freq]}s`
  if (v?.substrate === 'time' || movingGoal(v)) return wholeMonth(v) ? `${monthOf(dayOf(v.startDate))} time` : 'your time'
  if (u) return wholeMonth(v) ? `${monthOf(dayOf(v.startDate))} ${u}` : `your ${u}`
  return 'your progress'
}

/**
 * The one privacy sentence of the join sheet: "Joining is public: your name
 * and November km show on the board. Leave any time; what you log stays
 * yours." In a group: the members see it (the screen adds the not-encrypted
 * sentence).
 */
export function joinSentence(challenge) {
  const v = challenge?.value || {}
  const scope = boardScope(v)
  if (spaceOfUri(challenge?.uri)) return `Joining shows your name and ${scope} to the other members. Leave any time; what you log stays yours.`
  return `Joining is public: your name and ${scope} show on the board. Leave any time; what you log stays yours.`
}

/**
 * The join sheet's model: the trackers that can count as they are (D-3:
 * `compatibleTrackers`), the default choice (the first of them, else a copy:
 * 'copy'), and the check-in a copy would join.
 *
 * `checkins` are the setup's check-ins `[{ id, name, trackers }]`. A copy of a
 * public challenge is offered to the check-in that already asks for a
 * compatible tracker (so the sheet can say it would ask twice), else the first
 * one. A copy inside a space never joins a check-in (check-ins are public),
 * nor does one that fills itself in (there is nothing to ask).
 *
 * A yes or no won on days takes any other tracker of yours too, in one last
 * option that holds them (`others`; `pickedTracker`, `cardOf`, `pickOn`).
 *
 * The default is the first of yours, one that counts the same records before
 * any other; one kept off your profile is offered and never the default, since
 * the board says what it holds (D-57).
 */
export function joinModel(challenge, trackers, { spaceOf, checkins = [], kind } = {}) {
  const compatible = sameFirst(compatibleTrackers(challenge, trackers, spaceOf), templateConnection(challenge?.value))
  const own = compatible.map((t) => ({ value: t.uri, tracker: t, title: `Your ${nameOf(t)} tracker`, description: qualifyWords(challenge, t, { kind }) }))
  const other = otherOption(challenge, trackers, spaceOf)
  const options = other ? [...own, other] : own
  const inSpace = !!homeOf(challenge)
  const connection = templateConnection(challenge?.value)
  let checkin = null
  let alsoAsks = ''
  if (!inSpace && !connection) {
    const list = (checkins || []).filter((c) => c && typeof c.id === 'string')
    const holding = list.find((c) => compatible.some((t) => (c.trackers || []).includes(t.uri)))
    const pick = holding || list[0] || null
    if (pick) {
      checkin = { id: pick.id, name: pick.name || '' }
      if (holding) alsoAsks = nameOf(compatible.find((t) => (holding.trackers || []).includes(t.uri)))
    }
  }
  return {
    options,
    defaultValue: own.find((o) => offered(o.tracker, spaceOf))?.value || 'copy',
    copy: { title: 'A new tracker for this', description: copyWords({ alsoAsks, connection, group: inSpace }) },
    checkin,
  }
}

/** "Add it to the Evening check-in". */
export function checkinWords(checkin) {
  const n = String(checkin?.name || '').trim()
  return n ? `Add it to the ${n} check-in` : 'Add it to a check-in'
}

/* ==========================================================================
   Once it is over (D-67)
   ========================================================================== */

// A figure everyone aims for, and whether one of them got to it.
const raceTo = (v) => v?.goal?.type === 'reach' && hasTarget(v)
const gotThere = (v, n) => n != null && (v.goal.direction === 'decrease' ? n <= targetNumber(v) : n >= targetNumber(v))

/**
 * How an ended challenge came out, as a line under a board row's figure:
 * Map(id → "Won" | "Won, tied" | "Reached it"). A target is everyone's own, so
 * whoever got there did; any other way has whoever is 1st. Nobody won with
 * nothing to show (where the least is 1st, that is whoever never logged), on a
 * board of one, where there was no goal, by a limit or a range, whose figure
 * is the day's and not the challenge's, or in one everyone reaches together.
 */
export function resultNotes(ranked, v) {
  const out = new Map()
  const rows = (ranked || []).filter((r) => num(r.current) != null)
  if (hasShared(v)) return out
  if (raceTo(v)) {
    for (const r of rows) if (gotThere(v, r.current)) out.set(r.id, 'Reached it')
    return out
  }
  const type = v?.goal?.type
  const first = (type && type !== 'limit' && type !== 'range') || v?.substrate === 'project' ? rows.filter((r) => r.rank === 1) : []
  if (rows.length < 2 || !first.length || !(Number(first[0].current) > 0)) return out
  for (const r of first) out.set(r.id, first.length > 1 ? 'Won, tied' : 'Won')
  return out
}

/** The same for you, as a sentence under your place: "You won."; '' for anyone else. `status`: your own figure, where there is no board. */
export function resultLine(ranked, v, status = null) {
  const you = (ranked || []).find((r) => r.you)
  const note = you ? resultNotes(ranked, v).get(you.id) : raceTo(v) && gotThere(v, num(status?.current)) ? 'Reached it' : ''
  return { Won: 'You won.', 'Won, tied': 'You tied for 1st.', 'Reached it': 'You reached it.' }[note] || ''
}

/* ==========================================================================
   Starting one
   ========================================================================== */

/**
 * What a new challenge can count, in New tracker's words: every kind but a game,
 * which a challenge's record can't describe (its `substrate` list is closed).
 * The first five need no more than a unit. One with `own` has more to set up
 * than that, so it is a New tracker draft of its own (`draft.make`, edited with
 * New tracker's editors: utils/challengeMake.js), and what it makes is passed in
 * as `draft.built`, which reads as a tracker of yours does.
 */
export const SCRATCH_KINDS = [
  { id: 'amount', title: 'An amount', sub: 'Km run, pages read', icon: 'amount', substrate: 'number', inputMethod: 'value' },
  { id: 'count', title: 'A count', sub: 'Glasses, push-ups', icon: 'count', substrate: 'number', inputMethod: 'counter' },
  { id: 'yesno', title: 'Yes or no', sub: 'Meditated, no sugar', icon: 'yesNo', substrate: 'number', inputMethod: 'toggle' },
  { id: 'time', title: 'Time spent', sub: 'Reading, practice', icon: 'time', substrate: 'time', inputMethod: 'clock' },
  { id: 'notes', title: 'Entries', sub: 'Letters, walks', icon: 'notes', substrate: 'list', inputMethod: 'note' },
  { id: 'rating', title: 'A rating', sub: 'Mood, energy', icon: 'rating', own: true },
  { id: 'workout', title: 'A workout', sub: 'Runs, rides, swims', icon: 'run', own: true },
  { id: 'form', title: 'A form', sub: 'Lifts, meals', icon: 'form', own: true },
  { id: 'project', title: 'A project', sub: 'Same steps for all', icon: 'project', own: true },
  { id: 'books', title: 'Books', sub: 'Kept in Bookhive', icon: 'book', own: true },
  { id: 'films', title: 'Films', sub: 'Kept in Popfeed', icon: 'film', own: true },
  { id: 'coffee', title: 'Coffee', sub: 'Kept in Arabica', icon: 'cup', own: true },
  { id: 'auto', title: 'From another app', sub: 'Posts, songs played', icon: 'plug', own: true },
]

const KIND_BY_ID = Object.fromEntries(SCRATCH_KINDS.map((k) => [k.id, k]))

/** One of those by id, or null. */
export const scratchKind = (id) => (Object.hasOwn(KIND_BY_ID, String(id)) ? KIND_BY_ID[id] : null)

/**
 * Your trackers a challenge can be built from: live, a challenge substrate,
 * not a game. One that fills itself in from another app (Books, teal.fm
 * plays) is an amount like any other, and its template says what it counts
 * (D-57), so everyone's fills itself in.
 */
export function sourceTrackers(trackers) {
  return (trackers || []).filter((t) => !isReadOnly(t) && CHALLENGE_SUBSTRATES.includes(substrateOf(t)))
}

/** What a draft takes its setup from, as a tracker: the one picked, or what a kind with its own setup makes (`draft.built`); null for the others. */
export function draftSource(draft, trackers = []) {
  if (draft?.source === 'tracker') return (trackers || []).find((x) => x.uri === draft.trackerUri) || null
  return draft?.source === 'scratch' && scratchKind(draft.kind)?.own ? draft.built || null : null
}

// A workout's figures that add up; its heart rates and its cadence don't.
const ADDS_UP = new Set(['distance', 'moving', 'elevation', 'calories'])

/**
 * What a form or a workout can be raced on: `[{ value, label }]`, its rows ('')
 * or one of its columns added up, and the first is what it starts on. A
 * workout's distance leads; a form's rows do. A column kept in a private space
 * is never one (P8.3: no board may read it). [] for anything else.
 */
export function countChoices(tracker) {
  if (!tracker || substrateOf(tracker) !== 'dataset') return []
  const v = tracker.value || {}
  const workout = isWorkout(tracker)
  const rows = { value: '', label: workout ? cap(sportOf(tracker).plural) : 'Rows' }
  const columns = (Array.isArray(v.fields) ? v.fields : [])
    .filter((f) => f?.key && (workout ? ADDS_UP.has(f.key) : ['number', 'duration'].includes(f.type || 'number')))
    .filter((f) => !challengeCountProblem(tracker, { basis: 'field', key: f.key }))
    .map((f) => ({ value: f.key, label: String(f.label || '').trim() || f.key }))
  const distance = workout ? columns.find((c) => c.value === 'distance') : null
  return distance ? [distance, rows, ...columns.filter((c) => c !== distance)] : [rows, ...columns]
}

/** Which of those a draft counts: what was picked while it is still one, else the first. */
export function draftCount(draft, tracker) {
  const list = countChoices(tracker)
  return (list.find((c) => c.value === draft?.count) || list[0])?.value ?? ''
}

// What a tracker counts, as a metric; `count` is the column a form is raced on.
function metricOfTracker(t, count = '') {
  const v = t.value || {}
  const column = count ? (v.fields || []).find((f) => f?.key === count) : null
  const at = column ? { field: count } : {}
  const holder = column || v
  const out = { substrate: substrateOf(t), inputMethod: inputMethodOf(t) || null, unit: String(holder.unit || '').trim(), scale: clamp6(holder.scale), rating: column ? null : v.rating || null }
  const dim = measureFor(t, at)?.dimension
  if (dim) {
    const base = measureFields(dim)
    out.unit = base.unit
    out.scale = base.scale
    out.dimension = dim
  }
  // A workout's count reads in its sport's nouns ("Most runs"); only the
  // words read these, never the record (challengeFields' template does).
  if (isWorkout(t)) {
    out.entryMode = 'workout'
    const sport = storedSportOf(t)
    if (sport) out.sport = sport
  }
  if (column) {
    const { visibility: _v, unitOverride: _pin, ...bare } = column
    out.column = { ...bare, label: String(column.label || '').trim() || count }
    if (isMovingField(t, column)) out.moving = true
  }
  return out
}

/**
 * The metric a draft counts: `{ substrate, inputMethod, unit, scale, rating }`,
 * from what it takes its setup from (`draftSource`) or the simple kind picked;
 * null until one is chosen. A measured one (D-24) also names its `dimension`,
 * and its unit and scale are the dimension's base ones (what the template
 * stores); the key is there only when it measures. One built from a workout
 * (D-28) also names `entryMode: 'workout'` and its `sport` (when it has one).
 * A form or a workout raced on a column (`draftCount`) names the `column`, its
 * unit, scale and dimension the column's; `moving` for a moving time.
 */
export function metricOf(draft, trackers = []) {
  const d = draft || {}
  const from = draftSource(d, trackers)
  if (from) return metricOfTracker(from, draftCount(d, from))
  if (d.source !== 'scratch') return null
  const k = scratchKind(d.kind)
  if (!k || k.own) return null
  // Only an amount measures (a counter never does).
  if (k.inputMethod === 'value' && isDimension(d.dimension)) {
    const base = measureFields(d.dimension)
    return { substrate: k.substrate, inputMethod: k.inputMethod, unit: base.unit, scale: base.scale, rating: null, dimension: base.dimension }
  }
  const amount = k.inputMethod === 'value' || k.inputMethod === 'counter'
  return {
    substrate: k.substrate,
    inputMethod: k.inputMethod,
    unit: amount ? String(d.unit || '').trim() : '',
    scale: k.inputMethod === 'value' ? clamp6(d.scale) : 0,
    rating: null,
  }
}

const countsMetric = (m) => m?.substrate === 'list' || (m?.substrate === 'dataset' && !m.column)
const timeMetric = (m) => m?.substrate === 'time' || !!m?.moving

// A measured metric as the bare spec the figures adapter reads, and where in
// it: no uri, so the viewer's own system and never a pin (a template never
// pins). A column's reads through its form, so a swim's distance is in metres.
const metricSpec = (m) =>
  m.column
    ? [{ inputMethod: 'form', ...(m.entryMode ? { entryMode: m.entryMode, ...(m.sport ? { sport: m.sport } : {}) } : {}), fields: [m.column] }, { field: m.column.key }]
    : [{ inputMethod: 'value', dimension: m.dimension }, {}]

/**
 * How it can be won, for a metric: `[{ id, title, description }]`. A project
 * ranks by steps done and has no choice ([]).
 */
export function winOptions(m) {
  if (!m || m.substrate === 'project') return []
  // Won on days (D-67): which periods, and how many days each takes, are asked under the one picked.
  const onDays = [
    { id: 'streak', title: 'Longest streak', description: 'The longest run without a miss wins.' },
    { id: 'periods', title: 'Most weeks or months', description: 'The most with enough days done wins.' },
  ]
  const yesNo = m.substrate === 'number' && m.inputMethod === 'toggle'
  const together = { id: 'together', title: 'Reach a target together', description: yesNo ? 'Each person adds 1 for every day they do it.' : 'What everyone logs adds up to one figure.' }
  if (yesNo) return [...onDays, { id: 'most', title: 'Most days', description: 'The most days done wins.' }, together]
  if (m.substrate === 'number' && m.inputMethod === 'rating') return [{ id: 'average', title: 'Highest average', description: 'The best average wins.' }, ...onDays]
  const most = timeMetric(m)
    ? 'Most time'
    : countsMetric(m)
      ? m.substrate === 'dataset'
        ? sportOf(m)
          ? `Most ${sportOf(m).plural}`
          : 'Most rows'
        : 'Most entries'
      : mostWords(m.column, metricUnit(m))
  return [
    { id: 'most', title: most, description: 'The biggest total wins.' },
    { id: 'reach', title: 'Reach a target', description: 'Everyone aims for the same figure; the board shows who is closest.' },
    together,
    ...onDays,
  ]
}

/** What a streak runs over, and what can be the most of: "Days", "Weeks", "Months". */
export const STREAK_EVERY = [
  { value: 'daily', label: 'Days' },
  { value: 'weekly', label: 'Weeks' },
  { value: 'monthly', label: 'Months' },
]

const NEED_START = { weekly: 3, monthly: 10 }

/** How a draft won on days is scored, as `streakRule` reads it back from the record; null for one won another way. */
export function draftStreak(draft) {
  if (draft?.win !== 'streak' && draft?.win !== 'periods') return null
  const by = draft.win === 'periods' ? 'periods' : 'run'
  const freq = draft.every === 'weekly' || draft.every === 'monthly' ? draft.every : by === 'periods' ? 'weekly' : 'daily'
  return { by, freq, need: freq === 'daily' ? 1 : Math.max(1, Math.min(NEED_MAX[freq], Math.trunc(Number(draft.need?.[freq])) || NEED_START[freq])) }
}

/**
 * The days a new challenge starts on: 30 days from today, or whole weeks or
 * months for one won on them (four weeks from the next Monday, three months
 * from the next 1st; today when it is one), so none is cut short.
 */
export function suggestedDates(draft, now = new Date()) {
  const freq = draftStreak(draft)?.freq
  const [y, m, d] = [now.getFullYear(), now.getMonth(), now.getDate()]
  if (freq === 'weekly') {
    const first = d + ((8 - now.getDay()) % 7)
    return { start: dayKey(new Date(y, m, first)), end: dayKey(new Date(y, m, first + 27)) }
  }
  if (freq === 'monthly') {
    const first = d === 1 ? m : m + 1
    return { start: dayKey(new Date(y, first, 1)), end: dayKey(new Date(y, first + 3, 0)) }
  }
  return defaultDates(now)
}

/** An edit to how a draft is won, with its dates moved along while nobody has picked others. */
export function winPatch(draft, patch, now = new Date()) {
  const was = suggestedDates(draft, now)
  const left = draft.start === was.start && draft.end === was.end
  return left ? { ...patch, ...suggestedDates({ ...draft, ...patch }, now) } : patch
}

/** How many weeks or months a draft's dates hold, under them: "4 weeks can count. Weeks start on Monday."; '' for anything else. */
export function datesNote(draft) {
  const v = streakValue(draft)
  const rule = streakRule(v)
  if (!rule || rule.freq === 'daily') return ''
  const n = periodsIn(v)
  return n ? `${plural(n, PERIOD[rule.freq])} can count.${rule.freq === 'weekly' ? ' Weeks start on Monday.' : ''}` : ''
}

// A draft won on days as the little of a challenge its rules read.
function streakValue(draft) {
  const s = draftStreak(draft)
  return s ? { ...streakFields(s), startDate: draft.start, endDate: draft.end } : null
}

// How one won on days is written: the cadence it runs over, and what wins.
const streakFields = ({ by, freq, need }) => ({ goal: { type: 'streak', cadence: { frequency: freq, ...(need > 1 ? { timesPerPeriod: need } : {}) } }, winBy: by })

// The unit a metric reads in: the viewer's for a measured one ("km", "mi").
const metricUnit = (m) => (m?.dimension ? figureUnit(...metricSpec(m)) : m?.unit)

/** What a target is typed in: 'hours' for time, 'count' for entries, else 'amount'. */
export const targetKind = (m) => (timeMetric(m) ? 'hours' : countsMetric(m) ? 'count' : 'amount')

/**
 * How an amount target is typed: `{ unit, step, decimals }`. A measured
 * metric is typed in the viewer's unit at its places ("km", 0.1, 2); a
 * free-text one in its own unit, a step of its scale (at most 2 places),
 * `decimals` null (the field's own).
 */
export function metricTarget(m) {
  if (m?.dimension) {
    const spec = metricSpec(m)
    return { unit: figureUnit(...spec), step: figureStep(...spec), decimals: figureDecimals(...spec) }
  }
  const scale = clamp6(m?.scale)
  // A yes or no adds up in days done, the one target it has (everyone's together).
  if (m?.substrate === 'number' && m.inputMethod === 'toggle') return { unit: DAYS_DONE, step: 1, decimals: null }
  return { unit: m?.unit || '', step: scale ? 1 / 10 ** Math.min(scale, 2) : 1, decimals: null }
}

// The places a target is kept to, which typedNumber reads by.
function targetPlaces(m) {
  if (timeMetric(m)) return 2
  if (!m || countsMetric(m)) return 0
  return m.dimension ? figureDecimals(...metricSpec(m)) : m.scale || 0
}

/**
 * The challenge goal for a win (the shared #goal shape, scaled at the metric's
 * scale, or its column's; time in seconds). `target` is a real number or as
 * typed (hours for time), read by the viewer's `locale`.
 */
export function goalForWin(win, m, target = null, { locale } = {}) {
  if (!m || !win) return null
  const counts = countsMetric(m)
  if (win === 'average') return { type: 'reach', basis: 'value', aggregation: 'mean', direction: 'increase' }
  const g = counts
    ? { type: 'reach', basis: 'count' }
    : m.column
      ? { type: 'reach', basis: 'field', key: m.column.key, aggregation: 'sum', direction: 'increase' }
      : m.substrate === 'time'
        ? { type: 'reach', aggregation: 'sum', direction: 'increase' }
        : { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' }
  if (win === 'reach') {
    const t = typedNumber(target, { locale, places: targetPlaces(m) })
    if (!Number.isFinite(t) || t <= 0) return { ...g, targetValue: 0 }
    const [spec, at] = m.dimension ? metricSpec(m) : []
    g.targetValue = timeMetric(m)
      ? Math.round(t * 3600)
      : counts
        ? Math.trunc(t)
        : m.dimension
          ? // Typed in the viewer's unit, stored in the base (D-24).
            displayToStoredNumber(spec, t, at)
          : toStored(t, m.scale || 0)
  }
  return g
}

/**
 * The template a challenge of a simple kind stores (what a joiner's copy is
 * built from). A measured one names its dimension with the base unit and
 * scale, never a pin.
 */
export function scratchTemplate(m) {
  if (!m) return {}
  if (m.substrate === 'number') {
    const out = { inputMethod: m.inputMethod }
    if (m.unit) out.unit = m.unit
    if (m.scale) out.scale = m.scale
    if (m.dimension) out.dimension = m.dimension
    return out
  }
  return { inputMethod: m.inputMethod }
}

/** A start and an end for a new challenge: today to 29 days on (30 days). */
export function defaultDates(now = new Date()) {
  const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 29)
  return { start: dayKey(now), end: dayKey(d) }
}

const graphemes = (s) => Array.from(String(s || ''))
export const NAME_MAX = 100
/** What a challenge is about, in characters: the lexicon's. */
export const ABOUT_MAX = 1500

/**
 * An empty draft for Start something together. `every` and `need` are what one
 * won on days runs over and how many days a week or a month takes (`draftStreak`
 * says what they stand for until they are picked); `countWith` is the tracker
 * you count it with (a uri, or 'copy'), null while it is the one offered.
 * `about` is what it is about, in words, asked for only where it is a
 * community challenge (D-81). `hosting`: it is made in the account that hosts
 * those, which isn't in one of its own unless it says so.
 */
export function emptyDraft(now = new Date(), { hosting = false } = {}) {
  const { start, end } = defaultDates(now)
  return { source: null, trackerUri: null, kind: null, unit: '', scale: 0, dimension: null, count: null, win: null, every: null, need: {}, target: '', name: '', start, end, where: 'public', group: null, groupName: '', invitees: [], about: '', takePart: !hosting, countWith: null }
}

/** The ways of winning that ask for a figure: everyone's own, or one for all of them. */
export const WITH_TARGET = new Set(['reach', 'together'])

/** What a target counted in entries, or in a number with no decimals, has to be. */
export const WHOLE_TARGET = 'The target is a whole number, 1 or more.'

// What stops a target the goal can't hold, or '': one with no decimals is
// whole, so 2.5 never becomes 3, and nothing is stored as 0, a target of nothing.
function targetProblem(m, target, { locale } = {}) {
  const n = typedNumber(target, { locale, places: targetPlaces(m) })
  if (!(n > 0)) return 'Set a target above 0.'
  if (!m) return ''
  const whole = countsMetric(m) || (!timeMetric(m) && !m.dimension && !m.scale)
  if (whole) return Number.isInteger(n) ? '' : WHOLE_TARGET
  return goalForWin('reach', m, n).targetValue > 0 ? '' : 'Set a target above 0.'
}

/** What is wrong with a new challenge's two days, `{ field: 'start' | 'end', message }`, or null. `v` says how it is won, where that is on days. */
export function datesProblem(v, { start, end, now = new Date() }) {
  const at = (field, message) => ({ field, message })
  if (!/^\d{4}-\d{2}-\d{2}$/.test(start || '')) return at('start', 'Pick a start and an end.')
  if (!/^\d{4}-\d{2}-\d{2}$/.test(end || '')) return at('end', 'Pick a start and an end.')
  if (end < start) return at('end', 'The end is before the start.')
  if (end < dayKey(now)) return at('end', 'The end has already passed.')
  const short = tooShort(v, start, end)
  return short ? at('end', short) : null
}

/** Why two days hold nothing one won on weeks or months could count ("No week in these dates has 3 days."); '' where they do, and for anything else. */
export function tooShort(v, start, end) {
  const rule = streakRule(v)
  return rule && !periodsIn({ ...v, startDate: start, endDate: end }) ? `No ${PERIOD[rule.freq]} in these dates has ${plural(rule.need, 'day')}.` : ''
}

/**
 * The first thing stopping the draft, with the control it belongs to, so the
 * screen can mark and focus that control and say the same words in the foot:
 * `{ step, field, message }` (field: 'source' | 'tracker' | 'kind' | 'make' |
 * 'win' | 'target' | 'name' | 'start' | 'end' | 'group' | 'countWith'), or
 * null. `locale` is the viewer's, which the target is read by; `makeProblem`
 * what a kind with its own setup still lacks (challengeMake.js); `counting`
 * what it can be counted with (`countModel`), asked only when you take part.
 */
export function draftProblem(draft, { trackers = [], now = new Date(), step = 'all', locale, makeProblem = '', counting = null } = {}) {
  const d = draft || {}
  const m = metricOf(d, trackers)
  const steps = step === 'all' ? ['what', 'rules', 'who'] : [step]
  const at = (st, field, message) => ({ step: st, field, message })
  if (steps.includes('what')) {
    if (!d.source) return at('what', 'source', 'Pick what it counts.')
    if (d.source === 'tracker' && !m) return at('what', 'tracker', 'Pick one of your trackers.')
    if (d.source === 'scratch' && !scratchKind(d.kind)) return at('what', 'kind', 'Pick what it counts.')
    if (d.source === 'scratch' && !m) return at('what', 'make', makeProblem || 'Finish setting it up.')
  }
  if (steps.includes('rules')) {
    const wins = winOptions(m)
    if (wins.length && !wins.some((w) => w.id === d.win)) return at('rules', 'win', 'Pick how it’s won.')
    const short = WITH_TARGET.has(d.win) ? targetProblem(m, d.target, { locale }) : ''
    if (short) return at('rules', 'target', short)
    if (!String(d.name || '').trim()) return at('rules', 'name', 'Give it a name.')
    const dates = datesProblem(streakValue(d), { start: d.start, end: d.end, now })
    if (dates) return at('rules', dates.field, dates.message)
  }
  if (steps.includes('who')) {
    if (d.where === 'group' && !d.group && !String(d.groupName || '').trim()) return at('who', 'group', 'Name the new circle, or pick one.')
    if (d.takePart && counting?.options.length && !counting.value) return at('who', 'countWith', 'Pick what you count it with.')
  }
  return null
}

/** Why the draft can't be made yet, in a sentence, or ''. */
export function draftBlocker(draft, opts = {}) {
  return draftProblem(draft, opts)?.message || ''
}

/**
 * Can the tracker it is built from count for it as it is? The record that says
 * you take part has to be able to name it (the leak rule): a public
 * challenge's takes a public tracker, since its board shows the totals
 * (decision D-3); a group's takes one in the group, or one in your public
 * repo, Public or Off your profile (D-57). Otherwise the maker takes part
 * with a new tracker set up the same way.
 */
export function bindsAsIs(tracker, draft, spaceOf) {
  if (!tracker) return false
  const at = (spaceOf && spaceOf(tracker)) || null
  if (draft?.where === 'group') return !at || (!!draft.group && at === draft.group)
  return !at && tracker.value?.visibility === 'public'
}

// A challenge that isn't made yet, where it will be: a new group has no address,
// so nothing is in it.
const draftChallenge = (draft, fields) => ({ uri: '', ...(draft.where === 'group' ? { space: draft.group || 'new' } : {}), value: fields })

/**
 * Taking part as you make it (D-57): what you can count it with, and what you
 * count it with now.
 *
 *   options  `[{ value, label, note }]`: the tracker it is built from where it
 *            counts as it is, your others that can (`compatibleTrackers`, and
 *            one option holding `dayTrackers`, as the Join sheet offers them),
 *            then a new one ('copy'); [] when a
 *            new one is the only way
 *   value    the one picked while it still is one, else the one offered: what
 *            it is built from, or yours that fills itself in from the same
 *            records (never one off your profile), else a new one, since
 *            everyone gets that; null where that would be a new one and `full`
 *            says there is no room for it
 *   copyNote why it isn't what it was built from, when that one can't count
 *
 * `full` is the free limit's words (utils/limits.js#trackersFullWords), or ''.
 */
export function countModel(draft, { trackers = [], myDid = null, locale, spaceOf, full = '' } = {}) {
  const none = { options: [], value: 'copy', tracker: null, copyNote: '' }
  const fields = challengeFields(draft, { trackers, myDid, locale })
  if (!fields) return none
  const source = draft.source === 'tracker' ? draftSource(draft, trackers) : null
  const binds = bindsAsIs(source, draft, spaceOf)
  const made = draftChallenge(draft, fields)
  const fits = compatibleTrackers(made, trackers, spaceOf).filter((t) => t.uri !== source?.uri)
  const other = otherOption(made, trackers.filter((t) => t.uri !== source?.uri), spaceOf)
  const mine = [...(binds ? [source] : []), ...fits]
  const connection = templateConnection(fields)
  const how = connection ? copyWords({ connection, group: draft.where === 'group' }) : ''
  const copyNote = source && !binds ? whyCopy(source, draft, spaceOf, connection) : ''
  if (!mine.length && !other) return { ...none, copyNote: copyNote || how, value: full ? null : 'copy' }
  const note = (t) => [countsWords(fields, t), draft.where === 'group' && !spaceOf?.(t) ? staysWords(t) : ''].filter(Boolean).join(' ')
  const options = [
    ...mine.map((t) => ({ value: t.uri, label: `Your ${nameOf(t)} tracker`, note: note(t), tracker: t })),
    ...(other ? [{ value: other.value, label: other.title, note: other.description, others: other.others }] : []),
    { value: 'copy', label: 'A new tracker for this', note: full || copyNote || how || copyWords(), disabled: !!full },
  ]
  const first = binds ? source : connection ? fits.find((t) => offered(t, spaceOf) && countsSame(t.value?.connection, connection)) : null
  const picked = pickedTracker(options, draft.countWith) || (draft.countWith === 'copy' && !full)
  const value = picked ? draft.countWith : first?.uri || (full ? null : 'copy')
  return { options, value, tracker: pickedTracker(options, value), copyNote }
}

// Why the tracker it was built from can't count: "Run is in a private space, so a new one set up the same way counts for you."
function whyCopy(tracker, draft, spaceOf, connection) {
  const name = nameOf(tracker)
  const group = draft?.where === 'group'
  const how = connection ? `that fills itself in from ${countsFrom(connection)}` : 'set up the same way'
  if (spaceOf?.(tracker)) return `${name} is in a private space, so a new one ${how} counts for you${group ? ' there' : ''}.`
  return `${name} is off your profile, so a new public one ${how} counts for you.`
}

/**
 * Does starting it copy a private tracker's setup somewhere it isn't? A
 * tracker in a space (its unit, choices, steps or fields and its icon become
 * the challenge's template) built into a public challenge, or a group other
 * than its own. The screen says so where the choice is made.
 */
export function setupLeaves(tracker, draft, spaceOf) {
  const at = (tracker && spaceOf && spaceOf(tracker)) || null
  if (!at) return false
  return !(draft?.where === 'group' && draft.group === at)
}

/**
 * The `createChallenge` fields for a draft: name, substrate, goal, template,
 * the window (local noon on each day), the invitees as the allowlist (a
 * public challenge only, with you on it; a group is its members), and the
 * icon of what it was built from. `locale` is the viewer's, which the target
 * is read by.
 */
export function challengeFields(draft, { trackers = [], myDid = null, locale } = {}) {
  const d = draft || {}
  const m = metricOf(d, trackers)
  if (!m) return null
  const fields = {
    name: graphemes(String(d.name || '').trim()).slice(0, NAME_MAX).join(''),
    substrate: m.substrate,
    startDate: dayIso(d.start),
    endDate: dayIso(d.end),
  }
  const won = m.substrate === 'project' ? null : draftStreak(d)
  if (won) Object.assign(fields, streakFields(won))
  const goal = won || m.substrate === 'project' ? null : goalForWin(d.win, m, d.target, { locale })
  if (goal) fields.goal = goal
  // One figure for everyone: the goal stays the biggest total's, which is all anything that doesn't know the field needs.
  const shared = goal && d.win === 'together' ? goalForWin('reach', m, d.target, { locale }).targetValue : 0
  if (shared > 0) fields.sharedTarget = shared
  const from = draftSource(d, trackers)
  if (from) {
    fields.template = templateFromTracker(from)
    if (from.value?.icon) fields.icon = from.value.icon
  } else fields.template = scratchTemplate(m)
  const about = graphemes(String(d.about || '').trim()).slice(0, ABOUT_MAX).join('')
  if (about) fields.description = about
  // An allowlist makes the board count only the people on it (the AppView
  // enforces it), so the one who made it is on it too.
  const dids = [...new Set((d.invitees || []).map((p) => p?.did).filter(Boolean))]
  if (d.where !== 'group' && dids.length) fields.allowlist = myDid && !dids.includes(myDid) ? [myDid, ...dids] : dids
  return fields
}

/** What a new one's target asks of people, as it is typed (`doersNote`); '' where it is won another way. */
export function draftDoers(draft, m, { now = new Date(), locale } = {}) {
  if (draft?.win !== 'together' || !m) return ''
  return doersNote({ substrate: m.substrate, template: { inputMethod: m.inputMethod } }, { target: draft.target, start: draft.start, end: draft.end, now, locale })
}

/** The rule a draft would print ("Most km in October"), for the summary as you set it up. */
export function draftRule(draft, { trackers = [], locale } = {}) {
  const f = challengeFields(draft, { trackers, locale })
  if (!f) return ''
  return ruleLine(f)
}

// The check-in flow and its summary: the pure words and decisions behind
// screens/checkin (plan P3.4 to P3.7; spec §5 CheckinCard, §6, §7; decisions
// D-2, D-19, D-21). utils/checkin.js owns the model (occurrences, the queue,
// Later, the catch-up, streaks); this file turns a tracker, its entries and
// an occurrence into what one card and one summary row say and do.
//
// Pure: no store, no React, no Date.now() (every moment is an argument).
// It runs under plain Node (scripts/check-checkin-flow.mjs asserts it), so
// every relative import carries .js.
//
// Shapes: trackers and entries are the store's (data-map §1.4, §1.5); an
// occurrence is a store Record `{ rkey, value }` (or a readOccurrence result).
//
// Units (D-24, D-25, P8.1): a measured amount (a km run, a kg weigh-in) reads
// and is typed in the reader's own units through the figures adapter
// (utils/figures.js), while every sum, target and comparison here stays on
// record numbers (the base unit). Its picks and its start are DISPLAY
// numbers at the unit's places, each carrying the stored integer it came
// from (`stored`, amountSeed), so a figure logged as shown writes that
// integer and the pick that reaches the goal meets it exactly. A free-text
// amount reads as it always did.
//
// Workouts (D-28, P8.5): a form with `entryMode: 'workout'` is still a
// 'workout' card (every form is), worded by its sport (utils/workout.js):
// "Did you run today?", "No run today", "Each run is saved on its own",
// its rows read as their one-line figure ("10.2 km · 52:10 · 5:07 /km")
// and counted in its nouns ("2 runs"). A form of lifts keeps its own words
// (isLiftForm: "No training today"), and every other form reads as before.

import { substrateOf, inputMethodOf, goalOf, usesDayRkey } from '../constants/kinds.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { fromStored } from './scale.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { fmtReal, fmtShort } from './readings.js'
import { fieldDisplay, newestFirst, namingField } from './dataset.js'
import {
  displayNumberText,
  figureDecimals,
  figureStep,
  figureUnit,
  isMeasured,
  measuredFigure,
  measuredFigureStored,
  pickName,
  recordToDisplay,
  storedToDisplayNumber,
} from './figures.js'
import { measuredOf } from './figureHelpers.js'
import { mayAskAbout } from './privateCheckins.js'
import { countWords, isWorkout, rowFigure, sportOf } from './workout.js'
import { hasConnection } from './connection.js'
import { fieldVisibility, hasFieldVisibility, trackerVisibility } from './fieldPrivacy.js'
import {
  CATCH_UP_UNTIL,
  addDays,
  atClock,
  dayKey,
  isDay,
  isoWeekday,
  nextOccurrence,
  normalizeSchedule,
  occurrenceStates,
  parseDay,
  queueFor,
  readOccurrence,
  startTarget,
  catchUpFor,
  weekStart,
} from './checkin.js'
import { paceClause, paceReading } from './trackerPage.js'
import { timesReading, timesWords } from './timesGoal.js'
import { isReadOnly } from './limits.js'
import { clockTime } from './timeOfDay.js'

// Noon on a day key, local: "now" for a card's day.
const dayNoon = (key) => {
  const d = parseDay(key)
  d.setHours(12, 0, 0, 0)
  return d
}

/* ==========================================================================
   What kind of card a tracker gets
   ========================================================================== */

/**
 * Which way a card comes in when it takes another's place (spec §3.5): by
 * where the two sit in the occurrence's sequence, so it is known in the
 * render that draws the card. 'back' for an earlier card, 'forward' for a
 * later one or one the sequence doesn't hold; null when it is the same
 * card, or the first one drawn (nothing moves).
 */
export function cardEnter(fromUri, toUri, sequence = []) {
  if (!fromUri || !toUri || fromUri === toUri) return null
  const from = sequence.findIndex((x) => x?.uri === fromUri)
  const to = sequence.findIndex((x) => x?.uri === toUri)
  return from >= 0 && to >= 0 && to < from ? 'back' : 'forward'
}

/**
 * The card a tracker is asked with (spec §5, §10.3), in code words that
 * never reach the UI:
 *   rating · amount · count · yesno   number, by input method
 *   note · choice                     list (choice only with a vocabulary)
 *   workout                           dataset (any rows of fields)
 *   time                              time (a duration now, or the clock)
 *   game · project                    a card that opens the page or does the one main thing
 */
export const CARD_KINDS = ['rating', 'amount', 'count', 'yesno', 'note', 'choice', 'workout', 'time', 'game', 'project']

export function cardKindFor(tracker) {
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  if (substrate === 'number') {
    if (input === 'rating') return 'rating'
    if (input === 'toggle') return 'yesno'
    if (input === 'counter') return 'count'
    return 'amount'
  }
  if (substrate === 'time') return 'time'
  if (substrate === 'list') return input === 'choice' && vocabularyOf(tracker).length ? 'choice' : 'note'
  if (substrate === 'dataset') return 'workout'
  if (substrate === 'game') return 'game'
  if (substrate === 'project') return 'project'
  return 'amount'
}

/** Kinds whose answer appends a fresh entry (D-19: the occurrence lists its URIs). */
export const APPENDING_KINDS = ['note', 'choice', 'workout', 'time']

/** A list tracker's words to pick from, trimmed, no blanks or duplicates. */
export function vocabularyOf(tracker) {
  const list = Array.isArray(tracker?.value?.vocabulary) ? tracker.value.vocabulary : []
  return [...new Set(list.map((w) => String(w ?? '').trim()).filter(Boolean))]
}

/** A time tracker's categories, trimmed. */
export function categoriesOf(tracker) {
  const list = Array.isArray(tracker?.value?.categories) ? tracker.value.categories : []
  return [...new Set(list.map((w) => String(w ?? '').trim()).filter(Boolean))]
}

/** A rating's answers, min to max, each with its word: [{ value, label }]. */
export function ratingOptions(tracker) {
  const r = tracker?.value?.rating || {}
  const min = Number.isFinite(Number(r.min)) ? Math.trunc(Number(r.min)) : 1
  let max = Number.isFinite(Number(r.max)) ? Math.trunc(Number(r.max)) : 5
  if (max <= min) max = min + 4
  const labels = Array.isArray(r.labels) ? r.labels : []
  const out = []
  for (let v = min; v <= max && out.length < 10; v++) out.push({ value: v, label: String(labels[v - min] || v) })
  return out
}

/** The word for a rating value ("Good"), or the number. */
export function ratingWord(tracker, value) {
  const opt = ratingOptions(tracker).find((o) => o.value === Math.round(Number(value)))
  return opt ? opt.label : formatNum(Number(value))
}

/** A form of lifts (it counts sets or reps): "No training today". Never a workout (utils/workout.js#isWorkout). */
export function isLiftForm(tracker) {
  if (isWorkout(tracker)) return false
  const keys = (tracker?.value?.fields || []).map((f) => String(f?.key || '').toLowerCase())
  return keys.includes('sets') || keys.includes('reps')
}

const nameOf = (t) => String(t?.value?.name || '').trim() || 'This tracker'
const lower = (s) => {
  const t = String(s || '')
  // Keep an acronym or a proper noun as it is ("BJJ", "Garmin").
  return /^[A-Z][a-z]/.test(t) ? t[0].toLowerCase() + t.slice(1) : t
}

/**
 * The card's question (the screen's h1): the tracker's own `prompt` (D-1),
 * else one worded from its name and kind. `day` is dayWord(date, today) for
 * a card about another day (last night's catch-up): the question says
 * "yesterday" or "on Thursday" instead of "today", in a tracker's own prompt
 * too ("Anything from the garden yesterday?"), so it agrees with the real no
 * and the hint beside it.
 */
export function questionFor(tracker, kind = cardKindFor(tracker), { day = null } = {}) {
  const when = !day || day === 'today' ? 'today' : /^[a-z]/.test(day) ? day : `on ${day}`
  const own = String(tracker?.value?.prompt || '').trim()
  if (own) return when === 'today' ? own : own.replace(/\btoday\b/gi, (w) => (w[0] === 'T' ? cap(when) : when))
  // A workout asks in its sport's words: "Did you run today?", "Did you swim on Thursday?".
  if (kind === 'workout' && isWorkout(tracker)) return sportOf(tracker).question.replace(/\btoday\b/, when)
  const name = nameOf(tracker)
  // A measured amount asks in the reader's unit ("How many mi today?").
  const unit = isMeasured(tracker) ? figureUnit(tracker) : String(tracker?.value?.unit || '').trim()
  switch (kind) {
    case 'rating':
      return `How was ${lower(name)} ${when}?`
    case 'amount':
    case 'count':
      return unit ? `How many ${unit} ${when}?` : `${name} ${when}?`
    case 'time':
      return `How long for ${lower(name)} ${when}?`
    case 'note':
    case 'choice':
      return `Anything for ${lower(name)} ${when}?`
    case 'project':
      return `Any progress on ${lower(name)}?`
    default:
      return `${name} ${when}?`
  }
}

/**
 * The real no (spec §2.2, D-2, D-21): a skip that writes no entry, where "no"
 * means something. Null for a rating (every answer is a value), a yes/no (its
 * own "No, not today" is the value) and a count (0 is a count you can log).
 * `day` as questionFor's: "No run yesterday" on last night's catch-up.
 */
export function noLabelFor(tracker, kind = cardKindFor(tracker), { day = null } = {}) {
  const name = lower(nameOf(tracker))
  const when = !day || day === 'today' ? 'today' : /^[a-z]/.test(day) ? day : `on ${day}`
  switch (kind) {
    case 'amount':
    case 'time':
      return `No ${name} ${when}`
    case 'workout':
      // A workout's real no is its sport's ("No run today", "No swim on Thursday").
      if (isWorkout(tracker)) return `No ${sportOf(tracker).noun} ${when}`
      return isLiftForm(tracker) ? `No training ${when}` : `No ${name} ${when}`
    case 'game':
      return `No game ${when}`
    case 'note':
    case 'choice':
    case 'project':
      return `Nothing ${when}`
    default:
      return null
  }
}

/** Kinds whose foot carries "Add a note" (a note card's input is the note; a step or a game has nowhere to keep one). */
export function takesNote(kind) {
  return kind !== 'note' && kind !== 'project' && kind !== 'game'
}

/**
 * The hint under the question. `layout` 'phone' says tap, 'desktop' says
 * pick (D2, DD2); a catch-up card says which day the answer is for.
 */
export function hintFor(kind, { layout = 'phone', dayLabel = null } = {}) {
  const desk = layout === 'desktop'
  let hint = null
  if (kind === 'rating') hint = desk ? 'Pick one to log it and move on.' : 'Tap an answer to log it and move on.'
  else if (kind === 'yesno') hint = desk ? 'Pick one to log it.' : 'Tap to log it.'
  else if (kind === 'choice') hint = desk ? 'Pick one to log it.' : 'Tap one to log it.'
  if (dayLabel) return hint ? `${hint} It’s logged for ${dayLabel}.` : `It’s logged for ${dayLabel}.`
  return hint
}

/**
 * The desktop keys line under the card (DD2): only the keys that do
 * something on this card. `rating` is the number of answers 1 to 9 can pick,
 * `note` whether N adds a note, `reviewing` a card you went back to (L goes
 * on to the next one), `later` whether L does anything at all.
 */
export function keysLine({ rating = 0, note = true, reviewing = false, later = true } = {}) {
  const parts = []
  if (rating > 0) parts.push(`1 to ${Math.min(rating, 9)} answers`)
  parts.push('← goes back')
  if (note) parts.push('N adds a note')
  if (later) parts.push(reviewing ? 'L goes to the next' : 'L saves it for later')
  parts.push('Esc leaves')
  return `Keys: ${parts.join(', ')}. You can turn keys off in Settings.`
}

/** The line under the card on a phone (D2b, D2c), or null. */
export function footHintFor(kind, tracker, { rows = 0 } = {}) {
  if (kind === 'amount') return 'Drag the number, or tap it to type'
  if (kind === 'workout' && rows > 1) {
    if (isWorkout(tracker)) return `Each ${sportOf(tracker).noun} is saved on its own`
    return isLiftForm(tracker) ? 'Each lift is saved as its own row' : 'Each row is saved on its own'
  }
  return null
}

/* ==========================================================================
   Days in words
   ========================================================================== */

const WEEKDAY_LETTERS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']

/** "Sunday" for a day key, in the user's locale. */
export function weekdayName(day, locale) {
  const d = parseDay(day)
  return d ? d.toLocaleDateString(locale, { weekday: 'long' }) : ''
}

/** "Sunday 18 October", the summary's date line. */
export function longDate(day, locale) {
  const d = parseDay(day)
  return d ? d.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long' }) : ''
}

/**
 * A past day relative to `today`, as the card says it: 'today',
 * 'yesterday', a weekday within the last six days ('Thursday'), else a date
 * ('12 October'). '' for anything else.
 */
export function dayWord(day, today, locale) {
  if (!isDay(day) || !isDay(today)) return ''
  if (day === today) return 'today'
  if (day === addDays(today, -1)) return 'yesterday'
  const d = parseDay(day)
  if (day < today && day >= addDays(today, -6)) return weekdayName(day, locale)
  return d.toLocaleDateString(locale, { day: 'numeric', month: 'long' })
}

const cap = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s)

/** "Same as Thursday?" (D2c), "Same as yesterday?", "Same as 12 October?". */
export function sameAsTitle(day, today, locale) {
  const w = dayWord(day, today, locale)
  if (!w) return 'Same as last time?'
  return w === 'today' ? 'Same as earlier today?' : `Same as ${w}?`
}

/** The desktop queue's heading (DD2 "Tonight"), from the occurrence's day and the hour. */
export function queueTitle(day, today, now) {
  if (isDay(day) && isDay(today) && day !== today) return day === addDays(today, -1) ? 'Last night' : 'Then'
  const h = now instanceof Date ? now.getHours() : 20
  if (h < 12) return 'This morning'
  if (h < 17) return 'This afternoon'
  return 'Tonight'
}

/* ==========================================================================
   Entries
   ========================================================================== */

const rkeyOfUri = (uri) => (typeof uri === 'string' ? uri.slice(uri.lastIndexOf('/') + 1) : '')

/** A number tracker's entry on a day, or null. */
export function dayEntry(entries, date) {
  return (entries || []).find((e) => e?.value?.date === date) || null
}

/**
 * The entries an occurrence wrote for a tracker (D-19): for a number tracker
 * its day entry on the occurrence's date; for the appending substrates the
 * ones whose URI the occurrence lists, matched by rkey (optimistic entries
 * have no uri yet). Oldest first.
 *
 * A time card answered with "Start the clock" lists nothing until the
 * session exists, and the clock may be stopped anywhere (the running-clock
 * strip, another device). Until it is linked, its session is the first one
 * of that tracker on the occurrence's day that started after the occurrence
 * did (clockSessionFor); hooks/useCheckinFlow.js writes the link.
 */
export function occurrenceEntries(occurrence, tracker, entries) {
  const occ = readOccurrence(occurrence)
  if (!occ || !tracker) return []
  if (usesDayRkey(tracker)) {
    const e = dayEntry(entries, occ.date)
    return e ? [e] : []
  }
  const rkeys = new Set(occ.entries.map(rkeyOfUri).filter(Boolean))
  const listed = (entries || []).filter((e) => e?.rkey && rkeys.has(e.rkey))
  if (listed.length || substrateOf(tracker) !== 'time' || !occ.answered.includes(tracker.uri)) return listed
  const session = clockSessionFor(occ, entries)
  return session ? [session] : []
}

/** A clock answer's session (see occurrenceEntries), or null. */
export function clockSessionFor(occurrence, entries) {
  const occ = readOccurrence(occurrence) || occurrence
  const from = Date.parse(occ?.startedAt || '')
  if (!occ?.date || !Number.isFinite(from)) return null
  const rkeys = new Set((occ.entries || []).map(rkeyOfUri).filter(Boolean))
  let best = null
  for (const e of entries || []) {
    const at = Date.parse(e?.value?.startedAt || '')
    if (!e?.rkey || rkeys.has(e.rkey) || e.value.date !== occ.date || !Number.isFinite(at) || at < from - 60000) continue
    if (!best || at < Date.parse(best.value.startedAt)) best = e
  }
  return best
}

/**
 * Is the running clock (`running`, the store's runningTimer) this card's:
 * that tracker's, started on the card's day `date`? A session belongs to the
 * day it started, so a clock started this morning can't answer last night's
 * catch-up, and one still running from yesterday can't answer today's card.
 */
export function clockOnCard(running, uri, date) {
  if (!running || !uri || running.trackerUri !== uri || !isDay(date)) return false
  const at = new Date(running.startedAt || '')
  return Number.isFinite(at.getTime()) && dayKey(at) === date
}

/**
 * The newest game played on `date` (a match logged on its page), or null.
 * `exclude`: rkeys another occurrence already listed (one match answers one
 * check-in).
 */
export function gameSessionOn(entries, date, { exclude = [] } = {}) {
  const skip = new Set(exclude)
  const on = (entries || []).filter((e) => e?.rkey && e.value?.date === date && !skip.has(e.rkey))
  return on.length ? on[on.length - 1] : null
}

/**
 * The workouts imported from a file on `date` (P8.6, D-19), which answer
 * that day's workout card when the check-in is opened: the rows with
 * `auto: true`, never a `backfill` (an archive), on `date`, whose rkey isn't
 * in `exclude` (rkeys an occurrence already lists: one import answers one
 * check-in), oldest first by their start, as the card's own rows would be.
 * A row logged by hand on the page is left to the card.
 */
export function importedRowsOn(entries, date, { exclude = [] } = {}) {
  const skip = new Set(exclude)
  return (entries || [])
    .filter((e) => e?.rkey && e.value?.auto === true && e.value?.backfill !== true && e.value?.date === date && !skip.has(e.rkey))
    .sort((a, b) => String(a.value?.startedAt || '').localeCompare(String(b.value?.startedAt || '')))
}

/** The entry rkeys the other occurrences of a check-in on `date` list (D-19). */
export function claimedOn(records, checkinId, date, { except = null } = {}) {
  const out = []
  for (const r of records || []) {
    const o = readOccurrence(r)
    if (!o || o.checkin !== checkinId || o.date !== date || r.rkey === except) continue
    for (const u of o.entries) out.push(rkeyOfUri(u))
  }
  return out
}

/**
 * When a duration logged on a check-in card took place: ending now on
 * today's card; on another day's (last night's catch-up), ending when that
 * occurrence started if it started that day, else at 21:00 that day. It
 * always starts on `date`, since a session belongs to its start's day.
 * { startedAt: Date, endedAt: Date } or null.
 */
export function sessionTimesFor(date, seconds, { now, startedAt = null } = {}) {
  const secs = Math.max(0, Math.round(Number(seconds) || 0))
  const day = parseDay(date)
  if (!secs || !day || !(now instanceof Date)) return null
  const began = startedAt ? new Date(startedAt) : null
  const anchor = date === dayKey(now) ? now : began && dayKey(began) === date ? began : atClock(date, '21:00')
  const start = new Date(Math.max(day.getTime(), anchor.getTime() - secs * 1000))
  return { startedAt: start, endedAt: new Date(start.getTime() + secs * 1000) }
}

/** A number entry's real value, or null. */
export function realValue(tracker, entry) {
  const v = Number(entry?.value?.value)
  return entry && Number.isFinite(v) ? fromStored(v, tracker?.value?.scale || 0) : null
}

/* ==========================================================================
   Amounts and counts
   ========================================================================== */

const scaleOf = (t) => t?.value?.scale || 0
const unitOf = (t) => String(t?.value?.unit || '').trim()
const withUnit = (s, unit) => (unit ? `${s} ${unit}` : s)

/**
 * The step an amount moves by: one unit at the tracker's precision (scale 1
 * is 0.1); a measured amount's is its display unit's (0.1 km, 0.1 lb).
 */
export function stepFor(tracker) {
  if (isMeasured(tracker)) return figureStep(tracker)
  const scale = Math.max(0, Math.min(6, scaleOf(tracker)))
  return Number((1 / 10 ** scale).toFixed(scale))
}

/** A sum goal over the current week (D2b's "14.1 of 20 km this week"): { target } in real units, or null. */
export function weeklySumGoal(tracker) {
  const g = goalOf(tracker)
  if (g?.type !== 'reach' || g.aggregation !== 'sum' || g.targetValue == null) return null
  const weekly = g.period === 'week' || (!g.period && g.cadence?.frequency === 'weekly')
  if (!weekly) return null
  return { target: fromStored(Number(g.targetValue) || 0, scaleOf(tracker)) }
}

/** A day's own target (a counter's "8 a day", a latest reach): real units, or null. */
export function dailyTarget(tracker) {
  const g = goalOf(tracker)
  if (g?.type !== 'reach' || g.targetValue == null) return null
  if (g.aggregation === 'sum' && (g.period === 'week' || g.cadence?.frequency === 'weekly')) return null
  // A total in all, or over a month or a year, is no day's target: it builds
  // over time (D-30), and the card's meta says its pace instead.
  if (g.aggregation === 'sum' && !(g.period === 'day' || g.cadence?.frequency === 'daily')) return null
  if (g.aggregation === 'mean') return null
  return fromStored(Number(g.targetValue) || 0, scaleOf(tracker))
}

/** The Monday-start week's real sum up to `date`, leaving out `excludeDate`. */
export function weekSum(tracker, entries, date, { excludeDate = null } = {}) {
  const from = weekStart(date)
  if (!from) return 0
  const scale = scaleOf(tracker)
  return (entries || []).reduce((n, e) => {
    const d = e?.value?.date
    if (!d || d < from || d > date || d === excludeDate) return n
    const v = Number(e.value.value)
    return Number.isFinite(v) ? n + fromStored(v, scale) : n
  }, 0)
}

const round = (n, scale) => Number(Number(n).toFixed(Math.max(0, Math.min(6, scale))))

// The week's stored sum up to `date`, leaving out `excludeDate` (weekSum's
// days, in stored integers, so what is left of a goal is exact).
function weekSumStored(entries, date, { excludeDate = null } = {}) {
  const from = weekStart(date)
  if (!from) return 0
  return (entries || []).reduce((n, e) => {
    const d = e?.value?.date
    if (!d || d < from || d > date || d === excludeDate) return n
    const v = Number(e.value.value)
    return Number.isFinite(v) ? n + v : n
  }, 0)
}

// At most three picks, in order of value, keeping the reaching one.
function threePicks(picks) {
  picks.sort((a, b) => a.value - b.value)
  if (picks.length <= 3) return picks
  // Keep the reaching pick and the presets nearest it.
  const reach = picks.findIndex((p) => p.sub)
  if (reach < 0) return picks.slice(0, 3)
  const start = Math.max(0, Math.min(picks.length - 3, reach - 1))
  return picks.slice(start, start + 3)
}

// amountPicks for a measured amount: display numbers at the unit's places,
// each with the stored integer it writes. A preset that reads the same as
// what is left of the goal takes its sub and writes exactly what is left.
function measuredPicks(tracker, entries, date) {
  const d = figureDecimals(tracker)
  const shown = (stored) => round(storedToDisplayNumber(tracker, stored), d)
  const presets = (Array.isArray(tracker?.value?.presets) ? tracker.value.presets : [])
    .filter((p) => p && p.op !== 'add' && Number.isFinite(Number(p.value)))
    .map((p) => {
      const stored = Number(p.value)
      return { value: shown(stored), label: String(pickName(tracker, p) || measuredFigureStored(tracker, stored, { trim: true })), stored }
    })
  const picks = []
  for (const p of presets) if (p.value > 0 && !picks.some((x) => x.stored === p.stored || x.value === p.value)) picks.push(p)
  const goal = weeklySumGoal(tracker)
  if (goal) {
    // Whether anything is left is decided on record numbers; how much reads in display.
    const sumRecord = weekSum(tracker, entries, date, { excludeDate: date })
    const leftRecord = round(goal.target - sumRecord, 6)
    const left = round(recordToDisplay(tracker, goal.target) - recordToDisplay(tracker, sumRecord), d)
    if (leftRecord > 0 && left > 0) {
      const stored = (Number(goalOf(tracker).targetValue) || 0) - weekSumStored(entries, date, { excludeDate: date })
      const sub = `reaches ${measuredFigure(tracker, goal.target, { trim: true, bare: true })}`
      const same = picks.find((p) => p.stored === stored || p.value === left)
      if (same) Object.assign(same, { sub, stored })
      else picks.push({ value: left, label: `${displayNumberText(tracker, left, { trim: true })} ${figureUnit(tracker)}`, sub, stored })
    }
  }
  return threePicks(picks)
}

/**
 * An amount card's quick picks (D2b): the tracker's presets that set a value,
 * plus the one that reaches a weekly sum goal from what the week holds without
 * this day ("5.9 km", sub "reaches 20"). At most three, in order of value; a
 * preset equal to the reaching amount takes its sub. [{ value, label, sub? }]
 * A measured amount's are display numbers, each with its `stored` integer.
 */
export function amountPicks(tracker, entries, date) {
  if (isMeasured(tracker)) return measuredPicks(tracker, entries, date)
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const presets = (Array.isArray(tracker?.value?.presets) ? tracker.value.presets : [])
    .filter((p) => p && p.op !== 'add' && Number.isFinite(Number(p.value)))
    .map((p) => ({ value: round(fromStored(Number(p.value), scale), scale), label: String(p.label || withUnit(fmtReal(fromStored(Number(p.value), scale), scale), unit)) }))
  const picks = []
  for (const p of presets) if (p.value > 0 && !picks.some((x) => x.value === p.value)) picks.push(p)
  const goal = weeklySumGoal(tracker)
  if (goal) {
    const left = round(goal.target - weekSum(tracker, entries, date, { excludeDate: date }), scale)
    if (left > 0) {
      const sub = `reaches ${fmtShort(goal.target, scale)}`
      const same = picks.find((p) => p.value === left)
      if (same) same.sub = sub
      else picks.push({ value: left, label: withUnit(fmtReal(left, scale), unit), sub })
    }
  }
  return threePicks(picks)
}

/**
 * A count card's quick picks: its set presets and the day's target ("8",
 * sub "your goal": the pick is the goal itself, so "reaches 8" would say
 * nothing).
 */
export function countPicks(tracker) {
  const scale = scaleOf(tracker)
  const picks = (Array.isArray(tracker?.value?.presets) ? tracker.value.presets : [])
    .filter((p) => p && p.op !== 'add' && Number.isFinite(Number(p.value)))
    .map((p) => ({ value: round(fromStored(Number(p.value), scale), scale), label: String(p.label || fmtReal(fromStored(Number(p.value), scale), scale)) }))
  const target = dailyTarget(tracker)
  if (target != null && target > 0) {
    const sub = 'your goal'
    const same = picks.find((p) => p.value === target)
    if (same) same.sub = sub
    else picks.push({ value: target, label: fmtShort(target, scale), sub })
    // No picks of its own: a step either side of the target, so a short or
    // a big day is one tap too (6, 8 reaches 8, 10).
    if (picks.length === 1) {
      const step = Number(tracker?.value?.entry?.step) > 0 ? Number(tracker.value.entry.step) : 1
      const gap = Math.max(step, Math.round(target / 4 / step) * step)
      if (target - gap > 0) picks.push({ value: round(target - gap, scale), label: fmtShort(target - gap, scale) })
      picks.push({ value: round(target + gap, scale), label: fmtShort(target + gap, scale) })
    }
  }
  return picks.sort((a, b) => a.value - b.value).slice(0, 3)
}

/**
 * Where an amount card starts: the answer being changed; else, on a day with
 * nothing logged, the pick that reaches a weekly goal (D2b opens on "5.9 km
 * reaches 20", chosen); else the last value logged before `date` (a weight
 * reads as yesterday's); else, with nothing logged yet, its first quick pick
 * (spec §5: an empty day opens on a pick, never on "Log 0 km"); else 0 (no
 * picks and no history: the card won't log a 0).
 */
export function amountStart(tracker, entries, date) {
  if (isMeasured(tracker)) return amountSeed(tracker, entries, date)?.display ?? 0
  const today = realValue(tracker, dayEntry(entries, date))
  if (today != null) return today
  const picks = amountPicks(tracker, entries, date)
  const reach = picks.find((p) => p.sub)
  if (reach) return reach.value
  const before = (entries || []).filter((e) => e?.value?.date && e.value.date < date)
  const last = before.length ? before[before.length - 1] : null
  const v = realValue(tracker, last)
  if (v != null && v > 0) return round(v, scaleOf(tracker))
  return picks.length ? picks[0].value : 0
}

/**
 * Where a measured amount card starts, with the stored integer it came from:
 * { display, stored } (the display number at the unit's places), the same
 * candidates as amountStart; null for a free-text amount, or with nothing
 * to start on (the card opens on 0).
 */
export function amountSeed(tracker, entries, date) {
  if (!isMeasured(tracker)) return null
  const d = figureDecimals(tracker)
  const at = (stored) => ({ display: round(storedToDisplayNumber(tracker, stored), d), stored })
  const today = Number(dayEntry(entries, date)?.value?.value)
  if (dayEntry(entries, date) && Number.isFinite(today)) return at(today)
  const picks = amountPicks(tracker, entries, date)
  const reach = picks.find((p) => p.sub)
  if (reach) return { display: reach.value, stored: reach.stored }
  const before = (entries || []).filter((e) => e?.value?.date && e.value.date < date)
  const last = Number(before[before.length - 1]?.value?.value)
  if (Number.isFinite(last) && last > 0) return at(last)
  return picks.length ? { display: picks[0].value, stored: picks[0].stored } : null
}

/* ==========================================================================
   Workouts (datasets)
   ========================================================================== */

/**
 * One row's detail as D2c prints it: its words (the name, unless it is
 * `skipKey`), then unitless figures joined with × ("5 × 5"), then the rest
 * with · ("80 kg"). "5 × 5 · 80 kg" beside the name. `tracker` (the
 * dataset's record) reads a measured column in the reader's unit ("176.4 lb").
 */
export function rowDetail(fields = [], entry, { skipKey = null, tracker = null } = {}) {
  const byKey = {}
  for (const fv of entry?.value?.fields || []) byKey[fv.key] = fv
  const words = []
  const plain = []
  const rest = []
  for (const f of fields || []) {
    if (f.key === skipKey) continue
    const text = fieldDisplay(f, byKey[f.key], tracker)
    if (!text) continue
    if (f.type === 'text' || f.type === 'choice') words.push(text)
    else if (f.type === 'number' && !f.unit) plain.push(text)
    else rest.push(text)
  }
  return [...words, plain.join(' × '), ...rest].filter(Boolean).join(' · ')
}

/**
 * Rows for RepeatForm: [{ id, name, detail, entry }] in the order written. A
 * workout's rows are named by its sport ("Run", "Run 2") and read as their
 * one-line figure ("10.2 km · 52:10 · 5:07 /km", workout.rowFigure).
 */
export function sessionRows(tracker, entries) {
  if (isWorkout(tracker)) {
    const label = sportOf(tracker).label
    return (entries || []).map((e, i) => ({ id: e.rkey || `row-${i}`, name: i ? `${label} ${i + 1}` : label, detail: rowFigure(tracker, e) || '', entry: e }))
  }
  const fields = tracker?.value?.fields || []
  const namer = namingField(fields)
  return (entries || []).map((e, i) => {
    const fv = (e?.value?.fields || []).find((x) => x.key === namer?.key)
    const name = String(fv?.text || fv?.choice || '').trim() || `Row ${i + 1}`
    return { id: e.rkey || `row-${i}`, name, detail: rowDetail(fields, e, { skipKey: namer?.key, tracker }), entry: e }
  })
}

/**
 * The last session before this one: the newest day with rows, leaving out
 * the rows this occurrence wrote (`exclude`, rkeys) and anything after
 * `date`. { date, rows: entries oldest first } or null.
 */
export function lastSessionBefore(entries, date, { exclude = [] } = {}) {
  const skip = new Set(exclude)
  const pool = newestFirst((entries || []).filter((e) => e?.value?.date && e.value.date <= date && !skip.has(e.rkey)))
  const day = pool[0]?.value?.date
  if (!day) return null
  return { date: day, rows: pool.filter((e) => e.value.date === day).reverse() }
}

const fieldsKey = (e) =>
  JSON.stringify(
    [...(e?.value?.fields || [])]
      .map((f) => [f.key, f.value ?? null, f.text ?? null, f.choice ?? null])
      .sort((a, b) => String(a[0]).localeCompare(String(b[0]))),
  )

/** Do two sets of rows hold the same fields, in the same order? */
export function sameRows(a = [], b = []) {
  return a.length > 0 && a.length === b.length && a.every((e, i) => fieldsKey(e) === fieldsKey(b[i]))
}

/**
 * Changing a workout answer in place (data-map §2.3): row i of the new
 * `rows` (fields[] arrays) against the i-th entry the answer wrote.
 * { keep: entries unchanged, edit: [{ entry, fields }], add: fields[][] for
 * rows past the old ones, remove: entries past the new rows }. The first
 * row keeps the answer's note.
 */
export function rowChanges(entries = [], rows = []) {
  const n = Math.min(entries.length, rows.length)
  const keep = []
  const edit = []
  for (let i = 0; i < n; i++) {
    if (fieldsKey({ value: { fields: rows[i] } }) === fieldsKey(entries[i])) keep.push(entries[i])
    else edit.push({ entry: entries[i], fields: rows[i] })
  }
  return { keep, edit, add: rows.slice(n), remove: entries.slice(n) }
}

/* ==========================================================================
   The card's meta (the header's right side)
   ========================================================================== */

/**
 * The words at the right of a card's header (D2b "This week: 14.1 of 20 km",
 * D2c "2 of 3 this week"), or null. An off-profile tracker shows its pill
 * instead (the card decides).
 */
export function cardMeta(tracker, kind, entries, date, { locale, partsState } = {}) {
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const g = goalOf(tracker)
  // A goal with a date or checkpoints (D-30) says where it stands and its
  // pace, as of the day before the card's (answering doesn't move it):
  // "15 of 24 books, on pace", "12 of 40 notes, 3 notes behind the pace".
  if (isDay(date) && kind !== 'project') {
    const before = (entries || []).filter((e) => e?.value?.date && e.value.date < date)
    const r = paceReading(tracker, before, { now: dayNoon(date), partsState, carriesFigure: true })
    if (r?.figure) return r.pace ? `${r.figure}, ${r.pace}` : r.figure
  }
  if (kind === 'amount' && isMeasured(tracker)) {
    const goal = weeklySumGoal(tracker)
    if (goal) return `This week: ${measuredOf(tracker, weekSum(tracker, entries, date, { excludeDate: date }), goal.target)}`
    const target = dailyTarget(tracker)
    if (target != null) return `Goal ${measuredFigure(tracker, target, { trim: true })}`
    return null
  }
  if (kind === 'amount') {
    const goal = weeklySumGoal(tracker)
    if (goal) return `This week: ${withUnit(`${fmtReal(weekSum(tracker, entries, date, { excludeDate: date }), scale)} of ${fmtShort(goal.target, scale)}`, unit)}`
    const target = dailyTarget(tracker)
    if (target != null) return `Goal ${withUnit(fmtShort(target, scale), unit)}`
    return null
  }
  if (kind === 'count') {
    const target = dailyTarget(tracker)
    return target != null ? `Goal ${fmtShort(target, scale)} a day` : null
  }
  if (kind === 'yesno') {
    // So many times a week, a month or a year (D-73): where that stood before the card's day.
    const times = isDay(date) ? timesReading(tracker, (entries || []).filter((e) => e?.value?.date && e.value.date < date), { now: dayNoon(date) }) : null
    if (times) return timesWords(times)
    const n = runOfDays(entries, date)
    return n > 1 ? `${n}-day streak` : null
  }
  if (kind === 'workout') {
    const distance = workoutWeekDistance(tracker, entries, date)
    if (distance) return `This week: ${distance}`
    const per = Number(g?.cadence?.timesPerPeriod)
    const from = weekStart(date)
    const days = new Set((entries || []).map((e) => e?.value?.date).filter((d) => d && d >= from && d < date))
    if (g?.type === 'streak' && g.cadence?.frequency === 'weekly' && per > 0) return `${days.size} of ${per} this week`
    return null
  }
  if (kind === 'note' || kind === 'choice') {
    const before = (entries || []).filter((e) => e?.value?.date && e.value.date < date)
    const last = before[before.length - 1]
    if (!last) return null
    const w = dayWord(last.value.date, date, locale)
    return w ? `Last note ${w}` : null
  }
  // A time card's clock face prints today's total itself (one fact, one place).
  if (kind === 'project') {
    const ms = tracker?.value?.milestones || []
    if (!ms.length) return null
    return `${ms.filter((m) => m?.done).length} of ${ms.length} steps`
  }
  return null
}

/**
 * A workout's weekly distance goal (workout.weeklyDistanceGoal's reach: the
 * distance column summed over the Monday-start week) as its card's header
 * reads it, the week before the card's day as an amount's does: "17.3 of 40
 * km", "3,500 of 5,000 m". null for anything else, and while the distance
 * column is private (its values may sit in parts this device hasn't read).
 */
function workoutWeekDistance(tracker, entries, date) {
  if (!isWorkout(tracker)) return null
  const g = goalOf(tracker)
  if (g?.type !== 'reach' || g.aggregation !== 'sum' || g.targetValue == null || (g.basis || 'field') !== 'field' || g.key !== 'distance') return null
  if (!(g.period === 'week' || (!g.period && g.cadence?.frequency === 'weekly'))) return null
  const col = (tracker.value?.fields || []).find((f) => f?.key === 'distance')
  if (!col || !isMeasured(tracker, { field: 'distance' }) || fieldVisibility(tracker, col) === 'private') return null
  const from = weekStart(date)
  if (!from) return null
  let sum = 0
  for (const e of entries || []) {
    const d = e?.value?.date
    if (!d || d < from || d >= date) continue
    const n = Number((e.value.fields || []).find((fv) => fv?.key === 'distance')?.value)
    if (Number.isFinite(n)) sum += n
  }
  const scale = col.scale || 0
  return measuredOf(tracker, fromStored(sum, scale), fromStored(Number(g.targetValue) || 0, scale), { field: 'distance' })
}

/** Days in a row kept (value above 0) up to the day before `date`, plus `date` when kept. */
export function runOfDays(entries, date) {
  const kept = new Set((entries || []).filter((e) => (Number(e?.value?.value) || 0) > 0).map((e) => e.value.date))
  let n = 0
  let d = kept.has(date) ? date : addDays(date, -1)
  while (d && kept.has(d)) {
    n++
    d = addDays(d, -1)
  }
  return n
}

/* ==========================================================================
   Context: this week, the last note
   ========================================================================== */

/**
 * The Monday-start week holding `date`, up to it, as a chart's columns:
 * { labels: ['M', …, 'Today'], longLabels: ['Monday', …, 'Today'],
 *   values (real numbers or null; time in minutes), todayIndex, todayEmpty,
 *   beforeWord ('Yesterday': the day before `date`, in words) }.
 * `today` (a day key): on another day's card (last night's catch-up) the
 * card's own day is named ('S', 'Sunday'), not called Today, and the day
 * before it is named too ('Saturday').
 */
export function weekSeries(tracker, entries, date, { locale, today = null } = {}) {
  const from = weekStart(date)
  if (!from) return { labels: [], longLabels: [], values: [], todayIndex: 0, todayEmpty: true, beforeWord: 'Yesterday' }
  const other = isDay(today) && today !== date
  const days = []
  for (let d = from; d && d <= date; d = addDays(d, 1)) days.push(d)
  const time = substrateOf(tracker) === 'time'
  const values = days.map((d) => {
    const on = (entries || []).filter((e) => e?.value?.date === d)
    if (!on.length) return null
    if (time) return Math.round(on.reduce((n, e) => n + (Number(e.value.value) || 0), 0) / 60)
    return realValue(tracker, on[on.length - 1])
  })
  const last = (i) => i === days.length - 1 && !other
  const labels = days.map((d, i) => (last(i) ? 'Today' : WEEKDAY_LETTERS[isoWeekday(d) - 1]))
  const longLabels = days.map((d, i) => (last(i) ? 'Today' : weekdayName(d, locale)))
  const todayIndex = days.length - 1
  const beforeWord = other ? weekdayName(addDays(date, -1), locale) : 'Yesterday'
  return { labels, longLabels, values, todayIndex, todayEmpty: values[todayIndex] == null, beforeWord }
}

/** The newest note logged before `date`: { text, date } or null. */
export function lastNoteBefore(entries, date) {
  const before = (entries || []).filter((e) => e?.value?.date && e.value.date < date && String(e.value.note || '').trim())
  const e = before[before.length - 1]
  return e ? { text: String(e.value.note).trim(), date: e.value.date } : null
}

/** "Your note yesterday", "Your note on Thursday", "Your last note". */
export function noteTitle(noteDate, date, locale) {
  const w = dayWord(noteDate, date, locale)
  if (w === 'yesterday') return 'Your note yesterday'
  if (w && w !== 'today' && !/\d/.test(w)) return `Your note on ${w}`
  return 'Your last note'
}

/** "Average 3.3. Yesterday: Good." (DD2; "Saturday: Good." on Sunday's catch-up), from a rating week. */
export function ratingWeekNote(tracker, series) {
  const past = series.values.slice(0, series.todayIndex).filter((v) => v != null)
  if (!past.length) return null
  const avg = Math.round((past.reduce((a, b) => a + b, 0) / past.length) * 10) / 10
  const y = series.values[series.todayIndex - 1]
  return y != null ? `Average ${formatNum(avg)}. ${series.beforeWord || 'Yesterday'}: ${ratingWord(tracker, y)}.` : `Average ${formatNum(avg)}.`
}

/* ==========================================================================
   Readings of an answer (the undo strip, the queue, the summary)
   ========================================================================== */

/**
 * What an answer reads as:
 *   { strip: 'Good' | 'done' | '5.9 km' | 'same as Thursday' | …   after "Mood: "
 *     value: 'Good' | 'Done' | '5.9 km' | 'Same as Thursday' | …    a summary row or queue reading
 *     extra: 'goal reached' | '20.0 of 20 this week' | null }        the summary's dim words
 * `answer` is { status: 'answered'|'skipped'|'logged'|'later'|'ask', entries
 * (what this occurrence wrote, or the day's entry), previous (the session
 * before, for a workout), running (a clock on it), date, today }.
 *
 * With `pace: true` (the summary's rows), an answer to a goal with a date
 * or checkpoints (D-30) whose `extra` would be empty says its pace after
 * it, over `allEntries` ("on pace", "3 books behind the pace"; `now`, else
 * noon today, and `partsState` for a goal over a private column). Its
 * `value` and `strip` never carry it, so a post never says it.
 */
export function answerReading(tracker, kind, answer = {}) {
  const r = baseReading(tracker, kind, answer)
  const { status = 'answered', pace = false, allEntries, now, today, date, partsState } = answer
  if (!pace || r.extra || status !== 'answered' || kind === 'project' || !Array.isArray(allEntries) || !allEntries.length) return r
  const day = isDay(today) ? today : date
  const words = paceClause(tracker, allEntries, { now: now || (isDay(day) ? dayNoon(day) : new Date()), partsState })
  return words ? { ...r, extra: words } : r
}

function baseReading(tracker, kind, answer = {}) {
  const { status = 'answered', entries = [], allEntries = [], previous = null, running = false, date, today, locale } = answer
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  if (status === 'skipped') {
    const day = isDay(date) && isDay(today) && date !== today ? dayWord(date, today, locale) : null
    const no = noLabelFor(tracker, kind, { day }) || 'Not today'
    return { strip: lower(no), value: no, extra: null }
  }
  if (status === 'later') return { strip: 'saved for later', value: 'Later', extra: null }
  if (status === 'ask') return { strip: 'not asked yet', value: 'Not asked yet', extra: null }
  const e = entries[entries.length - 1] || null

  if (kind === 'rating') {
    const v = realValue(tracker, e)
    if (v == null) return blank()
    const w = ratingWord(tracker, v)
    return { strip: w, value: w, extra: null }
  }
  if (kind === 'yesno') {
    const v = realValue(tracker, e)
    if (v == null) return blank()
    return v > 0 ? { strip: 'done', value: 'Done', extra: null } : { strip: 'not today', value: 'Not today', extra: null }
  }
  if (kind === 'count') {
    const v = realValue(tracker, e)
    if (v == null) return blank()
    const target = dailyTarget(tracker)
    if (target != null && target > 0) {
      const text = `${fmtReal(v, scale)} of ${fmtShort(target, scale)}`
      return { strip: text, value: text, extra: v >= target ? 'goal reached' : null }
    }
    const text = withUnit(fmtReal(v, scale), unit)
    return { strip: text, value: text, extra: null }
  }
  if (kind === 'amount' && isMeasured(tracker)) {
    const v = realValue(tracker, e)
    if (v == null) return blank()
    const text = measuredFigure(tracker, v)
    const goal = weeklySumGoal(tracker)
    const extra =
      goal && date ? `${measuredFigure(tracker, weekSum(tracker, allEntries, date), { bare: true })} of ${measuredFigure(tracker, goal.target, { trim: true, bare: true })} this week` : null
    return { strip: text, value: text, extra }
  }
  if (kind === 'amount') {
    const v = realValue(tracker, e)
    if (v == null) return blank()
    const text = withUnit(fmtReal(v, scale), unit)
    const goal = weeklySumGoal(tracker)
    const extra = goal && date ? `${fmtReal(weekSum(tracker, allEntries, date), scale)} of ${fmtShort(goal.target, scale)} this week` : null
    return { strip: text, value: text, extra }
  }
  if (kind === 'workout') {
    if (!entries.length) return blank()
    if (previous && sameRows(entries, previous.rows)) {
      const w = dayWord(previous.date, today || date, locale)
      const text = w ? `same as ${w}` : 'same as last time'
      return { strip: text, value: cap(text), extra: null }
    }
    if (isWorkout(tracker)) {
      // One row reads its figure ("10.2 km · 52:10 · 5:07 /km"), more are counted ("2 runs").
      const sport = sportOf(tracker)
      const text = entries.length === 1 ? rowFigure(tracker, entries[0]) || sport.label : countWords(entries.length, sport)
      return { strip: text, value: text, extra: null }
    }
    const rows = sessionRows(tracker, entries)
    const text = rows.length === 1 ? rows[0].name : `${rows.length} rows`
    return { strip: text, value: text, extra: null }
  }
  if (kind === 'note') {
    const text = firstWords(e?.value?.title || e?.value?.note || '', 28)
    return text ? { strip: 'noted', value: text, extra: null } : blank()
  }
  if (kind === 'choice') {
    const text = String(e?.value?.choice || '').trim()
    return text ? { strip: text, value: text, extra: null } : blank()
  }
  if (kind === 'time') {
    if (running && !entries.length) return { strip: 'clock started', value: 'Clock running', extra: null }
    // Answered with the clock, which was then put away without a session.
    if (!entries.length) return { strip: 'clock stopped', value: 'Clock stopped', extra: null }
    const secs = entries.reduce((n, x) => n + (Number(x?.value?.value) || 0), 0)
    if (!secs) return running ? { strip: 'clock started', value: 'Clock running', extra: null } : blank()
    const text = formatDurationPadded(secs)
    const cat = String(e?.value?.choice || '').trim()
    return { strip: text, value: cat ? `${text} · ${cat}` : text, extra: null }
  }
  if (kind === 'project') return { strip: 'a step done', value: 'A step done', extra: null }
  if (kind === 'game') return { strip: 'played', value: 'Played', extra: null }
  return blank()
}

const blank = () => ({ strip: 'done', value: 'Done', extra: null })

function firstWords(text, max = 28) {
  const s = String(text || '').replace(/\s+/g, ' ').trim()
  if (!s) return ''
  return s.length > max ? `${s.slice(0, max - 1).trimEnd()}…` : s
}

/* ==========================================================================
   The sequence: every card of one occurrence, in order
   ========================================================================== */

// One tracker's entries from entriesByTracker (an object keyed by URI, or a Map).
function entriesOfUri(entriesByTracker, uri) {
  const list = entriesByTracker instanceof Map ? entriesByTracker.get(uri) : entriesByTracker?.[uri]
  return Array.isArray(list) ? list : []
}

/**
 * Every tracker this occurrence can ask, for the progress bar, the desktop
 * queue and the summary: the ones already done (answered, skipped, or a
 * number logged outside it today) in the check-in's order, then the queue
 * (queueFor: still to ask, Later at the end). Each: { uri, tracker, status:
 * 'answered' | 'skipped' | 'logged' | 'ask', later }. `order: 'checkin'`
 * keeps every item in the check-in's own order (the summary).
 *
 * A real no stands until the day gets a value: a number tracker said no to
 * here and then logged on its own page that day reads as logged (as
 * utils/checkin.js#queueFor judges it), so the summary shows the run, not
 * "No run today".
 */
export function sequenceFor(checkin, occurrence, trackers, entriesByTracker, later, day, { order = 'flow' } = {}) {
  const queue = queueFor(checkin, occurrence, trackers, entriesByTracker, later, day)
  const queued = new Map(queue.map((q) => [q.uri, q]))
  const occ = readOccurrence(occurrence)
  const date = occ?.date ?? (isDay(day) ? day : null)
  const answered = new Set(occ?.answered || [])
  const skipped = new Set(occ?.skipped || [])
  const loggedOn = (t) => !!date && usesDayRkey(t) && !!dayEntry(entriesOfUri(entriesByTracker, t.uri), date)
  const byUri = new Map((Array.isArray(trackers) ? trackers : []).filter((t) => t?.uri).map((t) => [t.uri, t]))
  const seen = new Set()
  const all = []
  for (const uri of Array.isArray(checkin?.trackers) ? checkin.trackers : []) {
    if (typeof uri !== 'string' || seen.has(uri) || !mayAskAbout(checkin, uri)) continue
    seen.add(uri)
    const t = byUri.get(uri)
    if (!t || isReadOnly(t) || hasConnection(t)) continue
    const q = queued.get(uri)
    const status = q ? 'ask' : answered.has(uri) ? 'answered' : skipped.has(uri) && !loggedOn(t) ? 'skipped' : 'logged'
    all.push({ uri, tracker: t, status, later: !!q?.later })
  }
  if (order === 'checkin') return all
  const done = all.filter((x) => x.status !== 'ask')
  const ask = queue.map((q) => all.find((x) => x.uri === q.uri)).filter(Boolean)
  return [...done, ...ask]
}

/* ==========================================================================
   Which occurrence the flow opens
   ========================================================================== */

/**
 * What opening a check-in does at `now` (P3.4):
 *   { action: 'resume', rkey, date, n }   an occurrence to carry on with
 *   { action: 'start', date, n }          startOccurrence(id, date, n) first
 *   { action: 'summary', rkey, date }     today's is done and nothing is left: show it
 *   { action: 'none', next }              nothing to ask (paused, or nothing due until `next`)
 * In order: the one in progress; a slot due, waiting, open or caught up
 * (startTarget); an occurrence finished with Later cards still to ask (today's,
 * then last night's until the catch-up closes); an upcoming slot today started
 * early, or one more for an anytime or count check-in; today's finished one.
 * An anytime or count check-in never starts one more with nothing to ask (its
 * trackers all logged that day): every visit would add a finished record to
 * the week's count and the streak with nothing answered. It shows today's
 * last summary instead, or `none` with `logged: true`.
 * `ctx` = { device, records, trackers, entriesByTracker, laterFor(id, date),
 * pausedUntil, pauses }.
 */
export function resolveOccurrence(checkin, now, ctx = {}) {
  const { device = null, records = [], trackers = [], entriesByTracker = {}, laterFor = () => [], pausedUntil, pauses } = ctx
  const opts = { pausedUntil, pauses }
  const today = dayKey(now)
  if (!checkin?.id || !today) return { action: 'none', next: null }
  const id = checkin.id
  const next = nextOccurrence(checkin, device, records, now, opts)
  const target = startTarget(checkin, device, records, now, opts)
  if (target?.resume) return { action: 'resume', rkey: target.rkey, date: target.date, n: target.n }
  const kind = normalizeSchedule(checkin.schedule).kind
  const unscheduled = kind === 'anytime' || kind === 'count'
  // What a fresh occurrence would ask: a game already played that day counts
  // as logged (its card would only link that match).
  const asks = (date) =>
    queueFor(checkin, null, trackers, entriesByTracker, laterFor(id, date), date).some(
      (q) => cardKindFor(q.tracker) !== 'game' || !gameSessionOn(entriesByTracker[q.uri], date),
    )
  const startable = !!target && (!unscheduled || asks(target.date))
  if (startable && next && next.state !== 'upcoming') return { action: 'start', date: target.date, n: target.n }

  // Finished, but with cards put off: carry on with those.
  const leftover = (o) => o && queueFor(checkin, o.record, trackers, entriesByTracker, laterFor(id, o.date), o.date).length > 0
  const todays = occurrenceStates(checkin, device, records, today, now, opts).filter((o) => o.record && o.finished)
  const lastToday = todays[todays.length - 1]
  if (leftover(lastToday)) return { action: 'resume', rkey: lastToday.rkey, date: lastToday.date, n: lastToday.n }
  const yesterday = addDays(today, -1)
  const cu = catchUpFor(checkin, device, records, now, { ...opts, later: laterFor(id, yesterday) })
  if (cu?.reason === 'later' && leftover(cu.occurrence)) {
    return { action: 'resume', rkey: cu.occurrence.rkey, date: cu.occurrence.date, n: cu.occurrence.n }
  }

  if (startable) return { action: 'start', date: target.date, n: target.n }
  // Today's own (a weekly count's period holds the week's other days too).
  if (lastToday && (!unscheduled || lastToday.date === today)) return { action: 'summary', rkey: lastToday.rkey, date: lastToday.date }
  if (target) return { action: 'none', next: null, logged: true }
  return { action: 'none', next: next?.at || null }
}

/**
 * The occurrence a summary shows when the route doesn't name one: the newest
 * started occurrence of the check-in dated today, else yesterday (a catch-up),
 * else null.
 */
export function summaryOccurrence(checkinId, records, today) {
  const mine = (records || [])
    .map((r) => readOccurrence(r))
    .filter((o) => o && o.checkin === checkinId && o.startedAt && (o.date === today || o.date === addDays(today, -1)))
    .sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : a.n - b.n))
  const todays = mine.filter((o) => o.date === today)
  return (todays.length ? todays : mine).pop()?.record || null
}

/* ==========================================================================
   The summary's words
   ========================================================================== */

const WORDS = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten']

/** 0..10 in words ("five"), digits above. */
export function numberWord(n) {
  const k = Math.trunc(Number(n) || 0)
  return k >= 0 && k <= 10 ? WORDS[k] : String(k)
}

/**
 * D3's line: "Five answered, one for later. Tap any to change it." Parts
 * with a zero are left out; skips are "said no to"; trackers left unasked
 * (you left) are "still to ask". `layout: 'desktop'` says choose, not tap.
 */
export function summaryLine({ answered = 0, skipped = 0, later = 0, open = 0 } = {}, { layout = 'phone' } = {}) {
  const parts = []
  if (answered) parts.push(`${numberWord(answered)} answered`)
  if (skipped) parts.push(`${numberWord(skipped)} said no to`)
  if (later) parts.push(`${numberWord(later)} for later`)
  if (open) parts.push(`${numberWord(open)} still to ask`)
  if (!parts.length) return 'Nothing answered yet.'
  return `${cap(parts.join(', '))}. ${layout === 'desktop' ? 'Choose' : 'Tap'} any to change it.`
}

/**
 * The words after a challenge figure on the summary (D3 "53.5 km in
 * October"): "in October" when the challenge runs inside one calendar month,
 * else "so far". Dates are the challenge's startDate and endDate.
 */
export function challengePeriodWords(startDate, endDate, locale) {
  const a = String(startDate || '').slice(0, 7)
  const b = String(endDate || '').slice(0, 7)
  if (!/^\d{4}-\d{2}$/.test(a) || a !== b) return 'so far'
  const d = parseDay(`${a}-01`)
  return d ? `in ${d.toLocaleDateString(locale, { month: 'long' })}` : 'so far'
}

const ORDINAL = (n) => {
  const i = Math.trunc(Number(n))
  const t = i % 100
  const last = i % 10
  return `${i}${t >= 11 && t <= 13 ? 'th' : last === 1 ? 'st' : last === 2 ? 'nd' : last === 3 ? 'rd' : 'th'}`
}

/**
 * Where you stand in a challenge an answer counted in (D3 "Now 2nd in Autumn
 * kilometres"), from a ranked board (hooks/useChallengeBoard: the public
 * standings the AppView serves, or a group's from its members' repos), whose
 * rows carry `rank` (ties share one) and `you`. Only a board with someone
 * else on it gives a rank; anything else (no board yet, only you, you not on
 * it) says nothing, so the row reads the challenge's name alone.
 *   raceRank(ranked) → 2 | null;  raceTitle('Autumn kilometres', 2) → 'Now 2nd in Autumn kilometres'
 */
export function raceRank(ranked) {
  const rows = Array.isArray(ranked) ? ranked : []
  if (rows.length < 2) return null
  const me = rows.find((r) => r && r.you)
  const n = Number(me?.rank)
  return Number.isInteger(n) && n > 0 ? n : null
}

export function raceTitle(name, rank) {
  const words = String(name || '').trim() || 'A challenge'
  return Number.isInteger(rank) && rank > 0 ? `Now ${ORDINAL(rank)} in ${words}` : words
}

/** How long a Later card stays open (D3 "Later, open till noon"). */
export function laterWords(checkin) {
  const kind = normalizeSchedule(checkin?.schedule).kind
  if (kind === 'times') return CATCH_UP_UNTIL === '12:00' ? 'Later, open till noon' : `Later, open till ${clockTime(CATCH_UP_UNTIL)}`
  if (kind === 'count' && normalizeSchedule(checkin?.schedule).period === 'week') return 'Later, open this week'
  return 'Later, open today'
}

const listWords = (names) => (names.length <= 1 ? names.join('') : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`)

/**
 * The one privacy sentence (spec §7, D3), from the visibilities of the
 * trackers whose answers it shows: { kind: 'public' | 'off-profile' | 'space', text }.
 *   all public       "Your answers are public."
 *   all off          "Your answers are off your profile."
 *   mixed            "Mood is off your profile. The rest is public."
 * A form whose columns have a visibility of their own (P8.3, D-26) names
 * them, as "<tracker>’s <column>": an off-your-profile column of a public
 * tracker joins the off-your-profile names, and a private column says it is
 * kept in your private space, and then the not-encrypted sentence follows
 * (SPACE_COPY.notEncrypted, as the log sheet's line does):
 *   "Mood and Ride’s Calories are off your profile, and Ride’s Heart rate is
 *    kept in your private space. The rest is public. A space limits who can
 *    ask for the data. It isn’t encrypted: …"
 * A private check-in's answers in your private space (D-50) are named the same
 * way; all of them, "Your answers are kept in your private space. A space …".
 * A tracker with none reads as before. null with no trackers.
 */
export function privacySentence(trackers = []) {
  const list = (trackers || []).filter(Boolean)
  if (!list.length) return null
  if (list.some((t) => hasFieldVisibility(t) || trackerVisibility(t) === 'private')) return columnPrivacySentence(list)
  const off = list.filter((t) => t.value?.visibility !== 'public')
  if (!off.length) return { kind: 'public', text: list.length === 1 ? `${nameOf(list[0])} is public.` : 'Your answers are public.' }
  if (off.length === list.length) {
    return { kind: 'off-profile', text: list.length === 1 ? `${nameOf(list[0])} is off your profile.` : 'Your answers are off your profile.' }
  }
  const names = off.map(nameOf)
  if (names.length > 3) return { kind: 'public', text: `${cap(numberWord(names.length))} of these are off your profile. The rest is public.` }
  return { kind: 'public', text: `${listWords(names)} ${names.length === 1 ? 'is' : 'are'} off your profile. The rest is public.` }
}

// privacySentence with a form's own column visibilities in it, or a tracker kept in your private space.
function columnPrivacySentence(list) {
  const off = []
  const kept = []
  let publicTrackers = 0
  let privateTrackers = 0
  for (const t of list) {
    const vis = trackerVisibility(t)
    if (vis === 'public') publicTrackers++
    else if (vis === 'private') {
      privateTrackers++
      kept.push(nameOf(t))
    } else off.push(nameOf(t))
    if (vis === 'private' || !hasFieldVisibility(t)) continue
    for (const f of t.value?.fields || []) {
      const col = `${nameOf(t)}’s ${String(f?.label || f?.key || '').trim() || 'column'}`
      const v = fieldVisibility(t, f)
      if (v === 'private') kept.push(col)
      else if (v === 'unlisted' && vis === 'public') off.push(col)
    }
  }
  const be = (n) => (n === 1 ? 'is' : 'are')
  // Up to three by name, else counted ("four of these", "five columns").
  const named = (names, many) => (names.length <= 3 ? listWords(names) : `${numberWord(names.length)} ${many}`)
  if (privateTrackers === list.length) {
    return { kind: 'space', text: `${list.length === 1 ? `${nameOf(list[0])} is` : 'Your answers are'} kept in your private space.`, notEncrypted: SPACE_COPY.notEncrypted }
  }
  const allOff = !publicTrackers && !privateTrackers
  const offPart = allOff
    ? list.length === 1
      ? `${nameOf(list[0])} is off your profile`
      : 'your answers are off your profile'
    : off.length
      ? `${named(off, 'of these')} ${be(off.length)} off your profile`
      : ''
  const keptPart = kept.length ? `${named(kept, privateTrackers ? 'of these' : 'columns')} ${be(kept.length)} kept in your private space` : ''
  if (!offPart && !keptPart) return { kind: 'public', text: list.length === 1 ? `${nameOf(list[0])} is public.` : 'Your answers are public.' }
  const head = cap([offPart, keptPart].filter(Boolean).join(', and '))
  // Something kept in your private space: the not-encrypted sentence follows.
  const notEncrypted = kept.length ? ` ${SPACE_COPY.notEncrypted}` : ''
  return { kind: publicTrackers ? 'public' : 'off-profile', text: `${head}.${publicTrackers ? ' The rest is public.' : ''}${notEncrypted}` }
}

/**
 * The streak with its rule printed (D3, spec §9, §10.11):
 *   { value: '24 days', rule: 'Days you checked in. One rest day a week is fine.' }
 * for the daily kinds; weeks for a weekly count ("6 weeks", "Weeks you
 * checked in twice."); no rest day for anytime. null when there is no streak.
 */
export function streakWords(checkin, result) {
  const n = Number(result?.length) || 0
  if (n < 1) return null
  const s = normalizeSchedule(checkin?.schedule)
  if (result.unit === 'week') {
    const times = s.count === 1 ? 'once' : s.count === 2 ? 'twice' : `${s.count} times`
    return { value: `${n} ${n === 1 ? 'week' : 'weeks'}`, rule: `Weeks you checked in ${times}.` }
  }
  const value = `${n} ${n === 1 ? 'day' : 'days'}`
  if (s.kind === 'anytime') return { value, rule: 'Days you checked in.' }
  if (s.kind === 'count' && s.count > 1) {
    const times = s.count === 2 ? 'twice' : `${s.count} times`
    return { value, rule: `Days you checked in ${times}. One rest day a week is fine.` }
  }
  return { value, rule: 'Days you checked in. One rest day a week is fine.' }
}

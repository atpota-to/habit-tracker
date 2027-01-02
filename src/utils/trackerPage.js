// A tracker's page (pure): the words and figures the page, the board's
// inspector and the Trackers list print about one tracker. Plan P4.3, spec §6
// "A tracker", artboards D6 and the DD3 inspector.
//
//   visibilityOf(t)        Public / Off your profile / A private space (spec §7)
//   goalRowWords(t)        "20 km a week" (D6's Goal row)
//   askedIn(t, checkins)   which check-ins ask for it, and the row's words
//   heroModel(...)         the head: "This week · 14.1 of 20 km", the bar, the note
//   monthModel(...)        the month as MonthGrid's props, with its total
//   weekStats(...)         a number tracker's week in figures
//   figureSpec(...)        the head's or the row's figure, as a metric would say it
//   metricTiles(...)       a tracker's metrics as tiles (D-26 A, P8.2)
//   metricYields(...)      what the page's own parts leave to a tile
//   formBests(...)         a form's Best, less a column's row a tile prints
//   historyItems(...)      every entry, newest first, as lines
//   dayWords(key, now)     a day as History names it ("Today", "Thu 15", "Tue 29 Sep")
//   mainAction(...)        the foot: the main action and the quick pick
//   missingState(...)      why one of your records isn't in the store yet
//   workoutWeek(...)       a workout's week: its distance, its count, its goal
//                          (P8.5, D-28; the head, the list row, the board's
//                          tile and Home all read it)
//   workoutRowWords(...)   that week as its list row and Home's row say it
//   workoutBestRows(...)   a workout's Best: the longest and the fastest
//   noWorkoutsYet(t, es)   a workout with nothing logged: no metric tile or line
//   latestRoute(...)       a workout's newest route, for its page's head (P8.6, D-28)
//
// The glyph and colour a tracker wears are utils/trackerGlyph.js's, as on
// every other screen.
//
// No React, no store, no Date.now() without a `now` argument where the answer
// depends on the day: everything runs under plain Node
// (scripts/check-trackers.mjs). Copy follows spec §7: sentence case, units
// after values, durations as "1h 06m", no em dashes, the three visibility
// words.

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { fromStored } from './scale.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, parseDayKey, weekWindow, weekdayName, dayName, shortDate, isoToDate } from './dates.js'
import { clockSpan, clockTime } from './timeOfDay.js'
import { valuesByDate, PERIOD_LABEL } from './metrics.js'
import { countFromDay, deriveGoalStatus } from './goals.js'
import { countNouns, goalClause } from './goalText.js'
import { fmtReal, fmtShort, figureFor, weekNumberFigures } from './readings.js'
import { countsRecords, hasConnection, knownSource, unitFor } from './connection.js'
import { isLinked } from './linkSources.js'
import { LIBRARY_WORDS, libraryHero, libraryOf, underWayWords } from './library.js'
import { isSpaceUri } from './spaceUri.js'
import { goalPartsHold, resolveMilestones, stepsInOrder } from './project.js'
import { bestByName, bestPerField, lastSession, namingField, fieldDisplay } from './dataset.js'
import { liveMatchRkey, matchReading, matchWho } from './game.js'
import { figureDecimals, figureUnit, isMeasured, measuredFigure, measuredFigureStored, pickName, recordScale, recordToDisplay } from './figures.js'
import { goalFigureOpts, measuredChange, typedPlaces } from './figureHelpers.js'
import { MAX_CHECKPOINTS, canStartAgain, checkpointRow, checkpointsOf, countsWhole, dayText, goalPlan, hasPlan, paceLine, paceMark, paceNote, paceRows, paceShort, reachAggOf, startAgainGoal, startAgainWords } from './goalPace.js'
import { PERIOD_WORDS, deriveMetric, deriveMetrics, metricsOf } from './trackerMetrics.js'
import { PRIVATE_LOCK_WORDS, privateFieldKeys, privatePartsHold, routeIsPrivate, routeOf, stripForTemplate } from './fieldPrivacy.js'
import { countWords, isWorkout, routeLabel, routesOf, rowFigure, rowReading as workoutRowReading, sportOf, workoutBests } from './workout.js'
import { routeDayWords } from './dates.js'
import { isRecordNotFound } from './recordNotFound.js'
import { readOnlyWords } from './limits.js'
import { timesFigure, timesGoalOf, timesNote, timesReading, timesSlots } from './timesGoal.js'

const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`
const withUnit = (s, unit) => `${s}${unit ? ` ${unit}` : ''}`
const cap = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s)
const scaleOf = (t) => t?.value?.scale || 0
const unitOf = (t) => t?.value?.unit || ''
const nameOf = (t) => t?.value?.name || 'This tracker'
const realOf = (e, scale) => {
  const v = Number(e?.value?.value)
  return Number.isFinite(v) ? fromStored(v, scale) : null
}

/* ==========================================================================
   A record of yours the store doesn't hold
   ========================================================================== */

/**
 * Why one of your own records (a tracker at its link, a board in `?board=`)
 * isn't in the store, from the store's `status`, `loadedAt` and `settledAt`
 * and whether the device is online:
 *
 *   'wait'     this session's load hasn't come back yet
 *   'offline'  nothing whole has loaded on this device, and it's offline
 *   'failed'   the load came back failed or partial, so its absence proves
 *              nothing (Try again)
 *   'gone'     a whole load came back without it
 *
 * A snapshot makes the store 'ready' at once with `loadedAt` null; only a
 * load whose every read answered sets `loadedAt` (a failed or partial one
 * sets only `settledAt`). A first load that fails with no snapshot is
 * `status: 'error'`.
 */
export function missingState({ status, loadedAt = null, settledAt = null } = {}, online = true) {
  if (status === 'error') return online === false ? 'offline' : 'failed'
  if (status !== 'ready') return 'wait'
  if (loadedAt) return 'gone'
  if (online === false) return 'offline'
  return settledAt ? 'failed' : 'wait'
}

/**
 * Someone else's record whose public read threw: 'missing' when something
 * answered no (its PDS has no such record; the PLC directory has no such
 * account or a tombstone, 404 or 410; a handle that no longer resolves; a DID
 * this app can't resolve or one with no PDS), 'failed' when nothing answered
 * (a network error, a server error, a timeout, a page that isn't JSON, a
 * PDS's 404 that doesn't say the record isn't there), so Try again can help.
 * The resolver's own errors carry the HTTP status only in their message
 * ("…: HTTP 404"), so it is read from there.
 */
export function remoteReadFailure(e) {
  if (e?.status === 404 && !isRecordNotFound(e)) return 'failed'
  const status = Number(e?.status) || Number(/HTTP (\d{3})\b/.exec(String(e?.message || ''))?.[1]) || 0
  if (status) return status >= 500 || status === 408 || status === 429 ? 'failed' : 'missing'
  const name = e?.name || ''
  if (name === 'TypeError' || name === 'AbortError' || name === 'TimeoutError' || name === 'SyntaxError') return 'failed'
  return 'missing'
}

/* ==========================================================================
   Who can see it, the goal, the check-ins that ask
   ========================================================================== */

/**
 * Where a connected tracker's numbers come from, in plain words (spec §2.6:
 * never an NSID): "your Bluesky posts" or "your Bluesky followers" for one we
 * know (connection.js#knownSource, the names the connection form uses), else
 * "another app", or "records that name you" (D-69).
 */
export function sourceName(connection) {
  const k = knownSource(connection)
  return k ? `your ${k.name}` : isLinked(connection) ? 'records that name you' : 'another app'
}

/** Is the tracker in a space (a permissioned repo)? */
export function inSpace(tracker) {
  return !!tracker?.space || isSpaceUri(tracker?.uri)
}

const joinNames = (xs) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`)
const HOLD_WHY = { loading: 'which hasn’t loaded yet', unavailable: 'which isn’t available here' }

/**
 * The line under History's head while a form's private values aren't in its
 * rows (D-26, P8.3; `hold`, usePrivatePartsHold's 'loading' or
 * 'unavailable'): "Heart rate is kept in your private space, which isn’t
 * available here." ("Heart rate and Power are kept …"), by the private
 * columns' names. null when nothing waits (no hold, an unknown one, or no
 * named private column).
 */
export function privateHistoryNote(tracker, hold) {
  const why = HOLD_WHY[hold]
  if (!why) return null
  const fields = Array.isArray(tracker?.value?.fields) ? tracker.value.fields : []
  const names = privateFieldKeys(tracker)
    .map((k) => String(fields.find((f) => f?.key === k)?.label || '').trim())
    .filter(Boolean)
  if (!names.length) return null
  return `${joinNames(names)} ${names.length === 1 ? 'is' : 'are'} kept in your private space, ${why}.`
}

/**
 * The three visibility words (spec §7): `{ kind: 'public' | 'off-profile' |
 * 'space', word }`. Anything not
 * marked public reads that way. "A private space" is always shown with
 * SPACE_COPY.notEncrypted beside it.
 */
export function visibilityOf(tracker) {
  if (inSpace(tracker)) return { kind: 'space', word: 'A private space' }
  if (tracker?.value?.visibility === 'public') return { kind: 'public', word: 'Public' }
  return { kind: 'off-profile', word: 'Off your profile' }
}

/**
 * The Goal row's value (D6 "20 km a week"): the goal in a few words, "No
 * goal" for an open tracker. A project has steps, not a goal: null.
 */
export function goalRowWords(tracker, { now = new Date() } = {}) {
  if (substrateOf(tracker) === 'project') return null
  const clause = goalClause(tracker, { now })
  if (!clause) return 'No goal'
  let words = clause.replace(/^goal /, '')
  const g = goalOf(tracker)
  // A latest-value target says "a day" only when it is a per-day benchmark
  // ("8 glasses a day", latestPerDay); a weight to come down to is just "70 kg".
  if (g?.type === 'reach' && latestPerDay(g)) words = `${words} a day`
  return cap(words)
}

/**
 * The check-ins that ask for this tracker, in the user's order:
 * `{ list: [{ id, name }], words, href: id | null, never }`. `words` is the
 * row's value ("Evening check-in", "Evening and Morning", "3 check-ins",
 * "Not in a check-in"); `href` names the one check-in to open, or null for
 * the list of check-ins. `never` is true for a tracker no check-in asks or
 * could be asked to from here (one that logs itself; one in a space that no
 * private check-in asks about, D-50), which has no "Asked in" row at all
 * (`words` is then '').
 *
 * @param {Array} checkins  the check-ins (state.checkins.value.checkins)
 */
export function askedIn(tracker, checkins = []) {
  const list = (checkins || [])
    .filter((c) => c?.id && Array.isArray(c.trackers) && c.trackers.includes(tracker?.uri))
    .map((c) => ({ id: c.id, name: bareCheckinName(c.name), paused: c.paused === true }))
  // A paused check-in asks for nothing: it counts only when nothing else asks.
  const active = list.filter((c) => !c.paused)
  const asking = active.length ? active : list
  const paused = !active.length && list.length > 0
  let words = 'Not in a check-in'
  // A check-in skips one that logs itself, whatever lists it (checkin.js),
  // and only a private one can ask about one in a space: the page's foot
  // (mainAction's reason) and the settings say why, so the page has no row.
  if (hasConnection(tracker) || (inSpace(tracker) && !list.length)) return { list, words: '', href: null, never: true }
  if (asking.length === 1) words = `${asking[0].name ? `${asking[0].name} check-in` : 'A check-in'}${paused ? ', paused' : ''}`
  else if (asking.length === 2 && !paused && asking.every((c) => c.name)) words = `${asking[0].name} and ${asking[1].name}`
  else if (asking.length > 1) words = `${asking.length} ${paused ? 'paused check-ins' : 'check-ins'}`
  return { list, words, href: asking.length === 1 ? asking[0].id : null, never: false }
}

// "Morning check-in" and "Morning" both name the Morning check-in.
function bareCheckinName(name) {
  return String(name || '')
    .trim()
    .replace(/\s*check-?in$/i, '')
    .trim()
}

/**
 * Someone else's tracker record, ready to copy as your own ("Track this
 * too", D15; data-map §6.6): the same setup, without the parts that act for
 * its owner. `share` would post to YOUR Bluesky on THEIR schedule and words,
 * `engagement` is their choice of who may reply, and a step linked to one of
 * their trackers (`trackerUri`) could never be ticked here, so it becomes a
 * plain step. copyTracker then drops timestamps, visibility and done.
 *
 * A form column's own `visibility` (P8.3, D-26) goes too, as the tracker's
 * does (D-20): the copy's columns start at the copier's defaults (public
 * within the copy's own visibility), so a copier without spaces never gets
 * a column locked to a private space it can't write. Duplicating your own
 * tracker (copyTracker) keeps it.
 *
 * A workout's `routes` (P8.6, D-28) goes as well: where the owner's routes
 * go is their choice, so the copy starts with routes off until the copier
 * turns them on. Duplicate keeps it.
 */
export function foreignCopy(record) {
  // `unitOverride` is the owner's own pin (a swimmer's yards, D-25): the copy
  // reads in the copier's system, so it goes, here and on every column.
  // Duplicating your own tracker (copyTracker) keeps it. How precise it is
  // (`precision`, D-54) stays, as a typed unit's does: it names the unit it is
  // for, so it reaches only a copier who reads that one.
  const { share: _share, engagement: _engagement, unitOverride: _pin, routes: _routes, ...rest } = record || {}
  if (Array.isArray(rest.fields) && rest.fields.some((f) => f && f.unitOverride != null)) {
    rest.fields = rest.fields.map((f) => {
      if (!f || f.unitOverride == null) return f
      const { unitOverride: _fieldPin, ...field } = f
      return field
    })
  }
  if (Array.isArray(rest.fields)) rest.fields = stripForTemplate(rest.fields)
  if (Array.isArray(rest.milestones)) {
    rest.milestones = rest.milestones.map((m) => {
      const { trackerUri: _link, done: _done, doneAt: _doneAt, ...step } = m || {}
      return { ...step, done: false }
    })
  }
  return rest
}

/* ==========================================================================
   The head
   ========================================================================== */

/**
 * What a list's entries are called, by how it is logged: a note a line
 * ("2 notes", "Last note Thursday"), a journal's entries ("Last entry
 * Tuesday"), a pick-a-word list's picks ("5 picks", "Last pick today").
 * `{ one, many, none }`, `none` the sentence for a list with nothing yet.
 */
export function listWords(tracker) {
  const input = inputMethodOf(tracker) || 'note'
  if (input === 'choice') return { one: 'pick', many: 'picks', none: 'Nothing picked yet.' }
  if (input === 'composer') return { one: 'entry', many: 'entries', none: 'No entries yet.' }
  return { one: 'note', many: 'notes', none: 'No notes yet.' }
}

const SCOPE_LABEL = { day: 'Today', week: 'This week', month: 'This month', year: 'This year' }
const SCOPE_WORDS = { day: 'today', week: 'this week', month: 'this month', year: 'this year' }
const FREQ_SCOPE = { __proto__: null, daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

function inWeek(entries, now) {
  const w = weekWindow(now, now)
  const from = w.cols[0].key
  const to = w.cols[6].key
  return (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d >= from && d <= to
  })
}

function onDay(entries, key) {
  return (entries || []).filter((e) => e?.value?.date === key)
}

/**
 * Is a latest-value target a per-day benchmark (Water's "8 glasses a day")?
 * Only one that climbs: the day starts at 0 and works up to it. A target to
 * come DOWN to ("70 kg", direction 'decrease') is a reading that holds until
 * the next one, whatever cadence the record carries (another client, MCP and
 * older records write one): it reads the last reading, as deriveGoalStatus
 * does, and never a 0 that would read as met before the day's weigh-in.
 */
export function latestPerDay(g) {
  if (!g || (g.aggregation || 'latest') !== 'latest') return false
  if (g.direction === 'decrease') return false
  return g.cadence?.frequency === 'daily' || g.period === 'day'
}

/**
 * The period a reach goal's figure counts over, exactly as the goal engine
 * scopes it (utils/metrics.js#entriesInScope): 'day' | 'week' | 'month', or
 * null for all time (and for a latest reading that is not per day). The
 * head, the board tile, the list row and the log sheet's "reaches 20" all
 * read this, so they never disagree with deriveGoalStatus.
 */
export function goalScopeOf(g) {
  if (!g) return null
  if ((g.aggregation || 'latest') === 'latest') return latestPerDay(g) ? 'day' : null
  if (g.scope === 'current' && (g.period === 'day' || g.period === 'week' || g.period === 'month')) return g.period
  return null
}
const goalScope = goalScopeOf

/** The words for a scope: 'today', 'this week', 'this month', '' for all time. */
export function scopeWords(scope) {
  return SCOPE_WORDS[scope] || ''
}

function lastDayWord(key, now) {
  if (!key) return ''
  const today = dayKey(now)
  if (key === today) return 'today'
  const y = new Date(now)
  y.setDate(y.getDate() - 1)
  if (key === dayKey(y)) return 'yesterday'
  const d = parseDayKey(key)
  const days = Math.round((parseDayKey(today) - d) / 864e5)
  return days < 7 ? weekdayName(key) : shortDate(key)
}

/* ==========================================================================
   A workout's week (P8.5, D-28)
   ========================================================================== */

// What a workout's head reads, as a metric would say it (figureSpec): this
// week's distance, and this week's count of rows.
const WORKOUT_DISTANCE = Object.freeze({ basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', choice: null })
const WORKOUT_COUNT = Object.freeze({ basis: 'count', aggregation: 'count', period: 'week', choice: null })
const DISTANCE_FIG = Object.freeze({ field: 'distance' })

// The same moment `weeks` weeks away (the wall clock kept, so a DST change
// never moves it a day).
function weeksFrom(now, weeks) {
  if (!weeks) return now
  const d = new Date(now)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() + 7 * weeks, d.getHours(), d.getMinutes(), d.getSeconds())
}

const columnOf = (tracker, key) => (Array.isArray(tracker?.value?.fields) ? tracker.value.fields : []).find((f) => f && f.key === key) || null

/**
 * Is a workout column's figure waiting on its private parts (P8.3)? True
 * when the column is private and fieldPrivacy#privatePartsHold holds (none
 * read this session and no row carrying one, or they can't be read here):
 * its values aren't in the rows yet, so no figure over it is printed
 * (architecture rule 9: a part not read is never read as none).
 */
function heldColumn(tracker, entries, key, ctx) {
  if (!privateFieldKeys(tracker).includes(key)) return false
  return !!privatePartsHold(tracker, Array.isArray(entries) ? entries : [], ctx?.partsState)
}

/**
 * A workout's week, the one reading its head (heroModel), its list row and
 * board tile (boardTiles) and Home print, so their words never disagree;
 * null for any tracker that isn't a workout (workout.js#isWorkout):
 *
 *   hasDistance  the distance column is on
 *   held         distance is a private column whose values aren't read yet
 *                (privatePartsHold): no distance figure is printed
 *   distance     { value: '27.5', unit: 'km', text: '27.5 km' }, the week's
 *                total in the viewer's units (a swim's or a row's metres or
 *                yards), '0' for a week with none; null when the column is
 *                off or held
 *   count        the week's rows; countText its words ("3 runs")
 *   goal         a weekly distance reach (basis field, key distance, sum,
 *                this week): { current: '17.3', target: '40 km', progress
 *                (0 to 1), left: '22.7 km' ('' once met), met }; else null
 *                (and null while held)
 *   streak       a weekly streak goal: { done: the week's rows, of: its
 *                times a week }; else null
 *   lastDate     the latest row's day key, any week; null for none
 *
 * `weekOffset` reads another week (-1 last week). `ctx.partsState` is the
 * store's { read, reachable } (trackerStore#getPartsState).
 */
export function workoutWeek(tracker, entries = [], { now = new Date(), weekOffset = 0, ctx } = {}) {
  if (!isWorkout(tracker)) return null
  const sport = sportOf(tracker)
  const at = weeksFrom(now, Number(weekOffset) || 0)
  const list = Array.isArray(entries) ? entries : []
  const week = inWeek(list, at)
  const count = week.length
  const hasDistance = !!columnOf(tracker, 'distance')
  const held = hasDistance && heldColumn(tracker, list, 'distance', ctx)
  let distance = null
  if (hasDistance && !held) {
    const d = deriveMetric(tracker, list, WORKOUT_DISTANCE, { now: at })
    if (!d.broken) {
      distance =
        d.value != null
          ? { value: d.figure, unit: d.unit, text: d.text }
          : {
              value: measuredFigure(tracker, 0, { ...DISTANCE_FIG, bare: true }) ?? '0',
              unit: figureUnit(tracker, DISTANCE_FIG),
              text: measuredFigure(tracker, 0, DISTANCE_FIG) ?? '0',
            }
    }
  }
  const g = goalOf(tracker)
  let goal = null
  if (distance && g?.type === 'reach' && g.basis === 'field' && g.key === 'distance' && g.aggregation === 'sum' && goalScopeOf(g) === 'week') {
    const status = deriveGoalStatus(tracker, list, { now: at })
    const current = Number(status?.current) || 0
    const target = Number(status?.target)
    if (Number.isFinite(target) && target > 0) {
      const met = current >= target
      goal = {
        current: measuredFigure(tracker, current, { ...DISTANCE_FIG, bare: true }) ?? formatNum(current),
        target: measuredFigure(tracker, target, { ...DISTANCE_FIG, trim: true }) ?? formatNum(target),
        progress: Math.max(0, Math.min(1, current / target)),
        left: met ? '' : measuredChange(tracker, current, target, DISTANCE_FIG)?.text ?? '',
        met,
      }
    }
  }
  const streak =
    g?.type === 'streak' && (g.cadence?.frequency || 'daily') === 'weekly' ? { done: count, of: Math.max(1, Math.floor(Number(g.cadence?.timesPerPeriod)) || 1) } : null
  const lastDate = list.reduce((m, e) => (e?.value?.date && e.value.date > m ? e.value.date : m), '') || null
  return { hasDistance, held, distance, count, countText: countWords(count, sport), goal, streak, lastDate }
}

/**
 * A workout's week as its list row says it, the same reading its page's head
 * prints (workoutWeek, above), so figureSpec 'row' (the week's
 * distance, else its count) describes it: "27.5 km this week"; under a
 * weekly distance reach "17.3 of 40 km this week"; under a weekly streak "2
 * of 3 runs this week"; with the distance column off "3 runs this week";
 * never logged "No runs yet"; '' while a private distance waits for its
 * parts (never a 0 that reads as none, architecture rule 9). null for any
 * tracker that isn't a workout. Home's rows (homeModel.js#rowReading) and
 * the log sheet's picker read it too.
 *
 * @param {{ now?: Date, ctx?: object }} [opts]  `ctx.partsState` is the store's
 */
export function workoutRowWords(tracker, entries = [], { now = new Date(), ctx } = {}) {
  const w = workoutWeek(tracker, entries || [], { now, ctx })
  if (!w) return null
  const sport = sportOf(tracker)
  if (w.streak) return `${w.streak.done} of ${countWords(w.streak.of, sport)} this week`
  if (w.held) return ''
  if (w.goal) return `${w.goal.current} of ${w.goal.target} this week`
  if (!w.lastDate) return `No ${sport.plural} yet`
  if (w.distance) return `${w.distance.text} this week`
  return `${w.countText} this week`
}

// heroModel's workout branch: the week's distance (or the goal's, or the
// streak's count), the count or the last one in words under it.
function workoutHero(tracker, entries, now, ctx) {
  const w = workoutWeek(tracker, entries, { now, ctx })
  const sport = sportOf(tracker)
  const label = 'This week'
  const last = w.lastDate ? `Last ${sport.noun} ${lastDayWord(w.lastDate, now)}.` : `No ${sport.plural} yet.`
  const countNote = w.count ? `${w.countText}.` : last
  if (w.streak) {
    const left = Math.max(0, w.streak.of - w.streak.done)
    return {
      label,
      value: String(w.streak.done),
      unit: `of ${countWords(w.streak.of, sport)}`,
      progress: { value: Math.min(w.streak.done, w.streak.of), max: w.streak.of },
      note: left ? `${countWords(left, sport)} to go this week.` : 'Done for this week.',
    }
  }
  // Distance's values not read yet: no figure, never a 0 that would read as none.
  if (w.held) return { label, value: null, unit: '', progress: null, note: countNote }
  if (w.goal) {
    return {
      label,
      value: w.goal.current,
      unit: `of ${w.goal.target}`,
      progress: { value: w.goal.progress, max: 1 },
      note: w.goal.met ? 'Goal reached this week.' : `${w.goal.left} to go this week.`,
    }
  }
  if (!w.lastDate) return { label, value: null, unit: '', progress: null, note: last }
  if (w.distance) return { label, value: w.distance.value, unit: w.distance.unit, progress: null, note: countNote }
  return { label, value: String(w.count), unit: w.count === 1 ? sport.noun : sport.plural, progress: null, note: last }
}

// figureSpec's workout branch, mirroring workoutHero and the row's words
// (workoutRowWords, above): the head prints the week's distance and its
// count (only the distance under a weekly distance reach, only the count
// under a weekly streak or while the distance is held), the row the week's
// distance (the count under a weekly streak or when the column is off).
function workoutSpec(tracker, entries, where, now, ctx) {
  const w = workoutWeek(tracker, entries, { now, ctx })
  if (where === 'row') return w.streak ? WORKOUT_COUNT : w.hasDistance ? WORKOUT_DISTANCE : WORKOUT_COUNT
  if (w.streak || w.held) return [WORKOUT_COUNT]
  if (w.goal) return [WORKOUT_DISTANCE]
  return w.hasDistance ? [WORKOUT_DISTANCE, WORKOUT_COUNT] : [WORKOUT_COUNT]
}

/**
 * The head of a tracker's page (D6): `{ label, value, unit, progress, note }`,
 * strings except `progress` (`{ value, max }` for the on-solid bar, or null;
 * `mark` where the pace stands, D-30; `partial`, in the bar's own units, what
 * is read of the books in progress, P10.4, from `ctx.underWay`).
 * `value` is null when there is nothing to print yet (never a false 0 for an
 * open tracker with no data; a goal's 0 is a real figure).
 *
 * @param {object} tracker @param {Array} entries
 * @param {{ now?: Date, ctx?: { trackers, entriesByTracker }, liveSeconds?: number }} [opts]
 */
export function heroModel(tracker, entries = [], { now = new Date(), ctx, liveSeconds = 0 } = {}) {
  const substrate = substrateOf(tracker)
  const g = goalOf(tracker)
  const today = dayKey(now)
  const week = inWeek(entries, now)
  const empty = { label: '', value: null, unit: '', progress: null, note: '' }

  if (substrate === 'project') {
    const rows = resolveMilestones(tracker, ctx?.trackers || [], ctx?.entriesByTracker || {}, now, { partsState: ctx?.partsState })
    if (!rows.length) return { ...empty, label: 'Steps', note: 'No steps yet.' }
    const done = rows.filter((m) => m.done).length
    const sorted = stepsInOrder(rows)
    const next = sorted.find((m) => !m.done)
    const due = next?.dueDate ? `, due ${shortDate(isoToDate(next.dueDate))}` : ''
    return {
      label: 'Steps',
      value: `${done} of ${rows.length}`,
      unit: '',
      progress: { value: done, max: rows.length },
      note: next ? `Next: ${next.title || 'a step'}${due}.` : 'Every step is done.',
    }
  }

  if (substrate === 'time') {
    const secs = week.reduce((n, e) => n + (Number(e.value?.value) || 0), 0) + Math.max(0, liveSeconds)
    const todaySecs = onDay(entries, today).reduce((n, e) => n + (Number(e.value?.value) || 0), 0) + Math.max(0, liveSeconds)
    const status = g?.type === 'reach' ? deriveGoalStatus(tracker, entries, { now }) : null
    // While it runs, the page's "Running now" (time/TimeParts) says so: no second note here.
    const note = liveSeconds > 0 ? '' : todaySecs ? `${formatDurationPadded(todaySecs)} today.` : 'Nothing yet today.'
    if (status && Number(status.target) > 0 && goalScope(g) === 'week') {
      const left = Math.max(0, status.target - secs)
      return {
        label: 'This week',
        value: formatDurationPadded(secs),
        unit: `of ${formatDurationPadded(status.target)}`,
        progress: { value: Math.min(secs, status.target), max: status.target },
        note: left ? `${formatDurationPadded(left)} to go this week.` : 'Goal reached this week.',
      }
    }
    return { label: 'This week', value: formatDurationPadded(secs), unit: '', progress: null, note }
  }

  if (substrate === 'list') {
    const n = week.length
    const w = listWords(tracker)
    const last = (entries || []).reduce((m, e) => (e?.value?.date && e.value.date > m ? e.value.date : m), '')
    return {
      label: 'This week',
      value: String(n),
      unit: n === 1 ? w.one : w.many,
      progress: null,
      note: last ? `Last ${w.one} ${lastDayWord(last, now)}.` : w.none,
    }
  }

  if (isWorkout(tracker)) return workoutHero(tracker, entries, now, ctx)

  if (substrate === 'dataset') {
    const sessions = new Set(week.map((e) => e.value?.date)).size
    const last = lastSession(entries).date
    const lastWords = last ? `Last session ${lastDayWord(last, now)}.` : 'No sessions yet.'
    if (g?.type === 'streak' && (g.cadence?.frequency || 'daily') === 'weekly') {
      const times = Math.max(1, Number(g.cadence?.timesPerPeriod) || 1)
      const left = Math.max(0, times - sessions)
      return {
        label: 'This week',
        value: String(sessions),
        unit: `of ${plural(times, 'session', 'sessions')}`,
        progress: { value: Math.min(sessions, times), max: times },
        note: left ? `${plural(left, 'session', 'sessions')} to go this week.` : 'Done for this week.',
      }
    }
    return { label: 'This week', value: String(sessions), unit: sessions === 1 ? 'session' : 'sessions', progress: null, note: lastWords }
  }

  if (substrate === 'game') {
    const finished = week.filter((e) => e.value?.result)
    const wins = finished.filter((e) => e.value?.result === 'win').length
    return {
      label: 'This week',
      value: String(week.length),
      unit: 'played',
      progress: null,
      note: week.length ? `${plural(wins, 'win', 'wins')} this week.` : 'No matches this week.',
    }
  }

  // ---- number
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const input = inputMethodOf(tracker) || 'value'
  const byDate = valuesByDate(entries || [])
  const todayReal = byDate[today] == null ? null : fromStored(Number(byDate[today]) || 0, scale)
  const auto = hasConnection(tracker)
  // Books and Films (D-31) with no goal: this year's count, this month's in the note.
  if (!g && libraryOf(tracker)) return libraryHero(tracker, entries, now, { underWay: ctx?.underWay })

  if (g?.type === 'reach' && g.targetValue != null) {
    const target = fromStored(Number(g.targetValue) || 0, scale)
    const scope = goalScope(g)
    const latest = (g.aggregation || 'latest') === 'latest'
    let current
    // A per-day benchmark reads today (0 is a real figure before the first
    // glass); any other latest target reads the last reading, as the goal
    // engine does, and nothing at all before there is one.
    if (latest && scope === 'day') current = todayReal ?? 0
    else if (latest && !(entries || []).some((e) => e?.value?.date && Number.isFinite(Number(e.value.value)))) {
      return { ...empty, label: 'Latest', note: auto ? 'Nothing synced yet.' : 'Nothing logged yet.' }
    } else current = deriveGoalStatus(tracker, entries || [], { now })?.current ?? 0
    // A total counting from its start (D-30) says from when: "Since 1 Jan".
    const from = latest ? '' : dayText(countFromDay(g, g.aggregation, tracker), now)
    const label = scope ? SCOPE_LABEL[scope] : latest ? 'Latest' : g.aggregation === 'mean' ? 'Average' : from ? `Since ${from}` : 'So far'
    const scopeWords = scope ? ` ${SCOPE_WORDS[scope]}` : ''
    const left = Math.max(0, Math.round((target - current) * 1000) / 1000)
    const down = g.direction === 'decrease'
    // A measured amount reads in the reader's units; whether it is met or
    // how far to go is still decided on the record's numbers.
    const targetFig = measuredFigure(tracker, target, { trim: true })
    let note
    if (down) {
      note =
        current <= target
          ? `At or under ${targetFig ?? withUnit(fmtShort(target, scale), unitFor(tracker, target))}.`
          : `${measuredChange(tracker, target, current)?.text ?? withUnit(fmtReal(current - target, scale), unitFor(tracker, current - target))} to lose.`
    } else note = left > 0 ? `${measuredChange(tracker, current, target)?.text ?? withUnit(fmtReal(left, scale), unitFor(tracker, left))} to go${scopeWords}.` : `Goal reached${scopeWords}.`
    // A goal with a date (D-30): the note says the pace and the bar marks
    // where the line stands today; a goal without one reads as before.
    const plan = hasPlan(tracker, g) ? goalPlan(tracker, entries || [], { now }) : null
    const paced = plan ? paceNote(plan, goalFigureWords(tracker, g), note.replace(/\.$/, ''), now) : null
    const mark = plan ? paceMark(plan) : null
    // Books being read (P10.4; `ctx.underWay`, library.js#booksUnderWay, the
    // owner's shelf once it is read): the figure stays the books finished,
    // the bar carries what is read of the others as a lighter stretch after
    // its fill, never past the goal, and the note says it in words.
    const under = !down && !latest && libraryOf(tracker) === 'books' ? ctx?.underWay || null : null
    const partial = under && target > 0 ? Math.max(0, Math.min(Number(under.share) || 0, target - Math.min(current, target))) : 0
    return {
      label,
      value: measuredFigure(tracker, current, { bare: true }) ?? fmtReal(current, scale),
      unit: targetFig != null ? `of ${targetFig}` : withUnit(`of ${fmtShort(target, scale)}`, unitFor(tracker, target)),
      progress: target > 0 && !down ? { value: Math.min(current, target), max: target, ...(mark != null ? { mark } : {}), ...(partial > 0 ? { partial } : {}) } : null,
      note: [paced || note, underWayWords(under)].filter(Boolean).join(' '),
    }
  }

  // So many times a week, a month or a year (D-73): this period, a slot for
  // each time it asks for (`slots`, ui/charts/DayBoxes), a bar past twenty.
  const times = timesReading(tracker, entries, { now })
  if (times) {
    const slots = timesSlots(times)
    return {
      label: SCOPE_LABEL[times.scope],
      ...timesFigure(times, { when: false }),
      progress: slots ? null : { value: Math.min(times.done, times.of), max: times.of },
      ...(slots ? { slots } : {}),
      note: timesNote(times),
    }
  }

  if (g?.type === 'streak') {
    const status = deriveGoalStatus(tracker, entries || [], { now })
    const freq = g.cadence?.frequency || 'daily'
    const n = Number(status?.current) || 0
    const word = PERIOD_LABEL[freq] || 'day'
    let note
    if (input === 'toggle') note = (todayReal || 0) >= 1 ? 'Done today.' : 'Not done yet today.'
    else note = todayReal != null ? `${measuredFigure(tracker, todayReal) ?? withUnit(fmtReal(todayReal, scale), unitFor(tracker, todayReal))} today.` : 'Nothing yet today.'
    return { label: 'Streak', value: String(n), unit: `${n === 1 ? word : `${word}s`}`, progress: null, note }
  }

  if (g?.type === 'limit' && g.targetValue != null) {
    const target = fromStored(Number(g.targetValue) || 0, scale)
    const status = deriveGoalStatus(tracker, entries || [], { now })
    const cur = Number(status?.current) || 0
    const scope = FREQ_SCOPE[g.cadence?.frequency || 'daily'] || 'day'
    if (target === 0) {
      return { label: 'Clean for', value: status?.current == null ? '0' : String(status.current), unit: 'days', progress: null, note: '' }
    }
    const targetFig = measuredFigure(tracker, target, { trim: true })
    return {
      label: SCOPE_LABEL[scope],
      value: measuredFigure(tracker, cur, { bare: true }) ?? fmtReal(cur, scale),
      unit: targetFig != null ? `of ${targetFig}` : withUnit(`of ${fmtShort(target, scale)}`, unitFor(tracker, target)),
      progress: { value: Math.min(cur, target), max: target },
      note:
        cur <= target
          ? `${measuredChange(tracker, cur, target)?.text ?? withUnit(fmtReal(target - cur, scale), unitFor(tracker, target - cur))} left ${SCOPE_WORDS[scope]}.`
          : `Over by ${measuredChange(tracker, target, cur)?.text ?? withUnit(fmtReal(cur - target, scale), unitFor(tracker, cur - target))} ${SCOPE_WORDS[scope]}.`,
    }
  }

  if (g?.type === 'range') {
    const status = deriveGoalStatus(tracker, entries || [], { now })
    if (status?.current == null) return { ...empty, label: 'Latest', note: 'Nothing logged yet.' }
    const fig = measuredFigure(tracker, status.current, { bare: true })
    return {
      label: 'Latest',
      value: fig ?? fmtReal(status.current, scale),
      unit: fig != null ? figureUnit(tracker) : unit,
      progress: null,
      note: status.met ? 'In your range.' : 'Outside your range.',
    }
  }

  // ---- no goal
  if (input === 'rating') {
    const vals = week.map((e) => realOf(e, scale)).filter((v) => v != null)
    const mean = vals.length ? vals.reduce((a, b) => a + b, 0) / vals.length : null
    const r = tracker.value?.rating || {}
    const labels = Array.isArray(r.labels) ? r.labels : []
    const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
    const word = todayReal != null ? labels[Math.round(todayReal) - min] : ''
    return {
      label: 'This week',
      value: mean == null ? null : formatNum(Math.round(mean * 10) / 10),
      unit: mean == null ? '' : 'average',
      progress: null,
      note: todayReal != null ? `Today: ${word ? `${word}, ` : ''}${fmtShort(todayReal, scale)}.` : vals.length ? 'Not rated today.' : 'Nothing rated this week.',
    }
  }
  if (input === 'toggle') {
    const w = weekWindow(now, now)
    const days = w.cols.filter((c) => c.key <= today).length
    const kept = week.filter((e) => (Number(e.value?.value) || 0) > 0).length
    return {
      label: 'This week',
      value: String(kept),
      unit: `of ${plural(days, 'day', 'days')}`,
      progress: { value: kept, max: days },
      note: (todayReal || 0) >= 1 ? 'Done today.' : 'Not done yet today.',
    }
  }
  // A count, and one that counts records from another app ("2 posts"):
  // today and the week, never a reading's latest and its month.
  if (input === 'counter' || countsRecords(tracker)) {
    const sum = week.reduce((n, e) => n + (realOf(e, scale) || 0), 0)
    const day = todayReal ?? 0
    return {
      label: 'Today',
      value: fmtReal(day, scale),
      unit: unitFor(tracker, day),
      progress: null,
      note: `${withUnit(fmtReal(sum, scale), unitFor(tracker, sum))} this week.`,
    }
  }
  // An amount with no goal is a reading: the latest, and how it moved this month.
  const sorted = (entries || []).filter((e) => e?.value?.date && realOf(e, scale) != null)
  if (!sorted.length) return { ...empty, label: 'Latest', note: auto ? 'Nothing synced yet.' : 'Nothing logged yet.' }
  const last = sorted[sorted.length - 1]
  const lastReal = realOf(last, scale)
  const monthFrom = `${today.slice(0, 7)}-01`
  const month = sorted.filter((e) => e.value.date >= monthFrom)
  let note = last.value.date === today ? 'Logged today.' : `Logged ${lastDayWord(last.value.date, now)}.`
  const lastFig = measuredFigure(tracker, lastReal, { bare: true })
  if (month.length >= 2) {
    const change = measuredChange(tracker, realOf(month[0], scale), lastReal)
    if (change) note = change.zero ? 'No change this month.' : `${change.sign}${change.text} this month.`
    else {
      const delta = Math.round((lastReal - realOf(month[0], scale)) * 1000) / 1000
      const sign = delta > 0 ? '+' : delta < 0 ? '−' : ''
      note = delta ? `${sign}${withUnit(fmtReal(Math.abs(delta), scale), unit)} this month.` : 'No change this month.'
    }
  }
  if (lastFig != null) return { label: 'Latest', value: lastFig, unit: figureUnit(tracker), progress: null, note }
  return { label: 'Latest', value: fmtReal(lastReal, scale), unit, progress: null, note }
}

/* ==========================================================================
   Pace toward a goal (D-30, P9.2)
   ========================================================================== */

/**
 * The figure formatter a goal's pace and checkpoints read in (D-30,
 * goalPace.js's words): `fig(real, { places, bare, trim })` → "3 books",
 * "2.4 km", "12h 30m". A measured goal reads in the reader's units at
 * their places (`trim`: a goal's own figure, "500 km"; `places`: a rate's
 * one place at most past the unit's); a time tracker's seconds read as a
 * duration; a count in the tracker's nouns, whole ("3 notes", "1 match");
 * a free-text figure at the tracker's places, as the head prints it ("10.0
 * km"), `trim` dropping trailing zeros and `places` widening it (a rate,
 * "2.1 books a month"). `bare` drops the unit ("7" of "7 of 24 books").
 * `fig.amount(real)` is the number it prints, in the reader's unit (a
 * time's in hours), so a rate's period is picked by what the reader reads.
 */
export function goalFigureWords(tracker, goal = goalOf(tracker)) {
  const sub = substrateOf(tracker)
  const v = tracker?.value || {}
  const abs = (n) => Math.abs(Number(n) || 0)
  if (sub === 'time') {
    const fig = (n) => formatDurationPadded(Math.round(abs(n)))
    fig.amount = (n) => abs(n) / 3600
    return fig
  }
  const opts = goalFigureOpts(tracker, goal)
  if (opts) {
    const fig = (n, o = {}) => {
      const real = abs(n)
      if (o.bare) return measuredFigure(tracker, real, { ...opts, bare: true, ...(o.trim ? { trim: true } : {}) }) ?? formatNum(real)
      if (o.trim) return measuredFigure(tracker, real, { ...opts, trim: true }) ?? formatNum(real)
      // A rate on a figure kept to fewer places than that (D-54: whole kg) still says its own, "0.4 kg a week".
      if (o.places > figureDecimals(tracker, opts) && typedPlaces(tracker, opts) != null) return measuredChange(tracker, 0, real, { ...opts, places: o.places, trim: true })?.text ?? formatNum(real)
      return measuredChange(tracker, 0, real, opts)?.text ?? formatNum(real)
    }
    fig.amount = (n) => recordToDisplay(tracker, abs(n), opts) ?? abs(n)
    return fig
  }
  const whole = countsWhole(tracker, goal)
  let one = ''
  let many = ''
  let places = 0
  const counted = goal?.basis === 'count' || sub === 'list' || sub === 'game'
  if (counted) ({ one, many } = countNouns(tracker))
  else if (sub === 'dataset') {
    const f = goal?.basis === 'field' ? (v.fields || []).find((x) => x && x.key === goal.key) : null
    one = many = f?.unit || ''
    places = f ? Number(f.scale) || 0 : 2
  } else {
    one = many = v.unit || ''
    places = whole ? 0 : Number(v.scale) || 0
  }
  const roundTo = (n, p) => {
    const k = 10 ** Math.max(0, Math.min(3, p))
    return Math.round(Number(n) * k) / k
  }
  const fig = (n, o = {}) => {
    const p = o.places != null ? Math.max(o.places, whole ? 0 : places) : places
    const real = roundTo(abs(n), p)
    const text = o.places != null || counted ? formatNum(real) : o.trim ? fmtShort(real, places) : fmtReal(real, places)
    if (o.bare) return text
    // An amount's unit is its owner's word, singular for one only where the
    // app wrote it ("1 post", connection.js#unitFor); a count's noun is the
    // tracker's own ("1 note", "3 matches").
    // A yes/no's total counts the days it was done ("80 days to go").
    const days = sub === 'number' && (inputMethodOf(tracker) || 'value') === 'toggle' ? (real === 1 ? 'day' : 'days') : ''
    const noun = sub === 'number' ? unitFor(tracker, real) || days : real === 1 ? one : many
    return noun ? `${text} ${noun}` : text
  }
  fig.amount = (n) => abs(n)
  return fig
}

/**
 * Does a tracker's head print its goal's figure? A number tracker's reach
 * does ("7 of 24 books"); a journal's, a form's and a game's head is the
 * week, so their Pace or Checkpoints section carries the figure instead.
 */
export function headCarriesGoal(tracker) {
  const g = goalOf(tracker)
  return substrateOf(tracker) === 'number' && g?.type === 'reach' && g.targetValue != null
}

/**
 * The goal's figure where Pace or Checkpoints prints it as their meta (a
 * journal's, a form's, a game's or a time tracker's goal with a plan: "15 of
 * 24 books"), described as a metric would describe it (figureSpec), so a
 * metric tile saying the same is left out (one fact, one place); null where
 * the head prints it or there is no plan. A goal counting from its start
 * reads over its own days ('since'), which no metric's period matches.
 */
export function planFigureSpec(tracker) {
  const g = goalOf(tracker)
  if (headCarriesGoal(tracker) || !hasPlan(tracker, g)) return null
  const agg = reachAggOf(tracker, g)
  const period = countFromDay(g, agg, tracker) ? 'since' : 'all'
  const sub = substrateOf(tracker)
  if (g.basis === 'count' || sub === 'list' || sub === 'game') return { basis: 'count', aggregation: 'count', period, choice: null }
  if (sub === 'dataset') return { basis: g.basis === 'rollup' ? 'rollup' : 'field', field: g.key, aggregation: agg, period, choice: null }
  return asSpec(agg, period)
}

/**
 * The pace in a few words for a line that names the tracker elsewhere
 * (D-30): Trackers' row and the board's tile (boardTiles.js), Home's rows
 * (homeModel.js), a check-in's card and summary (checkinFlow.js): "on
 * pace", "3 books behind the pace", "9 books to go, past 31 Dec" ("past 31
 * Dec" where the line prints the goal's figure: `line`, the line it goes
 * after, holding "of 24 books", or `carriesFigure`). '' with
 * no plan, entries not loaded, a goal waiting for private parts not read
 * here (project.js#goalPartsHold, as the page's own GoalPlan), and
 * whenever paceShort says nothing (met, the first day).
 */
export function paceClause(tracker, entries, opts = {}) {
  return paceReading(tracker, entries, opts)?.pace || ''
}

/**
 * The goal's figure and its pace for a line that doesn't otherwise print
 * the goal (a check-in card's meta, D-30): `{ figure, pace }`, "15 of 24
 * books" and paceClause's words (the figure carried, so a date gone by is
 * "past 31 Dec"); null where paceClause says nothing for want of a plan,
 * and while a reading goal has no reading.
 */
export function paceReading(tracker, entries, { now = new Date(), partsState = undefined, carriesFigure = false, line = null } = {}) {
  const g = goalOf(tracker)
  if (entries == null || !hasPlan(tracker, g)) return null
  if (goalPartsHold(tracker, entries, partsState)) return null
  const plan = goalPlan(tracker, entries, { now })
  if (!plan || plan.noReading) return null
  const fig = goalFigureWords(tracker, g)
  const target = fig(plan.target, { trim: true })
  // The line it follows carries the goal's figure only where it prints
  // "of 24 books" (a value's "15 of 24 books"; not a toggle's "Done today",
  // a counter's "37 today", a week's "3 of 4 days").
  const carries = carriesFigure || (line != null && String(line).includes(`of ${target}`))
  return {
    figure: plan.current == null ? '' : `${fig(plan.current, { bare: true })} of ${target}`,
    pace: paceShort(plan, fig, now, { carriesFigure: carries }),
  }
}

/**
 * The Pace and Checkpoints sections of a tracker's page (D-30), each null
 * when it has nothing to say, and what the owner can do there:
 *   pace         `{ meta, line, rows, again? }` while the line runs to a
 *                date: the goal's figure as its meta and the pace as its
 *                line where the head doesn't print them; At this rate, To
 *                get there, Reached; and whenever the plan can start again,
 *                `again`, the dates it would run between
 *                (goalPace#startAgainWords), so Start again has a place
 *   checkpoints  `{ meta, rows }`: a row per checkpoint (checkpointRow),
 *                and the goal's figure as its meta when neither the head
 *                nor Pace prints it
 *   restart      the plan can start again (its date gone by, or a total
 *                met early): the same plan from today (goalPace#restartedGoal)
 *   addNext      a checkpoint can be added: the goal isn't met, there is
 *                room, and none is still ahead (every one reached or gone)
 * null while the entries aren't loaded, or with no plan.
 */
export function goalPlanSections(tracker, entries, { now = new Date() } = {}) {
  const g = goalOf(tracker)
  if (!hasPlan(tracker, g)) return null
  const plan = goalPlan(tracker, entries, { now })
  if (!plan) return null
  const fig = goalFigureWords(tracker, g)
  const head = headCarriesGoal(tracker)
  const soFar = head || plan.current == null ? '' : `${fig(plan.current, { bare: true })} of ${fig(plan.target, { trim: true })}`
  let pace = null
  if (plan.end) {
    const line = head ? '' : paceLine(plan, fig, now)
    const rows = paceRows(plan, fig, now)
    if (line || rows.length) pace = { meta: soFar, line, rows }
  }
  // Start again stands on Pace, with what it would do: there is always a
  // Pace section to hold it, even where the head says the rest.
  const restart = canStartAgain(plan)
  const again = restart ? startAgainWords(tracker, now) : ''
  if (again) pace = { ...(pace || { meta: soFar, line: '', rows: [] }), again }
  const checkpoints = plan.checkpoints.length ? { meta: pace ? '' : soFar, rows: plan.checkpoints.map((c) => checkpointRow(plan, c, fig, now)) } : null
  const ahead = plan.checkpoints.some((c) => c.state === 'next' || c.state === 'later')
  const addNext = !plan.met && !restart && !ahead && checkpointsOf(g).length < MAX_CHECKPOINTS
  if (!pace && !checkpoints && !restart && !addNext) return null
  return { pace, checkpoints, restart, addNext }
}

/**
 * Start again pressed on Pace: `{ goal, said }`, the same plan from the
 * page's `now`, the clock everything beside it was read by, and its toast.
 * null when there is nothing to start again.
 */
export function startAgainWrite(tracker, now) {
  const goal = startAgainGoal(tracker, now)
  if (!goal || goal === tracker.value?.goal) return null
  return { goal, said: `Started again: ${goalRowWords({ ...tracker, value: { ...tracker.value, goal } }, { now })}.` }
}

/* ==========================================================================
   The month
   ========================================================================== */

const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']

/**
 * Does a number amount's figure add up: a count, one that counts records
 * from another app, a summing goal (the month's total, the week's Total and
 * Best day)? `limit`: a limit adds up too (the week's, not the month's).
 */
function addsUp(tracker, { limit = false } = {}) {
  const input = inputMethodOf(tracker) || 'value'
  const g = goalOf(tracker)
  return input === 'counter' || countsRecords(tracker) || (g?.type === 'reach' && g.aggregation === 'sum') || (limit && g?.type === 'limit')
}

/** Did this entry count as a day logged (a yes/no's recorded miss does not)? */
function counts(tracker, entry) {
  if (substrateOf(tracker) === 'number' && (inputMethodOf(tracker) || 'value') === 'toggle') return (Number(entry?.value?.value) || 0) > 0
  return true
}

/**
 * One month of a tracker as MonthGrid's props plus its heading:
 * `{ key: 'YYYY-MM', name, year, days, startWeekday, done, today, meta,
 *    hasPrev, hasNext }`. `anchor` is any day in the month (a Date or a day
 * key). `today` is MonthGrid's: the day number in the current month, null
 * for a month wholly past, 0 for one ahead. `meta` is the month's total in
 * words (D6 "47.6 km · 7 days").
 *
 * `withoutTotal` (P8.2): the current month's heading leaves its total to a
 * "this month" metric tile that prints it (metricYields' monthTotal): "7
 * days". A past month keeps its total; the tile reads only this one.
 *
 * A workout's heading is its distance and its count ("63.2 km · 9 runs");
 * the distance goes with `withoutTotal` and while a private distance's
 * values aren't read (`ctx.partsState`, as heroModel's): "9 runs".
 */
export function monthModel(tracker, entries = [], anchor = new Date(), now = new Date(), { withoutTotal = false, ctx } = {}) {
  const a = anchor instanceof Date ? anchor : parseDayKey(String(anchor))
  const y = a.getFullYear()
  const m = a.getMonth()
  const first = new Date(y, m, 1)
  const days = new Date(y, m + 1, 0).getDate()
  const key = `${y}-${String(m + 1).padStart(2, '0')}`
  const nowKey = dayKey(now).slice(0, 7)
  const today = key === nowKey ? now.getDate() : key < nowKey ? null : 0
  const inMonth = (entries || []).filter((e) => String(e?.value?.date || '').slice(0, 7) === key)
  const logged = inMonth.filter((e) => counts(tracker, e))
  const done = [...new Set(logged.map((e) => Number(e.value.date.slice(8, 10))))].sort((p, q) => p - q)
  const earliest = (entries || []).reduce((mm, e) => (e?.value?.date && e.value.date < mm ? e.value.date : mm), dayKey(now))
  return {
    key,
    name: MONTHS[m],
    year: y,
    days,
    startWeekday: (first.getDay() + 6) % 7,
    done,
    today,
    // Nothing ever logged: the head and the history say so, so the month doesn't too (one fact, one place).
    meta: (entries || []).some((e) => e?.value?.date)
      ? isWorkout(tracker)
        ? workoutMonthMeta(tracker, inMonth, (withoutTotal && key === nowKey) || heldColumn(tracker, entries, 'distance', ctx))
        : monthMeta(tracker, inMonth, logged, done.length, withoutTotal && key === nowKey)
      : '',
    hasPrev: earliest.slice(0, 7) < key,
    hasNext: key < nowKey,
  }
}

// `bare`: the total goes, the day count stays (monthModel's withoutTotal).
function monthMeta(tracker, inMonth, logged, dayCount, bare = false) {
  const substrate = substrateOf(tracker)
  if (substrate === 'time') {
    const secs = inMonth.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    if (dayCount && bare) return plural(dayCount, 'day', 'days')
    return dayCount ? `${formatDurationPadded(secs)} · ${plural(dayCount, 'day', 'days')}` : 'Nothing yet'
  }
  if (substrate === 'list') {
    const w = listWords(tracker)
    return inMonth.length ? plural(inMonth.length, w.one, w.many) : w.none.replace(/\.$/, '')
  }
  if (substrate === 'dataset') return dayCount ? plural(dayCount, 'session', 'sessions') : 'No sessions yet'
  if (substrate === 'game') return inMonth.length ? `${inMonth.length} played` : 'No matches yet'
  if (substrate === 'project') return ''
  if (!dayCount) return 'Nothing yet'
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const input = inputMethodOf(tracker) || 'value'
  if (input === 'toggle') return `${plural(dayCount, 'day', 'days')} done`
  const vals = logged.map((e) => realOf(e, scale)).filter((v) => v != null)
  if (input === 'rating') {
    const mean = vals.reduce((a, b) => a + b, 0) / (vals.length || 1)
    return `Average ${formatNum(Math.round(mean * 10) / 10)} · ${plural(dayCount, 'day', 'days')}`
  }
  // A count (and one that counts records from another app) adds up, as a summing goal does.
  if (addsUp(tracker)) {
    if (bare) return plural(dayCount, 'day', 'days')
    const sum = vals.reduce((a, b) => a + b, 0)
    return `${measuredFigure(tracker, sum) ?? withUnit(fmtReal(sum, scale), unitFor(tracker, sum))} · ${plural(dayCount, 'day', 'days')}`
  }
  const mean = vals.reduce((a, b) => a + b, 0) / (vals.length || 1)
  const meanFig = measuredFigure(tracker, mean)
  if (meanFig != null) return `Average ${meanFig} · ${plural(dayCount, 'day', 'days')}`
  return `Average ${withUnit(fmtShort(Math.round(mean * 10 ** Math.max(scale, 1)) / 10 ** Math.max(scale, 1), Math.max(scale, 1)), unit)} · ${plural(dayCount, 'day', 'days')}`
}

// A workout's month heading: "63.2 km · 9 runs" (the distance summed on
// its stored figures, read in the viewer's units), "9 runs" when `bare`,
// the column is off or no row this month says a distance, "No runs yet"
// for an empty month.
function workoutMonthMeta(tracker, inMonth, bare) {
  const sport = sportOf(tracker)
  if (!inMonth.length) return `No ${sport.plural} yet`
  const count = countWords(inMonth.length, sport)
  if (bare || !columnOf(tracker, 'distance')) return count
  let sum = 0
  let any = false
  for (const e of inMonth) {
    const fv = (e?.value?.fields || []).find((x) => x && x.key === 'distance')
    const n = fv?.value == null ? NaN : Number(fv.value)
    if (Number.isFinite(n)) {
      sum += n
      any = true
    }
  }
  const fig = any ? measuredFigureStored(tracker, sum, DISTANCE_FIG) : null
  return fig ? `${fig} · ${count}` : count
}

/** The month before or after a month key ('YYYY-MM'), as a Date on its first day. */
export function shiftMonth(key, delta) {
  const [y, m] = String(key).split('-').map(Number)
  return new Date(y, m - 1 + delta, 1)
}

/* ==========================================================================
   A number tracker's week
   ========================================================================== */

/**
 * A number tracker's week in figures, as `[{ label, value }]` rows: what the
 * Number section prints. Ratings average, yes/no counts the days done, an
 * amount or a count totals, with its best day. [] for any other tracker, and
 * for a yes/no to do so many times a week, a month or a year (D-73): its head
 * counts the times, and no day of the week was asked of it, or missed.
 */
export function weekStats(tracker, entries = [], now = new Date()) {
  if (substrateOf(tracker) !== 'number' || timesGoalOf(tracker)) return []
  const win = weekWindow(now, now)
  const f = weekNumberFigures(tracker, entries, win, now)
  const input = inputMethodOf(tracker) || 'value'
  const week = inWeek(entries, now)
  const logged = week.length
  if (input === 'toggle') {
    const kept = week.filter((e) => (Number(e.value?.value) || 0) > 0).length
    return [
      { label: 'Days done', value: `${kept} of ${f.days}` },
      { label: 'Days missed', value: String(Math.max(0, logged - kept)) },
    ]
  }
  if (input === 'rating') {
    return [
      { label: 'Average', value: f.mean ? f.mean : 'Nothing yet' },
      { label: 'Days rated', value: `${logged} of ${f.days}` },
    ]
  }
  // A count, one that counts records from another app ("2 posts", never a
  // measurement: data-map §2.13), a summing goal and a limit add up.
  const sums = addsUp(tracker, { limit: true })
  if (!sums) {
    // A measurement (a weight, a temperature): it does not add up.
    const scale = scaleOf(tracker)
    const unit = unitOf(tracker)
    const vals = week.map((e) => realOf(e, scale)).filter((x) => x != null)
    const rows = [{ label: 'Average', value: f.mean || 'Nothing yet' }]
    if (vals.length > 1) {
      const lo = Math.min(...vals)
      const hi = Math.max(...vals)
      const loFig = measuredFigure(tracker, lo, { bare: true })
      rows.push({
        label: 'Lowest to highest',
        value: loFig != null ? `${loFig} to ${measuredFigure(tracker, hi)}` : `${fmtReal(lo, scale)} to ${withUnit(fmtReal(hi, scale), unit)}`,
      })
    }
    rows.push({ label: 'Days logged', value: `${logged} of ${f.days}` })
    return rows
  }
  // The figures in words, the unit singular for one ("1 post", connection.js#unitFor).
  const scale = scaleOf(tracker)
  const vals = week.map((e) => realOf(e, scale)).filter((x) => x != null)
  const total = vals.reduce((a, b) => a + b, 0)
  const amount = (n) => measuredFigure(tracker, n) ?? withUnit(fmtReal(n, scale), unitFor(tracker, n))
  const rows = [{ label: 'Total', value: amount(total) }]
  if (vals.length) rows.push({ label: 'Best day', value: amount(Math.max(...vals)) })
  rows.push({ label: 'Days logged', value: `${logged} of ${f.days}` })
  return rows
}

/* ==========================================================================
   Metrics (P8.2, D-26)
   ========================================================================== */

const asSpec = (aggregation, period) => ({ basis: 'value', aggregation, period, choice: null })
const hasChoice = (m) => m?.choice != null && String(m.choice).trim() !== ''

/**
 * The figure a tracker's head (`where: 'head'`: heroModel, which the page's
 * SolidHero and the inspector's TrackerFigure print) or its list row (`where:
 * 'row'`: boardTiles#rowReading's figure) prints, described as a metric would
 * describe it: `{ basis: 'value', aggregation, period, choice: null }`, or
 * null when it prints no such figure (a streak, a yes/no, a rating, steps, a
 * dataset's sessions, a running clock). `aggregation` '*' is one value a day,
 * which every aggregation reads alike (a count, a per-day benchmark). A metric
 * that says the same (repeatsFigure) is left out where that figure shows: one
 * fact, one place. It mirrors heroModel and rowFigure branch for branch, so
 * change them together. `liveSeconds` is taken with the row's own options;
 * the figure's shape doesn't depend on it.
 *
 * A workout (P8.5) prints two figures in its head, so its 'head' is an
 * array: the week's distance (`{ basis: 'field', field: 'distance',
 * aggregation: 'sum', period: 'week' }`, gone when the column is off or its
 * values are held) and the week's count (`{ basis: 'count', aggregation:
 * 'count', period: 'week' }`, gone under a weekly distance reach, whose note
 * says what is left instead); its 'row' is the distance alone, else the
 * count. `ctx` (heroModel's) says whether a private distance is held.
 */
export function figureSpec(tracker, entries, { now = new Date(), where = 'head', running = null, liveSeconds = 0, ctx } = {}) {
  void liveSeconds
  if (isWorkout(tracker)) return workoutSpec(tracker, entries, where, now, ctx)
  const substrate = substrateOf(tracker)
  if (substrate === 'time') {
    if (where !== 'row') return asSpec('sum', 'week')
    // rowFigure: "Running · 42m" while its own clock runs, else today's time, else the week's.
    if (running && running.trackerUri === tracker?.uri) return null
    const today = dayKey(now)
    const secs = (entries || []).filter((e) => e?.value?.date === today).reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    return secs ? asSpec('sum', 'day') : asSpec('sum', 'week')
  }
  if (substrate !== 'number') return null
  const input = inputMethodOf(tracker) || 'value'
  if (input === 'toggle' || input === 'rating') return null
  const g = goalOf(tracker)
  // A reach goal's figure: a per-day benchmark reads today, any other latest
  // target the last reading, a sum or an average its goal's period.
  const reach = () => {
    if ((g.aggregation || 'latest') === 'latest') return latestPerDay(g) ? asSpec('*', 'day') : asSpec('latest', 'all')
    return asSpec(g.aggregation, goalScopeOf(g) || 'all')
  }
  if (where === 'row') {
    if (input === 'counter') return asSpec('*', 'day')
    if (g?.type === 'reach' && g.targetValue != null) return reach()
    if (countsRecords(tracker)) return asSpec('*', 'day')
    return asSpec('latest', 'all')
  }
  if (g?.type === 'reach' && g.targetValue != null) return reach()
  if (g?.type === 'streak') return null
  if (g?.type === 'limit' && g.targetValue != null) {
    // A limit of 0 reads "Clean for 12 days": a count of days, not an amount.
    if ((Number(g.targetValue) || 0) === 0) return null
    return asSpec('sum', FREQ_SCOPE[g.cadence?.frequency || 'daily'] || 'day')
  }
  if (g?.type === 'range') return asSpec('latest', 'all')
  if (input === 'counter' || countsRecords(tracker)) return asSpec('*', 'day')
  return asSpec('latest', 'all')
}

/**
 * Does `metric` print the figure `spec` describes (figureSpec)? Only a plain
 * reading of the same basis over the same period (no category), with the
 * same aggregation or any for a one-a-day figure ('*'; a count of entries is
 * another figure). A column's reading is that column's (`field`), and a
 * count of entries is a count whatever it says it aggregates. `spec` may be
 * an array (a workout's head): any of them.
 */
export function repeatsFigure(spec, metric) {
  if (Array.isArray(spec)) return spec.some((one) => repeatsFigure(one, metric))
  if (!spec || !metric) return false
  if (metric.basis !== spec.basis || hasChoice(metric) || metric.period !== spec.period) return false
  if ((spec.basis === 'field' || spec.basis === 'rollup') && metric.field !== spec.field) return false
  if (spec.basis === 'count') return true
  if (spec.aggregation === '*') return metric.aggregation !== 'count'
  return metric.aggregation === spec.aggregation
}

/**
 * What a metric with nothing in its window says: "Nothing this week",
 * "Nothing today", or "Nothing yet" for all time and when its name already
 * says the period ("This month", "This week’s volume").
 */
export function metricNothingWords(label, period) {
  const words = PERIOD_WORDS[period]
  if (!words || period === 'all' || String(label || '').toLowerCase().includes(words)) return 'Nothing yet'
  return `Nothing ${words}`
}

const NO_TILES = Object.freeze([])

/**
 * A workout with nothing logged yet: its entries are loaded and there are
 * none. Its metrics then show no tile (metricTiles) and no line under its
 * row (boardTiles#metricLines), since the head and the row already say "No
 * runs yet" (one fact, one place); they come with the first run. Entries not
 * loaded (null) are not none (architecture rule 9), and any other tracker is
 * false: a plain form's empty tiles read as P8.2 has them.
 */
export function noWorkoutsYet(tracker, entries) {
  return Array.isArray(entries) && entries.length === 0 && isWorkout(tracker)
}

/**
 * A tracker's metrics as tiles (D-26 A), in the record's order: `[{ key,
 * label, metric, derived, figure, unit, text, valueSize, empty, pending,
 * note, reading, subNote, bar }]`, one shared frozen [] when none shows.
 *
 *   metric    the record's #metric; derived its trackerMetrics#deriveMetric
 *   figure, unit, text   "12.1" + "km", "12.1 km" ('' for an empty window)
 *   valueSize 'sm' for a long figure, else 'md'
 *   empty     nothing in its window; pending: the entries aren't loaded (null)
 *   note      the line under the figure: the period when the name doesn't say
 *             it, and the target ("All time · at least 10 km"); "Nothing this
 *             week" in place of the period when empty
 *   reading   the figure in words for a compact row ("12.1 km", "Nothing
 *             this week"; '' while pending)
 *   subNote   the note without the nothing words (for a row that prints
 *             `reading` beside it)
 *   bar       { value, max: 1 } toward an at-least target; null for at most
 *             (a full bar would read as met) and without a target
 *
 * A metric that names something the tracker no longer has (broken) is left
 * out, and so is one repeating `skip` (figureSpec: the head's own figure).
 * A workout with nothing logged yet shows none (noWorkoutsYet).
 *
 * Private fields (P8.3, D-26): `hide(metric)` leaves a tile out (someone
 * else's view, for a metric reading a private column: metricShownToOthers),
 * and `wait(metric)` makes one pending as if its entries weren't loaded
 * (the owner's, for a metric reading a private column whose parts haven't
 * been read yet), so it never says "Nothing this week" meanwhile.
 * `unavailable(metric)` is the same tile where the parts can't be read on
 * this device (fieldPrivacy.js#privatePartsHold): no figure, and the input
 * lock's words as its note ("Kept in your private space, which isn’t
 * available here."), never a wait that can't end. Each is asked of each
 * record metric in turn, beside its own derivation; none changes what the
 * other tiles read.
 *
 * @param {{ now?: Date, live?: { seconds, category }|null, skip?: object|null,
 *   hide?: ((metric: object) => boolean)|null, wait?: ((metric: object) => boolean)|null,
 *   unavailable?: ((metric: object) => boolean)|null }} [opts]
 */
export function metricTiles(tracker, entries, { now = new Date(), live = null, skip = null, hide = null, wait = null, unavailable = null } = {}) {
  const list = metricsOf(tracker)
  if (!list.length || noWorkoutsYet(tracker, entries)) return NO_TILES
  const derived = deriveMetrics(tracker, entries, { now, live })
  const loading = entries == null
  const seen = new Set()
  const out = []
  list.forEach((metric, i) => {
    if (!derived[i] || derived[i].broken || repeatsFigure(skip, metric)) return
    if (hide && hide(metric)) return
    // A tile that waits reads exactly as one whose entries aren't loaded.
    const held = !loading && !!wait && !!wait(metric)
    const off = !loading && !held && !!unavailable && !!unavailable(metric)
    const pending = loading || held
    const d = held || off ? deriveMetric(tracker, null, metric, { now, live }) : derived[i]
    const words = PERIOD_WORDS[d.period] || ''
    const P = words && !d.label.toLowerCase().includes(words) ? cap(words) : ''
    const N = metricNothingWords(d.label, d.period)
    const T = d.targetWords || ''
    const empty = d.value == null
    const join = (...xs) => cap(xs.filter(Boolean).join(' · '))
    const key = d.key && !seen.has(d.key) ? d.key : `${d.key || 'metric'}-${i}`
    seen.add(key)
    out.push({
      key,
      label: d.label,
      metric,
      derived: d,
      figure: off ? '' : d.figure,
      unit: off ? '' : d.unit,
      text: off ? '' : d.text,
      valueSize: d.figure.length > 6 ? 'sm' : 'md',
      empty,
      pending,
      note: off ? PRIVATE_LOCK_WORDS.unavailable : join(empty && !pending ? N : P, T),
      reading: pending || off ? '' : empty ? N : d.text,
      subNote: off ? PRIVATE_LOCK_WORDS.unavailable : join(empty ? '' : P, T),
      bar: d.direction === 'increase' && !pending && !off ? { value: d.status?.progress ?? 0, max: 1 } : null,
      ...(off ? { unavailable: true } : null),
    })
  })
  return out.length ? out : NO_TILES
}

/**
 * What a tracker's page leaves out because a shown tile already prints it
 * (one fact, one place): `{ monthTotal, weekRows }`. `monthTotal`: the month
 * heading's total goes (monthModel's withoutTotal) for a "this month" total
 * of the amount or the time, where the heading prints one. `weekRows`: the
 * labels of a number tracker's week rows (weekStats) a tile prints: Total and
 * Best day where the week adds up, Average where it doesn't, Days logged.
 * Breakdowns stay whole (time's categories, a form's Best by name); a form's
 * Best by column is formBests'. Only a tracker with tiles changes.
 *
 * @param {Array} tiles  what metricTiles gave, as shown
 */
export function metricYields(tracker, tiles) {
  if (!Array.isArray(tiles) || !tiles.length) return { monthTotal: false, weekRows: [] }
  const metrics = tiles.map((t) => t?.metric).filter((m) => m && !hasChoice(m))
  const has = (test) => metrics.some(test)
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker) || 'value'
  const amount = substrate === 'number' && input !== 'toggle' && input !== 'rating'
  const monthAdds = substrate === 'time' || (amount && addsUp(tracker))
  // A workout's heading totals its distance (monthModel), so a month's distance tile takes it.
  const monthTotal = isWorkout(tracker)
    ? has((m) => m.basis === 'field' && m.field === 'distance' && m.aggregation === 'sum' && m.period === 'month')
    : monthAdds && has((m) => m.basis === 'value' && m.aggregation === 'sum' && m.period === 'month')
  const weekRows = []
  if (amount) {
    const sums = addsUp(tracker, { limit: true })
    const week = (agg) => has((m) => m.basis === 'value' && m.aggregation === agg && m.period === 'week')
    if (sums && week('sum')) weekRows.push('Total')
    if (sums && week('max')) weekRows.push('Best day')
    if (!sums && week('mean')) weekRows.push('Average')
    if (has((m) => (m.basis === 'count' || (m.basis === 'value' && m.aggregation === 'count')) && m.period === 'week')) weekRows.push('Days logged')
  }
  return { monthTotal, weekRows }
}

/**
 * A form's Best section, as lines: the best each named row has reached
 * ("Squat 85 kg (Aug 28)", dataset.js#bestByName), else the best each column
 * has held ("Distance 44.30 km", bestPerField). A breakdown by name stays
 * whole. A column's line goes when a shown tile prints the same figure, that
 * column at its most over all time ("Longest ride 44.30 km": one fact, one
 * place), and [] when every line has gone. Only a form with such a tile
 * changes.
 *
 * @param {Array} tiles  what metricTiles gave, as shown
 */
export function formBests(tracker, entries = [], tiles = NO_TILES) {
  // A workout's Best is its longest and fastest (workoutBestRows), never a column's.
  if (isWorkout(tracker)) return []
  const fields = tracker?.value?.fields || []
  const byName = bestByName(fields, entries, { tracker })
  if (byName.length) return byName
  const all = bestPerField(fields, entries, tracker)
  const shown = new Set(
    (Array.isArray(tiles) ? tiles : [])
      .map((t) => t?.metric)
      .filter((m) => m && m.basis === 'field' && m.aggregation === 'max' && m.period === 'all' && !hasChoice(m))
      .map((m) => m.field),
  )
  if (!shown.size || !all.length) return all
  // The line bestPerField prints for each such column, worked out alone
  // (a pool of one column is that column), so the same words drop out.
  const gone = new Set(fields.filter((f) => shown.has(f.key)).flatMap((f) => bestPerField([f], entries, tracker)))
  return all.filter((line) => !gone.has(line))
}

/**
 * A workout's Best section (P8.5), as rows: `[{ key, label, value, date,
 * meta }]`, "Longest" "21.1 km" and "Fastest" "4:52 /km" (a ride's speed,
 * "31.2 km/h"), each with its day (`meta`, "Oct 5"), from
 * workout.js#workoutBests; never a per-column best (formBests' lines are a
 * plain form's). One fact, one place: Longest goes when a shown tile is the
 * distance at its most over all time (the default "Longest run"), Fastest
 * when a shown tile of a pace or a speed prints the same figure. A best
 * over a private column whose values aren't read yet (heroModel's `ctx`)
 * isn't worked out: an old row's public value would read as the best. []
 * for a tracker that isn't a workout, or when nothing is left.
 *
 * @param {{ tiles?: Array, ctx?: object }} [opts]  tiles: what metricTiles gave, as shown
 */
export function workoutBestRows(tracker, entries = [], { tiles = NO_TILES, ctx } = {}) {
  const b = workoutBests(tracker, entries || [])
  if (!b) return []
  const shown = (Array.isArray(tiles) ? tiles : []).filter((t) => t?.metric && !hasChoice(t.metric))
  const distanceHeld = heldColumn(tracker, entries, 'distance', ctx)
  const movingHeld = heldColumn(tracker, entries, 'moving', ctx)
  const out = []
  const longestTile = shown.some((t) => t.metric.basis === 'field' && t.metric.field === 'distance' && t.metric.aggregation === 'max' && t.metric.period === 'all')
  if (b.longest && !distanceHeld && !longestTile) {
    out.push({ key: 'longest', label: 'Longest', value: b.longest.text, date: b.longest.date, meta: b.longest.date ? shortDate(b.longest.date) : '' })
  }
  const fastestTile = !!b.fastest && shown.some((t) => t.metric.basis === 'ratio' && !!t.text && t.text === b.fastest.text)
  if (b.fastest && !distanceHeld && !movingHeld && !fastestTile) {
    out.push({ key: 'fastest', label: 'Fastest', value: b.fastest.text, date: b.fastest.date, meta: b.fastest.date ? shortDate(b.fastest.date) : '' })
  }
  return out
}

/* ==========================================================================
   History
   ========================================================================== */

/**
 * One dataset row in words: its name, sets and reps as a pair when the
 * schema has both, then the other fields ("Squat 5×5 · 80 kg"). Pass the
 * tracker record so a measured column reads in the reader's units.
 */
export function rowWords(fields = [], entry, tracker = null) {
  const namer = namingField(fields)
  const byKey = {}
  for (const fv of entry?.value?.fields || []) byKey[fv.key] = fv
  const find = (word) => fields.find((f) => f.type !== 'text' && (f.key === word || String(f.label || '').toLowerCase() === word))
  const sets = find('sets')
  const reps = find('reps')
  const pair = sets && reps && byKey[sets.key]?.value != null && byKey[reps.key]?.value != null
  const rest = fields
    .filter((f) => f.key !== namer?.key && !(pair && (f.key === sets.key || f.key === reps.key)))
    .map((f) => fieldDisplay(f, byKey[f.key], tracker))
    .filter(Boolean)
  const head = [namer ? byKey[namer.key]?.text : '', pair ? `${fieldDisplay(sets, byKey[sets.key], tracker)}×${fieldDisplay(reps, byKey[reps.key], tracker)}` : '']
    .filter(Boolean)
    .join(' ')
  return [head, ...rest].filter(Boolean).join(' · ') || 'A row'
}

const MONTH_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

/**
 * A day as History names it: "Today", "Yesterday", "Thu 15" this month,
 * "Tue 29 Sep" before it (and the year once it is not this year), so a list
 * crossing a month says so; '' without a day. The import sheet's rows read
 * it too (workoutImport.js).
 */
export function dayWords(key, now = new Date()) {
  if (!key) return ''
  const today = dayKey(now)
  if (key === today) return 'Today'
  const y = new Date(now)
  y.setDate(y.getDate() - 1)
  if (key === dayKey(y)) return 'Yesterday'
  if (String(key).slice(0, 7) === today.slice(0, 7)) return dayName(key)
  const d = parseDayKey(String(key))
  const year = d.getFullYear() !== now.getFullYear() ? ` ${d.getFullYear()}` : ''
  return `${dayName(key)} ${MONTH_SHORT[d.getMonth()]}${year}`
}

function sortNewest(entries) {
  return [...(entries || [])].sort((a, b) => {
    const d = String(b.value?.date || '').localeCompare(String(a.value?.date || ''))
    if (d) return d
    const at = (e) => String(e.value?.startedAt || e.value?.createdAt || e.rkey || '')
    return at(b).localeCompare(at(a))
  })
}

/**
 * Every entry of a tracker as a line, newest first (the page's History, the
 * inspector's Recent): `[{ id, entry, date, day, time, at, reading, title,
 * text, flag, images }]`. `reading` is the figure or the summary ("6.1 km",
 * "Done", "45m · Fiction · 9:05 to 9:50 PM", "Squat · 5 · 5 · 80 kg",
 * "Won · vs Sam"); `text` the note; `flag` "Imported" or "Automatic" for
 * entries the app did not get by hand (a workout's `auto` rows came from a
 * file: "Imported"). `time` is the clock time the line
 * shows (none where the reading carries it); `at` the one that tells two
 * entries of a day apart in a control's name ("Thu 15, 8:41 PM"), none for a
 * number (one entry a day).
 *
 * A workout's row that carries a route (P8.6: the owner's reading,
 * fieldPrivacy.js#routeOf, the part's first) also has `route: { polyline,
 * label, private }`, its drawing's line and name, its day in a route's words
 * wherever it is drawn ("Route of the run on Thursday, 10.2 km",
 * dates.js#routeDayWords), not the line's "Thu 15"; every other line
 * has no `route` key at all.
 */
export function historyItems(tracker, entries = [], { now = new Date(), limit = Infinity } = {}) {
  const substrate = substrateOf(tracker)
  const fields = tracker?.value?.fields || []
  // The match in play reads "In play · 73–73", never like a finished one.
  const liveRkey = substrate === 'game' ? liveMatchRkey(entries) : null
  const workout = isWorkout(tracker)
  const out = []
  for (const e of sortNewest(entries)) {
    if (out.length >= limit) break
    const v = e.value || {}
    if (!v.date) continue
    let reading = ''
    const at = substrate === 'number' ? '' : clockTime(v.startedAt || v.createdAt)
    let time = at
    if (substrate === 'number') {
      reading = figureFor(tracker, e)
      time = ''
    } else if (substrate === 'time') {
      const { from, to } = clockSpan(v.startedAt, v.endedAt)
      reading = [formatDurationPadded(Number(v.value) || 0), v.choice, from && to ? `${from} to ${to}` : ''].filter(Boolean).join(' · ')
      time = ''
    } else if (substrate === 'list') {
      reading = v.choice || ''
    } else if (substrate === 'dataset') {
      // A workout's row is its one line ("10.2 km · 52:10 · 5:07 /km"); the time stays the start's.
      reading = isWorkout(tracker) ? rowFigure(tracker, e) || '' : rowWords(fields, e, tracker)
    } else if (substrate === 'game') {
      reading = [matchReading(tracker, e, { liveRkey }), matchWho(tracker, e)].filter(Boolean).join(' · ')
    }
    const day = dayWords(v.date, now)
    const route = workout ? routeOf(e) : null
    out.push({
      id: e.rkey || `${v.date}`,
      entry: e,
      date: v.date,
      day,
      time,
      at,
      reading,
      title: v.title || '',
      text: v.note || '',
      flag: v.backfill || (v.auto && workout) ? 'Imported' : v.auto ? 'Automatic' : '',
      images: Array.isArray(v.images) ? v.images : [],
      ...(route ? { route: routeItem(tracker, e, route, v.date, now) } : {}),
    })
  }
  return out
}

// A routed row's drawing: its line, its name and whether it is the private
// one. The name says the day as every route's does (spec §7: "today",
// "yesterday", the weekday within the week, else "2 Oct"), whatever the
// line beside it prints.
function routeItem(tracker, e, route, date, now) {
  const distance = workoutRowReading(tracker, e)?.distanceText || ''
  return { polyline: route.polyline, label: routeLabel(tracker, { day: routeDayWords(date, now), distance }), private: routeIsPrivate(e) }
}

/**
 * A workout's newest route, for the head of its page (P8.6, D-28 decision
 * 3): `{ entry, polyline, label, private }` from the newest row carrying the
 * owner's route (fieldPrivacy.js#routeOf: a private one from its part), or
 * null when routes are off (workout.js#routesOf), the tracker isn't a
 * workout, or no row has one. The owner's reading: never for someone
 * else's rows.
 */
export function latestRoute(tracker, entries = [], { now = new Date() } = {}) {
  if (!isWorkout(tracker) || !routesOf(tracker)) return null
  for (const e of sortNewest(entries)) {
    const v = e?.value || {}
    if (!v.date) continue
    const route = routeOf(e)
    if (!route) continue
    const { polyline, label, private: priv } = routeItem(tracker, e, route, v.date, now)
    return { entry: e, polyline, label, private: priv }
  }
  return null
}

/* ==========================================================================
   The foot
   ========================================================================== */

// A measured pick with no name of its own (figures.js#pickName), in the reader's units ("5 km",
// "+0.5 km"); null for free text. An 'add' pick stores a difference, so it
// reads as one (°F-safe). The pick still writes its stored base figure
// (trackerPageLog.js#presetWrite).
function measuredPick(tracker, p) {
  if (p.op === 'add') {
    const c = measuredChange(tracker, 0, fromStored(Number(p.value) || 0, recordScale(tracker)), { trim: true })
    return c ? `${c.sign}${c.text}` : null
  }
  return measuredFigureStored(tracker, p.value, { trim: true })
}

/**
 * What the page's foot offers (D6 "5 km · Log a run"): the main action, an
 * optional quick pick beside it, or why it offers nothing.
 *
 *   main:  { kind: 'sheet' | 'start' | 'stop' | 'milestone' | 'unarchive' | 'support', label, milestoneId? } | null
 *   quick: { kind: 'preset' | 'step' | 'toggle' | 'repeat' | 'sheet', label, ariaLabel, preset?, step?, pressed? } | null
 *   reason: a sentence when there is no main action (connected), or why it
 *           isn't logging (archived, past the free limit)
 *
 * @param {object|null} running  state.runningTimer
 */
export function mainAction(tracker, entries = [], running = null, { ctx, now = new Date() } = {}) {
  const v = tracker?.value || {}
  const name = nameOf(tracker)
  const substrate = substrateOf(tracker)
  const none = { main: null, quick: null, reason: '' }
  if (!tracker) return none
  if (v.archivedAt) return { main: { kind: 'unarchive', label: 'Unarchive' }, quick: null, reason: 'Archived. Unarchive it to log again.' }
  // Past the free limit (D-43): what makes room for it. A clock already running can still be stopped.
  if (tracker.overLimit) {
    if (substrate === 'time' && running && running.trackerUri === tracker.uri) return { main: { kind: 'stop', label: 'Stop' }, quick: null, reason: '' }
    return { main: { kind: 'support', label: 'Support the app' }, quick: null, reason: readOnlyWords(tracker.overLimit) }
  }
  // Books and Films (D-31): kept in their app, added from the page (the library sheet).
  const library = libraryOf(tracker)
  if (library) return { main: { kind: 'library', label: LIBRARY_WORDS[library].add }, quick: null, reason: '' }
  if (substrate === 'number' && hasConnection(tracker)) {
    // The page's "Counts" row names the source (TrackerBody), so this doesn't.
    return { ...none, reason: 'It logs itself, so there’s nothing to log by hand.' }
  }
  if (substrate === 'time') {
    const mine = running && running.trackerUri === tracker.uri
    return {
      main: mine ? { kind: 'stop', label: 'Stop' } : { kind: 'start', label: 'Start' },
      quick: { kind: 'sheet', label: 'Add past', ariaLabel: `Add past session for ${name}` },
      reason: '',
    }
  }
  if (substrate === 'list') {
    const input = inputMethodOf(tracker) || 'note'
    return { main: { kind: 'sheet', label: input === 'choice' ? 'Pick one' : input === 'composer' ? 'Write an entry' : 'Add a note' }, quick: null, reason: '' }
  }
  if (substrate === 'dataset') {
    const last = lastSession(entries)
    const when = last.date ? weekdayName(last.date) : ''
    // A workout's in its sport's noun: "Log a run", "Same again: Thursday’s run".
    const noun = sportOf(tracker)?.noun || ''
    const what = noun || 'session'
    return {
      main: { kind: 'sheet', label: noun ? `Log a ${noun}` : `Log ${name}` },
      quick: last.rows.length ? { kind: 'repeat', label: 'Same again', ariaLabel: `Same again: ${when ? `${when}’s ${what}` : `the last ${what}`}` } : null,
      reason: '',
    }
  }
  if (substrate === 'game') return { main: { kind: 'sheet', label: 'Log a match' }, quick: null, reason: '' }
  if (substrate === 'project') {
    const rows = resolveMilestones(tracker, ctx?.trackers || [], ctx?.entriesByTracker || {}, now, { partsState: ctx?.partsState })
    const next = stepsInOrder(rows).find((m) => !m.done && !m.linked)
    // Every step done or linked, or none yet (the page's Steps section adds the first): no foot.
    return next ? { main: { kind: 'milestone', label: `Mark ${next.title || 'the next step'} done`, milestoneId: next.id }, quick: null, reason: '' } : none
  }
  // number
  const input = inputMethodOf(tracker) || 'value'
  // The verb the list's one-tap word uses (D4: Rate a rating, Log the rest).
  const main = { kind: 'sheet', label: `${input === 'rating' ? 'Rate' : 'Log'} ${name}` }
  if (input === 'toggle') {
    const done = (valuesByDate(entries)[dayKey(now)] || 0) >= 1
    return {
      main,
      quick: { kind: 'toggle', label: done ? 'Done' : 'Mark done', ariaLabel: done ? `Done: ${name} today. Undo` : `Mark done: ${name} today`, pressed: done },
      reason: '',
    }
  }
  if (input === 'counter') {
    const stepReal = Number(v.entry?.step) > 0 ? Number(v.entry.step) : 1
    return { main, quick: { kind: 'step', label: `+${formatNum(stepReal)}`, ariaLabel: `Add ${formatNum(stepReal)} to ${name}`, step: stepReal }, reason: '' }
  }
  if (input === 'value' || input === 'timer') {
    const p = (v.presets || []).find((x) => x && x.value != null)
    if (p) {
      const label = (isMeasured(tracker) ? pickName(tracker, p) : p.label) || (measuredPick(tracker, p) ?? `${p.op === 'add' ? '+' : ''}${withUnit(fmtShort(fromStored(p.value, scaleOf(tracker)), scaleOf(tracker)), unitOf(tracker))}`)
      // A summing goal adds the pick to today (trackerPageLog.js#presetWrite), and its name says so.
      const g = goalOf(tracker)
      const adds = (g?.type === 'reach' && g.aggregation === 'sum') || p.op === 'add'
      return { main, quick: { kind: 'preset', label, ariaLabel: adds ? `Add ${label} to ${name} today` : `Log ${label} for ${name} today`, preset: p }, reason: '' }
    }
  }
  return { main, quick: null, reason: '' }
}

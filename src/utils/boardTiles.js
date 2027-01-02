// The Trackers board and list (pure): what each tracker's tile draws and the
// one line its list row reads (plan P4.1, P4.2; spec §5 Tile, TrackerRow;
// artboards D4, D5, DD3).
//
//   tileModel(t, entries, opts)   the tile: its drawing kind, headline and the
//                                 chart's props (plain numbers, no colour)
//   goalTile(t, entries, opts)    the tile as its goal's progress, or null
//   rowReading(t, entries, opts)  the row's subtitle ("14.1 of 20 km this week")
//   metricLines(t, entries, opts) the row's metrics, read only under it (P8.2)
//
// A tile is drawn to fit what it tracks (spec §5): bars for a weekly amount,
// a ring for a daily count, day boxes for a yes/no streak, a line for a
// rating, the last session for a workout, the last note for a list, a trend
// for a measurement, steps for a project, time this week for a time tracker.
// A yes/no to do so many times a week, a month or a year has a slot for each
// time (D-74, timesGoal.js): no one day is asked of it, and its streak is 0
// until a whole period is kept.
// Where that would be the week's days and the goal adds up over longer than a
// week (24 films by December, 100 km this month), this week's seven days say
// little about it, so the tile draws the goal's progress instead (D-58).
// That is the tile a tracker starts with; its owner may pick another picture
// for it on the board (utils/tileViews.js, which builds on baseTile).
// The screen maps `kind` to the chart primitive and spreads `chart` into it.
//
// A measured amount (D-24, P8.1: a dimension, km or miles) prints through
// the figures adapter (utils/figures.js) in its reader's units; its numbers
// (the bars, the trend, what is left) stay record numbers in the base unit.
// A free-text unit keeps its own formatting, byte for byte.
//
// A workout (P8.5, D-28: a form with `entryMode: 'workout'`) reads its week
// through trackerPage.js#workoutWeek and #workoutRowWords, the reading its
// page's head prints:
// the row "27.5 km this week" (its weekly distance goal "17.3 of 40 km this
// week", its weekly streak "2 of 3 runs this week", "3 runs this week" with
// distance off, nothing while a private distance waits for its parts), the
// tile the week's distance over its last day's rows, each as
// workout.js#rowFigure prints it ("10.2 km · 52:10 · 5:07 /km"). Every other
// form reads as before.
//
// Pure: `now` is always an argument (scripts/check-trackers.mjs,
// scripts/check-journalboard.mjs).

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { fromStored } from './scale.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, parseDayKey, weekWindow, weekdayName, shortDate } from './dates.js'
import { PERIOD_LABEL, valuesByDate } from './metrics.js'
import { countFromDay, deriveGoalStatus } from './goals.js'
import { dayText, goalPlan, hasPlan, paceMark } from './goalPace.js'
import { durationByCategory } from './analytics.js'
import { fmtReal, fmtShort } from './readings.js'
import { paceFor } from './kept.js'
import { countsRecords, hasConnection, unitFor } from './connection.js'
import { goalPartsHold, resolveMilestones, stepsInOrder } from './project.js'
import { lastSession } from './dataset.js'
import { matchRecord, recordLine } from './game.js'
import { visibilityOf, rowWords, goalScopeOf, latestPerDay, scopeWords, listWords, figureSpec, repeatsFigure, metricNothingWords, workoutWeek, workoutRowWords, noWorkoutsYet, paceClause, heroModel, goalFigureWords } from './trackerPage.js'
import { deriveMetrics, metricsOf } from './trackerMetrics.js'
import { figureUnit, isMeasured, measuredFigure } from './figures.js'
import { measuredChange, measuredOf } from './figureHelpers.js'
import { countWords, isWorkout, routeLabel, routesOf, rowFigure as workoutRowFigure, rowReading as workoutRowReading, sportOf } from './workout.js'
import { routeOf } from './fieldPrivacy.js'
import { routeDayWords } from './dates.js'
import { libraryOf, libraryRowWords, libraryTile, yearlyLibraryOf } from './library.js'
import { isReadOnly } from './limits.js'
import { timesFigure, timesGoalOf, timesReading, timesSlots, timesStreak, timesWords } from './timesGoal.js'

// Kept here for its callers; it lives beside workoutWeek (trackerPage.js), so
// Home reads it without this module in the first chunk.
export { workoutRowWords }

const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`
const withUnit = (s, unit) => `${s}${unit ? ` ${unit}` : ''}`
const scaleOf = (t) => t?.value?.scale || 0
const unitOf = (t) => t?.value?.unit || ''
const realOf = (e, scale) => {
  const v = Number(e?.value?.value)
  return Number.isFinite(v) ? fromStored(v, scale) : null
}
const round = (n, d = 3) => Math.round(n * 10 ** d) / 10 ** d
/** What a streak goal counts, as its tracker's head does: 'day', 'week', 'month'. */
const streakPeriod = (g) => PERIOD_LABEL[g?.cadence?.frequency || 'daily'] || 'day'

/** The week a board shows: this week, or `weekOffset` weeks back (-1 is last week). */
export function boardWeek(now = new Date(), weekOffset = 0) {
  const anchor = new Date(now)
  anchor.setDate(anchor.getDate() + 7 * (Number(weekOffset) || 0))
  return weekWindow(anchor, now)
}

function weekEntries(entries, win) {
  const from = win.cols[0].key
  const to = win.cols[6].key
  return (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d >= from && d <= to
  })
}

function dayWord(key, now) {
  if (!key) return ''
  const today = dayKey(now)
  if (key === today) return 'today'
  const y = new Date(now)
  y.setDate(y.getDate() - 1)
  if (key === dayKey(y)) return 'yesterday'
  const days = Math.round((parseDayKey(today) - parseDayKey(key)) / 864e5)
  return days < 7 ? weekdayName(key) : shortDate(key)
}
const capWord = (w) => (w ? w[0].toUpperCase() + w.slice(1) : w)
const lowerFirst = (w) => (w ? w[0].toLowerCase() + w.slice(1) : w)

// D5's day letters, and the full names a chart's text alternative reads.
const LETTER = { Mon: 'M', Tue: 'T', Wed: 'W', Thu: 'T', Fri: 'F', Sat: 'S', Sun: 'S' }
const LONG = { Mon: 'Monday', Tue: 'Tuesday', Wed: 'Wednesday', Thu: 'Thursday', Fri: 'Friday', Sat: 'Saturday', Sun: 'Sunday' }
export function weekAxis(win) {
  return {
    labels: win.cols.map((c) => LETTER[c.short] || c.short),
    longLabels: win.cols.map((c) => LONG[c.short] || c.short),
    todayIndex: win.cols.findIndex((c) => c.today),
  }
}

/**
 * One tile: `{ kind, value, unit, meta, note, deskNote, caption, chart, action, summary }`.
 * `deskNote` is the note on a desktop tile when it differs ('' drops it).
 *
 *   kind     'bars' (MiniBars) | 'ring' (Ring) | 'boxes' (DayBoxes) | 'line'
 *            (MiniLine) | 'trend' (TrendLine) | 'split' (HBar) | 'session'
 *            (TileSession) | 'quote' (TileQuote) | 'steps' (DayBoxes, todo) |
 *            'times' (DayBoxes, a slot for each time the goal asks for) |
 *            'progress' (ProgressBar) | 'text' (no chart); and, only where its
 *            owner picked it (tileViews.js), 'heat' (the calendar)
 *   chart    the chart's props (numbers and words only)
 *   action   { kind: 'step', step, label } for a counter's plus, else null
 *   summary  the tile in one sentence, for its link's name
 *
 * @param {{ now?: Date, weekOffset?: number, ctx?: object, liveSeconds?: number }} [opts]
 */
export function tileModel(tracker, entries = [], opts = {}) {
  return dressTile(tracker, entries, baseTile(tracker, entries, opts), opts)
}

/** A tile with what every picture of it carries: "Read only" past the free limit, and its goal's pace. */
export function dressTile(tracker, entries, model, opts = {}) {
  const m = readOnlyTile(tracker, model)
  // A goal with a date or checkpoints (D-30) says its pace on this week's
  // tile: after what is left where the note says it ("9 books to go, on
  // pace"), as the note where there is none, else as the caption (a
  // journal's, a form's, a workout's; phone half tiles keep their own).
  if ((opts.weekOffset || 0) !== 0 || tracker?.value?.archivedAt) return m
  const pace = paceClause(tracker, entries, { now: opts.now || new Date(), partsState: opts.ctx?.partsState, line: m.unit || '' })
  if (!pace) return m
  const out = { ...m, summary: m.summary ? `${m.summary}, ${pace}` : m.summary }
  if (/ to (go|lose)$/.test(m.note || '')) out.note = `${m.note}, ${pace}`
  else if (!m.note && (m.kind === 'bars' || m.kind === 'boxes' || m.kind === 'trend' || m.kind === 'text' || m.kind === 'ring' || m.kind === 'progress' || m.kind === 'heat' || substrateOf(tracker) === 'game')) out.note = capWord(pace)
  else if (!m.caption) out.caption = capWord(pace)
  return out
}

// Past the free limit (D-43) a tile says so where its short text goes.
const readOnlyTile = (tracker, m) =>
  tracker?.overLimit ? { ...m, meta: 'Read only', metaShort: 'Read only', summary: m.summary ? `${m.summary}, read only` : m.summary } : m

/** A tile with nothing in it: every key a model has. */
export const EMPTY_TILE = Object.freeze({ kind: 'text', value: '', unit: '', meta: '', metaShort: '', note: '', deskNote: undefined, caption: '', chart: null, action: null, summary: '', compact: null })

/**
 * Does the goal add up over longer than a week: a total for the month, one
 * with a date, one counted in all, a monthly limit? Then the tile that would
 * draw the week's days draws its progress (D-58).
 */
export function outlastsWeek(goal) {
  if (goal?.type === 'limit') return goal.cadence?.frequency === 'monthly'
  if (goal?.type !== 'reach' || (goal.aggregation || 'latest') !== 'sum') return false
  const scope = goalScopeOf(goal)
  return scope !== 'day' && scope !== 'week'
}

/**
 * The tile a tracker starts with, before dressTile. Two things only
 * tileViews.js asks for: `days` draws the week's days whatever the goal, and
 * `figure` on the answer is the headline in words of its own (`{ value, unit,
 * note, caption }`), for a picture that isn't this one: a last note's tile
 * has no figure, and "14.1 of 20 km" over the week's bars needs "this week"
 * over anything else.
 */
export function baseTile(tracker, entries = [], { now = new Date(), weekOffset = 0, ctx, liveSeconds = 0, days: drawDays = false } = {}) {
  const v = tracker?.value || {}
  const name = v.name || 'Untitled'
  const substrate = substrateOf(tracker)
  const win = boardWeek(now, weekOffset)
  const week = weekEntries(entries, win)
  const thisWeek = weekOffset === 0
  const scope = thisWeek ? 'this week' : 'last week'
  const base = EMPTY_TILE
  const ax = weekAxis(win)
  const todayKey = dayKey(now)

  if (substrate === 'project') {
    const rows = stepsInOrder(resolveMilestones(tracker, ctx?.trackers || [], ctx?.entriesByTracker || {}, now, { partsState: ctx?.partsState }))
    if (!rows.length) return { ...base, note: 'No steps yet', summary: `${name}, no steps yet` }
    const done = rows.filter((m) => m.done).length
    const next = rows.find((m) => !m.done)
    const shown = rows.slice(0, 12)
    return {
      ...base,
      kind: 'steps',
      value: `${done} of ${rows.length}`,
      caption: next ? `Next: ${next.title || 'a step'}` : 'Every step is done',
      chart: { days: shown.map((m) => (m.done ? 'done' : 'todo')), columns: Math.min(shown.length, 10), noun: 'steps' },
      summary: `${name}, ${done} of ${rows.length} steps done${next ? `, next ${next.title}` : ''}`,
    }
  }

  if (substrate === 'time') {
    const live = thisWeek ? Math.max(0, liveSeconds) : 0
    const secs = week.reduce((n, e) => n + (Number(e.value?.value) || 0), 0) + live
    const split = durationByCategory(week).filter((g) => g.seconds > 0)
    const value = formatDurationPadded(secs)
    const top = split[0]
    const figure = { value, note: scope }
    if (!drawDays && (split.length > 1 || (split.length === 1 && top.label))) {
      const segments = split.slice(0, 3).map((g) => ({ label: g.label || 'Other', value: Math.round(g.seconds / 60), display: formatDurationPadded(g.seconds) }))
      return {
        ...base,
        kind: 'split',
        value,
        caption: top && secs ? `${top.label || 'Other'} ${Math.round(top.pct * 100)}%` : '',
        chart: {
          segments,
          label: `${name}, ${value} ${scope}: ${segments.map((s) => `${s.label} ${s.display}`).join(', ')}`,
        },
        figure,
        summary: `${name}, ${value} ${scope}`,
      }
    }
    const progress = thisWeek && !drawDays && outlastsWeek(goalOf(tracker)) ? goalTile(tracker, entries, { now, ctx, liveSeconds }) : null
    if (progress) return progress
    const perDay = win.cols.map((c) => {
      const s = week.filter((e) => e.value.date === c.key).reduce((n, e) => n + (Number(e.value?.value) || 0), 0) + (c.today ? live : 0)
      return c.future ? null : s ? Math.round(s / 60) : null
    })
    return {
      ...base,
      kind: 'bars',
      value,
      chart: { values: perDay, ...ax, format: (m) => formatDurationPadded(m * 60), label: `${name}, ${value} ${scope}` },
      figure,
      summary: `${name}, ${value} ${scope}`,
    }
  }

  if (substrate === 'list') {
    const sorted = [...(entries || [])].filter((e) => e?.value?.date).sort((a, b) => String(a.value.createdAt || a.value.date).localeCompare(String(b.value.createdAt || b.value.date)))
    const last = sorted[sorted.length - 1]
    // A pick-a-word list's entries are picks, a journal's entries (trackerPage.listWords).
    const w = listWords(tracker)
    const none = w.none.replace(/\.$/, '')
    if (!last) return { ...base, note: none, summary: `${name}, ${none.toLowerCase()}` }
    const text = last.value.title || last.value.note || last.value.choice || `A ${w.one}`
    const when = capWord(dayWord(last.value.date, now))
    return {
      ...base,
      kind: 'quote',
      meta: week.length ? `${plural(week.length, w.one, w.many)} ${scope}` : '',
      chart: { text: text.length > 140 ? `${text.slice(0, 139)}…` : text, when },
      figure: { value: String(week.length), unit: `${week.length === 1 ? w.one : w.many} ${scope}`, caption: `Last ${w.one} ${dayWord(last.value.date, now)}` },
      summary: `${name}, last ${w.one} ${dayWord(last.value.date, now)}: ${text}`,
    }
  }

  if (isWorkout(tracker)) return workoutTile(tracker, entries, { name, now, weekOffset, ctx, scope, base, win })

  if (substrate === 'dataset') {
    const sessions = new Set(week.map((e) => e.value?.date)).size
    const g = goalOf(tracker)
    const times = g?.type === 'streak' && (g.cadence?.frequency || 'daily') === 'weekly' ? Math.max(1, Number(g.cadence?.timesPerPeriod) || 1) : null
    const meta = times ? `${sessions} of ${times} ${scope}` : `${plural(sessions, 'session', 'sessions')} ${scope}`
    const last = lastSession(entries)
    if (!last.rows.length) return { ...base, meta, note: 'No sessions yet', summary: `${name}, no sessions yet` }
    const fields = v.fields || []
    const rows = last.rows.slice(0, 3).map((e) => rowWords(fields, e, tracker))
    const when = capWord(dayWord(last.date, now))
    return {
      ...base,
      kind: 'session',
      meta,
      compact: { value: String(sessions), unit: times ? `of ${times} ${scope}` : scope, caption: `Last session ${dayWord(last.date, now)}` },
      chart: { when, rows },
      summary: `${name}, ${meta}. Last session ${dayWord(last.date, now)}: ${rows.join(', ')}`,
    }
  }

  if (substrate === 'game') {
    const rec = matchRecord(tracker, entries)
    const played = week.length
    return {
      ...base,
      value: String(played),
      unit: 'played',
      caption: rec.decisive || rec.draws ? `Record ${recordLine(rec.wins, rec.losses, rec.draws)}` : '',
      figure: { value: String(played), unit: `played ${scope}`, caption: rec.decisive || rec.draws ? `Record ${recordLine(rec.wins, rec.losses, rec.draws)}` : '' },
      summary: `${name}, ${played} played ${scope}`,
    }
  }

  // ---- number
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const input = inputMethodOf(tracker) || 'value'
  const g = goalOf(tracker)
  const byDate = valuesByDate(week)
  const dayReal = (key) => (byDate[key] == null ? null : fromStored(Number(byDate[key]) || 0, scale))
  const todayReal = thisWeek ? dayReal(todayKey) : null
  const auto = hasConnection(tracker)
  const stepReal = Number(v.entry?.step) > 0 ? Number(v.entry.step) : 1
  // Books and Films (D-31) with no goal read as their head does: this year's count.
  if (!g && yearlyLibraryOf(tracker)) return { ...base, ...libraryTile(tracker, entries, now) }

  const action = input === 'counter' && !auto && thisWeek && !isReadOnly(tracker) ? { kind: 'step', step: stepReal, label: `Add ${formatNum(stepReal)} to ${name}` } : null
  const progress = thisWeek && !drawDays && outlastsWeek(g) ? goalTile(tracker, entries, { now, ctx }) : null
  if (progress) return { ...progress, action }

  if (input === 'counter') {
    const target = paceFor(tracker)
    if (thisWeek && target && !drawDays) {
      const n = todayReal ?? 0
      return {
        ...base,
        kind: 'ring',
        chart: { value: n, max: target, label: `${fmtReal(n, scale)} of ${withUnit(fmtShort(target, scale), unit)} today` },
        figure: { value: fmtReal(n, scale), unit: `of ${withUnit(fmtShort(target, scale), unit)}`, note: 'today' },
        action,
        summary: `${name}, ${fmtReal(n, scale)} of ${fmtShort(target, scale)}${unit ? ` ${unit}` : ''} today`,
      }
    }
    const values = win.cols.map((c) => (c.future ? null : dayReal(c.key)))
    const total = values.reduce((n, x) => n + (x || 0), 0)
    return {
      ...base,
      kind: 'bars',
      value: thisWeek ? fmtReal(todayReal ?? 0, scale) : fmtReal(total, scale),
      unit,
      note: thisWeek ? `Today. ${withUnit(fmtReal(total, scale), unit)} this week` : '',
      chart: { values, ...ax, label: `${name}, ${withUnit(fmtReal(total, scale), unit)} ${scope}` },
      action,
      summary: `${name}, ${withUnit(fmtReal(total, scale), unit)} ${scope}`,
    }
  }

  if (input === 'toggle') {
    const days = win.cols.map((c) => {
      if (c.future) return 'future'
      const r = dayReal(c.key)
      if (c.today) return (r || 0) >= 1 ? 'done' : 'pending'
      return (r || 0) >= 1 ? 'done' : 'missed'
    })
    const kept = days.filter((d) => d === 'done').length
    const times = thisWeek ? timesReading(tracker, entries, { now }) : null
    if (times) {
      // So many times a week, a month or a year (D-74): this period's count,
      // over a slot for each time, or over the week's days where they are
      // asked for (tileViews.js).
      const streak = timesStreak(times)
      const said = { ...base, ...timesFigure(times), note: streak, summary: [`${name}, ${lowerFirst(timesWords(times))}`, streak].filter(Boolean).join(', ') }
      if (drawDays) return { ...said, kind: 'boxes', chart: { days } }
      const slots = timesSlots(times)
      return slots ? { ...said, kind: 'times', chart: slots } : { ...said, kind: 'progress', chart: { value: Math.min(times.done, times.of), max: times.of } }
    }
    // Last week is that week's own: "2 of 3" of a weekly goal, else the days it was done on.
    const goal = timesGoalOf(tracker)
    if (goal?.scope === 'week') return { ...base, kind: 'boxes', value: String(kept), unit: `of ${goal.of}`, chart: { days }, summary: `${name}, ${kept} of ${goal.of} ${scope}` }
    if (g?.type === 'streak' && !goal) {
      const n = Number(deriveGoalStatus(tracker, entries || [], { now })?.current) || 0
      return {
        ...base,
        kind: 'boxes',
        value: String(n),
        unit: `${streakPeriod(g)} streak`,
        chart: { days },
        summary: `${name}, ${n}-${streakPeriod(g)} streak, ${kept} days done ${scope}`,
      }
    }
    const past = days.filter((d) => d !== 'future').length
    return { ...base, kind: 'boxes', value: String(kept), unit: `of ${plural(past, 'day', 'days')}`, chart: { days }, figure: { value: String(kept), unit: `of ${plural(past, 'day', 'days')}`, note: scope }, summary: `${name}, ${kept} of ${past} days done ${scope}` }
  }

  if (input === 'rating') {
    const r = v.rating || {}
    const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
    const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
    const values = win.cols.map((c) => (c.future ? null : dayReal(c.key)))
    const vals = values.filter((x) => x != null)
    const mean = vals.length ? round(vals.reduce((a, b) => a + b, 0) / vals.length, 1) : null
    const pending = thisWeek && todayReal == null
    const meta = [mean != null ? `Average ${formatNum(mean)}` : '', pending ? 'not rated today' : ''].filter(Boolean).join(' · ')
    return {
      ...base,
      kind: 'line',
      meta: meta ? meta[0].toUpperCase() + meta.slice(1) : '',
      metaShort: mean != null ? `Average ${formatNum(mean)}` : '',
      chart: {
        values,
        ...ax,
        min,
        max,
        pending,
        baseline: mean ?? undefined,
        label: `${name} ${scope}: ${vals.length ? vals.map((x) => formatNum(x)).join(', ') : 'nothing rated'}.${pending ? ' Not rated today.' : ''}`,
      },
      figure: mean != null ? { value: formatNum(mean), note: `average ${scope}` } : { value: '', note: `Not rated ${scope}` },
      summary: `${name}, ${mean != null ? `average ${formatNum(mean)} ${scope}` : `nothing rated ${scope}`}${pending ? ', not rated today' : ''}`,
    }
  }

  // An amount: a summed goal against its target as bars; a daily target as
  // bars; a measurement (no summing goal, or a latest target that is not
  // per day) as a trend over the month. The figure is the goal engine's for
  // the goal's own period (goalScopeOf), so the tile, the row and the page agree.
  const values = win.cols.map((c) => (c.future ? null : dayReal(c.key)))
  const weekTotal = values.reduce((n, x) => n + (x || 0), 0)
  // A record number with its unit ("14.1 km"); a measured one in its reader's units ("8.76 mi").
  const fig = (x) => measuredFigure(tracker, x) ?? withUnit(fmtReal(x, scale), unitFor(tracker, x))
  // The figure alone, for a tile's value ("14.1"; "8.76").
  const bare = (x) => measuredFigure(tracker, x, { bare: true }) ?? fmtReal(x, scale)
  // The unit beside a tile's value.
  const unitWord = (x) => (isMeasured(tracker) ? figureUnit(tracker) : unitFor(tracker, x))
  const dayLabel = (vals) =>
    win.cols
      .map((c, i) => (vals[i] != null ? `${LONG[c.short]} ${fig(vals[i])}` : null))
      .filter(Boolean)
      .join(', ') || 'nothing yet'
  if (g?.type === 'reach' && g.aggregation === 'sum' && g.targetValue != null) {
    const target = fromStored(Number(g.targetValue) || 0, scale)
    const period = goalScopeOf(g)
    // Last week of a goal that is not weekly: the week's own total, no target.
    if (!thisWeek && period !== 'week') {
      return {
        ...base,
        kind: 'bars',
        value: bare(weekTotal),
        unit: unitWord(weekTotal),
        chart: { values, ...ax, pending: false, format: fig, label: `${name} ${scope}: ${dayLabel(values)}` },
        summary: `${name}, ${fig(weekTotal)} ${scope}`,
      }
    }
    const current = period === 'week' ? weekTotal : Number(deriveGoalStatus(tracker, entries || [], { now })?.current) || 0
    const left = Math.max(0, round(target - current))
    const since = period ? '' : dayText(countFromDay(g, 'sum', tracker), now)
    const when = period === 'week' ? scope : period ? scopeWords(period) : since ? `since ${since}` : 'so far'
    const togo = period === 'week' ? '' : period ? ` ${scopeWords(period)}` : ''
    // What is left, in words: a measured one is the difference its reader reads.
    const leftText = measuredChange(tracker, current, target)?.text ?? withUnit(fmtReal(left, scale), unitFor(tracker, left))
    // The dashed bar for what is left today makes sense only while the gap fits in a day's bar.
    const pendingBar = thisWeek && todayReal == null && left > 0 && (period === 'week' || period === 'day') ? left : false
    const ofTarget = `of ${measuredFigure(tracker, target, { trim: true }) ?? withUnit(fmtShort(target, scale), unitFor(tracker, target))}`
    return {
      ...base,
      kind: 'bars',
      value: bare(current),
      unit: ofTarget,
      note: left > 0 ? `${leftText} to go${togo}` : `Goal reached${togo}`,
      // DD3's desktop tile is the figure and the bars: a week's sum needs no line (the board says the week).
      deskNote: period === 'week' ? '' : undefined,
      figure: period === 'week' ? { value: bare(current), unit: ofTarget, note: left > 0 ? `${leftText} to go ${scope}` : `Goal reached ${scope}` } : undefined,
      chart: {
        values,
        ...ax,
        pending: pendingBar,
        format: fig,
        label: `${name} ${scope}: ${dayLabel(values)}${left > 0 ? `. ${leftText} to go${togo}` : ''}`,
      },
      summary: `${name}, ${measuredOf(tracker, current, target) ?? `${fmtReal(current, scale)} of ${withUnit(fmtShort(target, scale), unitFor(tracker, target))}`} ${when}${left > 0 ? `, ${leftText} to go` : ''}`,
    }
  }
  const agg = g?.aggregation || 'latest'
  if ((g?.type === 'reach' && (agg !== 'latest' || latestPerDay(g))) || g?.type === 'limit') {
    const target = g.targetValue != null ? fromStored(Number(g.targetValue) || 0, scale) : null
    const perDay = g.type === 'reach' ? goalScopeOf(g) === 'day' : (g.cadence?.frequency || 'daily') === 'daily'
    const mean = g.type === 'reach' && agg === 'mean'
    // Today's figure for a per-day goal; otherwise the engine's (an average, a weekly limit).
    const current = !thisWeek ? weekTotal : perDay && !mean ? todayReal ?? 0 : Number(deriveGoalStatus(tracker, entries || [], { now })?.current) || 0
    const against = thisWeek && target != null
    const of = against ? `of ${measuredFigure(tracker, target, { trim: true }) ?? withUnit(fmtShort(target, scale), unitFor(tracker, target))}` : unitWord(current)
    const period = g.type === 'limit' ? { daily: 'day', weekly: 'week', monthly: 'month' }[g.cadence?.frequency || 'daily'] : goalScopeOf(g)
    const note = !thisWeek ? '' : mean ? (period ? `average ${scopeWords(period)}` : 'average') : perDay ? 'today' : scopeWords(period)
    // "14.1 of 20 km", "71.5 kg"; a measured one in its reader's units.
    const said = isMeasured(tracker)
      ? against
        ? measuredOf(tracker, current, target)
        : fig(current)
      : against
        ? withUnit(`${fmtReal(current, scale)} of ${fmtShort(target, scale)}`, unitFor(tracker, target))
        : fig(current)
    return {
      ...base,
      kind: 'bars',
      value: bare(current),
      unit: of,
      note,
      chart: { values, ...ax, format: fig, label: `${name} ${scope}: ${dayLabel(values)}` },
      summary: `${name}, ${said}${note ? ` ${note}` : ` ${scope}`}`,
    }
  }
  // Counting records from another app is a count (spec §5 Tile), not a
  // measurement: the week's bars, today's figure, as a counter draws them.
  if (countsRecords(tracker)) {
    return {
      ...base,
      kind: 'bars',
      value: thisWeek ? fmtReal(todayReal ?? 0, scale) : fmtReal(weekTotal, scale),
      unit: unitFor(tracker, thisWeek ? todayReal ?? 0 : weekTotal),
      note: thisWeek ? `Today. ${withUnit(fmtReal(weekTotal, scale), unitFor(tracker, weekTotal))} this week` : '',
      chart: { values, ...ax, label: `${name}, ${withUnit(fmtReal(weekTotal, scale), unitFor(tracker, weekTotal))} ${scope}` },
      summary: `${name}, ${withUnit(fmtReal(weekTotal, scale), unitFor(tracker, weekTotal))} ${scope}`,
    }
  }
  // A measurement: this month's readings as a trend.
  const monthFrom = `${win.cols[6].key.slice(0, 7)}-01`
  const readings = (entries || [])
    .filter((e) => e?.value?.date && e.value.date >= monthFrom && e.value.date <= win.cols[6].key)
    .map((e) => realOf(e, scale))
    .filter((x) => x != null)
  const all = (entries || []).filter((e) => e?.value?.date && e.value.date <= win.cols[6].key && realOf(e, scale) != null)
  const latest = all.length ? realOf(all[all.length - 1], scale) : null
  if (latest == null) return { ...base, note: 'Nothing logged yet', summary: `${name}, nothing logged yet` }
  let meta = ''
  if (readings.length >= 2) meta = changeText(tracker, readings[0], readings[readings.length - 1], 'this month')
  return {
    ...base,
    kind: readings.length >= 2 ? 'trend' : 'text',
    value: bare(latest),
    unit: unitWord(latest),
    meta,
    chart: readings.length >= 2 ? { values: readings, format: fig, label: `${name} this month, from ${fig(readings[0])} to ${fig(readings[readings.length - 1])}` } : null,
    figure: { value: bare(latest), unit: unitWord(latest), note: meta },
    summary: `${name}, ${fig(latest)}${meta ? `, ${meta}` : ''}`,
  }
}

/** How far a reading moved, in words: "−0.6 kg this month", "No change this year". */
export function changeText(tracker, from, to, when) {
  // A measured change is the one its reader reads, nothing when it prints as nothing.
  const ch = measuredChange(tracker, from, to)
  if (ch) return ch.zero ? `No change ${when}` : `${ch.sign}${ch.text} ${when}`
  const d = round(to - from)
  return d ? `${d > 0 ? '+' : '−'}${withUnit(fmtReal(Math.abs(d), scaleOf(tracker)), unitOf(tracker))} ${when}` : `No change ${when}`
}

/* ==========================================================================
   The goal's progress (D-58)
   ========================================================================== */

// The day a limit or a reach is for, as scopeWords knows it.
const LIMIT_SCOPE = { __proto__: null, daily: 'day', weekly: 'week', monthly: 'month' }

/**
 * The tile as its goal's progress: the figure against the target, what is
 * left, and a bar (`chart: { value, max, mark? }`, the mark where a goal with
 * a date should stand today). Null where there is no progress to draw: no
 * goal, a streak or a range, a goal coming down, a limit of none, no reading
 * yet, a figure waiting for private parts not read here (architecture rule
 * 9), a project with no steps.
 *
 * The figures are the goal engine's in goalFigureWords' words, as a tracker's
 * page prints them; a project's, a form's week and a workout's week are the
 * page's own head (trackerPage.js#heroModel).
 *
 * @param {{ now?: Date, ctx?: object, liveSeconds?: number }} [opts]
 */
export function goalTile(tracker, entries = [], { now = new Date(), ctx, liveSeconds = 0 } = {}) {
  const substrate = substrateOf(tracker)
  const g = goalOf(tracker)
  if (!g && substrate !== 'project') return null
  if (g && goalPartsHold(tracker, entries, ctx?.partsState)) return null
  const name = tracker?.value?.name || 'Untitled'
  const tile = (value, unit, note, chart, { caption = '', over = '' } = {}) => ({
    ...EMPTY_TILE,
    kind: 'progress',
    value,
    unit,
    note,
    caption,
    chart,
    summary: [`${name}, ${[value, unit, over].filter(Boolean).join(' ')}`, note && note[0].toLowerCase() + note.slice(1)].filter(Boolean).join(', '),
  })
  if (substrate === 'project' || substrate === 'dataset') {
    const hero = heroModel(tracker, entries, { now, ctx })
    const said = hero.note.replace(/\.$/, '')
    if (hero.progress) return substrate === 'project' ? tile(hero.value, '', '', hero.progress, { caption: said }) : tile(hero.value, hero.unit, said, hero.progress)
    if (substrate === 'project') return null
  }
  if ((g.type !== 'reach' && g.type !== 'limit') || (g.type === 'reach' && g.direction === 'decrease')) return null

  const agg = g.aggregation || 'latest'
  const latest = g.type === 'reach' && agg === 'latest' && g.basis !== 'count'
  const scope = g.type === 'limit' ? LIMIT_SCOPE[g.cadence?.frequency || 'daily'] : goalScopeOf(g)
  const status = deriveGoalStatus(tracker, entries || [], { now })
  const target = Number(status?.target)
  if (!status || status.indeterminate || !(target > 0)) return null
  let current = Number(status.current) || 0
  if (latest) {
    // A reading for each day is today's (none yet is a real 0); any other is the last one there is.
    const logged = (entries || []).filter((e) => e?.value?.date && (scope !== 'day' || e.value.date === dayKey(now)))
    if (!logged.length && scope !== 'day') return null
    if (!logged.length) current = 0
  }
  if (substrate === 'time') current += Math.max(0, liveSeconds)

  const when = scope ? ` ${scopeWords(scope)}` : ''
  const fig = goalFigureWords(tracker, g)
  // What lies between two figures, as the page's head says it: a measured one is the difference its reader reads.
  const gap = (from, to) => (substrate === 'number' ? measuredChange(tracker, from, to)?.text : null) ?? fig(to - from)
  const past = round(current - target)
  // A total with no period says what it counts from, for its summary.
  const from = g.type === 'reach' && agg === 'sum' && !scope ? dayText(countFromDay(g, 'sum', tracker), now) : ''
  const plan = hasPlan(tracker, g) ? goalPlan(tracker, entries || [], { now }) : null
  const mark = plan ? paceMark(plan) : null
  let note
  if (g.type === 'limit') note = past > 0 ? `Over by ${gap(target, current)}${when}` : `${gap(current, target)} left${when}`
  else if (agg === 'mean') note = `average${when}`
  else note = past >= 0 ? `Goal reached${when}` : `${gap(current, target)} to go${when}`
  return tile(
    fig(current, { bare: true }),
    `of ${fig(target, { trim: true })}`,
    note,
    { value: Math.min(current, target), max: target, ...(mark != null ? { mark } : {}) },
    { over: from ? `since ${from}` : agg === 'sum' && g.type === 'reach' && !scope ? 'so far' : '' },
  )
}

/* ==========================================================================
   A workout (P8.5, D-28)
   ========================================================================== */

// tileModel's workout branch: the week's figure over the last day's rows
// up to the week shown, each in workout.js#rowFigure's words ("10.2 km ·
// 52:10 · 5:07 /km"); the count in the sport's nouns as its meta ("3 runs
// this week"). The form's 'session' drawing, so the tile keeps its footprint.
function workoutTile(tracker, entries, { name, now, weekOffset, ctx, scope, base, win }) {
  const sport = sportOf(tracker)
  const w = workoutWeek(tracker, entries || [], { now, weekOffset, ctx })
  const meta = w.streak ? `${w.streak.done} of ${countWords(w.streak.of, sport)} ${scope}` : `${w.countText} ${scope}`
  const end = win.cols[6].key
  const last = lastSession((entries || []).filter((e) => e?.value?.date && e.value.date <= end))
  if (!last.rows.length) return { ...base, meta, note: `No ${sport.plural} yet`, summary: `${name}, no ${sport.plural} yet` }
  // The figure: the week's distance, against its goal when it has one; none
  // under a streak (the meta says it) or while a private distance waits.
  let value = ''
  let unit = ''
  let said = meta
  let compact
  if (w.streak) {
    compact = { value: String(w.streak.done), unit: `of ${countWords(w.streak.of, sport)} ${scope}` }
  } else if (!w.held && w.goal) {
    value = w.goal.current
    unit = `of ${w.goal.target}`
    said = `${w.goal.current} of ${w.goal.target} ${scope}, ${w.countText}`
    compact = { value, unit: `${unit} ${scope}` }
  } else if (!w.held && w.distance) {
    value = w.distance.value
    unit = w.distance.unit
    said = `${w.distance.text} ${scope}, ${w.countText}`
    compact = { value, unit: `${unit} ${scope}` }
  } else {
    compact = { value: String(w.count), unit: `${w.count === 1 ? sport.noun : sport.plural} ${scope}` }
  }
  const rows = last.rows.slice(0, 3).map((e) => workoutRowFigure(tracker, e) || `A ${sport.noun}`)
  const day = dayWord(last.date, now)
  // With routes on (P8.6), the newest row's route (the owner's, a private
  // one from its part) is the tile's drawing in place of the rows; the
  // summary's words stay the rows'. Its name says the day as every route's
  // does (dates.js#routeDayWords: "on 9 Oct", never the locale's date).
  const newest = last.rows[last.rows.length - 1]
  const route = routesOf(tracker) ? routeOf(newest) : null
  return {
    ...base,
    kind: 'session',
    value,
    unit,
    meta,
    compact: { ...compact, caption: `Last ${sport.noun} ${day}` },
    chart: {
      when: capWord(day),
      rows,
      ...(route ? { route: { polyline: route.polyline, label: routeLabel(tracker, { day: routeDayWords(last.date, now), distance: workoutRowReading(tracker, newest)?.distanceText || '' }) } } : {}),
    },
    summary: `${name}, ${said}. Last ${sport.noun} ${day}: ${rows.join(', ')}`,
  }
}

/**
 * The line under a tracker's name in a list row (D4): a figure with its unit
 * and its scope, then who can see it when that is not public ("Not rated
 * yet · off your profile").
 *
 * @param {{ now?: Date, ctx?: object, running?: object|null, liveSeconds?: number }} [opts]
 */
export function rowReading(tracker, entries = [], { now = new Date(), ctx, running = null, liveSeconds = 0 } = {}) {
  const v = tracker?.value || {}
  const base = rowFigure(tracker, entries, { now, ctx, running, liveSeconds })
  // A goal with a date or checkpoints says its pace after the figure (D-30):
  // "15 of 24 books · on pace", "Last note today · 7 notes behind the pace".
  const bits = [base, paceClause(tracker, entries, { now, partsState: ctx?.partsState, line: base })]
  // Books, Films and Coffee are logged by hand through their sheet, so never "automatic".
  if (hasConnection(tracker) && !libraryOf(tracker)) bits.push('automatic')
  const vis = visibilityOf(tracker)
  if (vis.kind === 'off-profile') bits.push('off your profile')
  else if (vis.kind === 'space') bits.push('private space')
  if (tracker.overLimit) bits.push('read only')
  if (v.archivedAt) return `Archived ${shortDate(String(v.archivedAt).slice(0, 10)) || ''}`.trim()
  return bits.filter(Boolean).join(' · ')
}

/**
 * A tracker's metrics as small read-only lines under its list row (D-26 B):
 * `{ lines: [{ key, label, text, target }], more }`, or null when there are
 * none to show (no metrics, every one broken or repeating the row's figure,
 * an archived tracker, entries not loaded). `text` is the figure in the
 * reader's units ("47.6 km", "nothing this week"), `target` the metric's own
 * ("at least 10 km", or ''). No period words: the label and the figure, then
 * the target. The first `max` lines; `more` says how many are folded ("and 2
 * more", else ''). A line never repeats the row's own figure (figureSpec
 * 'row': one fact, one place), and a running clock's session counts, as on
 * the row. `wait(metric)` leaves a line out whose figure can't be worked out
 * yet, or on this device: one reading a private column before the owner's
 * private parts are read (P8.3, fieldPrivacy.js#privatePartsHold), never
 * "nothing this week" meanwhile (architecture rule 9).
 *
 * @param {{ now?: Date, running?: object|null, liveSeconds?: number, max?: number,
 *   wait?: ((metric: object) => boolean)|null }} [opts]
 */
export function metricLines(tracker, entries = [], { now = new Date(), running = null, liveSeconds = 0, max = 3, wait = null } = {}) {
  // Not loaded yet (null) is not "nothing this week" (architecture rule 9).
  if (entries == null || tracker?.value?.archivedAt) return null
  const list = metricsOf(tracker)
  if (!list.length) return null
  if (noWorkoutsYet(tracker, entries)) return null
  const mine = !!running && running.trackerUri === tracker?.uri
  const live = mine ? { seconds: liveSeconds, category: running.category ?? null } : null
  const derived = deriveMetrics(tracker, entries, { now, live })
  const spec = figureSpec(tracker, entries, { now, where: 'row', running, liveSeconds })
  const seen = new Set()
  const lines = []
  list.forEach((metric, i) => {
    const d = derived[i]
    if (!d || d.broken || repeatsFigure(spec, metric)) return
    if (wait && wait(metric)) return
    const key = d.key && !seen.has(d.key) ? d.key : `${d.key || 'metric'}-${i}`
    seen.add(key)
    const none = metricNothingWords(d.label, d.period)
    lines.push({ key, label: d.label, text: d.text || none[0].toLowerCase() + none.slice(1), target: d.targetWords || '' })
  })
  if (!lines.length) return null
  const shown = Math.max(0, Math.floor(Number(max) || 0))
  const n = lines.length - shown
  return { lines: lines.slice(0, shown), more: n > 0 ? `and ${n} more` : '' }
}

function rowFigure(tracker, entries, { now, ctx, running, liveSeconds }) {
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  const todayKey = dayKey(now)
  const win = weekWindow(now, now)
  const week = weekEntries(entries, win)

  if (substrate === 'project') {
    const rows = resolveMilestones(tracker, ctx?.trackers || [], ctx?.entriesByTracker || {}, now, { partsState: ctx?.partsState })
    return rows.length ? `${rows.filter((m) => m.done).length} of ${rows.length} steps` : 'No steps yet'
  }
  if (substrate === 'time') {
    if (running && running.trackerUri === tracker.uri) return `Running · ${formatDurationPadded(Math.max(0, liveSeconds))}`
    const today = (entries || []).filter((e) => e.value?.date === todayKey).reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    if (today) return `${formatDurationPadded(today)} today`
    const secs = week.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    return secs ? `${formatDurationPadded(secs)} this week` : 'Nothing this week'
  }
  if (substrate === 'list') {
    const last = (entries || []).reduce((m, e) => (e?.value?.date && e.value.date > m ? e.value.date : m), '')
    const w = listWords(tracker)
    return last ? `Last ${w.one} ${dayWord(last, now)}` : w.none.replace(/\.$/, '')
  }
  if (isWorkout(tracker)) return workoutRowWords(tracker, entries, { now, ctx })
  if (substrate === 'dataset') {
    const sessions = new Set(week.map((e) => e.value?.date)).size
    const g = goalOf(tracker)
    if (g?.type === 'streak' && (g.cadence?.frequency || 'daily') === 'weekly') {
      const times = Math.max(1, Number(g.cadence?.timesPerPeriod) || 1)
      return `${sessions} of ${plural(times, 'session', 'sessions')} this week`
    }
    return `${plural(sessions, 'session', 'sessions')} this week`
  }
  if (substrate === 'game') {
    const wins = week.filter((e) => e.value?.result === 'win').length
    return `${week.length} played this week${week.length ? ` · ${wins} won` : ''}`
  }

  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const input = inputMethodOf(tracker) || 'value'
  const g = goalOf(tracker)
  // Books and Films (D-31) with no goal: the head's figure, "5 books this year".
  if (!g && yearlyLibraryOf(tracker)) return libraryRowWords(tracker, entries, now)
  const byDate = valuesByDate(entries || [])
  const todayReal = byDate[todayKey] == null ? null : fromStored(Number(byDate[todayKey]) || 0, scale)

  if (input === 'counter') {
    const target = paceFor(tracker)
    const n = todayReal ?? 0
    return target ? `${fmtReal(n, scale)} of ${withUnit(fmtShort(target, scale), unit)}` : `${withUnit(fmtReal(n, scale), unit)} today`
  }
  if (input === 'toggle') {
    const times = timesReading(tracker, entries, { now })
    if (times) return timesWords(times)
    const done = (todayReal || 0) >= 1
    if (g?.type === 'streak') {
      const n = Number(deriveGoalStatus(tracker, entries || [], { now })?.current) || 0
      if (n > 0) return `${n}-${streakPeriod(g)} streak`
    }
    if (done) return 'Done today'
    const kept = week.filter((e) => (Number(e.value?.value) || 0) > 0).length
    return kept ? `${kept} of ${win.cols.filter((c) => c.key <= todayKey).length} days this week` : 'Not done yet'
  }
  if (input === 'rating') {
    if (todayReal == null) return 'Not rated yet'
    const r = v.rating || {}
    const labels = Array.isArray(r.labels) ? r.labels : []
    const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
    const word = labels[Math.round(todayReal) - min]
    return `${word ? `${word} · ` : ''}${fmtShort(todayReal, scale)} today`
  }
  if (g?.type === 'reach' && g.targetValue != null) {
    const target = fromStored(Number(g.targetValue) || 0, scale)
    const period = goalScopeOf(g)
    const agg = g.aggregation || 'latest'
    const of = `of ${withUnit(fmtShort(target, scale), unitFor(tracker, target))}`
    // "14.1 of 20 km"; a measured one in its reader's units ("8.76 of 12.43 mi").
    const against = (cur) => measuredOf(tracker, cur, target) ?? `${fmtReal(cur, scale)} ${of}`
    // A per-day benchmark reads today; any other target reads what the goal
    // engine reads (the period's sum or average, the last reading).
    if (agg === 'latest' && period === 'day') return `${against(todayReal ?? 0)} today`
    if (agg === 'latest' && !(entries || []).some((e) => e?.value?.date && realOf(e, scale) != null)) return 'Nothing logged yet'
    const current = Number(deriveGoalStatus(tracker, entries || [], { now })?.current) || 0
    const tail = agg === 'mean' ? ` on average${period ? ` ${scopeWords(period)}` : ''}` : agg === 'sum' && period ? ` ${scopeWords(period)}` : ''
    return `${against(current)}${tail}`
  }
  // Counting records from another app reads as a count: today's figure.
  if (countsRecords(tracker)) return `${withUnit(fmtReal(todayReal ?? 0, scale), unitFor(tracker, todayReal ?? 0))} today`
  const dated = (entries || []).filter((e) => e?.value?.date && realOf(e, scale) != null)
  const last = dated[dated.length - 1]
  if (!last) return 'Nothing logged yet'
  const when = dayWord(last.value.date, now)
  const fig = measuredFigure(tracker, realOf(last, scale)) ?? withUnit(fmtReal(realOf(last, scale), scale), unitFor(tracker, realOf(last, scale)))
  return when === 'today' || when === 'yesterday' ? `${fig} ${when}` : `${fig} on ${when}`
}

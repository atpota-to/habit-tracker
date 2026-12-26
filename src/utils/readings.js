// Readings (pure): the figure-with-a-unit-and-a-scope every tracker prints
// under its name, the running total of a period, a solo head's figure, one
// entry's words, and the bounds an amount picker spans.
//
// Salvaged from the legacy timeline engine (`timeline.formatReading`,
// `runningTotal`, `notYetToday`, the private `entryText`), `homeView.js`
// (`laneInputFor`, `laneScrub`), `soloView.js`, `profileView.js#itemReading`
// and the bounds three legacy screens computed by hand (QuickLogSheet,
// HistorySheet, NumberEntryBar). The arithmetic is unchanged; the copy is
// rewritten to docs/design/spec.md §7: scopes in words ("this week", never
// "wk"), durations as "1h 06m", "Done" for a yes, no em dashes.

import { fromStored, toStored } from './scale.js'
import { formatNum, formatReading as figureWithUnit } from './format.js'
import { habitPeriod, habitTarget, valuesByDate, allTimeMaxScaled, PERIOD_LABEL, PERIOD_THIS } from './metrics.js'
import { deriveGoalStatus } from './goals.js'
import { winLossRecord } from './analytics.js'
import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { hasConnection, unitFor } from './connection.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, parseDayKey, weekWindow } from './dates.js'
import { paceFor, keptOnDate } from './kept.js'
import { projectSteps } from './project.js'
import { figureUnit, isMeasured, measuredFigure, measuredFigureStored } from './figures.js'
import { itemTracker, measuredOf } from './figureHelpers.js'

const scaleOf = (t) => t?.value?.scale || 0
const unitOf = (t) => t?.value?.unit || ''
const withUnit = (s, unit) => `${s}${unit ? ` ${unit}` : ''}`
const RESULT_WORD = { win: 'Won', loss: 'Lost', draw: 'Drew' }

/** A real number in the tracker's own voice ("14.2", "1,250"); '' when not a number. */
export function fmtReal(n, scale = 0) {
  if (n == null || !Number.isFinite(Number(n))) return ''
  const v = Number(n)
  return scale > 0 ? v.toFixed(Math.min(scale, 3)) : formatNum(v)
}

/** A target as short as it is true: "20", not "20.0". Only `toFixed`'s "." is a decimal one: a grouped "1.000" keeps its zeros. */
export function fmtShort(n, scale = 0) {
  const s = fmtReal(n, scale)
  return scale > 0 && s.includes('.') ? s.replace(/\.?0+$/, '') : s
}

function realOf(entry, scale) {
  const v = Number(entry?.value?.value)
  return Number.isFinite(v) ? fromStored(v, scale) : null
}

function between(entries, from, to) {
  return (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d >= from && d <= to
  })
}

// [from, to] day keys of the period (a goal's cadence) a day falls in.
function periodBounds(period, date, now) {
  const d = date instanceof Date ? date : parseDayKey(String(date || dayKey(now)))
  if (period === 'weekly') {
    const w = weekWindow(d, now)
    return [w.cols[0].key, w.cols[6].key]
  }
  if (period === 'monthly') {
    return [dayKey(new Date(d.getFullYear(), d.getMonth(), 1)), dayKey(new Date(d.getFullYear(), d.getMonth() + 1, 0))]
  }
  if (period === 'yearly') return [`${d.getFullYear()}-01-01`, `${d.getFullYear()}-12-31`]
  const k = dayKey(d)
  return [k, k]
}

// "today" / "this week" when the period holds now, else "that day" / "that week".
function scopeWord(period, date, now) {
  const [a] = periodBounds(period, date, now)
  const [b] = periodBounds(period, now, now)
  return a === b ? PERIOD_THIS[period] || 'today' : `that ${PERIOD_LABEL[period] || 'day'}`
}

function ratingWord(tracker, value) {
  const r = tracker?.value?.rating || {}
  const labels = Array.isArray(r.labels) ? r.labels : []
  const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
  return labels[Math.round(Number(value)) - min] || ''
}

function firstWords(text, max = 18) {
  const s = String(text || '').replace(/\s+/g, ' ').trim()
  if (!s) return ''
  return s.length > max ? `${s.slice(0, max - 1)}…` : s
}

const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`

/**
 * The reading under a tracker's name, a figure with a unit and a scope, per
 * substrate and input method: "14.2 of 20 km", "3 of 8 today",
 * "4h 10m this week", "3 notes this week", "2 sessions this week",
 * "2 played · 1 won", "5 of 9 steps", "3 of 4 done this week". A connected
 * number tracker appends " · auto". (Was `timeline.formatReading`.)
 *
 * A project counts its linked steps too (data-map §7.1 fix), read from
 * `ctx = { trackers, entriesByTracker }`; pass it wherever a project can be
 * read (without it a linked step reads as not done, and a warning says so).
 */
export function trackerReading(tracker, entries, now = new Date(), ctx = undefined) {
  const substrate = substrateOf(tracker)
  const auto = substrate === 'number' && tracker?.value?.connection?.collection ? ' · auto' : ''
  const week = weekWindow(now, now)
  const thisWeek = between(entries, week.cols[0].key, week.cols[6].key)
  const today = dayKey(now)

  if (substrate === 'time') {
    const secs = thisWeek.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    return `${formatDurationPadded(secs)} this week${auto}`
  }
  if (substrate === 'list') return `${plural(thisWeek.length, 'note', 'notes')} this week${auto}`
  if (substrate === 'dataset') {
    const days = new Set(thisWeek.map((e) => e.value?.date)).size
    return `${plural(days, 'session', 'sessions')} this week${auto}`
  }
  if (substrate === 'game') {
    const wins = winLossRecord(thisWeek).find((r) => r.label === 'win')?.count || 0
    return `${thisWeek.length} played · ${wins} won${auto}`
  }
  if (substrate === 'project') {
    const { done, total } = projectSteps(tracker, ctx, 'readings.trackerReading')
    return `${done} of ${total} steps`
  }

  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const input = inputMethodOf(tracker) || 'value'
  const g = goalOf(tracker)
  const byDate = valuesByDate(entries || [])
  const todayReal = byDate[today] == null ? null : fromStored(Number(byDate[today]) || 0, scale)

  if (input === 'counter') {
    const target = paceFor(tracker)
    const n = todayReal == null ? 0 : todayReal
    return target ? `${fmtReal(n, scale)} of ${fmtShort(target, scale)} today${auto}` : `${fmtReal(n, scale)} today${auto}`
  }
  if (input === 'toggle') {
    const period = habitPeriod(tracker)
    const scope = PERIOD_THIS[period] || 'today'
    const [from, to] = periodBounds(period, now, now)
    const within = between(entries, from, to)
    const kept = within.filter((e) => (Number(e.value?.value) || 0) > 0).length
    // Out of the times a streak asks for, else out of the days answered; with
    // neither, nothing has been answered yet (never "0 of 0").
    const of = g?.type === 'streak' ? habitTarget(tracker) : within.length
    if (!of) return `Not done yet ${scope}${auto}`
    return kept > of ? `${kept} done ${scope}${auto}` : `${kept} of ${of} done ${scope}${auto}`
  }
  if (input === 'rating') {
    if (todayReal != null) {
      const word = ratingWord(tracker, todayReal)
      return `${word ? `${word} · ` : ''}${fmtReal(todayReal, scale)}${auto}`
    }
    return `Not rated today${auto}`
  }

  if (g?.type === 'reach' && g.targetValue != null) {
    const status = deriveGoalStatus(tracker, entries || [], { now })
    const target = fromStored(Number(g.targetValue) || 0, scale)
    return `${measuredOf(tracker, status?.current ?? 0, target) ?? withUnit(`${fmtReal(status?.current ?? 0, scale)} of ${fmtShort(target, scale)}`, unitFor(tracker, target))}${auto}`
  }
  if (todayReal != null) return `${measuredFigure(tracker, todayReal) ?? withUnit(fmtReal(todayReal, scale), unitFor(tracker, todayReal))} today${auto}`
  const sum = thisWeek.reduce((n, e) => n + (realOf(e, scale) || 0), 0)
  return `${measuredFigure(tracker, sum) ?? withUnit(fmtReal(sum, scale), unitFor(tracker, sum))} this week${auto}`
}

/**
 * One period's running figure for a day's line: the tracker's total in the
 * period its goal counts by, scoped in words ("8 of 8 today",
 * "14.2 of 20 that week", "3 rows this month"). A project's steps count its
 * linked ones from `ctx`, as in `trackerReading`.
 *
 * @returns {{ text: string, cadence: 'day'|'week'|'month'|'year' }}
 */
export function runningTotal(tracker, entries, date, now = new Date(), ctx = undefined) {
  const substrate = substrateOf(tracker)
  const period = habitPeriod(tracker)
  const cadence = PERIOD_LABEL[period] || 'day'
  const word = scopeWord(period, date, now)
  const [from, to] = periodBounds(period, date, now)
  const within = between(entries, from, to)
  const g = goalOf(tracker)
  const scale = scaleOf(tracker)

  if (substrate === 'time') {
    const secs = within.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    return { text: `${formatDurationPadded(secs)} ${word}`, cadence }
  }
  if (substrate === 'list') return { text: `${plural(within.length, 'note', 'notes')} ${word}`, cadence }
  if (substrate === 'dataset') return { text: `${plural(within.length, 'row', 'rows')} ${word}`, cadence }
  if (substrate === 'game') return { text: `${within.length} played ${word}`, cadence }
  if (substrate === 'project') {
    const { done, total } = projectSteps(tracker, ctx, 'readings.runningTotal')
    return { text: `${done} of ${total} steps`, cadence }
  }

  const input = inputMethodOf(tracker) || 'value'
  if (input === 'rating') return { text: '', cadence }
  const agg = g?.aggregation
  const values = within.map((e) => realOf(e, scale)).filter((v) => v != null)
  let cur
  if (input === 'toggle') cur = values.filter((v) => v > 0).length
  else if (agg === 'latest') cur = values.length ? values[values.length - 1] : 0
  else if (agg === 'mean') cur = values.length ? values.reduce((a, b) => a + b, 0) / values.length : 0
  else cur = values.reduce((a, b) => a + b, 0)

  if (input === 'toggle') return { text: `${cur} of ${within.length || cur} done ${word}`, cadence }
  const target = g?.type === 'reach' && g.targetValue != null ? fromStored(Number(g.targetValue) || 0, scale) : null
  // A measured amount reads in the reader's units ("14.10 of 20 that week",
  // "5.23 km today"); a counter never measures, so it keeps its own shape.
  const measured = measuredFigure(tracker, cur, { bare: true })
  if (target != null) {
    if (measured != null) return { text: `${measured} of ${measuredFigure(tracker, target, { trim: true, bare: true })} ${word}`, cadence }
    return { text: `${fmtReal(cur, scale)} of ${fmtShort(target, scale)} ${word}`, cadence }
  }
  if (measured != null) return { text: `${measuredFigure(tracker, cur)} ${word}`, cadence }
  return { text: `${withUnit(fmtReal(cur, scale), unitFor(tracker, cur))} ${word}`, cadence }
}

/**
 * One entry as words, for a day's line. `item` is the feed-shaped row
 * (`utils/feed.js#buildFeed`: `{ type, substrate, value, scale, unit, title,
 * note, choice, entry }`): a duration, the first words of a note, the name a
 * dataset row carries, a match result, "Done" / "Not done", a rating with its
 * word, or a figure with its unit.
 */
export function entryText(tracker, item) {
  const substrate = item.substrate || substrateOf(tracker)
  if (item.type === 'milestone') return item.title || 'Step done'
  if (substrate === 'time') return formatDurationPadded(Number(item.value) || 0)
  if (substrate === 'list') return firstWords(item.title || item.note || item.choice || 'A note', 28)
  if (substrate === 'dataset') {
    // A dataset entry IS one row: name it by its first word-ish field.
    const f = (item.entry?.value?.fields || []).find((x) => x.text || x.choice)
    return firstWords(f?.text || f?.choice || 'A row', 24)
  }
  if (substrate === 'game') {
    const r = item.entry?.value?.result
    return r ? RESULT_WORD[r] || r : 'A match'
  }
  const scale = item.scale || 0
  const input = inputMethodOf(tracker) || 'value'
  const real = fromStored(Number(item.value) || 0, scale)
  if (input === 'toggle') return real > 0 ? 'Done' : 'Not done'
  if (input === 'rating') {
    const word = ratingWord(tracker, real)
    return `${word ? `${word} · ` : ''}${fmtReal(real, scale)}`
  }
  return measuredFigureStored(tracker, item.value) ?? withUnit(fmtReal(real, scale), item.unit)
}

/** The live, non-project trackers with nothing logged today: `[{ uri, name, label }]`. */
export function notYetToday(trackers, entriesByTracker, now = new Date()) {
  const key = dayKey(now)
  return (trackers || [])
    .filter((t) => !t.value?.archivedAt)
    .filter((t) => substrateOf(t) !== 'project')
    .filter((t) => !(entriesByTracker?.[t.uri] || []).some((e) => e.value?.date === key))
    .map((t) => ({ uri: t.uri, name: t.value?.name || 'Untitled', label: t.value?.color || null }))
}

/**
 * A tracker page's head figure `{ fig, sub }`, or null when there is nothing
 * to print (never a false 0). A running clock's `liveSeconds` count toward
 * today, so the head and the session list agree. A project's steps count its
 * linked ones from `ctx`, as in `trackerReading`.
 */
export function soloFigure(tracker, entries = [], now = new Date(), liveSeconds = 0, ctx = undefined) {
  const substrate = substrateOf(tracker)
  const today = dayKey(now)
  const onToday = (entries || []).filter((e) => e?.value?.date === today)

  if (substrate === 'time') {
    const secs = onToday.reduce((n, e) => n + (Number(e.value?.value) || 0), 0) + Math.max(0, liveSeconds)
    if (!secs) return null
    return { fig: formatDurationPadded(secs), sub: 'today' }
  }
  if (substrate === 'project') {
    if (!(tracker.value?.milestones || []).length) return null
    const { done, total } = projectSteps(tracker, ctx, 'readings.soloFigure')
    return { fig: `${done} of ${total}`, sub: 'steps' }
  }
  if (substrate === 'list' || substrate === 'dataset' || substrate === 'game') {
    const from = weekWindow(now, now).cols[0].key
    const n = (entries || []).filter((e) => {
      const d = e?.value?.date
      return d != null && d >= from && d <= today
    }).length
    if (!n) return null
    const one = n === 1
    const word =
      substrate === 'list' ? `${one ? 'note' : 'notes'} this week` : substrate === 'dataset' ? `${one ? 'row' : 'rows'} this week` : 'played this week'
    return { fig: String(n), sub: word }
  }

  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const status = deriveGoalStatus(tracker, entries, { now })
  if (status?.type === 'reach' && Number.isFinite(Number(status.target)) && Number(status.target) > 0) {
    const g = goalOf(tracker)
    const freq = g?.cadence?.frequency || 'daily'
    const scope = g?.aggregation === 'latest' || freq === 'daily' ? 'today' : `this ${PERIOD_LABEL[freq] || 'week'}`
    const cur = measuredFigure(tracker, status.current ?? 0, { bare: true })
    if (cur != null) {
      return {
        fig: `${cur} of ${measuredFigure(tracker, status.target, { trim: true, bare: true })}`,
        sub: `${figureUnit(tracker)} ${scope}`,
      }
    }
    return {
      fig: `${fmtReal(status.current ?? 0, scale)} of ${fmtShort(status.target, scale)}`,
      sub: `${unit || 'so far'} ${scope}`,
    }
  }
  const pace = paceFor(tracker)
  const last = onToday.length ? Number(onToday[onToday.length - 1].value?.value) : null
  if (last == null || !Number.isFinite(last)) return null
  const real = fromStored(last, scale)
  if (inputMethodOf(tracker) === 'counter' && pace) {
    return { fig: `${fmtReal(real, scale)} of ${fmtShort(pace, scale)}`, sub: unit || 'today' }
  }
  const m = measuredFigure(tracker, real, { bare: true })
  if (m != null) return { fig: m, sub: figureUnit(tracker) }
  return { fig: fmtReal(real, scale), sub: unit || 'today' }
}

/** One number entry's figure: "Done", "good · 4", "5.2 km". */
export function figureFor(tracker, entry) {
  const scale = scaleOf(tracker)
  const method = inputMethodOf(tracker) || 'value'
  const real = fromStored(Number(entry?.value?.value) || 0, scale)
  if (method === 'toggle') return real > 0 ? 'Done' : 'Not done'
  if (method === 'rating') {
    const word = ratingWord(tracker, real)
    return word ? `${word} · ${fmtShort(real, scale)}` : fmtShort(real, scale)
  }
  // A measured amount in the reader's units ("5.23 km"); a connected tracker
  // never measures, so its count still reads "1 post", not "1 posts"
  // (connection.js#unitFor).
  const m = measuredFigureStored(tracker, entry?.value?.value)
  if (m) return m
  return withUnit(fmtReal(real, scale), unitFor(tracker, real))
}

/**
 * A number tracker's week figures over a window's days up to today:
 * `{ kept, short, days, total, best, mean, unit }`. `kept`/`short` are null
 * without a goal (an open tracker is never short of anything); a rating's
 * `mean` is the figure to show, since ratings do not add up.
 *
 * @param {{ cols: Array<{ key }> }} win  e.g. `dates.weekWindow(anchor, now)`
 */
export function weekNumberFigures(tracker, entries, win, now = new Date()) {
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const today = dayKey(now)
  const days = (win?.cols || []).filter((c) => c.key <= today)
  const inWin = (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && days.some((c) => c.key === d)
  })
  const values = inWin.map((e) => fromStored(Number(e.value?.value) || 0, scale))
  const total = values.reduce((a, b) => a + b, 0)
  const best = values.length ? Math.max(...values) : null
  const mean = values.length ? total / values.length : null

  let kept = null
  let short = null
  if (goalOf(tracker)?.type != null) {
    kept = days.filter((c) => keptOnDate(tracker, entries, c.key, now)).length
    short = Math.max(0, days.length - kept)
  }
  if (isMeasured(tracker)) {
    return {
      kept,
      short,
      days: days.length,
      total: measuredFigure(tracker, total),
      best: best == null ? null : measuredFigure(tracker, best),
      mean: mean == null ? null : measuredFigure(tracker, mean),
      unit: figureUnit(tracker),
    }
  }
  return {
    kept,
    short,
    days: days.length,
    total: withUnit(fmtReal(total, scale), unitFor(tracker, total)),
    best: best == null ? null : withUnit(fmtReal(best, scale), unitFor(tracker, best)),
    mean: mean == null ? null : withUnit(fmtShort(Math.round(mean * 10) / 10, Math.max(scale, 1)), unit),
    unit,
  }
}

/**
 * Which one-tap input a tracker takes outside a form: its number input method
 * ('toggle' | 'counter' | 'value' | 'rating'), or null when it takes none (a
 * connected tracker logs itself, an archived one refuses, and only `number`
 * has a per-day figure). The retired 'timer' input reads as 'value'.
 */
export function quickInputFor(tracker) {
  if (!tracker || tracker.value?.archivedAt) return null
  if (substrateOf(tracker) !== 'number') return null
  if (hasConnection(tracker)) return null
  const input = inputMethodOf(tracker) || 'value'
  return input === 'timer' ? 'value' : input
}

/**
 * The scaled-integer span an amount picker covers for today, or null when the
 * tracker takes no quick input. One rule for every picker (it merges the four
 * legacy copies):
 *
 *   toggle  0..1
 *   rating  the rating's min..max, one step per point
 *   else    the guardrails (`value.entry.min/max`) when set; otherwise 0 up to
 *           1.5 × the largest of the daily pace, the best day so far, today
 *           and ten units, grown to `ceiling` when a typed figure went past
 *           it; a counter steps by its own step, everything else by its
 *           guardrail step or about a hundredth of the span
 *
 * `target` is the goal's per-day pace (scaled), the notch to drag toward.
 * `now` picks which day is today (default the real clock, as the legacy
 * pickers read it).
 *
 * @returns {{ input, value, logged, min, max, step, target, scale } | null}
 */
export function pickerBounds(tracker, entries, { ceiling = 0, now = new Date() } = {}) {
  const input = quickInputFor(tracker)
  if (!input) return null
  const v = tracker.value || {}
  const scale = v.scale || 0
  const today = valuesByDate(entries)[dayKey(now)]
  const logged = today != null
  const value = today == null ? 0 : today

  if (input === 'toggle') return { input, value, logged, min: 0, max: 1, step: 1, target: null, scale }

  if (input === 'rating') {
    const r = v.rating || {}
    const rmin = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
    const rmax = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
    return {
      input,
      value,
      logged,
      min: toStored(rmin, scale),
      max: toStored(Math.max(rmax, rmin + 1), scale),
      step: toStored(1, scale) || 1,
      target: null,
      scale,
    }
  }

  const cfg = v.entry || {}
  const one = toStored(1, scale) || 1
  const pace = paceFor(tracker)
  const target = pace != null ? toStored(pace, scale) : null
  const min = Number.isFinite(cfg.min) ? cfg.min : 0
  let max = Number.isFinite(cfg.max) ? cfg.max : null
  if (max == null) {
    const base = Math.max(target || 0, allTimeMaxScaled(entries) || 0, value || 0, one * 10)
    max = Math.max(Math.ceil(base * 1.5), Number(ceiling) || 0)
  }
  if (max <= min) max = min + one
  const step =
    input === 'counter'
      ? toStored(Number(cfg.step) > 0 ? Number(cfg.step) : 1, scale) || 1
      : Number.isFinite(cfg.step) && cfg.step > 0
        ? cfg.step
        : Math.max(1, Math.round((max - min) / 100))
  return { input, value, logged, min, max, step, target, scale }
}

/**
 * A typed figure → its EXACT scaled value, before any picker snaps or clamps
 * it (what the person typed is what is written). null when it is not a number.
 */
export function typedStored(text, scale = 0) {
  const n = parseFloat(String(text ?? '').replace(/[^0-9.eE+-]/g, ''))
  return Number.isFinite(n) ? toStored(n, scale) : null
}

/** The picker ceiling after a write of `value`: 1.25 × it when it went past `max`, else 0. */
export function nextCeiling(value, max) {
  return Number(value) > Number(max) ? Math.round(Number(value) * 1.25) : 0
}

/**
 * How a picked amount is written for today: a tracker with a summing reach
 * goal ADDS the difference to the day's running total (`op: 'add'`), every
 * other one SETS the day (`op: 'set'`). Pass the result to
 * `trackerStore.logNumber(tracker, value, { op })`. `now` picks today.
 */
export function numberWrite(tracker, entries, value, now = new Date()) {
  const goal = tracker?.value?.goal
  const isSum = goal?.type === 'reach' && goal?.aggregation === 'sum'
  const todayScaled = valuesByDate(entries)[dayKey(now)] || 0
  return isSum ? { value: value - todayScaled, op: 'add' } : { value, op: 'set' }
}

/**
 * An AppView feed item's reading (someone else's entry): the words for a note
 * or a row, a duration with its category, a step's title, "Done" / "Not done",
 * else the figure with its unit.
 */
export function itemReading(item) {
  if (!item) return ''
  const substrate = item.substrate
  if (substrate === 'list' || substrate === 'dataset') {
    return item.choice || item.title || item.note || (substrate === 'dataset' ? 'A row' : 'A note')
  }
  if (substrate === 'time') {
    const d = formatDurationPadded(Number(item.value) || 0)
    return item.choice ? `${d} · ${item.choice}` : d
  }
  if (substrate === 'project') return item.title || 'A step'
  if (item.inputMethod === 'toggle') return (Number(item.value) || 0) >= 1 ? 'Done' : 'Not done'
  return measuredFigureStored(itemTracker(item), item.value) ?? figureWithUnit(fromStored(Number(item.value) || 0, item.scale || 0), item.unit || '', '')
}

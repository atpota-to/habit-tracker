// A goal in words (pure): the spec-grammar line a pasted spec reads back, the
// clause a tracker's spec line carries, the plain sentence a settings row
// prints, and the per-day pace a summing goal works out to.
//
// Salvaged from `components/mt/spec.js#goalLine`, `soloView.js`
// (`specLine`, `goalClause`, `runOut`) and `trackSettingsView.js`
// (`goalWords`, `paceWords`, `readTarget`). Copy follows
// docs/design/spec.md §7: durations as "1h 06m", "3 times a week" rather than
// "3×", plain words for input methods, no em dashes. A goal's day (its
// deadline, its start) is read by dates.js#stampDay: a day stamp's date
// part, an older instant's LOCAL day (data-map §4.4), in every reader.

import { fromStored } from './scale.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { stampDay } from './dates.js'
import { goalScaleOf, goalMeasure } from './trackerSettings.js'
import { figureUnit, isMeasured, measuredFigure } from './figures.js'
import { goalFigure, goalFigureOpts } from './figureHelpers.js'
import { buildsOverTime, dayText } from './goalPace.js'
import { countFromDay } from './goals.js'
import { hasConnection, unitFor } from './connection.js'
import { sportOf } from './workout.js'

/**
 * What a count goal counts, in the tracker's own nouns: a journal's notes
 * (picks, or entries for a page), a game's matches, a workout's runs, a
 * form's rows, anything else's entries. `t` a tracker or a shape.
 */
export function countNouns(t) {
  const sub = substrateOf(t)
  const input = t?.value?.inputMethod ?? t?.inputMethod
  if (sub === 'list') return input === 'choice' ? { one: 'pick', many: 'picks' } : input === 'composer' ? { one: 'entry', many: 'entries' } : { one: 'note', many: 'notes' }
  if (sub === 'game') return { one: 'match', many: 'matches' }
  if (sub === 'dataset') {
    const sp = sportOf(t)
    return sp ? { one: sp.noun, many: sp.plural } : { one: 'row', many: 'rows' }
  }
  return { one: 'entry', many: 'entries' }
}

/** "24 notes", "1 match": a count in the tracker's nouns. */
export function countText(n, t) {
  const k = Math.max(0, Math.floor(Number(n) || 0))
  const w = countNouns(t)
  return `${formatNum(k)} ${k === 1 ? w.one : w.many}`
}

/**
 * When a goal that builds over time runs (D-30), as its words end: "by 31
 * Dec", "from 1 Jan to 31 Dec" (one counting from its start), "since 1 Jan";
 * '' for neither. `agg` how it adds up (a count sums).
 */
export function goalSpan(tracker, g, agg, now = new Date()) {
  if (!g || !buildsOverTime(tracker, g)) return ''
  // A stored day that is none ('2026-13-45') has no words, and is left out.
  const by = dayText(stampDay(g.deadline), now)
  const from = dayText(countFromDay(g, agg, tracker), now)
  if (from && by) return `from ${from} to ${by}`
  if (from) return `since ${from}`
  return by ? `by ${by}` : ''
}

const num6 = (n) => {
  const x = Number(n)
  if (!Number.isFinite(x)) return '0'
  return String(Math.round(x * 1e6) / 1e6)
}
const real = (stored, scale = 0) => num6(fromStored(stored, scale))

/** A target as short as it is true: "20", not "20.0". Only `toFixed`'s "." is a decimal one: a grouped "1.000" keeps its zeros. */
function fmtShort(n, scale = 0) {
  if (n == null || !Number.isFinite(Number(n))) return ''
  const v = Number(n)
  const s = scale > 0 ? v.toFixed(Math.min(scale, 3)) : formatNum(v)
  return scale > 0 && s.includes('.') ? s.replace(/\.?0+$/, '') : s
}

function basisWords(goal) {
  if (!goal?.basis || goal.basis === 'value') return ''
  if (goal.basis === 'count') return 'count '
  return `${goal.basis} ${goal.key || ''} `.replace(/\s+/g, ' ')
}

/**
 * A `#goal` → one line in the SPEC grammar (`utils/spec.js` parses it back):
 * "streak weekly ×3 80%", "reach 20 sum per week", "limit 2 daily",
 * "range 7-9". Figures are real values at `scale` (the tracker's, or a bound
 * field's); a TIME goal's figures are durations ("reach 10h sum per week").
 * 'none' without a goal.
 */
export function goalLine(goal, scale = 0, substrate = '') {
  if (!goal || !goal.type) return 'none'
  const b = basisWords(goal)
  const fig = (n) => (substrate === 'time' ? formatDurationPadded(Math.max(0, Math.round(n))) : real(n, scale))
  if (goal.type === 'streak') {
    const c = goal.cadence || {}
    const bits = ['streak', c.frequency || 'daily']
    if (c.timesPerPeriod > 1) bits.push(`×${c.timesPerPeriod}`)
    if (c.rate > 0) bits.push(`${c.rate}%`)
    return bits.join(' ')
  }
  if (goal.type === 'range') return `range ${b}${fig(goal.min ?? 0)}-${fig(goal.max ?? 0)}`
  if (goal.type === 'limit') return `limit ${b}${fig(goal.targetValue ?? 0)} ${goal.cadence?.frequency || 'daily'}`.trim()
  const bits = [`reach ${b}${fig(goal.targetValue ?? 0)}`.trim()]
  if (goal.aggregation) bits.push(goal.aggregation)
  if (goal.direction === 'decrease') bits.push('down')
  if (goal.startValue != null) bits.push(`from ${fig(goal.startValue)}`)
  if (goal.deadline) bits.push(`by ${stampDay(goal.deadline) || String(goal.deadline).slice(0, 10)}`)
  if (goal.period) bits.push(`per ${goal.period === 'rolling' ? `${goal.rollingWindowDays || 7}d` : goal.period}`)
  if (goal.scope === 'overall') bits.push('overall')
  return bits.join(' ')
}

const KIND_WORD = { number: 'Number', time: 'Time', list: 'List', dataset: 'Dataset', game: 'Game', project: 'Project' }

/** Each input method in plain words (data-map §1.4). */
export const INPUT_WORDS = {
  toggle: 'yes or no',
  counter: 'a count',
  value: 'an amount',
  rating: 'a rating',
  timer: 'an amount',
  clock: 'a timer',
  note: 'a line',
  composer: 'a page',
  choice: 'pick a word',
  form: 'rows of fields',
  scorecard: 'a game or match',
}

// Tables read with a record's own word: no prototype, so "constructor" is a word like any other it doesn't know.
const CADENCE_WORD = { __proto__: null, daily: 'a day', weekly: 'a week', monthly: 'a month', yearly: 'a year' }
const SCOPE_WORD = { __proto__: null, day: 'a day', week: 'a week', month: 'a month', year: 'a year' }
const PERIOD_WORD = { __proto__: null, daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

/**
 * "6 weeks left", "3 days left", "due today", "4 days over": the run-out to a
 * due date, or '' without one. A date already past says so.
 */
export function runOut(targetDate, now = new Date()) {
  if (!targetDate) return ''
  const end = new Date(targetDate)
  if (Number.isNaN(end.getTime())) return ''
  const days = Math.round((end - now) / 864e5)
  if (days < 0) return `${-days} ${-days === 1 ? 'day' : 'days'} over`
  if (days === 0) return 'due today'
  if (days < 14) return `${days} ${days === 1 ? 'day' : 'days'} left`
  return `${Math.round(days / 7)} weeks left`
}

/**
 * The goal clause of a tracker's spec line: "goal 30m a day",
 * "goal 20 km a week", "goal every day", "goal 3 times a week",
 * "goal under 2 a day". null for an open tracker. `now`: a date in another
 * year than its says which.
 */
export function goalClause(tracker, { now = new Date() } = {}) {
  const g = goalOf(tracker)
  if (!g || g.type == null) return null
  const substrate = substrateOf(tracker)
  const time = substrate === 'time'
  const scale = substrate === 'number' ? tracker?.value?.scale || 0 : 0
  const freq = g.cadence?.frequency || 'daily'
  // A measured goal reads in the reader's units ("goal 20 km a week",
  // "goal 12.43 mi a week").
  const measured = !time && !!goalFigureOpts(tracker, g)
  const amount = (raw) => {
    if (measured) return goalFigure(tracker, g, raw, { trim: true })
    const r = fromStored(Number(raw) || 0, scale)
    const word = time ? '' : unitFor(tracker, r)
    return time ? formatDurationPadded(r) : `${fmtShort(r, scale)}${word ? ` ${word}` : ''}`
  }
  if (g.type === 'streak') {
    const times = Number(g.cadence?.timesPerPeriod) || 1
    if (times > 1) return `goal ${times} times a ${PERIOD_WORD[freq] || 'day'}`
    return `goal every ${PERIOD_WORD[freq] || 'day'}`
  }
  if (g.type === 'range') return `goal ${amount(g.min ?? 0)} to ${amount(g.max ?? 0)}`
  if (g.type === 'limit') return `goal under ${amount(g.targetValue ?? 0)} ${CADENCE_WORD[freq] || 'a day'}`
  // reach: a sum or a mean spreads over its period (the window the goal
  // engine counts, `scope: 'current'` + `period`), else its cadence; only
  // `latest` stands alone. With neither, a sum is a total over all time
  // ("400 km in all", a challenge's cloned goal) and a mean an average.
  // As the engine reads it (goals.js#deriveReach): a count sums, and no
  // aggregation is a latest reading.
  const count = g.basis === 'count' || substrate === 'list' || substrate === 'game'
  const agg = count ? 'sum' : g.aggregation || 'latest'
  const head = `goal ${count ? countText(g.targetValue, tracker) : amount(g.targetValue ?? 0)}`
  // A goal that builds over time may name a date to reach it by, and count
  // from its start (D-30): "goal 24 books in all by 31 Dec", "goal 24
  // books from 1 Jan to 31 Dec".
  const span = goalSpan(tracker, g, agg, now)
  const dated = (words) => (span ? `${words} ${span}` : words)
  if (agg === 'latest') return dated(head)
  const scoped = g.scope === 'current' ? SCOPE_WORD[g.period] : ''
  if (scoped) return `${head} ${scoped}`
  if (g.cadence?.frequency) return `${head} ${CADENCE_WORD[freq] || 'a day'}`
  if (countFromDay(g, agg, tracker)) return dated(head)
  return dated(`${head} ${agg === 'mean' ? 'on average' : 'in all'}`)
}

/**
 * A tracker's spec line: its kind, its input in plain words, the one clause
 * nothing else on its page says, and its goal.
 * "Time · a timer · goal 30m a day", "Number · an amount · km",
 * "Project · due 31 Oct · 6 weeks left", "List · pick a word · Run, Swim".
 */
export function specLine(tracker, { goal = true, now = new Date() } = {}) {
  if (!tracker) return ''
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  const out = [KIND_WORD[substrate] || 'Tracker']
  const method = inputMethodOf(tracker)
  if (method && substrate !== 'project') out.push(INPUT_WORDS[method] || String(method).toLowerCase())

  if (substrate === 'list') {
    const vocab = (v.vocabulary || []).filter(Boolean)
    if (vocab.length) out.push(vocab.length > 3 ? `${vocab.slice(0, 3).join(', ')} and ${vocab.length - 3} more` : vocab.join(', '))
  } else if (substrate === 'project') {
    if (v.targetDate) {
      const d = new Date(v.targetDate)
      if (!Number.isNaN(d.getTime())) {
        out.push(`due ${d.toLocaleDateString(undefined, { day: 'numeric', month: 'short' })}`)
        const left = runOut(v.targetDate, now)
        if (left) out.push(left)
      }
    }
  } else if (substrate === 'number') {
    if (method === 'rating') {
      const r = v.rating || {}
      const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
      const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
      out.push(`${min} to ${max}`)
    } else if (isMeasured(tracker)) {
      out.push(figureUnit(tracker))
    } else if (v.unit) {
      out.push(v.unit)
    }
  }

  const clause = goal ? goalClause(tracker, { now }) : null
  if (clause) out.push(clause)
  return out.join(' · ')
}

const PERIOD_EVERY = { __proto__: null, day: 'every day', week: 'every week', month: 'every month', rolling: 'over a rolling window' }
const AGG_WORD = { __proto__: null, latest: 'latest', sum: 'in total', mean: 'on average' }

/**
 * A goal as a plain phrase with its unit, for a settings row:
 * "Reach 20 km · in total · every week", "Streak · 3 times a week",
 * "Under 2 a day", "Between 7h and 9h". `goal` defaults to the tracker's own.
 */
export function goalWords(tracker, goal, { now = new Date() } = {}) {
  const g = goal === undefined ? tracker?.value?.goal : goal
  if (!g || !g.type) return 'No goal, just a record'
  const v = tracker?.value || {}
  const time = substrateOf(tracker) === 'time'
  const scale = goalScaleOf(v, g)
  const { unit } = goalMeasure(tracker, [], g)
  const measured = !time && !!goalFigureOpts(tracker, g)
  const amount = (raw) => {
    if (measured) return goalFigure(tracker, g, raw, { trim: true })
    const r = fromStored(Number(raw) || 0, scale)
    if (time) return formatDurationPadded(Math.round(r))
    const n = formatNum(Math.round(r * 100) / 100)
    const word = hasConnection(tracker) ? unitFor(tracker, r) : unit
    return word ? `${n} ${word}` : n
  }
  const freq = g.cadence?.frequency || 'daily'

  if (g.type === 'streak') {
    const times = Number(g.cadence?.timesPerPeriod) || 1
    const head = times > 1 ? `Streak · ${times} times ${CADENCE_WORD[freq] || 'a day'}` : `Streak · every ${PERIOD_WORD[freq] || 'day'}`
    return g.cadence?.rate > 0 ? `${head} · ${g.cadence.rate}% forgiving` : head
  }
  if (g.type === 'range') return `Between ${amount(g.min ?? 0)} and ${amount(g.max ?? 0)}`
  if (g.type === 'limit') return `Under ${amount(g.targetValue ?? 0)} ${CADENCE_WORD[freq] || 'a day'}`

  const bits = [`${g.direction === 'decrease' ? 'Down to' : 'Reach'} ${amount(g.targetValue ?? 0)}`]
  if (g.aggregation && AGG_WORD[g.aggregation]) bits.push(AGG_WORD[g.aggregation])
  if (g.period && PERIOD_EVERY[g.period]) bits.push(PERIOD_EVERY[g.period])
  const from = countFromDay(g, g.basis === 'count' || ['list', 'game'].includes(substrateOf(tracker)) ? 'sum' : g.aggregation || 'latest', tracker)
  if (dayText(from, now)) bits.push(`from ${dayText(from, now)}`)
  if (dayText(stampDay(g.deadline), now)) bits.push(`by ${dayText(stampDay(g.deadline), now)}`)
  return bits.join(' · ')
}

const PER_DAY = { day: 1, week: 7, month: 30.4, year: 365 }

/**
 * "2.9 km a day": what a periodic SUM goal works out to per day, or '' when
 * it has no per-day reading (a streak, a latest or mean target, a duration,
 * an all-time total, a daily period).
 */
export function paceWords(tracker, goal) {
  if (!goal || goal.type !== 'reach' || goal.aggregation !== 'sum') return ''
  if (!goal.period || !PER_DAY[goal.period] || goal.period === 'day') return ''
  if (substrateOf(tracker) === 'time') return ''
  const target = fromStored(Number(goal.targetValue) || 0, goalScaleOf(tracker?.value || {}, goal))
  const per = target / PER_DAY[goal.period]
  if (!Number.isFinite(per) || per <= 0) return ''
  const o = goalFigureOpts(tracker, goal)
  if (o) return `${measuredFigure(tracker, per, o)} a day`
  const { unit } = goalMeasure(tracker, [], goal)
  return `${formatNum(Math.round(per * 10) / 10)}${unit ? ` ${unit}` : ''} a day`
}

/** "8.0 km": a target with its unit, in the measure's own voice ('' without a value). */
export function readTarget(fmt, unit, value) {
  if (value == null) return ''
  const f = fmt(value)
  return unit ? `${f} ${unit}` : f
}

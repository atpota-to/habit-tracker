// The goal editor's model (pure): a stored `#goal` ⇄ the editable form, the
// options each kind offers, and which number a dataset goal binds to.
//
// Salvaged from the legacy `components/GoalParamsForm.jsx` (`initForm` and
// its inline `build`), `GoalPicker.jsx` (`resolveBinding`, the effective
// scale, unit and bounds, the kind labels) and `GoalFieldBinding.jsx` (the
// binding options). The conversion rules are unchanged:
//
//   - figures are edited as REAL values and stored as scaled integers at the
//     BOUND scale (the tracker's, or a dataset field's);
//   - a time target is hours and minutes, stored as whole seconds;
//   - a list or game reach counts entries (`basis: 'count'`);
//   - a sum reach with a period reads "this period" (`scope: 'current'`);
//     "All time" leaves period and scope off;
//   - a mean reach always has a period (default week) and a scope, and a
//     rolling period a window of 1+ days (default 7);
//   - a deadline is typed as year-month-day and stored as LOCAL midnight;
//   - a streak's times per period (1+) and forgiving rate (0..100) are only
//     written when they say something.
//
// Kind labels follow the new-tracker artboard (D9).

import { toStored, fromStored } from './scale.js'
import { hmsToSeconds, formatDurationPadded } from './duration.js'
import { REACH_AGG_FOR_INPUT, goalsForInput } from '../constants/kinds.js'
import { dateToIso, isoToDate } from './dates.js'
import { formatNum } from './format.js'

/** Days in each period, for the per-day pace a sum goal implies. */
export const PER_DAY = { day: 1, week: 7, month: 30.4, year: 365 }

/** The goal kinds in words: `short` for a compact picker, `long` + `blurb` for option rows. */
export const GOAL_KIND_WORDS = {
  none: { short: 'No goal', long: 'No goal', blurb: 'Just keep a record' },
  streak: { short: 'Streak', long: 'Do it often', blurb: 'A streak: every day, or 3 times a week' },
  reach: { short: 'Reach', long: 'Reach an amount', blurb: 'Add it up to a target' },
  range: { short: 'Range', long: 'Stay in a range', blurb: 'Like 7 to 9 hours of sleep' },
  limit: { short: 'Limit', long: 'Stay under a limit', blurb: 'Like fewer than 2 coffees a day' },
}

/** The choices each form field offers, as `{ id, label }` lists. */
export const GOAL_FORM_OPTIONS = {
  frequency: [
    { id: 'daily', label: 'Day' },
    { id: 'weekly', label: 'Week' },
    { id: 'monthly', label: 'Month' },
    { id: 'yearly', label: 'Year' },
  ],
  aggregation: { latest: 'Latest', sum: 'Total', mean: 'Average' },
  meanPeriod: [
    { id: 'day', label: 'Day' },
    { id: 'week', label: 'Week' },
    { id: 'month', label: 'Month' },
    { id: 'rolling', label: 'Rolling' },
  ],
  sumPeriod: [
    { id: 'all', label: 'All time' },
    { id: 'day', label: 'Day' },
    { id: 'week', label: 'Week' },
    { id: 'month', label: 'Month' },
  ],
  direction: [
    { id: 'increase', label: 'Up' },
    { id: 'decrease', label: 'Down' },
  ],
  scope: [
    { id: 'current', label: 'This one' },
    { id: 'overall', label: 'All time' },
  ],
}

/** The goal kinds a substrate + input offers ('none' first), [] for a project. */
export function goalKindsFor(substrate, inputMethod) {
  if (substrate === 'project') return []
  return goalsForInput(substrate, inputMethod)
}

/** The reach aggregations an input allows (`REACH_AGG_FOR_INPUT`). */
export function reachAggFor(substrate, inputMethod) {
  if (substrate === 'number') return REACH_AGG_FOR_INPUT[`number:${inputMethod}`] || ['latest', 'sum', 'mean']
  return REACH_AGG_FOR_INPUT[substrate] || ['latest']
}

/** The reach aggregation a fresh goal starts on: Average for a bounded input (a rating), else the first allowed. */
export function defaultAgg(substrate, inputMethod, bounds = null) {
  const aggs = reachAggFor(substrate, inputMethod)
  return bounds && aggs.includes('mean') ? 'mean' : aggs[0] || 'latest'
}

/**
 * A stored dataset goal's binding: `{ basis, key, scale, unit }` (the bound
 * field's own decimals and unit), or null when the goal binds nothing.
 */
export function resolveBinding(goal, fields = [], rollups = []) {
  if (!goal?.basis) return null
  if (goal.basis === 'count') return { basis: 'count', key: null, scale: 0, unit: 'rows' }
  if (goal.basis === 'field') {
    const f = (fields || []).find((x) => x.key === goal.key)
    return { basis: 'field', key: goal.key, scale: f?.scale || 0, unit: f?.unit || '' }
  }
  if (goal.basis === 'rollup') return { basis: 'rollup', key: goal.key, scale: 0, unit: '' }
  return null
}

const BINDABLE = ['number', 'rating', 'duration', 'toggle']

/**
 * What a dataset goal of `goalType` can measure: the row count (reach only),
 * each numeric field and each rollup. `[{ id, basis, key, label, scale, unit }]`;
 * the first is the default when nothing is chosen yet.
 */
export function bindingOptions(fields = [], rollups = [], goalType) {
  const opts = []
  if (goalType === 'reach') opts.push({ id: 'count::', basis: 'count', key: null, label: 'Row count', scale: 0, unit: 'rows' })
  for (const f of fields || []) {
    if (BINDABLE.includes(f.type)) {
      opts.push({ id: `field:${f.key}`, basis: 'field', key: f.key, label: f.label || f.key, scale: f.scale || 0, unit: f.unit || '' })
    }
  }
  for (const r of rollups || []) {
    opts.push({ id: `rollup:${r.key}`, basis: 'rollup', key: r.key, label: r.label || r.key, scale: 0, unit: '' })
  }
  return opts
}

/** The option id a binding selects ('count::', 'field:<key>', 'rollup:<key>', or ''). */
export function bindingId(binding) {
  if (binding?.basis === 'count') return 'count::'
  return binding?.basis ? `${binding.basis}:${binding.key}` : ''
}

/**
 * The context a goal form works in, from the tracker's settings and the
 * chosen binding: the scale and unit its figures use, a rating's bounds,
 * and the basis it writes. A dataset goal other than a streak needs a
 * binding first (`needsBinding`).
 *
 * @returns {{ type, substrate, inputMethod, scale, unit, bounds, basis, bindKey, needsBinding }}
 */
export function goalContext({ type, substrate, inputMethod, scale = 0, unit = '', rating = null, binding = null }) {
  const active = type && type !== 'none'
  const needsBinding = substrate === 'dataset' && active && type !== 'streak'
  const bounds =
    substrate === 'number' && inputMethod === 'rating' && rating && Number.isFinite(Number(rating.min)) && Number.isFinite(Number(rating.max))
      ? { min: Number(rating.min), max: Number(rating.max) }
      : null
  return {
    type,
    substrate,
    inputMethod,
    scale: substrate === 'number' ? scale : needsBinding ? binding?.scale || 0 : 0,
    unit: substrate === 'number' ? unit : needsBinding ? binding?.unit || '' : '',
    bounds,
    basis: needsBinding ? binding?.basis : undefined,
    bindKey: needsBinding ? binding?.key : undefined,
    needsBinding,
  }
}

// What a form reads: list and game reach goals count entries; time works in seconds.
const isCountCtx = (ctx) => ctx.basis === 'count' || ctx.substrate === 'list' || ctx.substrate === 'game'
const isTimeCtx = (ctx) => ctx.substrate === 'time'
const numStr = (scaled, scale) => (scaled == null || scaled === '' ? '' : String(fromStored(Number(scaled), scale)))

/**
 * A stored goal → the editable form (every figure a REAL-valued string). A
 * goal of another kind than `ctx.type` starts the form fresh; a rating's
 * reach starts at its top and its range at its bounds, so a fresh pick is in
 * range. (Was `GoalParamsForm#initForm`.)
 *
 * @param {object|null} goal
 * @param {{ type, substrate, inputMethod, scale?, bounds? }} ctx
 */
export function goalFormFrom(goal, ctx) {
  const { type, scale = 0, bounds = null } = ctx
  const isTime = isTimeCtx(ctx)
  const agg0 = defaultAgg(ctx.substrate, ctx.inputMethod, bounds)
  const g = goal && goal.type === type ? goal : {}
  const cadence = g.cadence || {}
  const reachDefault = bounds && type === 'reach' ? String(bounds.max) : ''
  const secs = isTime && g.targetValue != null ? Math.max(0, Math.floor(Number(g.targetValue)) || 0) : null
  return {
    targetHours: secs != null ? String(Math.floor(secs / 3600)) : '',
    targetMinutes: secs != null ? String(Math.floor((secs % 3600) / 60)) : '',
    frequency: cadence.frequency || 'daily',
    timesPerPeriod: cadence.timesPerPeriod ? String(cadence.timesPerPeriod) : '1',
    rate: cadence.rate ? String(cadence.rate) : '',
    aggregation: g.aggregation || agg0,
    direction: g.direction || (type === 'limit' ? 'decrease' : 'increase'),
    targetValue:
      type === 'reach' && g.basis === 'count'
        ? g.targetValue == null
          ? ''
          : String(g.targetValue)
        : numStr(g.targetValue, scale) || reachDefault,
    startValue: numStr(g.startValue, scale),
    min: numStr(g.min, scale) || (bounds && type === 'range' ? String(bounds.min) : ''),
    max: numStr(g.max, scale) || (bounds && type === 'range' ? String(bounds.max) : ''),
    deadline: isoToDate(g.deadline),
    scope: g.scope || 'current',
    period: g.period || 'week',
    // A sum goal with no period stored means "all time": keep it that way.
    sumPeriod: g.aggregation === 'sum' && g.period ? g.period : 'all',
    rollingWindowDays: g.rollingWindowDays ? String(g.rollingWindowDays) : '7',
  }
}

/**
 * The editable form → a complete `#goal` of `ctx.type`, ready to store.
 * (Was the `build` closure inside `GoalParamsForm`.)
 *
 * @param {object} form  from `goalFormFrom`, edited
 * @param {{ type, substrate, inputMethod, scale?, bounds?, basis?, bindKey? }} ctx
 */
export function goalFromForm(form, ctx) {
  const { type, scale = 0, basis, bindKey } = ctx
  const f = form || {}
  const isCount = isCountCtx(ctx)
  const isTime = isTimeCtx(ctx)
  if (type === 'streak') {
    const cadence = { frequency: f.frequency || 'daily' }
    const times = Math.max(1, Math.floor(Number(f.timesPerPeriod) || 1))
    if (times > 1) cadence.timesPerPeriod = times
    const rate = Math.max(0, Math.min(100, Math.floor(Number(f.rate) || 0)))
    if (rate > 0) cadence.rate = rate
    return { type: 'streak', cadence }
  }
  const bind = basis ? { basis, ...(bindKey ? { key: bindKey } : {}) } : {}
  if (type === 'reach') {
    const g = { type: 'reach', ...bind }
    if (isCount) {
      g.basis = 'count'
      g.targetValue = Math.max(0, Math.floor(Number(f.targetValue) || 0))
    } else {
      g.aggregation = f.aggregation || defaultAgg(ctx.substrate, ctx.inputMethod, ctx.bounds || null)
      g.direction = f.direction || 'increase'
      g.targetValue = isTime ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes }) : toStored(Number(f.targetValue) || 0, scale)
      if (!isTime && String(f.startValue ?? '').trim() !== '') g.startValue = toStored(Number(f.startValue) || 0, scale)
      if (g.aggregation === 'mean') {
        g.scope = f.scope || 'current'
        g.period = f.period || 'week'
        if (g.period === 'rolling') g.rollingWindowDays = Math.max(1, Math.floor(Number(f.rollingWindowDays) || 7))
      } else if (g.aggregation === 'sum' && f.sumPeriod && f.sumPeriod !== 'all') {
        g.period = f.sumPeriod
        g.scope = 'current'
      }
    }
    const deadline = dateToIso(f.deadline)
    if (deadline) g.deadline = deadline
    return g
  }
  if (type === 'range') {
    return { type: 'range', ...bind, min: toStored(Number(f.min) || 0, scale), max: toStored(Number(f.max) || 0, scale) }
  }
  if (type === 'limit') {
    return {
      type: 'limit',
      ...bind,
      targetValue: isTime ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes }) : toStored(Number(f.targetValue) || 0, scale),
      direction: 'decrease',
      cadence: { frequency: f.frequency || 'daily' },
    }
  }
  return { type }
}

/** The key whose change re-initialises a goal form: kind, binding and scale. */
export function goalFormSignature(ctx) {
  return `${ctx.type}|${ctx.basis || ''}|${ctx.bindKey || ''}|${ctx.scale || 0}`
}

/**
 * The scaled span a target picker covers, fixed when the form loads (so the
 * scale never moves under a finger): a rating's bounds, else 0 to twice the
 * current target (or ten units, a hundred for a count).
 */
export function goalTargetSpan(form, ctx) {
  const scale = ctx.scale || 0
  const isCount = isCountCtx(ctx)
  const cur = isCount ? Math.floor(Number(form?.targetValue) || 0) : toStored(Number(form?.targetValue) || 0, scale)
  if (ctx.bounds) return { min: toStored(ctx.bounds.min, scale), max: toStored(ctx.bounds.max, scale) }
  const ten = isCount ? 100 : toStored(10, scale)
  return { min: 0, max: Math.max(cur > 0 ? cur * 2 : ten, isCount ? 10 : toStored(1, scale)) }
}

/**
 * "That is 2.9 km a day": the per-day figure a periodic SUM reach works out
 * to, or '' when there is none (another aggregation, all time, a duration, a
 * count).
 */
export function goalFormPace(form, ctx) {
  const agg = form?.aggregation || defaultAgg(ctx.substrate, ctx.inputMethod, ctx.bounds || null)
  if (ctx.type !== 'reach' || agg !== 'sum' || !form?.sumPeriod || form.sumPeriod === 'all') return ''
  if (isTimeCtx(ctx) || isCountCtx(ctx)) return ''
  const perDay = Number(form.targetValue) / (PER_DAY[form.sumPeriod] || 1)
  if (!Number.isFinite(perDay) || perDay <= 0) return ''
  return `That is ${formatNum(Math.round(perDay * 10) / 10)}${ctx.unit ? ` ${ctx.unit}` : ''} a day.`
}

/** "That is 2h 15m.": the duration a time form's hours and minutes make, or ''. */
export function goalFormDuration(form) {
  const secs = hmsToSeconds({ hours: form?.targetHours, minutes: form?.targetMinutes })
  return secs > 0 ? `That is ${formatDurationPadded(secs)}.` : ''
}

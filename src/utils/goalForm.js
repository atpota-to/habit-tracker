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
//   - a deadline is typed as year-month-day and stored as LOCAL midnight,
//     and only on a reach that builds over time (D-30: a total in all, a
//     count, a latest reading), as are its checkpoints (each a figure like
//     the target, an optional date while there is a deadline, an optional
//     name; ordered on the way to the target) and the plan's `startDate`,
//     which the editor stamps when the first of them is set;
//   - a streak's times per period (1+) and forgiving rate (0..100) are only
//     written when they say something;
//   - a measured amount or column (D-24, P8.1) is edited in its owner's unit
//     (km or mi, their pin) and stored in the base unit at the goal's own
//     scale (a rollup's is 0): the form's figures are DISPLAY numbers, at
//     full precision (the stepper rounds on screen), and a figure left as it
//     was read keeps its stored value, so opening and saving never rewrites
//     a target. A free-text one is untouched.
//   - a workout's goal (D-28, P8.5) binds as a form's does, but counts its
//     sport's nouns ("Runs", "runs"), names its columns by their fixed
//     words and offers no totals; its distance reads in the sport's units.
//
// Kind labels follow the new-tracker artboard (D9).

import { toStored, fromStored } from './scale.js'
import { displayToRecord, figureDecimals, figureStep, figureUnit, isMeasured, recordToDisplay } from './figures.js'
import { formatNumberIn } from './units.js'
import { hmsToSeconds, formatDurationPadded } from './duration.js'
import { REACH_AGG_FOR_INPUT, goalsForInput } from '../constants/kinds.js'
import { dateToIso, isoToDate } from './dates.js'
import { formatNum } from './format.js'
import { WORKOUT_FALLBACK, isWorkout, sportOf, storedSportOf } from './workout.js'
import { MAX_CHECKPOINTS, orderCheckpoints } from './goalPace.js'
import { clampText } from './trackerDraft.js'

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

// A binding to a column or a total that measures (D-24): its figures opts
// (`figure`, utils/figures.js) and the unit its owner reads it in. A
// free-text one is returned as it was. A workout's (`workout`, D-28) reads
// its distance in its sport's units (a swim's metres).
function measuredBinding(binding, fields, rollups, figure, workout = null) {
  const spec = { fields: fields || [], rollups: rollups || [], ...(workout ? { entryMode: 'workout', sport: workout.sport } : {}) }
  if (!isMeasured(spec, figure)) return binding
  return { ...binding, unit: figureUnit(spec, { ...figure, owner: true }), figure }
}

// A workout's (D-28) count in its sport's nouns: "Runs" as an option, "runs" as a unit.
const workoutOf = (tracker) => (isWorkout(tracker) ? { sport: storedSportOf(tracker), plural: (sportOf(tracker) || WORKOUT_FALLBACK).plural } : null)
const capFirst = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s)

/**
 * A stored dataset goal's binding: `{ basis, key, scale, unit }` (the bound
 * field's own decimals and unit; a goal stores at that scale, a total's at
 * 0), or null when the goal binds nothing. One that measures also carries
 * `figure`, its figures opts, and reads in its owner's unit. `tracker` (a
 * shape, a draft or a record) says when it is a workout's (D-28): its count
 * is in the sport's nouns ("runs") and its distance in the sport's units.
 */
export function resolveBinding(goal, fields = [], rollups = [], tracker = null) {
  if (!goal?.basis) return null
  const w = workoutOf(tracker)
  if (goal.basis === 'count') return { basis: 'count', key: null, scale: 0, unit: w ? w.plural : 'rows' }
  if (goal.basis === 'field') {
    const f = (fields || []).find((x) => x.key === goal.key)
    return measuredBinding({ basis: 'field', key: goal.key, scale: f?.scale || 0, unit: f?.unit || '' }, fields, rollups, { field: goal.key }, w)
  }
  if (goal.basis === 'rollup') return measuredBinding({ basis: 'rollup', key: goal.key, scale: 0, unit: '' }, fields, rollups, { field: { rollup: goal.key } }, w)
  return null
}

const BINDABLE = ['number', 'rating', 'duration', 'toggle']

/**
 * What a dataset goal of `goalType` can measure: the row count (reach only),
 * each numeric field and each rollup. `[{ id, basis, key, label, scale, unit }]`;
 * the first is the default when nothing is chosen yet. A workout's
 * (`tracker`, D-28) counts its sport's nouns ("Runs"), names its columns by
 * their fixed words and has no totals.
 */
export function bindingOptions(fields = [], rollups = [], goalType, tracker = null) {
  const w = workoutOf(tracker)
  const opts = []
  if (goalType === 'reach') opts.push({ id: 'count::', basis: 'count', key: null, label: w ? capFirst(w.plural) : 'Row count', scale: 0, unit: w ? w.plural : 'rows' })
  for (const f of fields || []) {
    if (BINDABLE.includes(f.type)) {
      opts.push(measuredBinding({ id: `field:${f.key}`, basis: 'field', key: f.key, label: f.label || f.key, scale: f.scale || 0, unit: f.unit || '' }, fields, rollups, { field: f.key }, w))
    }
  }
  if (w) return opts
  for (const r of rollups || []) {
    opts.push(measuredBinding({ id: `rollup:${r.key}`, basis: 'rollup', key: r.key, label: r.label || r.key, scale: 0, unit: '' }, fields, rollups, { field: { rollup: r.key } }))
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
 * `spec` is what the figures belong to (the draft's shape, `trackerForm.shapeOf`,
 * or `{ fields, rollups }`): when the amount or the bound column measures
 * (D-24), the form types in its owner's unit (`measured`, `unit`, `step`,
 * `decimals`, all display), while `scale` stays the goal's stored scale.
 *
 * @returns {{ type, substrate, inputMethod, scale, unit, bounds, basis, bindKey, needsBinding,
 *   spec, figure, measured, step?, decimals? }}
 */
export function goalContext({ type, substrate, inputMethod, scale = 0, unit = '', rating = null, binding = null, spec = null }) {
  const active = type && type !== 'none'
  const needsBinding = substrate === 'dataset' && active && type !== 'streak'
  const bounds =
    substrate === 'number' && inputMethod === 'rating' && rating && Number.isFinite(Number(rating.min)) && Number.isFinite(Number(rating.max))
      ? { min: Number(rating.min), max: Number(rating.max) }
      : null
  // What the goal's figures read through (utils/figures.js opts): the amount
  // itself, or the column or total it is bound to; never a streak's or a count's.
  let figure = null
  if (active && type !== 'streak') {
    if (substrate === 'number') figure = {}
    else if (needsBinding && binding?.basis === 'field') figure = binding.figure || { field: binding.key }
    else if (needsBinding && binding?.basis === 'rollup') figure = binding.figure || { field: { rollup: binding.key } }
  }
  const measured = !!spec && !!figure && isMeasured(spec, figure)
  const own = measured ? { ...figure, owner: true } : null
  const ctx = {
    type,
    substrate,
    inputMethod,
    scale: substrate === 'number' ? scale : needsBinding ? binding?.scale || 0 : 0,
    unit: measured ? figureUnit(spec, own) : substrate === 'number' ? unit : needsBinding ? binding?.unit || '' : '',
    bounds,
    basis: needsBinding ? binding?.basis : undefined,
    bindKey: needsBinding ? binding?.key : undefined,
    needsBinding,
    spec: spec || null,
    figure: measured ? figure : null,
    measured,
  }
  if (measured) {
    ctx.step = figureStep(spec, own)
    ctx.decimals = figureDecimals(spec, own)
  }
  return ctx
}

// What a form reads: list and game reach goals count entries; time works in seconds.
const isCountCtx = (ctx) => ctx.basis === 'count' || ctx.substrate === 'list' || ctx.substrate === 'game'
const isTimeCtx = (ctx) => ctx.substrate === 'time'
const numStr = (scaled, scale) => (scaled == null || scaled === '' ? '' : String(fromStored(Number(scaled), scale)))

// A stored goal figure as the form's text: the record number for free text,
// the owner's display number, at full precision, for a measured one.
function figureText(scaled, ctx) {
  const scale = ctx.scale || 0
  if (!ctx.measured) return numStr(scaled, scale)
  if (scaled == null || scaled === '' || !Number.isFinite(Number(scaled))) return ''
  const d = recordToDisplay(ctx.spec, fromStored(Number(scaled), scale), { ...ctx.figure, owner: true })
  return d == null ? '' : String(d)
}

// The form's text for a figure → the stored figure, at the goal's scale.
function storedFigure(text, ctx) {
  const scale = ctx.scale || 0
  if (!ctx.measured) return toStored(Number(text) || 0, scale)
  return toStored(displayToRecord(ctx.spec, Number(text) || 0, { ...ctx.figure, owner: true }) ?? 0, scale)
}

/** A checkpoint's name's limits (the lexicon's `#checkpoint.name`). */
export const CHECKPOINT_NAME_MAX = 60
const CHECKPOINT_NAME_BYTES = 300

// A stored goal's checkpoints as the form's rows: each figure as text, with
// the stored figure and the text it was read as, so one left as read keeps
// its stored value (a measured one never moves by being read in a unit).
function checkpointForms(g, ctx) {
  const list = Array.isArray(g?.checkpoints) ? g.checkpoints : []
  const count = isCountCtx(ctx)
  return list
    .filter((c) => c && Number.isFinite(Number(c.value)))
    .map((c) => {
      const read = count ? String(Math.floor(Number(c.value))) : figureText(c.value, ctx)
      return { value: read, read, stored: Number(c.value), date: isoToDate(c.date), name: typeof c.name === 'string' ? c.name : '' }
    })
}

// The form's checkpoint rows → the stored `#checkpoint`s: a blank or
// unreadable figure is no checkpoint; a date only with the goal's own; in
// their order on the way to the target, at most 12.
function checkpointsFromForm(rows, ctx, dated, direction) {
  const count = isCountCtx(ctx)
  const out = []
  for (const c of rows || []) {
    const text = String(c?.value ?? '').trim()
    if (text === '' || !Number.isFinite(Number(text))) continue
    const kept = c.stored != null && Number.isFinite(Number(c.stored)) && text === c.read
    const value = kept ? Number(c.stored) : count ? Math.max(0, Math.floor(Number(text))) : storedFigure(text, ctx)
    const row = { value }
    const date = dated ? dateToIso(c.date) : undefined
    if (date) row.date = date
    const name = clampText(String(c.name ?? '').trim(), CHECKPOINT_NAME_MAX, CHECKPOINT_NAME_BYTES).trim()
    if (name) row.name = name
    out.push(row)
  }
  return orderCheckpoints(out, direction).slice(0, MAX_CHECKPOINTS)
}

/**
 * Does a goal form's reach build over time (D-30), so it offers By when and
 * Checkpoints? A count, a latest reading (not a counter's, the day's own,
 * unless it comes down), or a total in all; never a time tracker's (its
 * totals always have a period) or an average. goalPace.js#buildsOverTime
 * reads the stored goal the same way.
 */
export function formBuilds(form, ctx) {
  if (ctx?.type !== 'reach' || isTimeCtx(ctx)) return false
  if (isCountCtx(ctx)) return true
  const agg = form?.aggregation || defaultAgg(ctx.substrate, ctx.inputMethod, ctx.bounds || null)
  // A counter's latest reading is the day's count: it starts again each day.
  if (agg === 'latest') return ctx.inputMethod !== 'counter' || form?.direction === 'decrease'
  return agg === 'sum' && (!form?.sumPeriod || form.sumPeriod === 'all')
}

/**
 * What is wrong with each checkpoint row, as the editor says it: 'past' (at
 * or past the target: it has to come before it), 'late' (dated after By
 * when), or '' (fine, or blank).
 */
export function checkpointIssues(form, ctx) {
  const down = !isCountCtx(ctx) && form?.direction === 'decrease'
  const target = Number(form?.targetValue)
  const deadline = String(form?.deadline || '')
  return (form?.checkpoints || []).map((c) => {
    const text = String(c?.value ?? '').trim()
    if (text === '' || !Number.isFinite(Number(text))) return ''
    const n = Number(text)
    if (Number.isFinite(target) && (down ? n <= target : n >= target)) return 'past'
    if (deadline && c.date && c.date > deadline) return 'late'
    return ''
  })
}

/**
 * A new checkpoint row: halfway between the last one (or the start, nothing
 * or the first figure) and the target, in the form's own figures; a count
 * whole, anything else at the stepper's places.
 */
export function nextCheckpoint(form, ctx, { decimals = 0 } = {}) {
  const count = isCountCtx(ctx)
  const down = !count && form?.direction === 'decrease'
  const target = Number(form?.targetValue) || 0
  const nums = (form?.checkpoints || []).map((c) => Number(c?.value)).filter(Number.isFinite)
  const from = nums.length ? (down ? Math.min(...nums) : Math.max(...nums)) : Number(form?.startValue) || 0
  let v = from + (target - from) / 2
  const k = 10 ** (count ? 0 : Math.max(0, decimals))
  v = Math.round(v * k) / k
  return { value: String(v), read: '', stored: null, date: '', name: '' }
}

/**
 * A stored goal → the editable form (every figure a REAL-valued string). A
 * goal of another kind than `ctx.type` starts the form fresh; a rating's
 * reach starts at its top and its range at its bounds, so a fresh pick is in
 * range. (Was `GoalParamsForm#initForm`.)
 *
 * @param {object|null} goal
 * @param {{ type, substrate, inputMethod, scale?, bounds?, measured?, spec?, figure? }} ctx
 */
export function goalFormFrom(goal, ctx) {
  const { type, bounds = null } = ctx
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
        : figureText(g.targetValue, ctx) || reachDefault,
    startValue: figureText(g.startValue, ctx),
    min: figureText(g.min, ctx) || (bounds && type === 'range' ? String(bounds.min) : ''),
    max: figureText(g.max, ctx) || (bounds && type === 'range' ? String(bounds.max) : ''),
    deadline: isoToDate(g.deadline),
    startDate: typeof g.startDate === 'string' ? g.startDate : '',
    checkpoints: checkpointForms(g, ctx),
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
 * @param {{ type, substrate, inputMethod, scale?, bounds?, basis?, bindKey?, measured?, spec?, figure? }} ctx
 * @param {object|null} [prev]  the goal the form was read from (or last
 *   emitted): a measured figure whose text is still what `goalFormFrom`
 *   read it as keeps its stored value, so a target is never rewritten by
 *   being read in another unit and back
 */
export function goalFromForm(form, ctx, prev = null) {
  const { type, basis, bindKey } = ctx
  const f = form || {}
  const isCount = isCountCtx(ctx)
  const isTime = isTimeCtx(ctx)
  const seed = ctx.measured && prev?.type === type ? goalFormFrom(prev, ctx) : null
  const stored = (k) => {
    if (seed && prev[k] != null && Number.isFinite(Number(prev[k])) && String(f[k] ?? '') === seed[k]) return Number(prev[k])
    return storedFigure(f[k], ctx)
  }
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
      g.targetValue = isTime ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes }) : stored('targetValue')
      if (!isTime && String(f.startValue ?? '').trim() !== '') g.startValue = stored('startValue')
      if (g.aggregation === 'mean') {
        g.scope = f.scope || 'current'
        g.period = f.period || 'week'
        if (g.period === 'rolling') g.rollingWindowDays = Math.max(1, Math.floor(Number(f.rollingWindowDays) || 7))
      } else if (g.aggregation === 'sum' && f.sumPeriod && f.sumPeriod !== 'all') {
        g.period = f.sumPeriod
        g.scope = 'current'
      }
    }
    // A date and checkpoints only on a goal that builds over time (D-30): a
    // count, a latest reading, or a total in all (no period).
    if (formBuilds(f, ctx)) {
      const deadline = dateToIso(f.deadline)
      if (deadline) g.deadline = deadline
      const cps = checkpointsFromForm(f.checkpoints, ctx, !!deadline, g.direction)
      if (cps.length) g.checkpoints = cps
      if ((deadline || cps.length) && f.startDate) g.startDate = f.startDate
    }
    return g
  }
  if (type === 'range') {
    return { type: 'range', ...bind, min: stored('min'), max: stored('max') }
  }
  if (type === 'limit') {
    return {
      type: 'limit',
      ...bind,
      targetValue: isTime ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes }) : stored('targetValue'),
      direction: 'decrease',
      cadence: { frequency: f.frequency || 'daily' },
    }
  }
  return { type }
}

/**
 * The key whose change re-initialises a goal form: kind, binding and scale,
 * and a measured one's unit (a new pin reads the same target in other
 * numbers; typing a free-text unit changes no figure, so it never re-inits).
 */
export function goalFormSignature(ctx) {
  const base = `${ctx.type}|${ctx.basis || ''}|${ctx.bindKey || ''}|${ctx.scale || 0}`
  return ctx.measured ? `${base}|${ctx.unit}` : base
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
  // A measured one at its unit's places ("That is 2.86 km a day.").
  if (ctx.measured) return `That is ${formatNumberIn(perDay, ctx.unit)} ${ctx.unit} a day.`
  return `That is ${formatNum(Math.round(perDay * 10) / 10)}${ctx.unit ? ` ${ctx.unit}` : ''} a day.`
}

/** "That is 2h 15m.": the duration a time form's hours and minutes make, or ''. */
export function goalFormDuration(form) {
  const secs = hmsToSeconds({ hours: form?.targetHours, minutes: form?.targetMinutes })
  return secs > 0 ? `That is ${formatDurationPadded(secs)}.` : ''
}

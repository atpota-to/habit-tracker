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
//   - a mean reach has a period (default week) and a scope, unless it is
//     "in all", which leaves both off, and a rolling period a window of 1+
//     days (default 7);
//   - a deadline is typed as year-month-day and stored as that day's noon
//     UTC (dates.js#dayStamp, the same day in every zone; a day left as it
//     was read keeps its stored value), and only on a reach that builds
//     over time (D-30: a total in all, a time tracker's hours in all, a
//     count, a latest reading that isn't per day; goalPace#buildsOverTime
//     on the goal the form builds), as are its checkpoints (each a figure
//     like the target, a time tracker's in hours, an optional date, an
//     optional name; ordered on the way to the target), whether a total or
//     a count counts from the plan's start (`countFrom`), and the plan's
//     `startDate`, which the editor stamps when the first of them is set on
//     a goal that had none;
//   - "this year" (P9.4) is no period of its own (the lexicon's `period`
//     has no year): it is a total in all or a count that counts from 1
//     January and is to reach by 31 December of the year it is picked in,
//     the same goal the dates make by hand, so every reader of a goal
//     already knows it. The form remembers it was picked (`yearly`), and
//     reads it back from a goal whose dates are this year's ends;
//   - what the form doesn't edit is kept while it still reads the same: a
//     reach's `cadence` and a latest reading's `period` ("8 glasses a day")
//     while its aggregation and period are the ones it was read with;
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
import { dayKey, dayStamp, stampDay } from './dates.js'
import { formatNum } from './format.js'
import { WORKOUT_FALLBACK, isWorkout, sportOf, storedSportOf } from './workout.js'
import { unitFor } from './connection.js'
import { countNouns } from './goalText.js'
import { MAX_CHECKPOINTS, buildsOverTime, checkpointIssuesFor, orderCheckpoints } from './goalPace.js'
import { clampText } from './trackerDraft.js'

/** Days in each period, for the per-day pace a sum goal implies. */
export const PER_DAY = { __proto__: null, day: 1, week: 7, month: 30.4, year: 365 }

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

// A day the form shows ('YYYY-MM-DD') → the stored stamp: the stored value
// while the day is the one it was read as (an older instant keeps its
// bytes), else the day's noon UTC (dates.js#dayStamp); undefined for none.
function storedDay(day, read, raw) {
  const d = String(day || '').trim()
  if (!d) return undefined
  if (raw && d === read) return raw
  return dayStamp(d)
}

// A time tracker's figure (whole seconds) as the form's hours, and back.
const hoursText = (secs) => String(Math.round((Number(secs) / 3600) * 100) / 100)
const formHours = (f) => (Number(f?.targetHours) || 0) + (Number(f?.targetMinutes) || 0) / 60
const num = (x) => (x == null || String(x).trim() === '' ? NaN : Number(x))

// A stored goal's checkpoints as the form's rows: each figure as text (a
// time tracker's in hours), with the stored figure and the text it was read
// as, so one left as read keeps its stored value (a measured one never
// moves by being read in a unit), and its date the same way.
function checkpointForms(g, ctx) {
  const list = Array.isArray(g?.checkpoints) ? g.checkpoints : []
  const count = isCountCtx(ctx)
  const time = isTimeCtx(ctx)
  return list
    .filter((c) => c && Number.isFinite(Number(c.value)))
    .map((c) => {
      const read = count ? String(Math.floor(Number(c.value))) : time ? hoursText(c.value) : figureText(c.value, ctx)
      const date = stampDay(c.date)
      return { value: read, read, stored: Number(c.value), date, dateRead: date, dateStored: typeof c.date === 'string' ? c.date : '', name: typeof c.name === 'string' ? c.name : '' }
    })
}

// The form's checkpoint rows → the stored `#checkpoint`s: a blank or
// unreadable figure is no checkpoint; in their order on the way to the
// target, at most 12.
function checkpointsFromForm(rows, ctx, direction) {
  const count = isCountCtx(ctx)
  const time = isTimeCtx(ctx)
  const out = []
  for (const c of rows || []) {
    const text = String(c?.value ?? '').trim()
    if (text === '' || !Number.isFinite(Number(text))) continue
    const kept = c.stored != null && Number.isFinite(Number(c.stored)) && text === c.read
    const value = kept ? Number(c.stored) : count ? Math.max(0, Math.floor(Number(text))) : time ? Math.max(0, Math.round(Number(text) * 3600)) : storedFigure(text, ctx)
    const row = { value }
    const date = storedDay(c.date, c.dateRead, c.dateStored)
    if (date) row.date = date
    const name = clampText(String(c.name ?? '').trim(), CHECKPOINT_NAME_MAX, CHECKPOINT_NAME_BYTES).trim()
    if (name) row.name = name
    out.push(row)
  }
  return orderCheckpoints(out, direction).slice(0, MAX_CHECKPOINTS)
}

// The tracker a form's goal belongs to, as goalPace#buildsOverTime reads
// one: its substrate, its input and its columns (a workout's moving time).
const formTracker = (ctx) => ({ substrate: ctx.substrate, value: { ...(ctx.spec || {}), inputMethod: ctx.inputMethod } })

// What the stored reach said that the form doesn't edit, kept while the
// form still reads it the same way: its cadence ("a day", "a week"), and a
// latest reading's period, under the aggregation and period it was read with.
function keptShape(f) {
  const k = f.reachKept
  if (!k || (f.aggregation || '') !== k.aggregation) return null
  if (k.aggregation === 'sum' && (f.sumPeriod || 'all') !== k.sumPeriod) return null
  if (k.aggregation === 'mean' && (f.period || 'all') !== k.period) return null
  return k
}

// A reach's shape as the form builds it, its figures left out: what it is
// on, how it adds up, over which period, and what it keeps of the stored one.
function reachShape(f, ctx) {
  const g = { type: 'reach', ...(ctx.basis ? { basis: ctx.basis, ...(ctx.bindKey ? { key: ctx.bindKey } : {}) } : {}) }
  if (isCountCtx(ctx)) {
    g.basis = 'count'
    return g
  }
  g.aggregation = f.aggregation || defaultAgg(ctx.substrate, ctx.inputMethod, ctx.bounds || null)
  g.direction = f.direction || 'increase'
  if (g.aggregation === 'mean') {
    // Averaged over everything (no period) reads every entry.
    if (f.period && f.period !== 'all') {
      g.scope = f.scope || 'current'
      g.period = f.period
      if (g.period === 'rolling') g.rollingWindowDays = Math.max(1, Math.floor(Number(f.rollingWindowDays) || 7))
    }
  } else if (g.aggregation === 'sum' && f.sumPeriod && f.sumPeriod !== 'all') {
    g.period = f.sumPeriod
    g.scope = 'current'
  }
  const kept = keptShape(f)
  if (kept?.cadence) g.cadence = { ...kept.cadence }
  if (kept && g.aggregation === 'latest' && kept.latestPeriod) g.period = kept.latestPeriod
  return g
}

// The reach's figures in their place: after its direction (a count's, after
// what it is on), as a stored goal has always held them.
function withFigures(shape, figures) {
  const after = 'direction' in shape ? 'direction' : 'key' in shape ? 'key' : 'basis' in shape ? 'basis' : 'type'
  const out = {}
  for (const [k, v] of Object.entries(shape)) {
    out[k] = v
    if (k === after) Object.assign(out, figures)
  }
  return out
}

/**
 * Does a goal form's reach build over time (D-30), so it offers By when and
 * Checkpoints? goalPace.js#buildsOverTime on the goal the form builds: a
 * count, a total in all (a time tracker's hours too), a latest reading that
 * isn't the day's own (a counter's, or one kept "a day", unless it comes
 * down); never an average, a total over a period or a workout's moving time.
 */
export function formBuilds(form, ctx) {
  if (ctx?.type !== 'reach') return false
  return buildsOverTime(formTracker(ctx), reachShape(form || {}, ctx))
}

/**
 * Does the form's goal count up from a date it names (D-30: a total or a
 * count with "From a date")? Only a goal that builds can.
 */
export function formCountsFrom(form, ctx) {
  if (!formBuilds(form, ctx) || form?.countFrom !== 'start') return false
  return isCountCtx(ctx) || (form?.aggregation || defaultAgg(ctx.substrate, ctx.inputMethod, ctx.bounds || null)) === 'sum'
}

/** Can the form's goal count from a date: a total in all or a count that builds? */
export function formCanCountFrom(form, ctx) {
  if (!formBuilds(form, ctx)) return false
  return isCountCtx(ctx) || (form?.aggregation || defaultAgg(ctx.substrate, ctx.inputMethod, ctx.bounds || null)) === 'sum'
}

/**
 * The first and last day of the calendar year `now` is in, as the form's
 * days: what "this year" counts from and is to reach by (P9.4).
 */
export function yearDays(now = new Date()) {
  const y = dayKey(now).slice(0, 4)
  return { start: `${y}-01-01`, end: `${y}-12-31` }
}

/**
 * A total or a count as this year's (P9.4), as a stored goal: in all (its
 * period and scope left out), counting from 1 January to reach by 31
 * December of the year `now` is in. What a goal starts as where the year is
 * what its tracker reads by (Books and Films); its keys in the form's order.
 */
export function yearGoal(goal, now = new Date()) {
  const { period: _period, scope: _scope, rollingWindowDays: _window, deadline: _by, countFrom: _from, startDate: _start, ...g } = goal || {}
  const { start, end } = yearDays(now)
  return { ...g, deadline: dayStamp(end), countFrom: 'start', startDate: dayStamp(start) }
}

/**
 * Is the form's goal this year's: picked as one (or read from a goal whose
 * dates are this year's ends, goalFormFrom) and still a total in all or a
 * count counting from its start?
 */
export function formIsYearly(form, ctx) {
  return !!form?.yearly && formCountsFrom(form, ctx)
}

/**
 * What the form's goal counts, as its Counts choice says it: 'year' (this
 * year's), 'start' (from a date) or 'all' (everything).
 */
export function formCounts(form, ctx) {
  if (formIsYearly(form, ctx)) return 'year'
  return formCountsFrom(form, ctx) ? 'start' : 'all'
}

/**
 * The edit a pick of Counts makes (for the form's `set`).
 *
 *   'year'   this year's (P9.4): counting from 1 January to reach by 31
 *            December of the year `now` is in, so nobody picks a date for
 *            it. It is laid over what the form held, which is kept
 *            (`yearPrev`: what it counted, its start and By when).
 *   'start'  from a date: the plan's start, today when it has none.
 *   'all'    everything.
 *
 * Leaving this year's for either puts back what was under it, so a look at
 * This year costs no date already typed, and the choice reached is the same
 * however it was reached (the choices are a radio group: the arrow keys
 * pass through the one between). A goal read as this year's has its own
 * two dates under it, so they stay, now to change. Checkpoints added to a
 * goal that had no plan start their plan today once the year is left.
 */
export function countsPatch(form, value, now = new Date()) {
  const f = form || {}
  const today = dayKey(now)
  const held = { countFrom: f.countFrom === 'start' ? 'start' : 'all', startDate: f.startDate || '', deadline: f.deadline || '' }
  if (value === 'year') {
    const { start, end } = yearDays(now)
    return { yearly: true, yearPrev: f.yearly ? f.yearPrev || held : held, countFrom: 'start', startDate: start, deadline: end }
  }
  if (!f.yearly) return value === 'start' ? { countFrom: 'start', startDate: f.startDate || today } : { countFrom: 'all' }
  const prev = f.yearPrev || held
  const planless = (f.checkpoints || []).length > 0 && !f.planned
  const start = prev.startDate || (value === 'start' || planless ? today : '')
  return { yearly: false, yearPrev: null, countFrom: value === 'start' ? 'start' : 'all', startDate: start, deadline: prev.deadline }
}

/**
 * The plan's first day as the form knows it: its start (a goal counting
 * from a date, or one already planned and stamped), else today when the
 * goal had no plan (the first date or checkpoint stamps today), else ''
 * (a plan from before starts were stamped: the tracker's own start).
 */
export function formStartDay(form, now = new Date()) {
  if (form?.startDate) return form.startDate
  return form?.planned ? '' : dayKey(now)
}

/**
 * What is wrong with each checkpoint row, as the editor says it: 'past' (at
 * or past the target: it has to come before it), 'late' (dated after By
 * when), 'early' (dated before the plan's start), 'order' (not past one
 * dated before it), or '' (fine, or blank). With `detail`, each is
 * `{ issue, prior }`, `prior` the figure an 'order' has to pass.
 */
export function checkpointIssues(form, ctx, { now = new Date(), detail = false } = {}) {
  const down = !isCountCtx(ctx) && form?.direction === 'decrease'
  const target = isTimeCtx(ctx) ? formHours(form) : num(form?.targetValue)
  const list = (form?.checkpoints || []).map((c) => ({ value: Number.isFinite(num(c?.value)) ? num(c.value) : null, date: c?.date || '' }))
  const out = checkpointIssuesFor(list, { target, down, deadline: String(form?.deadline || ''), startDay: formStartDay(form, now) })
  return detail ? out : out.map((x) => x.issue)
}

/** How many checkpoint rows are marked (Save's blocker counts them). */
export function markedCheckpoints(form, ctx, opts) {
  return checkpointIssues(form, ctx, opts).filter(Boolean).length
}

/**
 * A new checkpoint row, in the form's own figures (a time tracker's in
 * hours): halfway from where the goal stands (the furthest of the last
 * checkpoint, `current`, the figure now, and the goal's start) to the
 * target; coming down with nothing known, from a tenth above the target.
 * Never at or past the target: one step short when nothing fits between.
 * A count whole, anything else at the stepper's places.
 */
export function nextCheckpoint(form, ctx, { decimals = 0, current = null } = {}) {
  const count = isCountCtx(ctx)
  const time = isTimeCtx(ctx)
  const down = !count && form?.direction === 'decrease'
  const target = time ? formHours(form) : Number(form?.targetValue) || 0
  const places = count || time ? 0 : Math.max(0, decimals)
  const step = 10 ** -places
  const short = (n) => Number.isFinite(n) && (down ? n > target : n < target)
  const known = [...(form?.checkpoints || []).map((c) => num(c?.value)), num(current), num(form?.startValue)].filter(short)
  let from = known.length ? (down ? Math.min(...known) : Math.max(...known)) : down ? target * 1.1 : 0
  if (down && !(from > target)) from = target + 10 * step
  const k = 10 ** places
  let v = Math.round((from + (target - from) / 2) * k) / k
  if (down ? v <= target : v >= target) v = Math.round((down ? target + step : target - step) * k) / k
  if (!down && v < 0) v = 0
  return { value: String(v), read: '', stored: null, date: '', dateRead: '', dateStored: '', name: '' }
}

/**
 * A stored goal → the editable form (every figure a REAL-valued string). A
 * goal of another kind than `ctx.type` starts the form fresh; a rating's
 * reach starts at its top and its range at its bounds, so a fresh pick is in
 * range. (Was `GoalParamsForm#initForm`.)
 *
 * @param {object|null} goal
 * @param {{ type, substrate, inputMethod, scale?, bounds?, measured?, spec?, figure? }} ctx
 * @param {{ now?: Date }} [opts]  the moment it is read: which year "this year" is
 */
export function goalFormFrom(goal, ctx, { now = new Date() } = {}) {
  const { type, bounds = null } = ctx
  const isTime = isTimeCtx(ctx)
  const agg0 = defaultAgg(ctx.substrate, ctx.inputMethod, bounds)
  const g = goal && goal.type === type ? goal : {}
  const cadence = g.cadence || {}
  const reachDefault = bounds && type === 'reach' ? String(bounds.max) : ''
  const secs = isTime && g.targetValue != null ? Math.max(0, Math.floor(Number(g.targetValue)) || 0) : null
  const aggregation = g.aggregation || agg0
  const checkpoints = checkpointForms(g, ctx)
  const deadline = stampDay(g.deadline)
  const startDate = stampDay(g.startDate)
  // This year's (P9.4): counting from 1 January to reach by 31 December of
  // the year it is read in. Last year's reads as the dates it has.
  const year = yearDays(now)
  const yearly = type === 'reach' && g.countFrom === 'start' && startDate === year.start && deadline === year.end
  // A total over a period reads it ("a week"); an average's period carries
  // over to a total, and a time tracker's total starts weekly.
  const sumPeriod = g.aggregation === 'sum' ? g.period || 'all' : g.aggregation === 'mean' && ['day', 'week', 'month'].includes(g.period) ? g.period : isTime ? 'week' : 'all'
  return {
    targetHours: secs != null ? String(Math.floor(secs / 3600)) : '',
    targetMinutes: secs != null ? String(Math.floor((secs % 3600) / 60)) : '',
    frequency: cadence.frequency || 'daily',
    timesPerPeriod: cadence.timesPerPeriod ? String(cadence.timesPerPeriod) : '1',
    rate: cadence.rate ? String(cadence.rate) : '',
    aggregation,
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
    deadline,
    deadlineRead: deadline,
    deadlineStored: typeof g.deadline === 'string' ? g.deadline : '',
    startDate,
    startRead: startDate,
    startStored: typeof g.startDate === 'string' ? g.startDate : '',
    // Whether the goal as read had a plan: its start is then what it was
    // (stamped, or the tracker's own), never re-stamped by an edit.
    planned: type === 'reach' && (!!deadline || checkpoints.length > 0),
    countFrom: g.countFrom === 'start' ? 'start' : 'all',
    yearly,
    // What is under this year's, which leaving it puts back (countsPatch):
    // a goal read as this year's has its own two dates there.
    yearPrev: yearly ? { countFrom: 'start', startDate, deadline } : null,
    checkpoints,
    // What the form doesn't edit, kept while it reads the same (keptShape).
    reachKept:
      type === 'reach' && g.basis !== 'count' && (g.cadence || (aggregation === 'latest' && g.period))
        ? { aggregation, sumPeriod: g.period || 'all', period: g.period || 'all', cadence: g.cadence ? { ...g.cadence } : null, latestPeriod: aggregation === 'latest' ? g.period || '' : '' }
        : null,
    scope: g.scope || 'current',
    // An average with no period reads every entry ("in all").
    period: g.period || (g.aggregation === 'mean' ? 'all' : 'week'),
    sumPeriod,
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
    const figures = {}
    if (isCount) figures.targetValue = Math.max(0, Math.floor(Number(f.targetValue) || 0))
    else {
      figures.targetValue = isTime ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes }) : stored('targetValue')
      if (!isTime && String(f.startValue ?? '').trim() !== '') figures.startValue = stored('startValue')
    }
    const g = withFigures(reachShape(f, ctx), figures)
    // A date, checkpoints and where it counts from only on a goal that
    // builds over time (D-30): a count, a latest reading, or a total in all.
    if (formBuilds(f, ctx)) {
      const deadline = storedDay(f.deadline, f.deadlineRead, f.deadlineStored)
      if (deadline) g.deadline = deadline
      const cps = checkpointsFromForm(f.checkpoints, ctx, g.direction)
      if (cps.length) g.checkpoints = cps
      const counted = formCountsFrom(f, ctx)
      if (counted) g.countFrom = 'start'
      const start = storedDay(f.startDate, f.startRead, f.startStored)
      if ((deadline || cps.length || counted) && start) g.startDate = start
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
  // A measured one at its unit's own places ("That is 2.86 km a day."): a
  // rate is worked out, never logged, so how precise it is logged is not its.
  if (ctx.measured) return `That is ${formatNumberIn(perDay, ctx.unit)} ${ctx.unit} a day.`
  const n = Math.round(perDay * 10) / 10
  // One of what a source counts reads singular ("1 post a day").
  const unit = goalUnit(ctx, n)
  return `That is ${formatNum(n)}${unit ? ` ${unit}` : ''} a day.`
}

/**
 * The unit beside the figure `n` in the goal's steppers: a count's noun and
 * what a source counts go in one ("1 run", "1 post"); a unit someone typed
 * stays as they typed it.
 */
export function goalUnit(ctx, n, { isCount = false } = {}) {
  if (isCount) {
    const w = countNouns(formTracker(ctx))
    return Number(n) === 1 ? w.one : w.many
  }
  return (ctx.spec?.connection ? unitFor({ value: ctx.spec }, n) : ctx.unit) || ''
}

/** "That is 2h 15m.": the duration a time form's hours and minutes make, or ''. */
export function goalFormDuration(form) {
  const secs = hmsToSeconds({ hours: form?.targetHours, minutes: form?.targetMinutes })
  return secs > 0 ? `That is ${formatDurationPadded(secs)}.` : ''
}

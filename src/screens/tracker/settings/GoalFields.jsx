// The goal (D9 "Want a goal?"): no goal, a streak, an amount to reach, a
// range or a limit, as ChoiceCards, with the chosen one's settings inside its
// card. Every edit emits a whole `#goal` (hooks/useGoalForm.js over
// utils/goalForm.js); a form's goal first says what it is on (Goal on: the
// row count, a column or a total).
// A measured amount or column (D-24) sets its goal in its owner's unit, at
// that unit's step and places; the goal is stored in the base unit.
// A workout's (D-28) counts its sport's nouns ("Runs", "10 runs") and its
// Reach starts on a weekly distance (trackerForm.defaultGoal). A goal on its
// moving time is a time, as a time tracker's is: typed in hours and minutes
// (a range in minutes), stored in whole seconds, starting at 5 hours a week
// (an hour a day at most, 30 minutes to an hour). Goal on moved to a column
// read another way (a distance to a time, a count to a heart rate) starts
// that column's own goal, never the old figure read in the new column.
// A reach that builds over time (D-30) ends with what it counts, By when and
// Checkpoints (GoalPlanFields.jsx); a time tracker's total in all is typed
// in hours past a week's, and its checkpoints in hours. A count reads in the
// tracker's nouns (a journal's notes, a game's matches, a form's rows), and
// a 1 beside one of it (goalForm.goalUnit). Books and Films read by the year
// (D-31), so their Reach starts as this year's (P9.4, goalForm.yearGoal): 12
// from 1 January to 31 December, with no date picked.
import { useCallback, useId, useMemo, useRef } from 'react'
import { ChoiceCard, ChoiceGroup, FieldLabel, Segmented, Select, Stepper } from '../../../ui'
import { useGoalForm } from '../../../hooks/useGoalForm.js'
import { GOAL_KIND_WORDS, bindingId, bindingOptions, formBuilds, goalContext, goalKindsFor, goalUnit, resolveBinding, yearGoal } from '../../../utils/goalForm.js'
import { deriveGoalStatus } from '../../../utils/goals.js'
import { defaultGoal, goalLineFor, shapeOf } from '../../../utils/trackerForm.js'
import { formatNum } from '../../../utils/format.js'
import { toStored } from '../../../utils/scale.js'
import { displayToRecord, recordToDisplay } from '../../../utils/figures.js'
import { formatNumberIn } from '../../../utils/units.js'
import { isMovingField, isWorkout } from '../../../utils/workout.js'
import { yearlyLibraryOf } from '../../../utils/library.js'
import { formatDurationPadded, hmsToSeconds } from '../../../utils/duration.js'
import GoalPlanFields from './GoalPlanFields.jsx'
import s from './Form.module.css'

const AGG_WORDS = { sum: 'in total', mean: 'on average', latest: 'latest one' }
const AGG_ORDER = ['sum', 'mean', 'latest']
const FREQ_ITEMS = [
  { value: 'daily', label: 'a day' },
  { value: 'weekly', label: 'a week' },
  { value: 'monthly', label: 'a month' },
]
const SUM_PERIODS = [
  { value: 'day', label: 'a day' },
  { value: 'week', label: 'a week' },
  { value: 'month', label: 'a month' },
  { value: 'all', label: 'in all' },
]
const MEAN_PERIODS = [
  { value: 'week', label: 'each week' },
  { value: 'month', label: 'each month' },
  { value: 'all', label: 'in all' },
]
// The most hours a time tracker's target takes over each period.
const TIME_HOURS = { day: 24, week: 168, month: 744, all: 9999 }

/** A stepper's figure at up to three places, grouped ("1,250", "5.25"); Metrics' targets share it. */
export const fmt = (v) => formatNum(Math.round(Number(v) * 1000) / 1000)

// "1 glass less", "0.5 km more": a nudge names one step in its own number.
function singular(unit) {
  const u = String(unit || '')
  if (/ies$/.test(u)) return u.replace(/ies$/, 'y')
  if (/(ss|sh|ch|x)es$/.test(u)) return u.replace(/es$/, '')
  if (/[^s]s$/.test(u) && u.length > 2) return u.replace(/s$/, '')
  return u
}
export function nudges(step, unit) {
  const u = step === 1 ? singular(unit) : unit || ''
  const one = `${fmt(step)}${u ? ` ${u}` : ''}`
  return { lessLabel: `${one} less`, moreLabel: `${one} more` }
}

// What a form's figures read against: its columns and totals, and a
// workout's mode and sport (its distance in the sport's units, D-28).
const figureSpec = (shape) => (isWorkout(shape) ? { entryMode: 'workout', sport: shape.sport, fields: shape.fields, rollups: shape.rollups } : { fields: shape.fields, rollups: shape.rollups })

// Is a workout's goal on this column its moving time (D-28: whole seconds)?
const onMoving = (shape, key) => !!key && isMovingField(shape, (shape.fields || []).find((f) => f?.key === key))

// How a binding's figures read: a count, a workout's moving time, or a
// column or total in its unit at its scale. Goal on moved between two that
// read alike keeps its figures (Average to Maximum heart rate).
const readsAs = (shape, b) => (b ? [b.basis, b.basis === 'field' && onMoving(shape, b.key) ? 'time' : '', b.unit || '', b.scale || 0].join('|') : '')

// A dataset goal of `type` on binding option `opt`, from that column's own
// default: a workout's distance Reach is its weekly distance and its moving
// time a time tracker's goals; any other column 10 of it.
function startOn(type, shape, opt) {
  const bind = { basis: opt.basis, ...(opt.key ? { key: opt.key } : {}) }
  if (isWorkout(shape)) {
    if (type === 'reach' && opt.basis === 'field' && opt.key === 'distance') {
      const weekly = defaultGoal('reach', shape)
      if (weekly) return weekly
    }
    if (opt.basis === 'field' && onMoving(shape, opt.key)) {
      if (type === 'reach') return { type, ...bind, aggregation: 'sum', direction: 'increase', targetValue: 5 * 3600, period: 'week', scope: 'current' }
      if (type === 'range') return { type, ...bind, min: 30 * 60, max: 3600 }
      return { type, ...bind, targetValue: 3600, direction: 'decrease', cadence: { frequency: 'daily' } }
    }
  }
  const sc = opt.scale || 0
  // A measured column or total starts in its owner's unit (10 kg, or 10 lb), stored in base at the goal's scale.
  const real = (n) => (opt.figure ? toStored(displayToRecord(figureSpec(shape), n, { ...opt.figure, owner: true }) ?? 0, sc) : toStored(n, sc))
  if (type === 'reach') return opt.basis === 'count' ? { type, ...bind, targetValue: 10 } : { type, ...bind, aggregation: 'sum', direction: 'increase', targetValue: real(10), period: 'week', scope: 'current' }
  if (type === 'range') return { type, ...bind, min: real(1), max: real(10) }
  return { type, ...bind, targetValue: real(10), direction: 'decrease', cadence: { frequency: 'daily' } }
}

// A book or a film a month: what Books' and Films' Reach starts on.
const LIBRARY_YEAR = 12

/**
 * A goal of `type` to start on, for this tracker's shape (a form's binds its
 * first number; a workout's Reach, a weekly distance; Books' and Films', 12
 * this year).
 */
export function startGoal(type, shape, { now = new Date() } = {}) {
  if (type === 'none') return null
  if (type === 'reach' && yearlyLibraryOf(shape)) return yearGoal({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: LIBRARY_YEAR }, now)
  if (shape.substrate === 'dataset' && type === 'reach' && isWorkout(shape)) {
    const weekly = defaultGoal('reach', shape)
    if (weekly) return weekly
  }
  if (shape.substrate === 'dataset' && type !== 'streak') {
    const opt = bindingOptions(shape.fields, shape.rollups, type, shape)[0]
    if (!opt) return null
    return startOn(type, shape, opt)
  }
  return defaultGoal(type, shape) || { type }
}

// A measured goal's stepper (D-24): its unit's step and places, the figure
// trimmed ("20 km", not "20.00 km"); null for a free-text one. Metrics'
// targets (MetricsEditor.jsx) read a measured or speed amount the same way.
export function measuredStepper(ctx) {
  if (!ctx.measured) return null
  return { step: ctx.step, decimals: ctx.decimals, format: (v) => formatNumberIn(v, ctx.unit, { trim: true, places: ctx.decimals }) }
}

// The most hours a workout's moving-time goal takes (a month's or an all-time
// total runs past a week's 168).
const MOVING_HOURS = 999

// A workout's moving-time target (D-28): hours and minutes, as a time
// tracker's is, over the form's figure, which is whole seconds.
function MovingAmount({ gf, label }) {
  const { form, set } = gf
  const secs = Math.max(0, Math.floor(Number(form.targetValue) || 0))
  const h = Math.floor(secs / 3600)
  const m = Math.floor((secs % 3600) / 60)
  const put = (hours, minutes) => set({ targetValue: String(hmsToSeconds({ hours, minutes })) })
  return (
    <div className={s.stepperPair}>
      <div>
        <span className={s.miniLabel}>Hours</span>
        <Stepper label={`${label}, hours`} value={h} min={0} max={MOVING_HOURS} unit="h" lessLabel="1 hour less" moreLabel="1 hour more" onChange={(v) => put(v, m)} />
      </div>
      <div>
        <span className={s.miniLabel}>Minutes</span>
        <Stepper label={`${label}, minutes`} value={m} min={0} max={55} step={5} unit="m" lessLabel="5 minutes less" moreLabel="5 minutes more" onChange={(v) => put(h, v)} />
      </div>
    </div>
  )
}

function Amount({ gf, ctx, label, moving = false }) {
  const { form, set, isCount, isTime } = gf
  if (moving && !isTime) return <MovingAmount gf={gf} label={label} />
  if (isTime) {
    // A reach's hours run to its period's (in all, many); a limit's to its
    // Each's (a day, a week, a month).
    const most =
      ctx.type === 'reach'
        ? TIME_HOURS[form.aggregation === 'sum' ? form.sumPeriod || 'all' : 'week'] || 168
        : TIME_HOURS[{ daily: 'day', weekly: 'week', monthly: 'month' }[form.frequency]] || 168
    return (
      <div className={s.stepperPair}>
        <div>
          <span className={s.miniLabel}>Hours</span>
          <Stepper label={`${label}, hours`} value={Number(form.targetHours) || 0} min={0} max={most} unit="h" lessLabel="1 hour less" moreLabel="1 hour more" onChange={(v) => set({ targetHours: String(v) })} />
        </div>
        <div>
          <span className={s.miniLabel}>Minutes</span>
          <Stepper label={`${label}, minutes`} value={Number(form.targetMinutes) || 0} min={0} max={55} step={5} unit="m" lessLabel="5 minutes less" moreLabel="5 minutes more" onChange={(v) => set({ targetMinutes: String(v) })} />
        </div>
      </div>
    )
  }
  const unitOf = (n) => goalUnit(ctx, n, { isCount }) || undefined
  const m = !isCount && measuredStepper(ctx)
  const step = m ? m.step : isCount || !ctx.scale ? 1 : ctx.bounds ? 0.5 : 0.5
  const value = Number(form.targetValue) || 0
  return (
    <div className={s.stepperRow}>
      <Stepper
        label={label}
        value={value}
        step={step}
        decimals={m ? m.decimals : undefined}
        min={ctx.bounds ? ctx.bounds.min : step}
        max={ctx.bounds ? ctx.bounds.max : undefined}
        unit={unitOf(value)}
        format={m ? m.format : fmt}
        {...nudges(step, unitOf())}
        onChange={(v) => set({ targetValue: String(v) })}
      />
    </div>
  )
}

// A checkpoint's stepper: the goal amount's own (its unit, step and places;
// a time tracker's in hours), its target in the stepper's figures, and a
// figure with its unit for the marks ("Make it less than 24 books.").
function planLook(gf, ctx) {
  if (gf.isTime) {
    const target = (Number(gf.form.targetHours) || 0) + (Number(gf.form.targetMinutes) || 0) / 60
    const look = { step: 1, format: fmt, unitOf: () => 'h', min: 0, max: TIME_HOURS.all, down: false, target, lessLabel: '1 hour less', moreLabel: '1 hour more' }
    return { look, figure: (v) => formatDurationPadded(Math.round(Number(v) * 3600)) }
  }
  const unitOf = (n) => goalUnit(ctx, n, gf) || undefined
  const m = !gf.isCount && measuredStepper(ctx)
  const step = m ? m.step : gf.isCount || !ctx.scale ? 1 : 0.5
  const format = m ? m.format : fmt
  const target = Number(gf.form.targetValue) || 0
  const look = { step, decimals: m ? m.decimals : undefined, format, unitOf, min: 0, max: ctx.bounds ? ctx.bounds.max : undefined, down: !gf.isCount && gf.form.direction === 'decrease', target, ...nudges(step, unitOf()) }
  return { look, figure: (v) => [format(v), unitOf(v)].filter(Boolean).join(' ') }
}

// Where the goal stands now, in the form's own figures (a measured one in
// its owner's unit, a time tracker's in hours), for a new checkpoint to
// start from; null without entries or a reading.
function currentFigure(goal, shape, ctx, entries) {
  if (!goal || goal.type !== 'reach' || !Array.isArray(entries) || !entries.length) return null
  const st = deriveGoalStatus({ substrate: shape.substrate, value: { ...shape, goal } }, entries)
  if (!st || st.indeterminate || st.current == null || !Number.isFinite(Number(st.current))) return null
  const real = Number(st.current)
  if (ctx.substrate === 'time') return real / 3600
  if (ctx.measured) return recordToDisplay(ctx.spec, real, { ...ctx.figure, owner: true })
  return real
}

function GoalParams({ type, goal, onChange, onNormalize, shape, entries, addCheckpoint }) {
  const binding = shape.substrate === 'dataset' && type !== 'streak' ? resolveBinding(goal, shape.fields, shape.rollups, shape) : null
  const ctx = goalContext({ type, substrate: shape.substrate, inputMethod: shape.inputMethod, scale: shape.scale, unit: shape.unit, rating: shape.rating, binding, spec: shape })
  // The form emits the goal it read as soon as it mounts: a stored goal in
  // the form's own words (a default scope, an explicit direction). That first
  // emit is not an edit, so settings can take it as the baseline.
  const first = useRef(true)
  const emit = useCallback(
    (g) => {
      if (first.current) {
        first.current = false
        ;(onNormalize || onChange)(g)
      } else onChange(g)
    },
    [onChange, onNormalize],
  )
  const gf = useGoalForm(ctx, goal, emit)
  const { form, set } = gf
  const freqId = useId()
  const bindOpts = ctx.needsBinding ? bindingOptions(shape.fields, shape.rollups, type, shape) : []
  // A workout's goal on its moving time reads as a time (D-28).
  const moving = binding?.basis === 'field' && onMoving(shape, binding.key)
  // Where the goal stands, for a new checkpoint to start from (D-30).
  const current = useMemo(() => (type === 'reach' ? currentFigure(goal, shape, ctx, entries) : null), [type, goal, shape, ctx.measured, ctx.unit, entries]) // eslint-disable-line react-hooks/exhaustive-deps

  // A goal bound to a column or a total that is gone shows "Choose", so
  // picking any option (the first included) rebinds it.
  const bound = bindOpts.some((o) => o.id === bindingId(binding))
  // "Goal on", not "Measures": Measures is the column's own select, what it
  // measures (D-24), and both can say "Weight" on one page.
  const bind = ctx.needsBinding && bindOpts.length > 0 && (
    <Select
      label="Goal on"
      lead="Goal on"
      look="outline"
      value={bound ? bindingId(binding) : ''}
      options={[...(bound ? [] : [{ value: '', label: 'Choose one', disabled: true }]), ...bindOpts.map((o) => ({ value: o.id, label: o.label }))]}
      onChange={(id) => {
        const o = bindOpts.find((x) => x.id === id)
        if (!o) return
        // A goal moved to a column read another way (another unit or
        // places, a count to a figure, a distance to a time) starts that
        // column's own goal, never the old figures read in the new column.
        if (readsAs(shape, binding) !== readsAs(shape, o)) onChange(startOn(type, shape, o))
        else onChange({ ...(goal || { type }), type, basis: o.basis, key: o.key || undefined })
      }}
    />
  )

  if (type === 'streak') {
    return (
      <div className={s.params}>
        <div className={s.stepperRow}>
          <Stepper
            label="How many times"
            value={Math.max(1, Number(form.timesPerPeriod) || 1)}
            min={1}
            max={99}
            unit={Number(form.timesPerPeriod) > 1 ? 'times' : 'time'}
            lessLabel="1 time fewer"
            moreLabel="1 time more"
            onChange={(v) => set({ timesPerPeriod: String(v) })}
          />
        </div>
        <Segmented kind="radio" label="Every" surface="sunken" value={form.frequency} items={FREQ_ITEMS} onChange={(frequency) => set({ frequency })} />
      </div>
    )
  }

  if (type === 'reach') {
    const aggs = AGG_ORDER.filter((a) => gf.aggs.includes(a))
    const agg = form.aggregation || gf.defaultAgg
    return (
      <div className={s.params}>
        {bind}
        <Amount gf={gf} ctx={ctx} label="The amount to reach" moving={moving} />
        {!gf.isCount && agg === 'sum' && (
          <Segmented kind="radio" label="Over" surface="sunken" value={form.sumPeriod || 'all'} items={SUM_PERIODS} onChange={(sumPeriod) => set({ sumPeriod })} />
        )}
        {!gf.isCount && agg === 'mean' && (
          <Segmented kind="radio" label="Averaged over" surface="sunken" value={form.period === 'month' || form.period === 'all' ? form.period : 'week'} items={MEAN_PERIODS} onChange={(period) => set({ period })} />
        )}
        {!gf.isCount && aggs.length > 1 && (
          <Segmented kind="radio" label="Counting" surface="sunken" value={agg} items={aggs.map((a) => ({ value: a, label: AGG_WORDS[a] }))} onChange={(aggregation) => set({ aggregation })} />
        )}
        {gf.pace && !moving && <p className={s.note}>{gf.pace}</p>}
        {formBuilds(form, ctx) && <GoalPlanFields gf={gf} ctx={ctx} {...planLook(gf, ctx)} current={current} addOnOpen={addCheckpoint} />}
      </div>
    )
  }

  if (type === 'range' && moving) {
    // A moving-time range in minutes ("30 to 60 min"), stored in seconds.
    const mins = (v) => Math.max(0, Math.round((Number(v) || 0) / 60))
    const lo = mins(form.min)
    const hi = mins(form.max)
    const look = { step: 5, unit: 'min', format: fmt, ...nudges(5, 'min') }
    return (
      <div className={s.params}>
        {bind}
        <div className={s.stepperPair}>
          <div>
            <span className={s.miniLabel}>From</span>
            <Stepper label="The lowest" value={lo} min={0} max={MOVING_HOURS * 60} {...look} onChange={(v) => set({ min: String(v * 60), max: String(Math.max(v * 60, Number(form.max) || 0)) })} />
          </div>
          <div>
            <span className={s.miniLabel}>To</span>
            <Stepper label="The highest" value={hi} min={lo} max={MOVING_HOURS * 60} {...look} onChange={(v) => set({ max: String(v * 60) })} />
          </div>
        </div>
      </div>
    )
  }

  if (type === 'range') {
    const m = measuredStepper(ctx)
    const step = m ? m.step : ctx.scale ? 0.5 : 1
    const look = m ? { decimals: m.decimals, format: m.format } : { format: fmt }
    return (
      <div className={s.params}>
        {bind}
        <div className={s.stepperPair}>
          <div>
            <span className={s.miniLabel}>From</span>
            <Stepper label="The lowest" value={Number(form.min) || 0} step={step} {...look} min={ctx.bounds ? ctx.bounds.min : 0} max={ctx.bounds ? ctx.bounds.max : undefined} unit={goalUnit(ctx, form.min) || undefined} {...nudges(step, ctx.unit)} onChange={(v) => set({ min: String(v), max: String(Math.max(v, Number(form.max) || 0)) })} />
          </div>
          <div>
            <span className={s.miniLabel}>To</span>
            <Stepper label="The highest" value={Number(form.max) || 0} step={step} {...look} min={Number(form.min) || 0} max={ctx.bounds ? ctx.bounds.max : undefined} unit={goalUnit(ctx, form.max) || undefined} {...nudges(step, ctx.unit)} onChange={(v) => set({ max: String(v) })} />
          </div>
        </div>
      </div>
    )
  }

  // limit
  return (
    <div className={s.params}>
      {bind}
      <Amount gf={gf} ctx={ctx} label="The most" moving={moving} />
      <div className={s.group}>
        <FieldLabel id={freqId}>Each</FieldLabel>
        <Segmented kind="radio" labelledBy={freqId} surface="sunken" value={form.frequency} items={FREQ_ITEMS} onChange={(frequency) => set({ frequency })} />
      </div>
    </div>
  )
}

/**
 * @param {{ draft: object, goal: object|null, onChange: (goal: object|null) => void,
 *   onNormalize?: (goal: object) => void, legend?: string, hideLegend?: boolean,
 *   entries?: Array, createdAt?: string, addCheckpoint?: (() => void)|null }} props
 *   onNormalize gets the goal the form first reads back (not an edit);
 *   without it that goes to onChange. `entries` the tracker's own (a new
 *   checkpoint starts from where the goal stands), `createdAt` its own;
 *   `addCheckpoint`, when
 *   given, adds one as it opens (the tracker page's Add a checkpoint) and
 *   is called once it has, so the request is used once.
 */
export default function GoalFields({ draft, goal, onChange, onNormalize, legend = 'Goal', hideLegend = true, entries = null, createdAt, addCheckpoint = null }) {
  const shape = useMemo(() => shapeOf(draft), [draft])
  const kinds = goalKindsFor(shape.substrate, shape.inputMethod)
  if (!kinds.length) return <p className={s.note}>A project's goal is to finish its steps, so it needs no other.</p>
  const type = goal?.type || 'none'
  const canBind = (k) => shape.substrate !== 'dataset' || k === 'none' || k === 'streak' || bindingOptions(shape.fields, shape.rollups, k, shape).length > 0
  return (
    <ChoiceGroup
      legend={legend}
      hideLegend={hideLegend}
      value={type}
      onChange={(k) => {
        if (k === type) return
        onChange(startGoal(k, shape))
      }}
    >
      {kinds.map((k) => {
        const words = GOAL_KIND_WORDS[k]
        const chosen = k === type
        const disabled = !canBind(k)
        return (
          <ChoiceCard
            key={k}
            value={k}
            title={words.long}
            description={chosen && k !== 'none' ? goalLineFor(goal, { ...shape, createdAt }) || words.blurb : disabled ? 'Add a number column to measure' : words.blurb}
            disabled={disabled}
          >
            {chosen && k !== 'none' ? <GoalParams key={k} type={k} goal={goal} onChange={onChange} onNormalize={onNormalize} shape={shape} entries={entries} addCheckpoint={k === 'reach' ? addCheckpoint : null} /> : null}
          </ChoiceCard>
        )
      })}
    </ChoiceGroup>
  )
}

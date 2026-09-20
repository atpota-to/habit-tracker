import { useEffect, useMemo, useState } from 'react'
import Words from './mt/Words.jsx'
import Scrub from './mt/Scrub.jsx'
import { Field, NumberInput, TextInput } from './mt/Field.jsx'
import { toStored, fromStored, formatStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { hmsToSeconds } from '../utils/duration.js'
import { hoursSpaced } from '../utils/timeline.js'
import { PERIOD_LABEL } from '../utils/metrics.js'
import { REACH_AGG_FOR_INPUT } from '../constants/kinds.js'

/**
 * The parameters of one goal kind, as rows of words and figures.
 *
 * Controlled: it emits a COMPLETE `#goal` object through `onChange` on every
 * edit, and re-initialises (emitting again) when the type, the dataset binding
 * or the scale changes — never when `goal` changes, which would clobber an
 * edit in progress with the parent's echo of it.
 *
 * Numbers are edited as REAL values and converted to scaled integers at the
 * BOUND scale only on emit (`utils/scale.js`); a time target is whole seconds.
 *
 * MULTITRACK: every choice is a row of WORDS (§C.5) — there is no segmented
 * control, no select, no stepper. The target is a `Scrub`: drag along the row
 * or tap it and type (Settings-Goal.dc.html). In the wizard's `rows` layout
 * the same target is a typed figure with its unit (New-3-Goal.dc.html), which
 * is what that board draws inside the chosen option.
 *
 * @param {'streak'|'reach'|'range'|'limit'} type
 * @param {string} substrate @param {string} inputMethod
 * @param {number} scale @param {string} unit
 * @param {{min,max}|null} bounds   a rating's range, which clamps the figures
 * @param {string} [basis] @param {string} [bindKey]   the dataset binding
 * @param {object|null} goal @param {Function} onChange
 * @param {'words'|'rows'} [layout='words']
 * @param {object|string} [tape]    the track's label, which tints the scrub fill
 */
const FREQ_OPTS = [
  { id: 'daily', label: 'Day' },
  { id: 'weekly', label: 'Week' },
  { id: 'monthly', label: 'Month' },
  { id: 'yearly', label: 'Year' },
]
const AGG_LABEL = { latest: 'Latest', sum: 'Sum', mean: 'Average' }
// "Average over" for a mean goal; "Every" for a sum one. `all` is the absence
// of a period — a running total over the whole history, which is what a sum
// goal written before periods existed means.
const MEAN_PERIODS = [
  { id: 'day', label: 'Day' },
  { id: 'week', label: 'Week' },
  { id: 'month', label: 'Month' },
  { id: 'rolling', label: 'Rolling' },
]
const SUM_PERIODS = [
  { id: 'all', label: 'All time' },
  { id: 'day', label: 'Day' },
  { id: 'week', label: 'Week' },
  { id: 'month', label: 'Month' },
]
const DIRECTIONS = [
  { id: 'increase', label: 'Up' },
  { id: 'decrease', label: 'Down' },
]
const SCOPES = [
  { id: 'current', label: 'This one' },
  { id: 'overall', label: 'All time' },
]
const PER_DAY = { day: 1, week: 7, month: 30.4, year: 365 }

// The deadline is typed, not picked (§J bans picker wheels and an icon doing
// a word's job), so the parser is the guard: anything that is not a real
// year-month-day is simply no deadline.
const dateToIso = (d) => {
  const s = String(d || '').trim()
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return undefined
  const t = new Date(`${s}T00:00:00`)
  return Number.isNaN(t.getTime()) ? undefined : t.toISOString()
}
const isoToDate = (iso) => {
  if (!iso) return ''
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return ''
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
const numStr = (scaled, scale) => (scaled == null || scaled === '' ? '' : String(fromStored(Number(scaled), scale)))

function reachAggFor(substrate, inputMethod) {
  if (substrate === 'number') return REACH_AGG_FOR_INPUT[`number:${inputMethod}`] || ['latest', 'sum', 'mean']
  return REACH_AGG_FOR_INPUT[substrate] || ['latest']
}

/** A typed figure with its unit beside it, inside a real <label>. */
function NumRow({ k, unit, note, value, onChange, label, placeholder }) {
  return (
    <Field k={k} note={note}>
      <span className="mt-flex mt-gap-2 mt-center mt-grow">
        <NumberInput value={value} onChange={onChange} label={label} placeholder={placeholder} />
        {unit ? <span className="mt-s mt-dim mt-nowrap">{unit}</span> : null}
      </span>
    </Field>
  )
}

/** Hours and minutes side by side — a duration is genuinely two figures. */
function DurationRow({ k, hours, minutes, onChange }) {
  const secs = hmsToSeconds({ hours, minutes })
  return (
    <Field k={k} as="div" note={secs > 0 ? `That is ${hoursSpaced(secs)}.` : 'Set hours, minutes, or both.'}>
      <span className="mt-flex mt-gap-3">
        <NumberInput value={hours} onChange={(v) => onChange({ targetHours: v })} label="Hours" placeholder="0 h" />
        <NumberInput
          value={minutes}
          onChange={(v) => onChange({ targetMinutes: v })}
          label="Minutes"
          placeholder="0 min"
        />
      </span>
    </Field>
  )
}

export default function GoalParamsForm({
  type,
  substrate,
  inputMethod,
  scale = 0,
  unit = '',
  bounds = null,
  basis,
  bindKey,
  goal,
  onChange,
  layout = 'words',
  tape,
}) {
  // list + game reach goals count entries per period (no per-entry value).
  const isCount = basis === 'count' || substrate === 'list' || substrate === 'game'
  // Time goals evaluate on summed SECONDS per local day (scale 0).
  const isTime = substrate === 'time'
  const aggs = reachAggFor(substrate, inputMethod)
  // A bounded input (a rating) makes "Average" the meaningful reach default.
  const defaultAgg = bounds && aggs.includes('mean') ? 'mean' : aggs[0] || 'latest'
  const sig = `${type}|${basis || ''}|${bindKey || ''}|${scale}`

  const [form, setForm] = useState(() => initForm(goal, type, scale, bounds, defaultAgg, isTime))

  const build = (f) => {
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
        g.aggregation = f.aggregation || defaultAgg
        g.direction = f.direction || 'increase'
        g.targetValue = isTime
          ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes })
          : toStored(Number(f.targetValue) || 0, scale)
        if (!isTime && String(f.startValue).trim() !== '') g.startValue = toStored(Number(f.startValue) || 0, scale)
        if (g.aggregation === 'mean') {
          g.scope = f.scope || 'current'
          g.period = f.period || 'week'
          if (g.period === 'rolling') g.rollingWindowDays = Math.max(1, Math.floor(Number(f.rollingWindowDays) || 7))
        } else if (g.aggregation === 'sum' && f.sumPeriod && f.sumPeriod !== 'all') {
          // A sum goal honours period/scope too (utils/goals.js reads `scope`
          // for every aggregation but `latest`), so "every week" finally means
          // this week rather than the whole history. `all` leaves both off,
          // which is what a goal written before this read as.
          g.period = f.sumPeriod
          g.scope = 'current'
        }
      }
      const deadline = dateToIso(f.deadline)
      if (deadline) g.deadline = deadline
      return g
    }
    if (type === 'range') {
      return {
        type: 'range',
        ...bind,
        min: toStored(Number(f.min) || 0, scale),
        max: toStored(Number(f.max) || 0, scale),
      }
    }
    if (type === 'limit') {
      return {
        type: 'limit',
        ...bind,
        targetValue: isTime
          ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes })
          : toStored(Number(f.targetValue) || 0, scale),
        direction: 'decrease',
        cadence: { frequency: f.frequency || 'daily' },
      }
    }
    return { type }
  }

  // Re-initialise when the type or the binding changes (a different scale means
  // the stored integers mean something else) and emit a complete goal at once,
  // so picking a kind yields a fully-formed object without touching a param.
  useEffect(() => {
    const f = initForm(goal, type, scale, bounds, defaultAgg, isTime)
    setForm(f)
    onChange(build(f))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sig])

  const set = (partial) => {
    const nf = { ...form, ...partial }
    setForm(nf)
    onChange(build(nf))
  }

  // The scrub's span is fixed when the form loads: recomputing it from the
  // live value would move the scale under the finger mid-drag.
  const span = useMemo(() => {
    const cur = isCount ? Math.floor(Number(form.targetValue) || 0) : toStored(Number(form.targetValue) || 0, scale)
    if (bounds) return { min: toStored(bounds.min, scale), max: toStored(bounds.max, scale) }
    const ten = isCount ? 100 : toStored(10, scale)
    return { min: 0, max: Math.max(cur > 0 ? cur * 2 : ten, isCount ? 10 : toStored(1, scale)) }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sig])

  const sc = isCount ? 0 : scale
  const fmtReal = (stored) => formatStored(stored, sc)
  const parseReal = (s) => {
    const n = Number(String(s).replace(/[^0-9.+-]/g, ''))
    return Number.isFinite(n) ? toStored(n, sc) : null
  }
  const storedTarget = isCount
    ? Math.floor(Number(form.targetValue) || 0)
    : toStored(Number(form.targetValue) || 0, scale)

  /** The target: drag-or-type in Settings, a typed figure in the wizard. */
  const targetControl = (k, ariaLabel) =>
    layout === 'rows' ? (
      <NumRow
        k={k}
        unit={unit}
        value={form.targetValue}
        onChange={(v) => set({ targetValue: v })}
        label={ariaLabel}
        placeholder={bounds ? `${bounds.min} to ${bounds.max}` : '0'}
      />
    ) : (
      <Field k={k} as="div">
        <Scrub
          value={storedTarget}
          min={span.min}
          max={span.max}
          step={1}
          unit={unit || undefined}
          tape={tape}
          fine
          format={fmtReal}
          parse={parseReal}
          ariaLabel={ariaLabel}
          onChange={(v) => setForm((f) => ({ ...f, targetValue: String(fromStored(v, sc)) }))}
          onCommit={(v) => set({ targetValue: String(fromStored(v, sc)) })}
        />
      </Field>
    )

  if (type === 'streak') {
    return (
      <>
        <Field k="Every" as="div">
          <Words value={form.frequency} onChange={(v) => set({ frequency: v })} options={FREQ_OPTS} ariaLabel="Every" />
        </Field>
        <NumRow
          k="Times"
          unit={`a ${PERIOD_LABEL[form.frequency]}`}
          value={form.timesPerPeriod}
          onChange={(v) => set({ timesPerPeriod: v })}
          label={`Times a ${PERIOD_LABEL[form.frequency]}`}
          placeholder="1"
        />
        <NumRow
          k="Forgiving rate"
          unit="%"
          note="A rate lets you miss some periods and keep the streak — 80 keeps it while you hit four days in five."
          value={form.rate}
          onChange={(v) => set({ rate: v })}
          label="Forgiving rate, percent"
          placeholder="off"
        />
      </>
    )
  }

  if (type === 'reach') {
    const agg = form.aggregation || defaultAgg
    const perDay =
      agg === 'sum' && form.sumPeriod && form.sumPeriod !== 'all' && !isTime && !isCount
        ? Number(form.targetValue) / (PER_DAY[form.sumPeriod] || 1)
        : null
    return (
      <>
        {isCount ? (
          <NumRow
            k="Reach"
            unit="entries"
            note="Counts what you log — a cumulative total."
            value={form.targetValue}
            onChange={(v) => set({ targetValue: v })}
            label="Reach a count of"
            placeholder="100"
          />
        ) : (
          <>
            {aggs.length > 1 ? (
              <Field k="Count" as="div">
                <Words
                  value={agg}
                  onChange={(v) => set({ aggregation: v })}
                  options={aggs.map((a) => ({ id: a, label: AGG_LABEL[a] || a }))}
                  ariaLabel="How entries combine"
                />
              </Field>
            ) : null}
            {isTime ? (
              <DurationRow k="Target" hours={form.targetHours} minutes={form.targetMinutes} onChange={set} />
            ) : (
              targetControl('Target', unit ? `Target in ${unit}` : 'Target')
            )}
            <Field k="Direction" as="div">
              <Words
                value={form.direction}
                onChange={(v) => set({ direction: v })}
                options={DIRECTIONS}
                ariaLabel="Direction"
              />
            </Field>
            {agg === 'mean' ? (
              <>
                <Field k="Average over" as="div">
                  <Words
                    value={form.period}
                    onChange={(v) => set({ period: v })}
                    options={MEAN_PERIODS}
                    ariaLabel="Average over"
                  />
                </Field>
                {form.period === 'rolling' ? (
                  <NumRow
                    k="Window"
                    unit="days"
                    value={form.rollingWindowDays}
                    onChange={(v) => set({ rollingWindowDays: v })}
                    label="Rolling window in days"
                    placeholder="7"
                  />
                ) : null}
                <Field k="Read" as="div">
                  <Words value={form.scope} onChange={(v) => set({ scope: v })} options={SCOPES} ariaLabel="Read" />
                </Field>
              </>
            ) : null}
            {agg === 'sum' ? (
              <Field
                k="Every"
                as="div"
                note={
                  form.sumPeriod === 'all'
                    ? 'All time adds up every entry ever logged.'
                    : `The total starts again each ${form.sumPeriod}.`
                }
              >
                <Words
                  value={form.sumPeriod}
                  onChange={(v) => set({ sumPeriod: v })}
                  options={SUM_PERIODS}
                  ariaLabel="Every"
                />
              </Field>
            ) : null}
            {agg !== 'mean' && !isTime ? (
              <NumRow
                k="Start from"
                unit={unit}
                note="Optional — where you are starting from."
                value={form.startValue}
                onChange={(v) => set({ startValue: v })}
                label={unit ? `Start value in ${unit}` : 'Start value'}
                placeholder="0"
              />
            ) : null}
          </>
        )}
        <Field
          k="Deadline"
          k2="year-month-day"
          note="Optional. A date the goal is read against — type it as 2026-10-31."
        >
          <TextInput
            value={form.deadline}
            onChange={(v) => set({ deadline: v })}
            label="Deadline, as year-month-day"
            placeholder="2026-10-31"
            inputMode="numeric"
            maxLength={10}
          />
        </Field>
        {/* The wizard (rows) says the pace here, inside the chosen option
            (New-3-Goal.dc.html). In Settings the editor's own "Reads as …"
            sentence carries it (Settings-Goal.dc.html), so it is not said
            twice on one screen. */}
        {layout === 'rows' && perDay != null && Number.isFinite(perDay) && perDay > 0 ? (
          <p className="mt-copy mt-dim mt-mt-2">
            That is {formatNum(Math.round(perDay * 10) / 10)}
            {unit ? ` ${unit}` : ''} a day on the pace line.
          </p>
        ) : null}
      </>
    )
  }

  if (type === 'range') {
    return (
      <>
        <NumRow
          k="At least"
          unit={unit}
          value={form.min}
          onChange={(v) => set({ min: v })}
          label={unit ? `At least, in ${unit}` : 'At least'}
          placeholder={bounds ? String(bounds.min) : '0'}
        />
        <NumRow
          k="At most"
          unit={unit}
          note="A day inside both bounds counts as kept."
          value={form.max}
          onChange={(v) => set({ max: v })}
          label={unit ? `At most, in ${unit}` : 'At most'}
          placeholder={bounds ? String(bounds.max) : '0'}
        />
      </>
    )
  }

  if (type === 'limit') {
    return (
      <>
        {isTime ? (
          <DurationRow k="Cap" hours={form.targetHours} minutes={form.targetMinutes} onChange={set} />
        ) : (
          targetControl('Cap', unit ? `Cap in ${unit}` : 'Cap')
        )}
        <Field
          k="Per"
          as="div"
          note={`Stay at or under the cap each ${PERIOD_LABEL[form.frequency]}. A cap of 0 reads as “days since”.`}
        >
          <Words value={form.frequency} onChange={(v) => set({ frequency: v })} options={FREQ_OPTS} ariaLabel="Per" />
        </Field>
      </>
    )
  }

  return null
}

function initForm(goal, type, scale, bounds = null, defaultAgg = undefined, isTime = false) {
  const g = goal && goal.type === type ? goal : {}
  const cadence = g.cadence || {}
  // For a bounded (rating) input, seed a reach target at the top of the scale
  // so a fresh pick lands in range instead of at 0, which is out of it.
  const reachDefault = bounds && type === 'reach' ? String(bounds.max) : ''
  const secs = isTime && g.targetValue != null ? Math.max(0, Math.floor(Number(g.targetValue)) || 0) : null
  return {
    targetHours: secs != null ? String(Math.floor(secs / 3600)) : '',
    targetMinutes: secs != null ? String(Math.floor((secs % 3600) / 60)) : '',
    frequency: cadence.frequency || 'daily',
    timesPerPeriod: cadence.timesPerPeriod ? String(cadence.timesPerPeriod) : '1',
    rate: cadence.rate ? String(cadence.rate) : '',
    aggregation: g.aggregation || defaultAgg,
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
    // A sum goal with no period stored means "all time" — keep it that way so
    // opening the editor never silently re-reads an existing goal.
    sumPeriod: g.aggregation === 'sum' && g.period ? g.period : 'all',
    rollingWindowDays: g.rollingWindowDays ? String(g.rollingWindowDays) : '7',
  }
}

import { useEffect, useState } from 'react'
import Segmented from './Segmented.jsx'
import Field, { TextField } from './grain/Field.jsx'
import { toStored, fromStored } from '../utils/scale.js'
import { hmsToSeconds, formatDuration } from '../utils/duration.js'
import { PERIOD_LABEL } from '../utils/metrics.js'
import { REACH_AGG_FOR_INPUT } from '../constants/kinds.js'

// Per-type goal parameter editor. Controlled: emits a fully-built #goal object via
// `onChange` on every edit. Numeric fields are edited as REAL strings and converted
// to scaled ints at the BOUND scale (the tracker's scale, or a dataset field's
// scale via GoalFieldBinding) only on emit — so changing the binding never corrupts
// an in-progress number. Reach aggregation is constrained by REACH_AGG_FOR_INPUT;
// the limit branch exposes a cadence period (R13). `basis`/`key` (dataset binding)
// pass straight through into the emitted goal.
// Compact single-letter labels (D/W/M/Y) — the four full words overflow a narrow
// segmented control; the full word rides title/aria via Segmented.
const FREQ_OPTS = [
  { value: 'daily', label: 'Daily', short: 'D' },
  { value: 'weekly', label: 'Weekly', short: 'W' },
  { value: 'monthly', label: 'Monthly', short: 'M' },
  { value: 'yearly', label: 'Yearly', short: 'Y' },
]
const AGG_LABEL = { latest: 'Latest', sum: 'Total', mean: 'Average' }
const SCOPE_PERIOD = [
  { value: 'day', label: 'Day', short: 'D' },
  { value: 'week', label: 'Week', short: 'W' },
  { value: 'month', label: 'Month', short: 'M' },
  { value: 'rolling', label: 'Rolling', short: 'R' },
]

const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)
const isoToDate = (iso) => {
  if (!iso) return ''
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return ''
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
const numStr = (scaled, scale) => (scaled == null || scaled === '' ? '' : String(fromStored(Number(scaled), scale)))

function reachAggFor(substrate, inputMethod) {
  if (substrate === 'number') return REACH_AGG_FOR_INPUT[`number:${inputMethod}`] || ['latest', 'sum', 'mean']
  // time/list/dataset key by bare substrate — time resolves to ['sum', 'mean'].
  return REACH_AGG_FOR_INPUT[substrate] || ['latest']
}

// Hours + minutes for a TIME goal target (whole seconds under the hood, scale 0)
// with a live readout. The total is DERIVED, so it is the one value here that
// reads in the accent.
function DurationFields({ hours, minutes, onChange }) {
  const secs = hmsToSeconds({ hours, minutes })
  return (
    <>
      <div className="g-cols">
        <TextField label="Hours" type="number" inputMode="numeric" min="0" placeholder="0" value={hours} onChange={(v) => onChange({ targetHours: v })} />
        <TextField label="Minutes" type="number" inputMode="numeric" min="0" placeholder="0" value={minutes} onChange={(v) => onChange({ targetMinutes: v })} />
      </div>
      <div className="g-u g-u--top">
        <div className="g-row">
          <span className="g-k">
            <b>That’s</b>
          </span>
          <span className={secs > 0 ? 'g-v g-v--ac' : 'g-v g-v--q'}>{secs > 0 ? formatDuration(secs) : '—'}</span>
        </div>
      </div>
    </>
  )
}

export default function GoalParamsForm({ type, substrate, inputMethod, scale = 0, unit = '', bounds = null, basis, bindKey, goal, onChange }) {
  // list + game reach goals count entries/matches per period (no per-entry value).
  const isCount = basis === 'count' || substrate === 'list' || substrate === 'game'
  // Time goals evaluate on summed SECONDS per local day (scale 0): reach/limit
  // targets are edited as hours + minutes and stored as whole seconds.
  const isTime = substrate === 'time'
  const aggs = reachAggFor(substrate, inputMethod)
  // A bounded input (a rating scale) makes "Average" the meaningful reach default —
  // e.g. "average mood ≥ 4" — rather than "latest reading".
  const defaultAgg = bounds && aggs.includes('mean') ? 'mean' : aggs[0] || 'latest'
  const sig = `${type}|${basis || ''}|${bindKey || ''}|${scale}`

  const [form, setForm] = useState(() => initForm(goal, type, scale, bounds, defaultAgg, isTime))
  // Reinitialize when the type or binding changes (a different scale/basis means the
  // stored ints mean something else). Deliberately NOT keyed on `goal` — that would
  // clobber in-progress edits when the parent re-emits our own output.
  useEffect(() => {
    const f = initForm(goal, type, scale, bounds, defaultAgg, isTime)
    setForm(f)
    // Emit a complete goal for the new type/binding immediately, so selecting a
    // goal type (or a dataset field) yields a fully-formed object without waiting
    // for the user to touch a param. Keyed on `sig` only → no feedback loop.
    onChange(build(f))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sig])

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
        }
      }
      if (f.deadline) g.deadline = dateToIso(f.deadline)
      return g
    }
    if (type === 'range') {
      return { type: 'range', ...bind, min: toStored(Number(f.min) || 0, scale), max: toStored(Number(f.max) || 0, scale) }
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

  const set = (partial) => {
    const nf = { ...form, ...partial }
    setForm(nf)
    onChange(build(nf))
  }

  const unitSuffix = unit ? ` (${unit})` : ''
  // A rating scale bounds the numeric goal inputs (integer steps within [min,max]).
  const boundAttrs = bounds ? { min: bounds.min, max: bounds.max, step: 1 } : {}

  if (type === 'streak') {
    return (
      <>
        <Field label="How often">
          <Segmented value={form.frequency} onChange={(v) => set({ frequency: v })} options={FREQ_OPTS} ariaLabel="How often" />
        </Field>
        <div className="g-cols g-mt-4">
          <TextField
            label={`Times per ${PERIOD_LABEL[form.frequency]}`}
            type="number"
            inputMode="numeric"
            min="1"
            step="1"
            value={form.timesPerPeriod}
            onChange={(v) => set({ timesPerPeriod: v })}
          />
          <TextField
            label="Forgiving rate %"
            type="number"
            inputMode="numeric"
            min="0"
            max="100"
            step="1"
            value={form.rate}
            onChange={(v) => set({ rate: v })}
            placeholder="off"
          />
        </div>
        <p className="g-field-hint">A rate lets you miss some periods and still keep the streak (e.g. hit 80% of days).</p>
      </>
    )
  }

  if (type === 'reach') {
    return (
      <>
        {isCount ? (
          <TextField
            label="Reach a count of"
            type="number"
            inputMode="numeric"
            min="0"
            step="1"
            value={form.targetValue}
            onChange={(v) => set({ targetValue: v })}
            placeholder="e.g. 100"
            hint="Counts items logged (a cumulative total)."
          />
        ) : (
          <>
            {aggs.length > 1 && (
              <Field label="How entries combine">
                <Segmented
                  value={form.aggregation || aggs[0]}
                  onChange={(v) => set({ aggregation: v })}
                  options={aggs.map((a) => ({ value: a, label: AGG_LABEL[a] || a }))}
                  ariaLabel="How entries combine"
                />
              </Field>
            )}
            {isTime ? (
              <>
                <Field label="Target time" className="g-mt-4">
                  <DurationFields hours={form.targetHours} minutes={form.targetMinutes} onChange={set} />
                </Field>
                <Field label="Direction" className="g-mt-4">
                  <Segmented
                    value={form.direction}
                    onChange={(v) => set({ direction: v })}
                    ariaLabel="Direction"
                    options={[
                      { value: 'increase', label: 'Up' },
                      { value: 'decrease', label: 'Down' },
                    ]}
                  />
                </Field>
              </>
            ) : (
              <div className="g-cols g-mt-4">
                <TextField
                  label={`Target value${unitSuffix}`}
                  type="number"
                  inputMode="decimal"
                  {...boundAttrs}
                  value={form.targetValue}
                  onChange={(v) => set({ targetValue: v })}
                  placeholder={bounds ? `${bounds.min}–${bounds.max}` : 'e.g. 100'}
                />
                <Field label="Direction">
                  <Segmented
                    value={form.direction}
                    onChange={(v) => set({ direction: v })}
                    ariaLabel="Direction"
                    options={[
                      { value: 'increase', label: 'Up' },
                      { value: 'decrease', label: 'Down' },
                    ]}
                  />
                </Field>
              </div>
            )}
            {form.aggregation === 'mean' ? (
              <div className="g-cols g-mt-4">
                <Field label="Average over">
                  <Segmented value={form.period} onChange={(v) => set({ period: v })} options={SCOPE_PERIOD} ariaLabel="Average over" />
                  {form.period === 'rolling' && (
                    <input
                      className="g-input g-num g-mt-3"
                      type="number"
                      inputMode="numeric"
                      min="1"
                      max="365"
                      value={form.rollingWindowDays}
                      onChange={(e) => set({ rollingWindowDays: e.target.value })}
                      placeholder="days"
                      aria-label="Rolling window in days"
                    />
                  )}
                </Field>
                <Field label="Scope">
                  <Segmented
                    value={form.scope}
                    onChange={(v) => set({ scope: v })}
                    ariaLabel="Scope"
                    options={[
                      { value: 'current', label: 'Current' },
                      { value: 'overall', label: 'Overall' },
                    ]}
                  />
                </Field>
              </div>
            ) : !isTime ? (
              <TextField
                label={`Start value${unitSuffix}`}
                className="g-mt-4"
                type="number"
                inputMode="decimal"
                {...boundAttrs}
                value={form.startValue}
                onChange={(v) => set({ startValue: v })}
                placeholder={bounds ? String(bounds.min) : '0'}
                hint="Optional — where you're starting from."
              />
            ) : null}
          </>
        )}
        <TextField label="Deadline" className="g-mt-4" type="date" value={form.deadline} onChange={(v) => set({ deadline: v })} hint="Optional." />
      </>
    )
  }

  if (type === 'range') {
    return (
      <div className="g-cols">
        <TextField
          label={`At least${unitSuffix}`}
          type="number"
          inputMode="decimal"
          {...boundAttrs}
          value={form.min}
          onChange={(v) => set({ min: v })}
          placeholder={bounds ? String(bounds.min) : 'min'}
        />
        <TextField
          label={`At most${unitSuffix}`}
          type="number"
          inputMode="decimal"
          {...boundAttrs}
          value={form.max}
          onChange={(v) => set({ max: v })}
          placeholder={bounds ? String(bounds.max) : 'max'}
        />
      </div>
    )
  }

  if (type === 'limit') {
    return (
      <>
        {isTime ? (
          <>
            <Field label="Cap">
              <DurationFields hours={form.targetHours} minutes={form.targetMinutes} onChange={set} />
            </Field>
            <Field label="Per" className="g-mt-4">
              <Segmented value={form.frequency} onChange={(v) => set({ frequency: v })} options={FREQ_OPTS} ariaLabel="Per" />
            </Field>
          </>
        ) : (
          <div className="g-cols">
            <TextField
              label={`Cap${unitSuffix}`}
              type="number"
              inputMode="decimal"
              {...boundAttrs}
              value={form.targetValue}
              onChange={(v) => set({ targetValue: v })}
              placeholder={bounds ? `${bounds.min}–${bounds.max}` : 'e.g. 2'}
            />
            <Field label="Per">
              <Segmented value={form.frequency} onChange={(v) => set({ frequency: v })} options={FREQ_OPTS} ariaLabel="Per" />
            </Field>
          </div>
        )}
        <p className="g-field-hint">
          Stay at or under the cap each {PERIOD_LABEL[form.frequency]}. A cap of 0 becomes a “days since” / quit tracker.
        </p>
      </>
    )
  }

  return null
}

function initForm(goal, type, scale, bounds = null, defaultAgg = undefined, isTime = false) {
  const g = goal && goal.type === type ? goal : {}
  const cadence = g.cadence || {}
  // For a bounded (rating) input, seed reach/range targets to the top / full span
  // of the scale so a fresh pick lands in range instead of at 0 (out of bounds).
  const reachDefault = bounds && type === 'reach' ? String(bounds.max) : ''
  // Time targets are whole seconds — split an existing one back into h/m fields.
  const secs = isTime && g.targetValue != null ? Math.max(0, Math.floor(Number(g.targetValue)) || 0) : null
  return {
    targetHours: secs != null ? String(Math.floor(secs / 3600)) : '',
    targetMinutes: secs != null ? String(Math.floor((secs % 3600) / 60)) : '',
    frequency: cadence.frequency || (type === 'limit' ? 'daily' : 'daily'),
    timesPerPeriod: cadence.timesPerPeriod ? String(cadence.timesPerPeriod) : '1',
    rate: cadence.rate ? String(cadence.rate) : '',
    aggregation: g.aggregation || defaultAgg,
    direction: g.direction || (type === 'limit' ? 'decrease' : 'increase'),
    targetValue: type === 'reach' && g.basis === 'count' ? (g.targetValue == null ? '' : String(g.targetValue)) : numStr(g.targetValue, scale) || reachDefault,
    startValue: numStr(g.startValue, scale),
    min: numStr(g.min, scale) || (bounds && type === 'range' ? String(bounds.min) : ''),
    max: numStr(g.max, scale) || (bounds && type === 'range' ? String(bounds.max) : ''),
    deadline: isoToDate(g.deadline),
    scope: g.scope || 'current',
    period: g.period || 'week',
    rollingWindowDays: g.rollingWindowDays ? String(g.rollingWindowDays) : '7',
  }
}

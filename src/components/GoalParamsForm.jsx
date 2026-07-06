import { useEffect, useState } from 'react'
import Segmented from './Segmented.jsx'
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
// Compact single-letter labels (D/W/M/Y) — the four full words overflow the
// half-width "PER" column; the full word rides title/aria via Segmented.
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

// Hours + minutes inputs for a TIME goal target (whole seconds under the hood,
// scale 0) with a live formatDuration readout — the same .time-entry-* recipe
// the manual session sheet uses, so second-counts never print as raw numbers.
function DurationFields({ hours, minutes, onChange }) {
  const secs = hmsToSeconds({ hours, minutes })
  return (
    <div className="time-entry-dur">
      <div className="time-entry-dur-field">
        <input
          className="input time-entry-input"
          type="number"
          inputMode="numeric"
          min="0"
          placeholder="0"
          value={hours}
          onChange={(e) => onChange({ targetHours: e.target.value })}
          aria-label="Hours"
        />
        <span className="time-entry-unit">h</span>
      </div>
      <div className="time-entry-dur-field">
        <input
          className="input time-entry-input"
          type="number"
          inputMode="numeric"
          min="0"
          placeholder="0"
          value={minutes}
          onChange={(e) => onChange({ targetMinutes: e.target.value })}
          aria-label="Minutes"
        />
        <span className="time-entry-unit">m</span>
      </div>
      <span className="time-entry-total tnum">{secs > 0 ? formatDuration(secs) : '—'}</span>
    </div>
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
      <div className="stack" style={{ gap: 12 }}>
        <div className="field">
          <label>How often</label>
          <Segmented value={form.frequency} onChange={(v) => set({ frequency: v })} options={FREQ_OPTS} />
        </div>
        <div className="row gap-16">
          <div className="field grow">
            <label>Times per {PERIOD_LABEL[form.frequency]}</label>
            <input className="input tnum" type="number" min="1" step="1" value={form.timesPerPeriod} onChange={(e) => set({ timesPerPeriod: e.target.value })} />
          </div>
          <div className="field grow">
            <label>Forgiving rate %</label>
            <input className="input tnum" type="number" min="0" max="100" step="1" value={form.rate} onChange={(e) => set({ rate: e.target.value })} placeholder="off" />
          </div>
        </div>
        <p className="tiny muted" style={{ margin: 0 }}>
          A rate lets you miss some periods and still keep the streak (e.g. hit 80% of days).
        </p>
      </div>
    )
  }

  if (type === 'reach') {
    return (
      <div className="stack" style={{ gap: 12 }}>
        {isCount ? (
          <div className="field">
            <label>Reach a count of</label>
            <input className="input tnum" type="number" min="0" step="1" value={form.targetValue} onChange={(e) => set({ targetValue: e.target.value })} placeholder="e.g. 100" />
            <p className="tiny muted" style={{ marginTop: 2 }}>Counts items logged (a cumulative total).</p>
          </div>
        ) : (
          <>
            {aggs.length > 1 && (
              <div className="field">
                <label>How entries combine</label>
                <Segmented value={form.aggregation || aggs[0]} onChange={(v) => set({ aggregation: v })} options={aggs.map((a) => ({ value: a, label: AGG_LABEL[a] || a }))} />
              </div>
            )}
            {isTime ? (
              <>
                <div className="field">
                  <label>Target time</label>
                  <DurationFields hours={form.targetHours} minutes={form.targetMinutes} onChange={set} />
                </div>
                <div className="field">
                  <label>Direction</label>
                  <Segmented
                    value={form.direction}
                    onChange={(v) => set({ direction: v })}
                    options={[
                      { value: 'increase', label: 'Up' },
                      { value: 'decrease', label: 'Down' },
                    ]}
                  />
                </div>
              </>
            ) : (
              <div className="row gap-16">
                <div className="field grow">
                  <label>Target value{unitSuffix}</label>
                  <input className="input tnum" type="number" inputMode="decimal" {...boundAttrs} value={form.targetValue} onChange={(e) => set({ targetValue: e.target.value })} placeholder={bounds ? `${bounds.min}–${bounds.max}` : 'e.g. 100'} />
                </div>
                <div className="field grow">
                  <label>Direction</label>
                  <Segmented
                    value={form.direction}
                    onChange={(v) => set({ direction: v })}
                    options={[
                      { value: 'increase', label: 'Up' },
                      { value: 'decrease', label: 'Down' },
                    ]}
                  />
                </div>
              </div>
            )}
            {form.aggregation === 'mean' ? (
              <div className="row gap-16">
                <div className="field grow">
                  <label>Average over</label>
                  <Segmented value={form.period} onChange={(v) => set({ period: v })} options={SCOPE_PERIOD} />
                  {form.period === 'rolling' && (
                    <input className="input tnum" type="number" min="1" max="365" value={form.rollingWindowDays} onChange={(e) => set({ rollingWindowDays: e.target.value })} style={{ marginTop: 8, maxWidth: 140 }} placeholder="days" />
                  )}
                </div>
                <div className="field grow">
                  <label>Scope</label>
                  <Segmented
                    value={form.scope}
                    onChange={(v) => set({ scope: v })}
                    options={[
                      { value: 'current', label: 'Current' },
                      { value: 'overall', label: 'Overall' },
                    ]}
                  />
                </div>
              </div>
            ) : !isTime ? (
              <div className="field">
                <label>Start value{unitSuffix} (optional)</label>
                <input className="input tnum" type="number" inputMode="decimal" {...boundAttrs} value={form.startValue} onChange={(e) => set({ startValue: e.target.value })} placeholder={bounds ? String(bounds.min) : '0'} style={{ maxWidth: 160 }} />
              </div>
            ) : null}
          </>
        )}
        <div className="field">
          <label>Deadline (optional)</label>
          <input className="input" type="date" value={form.deadline} onChange={(e) => set({ deadline: e.target.value })} style={{ maxWidth: 200 }} />
        </div>
      </div>
    )
  }

  if (type === 'range') {
    return (
      <div className="row gap-16">
        <div className="field grow">
          <label>At least{unitSuffix}</label>
          <input className="input tnum" type="number" inputMode="decimal" {...boundAttrs} value={form.min} onChange={(e) => set({ min: e.target.value })} placeholder={bounds ? String(bounds.min) : 'min'} />
        </div>
        <div className="field grow">
          <label>At most{unitSuffix}</label>
          <input className="input tnum" type="number" inputMode="decimal" {...boundAttrs} value={form.max} onChange={(e) => set({ max: e.target.value })} placeholder={bounds ? String(bounds.max) : 'max'} />
        </div>
      </div>
    )
  }

  if (type === 'limit') {
    return (
      <div className="stack" style={{ gap: 12 }}>
        {isTime ? (
          <>
            <div className="field">
              <label>Cap</label>
              <DurationFields hours={form.targetHours} minutes={form.targetMinutes} onChange={set} />
            </div>
            <div className="field">
              <label>Per</label>
              <Segmented value={form.frequency} onChange={(v) => set({ frequency: v })} options={FREQ_OPTS} />
            </div>
          </>
        ) : (
          <div className="row gap-16">
            <div className="field grow">
              <label>Cap{unitSuffix}</label>
              <input className="input tnum" type="number" inputMode="decimal" {...boundAttrs} value={form.targetValue} onChange={(e) => set({ targetValue: e.target.value })} placeholder={bounds ? `${bounds.min}–${bounds.max}` : 'e.g. 2'} />
            </div>
            <div className="field grow">
              <label>Per</label>
              <Segmented value={form.frequency} onChange={(v) => set({ frequency: v })} options={FREQ_OPTS} />
            </div>
          </div>
        )}
        <p className="tiny muted" style={{ margin: 0 }}>
          Stay at or under the cap each {PERIOD_LABEL[form.frequency]}. A cap of 0 becomes a “days since” / quit tracker.
        </p>
      </div>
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

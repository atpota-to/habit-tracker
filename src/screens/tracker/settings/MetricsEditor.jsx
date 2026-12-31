// A tracker's metrics in its settings (D-26, P8.2): the figures it works out
// from its own entries, each with an optional target. No artboard draws it:
// it is built from the primitives (Disclosure, Field, Select, Segmented,
// Stepper, IconButton, Button), with the neighbouring sections' patterns:
// a row per metric with Move up and Move down and the sr-only line saying
// where it went (an area's Edit, area/Area.jsx), Remove with Undo, the amount
// as the Goal section's steppers draw it (GoalFields).
//
// Each metric is a Disclosure, its name and its reading now ("12.1 km all
// time", the period left out when the name says it, "Nothing this week", or
// what is wrong with it: "Its column is gone"). Open, it edits Name, What it counts, Category (a time tracker's),
// How, Over, and a Target (At least or At most, typed in the viewer's
// units: utils/metricForm.js, over the frozen core in utils/trackerMetrics.js,
// converts every figure). A name that follows its choices changes with them.
//
// The editor emits only the owner's edits, never on opening, so settings
// that hold metrics open clean. Nothing unsaved lives in a row (its
// settings render only while open): the list and which rows are open live
// here, the edits in the page's draft until its one Save. An open row's
// settings are drawn by this editor after the row's Move up and Move down,
// not in the Disclosure's own slot, so the reading and Tab order is the
// drawn order (the row, its buttons, its settings); the row names them
// (`controls`).
//
// On a form whose columns say who can see them (D-26, P8.3), an open row
// says what makes its metric public or private in one reading line after
// its choices ("Pace uses Distance and Moving time, and both are public."):
// a metric is as private as its most private input and is never hidden on
// its own. Every other tracker's row draws exactly what it did.
import { useId, useRef, useState } from 'react'
import { Button, Disclosure, Field, FieldLabel, IconButton, Icons, Segmented, Select, Stepper } from '../../../ui'
import { pushToast } from '../../../state/toastStore.js'
import { useMinute } from '../../../hooks/useMinute.js'
import { AGGREGATION_OPTIONS, MAX_METRICS, PERIOD_OPTIONS, metricCategories, metricOptionId, metricOptions, metricProblem, suggestedLabel } from '../../../utils/trackerMetrics.js'
import {
  addMetric,
  editMetric,
  metricPrivacyLine,
  metricProblemWords,
  metricRowMeta,
  moveMetric,
  paceLegend,
  removeMetric,
  restoreMetric,
  setMetricTarget,
  startTarget,
  targetOf,
} from '../../../utils/metricForm.js'
import { fmt, measuredStepper, nudges } from './GoalFields.jsx'
import f from './Form.module.css'
import s from './MetricsEditor.module.css'

const TARGET_ITEMS = [
  { value: 'none', label: 'No target' },
  { value: 'increase', label: 'At least' },
  { value: 'decrease', label: 'At most' },
]
const HOW_IDS = AGGREGATION_OPTIONS.map((o) => o.id)
// The bases whose How is implied (a count, a ratio): no How select.
const IMPLIED = new Set(['count', 'ratio'])
// The most hours a duration target takes in a window.
const MAX_HOURS = { day: 24, week: 168 }

const nameOf = (spec, metric) => String(metric?.label || '').trim() || suggestedLabel(spec, metric)
const round = (n, places) => Number((Number(n) || 0).toFixed(Math.max(0, Math.min(6, places || 0))))

// React keys for the rows: a metric's key, made unique (another client's record may repeat one).
function rowKeys(metrics) {
  const seen = new Set()
  return metrics.map((m, i) => {
    let k = typeof m?.key === 'string' && m.key ? m.key : `#${i}`
    if (seen.has(k)) k = `${k}#${i}`
    seen.add(k)
    return k
  })
}

// A select's options with the current value first when it isn't one of them
// (a column that is gone, a period this app can't read), named by what is
// wrong, so choosing any other repairs it.
function withCurrent(options, value, words) {
  if (options.some((o) => o.value === value)) return options
  return [{ value: value ?? '', label: words, disabled: true }, ...options]
}

/** The amount of a target, as the Goal section's amount looks (GoalFields' Amount). */
function TargetAmount({ target, period, onAmount }) {
  const ts = target.spec
  const display = Number(target.display) || 0
  // A time or a pace is never nothing ("at least 0m" is met by no time at
  // all): each of the pair stops at its first step while the other is at 0.
  if (ts.kind === 'duration') {
    const total = Math.max(0, Math.round(display))
    const h = Math.floor(total / 3600)
    const mm = Math.floor((total % 3600) / 60)
    return (
      <div className={f.stepperPair} role="group" aria-label="Amount">
        <div>
          <span className={f.miniLabel}>Hours</span>
          <Stepper label="Hours" value={h} min={mm > 0 ? 0 : 1} max={MAX_HOURS[period] || 9999} unit="h" lessLabel="1 hour less" moreLabel="1 hour more" onChange={(v) => onAmount(v * 3600 + mm * 60)} />
        </div>
        <div>
          <span className={f.miniLabel}>Minutes</span>
          <Stepper label="Minutes" value={mm} min={h > 0 ? 0 : 5} max={55} step={5} unit="m" lessLabel="5 minutes less" moreLabel="5 minutes more" onChange={(v) => onAmount(h * 3600 + v * 60)} />
        </div>
      </div>
    )
  }
  if (ts.kind === 'pace') {
    const total = Math.max(0, Math.round(display))
    const mm = Math.floor(total / 60)
    const ss = total % 60
    return (
      <fieldset className={s.fieldset}>
        <FieldLabel as="legend" className={s.legend}>{paceLegend(ts)}</FieldLabel>
        <div className={f.stepperPair}>
          <div>
            <span className={f.miniLabel}>Minutes</span>
            <Stepper label="Minutes" value={mm} min={ss > 0 ? 0 : 1} unit="m" lessLabel="1 minute less" moreLabel="1 minute more" onChange={(v) => onAmount(v * 60 + ss)} />
          </div>
          <div>
            <span className={f.miniLabel}>Seconds</span>
            <Stepper label="Seconds" value={ss} min={mm > 0 ? 0 : 5} max={55} step={5} unit="s" lessLabel="5 seconds less" moreLabel="5 seconds more" onChange={(v) => onAmount(mm * 60 + v)} />
          </div>
        </div>
      </fieldset>
    )
  }
  // A count, a measured figure, a speed, a plain ratio or the tracker's own number: one stepper.
  const count = ts.kind === 'count'
  const step = count ? 1 : Number(ts.step) > 0 ? Number(ts.step) : 1
  const decimals = count ? 0 : Number(ts.decimals) || 0
  const m = ts.kind === 'measure' || ts.kind === 'speed' ? measuredStepper({ measured: true, step, decimals, unit: ts.unit }) : null
  const unit = ts.unit || undefined
  return (
    <div className={f.stepperRow}>
      <Stepper
        label="Amount"
        value={round(display, decimals)}
        step={step}
        decimals={decimals}
        // A temperature or an elevation goes below zero ("Coldest night at least -5 °C"): no floor.
        min={ts.signed ? null : step}
        unit={target.unit || undefined}
        format={m ? m.format : fmt}
        {...nudges(step, unit)}
        onChange={onAmount}
      />
    </div>
  )
}

/** One metric's settings, inside its open row. */
function MetricFields({ metric, name, spec, entries, now, options, cats, onEdit, onRemove }) {
  const targetId = useId()
  const problem = metricProblem(spec, metric)
  const id = metricOptionId(metric)
  const option = options.find((o) => o.id === id) || null
  const edit = (change) => onEdit((m) => editMetric(spec, m, change))

  const what = withCurrent(
    options.map((o) => ({ value: o.id, label: o.label })),
    id,
    metricProblemWords(problem) || 'Choose one',
  )

  const choice = typeof metric?.choice === 'string' && metric.choice !== '' ? metric.choice : ''
  const takesCategory = option ? option.categories : spec?.substrate === 'time'
  const showCategory = takesCategory && (cats.length > 0 || !!choice)
  const categories = withCurrent([{ value: '', label: 'Any category' }, ...cats.map((c) => ({ value: c, label: c }))], choice, metricProblemWords({ code: 'choice' }))

  const aggs = option ? option.aggregations : IMPLIED.has(metric?.basis) ? [] : HOW_IDS
  // One this figure doesn't take (a Total of temperatures) stays named, not offered.
  const howNow = AGGREGATION_OPTIONS.find((o) => o.id === metric?.aggregation)?.label
  const how = withCurrent(
    AGGREGATION_OPTIONS.filter((o) => aggs.includes(o.id)).map((o) => ({ value: o.id, label: o.label })),
    metric?.aggregation,
    howNow || (metric?.aggregation === 'count' ? 'Count' : 'Choose one'),
  )
  const over = withCurrent(
    PERIOD_OPTIONS.map((o) => ({ value: o.id, label: o.label })),
    metric?.period,
    'Choose one',
  )

  // What makes it public or private (P8.3): a form whose columns say who sees them.
  const privacy = metricPrivacyLine(spec, metric, name)
  // A broken metric computes nothing, so it has no target to set until it is repaired.
  const target = problem ? null : targetOf(spec, metric)
  const setDirection = (d) => {
    if (!target || d === target.direction) return
    if (d === 'none') onEdit((m) => setMetricTarget(spec, m, { direction: 'none' }))
    else if (target.direction === 'none') onEdit((m) => startTarget(spec, entries, m, d, { now }))
    else onEdit((m) => setMetricTarget(spec, m, { direction: d }))
  }

  return (
    <div className={f.item} role="group" aria-label={name}>
      <Field label="Name" value={metric?.label || ''} placeholder={suggestedLabel(spec, metric)} autoComplete="off" onChange={(e) => edit({ label: e.target.value })} />
      <div className={s.choices}>
        <Select label="What it counts" lead="What it counts" look="outline" value={id} options={what} onChange={(v) => edit({ option: v })} />
        {showCategory && <Select label="Category" lead="Category" look="outline" value={choice} options={categories} onChange={(v) => edit({ choice: v || null })} />}
        {aggs.length > 0 && <Select label="How" lead="How" look="outline" value={metric?.aggregation ?? ''} options={how} onChange={(v) => edit({ aggregation: v })} />}
        <Select label="Over" lead="Over" look="outline" value={metric?.period ?? ''} options={over} onChange={(v) => edit({ period: v })} />
      </div>
      {privacy && <p className={f.note}>{privacy}</p>}
      {target?.spec && (
        <div className={f.group}>
          <FieldLabel id={targetId}>Target</FieldLabel>
          <Segmented kind="radio" labelledBy={targetId} surface="sunken" value={target.direction} items={TARGET_ITEMS} onChange={setDirection} />
        </div>
      )}
      {target?.spec && target.direction !== 'none' && (
        <TargetAmount target={target} period={metric?.period} onAmount={(display) => onEdit((m) => setMetricTarget(spec, m, { display }))} />
      )}
      <div>
        <Button variant="text" size="sm" icon={<Icons.close size={16} />} onClick={onRemove} aria-label={`Remove ${name}`}>
          Remove
        </Button>
      </div>
    </div>
  )
}

/**
 * @param {{ metrics: object[], onChange: (metrics: object[]) => void, spec: object,
 *   entries: object[], headingLevel?: number }} props
 *   `spec`: the tracker as Save would leave it (its columns, totals and
 *   categories as edited); `entries`: its own; `headingLevel`: each row's
 *   (3 under the section's h2)
 */
export default function MetricsEditor({ metrics = [], onChange, spec, entries = null, headingLevel = 3 }) {
  const now = useMinute()
  const baseId = useId()
  const boxRef = useRef(null)
  const addRef = useRef(null)
  const latest = useRef(metrics)
  latest.current = metrics
  const [open, setOpen] = useState(() => new Set())
  // A move keeps focus on its button; this says where the metric went.
  const [said, setSaid] = useState('')
  const list = Array.isArray(metrics) ? metrics : []
  const options = metricOptions(spec)
  const cats = metricCategories(spec)
  const keys = rowKeys(list)

  const toggle = (k, on) =>
    setOpen((prev) => {
      const next = new Set(prev)
      if (on) next.add(k)
      else next.delete(k)
      return next
    })
  const rows = () => boxRef.current?.querySelectorAll(':scope > ol > li') || []
  // Focus a row's disclosure once the list has re-rendered, or Add when there is none there.
  const focusRow = (i) =>
    requestAnimationFrame(() => {
      const btn = rows()[i]?.querySelector('button[aria-expanded]')
      if (btn) btn.focus()
      else addRef.current?.focus()
    })

  const edit = (i, fn) => {
    const cur = latest.current
    const next = fn(cur[i])
    if (next === cur[i]) return
    onChange(cur.map((m, j) => (j === i ? next : m)))
  }
  const add = () => {
    const res = addMetric(spec, latest.current, { entries, now })
    if (!res) return
    onChange(res.metrics)
    toggle(rowKeys(res.metrics)[res.metrics.length - 1], true)
    requestAnimationFrame(() => {
      const all = rows()
      all[all.length - 1]?.querySelector('input')?.focus()
    })
  }
  const move = (i, dir) => {
    const cur = latest.current
    const j = i + dir
    if (j < 0 || j >= cur.length) return
    onChange(moveMetric(cur, i, dir))
    setSaid(`${nameOf(spec, cur[i])} moved to ${j + 1} of ${cur.length}.`)
  }
  const remove = (i) => {
    const cur = latest.current
    const name = nameOf(spec, cur[i])
    const { metrics: next, removed } = removeMetric(cur, i)
    if (!removed) return
    onChange(next)
    focusRow(i)
    pushToast(`Removed ${name}`, 'info', 6000, {
      label: 'Undo',
      onAction: () => {
        const back = restoreMetric(latest.current, removed)
        if (back !== latest.current) onChange(back)
      },
    })
  }

  return (
    <div className={f.tight} ref={boxRef}>
      {list.length > 0 && (
        <ol className={f.list} aria-label="Metrics">
          {list.map((m, i) => {
            const k = keys[i]
            const name = nameOf(spec, m)
            const isOpen = open.has(k)
            const fieldsId = `${baseId}-${i}`
            return (
              <li key={k}>
                <div className={s.metric}>
                  <Disclosure className={s.disclosure} title={name} meta={metricRowMeta(spec, entries, m, { now })} headingLevel={headingLevel} open={isOpen} onToggle={(on) => toggle(k, on)} controls={fieldsId} />
                  <IconButton label={`Move ${name} up`} variant="bare" icon={<Icons.chevronDown size={18} className={s.up} />} aria-disabled={i === 0 || undefined} onClick={() => move(i, -1)} />
                  <IconButton label={`Move ${name} down`} variant="bare" icon={<Icons.chevronDown size={18} />} aria-disabled={i === list.length - 1 || undefined} onClick={() => move(i, 1)} />
                </div>
                {/* What the row opens comes after its Move up and Move down, as
                    it is drawn (spec §8): Tab and a screen reader meet the row,
                    its two buttons, then its settings. The open Disclosure's
                    own (empty) box under its row keeps the space it always
                    draws before what it opens. */}
                {isOpen && (
                  <div id={fieldsId}>
                    <MetricFields metric={m} name={name} spec={spec} entries={entries} now={now} options={options} cats={cats} onEdit={(fn) => edit(i, fn)} onRemove={() => remove(i)} />
                  </div>
                )}
              </li>
            )
          })}
        </ol>
      )}
      {list.length >= MAX_METRICS ? (
        <p className={f.note}>That’s 8, the most a tracker holds.</p>
      ) : (
        options.length > 0 && (
          <div>
            <Button ref={addRef} variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={add}>
              Add a metric
            </Button>
          </div>
        )
      )}
      <p className="sr" role="status">
        {said}
      </p>
    </div>
  )
}

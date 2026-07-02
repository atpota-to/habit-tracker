import { useState, useEffect } from 'react'
import { ChevronDown, ChevronRight } from 'lucide-react'
import Segmented from './Segmented.jsx'
import { updateTracker } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { toStored, fromStored } from '../utils/scale.js'
import { PERIOD_LABEL } from '../utils/metrics.js'

// Editable "Goal & schedule" block for the tracker detail sheet. Everything the
// create sheet can set stays editable here (the audit's biggest gap: goals were
// frozen at create). One exception: `scale` (decimals) is shown locked — changing
// it would re-interpret every already-stored scaled integer (entries, presets,
// guardrails), so it stays fixed for the tracker's lifetime.

// dateToIso stores the picked day as LOCAL midnight; isoToDate must read it back
// in local time too — slicing the ISO string would show the UTC day, which is
// yesterday for anyone east of UTC (and each save would walk the date back).
const isoToDate = (iso) => {
  if (!iso) return ''
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return ''
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)
const numStr = (scaled, scale) => (scaled == null ? '' : String(fromStored(scaled, scale)))

function useDirty(tracker, init) {
  const [form, setForm] = useState(init)
  const [dirty, setDirty] = useState(false)
  // Reset only when the sheet shows a different tracker — resetting on every
  // record write (updatedAt) would clobber in-progress edits when an unrelated
  // setting (icon, visibility…) saves.
  useEffect(() => {
    setForm(init())
    setDirty(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])
  const patch = (p) => {
    setForm((f) => ({ ...f, ...p }))
    setDirty(true)
  }
  return [form, patch, dirty, setDirty]
}

function SaveButton({ onClick, disabled }) {
  return (
    <button className="btn btn-primary" onClick={onClick} disabled={disabled} style={{ marginTop: 8 }}>
      Save goal
    </button>
  )
}

function HabitGoal({ tracker }) {
  const v = tracker.value || {}
  const [form, patch, dirty, setDirty] = useDirty(tracker, () => ({
    polarity: v.polarity || 'good',
    type: v.schedule?.type || 'daily',
    target: v.schedule?.target ? String(v.schedule.target) : '1',
    multiPerDay: !!v.schedule?.multiPerDay,
    perDayMax: v.schedule?.perDayMax ? String(v.schedule.perDayMax) : '',
  }))
  const save = () => {
    const target = Math.max(1, Math.floor(Number(form.target) || 1))
    const schedule = { type: form.type }
    if (target > 1) schedule.target = target
    if (form.multiPerDay) {
      schedule.multiPerDay = true
      const cap = Math.floor(Number(form.perDayMax))
      if (cap >= 1) schedule.perDayMax = cap
    }
    updateTracker(tracker, { polarity: form.polarity, schedule })
    setDirty(false)
    pushToast('Goal saved', 'success')
  }
  return (
    <>
      <div className="field">
        <label>Type</label>
        <Segmented
          value={form.polarity}
          onChange={(val) => patch({ polarity: val })}
          options={[
            { value: 'good', label: 'Build (do it)' },
            { value: 'bad', label: 'Break (avoid it)' },
          ]}
        />
      </div>
      <div className="field">
        <label>Per day</label>
        <Segmented
          value={form.multiPerDay}
          onChange={(val) => patch({ multiPerDay: val })}
          options={[
            { value: false, label: 'Once a day' },
            { value: true, label: 'Multiple' },
          ]}
        />
        {form.multiPerDay && (
          <div className="row" style={{ gap: 8, alignItems: 'center', marginTop: 8 }}>
            <input
              className="input tnum"
              type="number"
              min="1"
              step="1"
              value={form.perDayMax}
              onChange={(e) => patch({ perDayMax: e.target.value })}
              style={{ maxWidth: 110 }}
              placeholder="∞"
              aria-label="Max per day"
            />
            <span className="small muted">max per day{form.perDayMax === '' ? ' (unlimited)' : ''}</span>
          </div>
        )}
      </div>
      <div className="field">
        <label>Periodic goal</label>
        <Segmented
          value={form.type}
          onChange={(val) => patch({ type: val })}
          options={[
            { value: 'daily', label: 'Daily' },
            { value: 'weekly', label: 'Weekly' },
            { value: 'monthly', label: 'Monthly' },
            { value: 'yearly', label: 'Yearly' },
          ]}
        />
        <div className="row" style={{ gap: 8, alignItems: 'center', marginTop: 8 }}>
          <input
            className="input tnum"
            type="number"
            min="1"
            step="1"
            value={form.target}
            onChange={(e) => patch({ target: e.target.value })}
            style={{ maxWidth: 90 }}
            aria-label={`Times per ${PERIOD_LABEL[form.type]}`}
          />
          <span className="small muted">{`time${Number(form.target) === 1 ? '' : 's'} per ${PERIOD_LABEL[form.type]}`}</span>
        </div>
        {dirty && <SaveButton onClick={save} />}
      </div>
    </>
  )
}

function TargetGoal({ tracker }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const [form, patch, dirty, setDirty] = useDirty(tracker, () => ({
    targetValue: numStr(v.targetValue, scale),
    startValue: numStr(v.startValue, scale),
    unit: v.unit || '',
    direction: v.direction || 'increase',
    aggregation: v.aggregation || 'latest',
    targetDate: isoToDate(v.targetDate),
  }))
  const bad = form.targetValue === '' || Number.isNaN(Number(form.targetValue))
  const save = () => {
    if (bad) return
    updateTracker(tracker, {
      targetValue: toStored(Number(form.targetValue) || 0, scale),
      startValue: toStored(Number(form.startValue) || 0, scale),
      unit: form.unit.trim() || undefined,
      direction: form.direction,
      aggregation: form.aggregation,
      targetDate: dateToIso(form.targetDate),
    })
    setDirty(false)
    pushToast('Goal saved', 'success')
  }
  return (
    <>
      <div className="row gap-16">
        <div className="field grow">
          <label>Target value</label>
          <input className="input tnum" type="number" inputMode="decimal" value={form.targetValue} onChange={(e) => patch({ targetValue: e.target.value })} />
        </div>
        <div className="field grow">
          <label>Unit</label>
          <input className="input" value={form.unit} onChange={(e) => patch({ unit: e.target.value })} placeholder="km, kg, $…" />
        </div>
      </div>
      <div className="field">
        <label>Direction</label>
        <Segmented
          value={form.direction}
          onChange={(val) => patch({ direction: val })}
          options={[
            { value: 'increase', label: 'Increase' },
            { value: 'decrease', label: 'Decrease' },
          ]}
        />
      </div>
      <div className="field">
        <label>How entries combine</label>
        <Segmented
          value={form.aggregation}
          onChange={(val) => patch({ aggregation: val })}
          options={[
            { value: 'latest', label: 'Latest value' },
            { value: 'sum', label: 'Sum / total' },
          ]}
        />
      </div>
      <div className="row gap-16">
        <div className="field grow">
          <label>Start value</label>
          <input className="input tnum" type="number" inputMode="decimal" value={form.startValue} onChange={(e) => patch({ startValue: e.target.value })} placeholder="0" />
        </div>
        <div className="field grow">
          <label>Target date</label>
          <input className="input" type="date" value={form.targetDate} onChange={(e) => patch({ targetDate: e.target.value })} />
        </div>
      </div>
      <p className="tiny muted" style={{ margin: 0 }}>
        Decimals stay at {scale} — changing them would re-interpret data you’ve already logged.
      </p>
      {bad && <p className="tiny danger-text" style={{ margin: 0 }}>Set the value you’re aiming for.</p>}
      {dirty && <SaveButton onClick={save} disabled={bad} />}
    </>
  )
}

function AverageGoal({ tracker }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const [form, patch, dirty, setDirty] = useDirty(tracker, () => ({
    unit: v.unit || '',
    period: v.period || 'week',
    rollingWindowDays: v.rollingWindowDays ? String(v.rollingWindowDays) : '7',
    scope: v.scope || 'current',
    target: numStr(v.target, scale),
  }))
  const save = () => {
    updateTracker(tracker, {
      unit: form.unit.trim() || undefined,
      period: form.period,
      rollingWindowDays: form.period === 'rolling' ? Number(form.rollingWindowDays) || 7 : undefined,
      scope: form.scope,
      target: form.target === '' ? undefined : toStored(Number(form.target) || 0, scale),
    })
    setDirty(false)
    pushToast('Goal saved', 'success')
  }
  return (
    <>
      <div className="field">
        <label>Average over</label>
        <Segmented
          value={form.period}
          onChange={(val) => patch({ period: val })}
          options={[
            { value: 'day', label: 'Day' },
            { value: 'week', label: 'Week' },
            { value: 'month', label: 'Month' },
            { value: 'rolling', label: 'Rolling' },
          ]}
        />
        {form.period === 'rolling' && (
          <input
            className="input tnum"
            type="number"
            min="1"
            max="365"
            value={form.rollingWindowDays}
            onChange={(e) => patch({ rollingWindowDays: e.target.value })}
            style={{ marginTop: 8, maxWidth: 140 }}
            aria-label="Rolling window (days)"
            placeholder="days"
          />
        )}
      </div>
      <div className="row gap-16">
        <div className="field grow">
          <label>Show</label>
          <Segmented
            value={form.scope}
            onChange={(val) => patch({ scope: val })}
            options={[
              { value: 'current', label: 'Current' },
              { value: 'overall', label: 'Overall' },
            ]}
          />
        </div>
        <div className="field grow">
          <label>Goal average</label>
          <input className="input tnum" type="number" inputMode="decimal" value={form.target} onChange={(e) => patch({ target: e.target.value })} placeholder="none" />
        </div>
      </div>
      <div className="field">
        <label>Unit</label>
        <input className="input" value={form.unit} onChange={(e) => patch({ unit: e.target.value })} placeholder="hrs, kg…" style={{ maxWidth: 160 }} />
        {dirty && <SaveButton onClick={save} />}
      </div>
    </>
  )
}

function ProjectGoal({ tracker }) {
  const v = tracker.value || {}
  const [form, patch, dirty, setDirty] = useDirty(tracker, () => ({ targetDate: isoToDate(v.targetDate) }))
  const save = () => {
    updateTracker(tracker, { targetDate: dateToIso(form.targetDate) })
    setDirty(false)
    pushToast('Goal saved', 'success')
  }
  return (
    <div className="field">
      <label>Target date</label>
      <input className="input" type="date" value={form.targetDate} onChange={(e) => patch({ targetDate: e.target.value })} style={{ maxWidth: 200 }} />
      {dirty && <SaveButton onClick={save} />}
    </div>
  )
}

const BODY = { habit: HabitGoal, target: TargetGoal, average: AverageGoal, project: ProjectGoal }

export default function GoalSettings({ tracker }) {
  const [open, setOpen] = useState(false)
  useEffect(() => setOpen(false), [tracker.uri])
  const Body = BODY[tracker.kind]
  if (!Body) return null // logbooks have no goal config
  return (
    <div className="field">
      <button type="button" className="adv-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        {open ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
        <span className="grow" style={{ textAlign: 'left' }}>
          Goal &amp; schedule
        </span>
      </button>
      {open && (
        <div className="stack" style={{ gap: 12, marginTop: 8 }}>
          <Body tracker={tracker} />
        </div>
      )}
    </div>
  )
}

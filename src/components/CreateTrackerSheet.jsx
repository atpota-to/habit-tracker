import { useState, useEffect } from 'react'
import { Plus, X, Zap, ChevronDown, ChevronRight } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import KindIcon from './KindIcon.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import PresetEditor, { serializePresets } from './PresetEditor.jsx'
import ConnectionForm from './ConnectionForm.jsx'
import { KIND_ORDER, KIND_META, NUMERIC_ENTRY_KINDS, kindStyle } from '../constants/kinds.js'
import { createTracker, refreshConnection } from '../state/trackerStore.js'
import { cleanConnection } from '../utils/connection.js'
import { generateRkey } from '../utils/tid.js'
import { toStored } from '../utils/scale.js'
import { isTouchDevice } from '../utils/device.js'
import { PERIOD_LABEL } from '../utils/metrics.js'

const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)

// Kinds whose datapoints can be derived from a connected lexicon (numeric/day).
const CONNECTABLE = NUMERIC_ENTRY_KINDS

const NAME_PLACEHOLDER = {
  habit: 'e.g. Read 20 minutes',
  target: 'e.g. Run 100 km',
  average: 'e.g. Hours of sleep',
  project: 'e.g. Ship v1',
  logbook: 'e.g. Garden log',
}

export default function CreateTrackerSheet({ open, onClose }) {
  const [kind, setKind] = useState('habit')
  const [name, setName] = useState('')
  const [description, setDescription] = useState('')
  const [icon, setIcon] = useState('')
  const [visibility, setVisibility] = useState('unlisted')
  const [submitting, setSubmitting] = useState(false)

  // habit
  const [polarity, setPolarity] = useState('good')
  const [scheduleType, setScheduleType] = useState('daily')
  const [scheduleTarget, setScheduleTarget] = useState(1)
  const [multiPerDay, setMultiPerDay] = useState(false)
  const [perDayMax, setPerDayMax] = useState('')
  const [schedAdvanced, setSchedAdvanced] = useState(false)
  // shared numeric
  const [unit, setUnit] = useState('')
  const [scale, setScale] = useState(0)
  const [presets, setPresets] = useState([])
  // target
  const [targetValue, setTargetValue] = useState('')
  const [startValue, setStartValue] = useState('')
  const [direction, setDirection] = useState('increase')
  const [aggregation, setAggregation] = useState('latest')
  const [targetDate, setTargetDate] = useState('')
  // average
  const [period, setPeriod] = useState('week')
  const [rollingWindowDays, setRollingWindowDays] = useState(7)
  const [scope, setScope] = useState('current')
  const [avgTarget, setAvgTarget] = useState('')
  // project
  const [milestones, setMilestones] = useState([])
  const [msInput, setMsInput] = useState('')
  // auto-tracking connection (habit/target/average)
  const [connection, setConnection] = useState(null)

  useEffect(() => {
    if (!open) return
    setKind('habit')
    setName('')
    setDescription('')
    setIcon('')
    setVisibility('unlisted')
    setPolarity('good')
    setScheduleType('daily')
    setScheduleTarget(1)
    setMultiPerDay(false)
    setPerDayMax('')
    setSchedAdvanced(false)
    setUnit('')
    setScale(0)
    setPresets([])
    setTargetValue('')
    setStartValue('')
    setDirection('increase')
    setAggregation('latest')
    setTargetDate('')
    setPeriod('week')
    setRollingWindowDays(7)
    setScope('current')
    setAvgTarget('')
    setMilestones([])
    setMsInput('')
    setConnection(null)
  }, [open])

  const addMilestone = () => {
    const t = msInput.trim()
    if (!t) return
    setMilestones((m) => [...m, t])
    setMsInput('')
  }

  const buildFields = () => {
    const s = Math.max(0, Math.min(6, Number(scale) || 0))
    const base = { name: name.trim(), visibility }
    if (description.trim()) base.description = description.trim()
    if (icon) base.icon = icon
    // Auto-tracking derives numeric day values — only habit/target/average.
    if (CONNECTABLE.includes(kind)) {
      const conn = cleanConnection(connection)
      if (conn) base.connection = { ...conn, connectedAt: new Date().toISOString() }
    }
    if (kind === 'logbook') return base
    if (kind === 'habit') {
      const target = Math.max(1, Math.floor(Number(scheduleTarget) || 1))
      const schedule = { type: scheduleType }
      if (target > 1) schedule.target = target
      if (multiPerDay) {
        schedule.multiPerDay = true
        const cap = Math.floor(Number(perDayMax))
        if (cap >= 1) schedule.perDayMax = cap
      }
      return { ...base, polarity, schedule }
    }
    if (kind === 'target') {
      return {
        ...base,
        unit: unit.trim() || undefined,
        startValue: toStored(Number(startValue) || 0, s),
        targetValue: toStored(Number(targetValue) || 0, s),
        direction,
        aggregation,
        scale: s,
        presets: serializePresets(presets, s),
        startDate: new Date().toISOString(),
        targetDate: dateToIso(targetDate),
      }
    }
    if (kind === 'average') {
      return {
        ...base,
        unit: unit.trim() || undefined,
        period,
        rollingWindowDays: period === 'rolling' ? Number(rollingWindowDays) || 7 : undefined,
        scope,
        target: avgTarget === '' ? undefined : toStored(Number(avgTarget) || 0, s),
        scale: s,
        presets: serializePresets(presets, s),
      }
    }
    // project
    return {
      ...base,
      milestones: milestones.map((title, i) => ({ id: generateRkey(), title, done: false, order: i })),
      startDate: new Date().toISOString(),
      targetDate: dateToIso(targetDate),
    }
  }

  // A target without a goal value is instantly "complete" — require one.
  const targetMissing = kind === 'target' && (targetValue === '' || Number.isNaN(Number(targetValue)))
  const canSubmit = !!name.trim() && !targetMissing

  const submit = async () => {
    if (!canSubmit || submitting) return
    setSubmitting(true)
    try {
      const t = await createTracker(kind, buildFields())
      if (t?.value?.connection?.collection) refreshConnection(t) // pull initial data
      onClose()
    } catch {
      /* toast already shown by the store */
    } finally {
      setSubmitting(false)
    }
  }

  const footer = (
    <>
      <button className="btn btn-ghost grow" onClick={onClose} disabled={submitting}>
        Cancel
      </button>
      <button className="btn btn-primary grow" onClick={submit} disabled={!canSubmit || submitting}>
        {submitting ? 'Creating…' : 'Create'}
      </button>
    </>
  )

  return (
    <Sheet open={open} onClose={onClose} title="New tracker" footer={footer}>
      <div className="stack gap-16" style={kindStyle(kind)}>
        <div className="kind-grid">
          {KIND_ORDER.map((k) => (
            <button
              key={k}
              type="button"
              className={`kind-option${kind === k ? ' selected' : ''}`}
              style={kindStyle(k)}
              onClick={() => setKind(k)}
            >
              <span className="kind-option-icon">
                <KindIcon kind={k} size={18} />
              </span>
              <span className="kind-option-name">{KIND_META[k].label}</span>
              <span className="kind-option-desc">{KIND_META[k].blurb}</span>
            </button>
          ))}
        </div>

        <div className="field">
          <label>Name</label>
          <input
            className="input"
            value={name}
            onChange={(e) => setName(e.target.value)}
            placeholder={NAME_PLACEHOLDER[kind]}
            autoFocus={!isTouchDevice()}
          />
        </div>

        <div className="field">
          <label>Description (optional)</label>
          <textarea
            className="textarea"
            rows={2}
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            placeholder={kind === 'logbook' ? 'What is this a log of?' : 'What are you tracking, and why?'}
            maxLength={1000}
          />
        </div>

        <div className="field">
          <label>Icon</label>
          <EmojiPicker value={icon} onChange={setIcon} kind={kind} />
        </div>

        {kind === 'habit' && (
          <>
            <div className="field">
              <label>Type</label>
              <Segmented
                value={polarity}
                onChange={setPolarity}
                options={[
                  { value: 'good', label: 'Build (do it)' },
                  { value: 'bad', label: 'Break (avoid it)' },
                ]}
              />
            </div>
            <div className="field">
              <label>Count more than once per day</label>
              <Segmented
                value={multiPerDay}
                onChange={setMultiPerDay}
                options={[
                  { value: false, label: 'Once a day' },
                  { value: true, label: 'Multiple' },
                ]}
              />
              {multiPerDay ? (
                <div className="row" style={{ gap: 8, alignItems: 'center', marginTop: 8 }}>
                  <input
                    className="input tnum"
                    type="number"
                    min="1"
                    step="1"
                    value={perDayMax}
                    onChange={(e) => setPerDayMax(e.target.value)}
                    style={{ maxWidth: 110 }}
                    placeholder="∞"
                    aria-label="Max per day"
                  />
                  <span className="small muted">max per day{perDayMax === '' ? ' (unlimited)' : ''}</span>
                </div>
              ) : (
                <p className="tiny muted" style={{ marginTop: 2 }}>
                  One tap a day — a simple yes/no. Turn on “Multiple” to log it several times a day.
                </p>
              )}

              <button
                type="button"
                className="adv-toggle"
                style={{ marginTop: 10 }}
                onClick={() => setSchedAdvanced((o) => !o)}
                aria-expanded={schedAdvanced}
              >
                {schedAdvanced ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
                <span className="grow" style={{ textAlign: 'left' }}>
                  Advanced · periodic goal
                </span>
                <span className="tiny muted">
                  {Number(scheduleTarget) || 1}/{PERIOD_LABEL[scheduleType]}
                </span>
              </button>
              {schedAdvanced && (
                <div className="stack" style={{ gap: 8, marginTop: 8 }}>
                  <Segmented
                    value={scheduleType}
                    onChange={setScheduleType}
                    options={[
                      { value: 'daily', label: 'Daily' },
                      { value: 'weekly', label: 'Weekly' },
                      { value: 'monthly', label: 'Monthly' },
                      { value: 'yearly', label: 'Yearly' },
                    ]}
                  />
                  <div className="row" style={{ gap: 8, alignItems: 'center' }}>
                    <input
                      className="input tnum"
                      type="number"
                      min="1"
                      step="1"
                      value={scheduleTarget}
                      onChange={(e) => setScheduleTarget(e.target.value)}
                      style={{ maxWidth: 90 }}
                      aria-label={`Times per ${PERIOD_LABEL[scheduleType]}`}
                    />
                    <span className="small muted">{`time${Number(scheduleTarget) === 1 ? '' : 's'} per ${PERIOD_LABEL[scheduleType]}`}</span>
                  </div>
                  <p className="tiny muted">
                    Set a goal like 10 per week or 50 per month. A period counts as met once you reach it.
                  </p>
                </div>
              )}
            </div>
          </>
        )}

        {kind === 'target' && (
          <>
            <div className="row gap-16">
              <div className="field grow">
                <label>Target value</label>
                <input className="input tnum" type="number" inputMode="decimal" value={targetValue} onChange={(e) => setTargetValue(e.target.value)} placeholder="e.g. 100" />
                {targetMissing && name.trim() !== '' && <p className="tiny danger-text" style={{ marginTop: 4 }}>Set the value you’re aiming for.</p>}
              </div>
              <div className="field grow">
                <label>Unit</label>
                <input className="input" value={unit} onChange={(e) => setUnit(e.target.value)} placeholder="km, kg, $…" />
              </div>
            </div>
            <div className="row gap-16">
              <div className="field grow">
                <label>Direction</label>
                <Segmented
                  value={direction}
                  onChange={setDirection}
                  options={[
                    { value: 'increase', label: 'Increase' },
                    { value: 'decrease', label: 'Decrease' },
                  ]}
                />
              </div>
            </div>
            <div className="field">
              <label>How entries combine</label>
              <Segmented
                value={aggregation}
                onChange={setAggregation}
                options={[
                  { value: 'latest', label: 'Latest value' },
                  { value: 'sum', label: 'Sum / total' },
                ]}
              />
            </div>
            <div className="row gap-16">
              <div className="field grow">
                <label>Start value</label>
                <input className="input tnum" type="number" inputMode="decimal" value={startValue} onChange={(e) => setStartValue(e.target.value)} placeholder="0" />
              </div>
              <div className="field grow">
                <label>Decimals</label>
                <input className="input tnum" type="number" min="0" max="6" value={scale} onChange={(e) => setScale(e.target.value)} />
              </div>
            </div>
            <div className="field">
              <label>Target date</label>
              <input className="input" type="date" value={targetDate} onChange={(e) => setTargetDate(e.target.value)} />
            </div>
            <div className="field">
              <label>Quick-log presets</label>
              <PresetEditor presets={presets} onChange={setPresets} unit={unit.trim()} />
            </div>
          </>
        )}

        {kind === 'average' && (
          <>
            <div className="row gap-16">
              <div className="field grow">
                <label>Unit</label>
                <input className="input" value={unit} onChange={(e) => setUnit(e.target.value)} placeholder="hrs, kg…" />
              </div>
              <div className="field grow">
                <label>Decimals</label>
                <input className="input tnum" type="number" min="0" max="6" value={scale} onChange={(e) => setScale(e.target.value)} />
              </div>
            </div>
            <div className="field">
              <label>Average over</label>
              <Segmented
                value={period}
                onChange={setPeriod}
                options={[
                  { value: 'day', label: 'Day' },
                  { value: 'week', label: 'Week' },
                  { value: 'month', label: 'Month' },
                  { value: 'rolling', label: 'Rolling' },
                ]}
              />
              {period === 'rolling' && (
                <input
                  className="input tnum"
                  type="number"
                  min="1"
                  max="365"
                  value={rollingWindowDays}
                  onChange={(e) => setRollingWindowDays(e.target.value)}
                  style={{ marginTop: 8, maxWidth: 140 }}
                  placeholder="days"
                />
              )}
            </div>
            <div className="row gap-16">
              <div className="field grow">
                <label>Show</label>
                <Segmented
                  value={scope}
                  onChange={setScope}
                  options={[
                    { value: 'current', label: 'Current' },
                    { value: 'overall', label: 'Overall' },
                  ]}
                />
              </div>
              <div className="field grow">
                <label>Goal average (optional)</label>
                <input className="input tnum" type="number" inputMode="decimal" value={avgTarget} onChange={(e) => setAvgTarget(e.target.value)} />
              </div>
            </div>
            <div className="field">
              <label>Quick-log presets</label>
              <PresetEditor presets={presets} onChange={setPresets} unit={unit.trim()} />
            </div>
          </>
        )}

        {kind === 'project' && (
          <>
            <div className="field">
              <label>Milestones</label>
              <div className="stack" style={{ gap: 6 }}>
                {milestones.map((m, i) => (
                  <div className="row" key={i} style={{ gap: 8 }}>
                    <span className="grow">{m}</span>
                    <button className="btn btn-icon btn-ghost" onClick={() => setMilestones((arr) => arr.filter((_, j) => j !== i))} aria-label="Remove">
                      <X size={15} />
                    </button>
                  </div>
                ))}
                <div className="row" style={{ gap: 8 }}>
                  <input
                    className="input"
                    value={msInput}
                    onChange={(e) => setMsInput(e.target.value)}
                    onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), addMilestone())}
                    placeholder="Add a milestone"
                  />
                  <button className="btn" onClick={addMilestone} disabled={!msInput.trim()}>
                    <Plus size={16} />
                  </button>
                </div>
              </div>
            </div>
            <div className="field">
              <label>Target date</label>
              <input className="input" type="date" value={targetDate} onChange={(e) => setTargetDate(e.target.value)} />
            </div>
          </>
        )}

        {kind === 'logbook' && (
          <p className="tiny muted" style={{ margin: 0 }}>
            A logbook is a running, timestamped record about one thing — a garden, a car, a project diary. Write as many
            entries a day as you like; they read newest-first as a timeline.
          </p>
        )}

        {CONNECTABLE.includes(kind) && (
          <div className="field">
            <label>Auto-track from a lexicon</label>
            {!connection ? (
              <button
                className="chip chip-ghost"
                type="button"
                onClick={() => setConnection({ metric: 'count', dateField: 'createdAt' })}
              >
                <Zap size={13} /> Connect a collection
              </button>
            ) : (
              <div className="stack" style={{ gap: 12 }}>
                <ConnectionForm value={connection} onChange={setConnection} scale={Math.max(0, Math.min(6, Number(scale) || 0))} />
                <button className="chip chip-ghost" type="button" onClick={() => setConnection(null)}>
                  <X size={13} /> Remove connection (log manually)
                </button>
              </div>
            )}
            <p className="tiny muted" style={{ marginTop: 6 }}>
              Pull data automatically from another record type in your PDS instead of logging by hand.
            </p>
          </div>
        )}

        <div className="field">
          <label>Visibility</label>
          <Segmented
            value={visibility}
            onChange={setVisibility}
            options={[
              { value: 'unlisted', label: 'Unlisted' },
              { value: 'public', label: 'Public' },
            ]}
          />
          <p className="tiny muted" style={{ marginTop: 2 }}>
            Every AT Protocol record is public. “Unlisted” keeps this tracker out of the app’s social features; it doesn’t make it private.
          </p>
        </div>
      </div>
    </Sheet>
  )
}

import { useState } from 'react'
import { motion } from 'motion/react'
import { Check, X, Plus, Minus, Zap } from 'lucide-react'
import TrackerGlyph from './TrackerGlyph.jsx'
import ProgressRing from './ProgressRing.jsx'
import { SUBSTRATE_META, substrateStyle, substrateOf, inputMethodOf } from '../constants/kinds.js'
import { openDetail, openLogComposer, openFormComposer } from '../state/uiStore.js'
import {
  logNumber,
  clearDay,
  toggleMilestone,
  tapToggle,
  stepCounter,
  projectPercent,
  projectMilestoneStatus,
} from '../state/trackerStore.js'
import { todayLocalDate } from '../services/trackerService.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fromStored, toStored } from '../utils/scale.js'
import { formatNum, relativeTime, pluralize } from '../utils/format.js'
import {
  todayState,
  habitStreak,
  habitPeriod,
  lastNPeriods,
  PERIOD_LABEL,
  todayValueScaled,
} from '../utils/metrics.js'

// Stop a control's click from bubbling to the card (which opens detail).
const stop = (e) => e.stopPropagation()
// Wrap a click handler so it stops propagation, then runs.
const act = (fn) => (e) => {
  e.stopPropagation()
  fn(e)
}
const clamp01 = (n) => Math.max(0, Math.min(1, Number(n) || 0))

export default function TrackerCard({ tracker, entries = [] }) {
  const substrate = substrateOf(tracker)
  const archived = !!tracker.value?.archivedAt
  return (
    <motion.div
      layout
      initial={{ opacity: 0, y: 10 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, scale: 0.97 }}
      transition={{ duration: 0.26, ease: [0.22, 1, 0.36, 1] }}
      className={`tcard${archived ? ' archived' : ''}`}
      style={substrateStyle(substrate)}
      onClick={() => openDetail(tracker.uri)}
      role="button"
      tabIndex={0}
      // Only when the card ITSELF is focused — keydown bubbles from the inner
      // inputs/buttons (toggle check, quick-log field) and must not hijack them.
      onKeyDown={(e) => e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openDetail(tracker.uri))}
    >
      <div className="tcard-head">
        <div className="tcard-icon">
          <TrackerGlyph icon={tracker.value?.icon} substrate={substrate} size={19} />
        </div>
        <div className="tcard-title">
          <div className="tcard-name">{tracker.value?.name || 'Untitled'}</div>
          <div className="tcard-kind">
            {SUBSTRATE_META[substrate]?.label || substrate}
            {tracker.value?.connection?.collection && (
              <span className="conn-pip" title={`Auto-tracked from ${tracker.value.connection.collection}`}>
                <Zap size={11} /> auto
              </span>
            )}
          </div>
        </div>
        <span
          className={`vis-dot${tracker.value?.visibility === 'public' ? ' public' : ''}`}
          title={tracker.value?.visibility === 'public' ? 'Public' : 'Unlisted'}
        />
      </div>

      {substrate === 'number' && <NumberBody tracker={tracker} entries={entries} />}
      {substrate === 'list' && <ListBody tracker={tracker} entries={entries} />}
      {substrate === 'dataset' && <StructuredBody tracker={tracker} entries={entries} />}
      {substrate === 'project' && <ProjectBody tracker={tracker} />}
    </motion.div>
  )
}

// Compact goal peek shared by all bodies. Renders NOTHING for a goalless tracker
// (deriveGoalStatus type==='none' → the R12 sentinel), never a false "complete".
function GoalPeek({ status }) {
  if (!status || status.type === 'none') return null
  if (status.indeterminate) {
    return <div className="goal-peek tiny muted">Goal · loading…</div>
  }
  return (
    <div className="goal-peek">
      {status.progress != null && (
        <div className="progress">
          <div className="progress-bar" style={{ width: `${Math.round(clamp01(status.progress) * 100)}%` }} />
        </div>
      )}
      <span className={`goal-peek-label${status.met ? ' met' : ''}`}>
        {status.met && <Check size={12} strokeWidth={3} />}
        {status.label}
      </span>
    </div>
  )
}

// ---- Number ----

function NumberBody({ tracker, entries }) {
  const method = inputMethodOf(tracker) || 'value'
  if (method === 'toggle') return <ToggleBody tracker={tracker} entries={entries} />
  if (method === 'counter') return <CounterBody tracker={tracker} entries={entries} />
  return <MeasureBody tracker={tracker} entries={entries} method={method} />
}

function ToggleBody({ tracker, entries }) {
  const status = deriveGoalStatus(tracker, entries)
  const period = habitPeriod(tracker)
  const state = todayState(entries, period, 1)
  const done = state === 'hit'
  const missed = state === 'miss'
  const streak = habitStreak(entries, period, 1)
  const days = lastNPeriods(entries, period, 7, 1)
  const loggedToday = todayValueScaled(entries) !== undefined
  const onCheck = act(() => tapToggle(tracker, entries))
  return (
    <div className="stack" style={{ gap: 8 }}>
      <div className="habit-row">
        <motion.button
          type="button"
          className={`habit-check${done ? ' done' : ''}${missed ? ' miss' : ''}`}
          whileTap={{ scale: 0.85 }}
          onClick={onCheck}
          aria-label={done ? 'Logged. Tap to clear' : 'Mark done today'}
        >
          {done ? (
            <motion.span
              key="done"
              initial={{ scale: 0, opacity: 0 }}
              animate={{ scale: 1, opacity: 1 }}
              transition={{ type: 'spring', stiffness: 520, damping: 20 }}
              style={{ display: 'inline-flex' }}
            >
              <Check size={24} strokeWidth={2.6} />
            </motion.span>
          ) : missed ? (
            <X size={22} strokeWidth={2.4} />
          ) : (
            <Check size={22} />
          )}
        </motion.button>
        <div className="habit-meta">
          <div className="streak">
            <span className="streak-num tnum">{streak}</span>
            <span className="streak-label">{PERIOD_LABEL[period]} streak</span>
          </div>
          <div className="daystrip">
            {days.map((d) => (
              <div
                key={d.key}
                className={`daycell${d.state === 'hit' ? ' hit' : d.state === 'partial' ? ' partial' : d.state === 'miss' ? ' miss' : ''}${d.current ? ' today' : ''}`}
                title={d.key}
              />
            ))}
          </div>
        </div>
      </div>
      <div className="habit-mini-actions">
        {loggedToday ? (
          <button className="linklike" onClick={act(() => clearDay(tracker))}>
            Clear today
          </button>
        ) : (
          <button className="linklike" onClick={act(() => logNumber(tracker, 0))}>
            Mark missed
          </button>
        )}
        {tracker.value?.polarity === 'bad' && <span className="tiny muted">avoid-it habit</span>}
      </div>
      {/* streak goals already surface as the streak header above */}
      {status.type !== 'streak' && <GoalPeek status={status} />}
    </div>
  )
}

function CounterBody({ tracker, entries }) {
  const status = deriveGoalStatus(tracker, entries)
  const v = tracker.value || {}
  const scale = v.scale || 0
  const step = Math.max(1, Number(v.entry?.step) || 1)
  const todayS = todayValueScaled(entries) || 0
  const today = fromStored(todayS, scale)
  const dec = act(() => stepCounter(tracker, -toStored(step, scale)))
  const inc = act(() => stepCounter(tracker, toStored(step, scale)))
  return (
    <div className="stack" style={{ gap: 10 }}>
      <div className="row spread" style={{ alignItems: 'center' }}>
        <div className="metric">
          <span className="metric-value tnum">{formatNum(today)}</span>
          <span className="metric-unit">{v.unit || 'today'}</span>
        </div>
        <div className="stepper" onClick={stop}>
          <button type="button" onClick={dec} disabled={todayS <= 0} aria-label="Decrease">
            <Minus size={18} />
          </button>
          <button type="button" onClick={inc} aria-label="Increase">
            <Plus size={18} />
          </button>
        </div>
      </div>
      {status.type !== 'streak' && <GoalPeek status={status} />}
    </div>
  )
}

function MeasureBody({ tracker, entries, method }) {
  const status = deriveGoalStatus(tracker, entries)
  const v = tracker.value || {}
  const scale = v.scale || 0
  const unit = v.unit || status.unit || ''
  const [input, setInput] = useState('')
  const current = status.current

  const submit = () => {
    if (input === '') return
    const n = Number(input)
    if (Number.isNaN(n)) return
    logNumber(tracker, toStored(n, scale))
    setInput('')
  }

  return (
    <div className="stack" style={{ gap: 10 }}>
      <div className="row spread" style={{ alignItems: 'flex-end' }}>
        <div className="metric">
          <span className="metric-value tnum">{current != null ? formatNum(current) : '—'}</span>
          <span className="metric-unit">{unit}</span>
        </div>
      </div>
      <GoalPeek status={status} />
      <div className="quick-log">
        <input
          className="log-input tnum"
          type="number"
          inputMode="decimal"
          placeholder={method === 'rating' ? 'rating' : method === 'timer' ? 'duration' : "today's value"}
          value={input}
          onClick={stop}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && submit()}
        />
        <button className="log-btn" onClick={act(submit)} disabled={input === ''}>
          Log
        </button>
      </div>
    </div>
  )
}

// ---- List ----

function ListBody({ tracker, entries }) {
  const status = deriveGoalStatus(tracker, entries)
  const method = inputMethodOf(tracker)
  const last = entries.length ? entries[entries.length - 1] : null
  const today = entries.filter((e) => e.value?.date === todayLocalDate()).length
  const isChoice = method === 'choice'
  const write = () => (isChoice ? openDetail(tracker.uri) : openLogComposer(tracker.uri))
  return (
    <div className="stack" style={{ gap: 8 }}>
      {last ? (
        <div className="logbook-peek">
          {last.value?.title && <div className="logbook-peek-title truncate">{last.value.title}</div>}
          <div className="logbook-peek-text">{last.value?.choice || last.value?.note || ''}</div>
          <div className="tiny muted" style={{ marginTop: 4 }}>
            {relativeTime(last.value?.createdAt)} · {pluralize(entries.length, 'entry', 'entries')}
          </div>
        </div>
      ) : (
        <div className="small muted">No entries yet — tap to add the first one.</div>
      )}
      <div className="habit-mini-actions">
        <button className="linklike" onClick={act(write)}>
          {isChoice ? 'Log a choice' : 'Write an entry'}
        </button>
        {today > 0 && <span className="tiny muted">{today} today</span>}
      </div>
      <GoalPeek status={status} />
    </div>
  )
}

// ---- Dataset (structured) ----

function summarizeRow(entry, fields) {
  const fvs = entry.value?.fields || []
  if (!fvs.length) return entry.value?.note || '—'
  return fvs
    .slice(0, 3)
    .map((fv) => {
      const f = fields.find((x) => x.key === fv.key)
      const label = f?.label || fv.key
      const val = fv.choice ?? fv.text ?? (fv.value != null ? fromStored(fv.value, f?.scale || 0) : '')
      return `${label}: ${val}`
    })
    .join(' · ')
}

function StructuredBody({ tracker, entries }) {
  const status = deriveGoalStatus(tracker, entries)
  const fields = tracker.value?.fields || []
  const last = entries.length ? entries[entries.length - 1] : null
  return (
    <div className="stack" style={{ gap: 8 }}>
      {last ? (
        <div className="logbook-peek">
          <div className="logbook-peek-text truncate">{summarizeRow(last, fields)}</div>
          <div className="tiny muted" style={{ marginTop: 4 }}>
            {relativeTime(last.value?.createdAt)} · {pluralize(entries.length, 'row', 'rows')}
          </div>
        </div>
      ) : (
        <div className="small muted">No rows yet — tap to add the first one.</div>
      )}
      <div className="habit-mini-actions">
        <button className="linklike" onClick={act(() => openFormComposer(tracker.uri))}>
          Add a row
        </button>
      </div>
      <GoalPeek status={status} />
    </div>
  )
}

// ---- Project ----

function ProjectBody({ tracker }) {
  const rows = projectMilestoneStatus(tracker)
  const pp = projectPercent(tracker)
  const pct = pp.percent
  const next = rows.find((r) => !r.done && !r.broken)
  const doneCount = rows.filter((r) => r.done).length

  return (
    <div className="stack" style={{ gap: 12 }}>
      <div className="proj-row">
        <ProgressRing value={pp.indeterminate ? 0 : pct} size={52} stroke={5}>
          <span className="pct tnum" style={{ fontSize: '0.78rem' }}>
            {pp.indeterminate ? '—' : `${Math.round(pct * 100)}%`}
          </span>
        </ProgressRing>
        <div className="next-ms">
          {next ? (
            <>
              <div className="next-ms-label">Next</div>
              <div className="next-ms-title">{next.title}</div>
            </>
          ) : (
            <>
              <div className="next-ms-label">Status</div>
              <div className="next-ms-title secondary">{rows.length ? 'All milestones done' : 'No milestones yet'}</div>
            </>
          )}
        </div>
        {/* Only manual milestones can be checked off — toggleMilestone refuses linked rows. */}
        {next && !next.linked && (
          <motion.button
            type="button"
            className="ms-check"
            whileTap={{ scale: 0.85 }}
            onClick={act(() => toggleMilestone(tracker, next.id))}
            aria-label="Complete milestone"
          >
            <Check size={15} strokeWidth={3} />
          </motion.button>
        )}
      </div>
      <div className="tcard-foot">
        <span>
          {doneCount}/{rows.length} milestones
        </span>
      </div>
    </div>
  )
}

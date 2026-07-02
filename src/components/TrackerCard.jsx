import { useState } from 'react'
import { motion } from 'motion/react'
import { Check, X, Plus, Zap } from 'lucide-react'
import TrackerGlyph from './TrackerGlyph.jsx'
import ProgressRing from './ProgressRing.jsx'
import Sparkline from './Sparkline.jsx'
import { KIND_META, kindStyle } from '../constants/kinds.js'
import { openDetail } from '../state/uiStore.js'
import { logValue, clearDay, toggleMilestone, tapHabit, untapHabit } from '../state/trackerStore.js'
import { projectPercent } from '../services/trackerService.js'
import { fromStored, toStored } from '../utils/scale.js'
import { targetPace, projectPace } from '../utils/pace.js'
import { formatNum, relativeTime, pluralize } from '../utils/format.js'
import {
  todayState,
  habitStreak,
  habitPeriod,
  habitTarget,
  habitMultiPerDay,
  periodProgress,
  lastNPeriods,
  PERIOD_LABEL,
  PERIOD_THIS,
  targetCurrentScaled,
  meanScaled,
  recentValues,
  todayValueScaled,
  entriesInScope,
} from '../utils/metrics.js'

// Stop a control's click from bubbling to the card (which opens detail).
const stop = (e) => e.stopPropagation()
// Wrap a click handler so it stops propagation, then runs.
const act = (fn) => (e) => {
  e.stopPropagation()
  fn(e)
}

export default function TrackerCard({ tracker, entries = [] }) {
  const kind = tracker.kind
  const archived = !!tracker.value?.archivedAt
  return (
    <motion.div
      layout
      initial={{ opacity: 0, y: 10 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, scale: 0.97 }}
      transition={{ duration: 0.26, ease: [0.22, 1, 0.36, 1] }}
      className={`tcard${archived ? ' archived' : ''}`}
      style={kindStyle(kind)}
      onClick={() => openDetail(tracker.uri)}
      role="button"
      tabIndex={0}
      onKeyDown={(e) => (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openDetail(tracker.uri))}
    >
      <div className="tcard-head">
        <div className="tcard-icon">
          <TrackerGlyph icon={tracker.value?.icon} kind={kind} size={19} />
        </div>
        <div className="tcard-title">
          <div className="tcard-name">{tracker.value?.name || 'Untitled'}</div>
          <div className="tcard-kind">
            {KIND_META[kind]?.label || kind}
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

      {kind === 'habit' && <HabitBody tracker={tracker} entries={entries} />}
      {kind === 'target' && <TargetBody tracker={tracker} entries={entries} />}
      {kind === 'average' && <AverageBody tracker={tracker} entries={entries} />}
      {kind === 'project' && <ProjectBody tracker={tracker} />}
      {kind === 'logbook' && <LogbookBody tracker={tracker} entries={entries} />}
    </motion.div>
  )
}

function LogbookBody({ tracker, entries }) {
  const last = entries.length ? entries[entries.length - 1] : null
  const today = entries.filter((e) => e.value?.date === localTodayKey()).length
  return (
    <div className="stack" style={{ gap: 8 }}>
      {last ? (
        <div className="logbook-peek">
          {last.value?.title && <div className="logbook-peek-title truncate">{last.value.title}</div>}
          <div className="logbook-peek-text">{last.value?.note || ''}</div>
          <div className="tiny muted" style={{ marginTop: 4 }}>
            {relativeTime(last.value?.createdAt)} · {pluralize(entries.length, 'entry', 'entries')}
          </div>
        </div>
      ) : (
        <div className="small muted">No entries yet — tap to write the first one.</div>
      )}
      <div className="habit-mini-actions">
        <button className="linklike" onClick={act(() => openDetail(tracker.uri))}>
          Write an entry
        </button>
        {today > 0 && <span className="tiny muted">{today} today</span>}
      </div>
    </div>
  )
}

// Local civil date (matches trackerService.todayLocalDate; toISOString is UTC).
function localTodayKey() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

function HabitBody({ tracker, entries }) {
  const period = habitPeriod(tracker)
  const target = habitTarget(tracker)
  const multi = habitMultiPerDay(tracker)
  const showCount = multi || target > 1
  const state = todayState(entries, period, target)
  const done = state === 'hit'
  const missed = state === 'miss'
  const streak = habitStreak(entries, period, target)
  const days = lastNPeriods(entries, period, 7, target)
  const { count } = periodProgress(entries, period, target)
  const today = todayValueScaled(entries)
  const loggedToday = today !== undefined
  // Once-a-day habits toggle; multi-per-day habits add. tapHabit encapsulates
  // this so a tap never removes a completion just because the goal is met.
  const onCheck = act(() => tapHabit(tracker, entries))
  const progressLabel = target > 1 ? `${count}/${target} ${PERIOD_THIS[period]}` : `${count} ${PERIOD_THIS[period]}`
  return (
    <div className="stack" style={{ gap: 8 }}>
      <div className="habit-row">
        <motion.button
          type="button"
          className={`habit-check${done ? ' done' : ''}${missed ? ' miss' : ''}`}
          whileTap={{ scale: 0.85 }}
          onClick={onCheck}
          aria-label={done ? (multi ? 'Log another' : 'Logged. Tap to clear') : multi ? 'Log one' : 'Mark done today'}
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
          ) : multi ? (
            <Plus size={22} strokeWidth={2.6} />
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
                title={showCount ? `${d.key} · ${d.count}/${target}` : d.key}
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
          <button className="linklike" onClick={act(() => logValue(tracker, 0))}>
            Mark missed
          </button>
        )}
        {multi && today > 0 && (
          <button className="linklike" onClick={act(() => untapHabit(tracker, entries))}>
            Remove one
          </button>
        )}
        {showCount && <span className="tiny muted">{progressLabel}</span>}
        {tracker.value?.polarity === 'bad' && <span className="tiny muted">avoid-it habit</span>}
      </div>
    </div>
  )
}

function targetFraction(current, start, target, direction) {
  const denom = direction === 'increase' ? target - start : start - target
  const numer = direction === 'increase' ? current - start : start - current
  if (denom === 0) return current >= target ? 1 : 0
  return Math.max(0, Math.min(1, numer / denom))
}

function TargetBody({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const isSum = v.aggregation === 'sum'
  const [input, setInput] = useState('')

  const curS = targetCurrentScaled(entries, v.aggregation, v.startValue || 0)
  const cur = fromStored(curS, scale)
  const target = fromStored(v.targetValue || 0, scale)
  const start = fromStored(v.startValue || 0, scale)
  const frac = targetFraction(cur, start, target, v.direction || 'increase')
  const pace = targetPace({
    startValue: start,
    targetValue: target,
    startDate: v.startDate,
    targetDate: v.targetDate,
    direction: v.direction || 'increase',
    current: cur,
  })
  const todayS = todayValueScaled(entries) || 0

  const addToToday = (incReal) => logValue(tracker, todayS + toStored(incReal, scale))
  const setToday = (valReal) => logValue(tracker, toStored(valReal, scale))
  const submit = () => {
    if (input === '') return
    const n = Number(input)
    if (Number.isNaN(n)) return
    isSum ? addToToday(n) : setToday(n)
    setInput('')
  }

  return (
    <div className="stack" style={{ gap: 10 }}>
      <div className="row spread" style={{ alignItems: 'flex-end' }}>
        <div>
          <div className="metric">
            <span className="metric-value tnum">{formatNum(cur)}</span>
            <span className="metric-unit">{v.unit || ''}</span>
          </div>
          <div className="metric-sub">
            of {formatNum(target)} {v.unit || ''}
          </div>
        </div>
        {pace.hasPace && (
          <span className={`pace-chip ${pace.onPace ? 'on' : 'off'}`}>{pace.onPace ? 'on track' : 'behind'}</span>
        )}
      </div>
      <div className="progress">
        <div className="progress-bar" style={{ width: `${Math.round(frac * 100)}%` }} />
      </div>
      <div className="quick-log">
        <input
          className="log-input tnum"
          type="number"
          inputMode="decimal"
          placeholder={isSum ? 'add amount' : "today's value"}
          value={input}
          onClick={stop}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && submit()}
        />
        <button className="log-btn" onClick={act(submit)} disabled={input === ''}>
          {isSum ? 'Add' : 'Log'}
        </button>
      </div>
      {isSum && (
        <div className="quick-chips">
          {[1, 5, 10].map((n) => (
            <button key={n} className="quick-chip" onClick={act(() => addToToday(n))}>
              +{n}
            </button>
          ))}
        </div>
      )}
    </div>
  )
}

function AverageBody({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const [input, setInput] = useState('')

  const scoped = entriesInScope(entries, v)
  const mean = fromStored(meanScaled(scoped), scale)
  const target = v.target != null ? fromStored(v.target, scale) : null
  const pts = recentValues(entries, 16).map((s) => fromStored(s, scale))

  const submit = () => {
    if (input === '') return
    const n = Number(input)
    if (Number.isNaN(n)) return
    logValue(tracker, toStored(n, scale))
    setInput('')
  }

  return (
    <div className="stack" style={{ gap: 10 }}>
      <div className="row spread" style={{ alignItems: 'flex-end' }}>
        <div>
          <div className="metric">
            <span className="metric-value tnum">{formatNum(Math.round(mean * 100) / 100)}</span>
            <span className="metric-unit">{v.unit || ''}</span>
          </div>
          <div className="metric-sub">
            {v.scope === 'current' ? 'current' : 'overall'} avg · {v.period}
          </div>
        </div>
        {target != null && <span className="chip">goal {formatNum(target)}</span>}
      </div>
      {pts.length > 1 && (
        <div>
          <Sparkline points={pts} goal={target != null ? target : undefined} />
        </div>
      )}
      <div className="quick-log">
        <input
          className="log-input tnum"
          type="number"
          inputMode="decimal"
          placeholder="today's value"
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

function ProjectBody({ tracker }) {
  const v = tracker.value || {}
  const ms = v.milestones || []
  const pct = projectPercent(v)
  const next = ms.find((m) => !m.done)
  const done = ms.filter((m) => m.done).length
  const pace = projectPace({ startDate: v.startDate, targetDate: v.targetDate, actualPct: pct })

  return (
    <div className="stack" style={{ gap: 12 }}>
      <div className="proj-row">
        <ProgressRing value={pct} size={52} stroke={5}>
          <span className="pct tnum" style={{ fontSize: '0.78rem' }}>
            {Math.round(pct * 100)}%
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
              <div className="next-ms-title secondary">{ms.length ? 'All milestones done' : 'No milestones yet'}</div>
            </>
          )}
        </div>
        {next && (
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
          {done}/{ms.length} milestones
        </span>
        {pace.hasPace && (
          <span className={`pace-chip ${pace.onPace ? 'on' : 'off'}`} style={{ marginLeft: 'auto' }}>
            {pace.onPace ? 'on track' : 'behind'}
          </span>
        )}
      </div>
    </div>
  )
}

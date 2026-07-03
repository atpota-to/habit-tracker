import { inputMethodOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, dayLabel } from '../utils/format.js'
import Heatmap from './Heatmap.jsx'
import Sparkline from './Sparkline.jsx'
import {
  habitStreak,
  habitPeriod,
  habitTarget,
  successCount,
  loggedPeriodCount,
  todayValueScaled,
  meanScaled,
  recentValues,
  heatmapDays,
  PERIOD_LABEL,
} from '../utils/metrics.js'

const round2 = (n) => Math.round(n * 100) / 100
const round3 = (n) => Math.round(n * 1000) / 1000

// ---- small shared presentational bits (reused across the detail bodies) ----

export function Stat({ val, label }) {
  return (
    <div className="stat">
      <div className="stat-val tnum">{val}</div>
      <div className="stat-label">{label}</div>
    </div>
  )
}

export function RecentList({ entries, scale, unit }) {
  if (!entries.length) return null
  return (
    <div>
      <div className="small muted" style={{ marginBottom: 6 }}>
        Recent
      </div>
      <div className="ms-list">
        {entries.map((e) => (
          <div key={e.rkey || e.value.date} className="ms-item">
            <span className="ms-text small secondary">{dayLabel(e.value.date)}</span>
            <span className="tnum strong">
              {formatNum(round3(fromStored(e.value.value || 0, scale)))}
              {unit ? ` ${unit}` : ''}
            </span>
          </div>
        ))}
      </div>
    </div>
  )
}

// A tracker's goal summary. Renders NOTHING for a no-goal (open) tracker (R12).
// Shared by every substrate's detail body.
export function GoalStatus({ status }) {
  if (!status || status.type === 'none') return null
  if (status.indeterminate) {
    return <div className="goal-line indeterminate small muted">Goal — waiting for data…</div>
  }
  const pct = status.progress != null ? Math.round(status.progress * 100) : null
  return (
    <div className={`goal-line${status.met ? ' met' : ''}`}>
      <div className="row spread">
        <span className="small strong">{status.met ? 'Goal met ✓' : 'Goal'}</span>
        {status.label ? <span className="small secondary tnum">{status.label}</span> : null}
      </div>
      {pct != null && (
        <div className="progress">
          <div className="progress-bar" style={{ width: `${pct}%` }} />
        </div>
      )}
    </div>
  )
}

// ---- per-input-method bodies ----

function ToggleBody({ tracker, entries }) {
  const period = habitPeriod(tracker)
  const target = habitTarget(tracker)
  const streak = habitStreak(entries, period, target)
  const done = successCount(entries, period, target)
  const total = loggedPeriodCount(entries, period)
  const rate = total ? Math.round((done / total) * 100) : 0
  const unit = PERIOD_LABEL[period]
  return (
    <div className="stack">
      <div className="detail-stats">
        <Stat val={streak} label={`${unit} streak`} />
        <Stat val={done} label={`${unit}s done`} />
        <Stat val={`${rate}%`} label="success" />
      </div>
      <div>
        <div className="row spread" style={{ marginBottom: 8 }}>
          <span className="small muted">Last 14 weeks</span>
          <span className="heatmap-legend">
            less <span className="hm-cell" /> <span className="hm-cell" style={{ background: 'var(--k)' }} /> more
          </span>
        </div>
        <Heatmap days={heatmapDays(entries, 14)} />
      </div>
    </div>
  )
}

function CounterBody({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const today = todayValueScaled(entries)
  const todayReal = today != null ? fromStored(today, scale) : 0
  const total = fromStored(
    (entries || []).reduce((s, e) => s + (Number(e.value?.value) || 0), 0),
    scale,
  )
  const days = new Set((entries || []).map((e) => e.value?.date)).size
  const recent = [...entries].slice(-8).reverse()
  return (
    <div className="stack">
      <div className="detail-stats">
        <Stat val={formatNum(round2(todayReal))} label="today" />
        <Stat val={formatNum(round2(total))} label="total" />
        <Stat val={days} label={days === 1 ? 'day' : 'days'} />
      </div>
      <Heatmap days={heatmapDays(entries, 14)} />
      <RecentList entries={recent} scale={scale} unit={v.unit} />
    </div>
  )
}

function ValueBody({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const last = entries.length ? entries[entries.length - 1] : null
  const latest = last ? fromStored(last.value?.value || 0, scale) : null
  const pts = recentValues(entries, 30).map((s) => fromStored(s, scale))
  const recent = [...entries].slice(-8).reverse()
  return (
    <div className="stack">
      <div className="metric">
        <span className="metric-value tnum">{latest != null ? formatNum(round2(latest)) : '—'}</span>
        {v.unit ? <span className="metric-unit">{v.unit}</span> : null}
      </div>
      {pts.length > 1 && <Sparkline points={pts} height={64} />}
      <RecentList entries={recent} scale={scale} unit={v.unit} />
    </div>
  )
}

function RatingBody({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const today = todayValueScaled(entries)
  const todayReal = today != null ? fromStored(today, scale) : null
  const avg = fromStored(meanScaled(entries), scale)
  const pts = recentValues(entries, 30).map((s) => fromStored(s, scale))
  const recent = [...entries].slice(-8).reverse()
  return (
    <div className="stack">
      <div className="detail-stats">
        <Stat val={todayReal != null ? formatNum(round2(todayReal)) : '—'} label="today" />
        <Stat val={entries.length ? formatNum(round2(avg)) : '—'} label="average" />
        <Stat val={entries.length} label={entries.length === 1 ? 'log' : 'logs'} />
      </div>
      {pts.length > 1 && <Sparkline points={pts} height={64} />}
      <RecentList entries={recent} scale={scale} unit={v.unit} />
    </div>
  )
}

function TimerBody({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const unit = v.unit || 'min'
  const total = fromStored(
    (entries || []).reduce((s, e) => s + (Number(e.value?.value) || 0), 0),
    scale,
  )
  const days = new Set((entries || []).map((e) => e.value?.date)).size
  const avg = days ? total / days : 0
  const pts = recentValues(entries, 30).map((s) => fromStored(s, scale))
  const recent = [...entries].slice(-8).reverse()
  return (
    <div className="stack">
      <div className="detail-stats">
        <Stat val={formatNum(round2(total))} label={`${unit} total`} />
        <Stat val={formatNum(round2(avg))} label={`${unit}/day`} />
        <Stat val={days} label={days === 1 ? 'day' : 'days'} />
      </div>
      {pts.length > 1 && <Sparkline points={pts} height={64} />}
      <RecentList entries={recent} scale={scale} unit={unit} />
    </div>
  )
}

// Unified Number detail body — dispatches on input method, with the goal status
// derived from the pure engine (renders nothing when there's no goal).
export default function NumberDetail({ tracker, entries }) {
  const method = inputMethodOf(tracker) || 'value'
  const status = deriveGoalStatus(tracker, entries)
  return (
    <div className="stack">
      <GoalStatus status={status} />
      {method === 'toggle' && <ToggleBody tracker={tracker} entries={entries} />}
      {method === 'counter' && <CounterBody tracker={tracker} entries={entries} />}
      {method === 'rating' && <RatingBody tracker={tracker} entries={entries} />}
      {method === 'timer' && <TimerBody tracker={tracker} entries={entries} />}
      {(method === 'value' || !['toggle', 'counter', 'rating', 'timer'].includes(method)) && (
        <ValueBody tracker={tracker} entries={entries} />
      )}
    </div>
  )
}

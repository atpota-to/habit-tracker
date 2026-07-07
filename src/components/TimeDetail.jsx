import { useState, useEffect, useMemo } from 'react'
import { Trash2, History, AlertTriangle } from 'lucide-react'
import SwipeRow from './SwipeRow.jsx'
import Segmented from './Segmented.jsx'
import { Stat, GoalStatus } from './NumberDetail.jsx'
import DayTimeline from './charts/DayTimeline.jsx'
import BarChart from './charts/BarChart.jsx'
import DistributionChart from './charts/DistributionChart.jsx'
import { deleteTimeEntry, restoreEntry, useTimerConflicts } from '../state/trackerStore.js'
import { useClock } from '../state/clockStore.js'
import { openTimeEntry, openReconcileTimer } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { habitStreak } from '../utils/metrics.js'
import { dailyDurationTotals, durationByCategory, sessionsForDay, series, withinRange } from '../utils/analytics.js'
import { formatDuration } from '../utils/duration.js'
import { todayLocalDate } from '../services/trackerService.js'
import { SUBSTRATE_META } from '../constants/kinds.js'
import { dayLabel, timeLabel } from '../utils/format.js'

// The Time detail body — chart-first, matching NumberDetail's rhythm: goal
// status → stat row → today's 00–24 session band → a range-controlled
// seconds-per-day bar chart → where-the-time-went distribution → a day-grouped
// session list (tap a row to edit it in the session sheet; swipe or trash to
// delete with undo). Every second-count reads through formatDuration — raw
// numbers only appear on chart axes.

const INITIAL_SESSIONS = 25
const RANGE_DAYS = { week: 7, month: 30, year: 365 }
const RANGE_OPTIONS = [
  { value: 'week', label: 'Week' },
  { value: 'month', label: 'Month' },
  { value: 'year', label: 'Year' },
]

// One session row: mono start–end range + duration reading, the category as a
// small sans pill, and a note peek. The whole row is the edit tap target.
function SessionRow({ tracker, session }) {
  const del = async () => {
    await deleteTimeEntry(tracker, session.entry)
    pushToast('Session deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, session.entry) })
  }
  const edit = () => openTimeEntry(tracker.uri, session.entry.rkey)
  return (
    <div
      className="time-session"
      role="button"
      tabIndex={0}
      onClick={edit}
      onKeyDown={(e) => e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), edit())}
      aria-label={`Edit session — ${formatDuration(session.seconds)}${session.category ? `, ${session.category}` : ''}`}
    >
      <span className="time-session-range tnum">
        {timeLabel(session.startedAt)}–{timeLabel(session.endedAt)}
      </span>
      {session.category && <span className="chip time-session-cat">{session.category}</span>}
      <span className="grow" />
      <span className="time-session-dur tnum">{formatDuration(session.seconds)}</span>
      <button
        type="button"
        className="btn btn-icon btn-ghost danger-text time-session-x"
        onClick={(e) => {
          e.stopPropagation()
          del()
        }}
        aria-label="Delete session"
      >
        <Trash2 size={14} />
      </button>
      {session.note && <span className="time-session-note">{session.note}</span>}
    </div>
  )
}

export default function TimeDetail({ tracker, entries }) {
  const [showAll, setShowAll] = useState(false)
  const [range, setRange] = useState('month')
  useEffect(() => {
    setShowAll(false)
    setRange('month')
  }, [tracker.uri])

  const categories = tracker.value?.categories || []
  const kColor = SUBSTRATE_META.time.color
  const status = deriveGoalStatus(tracker, entries)
  const todayKey = todayLocalDate()
  const hasConflict = useTimerConflicts().some((c) => c.trackerUri === tracker.uri)
  // A clock ticking on THIS tracker → the Today timeline fills it live.
  const { running } = useClock()
  const live = running?.trackerUri === tracker.uri ? { startedAt: running.startedAt, category: running.category } : null

  // Sessions collapse to one summed-seconds entry per day, then ride the same
  // numeric pipeline every other substrate uses (series/streaks, scale 0).
  const daily = useMemo(() => dailyDurationTotals(entries), [entries])
  const todaySecs = daily.find((d) => d.value.date === todayKey)?.value.value || 0
  const weekSecs = useMemo(() => withinRange(daily, 7).reduce((s, d) => s + (d.value.value || 0), 0), [daily])
  const streak = useMemo(() => habitStreak(daily, 'daily', 1), [daily])

  const todaySessions = useMemo(() => sessionsForDay(entries, todayKey), [entries, todayKey])

  const bars = useMemo(
    () =>
      series(daily, { rangeDays: RANGE_DAYS[range] || 30 }).map((p) => ({
        key: p.key,
        label: p.date.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }),
        value: p.value,
      })),
    [daily, range],
  )
  const rangeTotal = bars.reduce((s, b) => s + b.value, 0)

  const dist = useMemo(() => durationByCategory(entries, { rangeDays: RANGE_DAYS[range] || 30 }), [entries, range])
  const hasCategorized = dist.some((d) => d.label != null)

  // Day-grouped session list, newest day first, sessions in start order within
  // the day (the natural timeline read). Paged like ListDetail.
  const { groups, total, truncated } = useMemo(() => {
    const dates = [...new Set((entries || []).map((e) => e.value?.date).filter(Boolean))].sort((a, b) => b.localeCompare(a))
    const groups = []
    let count = 0
    let truncated = false
    for (const d of dates) {
      if (!showAll && count >= INITIAL_SESSIONS) {
        truncated = true // at least one day was withheld — the button has work to do
        break
      }
      const sessions = sessionsForDay(entries, d)
      groups.push({ date: d, sessions, seconds: sessions.reduce((s, x) => s + x.seconds, 0) })
      count += sessions.length
    }
    return { groups, total: (entries || []).length, truncated }
  }, [entries, showAll])

  return (
    <div className="stack">
      {hasConflict && (
        <button type="button" className="reconcile-card" onClick={openReconcileTimer}>
          <AlertTriangle size={16} />
          <span className="reconcile-card-text">A session was stopped on two devices. Pick the official stop time.</span>
          <span className="reconcile-card-cta">Resolve</span>
        </button>
      )}
      <GoalStatus status={status} />
      <div className="detail-stats">
        <Stat val={formatDuration(todaySecs)} label="today" />
        <Stat val={formatDuration(weekSecs)} label="last 7 days" />
        <Stat val={streak} label="day streak" />
      </div>

      <div className="time-detail-panel">
        <div className="time-detail-panel-head">
          <span className="time-detail-panel-k">Today</span>
          <span className="time-detail-panel-v tnum">{formatDuration(todaySecs)}</span>
        </div>
        <DayTimeline sessions={todaySessions} categories={categories} color={kColor} date={todayKey} live={live} />
      </div>

      <Segmented value={range} onChange={setRange} options={RANGE_OPTIONS} />
      <div className="time-detail-panel">
        <div className="time-detail-panel-head">
          <span className="time-detail-panel-k">Logged</span>
          <span className="time-detail-panel-v tnum">{formatDuration(rangeTotal)}</span>
        </div>
        {bars.length > 0 ? (
          <BarChart bars={bars} color={kColor} height={160} />
        ) : (
          <div className="dempty">
            <div className="dempty-k">{entries.length ? 'No time in this range' : 'No data yet'}</div>
            <div className="dempty-s">{entries.length ? 'Try a wider range above.' : 'Start the clock below to log your first session.'}</div>
          </div>
        )}
      </div>

      {hasCategorized && (
        <div className="time-detail-panel">
          <div className="time-detail-panel-head">
            <span className="time-detail-panel-k">By category</span>
          </div>
          <DistributionChart data={dist} color={kColor} valueKey="seconds" format={formatDuration} />
        </div>
      )}

      {entries.length === 0 ? (
        <div className="muted small" style={{ padding: '18px 0', textAlign: 'center' }}>
          No sessions yet. Start the clock below — every session stays in your PDS.
        </div>
      ) : (
        <div className="time-days">
          {groups.map((g) => (
            <div key={g.date} className="time-day">
              <div className="time-day-head">
                <span className="time-day-label">{dayLabel(g.date)}</span>
                <span className="time-day-total tnum">{formatDuration(g.seconds)}</span>
              </div>
              {g.sessions.map((s) => (
                <SwipeRow
                  key={s.rkey}
                  actions={[
                    {
                      icon: <Trash2 size={17} />,
                      label: 'Delete',
                      danger: true,
                      onAction: async () => {
                        await deleteTimeEntry(tracker, s.entry)
                        pushToast('Session deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, s.entry) })
                      },
                    },
                  ]}
                >
                  <SessionRow tracker={tracker} session={s} />
                </SwipeRow>
              ))}
            </div>
          ))}
          {truncated && (
            <button className="btn btn-block" onClick={() => setShowAll(true)}>
              <History size={16} /> Show all {total} sessions
            </button>
          )}
        </div>
      )}
    </div>
  )
}

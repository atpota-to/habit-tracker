import { motion } from 'motion/react'
import { Zap } from 'lucide-react'
import WeekSegments from './instruments/WeekSegments.jsx'
import MiniSpark from './instruments/MiniSpark.jsx'
import { substrateOf, substrateStyle } from '../constants/kinds.js'
import { openDetail } from '../state/uiStore.js'
import { projectMilestoneStatus } from '../state/trackerStore.js'
import { useClock } from '../state/clockStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, formatCompact } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import { dailyDurationTotals, withinRange } from '../utils/analytics.js'
import { todayLocalDate } from '../services/trackerService.js'
import { habitPeriod, habitTarget, habitStreak, lastNPeriods, todayValueScaled, recentValues, PERIOD_LABEL } from '../utils/metrics.js'

// Compact glanceable instrument tile (Trackers home grid): mono name, one
// reading, one micro-viz. Deliberately NO logging affordances — the whole tile
// is one tap target into the detail sheet; logging lives on the hero, the Quick
// Log sheet and the detail entry bar. The substrate tint stays as the thin
// left-edge mark (shared ::before recipe with the old cards).

const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0)

// Dense per-day item counts for the last n LOCAL days (oldest→today) — list/
// dataset entries are many-per-day TID appends, so presence is the signal.
function lastNDayCounts(entries, n = 7) {
  const byDate = new Map()
  for (const e of entries || []) {
    const d = e.value?.date
    if (d) byDate.set(d, (byDate.get(d) || 0) + 1)
  }
  const out = []
  for (let i = n - 1; i >= 0; i--) {
    const d = new Date()
    d.setDate(d.getDate() - i)
    const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
    out.push(byDate.get(key) || 0)
  }
  return out
}

// Milestones → WeekSegments cells: one cell per milestone while it stays
// readable, else a 7-cell proportional fill (partial last cell).
function milestoneCells(rows) {
  if (!rows.length) return []
  if (rows.length <= 14) return rows.map((r) => (r.done ? 1 : 0))
  const frac = rows.filter((r) => r.done).length / rows.length
  return Array.from({ length: 7 }, (_, i) => clamp01(frac * 7 - i))
}

// Reading + micro-viz per substrate. Defensive on empty entries everywhere.
function tileModel(tracker, entries) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}

  if (substrate === 'number') {
    const status = deriveGoalStatus(tracker, entries)
    if (status.type === 'streak' && !status.indeterminate) {
      const period = habitPeriod(tracker)
      const target = habitTarget(tracker)
      const streak = habitStreak(entries, period, target)
      const cells = lastNPeriods(entries, period, 7, target).map((d) =>
        d.state === 'hit' ? 1 : d.state === 'partial' ? 0.5 : 0
      )
      return {
        reading: formatNum(streak),
        unit: `${PERIOD_LABEL[period] || 'day'} streak`,
        viz: <WeekSegments cells={cells} />,
      }
    }
    const scale = v.scale || 0
    const todayS = todayValueScaled(entries)
    // Non-streak goals (reach/range/limit) keep their at-a-glance progress as
    // a thin accent underline — the tile-sized stand-in for the old GoalPeek.
    const goalPct =
      status.type !== 'none' && !status.indeterminate && status.progress != null
        ? clamp01(status.progress) * 100
        : null
    // A cumulative (sum/mean) reach goal's meaningful reading is the CLIMB —
    // "14/24", not today's raw delta (usually "—"). Per-day readings stay
    // today-centric.
    const cumulative =
      status.type === 'reach' &&
      !status.indeterminate &&
      (v.goal?.aggregation === 'sum' || v.goal?.aggregation === 'mean' || v.goal?.basis === 'count') &&
      status.current != null &&
      status.target != null
    return {
      // Compact readings so a big value (a lifetime counter, or a cumulative
      // "12k/50k" reach goal) fits the ~140px 2-col tile instead of overrunning
      // its neighbor. The full value still lives in the detail sheet.
      reading: cumulative
        ? `${formatCompact(status.current)}/${formatCompact(status.target)}`
        : todayS != null
          ? formatCompact(fromStored(todayS, scale))
          : '—',
      unit: v.unit || 'today',
      viz: <MiniSpark points={recentValues(entries, 10).map((n) => fromStored(n, scale))} />,
      goalPct,
    }
  }

  if (substrate === 'time') {
    // Sessions collapse to summed seconds per local day (scale 0); durations
    // always read through formatDuration, never as raw numbers.
    const daily = dailyDurationTotals(entries)
    const todaySecs = daily.find((d) => d.value.date === todayLocalDate())?.value.value || 0
    const weekSecs = withinRange(daily, 7).reduce((s, d) => s + (Number(d.value.value) || 0), 0)
    const status = deriveGoalStatus(tracker, entries)
    const goalPct =
      status.type !== 'none' && !status.indeterminate && status.progress != null
        ? clamp01(status.progress) * 100
        : null
    // 7-day spark including zero days (dailyDurationTotals only has logged days).
    const byDate = new Map(daily.map((d) => [d.value.date, d.value.value]))
    const points = []
    for (let i = 6; i >= 0; i--) {
      const dt = new Date()
      dt.setDate(dt.getDate() - i)
      points.push(byDate.get(todayLocalDate(dt)) || 0)
    }
    return {
      // Reading is TODAY's duration with a short "today" label — the old
      // "4h 42m this week" unit packed a second duration into the tiny unit
      // slot and truncated to "4H 42M THIS…". The 7-day trend is the spark
      // below; the week total lives in the detail sheet.
      reading: formatDuration(todaySecs),
      unit: 'today',
      viz: <MiniSpark points={points} />,
      goalPct,
    }
  }

  if (substrate === 'project') {
    const rows = projectMilestoneStatus(tracker)
    const done = rows.filter((r) => r.done).length
    return {
      reading: `${done}/${rows.length}`,
      unit: 'milestones',
      viz: <WeekSegments cells={milestoneCells(rows)} />,
    }
  }

  // dataset (and, defensively, list): rows logged today + a 7-day activity trail.
  const todayKey = todayLocalDate()
  const todayCount = (entries || []).filter((e) => e.value?.date === todayKey).length
  return {
    reading: formatNum(todayCount),
    unit: substrate === 'dataset' ? 'rows today' : 'today',
    viz: <WeekSegments cells={lastNDayCounts(entries, 7).map((c) => (c > 0 ? 1 : 0))} />,
  }
}

export default function InstrumentTile({ tracker, entries = [] }) {
  const { running } = useClock()
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  const archived = !!v.archivedAt
  const connected = !!v.connection?.collection
  const recording = substrate === 'time' && running?.trackerUri === tracker.uri
  const { reading, unit, viz, goalPct } = tileModel(tracker, entries)

  return (
    <motion.div
      layout
      initial={{ opacity: 0, filter: 'blur(6px)' }}
      animate={{ opacity: 1, filter: 'blur(0px)' }}
      exit={{ opacity: 0, filter: 'blur(4px)' }}
      transition={{ duration: 0.26, ease: [0.22, 1, 0.36, 1] }}
      className={`itile${archived ? ' archived' : ''}`}
      style={substrateStyle(substrate)}
      onClick={() => openDetail(tracker.uri)}
      role="button"
      tabIndex={0}
      aria-label={`${v.name || 'Untitled'} — open details`}
      onKeyDown={(e) => (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openDetail(tracker.uri))}
    >
      <div className="itile-head">
        <span className="itile-name truncate">{v.name || 'Untitled'}</span>
        {recording && (
          // The one signal color marks the live clock; no pulse class exists,
          // so a quiet static dot (glance-only — the detail sheet ticks).
          <span
            title="Clock running"
            aria-hidden="true"
            style={{ width: 7, height: 7, borderRadius: '50%', background: 'var(--color-accent)', flex: 'none' }}
          />
        )}
        {connected && (
          <span className="itile-auto" title={`Auto-tracked from ${v.connection.collection}`}>
            <Zap size={11} />
          </span>
        )}
      </div>
      <div className="itile-reading-wrap">
        <span className="itile-reading tnum">{reading}</span>
        {unit && <span className="itile-unit">{unit}</span>}
      </div>
      <div className="itile-viz">{viz}</div>
      {goalPct != null && (
        <div className="itile-goal" aria-hidden="true">
          <i style={{ width: `${goalPct}%` }} />
        </div>
      )}
    </motion.div>
  )
}

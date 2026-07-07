import { motion } from 'motion/react'
import { Minus, Plus, Play, Square, Zap } from 'lucide-react'
import TickRuler from './instruments/TickRuler.jsx'
import { substrateOf, substrateStyle, inputMethodOf } from '../constants/kinds.js'
import { openDetail } from '../state/uiStore.js'
import { stepCounter, tapToggle, clearDay, projectMilestoneStatus } from '../state/trackerStore.js'
import { useClock, startClock, stopClock } from '../state/clockStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fromStored, toStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import { dailyDurationTotals } from '../utils/analytics.js'
import { todayLocalDate } from '../services/trackerService.js'
import {
  todayValueScaled,
  allTimeMaxScaled,
  habitPeriod,
  habitTarget,
  habitStreak,
  PERIOD_LABEL,
  PERIOD_THIS,
} from '../utils/metrics.js'

// The Trackers home hero: the one tracker that needs the user most, promoted to
// a full-width instrument (mono label row, big reading, TickRuler, inline ±
// steppers). Picked by TrackersView's heuristic; this component only renders +
// mutates. The steppers reuse the store's serialized counter mutation (the same
// path the old card steppers used), so rapid taps never lose increments; a
// connected tracker is auto-tracked, so its steppers are hidden, not disabled.

const stop = (e) => e.stopPropagation()
const act = (fn) => (e) => {
  e.stopPropagation()
  fn(e)
}
const clampPct = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(100, n)) : 0)
const round2 = (n) => Math.round((Number(n) || 0) * 100) / 100

// Reduce the tracker + goal status to the gauge inputs. Every branch is
// defensive: zero targets, empty entries and indeterminate goals all land on a
// quiet 0% bar rather than NaN.
function heroModel(tracker, entries, status) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  const scale = v.scale || 0
  const unit = v.unit || status.unit || ''
  const todayS = todayValueScaled(entries)
  const today = fromStored(todayS || 0, scale)

  if (substrate === 'number') {
    if (status.type === 'streak' && !status.indeterminate) {
      const period = habitPeriod(tracker)
      const streak = habitStreak(entries, period, habitTarget(tracker))
      return {
        reading: formatNum(streak),
        unit: `${PERIOD_LABEL[period] || 'day'} streak`,
        statusText: status.met ? 'kept' : `due ${PERIOD_THIS[period] || 'today'}`,
        pct: clampPct((status.progress ?? 0) * 100),
        notch: 100,
      }
    }
    if (status.type === 'reach' && !status.indeterminate) {
      const cur = Number(status.current) || 0
      const tgt = Number(status.target) || 0
      let statusText
      if (status.met) statusText = 'goal met'
      else if (status.direction === 'decrease') statusText = `${formatNum(Math.max(0, round2(cur - tgt)))} to go`
      else statusText = `needs ${formatNum(Math.max(0, round2(tgt - cur)))} more`
      // Increase goals scale the ruler to max(current, target) so an overshoot
      // pushes the bar past the notch instead of pinning both at 100.
      if (status.direction !== 'decrease' && tgt > 0) {
        const span = Math.max(cur, tgt)
        return {
          reading: formatNum(cur),
          unit,
          statusText,
          pct: span > 0 ? clampPct((cur / span) * 100) : 0,
          notch: span > 0 ? clampPct((tgt / span) * 100) : 100,
        }
      }
      return { reading: formatNum(cur), unit, statusText, pct: clampPct((status.progress ?? 0) * 100), notch: 100 }
    }
    if (status.type === 'limit' && !status.indeterminate) {
      // Read the goal's own WINDOW count (status.current — today for a daily
      // cap, the week/month tally otherwise) so reading, label and bar all
      // describe the same window.
      return {
        reading: formatNum(Number(status.current) || 0),
        unit: unit || 'today',
        statusText: status.label || null,
        pct: clampPct((status.progress ?? 0) * 100),
        notch: status.target ? 100 : null,
      }
    }
    // No goal (or range / not-yet-resolvable): today's reading vs the best day
    // ever logged — no target notch, per the contract.
    const best = allTimeMaxScaled(entries)
    return {
      reading: todayS != null ? formatNum(today) : status.current != null ? formatNum(status.current) : '0',
      unit: unit || 'today',
      statusText: status.type === 'range' && !status.indeterminate ? status.label : null,
      pct: best > 0 ? clampPct(((todayS || 0) / best) * 100) : 0,
      notch: null,
    }
  }

  if (substrate === 'time') {
    // Sessions collapse to summed seconds per local day (scale 0); every
    // second-count reads through formatDuration, never formatNum. Goal labels
    // are rebuilt here — goals.js prints raw seconds for time.
    const daily = dailyDurationTotals(entries)
    const todaySecs = daily.find((d) => d.value.date === todayLocalDate())?.value.value || 0
    if (status.type !== 'none' && !status.indeterminate) {
      const tgt = Number(status.target) || 0
      const line =
        status.type === 'reach' || (status.type === 'limit' && tgt > 0)
          ? `${formatDuration(Number(status.current) || 0)} / ${formatDuration(tgt)}`
          : status.label // streak / days-clean labels count periods, not seconds
      return {
        reading: formatDuration(todaySecs),
        unit: 'today',
        statusText: status.met ? 'kept' : line,
        pct: clampPct((status.progress ?? 0) * 100),
        notch: status.target != null || status.type === 'streak' ? 100 : null,
      }
    }
    // No goal: today vs the best day ever logged, like the number fallback.
    const best = daily.reduce((m, d) => Math.max(m, Number(d.value.value) || 0), 0)
    return {
      reading: formatDuration(todaySecs),
      unit: 'today',
      statusText: null,
      pct: best > 0 ? clampPct((todaySecs / best) * 100) : 0,
      notch: null,
    }
  }

  if (substrate === 'project') {
    const rows = projectMilestoneStatus(tracker)
    const done = rows.filter((r) => r.done).length
    return {
      reading: `${done}/${rows.length}`,
      unit: 'milestones',
      statusText: rows.length ? null : 'no milestones yet',
      pct: rows.length ? clampPct((done / rows.length) * 100) : 0,
      notch: null,
    }
  }

  // list / dataset fallback (only reachable when they're the sole trackers):
  // today's item count vs the busiest day on record.
  const todayKey = todayLocalDate()
  const counts = {}
  let best = 0
  for (const e of entries || []) {
    const d = e.value?.date
    if (!d) continue
    counts[d] = (counts[d] || 0) + 1
    if (counts[d] > best) best = counts[d]
  }
  const todayCount = counts[todayKey] || 0
  return {
    reading: formatNum(todayCount),
    unit: substrate === 'dataset' ? 'rows today' : 'entries today',
    statusText: null,
    pct: best > 0 ? clampPct((todayCount / best) * 100) : 0,
    notch: null,
  }
}

// The Time hero's single inline control: Start when idle (or when another
// tracker's clock runs — clockStore switches, stopping + logging that session
// first), Stop when THIS tracker's clock runs. No ticking readout here — the
// hero is glance-first; the detail sheet and Quick Log carry the live clock.
function HeroClock({ tracker }) {
  const { running } = useClock()
  const mine = running?.trackerUri === tracker.uri
  const tap = act(async () => {
    if (mine) {
      const secs = Math.max(0, Math.floor((Date.now() - Date.parse(running.startedAt)) / 1000))
      const res = await stopClock()
      if (res?.ok) pushToast(`Logged ${formatDuration(secs)}`, 'success', 2500)
    } else {
      startClock(tracker, { category: (tracker.value?.categories || [])[0] || null })
    }
  })
  return (
    <div className="hero-steppers" onClick={stop}>
      <button type="button" className="hero-step" onClick={tap} aria-label={mine ? 'Stop the clock and log' : 'Start the clock'}>
        {mine ? <Square size={18} /> : <Play size={18} />}
      </button>
    </div>
  )
}

export default function HeroInstrument({ tracker, entries = [] }) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  const name = v.name || 'Untitled'
  const status = deriveGoalStatus(tracker, entries)
  const scale = v.scale || 0
  const connected = !!v.connection?.collection
  const method = inputMethodOf(tracker) || 'value'
  const todayS = todayValueScaled(entries) || 0
  const done = todayS >= 1

  const { reading, unit, statusText, pct, notch } = heroModel(tracker, entries, status)

  // Steppers ride the exact store mutations the old card used: toggle taps go
  // through tapToggle (log-1 / clear pair), counters through the serialized
  // stepCounter accumulator (honoring the configured step). value/rating
  // methods had SET semantics (a typed input), never additive steppers — their
  // hero is glance-only and logging lives in the detail sheet's entry bar.
  const step = method === 'counter' ? Math.max(1, Number(v.entry?.step) || 1) : 1
  const showSteppers = substrate === 'number' && !connected && (method === 'toggle' || method === 'counter')
  // "Anything logged today" — a toggle's explicit 0 (a recorded miss) must
  // still be clearable from the board, not a dead-end state.
  const loggedToday = todayValueScaled(entries) !== undefined

  return (
    <motion.section
      layout
      initial={{ opacity: 0, filter: 'blur(6px)' }}
      animate={{ opacity: 1, filter: 'blur(0px)' }}
      exit={{ opacity: 0, filter: 'blur(4px)' }}
      transition={{ duration: 0.26, ease: [0.22, 1, 0.36, 1] }}
      className="hero-instr"
      style={substrateStyle(substrate)}
      onClick={() => openDetail(tracker.uri)}
      role="button"
      tabIndex={0}
      aria-label={`${name} — open details`}
      // Only when the panel ITSELF is focused — keydown bubbles from the
      // steppers and must not hijack them.
      onKeyDown={(e) =>
        e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openDetail(tracker.uri))
      }
    >
      <div className="hero-head">
        {/* Name truncates; the goal-status reading is a separate protected span
            (flex:none) so "needs 750 more" / "4h 42m / 8h" survives a long name
            instead of being eaten by the ellipsis. */}
        <span className="hero-label truncate">{name}</span>
        {statusText && <span className="hero-status">— {statusText}</span>}
        {connected && (
          <span className="conn-pip" title={`Auto-tracked from ${v.connection.collection}`}>
            <Zap size={11} /> auto
          </span>
        )}
      </div>

      <div className="hero-row">
        <div className="hero-reading-wrap">
          <span className="hero-reading tnum">{reading}</span>
          {unit && <span className="hero-unit">{unit}</span>}
        </div>

        {showSteppers && (
          <div className="hero-steppers" onClick={stop}>
            {method === 'toggle' ? (
              <>
                <button
                  type="button"
                  className="hero-step"
                  onClick={act(() => (done ? tapToggle(tracker, entries) : clearDay(tracker)))}
                  disabled={!loggedToday}
                  aria-label="Clear today"
                >
                  <Minus size={20} />
                </button>
                <button
                  type="button"
                  className="hero-step"
                  onClick={act(() => tapToggle(tracker, entries))}
                  disabled={done}
                  aria-label="Mark done today"
                >
                  <Plus size={20} />
                </button>
              </>
            ) : (
              <>
                <button
                  type="button"
                  className="hero-step"
                  onClick={act(() => stepCounter(tracker, -toStored(step, scale)))}
                  disabled={todayS <= 0}
                  aria-label="Decrease today"
                >
                  <Minus size={20} />
                </button>
                <button
                  type="button"
                  className="hero-step"
                  onClick={act(() => stepCounter(tracker, toStored(step, scale)))}
                  aria-label="Increase today"
                >
                  <Plus size={20} />
                </button>
              </>
            )}
          </div>
        )}

        {substrate === 'time' && <HeroClock tracker={tracker} />}
      </div>

      <TickRuler percent={pct} target={notch} />
    </motion.section>
  )
}

import { useMemo } from 'react'
import { inputMethodOf, substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, formatReading, dayLabel } from '../utils/format.js'
import Row, { Group, List } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Bars from './grain/Bars.jsx'
import DayDots from './grain/DayDots.jsx'
import Progress from './grain/Progress.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { series as analyticsSeries } from '../utils/analytics.js'
import {
  habitStreak,
  habitPeriod,
  habitTarget,
  successCount,
  loggedPeriodCount,
  todayValueScaled,
  meanScaled,
  lastNDays,
  PERIOD_LABEL,
} from '../utils/metrics.js'

const round2 = (n) => Math.round(n * 100) / 100
const round3 = (n) => Math.round(n * 1000) / 1000

// ---- small shared presentational bits (reused across the detail bodies) ----

// A section head says what a person would say. "TREND" is instrument-speak left
// over from the retired Observatory; the chart under it is the last N days.
export const RANGE_LABEL = { week: 'Last 7 days', month: 'Last 30 days', year: 'Last year' }

// Both ends of a chart axis in ONE vocabulary. `dayLabel` turns relative near
// today, so a strip read "Mon, Jun 29" on the left and "Yesterday" on the right
// — two ways of naming a date inside one line, which reads as a sentence rather
// than an axis. Absolute at both ends, always.
export function axisEnds(bars) {
  if (!bars.length) return []
  const fmt = (key) => {
    const d = new Date(`${key}T00:00:00`)
    return Number.isNaN(d.getTime()) ? String(key) : d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
  }
  const a = fmt(bars[0].key)
  const b = fmt(bars[bars.length - 1].key)
  return a === b ? [a] : [a, b]
}

// A single reading. In Grain a stat is a ONE-UNIT ROW, not a tile: the label on
// the left, the number on the right, a hairline between.
export function Stat({ val, label }) {
  return <Row units={1} label={label} value={val} />
}

// A quartet (or trio) of stat rows — the standard reading block under a chart.
export function StatRows({ items = [], top = true }) {
  const rows = items.filter(Boolean)
  if (!rows.length) return null
  return (
    <Group top={top}>
      {rows.map((s) => (
        <Row key={s.label} units={1} label={s.label} value={s.val} tone={s.tone || 'ink'} />
      ))}
    </Group>
  )
}

// Recent readings as data rows (day → value).
export function RecentList({ entries, scale, unit }) {
  if (!entries.length) return null
  return (
    <Section label="Recent">
      <List>
        {entries.map((e) => (
          <Row
            key={e.rkey || e.value.date}
            units={1}
            label={dayLabel(e.value.date)}
            value={formatReading(round3(fromStored(e.value.value || 0, scale)), unit)}
          />
        ))}
      </List>
    </Section>
  )
}

// A tracker's goal summary. Renders NOTHING for a no-goal (open) tracker (R12).
// Shared by every substrate's detail body. A goal reading is DERIVED, so it is
// the one thing that speaks in the accent — there is no success green.
//
// `fmt` is an optional real-number formatter for the "current / target" pair. A
// goal's DENOMINATOR must read in exactly the same voice as the tracker's own
// value ("1,250 / 2,000 ml", never "1250 / 2k"), so a caller that knows how its
// substrate reads passes that formatter in. Without one we keep the engine's own
// label — Time already formats its seconds as durations there.
export function GoalStatus({ status, fmt }) {
  if (!status || status.type === 'none') return null
  if (status.indeterminate) {
    return (
      <Group>
        <Row units={1} label="Goal" value="Waiting for data" tone="quiet" />
      </Group>
    )
  }
  const cur = Number(status.current)
  const tgt = Number(status.target)
  // Only a real climb-to-a-number goal has a denominator. A limit of 0 ("days
  // clean") counts up from nothing, so it keeps its own label.
  const paired =
    typeof fmt === 'function' &&
    (status.type === 'reach' || status.type === 'limit') &&
    Number.isFinite(cur) &&
    Number.isFinite(tgt) &&
    tgt > 0
      ? `${fmt(cur)} / ${fmt(tgt)}${status.unit ? ` ${status.unit}` : ''}`
      : null
  // A percentage needs something to be a percentage OF. Without a positive
  // target the engine still returns progress 0, which printed "Goal met" over
  // "Progress 0%" — two rows contradicting each other about the same goal.
  const pct = status.progress != null && Number.isFinite(tgt) && tgt > 0 ? Math.round(status.progress * 100) : null
  return (
    <Group>
      <Row
        units={1}
        label={status.met ? 'Goal met' : 'Goal'}
        value={paired || status.label || status.type}
        tone="accent"
      />
      {pct != null && <Progress label="Progress" value={pct} max={100} />}
    </Group>
  )
}

// lastNDays' 'hit'|'miss'|'none' → the DayDots / CoreSample state vocabulary.
export function dayStates(entries, n = 28) {
  return lastNDays(entries, n).map((d) => ({
    date: d.date,
    today: d.today,
    state: d.state === 'hit' ? 'kept' : d.state === 'miss' ? 'missed' : 'none',
  }))
}

// What an unlogged day is worth to a chart of this tracker. A COUNT (a toggle,
// a counter, list rows, time sessions) is a real zero on a day nothing
// happened; a MEASURE (a weight, a mood rating, a dataset field) is a GAP — you
// didn't step on the scale, and calling that 0 kg would drag the chart's floor
// to zero and flatten every real reading into one identical block. See
// analytics.fillDays.
export function emptyDayValue(tracker) {
  const substrate = substrateOf(tracker)
  if (substrate === 'list' || substrate === 'time') return 0 // rows written, seconds tracked
  // Number splits by input method: a toggle and a counter COUNT, a measurement
  // and a rating MEASURE. An absent method reads as 'value' everywhere else, so
  // only the two counting methods opt into zeros.
  if (substrate === 'number') return ['toggle', 'counter'].includes(inputMethodOf(tracker)) ? 0 : null
  return null // dataset fields, game scores — measures
}

// Daily series → Bars data. Real (unscaled) values, oldest → newest, ONE POINT
// PER DAY of the window: two logged days in a 30-day range draw two marks and
// twenty-eight empties, not two bars half a strip wide (analytics.fillDays).
export function barsFor(entries, { rangeDays = 30, scale = 0, empty = 0 } = {}) {
  return analyticsSeries(entries, { rangeDays, scale, fill: true, empty }).map((p) => ({
    key: p.key,
    label: dayLabel(p.key),
    value: p.value,
    empty: p.empty,
  }))
}

// A filled window always has bars, so length no longer answers "is there
// anything here" — an empty range still owes the reader an empty state.
export const hasReading = (bars) => bars.some((b) => !b.empty)

function TrendSection({ tracker, entries, scale, label = 'Trend', rangeDays = 30 }) {
  const empty = emptyDayValue(tracker)
  const bars = useMemo(() => barsFor(entries, { rangeDays, scale, empty }), [entries, rangeDays, scale, empty])
  if (!hasReading(bars)) return null
  return (
    <Section label={label}>
      <Bars data={bars} axis={axisEnds(bars)} ariaLabel={`${label} chart`} />
    </Section>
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
  const unit = PERIOD_LABEL[period] || 'day'
  return (
    <>
      <StatRows
        items={[
          { label: `${unit} streak`, val: streak },
          { label: `${unit}s done`, val: done },
          { label: 'success', val: `${rate}%`, tone: 'accent' },
        ]}
      />
      <Section label="Last 28 days">
        <DayDots days={dayStates(entries, 28)} ariaLabel="Last 28 days" />
      </Section>
    </>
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
    <>
      <StatRows
        items={[
          { label: 'today', val: formatReading(round2(todayReal), v.unit) },
          { label: 'total', val: formatReading(round2(total), v.unit) },
          { label: days === 1 ? 'day' : 'days', val: days },
        ]}
      />
      <TrendSection tracker={tracker} entries={entries} scale={scale} />
      <Section label="Last 28 days">
        <DayDots days={dayStates(entries, 28)} ariaLabel="Last 28 days" />
      </Section>
      <RecentList entries={recent} scale={scale} unit={v.unit} />
    </>
  )
}

function ValueBody({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const last = entries.length ? entries[entries.length - 1] : null
  const latest = last ? fromStored(last.value?.value || 0, scale) : null
  const recent = [...entries].slice(-8).reverse()
  return (
    <>
      <div className="g-u4 g-u--top">
        <div className="g-row">
          <span className="g-k">
            <b>Latest</b>
          </span>
          <span className="g-hero-num">
            {latest != null ? formatNum(round2(latest)) : '—'}
            {v.unit && latest != null ? <span className="g-k"> {v.unit}</span> : null}
          </span>
        </div>
      </div>
      <TrendSection tracker={tracker} entries={entries} scale={scale} />
      <RecentList entries={recent} scale={scale} unit={v.unit} />
    </>
  )
}

function RatingBody({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const today = todayValueScaled(entries)
  const todayReal = today != null ? fromStored(today, scale) : null
  const avg = fromStored(meanScaled(entries), scale)
  const recent = [...entries].slice(-8).reverse()
  return (
    <>
      <StatRows
        items={[
          { label: 'today', val: todayReal != null ? formatNum(round2(todayReal)) : '—' },
          { label: 'average', val: entries.length ? formatNum(round2(avg)) : '—', tone: 'accent' },
          { label: entries.length === 1 ? 'log' : 'logs', val: entries.length },
        ]}
      />
      <TrendSection tracker={tracker} entries={entries} scale={scale} />
      <RecentList entries={recent} scale={scale} unit={v.unit} />
    </>
  )
}

// Unified Number detail body — dispatches on input method, with the goal status
// derived from the pure engine (renders nothing when there's no goal). This is
// the READ body (the permalink RecordView mounts it); the interactive scrub +
// strata live in the detail sheet.
export default function NumberDetail({ tracker, entries }) {
  const method = inputMethodOf(tracker) || 'value'
  const status = deriveGoalStatus(tracker, entries)
  const known = ['toggle', 'counter', 'rating'].includes(method)
  return (
    <div className="g-stack">
      <GoalStatus status={status} fmt={formatNum} />
      {entries.length === 0 ? (
        <EmptyState label="No data yet">Nothing logged yet. Every datapoint stays in your own PDS.</EmptyState>
      ) : (
        <>
          {method === 'toggle' && <ToggleBody tracker={tracker} entries={entries} />}
          {method === 'counter' && <CounterBody tracker={tracker} entries={entries} />}
          {method === 'rating' && <RatingBody tracker={tracker} entries={entries} />}
          {!known && <ValueBody tracker={tracker} entries={entries} />}
        </>
      )}
    </div>
  )
}

import { useMemo } from 'react'
import { inputMethodOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, formatCompact, dayLabel } from '../utils/format.js'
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
            value={`${formatNum(round3(fromStored(e.value.value || 0, scale)))}${unit ? ` ${unit}` : ''}`}
          />
        ))}
      </List>
    </Section>
  )
}

// A tracker's goal summary. Renders NOTHING for a no-goal (open) tracker (R12).
// Shared by every substrate's detail body. A goal reading is DERIVED, so it is
// the one thing that speaks in the accent — there is no success green.
export function GoalStatus({ status }) {
  if (!status || status.type === 'none') return null
  if (status.indeterminate) {
    return (
      <Group>
        <Row units={1} label="Goal" value="Waiting for data" tone="quiet" />
      </Group>
    )
  }
  const pct = status.progress != null ? Math.round(status.progress * 100) : null
  return (
    <Group>
      <Row
        units={1}
        label={status.met ? 'Goal met' : 'Goal'}
        value={status.label || status.type}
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

// Daily series → Bars data. Real (unscaled) values, oldest → newest.
export function barsFor(entries, { rangeDays = 30, scale = 0 } = {}) {
  return analyticsSeries(entries, { rangeDays, scale }).map((p) => ({
    key: p.key,
    label: dayLabel(p.key),
    value: p.value,
  }))
}

function TrendSection({ entries, scale, label = 'Trend', rangeDays = 30 }) {
  const bars = useMemo(() => barsFor(entries, { rangeDays, scale }), [entries, rangeDays, scale])
  if (bars.length === 0) return null
  return (
    <Section label={label}>
      <Bars data={bars} axis={[bars[0].label, bars[bars.length - 1].label]} ariaLabel={`${label} chart`} />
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
          { label: 'today', val: formatCompact(round2(todayReal)) },
          { label: 'total', val: formatCompact(round2(total)) },
          { label: days === 1 ? 'day' : 'days', val: days },
        ]}
      />
      <TrendSection entries={entries} scale={scale} />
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
      <TrendSection entries={entries} scale={scale} />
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
          { label: 'today', val: todayReal != null ? formatCompact(round2(todayReal)) : '—' },
          { label: 'average', val: entries.length ? formatCompact(round2(avg)) : '—', tone: 'accent' },
          { label: entries.length === 1 ? 'log' : 'logs', val: entries.length },
        ]}
      />
      <TrendSection entries={entries} scale={scale} />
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
      <GoalStatus status={status} />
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

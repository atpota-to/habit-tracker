import { useState, useEffect, useMemo } from 'react'
import { Trash2, History } from 'lucide-react'
import Segmented from './Segmented.jsx'
import SwipeRow from './SwipeRow.jsx'
import DayTimeline from './charts/DayTimeline.jsx'
import { GoalStatus, StatRows } from './NumberDetail.jsx'
import Btn from './grain/Btn.jsx'
import Section from './grain/Section.jsx'
import Banner from './grain/Banner.jsx'
import Bars from './grain/Bars.jsx'
import Distribution from './grain/Distribution.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { deleteTimeEntry, restoreEntry, useTimerConflicts, useClock } from '../state/trackerStore.js'
import { openTimeEntry, openReconcileTimer } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { habitStreak } from '../utils/metrics.js'
import { dailyDurationTotals, durationByCategory, sessionsForDay, series, withinRange } from '../utils/analytics.js'
import { formatDuration } from '../utils/duration.js'
import { todayLocalDate } from '../services/trackerService.js'
import { dayLabel, timeLabel } from '../utils/format.js'

// The Time detail body in Grain. The RUNNING BAND is the mechanic — press and
// hold the row to start, tap to stop, the row itself filling in real time — but
// it lives ONCE, in the sticky footer (ClockBar), at the thumb. Drawing a second
// band here put three live readouts of the same clock on one screen.
// The body reads: goal reading → stat rows → today's 24-hour session band
// (DayTimeline — the "where did my day go" read, the lead chart, and the one
// place the running session grows in place) → a range-controlled
// seconds-per-day bar chart → where-the-time-went distribution → a day-grouped
// session list (tap a row to edit it in the session sheet, swipe it or use the
// trailing button to delete). Every second-count reads through formatDuration.

const INITIAL_SESSIONS = 25
const RANGE_DAYS = { week: 7, month: 30, year: 365 }
const RANGE_OPTIONS = [
  { value: 'week', label: 'Week', short: '7d' },
  { value: 'month', label: 'Month', short: '30d' },
  { value: 'year', label: 'Year', short: '1y' },
]

// One session: the row IS the edit target; the trailing button is the only
// nested control, so the row carries .g-row--pe. A left-swipe reveals the same
// Delete as a fast path — the gesture is additive, never the only way out.
function SessionRow({ tracker, session }) {
  const edit = () => openTimeEntry(tracker.uri, session.entry.rkey)
  const remove = async () => {
    await deleteTimeEntry(tracker, session.entry)
    pushToast('Session deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, session.entry) })
  }
  const del = (ev) => {
    ev.stopPropagation()
    remove()
  }
  const sub = [session.category, session.note].filter(Boolean).join(' · ')
  return (
    <SwipeRow actions={[{ icon: <Trash2 size={16} />, label: 'Delete', danger: true, onAction: remove }]}>
      <div
        className="g-u2 g-u--press"
        role="button"
        tabIndex={0}
        onClick={edit}
        onKeyDown={(e) => {
          if (e.target !== e.currentTarget) return
          if (e.key !== 'Enter' && e.key !== ' ') return
          e.preventDefault()
          edit()
        }}
        aria-label={`Edit session — ${formatDuration(session.seconds)}${session.category ? `, ${session.category}` : ''}`}
      >
        <div className="g-row g-row--pe">
          <span className="g-k g-k--stack g-trunc">
            <b>
              {timeLabel(session.startedAt)}–{timeLabel(session.endedAt)}
            </b>
            {sub ? <span className="g-sub g-trunc">{sub}</span> : null}
          </span>
          <span className="g-v">{formatDuration(session.seconds)}</span>
          <Btn iconOnly size="sm" variant="quiet" icon={<Trash2 size={15} />} ariaLabel="Delete session" onClick={del} />
        </div>
      </div>
    </SwipeRow>
  )
}

export default function TimeDetail({ tracker, entries }) {
  const [showAll, setShowAll] = useState(false)
  const [range, setRange] = useState('month')
  useEffect(() => {
    setShowAll(false)
    setRange('month')
  }, [tracker.uri])

  const status = deriveGoalStatus(tracker, entries)
  const todayKey = todayLocalDate()
  const hasConflict = useTimerConflicts().some((c) => c.trackerUri === tracker.uri)
  // A clock ticking on THIS tracker → the Today shape fills it live. Starting
  // and stopping belong to ClockBar in the sticky footer; this body only reads
  // the clock so the 24-hour band can grow in place.
  const { running } = useClock()
  const mine = running?.trackerUri === tracker.uri ? running : null

  // Sessions collapse to one summed-seconds entry per day, then ride the same
  // numeric pipeline every other substrate uses (series/streaks, scale 0).
  const daily = useMemo(() => dailyDurationTotals(entries), [entries])
  const todaySecs = daily.find((d) => d.value.date === todayKey)?.value.value || 0
  const weekSecs = useMemo(() => withinRange(daily, 7).reduce((s, d) => s + (d.value.value || 0), 0), [daily])
  const streak = useMemo(() => habitStreak(daily, 'daily', 1), [daily])

  const todaySessions = useMemo(() => sessionsForDay(entries, todayKey), [entries, todayKey])
  // The live session the 24-hour band grows in real time (identity-stable so
  // DayTimeline's per-second interval isn't torn down every render).
  const liveStart = mine?.startedAt || null
  const liveCat = mine?.category || null
  const liveSession = useMemo(
    () => (liveStart ? { startedAt: liveStart, category: liveCat } : null),
    [liveStart, liveCat],
  )

  const bars = useMemo(
    () =>
      series(daily, { rangeDays: RANGE_DAYS[range] || 30 }).map((p) => ({
        key: p.key,
        label: dayLabel(p.key),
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
    const dates = [...new Set((entries || []).map((e) => e.value?.date).filter(Boolean))].sort((a, b) =>
      b.localeCompare(a),
    )
    const out = []
    let count = 0
    let cut = false
    for (const d of dates) {
      if (!showAll && count >= INITIAL_SESSIONS) {
        cut = true // at least one day was withheld — the button has work to do
        break
      }
      const sessions = sessionsForDay(entries, d)
      out.push({ date: d, sessions, seconds: sessions.reduce((s, x) => s + x.seconds, 0) })
      count += sessions.length
    }
    return { groups: out, total: (entries || []).length, truncated: cut }
  }, [entries, showAll])

  return (
    <div className="g-stack">
      {hasConflict && (
        <Banner
          tone="err"
          action={
            <Btn size="sm" onClick={openReconcileTimer}>
              Resolve
            </Btn>
          }
        >
          A session was stopped on two devices. Pick the official stop time.
        </Banner>
      )}

      <GoalStatus status={status} />

      {/* No clock row here. The clock IS the row — and that row is ClockBar, in
          the sticky footer at the thumb, which owns the category chips, the
          hold-to-start/tap-to-stop band, discard, and hold-to-switch when
          another tracker's clock is running. A second band in the body was the
          same control drawn twice: three live 23:07 readouts on one 844px
          viewport (this one, the footer's, and the global dock telltale). The
          body keeps ONE live reading of the running session — the 24-hour
          DayTimeline below, which grows in place and answers "when", not
          "how long". */}
      <StatRows
        items={[
          { label: 'today', val: formatDuration(todaySecs) },
          { label: 'last 7 days', val: formatDuration(weekSecs) },
          { label: 'day streak', val: streak },
        ]}
      />

      {/* The lead chart: today as a 24-hour band, every session in its real
          place. Daily totals live below — they answer "how much", this answers
          "when". */}
      <Section label={`Today · ${formatDuration(todaySecs)}`}>
        <DayTimeline sessions={todaySessions} date={todayKey} live={liveSession} />
      </Section>

      <Segmented value={range} onChange={setRange} options={RANGE_OPTIONS} block ariaLabel="Chart range" />
      <Section label={`Logged · ${formatDuration(rangeTotal)}`}>
        {bars.length > 0 ? (
          <Bars
            data={bars}
            axis={[bars[0].label, bars[bars.length - 1].label]}
            format={formatDuration}
            ariaLabel="Time per day"
          />
        ) : (
          <EmptyState label={entries.length ? 'No time in this range' : 'No data yet'}>
            {entries.length ? 'Try a wider range above.' : 'Hold the band at the bottom to start your first session.'}
          </EmptyState>
        )}
      </Section>

      {hasCategorized && (
        <Section label="By category">
          <Distribution
            items={dist.map((d) => ({ key: d.label ?? '—', label: d.label ?? 'Uncategorised', value: d.seconds }))}
            format={formatDuration}
          />
        </Section>
      )}

      {entries.length === 0 ? (
        <EmptyState label="No sessions yet">
          Hold the band at the bottom to start the clock — every session stays in your own PDS.
        </EmptyState>
      ) : (
        <Section label="Sessions">
          {groups.map((g) => (
            <div key={g.date}>
              <div className="g-u g-u--top">
                <div className="g-row">
                  <span className="g-label">{dayLabel(g.date)}</span>
                  <span className="g-count">{formatDuration(g.seconds)}</span>
                </div>
              </div>
              {g.sessions.map((s) => (
                <SessionRow key={s.rkey} tracker={tracker} session={s} />
              ))}
            </div>
          ))}
          {truncated && (
            <Btn block className="g-mt-3" icon={<History size={16} />} onClick={() => setShowAll(true)}>
              Show all {total} sessions
            </Btn>
          )}
        </Section>
      )}
    </div>
  )
}

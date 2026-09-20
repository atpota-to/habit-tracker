import { useMemo, useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import Timeline from './mt/timeline/Timeline.jsx'
import PaceLine from './mt/timeline/PaceLine.jsx'
import Line from './mt/log/Line.jsx'
import { openHistory } from '../state/uiStore.js'
import { useClock } from '../state/trackerStore.js'
import { inputMethodOf, substrateOf } from '../constants/kinds.js'
import { fromStored } from '../utils/scale.js'
import { dayLabel } from '../utils/format.js'
import { series as analyticsSeries } from '../utils/analytics.js'
import { lastNDays } from '../utils/metrics.js'
import { dayKey, dayName, marksFor, paceFor, shiftAnchor, windowFor } from '../utils/timeline.js'
import { fmtReal, fmtShort, paceLineY, weekNumberFigures } from '../utils/soloView.js'

/**
 * The number solo's body — MULTITRACK §G ("number: the ruler and one lane at
 * week zoom, 120px high, with the pace line and figures over the bars → 'This
 * week' figures → the log rows for the window").
 *
 * The lane is the real multitrack engine at a track of one: the same marks the
 * home screen draws, the same ruler you can drag to step back a week, the same
 * playhead. The pace line is the goal's per-day benchmark, read back off the
 * bars the engine produced so the two can never disagree. Under it the week's
 * figures are rows, and the days themselves are Log lines — the Log's grammar,
 * with the Log's action (Edit opens the day history).
 *
 * The MECHANIC is not here: it lives once, in the solo's foot, at the thumb.
 */

// ---- shared readers other bodies still import -------------------------------
// (ListDetail, StructuredDetail, GameDetail, TrackerSettings and
// DashboardWidget read these; they are pure apart from the two little
// components, which are now rows.)

export const RANGE_LABEL = { week: 'Last 7 days', month: 'Last 30 days', year: 'Last year' }

/** Both ends of a chart axis in one vocabulary — absolute at both ends. */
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

/** A run of reading rows under a block. */
export function StatRows({ items = [], top = true }) {
  const rows = items.filter(Boolean)
  if (!rows.length) return null
  return (
    <Group>
      {rows.map((s) => (
        <Row key={s.label} k={s.label} v={s.val} />
      ))}
    </Group>
  )
}

/**
 * A track's goal reading. Renders NOTHING for an open track (no goal). A goal
 * is a figure, never a colour: there is no success green here and no progress
 * bar — the lane's pace line is where "how far" is drawn.
 */
export function GoalStatus({ status, fmt }) {
  if (!status || status.type === 'none') return null
  if (status.indeterminate) {
    return (
      <Group>
        <Row k="Goal" v="Waiting for data" />
      </Group>
    )
  }
  const cur = Number(status.current)
  const tgt = Number(status.target)
  const paired =
    typeof fmt === 'function' &&
    (status.type === 'reach' || status.type === 'limit') &&
    Number.isFinite(cur) &&
    Number.isFinite(tgt) &&
    tgt > 0
      ? `${fmt(cur)} of ${fmt(tgt)}${status.unit ? ` ${status.unit}` : ''}`
      : null
  return (
    <Group>
      <Row k={status.met ? 'Goal met' : 'Goal'} v={paired || status.label || status.type} />
    </Group>
  )
}

/** lastNDays' 'hit'|'miss'|'none' → the kept/missed/none vocabulary. */
export function dayStates(entries, n = 28) {
  return lastNDays(entries, n).map((d) => ({
    date: d.date,
    today: d.today,
    state: d.state === 'hit' ? 'kept' : d.state === 'miss' ? 'missed' : 'none',
  }))
}

/**
 * What an unlogged day is worth to a chart of this track. A COUNT (a toggle, a
 * counter, list rows, time sessions) is a real zero on a day nothing happened;
 * a MEASURE (a weight, a mood rating, a dataset field) is a GAP.
 */
export function emptyDayValue(tracker) {
  const substrate = substrateOf(tracker)
  if (substrate === 'list' || substrate === 'time') return 0
  if (substrate === 'number') return ['toggle', 'counter'].includes(inputMethodOf(tracker)) ? 0 : null
  return null
}

/** Daily series → bar data. Real (unscaled) values, oldest → newest, one point per day. */
export function barsFor(entries, { rangeDays = 30, scale = 0, empty = 0 } = {}) {
  return analyticsSeries(entries, { rangeDays, scale, fill: true, empty }).map((p) => ({
    key: p.key,
    label: dayLabel(p.key),
    value: p.value,
    empty: p.empty,
  }))
}

export const hasReading = (bars) => bars.some((b) => !b.empty)

// ---- the body ----------------------------------------------------------------

function figureFor(tracker, entry) {
  const scale = tracker.value?.scale || 0
  const unit = tracker.value?.unit || ''
  const method = inputMethodOf(tracker) || 'value'
  const real = fromStored(Number(entry.value?.value) || 0, scale)
  if (method === 'toggle') return real > 0 ? 'kept' : 'missed'
  if (method === 'rating') {
    const r = tracker.value?.rating || {}
    const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
    const word = (Array.isArray(r.labels) ? r.labels : [])[Math.round(real) - min]
    return word ? `${word} · ${fmtShort(real, scale)}` : fmtShort(real, scale)
  }
  return `${fmtReal(real, scale)}${unit ? ` ${unit}` : ''}`
}

export default function NumberDetail({ tracker, entries = [] }) {
  const now = useMemo(() => new Date(), [])
  const [anchor, setAnchor] = useState(now)
  const [selected, setSelected] = useState(null)
  const { running } = useClock()

  const win = useMemo(() => windowFor('week', anchor, now), [anchor, now])
  const marks = useMemo(
    () => marksFor(tracker, entries, { zoom: 'week', window: win, now, runningTimer: running }),
    [tracker, entries, win, now, running],
  )
  const pace = paceFor(tracker)
  const paceY = useMemo(() => paceLineY(marks, pace), [marks, pace])
  const week = useMemo(() => weekNumberFigures(tracker, entries, win, now), [tracker, entries, win, now])

  const tracks = useMemo(
    () => [{ uri: tracker.uri, name: tracker.value?.name || 'Track', color: tracker.value?.color || null }],
    [tracker],
  )
  const marksByTrack = useMemo(() => ({ [tracker.uri]: marks }), [tracker.uri, marks])

  const today = dayKey(now)
  const lines = useMemo(() => {
    const keys = new Set((win.cols || []).map((c) => c.key))
    return (entries || [])
      .filter((e) => keys.has(e?.value?.date))
      .slice()
      .sort((a, b) => String(a.value?.date || '').localeCompare(String(b.value?.date || '')))
  }, [entries, win])

  const scale = tracker.value?.scale || 0
  const unit = tracker.value?.unit || ''
  const isRating = (inputMethodOf(tracker) || 'value') === 'rating'
  const paceLabel = pace != null ? `${fmtShort(pace, scale)}${unit ? ` ${unit}` : ''} a day` : null

  return (
    <>
      <div className="mt-solo-block">
        <div className="mt-solo-tlwrap">
          <Timeline
            className="mt-solo-tl"
            zoom="week"
            window={win}
            now={now}
            tracks={tracks}
            marksByTrack={marksByTrack}
            labelCol={0}
            rulerLabel=""
            selected={selected}
            onSelect={(id) => setSelected((s) => (s === id ? null : id))}
            onShift={(d) => setAnchor((a) => shiftAnchor('week', a, d))}
            onToday={() => setAnchor(now)}
            playheadLabel=""
          />
          {paceY != null ? (
            <div className="mt-solo-pace" aria-hidden="true">
              <PaceLine y={paceY} label={paceLabel} goal />
            </div>
          ) : null}
        </div>
      </div>

      <Section label="This week" className="mt-solo-week">
        <Group>
          {week.kept != null ? (
            <Row k="Kept" v={`${week.kept} kept · ${week.short} short`} t={`of ${week.days}`} />
          ) : null}
          {/* Six moods do not add up to twenty: a rating averages, everything
              else totals. */}
          {isRating ? (
            week.mean ? (
              <Row k="Average" v={week.mean} />
            ) : null
          ) : (
            <Row k="Total" v={week.total} />
          )}
          {week.best ? <Row k="Best day" v={week.best} /> : null}
        </Group>
      </Section>

      <Section label="Entries" note={lines.length ? `${lines.length} in this week` : undefined}>
        {lines.length === 0 ? (
          <Empty
            title="Nothing logged this week"
            copy="Drag the row at the foot of this screen to log today, or open the day history to fill a day you missed."
            action={
              <Btn variant="line" size="s" onClick={() => openHistory(tracker.uri)}>
                Open the day history
              </Btn>
            }
          />
        ) : (
          <div className="mt-solo-lines">
            {lines.map((e) => {
              const id = `${tracker.uri}:${e.value?.date}`
              const d = e.value?.date
              return (
                <Line
                  key={e.rkey || d}
                  time={d === today ? 'Today' : dayName(new Date(`${d}T00:00:00`))}
                  swatch={tracker.value?.color || null}
                  track={e.value?.note || ''}
                  entry={figureFor(tracker, e)}
                  total={e.value?.backfill ? 'imported' : e.value?.auto ? 'auto' : ''}
                  open={selected === id}
                  onPress={() => setSelected((s) => (s === id ? null : id))}
                >
                  <Btn variant="text" size="s" onClick={() => openHistory(tracker.uri)}>
                    Edit this day
                  </Btn>
                </Line>
              )
            })}
          </div>
        )}
      </Section>
    </>
  )
}

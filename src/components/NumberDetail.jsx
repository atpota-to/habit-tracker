import { useMemo, useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import Timeline from './mt/timeline/Timeline.jsx'
import PaceLine from './mt/timeline/PaceLine.jsx'
import Line from './mt/log/Line.jsx'
import { openHistory } from '../state/uiStore.js'
import { useClock } from '../state/trackerStore.js'
import { inputMethodOf, goalOf } from '../constants/kinds.js'
import { fromStored } from '../utils/scale.js'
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
  // One fact, one place (§I): a daily goal's pace IS the goal (the head says
  // "3 of 8 glasses today"), and a weekly sum's total IS the head figure
  // ("6.1 of 20 km this week") — neither is said again as a row.
  const goal = goalOf(tracker)
  const freq = goal?.cadence?.frequency || 'daily'
  const paceLabel = pace != null && freq !== 'daily' ? `${fmtShort(pace, scale)}${unit ? ` ${unit}` : ''} a day` : null
  const headIsTotal = goal?.type === 'reach' && goal.aggregation === 'sum' && freq === 'weekly'
  // §E.3: the playhead carries a reversed NOW tag. It is absent when the
  // window is a past week, which the engine handles by drawing no playhead.
  const nowTag = `Now ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`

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
            playheadLabel={nowTag}
          />
          {paceY != null ? (
            <div className="mt-solo-pace" aria-hidden="true">
              <PaceLine y={paceY} goal />
            </div>
          ) : null}
        </div>
      </div>

      <Section label="This week" className="mt-solo-week">
        <Group>
          {week.kept != null ? (
            <Row k="Kept" v={`${week.kept} of ${week.days} days · ${week.short} short`} />
          ) : null}
          {/* Six moods do not add up to twenty: a rating averages, everything
              else totals. */}
          {isRating ? (
            week.mean ? (
              <Row k="Average" v={week.mean} />
            ) : null
          ) : headIsTotal ? null : (
            <Row k="Total" v={week.total} />
          )}
          {week.best ? <Row k="Best day" v={week.best} /> : null}
          {/* The dashed line across the lane, said in words: a figure over a
              bar would sit on top of the bar it is measuring. */}
          {paceLabel ? <Row k="Pace" v={paceLabel} /> : null}
        </Group>
      </Section>

      <Section label="Entries" note={lines.length ? `${lines.length} in this week` : undefined}>
        {lines.length === 0 ? (
          <Empty
            title="Nothing logged this week"
            copy="Log today at the foot of this screen, or open the day history to fill a day you missed."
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

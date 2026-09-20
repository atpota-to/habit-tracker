import { useEffect, useMemo, useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Empty from './mt/Empty.jsx'
import Ruler from './mt/timeline/Ruler.jsx'
import DayRows from './mt/timeline/DayRows.jsx'
import Line from './mt/log/Line.jsx'
import { useDesktop } from './mt/useDesktop.js'
import { useClock, useTimerConflicts } from '../state/trackerStore.js'
import { openTimeEntry, openReconcileTimer } from '../state/uiStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { durationByCategory, sessionsForDay } from '../utils/analytics.js'
import { labelOf, tintFor } from '../utils/labels.js'
import { dayKey, hoursMins, hoursSpaced, marksFor, nowX as nowXOf } from '../utils/timeline.js'
import { hourSpan, hourWindow, weekDays } from '../utils/soloView.js'

/**
 * The time solo's body — MULTITRACK §G, Solo-Time.dc.html.
 *
 *   an hour ruler (06–24, widened to hold any session)
 *   → seven day rows, today last and taller, with the playhead
 *   → "This week by category" bars in the label's tints
 *   → today's sessions as Log lines (a line opens that session)
 *
 * The transport is NOT here: start, stop, switch category and "add past" live
 * once, in the solo's foot (ClockBar), at the thumb. This body only reads the
 * running clock so the live clip can grow in place and the last line can say
 * "13:50–now".
 */

const two = (n) => String(n).padStart(2, '0')
const hhmm = (iso) => {
  const d = iso ? new Date(iso) : null
  return d && !Number.isNaN(d.getTime()) ? `${two(d.getHours())}:${two(d.getMinutes())}` : ''
}

export default function TimeDetail({ tracker, entries = [] }) {
  // Desktop-Timeline.dc.html gives the track column room; on a phone the day
  // names have to live in 64px.
  const LABEL_COL = useDesktop() ? 84 : 64
  const [tick, setTick] = useState(0)
  const [selected, setSelected] = useState(null)
  const { running } = useClock()
  const conflicts = useTimerConflicts()
  const mine = running?.trackerUri === tracker.uri ? running : null

  // One clock, one interval: the live clip and the "…–now" line both read it.
  useEffect(() => {
    if (!mine) return undefined
    const id = setInterval(() => setTick((n) => n + 1), 1000)
    return () => clearInterval(id)
  }, [mine])

  const now = useMemo(() => new Date(), [tick, mine])
  const days = useMemo(() => weekDays(now), [now])
  // The band has to hold NOW (else the playhead draws nothing) and the clip
  // that is growing towards it.
  const [h0, h1] = useMemo(
    () => hourSpan(entries, days.map((d) => d.key), [now, mine ? new Date(mine.startedAt) : null].filter(Boolean)),
    [entries, days, now, mine],
  )

  const windows = useMemo(
    () => days.map((d) => ({ ...d, win: hourWindow(d.date, h0, h1, now) })),
    [days, h0, h1, now],
  )
  const marksByDay = useMemo(() => {
    const out = {}
    for (const d of windows) {
      out[d.key] = marksFor(tracker, entries, { zoom: 'day', window: d.win, now, runningTimer: running })
    }
    return out
  }, [windows, tracker, entries, now, running])

  const todayWin = windows[windows.length - 1]?.win
  const playX = todayWin ? nowXOf(todayWin, now) : null

  // The hour grid behind the rows: one line every third hour, like the ruler.
  const gridHours = useMemo(() => {
    const out = []
    for (let h = h0 + 1; h < h1; h++) if (h % 3 === 0) out.push((h - h0) / (h1 - h0))
    return out
  }, [h0, h1])

  const todayKey = dayKey(now)
  const sessions = useMemo(() => sessionsForDay(entries, todayKey), [entries, todayKey])
  const liveSecs = mine ? Math.max(0, Math.floor((now - new Date(mine.startedAt)) / 1000)) : 0
  const todaySecs = sessions.reduce((n, s) => n + s.seconds, 0) + liveSecs

  const cats = tracker.value?.categories || []
  const label = labelOf(tracker) || 'grey'
  const byCat = useMemo(() => durationByCategory(entries, { rangeDays: 7 }), [entries])
  const catMax = byCat.reduce((m, c) => Math.max(m, c.seconds), 0) || 1

  const status = deriveGoalStatus(tracker, entries)
  const conflict = conflicts.find((c) => c.trackerUri === tracker.uri)
  // "Today · 1 h 32 · goal met" — one caps line (Solo-Time.dc.html).
  const todayLabel = [
    'Today',
    todaySecs ? hoursSpaced(todaySecs) : null,
    status?.type !== 'none' && status?.met ? 'goal met' : null,
  ]
    .filter(Boolean)
    .join(' · ')

  return (
    <>
      {conflict ? (
        <Section label="Two stops">
          <Group>
            <Row
              k="This session"
              v="It was stopped on two devices."
              t="Pick the stop ›"
              onClick={openReconcileTimer}
              ariaLabel="Pick the official stop time for this session"
            />
          </Group>
        </Section>
      ) : null}

      <div className="mt-solo-block">
        <div className="mt-solo-days" style={{ '--mt-labelcol': `${LABEL_COL}px` }}>
          <div className="mt-solo-daysgrid" aria-hidden="true">
            {gridHours.map((x) => (
              <span key={x} className="mt-tl-gridline" style={{ left: `${x * 100}%` }} />
            ))}
          </div>
          {todayWin ? <Ruler zoom="day" window={todayWin} now={now} labelCol={LABEL_COL} label="" /> : null}
          <DayRows
            days={windows}
            marksByDay={marksByDay}
            nowX={playX}
            color={tracker.value?.color || null}
            labelCol={LABEL_COL}
            selected={selected}
            onSelect={(id, m) => {
              setSelected(id)
              const rkey = m?.entry?.rkey
              if (rkey) openTimeEntry(tracker.uri, rkey)
            }}
            playheadLabel="Now"
            tagAt="bottom"
          />
        </div>
      </div>

      {byCat.length ? (
        <Section label="This week by category" className="mt-solo-week">
          <div className="mt-solo-cats" data-label={label}>
            {byCat.map((c) => {
              const i = c.label == null ? cats.length : cats.indexOf(c.label)
              return (
                <div key={c.label ?? '—'} className="mt-solo-cat">
                  <span className="mt-ellipsis">{c.label ?? 'Uncategorised'}</span>
                  <span className="mt-solo-catbar">
                    <span
                      className="mt-solo-catfill"
                      style={{ width: `${(c.seconds / catMax) * 100}%`, '--mt-tint': tintFor(label, i) }}
                    />
                  </span>
                  <span className="mt-right">{hoursMins(c.seconds)}</span>
                </div>
              )
            })}
          </div>
        </Section>
      ) : null}

      <Section label={todayLabel}>
        {sessions.length === 0 && !mine ? (
          <Empty title="Nothing tracked yet today" copy="Start the clock at the foot of this screen, or add a past session." />
        ) : (
          <div className="mt-solo-lines mt-solo-lines--time">
            {sessions.map((s) => (
              <Line
                key={s.rkey}
                time={`${hhmm(s.startedAt)}–${hhmm(s.endedAt)}`}
                swatch={tracker.value?.color || null}
                track={s.category || 'Uncategorised'}
                entry={hoursMins(s.seconds)}
                ariaLabel={`Edit the ${hoursMins(s.seconds)} ${s.category || 'uncategorised'} session, ${hhmm(
                  s.startedAt,
                )} to ${hhmm(s.endedAt)}`}
                onPress={() => openTimeEntry(tracker.uri, s.rkey)}
              />
            ))}
            {mine ? (
              <Line
                key="live"
                time={`${hhmm(mine.startedAt)}–now`}
                swatch={tracker.value?.color || null}
                track={mine.category || 'Uncategorised'}
                entry={hoursMins(liveSecs)}
                live
              />
            ) : null}
          </div>
        )}
      </Section>
    </>
  )
}

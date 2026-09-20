import { useMemo } from 'react'
import Row, { Group } from '../mt/Row.jsx'
import { substrateOf } from '../../constants/kinds.js'
import { durationByCategory } from '../../utils/analytics.js'
import { labelOf, tintFor } from '../../utils/labels.js'
import { dayKey, hoursMins, hoursSpaced, paceFor, windowFor } from '../../utils/timeline.js'
import { fmtShort, weekNumberFigures } from '../../utils/soloView.js'

/**
 * "This week" for one track — the inspector block of `Desktop-Timeline.dc.html`
 * and the figures under a number solo's lane. Rows, and for a time track the
 * category split drawn in the label's tints.
 *
 * Pure readings: it composes `utils/soloView.js` and `utils/analytics.js` and
 * writes nothing.
 */
export default function SoloWeek({ tracker, entries = [], now = new Date() }) {
  const substrate = substrateOf(tracker)
  const win = useMemo(() => windowFor('week', now, now), [now])
  const today = dayKey(now)
  const from = dayKey(win.start)
  const inWeek = (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d >= from && d <= today
  })

  if (substrate === 'number') {
    const week = weekNumberFigures(tracker, entries, win, now)
    const pace = paceFor(tracker)
    const scale = tracker.value?.scale || 0
    const unit = tracker.value?.unit || ''
    const paceLabel = pace != null ? `${fmtShort(pace, scale)}${unit ? ` ${unit}` : ''} a day` : null
    return (
      <Group>
        {week.kept != null ? (
          <Row k="Kept" v={`${week.kept} of ${week.days} days · ${week.short} short`} />
        ) : null}
        <Row k="Total" v={week.total} />
        {week.best ? <Row k="Best day" v={week.best} /> : null}
        {paceLabel ? <Row k="Pace" v={paceLabel} /> : null}
      </Group>
    )
  }

  if (substrate === 'time') {
    const label = labelOf(tracker) || 'grey'
    const cats = tracker.value?.categories || []
    const byCat = durationByCategory(entries, { rangeDays: 7 })
    const max = byCat.reduce((m, c) => Math.max(m, c.seconds), 0) || 1
    const total = inWeek.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    return (
      <>
        <div className="mt-solo-cats" data-label={label}>
          {byCat.map((c) => {
            const i = c.label == null ? cats.length : cats.indexOf(c.label)
            return (
              <div key={c.label ?? '—'} className="mt-solo-cat">
                <span className="mt-ellipsis">{c.label ?? 'Uncategorised'}</span>
                <span className="mt-solo-catbar">
                  <span
                    className="mt-solo-catfill"
                    style={{ width: `${(c.seconds / max) * 100}%`, '--mt-tint': tintFor(label, i) }}
                  />
                </span>
                <span className="mt-right">{hoursMins(c.seconds)}</span>
              </div>
            )
          })}
        </div>
        <Group>
          <Row k="Total" v={`${hoursSpaced(total)} this week`} />
          <Row k="Sessions" v={String(inWeek.length)} />
        </Group>
      </>
    )
  }

  if (substrate === 'project') {
    const ms = tracker.value?.milestones || []
    const done = ms.filter((m) => m.done && !m.trackerUri).length
    return (
      <Group>
        <Row k="Steps" v={`${done} of ${ms.length} done`} />
        <Row k="To go" v={String(Math.max(0, ms.length - done))} />
      </Group>
    )
  }

  const days = new Set(inWeek.map((e) => e.value?.date)).size
  const word = substrate === 'list' ? 'notes' : substrate === 'game' ? 'matches' : 'rows'
  return (
    <Group>
      <Row k="This week" v={`${inWeek.length} ${word}`} />
      <Row k="Active days" v={`${days} of 7`} />
    </Group>
  )
}

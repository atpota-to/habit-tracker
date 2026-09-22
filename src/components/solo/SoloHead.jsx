import { useEffect, useMemo, useState } from 'react'
import Sw from '../mt/Sw.jsx'
import { useClock } from '../../state/trackerStore.js'
import { soloFigure, specLine } from '../../utils/soloView.js'

/**
 * The solo head — MULTITRACK §G "Solo (detail)", Solo-Time.dc.html.
 *
 * ONE block under the top bar: a 14px tape swatch, the track's name at 22px
 * (its emoji icon beside it at 14px when it has one — the only place an emoji
 * renders, §J), the spec line in dim 12px, and a figure block at the right
 * where there is one ("5 of 9", "14.2 of 20"). The slot is SILENT when there
 * is no reading: no em-dash, no false zero.
 *
 * The spec line is `soloView.specLine` — substrate, input method, its unit
 * and, when the figure does not already carry it, its goal: "Time · clock ·
 * goal 30 min a day" (Solo-Time.dc.html). What the body draws (categories,
 * fields, the step count) is not said here as well (§I).
 *
 * Presentational apart from the two pure readers it calls; it never writes.
 */
export default function SoloHead({ tracker, entries = [], now }) {
  const v = tracker?.value || {}
  const { running } = useClock()
  const mine = running && tracker && running.trackerUri === tracker.uri ? running : null

  // A running clock belongs to today's figure. It is read to the minute, so
  // half a minute is as often as this has to wake up.
  const [tick, setTick] = useState(0)
  useEffect(() => {
    if (!mine) return undefined
    const id = setInterval(() => setTick((n) => n + 1), 30000)
    return () => clearInterval(id)
  }, [mine])

  const figure = useMemo(() => {
    if (!tracker) return null
    const live = mine ? Math.max(0, Math.floor((Date.now() - Date.parse(mine.startedAt)) / 1000)) : 0
    return soloFigure(tracker, entries, now, live)
    // `tick` is the dependency that makes the live figure move.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker, entries, now, mine, tick])

  // One fact, one place (§I): a figure that already reads "6.1 of 20 km
  // this week" carries the goal, so the spec line leaves it out.
  const showsTarget = !!figure && / of /.test(figure.fig)
  const spec = useMemo(() => specLine(tracker, { goal: !showsTarget, now }), [tracker, showsTarget, now])

  if (!tracker) return null

  return (
    <div className="mt-solo-head">
      <div className="mt-solo-head-main">
        <div className="mt-solo-title">
          <Sw label={tracker} size="xl" />
          {v.icon ? (
            <span className="mt-solo-icon" aria-hidden="true">
              {v.icon}
            </span>
          ) : null}
          <span className="mt-h mt-ellipsis">{v.name || 'Untitled track'}</span>
        </div>
      </div>
      {figure ? (
        <div className="mt-solo-figure">
          <span className="mt-fig">{figure.fig}</span>
          {figure.sub ? <span className="mt-caps--s">{figure.sub}</span> : null}
        </div>
      ) : null}
      {/* The spec line runs the FULL width under both, as Solo-Time.dc.html
          draws it — a figure block must not squeeze it into three lines. */}
      {spec ? <div className="mt-solo-spec">{spec}</div> : null}
    </div>
  )
}

import { useEffect, useMemo, useState } from 'react'
import Sw from '../mt/Sw.jsx'
import { configLine } from '../TrackerSettings.jsx'
import { useClock } from '../../state/trackerStore.js'
import { substrateOf, inputMethodOf } from '../../constants/kinds.js'
import { goalClause, soloFigure } from '../../utils/soloView.js'

/**
 * The solo head — MULTITRACK §G "Solo (detail)", Solo-Time.dc.html.
 *
 * ONE block under the top bar: a 14px tape swatch, the track's name at 22px
 * (its emoji icon beside it at 14px when it has one — the only place an emoji
 * renders, §J), the spec line in dim 12px, and a figure block at the right
 * where there is one ("5 of 9", "14.2 of 20"). The slot is SILENT when there
 * is no reading: no em-dash, no false zero.
 *
 * The spec line is `configLine` (the same clauses the settings screen names)
 * plus the goal clause — "Time · clock · 3 categories · goal 30 min a day".
 *
 * Presentational apart from the two pure readers it calls; it never writes.
 */
export default function SoloHead({ tracker, entries = [], now }) {
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  const method = inputMethodOf(tracker)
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

  const spec = useMemo(() => {
    if (!tracker) return ''
    let clauses = []
    try {
      const cl = configLine(tracker, entries, substrate, method)
      clauses = typeof cl === 'string' ? [cl] : [...(cl?.config || []), ...(cl?.status || [])]
    } catch {
      clauses = []
    }
    const goal = goalClause(tracker)
    if (goal) clauses.push(goal)
    return clauses.filter(Boolean).join(' · ')
  }, [tracker, entries, substrate, method])

  const figure = useMemo(() => {
    if (!tracker) return null
    const live = mine ? Math.max(0, Math.floor((Date.now() - Date.parse(mine.startedAt)) / 1000)) : 0
    return soloFigure(tracker, entries, now, live)
    // `tick` is the dependency that makes the live figure move.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker, entries, now, mine, tick])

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
        {spec ? <div className="mt-solo-spec">{spec}</div> : null}
      </div>
      {figure ? (
        <div className="mt-solo-figure">
          <span className="mt-fig">{figure.fig}</span>
          {figure.sub ? <span className="mt-caps--s">{figure.sub}</span> : null}
        </div>
      ) : null}
    </div>
  )
}

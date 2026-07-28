import { useMemo } from 'react'
import { max, min } from 'd3-array'
import Bars from '../grain/Bars.jsx'
import { formatCompact } from '../../utils/format.js'
import { UNIT } from '../grain/constants.js'

// A dated series of real values. `points` = [{ key, date, value }] oldest→newest
// (from analytics.series). `goal` draws the target line.
//
// GRAIN: there is no line mark and no area fill — a series is drawn as flat
// marks, one per day, with a dashed accent goal line and two dim date labels.
// `area` is kept in the signature (the widget config model still stores the
// line/area distinction) but a fill would be decoration, so both render the same
// honest bars. `color`/`height` are accepted; height snaps to whole units.
export default function LineChart({ points = [], area = false, goal = null, color, height = 200, ariaLabel }) {
  // d3 still owns the maths: the value domain the marks are drawn against.
  const domain = useMemo(() => {
    const hi = max(points, (p) => Number(p.value) || 0) ?? 0
    const lo = min(points, (p) => Number(p.value) || 0) ?? 0
    return { hi: Math.max(hi, goal != null ? goal : -Infinity), lo }
  }, [points, goal])

  const units = Math.max(2, Math.round((Number(height) || UNIT * 4) / UNIT))

  if (!points.length) return <p className="g-lede">No data logged yet.</p>

  const label = (p) => (p.date instanceof Date ? p.date.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) : p.key)
  const data = points.map((p) => ({ key: p.key, label: label(p), value: p.value }))
  const axis = points.length > 1 ? [label(points[0]), label(points[points.length - 1])] : [label(points[0])]

  return (
    <Bars
      data={data}
      max={domain.hi > 0 ? domain.hi : undefined}
      goal={goal}
      height={`calc(var(--u) * ${units})`}
      axis={axis}
      format={formatCompact}
      ariaLabel={ariaLabel || (area ? 'Area series' : 'Line series')}
    />
  )
}

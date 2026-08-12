import { useMemo } from 'react'
import { max, min } from 'd3-array'
import Bars from '../grain/Bars.jsx'
import { formatNum } from '../../utils/format.js'
import { chartUnits, CHART_UNITS_DEFAULT } from './chartHeight.js'

// A dated series of real values. `points` = [{ key, date, value }] oldest→newest
// (from analytics.series). `goal` draws the target line.
//
// GRAIN: there is no line mark and no area fill — a series is drawn as flat
// marks, one per day, with a dashed accent goal line and two dim date labels.
// `area` is kept in the signature (the widget config model still stores the
// line/area distinction) but a fill would be decoration, so both render the same
// honest bars. `color`/`height` are accepted; height snaps to a sanctioned chart
// height (see ./chartHeight.js — 2u, 4u or 8u, default 4u).
//
// `baseline` rides through to `Bars`: `'auto'` lets an offset series (body
// weight, a barbell log) sit on a labelled floor instead of flattening into a
// solid block; pass `0` for anything that is a count.
export default function LineChart({ points = [], area = false, goal = null, baseline = 'auto', color, height, ariaLabel }) {
  // d3 still owns the maths: the value domain the marks are drawn against.
  const domain = useMemo(() => {
    // A null point is an unlogged day (analytics.fillDays) — it holds its place
    // in the strip but must not be read as a zero here, or one gap drags the
    // whole domain to the floor.
    const vals = points.map((p) => Number(p?.value)).filter(Number.isFinite)
    const hi = max(vals) ?? 0
    const lo = min(vals) ?? 0
    return { hi: Math.max(hi, goal != null ? goal : -Infinity), lo }
  }, [points, goal])

  // A chart block is 4u unless the caller asks for another sanctioned size.
  const units = height == null ? CHART_UNITS_DEFAULT : chartUnits(height)

  if (!points.length) return <p className="g-lede">No data logged yet.</p>

  const label = (p) => (p.date instanceof Date ? p.date.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) : p.key)
  const data = points.map((p) => ({ key: p.key, label: label(p), value: p.value }))
  const axis = points.length > 1 ? [label(points[0]), label(points[points.length - 1])] : [label(points[0])]

  return (
    <Bars
      data={data}
      max={domain.hi > 0 ? domain.hi : undefined}
      baseline={baseline}
      goal={goal}
      height={`calc(var(--u) * ${units})`}
      axis={axis}
      format={formatNum}
      ariaLabel={ariaLabel || (area ? 'Area series' : 'Line series')}
    />
  )
}

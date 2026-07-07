import { useMemo } from 'react'
import { scaleTime, scaleLinear } from 'd3-scale'
import { line as d3line, area as d3area, curveMonotoneX } from 'd3-shape'
import { extent, max, min } from 'd3-array'
import { useChartWidth } from './useChartWidth.js'
import { formatCompact } from '../../utils/format.js'

// Time-series line (optionally filled as an area) of real values over dates.
// `points` = [{ date: Date, value: number }] oldest→newest. `goal` draws a
// dashed reference line. Colors come from the --k CSS var set by the caller.
export default function LineChart({ points = [], area = false, goal = null, color, height = 200 }) {
  const [ref, width] = useChartWidth()
  const style = color ? { '--k': color } : undefined

  const geom = useMemo(() => {
    if (!width || points.length === 0) return null
    const m = { top: 10, right: 12, bottom: 22, left: 34 }
    const w = Math.max(width, 120)
    const iw = w - m.left - m.right
    const ih = height - m.top - m.bottom
    const xd = extent(points, (p) => p.date)
    // Single point → give the axis a day of width so it renders centered.
    if (xd[0] && xd[1] && +xd[0] === +xd[1]) {
      xd[0] = new Date(+xd[0] - 43200000)
      xd[1] = new Date(+xd[1] + 43200000)
    }
    const x = scaleTime().domain(xd).range([0, iw])
    const lo = Math.min(min(points, (p) => p.value) ?? 0, goal != null ? goal : Infinity, 0)
    const hi = Math.max(max(points, (p) => p.value) ?? 1, goal != null ? goal : -Infinity)
    const y = scaleLinear()
      .domain([lo, hi === lo ? lo + 1 : hi])
      .nice()
      .range([ih, 0])
    const lineGen = d3line()
      .x((p) => x(p.date))
      .y((p) => y(p.value))
      .curve(curveMonotoneX)
    const areaGen = d3area()
      .x((p) => x(p.date))
      .y0(ih)
      .y1((p) => y(p.value))
      .curve(curveMonotoneX)
    const yTicks = y.ticks(4)
    const xTicks = x.ticks(Math.min(5, Math.max(2, Math.floor(iw / 80))))
    return { m, w, iw, ih, x, y, lineGen, areaGen, yTicks, xTicks }
  }, [width, points, goal, height])

  return (
    <div className="chart" ref={ref} style={style}>
      {geom && (
        <svg width={geom.w} height={height} role="img" className="chart-svg">
          <g transform={`translate(${geom.m.left},${geom.m.top})`}>
            {geom.yTicks.map((t) => (
              <g key={t} transform={`translate(0,${geom.y(t)})`}>
                <line className="chart-grid" x1={0} x2={geom.iw} />
                <text className="chart-axis" x={-6} dy="0.32em" textAnchor="end">
                  {formatCompact(t)}
                </text>
              </g>
            ))}
            {geom.xTicks.map((t, i) => (
              // Anchor the first/last labels to the edge so they don't overrun
              // the plot (and the last doesn't collide with the y-axis numbers).
              <text
                key={i}
                className="chart-axis"
                x={geom.x(t)}
                y={geom.ih + 16}
                textAnchor={i === 0 ? 'start' : i === geom.xTicks.length - 1 ? 'end' : 'middle'}
              >
                {t.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })}
              </text>
            ))}
            {goal != null && (
              <line
                className="chart-goal"
                x1={0}
                x2={geom.iw}
                y1={geom.y(goal)}
                y2={geom.y(goal)}
                vectorEffect="non-scaling-stroke"
              />
            )}
            {area && <path className="chart-area" d={geom.areaGen(points)} />}
            <path className="chart-line" d={geom.lineGen(points)} vectorEffect="non-scaling-stroke" />
            {points.length <= 60 &&
              points.map((p) => <circle key={p.key || +p.date} className="chart-dot" cx={geom.x(p.date)} cy={geom.y(p.value)} r={2.5} />)}
          </g>
        </svg>
      )}
    </div>
  )
}

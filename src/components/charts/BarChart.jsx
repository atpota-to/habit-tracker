import { useMemo } from 'react'
import { scaleBand, scaleLinear } from 'd3-scale'
import { max } from 'd3-array'
import { useChartWidth } from './useChartWidth.js'
import { formatNum, formatCompact } from '../../utils/format.js'

// Per-period bars of real values. `bars` = [{ key, label, value }] oldest→newest.
export default function BarChart({ bars = [], color, height = 200 }) {
  const [ref, width] = useChartWidth()
  const style = color ? { '--k': color } : undefined

  const geom = useMemo(() => {
    if (!width || bars.length === 0) return null
    const m = { top: 10, right: 12, bottom: 26, left: 34 }
    const w = Math.max(width, 120)
    const iw = w - m.left - m.right
    const ih = height - m.top - m.bottom
    const x = scaleBand()
      .domain(bars.map((b) => b.key))
      .range([0, iw])
      .padding(0.25)
    const hi = max(bars, (b) => b.value) ?? 1
    const y = scaleLinear()
      .domain([Math.min(0, hi), hi <= 0 ? 1 : hi])
      .nice()
      .range([ih, 0])
    const y0 = y(0)
    const yTicks = y.ticks(4)
    // Label only every Nth bar so ticks don't collide on dense ranges.
    const step = Math.ceil(bars.length / Math.max(2, Math.floor(iw / 48)))
    return { m, w, iw, ih, x, y, y0, yTicks, step }
  }, [width, bars, height])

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
            {bars.map((b, i) => {
              const bx = geom.x(b.key)
              const top = geom.y(Math.max(0, b.value))
              const h = Math.abs(geom.y(b.value) - geom.y0)
              return (
                <g key={b.key}>
                  <rect className="chart-bar" x={bx} y={top} width={geom.x.bandwidth()} height={Math.max(h, 1)}>
                    <title>{`${b.label}: ${formatNum(b.value)}`}</title>
                  </rect>
                  {i % geom.step === 0 && (
                    // Edge bars anchor their label inward so it doesn't overrun
                    // the plot edges at narrow width.
                    <text
                      className="chart-axis"
                      x={bx + geom.x.bandwidth() / 2}
                      y={geom.ih + 16}
                      textAnchor={i === 0 ? 'start' : i === bars.length - 1 ? 'end' : 'middle'}
                    >
                      {b.label}
                    </text>
                  )}
                </g>
              )
            })}
          </g>
        </svg>
      )}
    </div>
  )
}

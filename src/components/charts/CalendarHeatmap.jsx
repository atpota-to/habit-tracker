import { useMemo } from 'react'
import { scaleLinear } from 'd3-scale'
import { useChartWidth } from './useChartWidth.js'
import { formatNum } from '../../utils/format.js'

// Contribution-style heatmap. `grid` comes from analytics.heatmapGrid and is
// granularity-agnostic: { cells:[{row,col,key,value,today,future}], rows, cols,
// rowLabels, colTicks }. Cells always shrink to fit the container width, so a
// full year of daily cells stays inside the card; weekly/monthly grids simply
// have fewer, larger cells. Intensity is opacity of the --k tracker color.
export default function CalendarHeatmap({ grid, color, height }) {
  const [ref, width] = useChartWidth()
  const style = color ? { '--k': color } : undefined

  const geom = useMemo(() => {
    if (!width || !grid || !grid.cells.length) return null
    const { rows, cols } = grid
    // Row labels are wider for years than weekday initials; size accordingly.
    const labelLeft = 30
    const labelTop = 14
    // Fit cells to the available width; only cap the max so sparse grids
    // (monthly) don't balloon. No hard minimum — dense grids just get small.
    const avail = width - labelLeft
    const rawCell = (avail - (cols - 1) * 3) / cols
    const cap = grid.granularity === 'monthly' ? 26 : grid.granularity === 'weekly' ? 20 : 16
    let cell = Math.min(cap, Math.max(3, rawCell))
    // Shrink the gap for tiny cells so a year of days still reads as a grid.
    const gap = cell < 6 ? 1 : cell < 11 ? 2 : 3
    cell = Math.min(cap, Math.max(2, (avail - (cols - 1) * gap) / cols))
    const step = cell + gap
    let hi = 0
    for (const c of grid.cells) if (c.value > hi) hi = c.value
    const intensity = scaleLinear().domain([0, hi || 1]).range([0.18, 1]).clamp(true)
    const h = labelTop + rows * step - gap
    return { labelLeft, labelTop, cell, step, gap, intensity, h }
  }, [width, grid])

  const svgH = geom ? Math.max(geom.h, height || 0) : height || 120

  return (
    <div className="chart heatmap-chart" ref={ref} style={style}>
      {geom && grid && (
        <svg width={width} height={svgH} role="img" className="chart-svg">
          {grid.colTicks.map((t, i) => {
            const x = geom.labelLeft + t.col * geom.step
            if (x > geom.labelLeft + (grid.cols - 0.5) * geom.step) return null
            return (
              <text key={`${t.col}-${i}`} className="chart-axis" x={x} y={10} textAnchor="start">
                {t.label}
              </text>
            )
          })}
          {grid.rowLabels.map((label, row) =>
            label ? (
              <text
                key={row}
                className="chart-axis"
                x={geom.labelLeft - 6}
                y={geom.labelTop + row * geom.step + geom.cell / 2}
                dy="0.32em"
                textAnchor="end"
              >
                {label}
              </text>
            ) : null,
          )}
          {grid.cells.map((c) => {
            const x = geom.labelLeft + c.col * geom.step
            const y = geom.labelTop + c.row * geom.step
            const logged = c.value != null && !c.future
            const fill = logged && c.value > 0 ? 'var(--k)' : 'var(--color-ring-track)'
            const opacity = logged && c.value > 0 ? geom.intensity(c.value) : c.future ? 0.25 : 1
            return (
              <rect
                key={`${c.row}-${c.col}-${c.key}`}
                x={x}
                y={y}
                width={geom.cell}
                height={geom.cell}
                rx={2}
                fill={fill}
                opacity={opacity}
                className={c.today ? 'hm-today' : undefined}
              >
                <title>{`${c.key}${c.value != null ? ` · ${formatNum(c.value)}` : ''}`}</title>
              </rect>
            )
          })}
        </svg>
      )}
    </div>
  )
}

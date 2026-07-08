import { useMemo } from 'react'
import { scaleLinear } from 'd3-scale'
import { useChartWidth } from './useChartWidth.js'
import { formatNum } from '../../utils/format.js'

const WEEKDAY = ['Mon', '', 'Wed', '', 'Fri', '', '']

// GitHub-style contribution calendar. `cells` come from analytics.calendarCells
// (column-major, 7 rows/week). Intensity is opacity of the --k tracker color, so
// it stays theme-correct; unlogged days show the track color.
export default function CalendarHeatmap({ cells = [], color, height = 132 }) {
  const [ref, width] = useChartWidth()
  const style = color ? { '--k': color } : undefined

  const geom = useMemo(() => {
    if (!width || cells.length === 0) return null
    const labelLeft = 26 // room for weekday labels
    const labelTop = 14 // room for month labels
    const gap = 3
    const minCell = 6
    const avail = width - labelLeft
    // How many weeks fit at the minimum cell size? In a narrow (half-width
    // widget) cell 26 weeks would overflow the svg; trim to the most recent
    // weeks that fit so the grid never spills past the card. Cells are
    // column-major (7 rows/week), so slice whole weeks off the front.
    const fitWeeks = Math.max(1, Math.floor((avail + gap) / (minCell + gap)))
    const allWeeks = Math.ceil(cells.length / 7)
    const shown = allWeeks > fitWeeks ? cells.slice((allWeeks - fitWeeks) * 7) : cells
    const weeks = Math.ceil(shown.length / 7)
    const cell = Math.max(minCell, Math.min(18, (avail - (weeks - 1) * gap) / weeks))
    const step = cell + gap
    let hi = 0
    for (const c of shown) if (c.value > hi) hi = c.value
    const intensity = scaleLinear().domain([0, hi || 1]).range([0.18, 1]).clamp(true)
    // Month labels: mark the column where the month changes.
    const months = []
    let prevMonth = -1
    for (let col = 0; col < weeks; col++) {
      const top = shown[col * 7]
      if (!top) continue
      const mo = top.date.getMonth()
      if (mo !== prevMonth) {
        months.push({ col, label: top.date.toLocaleDateString(undefined, { month: 'short' }) })
        prevMonth = mo
      }
    }
    const h = labelTop + 7 * step - gap
    return { weeks, labelLeft, labelTop, gap, cell, step, intensity, months, hi, h, cells: shown }
  }, [width, cells])

  return (
    <div className="chart heatmap-chart" ref={ref} style={style}>
      {geom && (
        <svg width={width} height={geom.h} role="img" className="chart-svg">
          {geom.months.map((m) => (
            <text
              key={`${m.col}-${m.label}`}
              className="chart-axis"
              x={geom.labelLeft + m.col * geom.step}
              y={10}
              textAnchor="start"
            >
              {m.label}
            </text>
          ))}
          {WEEKDAY.map((d, row) =>
            d ? (
              <text
                key={row}
                className="chart-axis"
                x={geom.labelLeft - 6}
                y={geom.labelTop + row * geom.step + geom.cell / 2}
                dy="0.32em"
                textAnchor="end"
              >
                {d}
              </text>
            ) : null,
          )}
          {geom.cells.map((c, i) => {
            const col = Math.floor(i / 7)
            const row = i % 7
            const x = geom.labelLeft + col * geom.step
            const y = geom.labelTop + row * geom.step
            const logged = c.value != null && !c.future
            const fill = logged && c.value > 0 ? 'var(--k)' : 'var(--color-ring-track)'
            const opacity = logged && c.value > 0 ? geom.intensity(c.value) : c.future ? 0.25 : 1
            // Calendar cells are DOTS (circles) — the calendar grid's one round
            // exception in the square-edged system (matches Heatmap.jsx, the
            // profile year grid, and the landing heatmap).
            const r = geom.cell / 2
            return (
              <circle
                key={c.key}
                cx={x + r}
                cy={y + r}
                r={r}
                fill={fill}
                opacity={opacity}
                className={c.today ? 'hm-today' : undefined}
              >
                <title>{`${c.key}${c.value != null ? ` · ${formatNum(c.value)}` : ''}`}</title>
              </circle>
            )
          })}
        </svg>
      )}
    </div>
  )
}

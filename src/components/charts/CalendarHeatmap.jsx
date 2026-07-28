import { useMemo } from 'react'
import { useChartWidth } from './useChartWidth.js'
import { formatNum } from '../../utils/format.js'
import { cx } from '../../utils/grain.js'

// The contribution calendar. `cells` come from analytics.calendarCells
// (column-major, 7 rows per week).
//
// GRAIN: the CORE SAMPLE grid — one square per day, filled where the day was
// logged, `--hr` where it was not, transparent in the future. No colour ramp, no
// intensity scale, no round dots: density IS the reading.
//
// THE CELL IS A SQUARE. A calendar that is not on a square grid is not a
// calendar — it is seven bars. So the edge is derived from BOTH the available
// width and the fixed seven-row height, the smaller wins, and the grid is
// left-aligned at its natural size rather than stretched to fill. Only when even
// the minimum square will not fit are whole weeks trimmed off the front (the
// most recent weeks are kept).
const GAP = 1
const MIN_CELL = 3
const MAX_CELL = 15 // 7 rows + 6 gaps = 111px ≈ 4u, the tallest a chart block goes

export default function CalendarHeatmap({ cells = [], color, height, ariaLabel }) {
  const [ref, width] = useChartWidth()

  const geom = useMemo(() => {
    if (!width || cells.length === 0) return null
    // Whole weeks only, so every column is a real Monday→Sunday run.
    const fitWeeks = Math.max(1, Math.floor((width + GAP) / (MIN_CELL + GAP)))
    const allWeeks = Math.ceil(cells.length / 7)
    const weeks = Math.min(allWeeks, fitWeeks)
    const shown = allWeeks > weeks ? cells.slice((allWeeks - weeks) * 7) : cells

    // The square edge: as wide as the width allows, never taller than the
    // block's height budget.
    const fromWidth = Math.floor((width - (weeks - 1) * GAP) / weeks)
    const fromHeight = Math.floor((Number(height) > 0 ? Number(height) - 6 * GAP : Infinity) / 7)
    const cell = Math.max(MIN_CELL, Math.min(fromWidth, fromHeight, MAX_CELL))

    const first = shown.find((c) => c?.date)
    const last = [...shown].reverse().find((c) => c?.date)
    const mo = (c) => (c?.date ? c.date.toLocaleDateString(undefined, { month: 'short' }) : null)
    const axis = [mo(first), mo(last)].filter(Boolean)
    return {
      shown,
      weeks,
      cell,
      gridW: weeks * cell + (weeks - 1) * GAP,
      gridH: 7 * cell + 6 * GAP,
      axis: axis[0] === axis[1] ? axis.slice(0, 1) : axis,
    }
  }, [width, cells, height])

  return (
    <div ref={ref}>
      {geom && (
        <div style={{ width: `${geom.gridW}px`, maxWidth: '100%' }}>
          <div
            className="g-core-cells"
            style={{
              gridTemplateColumns: `repeat(${geom.weeks}, ${geom.cell}px)`,
              gridTemplateRows: `repeat(7, ${geom.cell}px)`,
              gap: `${GAP}px`,
              width: `${geom.gridW}px`,
              height: `${geom.gridH}px`,
            }}
            role="img"
            aria-label={ariaLabel || 'Calendar of logged days'}
          >
            {geom.shown.map((c) => {
              const logged = c.value != null && !c.future
              return (
                <i
                  key={c.key}
                  className={cx(
                    'g-core-cell',
                    logged && c.value > 0 && 'g-core-cell--on',
                    c.future && 'g-core-cell--void',
                    c.today && 'g-core-cell--today'
                  )}
                  title={`${c.key}${c.value != null ? ` · ${formatNum(c.value)}` : ''}`}
                />
              )
            })}
          </div>
          {geom.axis.length > 0 && (
            <div className="g-bars-axis">
              {geom.axis.map((m, i) => (
                <span key={`${m}-${i}`}>{m}</span>
              ))}
            </div>
          )}
        </div>
      )}
    </div>
  )
}

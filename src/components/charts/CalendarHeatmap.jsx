import { useMemo } from 'react'
import { useChartWidth } from './useChartWidth.js'
import { formatNum } from '../../utils/format.js'
import { cx } from '../../utils/grain.js'
import { UNIT } from '../grain/constants.js'

// The contribution calendar. `cells` come from analytics.calendarCells
// (column-major, 7 rows per week).
//
// GRAIN: the CORE SAMPLE grid — one square per day, filled where the day was
// logged, `--hr` where it was not, transparent in the future. No colour ramp, no
// intensity scale, no round dots: density IS the reading.
//
// THE CELL IS A SQUARE. A calendar that is not on a square grid is not a
// calendar — it is seven bars. Only when even the minimum square will not fit
// are whole weeks trimmed off the front (the most recent weeks are kept).
//
// WIDTH DRIVES THE CELL; THE HEIGHT IS DERIVED. A heatmap is seven rows tall, so
// its height is an OUTCOME, not a budget. Capping the cell at 15px (a 4u block)
// drew a 13-week calendar 207px wide in a 358px column — 151px, 42% of the
// paper, left blank to its right, with the month labels bunched into the left
// 58%. So the square grows to whatever the column allows, and the block height
// is then snapped DOWN to a whole unit (never up: rounding up would widen the
// grid past the column it has to fit in).
const GAP = 1
const MIN_CELL = 3
const MIN_UNITS = 4 // a chart block is never shorter than 4u
const MAX_UNITS = 8 // …nor taller than a doubled one

// The largest square whose 7 rows + 6 gaps land on a whole unit, at or under
// `cell`. Returns the cell edge; falls back to `cell` when even MIN_UNITS is
// taller than the width allows (a narrow screen with many weeks).
function snapCell(cell) {
  let best = null
  for (let u = MIN_UNITS; u <= MAX_UNITS; u += 1) {
    const c = Math.floor((u * UNIT - 6 * GAP) / 7)
    if (c <= cell) best = c
  }
  return best ?? cell
}

export default function CalendarHeatmap({ cells = [], color, height, ariaLabel }) {
  const [ref, width] = useChartWidth()

  const geom = useMemo(() => {
    if (!width || cells.length === 0) return null
    // Whole weeks only, so every column is a real Monday→Sunday run.
    const fitWeeks = Math.max(1, Math.floor((width + GAP) / (MIN_CELL + GAP)))
    const allWeeks = Math.ceil(cells.length / 7)
    const weeks = Math.min(allWeeks, fitWeeks)
    const shown = allWeeks > weeks ? cells.slice((allWeeks - weeks) * 7) : cells

    // The square edge: as wide as the column allows, snapped down so the seven
    // rows it implies measure a whole number of units. An explicit `height` is
    // still honoured as a ceiling for the callers that pass one.
    const fromWidth = Math.floor((width - (weeks - 1) * GAP) / weeks)
    const fromHeight = Math.floor((Number(height) > 0 ? Number(height) - 6 * GAP : Infinity) / 7)
    const cell = Math.max(MIN_CELL, snapCell(Math.min(fromWidth, fromHeight)))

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

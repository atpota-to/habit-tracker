import { useMemo } from 'react'
import { useChartWidth } from './useChartWidth.js'
import { cellTint, formatNum } from '../../utils/insightsView.js'

/**
 * The calendar — one SQUARE per day, seven rows, weeks running left to right.
 * `cells` come from `analytics.calendarCells` (column-major, 7 per week).
 *
 * MULTITRACK: the squares are the track's TAPE LABEL at four tints (§A.2), a
 * day that passed empty is the grid line, a day in the future is paper.
 * Colour names the track, never its status — there is no green for kept and
 * no red for missed, and the intensity is a quantity, not a judgement.
 *
 * THE CELL IS A SQUARE. A calendar that is not on a square grid is seven bars,
 * so the square grows to whatever the column allows (3–16px) and whole weeks
 * are trimmed off the FRONT only when even the smallest square will not fit.
 * The block's height is an outcome of its width, never a budget.
 */
const GAP = 1
const MIN_CELL = 3
const MAX_CELL = 16

export default function CalendarHeatmap({ cells = [], label, ariaLabel }) {
  const [ref, width] = useChartWidth()

  const geom = useMemo(() => {
    if (!width || cells.length === 0) return null
    const fitWeeks = Math.max(1, Math.floor((width + GAP) / (MIN_CELL + GAP)))
    const allWeeks = Math.ceil(cells.length / 7)
    const weeks = Math.min(allWeeks, fitWeeks)
    const shown = allWeeks > weeks ? cells.slice((allWeeks - weeks) * 7) : cells

    const cell = Math.max(MIN_CELL, Math.min(MAX_CELL, Math.floor((width - (weeks - 1) * GAP) / weeks)))
    const top = shown.reduce((m, c) => (Number(c?.value) > m ? Number(c.value) : m), 0)

    const first = shown.find((c) => c?.date)
    const last = [...shown].reverse().find((c) => c?.date)
    const mo = (c) => (c?.date ? c.date.toLocaleDateString(undefined, { month: 'short' }) : null)
    const ends = [mo(first), mo(last)].filter(Boolean)
    return {
      shown,
      weeks,
      cell,
      top,
      gridW: weeks * cell + (weeks - 1) * GAP,
      gridH: 7 * cell + 6 * GAP,
      ends: ends[0] === ends[1] ? ends.slice(0, 1) : ends,
    }
  }, [width, cells])

  return (
    <div ref={ref} className="mt-chart-cal" data-label={label || 'grey'}>
      {geom ? (
        <div style={{ width: `${geom.gridW}px`, maxWidth: '100%' }}>
          <div
            className="mt-chart-cells"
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
              const tint = c.future ? null : cellTint(c.value, geom.top)
              return (
                <i
                  key={c.key}
                  className={
                    c.future ? 'mt-chart-cell mt-chart-cell--future' : tint ? 'mt-chart-cell mt-chart-cell--on' : 'mt-chart-cell'
                  }
                  style={tint ? { '--mt-tint': tint } : undefined}
                  title={`${c.key}${c.value != null ? ` · ${formatNum(c.value)}` : ''}`}
                />
              )
            })}
          </div>
          {geom.ends.length > 0 ? (
            <div className="mt-chart-ends mt-caps--s">
              {geom.ends.map((m, i) => (
                <span key={`${m}-${i}`}>{m}</span>
              ))}
            </div>
          ) : null}
        </div>
      ) : null}
    </div>
  )
}

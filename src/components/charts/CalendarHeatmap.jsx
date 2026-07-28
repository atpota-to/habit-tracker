import { useMemo } from 'react'
import { useChartWidth } from './useChartWidth.js'
import { formatNum } from '../../utils/format.js'
import { cx } from '../../utils/grain.js'

// The contribution calendar. `cells` come from analytics.calendarCells
// (column-major, 7 rows per week).
//
// GRAIN: the CORE SAMPLE grid — one square per day, filled where the day was
// logged, `--hr` where it was not, transparent in the future. No colour ramp, no
// intensity scale, no round dots: density IS the reading. The container is
// measured so only the weeks that fit are drawn (whole weeks trimmed off the
// front, most recent kept), which keeps every cell a real square.
export default function CalendarHeatmap({ cells = [], color, height, ariaLabel }) {
  const [ref, width] = useChartWidth()

  const geom = useMemo(() => {
    if (!width || cells.length === 0) return null
    const MIN_COL = 5 // 4px cell + the 1px grid gap
    const fitWeeks = Math.max(1, Math.floor(width / MIN_COL))
    const allWeeks = Math.ceil(cells.length / 7)
    const shown = allWeeks > fitWeeks ? cells.slice((allWeeks - fitWeeks) * 7) : cells
    const first = shown.find((c) => c?.date)
    const last = [...shown].reverse().find((c) => c?.date)
    const mo = (c) => (c?.date ? c.date.toLocaleDateString(undefined, { month: 'short' }) : null)
    const axis = [mo(first), mo(last)].filter(Boolean)
    return { shown, weeks: Math.ceil(shown.length / 7), axis: axis[0] === axis[1] ? axis.slice(0, 1) : axis }
  }, [width, cells])

  return (
    <div ref={ref}>
      {geom && (
        <>
          <div
            className="g-core-cells"
            style={{
              gridTemplateColumns: `repeat(${geom.weeks}, 1fr)`,
              gridTemplateRows: 'repeat(7, 1fr)',
              width: '100%',
              height: 'calc(var(--u) * 2)',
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
                    c.today && 'g-core-cell--today',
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
        </>
      )}
    </div>
  )
}

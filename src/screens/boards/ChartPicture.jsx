// One board chart's drawing (plan P6.8): the ui charts on the tracker's tint,
// chosen by utils/dashboard.js#widgetTile. A line is a TrendLine, bars are
// MiniBars, a split is an HBar; the calendar is drawn here (week columns of
// day cells, four steps from the busiest day down, utils/dashboard.js#
// heatmapColumns, shaded on a ramp that grows stronger in both themes). A goal is a
// dashed line across the chart, placed in % of the chart's height (computed
// geometry, the one inline style allowed).
import { HBar, MiniBars, TrendLine } from '../../ui'
import s from './Boards.module.css'

function GoalLine({ top }) {
  if (top == null) return null
  return <span className={s.goal} style={{ top: `${top}%` }} aria-hidden="true" />
}

/** A calendar of week columns, Monday at the top; a cell's shade is its day against the busiest day. */
export function Heatmap({ cols = [], label }) {
  return (
    <div className={s.heat} role="img" aria-label={label} style={{ '--weeks': cols.length || 1 }}>
      {cols.map((col, i) => (
        <span key={i} className={s.heatCol} aria-hidden="true">
          {col.map((c) => (
            <span key={c.key} className={s.cell} data-step={c.step || undefined} data-future={c.future || undefined} data-today={c.today || undefined} />
          ))}
        </span>
      ))}
    </div>
  )
}

/**
 * @param {{ chart: object|null, alt: string, height?: number }} props  `chart` from widgetTile
 */
export default function ChartPicture({ chart, alt, height }) {
  if (!chart) return null
  if (chart.kind === 'line') {
    return (
      <div className={s.chartBox}>
        <TrendLine values={chart.values} min={chart.min} max={chart.max} height={height || 64} label={alt} />
        <GoalLine top={chart.goalTop} />
      </div>
    )
  }
  if (chart.kind === 'bars') {
    return (
      <div className={s.chartBox}>
        <MiniBars values={chart.values} max={chart.max} height={height || 64} label={alt} longLabels={chart.labels} />
        <GoalLine top={chart.goalTop} />
      </div>
    )
  }
  if (chart.kind === 'heatmap') return <Heatmap cols={chart.cols} label={alt} />
  if (chart.kind === 'split') return <HBar segments={chart.segments} label={alt || undefined} />
  return null
}

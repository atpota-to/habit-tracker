import { useMemo } from 'react'
import { max } from 'd3-array'
import FlatBars from './FlatBars.jsx'
import { capBars, formatNum } from '../../utils/insightsView.js'

/**
 * Per-period bars of real values — MULTITRACK §G "Charts".
 *
 * `bars` = `[{ key, label, value }]` oldest → newest, straight out of
 * `analytics.buckets`; d3 still owns the domain top. Drawn as FLAT BARS (one
 * row per period, `Solo-Dataset.dc.html`) in the track's tape label, with the
 * goal as a dashed ink line. Nothing is rounded, nothing is stacked, there is
 * no axis furniture and no legend.
 *
 * A year of daily buckets is not 365 rows: the chart shows the most recent
 * `cap` of them and the widget's head says the scope.
 */
export default function BarChart({ bars = [], label, goal = null, format = formatNum, cap = 12, period = 'period', ariaLabel }) {
  const top = useMemo(() => max(bars, (b) => (b?.value == null ? undefined : Number(b.value))) ?? 0, [bars])
  const { rows, of } = useMemo(() => capBars(bars, cap), [bars, cap])

  if (!bars.length) return <p className="mt-meta mt-dim">Nothing logged yet.</p>

  // A cap that trims says so: a chart never drops periods in silence.
  const note = of > rows.length ? `the last ${rows.length} ${period}s of ${of}` : null

  return (
    <FlatBars
      rows={rows.map((b) => ({ key: b.key, label: b.label || b.key, value: b.value, empty: b.empty }))}
      max={top > 0 ? top : undefined}
      label={label}
      goal={goal}
      note={note}
      format={format}
      ariaLabel={ariaLabel || 'Totals by period'}
    />
  )
}

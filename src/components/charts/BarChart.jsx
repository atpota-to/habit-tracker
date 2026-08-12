import { useMemo } from 'react'
import { max } from 'd3-array'
import Bars from '../grain/Bars.jsx'
import { formatNum } from '../../utils/format.js'
import { chartUnits, CHART_UNITS_DEFAULT } from './chartHeight.js'

// Per-period bars of real values. `bars` = [{ key, label, value }] oldest→newest
// (from analytics.buckets — the only source of the maths).
//
// GRAIN: the flat `Bars` primitive. No grid, no axis furniture, no tick text
// beyond the first/last period label; ink marks, one accent only if a goal notch
// is drawn. `color` is accepted for call-site compatibility and ignored.
export default function BarChart({
  bars = [],
  color,
  height,
  goal = null,
  baseline = 'auto',
  format = formatNum,
  ariaLabel,
}) {
  // d3 still owns the maths: the domain top the bars are drawn against. A null
  // is an empty period (analytics.fillBuckets), not a zero — d3 skips it.
  const top = useMemo(() => max(bars, (b) => (b?.value == null ? undefined : Number(b.value))) ?? 0, [bars])
  // A chart block is 4u unless the caller asks for another sanctioned size.
  const units = height == null ? CHART_UNITS_DEFAULT : chartUnits(height)

  if (!bars.length) return <p className="g-lede">No data logged yet.</p>

  const axis = bars.length > 1 ? [bars[0].label, bars[bars.length - 1].label] : [bars[0].label]

  return (
    <Bars
      data={bars}
      max={top > 0 ? top : undefined}
      baseline={baseline}
      goal={goal}
      height={`calc(var(--u) * ${units})`}
      axis={axis}
      format={format}
      ariaLabel={ariaLabel || 'Bar chart'}
    />
  )
}

import { useMemo } from 'react'
import { max } from 'd3-array'
import Bars from '../grain/Bars.jsx'
import { formatNum } from '../../utils/format.js'
import { UNIT } from '../grain/constants.js'

// Per-period bars of real values. `bars` = [{ key, label, value }] oldest→newest
// (from analytics.buckets — the only source of the maths).
//
// GRAIN: the flat `Bars` primitive. No grid, no axis furniture, no tick text
// beyond the first/last period label; ink marks, one accent only if a goal notch
// is drawn. `color` is accepted for call-site compatibility and ignored.
export default function BarChart({
  bars = [],
  color,
  height = 200,
  goal = null,
  baseline = 'auto',
  format = formatNum,
  ariaLabel,
}) {
  // d3 still owns the maths: the domain top the bars are drawn against.
  const top = useMemo(() => max(bars, (b) => Number(b.value) || 0) ?? 0, [bars])
  // Charts are sized in units (§B rule 5) — snap a pixel height to whole units,
  // floor 2u, so a caller's intent survives without breaking the grid.
  const units = Math.max(2, Math.round((Number(height) || UNIT * 4) / UNIT))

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

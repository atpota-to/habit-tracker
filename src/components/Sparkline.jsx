import Bars, { Spark } from './grain/Bars.jsx'
import { UNIT } from './grain/constants.js'

// A tiny inline series. `points` are numbers (oldest→newest). Optional `goal`.
//
// GRAIN: a retired shape kept at this path for its call sites, reimplemented
// over the `Spark` primitive — a 1u strip of flat marks, no stroke, no area
// fill, no goal glow. When a `goal` is given it upgrades to `Bars` so the dashed
// accent target line can be drawn. `color` is accepted and ignored.
export default function Sparkline({ points = [], goal, color, height, ariaLabel }) {
  const data = points.map((v, i) => ({ key: i, label: String(i), value: Number(v) || 0 }))
  if (goal == null) return <Spark data={data} ariaLabel={ariaLabel} />
  const units = Math.max(1, Math.round((Number(height) || UNIT) / UNIT))
  return <Bars data={data} goal={goal} height={`calc(var(--u) * ${units})`} ariaLabel={ariaLabel} />
}

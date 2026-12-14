import { labelAttr } from '../labels.js'
import s from './RouteLine.module.css'

/**
 * RouteLine: a workout's route as one line in its label's colour, with no
 * map under it (D-28 decision 3): no tiles, no streets, nothing fetched.
 * Geometry in, a drawing out; the caller projects the line
 * (screens/shared/RouteFigure.jsx over utils/route.js#projectRoute), so this
 * knows nothing of polylines or places.
 *
 * Props
 *   d             the SVG path data, in the viewBox's units
 *   start, end    { x, y }: the first and last points. The start is a ring,
 *                 the end a filled dot: they differ by shape, never colour.
 *                 Where they meet (a loop kept whole) the dot sits in the
 *                 ring, so both still show.
 *   width, height the viewBox. The drawing keeps its aspect (meet), centred
 *                 in its box, never squashed.
 *   align         "center" (the default) or "end": the viewBox against the
 *                 box's right edge (a viewBox only as wide as the drawing,
 *                 so the line sits flush right: the summary's thumbnail)
 *   label         the accessible name ("Route of the run on Saturday,
 *                 10.2 km"); the drawing itself is hidden from the tree
 *   size          "sm" (a History row, a sheet's thumbnail: 64 by 48),
 *                 "md" (a tile or a card) or "lg" (a tracker's page)
 *   tone          "tint" (on the label's tint: a tile), "surface" (on a
 *                 page or a panel, the default) or "solid" (white on the
 *                 label's solid), as TrendLine's
 *   color         a label id; leave it out to inherit the nearest data-label
 */
const HEIGHTS = { sm: 48, md: 88, lg: 180 }
const MARKS = { sm: 3, md: 4, lg: 5.5 }

export default function RouteLine({ d, start, end, width, height, label, size = 'md', tone = 'surface', align = 'center', color, className }) {
  const sz = HEIGHTS[size] ? size : 'md'
  const r = MARKS[sz]
  // A loop that ends where it started: the dot inside the ring, drawn over it.
  const together = !!(start && end) && Math.hypot(start.x - end.x, start.y - end.y) < r * 2
  return (
    <span
      className={[s.root, className].filter(Boolean).join(' ')}
      data-size={sz}
      data-tone={tone}
      data-label={color ? labelAttr(color, 'RouteLine') : undefined}
      role="img"
      aria-label={label || 'Route'}
      style={{ '--h': `${HEIGHTS[sz]}px` }}
    >
      <svg className={s.svg} viewBox={`0 0 ${width} ${height}`} preserveAspectRatio={align === 'end' ? 'xMaxYMid meet' : 'xMidYMid meet'} aria-hidden="true" focusable="false">
        {d && <path className={s.line} d={d} vectorEffect="non-scaling-stroke" />}
        {end && !together && <circle className={s.end} cx={end.x} cy={end.y} r={r * 0.8} />}
        {start && <circle className={s.start} cx={start.x} cy={start.y} r={r} vectorEffect="non-scaling-stroke" />}
        {end && together && <circle className={s.end} cx={start.x} cy={start.y} r={r * 0.4} />}
      </svg>
    </span>
  )
}

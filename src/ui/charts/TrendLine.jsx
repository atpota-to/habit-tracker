import s from './TrendLine.module.css'

/**
 * TrendLine: a measurement over time as one plain line, no dots (DD3
 * "Weight"). Plain numbers in, oldest first; nulls are skipped.
 *
 * - `min` / `max`: the scale, defaulting to the data's range (a flat run
 *   draws a flat line through the middle).
 * - `tone`: "tint" (the default), "solid" (white on a label solid) or
 *   "surface" (the label's mark on a page or panel, 3:1 in both themes).
 * - Text alternative: `label` (e.g. "Weight from 72.0 to 71.4 kg this
 *   month"), else first and last values.
 */
export default function TrendLine({
  values = [],
  min,
  max,
  height = 34,
  tone = 'tint',
  label,
  format = (v) => String(v),
  className,
}) {
  const pts = values.map((v, i) => [i, v]).filter(([, v]) => v != null)
  const lo = min ?? Math.min(...pts.map(([, v]) => v))
  const hi = max ?? Math.max(...pts.map(([, v]) => v))
  const n = Math.max(1, values.length - 1)
  const pad = 10
  const y = (v) => (hi === lo ? 50 : pad + (1 - (v - lo) / (hi - lo)) * (100 - 2 * pad))
  const points = pts.map(([i, v]) => `${(i / n) * 100},${y(v)}`).join(' ')
  const alt =
    label ||
    (pts.length
      ? `From ${format(pts[0][1])} to ${format(pts[pts.length - 1][1])}`
      : 'No entries yet')

  return (
    <span
      className={[s.root, className].filter(Boolean).join(' ')}
      data-tone={tone}
      role="img"
      aria-label={alt}
      style={{ '--h': `${height}px` }}
    >
      <svg className={s.svg} viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true" focusable="false">
        {pts.length > 1 && <polyline className={s.line} points={points} vectorEffect="non-scaling-stroke" />}
      </svg>
    </span>
  )
}

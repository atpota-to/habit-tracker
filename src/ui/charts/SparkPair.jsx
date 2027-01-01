import s from './SparkPair.module.css'

const PAD = 12

/**
 * SparkPair: one period's running line over the period before's, on one
 * scale (D-51; spec §6 "Trends and Insights": Insights' What changed).
 *
 * - `now` / `before`: plain numbers, oldest first; a null is a day with no
 *   reading yet and is skipped. Both run along the longer one's days, so a
 *   period still in progress stops part of the way across, under or over
 *   where the last one stood that day.
 * - `lo` / `hi`: the scale both share (default: the data's range).
 * - `before` is a 1.5px grey line; `now` is 2px in the label's mark and ends
 *   in a dot ringed in the surface under it (`--under`, the page by
 *   default).
 * - With `label` it is `role="img"`; without, it is decorative
 *   (`aria-hidden`), for a row whose words already say the change.
 * - `drawKey`: a new value draws the line in again.
 */
export default function SparkPair({ now = [], before = [], lo, hi, height = 28, label, drawKey, className }) {
  const n = Math.max(1, Math.max(now.length, before.length) - 1)
  const all = [...now, ...before].filter((v) => v != null)
  const min = lo ?? (all.length ? Math.min(...all) : 0)
  const max = hi ?? (all.length ? Math.max(...all) : 1)
  const y = (v) => (max === min ? 50 : PAD + (1 - (v - min) / (max - min)) * (100 - 2 * PAD))
  const pointsOf = (values) =>
    values
      .map((v, i) => (v == null ? null : [(i / n) * 100, y(v)]))
      .filter(Boolean)
  const a = pointsOf(now)
  const b = pointsOf(before)
  const line = (pts) => pts.map(([px, py]) => `${px},${py}`).join(' ')
  const end = a[a.length - 1]

  return (
    <span
      className={[s.root, className].filter(Boolean).join(' ')}
      role={label ? 'img' : undefined}
      aria-label={label || undefined}
      aria-hidden={label ? undefined : 'true'}
      style={{ '--h': `${height}px` }}
    >
      <svg className={s.svg} viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true" focusable="false">
        {b.length > 1 && <polyline className={s.before} points={line(b)} vectorEffect="non-scaling-stroke" />}
        {a.length > 1 && <polyline key={drawKey} className={s.now} points={line(a)} vectorEffect="non-scaling-stroke" />}
      </svg>
      {end && <span key={drawKey} className={s.dot} style={{ '--x': `${end[0]}%`, '--y': `${end[1]}%` }} />}
    </span>
  )
}

import { formatFixed } from '../../utils/format.js'
import s from './Ring.module.css'

const R = 33
const C = 2 * Math.PI * R
const figure = (n) => formatFixed(n, 6, { trim: true })

/**
 * Ring: a daily count against its target (D5, DD3 "Water", 5/8). The track is
 * the label's soft shade, the arc its mark, and the centre reads "5/8".
 *
 * - `value`, `max`: plain numbers.
 * - `size`: px (80 on a phone tile, 84 on desktop).
 * - `centre`: replace the centre text (a node); `unit` adds nothing visible
 *   but goes into the composed text alternative.
 * - Text alternative: `label` (e.g. "5 of 8 glasses today"), else
 *   "5 of 8 today".
 */
export default function Ring({ value = 0, max = 1, size = 84, centre, label, unit, className }) {
  const frac = max > 0 ? Math.max(0, Math.min(1, value / max)) : 0
  const alt = label || `${figure(value)} of ${figure(max)}${unit ? ` ${unit}` : ''} today`
  return (
    <span
      className={[s.root, className].filter(Boolean).join(' ')}
      role="img"
      aria-label={alt}
      style={{ '--size': `${size}px` }}
    >
      <svg className={s.svg} viewBox="0 0 80 80" aria-hidden="true" focusable="false">
        <circle className={s.track} cx="40" cy="40" r={R} />
        {frac > 0 && (
          <circle
            className={s.arc}
            cx="40"
            cy="40"
            r={R}
            strokeDasharray={frac >= 1 ? undefined : `${frac * C} ${C}`}
          />
        )}
      </svg>
      <span className={s.centre} aria-hidden="true">
        {centre ?? (
          <>
            {figure(value)}
            <span className={s.of}>/{figure(max)}</span>
          </>
        )}
      </span>
    </span>
  )
}

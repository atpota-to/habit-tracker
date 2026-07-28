import { Link } from 'react-router-dom'
import { cx, isToday, rightAlign } from '../../utils/grain.js'

const STATE_CLASS = {
  kept: 'g-core-cell--on',
  partial: 'g-core-cell--part',
  missed: '',
  none: 'g-core-cell--void',
}

/**
 * CoreSample — the dashboard primitive. One horizontal band per tracker: 28 day
 * cells with TODAY AT THE RIGHT EDGE, filled where the day was kept. A column
 * of them reads like a geological core, which is denser and more honest than a
 * grid of tiles.
 *
 * `days: [{ date, state }]` runs oldest → newest and is right-aligned into
 * `cells`; a shorter history is padded on the left with voids, a longer one is
 * trimmed from the left.
 *
 *   <CoreSample label="Water" days={days} value="6/7" to={`/t/${rkey}`} />
 */
export default function CoreSample({
  label,
  days = [],
  cells = 28,
  value,
  onPress,
  to,
  ariaLabel,
  className,
  ...rest
}) {
  const series = rightAlign(days, cells, null)
  const interactive = to != null || typeof onPress === 'function'
  // §B rule 1: any row a finger can act on is 2u. A read-only core band stays
  // 1u; the moment it becomes a link it grows past the 44px touch minimum.
  const cls = cx('g-core', interactive ? 'g-u2 g-u--press' : 'g-u', className)

  const body = (
    <>
      <span
        className="g-core-label g-trunc"
        style={{ display: 'flex', alignItems: 'center', gap: 'var(--sp-3)', minWidth: 0 }}
      >
        <span className="g-trunc">{label}</span>
        {value != null && <span className="g-v g-nowrap">{value}</span>}
      </span>
      <span className="g-core-cells" aria-hidden="true">
        {series.map((d, i) => (
          <i
            key={d?.date ?? `pad-${i}`}
            className={cx(
              'g-core-cell',
              STATE_CLASS[d?.state] ?? (d ? '' : STATE_CLASS.none),
              d?.date && isToday(d.date) && 'g-core-cell--today',
            )}
            title={d?.date || undefined}
          />
        ))}
      </span>
    </>
  )

  if (to != null) {
    return (
      <Link to={to} className={cls} aria-label={ariaLabel || (typeof label === 'string' ? label : undefined)} {...rest}>
        {body}
      </Link>
    )
  }
  if (typeof onPress === 'function') {
    return (
      <button
        type="button"
        className={cls}
        onClick={onPress}
        aria-label={ariaLabel || (typeof label === 'string' ? label : undefined)}
        {...rest}
      >
        {body}
      </button>
    )
  }
  return (
    <div className={cls} {...rest}>
      {body}
    </div>
  )
}

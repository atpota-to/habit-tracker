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
 * Two forms. The default is the 2u inline row (name left, strip right) for
 * sites where the core is one reading among others (Insights, profiles).
 * `band` is the 4u "core-sample band with label" of §B — the HOME BOARD's
 * form: the name line at full voice over a full-width 1u strip, so a tracker
 * reads as an item rather than a line.
 *
 *   <CoreSample label="Water" days={days} value="6/7" to={`/t/${rkey}`} />
 *   <CoreSample band label="Water" days={days} value="1.2 L" onPress={…} />
 */
export default function CoreSample({
  label,
  days = [],
  cells = 28,
  value,
  band = false,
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
  // The stacked board band is 4u in every state — its strip alone is 1u.
  const unit = band ? 'g-u4' : interactive ? 'g-u2' : 'g-u'
  const cls = cx('g-core', band && 'g-core--band', unit, interactive && 'g-u--press', className)

  const body = (
    <>
      {/* The NAME takes the free space and truncates last; the value is an
          auto-width slot beside it. Sharing the cell evenly let a neighbouring
          value decide whether the name survived — "Steps" rendered "Ste…" at
          320px while a longer name with a one-character value fitted fine.
          In the band the line owns the full width and the value sits hard
          right, over the strip's right edge — today's cell. */}
      <span
        className="g-core-label"
        style={{
          display: 'flex',
          alignItems: 'center',
          gap: 'var(--sp-3)',
          minWidth: 0,
          ...(band ? { width: '100%', justifyContent: 'space-between' } : null),
        }}
      >
        <span className="g-trunc" style={{ flex: '0 1 auto', minWidth: 0 }}>
          {label}
        </span>
        {value != null && <span className="g-v g-nowrap" style={{ flex: 'none' }}>{value}</span>}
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

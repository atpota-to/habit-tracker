import { forwardRef } from 'react'
import { Link } from 'react-router-dom'
import { ChevronRight } from 'lucide-react'
import { cx } from '../../utils/grain.js'

const UNIT_CLASS = { 1: 'g-u', 2: 'g-u2', 4: 'g-u4' }
const TONE_CLASS = { ink: 'g-v', accent: 'g-v g-v--ac', quiet: 'g-v g-v--q' }

/**
 * Row — THE UNIT ROW, and the thing every screen is made of.
 *
 * 1 unit (28px) when it is read-only, 2 units (56px) the moment a finger can
 * act on it — 28px is below the 44px touch minimum, so `to` / `href` / `onPress`
 * promote the row to 2u unless you pass `units={1}` deliberately.
 *
 * Composition: `label` + `value` is the default layout; pass `children` to take
 * the row over entirely (they land inside `.g-row`, which is `pointer-events:
 * none` so gestures reach the row itself — add `.g-row--pe` yourself via
 * `rowClassName` if you nest a real control).
 *
 *   <Group>
 *     <Row label="Water" value="1.25 L" sub="3 day streak" />
 *     <Row label="Notifications" to="/settings/notifications" chevron />
 *     <Row units={2} onPress={log}><span className="g-k">…</span></Row>
 *   </Group>
 */
const Row = forwardRef(function Row(
  {
    units,
    top = false,
    bare = false,
    flush = false,
    press = false,
    on = false,
    to,
    href,
    onPress,
    label,
    sub,
    value,
    tone = 'ink',
    icon,
    chevron = false,
    disabled = false,
    as = 'div',
    className,
    rowClassName,
    children,
    ariaLabel,
    ...rest
  },
  ref,
) {
  // A row a finger can act on is 2u — 28px is under the 44px touch minimum.
  // Disabling it must not change its height, so sizing reads `actionable`.
  const actionable = to != null || href != null || typeof onPress === 'function'
  const interactive = actionable && !disabled
  const u = units ?? (actionable ? 2 : 1)
  const cls = cx(
    UNIT_CLASS[u] || UNIT_CLASS[1],
    top && 'g-u--top',
    bare && 'g-u--bare',
    flush && 'g-u--flush',
    (press || interactive) && 'g-u--press',
    on && 'g-u--on',
    className,
  )

  const body = children ?? (
    <>
      {icon != null && <span className="g-row-icon">{icon}</span>}
      {label != null && (
        <span className={cx('g-k', sub != null && 'g-k--stack', 'g-trunc')}>
          <b>{label}</b>
          {sub != null && <span className="g-sub">{sub}</span>}
        </span>
      )}
      {value != null && <span className={TONE_CLASS[tone] || TONE_CLASS.ink}>{value}</span>}
      {chevron && (
        <span className="g-chev" aria-hidden="true">
          <ChevronRight size={16} />
        </span>
      )}
    </>
  )

  const inner = <div className={cx('g-row', rowClassName)}>{body}</div>

  if (to != null && !disabled) {
    return (
      <Link ref={ref} to={to} className={cls} aria-label={ariaLabel} {...rest}>
        {inner}
      </Link>
    )
  }
  if (href != null && !disabled) {
    return (
      <a ref={ref} href={href} className={cls} aria-label={ariaLabel} {...rest}>
        {inner}
      </a>
    )
  }
  if (typeof onPress === 'function') {
    return (
      <button ref={ref} type="button" className={cls} onClick={onPress} disabled={disabled} aria-label={ariaLabel} {...rest}>
        {inner}
      </button>
    )
  }
  const Tag = as || 'div'
  return (
    <Tag ref={ref} className={cls} aria-disabled={disabled || undefined} aria-label={ariaLabel} {...rest}>
      {inner}
    </Tag>
  )
})

export default Row

/**
 * Group — a hairline-bounded run of rows. Opens with a top hairline and the
 * last row loses its bottom one, so a group reads as one block of structure
 * without a card, a panel or a shadow.
 *
 * `top={false}` needs `.g-group[data-top='false'] { border-top: 0 }` in
 * `01-unit.css` (there is no modifier class for it in the vocabulary).
 */
export function Group({ top = true, className, children, ...rest }) {
  return (
    <div className={cx('g-group', className)} data-top={top ? undefined : 'false'} {...rest}>
      {children}
    </div>
  )
}

/** List — the same run of rows, named for data rather than settings. */
export function List({ className, children, ...rest }) {
  return (
    <div className={cx('g-list', className)} {...rest}>
      {children}
    </div>
  )
}

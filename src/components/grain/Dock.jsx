import { Link } from 'react-router-dom'
import { haptic } from '../../utils/haptics.js'
import { cx } from '../../utils/grain.js'
import { HAPTIC } from './constants.js'

/**
 * Dock — the bottom chrome: a --tap-high utility shelf (bell · theme ·
 * settings · status) over a 2u main row (tabs + the ink action cell). Sticky,
 * not fixed — the document is the scroll region and `--scroll-buffer` keeps
 * iOS from reflowing it. Opaque paper, no blur.
 *
 *   <Dock util={<><NotifBell /><ThemeToggle /><span className="g-status">…</span></>}>
 *     <div className="g-dock-tabs">{tabs}</div>
 *     <DockAction onClick={openQuickLog} ariaLabel="Quick log" icon={<Plus size={20} />} />
 *   </Dock>
 */
export default function Dock({ util, children, className, ...rest }) {
  return (
    <nav className={cx('g-dock', className)} {...rest}>
      <div className="g-dock-inner">
        {util != null && <div className="g-dock-util">{util}</div>}
        <div className="g-dock-main">{children}</div>
      </div>
    </nav>
  )
}

/**
 * Tab — one dock tab. Active is INK plus a 2px ink marker; never the accent —
 * nav is chrome, and the accent is reserved for live and derived values.
 */
export function Tab({ to, label, icon, active = false, onClick, className, ...rest }) {
  const body = (
    <>
      {icon}
      {icon ? <span className="g-sr">{label}</span> : <span className="g-label">{label}</span>}
      {active && <span className="g-tab-mark" aria-hidden="true" />}
    </>
  )
  const cls = cx('g-tab', active && 'g-tab--on', className)
  const press = (e) => {
    haptic(HAPTIC.pick)
    if (onClick) onClick(e)
  }
  if (to != null) {
    return (
      <Link to={to} className={cls} aria-label={label} aria-current={active ? 'page' : undefined} onClick={press} {...rest}>
        {body}
      </Link>
    )
  }
  return (
    <button type="button" className={cls} aria-label={label} aria-current={active ? 'page' : undefined} onClick={press} {...rest}>
      {body}
    </button>
  )
}

/**
 * DockAction — the quick-log cell: an ink-filled RECTANGLE at the end of the
 * dock. Never a pill, never a circle, never a floating action button. It
 * mirrors to the other side under `[data-hand='left']`.
 */
export function DockAction({ onClick, ariaLabel = 'Quick log', icon, className, ...rest }) {
  return (
    <button
      type="button"
      className={cx('g-dock-act', className)}
      aria-label={ariaLabel}
      onClick={(e) => {
        haptic(HAPTIC.commit)
        if (onClick) onClick(e)
      }}
      {...rest}
    >
      {icon}
    </button>
  )
}

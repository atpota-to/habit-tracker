import { cx } from '../../utils/grain.js'

/**
 * PageHead — the top of every page: a title, an optional count or actions on
 * the right, and ONE dim sentence underneath that answers "how am I doing".
 * This replaces the Observatory's PageGreeting / SkyKicker entirely.
 *
 *   <PageHead title="Trackers" note="4 of 6 kept. Water's short." count={6} />
 */
export default function PageHead({ title, note, count, actions, className, children, ...rest }) {
  return (
    <>
      <header className={cx('g-page-head', className)} {...rest}>
        <h1 className="g-h1 g-trunc">{title}</h1>
        {(count != null || actions != null) && (
          <div className="g-inline">
            {count != null && <span className="g-count">{count}</span>}
            {actions}
          </div>
        )}
      </header>
      {note != null && <p className="g-page-note">{note}</p>}
      {children}
    </>
  )
}

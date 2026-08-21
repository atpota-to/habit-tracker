import { cx } from '../../utils/grain.js'

/**
 * PageHead — the top of every page: ONE block. The title with its dim sentence
 * directly beneath it on the left ("how am I doing" — the only greeting there
 * is), and an optional count/actions cluster on the right, all above a single
 * hairline. The note used to be a separate paragraph below the head's rule,
 * which spent an extra ~1u of chrome on every screen and left the head's right
 * half empty; stacked, the head answers name + state in one glance and the
 * tools sit beside it.
 *
 *   <PageHead title="Friday" note="4 of 6 kept. Water's short." actions={…} />
 */
export default function PageHead({ title, note, count, actions, className, children, ...rest }) {
  return (
    <>
      <header className={cx('g-page-head', className)} {...rest}>
        <div className="g-page-head-main">
          <h1 className="g-h1 g-trunc">{title}</h1>
          {note != null && <p className="g-page-note">{note}</p>}
        </div>
        {(count != null || actions != null) && (
          <div className="g-page-actions">
            {count != null && <span className="g-count">{count}</span>}
            {actions}
          </div>
        )}
      </header>
      {children}
    </>
  )
}

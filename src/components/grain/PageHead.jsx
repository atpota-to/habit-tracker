import { cx } from '../../utils/grain.js'

/**
 * PageHead — the top of every page: ONE block. The title with its dim sentence
 * directly beneath it on the left ("how am I doing" — the only greeting there
 * is), and an optional count/actions cluster on the right, all above a single
 * hairline. The note takes NO user text — a name is of any length and this is
 * one line; count them or say "one", and let the sections do the naming. The
 * note used to be a separate paragraph below the head's rule,
 * which spent an extra ~1u of chrome on every screen and left the head's right
 * half empty; stacked, the head answers name + state in one glance and the
 * tools sit beside it.
 *
 * `meta` is the RECORD line — a strip, stacked under the note in the same
 * column (`.g-page-meta`). Not a second sentence and not a section: the head
 * answers what day it is and how today is going, so the record of the days
 * behind it belongs in the same glance, above the same one hairline — drawn,
 * because the sentence above it is already the written half. A count beside
 * the strip would be that sentence's shape twice; it goes in the aria-label.
 *
 *   <PageHead title="Friday" note="4 of 6 kept. One's short." actions={…}
 *             meta={<DayDots days={week} ariaLabel="5 of the last 7 days kept" />} />
 */
export default function PageHead({ title, note, meta, count, actions, className, children, ...rest }) {
  return (
    <>
      <header className={cx('g-page-head', className)} {...rest}>
        <div className="g-page-head-main">
          <h1 className="g-h1 g-trunc">{title}</h1>
          {note != null && <p className="g-page-note">{note}</p>}
          {meta != null && <div className="g-page-meta">{meta}</div>}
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

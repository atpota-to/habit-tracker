import { Link } from 'react-router-dom'
import { cx } from './cx.js'

/**
 * BackLink — "‹ Tracks" in the top bar's left slot.
 *
 *   <BackLink to="/">Tracks</BackLink>
 *   <BackLink onClick={back}>Back</BackLink>
 *
 * "‹" is one of the four marks a word cannot make (docs/multitrack.md §J), and
 * it is the ONLY chevron in navigation — there are no icon back buttons.
 * The word beside it names where you are going, not "Back", whenever the
 * caller knows it.
 *
 * `to` renders a router link, `onClick` a button (for a sheet's own history).
 */
export default function BackLink({ to, onClick, className, children, ...rest }) {
  const cls = cx('mt-s', 'mt-dim', className)
  const inner = (
    <>
      <span aria-hidden="true">‹</span> {children}
    </>
  )
  if (to) {
    return (
      <Link to={to} className={cls} onClick={onClick} {...rest}>
        {inner}
      </Link>
    )
  }
  return (
    <button type="button" className={cls} onClick={onClick} {...rest}>
      {inner}
    </button>
  )
}

import { Link } from 'react-router-dom'
import { cx } from './cx.js'
import { setNextNav } from '../../utils/navDirection.js'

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
 * `to` renders a router link, `onClick` a button (a page's own close). Both
 * read as leaving: the page slides out the way it came (§A.5), whichever
 * the caller chose.
 */
export default function BackLink({ to, onClick, className, children, ...rest }) {
  const cls = cx('mt-s', 'mt-dim', className)
  const inner = (
    <>
      <span aria-hidden="true">{'‹\u00A0'}</span>
      {children}
    </>
  )
  const press = (e) => {
    setNextNav('pop')
    if (onClick) onClick(e)
  }
  if (to) {
    return (
      <Link to={to} className={cls} onClick={press} viewTransition {...rest}>
        {inner}
      </Link>
    )
  }
  return (
    <button type="button" className={cls} onClick={press} {...rest}>
      {inner}
    </button>
  )
}

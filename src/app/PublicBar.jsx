// PublicBar: the way in on a public page signed out (P6.19, D-22): Create an
// account and Sign in, the one call to act. Both are real links to
// /create-account and /sign-in carrying this address (location state
// `from`, screens/auth/authWords.js#returnPathFor: the query kept, `ref` and
// the OAuth trip's own params dropped), and both pages hand it to login(), so
// OAuth returns to the page. Never login() from here: there is no handle,
// and a host would mean a new account.
//
//   place="top"   desktop: a banner across the canvas, the brand at the left
//                 (a link to the landing, carrying the address too) and the
//                 pair at md at the right, at the page's 1120px measure
//   place="foot"  phone: the landing's sticky foot (spec 4.1's flow foot),
//                 the pair in equal halves at lg, a nav named for both
//                 ("Sign in or create an account")
//
// PublicLayout draws both and CSS shows the one for the width, so the tab
// order follows what shows. One sentence at most, who invited you, where an
// invite was opened (D-78, screens/invite/InvitedBy.jsx): the brand leads to the
// landing, which says what the app is.
import { Link, useLocation } from 'react-router-dom'
import { Button, ScrollFoot } from '../ui'
import Brand from '../screens/auth/Brand.jsx'
import InvitedBy from '../screens/invite/InvitedBy.jsx'
import { returnPathFor } from '../screens/auth/authWords.js'
import s from './PublicLayout.module.css'

const SIGN_IN = '/sign-in'
const CREATE = '/create-account'

export default function PublicBar({ place = 'foot' }) {
  const { pathname, search } = useLocation()
  const from = returnPathFor(pathname + search)
  const top = place === 'top'
  const size = top ? 'md' : 'lg'
  const pair = (
    <div className={s.wayIn}>
      <Button variant="secondary" size={size} href={CREATE} linkAs={Link} state={{ from }} className={s.create}>
        Create an account
      </Button>
      <Button variant="primary" size={size} href={SIGN_IN} linkAs={Link} state={{ from }} className={s.signIn}>
        Sign in
      </Button>
    </div>
  )
  if (top) {
    return (
      <header className={s.top}>
        <div className={s.bar}>
          <Link to="/" state={{ from }} className={s.brand}>
            <Brand hidden={false} />
          </Link>
          <InvitedBy className={s.invited} />
          {pair}
        </div>
      </header>
    )
  }
  return (
    <ScrollFoot as="nav" className={s.foot} aria-label="Sign in or create an account">
      <InvitedBy className={s.invited} />
      {pair}
    </ScrollFoot>
  )
}

// BackLink: "‹ Friends", the way up from a sub-page (spec 4.1; D0b, D12, D13,
// D15, DD3).
//
//   <BackLink href="/friends" linkAs={Link}>Friends</BackLink>
//   <BackLink onClick={goBack}>Back</BackLink>
//   <BackLink href="/" linkAs={Link} state={{ from }} link>What is [App name]?</BackLink>
//
// `state` rides a router link (`linkAs`) only; anything else goes to the
// element.
// 44px tall, 16px 700, a 22px chevron. Screen readers hear "Back to Friends"
// (the visible word is part of the name, WCAG 2.5.3); pass plain={true} when
// the words already say it ("Back"). It takes the colour of where it sits, so
// it works on a tracker's solid header (D6, D13).
//
// link={true} is the back slot holding a way on that isn't back (a cold
// public page's "What is [App name]?" to the landing, app/nav.js
// #usePublicBack): a text Button with no chevron and no "Back to", drawn as
// the sign-in page's own top link (screens/auth/SignIn.jsx). In a sub-page's
// back row (PageHeader, a profile's head) its words start on the title's
// edge; a SolidHero places it on its own edge.
import { forwardRef } from 'react'
import Button from './Button.jsx'
import { Icons } from './icons.jsx'
import s from './BackLink.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const BackLink = forwardRef(function BackLink({ href, linkAs: LinkAs, onClick, plain = false, link = false, state, className, children, ...rest }, ref) {
  if (link) {
    return (
      <Button ref={ref} variant="text" size="sm" href={href} linkAs={LinkAs} state={LinkAs ? state : undefined} onClick={onClick} className={cx(s.link, className)} {...rest}>
        {children}
      </Button>
    )
  }
  const body = (
    <>
      <Icons.chevronLeft size={22} strokeWidth={2.4} />
      {!plain && <span className="sr">Back to </span>}
      <span>{children}</span>
    </>
  )
  const props = { ref, className: cx(s.back, className), onClick, ...rest }
  if (href !== undefined) {
    return LinkAs ? (
      <LinkAs {...props} to={href} state={state}>
        {body}
      </LinkAs>
    ) : (
      <a {...props} href={href}>
        {body}
      </a>
    )
  }
  return (
    <button {...props} type="button">
      {body}
    </button>
  )
})

export default BackLink

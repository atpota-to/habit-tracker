// BackLink: "‹ Friends", the way up from a sub-page (spec 4.1; D0b, D12, D13,
// D15, DD3).
//
//   <BackLink href="/friends" linkAs={Link}>Friends</BackLink>
//   <BackLink onClick={goBack}>Back</BackLink>
//   <BackLink href="/" linkAs={Link} state={{ from }} plain>What is [App name]?</BackLink>
//
// `state` rides a router link (`linkAs`) only; anything else goes to the
// element.
// 44px tall, 16px 700, a 22px chevron. Screen readers hear "Back to Friends"
// (the visible word is part of the name, WCAG 2.5.3); pass plain={true} when
// the words already say it ("Back"). It takes the colour of where it sits, so
// it works on a tracker's solid header (D6, D13).
import { forwardRef } from 'react'
import { Icons } from './icons.jsx'
import s from './BackLink.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const BackLink = forwardRef(function BackLink({ href, linkAs: LinkAs, onClick, plain = false, state, className, children, ...rest }, ref) {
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

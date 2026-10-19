// BackLink: "‹ Friends", the way up from a sub-page (spec 4.1; D0b, D12, D13,
// D15, DD3).
//
//   <BackLink href="/friends" linkAs={Link}>Friends</BackLink>
//   <BackLink onClick={goBack}>Back</BackLink>
//
// 44px tall, 16px 700, a 22px chevron. Screen readers hear "Back to Friends"
// (the visible word is part of the name, WCAG 2.5.3); pass plain={true} when
// the words already say it ("Back"). It takes the colour of where it sits, so
// it works on a tracker's solid header (D6, D13).
import { forwardRef } from 'react'
import s from './BackLink.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const BackLink = forwardRef(function BackLink({ href, linkAs: LinkAs, onClick, plain = false, className, children, ...rest }, ref) {
  const body = (
    <>
      <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
        <path d="M14.5 6l-6 6 6 6" />
      </svg>
      {!plain && <span className="sr">Back to </span>}
      <span>{children}</span>
    </>
  )
  const props = { ref, className: cx(s.back, className), onClick, ...rest }
  if (href !== undefined) {
    return LinkAs ? (
      <LinkAs {...props} to={href}>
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

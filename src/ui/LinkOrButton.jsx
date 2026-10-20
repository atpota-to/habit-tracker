// LinkOrButton: the one place that decides how an action renders. With
// `href` it is a link (through `linkAs`, a router link that receives
// `to={href}`, or a plain <a>); without it, a <button type="button">.
// Every other prop goes to the element, and the ref reaches it.
//
//   <LinkOrButton href="/profile/mira" linkAs={Link} className={s.name}>Mira</LinkOrButton>
//   <LinkOrButton onClick={open} className={s.name}>Mira</LinkOrButton>
import { forwardRef } from 'react'

const LinkOrButton = forwardRef(function LinkOrButton({ href, linkAs: LinkAs, type = 'button', children, ...rest }, ref) {
  if (href === undefined)
    return (
      <button ref={ref} type={type} {...rest}>
        {children}
      </button>
    )
  if (LinkAs)
    return (
      <LinkAs ref={ref} {...rest} to={href}>
        {children}
      </LinkAs>
    )
  return (
    <a ref={ref} {...rest} href={href}>
      {children}
    </a>
  )
})

export default LinkOrButton

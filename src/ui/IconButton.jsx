// IconButton: a 44px round button with an icon and no words. Spec 5; D1, D4b,
// D11, D13, D15.
//
//   <IconButton label="Find people" icon={<SearchIcon />} />
//   <IconButton label="Notifications, 2 new" icon={<BellIcon />} badge />
//   <IconButton label="Close" variant="bare" icon={<CloseIcon />} onClick={close} />
//
// Props
//   label     required: the accessible name (aria-label). Logged as an error
//             when missing, so the gallery shoot fails.
//   icon      the svg (it is wrapped aria-hidden)
//   variant   'fill' (--fill, default) | 'bare' (no fill, inherits colour:
//             right on a solid card or the dark check-in) | 'wash' (the dark
//             wash used on a label solid) | 'outline' (surface with a field
//             outline: D9's minus and plus inside a sunken card)
//   size     'sm' 44px (default) | 'md' 48px | 'lg' 52px
//   badge     a dot at the top right (put the count in the label)
//   pressed   for a toggle: sets aria-pressed and the --fill-on state
//   href / linkAs  render a link instead (linkAs gets `to={href}`)
//   Anything else (onClick, aria-haspopup, aria-expanded...) goes to the element.
import { forwardRef } from 'react'
import s from './IconButton.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const VARIANTS = { fill: s.fill, bare: s.bare, wash: s.wash, outline: s.outline }
const SIZES = { sm: s.sm, md: s.md, lg: s.lg }

const IconButton = forwardRef(function IconButton(
  { label, icon, variant = 'fill', size = 'sm', badge = false, pressed, href, linkAs: LinkAs, type = 'button', className, children, ...rest },
  ref,
) {
  if (!label && !rest['aria-labelledby'] && import.meta.env?.DEV) {
    console.error('IconButton needs a label (its aria-label).')
  }
  const cls = cx(s.button, VARIANTS[variant] || s.fill, SIZES[size] || s.sm, className)
  const inner = (
    <>
      <span className={s.icon} aria-hidden="true">
        {icon || children}
      </span>
      {badge && <span className={s.badge} aria-hidden="true" />}
    </>
  )
  // aria-pressed is a button state; a link cannot be pressed.
  if (href !== undefined && pressed !== undefined && import.meta.env?.DEV) {
    console.warn('IconButton: `pressed` is ignored on a link (href).')
  }
  const common = {
    ref,
    className: cls,
    'aria-label': label,
    'aria-pressed': pressed === undefined || href !== undefined ? undefined : !!pressed,
    ...rest,
  }
  if (href !== undefined) {
    if (LinkAs) return <LinkAs {...common} to={href}>{inner}</LinkAs>
    return (
      <a {...common} href={href}>
        {inner}
      </a>
    )
  }
  return (
    <button {...common} type={type}>
      {inner}
    </button>
  )
})

export default IconButton

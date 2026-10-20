// Button: the one button. Spec 5 (Actions), 3.4, 3.5; D1, D4b, D7 to D16, DD4, DD5.
//
//   <Button>Next</Button>                                   primary, 56px
//   <Button variant="secondary">Back</Button>
//   <Button variant="label" color="brick" full>Log 5.9 km</Button>
//   <Button variant="on-dark" iconEnd={<ArrowIcon />} full>Start</Button>
//   <Button variant="text" size="sm" href="/friends/groups">See all</Button>
//   <Button kbd="Enter" busy>Next: goal</Button>
//
// Props
//   variant   'primary' (ink, the one per screen) | 'secondary' (--fill) |
//             'label' (a tracker's solid: set color, or data-label on an
//             ancestor such as the card it sits on) | 'on-dark' (white on the
//             check-in) | 'on-solid' (white with the label's on-white text,
//             on a check-in card: D2b "Log 5.9 km") | 'on-solid-outline' (an
//             outline on a card: D2c "Change it first") | 'outline' (surface
//             with a field outline, for a secondary on the desktop canvas,
//             DD4) | 'text' (no fill; takes the colour of its surroundings)
//   size      'lg' 56px (default) | 'md' 52px (a desktop panel) | 'sm' 44px
//   color     a label id (brick, slate, mustard, moss, plum, kraft, grey);
//             sets data-label on the button
//   full      fills the row: in a flex row it takes the space that is left,
//             and the buttons and picks beside it keep their natural width
//             (they do not shrink below their words)
//   sub       a second, smaller line under the words (D0b "First check-in"
//             over "4 questions, about a minute"): 60px tall, part of the
//             accessible name
//   pill      fully round ends (the small header buttons in D1 and D16)
//   icon      node before the text; iconEnd: node after it (both aria-hidden)
//   kbd       a key hint shown after the text (hidden on touch)
//   busy      shows a spinner, sets aria-busy and ignores presses, but keeps
//             focus and the accessible name; busyLabel adds hidden words
//             ("Saving") for screen readers
//   disabled  native disabled on a button; on a link, aria-disabled and no href
//   href      renders a link; linkAs renders that component with `to={href}`
//             (pass react-router's Link from a screen; ui/ never imports it)
//   Anything else (onClick, type, aria-*, data-*) goes to the element.
import { forwardRef } from 'react'
import Kbd from './Kbd.jsx'
import { labelAttr } from './labels.js'
import s from './Button.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const VARIANTS = {
  primary: s.primary,
  secondary: s.secondary,
  label: s.label,
  'on-dark': s.onDark,
  'on-solid': s.onSolid,
  'on-solid-outline': s.onSolidOutline,
  outline: s.outline,
  text: s.text,
}
const SIZES = { lg: s.lg, md: s.md, sm: s.sm }

const Button = forwardRef(function Button(
  {
    variant = 'primary',
    size = 'lg',
    color,
    full = false,
    sub,
    pill = false,
    icon,
    iconEnd,
    kbd,
    busy = false,
    busyLabel,
    disabled = false,
    href,
    linkAs: LinkAs,
    type = 'button',
    className,
    children,
    onClick,
    ...rest
  },
  ref,
) {
  const cls = cx(
    s.button,
    VARIANTS[variant] || s.primary,
    SIZES[size] || s.lg,
    full && s.full,
    sub && s.hasSub,
    pill && s.pill,
    icon && s.hasIcon,
    iconEnd && s.hasIconEnd,
    busy && s.busy,
    className,
  )

  const inner = (
    <>
      <span className={s.content}>
        {icon && (
          <span className={s.icon} aria-hidden="true">
            {icon}
          </span>
        )}
        {sub ? (
          <span className={s.words}>
            <span className={s.main}>{children}</span>
            <span className={s.sub}>{sub}</span>
          </span>
        ) : (
          <span className={s.words}>{children}</span>
        )}
        {iconEnd && (
          <span className={s.icon} aria-hidden="true">
            {iconEnd}
          </span>
        )}
        {kbd && <Kbd className={s.kbd}>{kbd}</Kbd>}
      </span>
      {busy && (
        <span className={s.spinner} aria-hidden="true">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round">
            <path d="M12 3.5a8.5 8.5 0 1 0 8.5 8.5" />
          </svg>
        </span>
      )}
      {busy && busyLabel && <span className="sr">{busyLabel}</span>}
    </>
  )

  const inert = busy || disabled
  const handleClick = (e) => {
    if (inert) {
      e.preventDefault()
      return
    }
    onClick?.(e)
  }
  const common = {
    ref,
    className: cls,
    'data-label': labelAttr(color, 'Button'),
    'aria-busy': busy || undefined,
    onClick: handleClick,
    ...rest,
  }

  if (href !== undefined) {
    const linkProps = disabled ? { 'aria-disabled': 'true', role: 'link' } : busy ? { 'aria-disabled': 'true' } : {}
    if (LinkAs && !disabled) return <LinkAs {...common} {...linkProps} to={href}>{inner}</LinkAs>
    return (
      <a {...common} {...linkProps} href={disabled ? undefined : href}>
        {inner}
      </a>
    )
  }

  return (
    <button {...common} type={type} disabled={disabled || undefined} aria-disabled={busy ? 'true' : rest['aria-disabled'] ? 'true' : undefined}>
      {inner}
    </button>
  )
})

export default Button

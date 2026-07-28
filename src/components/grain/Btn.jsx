import { forwardRef } from 'react'
import { Link } from 'react-router-dom'
import { Loader2 } from 'lucide-react'
import { cx } from '../../utils/grain.js'

const VARIANT = {
  default: '',
  primary: 'g-btn--primary',
  quiet: 'g-btn--quiet',
  danger: 'g-btn--danger',
}
const SIZE = { md: '', sm: 'g-btn--sm', lg: 'g-btn--lg' }

/**
 * Btn — a bordered rectangle. Never a pill, never a circle, radius 0 always.
 * `to` renders a router Link, `href` an anchor, otherwise a real `<button>`.
 *
 *   <Btn variant="primary" block onClick={save}>Save</Btn>
 *   <Btn variant="quiet" size="sm" to="/settings">Settings</Btn>
 *   <Btn iconOnly icon={<X size={18} />} ariaLabel="Close" />
 */
const Btn = forwardRef(function Btn(
  {
    variant = 'default',
    size = 'md',
    block = false,
    icon,
    iconOnly = false,
    loading = false,
    disabled = false,
    type = 'button',
    to,
    href,
    onClick,
    ariaLabel,
    className,
    children,
    ...rest
  },
  ref,
) {
  const cls = cx(
    'g-btn',
    VARIANT[variant] ?? '',
    SIZE[size] ?? '',
    block && 'g-btn--block',
    iconOnly && 'g-btn--icon',
    className,
  )
  const body = (
    <>
      {loading ? <Loader2 size={16} className="g-spin" aria-hidden="true" /> : icon}
      {!iconOnly && children}
    </>
  )
  const off = disabled || loading

  if (to != null && !off) {
    return (
      <Link ref={ref} to={to} className={cls} aria-label={ariaLabel} onClick={onClick} {...rest}>
        {body}
      </Link>
    )
  }
  if (href != null && !off) {
    return (
      <a ref={ref} href={href} className={cls} aria-label={ariaLabel} onClick={onClick} {...rest}>
        {body}
      </a>
    )
  }
  return (
    <button
      ref={ref}
      type={type}
      className={cls}
      disabled={off}
      aria-label={ariaLabel}
      aria-busy={loading || undefined}
      onClick={onClick}
      {...rest}
    >
      {body}
    </button>
  )
})

export default Btn

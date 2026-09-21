import { forwardRef } from 'react'
import { Link } from 'react-router-dom'
import { cx } from './cx.js'

const VARIANT = {
  ink: '',
  line: 'mt-btn--line',
  text: 'mt-btn--text',
  rec: 'mt-btn--rec',
  stop: 'mt-btn--stop',
}

const SIZE = { s: 'mt-btn--s', m: 'mt-btn--m', l: 'mt-btn--l' }

/**
 * Btn — a rectangle with a verb and its object.
 *
 *   <Btn variant="rec" size="l" onClick={stop} ariaLabel="Stop recording Reading time">
 *     Stop 0:42
 *   </Btn>
 *
 * Five variants (docs/multitrack.md §B.4):
 *   ink   the primary. Ink fill, paper type. One per foot.
 *   line  the secondary beside it. 1px ink outline.
 *   text  the quiet escape. Underlined dim words, no box.
 *   rec   ink fill carrying the RECORD DOT — the only red in the app.
 *   stop  ink fill carrying the STOP SQUARE, drawn in paper.
 *
 * The dot and the square are spans, not icons: they are the two marks a word
 * genuinely cannot make. Everything else is a word (§J bans icons doing a
 * word's job).
 *
 * `to` renders a router <Link>, `href` an <a>, otherwise a real <button>. A
 * disabled button is a real disabled <button>, never a dead link.
 *
 * @param {'ink'|'line'|'text'|'rec'|'stop'} [variant='ink']
 * @param {'s'|'m'|'l'} [size='m']   36 / 40 / 48px
 * @param {boolean} [block]          full width
 * @param {string} [to]              router path
 * @param {string} [href]            external URL
 * @param {Function} [onClick]
 * @param {string} [ariaLabel]       required when the label is not the whole story
 * @param {boolean} [disabled]
 * @param {'button'|'submit'} [type='button']
 */
const Btn = forwardRef(function Btn(
  {
    variant = 'ink',
    size = 'm',
    block = false,
    to,
    href,
    onClick,
    ariaLabel,
    disabled = false,
    type = 'button',
    className,
    children,
    ...rest
  },
  ref
) {
  const cls = cx('mt-btn', VARIANT[variant] ?? '', SIZE[size] ?? SIZE.m, block && 'mt-btn--block', className)

  const mark =
    variant === 'rec' ? (
      <span className="mt-dot mt-dot--l" aria-hidden="true" />
    ) : variant === 'stop' ? (
      <span className="mt-square" aria-hidden="true" />
    ) : null

  const inner = (
    <>
      {mark}
      {children}
    </>
  )

  if (!disabled && to) {
    return (
      <Link ref={ref} to={to} className={cls} aria-label={ariaLabel} onClick={onClick} viewTransition {...rest}>
        {inner}
      </Link>
    )
  }
  if (!disabled && href) {
    return (
      <a ref={ref} href={href} className={cls} aria-label={ariaLabel} onClick={onClick} {...rest}>
        {inner}
      </a>
    )
  }
  return (
    <button ref={ref} type={type} className={cls} aria-label={ariaLabel} onClick={onClick} disabled={disabled} {...rest}>
      {inner}
    </button>
  )
})

export default Btn

import { forwardRef } from 'react'
import { Link } from 'react-router-dom'
import { cx } from './cx.js'
import Sw from './Sw.jsx'

/**
 * Row — the unit of the whole app.
 *
 *   <Row k="Unit" v="km" />
 *   <Row k="Goal" v="Reach 20 km · sum · every week" t="›" to="/t/run/goal" />
 *   <Row k="Input method" v="Measure" lock
 *        note="Changing how figures are read would re-interpret 71 stored entries." />
 *   <Row k="Tape label" v="Brick" swatch="brick" onClick={openSwatches} />
 *
 * Grid `118px 1fr auto`: a dim key, an ink value, a trailing word or tag
 * (docs/multitrack.md §C.4). Settings are rows, and every row is reachable —
 * nothing is gated by usage or hidden behind a menu except destructive
 * actions (rule 5).
 *
 * A LOCKED row is never disabled-looking: it prints the word LOCKED in an ink
 * box and the reason underneath, so the user learns why rather than finding a
 * dead control.
 *
 * A pressable row is a real <a> (`to`) or <button> (`onClick`); it shows the
 * press wash while active. When a row is only pressable through an icon it is
 * not a row — make the whole row the control.
 *
 * `note` renders as a sibling under the row, so a run of rows keeps its
 * hairlines: <Row/> returns a fragment when it has one.
 *
 * @param {import('react').ReactNode} k        the key (dim, 13px)
 * @param {import('react').ReactNode} v        the value (ink, 14px)
 * @param {import('react').ReactNode} [t]      trailing word, tag or "›"
 * @param {string} [to]                        router path — makes it a link
 * @param {Function} [onClick]                 makes it a button
 * @param {boolean} [lock]                     print the LOCKED tag
 * @param {import('react').ReactNode} [note]   the explanation under the row
 * @param {string} [swatch]                    a tape-label id, drawn before the value
 * @param {boolean} [large]                    the 52px form with a 104px key column
 * @param {boolean} [on]                       this row IS the choice in a run
 *   of them: the key reads 600 ink and `aria-pressed` says so. `t="Chosen"`
 *   adds the word.
 * @param {boolean} [disabled]
 * @param {string} [ariaLabel]
 */
const Row = forwardRef(function Row(
  {
    k,
    v,
    t,
    to,
    onClick,
    lock = false,
    note,
    swatch,
    large = false,
    on = false,
    disabled = false,
    ariaLabel,
    className,
    children,
    ...rest
  },
  ref
) {
  const press = !disabled && (!!to || !!onClick)
  const cls = cx('mt-row', large && 'mt-row--l', press && 'mt-row--press', on && 'mt-row--on', className)

  const body = children ?? (
    <>
      <span className="mt-row-k">{k}</span>
      <span className="mt-row-v">
        {swatch ? <Sw label={swatch} size="l" /> : null}
        <span>{v}</span>
      </span>
      {lock ? (
        <span className="mt-lock">Locked</span>
      ) : t != null ? (
        <span className="mt-row-t">{t}</span>
      ) : (
        <span className="mt-row-t" aria-hidden="true" />
      )}
    </>
  )

  let el
  if (!disabled && to) {
    el = (
      <Link
        ref={ref}
        to={to}
        className={cls}
        aria-label={ariaLabel}
        aria-current={on ? 'true' : undefined}
        onClick={onClick}
        viewTransition
        {...rest}
      >
        {body}
      </Link>
    )
  } else if (onClick || disabled) {
    el = (
      <button
        ref={ref}
        type="button"
        className={cls}
        aria-label={ariaLabel}
        aria-pressed={on ? true : undefined}
        onClick={onClick}
        disabled={disabled}
        {...rest}
      >
        {body}
      </button>
    )
  } else {
    el = (
      <div ref={ref} className={cls} aria-label={ariaLabel} {...rest}>
        {body}
      </div>
    )
  }

  if (!note) return el
  return (
    <>
      {el}
      <div className="mt-note">{note}</div>
    </>
  )
})

/**
 * Group — a run of rows. The group draws the opening 1px ink line and each
 * row after the first draws its own rule, so there is never a gap between
 * rows: the line IS the separator.
 *
 * `as="ul"` for a list of data (the rows then live in <li>s).
 *
 * `bare` drops that opening line, for a group that follows something which
 * already ends in one (a section head's rule, a chart block).
 */
export function Group({ as: Tag = 'div', bare = false, className, children, ...rest }) {
  return (
    <Tag className={cx('mt-group', bare && 'mt-group--bare', className)} {...rest}>
      {children}
    </Tag>
  )
}

/**
 * Section — a caps head over a run of rows.
 *
 *   <Section label="Entries" note="24 rows in all">
 *     <Group>…</Group>
 *   </Section>
 *
 * `note` is a READING beside the head — a count, a scope, a handle (Archivo,
 * not shouted), never a slogan about the app (docs/multitrack.md §I);
 * `action` is a word button at the same place. Both may be present.
 */
export function Section({ label, note, action, className, children, ...rest }) {
  return (
    <section className={cx('mt-sec', className)} {...rest}>
      {label || note || action ? (
        <div className="mt-sec-head">
          <span>{label}</span>
          {note ? <span className="mt-sec-note">{note}</span> : null}
          {action}
        </div>
      ) : null}
      {children}
    </section>
  )
}

export default Row

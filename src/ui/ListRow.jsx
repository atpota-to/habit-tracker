// ListRow: a row in a list, 50 to 64px (spec 5; D1, D12, D16, DD3).
//
//   <List label="Settings">
//     <ListRow title="Check-ins" value="3" href="/check-ins" />
//     <ListRow title="Autumn kilometres" subtitle="Most km in October · 13 days left"
//       leading={<RowIcon color="brick" icon={<Trophy />} />}
//       value={<><strong>3rd</strong> of 6</>} href="/challenge/..." />
//     <ListRow title="Meditate" value="Done · 7:12 AM" leading={...} />   static
//   </List>
//   <ListRow as="div" variant="card" title="3 people checked in today"
//     leading={<AvatarStack ... />} href="/friends" />                 D1, D16
//
// The row is an <li> by default, so put rows in a List (a <ul role="list">)
// or pass as="div". Rules separate rows (not after the last). With href the
// row is a link, with onClick a button, otherwise static text. A trailing
// control (a Follow button) sits beside the link, never inside it. A title
// or subtitle too long for its line (a handle in a 300px rail) wraps, never
// running under the value. A subtitle that is a string of parts joined by a
// middle dot wraps between its parts without leaving the dot at a line's
// end (ui/DotLine).
//
// Props
//   title, subtitle, value (right, --dim; a <strong> inside it is ink 800)
//   leading     a node at the left (RowIcon, Avatar)
//   trailing    a control at the right, outside the row's link or button
//   chevron     defaults to true for a link or button without trailing
//   href, linkAs (gets `to={href}`), onClick
//   size        'auto' (64 with a subtitle, else 50) | 'sm' 50 | 'md' 56 | 'lg' 64
//   current     marks the row aria-current (the tracker in the inspector)
//   variant     'plain' (default) | 'card' (outlined, 20px radius, D1 and
//               D16: a way to somewhere else) | 'filled' (the same card on
//               --sunken: a reading of your own that opens, spec §5 "Cards")
//   density     'default' | 'tracker': drawn to TrackerRow's measure (58px,
//               7px 6px, its name's weight), for a row among TrackerRows (an
//               area's challenges); lead it with a 36px RowIcon
//   as          'li' (default) | 'div'
//
// RowIcon({ icon, color, size: 32 | 36 | 40, tone: 'tint' | 'neutral' }):
// the rounded square a row leads with, in the tracker's tint under its
// emoji (D-37; D1 and D12 drew a line glyph on its solid) or neutral
// (D12's groups); 36 is TrackerRow's tile.
//
// List({ label, labelledBy, plain, className, children }): the <ul>.
import { forwardRef } from 'react'
import { labelAttr } from './labels.js'
import { Icons } from './icons.jsx'
import DotLine, { hasDots } from './DotLine.jsx'
import s from './ListRow.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const SIZES = { sm: s.sm, md: s.md, lg: s.lg }
const ICON_SIZES = { 32: s.icon32, 36: s.icon36, 40: s.icon40 }

export function List({ label, labelledBy, plain = false, className, children }) {
  return (
    <ul role="list" aria-label={labelledBy ? undefined : label} aria-labelledby={labelledBy} className={cx(s.list, plain && s.plain, className)}>
      {children}
    </ul>
  )
}

export function RowIcon({ icon, color, size = 40, tone = 'tint', className }) {
  return (
    <span
      className={cx(s.rowIcon, ICON_SIZES[size] || s.icon40, tone === 'neutral' ? s.neutral : s.tint, className)}
      data-label={labelAttr(color, 'RowIcon')}
      aria-hidden="true"
    >
      {icon}
    </span>
  )
}

const ListRow = forwardRef(function ListRow(
  {
    title,
    subtitle,
    value,
    leading,
    trailing,
    chevron,
    href,
    linkAs: LinkAs,
    onClick,
    size = 'auto',
    current = false,
    variant = 'plain',
    density = 'default',
    as: Wrapper = 'li',
    className,
    titleId,
    ...rest
  },
  ref,
) {
  const interactive = href !== undefined || !!onClick
  const showChevron = chevron ?? (interactive && !trailing)
  const sizeClass = size === 'auto' ? (subtitle ? s.lg : s.sm) : SIZES[size] || s.sm

  const body = (
    <>
      {leading && <span className={s.leading}>{leading}</span>}
      {/* Real spaces between the title, subtitle and value (the flex boxes
          draw none), so the row's words read "Bluesky United States
          Recommended", not "BlueskyUnited StatesRecommended". */}
      <span className={s.text}>
        <span id={titleId} className={s.title}>
          {title}
        </span>{' '}
        {subtitle && <span className={s.subtitle}>{hasDots(subtitle) ? <DotLine text={subtitle} /> : subtitle}</span>}
      </span>{' '}
      {value !== undefined && value !== null && <span className={s.value}>{value}</span>}
      {showChevron && <Icons.chevronRight className={s.chevron} size={16} />}
    </>
  )

  const mainProps = {
    ref,
    className: cx(s.main, sizeClass),
    'aria-current': current ? (current === true ? 'true' : current) : undefined,
    ...rest,
  }
  let main
  if (href !== undefined) {
    main = LinkAs ? (
      <LinkAs {...mainProps} to={href} onClick={onClick}>
        {body}
      </LinkAs>
    ) : (
      <a {...mainProps} href={href} onClick={onClick}>
        {body}
      </a>
    )
  } else if (onClick) {
    main = (
      <button {...mainProps} type="button" onClick={onClick}>
        {body}
      </button>
    )
  } else {
    main = <div {...mainProps}>{body}</div>
  }

  return (
    <Wrapper className={cx(s.row, (variant === 'card' || variant === 'filled') && s.card, variant === 'filled' && s.filled, density === 'tracker' && s.trackerDensity, interactive && s.interactive, subtitle && s.hasSub, className)}>
      {main}
      {trailing && <span className={s.trailing}>{trailing}</span>}
    </Wrapper>
  )
})

export default ListRow

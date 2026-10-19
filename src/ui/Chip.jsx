// Chip: a display chip, not a control (spec 5; D1, D8, D10, D11, D15).
//
//   <Chip color="brick">Run 8.4 km</Chip>            a logged item on its tint (D11)
//   <Chip tone="dark" color="slate" dot>Water</Chip>  a queue chip on the check-in (D1)
//   <Chip tone="neutral" size="sm">Level 14 · Dedicated</Chip>   (D15)
//   <Chip tone="badge">Default</Chip>                             (D10)
//   <Chip tone="on-solid" icon={<EyeOff />}>Off your profile</Chip>  on a card (D2)
//   <Chip onRemove={() => drop(5)} removeLabel="Remove 5 km">5 km</Chip>  (D8)
//
// Props
//   tone        'tint' (default: the label's tint and ink) | 'dark' (the queue
//               chip, --checkin-chip with a --l-dot dot) | 'neutral' (--fill) |
//               'badge' (22px on --fill-3) | 'on-solid' (the wash on a card)
//   color       a label id (or inherit data-label from an ancestor)
//   size        'md' 32px (default) | 'sm' 28px | 'lg' 44px
//   dot         a leading dot in --l-dot (default on for tone="dark")
//   icon        a leading icon
//   as          the element: 'span' (default) or 'li' when chips are a list
//   onRemove    makes it an editable chip (44px, --sunken, a 44px remove
//               button at the end); removeLabel names that button (default
//               "Remove <text>" when the children are a string)
//   outline     for an editable chip on the desktop canvas (DD4)
import s from './Chip.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const TONES = { tint: s.tint, dark: s.dark, neutral: s.neutral, badge: s.badge, 'on-solid': s.onSolid }
const SIZES = { md: s.md, sm: s.sm, lg: s.lg }

export default function Chip({
  tone = 'tint',
  color,
  size = 'md',
  dot,
  icon,
  as: Tag = 'span',
  onRemove,
  removeLabel,
  outline = false,
  className,
  children,
  ...rest
}) {
  const showDot = dot ?? tone === 'dark'
  if (onRemove) {
    const name = removeLabel || (typeof children === 'string' ? `Remove ${children}` : 'Remove')
    return (
      <Tag className={cx(s.chip, s.removable, outline && s.outline, className)} data-label={color || undefined} {...rest}>
        <span className={s.words}>{children}</span>
        <button type="button" className={s.remove} aria-label={name} onClick={onRemove}>
          <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" aria-hidden="true" focusable="false">
            <path d="M6 6l12 12M18 6L6 18" />
          </svg>
        </button>
      </Tag>
    )
  }
  return (
    <Tag className={cx(s.chip, TONES[tone] || s.tint, SIZES[size] || s.md, className)} data-label={color || undefined} {...rest}>
      {showDot && <span className={s.dot} aria-hidden="true" />}
      {icon && (
        <span className={s.icon} aria-hidden="true">
          {icon}
        </span>
      )}
      <span className={s.words}>{children}</span>
    </Tag>
  )
}

import { cx } from '../../utils/grain.js'

const TONE = { dim: '', accent: 'g-badge--ac', neg: 'g-neg' }

/**
 * Badge — a caps label inside a bordered rectangle. `tone="accent"` is for a
 * DERIVED value only (a level, an XP total, a percentage) — never decoration.
 *
 *   <Badge>number</Badge>
 *   <Badge tone="accent">Lv 12</Badge>
 */
export default function Badge({ tone = 'dim', className, children, ...rest }) {
  return (
    <span className={cx('g-badge', TONE[tone] ?? '', className)} {...rest}>
      {children}
    </span>
  )
}

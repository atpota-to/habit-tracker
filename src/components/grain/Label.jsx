import { cx } from '../../utils/grain.js'

/**
 * Label — the caps voice: .61rem, 600, .16em tracking, dim. The only "small
 * label" in the system; there is no monospace label voice any more.
 *
 *   <Label>Today</Label>
 *   <Label as="h3">Trend</Label>
 */
export default function Label({ as = 'span', className, children, ...rest }) {
  const Tag = as
  return (
    <Tag className={cx('g-label', className)} {...rest}>
      {children}
    </Tag>
  )
}

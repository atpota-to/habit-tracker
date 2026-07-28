import { cx } from '../../utils/grain.js'

/**
 * EmptyState — a caps label, a sentence, and at most one button. Left-aligned,
 * no icon tile, no illustration, no centred graphic: an empty screen is a fact,
 * not an event.
 *
 *   <EmptyState label="No trackers" action={<Btn onClick={create}>Create one</Btn>}>
 *     Everything you track lives on your own PDS.
 *   </EmptyState>
 */
export default function EmptyState({ label, children, action, className, ...rest }) {
  return (
    <div className={cx('g-empty', className)} {...rest}>
      {label != null && <div className="g-label">{label}</div>}
      {children != null && <p className="g-lede g-mt-2">{children}</p>}
      {action != null && <div className="g-mt-4">{action}</div>}
    </div>
  )
}

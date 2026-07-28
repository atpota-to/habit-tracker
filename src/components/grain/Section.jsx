import { cx } from '../../utils/grain.js'

/**
 * Section — a labelled block. A 1u head (caps label left, one optional action
 * right) over whatever you give it, separated from the block above by 1 unit.
 *
 *   <Section label="Needs you" action={<Btn size="sm" variant="quiet">Full spec</Btn>}>
 *     <Group>…</Group>
 *   </Section>
 */
export default function Section({ label, action, className, children, ...rest }) {
  return (
    <section className={cx('g-sec', className)} {...rest}>
      {(label != null || action != null) && (
        <div className="g-sec-head">
          {label != null ? <span className="g-label">{label}</span> : <span />}
          {action}
        </div>
      )}
      {children}
    </section>
  )
}

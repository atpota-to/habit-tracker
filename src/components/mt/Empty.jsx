import { cx } from './cx.js'

/**
 * Empty — a caps title, one sentence, one action.
 *
 *   <Empty title="No sessions yet"
 *          copy="Hold the record button to start a clock. It keeps running if you
 *                switch devices."
 *          action={<Btn onClick={openMark}>+ Mark</Btn>} />
 *
 * No illustration, no icon, no card. Misses are counted, never scolded
 * (docs/multitrack.md §I): an empty week says "nothing logged yet", not
 * "you have no data". A surface that is dark until the consumer deploys says
 * exactly that, in the copy the app already uses.
 *
 * ONE action. If there are two things to do, the second is a row.
 */
export default function Empty({ title, copy, action, className, children, ...rest }) {
  return (
    <div className={cx('mt-empty', className)} {...rest}>
      {title ? <div className="mt-empty-t">{title}</div> : null}
      {copy ? <p className="mt-empty-c">{copy}</p> : null}
      {children}
      {action}
    </div>
  )
}

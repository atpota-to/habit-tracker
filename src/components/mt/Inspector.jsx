import { cx } from './cx.js'

/**
 * Inspector — the desktop column that shows whatever is selected.
 *
 *   <Inspector head={<><span className="mt-caps--s">Selected clip</span>…</>}>
 *     <InspectorSection label="This week">…</InspectorSection>
 *     <InspectorSection label="Spec">…</InspectorSection>
 *   </Inspector>
 *
 * At ≥1000px it is the right-hand column of `.mt-page--insp`, 320px wide with
 * a 1px ink edge, holding the selected clip / cell / feed line / step, its
 * actions, then this week's figures, then the spec (docs/multitrack.md §C.2,
 * Desktop-Timeline.dc.html). On a phone the same component stacks under the
 * content — the Sessions screen shows the selected mark that way — so a
 * screen renders one Inspector and the breakpoint decides where it lands.
 *
 * Presentational: it holds nothing. What is selected lives in
 * `state/timelineStore.js`.
 */
export default function Inspector({ head, className, children, ...rest }) {
  return (
    <aside className={cx('mt-insp', className)} {...rest}>
      {head ? <div className="mt-insp-sec">{head}</div> : null}
      {children}
    </aside>
  )
}

/**
 * InspectorSection — a caps label with an ink line under it, then the block.
 * "Selected clip", "This week", "Spec".
 */
export function InspectorSection({ label, className, children, ...rest }) {
  return (
    <div className={cx('mt-insp-sec', className)} {...rest}>
      {label ? <div className="mt-caps--s">{label}</div> : null}
      {children}
    </div>
  )
}

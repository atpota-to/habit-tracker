import { labelAttr } from './labels.js'
import s from './Progress.module.css'

/**
 * Progress: the segmented progress through a check-in or a flow (spec 5,
 * D2, D2b, DD2; D8 for a light flow). One segment per card: done ones in
 * white, the current one in the label's bright on-dark colour, the rest in
 * the track.
 *
 *   <Progress total={6} current={3} color="plum" />
 *
 * Props
 *   total, current   plain numbers; current is 1-based
 *   states           optional, one per segment: "done" | "todo" (a card
 *                    saved for later stays "todo"); the current one is always
 *                    drawn as current. Default: every segment before current
 *                    is done.
 *   color            the current card's label id (its bright colour)
 *   surface          "checkin" (default, on the dark check-in) or "light"
 *                    (a light flow such as creating a tracker: ink and
 *                    --icon-dim)
 *   layout           "phone" (5px) or "desktop" (6px)
 *   ariaLabel        the progressbar's name ("Check-in progress")
 *   valueText        aria-valuetext; default "Question 3 of 6" (use
 *                    "Step 2 of 4" in a flow)
 *   showCount        print "3 of 6" after the bar (aria-hidden: the value
 *                    text already says it)
 */
export default function Progress({
  total = 1,
  current = 1,
  states,
  color,
  surface = 'checkin',
  layout = 'phone',
  ariaLabel = 'Check-in progress',
  valueText,
  showCount = false,
  countText,
  className,
}) {
  const n = Math.max(1, total)
  const cur = Math.max(1, Math.min(n, current))
  const text = valueText ?? `Question ${cur} of ${n}`
  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface} data-size={layout} data-label={labelAttr(color, 'Progress')}>
      <div
        className={s.bar}
        role="progressbar"
        aria-label={ariaLabel}
        aria-valuemin={1}
        aria-valuemax={n}
        aria-valuenow={cur}
        aria-valuetext={text}
        style={{ '--n': n }}
      >
        {Array.from({ length: n }, (_, i) => {
          const state = i + 1 === cur ? 'current' : (states?.[i] ?? (i + 1 < cur ? 'done' : 'todo'))
          return <span key={i} className={s.seg} data-state={state} />
        })}
      </div>
      {showCount && (
        <span className={s.count} aria-hidden="true">
          {countText ?? `${cur} of ${n}`}
        </span>
      )}
    </div>
  )
}

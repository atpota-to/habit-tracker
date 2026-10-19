import s from './DayBoxes.module.css'

const WORDS = { done: 'done', missed: 'missed', pending: 'not yet', future: 'to come', todo: 'to do' }

/**
 * DayBoxes: a yes/no streak as a row (or rows) of day boxes (D5 "Meditate",
 * DD3 "Stretch"). Done is the label's mark filled, missed is an empty outline,
 * pending (today, not yet) is a dashed outline. Status is never a colour.
 *
 * - `days`: an array of "done" | "missed" | "pending" | "future", oldest first.
 *   "todo" is a soft filled box, for steps not done yet (D5 "Kitchen reno").
 * - `columns`: boxes per row (7 for a week; 14 days wrap to two rows).
 * - `size`: "sm" (13px boxes) or "md" (16px).
 * - Text alternative: `label` (e.g. "Done Tuesday to Saturday. Not yet
 *   today."), else a count of each state.
 */
export default function DayBoxes({ days = [], columns = 7, size = 'md', tone = 'tint', label, className }) {
  const count = (k) => days.filter((d) => d === k).length
  const alt =
    label ||
    [
      `${count('done')} of ${days.length - count('future')} days done`,
      count('pending') ? 'today not yet' : null,
    ]
      .filter(Boolean)
      .join(', ')

  return (
    <div
      className={[s.root, className].filter(Boolean).join(' ')}
      data-size={size}
      data-tone={tone}
      role="img"
      aria-label={alt}
      style={{ '--cols': columns }}
    >
      {days.map((d, i) => (
        <span key={i} className={s.box} data-state={WORDS[d] ? d : 'future'} />
      ))}
    </div>
  )
}

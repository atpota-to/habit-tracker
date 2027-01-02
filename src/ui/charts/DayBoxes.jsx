import DashedOutline from '../DashedOutline.jsx'
import s from './DayBoxes.module.css'

const STATES = ['done', 'missed', 'pending', 'future', 'todo']

/**
 * DayBoxes: a yes/no streak as a row (or rows) of day boxes (D5 "Meditate",
 * DD3 "Stretch"). Done is the label's mark filled, missed is an empty outline,
 * pending (today, not yet) is a dashed outline. Status is never a colour.
 *
 * - `days`: an array of "done" | "missed" | "pending" | "future", oldest first.
 *   "todo" is a soft filled box, for steps not done yet (D5 "Kitchen reno")
 *   and for the times a goal still asks for ("4 times a month", D-74).
 * - `columns`: boxes per row (7 for a week; 14 days wrap to two rows).
 * - `size`: "sm" (13px boxes) or "md" (16px).
 * - `tone`: "tint" (on a tile or a panel) or "solid" (on a tracker's colour,
 *   its page's head).
 * - Text alternative: `label` (e.g. "Done Tuesday to Saturday. Not yet
 *   today."), else a count: "5 of 6 days done", or "5 of 9 steps done" when
 *   any box is "todo" (project steps). `noun` overrides the word. With
 *   `decorative` the boxes are drawn and not read, for when the same count is
 *   printed beside them.
 */
export default function DayBoxes({ days = [], columns = 7, size = 'md', tone = 'tint', label, noun, decorative = false, className }) {
  const count = (k) => days.filter((d) => d === k).length
  const word = noun ?? (count('todo') ? 'steps' : 'days')
  const alt =
    label ||
    [
      `${count('done')} of ${days.length - count('future')} ${word} done`,
      count('pending') ? 'today not yet' : null,
    ]
      .filter(Boolean)
      .join(', ')

  return (
    <div
      className={[s.root, className].filter(Boolean).join(' ')}
      data-size={size}
      data-tone={tone}
      {...(decorative ? { 'aria-hidden': true } : { role: 'img', 'aria-label': alt })}
      style={{ '--cols': columns }}
    >
      {days.map((d, i) => (
        <span key={i} className={s.box} data-state={STATES.includes(d) ? d : 'future'}>
          {d === 'pending' && <DashedOutline radius={size === 'sm' ? 4 : 5} />}
        </span>
      ))}
    </div>
  )
}

import { useState } from 'react'
import { cx } from './cx.js'
import Btn from './Btn.jsx'
import { useReorder } from './useReorder.js'

/**
 * Reorder — a run of rows you can put in order, the fifth mechanic
 * (docs/multitrack.md §C.4, §D).
 *
 *   const [on, setOn] = useState(false)
 *   <Section label="Categories" action={<ReorderWord on={on} onToggle={() => setOn(!on)} count={cats.length} />}>
 *     <Reorder active={on} count={cats.length} onMove={move} label="Categories">
 *       {(rowProps) => cats.map((c, i) => (
 *         <div key={c.id} {...rowProps(i, c.name)} className="mt-cat">…</div>
 *       ))}
 *     </Reorder>
 *   </Section>
 *
 * The rows read clean: nothing on them says "move". The way to move one is
 * the word `Reorder` at the section head, which turns the run into handles
 * — press a row and drag it up or down, or focus it and press ↑/↓ — and
 * reads `Done` until you leave. In the mode the rows' own words and inputs
 * go inert (12-mechanics.css), so a press is never a Remove; outside it
 * they are ordinary rows. No grip icon, no per-row arrows: rule 4 keeps
 * the words off the rows, and the mode is the one word (§C.4).
 *
 * `children` is a render function taking `rowProps(index, name)`; spread
 * what it returns on each row's element and KEY THE ROW BY IDENTITY, so the
 * element (and any open editor or focus inside it) follows the row when the
 * caller reorders its array in `onMove(from, to)`.
 *
 * @param {boolean}  active      the mode is on
 * @param {number}   count
 * @param {Function} onMove      (from, to)
 * @param {string}   [label]     the list's accessible name in the mode
 * @param {string}   [as='div']  the wrapping element (a `Group` is `mt-group`)
 * @param {string}   [className] usually `mt-group`
 */
export default function Reorder({ active = false, count = 0, onMove, label, as: Tag = 'div', className, children }) {
  const { listRef, rowProps, dragging } = useReorder({ active, count, onMove })
  return (
    <Tag
      ref={listRef}
      className={cx('mt-reorder', active && 'mt-reorder--on', dragging && 'mt-reorder--drag', className)}
      role={active ? 'group' : undefined}
      aria-label={active ? label : undefined}
    >
      {typeof children === 'function' ? children(rowProps) : children}
    </Tag>
  )
}

/**
 * ReorderWord — the one word that opens and closes the mode, for a section
 * head's `action` slot (or anywhere a word row sits). Renders nothing with
 * fewer than two rows: there is nothing to order. While the mode is on it
 * also prints the one hint that changes what you do, "drag a row", beside
 * `Done` (§I: a reading, not a slogan).
 */
export function ReorderWord({ on, onToggle, count = 2, label = 'Reorder', done = 'Done', hint = 'drag a row' }) {
  if (count < 2 && !on) return null
  return (
    <>
      {on && hint ? <span className="mt-reorder-hint">{hint}</span> : null}
      <Btn variant="text" size="s" onClick={onToggle} aria-pressed={on}>
        {on ? done : label}
      </Btn>
    </>
  )
}

/** A tiny state helper so a screen reads `const [on, toggle] = useReorderMode()`. */
export function useReorderMode(initial = false) {
  const [on, setOn] = useState(initial)
  return [on, () => setOn((v) => !v), setOn]
}

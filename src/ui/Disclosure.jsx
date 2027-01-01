import { useId, useRef, useState } from 'react'
import { Icons } from './icons.jsx'
import s from './Disclosure.module.css'

/**
 * Disclosure: a group that folds into one row (D4: a finished check-in on
 * the Trackers list, "✓ Morning check-in · Done 7:12 AM · 2 ⌄"). The row is a
 * button inside a heading, with aria-expanded and aria-controls; the content
 * is rendered only while open. Opened by a press, it fades in and drops 4px
 * into place, as a menu does (120ms; one drawn open doesn't move).
 *
 *   <Disclosure icon={<Icons.check size={18} strokeWidth={2.8} />} title="Morning check-in"
 *     meta="Done 7:12 AM · 2">
 *     <List>…the two trackers…</List>
 *   </Disclosure>
 *
 * Props
 *   title         the row's words (15px, 800); headingLevel (2)
 *   meta          quieter words at the right (13px, 600, --dim)
 *   icon          a leading status icon (decorative)
 *   open, onToggle(open)   controlled; or defaultOpen (false)
 *   children      what it folds away
 *   controls      the id of what the row opens when the caller draws it
 *                 itself, after controls of its own beside the row
 *                 (MetricsEditor: Move up and Move down sit between the row
 *                 and its settings, in the drawn order); the row names it.
 *                 The Disclosure still draws its own content box, empty, so
 *                 the space under an open row is unchanged.
 */
export default function Disclosure({ title, meta, icon, headingLevel = 2, open: openProp, defaultOpen = false, onToggle, controls, className, children }) {
  const id = useId()
  const [own, setOwn] = useState(defaultOpen)
  const open = openProp ?? own
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  // Only a press moves it: one drawn open (defaultOpen, a caller's `open`) is still.
  const pressed = useRef(false)
  const toggle = () => {
    pressed.current = true
    if (openProp === undefined) setOwn(!open)
    onToggle?.(!open)
  }
  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-open={open || undefined}>
      <H className={s.heading}>
        <button type="button" className={s.row} aria-expanded={open} aria-controls={controls || `${id}-c`} onClick={toggle}>
          {icon && (
            <span className={s.icon} aria-hidden="true">
              {icon}
            </span>
          )}
          <span className={s.title}>{title}</span>
          {meta && <span className={s.meta}>{meta}</span>}
          <span className={s.chevron} aria-hidden="true">
            <Icons.chevronDown size={16} />
          </span>
        </button>
      </H>
      <div id={`${id}-c`} className={s.content} hidden={!open} data-opened={open && pressed.current ? '' : undefined}>
        {open ? children : null}
      </div>
    </div>
  )
}

import { useId } from 'react'
import IconButton from './IconButton.jsx'
import { Icons } from './icons.jsx'
import { useScrollEdges } from './scrollEdges.js'
import s from './Inspector.module.css'

/**
 * Inspector: the desktop panel for the selected item (spec 4.2, DD3: the
 * tracker beside the Trackers board). 340px on the surface with a rule on
 * its left edge; a header with the title, the panel's buttons and Close; a
 * body that scrolls; the primary action pinned at the foot ("5 km · Log a
 * run"). Under 1000px a screen shows the item's own page instead.
 *
 *   <Inspector title="Run" actions={<Button variant="secondary" size="sm">Edit</Button>}
 *     onClose={close} foot={<><Pick color="brick">5 km</Pick><Button variant="label" color="brick" size="md" full>Log a run</Button></>}>
 *     …
 *   </Inspector>
 *
 * Props
 *   title, headingLevel (2), titleId    the panel's heading (26px)
 *   icon         a leading mark before the title (DD3: the tracker's RowIcon)
 *   titleFocusable  the heading takes focus (tabIndex -1), so a screen can
 *                move focus into the panel when it opens
 *   actions      buttons beside the title (Edit)
 *   onClose, closeLabel ("Close panel")  a 44px close button
 *   foot         the action row at the bottom, kept in view; the body fades
 *                at its foot (and top) while more is hidden there
 *   label        the landmark's name when there is no title
 *   sticky       stick to the viewport while the page scrolls (default true);
 *                its height is --inspector-h (the viewport by default)
 *   as           'aside' (default) | 'div'
 */
export default function Inspector({
  title,
  headingLevel = 2,
  titleId,
  icon,
  titleFocusable = false,
  actions,
  onClose,
  closeLabel = 'Close panel',
  foot,
  label,
  sticky = true,
  as: Tag = 'aside',
  className,
  children,
}) {
  const auto = useId()
  const hid = titleId || `${auto}-t`
  // The body fades at an edge while more of it is hidden there (base.css).
  const bodyEdges = useScrollEdges('y')
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  return (
    <Tag
      className={[s.panel, className].filter(Boolean).join(' ')}
      data-sticky={sticky || undefined}
      aria-labelledby={title ? hid : undefined}
      aria-label={title ? undefined : label}
    >
      {(title || actions || onClose) && (
        <div className={s.head}>
          {icon && <span className={s.icon}>{icon}</span>}
          {title && (
            <H id={hid} className={s.title} tabIndex={titleFocusable ? -1 : undefined}>
              {title}
            </H>
          )}
          {actions && <div className={s.actions}>{actions}</div>}
          {onClose && <IconButton variant="bare" label={closeLabel} icon={<Icons.close size={20} />} onClick={onClose} />}
        </div>
      )}
      <div ref={bodyEdges} className={s.body}>
        {children}
      </div>
      {foot && <div className={s.foot}>{foot}</div>}
    </Tag>
  )
}

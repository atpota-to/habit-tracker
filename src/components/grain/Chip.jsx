import { forwardRef } from 'react'
import { haptic } from '../../utils/haptics.js'
import { cx } from '../../utils/grain.js'
import { HAPTIC } from './constants.js'

/**
 * Chip — a small bordered rectangle for a filter, a category or an add-new
 * affordance. `selected` fills it with ink and sets `aria-pressed`; `ghost`
 * dashes the border for something advisory.
 *
 *   <ChipStrip>
 *     {folders.map((f) => (
 *       <Chip key={f.id} selected={f.id === sel} onClick={() => pick(f.id)}>{f.name}</Chip>
 *     ))}
 *     <Chip ghost onClick={newFolder}>+ Folder</Chip>
 *   </ChipStrip>
 */
const Chip = forwardRef(function Chip(
  { selected = false, ghost = false, icon, disabled = false, onClick, ariaLabel, className, children, ...rest },
  ref,
) {
  return (
    <button
      ref={ref}
      type="button"
      className={cx('g-chip', selected && 'g-chip--on', ghost && 'g-chip--ghost', className)}
      aria-pressed={selected}
      aria-label={ariaLabel}
      disabled={disabled}
      onClick={(e) => {
        haptic(HAPTIC.pick)
        if (onClick) onClick(e)
      }}
      {...rest}
    >
      {icon}
      {children}
    </button>
  )
})

export default Chip

/** ChipStrip — a horizontally scrolling run of chips. */
export function ChipStrip({ className, children, ...rest }) {
  return (
    <div className={cx('g-scroll-x', 'g-chip-strip', className)} {...rest}>
      {children}
    </div>
  )
}

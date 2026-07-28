import { haptic } from '../../utils/haptics.js'
import { cx } from '../../utils/grain.js'
import { HAPTIC } from './constants.js'

/**
 * Toggle — THE ROW IS THE SWITCH. There is no switch widget: the whole 2u row
 * flips, the state reads as a word on the right, and a 14px square mark carries
 * it visually. `onChange(nextBool)`.
 *
 *   <Toggle label="Haptics" sub="Vibrate on every step" checked={on} onChange={setOn} />
 */
export default function Toggle({
  label,
  sub,
  checked = false,
  onChange,
  onLabel = 'On',
  offLabel = 'Off',
  disabled = false,
  id,
  className,
  ...rest
}) {
  const flip = () => {
    if (disabled) return
    haptic(HAPTIC.commit)
    if (onChange) onChange(!checked)
  }
  return (
    <div
      id={id}
      className={cx('g-u2', 'g-u--press', 'g-toggle', className)}
      role="switch"
      aria-checked={checked}
      aria-disabled={disabled || undefined}
      tabIndex={disabled ? undefined : 0}
      onClick={flip}
      onKeyDown={(e) => {
        if (e.key !== 'Enter' && e.key !== ' ') return
        e.preventDefault()
        flip()
      }}
      {...rest}
    >
      <div className="g-row">
        <span className={cx('g-k', sub != null && 'g-k--stack', 'g-trunc')}>
          <b>{label}</b>
          {sub != null && <span className="g-sub">{sub}</span>}
        </span>
        <span className={cx('g-v', !checked && 'g-v--q')}>{checked ? onLabel : offLabel}</span>
        {/* filled state is styled from the row's aria-checked — no second class */}
        <span className="g-toggle-mark" aria-hidden="true" />
      </div>
    </div>
  )
}

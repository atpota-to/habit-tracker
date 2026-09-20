import { useRef } from 'react'
import { haptic } from '../../utils/haptics.js'
import { HAPTIC } from './constants.js'
import { cx } from './cx.js'

/**
 * Words — a row of word choices with an ink underline on the chosen one.
 *
 *   <Words value={cadence} onChange={setCadence} ariaLabel="Every"
 *          options={[{ id:'day', label:'Day' }, { id:'week', label:'Week' }]} />
 *
 * This is the app's ONLY single-choice control (docs/multitrack.md §C.5).
 * Enums, cadences, scopes, zooms, filters, visibility, yes/no on a toggle
 * track — all of them are words. More than five options wrap; they never
 * become a select. There is no switch, no segmented pill, no radio circle.
 *
 * A11y: role="radiogroup" with role="radio" children, `aria-checked`, roving
 * tabindex, and ←/→/↑/↓ (wrapping) plus Home/End to move and select. When
 * `value` matches no option (a legacy stored value), the first enabled option
 * holds the tab stop, so the group can still be reached.
 *
 * @param {string} value                   the chosen option's id
 * @param {Function} onChange              (id) => void
 * @param {Array<{id,label,disabled?}>} options
 * @param {string} ariaLabel               what the group is choosing
 */
export default function Words({ value, onChange, options = [], ariaLabel, className, ...rest }) {
  const ref = useRef(null)

  const pick = (opt) => {
    if (!opt || opt.disabled || opt.id === value) return
    haptic(HAPTIC.pick)
    if (onChange) onChange(opt.id)
  }

  const matched = options.some((o) => o.id === value && !o.disabled)
  const firstEnabled = options.findIndex((o) => !o.disabled)

  const onKeyDown = (ev) => {
    const list = options.filter((o) => !o.disabled)
    if (list.length === 0) return
    const at = Math.max(0, list.findIndex((o) => o.id === value))
    let next = null
    if (ev.key === 'ArrowRight' || ev.key === 'ArrowDown') next = list[(at + 1) % list.length]
    else if (ev.key === 'ArrowLeft' || ev.key === 'ArrowUp') next = list[(at - 1 + list.length) % list.length]
    else if (ev.key === 'Home') next = list[0]
    else if (ev.key === 'End') next = list[list.length - 1]
    if (!next) return
    ev.preventDefault()
    pick(next)
    // Follow the selection with focus so the next arrow continues from it.
    const nodes = ref.current ? Array.from(ref.current.querySelectorAll('[data-word-id]')) : []
    const el = nodes.find((n) => n.getAttribute('data-word-id') === String(next.id))
    if (el) el.focus()
  }

  return (
    <div
      ref={ref}
      role="radiogroup"
      aria-label={ariaLabel}
      className={cx('mt-words', className)}
      onKeyDown={onKeyDown}
      {...rest}
    >
      {options.map((o, i) => {
        const on = o.id === value
        return (
          <button
            key={o.id}
            type="button"
            role="radio"
            aria-checked={on}
            aria-disabled={o.disabled || undefined}
            data-word-id={o.id}
            tabIndex={on || (!matched && i === firstEnabled) ? 0 : -1}
            className={cx('mt-word', on && 'mt-word--on')}
            onClick={() => pick(o)}
          >
            {o.label}
          </button>
        )
      })}
    </div>
  )
}

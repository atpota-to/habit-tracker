import { useRef } from 'react'
import { haptic } from '../../utils/haptics.js'
import { cx } from '../../utils/grain.js'
import { HAPTIC } from './constants.js'

/**
 * OptionList — a radio group where every option is a ROW, not a control with a
 * dot bolted on. Arrow keys rove and select; Enter/Space selects; the selected
 * row carries a filled 14px square mark (styled from `aria-checked`).
 *
 *   <OptionList value={v} onChange={setV} ariaLabel="Visibility"
 *               options={[{ value: 'public', label: 'Public', sub: 'On the feed' }]} />
 */
export default function OptionList({ value, onChange, options = [], name, ariaLabel, className, ...rest }) {
  const ref = useRef(null)

  const pick = (next) => {
    if (next === value) return
    haptic(HAPTIC.pick)
    if (onChange) onChange(next)
  }

  const onKeyDown = (ev) => {
    const dir = ev.key === 'ArrowDown' || ev.key === 'ArrowRight' ? 1 : ev.key === 'ArrowUp' || ev.key === 'ArrowLeft' ? -1 : 0
    if (!dir) return
    ev.preventDefault()
    const usable = options.filter((o) => !o.disabled)
    if (usable.length === 0) return
    const i = usable.findIndex((o) => o.value === value)
    const next = usable[(((i < 0 ? 0 : i) + dir) % usable.length + usable.length) % usable.length]
    pick(next.value)
    const rows = ref.current?.querySelectorAll('.g-opt')
    const idx = options.findIndex((o) => o.value === next.value)
    rows?.[idx]?.focus()
  }

  return (
    <div ref={ref} className={cx('g-group', className)} role="radiogroup" aria-label={ariaLabel} data-name={name} {...rest}>
      {options.map((o, i) => {
        const on = o.value === value
        // With nothing selected the first usable row still has to be reachable.
        const focusable = on || (!options.some((x) => x.value === value) && i === options.findIndex((x) => !x.disabled))
        return (
          <div
            key={o.value}
            className={cx('g-u2', 'g-u--press', 'g-opt', on && 'g-u--on')}
            role="radio"
            aria-checked={on}
            aria-disabled={o.disabled || undefined}
            tabIndex={o.disabled ? undefined : focusable ? 0 : -1}
            onClick={() => !o.disabled && pick(o.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault()
                if (!o.disabled) pick(o.value)
                return
              }
              onKeyDown(e)
            }}
          >
            <div className="g-row">
              <span className={cx('g-k', o.sub != null && 'g-k--stack', 'g-trunc')}>
                <b>{o.label}</b>
                {o.sub != null && <span className="g-sub">{o.sub}</span>}
              </span>
              <span className="g-opt-mark" aria-hidden="true" />
            </div>
          </div>
        )
      })}
    </div>
  )
}

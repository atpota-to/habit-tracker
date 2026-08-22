import { useRef } from 'react'
import { haptic } from '../../utils/haptics.js'
import { cx } from '../../utils/grain.js'
import { HAPTIC } from './constants.js'

/**
 * Segmented — 2–3 mutually exclusive options read at a glance (theme, hand, a
 * chart range). Same prop shape as the retired `src/components/Segmented.jsx`,
 * so call sites only change their import.
 *
 * `options: [{ value, label, short }]` — `short` is the compact label used when
 * the words would overflow; the full `label` still rides `aria-label`/`title`.
 * Roving focus: arrow keys move and select, Home/End jump.
 *
 * `compact` keeps the whole control grammar — border, dividers, ink-filled
 * selection — at the 44px floor instead of the 2u form height
 * (`.g-seg--compact`): for a range picker riding chrome (a section head, a
 * chart's header). Forms keep the 2u default so the seg lines up with the
 * `.g-input` beside it.
 *
 *   <Segmented value={range} onChange={setRange} options={RANGES} />
 */
export default function Segmented({ value, onChange, options = [], block = false, compact = false, ariaLabel, className, ...rest }) {
  const ref = useRef(null)

  const pick = (next) => {
    if (next === value) return
    haptic(HAPTIC.pick)
    if (onChange) onChange(next)
  }

  const onKeyDown = (ev) => {
    const dir = ev.key === 'ArrowRight' || ev.key === 'ArrowDown' ? 1 : ev.key === 'ArrowLeft' || ev.key === 'ArrowUp' ? -1 : 0
    const home = ev.key === 'Home'
    const end = ev.key === 'End'
    if (!dir && !home && !end) return
    ev.preventDefault()
    const i = options.findIndex((o) => o.value === value)
    const next = home ? 0 : end ? options.length - 1 : Math.min(options.length - 1, Math.max(0, (i < 0 ? 0 : i) + dir))
    const opt = options[next]
    if (!opt) return
    pick(opt.value)
    const btns = ref.current?.querySelectorAll('.g-seg-btn')
    btns?.[next]?.focus()
  }

  return (
    <div
      ref={ref}
      className={cx('g-seg', compact && 'g-seg--compact', className)}
      role="tablist"
      aria-label={ariaLabel}
      style={block ? { width: '100%' } : undefined}
      onKeyDown={onKeyDown}
      {...rest}
    >
      {options.map((o) => {
        const on = o.value === value
        return (
          <button
            key={o.value}
            type="button"
            role="tab"
            className={cx('g-seg-btn', on && 'g-seg-btn--on')}
            aria-selected={on}
            tabIndex={on ? 0 : -1}
            title={o.short ? o.label : undefined}
            aria-label={o.short ? o.label : undefined}
            disabled={o.disabled}
            onClick={() => pick(o.value)}
          >
            {o.short || o.label}
          </button>
        )
      })}
    </div>
  )
}

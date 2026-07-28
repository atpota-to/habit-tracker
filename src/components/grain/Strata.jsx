import { useCallback, useEffect, useState } from 'react'
import { cx } from '../../utils/grain.js'
import { useScrub } from './useScrub.js'

/**
 * Strata — the sediment bars under a tracker ARE its timeline. Drag ACROSS them
 * (horizontal: a vertical drag would fight page scroll, which is why the rig
 * settled here) to rewind the row above to a past period, editable in place.
 *
 * `items: [{ key, label, filled }]`, oldest → newest, so today is the right-most
 * bar. `onSelect(index, item)` fires live while dragging; `onSelectEnd(index,
 * item)` once on release — write on the latter.
 *
 *   <ScrubRow label="Water" sub={week[sel].label} value={values[sel]} … />
 *   <Strata items={week} selectedIndex={sel} onSelect={setSel} onSelectEnd={load} />
 */
export default function Strata({
  items = [],
  selectedIndex,
  onSelect,
  onSelectEnd,
  ariaLabel = 'Pick a period',
  disabled = false,
  className,
  ...rest
}) {
  const last = Math.max(0, items.length - 1)
  const [inner, setInner] = useState(selectedIndex ?? last)
  const sel = Math.min(Math.max(selectedIndex ?? inner, 0), last)

  useEffect(() => {
    if (selectedIndex == null) return
    setInner(Math.min(Math.max(selectedIndex, 0), last))
  }, [selectedIndex, last])

  const handleChange = useCallback((next) => {
    setInner(next)
    if (onSelect) onSelect(next, items[next])
  }, [items, onSelect])

  const handleCommit = useCallback((next) => {
    setInner(next)
    if (onSelectEnd) onSelectEnd(next, items[next])
  }, [items, onSelectEnd])

  const scrub = useScrub({
    min: 0,
    max: last,
    step: 1,
    value: sel,
    onChange: handleChange,
    onCommit: handleCommit,
    disabled,
    zones: true,
    immediate: true,
    bigStep: 1,
  })

  const current = items[sel]
  return (
    <div
      {...scrub.bind}
      className={cx('g-strata', className)}
      role="slider"
      tabIndex={disabled ? undefined : 0}
      aria-label={ariaLabel}
      aria-valuemin={1}
      aria-valuemax={items.length || 1}
      aria-valuenow={sel + 1}
      aria-valuetext={current?.label != null ? String(current.label) : String(sel + 1)}
      aria-orientation="horizontal"
      aria-disabled={disabled || undefined}
      {...rest}
    >
      {items.map((it, i) => (
        <i key={it.key ?? it.label ?? i} className={cx(it.filled && 'on', i === sel && 'sel') || undefined} />
      ))}
    </div>
  )
}

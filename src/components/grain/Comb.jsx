import { useCallback, useEffect, useState } from 'react'
import { clamp, cx } from '../../utils/grain.js'
import { COMB_TEETH, HAPTIC } from './constants.js'
import { useScrub } from './useScrub.js'
import { haptic } from '../../utils/haptics.js'

/**
 * Comb — the rating mechanic. A row of teeth the full width of the row: run a
 * thumb across and they rise under it. No stars, no 1–5 buttons, no widget.
 *
 * `value` is `0` when nothing has been set yet — the row reads `placeholder`
 * ("Not yet"; pass the row's verb, e.g. "Rate") in the quiet voice rather than
 * pretending to be a 1.
 * `words[i]` is the optional word shown beside value `i` ("7 — steady"), which
 * is also what screen readers hear via `aria-valuetext`.
 *
 *   <Comb label="Mood" teeth={10} value={v} words={MOOD_WORDS} onCommit={save} />
 */
export default function Comb({
  label,
  teeth = COMB_TEETH,
  value = 0,
  onChange,
  onCommit,
  words = [],
  min = 1,
  disabled = false,
  typed = true,
  placeholder = 'Not yet',
  ariaLabel,
  className,
  top = false,
  ...rest
}) {
  const [val, setVal] = useState(value)
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    setVal(value)
  }, [value])

  const wordFor = (v) => (v > 0 ? words[v] || '' : '')
  const textFor = (v) => (v > 0 ? (wordFor(v) ? `${v} — ${wordFor(v)}` : String(v)) : placeholder)

  const handleChange = useCallback((next) => {
    setVal(next)
    setDirty(true)
    if (onChange) onChange(next)
  }, [onChange])

  const handleCommit = useCallback((next) => {
    setVal(next)
    setDirty(true)
    if (onCommit) onCommit(next)
  }, [onCommit])

  const scrub = useScrub({
    min,
    max: teeth,
    step: 1,
    value: val || min,
    onChange: handleChange,
    onCommit: handleCommit,
    disabled,
    zones: true,
    immediate: true,
    bigStep: 1,
  })

  const onKeyDown = (ev) => {
    // Number keys set a value outright — the typed fallback for a comb.
    if (typed && !disabled && /^[0-9]$/.test(ev.key)) {
      const n = ev.key === '0' ? 10 : Number(ev.key)
      if (n >= min && n <= teeth) {
        ev.preventDefault()
        haptic(HAPTIC.step)
        scrub.set(n)
        handleCommit(n)
        return
      }
    }
    scrub.bind.onKeyDown(ev)
  }

  const live = scrub.dragging
  return (
    <>
      {label != null && (
        <div className={cx('g-u2', 'g-u--bare', top && 'g-u--top')}>
          <div className="g-row">
            <span className="g-k g-trunc">
              <b>{label}</b>
            </span>
            <span className={cx('g-v', val === 0 && 'g-v--q', val > 0 && (live || dirty) && 'g-v--ac')}>
              {textFor(val)}
            </span>
          </div>
        </div>
      )}
      <div
        {...scrub.bind}
        onKeyDown={onKeyDown}
        className={cx('g-combwrap', className)}
        role="slider"
        tabIndex={disabled ? undefined : 0}
        aria-label={ariaLabel || (typeof label === 'string' ? label : undefined)}
        aria-valuemin={min}
        aria-valuemax={teeth}
        aria-valuenow={val}
        aria-valuetext={textFor(val)}
        aria-orientation="horizontal"
        aria-disabled={disabled || undefined}
        {...rest}
      >
        <div className="g-comb">
          {Array.from({ length: teeth }, (_, i) => {
            const n = i + 1
            const state = val === 0 ? '' : n < val ? 'up' : n === val ? 'on' : ''
            return <i key={n} className={state || undefined} />
          })}
        </div>
      </div>
    </>
  )
}

/** Exported for callers that want the same clamp the comb applies. */
export function clampComb(v, teeth = COMB_TEETH, min = 1) {
  return v === 0 ? 0 : clamp(Math.round(v), min, teeth)
}

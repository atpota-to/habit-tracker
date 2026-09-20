import { useEffect, useRef } from 'react'
import { haptic } from '../../utils/haptics.js'
import { HAPTIC, TAP_SETTLE_MS } from './constants.js'
import { cx } from './cx.js'

/**
 * Tapper — one tap per rep, and the count drawn as ticks.
 *
 *   <Tapper count={n} goal={8} onTap={setN} onSettle={writeEntry} label="Water" />
 *
 * The count is not a number beside a stepper: it is the same 3×14px marks the
 * counter wears in its lane, with ghost ticks in the grid colour up to the
 * goal, so the row you tap and the mark you read are the same drawing
 * (docs/multitrack.md §E.2, Week.dc.html).
 *
 * THE WHOLE ROW IS THE BUTTON and it fires on pointerdown, so a fast set of
 * reps keeps up with the finger. `onSettle` fires TAP_SETTLE_MS (2s) after
 * the LAST tap — that is when the caller writes, so eight taps are one record
 * rather than eight.
 *
 * A11y: role="button" with an aria-label that says what tapping does, the
 * count in an aria-live region, and Enter/Space for one tap each. Above
 * twelve marks the strip stops drawing ghosts (the lane switches to a bar at
 * the same threshold).
 *
 * @param {number} count
 * @param {number} [goal]      draws ghost ticks up to it
 * @param {Function} onTap     (next) => void — fires per tap
 * @param {Function} [onSettle] (count) => void — 2s after the last tap
 * @param {string} [label]     the track's name, for the aria-label
 * @param {string} [unit]
 * @param {boolean} [disabled]
 */
export default function Tapper({
  count = 0,
  goal,
  onTap,
  onSettle,
  label,
  unit,
  disabled = false,
  ariaLabel,
  className,
  ...rest
}) {
  const timer = useRef(null)
  const latest = useRef(count)
  latest.current = count
  const settleRef = useRef(onSettle)
  settleRef.current = onSettle

  useEffect(() => () => clearTimeout(timer.current), [])

  const tap = () => {
    if (disabled) return
    haptic(HAPTIC.tap)
    const next = (Number(latest.current) || 0) + 1
    latest.current = next
    if (onTap) onTap(next)
    clearTimeout(timer.current)
    timer.current = setTimeout(() => {
      if (settleRef.current) settleRef.current(latest.current)
    }, TAP_SETTLE_MS)
  }

  const shown = Math.max(0, Math.floor(Number(count) || 0))
  const target = Math.max(0, Math.floor(Number(goal) || 0))
  const ticks = Math.min(Math.max(shown, target), 12)

  const reading = target ? `${shown} of ${target}${unit ? ` ${unit}` : ''}` : `${shown}${unit ? ` ${unit}` : ''}`

  return (
    <div
      {...rest}
      role="button"
      tabIndex={disabled ? -1 : 0}
      aria-label={ariaLabel || (label ? `${label}, tap to count` : 'Tap to count')}
      aria-disabled={disabled || undefined}
      className={cx('mt-tapper', className)}
      onPointerDown={tap}
      onKeyDown={(ev) => {
        if (ev.key === 'Enter' || ev.key === ' ') {
          ev.preventDefault()
          tap()
        }
      }}
    >
      <span className="mt-taps" aria-hidden="true">
        {Array.from({ length: ticks }, (_, i) => (
          <i key={i} data-ghost={i >= shown ? 'true' : undefined} />
        ))}
      </span>
      <span className="mt-num mt-nowrap" aria-live="polite">
        {reading}
      </span>
    </div>
  )
}

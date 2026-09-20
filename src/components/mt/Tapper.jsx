import { useEffect, useRef, useState } from 'react'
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
 * THE COUNTING SURFACE IS THE ROW — one button carrying the tick strip,
 * stretched across everything but the reading — and it fires on pointerdown,
 * so a fast set of reps keeps up with the finger. `onSettle` fires TAP_SETTLE_MS (2s) after
 * the LAST tap — that is when the caller writes, so eight taps are one record
 * rather than eight.
 *
 * A11y: a real <button> whose aria-label says what tapping does, the count in
 * an aria-live region, and Enter/Space for one tap each. Above
 * twelve marks the strip stops drawing ghosts (the lane switches to a bar at
 * the same threshold).
 *
 * THE TYPED PATH (§D's a11y contract): the reading at the right is its own
 * small button — tap it, or press Enter on it, and it becomes an input. Enter
 * or blur commits the total, Escape cancels. That is how a miscount is
 * corrected without clearing the day.
 *
 * @param {number} count
 * @param {number} [goal]      draws ghost ticks up to it
 * @param {Function} onTap     (next) => void — fires per tap
 * @param {Function} [onSettle] (count) => void — 2s after the last tap
 * @param {string} [label]     the track's name, for the aria-label
 * @param {string} [unit]
 * @param {Function} [onTotal]  (n) => void — the typed total (defaults to
 *   onTap + onSettle, which is what a caller that writes on settle wants)
 * @param {boolean} [disabled]
 */
export default function Tapper({
  count = 0,
  goal,
  onTap,
  onSettle,
  onTotal,
  label,
  unit,
  disabled = false,
  ariaLabel,
  className,
  ...rest
}) {
  const timer = useRef(null)
  const [typing, setTyping] = useState(false)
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

  const commitTotal = (raw, { cancel = false } = {}) => {
    setTyping(false)
    if (cancel) return
    const n = Math.max(0, Math.round(Number(String(raw).replace(/[^0-9.-]/g, ''))))
    if (!Number.isFinite(n)) return
    clearTimeout(timer.current)
    latest.current = n
    haptic(HAPTIC.commit)
    if (onTotal) {
      onTotal(n)
      return
    }
    if (onTap) onTap(n)
    if (settleRef.current) settleRef.current(n)
  }

  const shown = Math.max(0, Math.floor(Number(count) || 0))
  const target = Math.max(0, Math.floor(Number(goal) || 0))
  const ticks = Math.min(Math.max(shown, target), 12)

  const reading = target ? `${shown} of ${target}${unit ? ` ${unit}` : ''}` : `${shown}${unit ? ` ${unit}` : ''}`

  return (
    <div {...rest} className={cx('mt-tapper', className)}>
      {/* The counting surface IS the row: one button holding the tick strip,
          stretched across everything but the reading. A real <button>, never a
          div with role — the typed door beside it is a button too, and one
          button may not sit inside another. */}
      <button
        type="button"
        className="mt-taps"
        disabled={disabled}
        aria-label={ariaLabel || (label ? `${label}, tap to count` : 'Tap to count')}
        onPointerDown={tap}
        onKeyDown={(ev) => {
          if (ev.key === 'Enter' || ev.key === ' ') {
            ev.preventDefault()
            tap()
          }
        }}
      >
        <span aria-hidden="true">
          {Array.from({ length: ticks }, (_, i) => (
            <i key={i} data-ghost={i >= shown ? 'true' : undefined} />
          ))}
        </span>
      </button>
      {typing ? (
        <input
          className="mt-input mt-input--ink mt-tapper-fig"
          type="text"
          inputMode="numeric"
          autoFocus
          defaultValue={String(shown)}
          aria-label={label ? `${label}, total` : 'Total'}
          onKeyDown={(ev) => {
            if (ev.key === 'Enter') {
              ev.preventDefault()
              commitTotal(ev.currentTarget.value)
            } else if (ev.key === 'Escape') {
              ev.preventDefault()
              commitTotal(null, { cancel: true })
            }
          }}
          onBlur={(ev) => commitTotal(ev.currentTarget.value)}
        />
      ) : (
        <button
          type="button"
          className="mt-num mt-nowrap mt-tapper-fig"
          aria-live="polite"
          aria-label={`${reading} — type the total`}
          disabled={disabled}
          onClick={() => setTyping(true)}
        >
          {reading}
        </button>
      )}
    </div>
  )
}

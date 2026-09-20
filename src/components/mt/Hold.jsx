import { useEffect, useRef } from 'react'
import { haptic } from '../../utils/haptics.js'
import { HAPTIC, HOLD_MS } from './constants.js'
import { cx } from './cx.js'

/**
 * Hold — press and hold to start recording; tap to stop.
 *
 *   <Hold running={!!clock} label="Reading · Papers" elapsed="0:42"
 *         onStart={startClock} onStop={stopClock} />
 *
 * 330ms of hold before a clock starts, so a stray touch on the way past never
 * opens a session; once it is running a single tap stops it. While it runs
 * the row takes the ink fill and carries the record dot — the one live thing
 * on screen, and the only red (rule 1).
 *
 * THE CALLER OWNS `startedAt`. The clock is a PDS singleton
 * (`to.atpota.tracker.timer`), so a session started on one device is stopped
 * correctly on another; this row only reports the two intents and renders
 * whatever elapsed string it is given.
 *
 * Keyboard: Space (or Enter) toggles, with NO hold — a hold is a touch
 * affordance and repeating a key is not one.
 *
 * @param {boolean} running
 * @param {Function} onStart @param {Function} onStop
 * @param {string} [label]     the armed track and category
 * @param {string} [elapsed]   already formatted, shown while running
 * @param {string} [idle='Hold to record']
 * @param {boolean} [disabled]
 */
export default function Hold({
  running = false,
  onStart,
  onStop,
  label,
  elapsed,
  idle = 'Hold to record',
  disabled = false,
  ariaLabel,
  className,
  ...rest
}) {
  const timer = useRef(null)
  const fired = useRef(false)

  const clear = () => {
    clearTimeout(timer.current)
    timer.current = null
  }
  useEffect(() => clear, [])

  const down = () => {
    if (disabled) return
    if (running) return // a tap stops; that happens on release
    fired.current = false
    clear()
    timer.current = setTimeout(() => {
      fired.current = true
      haptic(HAPTIC.clockStart)
      if (onStart) onStart()
    }, HOLD_MS)
  }

  const up = () => {
    if (disabled) return
    clear()
    if (running) {
      haptic(HAPTIC.clockStop)
      if (onStop) onStop()
    }
    fired.current = false
  }

  const cancel = () => {
    clear()
    fired.current = false
  }

  const toggle = () => {
    if (disabled) return
    if (running) {
      haptic(HAPTIC.clockStop)
      if (onStop) onStop()
    } else {
      haptic(HAPTIC.clockStart)
      if (onStart) onStart()
    }
  }

  return (
    <div
      {...rest}
      role="button"
      tabIndex={disabled ? -1 : 0}
      aria-pressed={running}
      aria-disabled={disabled || undefined}
      aria-label={ariaLabel || (running ? `Stop recording ${label || ''}`.trim() : `Hold to record ${label || ''}`.trim())}
      className={cx('mt-hold', className)}
      onPointerDown={down}
      onPointerUp={up}
      onPointerCancel={cancel}
      onPointerLeave={cancel}
      onKeyDown={(ev) => {
        if (ev.key === ' ' || ev.key === 'Enter') {
          ev.preventDefault()
          toggle()
        }
      }}
    >
      {running ? <span className="mt-dot mt-dot--l" aria-hidden="true" /> : null}
      <span className="mt-ellipsis">{running ? label || 'Recording' : idle}</span>
      {running && elapsed ? <span className="mt-hold-t">{elapsed}</span> : null}
    </div>
  )
}

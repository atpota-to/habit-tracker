import { useCallback, useEffect, useRef } from 'react'
import { haptic } from '../../utils/haptics.js'
import { clamp, cx, formatClockMs, prefersReducedMotion, toMs } from '../../utils/grain.js'
import { HAPTIC, HOLD_MS, NOMINAL_MS } from './constants.js'

/**
 * RunningBand — the time mechanic. Press and HOLD for a third of a second to
 * start (a hold is safe for something that runs for an hour); a single tap
 * stops it. The row itself fills in real time against `nominalMs`, so the band
 * is the clock — there is no separate timer widget.
 *
 * The caller is the source of truth: `running` + `startedAt` come from the
 * `…tracker.timer` PDS singleton, so a clock started on another device shows
 * the right elapsed here and can be stopped from here.
 *
 * Keyboard: Enter/Space toggles, with NO hold required.
 *
 * Screen readers: the visible clock is painted straight to the DOM (see below),
 * which a screen reader never hears. A visually-hidden polite live region
 * alongside it carries the elapsed time — announced ONCE A MINUTE, not once a
 * second. A per-second live region is a firehose that makes the rest of the
 * page unusable; a per-minute one is the same information at a readable pace.
 *
 *   <RunningBand label="Practice" category="Scales" running={!!timer}
 *                startedAt={timer?.startedAt} onStart={start} onStop={stop} />
 */

// Elapsed minutes as words. '1 minute', '47 minutes', '2 hours 5 minutes' —
// the visible '47:12' would be read as a time of day or a ratio.
function spokenElapsed(totalMinutes) {
  const m = Math.max(0, Math.floor(totalMinutes))
  const h = Math.floor(m / 60)
  const rem = m % 60
  const mins = `${rem} minute${rem === 1 ? '' : 's'}`
  if (!h) return mins
  const hours = `${h} hour${h === 1 ? '' : 's'}`
  return rem ? `${hours} ${mins}` : hours
}
export default function RunningBand({
  label,
  running = false,
  startedAt = null,
  nominalMs = NOMINAL_MS,
  onStart,
  onStop,
  holdMs = HOLD_MS,
  format = formatClockMs,
  category,
  disabled = false,
  idleLabel = 'Hold to start',
  ariaLabel,
  className,
  top = false,
  ...rest
}) {
  const fillRef = useRef(null)
  const valRef = useRef(null)
  const liveRef = useRef(null)
  const holdRef = useRef(null)
  const rafRef = useRef(null)
  const intervalRef = useRef(null)
  const localStartRef = useRef(null)
  const lastTextRef = useRef('')
  const lastMinuteRef = useRef(-1)

  const startMs = toMs(startedAt) ?? (running ? localStartRef.current : null)

  // Keep the painter's inputs in a ref so an inline `format` prop can't
  // restart the animation frame loop on every render.
  const paintProps = useRef(null)
  paintProps.current = { format, idleLabel, nominalMs, label }

  const clearHold = useCallback(() => {
    if (holdRef.current) {
      clearTimeout(holdRef.current)
      holdRef.current = null
    }
  }, [])

  // The ticking clock is painted straight to the DOM: a running band must not
  // re-render its subtree sixty times a second.
  useEffect(() => {
    const paint = () => {
      const { format: fmt, nominalMs: nominal } = paintProps.current
      const from = startMs ?? localStartRef.current
      if (from == null) return
      const elapsed = Math.max(0, Date.now() - from)
      const text = fmt(elapsed)
      if (text !== lastTextRef.current && valRef.current) {
        valRef.current.textContent = text
        lastTextRef.current = text
      }
      if (fillRef.current) {
        fillRef.current.style.width = `${clamp((elapsed / (nominal || NOMINAL_MS)) * 100, 0, 100)}%`
      }
      // Announce on the minute, never on the frame. Minute 0 says nothing —
      // aria-pressed already announced that the clock started.
      const minutes = Math.floor(elapsed / 60000)
      if (minutes !== lastMinuteRef.current) {
        lastMinuteRef.current = minutes
        if (liveRef.current) {
          liveRef.current.textContent = minutes < 1 ? '' : `${paintProps.current.label || 'Clock'} running, ${spokenElapsed(minutes)}`
        }
      }
    }

    if (!running) {
      lastTextRef.current = ''
      lastMinuteRef.current = -1
      if (valRef.current) valRef.current.textContent = paintProps.current.idleLabel
      if (fillRef.current) fillRef.current.style.width = '0%'
      // Stopped: empty the region so nothing re-announces a stale elapsed.
      if (liveRef.current) liveRef.current.textContent = ''
      return undefined
    }

    if (startMs == null && localStartRef.current == null) localStartRef.current = Date.now()
    paint()

    // Reduced motion: still a clock, just not a continuously animated one.
    if (prefersReducedMotion()) {
      intervalRef.current = setInterval(paint, 1000)
      return () => {
        clearInterval(intervalRef.current)
        intervalRef.current = null
      }
    }
    const tick = () => {
      paint()
      rafRef.current = requestAnimationFrame(tick)
    }
    rafRef.current = requestAnimationFrame(tick)
    return () => {
      if (rafRef.current) cancelAnimationFrame(rafRef.current)
      rafRef.current = null
    }
  }, [running, startMs])

  useEffect(() => () => {
    clearHold()
    if (rafRef.current) cancelAnimationFrame(rafRef.current)
    if (intervalRef.current) clearInterval(intervalRef.current)
  }, [clearHold])

  const stop = useCallback(() => {
    clearHold()
    localStartRef.current = null
    haptic(HAPTIC.clockStop)
    if (onStop) onStop()
  }, [clearHold, onStop])

  const start = useCallback(() => {
    localStartRef.current = Date.now()
    haptic(HAPTIC.clockStart)
    if (onStart) onStart()
  }, [onStart])

  const onPointerDown = (ev) => {
    if (disabled) return
    try {
      ev.currentTarget.setPointerCapture?.(ev.pointerId)
    } catch {
      /* best effort */
    }
    if (running) {
      stop()
      return
    }
    clearHold()
    holdRef.current = setTimeout(() => {
      holdRef.current = null
      start()
    }, holdMs)
  }

  const onKeyDown = (ev) => {
    if (ev.key !== ' ' && ev.key !== 'Enter') return
    ev.preventDefault()
    if (running) stop()
    else start()
  }

  return (
    <>
      {/* The polite elapsed readout. It sits OUTSIDE the row on purpose: a live
          region inside a role="button" is not reliably announced, and keeping
          it first leaves the band as its parent group's `:last-child`, so the
          group's last-hairline rule is untouched. */}
      <span className="g-sr" role="status" aria-live="polite" aria-atomic="true" ref={liveRef} />
      <div
        className={cx('g-u2', 'g-band', running && 'g-band--live', top && 'g-u--top', className)}
        role="button"
        tabIndex={disabled ? undefined : 0}
        aria-pressed={running}
        aria-disabled={disabled || undefined}
        aria-label={ariaLabel || `${label || 'Clock'}, ${running ? 'stop' : 'start'}`}
        onPointerDown={onPointerDown}
        onPointerUp={clearHold}
        onPointerCancel={clearHold}
        onKeyDown={disabled ? undefined : onKeyDown}
        {...rest}
      >
        <span className={cx('g-fill', running && 'g-fill--live')} ref={fillRef} />
        <div className="g-row">
          <span className={cx('g-k', 'g-trunc')}>
            <b>{label}</b>
            {category ? ` · ${category}` : ''}
          </span>
          <span className={cx('g-v', running ? 'g-v--ac' : 'g-v--q')} ref={valRef}>
            {running && startMs != null ? format(Math.max(0, Date.now() - startMs)) : idleLabel}
          </span>
        </div>
      </div>
    </>
  )
}

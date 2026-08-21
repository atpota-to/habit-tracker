import { useCallback, useEffect, useRef, useState } from 'react'
import { haptic } from '../../utils/haptics.js'
import { clamp, cx, prefersReducedMotion, tapStats } from '../../utils/grain.js'
import { HAPTIC, TAP_GAP_DIVISOR, TAP_GAP_MAX, TAP_GAP_MIN, TAP_SETTLE_MS, TAP_SLOWED_RATIO } from './constants.js'

/**
 * TapCounter — TAP TEMPO, the counter mechanic. Tap the row once per rep at the
 * speed the reps actually happen; the GAPS are kept as well as the count, and
 * the dot strip underneath encodes them (wider gap = wider spacing).
 *
 * - `onTap(count)` on every tap.
 * - `onSettle({ count, gapsMs, avgMs, firstMs, lastMs, slowed })` fires
 *   `settleMs` after the last tap — that is when a caller should write.
 *
 * `slowed` is the honest reading: the last gap ran more than 1.6× the first.
 *
 *   <TapCounter label="Reps" count={n} onTap={setN} onSettle={save} />
 */
export default function TapCounter({
  label,
  count = 0,
  onTap,
  onSettle,
  settleMs = TAP_SETTLE_MS,
  showGaps = true,
  disabled = false,
  typed = true,
  placeholder = null,
  ariaLabel,
  className,
  top = false,
  ...rest
}) {
  const [taps, setTaps] = useState([])
  const [n, setN] = useState(count)
  const [typing, setTyping] = useState(false)
  const [draft, setDraft] = useState('')
  const pulseRef = useRef(null)
  const timerRef = useRef(null)
  const tapsRef = useRef([])
  const inputRef = useRef(null)
  const closingRef = useRef(false)

  useEffect(() => {
    setN(count)
  }, [count])

  useEffect(() => () => clearTimeout(timerRef.current), [])

  useEffect(() => {
    if (typing) inputRef.current?.focus()
  }, [typing])

  const tap = useCallback(() => {
    if (disabled) return
    const now = typeof performance !== 'undefined' ? performance.now() : Date.now()
    const next = tapsRef.current.concat(now)
    tapsRef.current = next
    setTaps(next)
    setN((v) => v + 1)
    haptic(HAPTIC.tap)
    if (onTap) onTap(next.length)

    const pulse = pulseRef.current
    if (pulse && !prefersReducedMotion()) {
      pulse.classList.remove('g-pulse--go')
      // Force a reflow so the animation restarts on a rapid second tap.
      void pulse.offsetWidth
      pulse.classList.add('g-pulse--go')
    }

    clearTimeout(timerRef.current)
    timerRef.current = setTimeout(() => {
      timerRef.current = null
      if (onSettle) onSettle(tapStats(tapsRef.current, TAP_SLOWED_RATIO))
    }, settleMs)
  }, [disabled, onSettle, onTap, settleMs])

  const onKeyDown = (ev) => {
    if (ev.key !== ' ' && ev.key !== 'Enter') return
    ev.preventDefault()
    tap()
  }

  const closeTyped = (save) => {
    // Enter unmounts the input; a trailing blur must not settle twice.
    if (closingRef.current) return
    closingRef.current = true
    setTyping(false)
    if (!save) return
    const v = Math.max(0, Math.round(Number(draft)))
    if (!Number.isFinite(v)) return
    tapsRef.current = []
    setTaps([])
    setN(v)
    haptic(HAPTIC.commit)
    if (onTap) onTap(v)
    if (onSettle) onSettle({ count: v, gapsMs: [], avgMs: 0, firstMs: 0, lastMs: 0, slowed: false })
  }

  return (
    <>
      <div
        className={cx('g-u2', 'g-tapper', top && 'g-u--top', className)}
        role="button"
        tabIndex={disabled ? undefined : 0}
        aria-label={ariaLabel || (typeof label === 'string' ? `${label}, tap to count` : 'Tap to count')}
        aria-disabled={disabled || undefined}
        onPointerDown={disabled ? undefined : tap}
        onKeyDown={disabled ? undefined : onKeyDown}
        {...rest}
      >
        <span className="g-pulse" ref={pulseRef} aria-hidden="true" />
        <div className="g-row">
          <span className="g-k g-trunc">
            <b>{label}</b>
          </span>
          {/* An unset counter speaks its verb in the quiet voice — a bare "0"
              elsewhere means an explicitly recorded miss, not "nothing yet". */}
          <span className={cx('g-v', n === 0 && 'g-v--q', n > 0 && 'g-v--ac')} aria-live="polite">
            {n === 0 && placeholder != null ? placeholder : n}
          </span>
        </div>
      </div>
      {/* The strip row exists only when it has something to say. `showGaps` with
          no taps yet reserved a full 1u of blank between this tracker and the
          next one on the home screen and in Quick Log — 28px of nothing waiting
          for dots that do not exist. */}
      {((showGaps && taps.length > 0) || typed) && (
        // 2u when it carries the typed fallback (a 2u button cannot live in a
        // 1u row), 1u when it is only the dot strip.
        <div className={cx(typed ? 'g-u2' : 'g-u', 'g-u--bare')}>
          <div className="g-row g-row--pe">
            <span className="g-grow">
              {showGaps && taps.length > 0 && (
                <span className="g-taps">
                  {taps.map((t, i) => (
                    <i
                      key={t}
                      style={
                        i === 0
                          ? undefined
                          : { marginLeft: clamp((t - taps[i - 1]) / TAP_GAP_DIVISOR, TAP_GAP_MIN, TAP_GAP_MAX) }
                      }
                    />
                  ))}
                </span>
              )}
            </span>
            {typed &&
              (typing ? (
                <span className="g-inline">
                  <input
                    ref={inputRef}
                    className="g-input"
                    inputMode="numeric"
                    value={draft}
                    onChange={(e) => setDraft(e.target.value)}
                    onBlur={() => closeTyped(true)}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter') {
                        e.preventDefault()
                        closeTyped(true)
                      } else if (e.key === 'Escape') {
                        e.preventDefault()
                        closeTyped(false)
                      }
                    }}
                    aria-label={`${label || 'Count'}, type the total`}
                    style={{ width: '7ch', textAlign: 'right' }}
                  />
                </span>
              ) : (
                <button
                  type="button"
                  className="g-btn g-btn--quiet g-btn--sm"
                  disabled={disabled}
                  onClick={() => {
                    setDraft(String(n))
                    closingRef.current = false
                    setTyping(true)
                  }}
                >
                  Type total
                </button>
              ))}
          </div>
        </div>
      )}
    </>
  )
}

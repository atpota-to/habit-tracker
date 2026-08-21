import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { haptic } from '../../utils/haptics.js'
import { clamp, cx, pctStr, ratio, snapToStep } from '../../utils/grain.js'
import { FINE_LABEL, HAPTIC, INTENT_PX } from './constants.js'
import { useScrub } from './useScrub.js'

const defaultParse = (s) => {
  const n = Number(String(s).replace(/[^0-9.eE+-]/g, ''))
  return Number.isFinite(n) ? n : null
}

/**
 * ScrubRow — SCRUB, the number mechanic. THE ROW IS THE CONTROL: drag along it
 * and it fills, the value floats above your finger, the target is a notch. No
 * stepper, no slider thumb, no `+`/`−`.
 *
 * `value` / `min` / `max` / `step` are SCALED INTEGERS (`utils/scale.js`) —
 * `format(v)` turns them into words for the bubble and the row's value cell.
 *
 * - `onChange(next)` fires on every step crossing while the finger is down.
 * - `onCommit(next)` fires once, on release / Enter / blur / an arrow key.
 * - `fine` turns on the away-drag multipliers (×¼ past 44px, ×1/12 past 110px) —
 *   turn it on whenever one step is worth less than ~3px of row.
 * - `typed` keeps the fallback: tap the value (or press Enter) and the row
 *   becomes an input.
 * - `placeholder` is the row's VERB for an unset value ("Drag to log"): while
 *   the caller passes one and nothing has been dragged/typed, the value cell
 *   reads it in the quiet voice instead of printing a number that was never
 *   taken (a bare "0 ml" claims a reading; elsewhere an explicit 0 is a
 *   recorded miss). The first touch replaces it with the live number.
 *
 * Renders its own `.g-scrubwrap` (the 30px of room the float bubble needs).
 * Pass `wrap={false}` if the caller already provides one.
 *
 *   <ScrubRow label="Water" value={v} min={0} max={2000} step={50}
 *             target={2000} unit="ml" format={(x) => (x / 1000).toFixed(2) + ' L'}
 *             onCommit={save} />
 */
export default function ScrubRow({
  label,
  sub,
  value = 0,
  min = 0,
  max = 100,
  step = 1,
  onChange,
  onCommit,
  format = String,
  parse,
  unit,
  target = null,
  ghosts = [],
  fine = false,
  disabled = false,
  typed = true,
  placeholder = null,
  ariaLabel,
  className,
  wrap = true,
  top = false,
  bare = false,
  flush = false,
  ...rest
}) {
  const fillRef = useRef(null)
  const valRef = useRef(null)
  const floatRef = useRef(null)
  const floatValRef = useRef(null)
  const floatMulRef = useRef(null)
  const inputRef = useRef(null)
  const dirtyRef = useRef(false)
  const tapRef = useRef({ x: 0, y: 0, onValue: false })
  // Enter commits and unmounts the input; a trailing blur must not commit twice.
  const closingRef = useRef(false)

  // `shown` is GESTURE state — where the finger has dragged to, which is always
  // on the step grid. It is NOT what the row reads at rest: snapping the incoming
  // prop made the control disagree with the record it edits (a logged 1,250 ml
  // displayed as 1,260 ml against a 20ml step). A step constrains what a DRAG can
  // produce; it must never rewrite a value the user already has.
  const [shown, setShown] = useState(value)
  const [typing, setTyping] = useState(false)
  const [draft, setDraft] = useState('')

  // The caller owns the value: adopt it verbatim whenever it changes underneath us.
  useEffect(() => {
    setShown(value)
  }, [value])

  const fmt = useCallback((v) => {
    try {
      return String(format(v))
    } catch {
      return String(v)
    }
  }, [format])

  // Read inside paint via a ref so the rAF path never closes over a stale prop.
  const placeholderRef = useRef(placeholder)
  useEffect(() => {
    placeholderRef.current = placeholder
  }, [placeholder])

  // Paint straight to the DOM — called on every pointermove, so it must never
  // touch React state.
  const paint = useCallback((v, meta = {}) => {
    const live = !!meta.dragging
    // The verb holds the value cell only while the value is genuinely unset:
    // the first live drag (or a commit) replaces it with the number.
    const ph = !live && !dirtyRef.current ? placeholderRef.current : null
    if (fillRef.current) {
      fillRef.current.style.width = pctStr(v, min, max)
      fillRef.current.classList.toggle('g-fill--live', live)
    }
    if (valRef.current) {
      valRef.current.textContent = ph != null ? ph : fmt(v)
      valRef.current.className = cx('g-v', ph != null && 'g-v--q', (live || dirtyRef.current) && 'g-v--ac')
    }
    if (floatRef.current) {
      floatRef.current.classList.toggle('g-float--on', live)
      if (meta.floatLeft != null) floatRef.current.style.left = `${meta.floatLeft}px`
    }
    if (floatValRef.current) floatValRef.current.textContent = fmt(v)
    if (floatMulRef.current) {
      floatMulRef.current.textContent = meta.factor && meta.factor !== 1 ? FINE_LABEL[meta.factor] || '' : ''
    }
    const el = scrub.ref.current
    if (el) {
      el.setAttribute('aria-valuenow', String(v))
      el.setAttribute('aria-valuetext', fmt(v))
    }
  }, [fmt, max, min]) // eslint-disable-line react-hooks/exhaustive-deps

  const commit = useCallback((next) => {
    dirtyRef.current = true
    setShown(next)
    if (onCommit) onCommit(next)
  }, [onCommit])

  const scrub = useScrub({
    min,
    max,
    step,
    value: shown,
    onChange,
    onCommit: commit,
    fine,
    disabled: disabled || typing,
    onPaint: paint,
  })

  // Keep the DOM honest after every render that isn't a live drag — React only
  // writes styles it sees change, so a rejected/clamped commit would otherwise
  // leave the imperatively painted width behind.
  useLayoutEffect(() => {
    if (scrub.dragging || typing) return
    paint(shown, { dragging: false, floatLeft: null, factor: 1 })
  })

  const openTyped = useCallback(() => {
    if (!typed || disabled) return
    // Seed with the formatted value only when the caller can parse it back.
    setDraft(parse ? fmt(shown) : String(shown))
    closingRef.current = false
    setTyping(true)
  }, [disabled, fmt, parse, shown, typed])

  const closeTyped = useCallback((save) => {
    if (closingRef.current) return
    closingRef.current = true
    setTyping(false)
    if (!save) return
    const fn = parse || defaultParse
    const n = fn(draft)
    if (n == null || !Number.isFinite(n)) return
    const next = snapToStep(n, step, min, max)
    haptic(HAPTIC.commit)
    scrub.set(next)
    commit(next)
  }, [commit, draft, max, min, parse, scrub, step])

  const onPointerDown = (ev) => {
    if (!disabled && !typing) {
      const box = valRef.current?.getBoundingClientRect()
      tapRef.current = {
        x: ev.clientX,
        y: ev.clientY,
        onValue: !!box && ev.clientX >= box.left - 8 && ev.clientX <= box.right + 8,
      }
    }
    scrub.bind.onPointerDown(ev)
  }

  // A tap (under the intent threshold) on the value cell opens typed mode —
  // `.g-row` is pointer-events:none by design, so the hit test lives here.
  const onPointerUp = (ev) => {
    const t = tapRef.current
    if (!typed || typing || disabled) return
    if (Math.abs(ev.clientX - t.x) >= INTENT_PX || Math.abs(ev.clientY - t.y) >= INTENT_PX) return
    if (t.onValue) openTyped()
  }

  const onKeyDown = (ev) => {
    if (typed && (ev.key === 'Enter' || ev.key === 'F2')) {
      ev.preventDefault()
      openTyped()
      return
    }
    scrub.bind.onKeyDown(ev)
  }

  useEffect(() => {
    if (typing) inputRef.current?.focus()
  }, [typing])

  const targetPos = target == null ? null : ratio(clamp(target, min, max), min, max)
  const row = (
    <div
      ref={scrub.ref}
      className={cx('g-u2', 'g-scrub', top && 'g-u--top', bare && 'g-u--bare', flush && 'g-u--flush', className)}
      role={typing ? undefined : 'slider'}
      tabIndex={typing || disabled ? undefined : 0}
      aria-label={typing ? undefined : ariaLabel || (typeof label === 'string' ? label : undefined)}
      aria-valuemin={typing ? undefined : min}
      aria-valuemax={typing ? undefined : max}
      aria-valuenow={typing ? undefined : shown}
      aria-valuetext={typing ? undefined : fmt(shown)}
      aria-disabled={disabled || undefined}
      aria-orientation={typing ? undefined : 'horizontal'}
      onPointerDown={disabled || typing ? undefined : onPointerDown}
      onPointerUp={disabled || typing ? undefined : onPointerUp}
      onKeyDown={disabled || typing ? undefined : onKeyDown}
      {...rest}
    >
      <span className="g-fill" ref={fillRef} style={{ width: pctStr(shown, min, max) }} />
      {ghosts.map((g) => (
        <span
          key={g.key ?? g.label ?? g.value}
          className="g-mark g-mark--ghost"
          style={{ left: `${ratio(clamp(g.value, min, max), min, max) * 100}%` }}
          title={g.label || undefined}
          aria-hidden="true"
        />
      ))}
      {targetPos != null && (
        <span
          className={cx('g-mark', targetPos >= 1 && 'g-mark--end')}
          style={targetPos >= 1 ? undefined : { left: `${targetPos * 100}%` }}
          aria-hidden="true"
        />
      )}
      <span className="g-float" ref={floatRef} aria-hidden="true">
        <span ref={floatValRef}>{fmt(shown)}</span>
        <i ref={floatMulRef} />
      </span>
      <div className={cx('g-row', typing && 'g-row--pe')}>
        <span className={cx('g-k', sub != null && 'g-k--stack', 'g-trunc')}>
          <b>{label}</b>
          {sub != null && <span className="g-sub">{sub}</span>}
        </span>
        {typing ? (
          <span className="g-inline">
            <input
              ref={inputRef}
              className="g-input"
              inputMode="decimal"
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
              aria-label={`${ariaLabel || label || 'Value'}, type a value`}
              style={{ width: '9ch', textAlign: 'right' }}
            />
            {unit != null && <span className="g-k g-nowrap">{unit}</span>}
          </span>
        ) : (
          // First-paint content mirrors what the layout effect will repaint.
          <span className={cx('g-v', placeholder != null && !dirtyRef.current && 'g-v--q')} ref={valRef}>
            {placeholder != null && !dirtyRef.current ? placeholder : fmt(shown)}
          </span>
        )}
      </div>
    </div>
  )

  return wrap ? <div className="g-scrubwrap">{row}</div> : row
}

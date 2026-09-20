import { useCallback, useEffect, useRef, useState } from 'react'
import { clamp, pctStr, ratio, snapToStep } from './num.js'
import { haptic } from '../../utils/haptics.js'
import { labelOf } from '../../utils/labels.js'
import { HAPTIC } from './constants.js'
import { cx } from './cx.js'
import { useScrub } from './useScrub.js'

// Where along the row the hint's own words begin, near enough (a full hint is
// about half the row, and it is right-aligned): past this the fill would run
// into them.
const HINT_CLEAR = 0.45

const defaultParse = (s) => {
  const n = Number(String(s).replace(/[^0-9.+-]/g, ''))
  return Number.isFinite(n) ? Math.round(n) : null
}

/**
 * Scrub — drag along the row to set a figure, or type it.
 *
 *   <Scrub value={v} min={0} max={toStored(40, scale)} step={toStored(0.1, scale)}
 *          unit="km" tape="brick" target={goalTarget}
 *          format={(x) => formatStored(x, scale)}
 *          parse={(s) => toStored(s, scale)}
 *          onChange={setV} onCommit={logNumber} ariaLabel="Target in km" />
 *
 * A 44px ink rectangle (Settings-Goal.dc.html): the fill is the track's tape
 * label at .25 opacity, a 2px ink tick marks the value, a lighter tick marks
 * the target, and the figure sits at the left with its unit. There is no
 * thumb, no rail and no `<input type="range">` — the ROW is the control
 * (docs/multitrack.md §J).
 *
 * VALUES ARE SCALED INTEGERS (utils/scale.js): ATProto has no float type, so
 * `value`, `min`, `max`, `step` and `target` all travel as `round(real *
 * 10^scale)`. Pass `format`/`parse` built from the tracker's scale; the
 * defaults assume scale 0.
 *
 * BEHAVIOUR (§D, the pointer engine in useScrub.js — never reimplement it):
 *  - 4px intent threshold, so a tap never commits a value.
 *  - `onChange` fires per step crossing while dragging; `onCommit` once on
 *    release, and once per keyboard change.
 *  - `fine` turns on the away-drag multipliers (×¼ past 44px, ×⅟₁₂ past 110px).
 *  - Painting is straight to the DOM inside `onPaint`; no React state per
 *    pointermove.
 *  - Keyboard: ←/↓ and →/↑ step, Shift ×10, Home/End, Enter or F2 opens the
 *    typed path.
 *  - Typed path: a TAP (below the threshold) swaps the figure for an input;
 *    Enter commits, Escape cancels, blur commits once. While it is open the
 *    root stops being the slider, so there are never two focusable controls
 *    inside one.
 *
 * @param {number} value            scaled integer
 * @param {number} [min=0] @param {number} [max=100] @param {number} [step=1]
 * @param {number} [target]         draws the goal's notch
 * @param {string} [unit]
 * @param {object|string} [tape]    the track (or its label id) — colours the fill
 * @param {Function} [onChange] @param {Function} [onCommit]
 * @param {Function} [format=String] @param {Function} [parse]
 * @param {boolean} [fine] @param {boolean} [disabled]
 * @param {string} ariaLabel
 * @param {string} [hint]           overrides "drag or type · 0 to 40"
 * @param {string} [placeholder]    what the figure says UNTIL the first change
 *   ("Drag to log"): an unlogged day speaks its verb, never a false 0 (§G).
 *   The typed input then starts empty.
 */
export default function Scrub({
  value = 0,
  min = 0,
  max = 100,
  step = 1,
  target = null,
  unit,
  tape,
  onChange,
  onCommit,
  format = String,
  parse,
  fine = false,
  disabled = false,
  ariaLabel,
  hint,
  placeholder,
  className,
  ...rest
}) {
  const rootRef = useRef(null)
  const fillRef = useRef(null)
  const tickRef = useRef(null)
  const hintRef = useRef(null)
  const figRef = useRef(null)
  const inputRef = useRef(null)
  const movedRef = useRef(false)
  // Enter commits and unmounts the input, which the browser answers with a
  // blur — this latch keeps that from committing the same value twice.
  const closingRef = useRef(false)
  const [typing, setTyping] = useState(false)
  // An unlogged row reads its verb until something is set on it — by a drag,
  // a key, a typed figure or the caller writing a value in.
  const value0 = useRef(value)
  const [touched, setTouched] = useState(false)
  const blank = placeholder != null && !touched && value === value0.current
  const blankRef = useRef(blank)
  blankRef.current = blank

  const fmt = useCallback((v) => (format ? format(v) : String(v)), [format])

  /** Paint the fill, the tick, the figure and the ARIA value. Synchronous. */
  const paint = useCallback(
    (v) => {
      const p = pctStr(v, min, max)
      if (fillRef.current) fillRef.current.style.width = p
      if (tickRef.current) tickRef.current.style.left = p
      // The affordance is words beside a mark, and the mark does not move out
      // of their way (§E.2): once the fill reaches them the words go, rather
      // than take the 2px value line through their first glyph. They are back
      // the moment the row is low again, and the row's own aria-valuetext
      // says the figure either way.
      if (hintRef.current) hintRef.current.style.visibility = ratio(v, min, max) > HINT_CLEAR ? 'hidden' : ''
      if (figRef.current) figRef.current.textContent = blankRef.current ? placeholder : fmt(v)
      const root = rootRef.current
      if (root) {
        root.setAttribute('aria-valuenow', String(v))
        root.setAttribute(
          'aria-valuetext',
          blankRef.current ? placeholder : unit ? `${fmt(v)} ${unit}` : fmt(v)
        )
      }
    },
    [fmt, max, min, placeholder, unit]
  )

  const { bind, set } = useScrub({
    min,
    max,
    step,
    value,
    onChange,
    onCommit,
    fine,
    disabled,
    onPaint: (v, meta) => {
      if (meta?.moved) movedRef.current = true
      if (blankRef.current) {
        blankRef.current = false
        setTouched(true)
      }
      paint(v)
    },
  })

  // The caller stays the source of truth while idle.
  useEffect(() => {
    if (!typing) paint(value)
  }, [paint, typing, value])

  const openTyping = () => {
    if (disabled) return
    closingRef.current = false
    setTyping(true)
  }

  const commitTyped = (raw, { cancel = false } = {}) => {
    if (closingRef.current) return
    closingRef.current = true
    setTyping(false)
    if (cancel) return
    const p = parse || defaultParse
    const n = p(raw)
    if (n == null || !Number.isFinite(n)) return
    const next = clamp(snapToStep(n, step, min, max), min, max)
    blankRef.current = false
    setTouched(true)
    set(next)
    paint(next)
    haptic(HAPTIC.commit)
    if (onChange) onChange(next)
    if (onCommit) onCommit(next)
  }

  const onKeyDown = (ev) => {
    if (disabled) return
    if (ev.key === 'Enter' || ev.key === 'F2') {
      ev.preventDefault()
      openTyping()
      return
    }
    bind.onKeyDown(ev)
  }

  const range = `${fmt(min)} to ${fmt(max)}`

  return (
    <div
      {...rest}
      ref={(el) => {
        rootRef.current = el
        bind.ref.current = el
      }}
      className={cx('mt-scrub', className)}
      role={typing ? 'group' : 'slider'}
      tabIndex={typing || disabled ? -1 : 0}
      aria-label={ariaLabel}
      aria-disabled={disabled || undefined}
      aria-orientation={typing ? undefined : 'horizontal'}
      aria-valuemin={typing ? undefined : min}
      aria-valuemax={typing ? undefined : max}
      aria-valuenow={typing ? undefined : value}
      aria-valuetext={typing ? undefined : blank ? placeholder : unit ? `${fmt(value)} ${unit}` : fmt(value)}
      onPointerDown={(ev) => {
        movedRef.current = false
        if (!typing) bind.onPointerDown(ev)
      }}
      onPointerUp={() => {
        // A tap — under the 4px intent threshold — opens the typed path
        // instead of setting a value.
        if (!movedRef.current && !typing) openTyping()
      }}
      onKeyDown={onKeyDown}
    >
      <span ref={fillRef} className="mt-scrub-fill" data-label={labelOf(tape) || 'grey'} aria-hidden="true" />
      {target != null ? (
        <span
          className="mt-scrub-tick mt-scrub-tick--target"
          style={{ left: pctStr(target, min, max) }}
          aria-hidden="true"
        />
      ) : null}
      <span ref={tickRef} className="mt-scrub-tick" aria-hidden="true" />

      <span className="mt-scrub-fig">
        {typing ? (
          <input
            ref={inputRef}
            className="mt-input mt-input--ink"
            type="text"
            inputMode="decimal"
            autoFocus
            defaultValue={blank ? '' : fmt(value)}
            aria-label={ariaLabel}
            onKeyDown={(ev) => {
              if (ev.key === 'Enter') {
                ev.preventDefault()
                commitTyped(ev.currentTarget.value)
              } else if (ev.key === 'Escape') {
                ev.preventDefault()
                commitTyped(null, { cancel: true })
              }
            }}
            onBlur={(ev) => commitTyped(ev.currentTarget.value)}
          />
        ) : (
          <span ref={figRef} className={cx('mt-num', blank && 'mt-dim')} data-verb={blank ? '' : undefined}>
            {blank ? placeholder : fmt(value)}
          </span>
        )}
        {/* While the row still speaks its verb ("Drag to log") there is no
            figure for a unit to qualify, so the unit stands down — the hint
            carries it instead (§I: a reading is a figure WITH its unit). */}
        {unit && !blank ? <span className="mt-s mt-dim">{unit}</span> : null}
      </span>

      <span
        ref={hintRef}
        className="mt-scrub-hint"
        style={ratio(value, min, max) > HINT_CLEAR ? { visibility: 'hidden' } : undefined}
      >
        {hint ?? `drag or type · ${range}`}
      </span>
    </div>
  )
}

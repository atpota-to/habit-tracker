import { forwardRef, useLayoutEffect, useState } from 'react'
import { Icons } from './icons.jsx'
import { plainFigure, typedDigits, typedNumber } from '../utils/scale.js'
import { formatFixed, viewerLocale } from '../utils/format.js'
import s from './Stepper.module.css'

const decimalsOf = (step) => {
  const t = String(step)
  if (t.includes('e-')) return Number(t.split('e-')[1])
  return (t.split('.')[1] || '').length
}

/**
 * Stepper: a compact amount inside a form, "− 20 km +" (D9's goal amount,
 * also any setting that is a number). Smaller than the check-in's
 * CountInput and AmountInput: a 44px figure between two 48px outline nudges.
 *
 *   <Stepper label="Goal in km" unit="km" value={20} step={1} min={1} onChange={setGoal} />
 *   <Stepper label="Goal in km" unit="km" value={5.5} step={0.5} min={0.5} onChange={setGoal} />
 *
 * The figure is a text field with role="spinbutton" (aria-valuenow, min, max
 * and "20 km" as its value text): type it (Enter or leaving keeps it, Esc
 * puts it back), or use the arrow keys, Page Up and Page Down (ten steps),
 * Home and End. A decimal step allows decimals. At a limit the nudge keeps
 * focus and says aria-disabled. The ref is the field.
 *
 * Props
 *   value, onChange(number), step (1), min (0), max
 *   decimals    the places the value keeps and reads at (default: the
 *               step's own); given, a value rounds to those places, never
 *               to the step (a cm goal steps by 0.5 and keeps a typed 82.3),
 *               and the nudges' names keep the step's places
 *   label       the field's name ("Goal in km"); unit: printed after the figure
 *   lessLabel / moreLabel   default "1 km less", "1 km more"
 *   format(v)   how the figure reads (default: the step's decimals); grouped
 *               ("1,250") it is shown so until the field has focus, and typed
 *               over as a plain figure (utils/scale.js#typedNumber)
 *   surface     "sunken" (default: white nudges with a field outline, inside
 *               a sunken card such as a chosen ChoiceCard) | "page" (--fill
 *               nudges)
 */
const Stepper = forwardRef(function Stepper(
  { value = 0, onChange, step = 1, decimals: decimalsProp, min = 0, max, unit, label, lessLabel, moreLabel, format, surface = 'sunken', className },
  ref,
) {
  const [draft, setDraft] = useState(null)
  const [focused, setFocused] = useState(null)
  const stepDecimals = decimalsOf(step)
  const decimals = decimalsProp ?? stepDecimals
  const fmt = format || ((v) => formatFixed(v ?? 0, decimals))
  // The nudges name the step at its own places ("0.1 km less").
  const stepText = decimals === stepDecimals ? fmt(step) : formatFixed(step, stepDecimals)
  const current = Number.isFinite(value) ? value : 0
  const unitText = unit ? ` ${unit}` : ''
  // Given `decimals` (a measured figure's places), a value is never snapped
  // to the step: a cm goal steps by 0.5 and keeps a typed 82.3.
  const onGrid = decimalsProp == null
  const clamp = (v) => {
    const q = onGrid ? step : 10 ** -decimals
    let x = Math.round(Number((v / q).toFixed(6))) * q
    x = Number(x.toFixed(decimals))
    if (min != null) x = Math.max(min, x)
    if (max != null) x = Math.min(max, x)
    return x
  }
  const set = (v) => {
    const x = clamp(v)
    if (x !== current) onChange?.(x)
  }
  // What is typed over is a plain figure, at the places it reads at (a
  // `format` without `decimals` prints up to three), and read back at those.
  const plain = format ? plainFigure(current, decimalsProp ?? 3) : current.toFixed(decimals)
  const places = Math.max(decimals, decimalsOf(plain))
  const commit = () => {
    if (draft == null) return
    const n = typedNumber(draft, { locale: viewerLocale(), places })
    if (draft.trim() !== '' && Number.isFinite(n)) set(n)
    setDraft(null)
  }
  const atMin = min != null && current <= min
  const atMax = max != null && current >= max
  const text = draft ?? (focused ? plain : fmt(current))
  useLayoutEffect(() => {
    focused?.select()
  }, [focused])

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface}>
      <button
        type="button"
        className={s.nudge}
        aria-label={lessLabel ?? `${stepText}${unitText} less`}
        aria-disabled={atMin || undefined}
        onClick={() => !atMin && set(current - step)}
      >
        <Icons.minus size={18} />
      </button>
      <label className={s.value}>
        <input
          ref={ref}
          className={s.field}
          type="text"
          inputMode={places ? 'decimal' : 'numeric'}
          autoComplete="off"
          role="spinbutton"
          aria-label={label}
          aria-valuenow={current}
          aria-valuemin={min ?? undefined}
          aria-valuemax={max ?? undefined}
          aria-valuetext={`${fmt(current)}${unitText}`}
          value={text}
          style={{ width: `${Math.max(1, text.length) + 0.6}ch` }}
          onFocus={(e) => setFocused(e.target)}
          onChange={(e) => setDraft(typedDigits(e.target.value, { locale: viewerLocale(), places }))}
          onBlur={() => {
            commit()
            setFocused(null)
          }}
          onKeyDown={(e) => {
            const keys = { ArrowUp: step, ArrowDown: -step, PageUp: step * 10, PageDown: -step * 10 }
            if (e.key in keys) {
              e.preventDefault()
              setDraft(null)
              set(current + keys[e.key])
            } else if (e.key === 'Home' && min != null) {
              e.preventDefault()
              setDraft(null)
              set(min)
            } else if (e.key === 'End' && max != null) {
              e.preventDefault()
              setDraft(null)
              set(max)
            } else if (e.key === 'Enter') {
              e.preventDefault()
              commit()
            } else if (e.key === 'Escape' && draft != null) {
              e.preventDefault()
              e.stopPropagation()
              setDraft(null)
            }
          }}
        />
        {unit && (
          <span className={s.unit} aria-hidden="true">
            {unit}
          </span>
        )}
      </label>
      <button
        type="button"
        className={s.nudge}
        aria-label={moreLabel ?? `${stepText}${unitText} more`}
        aria-disabled={atMax || undefined}
        onClick={() => !atMax && set(current + step)}
      >
        <Icons.plus size={18} />
      </button>
    </div>
  )
})

export default Stepper

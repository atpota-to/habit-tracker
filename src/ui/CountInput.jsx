import { forwardRef, useState } from 'react'
import { PickGroup } from './Pick.jsx'
import { Icons } from './icons.jsx'
import { labelAttr } from './labels.js'
import { typedDigits, typedNumber } from '../utils/scale.js'
import { formatFixed, viewerLocale } from '../utils/format.js'
import s from './CountInput.module.css'

const decimalsOf = (step) => {
  const t = String(step)
  if (t.includes('e-')) return Number(t.split('e-')[1])
  return (t.split('.')[1] || '').length
}

/**
 * CountInput: a count card's input (spec 10.3; not drawn): the number with
 * minus and plus (each at least 44px), optional quick picks, and an optional
 * Log button.
 *
 * The number is a text field with role="spinbutton": type a count, or use
 * the arrow keys, Page Up and Page Down. The minus and plus buttons change it
 * by `step`. At min or max a nudge keeps focus and says aria-disabled (the
 * native disabled state would drop focus to <body>). The ref is the field.
 *
 * Props
 *   value, onChange(number)    a whole number by default; a decimal `step`
 *                 (0.5) allows decimals and the field takes them
 *   min (0), max, step (1)
 *   unit          "glasses" (shown under the number); label: the field's
 *                 name ("Glasses of water today")
 *   target        "of 8": a goal printed after the unit ("glasses of 8")
 *   picks         [{ value, label, sub? }] (PickGroup)
 *   onLog / logLabel   default "Log 6 glasses"; omit onLog when a tap on
 *                 plus is the log
 *   lessLabel / moreLabel  ("One less", "One more")
 *   surface       "card" or "page"; color: a label id on a page
 *
 * For a compact amount inside a form (D9's "− 20 km +") use Stepper.
 */
const CountInput = forwardRef(function CountInput(
  {
    value = 0,
    onChange,
    min = 0,
    max,
    step = 1,
    unit,
    target,
    label,
    picks = [],
    picksLabel = 'Quick picks',
    onLog,
    logLabel,
    lessLabel = 'One less',
    moreLabel = 'One more',
    surface = 'card',
    color,
    className,
  },
  ref,
) {
  const [draft, setDraft] = useState(null)
  const decimals = decimalsOf(step)
  const clamp = (v) => {
    let x = Math.round(Number((v / step).toFixed(6))) * step
    x = Number(x.toFixed(decimals))
    if (min != null) x = Math.max(min, x)
    if (max != null) x = Math.min(max, x)
    return x
  }
  const set = (v) => {
    const x = clamp(v)
    if (x !== value) onChange?.(x)
  }
  const commitDraft = () => {
    if (draft == null) return
    const n = typedNumber(draft, { locale: viewerLocale(), places: decimals })
    if (draft.trim() !== '' && Number.isFinite(n)) set(n)
    setDraft(null)
  }
  const unitLine = [unit, target].filter(Boolean).join(' ')
  const shown = formatFixed(value, decimals || 6, { trim: !decimals })
  const atMin = min != null && value <= min
  const atMax = max != null && value >= max

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface} data-label={labelAttr(color, 'CountInput')}>
      <div className={s.dial}>
        <button type="button" className={s.nudge} aria-label={lessLabel} aria-disabled={atMin || undefined} onClick={() => !atMin && set(value - step)}>
          <Icons.minus size={22} />
        </button>
        <label className={s.value}>
          <input
            ref={ref}
            className={s.field}
            type="text"
            inputMode={decimals ? 'decimal' : 'numeric'}
            autoComplete="off"
            role="spinbutton"
            aria-label={label}
            aria-valuenow={value}
            aria-valuemin={min ?? undefined}
            aria-valuemax={max ?? undefined}
            aria-valuetext={unit ? `${shown} ${unit}` : undefined}
            value={draft ?? shown}
            onFocus={(e) => e.target.select()}
            onChange={(e) => setDraft(typedDigits(e.target.value, { locale: viewerLocale(), places: decimals }))}
            onBlur={commitDraft}
            onKeyDown={(e) => {
              const keys = { ArrowUp: step, ArrowDown: -step, PageUp: step * 10, PageDown: -step * 10 }
              if (e.key in keys) {
                e.preventDefault()
                setDraft(null)
                set(value + keys[e.key])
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
                commitDraft()
              } else if (e.key === 'Escape' && draft != null) {
                e.preventDefault()
                e.stopPropagation()
                setDraft(null)
              }
            }}
          />
          {unitLine && (
            <span className={s.unit} aria-hidden="true">
              {unitLine}
            </span>
          )}
        </label>
        <button type="button" className={s.nudge} aria-label={moreLabel} aria-disabled={atMax || undefined} onClick={() => !atMax && set(value + step)}>
          <Icons.plus size={22} />
        </button>
      </div>

      {picks.length > 0 && (
        <PickGroup
          label={picksLabel}
          value={picks.some((p) => p.value === value) ? value : undefined}
          onChange={(v) => set(v)}
          options={picks}
          onCard={surface === 'card'}
          columns={picks.length}
        />
      )}

      {onLog && (
        <button type="button" className={s.log} onClick={() => onLog(value)}>
          {logLabel ?? `Log ${shown}${unit ? ` ${unit}` : ''}`}
        </button>
      )}
    </div>
  )
})

export default CountInput

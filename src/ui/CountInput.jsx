import { useState } from 'react'
import { PickGroup } from './Pick.jsx'
import s from './CountInput.module.css'

function Minus() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M5 12h14" />
    </svg>
  )
}

function Plus() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M12 5v14M5 12h14" />
    </svg>
  )
}

/**
 * CountInput: a count card's input (spec 10.3; not drawn): the number with
 * minus and plus (each at least 44px), optional quick picks, and an optional
 * Log button.
 *
 * The number is a text field with role="spinbutton" (inputMode="numeric"):
 * type a count, or use the arrow keys, Page Up and Page Down. The minus and
 * plus buttons change it by `step`.
 *
 * Props
 *   value, onChange(number)    a whole number by default
 *   min (0), max, step (1)
 *   unit          "glasses" (shown under the number); label: the field's
 *                 name ("Glasses of water today")
 *   target        "of 8": a goal printed after the unit ("glasses of 8")
 *   picks         [{ value, label, sub? }] (PickGroup)
 *   onLog / logLabel   default "Log 6 glasses"; omit onLog when a tap on
 *                 plus is the log
 *   lessLabel / moreLabel  ("One less", "One more")
 *   surface       "card" or "page"
 */
export default function CountInput({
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
  className,
}) {
  const [draft, setDraft] = useState(null)
  const clamp = (v) => {
    let x = Math.round(v)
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
    const n = Number(draft.trim())
    if (draft.trim() !== '' && Number.isFinite(n)) set(n)
    setDraft(null)
  }
  const unitLine = [unit, target].filter(Boolean).join(' ')

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface}>
      <div className={s.dial}>
        <button type="button" className={s.nudge} aria-label={lessLabel} onClick={() => set(value - step)} disabled={min != null && value <= min}>
          <Minus />
        </button>
        <label className={s.value}>
          <input
            className={s.field}
            type="text"
            inputMode="numeric"
            autoComplete="off"
            role="spinbutton"
            aria-label={label}
            aria-valuenow={value}
            aria-valuemin={min ?? undefined}
            aria-valuemax={max ?? undefined}
            aria-valuetext={unit ? `${value} ${unit}` : undefined}
            value={draft ?? String(value)}
            onFocus={(e) => e.target.select()}
            onChange={(e) => setDraft(e.target.value.replace(/[^0-9]/g, ''))}
            onBlur={commitDraft}
            onKeyDown={(e) => {
              const keys = { ArrowUp: step, ArrowDown: -step, PageUp: step * 10, PageDown: -step * 10 }
              if (e.key in keys) {
                e.preventDefault()
                setDraft(null)
                set(value + keys[e.key])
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
        <button type="button" className={s.nudge} aria-label={moreLabel} onClick={() => set(value + step)} disabled={max != null && value >= max}>
          <Plus />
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
          {logLabel ?? `Log ${value}${unit ? ` ${unit}` : ''}`}
        </button>
      )}
    </div>
  )
}

import { forwardRef, useEffect, useId, useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { PickGroup } from './Pick.jsx'
import { Icons } from './icons.jsx'
import { labelAttr } from './labels.js'
import s from './AmountInput.module.css'

const decimalsOf = (step) => {
  const t = String(step)
  if (t.includes('e-')) return Number(t.split('e-')[1])
  return (t.split('.')[1] || '').length
}

/**
 * AmountInput: one big value you drag sideways or type, with nudges, quick
 * picks (one of which can reach the goal) and a primary "Log 5.9 km"
 * (spec 5, D2b on a card, D4b on a page).
 *
 * Two controls, one value:
 * - the big number is a role="slider" (aria-valuenow, aria-valuetext
 *   "5.9 km"): drag it left or right, or use the arrow keys (one step),
 *   Page Up and Page Down (ten steps), Home and End;
 * - tapping it, pressing Enter on it or typing a digit swaps in a real
 *   <input type="text" inputMode="decimal"> to type the value. A tap or
 *   Enter selects the current value (typing replaces it); a digit starts the
 *   new value with that digit, caret after it. Enter or leaving the field
 *   keeps it; Esc puts the old value back.
 *
 * The nudges never take the native disabled state at a limit (focus would
 * fall to <body>): they keep focus, say aria-disabled and ignore presses.
 * The ref reaches the slider, or the field while it is open.
 *
 * Props
 *   value, onChange(number)   a plain number (the caller scales it)
 *   step              from the tracker's scale (0.1 for one decimal); also
 *                     the nudge and drag step. min (0) and max clamp.
 *   unit              "km"; label: the slider's and field's name
 *                     ("Distance in km")
 *   picks             [{ value, label, sub? }] for PickGroup ("5.9 km",
 *                     sub "reaches 20"); picksLabel names the group
 *   onLog / logLabel  the primary; default "Log 5.9 km". showLog={false}
 *                     leaves it to a sheet's foot (D4b).
 *   hint / hintId     describes the slider ("Drag the number, or tap it to
 *                     type"); pass hintId to point at a hint drawn elsewhere
 *   lessLabel / moreLabel     the nudges' names (default "0.1 km less")
 *   surface           "card" (on a check-in card) or "page"
 *   color             a label id for the picks and the Log button on a page
 *                     (on a card they take the card's colour)
 *   format(v)         how the number reads (default: the step's decimals)
 *   dragPx            pixels of drag per step (default 8)
 */
const AmountInput = forwardRef(function AmountInput({
  value,
  onChange,
  step = 1,
  min = 0,
  max,
  unit,
  label,
  picks = [],
  picksLabel = 'Quick picks',
  onLog,
  logLabel,
  showLog = true,
  hint,
  hintId,
  lessLabel,
  moreLabel,
  surface = 'card',
  color,
  format,
  dragPx = 8,
  className,
}, ref) {
  const decimals = decimalsOf(step)
  const fmt = format || ((v) => Number(v ?? 0).toFixed(decimals))
  const current = Number.isFinite(value) ? value : 0
  const unitText = unit ? ` ${unit}` : ''
  const clamp = (v) => {
    // Round to the step without float drift (7.35 / 0.1 is 73.4999...).
    let x = Math.round(Number((v / step).toFixed(6))) * step
    x = Number(x.toFixed(decimals))
    if (min != null) x = Math.max(min, x)
    if (max != null) x = Math.min(max, x)
    return x
  }
  const set = (v) => {
    const x = clamp(v)
    if (x !== current) onChange?.(x)
  }

  const slider = useRef(null)
  const field = useRef(null)
  const drag = useRef(null)
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState('')
  // A digit seeds the field: the caret goes after it. A tap or Enter opens
  // it on the current value, selected, so typing replaces it.
  const seeded = useRef(false)
  const ownHint = useId()
  const describedBy = hintId || (hint ? `${ownHint}-hint` : undefined)
  const setRef = (el) => {
    if (typeof ref === 'function') ref(el)
    else if (ref) ref.current = el
  }

  const placeCaret = (el) => {
    if (!el) return
    if (seeded.current) {
      const end = el.value.length
      el.setSelectionRange(end, end)
    } else el.select()
  }

  useEffect(() => {
    if (editing && field.current) {
      field.current.focus()
      placeCaret(field.current)
    }
  }, [editing])

  const startEdit = (seed) => {
    seeded.current = seed != null
    setDraft(seed ?? fmt(current))
    setEditing(true)
  }

  const finishEdit = (keep, refocus) => {
    if (keep) {
      const n = Number(String(draft).replace(',', '.').trim())
      if (draft !== '' && Number.isFinite(n)) set(n)
    }
    setEditing(false)
    if (refocus) requestAnimationFrame(() => slider.current?.focus())
  }

  const onPointerDown = (e) => {
    if (e.button !== 0) return
    drag.current = { x: e.clientX, from: current, moved: false, id: e.pointerId }
    e.currentTarget.setPointerCapture?.(e.pointerId)
  }
  const onPointerMove = (e) => {
    const d = drag.current
    if (!d || d.id !== e.pointerId) return
    const dx = e.clientX - d.x
    if (!d.moved && Math.abs(dx) < 4) return
    d.moved = true
    set(d.from + Math.round(dx / dragPx) * step)
  }
  const onPointerUp = (e) => {
    const d = drag.current
    drag.current = null
    if (!d || d.id !== e.pointerId) return
    if (d.moved) return
    // Focus the field inside the tap itself, so a phone opens its keyboard.
    flushSync(() => startEdit())
    field.current?.focus()
    placeCaret(field.current)
  }

  const onKeyDown = (e) => {
    if (e.altKey || e.ctrlKey || e.metaKey) return
    const keys = {
      ArrowRight: step,
      ArrowUp: step,
      ArrowLeft: -step,
      ArrowDown: -step,
      PageUp: step * 10,
      PageDown: -step * 10,
    }
    if (e.key in keys) {
      e.preventDefault()
      set(current + keys[e.key])
    } else if (e.key === 'Home' && min != null) {
      e.preventDefault()
      set(min)
    } else if (e.key === 'End' && max != null) {
      e.preventDefault()
      set(max)
    } else if (e.key === 'Enter' || e.key === ' ') {
      e.preventDefault()
      startEdit()
    } else if (/^[0-9.,]$/.test(e.key)) {
      e.preventDefault()
      startEdit(e.key)
    }
  }

  const less = lessLabel ?? `${fmt(step)}${unitText} less`
  const more = moreLabel ?? `${fmt(step)}${unitText} more`
  const atMin = min != null && current <= min
  const atMax = max != null && current >= max

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface} data-label={labelAttr(color, 'AmountInput')}>
      <div className={s.dial}>
        <button type="button" className={s.nudge} aria-label={less} aria-disabled={atMin || undefined} onClick={() => !atMin && set(current - step)}>
          <Icons.minus size={22} />
        </button>
        <div className={s.value}>
          {editing ? (
            <input
              ref={(el) => {
                field.current = el
                setRef(el)
              }}
              className={s.field}
              type="text"
              inputMode="decimal"
              autoComplete="off"
              enterKeyHint="done"
              // It only opens on a tap, Enter or a digit, so a touch device
              // keeps its focus (utils/mobileAutofocus.js).
              data-tap-focus=""
              aria-label={label}
              value={draft}
              onChange={(e) => setDraft(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault()
                  finishEdit(true, true)
                } else if (e.key === 'Escape') {
                  e.preventDefault()
                  e.stopPropagation()
                  finishEdit(false, true)
                }
              }}
              onBlur={() => finishEdit(true, false)}
            />
          ) : (
            <div
              ref={(el) => {
                slider.current = el
                setRef(el)
              }}
              className={s.number}
              role="slider"
              tabIndex={0}
              aria-label={label}
              aria-describedby={describedBy}
              aria-valuemin={min ?? undefined}
              aria-valuemax={max ?? undefined}
              aria-valuenow={current}
              aria-valuetext={`${fmt(current)}${unitText}`}
              onPointerDown={onPointerDown}
              onPointerMove={onPointerMove}
              onPointerUp={onPointerUp}
              onPointerCancel={() => {
                drag.current = null
              }}
              onKeyDown={onKeyDown}
            >
              {fmt(current)}
            </div>
          )}
          {unit && (
            <span className={s.unit} aria-hidden="true">
              {unit}
            </span>
          )}
        </div>
        <button type="button" className={s.nudge} aria-label={more} aria-disabled={atMax || undefined} onClick={() => !atMax && set(current + step)}>
          <Icons.plus size={22} />
        </button>
      </div>

      {hint && !hintId && (
        <p id={describedBy} className={s.hint}>
          {hint}
        </p>
      )}

      {picks.length > 0 && (
        <PickGroup
          label={picksLabel}
          value={picks.some((p) => p.value === current) ? current : undefined}
          onChange={(v) => set(v)}
          options={picks}
          onCard={surface === 'card'}
          columns={picks.length}
        />
      )}

      {showLog && onLog && (
        <button type="button" className={s.log} onClick={() => onLog(current)}>
          {logLabel ?? `Log ${fmt(current)}${unitText}`}
        </button>
      )}
    </div>
  )
})

export default AmountInput

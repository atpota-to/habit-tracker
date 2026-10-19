import { useEffect, useId, useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { PickGroup } from './Pick.jsx'
import s from './AmountInput.module.css'

const decimalsOf = (step) => {
  const t = String(step)
  if (t.includes('e-')) return Number(t.split('e-')[1])
  return (t.split('.')[1] || '').length
}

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
 * AmountInput: one big value you drag sideways or type, with nudges, quick
 * picks (one of which can reach the goal) and a primary "Log 5.9 km"
 * (spec 5, D2b on a card, D4b on a page).
 *
 * Two controls, one value:
 * - the big number is a role="slider" (aria-valuenow, aria-valuetext
 *   "5.9 km"): drag it left or right, or use the arrow keys (one step),
 *   Page Up and Page Down (ten steps), Home and End;
 * - tapping it, pressing Enter on it or typing a digit swaps in a real
 *   <input type="text" inputMode="decimal"> to type the value. Enter or
 *   leaving the field keeps it; Esc puts the old value back.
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
 *   format(v)         how the number reads (default: the step's decimals)
 *   dragPx            pixels of drag per step (default 8)
 */
export default function AmountInput({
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
  format,
  dragPx = 8,
  className,
}) {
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
  const ownHint = useId()
  const describedBy = hintId || (hint ? `${ownHint}-hint` : undefined)

  useEffect(() => {
    if (editing && field.current) {
      field.current.focus()
      field.current.select()
    }
  }, [editing])

  const startEdit = (seed) => {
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
    field.current?.select()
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

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface}>
      <div className={s.dial}>
        <button type="button" className={s.nudge} aria-label={less} onClick={() => set(current - step)} disabled={min != null && current <= min}>
          <Minus />
        </button>
        <div className={s.value}>
          {editing ? (
            <input
              ref={field}
              className={s.field}
              type="text"
              inputMode="decimal"
              autoComplete="off"
              enterKeyHint="done"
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
              ref={slider}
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
        <button type="button" className={s.nudge} aria-label={more} onClick={() => set(current + step)} disabled={max != null && current >= max}>
          <Plus />
        </button>
      </div>

      {hint && !hintId && (
        <p id={describedBy} className={s.hint}>
          {hint}
        </p>
      )}

      {picks.length > 0 && (
        <PickGroup
          className={s.picks}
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
}

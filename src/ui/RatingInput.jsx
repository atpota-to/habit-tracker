import { forwardRef, useRef, useState } from 'react'
import s from './RatingInput.module.css'

export const DEFAULT_RATING = [
  { value: 1, label: 'Awful' },
  { value: 2, label: 'Low' },
  { value: 3, label: 'Okay' },
  { value: 4, label: 'Good' },
  { value: 5, label: 'Great' },
]

/**
 * RatingInput: five answers in a row, 1 to 5 left to right, each with its
 * word (spec 5, D2, DD2). Tapping one logs it (`onChange`) and the screen
 * moves on.
 *
 * Semantics: a radiogroup of role="radio" buttons with one tab stop.
 * aria-checked (and the white marker) is only ever the logged answer, so a
 * reader never hears "checked" for something that was not recorded. Arrow
 * keys (and Home, End) move focus and the tab stop without logging; the
 * answer under focus shows the focus ring and a light wash (data-cursor).
 * Space, Enter, a click or a digit key logs (a digit while focus is in the
 * group; the check-in's key layer handles digits elsewhere and can turn
 * them off). The ref reaches the radio that holds the tab stop.
 *
 * Props
 *   options       [{ value, label, key? }] (default Awful, Low, Okay, Good,
 *                 Great); `key` is the digit that answers it (its value)
 *   value         the logged answer, if any
 *   onChange(v)   called when an answer is logged
 *   labelledBy / describedBy   the card's question and hint ids
 *   label         an aria-label when there is no question to point at
 *   surface       "card" (on a check-in card, the default) or "page"
 *   layout        "phone" or "desktop"
 *   digitKeys     answer with the number keys (default true)
 */
const RatingInput = forwardRef(function RatingInput({
  options = DEFAULT_RATING,
  value = null,
  onChange,
  labelledBy,
  describedBy,
  label,
  surface = 'card',
  layout = 'phone',
  digitKeys = true,
  className,
}, ref) {
  const refs = useRef([])
  const committed = options.findIndex((o) => o.value === value)
  const [cursor, setCursor] = useState(null)
  const active = cursor ?? committed
  const tabStop = active >= 0 ? active : 0
  const setRef = (el) => {
    if (typeof ref === 'function') ref(el)
    else if (ref) ref.current = el
  }

  const move = (to) => {
    const i = (to + options.length) % options.length
    setCursor(i)
    refs.current[i]?.focus()
  }

  const commit = (i) => {
    setCursor(null)
    onChange?.(options[i].value)
  }

  const onKeyDown = (e) => {
    if (e.altKey || e.ctrlKey || e.metaKey) return
    const i = refs.current.indexOf(document.activeElement)
    const from = i >= 0 ? i : tabStop
    switch (e.key) {
      case 'ArrowRight':
      case 'ArrowDown':
        e.preventDefault()
        move(from + 1)
        return
      case 'ArrowLeft':
      case 'ArrowUp':
        e.preventDefault()
        move(from - 1)
        return
      case 'Home':
        e.preventDefault()
        move(0)
        return
      case 'End':
        e.preventDefault()
        move(options.length - 1)
        return
      default:
        if (digitKeys) {
          const hit = options.findIndex((o) => String(o.key ?? o.value) === e.key)
          if (hit >= 0) {
            e.preventDefault()
            e.stopPropagation()
            refs.current[hit]?.focus()
            commit(hit)
          }
        }
    }
  }

  return (
    <div
      role="radiogroup"
      aria-labelledby={labelledBy}
      aria-describedby={describedBy}
      aria-label={labelledBy ? undefined : label}
      className={[s.group, className].filter(Boolean).join(' ')}
      data-surface-tone={surface}
      data-size={layout}
      style={{ '--count': options.length }}
      onKeyDown={onKeyDown}
    >
      {options.map((o, i) => (
        <button
          key={String(o.value)}
          ref={(el) => {
            refs.current[i] = el
            if (i === tabStop) setRef(el)
          }}
          type="button"
          role="radio"
          aria-checked={i === committed}
          data-cursor={cursor === i && i !== committed ? '' : undefined}
          tabIndex={i === tabStop ? 0 : -1}
          className={s.option}
          onClick={() => commit(i)}
          onBlur={(e) => {
            if (!e.currentTarget.parentElement?.contains(e.relatedTarget)) setCursor(null)
          }}
        >
          <span className={s.num} aria-hidden="true">
            {o.value}
          </span>
          <span className={s.word}>
            <span className="sr">{o.value}, </span>
            {o.label}
          </span>
        </button>
      ))}
    </div>
  )
})

export default RatingInput

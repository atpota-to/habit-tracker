import { useRef, useState } from 'react'
import { cx } from './cx.js'
import { TextInput } from './Field.jsx'

/**
 * AddRow — the last row of an editable run: `+ Add a category`.
 *
 *   <AddRow label="+ Add a category" placeholder="Deep work" onAdd={add} maxLength={40} />
 *
 * Idle, it is a pressable row reading the verb (docs/multitrack.md §C.4:
 * the row IS the control, and it stands at the touch floor). Pressed, it
 * turns into the field itself, focused, with `Add` as the word at its
 * right: Enter (or the word) commits and keeps the field open for the next
 * one; Escape, or leaving it empty, closes it back into the row. No
 * placeholder pretending to be a label, no button beside an idle field. The
 * field keeps the focus the press gave it on a phone too (`data-tap-focus`
 * opts it out of utils/mobileAutofocus.js, whose job is fields nobody
 * asked for).
 *
 * `onAdd(text)` gets the trimmed text; return false to refuse it (a
 * duplicate, say) and the text stays for correcting.
 *
 * @param {string}   label        the row's verb, `+ Add a …`
 * @param {Function} onAdd        (text) → boolean|void
 * @param {string}   [placeholder]  an example, shown only while typing
 * @param {string}   [inputLabel]   the field's accessible name (defaults to the verb)
 * @param {number}   [maxLength]
 * @param {boolean}  [disabled]     the run is full; the row says so
 * @param {string}   [full]         the words the row shows when disabled
 */
export default function AddRow({
  label,
  onAdd,
  placeholder,
  inputLabel,
  maxLength,
  disabled = false,
  full = 'No room for another',
  className,
}) {
  const [open, setOpen] = useState(false)
  const [text, setText] = useState('')
  const ref = useRef(null)

  const commit = () => {
    const t = text.trim()
    if (!t) {
      setOpen(false)
      return
    }
    const ok = onAdd?.(t)
    if (ok === false) return
    setText('')
    ref.current?.focus()
  }

  if (disabled) {
    return (
      <div className={cx('mt-row mt-addrow', className)} aria-disabled="true">
        <span className="mt-dim">{full}</span>
      </div>
    )
  }

  if (!open) {
    return (
      <button type="button" className={cx('mt-row mt-row--press mt-addrow', className)} onClick={() => setOpen(true)}>
        {label}
      </button>
    )
  }

  return (
    <div className={cx('mt-row mt-addrow mt-addrow--open', className)}>
      <TextInput
        ref={ref}
        value={text}
        onChange={setText}
        onKeyDown={(e) => {
          if (e.key === 'Enter') {
            e.preventDefault()
            commit()
          } else if (e.key === 'Escape') {
            e.preventDefault()
            setText('')
            setOpen(false)
          }
        }}
        onBlur={() => {
          if (!text.trim()) setOpen(false)
        }}
        label={inputLabel || label.replace(/^\+\s*/, '')}
        placeholder={placeholder}
        maxLength={maxLength}
        autoFocus
        data-tap-focus="true"
      />
      <button type="button" className="mt-word mt-addrow-go" onClick={commit} disabled={!text.trim()}>
        Add
      </button>
    </div>
  )
}

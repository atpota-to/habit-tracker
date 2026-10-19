// TextArea: a Field for more than a line (a note, a bio, a journal entry).
// Spec 5, Fields; D4b's note grown up, spec 10.3 (the note card).
//
//   <TextArea label="Note" placeholder="How did it go?" rows={3} value={v} onChange={...} />
//
// Props: label, note, hideLabel, hint, error (as Field), rows (default 3),
// maxLength (the count, "40 characters left", appears in the last 20% and is
// announced politely there; showCount keeps it visible all the time), active.
// The count works controlled (value) or not (defaultValue). Everything else
// goes to the <textarea>; the ref is the <textarea>.
//
// Also exports CharCount, the one character counter (NoteInput uses it too).
import { forwardRef, useState } from 'react'
import { FieldLabel, FieldMessages, useFieldIds } from './Field.jsx'
import f from './Field.module.css'
import s from './TextArea.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

/** Whether the count shows: always with `always`, else in the last 20%. */
export function countShows(length, max, always = false) {
  if (!max) return false
  return always || max - length <= Math.ceil(max * 0.2)
}

/**
 * CharCount: "40 characters left" under a text field. Rendered only when it
 * shows (countShows); polite in the last 20%, quiet before that. Give the
 * field aria-describedby={id} while it shows.
 */
export function CharCount({ id, length = 0, max, always = false, className }) {
  if (!countShows(length, max, always)) return null
  const left = Math.max(0, max - length)
  const near = countShows(length, max, false)
  return (
    <span id={id} className={className ?? s.count} aria-live={near ? 'polite' : 'off'}>
      {left === 1 ? '1 character left' : `${left} characters left`}
    </span>
  )
}

const TextArea = forwardRef(function TextArea(
  {
    label,
    note,
    hideLabel = false,
    hint,
    error,
    rows = 3,
    maxLength,
    showCount = false,
    active = false,
    id,
    className,
    disabled,
    readOnly,
    value,
    defaultValue,
    onChange,
    'aria-describedby': describedBy,
    ...input
  },
  ref,
) {
  const { inputId, hintId, errorId } = useFieldIds({ id, hint, error })
  const controlled = value !== undefined
  const [typed, setTyped] = useState(() => String(defaultValue ?? '').length)
  const length = controlled ? String(value ?? '').length : typed
  const countId = countShows(length, maxLength, showCount) ? `${inputId}-count` : undefined
  const describe = [describedBy, errorId, hintId, countId].filter(Boolean).join(' ') || undefined

  return (
    <div className={cx(f.field, className)}>
      {label && (
        <FieldLabel htmlFor={inputId} note={note} className={hideLabel ? 'sr' : undefined}>
          {label}
        </FieldLabel>
      )}
      <div className={cx(f.box, s.areaBox, active && f.active, error && f.invalid, disabled && f.disabled, readOnly && f.readOnly)}>
        <textarea
          ref={ref}
          id={inputId}
          rows={rows}
          className={s.area}
          maxLength={maxLength}
          disabled={disabled}
          readOnly={readOnly}
          value={value}
          defaultValue={defaultValue}
          aria-invalid={error ? true : undefined}
          aria-describedby={describe}
          {...input}
          onChange={(e) => {
            if (!controlled) setTyped(e.target.value.length)
            onChange?.(e)
          }}
        />
      </div>
      <FieldMessages hint={hint} hintId={hintId} error={error} errorId={errorId} />
      <CharCount id={countId} length={length} max={maxLength} always={showCount} />
    </div>
  )
})

export default TextArea

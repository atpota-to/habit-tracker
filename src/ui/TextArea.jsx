// TextArea: a Field for more than a line (a note, a bio, a journal entry).
// Spec 5, Fields; D4b's note grown up, spec 10.3 (the note card).
//
//   <TextArea label="Note" placeholder="How did it go?" rows={3} value={v} onChange={...} />
//
// Props: label, note, hideLabel, hint, error (as Field), rows (default 3),
// maxLength with showCount (prints "12 of 300" under it, announced politely
// only in the last tenth), active. Everything else goes to the <textarea>.
import { forwardRef } from 'react'
import { FieldLabel, FieldMessages, useFieldIds } from './Field.jsx'
import f from './Field.module.css'
import s from './TextArea.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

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
    'aria-describedby': describedBy,
    ...input
  },
  ref,
) {
  const { inputId, hintId, errorId } = useFieldIds({ id, hint, error })
  const countId = showCount && maxLength ? `${inputId}-count` : undefined
  const describe = [describedBy, errorId, hintId, countId].filter(Boolean).join(' ') || undefined
  const length = typeof value === 'string' ? value.length : 0
  const near = maxLength ? length >= maxLength * 0.9 : false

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
          aria-invalid={error ? true : undefined}
          aria-describedby={describe}
          {...input}
        />
      </div>
      <FieldMessages hint={hint} hintId={hintId} error={error} errorId={errorId} />
      {countId && (
        <span id={countId} className={s.count} aria-live={near ? 'polite' : 'off'}>
          {length} of {maxLength}
        </span>
      )}
    </div>
  )
})

export default TextArea

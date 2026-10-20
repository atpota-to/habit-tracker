import { forwardRef, useId } from 'react'
import { CharCount, countShows } from './TextArea.jsx'
import s from './NoteInput.module.css'

/**
 * NoteInput: a note card's input (spec 10.3; not drawn): a text area with
 * Log under it. Also the "Add a note" field after an answer.
 *
 * Props
 *   value, onChange(string)
 *   onLog(value) / logLabel ("Log"); Log is aria-disabled (it keeps focus
 *                 and ignores presses) while the note is empty, unless
 *                 `allowEmpty`
 *   label         the field's name; shown above it unless `hideLabel`
 *                 (on a card the question is the label: pass labelledBy)
 *   labelledBy    an id naming the field (the card's question)
 *   placeholder   ("What happened in the garden?")
 *   rows          visible lines (4)
 *   maxLength     optional; "40 characters left" in the last 20%
 *                 (TextArea's CharCount, the one counter)
 *   surface       "card" (default) or "page"
 *   id            the textarea's id (default generated); autoFocus
 *   describedBy   an id describing the field (the card's hint)
 *
 * Cmd or Ctrl + Enter logs; plain Enter adds a line. The ref is the
 * <textarea>, so a screen can focus it after "Add a note" or when a sheet
 * opens (Sheet's initialFocus).
 */
const NoteInput = forwardRef(function NoteInput({
  value = '',
  onChange,
  onLog,
  logLabel = 'Log',
  allowEmpty = false,
  label,
  hideLabel = false,
  labelledBy,
  placeholder,
  rows = 4,
  maxLength,
  surface = 'card',
  id: idProp,
  autoFocus,
  describedBy,
  className,
}, ref) {
  const uid = useId()
  const fieldId = idProp || `${uid}-f`
  const empty = !String(value).trim()
  const length = String(value).length
  const leftId = countShows(length, maxLength) ? `${fieldId}-left` : undefined

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface}>
      {label && !labelledBy && (
        <label htmlFor={fieldId} className={hideLabel ? 'sr' : s.label}>
          {label}
        </label>
      )}
      <textarea
        ref={ref}
        id={fieldId}
        autoFocus={autoFocus}
        className={s.field}
        rows={rows}
        value={value}
        placeholder={placeholder}
        maxLength={maxLength}
        aria-labelledby={labelledBy}
        aria-describedby={[describedBy, leftId].filter(Boolean).join(' ') || undefined}
        onChange={(e) => onChange?.(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Enter' && (e.metaKey || e.ctrlKey) && onLog && (allowEmpty || !empty)) {
            e.preventDefault()
            onLog(value)
          }
        }}
      />
      <CharCount id={leftId} length={length} max={maxLength} className={s.left} />
      {onLog && (
        <button
          type="button"
          className={s.log}
          aria-disabled={(!allowEmpty && empty) || undefined}
          onClick={() => (allowEmpty || !empty) && onLog(value)}
        >
          {logLabel}
        </button>
      )}
    </div>
  )
})

export default NoteInput

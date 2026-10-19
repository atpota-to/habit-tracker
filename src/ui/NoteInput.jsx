import { useId } from 'react'
import s from './NoteInput.module.css'

/**
 * NoteInput: a note card's input (spec 10.3; not drawn): a text area with
 * Log under it. Also the "Add a note" field after an answer.
 *
 * Props
 *   value, onChange(string)
 *   onLog(value) / logLabel ("Log"); Log is disabled while the note is
 *                 empty unless `allowEmpty`
 *   label         the field's name; shown above it unless `hideLabel`
 *                 (on a card the question is the label: pass labelledBy)
 *   labelledBy    an id naming the field (the card's question)
 *   placeholder   ("What happened in the garden?")
 *   rows          visible lines (4)
 *   maxLength     optional; counts down in the last 20%
 *   surface       "card" (default) or "page"
 *   submitOnEnter Cmd or Ctrl + Enter logs (always on); plain Enter
 *                 adds a line
 */
export default function NoteInput({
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
  className,
}) {
  const id = useId()
  const empty = !String(value).trim()
  const left = maxLength ? maxLength - String(value).length : null
  const showLeft = maxLength && left <= maxLength * 0.2

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface}>
      {label && !labelledBy && (
        <label htmlFor={`${id}-f`} className={hideLabel ? 'sr' : s.label}>
          {label}
        </label>
      )}
      <textarea
        id={`${id}-f`}
        className={s.field}
        rows={rows}
        value={value}
        placeholder={placeholder}
        maxLength={maxLength}
        aria-labelledby={labelledBy}
        aria-describedby={showLeft ? `${id}-left` : undefined}
        onChange={(e) => onChange?.(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Enter' && (e.metaKey || e.ctrlKey) && onLog && (allowEmpty || !empty)) {
            e.preventDefault()
            onLog(value)
          }
        }}
      />
      {showLeft && (
        <span id={`${id}-left`} className={s.left}>
          {left === 1 ? '1 character left' : `${left} characters left`}
        </span>
      )}
      {onLog && (
        <button type="button" className={s.log} onClick={() => onLog(value)} disabled={!allowEmpty && empty}>
          {logLabel}
        </button>
      )}
    </div>
  )
}

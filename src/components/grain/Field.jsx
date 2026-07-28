import { forwardRef, useId } from 'react'
import { cx } from '../../utils/grain.js'

/**
 * Field — a labelled control: caps label, the control, then a hint or an error.
 * Compose it around anything (a Select, a chip strip, a custom picker).
 *
 *   <Field label="Unit" hint="Shown next to every value" htmlFor={id}>
 *     <input id={id} className="g-input" … />
 *   </Field>
 */
export default function Field({ label, hint, error, htmlFor, className, children, ...rest }) {
  return (
    <div className={cx('g-field', className)} {...rest}>
      {label != null && (
        <label className="g-label" htmlFor={htmlFor}>
          {label}
        </label>
      )}
      {children}
      {error != null ? (
        <span className="g-field-err">{error}</span>
      ) : (
        hint != null && <span className="g-field-hint">{hint}</span>
      )}
    </div>
  )
}

/**
 * TextField — Field + a bare-bordered input (or textarea when `multiline`).
 * `onChange` receives THE VALUE, not the event.
 *
 *   <TextField label="Name" value={name} onChange={setName} maxLength={64} />
 *   <TextField label="Note" value={note} onChange={setNote} multiline rows={5} />
 */
export const TextField = forwardRef(function TextField(
  {
    label,
    value = '',
    onChange,
    placeholder,
    type = 'text',
    inputMode,
    multiline = false,
    rows = 4,
    hint,
    error,
    maxLength,
    autoFocus,
    disabled,
    name,
    id,
    className,
    ...rest
  },
  ref,
) {
  const autoId = useId()
  const fieldId = id || autoId
  const handle = (e) => {
    if (onChange) onChange(e.target.value)
  }
  const shared = {
    id: fieldId,
    name,
    value,
    placeholder,
    maxLength,
    autoFocus,
    disabled,
    onChange: handle,
    'aria-invalid': error ? true : undefined,
    ...rest,
  }
  return (
    <Field label={label} hint={hint} error={error} htmlFor={fieldId} className={className}>
      {multiline ? (
        <textarea ref={ref} className={cx('g-textarea', error && 'g-input--err')} rows={rows} {...shared} />
      ) : (
        <input
          ref={ref}
          className={cx('g-input', error && 'g-input--err')}
          type={type}
          inputMode={inputMode}
          {...shared}
        />
      )}
    </Field>
  )
})

import { forwardRef, useId } from 'react'
import { cx } from '../../utils/grain.js'
import Field from './Field.jsx'

/**
 * Select — a native select in Grain clothes (the chevron is drawn by
 * `.g-select-wrap::after`). `onChange` receives the VALUE, not the event.
 * Reach for `OptionList` instead when the options deserve to be rows.
 *
 *   <Select label="Cadence" value={c} onChange={setC} options={CADENCES} />
 */
const Select = forwardRef(function Select(
  { label, value, onChange, options = [], hint, error, disabled, id, className, ...rest },
  ref,
) {
  const autoId = useId()
  const fieldId = id || autoId
  return (
    <Field label={label} hint={hint} error={error} htmlFor={fieldId} className={className}>
      <div className="g-select-wrap">
        <select
          ref={ref}
          id={fieldId}
          className={cx('g-select', error && 'g-input--err')}
          value={value}
          disabled={disabled}
          aria-invalid={error ? true : undefined}
          onChange={(e) => onChange && onChange(e.target.value)}
          {...rest}
        >
          {options.map((o) => (
            <option key={o.value} value={o.value} disabled={o.disabled}>
              {o.label}
            </option>
          ))}
        </select>
      </div>
    </Field>
  )
})

export default Select

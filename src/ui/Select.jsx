import { forwardRef } from 'react'
import { Icons } from './icons.jsx'
import s from './Select.module.css'

/**
 * Select: a trigger that shows its current value and a chevron, for one
 * choice from a short list (D0b "Public ⌄" on each row, D4 "Grouped by
 * check-in ⌄", D5 "This week ⌄", DD3 "Group by Check-in ⌄"). It is a native
 * <select> laid over the drawn face (invisible, the same size), so the
 * platform does the rest: the picker sheet on a phone, the list on desktop,
 * arrow keys, type-ahead and Esc, and a reader hears "Group by, Check-in,
 * pop-up button".
 *
 *   <Select label="Group by" lead="Group by" look="outline" value={group}
 *     onChange={setGroup} options={[{ value: 'checkin', label: 'Check-in' }, …]} />
 *   <Select label="Running visibility" look="sunken" value="public" onChange={…}
 *     options={[{ value: 'public', label: 'Public' }, { value: 'unlisted', label: 'Off your profile' }]} />
 *
 * Props
 *   value, onChange(value)   the chosen option's value (a string or number;
 *                 onChange gets the option's own value back, not the event)
 *   options       [{ value, label, disabled? }]
 *   label         the accessible name (required; "Group by", "Running
 *                 visibility"); keep the visible lead word inside it
 *   placeholder   the face's words while `value` is none of the options
 *                 ("Choose": nothing is picked yet, D-35)
 *   lead          a quieter word before the value ("Group by", "Show"): DD3
 *   look          'sunken' (D0b: 40px on --sunken, 12px radius) | 'outline'
 *                 (DD3: --surface with a hairline) | 'bare' (D4, D5: words
 *                 and a chevron, no box) | 'field' (among text fields: a
 *                 full-width 52px Field box with its 3:1 outline; put a
 *                 FieldLabel above it, `htmlFor` its `id`)
 *   size          'md' 14px (default) | 'sm' 13px
 *   disabled, name, id, and other <select> props go to the <select>; the
 *   ref is the <select>.
 *
 * Every look is a 44px target; the drawn face of sunken and outline is 40px,
 * of field 52px.
 */
const Select = forwardRef(function Select(
  { value, onChange, options = [], label, placeholder = '', lead, look = 'sunken', size = 'md', className, disabled, ...rest },
  ref,
) {
  if (!label && !rest['aria-labelledby'] && import.meta.env?.DEV) console.error('Select needs a label (its accessible name).')
  const index = options.findIndex((o) => o.value === value)
  const current = options[index]
  return (
    <span className={[s.root, className].filter(Boolean).join(' ')} data-look={look} data-size={size} data-disabled={disabled || undefined}>
      <span className={s.face} aria-hidden="true">
        {lead && <span className={s.lead}>{lead}</span>}
        <span className={s.value}>{current ? current.label : placeholder}</span>
        <Icons.chevronDown size={14} />
      </span>
      <select
        ref={ref}
        className={s.native}
        aria-label={label}
        disabled={disabled}
        value={index >= 0 ? String(index) : ''}
        onChange={(e) => {
          const o = options[Number(e.target.value)]
          if (o) onChange?.(o.value)
        }}
        {...rest}
      >
        {index < 0 && (
          <option value="" disabled hidden>
            {placeholder}
          </option>
        )}
        {options.map((o, i) => (
          <option key={String(o.value)} value={String(i)} disabled={o.disabled}>
            {o.label}
          </option>
        ))}
      </select>
    </span>
  )
})

export default Select

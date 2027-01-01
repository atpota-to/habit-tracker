// Checkbox: the native input, 22px, drawn (the radio's ring, a 7px corner;
// checked, an ink fill and a check) (spec 5; D0b, D10).
//
//   <Checkbox label="Show my streak on my profile" checked={on} onChange={...} />
//   <CheckboxList legend="Ask me in" hint="Leave both off to log it yourself.">
//     <Checkbox row label="Evening check-in" trailing="8:30 PM" defaultChecked />
//     <Checkbox row label="Morning check-in" trailing="7:00 AM" />
//   </CheckboxList>
//
// Props
//   label        the words (the input's name, via aria-labelledby)
//   description  a second line (aria-describedby)
//   trailing     a value or a control at the right (D10 "8:30 PM", D0b's time
//                field). It sits outside the <label>, so it may be interactive.
//   row          the 54px list row of a CheckboxList; the label turns 800
//                when checked
//   Without label, renders the bare input (name it with aria-label).
//   Everything else goes to the <input>.
//
// CheckboxList({ legend, hideLegend, hint, children }): a fieldset holding a
// sunken box of rows with rules between them.
import { forwardRef, useId } from 'react'
import s from './Checkbox.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const Checkbox = forwardRef(function Checkbox({ label, description, trailing, row = false, id, className, ...input }, ref) {
  const autoId = useId()
  const inputId = id || autoId
  if (!label) {
    return <input ref={ref} id={id} type="checkbox" className={cx(s.box, className)} {...input} />
  }
  const labelId = `${inputId}-l`
  const descId = description ? `${inputId}-d` : undefined
  return (
    <div className={cx(row ? s.row : s.inline, className)}>
      <label className={s.main} htmlFor={inputId}>
        <input
          ref={ref}
          id={inputId}
          type="checkbox"
          className={s.box}
          aria-labelledby={labelId}
          aria-describedby={descId}
          {...input}
        />
        <span className={s.text}>
          <span id={labelId} className={s.label}>
            {label}
          </span>
          {description && (
            <span id={descId} className={s.desc}>
              {description}
            </span>
          )}
        </span>
      </label>
      {trailing !== undefined && trailing !== null && <span className={s.trailing}>{trailing}</span>}
    </div>
  )
})

export default Checkbox

export function CheckboxList({ legend, hideLegend = false, hint, className, children }) {
  return (
    <fieldset className={cx(s.group, className)}>
      <legend className={hideLegend ? 'sr' : s.legend}>{legend}</legend>
      <div className={s.list}>{children}</div>
      {hint && <p className={s.hint}>{hint}</p>}
    </fieldset>
  )
}

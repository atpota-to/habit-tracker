// ChoiceCard: a radio or checkbox inside a light card, the one selection
// style for cards (spec 5, Choosing; D7, D9, D10, D14, DD4).
//
//   <ChoiceGroup legend="Who can see it">
//     <ChoiceCard name="who" value="public" title="Public"
//       description="On your profile and in the feed." checked={v === 'public'}
//       onChange={() => setV('public')} />
//     ...
//   </ChoiceGroup>
//
// A native <input> sits inside a <label>, so clicking anywhere on the card
// chooses it and a radio group's arrow keys come from the platform. The
// input's name is the title (aria-labelledby); the description is its
// description (aria-describedby). Selected is a 2px ink inset ring and, for a
// radio, a filled dot. A row with a title and no description is as tall as
// the title needs, the dot and the title centred in it.
//
// Props
//   type         'radio' (default) | 'checkbox'
//   layout       'row' (dot leading, D9, D10, D14) | 'tile' (icon on top, a
//                check badge at the top right, D7's kinds) | 'wide' (icon
//                leading, check badge right, D7 "From another app")
//   title, description, badge ("Default", D10)
//   icon         an svg; with color it sits in the label's solid tile (D14
//                "Your Run tracker"), otherwise it is drawn in ink
//   color        a label id for that tile
//   outline      no fill, a field outline instead: only inside a filled card,
//                where a fill wouldn't show (a form column's Who can see it)
//   align        'start' (default: the dot lines up with the title) | 'center'
//   children     settings shown inside the card under the label, for the
//                chosen option (D9 "Reach an amount"); render them only when
//                checked. They are a group named by the title.
//   checked, defaultChecked, onChange, name, value, disabled, and any other
//   input props go to the <input>.
//
// ChoiceGroup({ legend, hideLegend, hint, layout: 'stack' | 'grid', name,
//   value, onChange(value), children, ...fieldset props })
//   a fieldset with its legend (14px, 800) and an optional hint under it;
//   other props (aria-invalid, aria-describedby while a choice is missing)
//   go to the <fieldset>.
//   With `value` and `onChange` it runs its cards like a radio group: each
//   ChoiceCard gives only its `value`, and the group supplies the shared
//   name (generated unless given, so the platform's arrow keys work),
//   `checked` and `onChange`. For checkboxes pass `type="checkbox"` and an
//   array value; onChange gets the new array. Cards may still take their own
//   checked/onChange when the group has no value.
//
//   <ChoiceGroup legend="Count it with" value={how} onChange={setHow}>
//     <ChoiceCard value="mine" title="Your Run tracker" … />
//     <ChoiceCard value="copy" title="A new tracker for this" … />
//   </ChoiceGroup>
import { createContext, forwardRef, useContext, useId } from 'react'
import { labelAttr } from './labels.js'
import { Icons } from './icons.jsx'
import s from './ChoiceCard.module.css'

const GroupContext = createContext(null)

const cx = (...a) => a.filter(Boolean).join(' ')
const LAYOUTS = { row: undefined, tile: s.layoutTile, wide: s.layoutWide }

const ChoiceCard = forwardRef(function ChoiceCard(
  {
    type = 'radio',
    layout = 'row',
    title,
    description,
    badge,
    icon,
    color,
    outline = false,
    align = 'start',
    checked,
    disabled,
    id,
    className,
    children,
    ...inputProps
  },
  ref,
) {
  const group = useContext(GroupContext)
  if (group && inputProps.value !== undefined) {
    const v = inputProps.value
    const list = Array.isArray(group.value) ? group.value : []
    type = group.type
    inputProps.name = inputProps.name ?? group.name
    checked = type === 'checkbox' ? list.includes(v) : group.value === v
    inputProps.onChange = () =>
      group.onChange?.(type === 'checkbox' ? (list.includes(v) ? list.filter((x) => x !== v) : [...list, v]) : v)
  }
  const autoId = useId()
  const inputId = id || autoId
  const titleId = `${inputId}-t`
  const descId = description ? `${inputId}-d` : undefined
  const row = layout === 'row'
  const inputClass = row ? (type === 'checkbox' ? s.checkbox : s.radio) : 'sr'

  return (
    <div
      className={cx(
        s.card,
        LAYOUTS[layout],
        outline && s.outline,
        checked && s.checked,
        disabled && s.disabled,
        align === 'center' && s.center,
        row && !description && s.titleOnly,
        className,
      )}
    >
      <label className={s.main} htmlFor={inputId}>
        <input
          ref={ref}
          id={inputId}
          type={type}
          className={inputClass}
          checked={checked}
          disabled={disabled}
          aria-labelledby={titleId}
          aria-describedby={descId}
          {...inputProps}
        />
        {!row && icon && (
          <span className={s.icon} aria-hidden="true">
            {icon}
          </span>
        )}
        <span className={s.text}>
          <span id={titleId} className={s.title}>
            {row && icon && (
              <span className={cx(s.titleIcon, color && s.swatch)} data-label={labelAttr(color, 'ChoiceCard')} aria-hidden="true">
                {icon}
              </span>
            )}
            <span className={s.titleWords}>{title}</span>
            {badge && <span className={s.badge}>{badge}</span>}
          </span>
          {description && (
            <span id={descId} className={s.desc}>
              {description}
            </span>
          )}
        </span>
        {!row && (
          <span className={s.check} aria-hidden="true">
            <Icons.check size={12} strokeWidth={3.6} />
          </span>
        )}
      </label>
      {children && (
        <div className={s.body} role="group" aria-labelledby={titleId}>
          {children}
        </div>
      )}
    </div>
  )
})

export default ChoiceCard

export function ChoiceGroup({ legend, hideLegend = false, hint, layout = 'stack', type = 'radio', name, value, onChange, className, children, ...rest }) {
  const autoName = useId()
  const managed = value !== undefined && typeof onChange === 'function'
  const body = <div className={layout === 'grid' ? s.grid : s.stack}>{children}</div>
  return (
    <fieldset className={cx(s.group, className)} {...rest}>
      <legend className={hideLegend ? 'sr' : s.legend}>{legend}</legend>
      {managed ? <GroupContext.Provider value={{ type, name: name || autoName, value, onChange }}>{body}</GroupContext.Provider> : body}
      {hint && <p className={s.hint}>{hint}</p>}
    </fieldset>
  )
}

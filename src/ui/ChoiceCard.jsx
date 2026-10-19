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
// radio, a filled dot.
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
//   outline      no fill, a field outline instead (D7 "From another app")
//   align        'start' (default: the dot lines up with the title) | 'center'
//   children     settings shown inside the card under the label, for the
//                chosen option (D9 "Reach an amount"); render them only when
//                checked. They are a group named by the title.
//   checked, defaultChecked, onChange, name, value, disabled, and any other
//   input props go to the <input>.
//
// ChoiceGroup({ legend, hideLegend, hint, layout: 'stack' | 'grid', children })
//   a fieldset with its legend (14px, 800) and an optional hint under it.
import { forwardRef, useId } from 'react'
import s from './ChoiceCard.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const LAYOUTS = { row: s.layoutRow, tile: s.layoutTile, wide: s.layoutWide }

function CheckMark() {
  return (
    <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="3.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M5.5 12.5l4.2 4.2L18.5 8" />
    </svg>
  )
}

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
        LAYOUTS[layout] || s.layoutRow,
        outline && s.outline,
        checked && s.checked,
        disabled && s.disabled,
        align === 'center' && s.center,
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
              <span className={cx(s.titleIcon, color && s.swatch)} data-label={color || undefined} aria-hidden="true">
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
            <CheckMark />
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

export function ChoiceGroup({ legend, hideLegend = false, hint, layout = 'stack', className, children }) {
  return (
    <fieldset className={cx(s.group, className)}>
      <legend className={hideLegend ? 'sr' : s.legend}>{legend}</legend>
      <div className={layout === 'grid' ? s.grid : s.stack}>{children}</div>
      {hint && <p className={s.hint}>{hint}</p>}
    </fieldset>
  )
}

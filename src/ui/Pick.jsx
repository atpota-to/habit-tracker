// Pick: a quick-pick button ("5 km", "5.9 km reaches 20"). Spec 5; D2b, D4b,
// D6, DD3.
//
//   On the page (a sheet, a tracker page): the label's tint with its ink.
//     <Pick color="brick" onClick={() => setValue(5)}>5 km</Pick>
//   On a check-in card: translucent on the solid, white when chosen.
//     <Pick onCard>10 km</Pick>
//   A set of picks that sets one value is a PickGroup (a radiogroup):
//     <PickGroup label="Quick picks" color="brick" value={v} onChange={setV}
//       options={[{ value: 5, label: '5 km' }, { value: 5.9, label: '5.9 km', sub: 'reaches 20' }, ...]} />
//
// Pick props
//   color     a label id; or inherit data-label from an ancestor (the card)
//   onCard    the on-solid style (60px, --l-glass, white when selected)
//   sub       a second, smaller line ("reaches 20")
//   selected  a single pick that toggles: sets aria-pressed (in a PickGroup
//             the group sets role="radio" and aria-checked instead)
//   size      'md' 52px (default) | 'lg' 56px (a page foot, D6)
//   Anything else goes to the <button>.
import { forwardRef } from 'react'
import { useRovingRadio } from './Segmented.jsx'
import { labelAttr } from './labels.js'
import s from './Pick.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const Pick = forwardRef(function Pick(
  { color, onCard = false, sub, selected, size = 'md', className, children, type = 'button', ...rest },
  ref,
) {
  const isRadio = rest.role === 'radio'
  return (
    <button
      ref={ref}
      type={type}
      data-label={labelAttr(color, 'Pick')}
      className={cx(s.pick, onCard ? s.onCard : s.onPage, size === 'lg' && s.lg, className)}
      aria-pressed={isRadio || selected === undefined ? undefined : !!selected}
      {...rest}
    >
      <span className={s.main}>{children}</span>
      {sub && <span className={s.sub}>{sub}</span>}
    </button>
  )
})

export default Pick

export function PickGroup({ options = [], value, onChange, label, labelledBy, color, onCard = false, size, columns, className }) {
  const selectedIndex = options.findIndex((o) => o.value === value)
  const itemProps = useRovingRadio({
    count: options.length,
    selectedIndex,
    onSelect: (i) => onChange?.(options[i].value),
    isDisabled: (i) => !!options[i]?.disabled,
  })
  return (
    <div
      role="radiogroup"
      aria-label={labelledBy ? undefined : label}
      aria-labelledby={labelledBy}
      data-label={labelAttr(color, 'Pick')}
      className={cx(s.group, className)}
      style={{ '--pick-cols': columns || options.length || 1 }}
    >
      {options.map((o, i) => (
        <Pick
          key={String(o.value)}
          role="radio"
          aria-checked={o.value === value}
          onCard={onCard}
          size={size}
          sub={o.sub}
          disabled={o.disabled}
          onClick={() => o.value !== value && onChange?.(o.value)}
          {...itemProps(i)}
        >
          {o.label}
        </Pick>
      ))}
    </div>
  )
}

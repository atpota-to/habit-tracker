import { forwardRef, useId } from 'react'
import { Icons } from './icons.jsx'
import s from './ChipRadio.module.css'

/**
 * ChipRadio, ChipRadioGroup: a single choice as a row of separate chips with
 * a check badge on the chosen one (D4b's "Today · Yesterday · Pick a day").
 * Native radios inside labels, in a fieldset whose legend names the choice,
 * so the platform gives one Tab stop and the arrow keys.
 *
 *   <ChipRadioGroup legend="Day" hideLegend value={day} onChange={setDay}
 *     options={[{ value: 'today', label: 'Today' }, { value: 'yesterday', label: 'Yesterday' },
 *               { value: 'pick', label: 'Pick a day' }]} />
 *
 * ChipRadioGroup props
 *   legend, hideLegend   the fieldset's legend (hidden in D4b, where the
 *                 sheet's title says it)
 *   value, onChange(value), options [{ value, label, disabled? }]
 *   name          the radios' name (generated when omitted)
 *   wrap          let the chips wrap onto a second row (default true)
 * ChipRadio: forwardRef({ label, checked, onChange, name, value, disabled,
 *   ...input }): one chip, for a hand-built group. The ref is the <input>.
 *
 * Geometry: 44px, 14px radius, --chip-fill, Rethink 15 at 700; the chosen
 * one at 800 with a 2px ink ring and a 16px ink disc with a check, right 8px.
 * The focus ring goes round the chip (:has(input:focus-visible)).
 */
export const ChipRadio = forwardRef(function ChipRadio({ label, checked, className, children, ...input }, ref) {
  return (
    <label className={[s.chip, checked && s.checked, className].filter(Boolean).join(' ')} data-disabled={input.disabled || undefined}>
      <input ref={ref} type="radio" className={s.input} checked={checked} {...input} />
      <span className={s.words}>{label ?? children}</span>
      {checked && (
        <span className={s.badge} aria-hidden="true">
          <Icons.check size={10} strokeWidth={4} />
        </span>
      )}
    </label>
  )
})

export default function ChipRadioGroup({ legend, hideLegend = false, value, onChange, options = [], name, wrap = true, className, children }) {
  const auto = useId()
  const group = name || auto
  return (
    <fieldset className={[s.group, className].filter(Boolean).join(' ')}>
      <legend className={hideLegend ? 'sr' : s.legend}>{legend}</legend>
      <div className={s.row} data-wrap={wrap || undefined}>
        {options.map((o) => (
          <ChipRadio
            key={String(o.value)}
            name={group}
            value={String(o.value)}
            label={o.label}
            checked={o.value === value}
            disabled={o.disabled}
            onChange={() => onChange?.(o.value)}
          />
        ))}
        {children}
      </div>
    </fieldset>
  )
}

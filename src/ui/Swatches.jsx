// Swatches: the tracker colour picker, a radiogroup of seven 44px circles
// (spec 5; D8, DD4).
//
//   <Swatches labelledBy={colourLabelId} value={color} onChange={setColor} />
//
// Selected: a 3px gap in the colour behind, then a 2px ink ring. Mustard keeps
// its outline in light, and every solid gets its inner ring in dark (both from
// --l-ring-shadow). Arrow keys move and choose (roving tabindex); each circle
// is named ("Brick") and shows the name as a tooltip.
//
// Props
//   value, onChange(id)
//   label (aria-label) or labelledBy
//   options   label ids, default all seven
//   names     { id: 'Name' } overrides
//   surface   what sits behind, for the gap colour: 'page' (default) |
//             'canvas' | 'surface' | 'sunken'
//   spread    spread across the row on a phone (D8); desktop always packs left
import { useRovingRadio } from './Segmented.jsx'
import s from './Swatches.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

export const LABEL_IDS = ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey']
export const LABEL_NAMES = {
  brick: 'Brick',
  slate: 'Slate',
  mustard: 'Mustard',
  moss: 'Moss',
  plum: 'Plum',
  kraft: 'Kraft',
  grey: 'Grey',
}

const SURFACES = { page: s.onPage, canvas: s.onCanvas, surface: s.onSurface, sunken: s.onSunken }

export default function Swatches({
  value,
  onChange,
  label,
  labelledBy,
  options = LABEL_IDS,
  names = {},
  surface = 'page',
  spread = true,
  className,
}) {
  const selectedIndex = options.indexOf(value)
  const itemProps = useRovingRadio({
    count: options.length,
    selectedIndex,
    onSelect: (i) => onChange?.(options[i]),
  })
  return (
    <div
      role="radiogroup"
      aria-label={labelledBy ? undefined : label || 'Colour'}
      aria-labelledby={labelledBy}
      className={cx(s.group, spread && s.spread, SURFACES[surface] || s.onPage, className)}
    >
      {options.map((id, i) => {
        const name = names[id] || LABEL_NAMES[id] || id
        return (
          <button
            key={id}
            type="button"
            role="radio"
            aria-checked={id === value}
            aria-label={name}
            title={name}
            data-label={id}
            className={s.swatch}
            onClick={() => id !== value && onChange?.(id)}
            {...itemProps(i)}
          />
        )
      })}
    </div>
  )
}

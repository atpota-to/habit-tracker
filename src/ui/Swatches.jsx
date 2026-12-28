// Swatches: the tracker colour picker, a radiogroup of seven 44px circles
// (spec 5; D8, DD4), or six and a last circle that opens any colour (D-36).
//
//   <Swatches labelledBy={colourLabelId} value={color} onChange={setColor} />
//   <Swatches labelledBy={id} value={color} onChange={setColor} options={SIX}
//     more={{ color, selected: !SIX.includes(color), label: 'Any colour', onOpen }} />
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
//   more      { color, selected, label, onOpen }: a last circle, ringed with
//             the spectrum, that opens a wider choice (a button beside the
//             radiogroup, never a radio: arrowing onto it would open it).
//             `selected` when the value is none of `options`: its disc then
//             wears `color` (a hex or a label id) and the selection ring;
//             else the disc is the surface under a plus. `label` is its
//             name ("Any colour", "Any colour, the hex chosen").
import { forwardRef } from 'react'
import { useRovingRadio } from './Segmented.jsx'
import { Icons } from './icons.jsx'
import { LABEL_IDS, LABEL_NAMES, labelAttr } from './labels.js'
import s from './Swatches.module.css'

export { LABEL_IDS, LABEL_NAMES }

const cx = (...a) => a.filter(Boolean).join(' ')

const SURFACES = { page: s.onPage, canvas: s.onCanvas, surface: s.onSurface, sunken: s.onSunken }

const Swatches = forwardRef(function Swatches(
  { value, onChange, label, labelledBy, options = LABEL_IDS, names = {}, surface = 'page', spread = true, more, className },
  moreRef,
) {
  const selectedIndex = options.indexOf(value)
  const itemProps = useRovingRadio({
    count: options.length,
    selectedIndex,
    onSelect: (i) => onChange?.(options[i]),
  })
  const group = (
    <div
      role="radiogroup"
      aria-label={labelledBy ? undefined : label || 'Colour'}
      aria-labelledby={labelledBy}
      className={more ? s.radios : cx(s.group, spread && s.spread, SURFACES[surface] || s.onPage, className)}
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
  if (!more) return group
  return (
    <div className={cx(s.withMore, spread && s.spreadMore, SURFACES[surface] || s.onPage, className)}>
      {group}
      <button
        ref={moreRef}
        type="button"
        className={s.more}
        aria-haspopup="dialog"
        aria-label={more.label || 'Any colour'}
        title="Any colour"
        data-selected={more.selected ? '' : undefined}
        onClick={more.onOpen}
      >
        <span className={s.moreDisc} data-label={more.selected ? labelAttr(more.color || 'grey', 'Swatches') : undefined} aria-hidden="true">
          {!more.selected && <Icons.plus size={16} />}
        </span>
      </button>
    </div>
  )
})

export default Swatches

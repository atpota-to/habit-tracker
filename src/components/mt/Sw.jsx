import { labelOf } from '../../utils/labels.js'
import { cx } from './cx.js'

const SIZE = { s: '', l: 'mt-sw--l', xl: 'mt-sw--xl' }

/**
 * Sw — the inline swatch that carries a track's tape label.
 *
 *   <Sw label={tracker} size="xl" />          // a tracker, a raw color field,
 *   <Sw label="brick" />                      // or an id — labelOf reads all three
 *
 * Colour names the track and nothing else (docs/multitrack.md §A.2): a swatch
 * beside a name, a mark in a lane, a clip. It never colours type and never
 * sits behind type. The colour arrives through `data-label`, resolved by the
 * palette in `m10-rows.css` — never as an inline hex. `utils/labels.js` is the
 * one place a `color` field is read (it maps legacy GRAIN hexes onto the
 * nearest label by hue), and `public/theme.css` is the one place the six
 * colours exist.
 *
 * Sizes: s 8px (in a line), l 12px (in a head), xl 14px (in a solo head).
 * A lane label's 10px swatch is the timeline's own geometry.
 *
 * Decorative by default — the track's name is always beside it, so the swatch
 * is aria-hidden unless the caller gives it a label of its own.
 *
 * @param {object|string|null} [label]  a tracker, a `color` value, or an id
 * @param {'s'|'l'|'xl'} [size='s']
 * @param {string} [ariaLabel]
 */
export default function Sw({ label, size = 's', ariaLabel, className, ...rest }) {
  const id = labelOf(label) || 'grey'
  return (
    <span
      className={cx('mt-sw', SIZE[size] ?? '', className)}
      data-label={id}
      role={ariaLabel ? 'img' : undefined}
      aria-label={ariaLabel}
      aria-hidden={ariaLabel ? undefined : 'true'}
      {...rest}
    />
  )
}

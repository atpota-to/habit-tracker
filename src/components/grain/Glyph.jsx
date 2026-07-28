import { cx } from '../../utils/grain.js'

/**
 * Glyph — a tracker's emoji in a square hairline box. Replaces the tinted
 * substrate icons: there is no per-substrate colour in Grain, so substrates are
 * told apart by name and shape.
 *
 *   <Glyph icon={tracker.icon} />
 */
export default function Glyph({ icon, size = 28, className, ...rest }) {
  return (
    <span
      className={cx('g-glyph', className)}
      style={size !== 28 ? { width: size, height: size } : undefined}
      aria-hidden="true"
      {...rest}
    >
      {icon}
    </span>
  )
}

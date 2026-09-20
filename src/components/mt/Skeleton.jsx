import { cx } from './cx.js'

/**
 * Skeleton — one bone, in the one permitted resting tint.
 *
 *   <Skeleton w="60%" h={12} />
 *
 * `--paper-off` is the ONLY resting fill that is neither paper nor ink
 * (docs/multitrack.md §A.1), and a skeleton is one of its two uses. There is
 * no shimmer: a gradient is banned, and a bone that breathes is a bone that
 * distracts.
 *
 * @param {string|number} [w='100%'] @param {string|number} [h=12]
 */
export default function Skeleton({ w = '100%', h = 12, className, style, ...rest }) {
  return (
    <span
      className={cx('mt-skel-bone', className)}
      style={{ width: typeof w === 'number' ? `${w}px` : w, height: typeof h === 'number' ? `${h}px` : h, ...style }}
      aria-hidden="true"
      {...rest}
    />
  )
}

/**
 * SkeletonLines — n bones at the REAL row height, so nothing shifts when the
 * content arrives. That is the whole point: a skeleton is a placeholder for a
 * layout, not a loading animation.
 *
 * @param {number} [n=5]
 */
export function SkeletonLines({ n = 5, className, ...rest }) {
  return (
    <div className={cx('mt-skel', 'mt-group', className)} aria-hidden="true" {...rest}>
      {Array.from({ length: n }, (_, i) => (
        <div key={i} className="mt-row">
          <Skeleton w={72} />
          <Skeleton w="45%" />
          <span />
        </div>
      ))}
    </div>
  )
}

import { cx } from '../../utils/grain.js'

/**
 * Skeleton — one bone. Flat `--hr`, radius 0, breathing on opacity only (no
 * shimmer gradient — gradients are banned).
 *
 *   <Skeleton w="60%" h={12} />
 */
export default function Skeleton({ w = '100%', h = 12, className, style, ...rest }) {
  return <div className={cx('g-skel', className)} style={{ width: w, height: h, ...style }} {...rest} />
}

/**
 * SkeletonRows — a `.g-group`-shaped placeholder sized in units, so the swap to
 * real rows never shifts the layout.
 *
 *   {loading ? <SkeletonRows rows={5} units={2} /> : <Group>…</Group>}
 */
export function SkeletonRows({ rows = 5, units = 2, className, ...rest }) {
  return (
    <div className={cx('g-group', 'g-skel--soft', className)} aria-hidden="true" {...rest}>
      {Array.from({ length: rows }, (_, i) => (
        <div key={i} className={units === 1 ? 'g-u' : units === 4 ? 'g-u4' : 'g-u2'}>
          <div className="g-row">
            <Skeleton w={`${38 + ((i * 13) % 34)}%`} h={11} />
            <Skeleton w={44} h={11} />
          </div>
        </div>
      ))}
    </div>
  )
}

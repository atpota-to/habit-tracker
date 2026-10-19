// Skeleton: loading blocks (spec 10.5; not drawn; the shapes behind D4b's
// sheet). A gentle sweep moves across them; under reduced motion they hold
// still.
//
//   <Loading label="Loading trackers">
//     <SkeletonRow /><SkeletonRow /><SkeletonRow />
//   </Loading>
//   <Skeleton width="60%" height={14} />
//   <Skeleton circle size={40} />
//
// Blocks are aria-hidden. Wrap them in Loading, which is a polite status with
// hidden words ("Loading trackers"), and sets aria-busy, so a screen reader
// hears it once instead of a run of empty shapes.
//
// Skeleton({ width, height, radius, circle, size }): one block. Width and
//   height are numbers (px) or CSS lengths; they are computed geometry, so
//   they go in a style attribute.
// SkeletonText({ lines = 2, widths }): lines of text, the last one shorter.
// SkeletonRow({ subtitle = true }): an icon tile and one or two lines, the
//   shape of a ListRow.
// Loading({ label = 'Loading', children })
import s from './Skeleton.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const px = (v) => (typeof v === 'number' ? `${v}px` : v)

export default function Skeleton({ width, height = 14, radius, circle = false, size, className }) {
  const style = circle
    ? { width: px(size ?? height), height: px(size ?? height) }
    : { width: px(width ?? '100%'), height: px(height), borderRadius: radius !== undefined ? px(radius) : undefined }
  return <span className={cx(s.block, circle && s.circle, className)} style={style} aria-hidden="true" />
}

export function SkeletonText({ lines = 2, widths, className }) {
  const ws = widths || Array.from({ length: lines }, (_, i) => (i === lines - 1 && lines > 1 ? '60%' : '100%'))
  return (
    <span className={cx(s.text, className)} aria-hidden="true">
      {ws.map((w, i) => (
        <Skeleton key={i} width={w} height={12} />
      ))}
    </span>
  )
}

export function SkeletonRow({ subtitle = true, className }) {
  return (
    <span className={cx(s.row, className)} aria-hidden="true">
      <Skeleton width={40} height={40} radius={12} />
      <span className={s.rowText}>
        <Skeleton width="55%" height={14} />
        {subtitle && <Skeleton width="35%" height={12} />}
      </span>
    </span>
  )
}

export function Loading({ label = 'Loading', className, children }) {
  return (
    <div className={cx(s.loading, className)} role="status" aria-busy="true">
      <span className="sr">{label}</span>
      {children}
    </div>
  )
}

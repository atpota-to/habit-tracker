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
// Blocks are aria-hidden. Wrap them in Loading, a polite status whose hidden
// words ("Loading trackers") arrive just after the region mounts (a live
// region inserted with its text is often not read), so a screen reader hears
// it once instead of a run of empty shapes. No aria-busy: readers hold back a
// busy region's announcements. Put aria-busy on the content being replaced
// instead, if anything.
//
// Skeleton({ width, height, radius, circle, size }): one block. Width and
//   height are numbers (px) or CSS lengths; they are computed geometry, so
//   they go in a style attribute.
// SkeletonText({ lines = 2, widths }): lines of text, the last one shorter.
// SkeletonRow({ subtitle = true }): an icon tile and one or two lines, the
//   shape of a ListRow.
// Loading({ label = 'Loading', children })
import { useEffect, useState } from 'react'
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

/** Mounted first, then filled: the words change inside a live region that already exists. */
export function useLateWords(words, delay = 60) {
  const [ready, setReady] = useState(false)
  useEffect(() => {
    const t = setTimeout(() => setReady(true), delay)
    return () => clearTimeout(t)
  }, [delay])
  return ready ? words : ''
}

export function Loading({ label = 'Loading', className, children }) {
  const said = useLateWords(label)
  return (
    <div className={cx(s.loading, className)} role="status">
      <span className="sr">{said}</span>
      {children}
    </div>
  )
}

import { SkeletonRows } from './grain/Skeleton.jsx'

// The feed is a run of 2u hairline rows, so its skeleton is the same run of
// bones — no card bones, no shimmer.
export default function FeedSkeleton({ rows = 6 }) {
  return <SkeletonRows rows={rows} units={2} />
}

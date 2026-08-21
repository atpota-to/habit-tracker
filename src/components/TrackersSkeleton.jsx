import { SkeletonRows } from './grain/Skeleton.jsx'

// The home screen is a single column of hairline CORE SAMPLE bands — the 4u
// stacked form, one per tracker — so its loading state is exactly that: rows
// at the real unit height, breathing on opacity. `tiles` (historically the
// 2×2 grid count) is now the band count; Discover still passes
// variant="cards" for its own list, which in Grain is 2u rows.
export default function TrackersSkeleton({ tiles = 4, variant = 'panel' }) {
  if (variant === 'cards') return <SkeletonRows rows={4} units={2} />
  return <SkeletonRows rows={Math.max(1, tiles)} units={4} />
}

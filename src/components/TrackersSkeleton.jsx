import { SkeletonRows } from './grain/Skeleton.jsx'

// The home screen is a single column of hairline bands — one per tracker — so
// its loading state is exactly that: rows at the real unit heights, breathing on
// opacity. `tiles` (historically the 2×2 grid count) is now the row count;
// Discover still passes variant="cards" for its own list, which in Grain is the
// same shape at a different density.
export default function TrackersSkeleton({ tiles = 4, variant = 'panel' }) {
  const rows = variant === 'cards' ? 4 : Math.max(1, tiles) + 1
  return <SkeletonRows rows={rows} units={2} />
}

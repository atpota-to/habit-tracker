import { Heart } from 'lucide-react'

// The supporter mark shown beside a supporter's name on feed cards, threads and
// profiles. Status comes from the public trackerapp_supporters table (sql/016) —
// a badge, not a secret.
//
// GRAIN: a bare glyph in the secondary ink. No pill, no fill, no accent — being
// a supporter is a fact about a person, not a derived or live value.
export default function SupporterBadge({ show = true, size = 10 }) {
  if (!show) return null
  return (
    <span className="g-dim g-nowrap" role="img" title="Supports the app" aria-label="Supporter">
      <Heart size={size} fill="currentColor" />
    </span>
  )
}

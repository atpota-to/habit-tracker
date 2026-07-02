import { Heart } from 'lucide-react'

// The supporter badge: a small heart pill shown beside a supporter's name on
// feed cards and profiles. Status comes from the public trackerapp_supporters
// table (sql/016) — a badge, not a secret.
export default function SupporterBadge({ show = true, size = 10 }) {
  if (!show) return null
  return (
    <span className="supporter-badge" title="Supports the app" aria-label="Supporter">
      <Heart size={size} fill="currentColor" />
    </span>
  )
}

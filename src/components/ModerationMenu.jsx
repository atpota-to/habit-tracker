import { MoreHorizontal } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { openModeration } from '../state/uiStore.js'
import Btn from './grain/Btn.jsx'

// The "⋯" affordance on someone else's profile, activity thread, tracker row or
// challenge. It opens the moderation actions (Report / Block) — a flat run of
// full-width rows, rendered by ModerationSheet through the shared sheet router,
// so every surface gets the same actions and Layout keeps owning the scrim.
//
// Renders nothing for your own content/account (nothing to moderate there).
// `target`: { type:'account'|'tracker'|'entry'|'challenge', did, uri?, collection?, handle?, label? }.
export default function ModerationMenu({ target, className = '', label = 'More options' }) {
  const { session } = useAuth()
  if (!target?.did || target.did === session?.did) return null
  const onClick = (e) => {
    e.stopPropagation()
    openModeration(target)
  }
  return (
    <Btn
      variant="quiet"
      iconOnly
      icon={<MoreHorizontal size={18} />}
      ariaLabel={label}
      title={label}
      className={className}
      onClick={onClick}
    />
  )
}

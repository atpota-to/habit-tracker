import { MoreHorizontal } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { openModeration } from '../state/uiStore.js'

// A compact "⋯" control that opens the moderation action sheet (Report / Block)
// for a target. Hidden for your own content/account (nothing to moderate there).
// `target`: { type:'account'|'tracker'|'entry'|'challenge', did, uri?, collection?, handle?, label? }.
export default function ModerationMenu({ target, className = '', label = 'More options' }) {
  const { session } = useAuth()
  if (!target?.did || target.did === session?.did) return null
  const onClick = (e) => {
    e.stopPropagation()
    openModeration(target)
  }
  return (
    <button
      type="button"
      className={`btn btn-icon btn-ghost ${className}`.trim()}
      onClick={onClick}
      aria-label={label}
      title={label}
    >
      <MoreHorizontal size={18} />
    </button>
  )
}

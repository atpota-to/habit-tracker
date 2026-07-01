import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, followUser, unfollowUser } from '../state/trackerStore.js'

// Follow/unfollow toggle for another account. Reads the viewer's own follow
// records from the store so the state stays in sync everywhere (feed cards,
// profiles) and updates optimistically. Renders nothing for yourself.
export default function FollowButton({ did, className = '' }) {
  const { session } = useAuth()
  const { follows } = useTrackers()
  if (!did || did === session?.did) return null

  const following = follows.some((f) => f.value?.subject === did)
  const toggle = (e) => {
    e.stopPropagation()
    if (following) unfollowUser(did)
    else followUser(did)
  }

  return (
    <button
      className={`follow-btn${following ? ' following' : ''} ${className}`}
      onClick={toggle}
      aria-pressed={following}
    >
      {following ? 'Following' : 'Follow'}
    </button>
  )
}

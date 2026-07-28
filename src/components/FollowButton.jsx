import Btn from './grain/Btn.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, followUser, unfollowUser } from '../state/trackerStore.js'

// Follow/unfollow toggle for another account. Reads the viewer's own follow
// records from the store so the state stays in sync everywhere (feed rows,
// profiles) and updates optimistically. Renders nothing for yourself.
//
// GRAIN: a bordered rectangle, never a pill. Following reads quiet (the state
// is already true, so it needs no emphasis); not-following reads as a normal
// button. No accent — a follow is not a derived value.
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
    <Btn
      size="sm"
      variant={following ? 'quiet' : 'default'}
      className={className || undefined}
      onClick={toggle}
      aria-pressed={following}
    >
      {following ? 'Following' : 'Follow'}
    </Btn>
  )
}

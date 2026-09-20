import Btn from './mt/Btn.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, followUser, unfollowUser } from '../state/trackerStore.js'

// Follow / unfollow another account. Reads the viewer's own follow records
// from the store, so the state stays in sync everywhere (lines, threads,
// profiles) and updates optimistically. Renders nothing for yourself.
//
// MULTITRACK: a word in a rectangle. Not following is the outline secondary;
// already following is the quiet underlined word, because the state is
// already true and needs no emphasis. The profile foot asks for the ink form
// (Profile.dc.html) through `variant`.
export default function FollowButton({ did, className = '', variant, size = 's' }) {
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
      variant={variant || (following ? 'text' : 'line')}
      size={size}
      className={className || undefined}
      onClick={toggle}
      aria-pressed={following}
    >
      {following ? 'Following' : 'Follow'}
    </Btn>
  )
}

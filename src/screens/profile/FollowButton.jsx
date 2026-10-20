// Follow or Following, at once, through the offline-first store (D15's head,
// the people lists, Find people on Friends). Someone you blocked has no
// Follow (blocking means no follow): the button reads Blocked and does
// nothing until you unblock them from their profile.
//
// Until the store has loaded your follows (hooks/useOwnRecords: a failed
// first load holds none) not following them proves nothing, so the button
// waits, busy, rather than offer Follow to someone you follow.
import { Button } from '../../ui'
import { followUser, isBlocked, isFollowing, unfollowUser, useTrackers } from '../../state/trackerStore.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'

/** `name` is what the button's accessible name calls them; without one it says "this account". */
export default function FollowButton({ did, name, size = 'lg', full = false, variant, className }) {
  useTrackers() // re-render when follows or blocks change
  const own = useOwnRecords()
  const blocked = isBlocked(did)
  const following = !blocked && isFollowing(did)
  const who = name || 'this account'
  if (!blocked && !following && own !== 'known') {
    return (
      <Button variant="secondary" size={size} full={full} busy busyLabel="Loading" className={className} aria-label={`Follow ${who}`}>
        Follow
      </Button>
    )
  }
  if (blocked) {
    return (
      <Button variant="secondary" size={size} full={full} disabled className={className} aria-label={`You blocked ${who}`}>
        Blocked
      </Button>
    )
  }
  const toggle = () => (following ? unfollowUser(did) : followUser(did))
  return (
    <Button
      variant={variant || (following ? 'secondary' : 'primary')}
      size={size}
      full={full}
      className={className}
      aria-label={following ? `Following ${who}. Unfollow` : `Follow ${who}`}
      onClick={toggle}
    >
      {following ? 'Following' : 'Follow'}
    </Button>
  )
}

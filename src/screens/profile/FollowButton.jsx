// Follow or Following, at once, through the offline-first store (D15's head,
// the people lists, Find people on Friends). Someone you blocked has no
// Follow (blocking means no follow): the button reads Blocked and does
// nothing until you unblock them from their profile.
//
// Until the store has loaded your follows (hooks/useOwnRecords: a failed
// first load holds none) not following them proves nothing, so the button
// never offers Follow to someone you may follow: busy while the load is on
// its way; after one that failed, or offline with nothing loaded, it stays in
// reach, aria-disabled, and a press says why (architecture rule 8).
//
// Unfollowing someone your Bluesky follows still name (D-35) says that it
// changed only here.
//
// Signed out (a public page, P6.19) there is no account to follow from, so
// there is no button.
import { Button } from '../../ui'
import { blueskyHas, followUser, isBlocked, isFollowing, unfollowUser, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useOwnGraph } from '../../hooks/useOwnRecords.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { FOLLOW_WAITS } from '../../utils/engagement.js'
import { stillOnBluesky } from '../../utils/bskyGraph.js'

/** `name` is what the button's accessible name calls them; without one it says "this account". */
export default function FollowButton({ did, name, size = 'lg', full = false, variant, className }) {
  useTrackers() // re-render when follows or blocks change
  const own = useOwnGraph('follow')
  const signedOut = useSignedOut()
  if (signedOut) return null
  const blocked = isBlocked(did)
  const following = !blocked && isFollowing(did)
  const who = name || 'this account'
  if (!blocked && !following && own !== 'known') {
    const why = FOLLOW_WAITS[own]
    return why ? (
      <Button variant="secondary" size={size} full={full} aria-disabled="true" className={className} aria-label={`Follow ${who}`} onClick={() => pushToast(why, 'info')}>
        Follow
      </Button>
    ) : (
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
  const toggle = () => {
    if (!following) return followUser(did)
    if (blueskyHas('follow', did)) pushToast(stillOnBluesky('follow', who), 'info')
    return unfollowUser(did)
  }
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

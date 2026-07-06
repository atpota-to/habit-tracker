import Sheet from './Sheet.jsx'
import UserProfileBody from './UserProfileBody.jsx'
import { useAuth } from '../hooks/useAuth.js'

// Another user's public profile (works for your own DID too — the view others
// see). A thin bottom-sheet wrapper around the shared <UserProfileBody>, which
// the standalone /profile/:actor page (ProfilePage) reuses. Everything shown is
// public data; degrades gracefully while the AppView consumer is dark.
//
// The .pf-sheet scope gives the shared body the Observatory identity treatment
// INSIDE the sheet — transparent header region on the sheet surface, the banner
// blended to a soft masked band, orbit-ringed avatar, stat-tile counts — purely
// via CSS (32-profile.css), so the body markup ProfilePage also renders stays
// untouched.
export default function UserProfileSheet({ open, did, actor, tab, onClose }) {
  const { session } = useAuth()
  const isMe = did && did === session?.did
  return (
    <Sheet open={open} onClose={onClose} title={isMe ? 'Your public profile' : 'Profile'}>
      <div className="pf-sheet">
        <UserProfileBody did={did} actor={actor} tab={tab} active={open} />
      </div>
    </Sheet>
  )
}

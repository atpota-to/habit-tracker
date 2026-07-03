import Sheet from './Sheet.jsx'
import UserProfileBody from './UserProfileBody.jsx'
import { useAuth } from '../hooks/useAuth.js'

// Another user's public profile (works for your own DID too — the view others
// see). A thin bottom-sheet wrapper around the shared <UserProfileBody>, which
// the standalone /profile/:actor page (ProfilePage) reuses. Everything shown is
// public data; degrades gracefully while the AppView consumer is dark.
export default function UserProfileSheet({ open, did, actor, tab, onClose }) {
  const { session } = useAuth()
  const isMe = did && did === session?.did
  return (
    <Sheet open={open} onClose={onClose} title={isMe ? 'Your public profile' : 'Profile'}>
      <UserProfileBody did={did} actor={actor} tab={tab} active={open} />
    </Sheet>
  )
}

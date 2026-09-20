import Sheet from './mt/Sheet.jsx'
import UserProfileBody from './UserProfileBody.jsx'
import { useAuth } from '../hooks/useAuth.js'

// Another person's public profile (your own DID works too — it is the view
// others see). A thin panel around the shared <UserProfileBody>, which the
// standalone /profile/:actor page reuses.
//
// The shell's shared backdrop owns the scrim and Escape for every registry
// sheet at once (mt/README), so this one draws none of its own.
export default function UserProfileSheet({ open, did, actor, tab, onClose }) {
  const { session } = useAuth()
  const isMe = did && did === session?.did
  // Caps titles are nouns (§I). The person's own name lives in the body's
  // identity block, at full voice and full width.
  const title = isMe ? 'Your public profile' : 'Profile'
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={title}
      scrim={false}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Close
        </button>
      }
    >
      <UserProfileBody did={did} actor={actor} tab={tab} active={open} />
    </Sheet>
  )
}

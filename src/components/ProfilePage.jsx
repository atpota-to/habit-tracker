import { useParams } from 'react-router-dom'
import RecordPage from './RecordPage.jsx'
import UserProfileBody from './UserProfileBody.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useResolvedDid } from '../hooks/useResolvedDid.js'

// Standalone user-profile page: /profile/:actor(/:tab). Reuses the same
// <UserProfileBody> the mobile sheet renders. `:actor` may be a handle or DID.
// RecordPage supplies the shared back control (pops in-app history when there
// is any, else falls home) that a cold-opened shared link needs.
export default function ProfilePage() {
  const { actor, tab } = useParams()
  const { session } = useAuth()
  const did = useResolvedDid(actor)
  const isMe = did && did === session?.did
  return (
    <RecordPage title={isMe ? 'Your public profile' : 'Profile'} kicker={actor}>
      {did ? <UserProfileBody did={did} tab={tab} active /> : <p className="g-lede">Resolving @{actor}…</p>}
    </RecordPage>
  )
}

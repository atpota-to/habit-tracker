// Someone's profile (placeholder; P5.2 builds it) at the kept
// /profile/:actor[/:tab]; `:actor` is a DID or a handle.
import { useParams } from 'react-router-dom'
import { FRIENDS_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Profile() {
  const { actor } = useParams()
  const back = useBack(FRIENDS_PATH, 'Friends')
  const title = actor && !actor.startsWith('did:') ? `@${actor.replace(/^@/, '')}` : 'Profile'
  return (
    <Placeholder
      name="profile"
      title={title}
      back={back}
      plan="P5.2"
      what="someone’s profile: their trackers, Track this too, follow, followers and following"
    />
  )
}

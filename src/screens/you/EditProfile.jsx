// Edit your profile (placeholder; P5.5 builds it): photo, name, bio, import
// from Bluesky.
import { YOU_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function EditProfile() {
  const back = useBack(YOU_PATH, 'You')
  return <Placeholder name="profile-edit" title="Edit profile" back={back} plan="P5.5" what="editing your photo, name and bio" />
}

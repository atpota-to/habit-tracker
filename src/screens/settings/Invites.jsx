// Invites (data-map §6.12): your invite link, posting the invite, the
// referral ladder and what it unlocks. Built by plan P6.15.
import Placeholder from '../Placeholder.jsx'
import { SETTINGS_PATH, useBack } from '../../app/nav.js'

export default function Invites() {
  const back = useBack(SETTINGS_PATH, 'Settings')
  return <Placeholder name="invites" title="Invite friends" back={back} plan="P6.15" what="invites" />
}

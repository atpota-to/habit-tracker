// Private spaces (data-map §6.12, docs/SPACES.md): whether this account can
// use spaces and which gate failed, check again, your personal space, your
// groups. Built by plan P6.10.
import Placeholder from '../Placeholder.jsx'
import { SETTINGS_PATH, useBack } from '../../app/nav.js'

export default function Spaces() {
  const back = useBack(SETTINGS_PATH, 'Settings')
  return <Placeholder name="spaces" title="Private spaces" back={back} plan="P6.10" what="private spaces" />
}

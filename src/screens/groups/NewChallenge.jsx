// Start something together: create a challenge (placeholder; P5.4 builds it).
import { GROUPS_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function NewChallenge() {
  const back = useBack(GROUPS_PATH, 'Groups and challenges')
  return <Placeholder name="new-challenge" title="Start something together" back={back} plan="P5.4" what="creating a challenge" />
}

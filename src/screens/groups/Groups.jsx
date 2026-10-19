// Groups and challenges (placeholder; P5.3 builds it).
import { FRIENDS_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Groups() {
  const back = useBack(FRIENDS_PATH, 'Friends')
  return <Placeholder name="groups" title="Groups and challenges" back={back} plan="P5.3" what="your groups and challenges" />
}

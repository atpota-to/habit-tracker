// One logged entry with its thread (placeholder; P5.1 builds it), at the
// kept /activity/:did/:rkey and at an entry's record permalink.
import { FRIENDS_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Activity() {
  const back = useBack(FRIENDS_PATH, 'Friends')
  return <Placeholder name="activity" title="Activity" back={back} plan="P5.1" what="one logged entry with its likes and replies" />
}

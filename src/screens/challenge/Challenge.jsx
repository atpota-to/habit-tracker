// A challenge (placeholder; P5.3 builds it, P5.4 joining) at
// /challenge/:did/:rkey, or a challenge's record permalink (kept for old
// links). `uri` comes from app/RecordRoute.jsx or the route's params.
import { useParams } from 'react-router-dom'
import { useTrackers } from '../../state/trackerStore.js'
import { TRACKER_COLLECTIONS } from '../../services/trackerService.js'
import { GROUPS_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Challenge({ uri: given }) {
  const { did, rkey } = useParams()
  const uri = given || (did && rkey ? `at://${did}/${TRACKER_COLLECTIONS.challenge}/${rkey}` : null)
  const { challenges } = useTrackers()
  const name = (uri && challenges.find((c) => c.uri === uri)?.value?.name) || 'Challenge'
  const back = useBack(GROUPS_PATH, 'Groups and challenges')
  return <Placeholder name="challenge" title={name} back={back} plan="P5.3" what="a challenge and its standings" />
}

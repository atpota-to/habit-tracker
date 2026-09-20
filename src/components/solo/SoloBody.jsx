import NumberDetail from '../NumberDetail.jsx'
import TimeDetail from '../TimeDetail.jsx'
import ListDetail from '../ListDetail.jsx'
import StructuredDetail from '../StructuredDetail.jsx'
import GameDetail from '../GameDetail.jsx'
import ProjectDetail from '../ProjectDetail.jsx'
import { substrateOf } from '../../constants/kinds.js'

/**
 * One switch from a substrate to its solo body — MULTITRACK §G. The HEAD and
 * the FOOT are the host's; this is only the middle, so the sheet and the
 * record permalink page cannot drift apart.
 */
export default function SoloBody({ tracker, entries = [] }) {
  switch (substrateOf(tracker)) {
    case 'time':
      return <TimeDetail tracker={tracker} entries={entries} />
    case 'list':
      return <ListDetail tracker={tracker} entries={entries} />
    case 'dataset':
      return <StructuredDetail tracker={tracker} entries={entries} />
    case 'game':
      return <GameDetail tracker={tracker} entries={entries} />
    case 'project':
      return <ProjectDetail tracker={tracker} />
    default:
      return <NumberDetail tracker={tracker} entries={entries} />
  }
}

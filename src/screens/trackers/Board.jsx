// Trackers, the board (placeholder; P4.2 builds it): tiles, the inspector on
// desktop, custom dashboards as extra boards (D-4).
import Placeholder from '../Placeholder.jsx'
import ViewSwitch from './ViewSwitch.jsx'

export default function Board() {
  return (
    <Placeholder name="trackers-board" title="Trackers" plan="P4.2" what="the board of tiles, with the inspector on desktop">
      <ViewSwitch value="board" />
    </Placeholder>
  )
}

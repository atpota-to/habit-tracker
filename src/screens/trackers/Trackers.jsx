// Trackers, the list (placeholder; P4.1 builds it): grouped by check-in or
// folder, one-tap actions, search, archived trackers. The List | Board
// switch is wired (spec §5 Segmented, the nav kind).
import Placeholder from '../Placeholder.jsx'
import ViewSwitch from './ViewSwitch.jsx'

export default function Trackers() {
  return (
    <Placeholder
      name="trackers"
      title="Trackers"
      plan="P4.1"
      what="the list of trackers, grouped by check-in or folder, each logged in one tap"
    >
      <ViewSwitch value="list" />
    </Placeholder>
  )
}

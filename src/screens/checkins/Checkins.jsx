// Your check-ins (placeholder; P3.9 builds it): list, create, edit, delete.
// Reached from You and from a tracker's page ("Asked in").
import { Link } from 'react-router-dom'
import { useCheckinConfig } from '../../state/trackerStore.js'
import { List, ListRow } from '../../ui'
import { YOU_PATH, checkinSetupPath, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Checkins() {
  const config = useCheckinConfig()
  const list = config?.value?.checkins || []
  const back = useBack(YOU_PATH, 'You')
  return (
    <Placeholder
      name="checkins"
      title="Check-ins"
      back={back}
      plan="P3.9"
      what="setting up check-ins: name, trackers and their order, schedule, this device’s times"
    >
      {list.length > 0 && (
        <List label="Your check-ins">
          {list.map((c) => (
            <ListRow
              key={c.id}
              title={c.name || c.id}
              subtitle={`${(c.trackers || []).length} trackers`}
              href={checkinSetupPath(c.id)}
              linkAs={Link}
            />
          ))}
        </List>
      )}
    </Placeholder>
  )
}

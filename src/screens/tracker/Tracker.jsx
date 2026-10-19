// A tracker's page (placeholder; P4.3 builds it) at its public permalink
// (/profile/:actor/:nsid/:rkey, or the /space/… form). app/RecordRoute.jsx
// sends the record here with `uri` (null while a handle in the link
// resolves) and the old suffix: 'history' (its history) or 'log' (the page
// with the log sheet open, P3.8).
import { TRACKERS_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'
import { useTrackerName } from './useTrackerName.js'

export default function Tracker({ uri, suffix }) {
  const name = useTrackerName(uri)
  const back = useBack(TRACKERS_PATH, 'Trackers')
  if (suffix === 'history') {
    return (
      <Placeholder
        name="tracker-history"
        title="History"
        kicker={name}
        back={back}
        plan="P4.3"
        what={`the history of ${name}: every entry, editable`}
      />
    )
  }
  return (
    <Placeholder
      name="tracker"
      title={name}
      back={back}
      plan={suffix === 'log' ? 'P3.8' : 'P4.3'}
      what={suffix === 'log' ? `logging ${name} for any day, in the log sheet` : `${name}’s page: log any day, history, goal progress`}
    />
  )
}

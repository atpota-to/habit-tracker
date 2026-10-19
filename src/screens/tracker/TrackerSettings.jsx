// A tracker's settings (placeholder; P4.5 builds them) at
// …/:rkey/edit[/:section]: every setting from create, the goal, the locked
// fields with their reason, archive, export, delete.
import { TRACKERS_PATH, trackerPath, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'
import { useTrackerName } from './useTrackerName.js'

export default function TrackerSettings({ uri, section }) {
  const name = useTrackerName(uri)
  const back = useBack(uri ? trackerPath(uri) : TRACKERS_PATH, name)
  return (
    <Placeholder
      name="tracker-settings"
      title="Settings"
      kicker={section ? `${name} · ${section}` : name}
      back={back}
      plan="P4.5"
      what={`the settings of ${name}`}
    />
  )
}

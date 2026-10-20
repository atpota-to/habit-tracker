// The name of the tracker a page is about ('Tracker' until it is known, or
// for someone else's tracker, which P4.3 reads from their PDS).
import { useTrackers } from '../../state/trackerStore.js'

export function useTrackerName(uri) {
  const { trackers } = useTrackers()
  const t = uri ? trackers.find((x) => x.uri === uri) : undefined
  return t?.value?.name || 'Tracker'
}

export default useTrackerName

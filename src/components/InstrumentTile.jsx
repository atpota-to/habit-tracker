import Row from './grain/Row.jsx'
import { openDetail } from '../state/uiStore.js'

// RETIRED (docs/grain.md §G). Grain has no tile grid: the two-column board of
// glass instrument tiles became a single column of CoreSample bands, one per
// tracker, today at the right edge (see TrackerCard / TrackersView).
//
// Kept only as a shim so any straggling import still renders something sane: a
// plain 2u row into the tracker's detail. Do not use it in new code.
export default function InstrumentTile({ tracker }) {
  if (!tracker?.uri) return null
  return (
    <Row
      label={tracker.value?.name || 'Untitled'}
      onPress={() => openDetail(tracker.uri)}
      chevron
      top
    />
  )
}

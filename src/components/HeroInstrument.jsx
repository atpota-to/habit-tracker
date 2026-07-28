import Row from './grain/Row.jsx'
import { openDetail } from '../state/uiStore.js'

// RETIRED (docs/grain.md §G). The Observatory's "hero instrument" — a big glass
// panel with a ruler and inline ± steppers — has no place in Grain: the row IS
// the control, so the home board logs through ScrubRow / Comb / TapCounter /
// RunningBand / MarginJot directly (see TrackersView).
//
// Kept only as a shim so any straggling import still renders something sane: a
// plain 2u row into the tracker's detail. Do not use it in new code.
export default function HeroInstrument({ tracker }) {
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

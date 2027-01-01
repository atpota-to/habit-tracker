// One tracker in the Trackers list (D4): its colour and icon, its name, the
// reading under it, and its one-tap action (hooks/useOneTap.js, drawn by
// shared/rowAction.jsx: a toggle, a plus, Log or Rate or Note for the log
// sheet, Start and Stop for a clock).
// The row opens the tracker's page. Its metrics, if it has any, sit under it
// as read-only lines (D-26 B, boardTiles#metricLines); a line reading a
// private column waits, left out, until the owner's private parts are read
// (P8.3, hooks/usePrivateInputLocks.js#usePrivatePartsHold). While the clock
// is on this tracker the row ticks by itself, and no other row with it.
import { useMemo } from 'react'
import { Link } from 'react-router-dom'
import { TrackerRow } from '../../ui'
import { useOneTap } from '../../hooks/useOneTap.js'
import { useReader } from '../../hooks/useReader.js'
import { useLiveSeconds } from '../../hooks/useTrackerClock.js'
import { useClock } from '../../state/trackerStore.js'
import { trackerPath } from '../../app/nav.js'
import { metricLines, rowReading } from '../../utils/boardTiles.js'
import { metricReadsPrivate } from '../../utils/fieldPrivacy.js'
import { usePrivatePartsHold } from '../../hooks/usePrivateInputLocks.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { rowActionFor } from '../shared/rowAction.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'

export default function TrackerListRow({ tracker, entries, now, ctx, as }) {
  const tap = useOneTap(tracker)
  const { running } = useClock()
  const liveSeconds = useLiveSeconds(tracker.uri)
  const name = tracker.value?.name || 'Untitled'
  const subtitle = rowReading(tracker, entries, { now, ctx, running, liveSeconds })
  const partsHold = usePrivatePartsHold(tracker, entries)
  const reader = useReader()
  const details = useMemo(
    () => metricLines(tracker, entries, { now, running, liveSeconds, wait: partsHold ? (m) => metricReadsPrivate(tracker, m) : null }),
    // `reader`: whose units the figures read in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [tracker, entries, now, running, liveSeconds, partsHold, reader],
  )
  const action = rowActionFor(tracker, tap)
  return (
    <TrackerRow
      as={as}
      color={colorIdOf(tracker)}
      icon={<TrackerGlyph tracker={tracker} />}
      name={name}
      subtitle={subtitle}
      href={trackerPath(tracker.uri)}
      linkAs={Link}
      action={action}
      details={details || undefined}
    />
  )
}

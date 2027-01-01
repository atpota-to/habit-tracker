// One tracker in the Trackers list (D4): its colour and icon, its name, the
// reading under it, and its one-tap action (hooks/useOneTap.js: a toggle, a
// plus, Log or Rate or Note for the log sheet, Start and Stop for a clock).
// The row opens the tracker's page. Its metrics, if it has any, sit under it
// as read-only lines (D-26 B, boardTiles#metricLines); a line reading a
// private column waits, left out, until the owner's private parts are read
// (P8.3, hooks/usePrivateInputLocks.js#usePrivatePartsHold). While the clock
// is on this tracker the row ticks by itself, and no other row with it.
import { useMemo } from 'react'
import { Link } from 'react-router-dom'
import { TrackerRow, Icons } from '../../ui'
import { useOneTap } from '../../hooks/useOneTap.js'
import { useReader } from '../../hooks/useReader.js'
import { stopClockWithToast, useLiveSeconds } from '../../hooks/useTrackerClock.js'
import { useClock } from '../../state/trackerStore.js'
import { trackerPath } from '../../app/nav.js'
import { substrateOf, inputMethodOf } from '../../constants/kinds.js'
import { metricLines, rowReading } from '../../utils/boardTiles.js'
import { metricReadsPrivate } from '../../utils/fieldPrivacy.js'
import { usePrivatePartsHold } from '../../hooks/usePrivateInputLocks.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'

// The word on a "sheet" action (D4): Rate a rating, Note a list, else Log.
function sheetWord(tracker) {
  const substrate = substrateOf(tracker)
  if (substrate === 'list') return inputMethodOf(tracker) === 'choice' ? 'Pick' : 'Note'
  if (substrate === 'number' && inputMethodOf(tracker) === 'rating') return 'Rate'
  return 'Log'
}

/** Stop the running clock with its toast ("Logged 1h 06m of Reading", spec §7). */
export function stopWithToast() {
  return stopClockWithToast()
}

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
  let action
  if (tap) {
    const base = { label: tap.ariaLabel, onClick: tap.onPress }
    if (tap.action === 'toggle') action = { ...base, kind: 'toggle', icon: <Icons.check size={20} />, pressed: tap.pressed }
    else if (tap.action === 'step') action = { ...base, icon: <Icons.plus size={20} /> }
    else if (tap.action === 'start') action = { ...base, wide: true, icon: <Icons.play size={12} />, text: 'Start' }
    else if (tap.action === 'stop')
      action = { label: tap.ariaLabel, wide: true, kind: 'solid', icon: <Icons.stop size={12} />, text: 'Stop', onClick: () => stopWithToast() }
    else if (tap.action === 'open') action = { label: tap.ariaLabel, text: 'Open', href: trackerPath(tracker.uri) }
    else if (tap.action === 'library') action = { ...base, text: tap.label }
    else {
      const word = sheetWord(tracker)
      const label = word === 'Note' ? `Add a note to ${name}` : word === 'Pick' ? `Pick one for ${name}` : `${word} ${name}`
      action = { ...base, label, text: word }
    }
  }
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

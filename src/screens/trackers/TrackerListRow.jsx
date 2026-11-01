// One tracker in the Trackers list (D4): its colour and icon, its name, the
// reading under it, and its one-tap action (hooks/useOneTap.js: a toggle, a
// plus, Log or Rate or Note for the log sheet, Start and Stop for a clock).
// The row opens the tracker's page. One in a space this session can't write
// says so (utils/spacesView.js#heldRowOf): its group closed to you, with no
// action, or that it may be out of date.
import { Link } from 'react-router-dom'
import { TrackerRow, Icons } from '../../ui'
import { useOneTap } from '../../hooks/useOneTap.js'
import { stopClockWithToast } from '../../hooks/useTrackerClock.js'
import { trackerPath } from '../../app/nav.js'
import { substrateOf, inputMethodOf } from '../../constants/kinds.js'
import { rowReading } from '../../utils/boardTiles.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { closedLockOf, heldRowOf } from '../../utils/spacesView.js'
import { groupRowFor, useSpaces } from '../../state/spaceStore.js'
import { spaceOf, useConnectionNote } from '../../state/trackerStore.js'
import { connectionNoteWords } from '../tracker/settings/connectionNote.js'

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

export default function TrackerListRow({ tracker, entries, now, ctx, running, liveSeconds = 0, as }) {
  const tap = useOneTap(tracker)
  const name = tracker.value?.name || 'Untitled'
  // In a space, the reading says where it is by its group's row (spacesView#spaceRowWord).
  const sp = useSpaces()
  const space = spaceOf(tracker)
  const group = space ? groupRowFor(space, sp) : null
  // A connection that isn't counting says so in the figure's place (connectionNote.js).
  const noted = connectionNoteWords(useConnectionNote(tracker.uri), tracker.value?.connection)
  const reading = rowReading(tracker, entries, { now, ctx, running, liveSeconds, group, noted })
  // One in a space this session can't write (the store's `held`): its group
  // closed to you, said in place of the reading and with no one-tap action
  // (its page says why); or shown as this device last had it, which the
  // reading carries.
  const held = heldRowOf(tracker)
  const closed = !!closedLockOf(tracker)
  const subtitle = closed || !reading ? held || reading : held ? `${reading} · ${held.charAt(0).toLowerCase()}${held.slice(1)}` : reading
  let action
  if (tap && !closed) {
    const base = { label: tap.ariaLabel, onClick: tap.onPress }
    if (tap.action === 'toggle') action = { ...base, kind: 'toggle', icon: <Icons.check size={20} />, pressed: tap.pressed }
    else if (tap.action === 'step') action = { ...base, icon: <Icons.plus size={20} /> }
    else if (tap.action === 'start') action = { ...base, wide: true, icon: <Icons.play size={12} />, text: 'Start' }
    else if (tap.action === 'stop')
      action = { label: tap.ariaLabel, wide: true, kind: 'solid', icon: <Icons.stop size={12} />, text: 'Stop', onClick: () => stopWithToast() }
    else if (tap.action === 'open') action = { label: tap.ariaLabel, text: 'Open', href: trackerPath(tracker.uri) }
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
    />
  )
}

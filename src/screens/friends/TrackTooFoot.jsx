// The foot of a sheet about someone else's tracker: Track this too, and what a
// copy takes. Discover's and a profile's tile open one (DiscoverSheet.jsx), and
// so does what a friend logged (LoggedSheet.jsx).
//
//   const note = useTrackTooNote(copy)
//   <ResponsiveSheet footer={<TrackTooFoot row={row} copy={copy} title={name} onClose={onClose} />}>
//
// Track this too closes the sheet and copies (trackToo.js: who can see a
// health tracker is asked first, and the toast offers Open). Until the store
// has loaded your trackers the action holds, as the tile's does: busy while
// they load, held with the reason when they couldn't or wait on a connection,
// and the sheet stays. Once you have your copy it is Tracking it, the way to it.
import { Button, Icons } from '../../ui'
import { openTracker } from '../../app/nav.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { TRACK_TOO_WAITS, trackThisToo } from './trackToo.js'

const COPY_NOTE = 'Track this too makes your own copy: the same setup, none of their entries.'

/** The line beside the action: what a copy takes, or why it holds; null once you have yours. */
export function useTrackTooNote(copy) {
  const own = useOwnRecords()
  if (copy) return null
  return own !== 'wait' && TRACK_TOO_WAITS[own] ? TRACK_TOO_WAITS[own].toast : COPY_NOTE
}

/** `row` as trackThisToo takes it, `copy` your tracker made from it, `title` its name. */
export default function TrackTooFoot({ row, copy, title, onClose }) {
  const own = useOwnRecords()
  if (copy) {
    const open = () => {
      onClose?.()
      openTracker(copy.uri)
    }
    return (
      <Button full variant="secondary" icon={<Icons.check size={16} strokeWidth={2.6} />} onClick={open} aria-label={`Tracking it. Open your copy of ${title}`}>
        Tracking it
      </Button>
    )
  }
  const waits = TRACK_TOO_WAITS[own]
  const track = () => {
    // trackThisToo says why it holds; the sheet stays for that.
    if (!waits) onClose?.()
    trackThisToo(row)
  }
  return (
    <Button full icon={<Icons.plus size={14} strokeWidth={2.8} />} busy={own === 'wait'} busyLabel="Loading your trackers" aria-disabled={waits && own !== 'wait' ? 'true' : undefined} onClick={track}>
      Track this too
    </Button>
  )
}

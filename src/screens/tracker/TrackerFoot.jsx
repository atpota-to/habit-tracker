// A tracker's main action and its quick pick (D6's thumb row, "5 km · Log a
// run"; the DD3 inspector's foot): utils/trackerPage.js#mainAction decides,
// this binds it to the store, the clock and the log sheet. A tracker that
// takes nothing by hand says why instead.
//
// A yes or no's pick changes its word ("Mark done", then "Done"), so it is
// not a toggle button (ui/TrackerRow's rule): its name says what a press
// does, and done keeps the pressed look (data-done) without aria-pressed.
import { Button, Pick } from '../../ui'
import { addRow, logNumber, privatePartSpace, stepCounter, tapToggle, toggleArchive, toggleMilestone, usePartsState, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { openLibrarySheet, openLogSheet, openSupport } from '../../app/overlays.js'
import { startClockWithToast, stopClockWithToast, useTrackerClock } from '../../hooks/useTrackerClock.js'
import { useMinute } from '../../hooks/useMinute.js'
import { mainAction } from '../../utils/trackerPage.js'
import { isReadOnly } from '../../utils/limits.js'
import { liveMatchRkey } from '../../utils/game.js'
import { presetWrite } from '../../utils/trackerPageLog.js'
import { lastSession } from '../../utils/dataset.js'
import { sportOf } from '../../utils/workout.js'
import { privateInputLocks } from '../../utils/fieldPrivacy.js'
import { lockedOnce } from '../../utils/rowLocks.js'
import { toStored } from '../../utils/scale.js'
import { substrateOf } from '../../constants/kinds.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import TimeFoot from './time/TimeFoot.jsx'
import GameFoot from './game/GameFoot.jsx'
import s from './Tracker.module.css'

export default function TrackerFoot({ tracker, size = 'lg', className }) {
  const store = useTrackers()
  const now = useMinute()
  const { running } = useTrackerClock()
  const entries = store.entriesByTracker[tracker.uri] || []
  const partsState = usePartsState()
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker, partsState }
  const { main, quick, reason } = mainAction(tracker, entries, running, { ctx, now })
  const name = tracker.value?.name || 'Tracker'
  const color = colorIdOf(tracker)
  // A timer's foot chooses the category before Start (time/TimeFoot); a
  // game's starts, scores and ends a match (game/GameFoot). Archived, they
  // fall through to Unarchive, and past the free limit (D-42) to Support the
  // app, but for a match in play, which can still be ended.
  const substrate = substrateOf(tracker)
  const ending = !tracker.value?.archivedAt && substrate === 'game' && !!liveMatchRkey(entries)
  if (!isReadOnly(tracker) && substrate === 'time') return <TimeFoot tracker={tracker} size={size} className={className} />
  if ((!isReadOnly(tracker) || ending) && substrate === 'game') return <GameFoot tracker={tracker} size={size} className={className} />

  const onQuick = async () => {
    if (!quick) return
    if (quick.kind === 'preset') {
      // The sum-goal rule (data-map §2.2): on Run's 20 km a week, "5 km" adds to today.
      const w = presetWrite(tracker, quick.preset)
      const res = await logNumber(tracker, w.value, w.opts)
      if (res?.ok) pushToast(`${w.opts.op === 'add' ? 'Added' : 'Logged'} ${quick.label} ${w.opts.op === 'add' ? 'to' : 'for'} ${name}`, 'success', 2500)
    } else if (quick.kind === 'step') await stepCounter(tracker, toStored(quick.step, tracker.value?.scale || 0) || 1)
    else if (quick.kind === 'toggle') await tapToggle(tracker, entries)
    else if (quick.kind === 'repeat') {
      // The owner's rows are whole (joined with their parts): addRow splits
      // each by its columns' visibility. Where a private column can't be
      // written here the store keeps it out and says so, once (lockedOnce).
      const last = lastSession(entries)
      const locks = privateInputLocks(tracker, { writable: !!privatePartSpace() })
      const rows = lockedOnce(last.rows.map((row) => row.value.fields), locks)
      for (const fields of rows) await addRow(tracker, { fields })
      // A workout's in its sport's nouns: "Logged the same run again", "… 2 runs again".
      const sport = sportOf(tracker)
      const [one, many] = sport ? [sport.noun, sport.plural] : ['row', 'rows']
      if (last.rows.length) pushToast(`Logged the same ${last.rows.length === 1 ? one : `${last.rows.length} ${many}`} again`, 'success', 2500)
    } else if (quick.kind === 'sheet') openLogSheet(tracker.uri)
  }

  const onMain = () => {
    if (!main) return
    if (main.kind === 'sheet') openLogSheet(tracker.uri)
    else if (main.kind === 'start') startClockWithToast(tracker)
    else if (main.kind === 'stop') stopClockWithToast()
    else if (main.kind === 'milestone') toggleMilestone(tracker, main.milestoneId)
    else if (main.kind === 'unarchive') toggleArchive(tracker)
    else if (main.kind === 'library') openLibrarySheet(tracker.uri)
    else if (main.kind === 'support') openSupport()
  }

  if (!main && !quick) {
    return reason ? (
      <div className={[s.foot, className].filter(Boolean).join(' ')}>
        <p className={s.footReason}>{reason}</p>
      </div>
    ) : null
  }
  if (main?.kind === 'support') {
    return (
      <div className={[s.foot, s.footLimit, className].filter(Boolean).join(' ')}>
        <p className={s.footReason}>{reason}</p>
        <Button variant="secondary" size={size} onClick={onMain}>
          {main.label}
        </Button>
      </div>
    )
  }
  return (
    <div className={[s.foot, className].filter(Boolean).join(' ')} data-label={color}>
      {quick &&
        (quick.kind === 'sheet' ? (
          <Button variant="secondary" size={size} onClick={onQuick} aria-label={quick.ariaLabel}>
            {quick.label}
          </Button>
        ) : (
          <Pick
            color={color}
            size={size === 'lg' ? 'lg' : 'md'}
            data-done={quick.kind === 'toggle' && quick.pressed ? '' : undefined}
            aria-label={quick.ariaLabel}
            onClick={onQuick}
          >
            {quick.label}
          </Pick>
        ))}
      {main && (
        <Button variant="label" color={color} size={size} full onClick={onMain}>
          {main.label}
        </Button>
      )}
    </div>
  )
}

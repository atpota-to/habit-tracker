// A tracker's main action and its quick pick (D6's thumb row, "5 km · Log a
// run"; the DD3 inspector's foot): utils/trackerPage.js#mainAction decides,
// this binds it to the store, the clock and the log sheet. A tracker that
// takes nothing by hand says why instead.
//
// A yes or no's pick changes its word ("Mark done", then "Done"), so it is
// not a toggle button (ui/TrackerRow's rule): its name says what a press
// does, and done keeps the pressed look (data-done) without aria-pressed.
import { useId } from 'react'
import { Button, Pick } from '../../ui'
import { addRow, logNumber, stepCounter, tapToggle, toggleArchive, toggleMilestone, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { openLogSheet } from '../../app/overlays.js'
import { startClockWithToast, stopClockWithToast, useTrackerClock } from '../../hooks/useTrackerClock.js'
import { useMinute } from '../../hooks/useMinute.js'
import { mainAction } from '../../utils/trackerPage.js'
import { presetWrite } from '../../utils/trackerPageLog.js'
import { lastSession } from '../../utils/dataset.js'
import { toStored } from '../../utils/scale.js'
import { substrateOf } from '../../constants/kinds.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { CLOSED_STOP_WORDS } from '../../utils/spacesView.js'
import TimeFoot from './time/TimeFoot.jsx'
import GameFoot from './game/GameFoot.jsx'
import s from './Tracker.module.css'

/**
 * A tracker whose group is closed to you (`lock`: utils/spacesView.js
 * #closedLockOf): the one line why, and beside it the actions it would have
 * (whatever kind it is), in reach but writing nothing (aria-disabled, the
 * line describing them; a press says it again). Stop, on a clock already
 * running, is the one that still works.
 */
function LockedFoot({ tracker, main, quick, lock, size, className }) {
  const id = useId()
  const say = () => pushToast(lock.line, 'info')
  const color = colorIdOf(tracker)
  // A clock that was running when its group closed still stops: the store
  // keeps its session on this device rather than lose it, so Stop is never
  // held, and the line says so (it is the one write the lock lets through).
  const stops = main?.kind === 'stop'
  return (
    <div className={[s.lockedFoot, className].filter(Boolean).join(' ')} data-label={color}>
      <p id={id} className={s.footReason}>
        {stops ? `${lock.line} ${CLOSED_STOP_WORDS}` : lock.line}
      </p>
      {(main || quick) && (
        <div className={s.foot}>
          {quick && (
            <Button variant="secondary" size={size} onClick={say} aria-disabled aria-describedby={id} aria-label={quick.ariaLabel}>
              {quick.label}
            </Button>
          )}
          {main &&
            (stops ? (
              <Button variant="label" color={color} size={size} full onClick={() => stopClockWithToast()}>
                {main.label}
              </Button>
            ) : (
              <Button variant="label" color={color} size={size} full onClick={say} aria-disabled aria-describedby={id}>
                {main.label}
              </Button>
            ))}
        </div>
      )}
    </div>
  )
}

export default function TrackerFoot({ tracker, size = 'lg', className, lock = null }) {
  const store = useTrackers()
  const now = useMinute()
  // Only whether a clock runs, and where (mainAction's Start or Stop): no ticking.
  const { running } = useTrackerClock({ tick: false })
  const entries = store.entriesByTracker[tracker.uri] || []
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker }
  const { main, quick, reason } = mainAction(tracker, entries, running, { ctx, now })
  const name = tracker.value?.name || 'Tracker'
  const color = colorIdOf(tracker)
  if (lock) return <LockedFoot tracker={tracker} main={main} quick={quick} lock={lock} size={size} className={className} />
  // A timer's foot chooses the category before Start (time/TimeFoot); a
  // game's starts, scores and ends a match (game/GameFoot). Archived, they
  // fall through to Unarchive.
  const substrate = substrateOf(tracker)
  if (!tracker.value?.archivedAt && substrate === 'time') return <TimeFoot tracker={tracker} size={size} className={className} />
  if (!tracker.value?.archivedAt && substrate === 'game') return <GameFoot tracker={tracker} size={size} className={className} />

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
      const last = lastSession(entries)
      let logged = 0
      for (const row of last.rows) {
        const res = await addRow(tracker, { fields: row.value.fields })
        // Refused (its group closed to you, …): the store's toast says why; the rest would be too.
        if (res?.ok === false) break
        logged += 1
      }
      if (logged) pushToast(`Logged the same ${logged === 1 ? 'row' : `${logged} rows`} again`, 'success', 2500)
    } else if (quick.kind === 'sheet') openLogSheet(tracker.uri)
  }

  const onMain = () => {
    if (!main) return
    if (main.kind === 'sheet') openLogSheet(tracker.uri)
    else if (main.kind === 'start') startClockWithToast(tracker)
    else if (main.kind === 'stop') stopClockWithToast()
    else if (main.kind === 'milestone') toggleMilestone(tracker, main.milestoneId)
    else if (main.kind === 'unarchive') toggleArchive(tracker)
  }

  if (!main && !quick) {
    return reason ? (
      <div className={[s.foot, className].filter(Boolean).join(' ')}>
        <p className={s.footReason}>{reason}</p>
      </div>
    ) : null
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
